local _, Dock = ...
local Companions = {}
Dock.Companions = Companions

local anchor, pet, active, hookedTotems
local hawks, totems = {}, {}
local summonClass, totemAnchor
local auraFilters = { "HARMFUL", "HELPFUL" }
local petAuraCount = 6
local hawkSpell = 1293241
local isSecret = issecretvalue or function() return false end
local isSecretTable = issecrettable or function() return false end

local function RefreshPetAuras()
    local shown = 0
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for _, filter in ipairs(auraFilters) do
            for index = 1, petAuraCount - shown do
                local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "pet", index, filter)
                if not ok or isSecret(aura) or isSecretTable(aura) or not aura then break end
                shown = shown + 1
                local badge = pet.auras[shown]
                badge.icon:SetTexture(aura.icon)
                local shade = filter == "HARMFUL" and 0.26 or 1
                badge.border:SetVertexColor(1, shade, shade)
                local count = aura.applications
                if isSecret(count) then
                    badge.count:SetText(count)
                else
                    badge.count:SetText(count and count > 1 and count or "")
                end
                local expiration, duration = aura.expirationTime, aura.duration
                if not isSecret(expiration) and not isSecret(duration) and expiration and duration and duration > 0 then
                    badge.cooldown:SetCooldown(expiration - duration, duration)
                else
                    badge.cooldown:Clear()
                end
                badge.auraIndex, badge.filter = index, filter
                badge:Show()
            end
        end
    end
    for index = shown + 1, petAuraCount do pet.auras[index]:Hide() end
end

local function RefreshPetPower()
    local _, token = UnitPowerType("pet")
    local maximum = UnitPowerMax("pet")
    local visible = isSecret(maximum) or (type(maximum) == "number" and maximum > 0)
    pet.powerChannel:SetAlpha(visible and 1 or 0)
    if not visible then return end
    local color = not isSecret(token) and PowerBarColor and PowerBarColor[token]
    if color then
        pet.power:SetStatusBarColor(color.r, color.g, color.b)
    else
        pet.power:SetStatusBarColor(0.15, 0.40, 0.67)
    end
    pet.power:SetMinMaxValues(0, maximum)
    pet.power:SetValue(UnitPower("pet"))
end

local function RefreshPet(_, event)
    if not UnitExists("pet") then return end
    if event == "UNIT_AURA" then RefreshPetAuras(); return end
    if event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        RefreshPetPower()
        return
    end
    pet.health:SetMinMaxValues(0, UnitHealthMax("pet"))
    pet.health:SetValue(UnitHealth("pet"))
    pet.percent:SetFormattedText("%.0f%%", UnitHealthPercent("pet", false, CurveConstants.ScaleTo100))
    if event ~= "UNIT_HEALTH" and event ~= "UNIT_MAXHEALTH" then
        pet.nameText:SetText(UnitName("pet"))
        SetPortraitTexture(pet.face, "pet")
        RefreshPetPower()
        RefreshPetAuras()
    end
end

local function CreatePet(parent)
    anchor = CreateFrame("Frame", nil, parent)
    pet = CreateFrame("Button", nil, anchor, "SecureUnitButtonTemplate")
    pet:Hide()
    pet:SetSize(146, 26)
    pet:SetPoint("LEFT", anchor)
    pet:SetFrameStrata("MEDIUM")
    SecureUnitButton_OnLoad(pet, "pet", PetFrame and PetFrame:GetAttribute("menu-function"))
    local channel = CreateFrame("Frame", nil, pet)
    channel:SetPoint("TOPLEFT", 12, -3)
    channel:SetPoint("BOTTOMRIGHT", 0, 8)
    Dock.Theme.Backdrop(channel, "meter")
    local meter = CreateFrame("StatusBar", nil, channel)
    meter:SetPoint("TOPLEFT", 3, -3)
    meter:SetPoint("BOTTOMRIGHT", -3, 3)
    meter:SetStatusBarTexture(Dock.Theme.ResourceFill)
    meter:SetStatusBarColor(0.21, 0.58, 0.18)
    pet.health = meter
    pet.nameText = meter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pet.percent = meter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pet.percent:SetPoint("RIGHT", -3, 0)
    pet.nameText:SetPoint("LEFT", 14, 0)
    pet.nameText:SetPoint("RIGHT", pet.percent, "LEFT", -3, 0)
    pet.nameText:SetJustifyH("LEFT")
    pet.nameText:SetWordWrap(false)
    local powerChannel = CreateFrame("Frame", nil, pet)
    powerChannel:SetPoint("TOPLEFT", channel, "BOTTOMLEFT", 10, 0)
    powerChannel:SetPoint("BOTTOMRIGHT", pet, "BOTTOMRIGHT", 0, 1)
    Dock.Theme.Backdrop(powerChannel, "meter")
    local power = CreateFrame("StatusBar", nil, powerChannel)
    power:SetPoint("TOPLEFT", 3, -1)
    power:SetPoint("BOTTOMRIGHT", -3, 1)
    power:SetStatusBarTexture(Dock.Theme.ResourceFill)
    pet.powerChannel, pet.power = powerChannel, power
    local picture = CreateFrame("Frame", nil, pet)
    picture:SetFrameLevel(meter:GetFrameLevel() + 1)
    picture:SetPoint("LEFT")
    picture:SetSize(26, 26)
    pet.face = picture:CreateTexture(nil, "ARTWORK")
    pet.face:SetPoint("CENTER")
    pet.face:SetSize(23, 23)
    local rim = picture:CreateTexture(nil, "OVERLAY")
    rim:SetAllPoints()
    Dock.Theme.SetTexture(rim, Dock.Theme.PortraitRing)
    pet.auras = {}
    for index = 1, petAuraCount do
        local badge = CreateFrame("Frame", nil, pet)
        badge:SetPoint("BOTTOMLEFT", pet, "TOPLEFT", 4 + (index - 1) * 22, 2)
        badge:SetSize(20, 20)
        badge.icon = badge:CreateTexture(nil, "ARTWORK")
        badge.icon:SetAllPoints()
        badge.border = badge:CreateTexture(nil, "OVERLAY")
        badge.border:SetAllPoints()
        Dock.Theme.SetTexture(badge.border, Dock.Theme.PortraitRing)
        local mask = badge:CreateMaskTexture()
        mask:SetAtlas("CircleMask")
        mask:SetAllPoints()
        badge.icon:AddMaskTexture(mask)
        badge.cooldown = CreateFrame("Cooldown", nil, badge, "CooldownFrameTemplate")
        badge.cooldown:SetAllPoints()
        badge.count = badge.cooldown:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        badge.count:SetPoint("BOTTOMRIGHT", 1, 0)
        badge:EnableMouse(true)
        badge:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if self.filter == "HARMFUL" then
                GameTooltip:SetUnitDebuff("pet", self.auraIndex)
            else
                GameTooltip:SetUnitBuff("pet", self.auraIndex)
            end
            GameTooltip:Show()
        end)
        badge:SetScript("OnLeave", function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        badge:SetScript("OnHide", badge:GetScript("OnLeave"))
        badge:Hide()
        pet.auras[index] = badge
    end
    pet:SetScript("OnShow", RefreshPet)
    pet:SetScript("OnEvent", RefreshPet)
end

local function TickSummon(frame, elapsed)
    frame.elapsed = frame.elapsed + elapsed
    if frame.elapsed < 0.1 then return end
    frame.elapsed = 0
    local remaining = GetTotemTimeLeft(frame.slot)
    if isSecret(remaining) or type(remaining) == "number" then
        frame.time:SetFormattedText("%.0f", remaining)
    else
        frame.time:SetText("")
    end
end

local function CreateSummonBadge(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:Hide()
    frame:EnableMouse(false)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetAllPoints()
    local mask = frame:CreateMaskTexture()
    mask:SetAtlas("CircleMask")
    mask:SetAllPoints()
    frame.icon:AddMaskTexture(mask)
    local rim = frame:CreateTexture(nil, "OVERLAY")
    rim:SetAllPoints()
    Dock.Theme.SetTexture(rim, Dock.Theme.PortraitRing)
    frame.time = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    frame.time:SetPoint("BOTTOM", frame, "BOTTOM", 0, -1)
    frame:SetScript("OnUpdate", TickSummon)
    return frame
end

-- Blizzard resolves protected summon state and updates this pool even while
-- its player frame is parked. Keep the native buttons and their layout intact.
local function ShowSummon(frame, source)
    if source then
        frame.icon:SetTexture(source.Icon.Texture:GetTexture())
        frame.elapsed = 1
        TickSummon(frame, 0)
        frame:Show()
    else
        frame:Hide()
    end
end

local function RefreshSummons(native)
    if not summonClass then return end
    local slots = {}
    local hunter = summonClass == "HUNTER"
    local hawkIcon = hunter and C_Spell.GetSpellTexture(hawkSpell)
    local hawkName = hunter and C_Spell.GetSpellName(hawkSpell)
    for source in native.totemPool:EnumerateActive() do
        local slot = source.slot
        if slot and source:IsShown() then
            if not hunter then
                slots[slot] = source
            else
                local _, _, _, _, icon, _, spell = GetTotemInfo(slot)
                -- Secret icon and time values can be passed directly to WoW's widgets.
                if (not isSecret(spell) and spell and spell ~= 0 and hawkName and C_Spell.GetSpellName(spell) == hawkName)
                    or (not isSecret(icon) and hawkIcon and icon == hawkIcon)
                    or (isSecret(icon) and (isSecret(spell) or not spell or spell == 0)) then
                    slots[slot] = source
                end
            end
        end
    end
    if not hunter then
        for _, badge in ipairs(totems) do ShowSummon(badge, slots[badge.slot]) end
        return
    end
    -- An expiring left hawk must not move the surviving right hawk.
    for _, frame in ipairs(hawks) do
        if not slots[frame.slot] then frame.slot = nil end
    end
    for _, frame in ipairs(hawks) do
        if not frame.slot then
            for _, slot in ipairs(STANDARD_TOTEM_PRIORITIES) do
                if slots[slot] and slot ~= hawks[1].slot and slot ~= hawks[2].slot then
                    frame.slot = slot
                    break
                end
            end
        end
        ShowSummon(frame, slots[frame.slot])
    end
end

local function ApplyPet(parent, rect)
    if not pet then CreatePet(parent) end
    Dock.Place(anchor, rect)
    pet:SetScale(rect.height / 26)
    if not active then
        active = true
        for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_PORTRAIT_UPDATE",
            "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_AURA" }) do
            pet:RegisterUnitEvent(event, "pet")
        end
        pet:RegisterUnitEvent("UNIT_PET", "player")
        pet:RegisterEvent("PLAYER_ENTERING_WORLD")
        RegisterUnitWatch(pet)
    end
    RefreshPet()
end

function Companions:Apply(parent, layout, portrait, class)
    if class == "HUNTER" or class == "WARLOCK" then
        ApplyPet(parent, layout.hunterPet)
    end
    if class == "HUNTER" then
        if #hawks == 0 then hawks[1], hawks[2] = CreateSummonBadge(portrait), CreateSummonBadge(portrait) end
        local size = portrait.ring:GetWidth()
        for index, frame in ipairs(hawks) do
            frame:ClearAllPoints()
            frame:SetSize(size * 0.29, size * 0.29)
            frame:SetPoint("CENTER", portrait.ring, "CENTER", size * (index == 1 and -0.36 or 0.36), size * 0.32)
            frame:SetFrameLevel(portrait:GetFrameLevel() + 4)
        end
    elseif class == "SHAMAN" then
        if not totemAnchor then
            totemAnchor = CreateFrame("Frame", nil, parent)
            for index, slot in ipairs(SHAMAN_TOTEM_PRIORITIES or STANDARD_TOTEM_PRIORITIES) do
                local badge = CreateSummonBadge(totemAnchor)
                badge.slot = slot
                badge:EnableMouse(true)
                badge:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetTotem(self.slot)
                end)
                badge:SetScript("OnLeave", function(self)
                    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
                end)
                badge:SetScript("OnHide", badge:GetScript("OnLeave"))
                totems[index] = badge
            end
        end
        local rect = layout.activeTotems
        Dock.Place(totemAnchor, rect)
        local size = rect.height
        for index, badge in ipairs(totems) do
            badge:ClearAllPoints()
            badge:SetSize(size, size)
            badge:SetPoint("LEFT", totemAnchor, "LEFT", (index - 1) * (size + rect.gap), 0)
        end
    else
        return
    end
    summonClass = class
    if TotemFrame and TotemFrame.totemPool then
        if hookedTotems ~= TotemFrame then
            hooksecurefunc(TotemFrame, "Update", RefreshSummons)
            hookedTotems = TotemFrame
        end
        RefreshSummons(TotemFrame)
    end
end

function Companions:Relinquish()
    summonClass = nil
    if active then
        active = false
        UnregisterUnitWatch(pet)
        pet:UnregisterAllEvents()
        pet:Hide()
    end
    for _, hawk in ipairs(hawks) do
        hawk.slot = nil
        hawk:Hide()
    end
    for _, totem in ipairs(totems) do totem:Hide() end
end
