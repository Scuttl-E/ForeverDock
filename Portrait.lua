local _, Dock = ...
local Portrait = {}
Dock.Portrait = Portrait

local stockHolder, hudHolder, button
local stockFrame, stockParent, hidingPlayer
local nativeStatus
function Portrait:NativePlayerStatus() return nativeStatus end
local secret = issecretvalue or function() return false end
local hudFrames = { "portrait", "health", "mana" }

local function CreateHolders()
    stockHolder = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    stockHolder:EnableMouse(false)
    stockHolder:SetAllPoints(UIParent)
    stockHolder:Hide()
    -- Recheck after world transitions and combat without touching protected
    -- frames in combat or fighting the secure vehicle visibility driver.
    stockHolder:RegisterEvent("PLAYER_ENTERING_WORLD")
    stockHolder:RegisterEvent("PLAYER_REGEN_ENABLED")
    stockHolder:RegisterEvent("PLAYER_CONTROL_GAINED")
    stockHolder:SetScript("OnEvent", function()
        if not hidingPlayer or InCombatLockdown() then return end
        C_Timer.After(0, function()
            if not hidingPlayer or InCombatLockdown() then return end
            local forbidden = stockFrame.IsForbidden and stockFrame:IsForbidden()
            if secret(forbidden) or forbidden then return end
            local parent = stockFrame:GetParent()
            if not secret(parent) and parent ~= stockHolder then Dock:RequestNativeParityRefresh() end
        end)
    end)

    hudHolder = CreateFrame("Frame", nil, Dock.Canvas, "SecureHandlerStateTemplate")
    hudHolder:EnableMouse(false)
    hudHolder:SetAllPoints(Dock.Canvas)
    hudHolder:Hide()

    button = CreateFrame("Button", nil, hudHolder, "SecureUnitButtonTemplate")
    button:SetFrameStrata("MEDIUM")
    button:EnableMouse(true)
    -- Keep menu construction in the secure unit action, including marker submenus.
    SecureUnitButton_OnLoad(button, "player")
    button:SetAttribute("*type2", "togglemenu")
end

function Portrait:Apply(rect, layout, settings)
    if InCombatLockdown() then return end
    nativeStatus = nil
    local frame = PlayerFrame
    local function unavailable(reason)
        if not settings.keepPlayerFrame then nativeStatus = reason end
    end
    if not (rect and frame and frame.SetParent and SecureUnitButton_OnLoad) then
        unavailable("WoW's player frame is retained because replacement support is unavailable.")
        return
    end
    local forbidden = frame.IsForbidden and frame:IsForbidden()
    if secret(forbidden) or forbidden then
        unavailable("WoW's player frame is retained because it is protected from replacement.")
        return
    end
    local parent = frame:GetParent()
    if secret(parent) or not parent then
        unavailable("WoW player frame placement is temporarily unavailable.")
        return
    end
    -- Remember the latest external placement for Show and addon shutdown.
    if parent ~= stockHolder then stockParent = parent end
    if not button then CreateHolders() end

    Dock.Place(button, rect)
    button:SetHitRectInsets(rect.hitInset, rect.hitInset, 0, 0)
    if not stockFrame then
        stockFrame = frame
        -- Keep the original frame and its events available for vehicle and pet battle UI.
        RegisterStateDriver(stockHolder, "visibility", "[vehicleui][petbattle][possessbar][overridebar] show; hide")
        RegisterStateDriver(hudHolder, "visibility", "[vehicleui][petbattle][possessbar][overridebar] hide; show")
        for _, name in ipairs(hudFrames) do Dock.Player[name]:SetParent(hudHolder) end
    end
    local player = Dock.Player
    local class = select(2,UnitClass("player"))
    -- This switch is an explicit ownership choice, not an automatic parity
    -- gate. Missing optional indicators must never silently veto Hide.
    local wantReplacement = not settings.keepPlayerFrame
    local healthReady = false
    if wantReplacement and Dock.HealthFeedback and Dock.HealthFeedback.Supported then
        local ok, supported = pcall(Dock.HealthFeedback.Supported,Dock.HealthFeedback,true)
        healthReady = ok and supported == true and player.healthFeedbackReady == true
    end
    -- Prepare independent pet/summon hosts before hiding their parent.
    local companions = Dock.Companions
    local prepared, ready, warning = pcall(companions.Prepare, companions, hudHolder, layout, class, settings, wantReplacement)
    if not prepared or not ready then
        pcall(companions.RecoverNative, companions, layout, settings, wantReplacement)
        nativeStatus = "Some companion controls could not be positioned."
    elseif warning then
        nativeStatus = warning
    elseif wantReplacement and not healthReady then
        nativeStatus = "Some native health feedback may be unavailable."
    end
    hidingPlayer = wantReplacement
    local desired = hidingPlayer and stockHolder or stockParent
    if parent ~= desired then frame:SetParent(desired) end
    player.portrait:SetFrameLevel(math.max(player.health:GetFrameLevel(), player.mana:GetFrameLevel()) + 4)
    player.portrait.namePlate:SetFrameLevel(player.portrait:GetFrameLevel() + 1)
    player.portrait.tabWell:SetFrameLevel(player.portrait:GetFrameLevel() - 2)
    player.portrait.immersiveTab:SetFrameLevel(player.portrait:GetFrameLevel() - 1)
    player.portrait.profilesTab:SetFrameLevel(player.portrait:GetFrameLevel() - 1)
    button:SetFrameLevel(player.portrait.namePlate:GetFrameLevel() + 1)
    Dock.FrameExtras:Player(settings, player.portrait, player.mana, wantReplacement)
    if layout and prepared and ready then
        local ok = pcall(companions.Apply, companions, hudHolder, layout, player.portrait, class, settings, wantReplacement)
        if not ok then
            pcall(companions.RecoverNative, companions, layout, settings, wantReplacement)
            nativeStatus = "Companion display failed. Check the native pet and summon controls."
        end
    end
end

function Portrait:Relinquish()
    if InCombatLockdown() then return nil, "The player portrait can be restored when combat ends." end
    nativeStatus = nil
    Dock.FrameExtras:StopPlayer()
    local ok, companionsRestored = pcall(Dock.Companions.Relinquish,Dock.Companions)
    if stockFrame then
        -- Native companion fallback hosts are independent of this holder.
        -- Restore the player regardless of a separately blocked child restore.
        if stockFrame:GetParent() == stockHolder then stockFrame:SetParent(stockParent) end
        for _, name in ipairs(hudFrames) do Dock.Player[name]:SetParent(Dock.Canvas) end
        UnregisterStateDriver(stockHolder, "visibility")
        UnregisterStateDriver(hudHolder, "visibility")
        stockHolder:Hide()
        hudHolder:Hide()
        stockFrame, stockParent, hidingPlayer = nil, nil, nil
    end
    if not ok or not companionsRestored then return nil,"A native companion layout could not be restored yet." end
    return true
end
