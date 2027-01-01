local _, Dock = ...
local ActionButtons = {}
Dock.ActionButtons = ActionButtons

local slotsPerBar = 12
-- Blizzard MultiActionBars.lua defines the native page for each multibar.
local pages = { 1, 6, 5, 3, 4, 13, 14, 15 }
local rows = {}
local editingRow
for number, page in ipairs(pages) do
    rows[number] = {
        firstSlot = (page - 1) * slotsPerBar + 1,
        command = number == 1 and "ACTIONBUTTON" or ("MULTIACTIONBAR" .. (number - 1) .. "BUTTON"),
        buttons = {},
        count = 0,
    }
end

-- Manual pages take precedence over a class bonus bar. The secure macro option
-- "bonusbar" is Blizzard's mapping for forms, stances and stealth on this client.
-- Distinct tokens also fire when switching between two different bonus forms.
local pageDriver = "[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;"
    .. "[bonusbar:1]b1;[bonusbar:2]b2;[bonusbar:3]b3;[bonusbar:4]b4;[bonusbar:5]b5;1"
local pageChanged = [[
    if not newstate then return end
    local page = tonumber(newstate) or GetBonusBarIndex() or 1
    self:SetAttribute("fd-page", page)
    control:ChildUpdate("state", page)
]]
local syncPage = [[control:ChildUpdate("state", self:GetAttribute("fd-page") or 1)]]
local mainPageCount = 12
local owned = {}
local ownBindingCommands = {}
local library = LibStub and LibStub("LibActionButton-1.0", true)
local interface = select(4, GetBuildInfo())
local useForeverLoC = interface >= 16001 and interface < 20000
    and C_ActionBar.GetActionLossOfControlCooldownInfo
local keysPending, lockPending, gridPending
local hideMacroNames = false
local isSecret = issecretvalue or function() return false end

function ActionButtons:CheckStorageSlots(number, first, last)
    local row = rows[number]
    if not row then return nil, "Extra button storage is unavailable." end
    for slot = row.firstSlot + first - 1, row.firstSlot + last - 1 do
        local ok, hasAction = false, nil
        if type(HasAction) == "function" then
            ok, hasAction = pcall(HasAction, slot)
        elseif type(GetActionInfo) == "function" then
            local kind
            ok, kind = pcall(GetActionInfo, slot)
            if not isSecret(kind) then hasAction = kind ~= nil end
        end
        if not ok or isSecret(hasAction) or type(hasAction) ~= "boolean" then
            return nil, "Could not check the actions already on Bar " .. number .. "."
        end
        if hasAction then return nil, ("Slots %d–%d on WoW Action Bar %d already contain actions."):format(first, last, number) end
    end
    return true
end

local function ForeverLoC(button)
    if button.action and button.action > 0 then
        return C_ActionBar.GetActionLossOfControlCooldownInfo(button.action)
    end
end

local function FontDefinition(object, actual)
    local font, size, flags = object:GetFont()
    local face = Dock.Fonts.Face("actions", font)
    local treatment = Dock.Fonts.Flags("actions", flags, false, face)
    -- LibActionButton applies its font config via an unguarded SetFont.
    -- Render Slug only through the guarded owned-label path below.
    return { font = face, size = Dock.Fonts.Size(size, "actions"), flags = actual and treatment or Dock.Fonts.WithoutSlug(treatment) }
end

local function ApplyActionFonts(button)
    for _,item in ipairs({{button.HotKey,NumberFontNormalSmallGray},{button.Count,NumberFontNormal},{button.Name,GameFontHighlightSmallOutline}}) do
        if item[1] and item[2] then
            local font=FontDefinition(item[2],true)
            if Dock.Fonts.HasFlag(font.flags,"SLUG") then
                Dock.Fonts.ApplyFont(item[1],font.font,font.size,font.flags,"actions")
            else
                Dock.Fonts.Shadow(item[1],"actions")
            end
        end
    end
end

local function ButtonConfig(row, command)
    return {
        keyBoundTarget = command,
        keyBoundClickButton = "Keybind",
        showGrid = row == editingRow or not row.hideEmpty or KeybindFrames_InQuickKeybindMode() == true,
        flyoutDirection = row.flyoutDirection,
        actionButtonUI = true,
        spellCastVFX = true,
        hideElements = { macro = hideMacroNames, border = row.customBorder or false },
        colors = { range = { 0.65, 0.35, 0.35 } },
        text = {
            hotkey = { font = FontDefinition(NumberFontNormalSmallGray), position = { offsetX = -4, offsetY = -5 } },
            count = { font = FontDefinition(NumberFontNormal), position = { offsetX = -5, offsetY = 5 } },
            macro = { font = FontDefinition(GameFontHighlightSmallOutline) },
        },
    }
end

local function RefreshConfig(row, button)
    local showGrid = row == editingRow or not row.hideEmpty or KeybindFrames_InQuickKeybindMode() == true
    if button.config.showGrid ~= showGrid or button.config.flyoutDirection ~= row.flyoutDirection
        or button.config.keyBoundTarget ~= button.fdCommand
        or button.config.hideElements.border ~= (row.customBorder or false)
        or button.config.hideElements.macro ~= hideMacroNames then
        button:UpdateConfig(ButtonConfig(row, button.fdCommand))
        ApplyActionFonts(button)
    end
end

function ActionButtons:SetHideMacroNames(hidden)
    if hideMacroNames == hidden then return end
    hideMacroNames = hidden
    for _, row in ipairs(rows) do
        for index = 1, row.count do RefreshConfig(row, row.buttons[index]) end
    end
end

local function PrepareButton(row, holder, number, index, command)
    local name = "ForeverDockAction" .. number .. "Button" .. index
    local button = row.buttons[index]
    if not button then
        button = library:CreateButton(index, name, holder, ButtonConfig(row, command))
        ApplyActionFonts(button)
        row.buttons[index] = button
        -- LAB 171 disables LoC for non-Retail clients. Forever supplies both the
        -- native active/replacement flags and the duration object consumed by LAB.
        if useForeverLoC then button.GetLoCCooldownInfo = ForeverLoC end
        ownBindingCommands["CLICK " .. name .. ":Keybind"] = true
        button:Hide()
    end
    button:SetAttribute("buttonlock", GetCVarBool("lockActionBars"))
    button:SetAttribute("unlockedpreventdrag", true)
    button:SetAttribute("checkselfcast", true)
    button:SetAttribute("checkfocuscast", true)
    button:SetAttribute("checkmouseovercast", true)
    if not button.fdTrim then button.fdTrim, button.fdMask = Dock.Theme.SkinActionButton(button, 0.64) end
    button.fdTrim:SetAlpha(0.82)

    -- During Blizzard's keybinding mode a plain overlay handles the input. Hovering
    -- selects the same saved command as hovering the corresponding stock button.
    local overlay = button.fdKeybindOverlay
    if not overlay then
        overlay = CreateFrame("Button", nil, button, "QuickKeybindButtonTemplate")
        Dock.Theme.MaskActionTextures(overlay)
        button.fdKeybindOverlay = overlay
    end
    overlay.commandName = command
    overlay:RegisterForClicks("AnyUp")
    overlay:SetAllPoints(button)
    overlay.QuickKeybindHighlightTexture:SetAllPoints(overlay)
    overlay:DoModeChange(true)
    overlay:SetShown(KeybindFrames_InQuickKeybindMode())
    button.fdCommand = command
    return button
end

-- Only the visible row borrows the native keys. The secure show/hide handlers also
-- run when a target switch swaps bars in combat. The underlying bindings are never saved or edited.
local function UpdateBindings(row)
    local owner = row.bindingOwner
    local lines = { "self:ClearBindings()" }
    for index = 1, row.count do
        local button = row.buttons[index]
        local command, name = button.fdCommand, button:GetName()
        for _, key in ipairs({ GetBindingKey(command) }) do
            local active = GetBindingAction(key, true)
            -- A key may just have moved from another dock slot. Its old override
            -- is still effective until the rebuilt secure bindings take effect.
            if active == command or ownBindingCommands[active] then
                lines[#lines + 1] = ("self:SetBindingClick(false, %q, %q, 'Keybind')"):format(key, name)
            end
        end
    end
    local script = table.concat(lines, "\n")
    if row.bindingScript ~= script then
        row.bindingScript = script
        owner:SetAttribute("_onshow", script)
        if owner:IsVisible() then owner:Execute(script) end
    end
end

local function DeactivateButton(number, button)
    button:Hide()
    if owned[button] then
        -- An inactive slot must remain empty on subsequent secure page changes.
        if number == 1 then
            for page = 1, mainPageCount do button:SetState(page, "empty") end
        else
            button:SetState(0, "empty")
        end
    end
    owned[button] = nil
end

local function AnchorHeader(row, holder, number)
    if not row.header then
        row.header = CreateFrame("Frame", "ForeverDockAction" .. number .. "Header", holder, "SecureHandlerStateTemplate")
        row.header:Hide()
        row.bindingOwner = CreateFrame("Frame", nil, row.header, "SecureHandlerShowHideTemplate")
        row.bindingOwner:SetAttribute("_onhide", "self:ClearBindings()")
    end
    if row.holder ~= holder then
        if row.header:GetParent() ~= holder then
            row.header:Hide()
            row.header:SetParent(holder)
        end
        row.header:ClearAllPoints()
        row.header:SetAllPoints(holder)
        row.holder = holder
    end
end

-- LAB config owns the keybind, stack and macro labels. Its separate cooldown
-- widgets may only exist after assignment. Keep their native countdown sizes.
local function StyleCountdown(cooldown)
    if cooldown and cooldown.GetCountdownFontString then
        Dock.Fonts.Style(cooldown:GetCountdownFontString(), "actions", true)
    end
end

function ActionButtons:InspectFonts(number, label, inspect)
    local row = rows[number]
    local button = row and row.count > 0 and row.buttons[1]
    if not button then return end
    inspect(label .. " key", "actions", button.HotKey)
    inspect(label .. " count", "actions", button.Count)
    inspect(label .. " macro", "actions", button.Name)
    if button.cooldown and button.cooldown.GetCountdownFontString then
        inspect(label .. " timer", "actions", button.cooldown:GetCountdownFontString())
    end
end

function ActionButtons:Place(holder, number, rect)
    local row = rows[number]
    if not row or not library then return nil, "The action button library or row is unavailable." end
    if InCombatLockdown() then return nil, "Action buttons can be placed after combat." end
    row.hideEmpty = rect.hideEmpty
    row.flyoutDirection = rect.y + rect.height / 2 > Dock.Canvas:GetHeight() / 2 and "DOWN" or "UP"

    AnchorHeader(row, holder, number)
    local needsPageSync = false
    for index = 1, rect.count do
        local source, sourceIndex = row, index
        if index > slotsPerBar then
            source = rows[rect.storageBar]
            sourceIndex = Dock.Layout.FloatingStorageSlots[rect.storageRole][index - slotsPerBar]
        end
        local command = source.command .. sourceIndex
        local slot = source.firstSlot + sourceIndex - 1
        local button = row.buttons[index]
        if not button or button.fdCommand ~= command then
            button = PrepareButton(row, row.header, number, index, command)
        end
        RefreshConfig(row, button)
        if not owned[button] or button.fdSlot ~= slot then
            owned[button] = true
            button.fdSlot = slot
            if number == 1 then
                for page = 1, mainPageCount do
                    local action = index > slotsPerBar and slot or (page - 1) * slotsPerBar + index
                    button:SetState(page, "action", action)
                end
                needsPageSync = true
            else
                button:SetState(0, "action", slot)
            end
        end
        Dock.Fonts.Shadow(button.HotKey, "actions")
        Dock.Fonts.Shadow(button.Count, "actions")
        Dock.Fonts.Shadow(button.Name, "actions")
        StyleCountdown(button.cooldown)
        StyleCountdown(button.chargeCooldown)
        StyleCountdown(button.lossOfControlCooldown)
        local scale = rect.buttonSize / button:GetWidth()
        local position = rect.positions and rect.positions[index]
        local x = position and position.x or (index - 1) * (rect.buttonSize + rect.gap)
        local y = position and position.y or 0
        if button.fdScale ~= scale or button.fdX ~= x or button.fdY ~= y then
            button:SetScale(scale)
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", row.header, "BOTTOMLEFT", x / scale, y / scale)
            button.fdScale, button.fdX, button.fdY = scale, x, y
        end
        if not button:IsShown() then button:Show() end
    end
    for index = rect.count + 1, row.count do DeactivateButton(number, row.buttons[index]) end
    row.count = rect.count
    if number == 1 and not row.paging then
        row.header:SetAttribute("_onstate-page", pageChanged)
        row.header:SetAttribute("state-page", SecureCmdOptionParse(pageDriver))
        RegisterStateDriver(row.header, "page", pageDriver)
        row.paging = true
    end
    if needsPageSync then row.header:Execute(syncPage) end
    UpdateBindings(row)
    if not row.header:IsShown() then row.header:Show() end
    return true
end

function ActionButtons:StyleRow(number, style)
    local row = rows[number]
    row.customBorder = style ~= "Native"
    for i = 1, row.count do
        local button = row.buttons[i]
        RefreshConfig(row, button)
        Dock.ActionStyles.Button(button, style)
    end
end

function ActionButtons:Release(number)
    if InCombatLockdown() then return nil, "Action buttons can be released after combat." end
    local row = rows[number]
    if row and row.header then
        row.header:Hide()
        if row.paging then
            UnregisterStateDriver(row.header, "page")
            row.header:SetAttribute("state-page", nil)
            row.paging = nil
        end
        row.count = 0
        -- A layout exception can occur before Place commits row.count.
        for _, button in ipairs(row.buttons) do
            DeactivateButton(number, button)
        end
    end
    return true
end

-- Use the same secure states as the placed buttons, including borrowed extra slots.
function ActionButtons:GetPlacedSlots(settings)
    local slots, seen, nativePages = {}, {}, {}
    for number, page in ipairs(pages) do
        if rows[number].count == 0 then nativePages[page] = true end
    end
    local pagedLabel
    local function collect(number, label, page)
        local row = rows[number]
        if not row then return end
        if number == 1 and page == 1 then pagedLabel = label end
        for index = 1, row.count do
            local kind, slot = row.buttons[index]:GetAction(number == 1 and page or 0)
            if kind == "action" and not seen[slot] then
                seen[slot] = true
                slots[#slots + 1] = {slot = slot, label = label, index = index}
            end
        end
    end
    for _, part in ipairs(Dock.Layout.DockedBars) do
        collect(Dock.Layout.GetDockedBar(settings, part.key).bar, "Center dock / " .. part.label, 1)
    end
    if settings.offenseBarEnabled then collect(settings.floatingSources.offense, "Offensive", 1) end
    if settings.healingBarEnabled then collect(settings.floatingSources.healing, "Support", 1) end
    -- A page may alias a dedicated bar. Prefer that bar's own name in the report.
    if pagedLabel then
        for page = 2, mainPageCount do
            if not nativePages[page] then collect(1, pagedLabel .. " (page " .. page .. ")", page) end
        end
    end
    return slots
end

function ActionButtons:GetEditModeIcon(number, index)
    local row = rows[number]
    local button = row and row.buttons[index]
    local icon = button and button.icon
    if not (icon and icon:IsShown()) then return end
    local asset = icon:GetTexture()
    if not isSecret(asset) then return asset end
end

function ActionButtons:SetEditingBar(number)
    local nextRow = rows[number]
    if editingRow == nextRow then return end
    local previous = editingRow
    editingRow = nextRow
    for _, row in pairs({previous, nextRow}) do
        for i = 1, row.count do RefreshConfig(row, row.buttons[i]) end
    end
end

function ActionButtons:SetHideEmpty(number, hidden)
    if InCombatLockdown() then return nil, "Empty slot changes can be applied after combat." end
    local row = rows[number]
    if not row or row.count == 0 then return nil, "This action bar is inactive." end
    row.hideEmpty = hidden
    for index = 1, row.count do
        RefreshConfig(row, row.buttons[index])
    end
    return true
end

function ActionButtons:OwnsButton(button)
    return owned[button] == true
end

local function UpdateQuickKeybindOverlays()
    if InCombatLockdown() then
        gridPending = true
        return
    end
    local enabled = KeybindFrames_InQuickKeybindMode()
    for _, row in pairs(rows) do
        for index, button in ipairs(row.buttons) do
            if button.fdKeybindOverlay then button.fdKeybindOverlay:SetShown(enabled) end
            if index <= row.count then RefreshConfig(row, button) end
        end
    end
end
EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeEnabled", UpdateQuickKeybindOverlays, ActionButtons)
EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeDisabled", UpdateQuickKeybindOverlays, ActionButtons)

local events = CreateFrame("Frame")
events:RegisterEvent("UPDATE_BINDINGS")
events:RegisterEvent("CVAR_UPDATE")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "UPDATE_BINDINGS" then keysPending = true end
    if event == "CVAR_UPDATE" and name == "lockActionBars" then lockPending = true end
    if InCombatLockdown() or not (keysPending or lockPending or gridPending) then return end
    local keys, lock, grid = keysPending, lockPending, gridPending
    keysPending, lockPending, gridPending = nil, nil, nil
    if grid then UpdateQuickKeybindOverlays() end
    for _, row in pairs(rows) do
        if keys and row.count > 0 then UpdateBindings(row) end
        if lock then
            for _, button in ipairs(row.buttons) do button:SetAttribute("buttonlock", GetCVarBool("lockActionBars")) end
        end
    end
end)
