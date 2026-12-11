local _, Dock = ...
local Frames = {}
Dock.SituationalFrames = Frames

Frames.Entries = {
    { key = "situationalPlayer", label = "Player", role = "offense", unit = "player", offset = -185 },
    { key = "situationalEnemy", label = "Enemy target", role = "offense", unit = "target", offset = 185, reaction = UnitCanAttack, hostile = true },
    { key = "situationalFriendly", label = "Friendly target", role = "healing", unit = "target", offset = 185, reaction = UnitIsFriend },
}

local frames, settings, preview, nativeAlpha = {}
local moving
local outlines = {}
local actionHandle, layoutDrag
local events = CreateFrame("Frame")
local isSecret = issecretvalue or function() return false end
local canAccessTable = canaccesstable or function() return true end
local auraFilters = { "HELPFUL", "HARMFUL" }
local previewIcons = { 135987, 136243 }
local iconsPerRow = 6
local auraScanLimit = 40

local function PaintAuraIcon(strip, index, texture)
    local icon = strip.icons[index]
    if not icon then
        icon = strip:CreateTexture(nil, "ARTWORK")
        icon:SetSize(20, 20)
        icon:SetPoint("TOPLEFT", strip, "TOPLEFT", ((index - 1) % iconsPerRow) * 22,
            -math.floor((index - 1) / iconsPerRow) * 22)
        strip.icons[index] = icon
    end
    icon:SetTexture(texture)
    icon:Show()
end

local function RefreshAuras(frame, unit, sample)
    local strip, shown = frame.auras, 0
    if sample then
        for index, texture in ipairs(previewIcons) do
            PaintAuraIcon(strip, index, texture)
            shown = index
        end
    elseif C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
        and not (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) then
        local isRestricted = C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret
        for _, filter in ipairs(auraFilters) do
            local count = 0
            for index = 1, auraScanLimit do
                if not (isRestricted and isRestricted(unit, index, filter)) then
                    local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
                    if not ok then break end
                    if not isSecret(aura) then
                        if aura == nil then break end
                        if type(aura) == "table" and canAccessTable(aura) then
                            count, shown = count + 1, shown + 1
                            PaintAuraIcon(strip, shown, aura.icon)
                            if count >= iconsPerRow then break end
                        end
                    end
                end
            end
        end
    end
    for index = shown + 1, #strip.icons do strip.icons[index]:Hide() end
end

local function Meter(frame, left, top, right, bottom)
    local shell = CreateFrame("Frame", nil, frame)
    shell:SetPoint("TOPLEFT", left, top)
    shell:SetPoint("BOTTOMRIGHT", right, bottom)
    Dock.Theme.Backdrop(shell, "meter")
    local meter = CreateFrame("StatusBar", nil, shell)
    meter:SetPoint("TOPLEFT", 2, -2)
    meter:SetPoint("BOTTOMRIGHT", -2, 2)
    meter:SetStatusBarTexture(Dock.Theme.ResourceFill)
    meter:SetMinMaxValues(0, 1)
    return meter
end

local function Place(frame, entry)
    local key = entry.key
    local factor, groupX, groupY = Dock.Layout.SituationalTransform(settings, entry.role)
    local scale = (settings[key .. "Scale"] or 100) / 100
    frame:SetScale(scale * factor)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", Dock.Canvas, "CENTER", entry.offset + (settings[key .. "X"] or 0) + groupX / (scale * factor),
        -110 + (settings[key .. "Y"] or 0) + groupY / (scale * factor))
end

local function IsPreviewed(entry)
    return settings and settings[entry.key] == true and preview == entry.role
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
    local holder = preview and Dock:CanEditFloatingOpacity() and Dock.Bars:GetCombatContainer(preview)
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
    frame.health = Meter(frame, 13, 0, 0, 10)
    local reactionColors = FACTION_BAR_COLORS
    local color = reactionColors and reactionColors[entry.hostile and 2 or 5]
    if color then
        frame.health:SetStatusBarColor(color.r, color.g, color.b)
    elseif entry.hostile then
        frame.health:SetStatusBarColor(0.76, 0.19, 0.19)
    else
        frame.health:SetStatusBarColor(0.21, 0.58, 0.18)
    end
    frame.power = Meter(frame, 24, -22, 0, 0)
    local portrait = CreateFrame("Frame", nil, frame)
    portrait:SetPoint("LEFT")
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
    frame.label = frame.health:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.label:SetPoint("LEFT", 19, 0)
    frame.label:SetPoint("RIGHT", -5, 0)
    frame.label:SetJustifyH("LEFT")
    frame.label:SetWordWrap(false)
    frame.auras = CreateFrame("Frame", nil, frame)
    frame.auras:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 4, -4)
    frame.auras:SetSize(132, 44)
    frame.auras.icons = {}
    frame:Hide()
    return frame
end

local function Paint(frame, unit, sample)
    frame.label:SetText(sample or UnitName(unit))
    SetPortraitTexture(frame.face, sample and "player" or unit)
    frame.health:SetMinMaxValues(0, sample and 1 or UnitHealthMax(unit))
    frame.health:SetValue(sample and 0.78 or UnitHealth(unit))
    local _, token = UnitPowerType(unit)
    local color = not isSecret(token) and PowerBarColor and PowerBarColor[token]
    frame.power:SetStatusBarColor(color and color.r or 0.15, color and color.g or 0.40, color and color.b or 0.67)
    local maximum = sample and 1 or UnitPowerMax(unit)
    local hasPower = isSecret(maximum) or (type(maximum) == "number" and maximum > 0)
    frame.power:SetShown(hasPower)
    if hasPower then
        frame.power:SetMinMaxValues(0, maximum)
        frame.power:SetValue(sample and 0.64 or UnitPower(unit))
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

function Frames:Refresh(refreshAuras)
    if not settings then return end
    RefreshActionHandle()
    local replaceTarget, keepTarget = false, false
    for _, entry in ipairs(self.Entries) do
        local frame = frames[entry.key]
        if frame then
            local reaction = not entry.reaction or entry.reaction("player", entry.unit)
            local matches = not isSecret(reaction) and reaction
            local exists = UnitExists(entry.unit)
            local live = settings[entry.key] == true and not isSecret(exists) and exists and matches
                and Dock.Bars:IsCombatVisible(entry.role)
            local previewed = IsPreviewed(entry)
            local sample = previewed and not live and entry.label
            if live or sample then Paint(frame, entry.unit, sample) end
            local auraMode = settings[entry.key .. "ShowAuras"] == true and (sample or (live and entry.unit))
            if auraMode and (refreshAuras or frame.auraMode ~= auraMode) then RefreshAuras(frame, entry.unit, sample) end
            frame.auraMode = auraMode
            frame.auras:SetShown(not not auraMode)
            frame:EnableMouse(not not previewed)
            frame:SetShown(not not (live or sample))
            if live and entry.unit == "target" then
                if settings[entry.key .. "KeepNative"] == true then keepTarget = true
                else replaceTarget = true end
            end
        end
    end
    UseNativeTarget(replaceTarget and not keepTarget)
end

function Frames:Apply(profile)
    StopDrag(false)
    settings = profile
    local wanted = false
    local wantsAuras = false
    for _, entry in ipairs(self.Entries) do
        if profile[entry.key] == true then
            local frame = frames[entry.key] or Create(entry)
            frames[entry.key] = frame
            local scale = profile[entry.key .. "Scale"] or 100
            Place(frame, entry)
            frame.auras:SetScale((profile[entry.key .. "AuraScale"] or 100) / scale)
            wantsAuras = wantsAuras or profile[entry.key .. "ShowAuras"] == true
            wanted = true
        end
    end
    if wanted then
        events:RegisterEvent("PLAYER_TARGET_CHANGED")
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
        for _, event in ipairs({"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
            "UNIT_NAME_UPDATE", "UNIT_PORTRAIT_UPDATE", "UNIT_FACTION"}) do
            events:RegisterUnitEvent(event, "player", "target")
        end
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        if wantsAuras then events:RegisterUnitEvent("UNIT_AURA", "player", "target")
        else events:UnregisterEvent("UNIT_AURA") end
    else
        events:UnregisterAllEvents()
    end
    self:Refresh(true)
end

function Frames:SetPreview(role)
    StopLayoutDrag(false)
    StopDrag(false)
    preview = role
    self:Refresh(true)
end

function Frames:Relinquish()
    StopDrag(false)
    settings, preview = nil, nil
    RefreshActionHandle()
    events:UnregisterAllEvents()
    for _, frame in pairs(frames) do
        frame.auraMode = nil
        frame:Hide()
    end
    UseNativeTarget(false)
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then StopDrag(false) end
    Frames:Refresh(event == "UNIT_AURA" or event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_ENTERING_WORLD")
end)
