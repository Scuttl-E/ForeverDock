local _, Dock = ...

local Compass = {}
Dock.PartyCompass = Compass

local tabs, members = {}, {}
local layout, settings, events, dragging
local orderKey = "partyCompassOrder"
local elapsed = 0
local distanceHidden, missingSince = false, nil
local minimumBadgeWidth, labelRight = 112, 4
local ringDiameter, arrowScale = 23, 1.35
-- Bound the painted radius of the rotating needle, including antialiasing.
local arrowReach = ringDiameter * arrowScale * 0.43
local labelLeft = ringDiameter / 2 + arrowReach + 4
local arrowPath = "Interface\\AddOns\\ForeverDock\\Media\\PartyArrow.tga"
local shipPath = "Interface\\AddOns\\ForeverDock\\Media\\PartyShip.tga"
local isSecret = issecretvalue or function() return false end

local function ReadText(value)
    if not isSecret(value) and type(value) == "string" and value ~= "" then return value end
end

Compass.SizeRange = {50, 150}

local function Bounded(value, default, minimum, maximum)
    if type(value) ~= "number" or value ~= value then return default end
    return math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
end

local function NameLimit(value)
    if value == 0 then return 0 end
    return Bounded(value, 0, 3, 8)
end

function Compass:GetNameLetters()
    return NameLimit(settings and settings.partyCompassNameLetters)
end

function Compass:GetSizePercent()
    return Bounded(settings and settings.partyCompassSize, 100, Compass.SizeRange[1], Compass.SizeRange[2])
end

function Compass:GetClassColours()
    return not settings or settings.partyCompassClassColours ~= false
end

local function Prefix(name, count)
    local start = 1
    for _ = 1, count do
        local _, last = name:find(".[\128-\191]*", start)
        if not last then break end
        start = last + 1
    end
    return name:sub(1, start - 1)
end

local function FormatDistance(meters)
    if not meters then return "—" end
    if meters < 1000 then return ("%d m"):format(meters) end
    if meters < 9950 then return ("%.1f km"):format(meters / 1000) end
    return ("%d km"):format(math.floor(meters / 1000 + 0.5))
end

local function ClassColourCode(colour)
    if not colour then return nil end
    return ("|cff%02x%02x%02x"):format(math.floor(colour.r * 255 + 0.5),
        math.floor(colour.g * 255 + 0.5), math.floor(colour.b * 255 + 0.5))
end

local function CancelDrag()
    local tab = dragging
    dragging = nil
    if tab then
        tab:StopMovingOrSizing()
        Dock.Place(tab, tab.position)
    end
end

local function PositionHonor(rise)
    if not layout or not layout.honor then return end
    local rect = layout.honor
    rect.y = layout.upperDeck.y + layout.upperDeck.height + rise
    if Dock.Player and Dock.Player.honor then Dock.Place(Dock.Player.honor, rect) end
end

local function PlaceTabs()
    local count = distanceHidden and 0 or #members
    local leftCount = math.ceil(count / 2)
    local health, mana, deck = layout.health, layout.mana, layout.upperDeck
    -- The upper deck remains a stable anchor when a meter has no usable geometry.
    local function usable(rect) return rect and rect.width > 0 and rect.height > 0 end
    if not usable(health) or not usable(mana) then
        local half = deck.width / 2
        local portrait = layout.portrait
        local clearance = portrait and portrait.width / 2 or 0
        local width = math.max(1, half - clearance)
        health = usable(health) and health or { x = deck.x, y = deck.y, width = width, height = deck.height }
        mana = usable(mana) and mana or { x = deck.x + deck.width - width, y = deck.y, width = width, height = deck.height }
    end
    local scale = math.min(1, deck.height / 60, health.width / 154, mana.width / 154)
    scale = scale * Compass:GetSizePercent() / 100
    local minimumWidth = minimumBadgeWidth * scale
    local preferredWidth = minimumWidth
    for index, member in ipairs(members) do
        local tab = tabs[index]
        local label = tab:GetFontString()
        if tab.font then Dock.Fonts.ApplyFont(label, tab.font, math.max(7, tab.fontSize * scale), tab.fontFlags or "", "party") end
        -- Reserve enough space for the name and a distance in kilometres.
        label:SetText(member.labelName .. " 9.9 km")
        local textWidth = math.ceil(label:GetUnboundedStringWidth()) + (labelLeft + labelRight) * scale + 2
        preferredWidth = math.max(preferredWidth, textWidth)
    end
    local height, gap = 18 * scale, 5 * scale
    local portraitGap = 8 * scale
    local y = deck.y + deck.height - 4 * scale
    PositionHonor(count > 0 and (height - 4 * scale + 3) or 0)
    for index, tab in ipairs(tabs) do
        if index <= count then
            local onLeft = index % 2 == 1
            local meter = onLeft and health or mana
            local sideCount = onLeft and leftCount or count - leftCount
            local available = meter.width - portraitGap - (sideCount - 1) * gap
            local width = math.min(preferredWidth, available / sideCount)
            local offset = index > 2 and width + gap or 0
            local x = onLeft and (meter.x + meter.width - portraitGap - width - offset)
                or (meter.x + portraitGap + offset)
            tab.slotBounds = { rowAnchor = deck.rowAnchor, x = x, y = y, width = width, height = height }
            local contentScale = math.min(scale, width / minimumBadgeWidth)
            tab.contentScale = contentScale
            local ringSize = ringDiameter * contentScale
            -- Even facing down at the largest setting, the needle can only graze the trim.
            local lowerEdge = meter.y + meter.height - meter.height * 0.04
            local centerY = math.max(height / 2 - 2.5 * contentScale, lowerEdge - y + arrowReach * contentScale)
            tab.ring:SetSize(ringSize, ringSize)
            tab.ring:ClearAllPoints()
            tab.ring:SetPoint("CENTER", tab, "BOTTOMLEFT", ringSize / 2, centerY)
            tab.well:SetSize(ringSize * 0.90, ringSize * 0.90)
            tab.arrow:SetSize(ringSize * arrowScale, ringSize * arrowScale)
            tab.labelSize = math.max(7, tab.fontSize * contentScale)
            tab.distanceText = nil
            tab:Show()
        else
            tab:Hide()
        end
    end
end

local function PaintLabel(tab, member, suffix, availableWidth)
    local label = tab:GetFontString()
    if tab.font then Dock.Fonts.ApplyFont(label, tab.font, tab.labelSize, tab.fontFlags or "", "party") end
    local name = member.labelName
    label:SetText(name .. suffix)
    local width = label:GetUnboundedStringWidth()
    -- Trim the name to three characters before reducing the text size.
    while width > availableWidth and #name > #member.minimumName do
        name = name:gsub(".[\128-\191]*$", "")
        label:SetText(name .. suffix)
        width = label:GetUnboundedStringWidth()
    end
    if tab.font and width > availableWidth then
        Dock.Fonts.ApplyFont(label, tab.font, math.max(1, tab.labelSize * availableWidth / width), tab.fontFlags or "", "party")
        width = label:GetUnboundedStringWidth()
    end
    if member.colourCode then label:SetText(member.colourCode .. name .. "|r" .. suffix) end
    return width
end

local function SetLabelInsets(tab, left, right)
    local label = tab:GetFontString()
    local y = -tab.contentScale
    label:ClearAllPoints()
    label:SetPoint("LEFT", tab, "LEFT", left, y)
    label:SetPoint("RIGHT", tab, "RIGHT", -right, y)
end

local function PaintBadge(tab, member, suffix, travelling)
    local scale, slot = tab.contentScale, tab.slotBounds
    if travelling then
        local padding, shipWidth, gap = 8 * scale, 24 * scale, 6 * scale
        local right = padding + gap + shipWidth
        local reserved = padding + right + 2
        local nameWidth = PaintLabel(tab, member, suffix, slot.width - reserved)
        local width = math.min(slot.width, math.ceil(nameWidth + reserved))
        -- Keep compact plates centred within their party slots.
        tab.position = { rowAnchor = slot.rowAnchor, x = slot.x + (slot.width - width) / 2, y = slot.y, width = width, height = slot.height }
        Dock.Place(tab, tab.position)
        SetLabelInsets(tab, padding, right)
        tab.ship:ClearAllPoints()
        tab.ship:SetSize(shipWidth, 14 * scale)
        tab.ship:SetPoint("RIGHT", tab, "RIGHT", -padding, -1.5 * scale)
    else
        if tab.position ~= slot then
            tab.position = slot
            Dock.Place(tab, slot)
            SetLabelInsets(tab, labelLeft * scale, labelRight * scale)
        end
        tab.labelWidth = slot.width - (labelLeft + labelRight) * scale - 2
        PaintLabel(tab, member, suffix, tab.labelWidth)
    end
end

local function MemberStatus(unit)
    if settings.partyShowStatus == false then return end
    if UnitIsConnected then
        local online = UnitIsConnected(unit)
        if not isSecret(online) and online == false then return "Offline" end
    end
    if UnitIsDeadOrGhost then
        local dead = UnitIsDeadOrGhost(unit)
        if not isSecret(dead) and dead then return "Dead" end
    end
end

local function PaintTab(tab, member, colorArrows)
    local status = MemberStatus(member.unit)
    local distance, heading, continent = member.distance, member.heading, member.continent
    if status then distance, heading, continent = nil, nil, nil end
    local suffix = continent and "" or " " .. (status or FormatDistance(distance))
    if tab.distanceText ~= suffix then
        PaintBadge(tab, member, suffix, continent ~= nil)
        tab.distanceText = suffix
    end
    local arrowColour = colorArrows and member.colour
    if tab.arrowColour ~= arrowColour then
        if arrowColour then tab.arrow:SetVertexColor(arrowColour.r, arrowColour.g, arrowColour.b)
        else tab.arrow:SetVertexColor(0.98, 0.89, 0.78) end
        tab.arrowColour = arrowColour
    end
    local hasHeading = heading ~= nil and continent == nil
    tab.ring:SetShown(hasHeading)
    tab.well:SetShown(hasHeading)
    tab.arrow:SetShown(hasHeading)
    if heading and heading ~= tab.heading then tab.arrow:SetRotation(-heading) end
    tab.heading = heading
    tab.continent = continent
    tab.ship:SetShown(continent ~= nil)
end

local function PaintTabs(initial)
    local available = false
    for _, member in ipairs(members) do
        member.distance, member.heading, member.continent = Dock.PartyBearing:Read(member.unit)
        if member.distance ~= nil then available = true end
    end
    -- Keep the roster alive while hidden. Avoid flicker during brief data gaps.
    local hide = false
    if settings.partyHideNoDistance ~= false and #members > 0 and not available then
        local now = GetTime()
        missingSince = missingSince or now
        hide = distanceHidden or initial or now - missingSince >= 1
    else
        missingSince = nil
    end
    if initial or hide ~= distanceHidden then
        CancelDrag()
        distanceHidden = hide
        PlaceTabs()
    end
    if distanceHidden then return end
    local colorArrows = Compass:GetClassColours()
    for index, member in ipairs(members) do
        local tab = tabs[index]
        if tab ~= dragging then PaintTab(tab, member, colorArrows) end
    end
end

local function DropTab(tab)
    if dragging ~= tab then return end
    CancelDrag()
    for index, other in ipairs(tabs) do
        if index <= #members and other ~= tab and other:IsMouseOver() then
            local from = tab.slot
            members[from], members[index] = members[index], members[from]
            local order = {}
            for slot, member in ipairs(members) do order[slot] = member.id end
            settings[orderKey] = order
            break
        end
    end
    PlaceTabs()
    PaintTabs()
end

local function BuildTabs()
    for index = 1, 4 do
        local tab = Dock.Theme.DeckTab(Dock.Canvas, nil, "ForeverDockPartyCompassTab" .. index, "party")
        tab.slot = index
        tab:SetFrameLevel(Dock.Canvas:GetFrameLevel() + 5)
        tab:SetMovable(true)
        tab:SetDontSavePosition(true)
        tab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        tab:RegisterForDrag("LeftButton")
        tab:SetScript("OnClick", function(self, button)
            if button ~= "RightButton" or dragging or not (MenuUtil and MenuUtil.CreateContextMenu) then return end
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            MenuUtil.CreateContextMenu(self, function(_, menu)
                menu:CreateButton("Turn off party tracker", function()
                    Dock:SetPartyCompassEnabled(false)
                end)
            end)
        end)
        tab:SetScript("OnDragStart", function(self)
            if dragging or #members < 2 then return end
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            dragging = self
            self:StartMoving()
        end)
        tab:SetScript("OnDragStop", DropTab)
        tab:SetScript("OnEnter", function(self)
            local member = members[self.slot]
            if not member or dragging then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(member.name)
            if self.continent then
                local continent = type(self.continent) == "string" and self.continent or nil
                local zone = Dock.PartyBearing:GetZone(member.unit)
                local location = zone and continent and (zone .. ", " .. continent) or zone or continent
                GameTooltip:AddLine(location or "On another continent", 0.83, 0.9, 0.93)
            end
            if #members > 1 then GameTooltip:AddLine("Drag onto another tab to swap.", 0.9, 0.85, 0.8) end
            GameTooltip:Show()
        end)
        tab:SetScript("OnLeave", function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        tab:SetScript("OnHide", function(self)
            if dragging == self then CancelDrag() end
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        tab.well = tab:CreateTexture(nil, "OVERLAY")
        tab.well:SetTexture(Dock.Theme.PortraitWell)
        tab.well:SetVertexColor(0.58, 0.58, 0.58)
        tab.ring = tab:CreateTexture(nil, "OVERLAY", nil, 1)
        Dock.Theme.SetTexture(tab.ring, Dock.Theme.PortraitRing)
        tab.well:SetPoint("CENTER", tab.ring)
        tab.arrow = tab:CreateTexture(nil, "OVERLAY", nil, 2)
        tab.arrow:SetTexture(arrowPath)
        tab.arrow:SetPoint("CENTER", tab.ring)
        tab.arrow:SetVertexColor(0.98, 0.89, 0.78)
        tab.ship = tab:CreateTexture(nil, "OVERLAY")
        Dock.Theme.SetTexture(tab.ship, shipPath)
        tab.ship:Hide()
        local label = tab:GetFontString()
        tab.font, tab.fontSize, tab.fontFlags = label:GetFont()
        tabs[index] = tab
        tab:Hide()
    end
end

local function OnUpdate(_, delta)
    elapsed = elapsed + delta
    if elapsed < (distanceHidden and 1 or 0.12) then return end
    elapsed = 0
    PaintTabs()
end

local function InstanceKind()
    if not IsInInstance then return "none" end
    local _, kind = IsInInstance()
    return ReadText(kind) or "none"
end

local function GroupUnits()
    local units, kind = {}, InstanceKind()
    local grouped, raid = IsInGroup(), IsInRaid()
    if isSecret(grouped) or not grouped or isSecret(raid) then return units, "no readable group" end
    local option = kind == "pvp" and "partyShowBattlegrounds" or raid and "partyShowRaids"
        or kind == "party" and "partyShowDungeons" or "partyShowParties"
    if not raid then
        for i = 1, 4 do
            local unit = "party" .. i
            local exists = UnitExists(unit)
            if not isSecret(exists) and exists then units[#units + 1] = unit end
        end
        return units, "party", option
    end
    if not (GetRaidRosterInfo and UnitIsUnit and GetNumGroupMembers) then return units, "no roster API" end
    local count = GetNumGroupMembers()
    if isSecret(count) or type(count) ~= "number" then return units, "restricted roster" end
    local roster, mine = {}, nil
    for i = 1, math.min(count, 40) do
        local unit = "raid" .. i
        local exists = UnitExists(unit)
        if not isSecret(exists) and exists then
            local ok, _, _, group = pcall(GetRaidRosterInfo, i)
            local matched, isPlayer = pcall(UnitIsUnit, unit, "player")
            if ok and matched and not isSecret(group) and type(group) == "number"
                and group >= 1 and group <= 8 and not isSecret(isPlayer) then
                if isPlayer then mine = group else roster[#roster + 1] = { unit, group } end
            end
        end
    end
    if not mine then return units, "subgroup unavailable" end
    for _, entry in ipairs(roster) do
        if entry[2] == mine and #units < 4 then units[#units + 1] = entry[1] end
    end
    return units, "subgroup " .. mine, option
end

-- Explicit one-shot probe. Never print protected values, positions or names.
local function Probe(api, unit, position)
    if not api then return "unsupported" end
    local ok, value, second, _, map = pcall(api, unit)
    if not ok then return "blocked" end
    if isSecret(value) or isSecret(second) then return "restricted" end
    if position then
        if isSecret(map) then return "restricted" end
        return type(value) == "number" and type(second) == "number" and type(map) == "number"
            and map >= 0 and "readable" or "missing"
    end
    if second ~= true then return "unchecked" end
    if type(value) == "boolean" then return value and "in" or "out" end
    return type(value) == "number" and value >= 0 and "readable" or "missing"
end

function Compass:Diagnose(report)
    local units, group, option = GroupUnits()
    local enabled = settings and settings.partyCompassEnabled ~= false and option and settings[option] ~= false
    report(("%s / %s / %s / tracker %s / player position %s"):format(InstanceKind(), group,
        InCombatLockdown() and "combat" or "peace", enabled and "on" or "off", Probe(UnitPosition, "player", true)))
    self:DiagnoseRaidBuffs(report)
    if distanceHidden then report("Badges hidden: no subgroup distances available.") end
    for _, unit in ipairs(units) do
        local distance, heading = Dock.PartyBearing:Read(unit)
        report(("%s  position %s  distance %s  range %s  result %s"):format(unit,
            Probe(UnitPosition, unit, true), Probe(UnitDistanceSquared, unit), Probe(UnitInRange, unit),
            heading and "distance + arrow" or distance and "distance only" or "unavailable"))
    end
end

local function UpdateRoster()
    CancelDrag()
    local list, byID = {}, {}
    local nameLimit = Compass:GetNameLetters()
    local units, _, option = GroupUnits()
    orderKey = (option == "partyShowRaids" or option == "partyShowBattlegrounds") and "partySubgroupOrder" or "partyCompassOrder"
    if option and settings[option] ~= false then
        for _, unit in ipairs(units) do
            local name, realm = UnitName(unit)
            name, realm = ReadText(name), ReadText(realm)
            local fullName = name and realm and name .. "-" .. realm or name
            local id = ReadText(UnitGUID(unit)) or fullName or unit
            local class = ReadText(select(2, UnitClass(unit)))
            local colour = class and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class))
                or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
            local labelName = name or "?"
            if nameLimit > 0 then labelName = Prefix(labelName, nameLimit) end
            local member = { unit = unit, id = id, name = fullName or "Party member",
                labelName = labelName, minimumName = Prefix(labelName, 3),
                colour = colour, colourCode = ClassColourCode(colour) }
            byID[id] = member
            list[#list + 1] = member
        end
    end
    local ordered = {}
    local function Keep(id)
        local member = byID[id]
        if member then
            ordered[#ordered + 1] = member
            byID[id] = nil
        end
    end
    if #members > 0 then
        for _, member in ipairs(members) do Keep(member.id) end
    elseif type(settings[orderKey]) == "table" then
        for _, id in ipairs(settings[orderKey]) do Keep(id) end
    end
    for _, member in ipairs(list) do Keep(member.id) end
    members = ordered
    if #members > 0 and not tabs[1] then BuildTabs() end
    PaintTabs(true)
    elapsed = 0
    events:SetScript("OnUpdate", #members > 0 and OnUpdate or nil)
end

function Compass:AddPlayerBarRegions(areas, frames)
    if not settings then return end
    -- Build once so bars registered before the first party also cover later joins.
    if not tabs[1] then BuildTabs() end
    for _, tab in ipairs(tabs) do
        areas[#areas + 1], frames[#frames + 1] = tab, tab
    end
end

function Compass:SetNameLetters(value)
    if not settings then return end
    settings.partyCompassNameLetters = NameLimit(value)
    self:RefreshTheme()
end

function Compass:SetSizePercent(value)
    if not settings then return end
    settings.partyCompassSize = Bounded(value, 100, Compass.SizeRange[1], Compass.SizeRange[2])
    self:RefreshTheme()
end

function Compass:SetClassColours(enabled)
    if not settings then return end
    settings.partyCompassClassColours = enabled == true
    self:RefreshTheme()
end

-- Blizzard reuses compact party and raid member frames as the roster changes.
-- Only add artwork, never replace a frame script or change its unit or clicks.
-- Each family occupies a fixed slot from right to left. Group versions and
-- individual ranks count towards the same coverage. Ignore passive area auras.
local raidBuffs = {
    PALADIN = { {19740, 25782, 19742, 25894, 20217, 25898, 20911, 25899, 1038, 25895, 19977, 25890},
        {53601, 412019} }, -- Blessing, Sacred Shield
    PRIEST = { {1243, 21562}, {14752, 27681}, {976, 27683}, {6346} }, -- Fortitude, Spirit, Shadow Protection, Fear Ward
    DRUID = { {1126, 21849}, {467} }, -- Mark/Gift, Thorns
    MAGE = { {1459, 23028}, {604, 1008} }, -- Intellect, Dampen/Amplify
    WARLOCK = { {20707, 20762, 20763, 20764, 20765}, {5697}, {132, 2970, 11743} }, -- Soulstone, Breath, detection
    SHAMAN = { {974, 379}, {546}, {131} }, -- Earth Shield, Water Walking, Water Breathing
    WARRIOR = { {426972, 50720} }, -- Vigilance
}
local buffEvents, raidSlots, dirty = nil, {}, {}
local buffIDs, buffNames, families = {}, {}, nil
local groupMode, fullScan, settleAt, raidElapsed = nil, false, nil, 0
local nextFlat = 41
local unitEvents = {UNIT_AURA=true, UNIT_FLAGS=true, UNIT_CONNECTION=true, UNIT_IN_RANGE_UPDATE=true}

function Compass:HasRaidBuffs()
    return raidBuffs[ReadText(select(2, UnitClass("player")))] ~= nil
end

local function IndexBuffs()
    -- Resolve localised names so higher ranks match without reading a unit's spellbook.
    for index, family in ipairs(families) do
        for _, id in ipairs(family) do
            buffIDs[id] = index
            local name = C_Spell and C_Spell.GetSpellName and ReadText(C_Spell.GetSpellName(id))
            if name then buffNames[name] = index end
        end
    end
end

local function InitRaidBuffs(class)
    families = raidBuffs[class]
    IndexBuffs()
    -- Member1..5 are the compact party's real member buttons, not the portrait or pet frames.
    for i = 1, 5 do raidSlots[i] = {name="CompactPartyFrameMember" .. i, party=true} end
    for i = 1, 40 do
        raidSlots[#raidSlots+1] = {name="CompactRaidFrame" .. i}
        raidSlots[#raidSlots+1] = {name="CompactRaidGroup" .. math.ceil(i/5) .. "Member" .. ((i-1)%5+1)}
    end
end

local function ReadBuffs(unit, textures)
    local restricted = false
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL|PLAYER")
        if not ok or isSecret(aura) then return true end
        if aura == nil then return restricted end
        if not Dock.IsReadableTable(aura) then return true end
        local id = aura.spellId
        local index = (not isSecret(id) and buffIDs[id]) or buffNames[ReadText(aura.name)]
        if index then
            -- WoW filters by caster even when it withholds the source token.
            local caster = ReadText(aura.sourceUnit)
            local mine = not caster or caster == "player"
            if not mine and UnitIsUnit then mine = UnitIsUnit(caster, "player") end
            if not isSecret(mine) and mine then
                if isSecret(aura.icon) then restricted = true else textures[index] = aura.icon end
            end
        elseif isSecret(id) and not ReadText(aura.name) then
            restricted = true
        end
    end
    return true
end

local function RaidUnit(frame, slot, partyPreview)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    if slot.party and (isSecret(partyPreview) or partyPreview) then return end
    local frameType = frame.frameType
    if isSecret(frameType) or frameType == "raidFake" then return end
    local visible = frame:IsVisible()
    if isSecret(visible) or not visible or isSecret(frame.displayedUnit) then return end
    local unit = ReadText(frame.displayedUnit) or ReadText(frame.unit)
    if not unit then return end
    if groupMode == "raid" then
        if unit:match("^raid%d+$") then return unit end
    elseif slot.party and (unit == "player" or unit:match("^party[1-4]$")) then
        return unit
    end
end

local function ClearSlot(slot)
    if slot.icons then for _, icon in ipairs(slot.icons) do icon:Hide() end end
    if slot.textures then wipe(slot.textures) end
    slot.unit, slot.restricted = nil, nil
end

-- The native power bar is a higher-level child (not a texture on the unit
-- button). A larger texture sublayer on the button cannot draw above it.
local function EnsureBuffArtwork(slot, frame)
    if InCombatLockdown() then return end
    local health, power = frame.healthBar, frame.powerBar
    if isSecret(health) or isSecret(power) then return end
    if (health and health.IsForbidden and health:IsForbidden())
        or (power and power.IsForbidden and power:IsForbidden()) then return end
    local baseLevel = frame:GetFrameLevel()
    local powerLevel = baseLevel
    if power then powerLevel = power:GetFrameLevel() end
    if isSecret(baseLevel) or isSecret(powerLevel) or type(baseLevel) ~= "number"
        or type(powerLevel) ~= "number" then return end
    local level = math.max(baseLevel, powerLevel) + 1

    -- Track the health area's lower edge; WoW moves it up when resources are
    -- enabled (including healer-only bars), so the mana stays unobscured.
    local anchor = health or frame
    local pad = health and 1 or 2
    local size = #families >= 4 and 10 or 13
    local width = frame:GetWidth()
    if not isSecret(width) and type(width) == "number" and width > 0 then
        size = math.max(1, math.min(size, math.floor((width - 3) / #families) - 1))
    end
    local height = anchor:GetHeight()
    if not isSecret(height) and type(height) == "number" and height > 0 then
        size = math.max(1, math.min(size, math.floor(height) - 2*pad))
    end

    if not slot.icons then
        -- Artwork only: never alter the level, visibility, scripts or clicks
        -- of a native frame. Keep this child in the native frame's strata.
        local host = CreateFrame("Frame", nil, frame)
        host:SetAllPoints(frame)
        host:EnableMouse(false)
        if host.SetMouseClickEnabled then host:SetMouseClickEnabled(false) end
        if host.SetMouseMotionEnabled then host:SetMouseMotionEnabled(false) end
        slot.host, slot.icons, slot.textures = host, {}, {}
        for index = 1, #families do
            local icon = host:CreateTexture(nil, "OVERLAY", nil, 7)
            icon:SetTexCoord(.07, .93, .07, .93)
            icon:Hide()
            slot.icons[index] = icon
        end
    end

    -- Recheck the layer and geometry on the existing tick; only mutate our
    -- own artwork when the native layout actually changes, out of combat.
    local hostLevel = slot.host:GetFrameLevel()
    if not isSecret(hostLevel) and hostLevel ~= level then slot.host:SetFrameLevel(level) end
    if slot.anchor ~= anchor or slot.size ~= size then
        for index, icon in ipairs(slot.icons) do
            icon:SetSize(size, size)
            icon:ClearAllPoints()
            icon:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -pad - (index-1)*(size+1), pad)
        end
        slot.anchor, slot.size = anchor, size
    end
end

local function UpdateRaidBuffs(force)
    if groupMode == "raid" then
        -- Blizzard draws from one numbered pool for members, pets and targets.
        -- The 40th raid member can be bound to a frame numbered above 40.
        while _G["CompactRaidFrame" .. nextFlat] do
            raidSlots[#raidSlots+1] = {name="CompactRaidFrame" .. nextFlat}
            nextFlat = nextFlat + 1
        end
    end
    local edit = EditModeManagerFrame
    local preview = edit and edit.ArePartyFramesForcedShown and edit:ArePartyFramesForcedShown()
    for i = 1, groupMode == "raid" and #raidSlots or 5 do
        local slot = raidSlots[i]
        local frame = _G[slot.name]
        if frame ~= slot.frame then
            ClearSlot(slot)
            slot.frame, slot.host, slot.icons, slot.textures = frame, nil, nil, nil
            slot.anchor, slot.size = nil, nil
        end
        local unit = RaidUnit(frame, slot, preview)
        if unit then EnsureBuffArtwork(slot, frame) end
        if slot.icons and (force or unit ~= slot.unit or dirty[unit]) then
            slot.unit = unit
            wipe(slot.textures)
            slot.restricted = unit and ReadBuffs(unit, slot.textures)
            for index, icon in ipairs(slot.icons) do
                local texture = slot.textures[index]
                if texture then icon:SetTexture(texture) end
                icon:SetShown(texture ~= nil)
            end
        end
    end
    wipe(dirty)
end

local function StopRaidBuffs()
    buffEvents:SetScript("OnUpdate", nil)
    for event in pairs(unitEvents) do buffEvents:UnregisterEvent(event) end
    groupMode, fullScan, settleAt, raidElapsed = nil, false, nil, 0
    wipe(dirty)
    for _, slot in ipairs(raidSlots) do ClearSlot(slot) end
end

function Compass:DiagnoseRaidBuffs(report)
    if not buffEvents or not buffEvents:IsEventRegistered("UNIT_AURA") then return end
    local visible, shown, restricted = 0, 0, 0
    for _, slot in ipairs(raidSlots) do
        if slot.unit then
            visible = visible + 1
            if slot.textures and next(slot.textures) then shown = shown + 1 end
            if slot.restricted then restricted = restricted + 1 end
        end
    end
    report(("Raid-style frames %d / with my buffs %d / restricted scans %d"):format(visible, shown, restricted))
end

local function TickRaidBuffs(_, delta)
    raidElapsed = raidElapsed + delta
    if raidElapsed < .25 then return end
    raidElapsed = 0
    -- One follow-up after the native roster and aura data have had a chance to settle.
    -- No periodic aura scans and no retained record of casts.
    if settleAt and GetTime() >= settleAt then fullScan, settleAt = true, nil end
    UpdateRaidBuffs(fullScan)
    fullScan = false
end

local function RaidChanged(self, event, unit)
    if unitEvents[event] then
        unit = ReadText(unit)
        if unit and (unit == "player" or unit:match("^party[1-4]$") or unit:match("^raid%d+$")) then
            dirty[unit] = true
            if groupMode == "raid" and unit == "player" then
                local index = UnitInRaid("player")
                if not isSecret(index) and type(index) == "number" then dirty["raid"..index] = true end
            end
        end
        return
    end
    if event == "SPELLS_CHANGED" then IndexBuffs() end
    local grouped, raid = IsInGroup(), IsInRaid()
    if isSecret(grouped) or isSecret(raid) or not grouped then
        if groupMode then StopRaidBuffs() end
        return
    end
    local mode = raid and "raid" or "party"
    if mode ~= groupMode then
        if groupMode then StopRaidBuffs() end
        groupMode = mode
        for name in pairs(unitEvents) do self:RegisterEvent(name) end
        self:SetScript("OnUpdate", TickRaidBuffs)
    elseif not event then
        return -- Unrelated options refreshed; nothing changed for the buff indicators.
    end
    fullScan, settleAt = true, GetTime() + 1
end

local function RefreshRaidBuffs()
    local _, class = UnitClass("player")
    if not settings or settings.raidBlessings == false or not raidBuffs[ReadText(class)]
        or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
        if buffEvents then
            buffEvents:UnregisterAllEvents()
            StopRaidBuffs()
        end
        return
    end
    if not buffEvents then
        InitRaidBuffs(class)
        buffEvents = CreateFrame("Frame")
        buffEvents:SetScript("OnEvent", RaidChanged)
    end
    buffEvents:RegisterEvent("GROUP_ROSTER_UPDATE")
    buffEvents:RegisterEvent("SPELLS_CHANGED")
    buffEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
    buffEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
    buffEvents:RegisterEvent("PLAYER_DEAD")
    buffEvents:RegisterEvent("PLAYER_ALIVE")
    buffEvents:RegisterEvent("PLAYER_UNGHOST")
    RaidChanged(buffEvents)
end

function Compass:RefreshTheme()
    RefreshRaidBuffs()
    if not layout or not settings or settings.partyCompassEnabled == false then
        CancelDrag()
        for _, tab in ipairs(tabs) do tab:Hide() end
        members = {}
        distanceHidden, missingSince = false, nil
        PositionHonor(0)
        if events then
            events:UnregisterAllEvents()
            events:SetScript("OnUpdate", nil)
        end
        return
    end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", function(_, event, unit)
            if event ~= "UNIT_NAME_UPDATE" or (ReadText(unit) and (unit:match("^party[1-4]$") or unit:match("^raid%d+$"))) then
                UpdateRoster()
            end
        end)
    end
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("UNIT_NAME_UPDATE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    UpdateRoster()
end

function Compass:Apply(geometry, profile)
    layout, settings = geometry, profile
    self:RefreshTheme()
end

function Compass:Relinquish()
    layout, settings = nil, nil
    self:RefreshTheme()
end
