local _, Dock = ...

local Player = {}
Dock.Player = Player

local unit = "player"
local isSecret = issecretvalue or function() return false end
local whiteTexture = "Interface\\Buttons\\WHITE8X8"
local manaColor = { r = 0.23, g = 0.43, b = 0.86 }
-- MeterChannel and MeterMask share a 256-by-16 design with a two-unit inset.
local meterInsetX, meterInsetY = 2 / 256, 2 / 16
local experienceTooltip

local function ReadableNumber(value)
    return not isSecret(value) and type(value) == "number"
end

local function ReadableText(value)
    return not isSecret(value) and type(value) == "string" and value ~= ""
end

local function NewPlate(parent)
    local frame = CreateFrame("Frame", nil, parent or Dock.Canvas)
    frame:SetFrameStrata(parent and "BACKGROUND" or "MEDIUM")
    frame:EnableMouse(false)
    frame:Hide()

    return frame
end

local function NewSurface(parent, style)
    local surface = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    surface:EnableMouse(false)
    surface:SetFrameLevel(parent:GetFrameLevel())
    Dock.Theme.Backdrop(surface, style)
    return surface
end

local function NewLabel(frame, offset)
    local label = Dock.Fonts.Text("dock", frame, nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", 4, offset or 0)
    label:SetPoint("RIGHT", -4, offset or 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    Dock.Theme.Color(label, "SetTextColor", "text", 1, 0.93, 0.80)
    return label
end

local function NewMeter(r, g, b, experience, parent)
    local frame = NewPlate(parent)
    frame.shell = NewSurface(frame, experience and "experience" or "meter")
    frame.shell:SetAllPoints(frame)
    local meter = CreateFrame("StatusBar", nil, frame)
    if experience then
        meter:SetPoint("TOPLEFT", 2.5, -2.5)
        meter:SetPoint("BOTTOMRIGHT", -2.5, 2.5)
    end
    meter:SetStatusBarTexture(experience and Dock.Theme.MeterFill or Dock.Theme.ResourceFill)
    meter:SetStatusBarColor(r, g, b)
    meter:SetMinMaxValues(0, 1)
    meter:EnableMouse(false)
    frame.meter = meter
    local mask = meter:CreateMaskTexture(nil, "ARTWORK")
    mask:SetTexture(experience and Dock.Theme.ExperienceMask or Dock.Theme.MeterMask,
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(experience and meter or frame)
    meter:GetStatusBarTexture():AddMaskTexture(mask)
    frame.meterMask = mask
    frame.label = NewLabel(meter)
    return frame
end

local function PaintMeterLabel(frame)
    local current, maximum = frame.currentValue, frame.maximumValue
    if frame.showValues and type(current) == "number" and type(maximum) == "number"
        and (isSecret(maximum) or maximum > 0) then
        -- FontString formats protected numbers in the client without Lua reading them.
        if isSecret(current) or isSecret(maximum) then
            frame.label:SetFormattedText("%d / %d", current, maximum)
        else
            local groupDigits = BreakUpLargeNumbers or tostring
            frame.label:SetFormattedText("%s / %s", groupDigits(current), groupDigits(maximum))
        end
    elseif frame == Player.xp and ReadableNumber(current) and ReadableNumber(maximum) and maximum > 0 then
        frame.label:SetFormattedText("%s  %d / %d", frame.valueLabel, current, maximum)
    else
        frame.label:SetText(frame.valueLabel)
    end
end

local function ShowMeterValues(frame)
    frame.showValues = true
    PaintMeterLabel(frame)
end

local function HideMeterValues(frame)
    frame.showValues = nil
    PaintMeterLabel(frame)
end

local function PaintExperienceTooltip(frame)
    local tip = experienceTooltip
    local current, maximum = frame.currentValue, frame.maximumValue
    local description
    if type(current) ~= "number" or type(maximum) ~= "number" then
        tip.values:SetText("Unavailable")
    elseif isSecret(current) or isSecret(maximum) then
        -- The widget can display protected numbers without Lua reading them.
        tip.values:SetFormattedText("%d / %d", current, maximum)
    elseif maximum > 0 then
        local groupDigits = BreakUpLargeNumbers or tostring
        tip.values:SetFormattedText("%s / %s  (%.1f%%)",
            groupDigits(current), groupDigits(maximum), 100 * current / maximum)
        description = string.format("%s XP to next level", groupDigits(math.max(0, maximum - current)))
    elseif maximum == 0 then
        tip.values:SetText("Maximum level")
    else
        tip.values:SetText("Unavailable")
    end
    tip.detail:SetText(description or "")
    tip.detail:SetShown(description ~= nil)
    local height = description and 59 or 43
    if tip:GetHeight() ~= height then tip:SetHeight(height) end
end

local function PlaceExperienceTooltip(tip)
    local x, y = GetCursorPosition()
    local scale = Dock.Canvas:GetEffectiveScale()
    if not (ReadableNumber(x) and ReadableNumber(y) and ReadableNumber(scale) and scale > 0) then return end
    x, y = x / scale + 14, y / scale + 14
    if tip.cursorX ~= x or tip.cursorY ~= y then
        tip.cursorX, tip.cursorY = x, y
        tip:ClearAllPoints()
        tip:SetPoint("BOTTOMLEFT", Dock.Canvas, "BOTTOMLEFT", x, y)
    end
    return true
end

local function HideExperienceTooltip(frame)
    if experienceTooltip.owner ~= frame then return end
    experienceTooltip.owner = nil
    experienceTooltip:Hide()
end

local function ShowExperienceTooltip(frame)
    local tip = experienceTooltip
    if not frame.valueLabel then return end
    tip.owner = frame
    tip.cursorX, tip.cursorY = nil, nil
    PaintExperienceTooltip(frame)
    if not PlaceExperienceTooltip(tip) then
        tip:ClearAllPoints()
        tip:SetPoint("BOTTOM", frame, "TOP", 0, 6)
    end
    tip:Show()
end

local function SetMeterHover(frame, enter, leave)
    frame:SetMouseClickEnabled(false)
    frame:SetMouseMotionEnabled(true)
    frame:SetScript("OnEnter", enter)
    frame:SetScript("OnLeave", leave)
    frame:SetScript("OnHide", leave)
end

local function CreateExperienceTooltip(xp)
    local tip = CreateFrame("Frame", nil, Dock.Canvas)
    tip:SetFrameStrata("TOOLTIP")
    tip:SetClampedToScreen(true)
    tip:EnableMouse(false)
    tip:SetWidth(150)
    Dock.Theme.Backdrop(tip, "tooltip")
    tip.title = Dock.Fonts.Text("tips", tip, nil, "ARTWORK", "GameFontNormal")
    tip.title:SetPoint("TOPLEFT", 10, -8)
    tip.title:SetText("Experience")
    tip.values = Dock.Fonts.Text("tips", tip, nil, "ARTWORK", "GameFontHighlightSmall")
    tip.values:SetPoint("TOPLEFT", 10, -25)
    tip.values:SetPoint("RIGHT", -10, 0)
    tip.values:SetJustifyH("LEFT")
    tip.detail = Dock.Fonts.Text("tips", tip, nil, "ARTWORK", "GameFontHighlightSmall")
    tip.detail:SetPoint("TOPLEFT", 10, -41)
    tip:SetScript("OnUpdate", PlaceExperienceTooltip)
    tip:Hide()
    experienceTooltip = tip
    SetMeterHover(xp, ShowExperienceTooltip, HideExperienceTooltip)
end

local function UpdateMeter(frame, label, current, maximum)
    frame.valueLabel, frame.currentValue, frame.maximumValue = label, current, maximum
    PaintMeterLabel(frame)
    if experienceTooltip.owner == frame then PaintExperienceTooltip(frame) end

    if not isSecret(maximum) and (type(maximum) ~= "number" or maximum <= 0) then
        frame.meter:SetMinMaxValues(0, 1)
        frame.meter:SetValue(0)
        return
    end

    -- Forever's status bar setters can display secret values directly.
    frame.meter:SetMinMaxValues(0, maximum)
    if not isSecret(current) and type(current) ~= "number" then current = 0 end
    frame.meter:SetValue(current)
    return true
end

function Player:UpdateHealth()
    local label = HEALTH or "Health"
    local calculator = self.healCalculator
    if not calculator then
        UpdateMeter(self.health, label, UnitHealth(unit), UnitHealthMax(unit))
        return
    end

    UnitGetDetailedHealPrediction(unit, nil, calculator)
    local maximum = calculator:GetMaximumHealth()
    local prediction = self.health.prediction
    if UpdateMeter(self.health, label, calculator:GetCurrentHealth(), maximum) then
        local incoming = calculator:GetIncomingHeals()
        prediction:SetMinMaxValues(0, maximum)
        prediction:SetValue(incoming)
    else
        prediction:SetValue(0)
    end
end

local function ManaPredictionCost(native, powerType, token, cost)
    local nativeUnit = native.unit
    local nativePower = native.manabar and native.manabar.powerType
    local hasVehicleUI = UnitHasVehicleUI and UnitHasVehicleUI(unit)
    if not ReadableText(token) or token ~= "MANA" or not ReadableNumber(powerType)
        or not ReadableText(nativeUnit) or nativeUnit ~= unit
        or not ReadableNumber(nativePower) or nativePower ~= powerType
        or isSecret(hasVehicleUI) or hasVehicleUI then return 0 end

    if not isSecret(cost) and cost == nil then
        local shown = native.myManaCostPredictionBar:IsShown()
        if isSecret(shown) or not shown then return 0 end
        cost = native.predictedPowerCost
    end
    if not isSecret(cost) and type(cost) ~= "number" then return 0 end
    return cost
end

function Player:UpdatePower(predictedCost)
    local powerType, token = UnitPowerType(unit)
    local label = "Resource"
    local color
    if ReadableText(token) then
        label = _G[token] or token
        color = token == "MANA" and manaColor or (PowerBarColor and PowerBarColor[token])
    end
    if color then
        self.mana.meter:SetStatusBarColor(color.r, color.g, color.b)
    else
        self.mana.meter:SetStatusBarColor(0.15, 0.40, 0.67)
    end
    local maximum = UnitPowerMax(unit)
    local hasMaximum = UpdateMeter(self.mana, label, UnitPower(unit), maximum)
    local prediction = self.mana.prediction
    if prediction then
        if hasMaximum then
            local cost = ManaPredictionCost(self.nativeManaFrame, powerType, token, predictedCost)
            prediction:SetMinMaxValues(0, maximum)
            prediction:SetValue(cost)
        else
            prediction:SetValue(0)
        end
    end
end

local function CreateManaPrediction(self)
    local native = PlayerFrame
    local source = native and native.myManaCostPredictionBar
    if not (source and type(source.UpdateFillPosition) == "function" and hooksecurefunc) then return end

    local mana = self.mana
    local meter = mana.meter
    meter:SetClipsChildren(true)
    local prediction = CreateFrame("StatusBar", nil, meter)
    prediction:SetPoint("RIGHT", meter:GetStatusBarTexture(), "RIGHT")
    prediction:SetReverseFill(true)
    prediction:SetStatusBarTexture(whiteTexture)
    prediction:GetStatusBarTexture():AddMaskTexture(mana.meterMask)
    prediction:SetStatusBarColor(0.08, 0.17, 0.33, 0.82)
    prediction:SetMinMaxValues(0, 1)
    prediction:SetValue(0)
    prediction:EnableMouse(false)
    mana.prediction = prediction

    local labelFrame = CreateFrame("Frame", nil, meter)
    labelFrame:SetAllPoints(meter)
    labelFrame:SetFrameLevel(prediction:GetFrameLevel() + 1)
    mana.label:SetParent(labelFrame)

    self.nativeManaFrame = native
    -- The stock frame resolves which spell is still casting and what it costs.
    hooksecurefunc(source, "UpdateFillPosition", function(_, _, cost)
        if self.active then self:UpdatePower(cost) end
    end)
end

function Player:UpdatePortrait()
    SetPortraitTexture(self.portrait.texture, unit)
    local name = UnitName(unit)
    self.portrait.label:SetText(ReadableText(name) and name or "")
end

function Player:UpdateLevel()
    local level = UnitLevel(unit)
    self.portrait.levelText:SetText(ReadableNumber(level) and level > 0 and tostring(level) or "")
end

local function CreateRestingIndicator(portrait)
    local indicator = CreateFrame("Frame", nil, portrait)
    indicator:EnableMouse(false)
    indicator:SetSize(30, 30)
    indicator:SetPoint("BOTTOMLEFT", portrait.ring, "TOP", 8, 1)
    indicator:Hide()

    local texture = indicator:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    texture:SetAtlas("UI-HUD-UnitFrame-Player-Rest-Flipbook")
    local loop = indicator:CreateAnimationGroup()
    loop:SetLooping("REPEAT")
    local flip = loop:CreateAnimation("FlipBook")
    flip:SetTarget(texture)
    flip:SetFlipBookRows(7)
    flip:SetFlipBookColumns(6)
    flip:SetFlipBookFrames(42)
    flip:SetFlipBookFrameWidth(0)
    flip:SetFlipBookFrameHeight(0)
    flip:SetDuration(1.5)
    indicator:SetScript("OnShow", function() loop:Play() end)
    indicator:SetScript("OnHide", function() loop:Stop() end)
    return indicator
end

function Player:UpdateResting()
    local resting = IsResting()
    self.portrait.resting:SetShown(not isSecret(resting) and resting == true)
end

function Player:UpdateXP()
    UpdateMeter(self.xp, XP or "XP", UnitXP(unit), UnitXPMax(unit))
end

-- The Blizzard template expects to read the interrupter's name in secure code.
-- This dock-owned instance can receive restricted names and class tokens in PvP.
local function CastInterruptText(_, guid)
    local interrupted = INTERRUPTED or "Interrupted"
    if isSecret(guid) or type(guid) ~= "string" or guid == "" or not UnitNameFromGUID then
        return interrupted
    end
    local name = UnitNameFromGUID(guid)
    if isSecret(name) or type(name) ~= "string" or name == "" or not SPELL_INTERRUPTED_BY then
        return interrupted
    end
    if UnitClassFromGUID and RAID_CLASS_COLORS then
        local _, class = UnitClassFromGUID(guid)
        if not isSecret(class) and type(class) == "string" then
            local color = RAID_CLASS_COLORS[class]
            if color then name = color:WrapTextInColorCode(name) end
        end
    end
    return SPELL_INTERRUPTED_BY:format(name)
end

-- Use Blizzard's independent casting template. The stock bar remains in its
-- original Edit Mode position and keeps its original frame-manager registration.
local function RestoreCastBar(self)
    local stock = self.stockCast
    if not stock then return end
    self.stockCast = nil
    self.cast:SetUnit(nil)
    self.cast:Hide()
    self.castAnchor:Hide()
    stock:SetAndUpdateShowCastbar(self.stockCastRequested)
end

local function PlaceCastBar(self, rect)
    if not rect then RestoreCastBar(self) return end
    local stock = PlayerCastingBarFrame
    if not stock or not stock.SetAndUpdateShowCastbar then return end
    if not self.cast then
        self.castAnchor = CreateFrame("Frame", nil, Dock.Canvas)
        self.castAnchor:EnableMouse(false)
        self.cast = CreateFrame("StatusBar", "ForeverDockPlayerCastBar", self.castAnchor, "CastingBarFrameTemplate")
        self.cast.GetInterruptText = CastInterruptText
        self.cast:SetLook("CLASSIC")
        self.cast.showIcon = false
        self.cast.Icon:Hide()
        self.cast:EnableMouse(false)
        self.cast:ClearAllPoints()
        self.cast:SetPoint("CENTER", self.castAnchor)
        -- Blizzard also temporarily hands casts to contextual windows through
        -- this method. Mirror those changes so a profession cast has one owner.
        hooksecurefunc(stock, "SetAndUpdateShowCastbar", function(native, requested)
            if not self.stockCast or self.switchingCast then return end
            self.stockCastRequested = requested
            self.cast:SetAndUpdateShowCastbar(requested)
            if requested then
                self.switchingCast = true
                native:SetAndUpdateShowCastbar(false)
                self.switchingCast = false
            end
        end)
    end
    Dock.Place(self.castAnchor, rect)
    self.cast:SetScale(math.min(1, rect.width / self.cast:GetWidth(), rect.height / self.cast:GetHeight()))
    if not self.stockCast then
        self.stockCastRequested = stock.showCastbar ~= false
        self.stockCast = stock
        self.switchingCast = true
        stock:SetAndUpdateShowCastbar(false)
        self.switchingCast = false
        self.cast:SetAndUpdateShowCastbar(self.stockCastRequested)
        self.cast:SetUnit("player", true, false)
    end
    self.castAnchor:Show()
end

local unitEvents = {
    UNIT_HEALTH = Player.UpdateHealth,
    UNIT_MAXHEALTH = Player.UpdateHealth,
    UNIT_HEAL_PREDICTION = Player.UpdateHealth,
    UNIT_HEAL_ABSORB_AMOUNT_CHANGED = Player.UpdateHealth,
    UNIT_POWER_UPDATE = Player.UpdatePower,
    UNIT_MAXPOWER = Player.UpdatePower,
    UNIT_DISPLAYPOWER = Player.UpdatePower,
    UNIT_ENTERED_VEHICLE = Player.UpdatePower,
    UNIT_EXITED_VEHICLE = Player.UpdatePower,
    UNIT_NAME_UPDATE = Player.UpdatePortrait,
    UNIT_PORTRAIT_UPDATE = Player.UpdatePortrait,
    UNIT_LEVEL = Player.UpdateLevel,
}

local function RefreshAll(self)
    self:UpdateHealth()
    self:UpdatePower()
    self:UpdatePortrait()
    self:UpdateLevel()
    self:UpdateResting()
    self:UpdateXP()
end

local otherEvents = {
    PLAYER_ENTERING_WORLD = RefreshAll,
    PLAYER_XP_UPDATE = Player.UpdateXP,
    PLAYER_UPDATE_RESTING = Player.UpdateResting,
    PLAYER_LEVEL_UP = function(self)
        self:UpdateLevel()
        self:UpdateXP()
    end,
}

local function OpenProfiles(button)
    if not (Menu and MenuUtil and MenuVariants and CreateAnchor) then return end
    local menu = MenuUtil.CreateRootMenuDescription(MenuVariants.GetDefaultContextMenuMixin())
    Menu.PopulateDescription(function(_, root)
        root:CreateTitle("Quick Profiles")
        local hasProfiles
        for slot = 1, Dock.ProfileSlots do
            local name = Dock:GetProfileName(slot)
            if name then
                hasProfiles = true
                root:CreateButton(name, function() Dock:LoadProfile(slot) end)
            end
        end
        if not hasProfiles then root:CreateTitle("Save a profile in Quick setup first.") end
    end, button, menu)
    Menu.GetManager():OpenMenu(button, menu, CreateAnchor("BOTTOM", button, "TOP", 0, 4))
end

local function NewPortrait(parent)
    local portrait = NewPlate(parent)
    portrait.well = portrait:CreateTexture(nil, "BACKGROUND")
    portrait.well:SetTexture(Dock.Theme.PortraitWell)
    portrait.texture = portrait:CreateTexture(nil, "ARTWORK")
    portrait.ring = portrait:CreateTexture(nil, "OVERLAY", nil, 1)
    Dock.Theme.SetTexture(portrait.ring, Dock.Theme.PortraitRing)
    local namePlate = CreateFrame("Frame", nil, portrait)
    portrait.namePlate = namePlate
    namePlate:EnableMouse(false)
    local nameArt = namePlate:CreateTexture(nil, "BACKGROUND")
    nameArt:SetAllPoints()
    Dock.Theme.SetTexture(nameArt, Dock.Theme.Nameplate)
    namePlate:SetFrameLevel(portrait:GetFrameLevel() + 1)
    local tabWell = CreateFrame("Frame", nil, namePlate)
    tabWell:EnableMouse(false)
    Dock.Theme.PortraitTabWell(tabWell)
    portrait.tabWell = tabWell
    portrait.immersiveTab = Dock.Theme.PortraitTab(namePlate, "ImmersiveIcon.tga")
    portrait.profilesTab = Dock.Theme.PortraitTab(namePlate, "ProfilesIcon.tga", true)
    if parent then
        portrait.immersiveTab:EnableMouse(false)
        portrait.profilesTab:EnableMouse(false)
    else
        local function Tooltip(button, title)
            GameTooltip_SetDefaultAnchor(GameTooltip, button)
            GameTooltip:SetText(title)
            GameTooltip:Show()
        end
        portrait.immersiveTab:SetScript("OnEnter", function(button)
            local title = "Immersive Mode: Off"
            if Dock:IsImmersiveMode() then
                title = Dock:IsImmersiveActive() and "Immersive Mode: On"
                    or "Immersive Mode: Paused in combat"
            end
            Tooltip(button, title)
        end)
        portrait.profilesTab:SetScript("OnEnter", function(button) Tooltip(button, "Quick Profiles") end)
        local function HideTooltip(button)
            if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
        end
        portrait.immersiveTab:SetScript("OnLeave", HideTooltip)
        portrait.profilesTab:SetScript("OnLeave", HideTooltip)
        portrait.immersiveTab:SetScript("OnHide", HideTooltip)
        portrait.profilesTab:SetScript("OnHide", HideTooltip)
        portrait.immersiveTab:SetScript("OnClick", function(button)
            HideTooltip(button)
            Dock:SetImmersiveOption("immersiveMode", not Dock:IsImmersiveMode())
        end)
        portrait.profilesTab:SetScript("OnClick", function(button)
            HideTooltip(button)
            OpenProfiles(button)
        end)
    end

    local medallion = CreateFrame("Frame", nil, namePlate)
    medallion:EnableMouse(false)
    medallion:SetPoint("LEFT", namePlate, "LEFT", -2, 0)
    medallion.well = medallion:CreateTexture(nil, "BACKGROUND")
    medallion.well:SetTexture(Dock.Theme.PortraitWell)
    medallion.well:SetPoint("CENTER")
    local bezel = medallion:CreateTexture(nil, "ARTWORK")
    bezel:SetAllPoints(medallion)
    Dock.Theme.SetTexture(bezel, Dock.Theme.PortraitRing)
    portrait.levelMedallion = medallion

    local levelText = Dock.Fonts.Text("dock", medallion, nil, "OVERLAY", "GameFontNormalSmall")
    levelText:SetPoint("CENTER", medallion, "CENTER", 0, -0.5)
    Dock.Theme.Color(levelText, "SetTextColor", "highlight", 1, 0.84, 0.48)
    portrait.levelText = levelText

    local nameText = Dock.Fonts.Text("dock", namePlate, nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", medallion, "RIGHT", 4, -1)
    nameText:SetPoint("RIGHT", namePlate, "RIGHT", -8, -1)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    Dock.Theme.Color(nameText, "SetTextColor", "text", 1, 0.93, 0.80)
    portrait.label = nameText
    return portrait
end

function Player:Create()
    self.health = NewMeter(0.31, 0.70, 0.26)
    self.mana = NewMeter(manaColor.r, manaColor.g, manaColor.b)
    self.xp = NewMeter(0.49, 0.34, 0.74, true)
    SetMeterHover(self.health, ShowMeterValues, HideMeterValues)
    SetMeterHover(self.mana, ShowMeterValues, HideMeterValues)
    CreateExperienceTooltip(self.xp)
    CreateManaPrediction(self)

    if CreateUnitHealPredictionCalculator and UnitGetDetailedHealPrediction
        and Enum and Enum.UnitIncomingHealClampMode then
        local calculator = CreateUnitHealPredictionCalculator()
        calculator:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MissingHealth)
        calculator:SetIncomingHealOverflowPercent(1)
        if Enum.UnitHealAbsorbMode then
            calculator:SetHealAbsorbMode(Enum.UnitHealAbsorbMode.ReducedByIncomingHeals)
        end
        self.healCalculator = calculator

        local health = self.health
        local prediction = CreateFrame("StatusBar", nil, health)
        -- Anchor to the fill edge so restricted health never needs Lua geometry.
        prediction:SetPoint("LEFT", health.meter:GetStatusBarTexture(), "RIGHT")
        prediction:SetStatusBarTexture(whiteTexture)
        prediction:GetStatusBarTexture():AddMaskTexture(health.meterMask)
        prediction:SetStatusBarColor(0.54, 0.78, 0.44)
        prediction:SetMinMaxValues(0, 1)
        prediction:SetValue(0)
        prediction:EnableMouse(false)
        health.meter:SetFrameLevel(prediction:GetFrameLevel() + 1)
        health.prediction = prediction
    end

    self.portrait = NewPortrait()
    self.portrait.resting = CreateRestingIndicator(self.portrait)

    local events = CreateFrame("Frame", nil, Dock.Canvas)
    for event in pairs(unitEvents) do
        events:RegisterUnitEvent(event, unit)
    end
    for event in pairs(otherEvents) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function(_, event)
        if self.active then
            local update = unitEvents[event] or otherEvents[event]
            update(self)
        end
    end)
end

local readouts = { "health", "mana", "portrait", "xp" }

local function PlacePortrait(frame, rect)
    local height = rect.height + 3
    local centerY = height * 0.49 + 1 + rect.circleLift
    local faceSize = height * 0.88
    frame.ring:ClearAllPoints()
    frame.ring:SetPoint("CENTER", frame, "BOTTOM", 0, centerY)
    frame.ring:SetSize(height * 0.99, height * 0.99)
    for _, texture in ipairs({ frame.well, frame.texture }) do
        texture:ClearAllPoints()
        texture:SetPoint("CENTER", frame, "BOTTOM", 0, centerY)
        texture:SetSize(faceSize, faceSize)
    end
    frame.namePlate:ClearAllPoints()
    frame.namePlate:SetPoint("BOTTOM", frame, "BOTTOM", 0, 1)
    local nameHeight = math.max(14, height * 0.27)
    frame.namePlate:SetSize(rect.nameWidth, nameHeight)
    local left, right = frame.immersiveTab, frame.profilesTab
    local extension = rect.tabRailInset + rect.tabLift
    local tabHeight = rect.tabHeight + extension
    frame.tabWell:ClearAllPoints()
    frame.tabWell:SetPoint("BOTTOM", frame.namePlate, "BOTTOM", 0, -rect.tabRailInset)
    frame.tabWell:SetSize(rect.nameWidth - 2 * rect.tabOverlap + 2, tabHeight)
    frame.tabWell:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 2))
    left:ClearAllPoints()
    left:SetPoint("BOTTOMRIGHT", frame.namePlate, "BOTTOMLEFT", rect.tabOverlap, -rect.tabRailInset)
    right:ClearAllPoints()
    right:SetPoint("BOTTOMLEFT", frame.namePlate, "BOTTOMRIGHT", -rect.tabOverlap, -rect.tabRailInset)
    local size = math.floor(math.min(tabHeight * 1.18, (rect.tabWidth - rect.tabOverlap) * 0.83) + 0.5)
    local sideInset = (rect.tabWidth - rect.tabOverlap - size) / 2
    local profileDrop = math.floor(tabHeight * 0.07 + 0.5)
    local verticalInset = math.max(profileDrop + 1, (tabHeight - size) / 2)
    for index, tab in ipairs({ left, right }) do
        local inner = index == 1 and rect.tabOverlap or 0
        local iconY = index == 1 and 0 or -profileDrop
        tab:SetSize(rect.tabWidth, tabHeight)
        tab:SetHitRectInsets(sideInset + rect.tabOverlap - inner, sideInset + inner,
            verticalInset - iconY, verticalInset + iconY)
        tab:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
        tab.glyph:SetSize(size, size)
        tab.glyph:ClearAllPoints()
        tab.glyph:SetPoint("CENTER", tab, "CENTER", rect.tabOverlap / 2 - inner, iconY)
    end
    local medallionSize = nameHeight * 1.17
    frame.levelMedallion:SetSize(medallionSize, medallionSize)
    frame.levelMedallion.well:SetSize(medallionSize * 0.90, medallionSize * 0.90)
    frame.namePlate:SetShown(rect.width >= 58 and rect.height >= 32)
end

local function PlaceResourceMeter(frame, rect)
    local insetX, insetY = rect.width * meterInsetX, rect.height * meterInsetY
    frame.meter:ClearAllPoints()
    frame.meter:SetPoint("TOPLEFT", insetX, -insetY)
    frame.meter:SetPoint("BOTTOMRIGHT", -insetX, insetY)
    if frame.prediction then
        frame.prediction:SetSize(math.max(1, rect.width - 2 * insetX),
            math.max(1, rect.height - 2 * insetY))
    end
end

function Player:PaintEditModePreview(parent, layout)
    local preview = parent.player
    if not preview then
        preview = {
            health = NewMeter(0.31, 0.70, 0.26, false, parent),
            mana = NewMeter(manaColor.r, manaColor.g, manaColor.b, false, parent),
            xp = NewMeter(0.49, 0.34, 0.74, true, parent),
            portrait = NewPortrait(parent),
        }
        preview.portrait:SetFrameLevel(preview.health:GetFrameLevel() + 4)
        preview.portrait.namePlate:SetFrameLevel(preview.portrait:GetFrameLevel() + 1)
        parent.player = preview
    end
    for _, name in ipairs(readouts) do
        local frame, source = preview[name], self[name]
        Dock.Place(frame, layout[name])
        frame:SetShown(source:IsVisible())
    end
    for _, name in ipairs({ "health", "mana" }) do
        PlaceResourceMeter(preview[name], layout[name])
    end
    for _, name in ipairs({ "health", "xp" }) do
        local source = self[name]
        UpdateMeter(preview[name], source.valueLabel, source.currentValue, source.maximumValue)
    end
    Player.UpdatePower(preview)
    preview.xp.label:SetShown(self.xp.label:IsShown())
    PlacePortrait(preview.portrait, layout.portrait)
    preview.portrait.immersiveTab.selectionFill:SetShown(self.portrait.immersiveTab.selectionFill:IsShown())
    Player.UpdatePortrait(preview)
    Player.UpdateLevel(preview)
end

function Player:Apply(layout, immersive)
    if not self.health then
        self:Create()
    end

    for _, name in ipairs(readouts) do
        local frame, rect = self[name], layout[name]
        if rect then
            Dock.Place(frame, rect)
            if name == "health" or name == "mana" then PlaceResourceMeter(frame, rect) end
            frame:Show()
        else
            frame:Hide()
        end
    end

    local portrait = layout.portrait
    if portrait then
        PlacePortrait(self.portrait, portrait)
        self.portrait.immersiveTab.selectionFill:SetShown(immersive == true)
    end

    if layout.xp then
        self.xp.label:SetShown(layout.xp.height >= 12)
    end

    if layout.honor then
        self.honor = self.honor or NewMeter(0.80, 0.43, 0.16)
        Dock.Place(self.honor, layout.honor)
        PlaceResourceMeter(self.honor, layout.honor)
    end
    if layout.xp then self.xp:SetShown(Dock.NativeStatus:Apply(self.honor)) else Dock.NativeStatus:Relinquish() end
    PlaceCastBar(self, layout.cast)
    local barAreas, barFrames = { layout.health, layout.mana }, { self.health, self.mana }
    if self.stockCast then
        barAreas[#barAreas + 1] = layout.cast
        barFrames[#barFrames + 1] = self.castAnchor
    end
    if Dock.ClassControls.frame then
        barAreas[#barAreas + 1] = Dock.ClassControls.area
        barFrames[#barFrames + 1] = Dock.ClassControls.frame
    end
    Dock.PartyCompass:AddPlayerBarRegions(barAreas, barFrames)
    Dock.Appearance:SetGroup("playerBars", barAreas, barFrames)
    Dock.Appearance:SetGroup("portrait", layout.portrait, { self.portrait })
    self.active = true
    RefreshAll(self)
end

function Player:Relinquish()
    self.active = false
    if not self.health then return end
    if self.mana.prediction then self.mana.prediction:SetValue(0) end
    for _, name in ipairs(readouts) do
        self[name]:Hide()
    end
    Dock.NativeStatus:Relinquish()
    RestoreCastBar(self)
    return true
end
