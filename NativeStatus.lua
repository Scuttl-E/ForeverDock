local _, Dock = ...

local Status = {}
Dock.NativeStatus = Status
local containers, active = {}, false

-- Leave the XP frame visible to Blizzard. Its StatusBar must finish its gain
-- animation before the manager will switch to reputation. The 16001 template
-- anchors its fill, rested tick, text and animation art to this one frame.
local function IsParked(points)
    if not points or #points ~= 1 then return false end
    local point, owner, edge, x, y = unpack(points[1], 1, 5)
    return point == "TOPRIGHT" and owner == UIParent and edge == "BOTTOMLEFT"
        and math.abs(x + 64) < 0.001 and math.abs(y + 64) < 0.001
end

local function ParkXP(state, xp)
    local points = Dock.ReadNativePoints(xp)
    if not points or IsParked(points) then return end
    state.points[xp] = points
    xp:ClearAllPoints()
    -- The rightmost edge is left of the screen at every width and UI scale.
    xp:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -64, -64)
end

local function ParkTrim(state, region)
    if region and region:GetParent() == state.container then
        state.parked[region] = true
        region:SetParent(state.trim)
    end
end

local function Restore(state)
    for xp, points in pairs(state.points) do
        local current = Dock.ReadNativePoints(xp)
        if not current or IsParked(current) then
            xp:ClearAllPoints()
            for _, point in ipairs(points) do xp:SetPoint(unpack(point, 1, 5)) end
        end
        state.points[xp] = nil
    end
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
    local isXP = current and current.barIndex == StatusTrackingBarInfo.BarsEnum.Experience
    local xp = container.bars and container.bars[StatusTrackingBarInfo.BarsEnum.Experience]
    if not xp and isXP then xp = current end
    if xp then ParkXP(state, xp) end

    -- The border and pooled tick marks belong to the container. Switch their
    -- shared parent's visibility when Blizzard changes the type on display.
    ParkTrim(state, container.BarFrameTexture)
    local pool = container.HorizontalDividersPool
    if pool then
        for divider in pool:EnumerateActive() do ParkTrim(state, divider) end
    end
    local showTrim = not isXP
    if state.trim:IsShown() ~= showTrim then state.trim:SetShown(showTrim) end
end

local function TrimHolder(container)
    local frame = CreateFrame("Frame", nil, container)
    frame:EnableMouse(false)
    frame:SetAllPoints(container)
    frame:SetFrameLevel(container:GetFrameLevel())
    return frame
end

function Status:Apply()
    local manager = StatusTrackingBarManager
    if not manager or not manager.barContainers or not StatusTrackingBarInfo then return false end
    active = true
    for _, container in ipairs(manager.barContainers) do
        if not containers[container] then
            containers[container] = {
                container = container, trim = TrimHolder(container), parked = {}, points = {},
            }
            hooksecurefunc(container, "ApplyPendingBarToShow", Refresh)
            hooksecurefunc(container, "UpdateDividers", Refresh)
        end
        Refresh(container)
    end
    return #manager.barContainers > 0
end

function Status:Relinquish()
    active = false
    for _, state in pairs(containers) do Restore(state) end
end
