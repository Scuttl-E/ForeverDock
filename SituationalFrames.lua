local _, Dock = ...
local Frames = {}
Dock.SituationalFrames = Frames
local isSecret = issecretvalue or function() return false end

Frames.Entries = {
    { key = "situationalPlayer", label = "Player", role = "offense", unit = "player", offset = -185 },
    { key = "situationalEnemy", label = "Enemy target", role = "offense", unit = "target", offset = 185, reaction = UnitCanAttack, hostile = true },
    { key = "situationalFriendly", label = "Friendly target", role = "healing", unit = "target", offset = 185, reaction = UnitIsFriend },
}

local classic = {
    Portrait = true, Mirror = false, Resource = true, Name = "inside", Align = "auto",
    NameAlign = "auto", HealthAlign = "auto",
    HealthText = "none", ResourceText = "none", Width = 180, Height = 22,
    Scale = 100, Opacity = 100, AuraScale = 100, ShowBuffs = false, ShowDebuffs = false, AuraAbove = false,
}
local presets = {
    classic = {}, compact = { Portrait = false },
    minimal = { Portrait = false, Resource = false },
    nameplate = { Portrait = false, Name = "above", Align = "CENTER" },
}
Frames.Modes = {
    situationalPlayer = {"off", "always", "combat", "offense", "healing", "either"},
    situationalEnemy = {"off", "target", "combat", "offense"},
    situationalFriendly = {"off", "target", "combat", "healing"},
}
Frames.Ranges = { Width = {100, 420}, Height = {16, 54}, Scale = {50, 200}, Opacity = {0, 100},
    AuraScale = {50, 200}, X = {-2000, 2000}, Y = {-2000, 2000} }
local values = { Name = {inside=true, stacked=true, above=true, hidden=true}, Align = {auto=true, LEFT=true, CENTER=true, RIGHT=true} }
values.NameAlign, values.HealthAlign = values.Align, values.Align
local numbers = {none=true, percent=true, current=true, both=true}
values.HealthText, values.ResourceText = numbers, numbers
values.Anchor = {layout=true, dock=true, fixed=true}

function Frames:Range(profile, key, field)
    local range = self.Ranges[field]
    if field ~= "Height" or profile[key .. "Name"] ~= "stacked" then return range end
    -- ResourceMeter has a 1/8-height lip on each side. Leave space inside
    -- the continuous health fill for both font lines and their descenders.
    local _, size = GameFontHighlightSmall:GetFont()
    if isSecret(size) or type(size) ~= "number" then size = 12 end
    local minimum = math.max(40, math.ceil((2 * Dock.Fonts.Size(size, "frames") + 4) / 0.75))
    return {minimum, math.max(minimum, range[2])}
end

function Frames:Read(profile, key, field)
    local v = profile[key .. field]
    if field == "Height" and profile[key .. "Name"] == "stacked" then
        local range = self:Range(profile, key, field)
        return math.max(range[1], math.min(range[2], tonumber(v) or classic.Height))
    end
    if field == "NameAlign" or field == "HealthAlign" then
        return values[field][v] and v or "auto"
    end
    if v ~= nil then return v end
    if field == "X" or field == "Y" then return 0 end
    if field == "Anchor" then
        local mode = profile[key .. "Visibility"]
        return (mode == "offense" or mode == "healing" or mode == "either") and "layout" or "fixed"
    end
    return classic[field]
end

function Frames:Valid(key, field, v)
    if field == "Visibility" then
        for _, mode in ipairs(self.Modes[key]) do if v == mode then return true end end
        return false
    end
    if values[field] then return values[field][v] == true end
    return type(v) == "boolean" and (type(classic[field]) == "boolean"
        or (field == "KeepNative" and key ~= "situationalPlayer"))
end

function Frames:Init(profile)
    for _, entry in ipairs(self.Entries) do
        local key = entry.key
        if not self:Valid(key, "Visibility", profile[key .. "Visibility"]) then
            profile[key .. "Visibility"] = profile[key] == true and entry.role or "off"
        end
        profile[key] = nil
        local combined = profile[key .. "ShowAuras"]
        if combined ~= nil then
            for _, field in ipairs({"ShowBuffs", "ShowDebuffs"}) do
                if profile[key .. field] == nil then profile[key .. field] = combined == true end
            end
            profile[key .. "ShowAuras"] = nil
        end
    end
end

function Frames:Appearance(profile, key, source)
    if source == "minimalRows" then
        -- This mode is a layout change: retain the user's chosen numbers,
        -- width, scale, aura settings, opacity and other independent choices.
        return {
            [key .. "Name"] = "stacked", [key .. "Portrait"] = false, [key .. "Resource"] = false,
            [key .. "NameAlign"] = "auto", [key .. "HealthAlign"] = "auto",
            [key .. "Height"] = math.max(42, self:Read(profile, key, "Height")),
        }
    end
    local changes = {}
    if not presets[source] and not self.Modes[source] then return end
    for field, default in pairs(classic) do
        local v
        if presets[source] then v = presets[source][field]
        else v = self:Read(profile, source, field) end
        if v == nil then v = default end
        changes[key .. field] = v
    end
    return changes
end

function Frames:Preset(profile, key)
    if self:Read(profile, key, "Name") == "stacked" and not self:Read(profile, key, "Portrait")
        and not self:Read(profile, key, "Resource") then return "minimalRows" end
    for name, preset in pairs(presets) do
        local same = true
        for field, default in pairs(classic) do
            local v = preset[field]
            if v == nil then v = default end
            if self:Read(profile, key, field) ~= v then same = false break end
        end
        if same then return name end
    end
    return "custom"
end

function Frames:Follows(profile, entry, role)
    local mode = profile[entry.key .. "Visibility"]
    return mode == role or mode == "either"
end

local frames, settings, preview, nativeAlpha = {}
local referenceKey
local moving
local outlines = {}
local actionHandle, layoutDrag
local events = CreateFrame("Frame")
-- WoW owns live aura selection, textures and expiration. Only the layout
-- preview uses addon-owned textures, never combat aura records.
local auraSize = 20
local function InitAuraIcon(button)
    -- Flow layout reserves space but only anchors the pooled button.
    button:SetSize(auraSize, auraSize)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    button:SetIcon(icon)
    button:EnableMouse(false)
end

local function ConfigureAuras(strip, entry, buffs, debuffs)
    -- Reuse one native container per filter combination. Disabled groups
    -- must not occupy space in the flow layout.
    local mode = buffs and (debuffs and "both" or "buffs") or (debuffs and "debuffs")
    strip.containers = strip.containers or {}
    local container = strip.containers[mode]
    if strip.container and strip.container ~= container then
        strip.container:SetEnabled(false)
        strip.container:Hide()
    end
    strip.container = container
    if not mode then return end
    if not container then
        container = CreateFrame("AuraContainer", nil, strip, "CustomAuraContainerTemplate")
        strip.containers[mode] = container
        strip.container = container
        container:SetSize(1, 1)
        container:SetUnit(entry.unit)
        container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
        container:SetFlowLayoutPadding(0, 0, 0, 0)
        container:SetFlowLayoutMaximumLineSize(132)
        local filters = AuraUtil.AuraFilters
        local function Group(key, filter, order)
            container:AddAuraGroup(key, filter, {
                maxFrameCount = 6,
                sortMethod = AuraContainerSortMethod.Default,
                sortDirection = AuraContainerSortDirection.Normal,
                initializeFrame = InitAuraIcon,
                layout = { elementWidth = auraSize, elementHeight = auraSize, elementSpacing = 2,
                    lineSpacing = 2, groupLineSpacing = 2, layoutIndex = order },
            })
        end
        if debuffs then
            Group("Debuffs", AuraUtil.CreateFilterString(filters.Harmful, filters.IncludeNameplateOnly), buffs and not entry.hostile and 2 or 1)
        end
        if buffs then Group("Buffs", filters.Helpful, debuffs and entry.hostile and 2 or 1) end
    end
    strip.samples = buffs and (debuffs and {135987, 136243} or {135987}) or {136243}
    local direction = AnchorUtil.FlowDirection
    local edge = (strip.above and "BOTTOM" or "TOP") .. (strip.mirrored and "RIGHT" or "LEFT")
    container:SetFlowLayoutAnchorPoint(edge)
    container:SetFlowLayoutGrowthDirection(strip.mirrored and direction.Left or direction.Right, strip.above and direction.Up or direction.Down)
    container:ClearAllPoints()
    container:SetPoint(edge, strip, edge, 0, 0)
    container:SetEnabled(true)
    container:UpdateAllAuras()
end

local function ShowAuras(strip, enabled, previewed)
    strip:SetShown(enabled)
    if not enabled then return end
    strip.container:SetShown(not previewed)
    for _, icon in ipairs(strip.icons) do icon:Hide() end
    if previewed then
        local edge = (strip.above and "BOTTOM" or "TOP") .. (strip.mirrored and "RIGHT" or "LEFT")
        for index, texture in ipairs(strip.samples) do
            local icon = strip.icons[index] or strip:CreateTexture(nil, "ARTWORK")
            strip.icons[index] = icon
            icon:SetSize(auraSize, auraSize)
            icon:ClearAllPoints()
            icon:SetPoint(edge, strip, edge, (index - 1) * (strip.mirrored and -22 or 22), 0)
            icon:SetTexture(texture)
            icon:Show()
        end
    end
end

local function Meter(frame)
    local shell = CreateFrame("Frame", nil, frame)
    shell:SetAllPoints(frame)
    local meter = Dock.Theme.ResourceMeter(shell)
    meter:SetMinMaxValues(0, 1)
    return meter
end

local function IndividualPreview()
    return settings and preview and Frames.Modes[preview]
        and settings[preview .. "Visibility"] ~= "off" and not InCombatLockdown()
end

local function PreviewReference()
    if not IndividualPreview() then return end
    if preview ~= "situationalPlayer" then return "situationalPlayer" end
    local mode = settings.situationalPlayerVisibility
    if mode == "healing" or (mode == "either" and Dock.Bars:IsCombatVisible("healing")) then
        return "situationalFriendly"
    elseif mode == "offense" or mode == "either" then
        return "situationalEnemy"
    elseif settings.situationalEnemyVisibility == "off" and settings.situationalFriendlyVisibility ~= "off" then
        return "situationalFriendly"
    end
    return "situationalEnemy"
end

local function IsReference(entry)
    return IndividualPreview() and entry.key == referenceKey
end

local function Role(entry)
    local mode = settings[entry.key .. "Visibility"]
    if mode == "either" then
        if preview == "healing" or preview == "offense" then return preview end
        if IndividualPreview() then
            local target = preview == "situationalPlayer" and referenceKey or preview
            if target == "situationalFriendly" then return "healing" end
            if target == "situationalEnemy" then return "offense" end
        end
        return Dock.Bars:IsCombatVisible("healing") and "healing" or "offense"
    end
    if mode == "offense" or mode == "healing" then return mode end
end

local function Place(frame, entry)
    local key = entry.key
    frame.layoutRole = Role(entry)
    local factor, groupX, groupY = Dock.Layout.SituationalTransform(settings, frame.layoutRole)
    local scale = (settings[key .. "Scale"] or 100) / 100
    frame:SetScale(scale * factor)
    frame:ClearAllPoints()
    local anchor, dy = Dock.CombatRows:Attachment(settings, frame.layoutRole, settings[key .. "Anchor"])
    local w, h = Dock.Canvas:GetSize()
    frame:SetPoint("CENTER", anchor, "BOTTOMLEFT",
        entry.offset + (settings[key .. "X"] or 0) + (w / 2 + groupX) / (scale * factor),
        -110 + (settings[key .. "Y"] or 0) + (h / 2 + groupY + dy) / (scale * factor))
end

local function IsPreviewed(entry)
    return settings and preview and settings[entry.key .. "Visibility"] ~= "off"
        and ((IndividualPreview() and preview == entry.key)
            or ((preview == "offense" or preview == "healing") and Frames:Follows(settings, entry, preview)))
end

function Frames:SetDragHighlight(frame, shown)
    if shown and not frame.dragHighlight then
        local highlight = CreateFrame("Frame", nil, frame)
        highlight:SetAllPoints(frame)
        highlight:SetFrameLevel(frame:GetFrameLevel() + 5)
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local line = highlight:CreateTexture(nil, "OVERLAY")
            if side == "TOP" or side == "BOTTOM" then
                line:SetPoint(side .. "LEFT", highlight, side .. "LEFT", -2, 0)
                line:SetPoint(side .. "RIGHT", highlight, side .. "RIGHT", 2, 0)
                line:SetHeight(2)
            else
                line:SetPoint("TOP" .. side, highlight, "TOP" .. side, 0, 0)
                line:SetPoint("BOTTOM" .. side, highlight, "BOTTOM" .. side, 0, 0)
                line:SetWidth(2)
            end
            Dock.Theme.Color(line, "SetColorTexture", "highlight", 0.95, 0.80, 0.48, 1)
        end
        frame.dragHighlight = highlight
    end
    if frame.dragHighlight then frame.dragHighlight:SetShown(shown) end
end

local function Pointer()
    local x, y = GetCursorPosition()
    local scale = Dock.Canvas:GetEffectiveScale()
    return x / scale, y / scale
end

local function DrawOutlines(drag, dx, dy)
    for _, item in ipairs(drag.items) do
        item.outline:ClearAllPoints()
        item.outline:SetPoint("CENTER", Dock.Canvas, "BOTTOMLEFT", item.x + dx, item.y + dy)
    end
end

local function StopLayoutDrag(save)
    local drag = layoutDrag
    if not drag then return end
    layoutDrag = nil
    drag.surface:SetScript("OnUpdate", nil)
    for _, item in ipairs(drag.items) do item.outline:Hide() end
    if not save or not preview or not Dock:CanEditFloatingOpacity() then return end
    local x, y = Pointer()
    local dx, dy = x - drag.x, y - drag.y
    if drag.whole then
        local _, groupX, groupY = Dock.Layout.SituationalTransform(settings, preview)
        Dock:SetSituationalGroup(preview, "position", groupX + dx, groupY + dy)
    else
        Dock:MoveSituationalBar(preview, dx, dy)
    end
end

function Frames:StartLayoutDrag(surface, whole)
    if not preview or not Dock:CanEditFloatingOpacity() then return end
    StopLayoutDrag(false)
    local holder = Dock.Bars:GetCombatContainer(preview)
    local subjects = {}
    if holder then subjects[#subjects + 1] = { holder } end
    if whole then
        for _, entry in ipairs(self.Entries) do
            if IsPreviewed(entry) and frames[entry.key] then subjects[#subjects + 1] = { frames[entry.key] } end
        end
        Dock.TimerVisibility:AddLayoutPreviewRegions(preview, subjects)
    end
    local items = {}
    for index, subject in ipairs(subjects) do
        local frame = subject[1]
        local x, y = frame:GetCenter()
        if not isSecret(x) and not isSecret(y) and x and y then
            local ratio = frame:GetEffectiveScale() / Dock.Canvas:GetEffectiveScale()
            local outline = outlines[index]
            if not outline then
                outline = CreateFrame("Frame", nil, Dock.Canvas)
                outline:SetFrameStrata("DIALOG")
                outlines[index] = outline
            end
            local w, h = frame:GetSize()
            outline:SetSize(w * ratio + 4, h * ratio + 4)
            self:SetDragHighlight(outline, true)
            outline:Show()
            items[#items + 1] = { outline = outline, x = x * ratio, y = y * ratio }
        end
    end
    if #items == 0 then return end
    local x, y = Pointer()
    local drag = { surface = surface, whole = whole, items = items, x = x, y = y }
    layoutDrag = drag
    DrawOutlines(drag, 0, 0)
    surface:SetScript("OnUpdate", function()
        local nowX, nowY = Pointer()
        DrawOutlines(drag, nowX - x, nowY - y)
    end)
end

function Frames:FinishLayoutDrag()
    StopLayoutDrag(true)
end

local function RefreshActionHandle()
    local holder = (preview == "offense" or preview == "healing") and Dock:CanEditFloatingOpacity() and Dock.Bars:GetCombatContainer(preview)
    if not holder then
        if actionHandle then actionHandle:Hide() end
        if not preview or InCombatLockdown() or (layoutDrag and not layoutDrag.whole) then StopLayoutDrag(false) end
        return
    end
    if not actionHandle then
        actionHandle = CreateFrame("Frame", nil, Dock.Canvas)
        actionHandle:SetFrameStrata("HIGH")
        actionHandle:EnableMouse(true)
        actionHandle:RegisterForDrag("LeftButton")
        actionHandle:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" then Frames:SetDragHighlight(self, true) end
        end)
        actionHandle:SetScript("OnMouseUp", function(self) Frames:SetDragHighlight(self, false) end)
        actionHandle:SetScript("OnHide", function(self) Frames:SetDragHighlight(self, false) end)
        actionHandle:SetScript("OnDragStart", function(self)
            Frames:SetDragHighlight(self, false)
            Frames:StartLayoutDrag(self, false)
        end)
        actionHandle:SetScript("OnDragStop", function() Frames:FinishLayoutDrag() end)
        Dock.Options:BindLayoutClick(actionHandle, "bar")
    end
    if actionHandle.holder ~= holder then
        actionHandle:ClearAllPoints()
        actionHandle:SetAllPoints(holder)
        actionHandle.holder = holder
    end
    actionHandle:Show()
end

local function StopDrag(save)
    if not moving then return end
    local drag = moving
    moving = nil
    drag.frame:StopMovingOrSizing()
    Frames:SetDragHighlight(drag.frame, false)
    if save and IsPreviewed(drag.entry) then
        local x, y = drag.frame:GetCenter()
        if not isSecret(x) and not isSecret(y) and x and y then
            local key = drag.entry.key
            local offsetX = (settings[key .. "X"] or 0) + x - drag.x
            local offsetY = (settings[key .. "Y"] or 0) + y - drag.y
            Dock:SetSituationalFrame(key, "Position", offsetX, offsetY)
        end
    end
    if settings then Place(drag.frame, drag.entry) end
end

local function Create(entry)
    local frame = CreateFrame("Frame", nil, Dock.Canvas)
    frame:SetSize(180, 32)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetFrameStrata("MEDIUM")
    frame:EnableMouse(false)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and IsPreviewed(entry) and Dock:CanEditFloatingOpacity() then
            Frames:SetDragHighlight(self, true)
        end
    end)
    frame:SetScript("OnMouseUp", function(self) if not moving then Frames:SetDragHighlight(self, false) end end)
    frame:SetScript("OnHide", function(self) Frames:SetDragHighlight(self, false) end)
    frame:SetScript("OnDragStart", function(self)
        if not IsPreviewed(entry) or not Dock:CanEditFloatingOpacity() then return end
        local x, y = self:GetCenter()
        if not isSecret(x) and not isSecret(y) and x and y then
            moving = { frame = self, entry = entry, x = x, y = y }
            Frames:SetDragHighlight(self, true)
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function() StopDrag(true) end)
    Dock.Options:BindLayoutClick(frame, "units", entry.key)
    frame.health = Meter(frame)
    local reactionColors = FACTION_BAR_COLORS
    local color = reactionColors and reactionColors[entry.hostile and 2 or 5]
    if color then
        frame.health:SetStatusBarColor(color.r, color.g, color.b)
    elseif entry.hostile then
        frame.health:SetStatusBarColor(0.76, 0.19, 0.19)
    else
        frame.health:SetStatusBarColor(0.21, 0.58, 0.18)
    end
    frame.power = Meter(frame)
    local portrait = CreateFrame("Frame", nil, frame)
    frame.portrait = portrait
    portrait:SetSize(32, 32)
    portrait:SetFrameLevel(frame.health:GetFrameLevel() + 1)
    frame.face = portrait:CreateTexture(nil, "ARTWORK")
    frame.face:SetPoint("CENTER")
    frame.face:SetSize(28, 28)
    local mask = portrait:CreateMaskTexture()
    mask:SetAtlas("CircleMask")
    mask:SetAllPoints(frame.face)
    frame.face:AddMaskTexture(mask)
    local ring = portrait:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints()
    Dock.Theme.SetTexture(ring, Dock.Theme.PortraitRing)
    frame.nameBar = Meter(frame)
    frame.nameBar:SetValue(1)
    local function Text(parent)
        local text = Dock.Fonts.Text("frames", parent, nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetWordWrap(false)
        return text
    end
    frame.label, frame.heading = Text(frame.health), Text(frame.nameBar)
    frame.hpText, frame.powerText = Text(frame.health), Text(frame.power)
    frame.auras = CreateFrame("Frame", nil, frame)
    frame.auras:SetSize(132, 44)
    frame.auras.icons = {}
    frame:Hide()
    return frame
end

local function Heights(get)
    local title = get("Name") == "above" and 17 or 0
    local resource = get("Resource") and (get("ResourceText") == "none" and 10 or 16) or 0
    return title, resource
end

function Frames:IncludeBounds(profile, role, height, include)
    local factor, _, dy = Dock.Layout.SituationalTransform(profile, role)
    for _, entry in ipairs(self.Entries) do
        local function get(field) return self:Read(profile, entry.key, field) end
        if self:Follows(profile, entry, role) and get("Anchor") == "layout" then
            local scale = get("Scale") * factor / 100
            local title, resource = Heights(get)
            include(height / 2 + dy + (get("Y") - 110) * scale, (title + resource + get("Height")) * scale)
        end
    end
end

local function Orient(frame, entry)
    local function get(field) return Frames:Read(settings, entry.key, field) end
    local mirror, face = get("Mirror"), get("Portrait")
    local side = mirror and "RIGHT" or "LEFT"
    local align = get("Align")
    if align == "auto" then align = side end
    local name, width, height = get("Name"), get("Width"), get("Height")
    local title, resource = Heights(get)
    local body = height + resource
    local diameter = face and math.min(40, body) or 0
    frame:SetSize(width, body + title)
    frame.portrait:ClearAllPoints()
    frame.portrait:SetPoint(side, frame, side, 0, -title / 2)
    frame.portrait:SetShown(face)
    if face then
        frame.portrait:SetSize(diameter, diameter)
        frame.face:SetSize(diameter - 4, diameter - 4)
    end
    local function Row(meter, inset, y, h)
        local shell = meter:GetParent()
        shell:ClearAllPoints()
        shell:SetPoint("TOPLEFT", frame, "TOPLEFT", mirror and 0 or inset, -y)
        shell:SetPoint("TOPRIGHT", frame, "TOPRIGHT", mirror and -inset or 0, -y)
        shell:SetHeight(math.max(1, h))
        shell:SetShown(h > 0)
    end
    local hpInset, powerInset = math.floor(diameter * 0.41), math.floor(diameter * 0.75)
    Row(frame.nameBar, 0, 0, title)
    Row(frame.health, hpInset, title, height)
    Row(frame.power, powerInset, title + height, resource)
    local function Fit(text, parent, inset, alignment, left, right, y)
        local pad = math.max(5, diameter - inset)
        text:ClearAllPoints()
        text:SetPoint("LEFT", parent, "LEFT", (mirror and 5 or pad) + (left or 0), y or 0)
        text:SetPoint("RIGHT", parent, "RIGHT", -(mirror and pad or 5) - (right or 0), y or 0)
        text:SetJustifyH(alignment)
    end
    local stacked, hasValues = name == "stacked", get("HealthText") ~= "none"
    local split = name == "inside" and hasValues
    local nameAlign, healthAlign = get("NameAlign"), get("HealthAlign")
    if nameAlign == "auto" then nameAlign = stacked and "CENTER" or align end
    if healthAlign == "auto" then
        healthAlign = stacked and "CENTER" or (split and (nameAlign == "RIGHT" and "LEFT" or "RIGHT") or align)
    end
    -- For the single-row modes, use disjoint slots even when both texts
    -- request the same alignment. Align each text within its own slot.
    local order = { LEFT = 1, CENTER = 2, RIGHT = 3 }
    local right = order[nameAlign] > order[healthAlign] or (nameAlign == healthAlign and nameAlign == "RIGHT")
    local share = split and math.floor((width - diameter - 6) * (get("HealthText") == "both" and 0.58 or 0.43)) or 0
    local rest = split and width - diameter - 6 - share or 0
    local rowOffset = stacked and hasValues and height * 0.75 / 4 or 0
    Fit(frame.label, frame.health, hpInset, nameAlign, right and share or 0, right and 0 or share, rowOffset)
    Fit(frame.hpText, frame.health, hpInset, healthAlign, right and 0 or rest, right and rest or 0, -rowOffset)
    Fit(frame.powerText, frame.power, powerInset, align)
    Fit(frame.heading, frame.nameBar, diameter, nameAlign)
    frame.label:SetShown(name == "inside" or stacked)
    frame.heading:SetShown(title > 0)
    frame.hpText:SetShown(get("HealthText") ~= "none")
    frame.powerText:SetShown(get("ResourceText") ~= "none")
    frame.auras.mirrored, frame.auras.above = mirror, get("AuraAbove")
    frame.auras:ClearAllPoints()
    frame.auras:SetPoint((frame.auras.above and "BOTTOM" or "TOP") .. side, frame,
        (frame.auras.above and "TOP" or "BOTTOM") .. side, mirror and -4 or 4, frame.auras.above and 4 or -4)
end

local function Value(text, mode, current, maximum, unit, sample, power, powerType)
    if not mode or mode == "none" then return end
    if mode == "both" then
        text:SetFormattedText("%d / %d", current, maximum)
    elseif mode == "current" then
        text:SetText(current)
    elseif sample then
        text:SetText(power and "64%" or "78%")
    elseif power then
        text:SetFormattedText("%.0f%%", UnitPowerPercent(unit, powerType, false, CurveConstants.ScaleTo100))
    else
        text:SetFormattedText("%.0f%%", UnitHealthPercent(unit, false, CurveConstants.ScaleTo100))
    end
end

local function Paint(frame, entry, sample)
    local unit, key = entry.unit, entry.key
    local name = sample or UnitName(unit)
    frame.label:SetText(name)
    frame.heading:SetText(name)
    if settings[key .. "Name"] == "above" then
        local reaction = not sample and entry.hostile and UnitReaction(unit, "player")
        if not isSecret(reaction) and reaction == 4 then frame.nameBar:SetStatusBarColor(0.46, 0.36, 0.08)
        elseif entry.hostile then frame.nameBar:SetStatusBarColor(0.46, 0.10, 0.09)
        else frame.nameBar:SetStatusBarColor(0.08, 0.32, 0.12) end
    end
    if settings[key .. "Portrait"] ~= false then SetPortraitTexture(frame.face, sample and "player" or unit) end
    local hp, maxHP = sample and 780 or UnitHealth(unit), sample and 1000 or UnitHealthMax(unit)
    frame.health:SetMinMaxValues(0, maxHP)
    frame.health:SetValue(hp)
    Value(frame.hpText, settings[key .. "HealthText"], hp, maxHP, unit, sample)
    if settings[key .. "Resource"] == false then return end
    local powerType, token = UnitPowerType(unit)
    local color = not isSecret(token) and PowerBarColor and PowerBarColor[token]
    frame.power:SetStatusBarColor(color and color.r or 0.15, color and color.g or 0.40, color and color.b or 0.67)
    local maximum = sample and 500 or UnitPowerMax(unit)
    local hasPower = isSecret(maximum) or (type(maximum) == "number" and maximum > 0)
    frame.power:SetShown(hasPower)
    if hasPower then
        local current = sample and 320 or UnitPower(unit)
        frame.power:SetMinMaxValues(0, maximum)
        frame.power:SetValue(current)
        Value(frame.powerText, settings[key .. "ResourceText"], current, maximum, unit, sample, true, powerType)
    end
end

local function UseNativeTarget(hidden)
    local target = TargetFrame
    if not target or (target.IsForbidden and target:IsForbidden()) then return end
    local alpha = target:GetAlpha()
    if isSecret(alpha) then return end
    if hidden then
        if nativeAlpha == nil or alpha ~= 0 then nativeAlpha = alpha end
        if alpha ~= 0 then target:SetAlpha(0) end
    elseif nativeAlpha ~= nil then
        if alpha == 0 then target:SetAlpha(nativeAlpha) end
        nativeAlpha = nil
    end
end

function Frames:Refresh()
    if not settings then return end
    RefreshActionHandle()
    local replaceTarget, keepTarget = false, false
    local individual = IndividualPreview()
    for _, entry in ipairs(self.Entries) do
        local frame = frames[entry.key]
        if frame then
            local reaction = not entry.reaction or entry.reaction("player", entry.unit)
            local matches = not isSecret(reaction) and reaction
            local exists = UnitExists(entry.unit)
            local visibility = settings[entry.key .. "Visibility"]
            local role = Role(entry)
            if frame.layoutRole ~= role and not moving then Place(frame, entry) end
            local standalone = visibility == "always" or visibility == "target"
                or (visibility == "combat" and InCombatLockdown())
            local live = not isSecret(exists) and exists and matches
                and (standalone or (role and Dock.Bars:IsCombatVisible(role)))
            local previewed = IsPreviewed(entry)
            local referenced = IsReference(entry)
            local showing = previewed or referenced
            -- Only the paired frames are shown during an individual preview.
            -- Outside preview (including combat) the ordinary live rules win.
            live = live and (not individual or showing)
            local sample = showing and not live and entry.label
            if live or sample then Paint(frame, entry, sample) end
            local enabled = frame.auras.container and (live or showing)
            local mode = enabled and (showing and "preview" or "live") or false
            if frame.auraMode ~= mode then
                ShowAuras(frame.auras, not not enabled, showing)
                frame.auraMode = mode
            end
            frame:EnableMouse(not not previewed)
            frame:SetShown(not not (live or sample))
            if live and entry.unit == "target" and (settings[entry.key .. "Opacity"] or 100) > 0 then
                if settings[entry.key .. "KeepNative"] == true then keepTarget = true
                else replaceTarget = true end
            end
        end
    end
    UseNativeTarget(settings.nativeTargetMode == "hide" or (settings.nativeTargetMode ~= "keep" and replaceTarget and not keepTarget))
end

local function ConfigureFrame(entry)
    local key = entry.key
    local frame = frames[key] or Create(entry)
    frames[key] = frame
    local scale = settings[key .. "Scale"] or 100
    Place(frame, entry)
    Orient(frame, entry)
    frame:SetAlpha((settings[key .. "Opacity"] or 100) / 100)
    frame.auras:SetScale((settings[key .. "AuraScale"] or 100) / scale)
    ConfigureAuras(frame.auras, entry, settings[key .. "ShowBuffs"] == true,
        settings[key .. "ShowDebuffs"] == true)
    frame.auraMode = nil
end

function Frames:Apply(profile)
    StopDrag(false)
    settings = profile
    referenceKey = PreviewReference()
    local wanted = false
    for _, entry in ipairs(self.Entries) do
        if profile[entry.key .. "Visibility"] ~= "off" or IsReference(entry) then
            ConfigureFrame(entry)
            wanted = true
        elseif frames[entry.key] then
            ConfigureAuras(frames[entry.key].auras, entry, false)
        end
    end
    events:UnregisterAllEvents()
    if wanted or profile.nativeTargetMode == "hide" then
        events:RegisterEvent("PLAYER_TARGET_CHANGED")
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
    end
    if wanted then
        for _, event in ipairs({"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
            "UNIT_NAME_UPDATE", "UNIT_PORTRAIT_UPDATE", "UNIT_FACTION"}) do
            events:RegisterUnitEvent(event, "player", "target")
        end
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    self:Refresh()
end

function Frames:SetPreview(role)
    StopLayoutDrag(false)
    StopDrag(false)
    local previousReference = referenceKey
    preview = role
    referenceKey = PreviewReference()
    if settings then
        for _, entry in ipairs(self.Entries) do
            if IsReference(entry) then
                -- A disabled counterpart may have no frame yet. Construct it
                -- using its saved appearance without changing its visibility.
                ConfigureFrame(entry)
            elseif entry.key == previousReference and settings[entry.key .. "Visibility"] == "off"
                and frames[entry.key] then
                ConfigureAuras(frames[entry.key].auras, entry, false)
                frames[entry.key].auraMode = nil
            end
        end
    end
    self:Refresh()
end

function Frames:DiagnoseAuras(report)
    local frame = frames.situationalEnemy
    if not frame or not frame:IsShown() then return report("Enemy frame hidden.") end
    if not frame.auraMode then return report("Enemy aura strip disabled.") end
    local container = frame.auras.container
    report("Enemy auras: " .. frame.auraMode .. ", native container visible: " .. tostring(container:IsVisible()))
end

function Frames:Relinquish()
    StopDrag(false)
    settings, preview, referenceKey = nil, nil, nil
    RefreshActionHandle()
    events:UnregisterAllEvents()
    for _, frame in pairs(frames) do
        frame.auraMode = nil
        if frame.auras.container then frame.auras.container:SetEnabled(false) end
        frame:Hide()
    end
    UseNativeTarget(false)
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then StopDrag(false) end
    Frames:Refresh()
end)
