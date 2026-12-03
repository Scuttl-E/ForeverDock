local _, Dock = ...

local Launchers = {}
Dock.MinimapLaunchers = Launchers
local events = CreateFrame("Frame")
local map, parking, library, modifier, pending, compartment
local entries = {}
local custom = {
    FocusHalo = "FocusHaloMinimapButton",
    PlateSCT = "PlateSCTMinimapButton",
    ["What's Training?"] = "WhatsTrainingMinimapButton",
}

local function Key(name)
    return name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower():gsub("[%s%p]", "")
end

local function Collect(name, button)
    if not button or button:IsProtected() or not button:GetScript("OnClick") then return end
    local parent = button:GetParent()
    if parent ~= map and parent ~= MinimapBackdrop then return end
    if not parent then return end
    entries[button] = {name = name, parent = parent}
    button:SetParent(parking)
end

-- Blizzard builds its registered entries. Append only launchers which would
-- otherwise be available solely as buttons on the minimap perimeter.
local function AppendLaunchers(owner, root)
    if owner ~= AddonCompartmentFrame or not map then return end
    local present, missing = {}, {}
    for _, data in ipairs(owner.registeredAddons or {}) do
        if data.text then present[Key(data.text)] = true end
    end
    for button, entry in pairs(entries) do
        local key = Key(entry.name)
        -- What's Training? lets the user hide its standalone button independently of this menu.
        local include = button == WhatsTrainingMinimapButton or (button:IsShown() and not (button.db and button.db.hide))
        if not present[key] and not button.compartmentData and include then
            present[key] = true
            missing[#missing + 1] = {name = entry.name, button = button}
        end
    end
    table.sort(missing, function(a, b) return a.name:lower() < b.name:lower() end)
    for _, entry in ipairs(missing) do
        local source = entry.button
        local row = root:CreateButton(entry.name, function(_, input)
            local click = source:GetScript("OnClick")
            if click and not source:IsProtected() then click(source, input and input.buttonName or "LeftButton") end
        end)
        row:AddInitializer(function(widget)
            widget:RegisterForClicks("AnyUp")
            local texture = source.dataObject and source.dataObject.icon or (source.icon and source.icon:GetTexture())
            if not texture and source == WhatsTrainingMinimapButton then
                texture = C_AddOns.GetAddOnMetadata("WhatsTraining", "IconTexture")
            end
            if texture then
                local icon = widget:AttachTexture()
                icon:SetPoint("RIGHT")
                icon:SetSize(16, 16)
                icon:SetTexture(texture)
                widget.fontString:SetTextToFit(entry.name)
                widget.fontString:SetWidth(widget.fontString:GetWidth() + 18)
            end
        end)
    end
end

local function Discover()
    if not map then return end
    if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED") return end
    local native = AddonCompartmentFrame
    if not native or not native.OpenMenu then return end
    if not compartment then
        compartment = { art = {}, mouse = native:IsMouseEnabled() }
        for _, art in ipairs({native:GetRegions()}) do
            compartment.art[art] = art:GetAlpha()
            art:SetAlpha(0)
        end
        native:EnableMouse(false)
    end
    if not modifier and Menu and Menu.ModifyMenu then
        modifier = Menu.ModifyMenu("MENU_ADDON_COMPARTMENT", AppendLaunchers)
    end
    if not modifier then return end
    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if lib and lib.GetButtonList then
        if not library then
            library = lib
            lib.RegisterCallback(Launchers, "LibDBIcon_IconCreated", "Queue")
        end
        for _, name in ipairs(lib:GetButtonList()) do Collect(name, lib:GetMinimapButton(name)) end
    end
    for name, key in pairs(custom) do Collect(name, _G[key]) end
end

function Launchers:Queue()
    if pending or not map then return end
    pending = true
    C_Timer.After(0, function() pending = nil; Discover() end)
end

function Launchers:Toggle()
    local native = AddonCompartmentFrame
    if not map or not native or not native.OpenMenu then return false end
    if native:IsMenuOpen() then native:CloseMenu() else native:OpenMenu() end
    return true
end

function Launchers:Enable(owner)
    map = owner
    if not parking then
        parking = CreateFrame("Frame", nil, UIParent)
        parking:Hide()
    end
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    Discover()
end

function Launchers:Disable()
    if not map then return end
    map = nil
    events:UnregisterAllEvents()
    if modifier then modifier:Unregister(); modifier = nil end
    if compartment then
        if AddonCompartmentFrame:IsMenuOpen() then AddonCompartmentFrame:CloseMenu() end
        AddonCompartmentFrame:EnableMouse(compartment.mouse)
        for art, alpha in pairs(compartment.art) do art:SetAlpha(alpha) end
        compartment = nil
    end
    for source, entry in pairs(entries) do
        if source:GetParent() == parking then source:SetParent(entry.parent) end
        entries[source] = nil
    end
    if library then
        library.UnregisterCallback(Launchers, "LibDBIcon_IconCreated")
        library = nil
    end
end

events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then self:UnregisterEvent(event) end
    Launchers:Queue()
end)
