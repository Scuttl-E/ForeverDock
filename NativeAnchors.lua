local _, Dock = ...

local isSecret = issecretvalue or function() return false end

local function ReadPoints(region)
    local count = region:GetNumPoints()
    if isSecret(count) or type(count) ~= "number" or count < 0 or count % 1 ~= 0 then return end
    local points = {}
    for i = 1, count do
        local point, relative, edge, x, y = region:GetPoint(i)
        if isSecret(point) or isSecret(relative) or isSecret(edge) or isSecret(x) or isSecret(y)
            or type(point) ~= "string" or type(edge) ~= "string"
            or type(x) ~= "number" or type(y) ~= "number" then return end
        points[i] = {point, relative, edge, x, y}
    end
    return points
end

-- Edit Mode can briefly make a native region's anchors unreadable.
-- An empty table is a valid unanchored frame. Nil means leave it alone.
function Dock.ReadNativePoints(region)
    local ok, points = pcall(ReadPoints, region)
    if ok then return points end
end


-- The old arena UI in WoW Forever is used only for battleground flag
-- carriers. Move its inner match container, never the managed outer frame
-- or its secure unit buttons. The outer manager retains the native vertical
-- stack, fixed width, visibility and normal layout updates.
local FlagCarriers = {Range = {-240, 0}}
Dock.FlagCarriers = FlagCarriers
local desired, receipt, listener, listening, queued = 0, nil, nil, false, nil
local status = "default"
local baseX = -10 -- Blizzard_Deprecated_ArenaUI/Deprecated_ArenaUI.xml, 1.60.1

function FlagCarriers:GetOffset(profile)
    local value = profile and profile.flagCarrierOffsetX
    if type(value) ~= "number" or value ~= value then return 0 end
    return math.max(self.Range[1], math.min(self.Range[2], math.floor(value + .5)))
end

local function CanInspect(frame)
    if isSecret(frame) or not frame then return false end
    if frame.IsForbidden then
        local forbidden = frame:IsForbidden()
        if isSecret(forbidden) or forbidden then return false end
    end
    return true
end

local function Inspect()
    local ok, frame, parent, points, reason = pcall(function()
        local match, outer = _G.ArenaEnemyMatchFramesContainer, _G.ArenaEnemyFramesContainer
        if not CanInspect(match) or not CanInspect(outer) then return nil, nil, nil, "unavailable" end
        local actualParent = match:GetParent()
        if isSecret(actualParent) then return nil, nil, nil, "waiting" end
        if actualParent ~= outer then return match, outer, nil, "conflict" end
        if match.CanChangeProtectedState then
            local allowed = match:CanChangeProtectedState()
            if isSecret(allowed) or not allowed then return match, outer, nil, "waiting" end
        end
        -- Silent API guard when available; never attempt a protected mutation
        -- merely to see whether combat rules will reject it.
        if C_RestrictedActions and C_RestrictedActions.CheckAllowProtectedFunctions then
            local allowed = C_RestrictedActions.CheckAllowProtectedFunctions(match, true)
            if isSecret(allowed) or not allowed then return match, outer, nil, "waiting" end
        end
        local anchors = Dock.ReadNativePoints(match)
        if not anchors then return match, outer, nil, "waiting" end
        return match, outer, anchors
    end)
    if not ok then return nil, nil, nil, "unavailable" end
    return frame, parent, points, reason
end

local function IsPoint(points, parent, x)
    if not points or #points ~= 1 then return false end
    local point, relative, edge, offsetX, offsetY = unpack(points[1], 1, 5)
    return point == "TOPRIGHT" and (relative == nil or relative == parent) and edge == "TOPRIGHT"
        and offsetX == x and offsetY == 0
end

local function Refresh()
    if desired == 0 and not receipt then status = "default" return end
    if InCombatLockdown() then status = "waiting" return end
    if desired ~= 0 and EditModeManagerFrame then
        local editing = EditModeManagerFrame.editModeActive
        if isSecret(editing) or editing then status = "waiting" return end
    end
    local frame, parent, points, reason = Inspect()
    -- A rebuilt native frame is a new object. Drop the disconnected receipt
    -- even if that new frame has foreign anchors or temporarily cannot move.
    -- An unreadable/unavailable frame identity is not proof of replacement.
    if receipt and frame and (receipt.frame ~= frame or receipt.parent ~= parent) then receipt = nil end
    if reason then
        if reason == "conflict" then receipt = nil end
        status = reason
        return
    end
    if not receipt then
        if desired == 0 then status = "default" return end
        if not IsPoint(points, parent, baseX) then status = "conflict" return end
    elseif not IsPoint(points, parent, receipt.appliedX)
        and not (receipt.previousX and IsPoint(points, parent, receipt.previousX))
        and not IsPoint(points, parent, baseX) then
        -- Another owner won. Relinquish the receipt without undoing its work.
        receipt = nil
        status = "conflict"
        return
    end
    local x = baseX + desired
    if IsPoint(points, parent, x) then
        if desired == 0 then receipt = nil status = "default"
        else receipt = {frame=frame, parent=parent, appliedX=x} status = "applied" end
        return
    end
    local _, _, _, oldX = unpack(points[1], 1, 5)
    -- Same single anchor: replacing TOPRIGHT atomically avoids a ClearAllPoints
    -- window where a protected/native frame could become unanchored. The XML
    -- baseline uses its parent; we retain that parent and native y=0.
    pcall(frame.SetPoint, frame, "TOPRIGHT", parent, "TOPRIGHT", x, 0)
    local after = Dock.ReadNativePoints(frame)
    if IsPoint(after, parent, x) then
        if desired == 0 then receipt = nil status = "default"
        else receipt = {frame=frame, parent=parent, appliedX=x} status = "applied" end
    elseif not after then
        -- We cannot yet verify the engine's result. Only these two exact
        -- points (or native default) can be recognized on the next event.
        receipt = {frame=frame, parent=parent, appliedX=x, previousX=oldX}
        status = "waiting"
    elseif IsPoint(after, parent, oldX) then
        receipt = not IsPoint(after, parent, baseX) and {frame=frame,parent=parent,appliedX=oldX} or nil
        status = "waiting"
    else
        receipt = nil
        status = "conflict"
    end
end

local QueueRefresh
local function Listen()
    local needed = desired ~= 0 or receipt ~= nil
    if needed and not listening then
        listener = listener or CreateFrame("Frame")
        listener:SetScript("OnEvent", function(_, event, addon)
            if event == "ADDON_LOADED" and (isSecret(addon) or addon ~= "Blizzard_Deprecated_ArenaUI") then return end
            QueueRefresh()
        end)
        listener:RegisterEvent("ADDON_LOADED")
        listener:RegisterEvent("PLAYER_ENTERING_WORLD")
        listener:RegisterEvent("PLAYER_REGEN_ENABLED")
        listening = true
    elseif not needed and listening then
        listener:UnregisterAllEvents()
        listener:SetScript("OnEvent", nil)
        queued, listening = nil, false
    end
end

QueueRefresh = function()
    if queued then return end
    local token = {}
    queued = token
    -- Native world/addon/Edit Mode events may precede Blizzard's own layout
    -- update. One next-frame refresh prevents acting before it completes.
    C_Timer.After(0, function()
        if queued ~= token then return end
        queued = nil
        Refresh()
        Listen()
    end)
end

-- Core's Edit Mode exit still runs when the dock was switched off during
-- Edit Mode. Retry only the outstanding native restoration, never opt in
-- again or read the saved offset merely because Edit Mode has closed.
function FlagCarriers:ResumePending()
    if desired == 0 and receipt then QueueRefresh() end
end

function FlagCarriers:Apply(profile)
    desired = self:GetOffset(profile)
    Refresh()
    Listen()
    return true -- absent, deferred or another owner's frame is not a dock failure
end

function FlagCarriers:Relinquish()
    desired = 0
    Refresh()
    Listen()
    return true
end

function FlagCarriers:Hint()
    if status == "waiting" then return "Position saved. Waiting for WoW to allow the move or restore." end
    if status == "conflict" then return "This frame uses a different anchor; left unchanged." end
    if status == "unavailable" then return "Position saved. Waiting for WoW's flag-carrier frames." end
    return "Negative moves left. 0 restores WoW positioning. Shared by both layouts."
end
