local _, Dock = ...
local Feedback = {}
Dock.HealthFeedback = Feedback

local states = setmetatable({}, { __mode = "k" })
local brokenOwners = setmetatable({}, { __mode = "k" })
local secret = issecretvalue or function() return false end
local white = "Interface\\Buttons\\WHITE8X8"
local capability

local function readableNumber(value)
    return not secret(value) and type(value) == "number"
end

local function NewCalculator()
    local c = CreateUnitHealPredictionCalculator()
    local e = Enum
    c:SetMaximumHealthMode(e.UnitMaximumHealthMode.Default)
    c:SetIncomingHealClampMode(e.UnitIncomingHealClampMode.MissingHealth)
    c:SetIncomingHealOverflowPercent(1)
    c:SetDamageAbsorbClampMode(e.UnitDamageAbsorbClampMode.MissingHealth)
    c:SetHealAbsorbClampMode(e.UnitHealAbsorbClampMode.CurrentHealth)
    c:SetHealAbsorbMode(e.UnitHealAbsorbMode.ReducedByIncomingHeals)
    assert(type(c.GetIncomingHeals) == "function" and type(c.GetDamageAbsorbs) == "function"
        and type(c.GetHealAbsorbs) == "function" and type(c.GetMaximumHealth) == "function")
    return c
end

function Feedback:Supported(tempLoss)
    if capability == nil then
        capability = type(CreateUnitHealPredictionCalculator) == "function"
            and type(UnitGetDetailedHealPrediction) == "function"
            and pcall(NewCalculator)
    end
    if not capability then return false end
    return not tempLoss or (type(GetUnitTotalModifiedMaxHealthPercent) == "function"
        and (type(GetCVarBool) == "function" or (C_CVar and type(C_CVar.GetCVarBool) == "function"))) == true
end

local function Segment(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:EnableMouse(false)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:SetStatusBarTexture(white)
    return bar
end

local function Glow(parent)
    local glow = parent:CreateTexture(nil, "OVERLAY", nil, 4)
    glow:SetTexture(white)
    glow:SetAlpha(0)
    assert(type(glow.SetAlphaFromBoolean) == "function")
    return glow
end

local function IsSafeVisual(frame)
    if frame.IsForbidden and frame:IsForbidden() then return false end
    if frame.IsProtected then
        local protected = frame:IsProtected()
        if secret(protected) or protected then return false end
    end
    return true
end

local function NewState(owner, bar)
    local root = CreateFrame("Frame", nil, bar)
    root:SetAllPoints(bar)
    root:EnableMouse(false)
    root:SetClipsChildren(true)
    root:Hide()
    local state = { bar = bar, root = root, calc = NewCalculator(), labels = {} }
    state.healSelf = Segment(root)
    state.healOther = Segment(root)
    state.shield = Segment(root)
    state.blocked = Segment(root)
    state.capacity = Segment(root)
    state.shieldGlow = Glow(root)
    state.blockedGlow = Glow(root)
    state.segments = { state.healSelf, state.healOther, state.shield, state.blocked, state.capacity }
    state.labelHost = CreateFrame("Frame", nil, bar)
    state.labelHost:SetAllPoints(bar)
    state.labelHost:EnableMouse(false)
    states[owner] = state
    return state
end

local function RestoreLabels(state)
    for label, parent in pairs(state.labels) do
        if label:GetParent() == state.labelHost then label:SetParent(parent) end
    end
    state.labels = {}
end

local function SetPalette(state, modern)
    local texture = modern and white or Dock.Theme and Dock.Theme.ResourceFill or white
    for _, bar in ipairs(state.segments) do
        -- Set the existing texture, not a fresh StatusBarTexture that would lose its mask.
        bar:GetStatusBarTexture():SetTexture(texture)
    end
    -- Distinct but subdued fills remain legible behind user-selected white
    -- text even when their outline is disabled; only the narrow glow is bright.
    state.healSelf:SetStatusBarColor(.25, .60, .34, .80)
    state.healOther:SetStatusBarColor(.45, .67, .42, .73)
    state.shield:SetStatusBarColor(.39, .61, .78, .76)
    state.blocked:SetStatusBarColor(.28, .06, .14, .81)
    state.capacity:SetStatusBarColor(.43, .39, .39, .9)
    state.shieldGlow:SetVertexColor(.84, .93, 1, .85)
    state.blockedGlow:SetVertexColor(.78, .20, .31, .85)
end

local function ApplyMask(state, mask)
    if state.mask == mask then return end
    for _, bar in ipairs(state.segments) do
        local texture = bar:GetStatusBarTexture()
        if state.mask then texture:RemoveMaskTexture(state.mask) end
        if mask then texture:AddMaskTexture(mask) end
    end
    for _, glow in ipairs({ state.shieldGlow, state.blockedGlow }) do
        if state.mask then glow:RemoveMaskTexture(state.mask) end
        if mask then glow:AddMaskTexture(mask) end
    end
    state.mask = mask
end

local function Place(state, vertical)
    local root, bar = state.root, state.bar
    local w, h = bar:GetSize()
    assert(readableNumber(w) and readableNumber(h) and w > 0 and h > 0)
    local level = bar:GetFrameLevel()
    root:SetFrameLevel(level + 1)
    -- All appended fill segments have the original bar's value range and size.
    -- The clips and anchors are static relative references. Lua never measures
    -- a restricted fill texture, subtracts two health values, or derives its position.
    local edge, far = vertical and "BOTTOM" or "LEFT", vertical and "TOP" or "RIGHT"
    local previous = bar:GetStatusBarTexture()
    for _, segment in ipairs({ state.healSelf, state.healOther, state.shield }) do
        segment:ClearAllPoints()
        segment:SetPoint(edge, previous, far)
        segment:SetSize(w, h)
        segment:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
        segment:SetReverseFill(false)
        segment:SetFrameLevel(level + 1)
        previous = segment:GetStatusBarTexture()
    end
    local blocked = state.blocked
    blocked:ClearAllPoints()
    blocked:SetPoint(far, bar:GetStatusBarTexture(), far)
    blocked:SetSize(w, h)
    blocked:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    blocked:SetReverseFill(true)
    blocked:SetFrameLevel(level + 1)

    local capacity = state.capacity
    capacity:ClearAllPoints()
    capacity:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    capacity:SetReverseFill(true)
    -- Capacity loss describes missing *maximum* HP, not missing current HP.
    -- Keep a separate inner rail instead of resizing or changing the meter denominator.
    if vertical then
        capacity:SetPoint("TOPRIGHT", root, "TOPRIGHT")
        capacity:SetSize(math.min(3, w / 4), h)
    else
        capacity:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT")
        capacity:SetSize(w, math.min(3, h / 4))
    end
    capacity:SetFrameLevel(level + 1)

    for _, entry in ipairs({ { state.shieldGlow, far }, { state.blockedGlow, edge } }) do
        local glow, point = entry[1], entry[2]
        glow:ClearAllPoints()
        glow:SetPoint(point, root, point)
        if vertical then glow:SetSize(w, math.min(2, h / 3))
        else glow:SetSize(math.min(2, w / 3), h) end
    end
    state.labelHost:SetFrameLevel(level + 2)
end

local function ClearState(s)
    for _, bar in ipairs(s.segments) do
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
    end
    s.shieldGlow:SetAlpha(0)
    s.blockedGlow:SetAlpha(0)
    s.root:SetAlpha(0)
end

function Feedback:Clear(owner)
    local s = states[owner]
    if not s then return end
    -- A renderer failure must not leave stale information on a later unit.
    -- Clear alpha on the unprotected container even if a widget is unavailable;
    -- do not alter protected visibility or anchoring during live updates.
    pcall(s.root.SetAlpha, s.root, 0)
    pcall(ClearState, s)
end

function Feedback:Detach(owner)
    local s = states[owner]
    if not s then return end
    self:Clear(owner)
    s.attached = false
    if not InCombatLockdown or not InCombatLockdown() then
        s.root:Hide()
        RestoreLabels(s)
    end
end

function Feedback:Attach(owner, bar, mask, vertical, modern, tempLoss, labels)
    if not owner or not bar or brokenOwners[owner] or not self:Supported(tempLoss) then return false end
    if InCombatLockdown and InCombatLockdown() then
        local s = states[owner]
        return s and s.attached and s.bar == bar and true or false
    end
    local s = states[owner]
    local ok = pcall(function()
        if s and s.bar ~= bar then
            Feedback:Detach(owner)
            s = nil
        end
        if not s then
            -- A failed widget construction cannot be retried indefinitely,
            -- otherwise a missing restricted-value visual API leaks hidden roots.
            brokenOwners[owner] = true
            s = NewState(owner, bar)
            brokenOwners[owner] = nil
        end
        s.attached = false
        s.tempLoss = tempLoss == true
        SetPalette(s, modern)
        ApplyMask(s, mask)
        Place(s, vertical == true)
        -- Requiring unprotected overlays after their final anchoring avoids
        -- relying on addon code manipulating protected controls during combat.
        assert(IsSafeVisual(s.root) and IsSafeVisual(s.labelHost))
        for _, segment in ipairs(s.segments) do assert(IsSafeVisual(segment)) end
        RestoreLabels(s)
        for _, label in ipairs(labels or {}) do
            if label and label:GetParent() == bar then
                s.labels[label] = bar
                label:SetParent(s.labelHost)
            end
        end
        ClearState(s)
        s.root:Show()
        s.attached = true
    end)
    if not ok then
        self:Clear(owner)
        if s then s.attached = false; pcall(RestoreLabels, s) end
        return false
    end
    return true
end

local function CapacityEnabled()
    local getter = C_CVar and C_CVar.GetCVarBool or GetCVarBool
    local value = getter and getter("showTempMaxHealthLoss")
    return not secret(value) and value == true
end

local function Draw(s, maximum, mine, others, shield, shieldClamped, blocked, blockedClamped, loss)
    -- All values (including zero-clamped values and the overflow flags) are
    -- consumed by widgets that permit restricted values on Forever.
    if not secret(maximum) and (type(maximum) ~= "number" or maximum <= 0) then
        ClearState(s)
        return false
    end
    local function SetSegment(bar, value)
        if not secret(value) and type(value) ~= "number" then error("Health feedback unavailable") end
        bar:SetMinMaxValues(0, maximum)
        bar:SetValue(value)
    end
    SetSegment(s.healSelf, mine)
    SetSegment(s.healOther, others)
    SetSegment(s.shield, shield)
    SetSegment(s.blocked, blocked)
    if not secret(shieldClamped) and type(shieldClamped) ~= "boolean" then error("Shield overflow unavailable") end
    if not secret(blockedClamped) and type(blockedClamped) ~= "boolean" then error("Heal absorb overflow unavailable") end
    if not secret(loss) and type(loss) ~= "number" then error("Maximum health feedback unavailable") end
    s.shieldGlow:SetAlphaFromBoolean(shieldClamped, 1, 0)
    s.blockedGlow:SetAlphaFromBoolean(blockedClamped, 1, 0)
    s.capacity:SetValue(loss)
    s.root:SetAlpha(1)
    return true
end

function Feedback:Update(owner, unit, sample)
    local s = states[owner]
    if not s or not s.attached then return false end
    local ok, ready = pcall(function()
        if sample then
            -- Preview-specific public data. The miniature and regular previews
            -- use different sample HP ranges; take the configured bar maximum.
            local _, maximum = s.bar:GetMinMaxValues()
            if not readableNumber(maximum) or maximum <= 0 then return false end
            return Draw(s, maximum, maximum * .07, maximum * .04, maximum * .11, false,
                0, false, s.tempLoss and CapacityEnabled() and .07 or 0)
        end
        UnitGetDetailedHealPrediction(unit, "player", s.calc)
        local maximum = s.calc:GetMaximumHealth()
        local _, mine, others = s.calc:GetIncomingHeals()
        local shield, shieldClamped = s.calc:GetDamageAbsorbs()
        local blocked, blockedClamped = s.calc:GetHealAbsorbs()
        local loss = 0
        if s.tempLoss and CapacityEnabled() then loss = GetUnitTotalModifiedMaxHealthPercent(unit) end
        return Draw(s, maximum, mine, others, shield, shieldClamped, blocked, blockedClamped, loss)
    end)
    if not ok or not ready then
        self:Clear(owner)
        return false
    end
    return true
end

