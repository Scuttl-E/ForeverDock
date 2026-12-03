local _, Dock = ...

local Timers = {
    displays = {
        { key = "essential", label = "Essential Cooldowns", group = "cooldowns", frame = "EssentialCooldownViewer" },
        { key = "utility", label = "Utility Cooldowns", group = "cooldowns", frame = "UtilityCooldownViewer" },
        { key = "buffs", label = "Tracked Buffs", group = "cooldowns", frame = "BuffIconCooldownViewer" },
        { key = "bars", label = "Tracked Bars", group = "cooldowns", frame = "BuffBarCooldownViewer" },
        { key = "mainHand", label = "Main Hand", group = "swings", frame = "SwingTimerMainHandFrame" },
        { key = "offHand", label = "Off Hand", group = "swings", frame = "SwingTimerOffHandFrame" },
        { key = "ranged", label = "Ranged", group = "swings", frame = "SwingTimerRangedFrame" },
    },
}
Dock.TimerVisibility = Timers

local followers = { enemy = "offense", friendly = "healing" }
local known, hooked, masks = {}, {}, {}
for _, display in ipairs(Timers.displays) do known[display.key] = true end
local rules, loader, previewFrame
local running = false
local isSecret = issecretvalue or function() return false end

local function SetAlpha(frame, alpha)
    local current = frame:GetAlpha()
    if isSecret(current) or current ~= alpha then frame:SetAlpha(alpha) end
end

local function SetTooltipMotion(item, enabled)
    if item.SetMouseMotionEnabled then item:SetMouseMotionEnabled(enabled) end
    if not enabled then
        local tooltip = (GetAppropriateTooltip and GetAppropriateTooltip()) or GameTooltip
        if tooltip and tooltip:IsOwned(item) then tooltip:Hide() end
    end
end

local function SetItemTooltips(viewer, enabled)
    local pool = viewer.itemFramePool
    if pool then
        for item in pool:EnumerateActive() do SetTooltipMotion(item, enabled) end
    end
end

local function HookFrame(frame, cooldown)
    if hooked[frame] then return end
    hooked[frame] = true
    hooksecurefunc(frame, "SetAlpha", function(self, alpha)
        local mask = masks[self]
        if not mask or mask.writing then return end
        if not isSecret(alpha) then mask.alpha = alpha end
        mask.writing = true
        SetAlpha(self, 0)
        mask.writing = false
    end)
    if cooldown and frame.OnAcquireItemFrame and frame.SetTooltipsShown then
        hooksecurefunc(frame, "OnAcquireItemFrame", function(self, item)
            if masks[self] then SetTooltipMotion(item, false) end
        end)
        hooksecurefunc(frame, "SetTooltipsShown", function(self)
            if masks[self] then SetItemTooltips(self, false) end
        end)
    end
end

local function Mask(frame, cooldown)
    if masks[frame] or not hooksecurefunc or (frame.IsForbidden and frame:IsForbidden()) then return end
    local alpha = frame:GetAlpha()
    if isSecret(alpha) then return end
    HookFrame(frame, cooldown)
    masks[frame] = { alpha = alpha, cooldown = cooldown, writing = true }
    -- Keep Blizzard's timers updating. Hiding the native frames can stop their event processing.
    SetAlpha(frame, 0)
    masks[frame].writing = false
    if cooldown then SetItemTooltips(frame, false) end
end

local function Unmask(frame, mask)
    masks[frame] = nil
    SetAlpha(frame, mask.alpha)
    if mask.cooldown then SetItemTooltips(frame, frame.tooltipsShown == true) end
end

function Timers:Init(settings)
    local saved = type(settings.timerVisibility) == "table" and settings.timerVisibility or {}
    rules = {}
    for key in pairs(known) do
        if followers[saved[key]] then rules[key] = saved[key] end
    end
    settings.timerVisibility = rules
end

function Timers:Get(key)
    return rules and rules[key] or "default"
end

function Timers:Set(key, mode)
    if not rules or not known[key] or (mode ~= "default" and not followers[mode]) then return false end
    rules[key] = followers[mode] and mode or nil
    self:Apply()
    return true
end

function Timers:Refresh()
    if not running or not next(rules) then return end
    local settings = CooldownViewerSettings
    if settings and settings ~= previewFrame then
        previewFrame = settings
        settings:HookScript("OnShow", function() self:Refresh() end)
        settings:HookScript("OnHide", function() self:Refresh() end)
    end
    local preview = settings and settings:IsVisible()
    local offenseVisible = Dock.Bars:IsCombatVisible("offense")
    local healingVisible = Dock.Bars:IsCombatVisible("healing")
    for _, display in ipairs(self.displays) do
        local frame = _G[display.frame]
        if frame then
            local mode = rules[display.key]
            local cooldown = display.group == "cooldowns"
            local hide = mode and (not cooldown or not preview)
                and not ((mode == "enemy" and offenseVisible) or (mode == "friendly" and healingVisible))
            if hide then
                Mask(frame, cooldown)
            elseif masks[frame] then
                Unmask(frame, masks[frame])
            end
        end
    end
end

function Timers:Apply()
    if not next(rules) then
        self:Relinquish()
        return
    end
    if not loader then
        loader = CreateFrame("Frame")
        loader:SetScript("OnEvent", function() self:Refresh() end)
    end
    loader:RegisterEvent("ADDON_LOADED")
    running = true
    self:Refresh()
end

function Timers:Relinquish()
    running = false
    if loader then loader:UnregisterEvent("ADDON_LOADED") end
    for frame, mask in pairs(masks) do Unmask(frame, mask) end
    return true
end
