local _, Dock = ...

local Skins = {}
Dock.WindowSkins = Skins
Skins.Panels = {
    { key = "chat", label = "Chat window and tabs" },
    { key = "minimap", label = "Square minimap" },
    { key = "tooltips", label = "Tooltip border" },
}

local preferences, profile, active
local isSecret = issecretvalue or function() return false end
local meterOwner
local optionsPanelHooked, hiddenOptionsBackground
local events = CreateFrame("Frame")

local function HideOverflowingOptionsBackground(panel)
    if not active or hiddenOptionsBackground or not (panel.Bg and panel.Bg:IsShown()) then return end
    local panelRight, panelBottom = panel:GetRight(), panel:GetBottom()
    if not panelRight or not panelBottom then return end
    for _, region in ipairs({panel:GetRegions()}) do
        if region.GetAtlas and region:GetAtlas() == "Options_InnerFrame" and region:IsShown() then
            local right, bottom = region:GetRight(), region:GetBottom()
            -- Forever's fixed-size inner atlas can spill past the native panel.
            if (right and right > panelRight + 1) or (bottom and bottom < panelBottom - 1) then
                region:Hide()
                hiddenOptionsBackground = region
            end
            return
        end
    end
end

function Skins:Init(settings)
    if type(settings.windowSkins) ~= "table" then settings.windowSkins = {} end
    preferences, profile = settings.windowSkins, settings
end

function Skins:Wanted(key)
    return preferences[key] ~= false
end

function Skins:IsEnabled(key)
    return active and Dock.Layout.Managed(profile, key) and self:Wanted(key)
end

-- Leave Blizzard's shown state, anchors and scroll callbacks alone. Showing a
-- session window from addon Lua runs its native row initializers under taint.
local muted, originalAlpha
local inputs = {}
local function muteInput(frame)
    if frame.IsForbidden and frame:IsForbidden() then return end
    if frame.IsProtected and frame:IsProtected() then return end
    if not inputs[frame] and frame.IsMouseClickEnabled and frame.IsMouseMotionEnabled then
        local click, motion = frame:IsMouseClickEnabled(), frame:IsMouseMotionEnabled()
        local wheel = frame.IsMouseWheelEnabled and frame:IsMouseWheelEnabled()
        if not isSecret(click) and not isSecret(motion) and not isSecret(wheel) and (click or motion or wheel) then
            inputs[frame] = {click, motion, wheel}
            if click then frame:SetMouseClickEnabled(false) end
            if motion then frame:SetMouseMotionEnabled(false) end
            if wheel then frame:EnableMouseWheel(false) end
        end
    end
    for _, child in ipairs({frame:GetChildren()}) do muteInput(child) end
end

local function restoreNative()
    if not muted then return end
    muted:SetAlpha(originalAlpha)
    muted = nil
    for frame, state in pairs(inputs) do
        if not (frame.IsForbidden and frame:IsForbidden()) then
            if state[1] then frame:SetMouseClickEnabled(true) end
            if state[2] then frame:SetMouseMotionEnabled(true) end
            if state[3] then frame:EnableMouseWheel(true) end
        end
        inputs[frame] = nil
    end
end

function Skins:MaskMeter(hide)
    if not hide or muted ~= DamageMeter then restoreNative() end
    if not hide or not DamageMeter then return end
    if not muted then
        originalAlpha = DamageMeter:GetAlpha()
        if isSecret(originalAlpha) then return end
        muted = DamageMeter
    end
    muted:SetAlpha(0)
    if not InCombatLockdown() then muteInput(muted)
    else events:RegisterEvent("PLAYER_REGEN_ENABLED") end
end

function Skins:RefreshMeterDisplay()
    local enabled = active and Dock.Layout.Managed(profile, "meter")
    local custom = Dock.MeterSizing:Bind(profile, enabled)
    local frames = {}
    if custom then
        frames[1] = custom
    elseif enabled and DamageMeter and DamageMeter.ForEachSessionWindow then
        DamageMeter:ForEachSessionWindow(function(window) frames[#frames+1] = window end)
    end
    Dock.Appearance:SetGroup("meter", frames, frames)
    self:MaskMeter(custom or Dock.MeterSizing:IsEditing())
    if enabled and DamageMeter and DamageMeter.SetupSessionWindow and meterOwner ~= DamageMeter then
        meterOwner = DamageMeter
        hooksecurefunc(DamageMeter, "SetupSessionWindow", function()
            if not active then return end
            if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED")
            else Skins:RefreshMeterDisplay() end
        end)
    end
end

-- The live meter's gear uses exactly the same preference as the Options page.
-- Never invoke native session window setup/show/reset from addon Lua.
function Skins:SetNativeMeterMode(current)
    if not active or not profile or not current or profile.meterDisplay ~= current or not current.enabled
        or InCombatLockdown() or not Dock:CanEditFloatingOpacity() or Dock.MeterSizing:IsEditing() then return false end
    current.enabled = false
    self:RefreshMeterDisplay()
    if Dock.Options and Dock.Options.RefreshMeterPage then Dock.Options.RefreshMeterPage() end
    return true
end

function Skins:Refresh()
    Dock.Chat:RefreshWindowSkin()
    Dock.Tooltip:RefreshWindowSkin()
    Dock.Minimap:SetEnabled(self:IsEnabled("minimap"))
    local mapFrames = {}
    if active and Dock.Layout.Managed(profile, "minimap") then
        for _, frame in pairs({MinimapCluster, Minimap, HybridMinimap, GameTimeFrame, TimeManagerClockButton}) do
            mapFrames[#mapFrames + 1] = frame
        end
    end
    local mapAreas = {Minimap}
    for _, region in pairs({HybridMinimap, Dock.MinimapLayout:GetHeaderFrame(), MinimapCluster and MinimapCluster.ZoneTextButton,
        MinimapCluster and MinimapCluster.Tracking, GameTimeFrame, TimeManagerClockButton}) do
        mapAreas[#mapAreas + 1] = region
    end
    Dock.Appearance:SetGroup("minimap", mapAreas, mapFrames, function() return Dock.MinimapLayout:IsMoving() end)
    self:RefreshMeterDisplay()
end

function Skins:SetEnabled(key, enabled)
    for _, panel in ipairs(self.Panels) do
        if key == panel.key then
            preferences[key] = not not enabled
            self:Refresh()
            return true
        end
    end
    return false
end

function Skins:Apply()
    active = true
    events:RegisterEvent("ADDON_LOADED")
    if SettingsPanel then
        if optionsPanelHooked ~= SettingsPanel then
            SettingsPanel:HookScript("OnShow", HideOverflowingOptionsBackground)
            optionsPanelHooked = SettingsPanel
        end
        if SettingsPanel:IsShown() then HideOverflowingOptionsBackground(SettingsPanel) end
    end
    self:Refresh()
end

function Skins:Relinquish()
    active = false
    events:UnregisterAllEvents()
    if hiddenOptionsBackground then
        hiddenOptionsBackground:Show()
        hiddenOptionsBackground = nil
    end
    self:Refresh()
    return true
end

events:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_REGEN_ENABLED" then
        events:UnregisterEvent(event)
        if active then Skins:Refresh() end
    elseif name == "Blizzard_DamageMeter" or name == "Blizzard_TimeManager" or name == "Blizzard_HybridMinimap"
        or name == "Leatrix_Plus" or name == "FontManager" then
        C_Timer.After(0, function()
            if not active then return end
            if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED")
            else Skins:Refresh() end
        end)
    end
end)
