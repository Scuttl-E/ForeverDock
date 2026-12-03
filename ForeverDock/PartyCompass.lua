local _, Dock = ...

local Compass = {}
Dock.PartyCompass = Compass

local tabs, members = {}, {}
local layout, settings, events, dragging
local elapsed = 0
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
    return Bounded(settings and settings.partyCompassSize, 100, 75, 150)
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

local function PlaceTabs()
    local count = #members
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
        if tab.font then label:SetFont(tab.font, math.max(7, tab.fontSize * scale), tab.fontFlags) end
        -- Reserve enough space for the name and a distance in kilometres.
        label:SetText(member.labelName .. " 9.9 km")
        local textWidth = math.ceil(label:GetUnboundedStringWidth()) + (labelLeft + labelRight) * scale + 2
        preferredWidth = math.max(preferredWidth, textWidth)
    end
    local height, gap = 18 * scale, 5 * scale
    local portraitGap = 8 * scale
    local y = deck.y + deck.height - 4 * scale
    local pet = layout.wideClassControls
    local petTop = pet and Dock.ClassControls.area == pet and pet.y + pet.height
    local rightY = petTop and petTop + 2 * scale or y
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
            local slotY = onLeft and y or rightY
            tab.slotBounds = { rowAnchor = deck.rowAnchor, x = x, y = slotY, width = width, height = height }
            local contentScale = math.min(scale, width / minimumBadgeWidth)
            tab.contentScale = contentScale
            local ringSize = ringDiameter * contentScale
            -- Even facing down at the largest setting, the needle can only graze the trim.
            local lowerEdge = meter.y + meter.height - meter.height * 0.04
            if not onLeft and petTop then lowerEdge = petTop + 0.5 * contentScale end
            local centerY = math.max(height / 2 - 2.5 * contentScale, lowerEdge - slotY + arrowReach * contentScale)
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
    if tab.font then label:SetFont(tab.font, tab.labelSize, tab.fontFlags) end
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
        label:SetFont(tab.font, math.max(1, tab.labelSize * availableWidth / width), tab.fontFlags)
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

local function PaintTab(tab, member, colorArrows)
    local distance, heading, continent = Dock.PartyBearing:Read(member.unit)
    local suffix = continent and "" or " " .. FormatDistance(distance)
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

local function PaintTabs()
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
            settings.partyCompassOrder = order
            break
        end
    end
    PlaceTabs()
    PaintTabs()
end

local function BuildTabs()
    for index = 1, 4 do
        local tab = Dock.Theme.DeckTab(Dock.Canvas, nil, "ForeverDockPartyCompassTab" .. index)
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
    if elapsed < 0.12 then return end
    elapsed = 0
    PaintTabs()
end

local function UpdateRoster()
    CancelDrag()
    local list, byID = {}, {}
    local nameLimit = Compass:GetNameLetters()
    local inGroup, inRaid = IsInGroup(), IsInRaid()
    if not isSecret(inGroup) and inGroup and not isSecret(inRaid) and not inRaid then
        for index = 1, 4 do
            local unit = "party" .. index
            local exists = UnitExists(unit)
            if not isSecret(exists) and exists then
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
    elseif type(settings.partyCompassOrder) == "table" then
        for _, id in ipairs(settings.partyCompassOrder) do Keep(id) end
    end
    for _, member in ipairs(list) do Keep(member.id) end
    members = ordered
    if #members > 0 and not tabs[1] then BuildTabs() end
    PlaceTabs()
    PaintTabs()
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
    settings.partyCompassSize = Bounded(value, 100, 75, 150)
    self:RefreshTheme()
end

function Compass:SetClassColours(enabled)
    if not settings then return end
    settings.partyCompassClassColours = enabled == true
    self:RefreshTheme()
end

function Compass:RefreshTheme()
    if not layout or not settings or settings.partyCompassEnabled == false then
        CancelDrag()
        for _, tab in ipairs(tabs) do tab:Hide() end
        members = {}
        if events then
            events:UnregisterAllEvents()
            events:SetScript("OnUpdate", nil)
        end
        return
    end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", function(_, event, unit)
            if event ~= "UNIT_NAME_UPDATE" or (ReadText(unit) and unit:match("^party[1-4]$")) then
                UpdateRoster()
            end
        end)
    end
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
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
