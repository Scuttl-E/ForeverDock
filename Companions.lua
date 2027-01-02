local _, Dock = ...
local Companions = {}
Dock.Companions = Companions

local anchor, pet, active, hookedTotems
local hawks, totems = {}, {}
local summonClass, totemAnchor
local nativeReceipts, status, petFailure = {}, nil, nil
local nativeHosts = {}
local useStyledPet, useCustomTotems, happinessEnabled
local tooltipBorrowed
local petFallbackWatcher, retryAfterCombat
local auraFilters = { "HARMFUL", "HELPFUL" }
local petAuraCount = 6
local hawkSpell = 1293241
local isSecret = issecretvalue or function() return false end

function Companions:Status() return status end

local function StopFallbackWatch()
    retryAfterCombat = nil
    if petFallbackWatcher then petFallbackWatcher:UnregisterAllEvents() end
end

local function WatchForNewPet()
    if not petFallbackWatcher then
        petFallbackWatcher = CreateFrame("Frame")
        petFallbackWatcher:SetScript("OnEvent",function(_,event)
            if event ~= "PLAYER_REGEN_ENABLED" then retryAfterCombat = true end
            if retryAfterCombat and not InCombatLockdown() then
                retryAfterCombat, petFailure = nil, nil
                StopFallbackWatch()
                if Dock.RequestNativeParityRefresh then Dock:RequestNativeParityRefresh() end
            end
        end)
    end
    -- Retry only on an actual pet/UI transition, not every health tick. If
    -- that occurs in combat, wait until protected ownership can change.
    petFallbackWatcher:RegisterUnitEvent("UNIT_PET","player")
    petFallbackWatcher:RegisterUnitEvent("UNIT_EXITED_VEHICLE","player")
    petFallbackWatcher:RegisterEvent("PET_UI_UPDATE")
    petFallbackWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function RequestPetFallback(reason)
    if not petFailure then
        petFailure = reason
        if Dock.RequestNativeParityRefresh then Dock:RequestNativeParityRefresh() end
    end
end

-- Native PetFrame and TotemFrame are managed descendants of PlayerFrame. The
-- original manager normally reparents them on every show; merely setting a
-- new parent would let it silently reclaim the child again. Claim only an
-- untouched native managed relationship, and retain native visibility/events.
local function Ancestor(frame, root)
    local seen = {}
    while true do
        if isSecret(frame) then return nil end
        if not frame then return false end
        if seen[frame] then return nil end
        if frame == root then return true end
        seen[frame] = true
        frame = frame:GetParent()
    end
end

local function CanMove(frame)
    if isSecret(frame) or not frame or InCombatLockdown() then return false end
    local forbidden = frame.IsForbidden and frame:IsForbidden()
    if isSecret(forbidden) or forbidden then return false end
    local allowed = not frame.CanChangeProtectedState or frame:CanChangeProtectedState()
    if isSecret(allowed) or not allowed then return false end
    return true
end

local function HasOwnedAnchor(r)
    local points = Dock.ReadNativePoints(r.frame)
    local p = points and #points == 1 and points[1]
    return p and p[1] == r.point and p[2] == r.host and p[3] == r.point and p[4] == 0 and p[5] == 0
end

local function RestoreNative(key)
    local r = nativeReceipts[key]
    if not r then return true end
    if not CanMove(r.frame) then return false end
    local frame = r.frame
    local ok = pcall(function()
        local parent = frame:GetParent()
        if isSecret(parent) then error("Unreadable native companion parent") end
        -- During an interrupted claim the child may still be under its
        -- original parent, with only the manager guard/membership changed.
        local ownPlacement = parent == r.host and (r.claiming or r.restoring or HasOwnedAnchor(r))
        if (ownPlacement or (r.claiming and parent == r.parent) or (r.restoring and parent == r.parent))
            and frame.layoutParent == r.manager
            and (frame.ignoreFramePositionManager == true or r.restoring) then
            r.restoring = true
            frame.ignoreFramePositionManager = r.ignore
            if parent ~= r.parent then frame:SetParent(r.parent) end
            if r.claiming or r.appliedScale == nil or frame:GetScale() == r.appliedScale then frame:SetScale(r.scale) end
            frame:ClearAllPoints()
            for _, point in ipairs(r.points) do frame:SetPoint(unpack(point,1,5)) end
            -- A visible frame gets a fresh native layout. Otherwise its next
            -- normal OnShow re-enters the native manager.
            if frame:IsShown() and not r.ignore then r.manager:AddManagedFrame(frame) end
        else
            -- A different parent or anchor is a foreign placement. Do not
            -- silently reclaim, reset its anchors, or touch its manager flag.
        end
    end)
    if not ok then return false end
    nativeReceipts[key] = nil
    return true
end

local function RestoreAllNative()
    local petRestored = RestoreNative("pet")
    local summonsRestored = RestoreNative("summons")
    return petRestored and summonsRestored
end

local function PlaceNative(r, key, rect, docked)
    local host = r.host
    if docked then
        Dock.Place(host, rect)
        local size = key == "summons" and 37 or math.max(1, r.frame:GetHeight())
        r.frame:SetScale(rect.height / size * Dock.Canvas:GetEffectiveScale() / host:GetEffectiveScale())
    else
        host:ClearAllPoints()
        host:SetSize(1,1)
        local edge = key == "pet" and "TOPLEFT" or "TOPRIGHT"
        -- Stay adjacent to the original player anchor, including when parked.
        -- Separate left/right lanes avoid stacking an unknown summon atop a pet.
        host:SetPoint(edge, PlayerFrame, key == "pet" and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, key == "pet" and -5 or -66)
        if r.frame:GetScale() == r.appliedScale or not r.appliedScale then r.frame:SetScale(r.scale) end
    end
    r.appliedScale = r.frame:GetScale()
    r.frame:ClearAllPoints()
    local edge = key == "pet" and "TOPLEFT" or "TOPRIGHT"
    local point = docked and "LEFT" or edge
    r.point = point
    r.frame:SetPoint(point, host, point, 0, 0)
end

local function ClaimNative(key, frame, rect, docked)
    if not CanMove(frame) then return false end
    local r = nativeReceipts[key]
    if r then
        if r.frame ~= frame or frame:GetParent() ~= r.host or frame.layoutParent ~= r.manager
            or frame.ignoreFramePositionManager ~= true or not HasOwnedAnchor(r) then
            RestoreNative(key)
            return false
        end
        PlaceNative(r,key,rect,docked)
        return true
    end
    -- Native/edit-mode/addon placements already outside PlayerFrame remain
    -- visible and must not be taken over by this fallback.
    local descendant = Ancestor(frame, PlayerFrame)
    local manager = GetPlayerBottomManagedFrameContainer and GetPlayerBottomManagedFrameContainer()
    if descendant == nil then return false end
    if descendant == false then
        -- An already independent frame is safe only when the player manager
        -- cannot reclaim it on a later Show (custom edit-mode position).
        if frame.layoutParent ~= manager or frame.ignoreFramePositionManager then return true end
        local default = frame.IsInDefaultPosition and frame:IsInDefaultPosition()
        return not isSecret(default) and default == false
    end
    if not manager or frame.layoutParent ~= manager or frame.ignoreFramePositionManager
        or not manager.AddManagedFrame or not manager.RemoveManagedFrame
        or type(manager.showingFrames) ~= "table" then return false end
    local points = Dock.ReadNativePoints(frame)
    local scale, originalParent = frame:GetScale(), frame:GetParent()
    if not points or isSecret(scale) or type(scale) ~= "number" or scale <= 0
        or isSecret(originalParent) or not originalParent then return false end
    local host = nativeHosts[key]
    if not host then
        host = CreateFrame("Frame", nil, UIParent)
        host:EnableMouse(false)
        nativeHosts[key] = host
    end
    r = {frame=frame, host=host, manager=manager, parent=originalParent,
        points=points, scale=scale, ignore=frame.ignoreFramePositionManager,
        listed=manager.showingFrames[frame] ~= nil, claiming=true}
    nativeReceipts[key] = r
    -- Set the guard first: native OnShow/OnHide continue to run, but native
    -- AddManagedFrame must not move this child back into the parked subtree.
    frame.ignoreFramePositionManager = true
    if r.listed then manager:RemoveManagedFrame(frame) end
    frame:SetParent(host)
    PlaceNative(r,key,rect,docked)
    if frame:GetParent() ~= host then return false end
    r.claiming = false
    return true
end

local function RefreshPetAuras()
    local shown = 0
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for _, filter in ipairs(auraFilters) do
            for index = 1, petAuraCount - shown do
                local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "pet", index, filter)
                if not ok or not Dock.IsReadableTable(aura) then break end
                shown = shown + 1
                local badge = pet.auras[shown]
                badge.icon:SetTexture(aura.icon)
                local shade = filter == "HARMFUL" and 0.26 or 1
                badge.border:SetVertexColor(1, shade, shade)
                Dock.ActionStyles.PetAuraHarmful(badge.icon,filter=="HARMFUL")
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

local function UpdateHappiness()
    if not pet.happiness or not happinessEnabled then return end
    local widget = pet.happiness
    local ok = pcall(widget.UpdateHappiness, widget)
    if not ok then
        widget:Hide()
        RequestPetFallback("WoW pet happiness information is unavailable on the styled frame.")
        return
    end
    if widget:IsShown() then
        -- Reuse Blizzard's tooltip (damage, loyalty and diet), including atlas
        -- selection, but contain unexpected restricted data in this addon frame.
        widget:SetScript("OnEnter",function(self)
            local safe = pcall(self.OnEnter,self)
            if not safe and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        widget:SetScript("OnLeave",function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
    end
end

local function LeavePet(self)
    self.UpdateTooltip = nil
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    if tooltipBorrowed and PartyMemberBuffTooltip then
        local _, relative = PartyMemberBuffTooltip:GetPoint(1)
        if relative == self then PartyMemberBuffTooltip:Hide() end
        tooltipBorrowed = false
    end
end

local function EnterPet(self)
    local exists = UnitExists("pet")
    if isSecret(exists) or not exists then return end
    if UnitFrame_OnEnter then pcall(UnitFrame_OnEnter,self)
    else
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetUnit("pet")
        GameTooltip:Show()
    end
    -- Happiness is both an optional compact icon and useful native pet hover
    -- information. An old profile's absent/false icon preference is preserved.
    if GameTooltip:IsOwned(self) and C_PetInfo and C_PetInfo.GetPetHappiness and HasPetUI then
        pcall(function()
            local _, hunterPet = HasPetUI()
            if isSecret(hunterPet) or not hunterPet then return end
            local state, damage, loyalty = C_PetInfo.GetPetHappiness()
            if isSecret(state) or not state or type(state) ~= "number" or state < 1 or state > 3 then return end
            local label = _G["PET_HAPPINESS"..state]
            if label then GameTooltip:AddLine(label) end
            if not isSecret(damage) and type(damage)=="number" and PET_DAMAGE_PERCENTAGE then
                GameTooltip:AddLine(PET_DAMAGE_PERCENTAGE:format(damage))
            end
            if not isSecret(loyalty) and type(loyalty)=="number" then
                if loyalty < 0 and LOSING_LOYALTY then GameTooltip:AddLine(LOSING_LOYALTY)
                elseif loyalty > 0 and GAINING_LOYALTY then GameTooltip:AddLine(GAINING_LOYALTY) end
            end
            local diet = C_PetInfo.GetPetFoodTypes and C_PetInfo.GetPetFoodTypes()
            if not isSecret(diet) and type(diet)=="table" and PET_DIET_TEMPLATE then
                local foods={}
                for _, food in ipairs(diet) do if isSecret(food) or type(food)~="string" then return end; foods[#foods+1]=food end
                GameTooltip:AddLine(PET_DIET_TEMPLATE:format(#foods>0 and table.concat(foods,PET_FOOD_DELIMIT or ", ") or NONE))
            end
            GameTooltip:Show()
        end)
    end
    local native = PetFrame
    if PartyMemberBuffTooltip and native and not isSecret(native.unit) and native.unit == "pet" and native.buffs and native.debuffs then
        local ok = pcall(function()
            PartyMemberBuffTooltip:SetPoint("TOPLEFT",self,"TOPLEFT",60,-35)
            PartyMemberBuffTooltip:UpdateTooltip(native)
        end)
        tooltipBorrowed = ok
        if not ok then
            local _, relative = PartyMemberBuffTooltip:GetPoint(1)
            if relative == self then PartyMemberBuffTooltip:Hide() end
        end
    end
end

local function UpdatePetFeedback(_, elapsed)
    if pet.hit:IsShown() and CombatFeedback_OnUpdate then
        pcall(CombatFeedback_OnUpdate,pet,elapsed)
    end
end

local function RefreshPet(_, event, unit, ...)
    if event == "PET_ATTACK_START" or event == "PET_ATTACK_STOP" then
        pet.attack:SetShown(event == "PET_ATTACK_START")
        return
    end
    local exists = UnitExists("pet")
    if isSecret(exists) or not exists then
        if Dock.HealthFeedback then Dock.HealthFeedback:Clear(pet) end
        pet.attack:Hide()
        pet.hit:Hide()
        return
    end
    if event == "UNIT_COMBAT" then
        if CombatFeedback_OnCombatEvent and not isSecret(unit) and unit == "pet" then
            -- The native routine does arithmetic/branching on event payloads.
            -- Never hand a secret payload to addon-executed Lua.
            for i = 1, select("#",...) do local value=select(i,...); if isSecret(value) then return end end
            pcall(CombatFeedback_OnCombatEvent,pet,...)
        end
        return
    end
    if event == "UNIT_PET" or event == "PET_UI_UPDATE" or event == "UNIT_EXITED_VEHICLE" or not event then
        local nativeEligible = PetUsesPetFrame and PetUsesPetFrame()
        local possessed = UnitIsPossessed and UnitIsPossessed("pet")
        local nativeUnit = PetFrame and PetFrame.unit
        if isSecret(nativeEligible) or nativeEligible == false or isSecret(possessed) or possessed == true
            or isSecret(nativeUnit) or (nativeUnit and nativeUnit ~= "pet") then
            RequestPetFallback("This companion requires WoW's native pet frame.")
            return
        end
        local _, class = UnitClass("player")
        if class == "HUNTER" and HasPetUI then
            local hasUI, hunterPet = HasPetUI()
            if isSecret(hasUI) or isSecret(hunterPet) or (hasUI and not hunterPet) then
                RequestPetFallback("This companion requires WoW's native pet frame.")
                return
            end
        end
        UpdateHappiness()
    end
    if event == "UNIT_AURA" then
        RefreshPetAuras()
        if tooltipBorrowed and PartyMemberBuffTooltip then
            local _, relative = PartyMemberBuffTooltip:GetPoint(1)
            if relative == pet and PetFrame and not isSecret(PetFrame.unit) and PetFrame.unit == "pet" then
                pcall(PartyMemberBuffTooltip.UpdateTooltip,PartyMemberBuffTooltip,PetFrame)
            end
        end
        return
    end
    if event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        RefreshPetPower()
        return
    end
    pet.health:SetMinMaxValues(0, UnitHealthMax("pet"))
    pet.health:SetValue(UnitHealth("pet"))
    pet.percent:SetFormattedText("%.0f%%", UnitHealthPercent("pet", false, CurveConstants.ScaleTo100))
    if Dock.HealthFeedback and not Dock.HealthFeedback:Update(pet,"pet") then
        RequestPetFallback("WoW pet health feedback is unavailable on the styled frame.")
    end
    if event ~= "UNIT_HEALTH" and event ~= "UNIT_MAXHEALTH"
        and event ~= "UNIT_HEAL_PREDICTION" and event ~= "UNIT_ABSORB_AMOUNT_CHANGED"
        and event ~= "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
        pet.nameText:SetText(UnitName("pet"))
        SetPortraitTexture(pet.face, "pet")
        RefreshPetPower()
        RefreshPetAuras()
        if event == "UNIT_PET" or not event then
            local attacking = PetAttackModeTexture and PetAttackModeTexture:IsShown()
            pet.attack:SetShown(not isSecret(attacking) and attacking == true)
        end
    end
end

local function CreatePet(parent)
    anchor = CreateFrame("Frame", nil, parent)
    pet = CreateFrame("Button", nil, anchor, "SecureUnitButtonTemplate")
    pet:Hide()
    pet:SetSize(146, 26)
    pet:SetPoint("LEFT", anchor)
    pet:SetFrameStrata("MEDIUM")
    SecureUnitButton_OnLoad(pet, "pet")
    pet:SetAttribute("*type2", "togglemenu")
    pet.unit = "pet"
    pet:SetScript("OnEnter",EnterPet)
    pet:SetScript("OnLeave",LeavePet)
    pet:SetScript("OnHide",LeavePet)
    pet:SetScript("OnUpdate",UpdatePetFeedback)
    local channel = CreateFrame("Frame", nil, pet)
    channel:SetPoint("TOPLEFT", 12, -3)
    channel:SetPoint("BOTTOMRIGHT", 0, 8)
    local meter, mask = Dock.Theme.ResourceMeter(channel)
    meter:SetStatusBarColor(0.21, 0.58, 0.18)
    pet.health, pet.healthMask = meter, mask
    pet.nameText = Dock.Fonts.Text("frames", meter, nil, "OVERLAY", "GameFontHighlightSmall")
    pet.percent = Dock.Fonts.Text("frames", meter, nil, "OVERLAY", "GameFontHighlightSmall")
    pet.percent:SetPoint("RIGHT", -3, 0)
    pet.nameText:SetPoint("LEFT", 14, 0)
    pet.nameText:SetPoint("RIGHT", pet.percent, "LEFT", -3, 0)
    pet.nameText:SetJustifyH("LEFT")
    pet.nameText:SetWordWrap(false)
    local powerChannel = CreateFrame("Frame", nil, pet)
    powerChannel:SetPoint("TOPLEFT", channel, "BOTTOMLEFT", 10, 0)
    powerChannel:SetPoint("BOTTOMRIGHT", pet, "BOTTOMRIGHT", 0, 1)
    local power = Dock.Theme.ResourceMeter(powerChannel)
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
    pet.attack = picture:CreateTexture(nil,"OVERLAY",nil,5)
    pet.attack:SetAllPoints(rim)
    Dock.Theme.SetTexture(pet.attack,Dock.Theme.PortraitRing)
    pet.attack:SetVertexColor(1,0.15,0.15,0.85)
    pet.attack:Hide()
    pet.hit = picture:CreateFontString(nil,"OVERLAY","CombatTextFont")
    pet.hit:SetPoint("CENTER",picture,"CENTER",0,0)
    pet.hit:Hide()
    if CombatFeedback_Initialize then CombatFeedback_Initialize(pet,pet.hit,18) end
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
        Dock.ActionStyles.PetAura(badge,badge.icon,mask,badge.border)
        badge.cooldown = CreateFrame("Cooldown", nil, badge, "CooldownFrameTemplate")
        badge.cooldown:SetAllPoints()
        Dock.ActionStyles.AuraClock(badge.cooldown)
        badge.count = Dock.Fonts.Text("frames", badge.cooldown, nil, "OVERLAY", "NumberFontNormalSmall")
        badge.count:SetPoint("BOTTOMRIGHT", 1, 0)
        badge:EnableMouse(true)
        badge:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local show = self.filter == "HARMFUL" and GameTooltip.SetUnitDebuff or GameTooltip.SetUnitBuff
            if pcall(show,GameTooltip,"pet",self.auraIndex) then GameTooltip:Show()
            elseif GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        badge:SetScript("OnLeave", function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        badge:SetScript("OnHide", badge:GetScript("OnLeave"))
        badge:Hide()
        pet.auras[index] = badge
    end
    local function safeRefresh(...)
        local ok = pcall(RefreshPet,...)
        if not ok then RequestPetFallback("WoW restricted an operation on the styled pet frame.") end
    end
    pet.refresh = safeRefresh
    pet:SetScript("OnShow", safeRefresh)
    pet:SetScript("OnEvent", safeRefresh)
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
    -- A supplemental timer may offer hover but must never cover the portrait
    -- or impersonate the native summon button's click region.
    frame:EnableMouse(false)
    if frame.SetMouseClickEnabled and frame.SetMouseMotionEnabled then
        local ok = pcall(function()
            frame:SetMouseClickEnabled(false)
            frame:SetMouseMotionEnabled(true)
        end)
        if not ok then frame:EnableMouse(false) end
    end
    frame:SetScript("OnEnter",function(self)
        if not self.slot then return end
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        if pcall(GameTooltip.SetTotem,GameTooltip,self.slot) then GameTooltip:Show()
        elseif GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    frame:SetScript("OnLeave",function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    frame:SetScript("OnHide",frame:GetScript("OnLeave"))
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetAllPoints()
    local mask = frame:CreateMaskTexture()
    mask:SetAtlas("CircleMask")
    mask:SetAllPoints()
    frame.icon:AddMaskTexture(mask)
    local rim = frame:CreateTexture(nil, "OVERLAY")
    rim:SetAllPoints()
    Dock.Theme.SetTexture(rim, Dock.Theme.PortraitRing)
    frame.time = Dock.Fonts.Text("frames", frame, nil, "OVERLAY", "GameFontNormalSmall")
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
        if GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
    end
end

local function RefreshSummons(native)
    if not summonClass then return end
    local slots = {}
    local hunter = summonClass == "HUNTER"
    if hunter and not (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellName) then return end
    local hawkIcon = hunter and C_Spell.GetSpellTexture(hawkSpell)
    local hawkName = hunter and C_Spell.GetSpellName(hawkSpell)
    for source in native.totemPool:EnumerateActive() do
        local slot = source.slot
        local shown = not isSecret(slot) and slot and source:IsShown()
        if not isSecret(shown) and shown then
            if not hunter then
                slots[slot] = source
            else
                local _, _, _, _, icon, _, spell = GetTotemInfo(slot)
                -- Secret icon and time values can be passed directly to WoW's widgets.
                local name = not isSecret(spell) and spell and spell ~= 0 and C_Spell.GetSpellName(spell)
                if (not isSecret(name) and not isSecret(hawkName) and hawkName and name == hawkName)
                    or (not isSecret(icon) and not isSecret(hawkIcon) and hawkIcon and icon == hawkIcon)
                    or (not isSecret(spell) and spell == hawkSpell) then
                    slots[slot] = source
                end
            end
        end
    end
    if not hunter then
        for _, badge in ipairs(totems) do ShowSummon(badge, useCustomTotems and slots[badge.slot]) end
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

local function SafeRefreshSummons(native)
    if not pcall(RefreshSummons,native) then
        for _, frame in ipairs(hawks) do frame:Hide() end
        for _, frame in ipairs(totems) do frame:Hide() end
    end
end

local function ApplyPet(parent, rect)
    if not pet then CreatePet(parent) end
    Dock.Place(anchor, rect)
    pet:SetScale(rect.height / 26)
    if not active then
        active = true
        for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_PORTRAIT_UPDATE",
            "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_AURA",
            "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "UNIT_COMBAT" }) do
            pet:RegisterUnitEvent(event, "pet")
        end
        pet:RegisterUnitEvent("UNIT_PET", "player")
        pet:RegisterUnitEvent("UNIT_EXITED_VEHICLE","player")
        pet:RegisterEvent("PET_UI_UPDATE")
        pet:RegisterEvent("PLAYER_ENTERING_WORLD")
        pet:RegisterEvent("PET_ATTACK_START")
        pet:RegisterEvent("PET_ATTACK_STOP")
        RegisterUnitWatch(pet)
    end
    pet.refresh()
end

local function StopPet()
    happinessEnabled = false
    if pet and pet.happiness then
        pet.happiness:UnregisterAllEvents()
        pet.happiness:Hide()
    end
    if active then
        active = false
        UnregisterUnitWatch(pet)
        pet:UnregisterAllEvents()
        pet:Hide()
    end
    if pet and Dock.HealthFeedback then Dock.HealthFeedback:Detach(pet) end
end

local function PrepareHappiness(settings)
    happinessEnabled = settings.dockHappy == true
    if not happinessEnabled then
        if pet.happiness then pet.happiness:UnregisterAllEvents(); pet.happiness:Hide() end
        return true
    end
    if not PetHappinessIndicatorMixin or not C_PetInfo or not C_PetInfo.GetPetHappiness then return false end
    if not pet.happiness then
        local ok, widget = pcall(CreateFrame,"Frame",nil,pet,"PetFrameHappinessTemplate")
        if not ok or not widget or not widget.UpdateHappiness then return false end
        pet.happiness = widget
        widget:SetSize(16,16)
        widget:SetPoint("RIGHT",pet,"LEFT",-2,0)
        widget:SetScript("OnEvent",UpdateHappiness)
        widget:SetScript("OnHide",function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
    end
    pet.happiness:RegisterEvent("UNIT_HAPPINESS")
    pet.happiness:RegisterEvent("UNIT_PET")
    UpdateHappiness()
    return not petFailure
end

-- Prepare all required native fallbacks BEFORE parking PlayerFrame, and before
-- combat. A newly summoned companion can then use WoW's normal events without
-- changing the protected graph. Supported pets keep their existing dock card.
-- A failure in one companion must not bury the other under PlayerFrame.
-- Roll back only the failed claim, leaving working native hosts independent.
local function KeepNativeControl(key, frame, rect, docked)
    if not frame then return false end
    local ok, claimed = pcall(ClaimNative, key, frame, rect, docked)
    if ok and claimed then return true end
    pcall(RestoreNative, key)
    return false
end

function Companions:RecoverNative(layout, settings, replacing)
    if InCombatLockdown() then return end
    if not replacing or not layout then return self:Relinquish() end
    StopFallbackWatch()
    StopPet()
    useStyledPet = false
    summonClass = nil
    for _, badge in ipairs(hawks) do badge:Hide() end
    for _, badge in ipairs(totems) do badge:Hide() end
    KeepNativeControl("pet", PetFrame, layout.hunterPet, false)
    KeepNativeControl("summons", TotemFrame, layout.activeTotems, settings.dockDismiss and select(2,UnitClass("player")) == "SHAMAN")
end

function Companions:Prepare(parent,layout,class,settings,replacing)
    if InCombatLockdown() then return false end
    status = nil
    useStyledPet = false
    useCustomTotems = true
    if not replacing then
        if not RestoreAllNative() then
            status = "Native companion ownership could not be restored yet."
            return false
        end
        return true
    end
    local warning
    local styledClass = class == "HUNTER" or class == "WARLOCK"
    if styledClass and not petFailure and Dock.HealthFeedback
        and Dock.HealthFeedback:Supported(false) then
        if not pet then CreatePet(parent) end
        Dock.Place(anchor,layout.hunterPet)
        pet:SetScale(layout.hunterPet.height/26)
        local attached = Dock.HealthFeedback:Attach(pet,pet.health,pet.healthMask,false,false,false,{pet.nameText,pet.percent})
        if attached and (class ~= "HUNTER" or PrepareHappiness(settings)) then
            local exists = UnitExists("pet")
            local nativePet = PetUsesPetFrame and PetUsesPetFrame()
            useStyledPet = not isSecret(exists) and not isSecret(nativePet)
                and (not exists or (nativePet ~= false and Dock.HealthFeedback:Update(pet,"pet")))
        end
        if not useStyledPet then RequestPetFallback("WoW pet detail compatibility requires the native pet frame.") end
    end
    if useStyledPet then
        StopFallbackWatch()
        if not RestoreNative("pet") then return false end
    else
        StopPet()
        if not KeepNativeControl("pet", PetFrame, layout.hunterPet, false) then
            warning = "Native pet placement unavailable."
        elseif styledClass then
            status = "Using WoW's pet frame to preserve its full interaction and health feedback."
            WatchForNewPet()
        else StopFallbackWatch() end
    end
    local docked = class == "SHAMAN" and settings.dockDismiss == true
    if not KeepNativeControl("summons", TotemFrame, layout.activeTotems, docked) then
        warning = "Native summon placement unavailable."
    end
    -- The native row remains available for all summon types and is the only
    -- clickable dismissal provider. Existing custom badges are time/hover cues.
    useCustomTotems = not (docked and nativeReceipts.summons)
    return true, warning
end

function Companions:Apply(parent, layout, portrait, class, settings, replaced)
    if replaced and useStyledPet then
        ApplyPet(parent, layout.hunterPet)
    elseif settings.keepPlayerFrame and (class == "HUNTER" or class == "WARLOCK")
        and not petFailure and Dock.HealthFeedback and Dock.HealthFeedback:Supported(false) then
        -- Preserve the existing deliberately enabled dual display.
        if not pet then CreatePet(parent) end
        if Dock.HealthFeedback:Attach(pet,pet.health,pet.healthMask,false,false,false,{pet.nameText,pet.percent}) then
            happinessEnabled = false
            if pet.happiness then pet.happiness:UnregisterAllEvents(); pet.happiness:Hide() end
            ApplyPet(parent,layout.hunterPet)
        else StopPet() end
    else
        StopPet()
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
        summonClass = nil
        return
    end
    summonClass = class
    if TotemFrame and TotemFrame.totemPool then
        if hookedTotems ~= TotemFrame then
            hooksecurefunc(TotemFrame, "Update", SafeRefreshSummons)
            hookedTotems = TotemFrame
        end
        SafeRefreshSummons(TotemFrame)
    end
end

function Companions:Relinquish()
    if InCombatLockdown() then return false end
    summonClass, status, petFailure = nil, nil, nil
    StopFallbackWatch()
    StopPet()
    for _, hawk in ipairs(hawks) do hawk.slot = nil; hawk:Hide() end
    for _, totem in ipairs(totems) do totem:Hide() end
    return RestoreAllNative()
end
