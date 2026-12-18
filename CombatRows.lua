local _, Dock = ...

local CombatRows = {}
Dock.CombatRows = CombatRows
local root, registered, battleCondition
local anchors = {}
local revealStrip
local timing
local leftAt, lastUpdate
local travelProgress, travelAmount = 0, 0

CombatRows.HoverTimings = {
    { key = "reveal", label = "Reveal duration", default = 0, step = 0.05, max = 3 },
    { key = "hold", label = "Stay open after hover", default = 1, step = 0.25, max = 30 },
    { key = "tuck", label = "Tuck duration", default = 0.25, step = 0.05, max = 3 },
}

local function NormalizeTiming(seconds, field)
    if type(seconds) ~= "number" or seconds ~= seconds then return field.default end
    local units = math.floor(math.max(0, math.min(field.max, seconds)) / field.step + 0.5)
    return units * field.step
end

function CombatRows:Init(settings)
    timing = type(settings.centerHoverTiming) == "table" and settings.centerHoverTiming or {}
    settings.centerHoverTiming = timing
    for _, field in ipairs(self.HoverTimings) do
        timing[field.key] = NormalizeTiming(timing[field.key], field)
    end
end

function CombatRows:AdjustHoverTiming(field, step)
    timing[field.key] = NormalizeTiming(timing[field.key] + field.step * step, field)
end

local function ResetTravelMotion()
    leftAt, lastUpdate = nil, nil
    travelProgress, travelAmount = 0, 0
end

-- Live buttons stay attached to their holders. Only these preconfigured offsets
-- and the holders' secure visibility drivers change when combat begins or ends.
local function OffsetAnchor(index, shift, travel)
    if shift == 0 and travel == 0 then return nil end
    if not root then
        root = CreateFrame("Frame", "ForeverDockRowLayout", Dock.Canvas, "SecureHandlerStateTemplate")
        root:SetSize(1, 1)
        root:SetPoint("BOTTOMLEFT", Dock.Canvas, "BOTTOMLEFT")
        root:SetAttribute("_onstate-layout", [[
            for i = 1, 5 do
                local anchor = self:GetFrameRef("anchor" .. i)
                if anchor then
                    local y = newstate == "combat" and self:GetAttribute("shift" .. i)
                        or newstate == "travel" and self:GetAttribute("travel" .. i) or 0
                    anchor:ClearAllPoints()
                    anchor:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, y)
                end
            end
        ]])
    end
    local anchor = anchors[index]
    if not anchor then
        anchor = CreateFrame("Frame", nil, root, "SecureHandlerBaseTemplate")
        anchor:SetSize(1, 1)
        anchor:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
        anchors[index] = anchor
        root:SetFrameRef("anchor" .. index, anchor)
    end
    if PixelUtil and PixelUtil.GetNearestPixelSize then
        travel = PixelUtil.GetNearestPixelSize(travel, Dock.Canvas:GetEffectiveScale())
        shift = PixelUtil.GetNearestPixelSize(shift, Dock.Canvas:GetEffectiveScale())
    end
    root:SetAttribute("shift" .. index, shift)
    root:SetAttribute("travel" .. index, travel)
    local state = root:GetAttribute("state-layout")
    anchor:ClearAllPoints()
    anchor:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, state == "combat" and shift or state == "travel" and travel or 0)
    return anchor
end

local currentLayout
-- Only the existing secure row driver moves these anchors during combat.
function CombatRows:Attachment(settings, role, mode)
    local layout = currentLayout
    if not layout or mode == "fixed" then return Dock.Canvas, 0 end
    if mode ~= "dock" then
        if not role then return Dock.Canvas, 0 end
        if settings[role .. "FollowDock"] == false then return Dock.Canvas, settings[role .. "FixedDelta"] or 0 end
        local rect = layout.bars[Dock.Layout.GetFloatingSource(settings, role)]
        if rect and rect.followDelta then return rect.rowAnchor or Dock.Canvas, rect.followDelta end
    end
    return layout.upperDeck.rowAnchor or Dock.Canvas, layout.dockDelta
end

function CombatRows:CurrentDelta(settings, role)
    local _, base = self:Attachment(settings, role)
    if not currentLayout or settings[role .. "FollowDock"] == false then return base end
    local rect = currentLayout.bars[Dock.Layout.GetFloatingSource(settings, role)]
    local source = rect and rect.followDelta and rect or currentLayout.upperDeck
    return base + self:GetOffsets(source, self:GetState())
end

function CombatRows:Relinquish()
    currentLayout = nil
    ResetTravelMotion()
    battleCondition, revealStrip = nil, nil
    if registered then
        UnregisterStateDriver(root, "layout")
        root:SetAttribute("state-layout", "normal")
        registered = false
    end
    return true
end

function CombatRows:Prepare(layout, settings)
    if layout.actions.travelGrowth == 0 and layout.actions.combatGrowth == 0 and layout.upperRowShift == 0 then
        self:Relinquish()
        currentLayout = layout
        return
    end
    currentLayout = layout
    local shift = layout.actions.combatGrowth
    local shoulder = OffsetAnchor(1, shift, layout.actions.travelGrowth)
    layout.actions.trayTopAnchor = shoulder
    for _, key in ipairs({ "upperDeck", "portrait", "health", "honor", "mana", "cast", "auras", "wideClassControls", "hunterPet", "activeTotems",
        "menu", "options", "warhorse", "bags" }) do
        local rect = layout[key]
        rect.rowAnchor, rect.combatShift, rect.travelShift = shoulder, shift, layout.actions.travelGrowth
    end
    local upper = OffsetAnchor(2, layout.upperRowShift, layout.travelUpperShift)
    for _, key in ipairs({ "topLeft", "topRight" }) do
        local rect = layout.bars[Dock.Layout.GetDockedBar(settings, key).bar]
        if rect then rect.rowAnchor, rect.combatShift, rect.travelShift = upper, layout.upperRowShift, layout.travelUpperShift end
    end
    local lower = OffsetAnchor(5, 0, layout.travelLowerShift)
    for _, key in ipairs({ "bottomLeft", "bottomRight" }) do
        local rect = layout.bars[Dock.Layout.GetDockedBar(settings, key).bar]
        if rect then rect.rowAnchor, rect.travelShift = lower, layout.travelLowerShift end
    end
    for index, role in ipairs({ "offense", "healing" }) do
        if Dock.Layout.RoleEnabled(settings, role) then
            local rect = layout.bars[Dock.Layout.GetFloatingSource(settings, role)]
            rect.rowAnchor = OffsetAnchor(index + 2, rect.combatShift, rect.travelShift)
        end
    end
    ResetTravelMotion()
    revealStrip = layout.actions.travelGrowth ~= 0 and layout.xp or nil
    battleCondition = layout.battleCondition
    self:SetTravel(layout.actions.travelGrowth ~= 0)
end

function CombatRows:SetTravel(tucked)
    if not root or not battleCondition or InCombatLockdown() then return end
    local rule = battleCondition .. (tucked and " combat; travel" or " combat; normal")
    if registered == rule then return end
    RegisterStateDriver(root, "layout", rule)
    root:SetAttribute("state-layout", SecureCmdOptionParse(rule))
    registered = rule
end

function CombatRows:GetState()
    return registered and root:GetAttribute("state-layout") or "normal"
end

-- Between secure layout changes, interpolate the same anchors out of combat.
local function PositionTravel(progress)
    travelProgress = progress
    local amount = progress * progress * (3 - 2 * progress)
    if travelAmount == amount then return end
    travelAmount = amount
    for index, anchor in pairs(anchors) do
        local shift = root:GetAttribute("travel" .. index) * amount
        anchor:ClearAllPoints()
        anchor:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, shift)
    end
end

function CombatRows:UpdateHover(x, y, overDock, hoveringBattleRows)
    if not registered or not revealStrip then return end
    local state = self:GetState()
    local overStrip = x >= revealStrip.x and x < revealStrip.x + revealStrip.width
        and y >= 0 and y < revealStrip.y + revealStrip.height
    if InCombatLockdown() or state == "combat" then
        -- The secure driver owns all positions during battle.
        ResetTravelMotion()
        if not InCombatLockdown() then self:SetTravel(not (overStrip or hoveringBattleRows)) end
        return
    end

    local now = GetTime()
    local previous = lastUpdate or now
    lastUpdate = now
    if state == "travel" then
        if not overStrip then return end
        self:SetTravel(false)
        if timing.reveal == 0 then return end
        PositionTravel(1)
        previous = now
    end

    if overStrip or (overDock and (not leftAt or travelProgress == 0)) then
        if leftAt and now >= leftAt + timing.hold then previous = now end
        leftAt = nil
    else
        leftAt = leftAt or now
    end

    local tuckAt = leftAt and leftAt + timing.hold
    if tuckAt and now >= tuckAt then
        local elapsed = now - math.max(previous, tuckAt)
        local nextProgress = timing.tuck == 0 and 1 or travelProgress + elapsed / timing.tuck
        if nextProgress >= 1 then
            self:SetTravel(true)
            ResetTravelMotion()
        else
            PositionTravel(nextProgress)
        end
    elseif travelProgress > 0 then
        local nextProgress = timing.reveal == 0 and 0 or travelProgress - (now - previous) / timing.reveal
        PositionTravel(math.max(0, nextProgress))
    end
end

function CombatRows:GetOffsets(rect, state)
    if state == "combat" then return rect.combatShift or 0, rect.combatGrowth or 0 end
    local amount = state == "travel" and 1 or travelAmount
    return (rect.travelShift or 0) * amount, (rect.travelGrowth or 0) * amount
end
