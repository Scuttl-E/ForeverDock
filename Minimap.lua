local _, Dock = ...

local Map = {}
Dock.Minimap = Map
local mask = "Interface\\AddOns\\ForeverDock\\Media\\MinimapMask.tga"
local active, clusterHook, wanted, queued
local immersiveHidden = {}
local isSecret = issecretvalue or function() return false end
local events = CreateFrame("Frame")
-- Leatrix applies this switch at login. Use the running session's setting
-- even if the user changes the pending preference before their next reload.
local leatrixOwns = C_AddOns.IsAddOnLoaded("Leatrix_Plus") and LeaPlusDB and LeaPlusDB.MinimapModder == "On"

function Map:Hint()
    if leatrixOwns then return "Turn off Enhance minimap in /ltp, then reload to let ForeverDock take over." end
    if active then return "Right-click the minimap to open your add-on shortcuts." end
    return "Turn on the ForeverDock minimap to use its right-click add-on menu."
end

local function SquareShape() return "SQUARE" end

local function HideTerrain(frame)
    if frame and frame:IsVisible() and (not frame.CanChangeProtectedState or frame:CanChangeProtectedState()) then
        immersiveHidden[frame] = { frame:GetRect() }
        frame:Hide()
    end
end

function Map:SetImmersiveHidden(hidden)
    if not hidden then
        for frame in pairs(immersiveHidden) do
            if not frame.CanChangeProtectedState or frame:CanChangeProtectedState() then
                frame:Show()
                immersiveHidden[frame] = nil
            end
        end
        return
    end
    -- The client can draw tracking blips even at zero widget alpha.
    HideTerrain(Minimap)
    HideTerrain(HybridMinimap)
end

function Map:IsOverHiddenTerrain(x, y)
    for frame, lastBounds in pairs(immersiveHidden) do
        local left, bottom, width, height = frame:GetRect()
        if not isSecret(left) and left == nil then left, bottom, width, height = unpack(lastBounds) end
        if not isSecret(left) and not isSecret(bottom) and not isSecret(width) and not isSecret(height) and left then
            local scale = frame:GetEffectiveScale() / Dock.Canvas:GetEffectiveScale()
            if x >= left * scale and x < (left + width) * scale
                and y >= bottom * scale and y < (bottom + height) * scale then return true end
        end
    end
    return false
end

local function QueueLayout()
    if not active or queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        if not active then return end
        if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED")
        else Dock.MinimapLayout:Refresh() end
    end)
end

local function ApplyMask()
    if not active then return end
    if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED") return end
    Minimap:SetMaskTexture(mask)
    if HybridMinimap and HybridMinimap.CircleMask then
        local circle = HybridMinimap.CircleMask
        if not active.hybrid then
            active.hybrid = circle
            active.hybridTexture = circle:GetTexture()
        end
        circle:SetTexture(mask)
    end
end

local function Enable()
    if active or leatrixOwns or not (Minimap and MinimapCluster and Minimap.SetMaskTexture) then return end
    local state = { shape = GetMinimapShape, art = {}, mouseUp = Minimap:GetScript("OnMouseUp") }
    active = state
    state.ignoreParentAlpha = Minimap:IsIgnoringParentAlpha()
    state.alpha = Minimap:GetAlpha()

    Minimap:SetAlpha(1)
    Minimap:SetIgnoreParentAlpha(true)
    if Minimap.GetMaskTexture then state.mask = Minimap:GetMaskTexture() end
    _G.GetMinimapShape = SquareShape
    for _, name in ipairs({ "MinimapCompassTexture", "MinimapCompassTextureUnderlay" }) do
        local texture = _G[name]
        if texture then
            state.art[texture] = texture:GetAlpha()
            texture:SetAlpha(0)
        end
    end
    if not clusterHook then
        -- Blizzard reapplies the round mask when minimap rotation changes.
        if MinimapCluster.UpdateMinimapConfig then hooksecurefunc(MinimapCluster, "UpdateMinimapConfig", ApplyMask) end
        if MinimapCluster.SetHeaderUnderneath then
            hooksecurefunc(MinimapCluster, "SetHeaderUnderneath", function()
                QueueLayout()
                Dock.MinimapLaunchers:Queue()
            end)
        end
        if MinimapCluster.SetEditModeScale then hooksecurefunc(MinimapCluster, "SetEditModeScale", QueueLayout) end
        local zone = MinimapCluster.ZoneTextButton
        if zone and zone.OnButtonStateChanged then
            hooksecurefunc(zone, "OnButtonStateChanged", function(self)
                if active and self.AddTexture then self.AddTexture:SetAlpha(0) end
            end)
        end
        clusterHook = true
    end
    Dock.MinimapLayout:Enable()
    ApplyMask()
    Dock.MinimapLaunchers:Enable(Minimap)
    state.click = function(frame, button, ...)
        if active == state and button == "RightButton" and not IsModifierKeyDown()
            and Dock.MinimapLaunchers:Toggle() then return end
        if state.mouseUp then
            return state.mouseUp(frame, button, ...)
        end
    end
    Minimap:SetScript("OnMouseUp", state.click)
end

local function Disable()
    if not active then return end
    local state = active
    active = nil
    Minimap:SetIgnoreParentAlpha(state.ignoreParentAlpha)
    Minimap:SetAlpha(state.alpha)
    if GetMinimapShape == SquareShape then _G.GetMinimapShape = state.shape end
    if Minimap:GetScript("OnMouseUp") == state.click then Minimap:SetScript("OnMouseUp", state.mouseUp) end
    Dock.MinimapLaunchers:Disable()
    Dock.MinimapLayout:Disable()
    for texture, alpha in pairs(state.art) do texture:SetAlpha(alpha) end
    if state.hybrid then state.hybrid:SetTexture(state.hybridTexture) end
    if state.mask then
        Minimap:SetMaskTexture(state.mask)
    elseif MinimapCluster.UpdateMinimapConfig then
        MinimapCluster:UpdateMinimapConfig()
    else
        Minimap:SetMaskTexture("Textures\\MinimapMask")
    end
end

function Map:SetEnabled(value)
    wanted = not not value
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if wanted then Enable() else Disable() end
    if active then
        events:RegisterEvent("ADDON_LOADED")
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("DISPLAY_SIZE_CHANGED")
        events:RegisterEvent("UI_SCALE_CHANGED")
    else events:UnregisterAllEvents() end
end

events:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent(event)
        Map:SetEnabled(wanted)
        if active then ApplyMask(); Dock.MinimapLayout:Refresh() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        Dock.MinimapLayout:SetMoving(false)
    elseif name == "Blizzard_HybridMinimap" then
        ApplyMask()
        QueueLayout()
    elseif name == "Blizzard_TimeManager" or event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        QueueLayout()
    end
end)
