local _, Dock = ...
local Controls = {}
Dock.Controls = Controls

local isSecret = issecretvalue or function() return false end
local drawerPadding, drawerTimeout = 8, 10
local menuButton, optionsButton, bagsButton, mountButton, drawer
local optionsRect, optionsSettings
local managedMenu
local bagHolder, nativeBags
local bagStatus, microMenuStatus
local parityWatcher
local function KnownFlag(value, desired)
    return not isSecret(value) and type(value) == "boolean" and value == desired
end

-- A hidden drawer is not worth losing access to native buttons in combat.
-- Only use ordinary Show/Hide when the *entire* subtree is known unprotected.
-- A protected, forbidden, missing or opaque frame always stays with Blizzard.
local function DrawerSafe(frame)
    if isSecret(frame) or not frame then return false end
    local ok, safe = pcall(function()
        local function Inspect(f)
            if isSecret(f) or not f.IsProtected or not f.IsForbidden
                or not KnownFlag(f:IsProtected(),false) or not KnownFlag(f:IsForbidden(),false) then return false end
            if f.CanChangeProtectedState and not KnownFlag(f:CanChangeProtectedState(),true) then return false end
            for _, child in ipairs({f:GetChildren()}) do if not Inspect(child) then return false end end
            return true
        end
        return Inspect(frame)
    end)
    return ok and safe == true
end

local function DrawerGamepad()
    if not (InputUtil and InputUtil.IsGamepadUIEnabled) then return false end
    local ok, value = pcall(InputUtil.IsGamepadUIEnabled)
    return not ok or not KnownFlag(value,false)
end

local function RefreshParity()
    if Dock.RequestNativeParityRefresh then Dock:RequestNativeParityRefresh() end
end

function Controls:BagStatus() return bagStatus end
function Controls:MicroMenuStatus() return microMenuStatus end

_G["BINDING_NAME_CLICK ForeverDockMenuShortcut:LeftButton"] = "Toggle game menu shortcuts"
_G["BINDING_NAME_CLICK ForeverDockOptionsShortcut:LeftButton"] = "Toggle ForeverDock options"
_G["BINDING_NAME_CLICK ForeverDockMountShortcut:LeftButton"] = "Summon selected mount"
_G["BINDING_NAME_CLICK ForeverDockBagsShortcut:LeftButton"] = "Toggle bags"

local function HasKeyringShortcut()
    if not (KeyRingButton and KeyRingButton.Click and optionsSettings
        and Dock.Layout.Managed(optionsSettings, "hideBlizzardBagBar")) then return false end
    return KnownFlag(KeyRingButton:IsShown(),true)
end

local function HideControlTooltip(button)
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local function ShowControlTooltip(button)
    GameTooltip_SetDefaultAnchor(GameTooltip, button)
    GameTooltip:SetText(button.controlLabel)
    if button == bagsButton then
        if HasKeyringShortcut() then GameTooltip:AddLine("Right-click for keyring.") end
        if nativeBags then GameTooltip:AddLine("Shift-click for individual bag slots.")
        else GameTooltip:AddLine("Individual bag slots remain on WoW's bag bar.") end
    end
    if button == mountButton then
        if button.mountID ~= optionsSettings.mountSpell then
            GameTooltip:AddLine("Automatic", 0.7, 0.85, 1)
        end
        if button.mountID == 23214 or button.mountID == 23161 then
            GameTooltip:AddLine("100% riding speed bonus")
        elseif button.mountID == 13819 or button.mountID == 5784 then
            GameTooltip:AddLine("60% riding speed bonus")
        end
        GameTooltip:AddLine("Right-click to open the mount menu.")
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

-- The switch follows the utility strip but never changes the advanced-log CVar.
local function CreateLogArt(button)
    local quill=button:CreateTexture(nil,"ARTWORK")
    quill:SetAllPoints()
    quill:SetTexture("Interface\\Icons\\INV_Inscription_Tradeskill01")
    quill:SetTexCoord(.09,.91,.09,.91)
    local mask=button:CreateMaskTexture()
    mask:SetAtlas("CircleMask")
    mask:SetAllPoints(quill)
    quill:AddMaskTexture(mask)
    local dot=button:CreateTexture(nil,"OVERLAY")
    dot:SetColorTexture(1,.08,.04,1)
    dot:SetPoint("BOTTOMRIGHT",button,"BOTTOMRIGHT",0,0)
    local seal=button:CreateMaskTexture()
    seal:SetAtlas("CircleMask")
    seal:SetAllPoints(dot)
    dot:AddMaskTexture(seal)
    button.quill,button.dot=quill,dot
end

local function PlaceLogIcon(icon,anchor,rect,health)
    local gap=health.x-rect.x-rect.width
    local size=math.max(1,math.min(rect.height*.66,gap*.78))
    icon:SetSize(size,size)
    icon.dot:SetSize(size*.33,size*.33)
    icon:ClearAllPoints()
    icon:SetPoint("CENTER",anchor,"RIGHT",gap/2,-rect.height/12)
end

local function NewLogToggle(parent)
    local button=CreateFrame("Button",nil,parent)
    button:Hide()
    CreateLogArt(button)
    local function Enabled()
        local read=C_CVar and C_CVar.GetCVarBool or GetCVarBool
        if type(read)~="function" then return false end
        local ok,value=pcall(read,"advancedCombatLogging")
        return ok and not isSecret(value) and value==true
    end

    local active,writing,pending
    local function Draw(icon)
        icon.quill:SetDesaturated(not active)
        icon.quill:SetAlpha(active and 1 or .68)
        icon.dot:SetShown(active==true)
        icon:Show()
    end
    local function Clear()
        active=nil
        button:Hide()
        if button.ghost then button.ghost:Hide() end
    end
    local function Displayed()
        return parent:IsVisible() or (button.ghost and button.ghost:GetParent():IsVisible())
    end
    button.SyncGhost=function()
        if Enabled() then Draw(button.ghost) else button.ghost:Hide() end
    end
    local function Paint(state)
        active=nil
        if not isSecret(state) and type(state)=="boolean" then active=state end
        button.controlLabel=active==nil and "Combat logging: Status unavailable"
            or active and "Combat logging: On" or "Combat logging: Off"
        Draw(button)
        if button.ghost then Draw(button.ghost) end
        if GameTooltip:IsOwned(button) then ShowControlTooltip(button) end
    end
    local function Read()
        if type(LoggingCombat)~="function" then Paint(nil) return end
        local ok,state=pcall(LoggingCombat)
        if ok then Paint(state) else Paint(nil) end
    end
    local function Later(seconds,retry)
        if pending or not C_Timer or not C_Timer.After then return end
        pending=true
        C_Timer.After(seconds,function()
            pending=nil
            if not Enabled() then Clear() return end
            if not Displayed() or active~=nil then return end
            Read()
            if retry and active==nil and type(LoggingCombat)=="function" then Later(11,false) end
        end)
    end
    local function Refresh(force)
        if not Enabled() then Clear() return end
        if force then active=nil end
        if active~=nil then return end
        Paint(nil)
        if Displayed() and not pending then
            Read()
            if active==nil and type(LoggingCombat)=="function" then Later(11,false) end
        end
    end
    button:SetScript("OnEnter",ShowControlTooltip)
    button:SetScript("OnLeave",HideControlTooltip)
    button:SetScript("OnHide",HideControlTooltip)
    button:SetScript("OnClick",function()
        if not Enabled() then Refresh() return end
        if not button:IsVisible() then return end
        local opacity=button:GetEffectiveAlpha()
        if isSecret(opacity) or type(opacity)~="number" or opacity<=0 then return end
        if active==nil then Refresh() return end
        writing=true
        local ok,state=pcall(LoggingCombat,not active)
        writing=false
        if ok then Paint(state) else Paint(nil) end
        if active==nil then Later(11,false) end
    end)
    button:RegisterEvent("PLAYER_ENTERING_WORLD")
    button:RegisterEvent("CVAR_UPDATE")
    button:SetScript("OnEvent",function(_,event,name)
        if event=="PLAYER_ENTERING_WORLD" then Refresh(true)
        elseif not isSecret(name) and type(name)=="string" and name:lower()=="advancedcombatlogging" then Refresh() end
    end)
    if type(LoggingCombat)=="function" and type(hooksecurefunc)=="function" then
        hooksecurefunc("LoggingCombat",function(value)
            -- /combatlog reads, then writes. Do not query inside that call or
            -- infer success from the requested state; rate limits can reject it.
            if not writing and not isSecret(value) and type(value)=="boolean" then
                active=nil
                if Enabled() and Displayed() then Paint(nil) Later(.25,true) end
            end
        end)
    end
    parent:HookScript("OnShow",function() Refresh() end)
    return button
end

local function Build()
    drawer = CreateFrame("Frame", nil, Dock.Canvas)
    drawer:SetFrameStrata("HIGH")
    Dock.Theme.PaintPanel(drawer)
    drawer:Hide()
    drawer:SetScript("OnShow", function(self) self.closeAt = GetTime() + drawerTimeout end)
    drawer:SetScript("OnUpdate", function(self)
        if self.closeAt and GetTime() >= self.closeAt then
            self.closeAt = nil
            Controls:CloseMenu()
        end
    end)

    menuButton = NewIconButton("ForeverDockMenuShortcut", Dock.Theme.MenuIcon, "Menu")
    menuButton:SetScript("OnClick", function()
        if not managedMenu then return end
        if managedMenu:GetParent() ~= drawer or not DrawerSafe(drawer) or DrawerGamepad() then RefreshParity(); return end
        if drawer:IsShown() then
            drawer:Hide()
        else
            if not InCombatLockdown() then Dock.Options:Close() end
            drawer:Show()
        end
    end)
    optionsButton = NewIconButton("ForeverDockOptionsShortcut", Dock.Theme.OptionsIcon, "Options")
    optionsButton.logToggle=NewLogToggle(optionsButton)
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
            if HasKeyringShortcut() and (not InCombatLockdown() or DrawerSafe(KeyRingButton)) then
                KeyRingButton:Click("LeftButton")
            end
        elseif nativeBags and IsShiftKeyDown and IsShiftKeyDown() then
            if nativeBags.frame:GetParent() == bagHolder and DrawerSafe(bagHolder) and not DrawerGamepad() then
                bagHolder:SetShown(not bagHolder:IsShown())
            else RefreshParity() end
        elseif ToggleAllBags then
            ToggleAllBags()
        elseif ToggleBackpack then
            ToggleBackpack()
        end
    end)
    bagsButton:SetScript("OnReceiveDrag", function()
        if nativeBags then
            if nativeBags.frame:GetParent() == bagHolder and DrawerSafe(bagHolder) and not DrawerGamepad() then
                bagHolder:Show()
            else RefreshParity() end
        end
    end)
end

-- Class spells can be learned without appearing in the mount journal.
local classMounts = {
    {23214, "Charger"}, {23161, "Demon"}, {13819, "Horse"}, {5784, "Demon"},
}
local familySpells = {
    Wolf = {580, 6653, 6654, 23250, 23251, 23252},
    Ram = {6777, 6898, 6899, 23238, 23239, 23240},
    Strider = {10969, 17453, 17454, 17455, 23222, 23223, 23225},
    Horse = {458, 470, 472, 6648, 23227, 23228, 23229},
}

local function MountFamily(id, icon)
    for _, entry in ipairs(classMounts) do
        if entry[1] == id then return entry[2] end
    end
    for family, spells in pairs(familySpells) do
        for _, spell in ipairs(spells) do
            if id == spell or (icon and C_Spell.GetSpellTexture(spell) == icon) then return family end
        end
    end
    return "Shoe"
end

local function OwnedMounts()
    local list, bySpell = {}, {}
    local function add(id, name, icon, usable, favourite)
        if not id or not name or bySpell[id] then return end
        local entry = { id = id, name = name, icon = icon, usable = usable, favourite = favourite }
        list[#list + 1], bySpell[id] = entry, entry
    end
    local journal = C_MountJournal
    if journal and journal.GetMountIDs and journal.GetMountInfoByID then
        for _, mount in ipairs(journal.GetMountIDs() or {}) do
            local name, id, icon, _, usable, _, favourite, _, _, hidden, collected = journal.GetMountInfoByID(mount)
            if collected and not hidden then add(id, name, icon, usable, favourite) end
        end
    end
    for _, entry in ipairs(classMounts) do
        local id = entry[1]
        local known = C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id)
        if not isSecret(known) and known then
            add(id, C_Spell.GetSpellName(id), C_Spell.GetSpellTexture(id), true)
        end
    end
    table.sort(list, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    local automatic, classFallback
    for _, entry in ipairs(classMounts) do
        local mount = bySpell[entry[1]]
        classFallback = classFallback or mount
        if mount and mount.usable then automatic = mount break end
    end
    if not automatic then
        for _, mount in ipairs(list) do
            if mount.usable and (not automatic or mount.favourite) then automatic = mount end
            if automatic and automatic.favourite then break end
        end
    end
    local chosen = bySpell[optionsSettings.mountSpell]
    return list, chosen or automatic or classFallback or list[1], chosen
end

local function CanSummonMount(id)
    if not id then return false end
    if InCombatLockdown() or (UnitOnTaxi and UnitOnTaxi("player")) then return false end
    local dead = UnitIsDeadOrGhost("player")
    if not isSecret(dead) and dead then return false end

    local usable = C_Spell.IsSpellUsable and C_Spell.IsSpellUsable(id)
    if not isSecret(usable) and usable == false then return false end
    local cooldown = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(id)
    local onCooldown = not isSecret(cooldown) and cooldown and cooldown.isActive
    if not isSecret(onCooldown) and onCooldown then return false end

    local journal = C_MountJournal
    if journal and journal.GetMountFromSpell and journal.GetMountUsabilityByID then
        local mountID = journal.GetMountFromSpell(id)
        if mountID and mountID > 0 then
            local mountUsable = journal.GetMountUsabilityByID(mountID, true)
            if mountUsable ~= nil then return mountUsable end
        end
    end
    -- Class mount spells may have no entry in the client's mount journal.
    return not IsOutdoors or IsOutdoors()
end

local function UpdateMountAvailability(button)
    local available = CanSummonMount(button.mountID)
    if button.summonAvailable == available then return end
    button.summonAvailable = available
    button.controlIcon:SetDesaturated(not available)
    button.controlIcon:SetAlpha(available and 1 or 0.4)
end

local function RefreshMount(button)
    if InCombatLockdown() or not button.activeMountControl then return end
    local list, mount, chosen = OwnedMounts()
    local id = mount and mount.id
    if id ~= button.mountID then
        button.mountID = id
        local spell = id and (C_Spell.GetSpellName(id) or mount.name)
        button:SetAttribute("spell1", spell)
        button.controlLabel = spell or MOUNT or "Mount"
        if mount then
            local family = MountFamily(id, mount.icon)
            local asset = Dock.Theme.WarhorseIcon
            if family ~= "Horse" then asset = asset:gsub("WarhorseIcon", "Mount" .. family) end
            Dock.Theme.SetTexture(button.controlIcon, asset)
        end
    end
    button:SetShown(id ~= nil)
    UpdateMountAvailability(button)
    if GameTooltip:IsOwned(button) then ShowControlTooltip(button) end
    return list, chosen
end

local function MountMenu(button, mouse, down)
    if mouse ~= "RightButton" or down or InCombatLockdown() then return end
    local list, chosen = RefreshMount(button)
    if not list or not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    HideControlTooltip(button)
    local function selected(id) return (chosen and chosen.id or 0) == id end
    local function choose(id)
        if InCombatLockdown() or not button.activeMountControl then return end
        optionsSettings.mountSpell = id ~= 0 and id or nil
        RefreshMount(button)
    end
    MenuUtil.CreateContextMenu(button, function(_, root)
        root:SetScrollMode(300)
        root:CreateRadio("Automatic", selected, choose, 0)
        if ToggleCollectionsJournal and C_MountJournal then
            root:CreateButton("Open Mount Journal", function()
                if not InCombatLockdown() then ToggleCollectionsJournal(1) end
            end)
        end
        root:CreateDivider()
        for _, mount in ipairs(list) do
            local icon = mount.icon and ("|T" .. mount.icon .. ":16:16|t ") or ""
            local name = mount.usable and mount.name or ("|cff999999" .. mount.name .. "|r")
            root:CreateRadio(icon .. name, selected, choose, mount.id)
        end
    end)
end

local function BuildMountButton()
    local button = NewIconButton("ForeverDockMountShortcut", Dock.Theme.WarhorseIcon, MOUNT or "Mount", "SecureActionButtonTemplate")
    -- Let the secure handler pick the configured edge of the mouse click.
    button:RegisterForClicks("LeftButtonDown", "LeftButtonUp", "RightButtonUp")
    button:HookScript("OnClick", MountMenu)
    button:SetAttribute("type1", "spell")
    button:SetScript("OnEvent", RefreshMount)
    button:HookScript("OnShow", UpdateMountAvailability)
    -- The player can cross a mount restriction without changing subzones.
    local elapsedSinceCheck = 0
    button:SetScript("OnUpdate", function(self, elapsed)
        elapsedSinceCheck = elapsedSinceCheck + elapsed
        if elapsedSinceCheck < 0.2 then return end
        elapsedSinceCheck = 0
        UpdateMountAvailability(self)
    end)
    return button
end

-- Compare an owned anchor so a third-party/native reposition is not erased.
local function OwnsBagAnchor(frame)
    local points = Dock.ReadNativePoints(frame)
    if not points or #points ~= 1 then return false end
    local point, owner, rel, x, y = unpack(points[1],1,5)
    return point == "BOTTOMLEFT" and owner == bagHolder and rel == "BOTTOMLEFT"
        and math.abs(x-drawerPadding) < .01 and math.abs(y-drawerPadding) < .01
end

local function ReleaseNativeBags()
    if nativeBags then
        local saved, frame = nativeBags, nativeBags.frame
        local ownsParent = frame:GetParent() == bagHolder
        local current = Dock.ReadNativePoints(frame)
        local ownsAnchor = ownsParent and (not current or #current == 0)
        for _, point in ipairs(current or {}) do
            -- A shifted FD anchor is still an FD anchor. Only preserve points
            -- genuinely belonging to another parent/owner.
            if point[2] == bagHolder then ownsAnchor = true; break end
        end
        if ownsParent then frame:SetParent(saved.parent) end
        if ownsAnchor then
            frame:ClearAllPoints()
            for _, point in ipairs(saved.points) do frame:SetPoint(unpack(point,1,5)) end
        end
    end
    nativeBags = nil
    if bagHolder then bagHolder:Hide() end
end

local function NativeBagsSize()
    if not nativeBags or nativeBags.frame:GetParent() ~= bagHolder or not OwnsBagAnchor(nativeBags.frame) then return end
    local frame = nativeBags.frame
    local scale, width, height = frame:GetScale(), frame:GetWidth(), frame:GetHeight()
    if not isSecret(scale) and not isSecret(width) and not isSecret(height)
        and type(scale) == "number" and type(width) == "number" and type(height) == "number" then
        bagHolder:SetSize(width*scale+2*drawerPadding, height*scale+2*drawerPadding)
    end
end

local bagSizeHooks = {}
local function AcquireNativeBags()
    if nativeBags and nativeBags.frame == BagsBar and BagsBar:GetParent() == bagHolder
        and OwnsBagAnchor(BagsBar) and DrawerSafe(bagHolder) and not DrawerGamepad() then return true end
    ReleaseNativeBags()
    if not BagsBar or DrawerGamepad() or BagsBar:GetParent() ~= UIParent
        or not KnownFlag(BagsBar:IsShown(),true) or not DrawerSafe(BagsBar) then return false end
    local points = Dock.ReadNativePoints(BagsBar)
    if not points or #points == 0 then return false end
    -- Only claim Blizzard's own bag bar, not a replacement or independently
    -- anchored third-party bar. Edit Mode/native geometry is retained on release.
    for _, point in ipairs(points) do
        if point[2] ~= UIParent and point[2] ~= MicroButtonAndBagsBar then return false end
    end
    if not bagHolder then
        bagHolder = CreateFrame("Frame", nil, Dock.Canvas)
        bagHolder:SetFrameStrata("HIGH")
        bagHolder:SetClampedToScreen(true)
        Dock.Theme.PaintPanel(bagHolder)
        bagHolder:Hide()
    end
    if not DrawerSafe(bagHolder) then return false end
    nativeBags = { frame = BagsBar, parent = BagsBar:GetParent(), points = points }
    local ok = pcall(function()
        BagsBar:SetParent(bagHolder)
        BagsBar:ClearAllPoints()
        BagsBar:SetPoint("BOTTOMLEFT",bagHolder,"BOTTOMLEFT",drawerPadding,drawerPadding)
    end)
    if not ok or not DrawerSafe(bagHolder) then ReleaseNativeBags(); return false end
    NativeBagsSize()
    if not bagSizeHooks[BagsBar] then
        bagSizeHooks[BagsBar] = true
        BagsBar:HookScript("OnSizeChanged", function()
            if nativeBags and not InCombatLockdown() and DrawerSafe(bagHolder) then NativeBagsSize() end
        end)
    end
    return true
end

local function ReleaseMicroMenu()
    if managedMenu and managedMenu:GetParent() == drawer then managedMenu:ResetMicroMenuPosition() end
    managedMenu = nil
    if drawer then drawer:Hide() end
end

local function AcquireMicroMenu()
    local native = MicroMenu
    if managedMenu and managedMenu == native and managedMenu:GetParent() == drawer
        and DrawerSafe(drawer) and not DrawerGamepad() then return true end
    ReleaseMicroMenu()
    if DrawerGamepad() or not (native and native.OverrideMicroMenuPosition and native.ResetMicroMenuPosition
        and native:GetParent() == MicroMenuContainer and DrawerSafe(native) and DrawerSafe(drawer)) then return false end
    managedMenu = native
    -- Native override/reset APIs keep Blizzard responsible for special-mode layout.
    local ok = pcall(native.OverrideMicroMenuPosition,native,drawer,"BOTTOMLEFT",drawer,"BOTTOMLEFT",drawerPadding,drawerPadding,false)
    if not ok then
        if native:GetParent() == drawer then ReleaseMicroMenu()
        elseif native:GetParent() == MicroMenuContainer then
            -- Override can set the scale before parenting. Undo partial changes.
            native:ResetMicroMenuPosition()
            managedMenu = nil
        else managedMenu = nil end
        return false
    end
    if native:GetParent() ~= drawer or not DrawerSafe(drawer) then ReleaseMicroMenu(); return false end
    return true
end

-- Some special UI/device changes can transfer the actual native widgets.
-- Ask the ordinary OOC recovery path to re-evaluate ownership only on a
-- meaningful transition. Never reparent or run Edit Mode from this event.
local function WatchParity()
    if not parityWatcher then
        parityWatcher = CreateFrame("Frame")
        parityWatcher:SetScript("OnEvent", function(_, event)
            if not optionsSettings then return end
            local bagLost = nativeBags and (nativeBags.frame ~= BagsBar or nativeBags.frame:GetParent() ~= bagHolder
                or not OwnsBagAnchor(nativeBags.frame) or not DrawerSafe(bagHolder) or DrawerGamepad())
            local microLost = managedMenu and (managedMenu ~= MicroMenu or managedMenu:GetParent() ~= drawer
                or not DrawerSafe(drawer) or DrawerGamepad())
            local configurationTransition = event ~= "PLAYER_REGEN_DISABLED" and event ~= "PLAYER_REGEN_ENABLED"
            if bagLost or microLost or event == "GAME_PAD_ACTIVE_CHANGED"
                or configurationTransition and (bagStatus or microMenuStatus) then RefreshParity() end
        end)
    end
    for _, event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD",
        "GAME_PAD_ACTIVE_CHANGED","UPDATE_OVERRIDE_ACTIONBAR","UPDATE_VEHICLE_ACTIONBAR",
        "UPDATE_POSSESS_BAR","PET_BATTLE_OPENING_START","PET_BATTLE_CLOSE","EDIT_MODE_LAYOUTS_UPDATED"}) do
        pcall(parityWatcher.RegisterEvent,parityWatcher,event)
    end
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
    local log=optionsButton.logToggle
    PlaceLogIcon(log,optionsButton,optionsRect,layout.health)
    ShowIconButton(optionsButton, optionsRect)
    local wantMicro = Dock.Layout.Managed(settings,"dockMicroMenu")
    local wantBags = Dock.Layout.Managed(settings,"hideBlizzardBagBar")
    if wantMicro and AcquireMicroMenu() then
        microMenuStatus = nil
        ShowIconButton(menuButton, layout.menu)
        drawer:ClearAllPoints()
        drawer:SetPoint("BOTTOMLEFT", menuButton, "TOPLEFT", 0, 6)
        local scale = managedMenu:GetScale()
        drawer:SetSize(managedMenu:GetWidth() * scale + 2 * drawerPadding, managedMenu:GetHeight() * scale + 2 * drawerPadding)
        if not DrawerSafe(drawer) then
            ReleaseMicroMenu()
            menuButton:Hide()
            microMenuStatus = "WoW game menu retained for combat access."
        end
    else
        ReleaseMicroMenu()
        menuButton:Hide()
        microMenuStatus = wantMicro and "WoW game menu retained for combat access." or nil
    end

    if ToggleAllBags or ToggleBackpack then
        ShowIconButton(bagsButton, layout.bags)
        if wantBags and AcquireNativeBags() then
            bagStatus = nil
            bagHolder:ClearAllPoints()
            bagHolder:SetPoint("BOTTOMRIGHT",bagsButton,"TOPRIGHT",0,6)
            NativeBagsSize()
            if not DrawerSafe(bagHolder) then
                ReleaseNativeBags()
                bagStatus = "WoW bag slots retained for safe access."
            end
        else
            ReleaseNativeBags()
            bagStatus = wantBags and "WoW bag slots retained for safe access." or nil
        end
    else
        ReleaseNativeBags()
        bagsButton:Hide()
        bagStatus = nil
    end
    if not mountButton then mountButton = BuildMountButton() end
    PlaceIconButton(mountButton, layout.warhorse)
    mountButton.activeMountControl = true
    for _, event in ipairs({ "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        pcall(mountButton.RegisterEvent, mountButton, event)
    end
    mountButton:RegisterEvent("SPELLS_CHANGED")
    mountButton:RegisterEvent("PLAYER_REGEN_ENABLED")
    RefreshMount(mountButton)
    PlaceFlightStop()
    WatchParity()

    Dock.Appearance:SetGroup("utilities", { layout.menu, layout.options, layout.bags, layout.warhorse, log },
        { menuButton, optionsButton, bagsButton, mountButton }, function() return drawer:IsShown() end)
end

function Controls:CloseMenu()
    if drawer and DrawerSafe(drawer) then drawer:Hide()
    elseif managedMenu then RefreshParity() end
end

function Controls:PaintEditModePreview(parent, layout)
    parent.utilityTabs = parent.utilityTabs or {}
    for key, source in pairs({ menu = menuButton, options = optionsButton, bags = bagsButton, warhorse = mountButton }) do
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
        if source==optionsButton then
            local log=source.logToggle
            if not log.ghost then
                log.ghost=CreateFrame("Frame",nil,tab)
                log.ghost:EnableMouse(false)
                CreateLogArt(log.ghost)
            end
            PlaceLogIcon(log.ghost,tab,layout.options,layout.health)
            log.SyncGhost()
        end
    end
end

function Controls:Relinquish()
    if InCombatLockdown() then return nil, "The menu and bag row can be restored when combat ends." end
    if flightStop then flightStop:UnregisterAllEvents() flightStop:Hide() end
    if parityWatcher then parityWatcher:UnregisterAllEvents() end
    ReleaseNativeBags()
    ReleaseMicroMenu()
    microMenuStatus, bagStatus = nil, nil
    optionsSettings = nil
    if drawer then
        drawer:Hide()
        menuButton:Hide()
        optionsButton:Hide()
        bagsButton:Hide()
    end
    if mountButton then
        mountButton:SetAttribute("spell1", nil)
        mountButton.mountID, mountButton.activeMountControl = nil, nil
        mountButton:UnregisterAllEvents()
        mountButton:Hide()
    end
    return true
end
