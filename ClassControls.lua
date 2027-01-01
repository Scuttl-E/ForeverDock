local _, Dock = ...

local ClassControls = {}
Dock.ClassControls = ClassControls
local classes = {
    PALADIN = { "forms", "Auras" },
    WARRIOR = { "forms", "Learned stances" },
    DRUID = { "forms", "Learned forms" },
    ROGUE = { "forms", "Stealth when available" },
    PRIEST = { "forms", "Shadowform when available" },
    HUNTER = { "pet", "Pet commands when a pet is active" },
    WARLOCK = { "pet", "Demon commands when a demon is active" },
    SHAMAN = { "totem", "Totem controls when unlocked" },
}
local events, holder, stockParking, keybindGate, stock, previousParent, rect
local buttons, shown = {}, 0
local activeKind, formDriver, formsPending, keybindPending, fallbackReason
local callbacksRegistered, constructionFailed
local isSecret = issecretvalue or function() return false end
local special = "[vehicleui][petbattle][overridebar][possessbar][shapeshift]"

function ClassControls:GetDescription()
    local name, class = UnitClass("player")
    local definition = classes[class]
    return (name or "Player") .. " · " .. (definition and definition[2] or "No permanent class bar")
end

function ClassControls:Status()
    if fallbackReason then return fallbackReason end
    if activeKind and activeKind ~= "forms" and Dock.NativeClassBar.Status then
        return Dock.NativeClassBar:Status()
    end
end

local function PublicSpell(spell)
    return not isSecret(spell) and type(spell) == "number" and spell > 0
end

local function FormList()
    local ok, result = pcall(function()
        local count = GetNumShapeshiftForms()
        if isSecret(count) or type(count) ~= "number" or count < 0 or count > 10 or count % 1 ~= 0 then
            return nil
        end
        local spells = {}
        for i = 1, count do
            local _, _, _, spell = GetShapeshiftFormInfo(i)
            if not PublicSpell(spell) then return nil end
            spells[i] = spell
        end
        return spells
    end)
    if ok then return result end
end

local function Refresh()
    if not rect or not stock then return end
    for i = 1, shown do
        local button = buttons[i]
        local ok, texture, active, usable, spellID = pcall(GetShapeshiftFormInfo, i)
        -- A changed forms list may point at a different spell before protected
        -- attributes can be rebuilt. The visible icon must describe the
        -- assigned spell, not the new index. Existing matched forms still refresh.
        local matches = ok and PublicSpell(spellID) and spellID == button.fdSpellID
        button.fdMatchesIndex = matches
        if matches then
            button.icon:SetTexture(texture)
            if not isSecret(active) then button:SetChecked(active == true or active == 1) end
            if not isSecret(usable) then
                local tint = (usable == true or usable == 1) and 1 or 0.4
                button.icon:SetVertexColor(tint, tint, tint)
            end
        else
            formsPending = true
            button:SetChecked(false)
            button.icon:SetVertexColor(.42, .42, .42)
        end
        if PublicSpell(button.fdSpellID) and C_Spell and C_Spell.GetSpellCooldownDuration then
            local got, duration = pcall(C_Spell.GetSpellCooldownDuration, button.fdSpellID)
            if got and (isSecret(duration) or duration ~= nil) then
                button.cooldown:SetCooldownFromDurationObject(duration)
            else button.cooldown:Clear() end
        else
            button.cooldown:Clear()
        end
    end
end

local function UpdateQuickKeybinds()
    if InCombatLockdown() then keybindPending = true; return end
    keybindPending = false
    local mode = stock and KeybindFrames_InQuickKeybindMode and KeybindFrames_InQuickKeybindMode()
    local enabled = not isSecret(mode) and mode == true
    for i, button in ipairs(buttons) do
        if button.fdKeybindOverlay then
            button.fdKeybindOverlay:SetShown(enabled and i <= shown)
        end
    end
end

local function NewButton(i)
    local button = CreateFrame("CheckButton", "ForeverDockStanceButton" .. i, holder, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("type", "spell")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.cooldown:SetAllPoints()
    button:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
    button:GetCheckedTexture():SetBlendMode("ADD")
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button.fdForm = true
    button.fdTrim, button.fdMask = Dock.Theme.SkinActionButton(button, 0.7)
    Dock.ActionStyles.Form(button)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.fdMatchesIndex then
            GameTooltip:SetShapeshift(i)
        elseif PublicSpell(self.fdSpellID) and GameTooltip.SetSpellByID then
            GameTooltip:SetSpellByID(self.fdSpellID)
            GameTooltip:AddLine("Form list changed. The dock will update after combat.", 1, .82, .5, true)
        else
            GameTooltip:SetText("Form list changed. The dock will update after combat.")
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    -- Same native Quick Keybind command used by StanceBar and its normal
    -- keybinding editor. The non-action overlay consumes mode clicks so they
    -- cannot activate the secure stance spell during binding.
    if KeybindFrames_InQuickKeybindMode and EventRegistry then
        local overlay = CreateFrame("Button", nil, keybindGate, "QuickKeybindButtonTemplate")
        overlay.commandName = "SHAPESHIFTBUTTON" .. i
        overlay:RegisterForClicks("AnyUp")
        overlay:SetAllPoints(button)
        overlay:SetFrameLevel(button:GetFrameLevel() + 2)
        if overlay.QuickKeybindHighlightTexture then
            overlay.QuickKeybindHighlightTexture:SetAllPoints(overlay)
        end
        overlay:DoModeChange(true)
        overlay:Hide()
        button.fdKeybindOverlay = overlay
    end
    buttons[i] = button
    return button
end

local function RestoreForms(reason)
    local owned = stock ~= nil
    fallbackReason = reason
    if formDriver then
        UnregisterStateDriver(holder, "visibility")
        UnregisterStateDriver(stockParking, "visibility")
        UnregisterStateDriver(keybindGate, "visibility")
    end
    formDriver = nil
    if holder then holder:Hide() end
    if stock and stock:GetParent() == stockParking then stock:SetParent(previousParent) end
    if stockParking then stockParking:Hide() end
    if keybindGate then keybindGate:Hide() end
    stock, previousParent, formsPending = nil, nil, nil
    shown = 0
    for _, button in ipairs(buttons) do button:Hide() end
    UpdateQuickKeybinds()
    ClassControls.frame, ClassControls.area = nil, nil
    if owned and Dock.RequestNativeParityRefresh then Dock:RequestNativeParityRefresh() end
end

local function LayoutForms()
    if not rect then return end
    if InCombatLockdown() then formsPending = true; Refresh(); return end
    formsPending = nil
    if constructionFailed or type(KeybindFrames_InQuickKeybindMode) ~= "function" or not callbacksRegistered then
        RestoreForms("Quick Keybind or secure class controls unavailable; using WoW placement.")
        return true
    end
    local list = FormList()
    if not list then
        RestoreForms("Forms unavailable to the dock; using WoW placement.")
        return true
    end
    local count = #list
    -- Do not park a zero-form native bar: class abilities may become available
    -- while the dock is unable to update its secure children in combat.
    if count == 0 then RestoreForms(nil); return true end
    local native = StanceBar
    if not native or (native.IsForbidden and native:IsForbidden())
        or (not stock and native:GetParent() ~= UIParent) then
        RestoreForms("Native class bar is unavailable for safe placement.")
        return true
    end
    local gap = math.min(4, rect.width / (math.max(1, count) * 5))
    local size = math.min(rect.height - 1, (rect.width - 6 - (count - 1) * gap) / math.max(1, count))
    if size < 1 then RestoreForms("Not enough room for class controls; using WoW placement."); return true end
    local start = (rect.width - count * size - (count - 1) * gap) / 2
    local previouslyOwned = stock ~= nil
    local ok = pcall(function()
        -- Prepare every action before parking the original bar. A construction
        -- or secure assignment failure falls back instead of hiding native controls.
        for i = 1, count do
            local b = buttons[i] or NewButton(i)
            b:SetAttribute("spell", list[i])
            b.fdSpellID = list[i]
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", start + (i - 1) * (size + gap), 1)
            b:SetSize(size, size)
            b:Show()
        end
        for i = count + 1, shown do buttons[i]:Hide() end
        shown = count
        if not stock then
            stock, previousParent = native, native:GetParent()
            stock:SetParent(stockParking)
        end
        if not formDriver then
            -- At special action-bar states the native stance implementation
            -- decides its own shown flag. Do not suppress it behind a hidden
            -- ancestor just because our ordinary combat controls stand down.
            formDriver = true
            RegisterStateDriver(stockParking, "visibility", special .. " show; hide")
            RegisterStateDriver(holder, "visibility", special .. " hide; show")
            -- A combat transition can arrive before the Quick Keybind mode's
            -- disabled callback. Securely suppress the non-action overlays
            -- so a deferred callback never blocks real stance controls.
            RegisterStateDriver(keybindGate, "visibility", "[combat] hide; show")
        end
    end)
    if not ok then
        constructionFailed = true
        RestoreForms("Class controls could not be placed safely; using WoW placement.")
        return true
    end
    fallbackReason = nil
    ClassControls.frame, ClassControls.area = holder, rect
    if not previouslyOwned and Dock.RequestNativeParityRefresh then Dock:RequestNativeParityRefresh() end
    Refresh()
    UpdateQuickKeybinds()
    return true
end

local function PlaceForms(area)
    if not area or not StanceBar then
        if holder then RestoreForms(nil) end
        rect = nil
        return true
    end
    if not events then
        holder = CreateFrame("Frame", nil, Dock.Canvas, "SecureHandlerStateTemplate")
        holder:EnableMouse(false)
        holder:Hide()
        keybindGate = CreateFrame("Frame", nil, holder, "SecureHandlerStateTemplate")
        keybindGate:EnableMouse(false)
        keybindGate:SetAllPoints(holder)
        keybindGate:Hide()
        stockParking = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        stockParking:EnableMouse(false)
        stockParking:SetAllPoints(UIParent)
        stockParking:Hide()
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", function(_, event)
            if not rect then return end
            if event == "UPDATE_SHAPESHIFT_FORMS" or (event == "PLAYER_REGEN_ENABLED" and formsPending) then
                LayoutForms()
            elseif event == "PLAYER_REGEN_ENABLED" then
                if keybindPending then UpdateQuickKeybinds() end
            else
                Refresh()
                -- Cover a transient list change delivered via a normal refresh.
                if formsPending and not InCombatLockdown() then LayoutForms() end
            end
        end)
    end
    if not callbacksRegistered and EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeEnabled", UpdateQuickKeybinds, ClassControls)
        EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeDisabled", UpdateQuickKeybinds, ClassControls)
        callbacksRegistered = true
    end
    -- Keep listening with native placement when no learned forms are present.
    events:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
    events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    events:RegisterEvent("UPDATE_SHAPESHIFT_COOLDOWN")
    events:RegisterEvent("UPDATE_SHAPESHIFT_USABLE")
    events:RegisterEvent("ACTIONBAR_UPDATE_USABLE")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    rect = area
    Dock.Place(holder, rect)
    return LayoutForms()
end

function ClassControls:Apply(layout, mode)
    local definition = classes[select(2, UnitClass("player"))]
    local kind = mode ~= "native" and definition and definition[1] or nil
    if kind ~= activeKind then
        local ok, reason = self:Relinquish()
        if not ok then return nil, reason end
    end
    if not kind then return true end
    if InCombatLockdown() then return nil, "Class controls can be positioned after combat." end
    activeKind = kind
    if kind == "forms" then return PlaceForms(layout.auras) end
    local ok, reason = Dock.NativeClassBar:Apply(kind, layout)
    if ok then self.frame, self.area = Dock.NativeClassBar.frame, Dock.NativeClassBar.area end
    return ok, reason
end

function ClassControls:Relinquish()
    if not activeKind then return true end
    if InCombatLockdown() then return nil, "Class controls can be restored after combat." end
    if activeKind == "forms" then
        if events then events:UnregisterAllEvents() end
        if holder then RestoreForms(nil) end
        rect = nil
    else
        local ok, reason = Dock.NativeClassBar:Relinquish()
        if not ok then return nil, reason end
    end
    self.frame, self.area, activeKind = nil, nil, nil
    return true
end
