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
local events, holder, stockParking, stock, previousParent, rect
local buttons, shown = {}, 0
local activeKind, formDriver, formsPending
local isSecret = issecretvalue or function() return false end

function ClassControls:GetDescription()
    local name, class = UnitClass("player")
    local definition = classes[class]
    return (name or "Player") .. " · " .. (definition and definition[2] or "No permanent class bar")
end

local function Refresh()
    if not rect or formsPending then return end
    for i = 1, shown do
        local button = buttons[i]
        local texture, active, usable, spellID = GetShapeshiftFormInfo(i)
        button.icon:SetTexture(texture)
        if not isSecret(active) then button:SetChecked(active == true or active == 1) end
        if not isSecret(usable) then
            local tint = (usable == true or usable == 1) and 1 or 0.4
            button.icon:SetVertexColor(tint, tint, tint)
        end
        if not isSecret(spellID) and spellID and C_Spell and C_Spell.GetSpellCooldownDuration then
            local duration = C_Spell.GetSpellCooldownDuration(spellID)
            if duration then button.cooldown:SetCooldownFromDurationObject(duration) else button.cooldown:Clear() end
        else
            button.cooldown:Clear()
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
    Dock.Theme.SkinActionButton(button, 0.7)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetShapeshift(i)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    buttons[i] = button
    return button
end

local function LayoutForms()
    if not rect then return end
    if InCombatLockdown() then
        formsPending = true
        return
    end
    formsPending = nil
    local count = GetNumShapeshiftForms()
    local gap = math.min(4, rect.width / (math.max(1, count) * 5))
    local size = math.min(rect.height - 1, (rect.width - 6 - (count - 1) * gap) / math.max(1, count))
    local start = (rect.width - count * size - (count - 1) * gap) / 2
    for i = 1, count do
        local b = buttons[i] or NewButton(i)
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        b:SetAttribute("spell", spellID)
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", start + (i - 1) * (size + gap), 1)
        b:SetSize(size, size)
        b:Show()
    end
    for i = count + 1, shown do buttons[i]:Hide() end
    shown = count
    if count > 0 and not formDriver then
        RegisterStateDriver(holder, "visibility", "[vehicleui][petbattle][overridebar][possessbar][shapeshift] hide; show")
        formDriver = true
    elseif count == 0 then
        if formDriver then UnregisterStateDriver(holder, "visibility") end
        formDriver = nil
        holder:Hide()
    end
    Refresh()
end

local function PlaceForms(area)
    if not area or not StanceBar then return true end
    if not events then
        holder = CreateFrame("Frame", nil, Dock.Canvas, "SecureHandlerStateTemplate")
        holder:EnableMouse(false)
        holder:Hide()
        stockParking = CreateFrame("Frame", nil, UIParent)
        stockParking:Hide()
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", function(_, event)
            if event == "UPDATE_SHAPESHIFT_FORMS" or (event == "PLAYER_REGEN_ENABLED" and formsPending) then
                LayoutForms()
            elseif event ~= "PLAYER_REGEN_ENABLED" then
                Refresh()
            end
        end)
    end
    if not stock then
        stock, previousParent = StanceBar, StanceBar:GetParent()
        stock:SetParent(stockParking)
        events:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
        events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
        events:RegisterEvent("UPDATE_SHAPESHIFT_COOLDOWN")
        events:RegisterEvent("UPDATE_SHAPESHIFT_USABLE")
        events:RegisterEvent("ACTIONBAR_UPDATE_USABLE")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    rect = area
    Dock.Place(holder, rect)
    LayoutForms()
    ClassControls.frame, ClassControls.area = holder, rect
    return true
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
        if stock then
            events:UnregisterAllEvents()
            if formDriver then UnregisterStateDriver(holder, "visibility") end
            holder:Hide()
            if stock:GetParent() == stockParking then stock:SetParent(previousParent) end
            stock, previousParent, rect, formDriver, formsPending = nil, nil, nil, nil, nil
        end
    else
        local ok, reason = Dock.NativeClassBar:Relinquish()
        if not ok then return nil, reason end
    end
    self.frame, self.area, activeKind = nil, nil, nil
    return true
end
