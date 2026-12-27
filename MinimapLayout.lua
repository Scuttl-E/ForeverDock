local _, Dock = ...

local Layout = {}
Dock.MinimapLayout = Layout
Layout.Fields = {
    { "size", "Map size", 260, 160, 600, 2 },
    { "right", "Right offset", 8, 0, 10000, 1 },
    { "top", "Top offset", 5, 0, 10000, 1 },
    { "height", "Header height", 25, 16, 64, 1 },
    { "width", "Header width", 100, 80, 100, 1 },
    { "gap", "Header gap", 3, 0, 80, 1 },
    { "offset", "Horizontal offset", 0, -600, 600, 1 },
}
local options, stage, area, rim, headerSlot, header, handle, saved, dragging
-- The two masks meet inside the bevel at this design size and scale together.
local rimDesignMapSize, rimOverhang = 260, 2
local headerTextScale = 1.12
local function Bound(value, default, low, high)
    if type(value) ~= "number" or value ~= value then return default end
    return math.max(low, math.min(high, math.floor(value + 0.5)))
end

function Layout:Init(profile)
    if type(profile.minimapLayout) ~= "table" then profile.minimapLayout = {} end
    options = profile.minimapLayout
    for _, field in ipairs(self.Fields) do
        options[field[1]] = Bound(options[field[1]], field[3], field[4], field[5])
    end
    options.below = options.below == true
end

local function Remember(region)
    local points = Dock.ReadNativePoints(region)
    if not points then return end
    if not saved[region] then saved[region] = { points = points } end
    return saved[region], points
end

local function MatchesPoint(region, index, point, target, relative, x, y)
    local edge, owner, anchor, dx, dy = region:GetPoint(index)
    return edge == point and owner == target and anchor == relative
        and math.abs((dx or 0) - (x or 0)) < 0.001 and math.abs((dy or 0) - (y or 0)) < 0.001
end

local function SamePoint(actual, point, target, relative, x, y)
    return actual[1] == point and actual[2] == target and actual[3] == relative
        and math.abs(actual[4] - (x or 0)) < 0.001 and math.abs(actual[5] - (y or 0)) < 0.001
end

local function MatchesSavedPoints(region, points)
    local current = Dock.ReadNativePoints(region)
    if not current or #current ~= #points then return false end
    for index, point in ipairs(points) do
        if not SamePoint(current[index], unpack(point, 1, 5)) then return false end
    end
    return true
end

local function Place(region, point, target, relative, x, y)
    if region:GetNumPoints() == 1 and MatchesPoint(region, 1, point, target, relative, x, y) then return end
    region:ClearAllPoints()
    region:SetPoint(point, target, relative, x or 0, y or 0)
end

local function Pin(region, point, target, relative, x, y)
    if not region then return end
    local _, points = Remember(region)
    if not points or (#points == 1 and SamePoint(points[1], point, target, relative, x, y)) then return end
    region:ClearAllPoints()
    region:SetPoint(point, target, relative, x or 0, y or 0)
end

local function Fit(region, target, insetLeft, insetRight)
    if not region then return end
    local _, points = Remember(region)
    if not points then return end
    local left, right = insetLeft or 0, -(insetRight or 0)
    if #points == 2 and SamePoint(points[1], "TOPLEFT", target, "TOPLEFT", left, 0)
        and SamePoint(points[2], "BOTTOMRIGHT", target, "BOTTOMRIGHT", right, 0) then return end
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", target, "TOPLEFT", left, 0)
    region:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", right, 0)
end

local function Resize(frame, width, height)
    if math.abs(frame:GetWidth() - width) < 0.001 and math.abs(frame:GetHeight() - height) < 0.001 then return false end
    frame:SetSize(width, height)
    return true
end

local function Rescale(frame, scale)
    if math.abs(frame:GetScale() - scale) < 0.00001 then return false end
    frame:SetScale(scale)
    return true
end

local function FadeArt(region)
    if not region then return end
    -- Decoration only. Native controls retain their own show/hide state.
    local initial = saved[region]
    if not initial then
        initial = { alpha = region:GetAlpha() }
        saved[region] = initial
    end
    region:SetAlpha(0)
end

local function ScaleControl(frame, scale)
    if not frame then return end
    local initial = Remember(frame)
    if not initial then return end
    if not initial.scale then initial.scale = frame:GetScale() end
    return Rescale(frame, scale * stage:GetEffectiveScale() / frame:GetParent():GetEffectiveScale())
end

local function RefreshTerrain()
    if HybridMinimap and HybridMinimap:IsShown() and HybridMinimap:GetMapID() then
        HybridMinimap:UpdateZoom()
    elseif Minimap:GetZoomLevels() > 1 then
        -- A real zoom change invalidates native terrain tiles. Restore it before the next frame.
        local zoom = Minimap:GetZoom()
        Minimap:SetZoom(zoom == 0 and 1 or zoom - 1)
        Minimap:SetZoom(zoom)
    end
end

local function EnlargeHeaderText(text)
    local initial = Remember(text)
    if not initial then return end
    if not initial.textScale then initial.textScale = text:GetTextScale() end
    text:SetTextScale(initial.textScale * headerTextScale)
end

local retryElapsed = 0
local function RetryMapLayout(_, elapsed)
    retryElapsed = retryElapsed + elapsed
    if retryElapsed >= 0.25 then
        retryElapsed = 0
        Layout:Refresh()
    end
end

function Layout:Refresh()
    if not saved or InCombatLockdown() or dragging then return end
    local original = Remember(Minimap)
    if not original then
        stage:SetScript("OnUpdate", RetryMapLayout)
        return
    end
    stage:SetScript("OnUpdate", nil)
    header:Show()
    rim:Show()
    local size, height, gap = options.size, options.height, options.gap
    -- This is a rendered-size constraint, not a write to the saved preference.
    -- Moving to a larger viewport restores the requested map size.
    size = math.min(size, math.max(160, math.min(UIParent:GetWidth(), UIParent:GetHeight() - height - gap)))
    local total = size + height + gap
    Resize(stage, size, total)
    local right = math.min(options.right, math.max(0, UIParent:GetWidth() - size))
    local top = math.min(options.top, math.max(0, UIParent:GetHeight() - total))
    Place(stage, "TOPRIGHT", UIParent, "TOPRIGHT", -right, -top)
    Resize(area, size, size)
    Resize(headerSlot, size * options.width / 100, height)
    local mapEdge = options.below and "TOP" or "BOTTOM"
    local headerEdge = options.below and "BOTTOM" or "TOP"
    local margin = (size - headerSlot:GetWidth()) / 2
    local dx = math.max(-(UIParent:GetWidth() - right - size + margin), math.min(options.offset, right + margin))
    Place(area, mapEdge, stage, mapEdge)
    Place(headerSlot, headerEdge, stage, headerEdge, dx, 0)

    local cluster = MinimapCluster
    Pin(cluster, "TOPRIGHT", stage, "TOPRIGHT")
    local container = cluster.MinimapContainer
    if container then Pin(container, "CENTER", area, "CENTER") end
    -- The terrain renderer uses the native widget's explicit size.
    if not original.width then original.width, original.height = Minimap:GetSize() end
    local scaled = ScaleControl(Minimap, 1)
    Pin(Minimap, "CENTER", area, "CENTER")
    local resized = Resize(Minimap, size, size)
    Rescale(rim, size / rimDesignMapSize)
    if HybridMinimap and HybridMinimap.CircleMask then
        Fit(HybridMinimap.CircleMask, HybridMinimap)
    end
    local effectiveScale = Minimap:GetEffectiveScale()
    local inheritedScaleChanged = original.lastEffectiveScale
        and math.abs(original.lastEffectiveScale - effectiveScale) >= 0.00001
    original.lastEffectiveScale = effectiveScale
    if resized or scaled or inheritedScaleChanged then RefreshTerrain() end
    Pin(AddonCompartmentFrame, "TOPRIGHT", area, "BOTTOMRIGHT", 0, -3)
    local zoom = Minimap.ZoomHitArea
    Pin(zoom, "BOTTOMRIGHT", area, "BOTTOMRIGHT", -2, 2)
    Pin(Minimap.ZoomIn, "BOTTOMRIGHT", area, "BOTTOMRIGHT", -5, 15)
    Pin(Minimap.ZoomOut, "BOTTOMRIGHT", area, "BOTTOMRIGHT", -5, 4)
    Pin(cluster.IndicatorFrame, "TOPLEFT", area, "TOPLEFT", 3, -3)
    Pin(container and container.PlayerCoords, "TOP", stage, "BOTTOM", 0, -3)
    FadeArt(cluster.DielFrame)
    local zone, tracking = cluster.ZoneTextButton, cluster.Tracking
    local scale = math.min((height - 4) / 23, headerSlot:GetWidth() / 160)
    ScaleControl(zone, scale)
    ScaleControl(tracking, scale)
    ScaleControl(GameTimeFrame, scale)
    ScaleControl(TimeManagerClockButton, scale)
    local clockWidth = TimeManagerClockButton and TimeManagerClockButton:IsShown() and 40 * headerTextScale or 0
    local trackingWidth = tracking and tracking:IsShown() and 25 or 0
    local calendarWidth = GameTimeFrame and GameTimeFrame:IsShown() and 25 or 0
    local pad = 9
    Fit(zone, headerSlot, trackingWidth + pad, calendarWidth + clockWidth + pad)
    if MinimapZoneText and zone then
        Fit(MinimapZoneText, zone, 2, 2)
        EnlargeHeaderText(MinimapZoneText)
    end
    Pin(tracking, "LEFT", headerSlot, "LEFT", pad, 0)
    Pin(GameTimeFrame, "RIGHT", headerSlot, "RIGHT", -pad, 0)
    Pin(TimeManagerClockButton, "RIGHT", headerSlot, "RIGHT", -calendarWidth - pad, 0)
    if TimeManagerClockButton and TimeManagerClockTicker then
        Pin(TimeManagerClockTicker, "CENTER", TimeManagerClockButton, "CENTER")
        EnlargeHeaderText(TimeManagerClockTicker)
    end
    FadeArt(zone and zone.StateTexture)
    FadeArt(zone and zone.AddTexture)
end

local function StopDrag()
    if not dragging then return end
    dragging = false
    stage:StopMovingOrSizing()
    local right, top = stage:GetRight(), stage:GetTop()
    if right and top then
        options.right = math.max(0, math.floor(UIParent:GetWidth() - right + 0.5))
        options.top = math.max(0, math.floor(UIParent:GetHeight() - top + 0.5))
    end
    Layout:Refresh()
    Dock.Options:RefreshTheme()
end

function Layout:Enable()
    if not stage then
        rim = CreateFrame("Frame", nil, Minimap)
        rim:EnableMouse(false)
        rim:SetPoint("CENTER", Minimap, "CENTER")
        local extent = rimDesignMapSize + rimOverhang * 2
        rim:SetSize(extent, extent)
        Dock.Theme.PaintMinimapRim(rim)
        stage = CreateFrame("Frame", nil, UIParent)
        stage:SetMovable(true)
        stage:SetClampedToScreen(true)
        area = CreateFrame("Frame", nil, stage)
        headerSlot = CreateFrame("Frame", nil, stage)
        header = CreateFrame("Frame", nil, MinimapCluster)
        header.ignoreInLayout = true
        header:EnableMouse(false)
        header:SetFrameLevel(MinimapCluster:GetFrameLevel())
        header:SetAllPoints(headerSlot)
        Dock.Theme.SetWindowSurface(header, "tab", true)
        handle = Dock.Theme.Button(stage)
        handle:SetFrameStrata("DIALOG")
        handle:SetAllPoints(area)
        handle:SetText("Drag to move minimap")
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart", function()
            if saved and not InCombatLockdown() then dragging = true; stage:StartMoving() end
        end)
        handle:SetScript("OnDragStop", StopDrag)
        handle:SetScript("OnHide", StopDrag)
        handle:Hide()
    end
    saved = {}
    stage:Show()
    header:Hide()
    rim:SetFrameLevel(Minimap:GetFrameLevel() + 1)
    rim:Hide()
    self:Refresh()
end

function Layout:Disable()
    if not saved then return end
    handle:Hide()
    header:Hide()
    rim:Hide()
    local mapWidth, mapHeight = Minimap:GetSize()
    local mapScale = Minimap:GetEffectiveScale()
    for region, initial in pairs(saved) do
        if initial.points then
            local restorePoints = not MatchesSavedPoints(region, initial.points)
            if restorePoints then region:ClearAllPoints() end
            if initial.width then Resize(region, initial.width, initial.height) end
            if initial.scale then Rescale(region, initial.scale) end
            if initial.textScale then region:SetTextScale(initial.textScale) end
            if restorePoints then
                for _, point in ipairs(initial.points) do region:SetPoint(unpack(point, 1, 5)) end
            end
        elseif initial.alpha then region:SetAlpha(initial.alpha) end
    end
    saved = nil
    stage:SetScript("OnUpdate", nil)
    stage:Hide()
    if math.abs(Minimap:GetWidth() - mapWidth) >= 0.001 or math.abs(Minimap:GetHeight() - mapHeight) >= 0.001
        or math.abs(Minimap:GetEffectiveScale() - mapScale) >= 0.00001 then RefreshTerrain() end
end

function Layout:SetMoving(move)
    if handle then handle:SetShown(saved ~= nil and move and not InCombatLockdown()) end
end

function Layout:IsMoving()
    return handle and handle:IsShown()
end

function Layout:IsActive() return saved ~= nil end

function Layout:GetHeaderFrame() return saved and header end

function Layout:SetValue(key, value)
    if not options or InCombatLockdown() then return end
    if key == "below" then options.below = value == true
    else
        for _, field in ipairs(self.Fields) do
            if key == field[1] then options[key] = Bound(value, field[3], field[4], field[5]) end
        end
    end
    self:Refresh()
end
