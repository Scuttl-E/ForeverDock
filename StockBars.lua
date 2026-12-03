local _, Dock = ...

local StockBars = {}
Dock.StockBars = StockBars

local stockNames = {
    "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight",
    "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7",
}
local claims, parkedParent = {}, nil
local mainParent
local specialUI = "[petbattle][vehicleui][overridebar][possessbar][shapeshift] show; hide"

function StockBars:Claim(number, bar)
    local name = stockNames[number]
    if not name or not bar or _G[name] ~= bar then return nil, "Native action bar unavailable." end
    local existing = claims[number]
    if existing and bar:GetParent() == existing.parking then return true end
    if InCombatLockdown() then return nil, "Native bars can be claimed after combat." end
    if existing then self:Release(number) end

    local parent = bar:GetParent()
    local parking
    if number == 1 then
        -- Other Blizzard bars use MainActionBar:IsShown() to detect gameplay
        -- state. Gate its ancestor, preserving the native shown flag and anchors.
        -- Special modes give Blizzard its original buttons and effective bindings.
        if not mainParent then
            mainParent = CreateFrame("Frame", "ForeverDockNativeMainParent", parent, "SecureHandlerBaseTemplate")
        elseif mainParent:GetParent() ~= parent then
            mainParent:SetParent(parent)
        end
        mainParent:ClearAllPoints()
        mainParent:SetAllPoints(parent or UIParent)
        mainParent:SetShown(SecureCmdOptionParse(specialUI) == "show")
        RegisterStateDriver(mainParent, "visibility", specialUI)
        parking = mainParent
    else
        if not parkedParent then
            parkedParent = CreateFrame("Frame", nil, UIParent)
            parkedParent:Hide()
        end
        parking = parkedParent
    end

    -- Blizzard retains its action buttons, grid, secure attributes and event
    -- registrations. Hidden native buttons can still receive cooldown events.
    claims[number] = { bar = bar, parent = parent, parking = parking }
    bar:SetParent(parking)
    return true
end

function StockBars:Release(number)
    local claim = claims[number]
    if not claim then return true end
    if InCombatLockdown() then return nil, "Native bars can be restored after combat." end
    if claim.bar:GetParent() == claim.parking then claim.bar:SetParent(claim.parent) end
    if number == 1 then
        UnregisterStateDriver(mainParent, "visibility")
        mainParent:Hide()
    end
    claims[number] = nil
    return true
end
