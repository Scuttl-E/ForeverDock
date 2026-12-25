local _, Dock = ...
local Controls = {}
Dock.Controls = Controls

local warhorseSpell = 13819
local isSecret = issecretvalue or function() return false end
local drawerPadding, drawerTimeout = 8, 10
local menuButton, optionsButton, bagsButton, warhorseButton, drawer
local optionsRect, optionsSettings
local managedMenu
local bagHolder, nativeBags

_G["BINDING_NAME_CLICK ForeverDockMenuShortcut:LeftButton"] = "Toggle game menu shortcuts"
_G["BINDING_NAME_CLICK ForeverDockOptionsShortcut:LeftButton"] = "Toggle ForeverDock options"
_G["BINDING_NAME_CLICK ForeverDockMountShortcut:LeftButton"] = "Summon class mount"
_G["BINDING_NAME_CLICK ForeverDockBagsShortcut:LeftButton"] = "Toggle bags"

local function HasKeyringShortcut()
    return nativeBags and KeyRingButton and KeyRingButton:IsShown() and KeyRingButton.Click
end

local function HideControlTooltip(button)
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local function ShowControlTooltip(button)
    GameTooltip_SetDefaultAnchor(GameTooltip, button)
    GameTooltip:SetText(button.controlLabel)
    if button == bagsButton and HasKeyringShortcut() then
        GameTooltip:AddLine("Right-click for keyring.")
    end
    GameTooltip:Show()
end

local function NewIconButton(name, texture, label, secureTemplate)
    local button = Dock.Theme.DeckTab(Dock.Canvas, secureTemplate, name)
    local icon = button:CreateTexture(nil, "OVERLAY")
    Dock.Theme.SetTexture(icon, texture)
    button.controlIcon = icon
    button.controlLabel = label
    button:HookScript("OnEnter", ShowControlTooltip)
    button:HookScript("OnLeave", HideControlTooltip)
    button:HookScript("OnHide", HideControlTooltip)
    button:Hide()
    return button
end

local function PlaceIconButton(button, rect)
    Dock.Place(button, rect)
    local icon = button.controlIcon
    local size = math.max(1, math.floor(math.min(rect.width, rect.height) * 0.74 + 0.5))
    icon:SetSize(size, size)
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", button, "CENTER", 0, -rect.height / 12)
end

local function ShowIconButton(button, rect)
    PlaceIconButton(button, rect)
    button:Show()
end

local function Build()
    drawer = CreateFrame("Frame", nil, Dock.Canvas)
    drawer:SetFrameStrata("HIGH")
    Dock.Theme.PaintPanel(drawer)
    drawer:Hide()
    drawer:SetScript("OnShow", function(self) self.closeAt = GetTime() + drawerTimeout end)
    drawer:SetScript("OnUpdate", function(self)
        if self.closeAt and GetTime() >= self.closeAt then Controls:CloseMenu() end
    end)

    menuButton = NewIconButton("ForeverDockMenuShortcut", Dock.Theme.MenuIcon, "Menu")
    menuButton:SetScript("OnClick", function()
        if InCombatLockdown() or not managedMenu or managedMenu:GetParent() ~= drawer then return end
        if drawer:IsShown() then
            drawer:Hide()
        else
            Dock.Options:Close()
            drawer:Show()
        end
    end)
    optionsButton = NewIconButton("ForeverDockOptionsShortcut", Dock.Theme.OptionsIcon, "Options")
    optionsButton:SetScript("OnClick", function()
        if not optionsButton:IsVisible() then return end
        Controls:CloseMenu()
        Dock.Options:Toggle(optionsRect, optionsSettings)
    end)
    bagsButton = NewIconButton("ForeverDockBagsShortcut", Dock.Theme.BagsIcon, "Bags")
    bagsButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    bagsButton:SetScript("OnClick", function(_, mouseButton)
        if not bagsButton:IsVisible() then return end
        if mouseButton == "RightButton" then
            if HasKeyringShortcut() then KeyRingButton:Click("LeftButton") end
        elseif ToggleAllBags then
            ToggleAllBags()
        elseif ToggleBackpack then
            ToggleBackpack()
        end
    end)
end

local function KnownWarhorse()
    local known = C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(warhorseSpell)
    if isSecret(known) or known ~= true then return end
    return C_Spell.GetSpellName(warhorseSpell)
end

local function CanSummonWarhorse()
    if InCombatLockdown() or (UnitOnTaxi and UnitOnTaxi("player")) then return false end
    local dead = UnitIsDeadOrGhost("player")
    if not isSecret(dead) and dead then return false end

    local usable = C_Spell.IsSpellUsable and C_Spell.IsSpellUsable(warhorseSpell)
    if not isSecret(usable) and usable == false then return false end
    local cooldown = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(warhorseSpell)
    local onCooldown = not isSecret(cooldown) and cooldown and cooldown.isActive
    if not isSecret(onCooldown) and onCooldown then return false end

    local journal = C_MountJournal
    if journal and journal.GetMountFromSpell and journal.GetMountUsabilityByID then
        local mountID = journal.GetMountFromSpell(warhorseSpell)
        if mountID and mountID > 0 then
            local mountUsable = journal.GetMountUsabilityByID(mountID, true)
            if mountUsable ~= nil then return mountUsable end
        end
    end
    -- Class mount spells may have no entry in the client's mount journal.
    return not IsOutdoors or IsOutdoors()
end

local function UpdateWarhorseAvailability(button)
    local available = CanSummonWarhorse()
    if button.summonAvailable == available then return end
    button.summonAvailable = available
    button.controlIcon:SetDesaturated(not available)
    button.controlIcon:SetAlpha(available and 1 or 0.4)
end

local function RefreshWarhorseSpell(button)
    if InCombatLockdown() then return end
    local spell = KnownWarhorse()
    if spell ~= button.knownSpell then
        button.knownSpell = spell
        button:SetAttribute("spell1", spell)
        button.controlLabel = spell or MOUNT or "Mount"
    end
    button:SetShown(spell ~= nil)
end

local function BuildWarhorse()
    local button = NewIconButton("ForeverDockMountShortcut", Dock.Theme.WarhorseIcon, MOUNT or "Mount", "SecureActionButtonTemplate")
    -- Let the secure handler pick the configured edge of the mouse click.
    button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    button:SetAttribute("type1", "spell")
    button:SetScript("OnEvent", RefreshWarhorseSpell)
    button:HookScript("OnShow", UpdateWarhorseAvailability)
    -- The player can cross a mount restriction without changing subzones.
    local elapsedSinceCheck = 0
    button:SetScript("OnUpdate", function(self, elapsed)
        elapsedSinceCheck = elapsedSinceCheck + elapsed
        if elapsedSinceCheck < 0.2 then return end
        elapsedSinceCheck = 0
        UpdateWarhorseAvailability(self)
    end)
    return button
end

local function ReleaseNativeBags()
    if nativeBags and nativeBags.frame:GetParent() == bagHolder then
        nativeBags.frame:SetParent(nativeBags.parent)
    end
    nativeBags = nil
end

local function RetireNativeBags()
    if nativeBags and nativeBags.frame == BagsBar and BagsBar:GetParent() == bagHolder then return end
    ReleaseNativeBags()
    if not BagsBar then return end
    if not bagHolder then
        -- Hide the parent, so no invisible bag button can intercept clicks
        -- and native code can continue maintaining its own bag row state.
        bagHolder = CreateFrame("Frame", nil, Dock.Canvas)
        bagHolder:Hide()
    end
    nativeBags = { frame = BagsBar, parent = BagsBar:GetParent() }
    BagsBar:SetParent(bagHolder)
end

-- A flight can begin while the native action bar is hidden.
local flightStop
local function RefreshStop(button)
    local flying = UnitOnTaxi("player")
    if isSecret(flying) then return end
    if not flying then
        button:Enable()
        button:SetText("Drop me off")
    end
    button:SetShown(flying and true or false)
end

local function PlaceFlightStop()
    if not (TaxiRequestEarlyLanding and UnitOnTaxi) then return end
    if not flightStop then
        flightStop = Dock.Theme.Button(UIParent, "dock")
        flightStop:SetSize(150, 28)
        flightStop:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190)
        flightStop:SetText("Drop me off")
        flightStop:SetScript("OnClick", function(self)
            local flying = UnitOnTaxi("player")
            if isSecret(flying) or not flying then return end
            TaxiRequestEarlyLanding()
            self:SetText("Stop requested")
            self:Disable()
        end)
        flightStop:SetScript("OnEvent", function(self)
            RefreshStop(self)
            C_Timer.After(0.5, function()
                if self:IsEventRegistered("PLAYER_ENTERING_WORLD") then RefreshStop(self) end
            end)
        end)
    end
    flightStop:RegisterEvent("PLAYER_ENTERING_WORLD")
    flightStop:RegisterEvent("PLAYER_CONTROL_LOST")
    flightStop:RegisterEvent("PLAYER_CONTROL_GAINED")
    flightStop:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    RefreshStop(flightStop)
end

function Controls:Apply(layout, settings)
    if InCombatLockdown() then return end
    if not drawer then Build() end
    optionsRect, optionsSettings = layout.options, settings
    ShowIconButton(optionsButton, optionsRect)
    local native = MicroMenu
    if native and native.OverrideMicroMenuPosition and native.ResetMicroMenuPosition
        and native:GetParent() == MicroMenuContainer then
        -- Let Blizzard reclaim this menu for its special frames when needed.
        managedMenu = native
        native:OverrideMicroMenuPosition(drawer, "BOTTOMLEFT", drawer, "BOTTOMLEFT", drawerPadding, drawerPadding, false)
    end
    if managedMenu and managedMenu:GetParent() == drawer then
        ShowIconButton(menuButton, layout.menu)
        drawer:ClearAllPoints()
        drawer:SetPoint("BOTTOMLEFT", menuButton, "TOPLEFT", 0, 6)
        local scale = managedMenu:GetScale()
        drawer:SetSize(managedMenu:GetWidth() * scale + 2 * drawerPadding, managedMenu:GetHeight() * scale + 2 * drawerPadding)
    else
        menuButton:Hide()
        drawer:Hide()
    end

    if Dock.Layout.Managed(settings, "hideBlizzardBagBar") and (ToggleAllBags or ToggleBackpack) then
        RetireNativeBags()
    else
        ReleaseNativeBags()
    end
    if ToggleAllBags or ToggleBackpack then
        ShowIconButton(bagsButton, layout.bags)
    else
        bagsButton:Hide()
    end
    if not warhorseButton then warhorseButton = BuildWarhorse() end
    PlaceIconButton(warhorseButton, layout.warhorse)
    warhorseButton:RegisterEvent("SPELLS_CHANGED")
    warhorseButton:RegisterEvent("PLAYER_REGEN_ENABLED")
    RefreshWarhorseSpell(warhorseButton)
    PlaceFlightStop()

    Dock.Appearance:SetGroup("utilities", { layout.menu, layout.options, layout.bags, layout.warhorse },
        { menuButton, optionsButton, bagsButton, warhorseButton }, function() return drawer:IsShown() end)
end

function Controls:CloseMenu()
    if not InCombatLockdown() and drawer then drawer:Hide() end
end

function Controls:PaintEditModePreview(parent, layout)
    parent.utilityTabs = parent.utilityTabs or {}
    for key, source in pairs({ menu = menuButton, options = optionsButton, bags = bagsButton, warhorse = warhorseButton }) do
        local tab = parent.utilityTabs[key]
        if not tab then
            tab = CreateFrame("Frame", nil, parent)
            tab:EnableMouse(false)
            tab.art = tab:CreateTexture(nil, "BACKGROUND")
            tab.art:SetAllPoints()
            tab.controlIcon = tab:CreateTexture(nil, "OVERLAY")
            parent.utilityTabs[key] = tab
        end
        tab:SetShown(source:IsVisible())
        local surface = source:IsEnabled() and source:GetNormalTexture() or source:GetDisabledTexture()
        tab.art:SetTexture(surface:GetTexture())
        tab.art:SetVertexColor(surface:GetVertexColor())
        tab.controlIcon:SetTexture(source.controlIcon:GetTexture())
        tab.controlIcon:SetVertexColor(source.controlIcon:GetVertexColor())
        PlaceIconButton(tab, layout[key])
    end
end

function Controls:Relinquish()
    if InCombatLockdown() then return nil, "The menu and bag row can be restored when combat ends." end
    if flightStop then flightStop:UnregisterAllEvents() flightStop:Hide() end
    ReleaseNativeBags()
    if managedMenu and managedMenu:GetParent() == drawer then
        managedMenu:ResetMicroMenuPosition()
    end
    managedMenu = nil
    if drawer then
        drawer:Hide()
        menuButton:Hide()
        optionsButton:Hide()
        bagsButton:Hide()
    end
    if warhorseButton then
        warhorseButton:SetAttribute("spell1", nil)
        warhorseButton.knownSpell = nil
        warhorseButton:UnregisterEvent("SPELLS_CHANGED")
        warhorseButton:UnregisterEvent("PLAYER_REGEN_ENABLED")
        warhorseButton:Hide()
    end
    return true
end
