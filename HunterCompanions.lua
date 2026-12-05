local _, Dock = ...
local Companions = {}
Dock.HunterCompanions = Companions

local anchor, pet, active, hookedTotems
local hawks = {}
local hawkSpell = 1293241

local function RefreshPet(_, event)
    if not UnitExists("pet") then return end
    pet.health:SetMinMaxValues(0, UnitHealthMax("pet"))
    pet.health:SetValue(UnitHealth("pet"))
    pet.percent:SetFormattedText("%.0f%%", UnitHealthPercent("pet", false, CurveConstants.ScaleTo100))
    if event ~= "UNIT_HEALTH" and event ~= "UNIT_MAXHEALTH" then
        pet.nameText:SetText(UnitName("pet"))
        SetPortraitTexture(pet.face, "pet")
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
    channel:SetPoint("BOTTOMRIGHT", 0, 3)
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
    pet:SetScript("OnShow", RefreshPet)
    pet:SetScript("OnEvent", RefreshPet)
end

local function TickHawk(frame, elapsed)
    frame.elapsed = frame.elapsed + elapsed
    if frame.elapsed < 0.1 then return end
    frame.elapsed = 0
    local remaining = GetTotemTimeLeft(frame.slot)
    if issecretvalue(remaining) or type(remaining) == "number" then
        frame.time:SetFormattedText("%.0f", remaining)
    else
        frame.time:SetText("")
    end
end

local function CreateHawk(portrait)
    local frame = CreateFrame("Frame", nil, portrait)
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
    frame:SetScript("OnUpdate", TickHawk)
    return frame
end

-- Blizzard resolves protected summon state and updates this pool even while
-- its player frame is parked. Keep the native buttons and their layout intact.
local function RefreshHawks(native)
    if not active then return end
    local slots = {}
    local hawkIcon, hawkName = C_Spell.GetSpellTexture(hawkSpell), C_Spell.GetSpellName(hawkSpell)
    for source in native.totemPool:EnumerateActive() do
        local slot = source.slot
        if slot and source:IsShown() then
            local _, _, _, _, icon, _, spell = GetTotemInfo(slot)
            -- Secret icon and time values can be passed directly to WoW's widgets.
            if (not issecretvalue(spell) and spell and spell ~= 0 and hawkName and C_Spell.GetSpellName(spell) == hawkName)
                or (not issecretvalue(icon) and hawkIcon and icon == hawkIcon)
                or (issecretvalue(icon) and (issecretvalue(spell) or not spell or spell == 0)) then
                slots[slot] = source
            end
        end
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
        if frame.slot then
            frame.icon:SetTexture(slots[frame.slot].Icon.Texture:GetTexture())
            frame.elapsed = 1
            TickHawk(frame, 0)
            frame:Show()
        else
            frame:Hide()
        end
    end
end

function Companions:Apply(parent, rect, portrait)
    if not pet then
        CreatePet(parent)
        hawks[1], hawks[2] = CreateHawk(portrait), CreateHawk(portrait)
    end
    Dock.Place(anchor, rect)
    pet:SetScale(rect.height / 26)
    local size = portrait.ring:GetWidth()
    for index, frame in ipairs(hawks) do
        frame:ClearAllPoints()
        frame:SetSize(size * 0.29, size * 0.29)
        frame:SetPoint("CENTER", portrait.ring, "CENTER", size * (index == 1 and -0.36 or 0.36), size * 0.32)
        frame:SetFrameLevel(portrait:GetFrameLevel() + 4)
    end
    if not active then
        active = true
        for _, event in ipairs({"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_PORTRAIT_UPDATE"}) do
            pet:RegisterUnitEvent(event, "pet")
        end
        pet:RegisterUnitEvent("UNIT_PET", "player")
        pet:RegisterEvent("PLAYER_ENTERING_WORLD")
        RegisterUnitWatch(pet)
    end
    RefreshPet()
    if TotemFrame and TotemFrame.totemPool then
        if hookedTotems ~= TotemFrame then
            hooksecurefunc(TotemFrame, "Update", RefreshHawks)
            hookedTotems = TotemFrame
        end
        RefreshHawks(TotemFrame)
    end
end

function Companions:Relinquish()
    if not active then return end
    active = false
    UnregisterUnitWatch(pet)
    pet:UnregisterAllEvents()
    pet:Hide()
    for _, hawk in ipairs(hawks) do
        hawk.slot = nil
        hawk:Hide()
    end
end
