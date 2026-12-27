local _, Dock = ...

local Skin = {}
Dock.ObjectiveSkin = Skin
local layout, settings, owned, shell, art, viewport, content
local queued, scrollLimit = false, 0
local hooked = setmetatable({}, { __mode = "k" })
local gap, iconInset, inset = 8, 10, 6
local isSecret = issecretvalue or function() return false end

local function Number(value)
    return not isSecret(value) and type(value) == "number" and value == value
end

Skin.Fields = {
    { "width", "Width", 100, 40, 200, 2, "%" },
    { "height", "Maximum height", 100, 10, 100, 2, "%" },
    { "right", "Right offset", 8, 0, 600, 1, "" },
    { "fontSize", "Text size", 12, 8, 28, 1, " pt" },
    { "trackerOpacity", "Tracker opacity", 100, 10, 100, 5, "%" },
    { "opacity", "Background opacity", 100, 0, 100, 5, "%" },
}
local fields = {}
for _, field in ipairs(Skin.Fields) do fields[field[1]] = field end

local function Default(field)
    if field[1] == "fontSize" and ObjectiveTrackerLineFont then
        local font = owned and owned.lineFont or ObjectiveTrackerLineFont
        local _, height = font:GetFont()
        -- Preserve the original implicit font choice; larger sizes are opt-in.
        if Number(height) then return math.max(field[4], math.min(20, math.floor(height + 0.5))) end
    end
    return field[3]
end

function Skin:GetValue(key)
    local field = fields[key]
    if not field then return end
    local profile = settings and settings.objectiveAppearance
    local value = type(profile) == "table" and profile[key]
    if not Number(value) then return Default(field) end
    return math.max(field[4], math.min(field[5], math.floor(value + 0.5)))
end

local function CanChange()
    return settings and Dock.Layout.Managed(settings, "objectiveSkin") and not InCombatLockdown()
        and not (EditModeManagerFrame and EditModeManagerFrame.editModeActive)
end

function Skin:SetValue(key, value)
    local field = fields[key]
    if not field or not Number(value) or not CanChange() then return false end
    if type(settings.objectiveAppearance) ~= "table" then settings.objectiveAppearance = {} end
    value = math.max(field[4], math.min(field[5], math.floor(value + 0.5)))
    settings.objectiveAppearance[key] = value ~= Default(field) and value or nil
    self:Refresh()
    return true
end

function Skin:HidesCollapsed()
    local profile = settings and settings.objectiveAppearance
    return type(profile) == "table" and profile.hideCollapsed == true
end

function Skin:SetHideCollapsed(enabled)
    if not CanChange() then return false end
    if type(settings.objectiveAppearance) ~= "table" then settings.objectiveAppearance = {} end
    settings.objectiveAppearance.hideCollapsed = enabled or nil
    self:Refresh()
    return true
end

function Skin:Reset()
    if not CanChange() then return false end
    settings.objectiveAppearance = Dock.CopyPreferences(Dock.Defaults.Layout.objectiveAppearance)
    self:Refresh()
    return true
end

-- All bounds are in UIParent units. Include a header below the map and the
-- native coordinates line, both of which may extend past the map texture.
local function Reserve(blocks, frame, left, right)
    if not (frame and frame.GetLeft and frame.GetRight and frame.GetTop and frame.GetBottom and frame:IsVisible()) then return end
    local l, r, b, t = frame:GetLeft(), frame:GetRight(), frame:GetBottom(), frame:GetTop()
    if not (Number(l) and Number(r) and Number(b) and Number(t)) then return end
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if l * scale < right and r * scale > left then blocks[#blocks + 1] = {b * scale - gap, t * scale + gap} end
end

local function Bounds(width)
    local screenWidth = UIParent:GetWidth()
    local margin = math.min(Skin:GetValue("right"), math.max(0, screenWidth - width))
    local right = screenWidth - margin
    local left, blocks = right - width, {}
    local container = MinimapCluster and MinimapCluster.MinimapContainer
    Reserve(blocks, Minimap, left, right)
    Reserve(blocks, Dock.MinimapLayout:GetHeaderFrame(), left, right)
    Reserve(blocks, container and container.PlayerCoords, left, right)
    local panel = layout.info
    if panel and Dock.Layout.Managed(settings, "tracker") then
        local scale = Dock.Canvas:GetEffectiveScale() / UIParent:GetEffectiveScale()
        if panel.x * scale < right and (panel.x + panel.width) * scale > left then
            blocks[#blocks + 1] = {panel.y * scale - gap, (panel.y + panel.height) * scale + gap}
        end
    end
    -- A moved minimap or dock can sit in the middle of the screen. Use the
    -- largest free interval in this column, including the gap above either.
    local ceiling = UIParent:GetHeight() - gap
    blocks[#blocks + 1] = {ceiling, ceiling}
    table.sort(blocks, function(a, b) return a[1] < b[1] end)
    local floor, bestTop, available = gap, ceiling, 0
    for _, block in ipairs(blocks) do
        local edge = math.min(ceiling, block[1])
        if edge - floor > available then bestTop, available = edge, edge - floor end
        floor = math.max(floor, block[2])
    end
    return left, bestTop, available
end

local function ScrollTo(offset)
    viewport:SetVerticalScroll(math.max(0, math.min(scrollLimit, offset)))
end

local function Build()
    shell = CreateFrame("Frame", nil, UIParent)
    shell:EnableMouse(false)
    shell:Hide()
    art = CreateFrame("Frame", nil, shell)
    art:SetPoint("TOPLEFT", shell, "TOPLEFT")
    art:EnableMouse(false)
    Dock.Theme.PaintTracker(art)
    viewport = CreateFrame("ScrollFrame", nil, shell)
    viewport:SetPoint("TOPLEFT", shell, "TOPLEFT", inset, -inset)
    viewport:EnableMouse(false)
    viewport:SetScript("OnMouseWheel", function(_, delta)
        ScrollTo(viewport:GetVerticalScroll() - delta * 32)
    end)
    content = CreateFrame("Frame", nil, viewport)
    content:SetSize(1, 1)
    viewport:SetScrollChild(content)
end

local function QueueRefresh()
    if not settings or queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        Skin:Refresh()
    end)
end

local function RestoreFonts(s)
    if not s.lineFont then return false end
    ObjectiveTrackerLineFont:SetFontObject(s.lineFont)
    ObjectiveTrackerHeaderFont:SetFontObject(s.headerFont)
    s.lineFont, s.headerFont = nil, nil
    return true
end

-- Keep the native tracker font independent of both the dock quest panel
-- and the optional tracker window skin. Never modify a shared size preset.
local trackerFonts, plain = {}, {}
local function TrackerFont(size, face)
    local preset = _G["ObjectiveTrackerFont" .. size]
    if not face and preset then return preset end
    local base = preset or ObjectiveTrackerFont12
    if not base then return end
    if not trackerFonts[size] then
        local font = CreateFont("ForeverDockObjectiveFont" .. size)
        font:SetFontObject(base)
        if face then
            local _, _, flags = base:GetFont()
            font:SetFont(face, Dock.Fonts.Size(size, "objective", true), Dock.Fonts.Flags("objective", flags, true))
            Dock.Fonts.Shadow(font, "objective", true)
        else
            font:SetFontHeight(size)
        end
        trackerFonts[size] = font
    end
    return trackerFonts[size]
end

local function AdjustFonts(s)
    local profile = settings.objectiveAppearance
    local face = Dock.Fonts.NativeFace("objective")
    local customSize = s ~= plain and type(profile) == "table" and Number(profile.fontSize)
    if not face and not customSize then return RestoreFonts(s) end
    if not ObjectiveTrackerLineFont or not ObjectiveTrackerHeaderFont then return end
    local size = customSize and Skin:GetValue("fontSize") or select(2, (s.lineFont or ObjectiveTrackerLineFont):GetFont())
    local title = customSize and size + 2 or select(2, (s.headerFont or ObjectiveTrackerHeaderFont):GetFont())
    if not Number(size) or not Number(title) then return end
    local line, header = TrackerFont(size, face), TrackerFont(title, face)
    if not (line and header and ObjectiveTrackerLineFont and ObjectiveTrackerHeaderFont) then return end
    local currentLine, currentHeader = ObjectiveTrackerLineFont:GetFontObject(), ObjectiveTrackerHeaderFont:GetFontObject()
    if not currentLine or not currentHeader or (currentLine == line and currentHeader == header) then return end
    if not s.lineFont then s.lineFont, s.headerFont = currentLine, currentHeader end
    -- These are the two font objects used by Blizzard for newly pooled lines
    -- and blocks. Queue native text measurement outside the addon's call stack.
    ObjectiveTrackerLineFont:SetFontObject(line)
    ObjectiveTrackerHeaderFont:SetFontObject(header)
    return true
end

local function DirtyModules(frame)
    for _, module in ipairs(frame.modules or {}) do
        if module.MarkDirty then module:MarkDirty() end
    end
end

local function Restore()
    if not owned then return end
    local s, frame = owned, owned.frame
    owned = nil
    local reflow = RestoreFonts(s)
    s.clear(frame)
    frame:SetParent(s.parent)
    s.scaleFrame(frame, s.scale)
    frame:SetFrameLevel(s.level)
    frame.ignoreFramePositionManager = s.ignoreManager
    frame:SetClampedToScreen(s.clamped)
    frame:SetSize(s.width, s.height)
    for _, point in ipairs(s.points) do s.point(frame, unpack(point, 1, 5)) end
    if s.manager then s.manager:AddManagedFrame(frame) end
    if reflow then DirtyModules(frame) end
    if s.background then frame.Header.Background:SetAlpha(s.background) end
    frame.NineSlice:SetAlpha(s.slice)
    if s.text then
        Dock.Theme.UnbindColor(frame.Header.Text)
        frame.Header.Text:SetTextColor(unpack(s.text))
    end
    shell:Hide()
    scrollLimit = 0
    ScrollTo(0)
end

local function DisplayTracker(s, used, visible, collapsed)
    -- Scroll past the header so it cannot intercept the mouse. Blizzard's
    -- minimize button stays shown for the dock's forwarded click in combat.
    local hide = collapsed and Skin:HidesCollapsed()
    scrollLimit = math.max(0, used - viewport:GetHeight())
    if hide then
        viewport:SetVerticalScroll(used)
    else
        ScrollTo(s.headerHidden and 0 or viewport:GetVerticalScroll())
    end
    s.headerHidden = hide
    shell:SetAlpha(hide and 0 or Skin:GetValue("trackerOpacity") / 100)
    art:SetShown(visible and not hide)
    viewport:EnableMouseWheel(visible and not hide and scrollLimit > 0)
end

local function PaintContents(s)
    local frame = s.frame
    local collapsed = frame.IsCollapsed and frame:IsCollapsed()
    local height, headerHeight = frame.NineSlice:GetHeight(), frame.Header:GetHeight()
    local alpha = frame:GetAlpha()
    local visible = frame:IsShown() and frame.Header:IsShown() and Number(alpha) and alpha > 0
    if not Number(height) or not Number(headerHeight) or isSecret(collapsed) or not s.available then
        art:Hide()
        return
    end
    local used = math.max(1, (collapsed and headerHeight or math.max(height, headerHeight)) * s.ratio)
    local visibleHeight = math.min(used, s.available - 2 * inset)
    art:SetSize(s.outerWidth, visibleHeight + 2 * inset)
    return used, visibleHeight, visible, collapsed
end

local function Capture(frame)
    local points = Dock.ReadNativePoints(frame)
    local width, height = frame:GetSize()
    if not points or not Number(width) or not Number(height) or width <= 0 then return end
    if not shell then Build() end
    local header = frame.Header
    local s = {
        frame = frame, parent = frame:GetParent(), points = points,
        scale = frame:GetScale(), level = frame:GetFrameLevel(), ignoreManager = frame.ignoreFramePositionManager,
        clamped = frame:IsClampedToScreen(), width = width, height = height,
        nativeRatio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale(),
        slice = frame.NineSlice:GetAlpha(),
        -- Edit Mode's overrides modify frame snapping even outside Edit Mode.
        clear = frame.ClearAllPointsBase or frame.ClearAllPoints,
        point = frame.SetPointBase or frame.SetPoint,
        scaleFrame = frame.SetScaleBase or frame.SetScale,
    }
    if not Number(s.slice) then return end
    if header.Background then
        s.background = header.Background:GetAlpha()
        if not Number(s.background) then return end
    end
    if header.Text then
        s.text = {header.Text:GetTextColor()}
        for i = 1, 4 do if not Number(s.text[i]) then return end end
    end
    owned = s
    shell:SetFrameStrata(frame:GetFrameStrata())
    shell:SetFrameLevel(math.max(0, s.level - 3))
    viewport:SetFrameLevel(shell:GetFrameLevel() + 2)
    if not s.ignoreManager and frame.IsInDefaultPosition and frame:IsInDefaultPosition() then
        s.manager = frame.layoutParent
    end
    frame.ignoreFramePositionManager = true
    if s.manager then s.manager:RemoveManagedFrame(frame) end
    s.clear(frame)
    frame:SetClampedToScreen(false)
    frame:SetParent(content)
    frame:SetWidth(s.width)
    frame:SetFrameLevel(viewport:GetFrameLevel() + 2)
    frame.NineSlice:SetAlpha(0)
    if s.background then header.Background:SetAlpha(0) end
    if s.text then Dock.Theme.Color(header.Text, "SetTextColor", "highlight", 0.95, 0.83, 0.63, s.text[4]) end
    if not hooked[frame] then
        hooked[frame] = true
        local function Changed()
            if not owned or owned.frame ~= frame then return end
            if InCombatLockdown() then
                local used, _, showing, collapsed = PaintContents(owned)
                if used then DisplayTracker(owned, used, showing, collapsed) end
            else
                QueueRefresh()
            end
        end
        frame:HookScript("OnShow", Changed)
        frame:HookScript("OnHide", Changed)
        if frame.Update then hooksecurefunc(frame, "Update", Changed) end
        if frame.AddModule then hooksecurefunc(frame, "AddModule", Changed) end
        frame.NineSlice:HookScript("OnSizeChanged", Changed)
    end
    return s
end

local function PlaceTracker(s, visibleHeight)
    local frame = s.frame
    local budget = math.max(s.budget or s.height, visibleHeight / s.ratio)
    -- Blizzard stops laying out objectives at the tracker's height. Increase
    -- its layout space if a module ran out, while keeping the viewport fixed.
    for _, module in ipairs(frame.modules or {}) do
        local truncated = module.IsTruncated and module:IsTruncated()
        if not isSecret(truncated) and truncated then
            budget = math.min(32768, budget * 2)
            break
        end
    end
    local points = Dock.ReadNativePoints(frame)
    if not points then return end
    if budget ~= s.budget or #points ~= 2 or points[1][2] ~= content or points[2][2] ~= content then
        s.budget = budget
        s.clear(frame)
        s.point(frame, "TOPLEFT", content, "TOPLEFT", iconInset, 0)
        s.point(frame, "BOTTOMLEFT", content, "TOPLEFT", iconInset, -budget)
    end
end

local function RefreshSkin(self, kind, frame)
    if not Dock.Layout.Managed(settings, "objectiveSkin") or kind ~= "native" or not frame
        or not frame.Header or not frame.NineSlice then Restore() return end
    if owned and owned.frame ~= frame then Restore() end
    local width = owned and owned.width or frame:GetWidth()
    if not Number(width) or width <= 0 then return end
    -- Scale the native subtree as a unit: pooled lines, item buttons and fixed-width
    -- templates then fit the viewport with the same margins at every width.
    local nativeRatio = owned and owned.nativeRatio or frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local ratio = nativeRatio * self:GetValue("width") / 100
    width = (width + iconInset) * ratio + 2 * inset
    local left, top, available = Bounds(width)
    -- Preserve the native tracker if no gap fits its header.
    if available < 44 or left < 0 then Restore() return end
    local s = owned or Capture(frame)
    if not s then return end
    if s.ratio ~= ratio then
        s.ratio = ratio
        s.scaleFrame(frame, ratio)
    end
    if AdjustFonts(s) then DirtyModules(frame) end
    available = math.min(available, math.max(44, available * self:GetValue("height") / 100))
    s.outerWidth, s.available = width, available
    art:SetAlpha(self:GetValue("opacity") / 100)
    PlaceTracker(s, available - 2 * inset)
    local used, visible, showing, collapsed = PaintContents(s)
    if not used then return end
    if s.left ~= left or s.top ~= top then
        shell:ClearAllPoints()
        shell:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        s.left, s.top = left, top
    end
    shell:SetSize(width, visible + inset * 2)
    local viewportHeight, contentHeight = visible, used
    if self:HidesCollapsed() then
        -- Reserve room to reopen and scroll in combat without resizing native frames.
        viewportHeight = available - 2 * inset
        contentHeight = math.max(s.budget and s.budget * ratio or used, used) + viewportHeight
    end
    viewport:SetSize(width - 2 * inset, viewportHeight)
    content:SetSize(width - 2 * inset, contentHeight)
    DisplayTracker(s, used, showing, collapsed)
    shell:Show()
end

function Skin:Refresh()
    if not settings or InCombatLockdown() or (EditModeManagerFrame and EditModeManagerFrame.editModeActive) then return end
    local kind, frame = Dock.QuestRoutes.Tracker()
    local native = kind == "native" and frame
    if plain.lineFont and (not native or Dock.Layout.Managed(settings, "objectiveSkin")) then
        RestoreFonts(plain)
    end
    RefreshSkin(self, kind, frame)
    if native and not owned and AdjustFonts(plain) then DirtyModules(frame) end
    if kind == "questie" then frame = Questie_BaseFrame end
    if kind == "kaliel" then frame = KT_ObjectiveTrackerFrame end
    if kind == "native" and owned then frame = shell end
    if settings.immersiveMode and frame and frame.IsMouseOver and frame.GetAlpha then
        Dock.Appearance:SetGroup("objectiveImmersive", { frame }, { frame })
    else
        Dock.Appearance:SetGroup("objectiveImmersive", nil, {})
    end
end

local subscribed
function Skin:Apply(currentLayout, profile)
    layout, settings = currentLayout, profile
    if not subscribed then
        subscribed = CreateFrame("Frame")
        subscribed:RegisterEvent("PLAYER_REGEN_ENABLED")
        subscribed:RegisterEvent("ADDON_LOADED")
        subscribed:SetScript("OnEvent", function(_, event, name)
            if event ~= "ADDON_LOADED" or name == "Blizzard_ObjectiveTracker" or name == "Questie"
                or name == "!KalielsTracker" then QueueRefresh() end
        end)
        hooksecurefunc(Dock.MinimapLayout, "Refresh", QueueRefresh)
        hooksecurefunc(Dock.MinimapLayout, "Disable", QueueRefresh)
    end
    self:Refresh()
end

function Skin:Relinquish()
    RestoreFonts(plain)
    layout, settings = nil, nil
    Dock.Appearance:SetGroup("objectiveImmersive", nil, {})
    Restore()
    return true
end
