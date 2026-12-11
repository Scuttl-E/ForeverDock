local _, Dock = ...

local Status = {}
Dock.NativeStatus = Status
local containers, active = {}, false
local honorPlate
local isSecret = issecretvalue or function() return false end

local function RefreshHonorPlate()
    if not honorPlate then return end
    local source
    for _, state in pairs(containers) do
        if state.honor and state.container:IsShown() then source = state.honor; break end
    end
    honorPlate:SetShown(source ~= nil)
    if not source then return end
    local value, maximum
    if UnitHonor and UnitHonorMax then
        value, maximum = UnitHonor("player"), UnitHonorMax("player")
    end
    if type(value) == "number" and type(maximum) == "number" and (isSecret(maximum) or maximum > 0) then
        honorPlate.meter:SetMinMaxValues(0, maximum)
        honorPlate.meter:SetValue(value)
        honorPlate.label:SetFormattedText("%s %d / %d", HONOR or "Honor", value, maximum)
    else
        honorPlate.meter:SetMinMaxValues(0, 1)
        honorPlate.meter:SetValue(0)
        honorPlate.label:SetText(HONOR or "Honor")
    end
end

-- Leave the XP frame visible to Blizzard. Its StatusBar must finish its gain
-- animation before the manager will switch to reputation. The 16001 template
-- anchors its fill, rested tick, text and animation art to this one frame.
local function IsParked(points)
    if not points or #points ~= 1 then return false end
    local point, owner, edge, x, y = unpack(points[1], 1, 5)
    return point == "TOPRIGHT" and owner == UIParent and edge == "BOTTOMLEFT"
        and math.abs(x + 64) < 0.001 and math.abs(y + 64) < 0.001
end

local function ParkBar(state, xp)
    local points = Dock.ReadNativePoints(xp)
    if not points then return false end
    if IsParked(points) then return true end
    state.points[xp] = points
    xp:ClearAllPoints()
    -- The rightmost edge is left of the screen at every width and UI scale.
    xp:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -64, -64)
    return true
end

local function ParkTrim(state, region)
    if region and region:GetParent() == state.container then
        state.parked[region] = true
        region:SetParent(state.trim)
    end
end

local function RestoreBar(state, bar)
    local points = state.points[bar]
    if not points then return end
    local current = Dock.ReadNativePoints(bar)
    if not current or IsParked(current) then
        bar:ClearAllPoints()
        for _, point in ipairs(points) do bar:SetPoint(unpack(point, 1, 5)) end
    end
    state.points[bar] = nil
end

local function Restore(state)
    if state.honor and state.honorAlpha ~= nil then state.honor:SetAlpha(state.honorAlpha) end
    for bar in pairs(state.points) do RestoreBar(state, bar) end
    state.honor, state.honorAlpha = nil, nil
    for region in pairs(state.parked) do
        if region:GetParent() == state.trim then region:SetParent(state.container) end
        state.parked[region] = nil
    end
    state.trim:Show()
end

local function Refresh(container)
    if not active then return end
    local state = containers[container]
    local current = container:GetShownBar()
    local index = current and current.barIndex
    if isSecret(index) then return end
    local isXP = index == StatusTrackingBarInfo.BarsEnum.Experience
    local xp = container.bars and container.bars[StatusTrackingBarInfo.BarsEnum.Experience]
    if not xp and isXP then xp = current end
    if xp then ParkBar(state, xp) end
    local honor = StatusTrackingBarInfo.BarsEnum.Honor
    local nextHonor = honorPlate and honor ~= nil and index == honor and current or nil
    if state.honor and state.honor ~= nextHonor then
        if state.honorAlpha ~= nil then state.honor:SetAlpha(state.honorAlpha) end
        RestoreBar(state, state.honor)
        state.honor, state.honorAlpha = nil, nil
    end
    if nextHonor and ParkBar(state, nextHonor) then
        if state.honor ~= nextHonor then
            local alpha = nextHonor:GetAlpha()
            if not isSecret(alpha) then
                state.honorAlpha = alpha
                nextHonor:SetAlpha(0)
            end
        end
        state.honor = nextHonor
    end
    RefreshHonorPlate()

    -- The border and pooled tick marks belong to the container. Switch their
    -- shared parent's visibility when Blizzard changes the type on display.
    ParkTrim(state, container.BarFrameTexture)
    local pool = container.HorizontalDividersPool
    if pool then
        for divider in pool:EnumerateActive() do ParkTrim(state, divider) end
    end
    local showTrim = not (isXP or state.honor)
    if state.trim:IsShown() ~= showTrim then state.trim:SetShown(showTrim) end
end

local function TrimHolder(container)
    local frame = CreateFrame("Frame", nil, container)
    frame:EnableMouse(false)
    frame:SetAllPoints(container)
    frame:SetFrameLevel(container:GetFrameLevel())
    return frame
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", RefreshHonorPlate)

function Status:Apply(plate)
    local manager = StatusTrackingBarManager
    if not manager or not manager.barContainers or not StatusTrackingBarInfo then return false end
    honorPlate = plate
    if honorPlate then events:RegisterEvent("HONOR_XP_UPDATE") end
    active = true
    for _, container in ipairs(manager.barContainers) do
        if not containers[container] then
            containers[container] = {
                container = container, trim = TrimHolder(container), parked = {}, points = {},
            }
            hooksecurefunc(container, "ApplyPendingBarToShow", Refresh)
            hooksecurefunc(container, "UpdateDividers", Refresh)
            container:HookScript("OnShow", RefreshHonorPlate)
            container:HookScript("OnHide", RefreshHonorPlate)
        end
        Refresh(container)
    end
    return #manager.barContainers > 0
end

function Status:Relinquish()
    active = false
    events:UnregisterAllEvents()
    if honorPlate then honorPlate:Hide(); honorPlate = nil end
    for _, state in pairs(containers) do Restore(state) end
end
