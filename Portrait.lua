local _, Dock = ...
local Portrait = {}
Dock.Portrait = Portrait

local stockHolder, hudHolder, button
local stockFrame, stockParent
local hudFrames = { "portrait", "health", "mana" }

local function CreateHolders(menu)
    stockHolder = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    stockHolder:EnableMouse(false)
    stockHolder:SetAllPoints(UIParent)
    stockHolder:Hide()

    hudHolder = CreateFrame("Frame", nil, Dock.Canvas, "SecureHandlerStateTemplate")
    hudHolder:EnableMouse(false)
    hudHolder:SetAllPoints(Dock.Canvas)
    hudHolder:Hide()

    button = CreateFrame("Button", nil, hudHolder, "SecureUnitButtonTemplate")
    button:SetFrameStrata("MEDIUM")
    button:EnableMouse(true)
    SecureUnitButton_OnLoad(button, "player", menu)
end

function Portrait:Apply(rect, layout, keepPlayer)
    if InCombatLockdown() then return end
    local frame = PlayerFrame
    if not (rect and frame and frame.GetAttribute and frame.SetParent and SecureUnitButton_OnLoad) then return end
    if frame.IsForbidden and frame:IsForbidden() then return end
    local parent = frame:GetParent()
    if parent ~= UIParent and parent ~= stockHolder then return end
    local menu = frame:GetAttribute("menu-function")
    if type(menu) ~= "function" then return end
    if not button then CreateHolders(menu) end

    Dock.Place(button, rect)
    button:SetHitRectInsets(rect.hitInset, rect.hitInset, 0, 0)
    if not stockFrame then
        stockFrame, stockParent = frame, parent
        -- Keep the original frame and its events available for vehicle and pet battle UI.
        RegisterStateDriver(stockHolder, "visibility", "[vehicleui][petbattle] show; hide")
        RegisterStateDriver(hudHolder, "visibility", "[vehicleui][petbattle] hide; show")
        for _, name in ipairs(hudFrames) do Dock.Player[name]:SetParent(hudHolder) end
    end
    local desired = keepPlayer and stockParent or stockHolder
    if parent ~= desired then frame:SetParent(desired) end
    local player = Dock.Player
    player.portrait:SetFrameLevel(math.max(player.health:GetFrameLevel(), player.mana:GetFrameLevel()) + 4)
    player.portrait.namePlate:SetFrameLevel(player.portrait:GetFrameLevel() + 1)
    player.portrait.tabWell:SetFrameLevel(player.portrait:GetFrameLevel() - 2)
    player.portrait.immersiveTab:SetFrameLevel(player.portrait:GetFrameLevel() - 1)
    player.portrait.profilesTab:SetFrameLevel(player.portrait:GetFrameLevel() - 1)
    button:SetFrameLevel(player.portrait.namePlate:GetFrameLevel() + 1)
    if layout then
        Dock.Companions:Apply(hudHolder, layout, player.portrait, select(2, UnitClass("player")))
    end
end

function Portrait:Relinquish()
    if not stockFrame then return true end
    if InCombatLockdown() then return nil, "The player portrait can be restored when combat ends." end
    Dock.Companions:Relinquish()
    if stockFrame:GetParent() == stockHolder then stockFrame:SetParent(stockParent) end
    for _, name in ipairs(hudFrames) do Dock.Player[name]:SetParent(Dock.Canvas) end
    UnregisterStateDriver(stockHolder, "visibility")
    UnregisterStateDriver(hudHolder, "visibility")
    stockHolder:Hide()
    hudHolder:Hide()
    stockFrame, stockParent = nil, nil
    return true
end
