local _, Dock = ...

local ceil, floor, min, max = math.ceil, math.floor, math.min, math.max
local defaultCenterGap = 0.5
local defaultUpperCenterGap = 0
local defaultIconSize, defaultPadding = 85, 3
local minimumTooltipWidth, raisedTooltipWidth = 180, 260
-- Keep the original two storage slots for each role. New slots use the unclaimed tail.
local floatingStorageSlots = { offense = { 1, 2, 5, 6, 7, 8 }, healing = { 3, 4, 9, 10, 11, 12 } }
local maxFloatingButtons = 12 + #floatingStorageSlots.offense
local extensionEdges = { left = true, right = true, top = true, bottom = true }
local dockedBars = {
    { key = "bottomLeft", label = "Bottom left", bar = 1 },
    { key = "bottomRight", label = "Bottom right", bar = 3 },
    { key = "topLeft", label = "Top left", bar = 2 },
    { key = "topRight", label = "Top right", bar = 6 },
}
local assignableBars = { 1, 2, 3, 4, 5, 6, 7, 8 }
local dockedBarLimits = { count = { 1, 12 }, size = { 25, 175 }, padding = { 0, 24 } }

-- Shared between numeric entry, saved-value validation and final geometry.
local editRange = { gridGap=128, buttonNudge=96, groupMin=25, groupMax=150, petMin=25, petMax=200 }

local function GetFloatingSource(settings, role)
    local sources = settings and settings.floatingSources
    return (sources and sources[role]) or (role == "healing" and 8 or 7)
end

local function DockedBarValue(value, key, default)
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then return default end
    local limit = dockedBarLimits[key]
    return max(limit[1], min(limit[2], floor(value + 0.5)))
end

local function GetCombatSize(settings)
    return DockedBarValue(settings and settings.combatSize, "size", defaultIconSize)
end

local function GetDockedBar(settings, key)
    local profile = type(settings) == "table" and settings.dockedBars
    for _, position in ipairs(dockedBars) do
        if position.key == key then
            local saved = type(profile) == "table" and profile[key]
            if type(saved) ~= "table" then saved = {} end
            local bar = position.bar
            for _, available in ipairs(assignableBars) do
                if available == saved.bar then
                    bar = available
                    break
                end
            end
            return {
                bar = bar,
                count = DockedBarValue(saved.count, "count", 12),
                size = DockedBarValue(saved.size, "size", defaultIconSize),
                padding = DockedBarValue(saved.padding, "padding", defaultPadding),
                hideEmpty = saved.hideEmpty == true,
            }
        end
    end
end

local function Rect(x, y, width, height)
    return { x = floor(x + 0.5), y = floor(y + 0.5), width = width, height = height }
end

local function ReferenceScale(width, height)
    return min(1, width / 1820, height / 1024)
end

local function ScaledSize(reference, scale)
    return max(1, floor(reference * scale + 0.5))
end

local function IconSize(percent, scale)
    -- Quarter units exactly divide the width of a default twelve-button row.
    return max(1, floor(45 * percent / 100 * scale * 4 + 0.5) / 4)
end

local function SizeDockedBar(settings, position, scale, availableWidth)
    local row = GetDockedBar(settings, position.key)
    row.buttonSize = IconSize(row.size, scale)
    row.gap = row.padding == 0 and 0 or ScaledSize(row.padding, scale)
    row.width = row.count * row.buttonSize + (row.count - 1) * row.gap
    if row.width > availableWidth then
        -- Preserve the icon-to-padding ratio while fitting within the side panels.
        local fit = availableWidth / row.width
        row.buttonSize, row.gap, row.width = row.buttonSize * fit, row.gap * fit, availableWidth
    end
    return row
end

local function PlaceDockedBar(layout, row, x, y, hidden, travelHidden)
    local rect = Rect(x, y, row.width, row.buttonSize)
    rect.count, rect.hideEmpty, rect.hidden = row.count, row.hideEmpty, hidden
    rect.travelHidden = travelHidden
    rect.buttonSize, rect.gap = row.buttonSize, row.gap
    layout.bars[row.bar] = rect
end

local function Managed(settings, key)
    return not settings.components or settings.components[key] ~= false
end

local function PlaceShoulderButtons(layout)
    local deck = layout.upperDeck
    -- The upper deck starts at the top edge of the shared rail.
    local designWidth, buttonWidth = 1024, 54
    local xScale = (deck.width - 2) / designWidth
    local yScale = deck.height / 57
    local function Button(left, mirror)
        return {
            x = deck.x + 1 + (mirror and designWidth - left - buttonWidth or left) * xScale,
            y = deck.y, width = buttonWidth * xScale, height = 28 * yScale,
        }
    end
    layout.menu = Button(53, false)
    layout.options = Button(111, false)
    layout.warhorse = Button(111, true)
    layout.bags = Button(53, true)
end

local function PanelHeight(value, minimum, limit, default)
    if type(value) ~= "number" or value ~= value or value == math.huge then value = default end
    return max(minimum, min(limit, floor(value + 0.5)))
end

local function GetChatHeight(width, height, requested)
    width, height = floor(width), floor(height)
    local scale = ReferenceScale(width, height)
    -- At narrower widths the bars can shrink sooner than the chat window.
    local chatMinimum = max(ScaledSize(228, scale), min(166, floor(height * 0.34)))
    local limit = max(chatMinimum, floor(height * 0.65))
    return PanelHeight(requested, chatMinimum, limit, chatMinimum), chatMinimum, limit
end

local function CombatInteger(value, minimum, maximum, fallback)
    value = tonumber(value)
    if not value or value ~= value or value == math.huge or value == -math.huge then return fallback end
    return min(maximum, max(minimum, floor(value + 0.5)))
end

local function GetCombatShape(settings, primary)
    settings = settings or {}
    local count = CombatInteger(settings.combatCount, 1, 12, 12)
    local rows = CombatInteger(settings.combatRows, 1, count, min(2, count))
    local columns = CombatInteger(settings.combatColumns, 1, count, ceil(count / rows))
    -- The selected dimensions must fit the count, with at least one button
    -- in each row and enough buttons to reach every configured column.
    if primary == "columns" then
        rows = min(count - columns + 1, max(ceil(count / columns), rows))
    else
        columns = min(count - rows + 1, max(ceil(count / rows), columns))
    end
    return count, rows, columns
end

local function GetCombatExtension(settings)
    settings = settings or {}
    local count = CombatInteger(settings.combatExtraCount, 0, maxFloatingButtons - GetCombatShape(settings), 0)
    local edge = settings.combatExtraEdge
    return count, extensionEdges[edge] and edge or "right"
end

local function GetCombatGapAxes(settings, extraCount)
    local _, rows, columns = GetCombatShape(settings)
    local extra, edge = GetCombatExtension(settings)
    if extraCount ~= nil then extra = extraCount end
    if edge == "left" or edge == "right" then
        columns = columns + ceil(extra / rows)
    else
        rows = rows + ceil(extra / columns)
    end
    return rows, columns
end

local function UsesFloatingStorage(profile)
    return GetCombatShape(profile) + GetCombatExtension(profile) > 12
end

local function RoleEnabled(settings, role)
    if role == "offense" then return settings.offenseBarEnabled ~= false end
    return role == "healing" and settings.healingBarEnabled == true
end

local function GetBarOwner(settings, bar)
    for _, position in ipairs(dockedBars) do
        local slot = settings.dockedBars and settings.dockedBars[position.key]
        if (slot and slot.bar or position.bar) == bar then return position.key end
    end
    if RoleEnabled(settings, "offense") and GetFloatingSource(settings, "offense") == bar then return "offense" end
    if settings.healingBarEnabled and GetFloatingSource(settings, "healing") == bar then return "healing" end
    if bar and settings.floatingStorage == bar
        and ((RoleEnabled(settings, "offense") and UsesFloatingStorage(settings)) or (settings.healingBarEnabled and UsesFloatingStorage(settings.healingBar))) then
        return "floatingStorage"
    end
end

-- A disabled dock position reserves its source for the native UI. Old profiles
-- may share an inactive situational source with an active position.
local function IsNativeBar(settings, number)
    for _, position in ipairs(dockedBars) do
        if GetDockedBar(settings, position.key).bar == number then return not Managed(settings, position.key) end
    end
    local reserved = false
    for _, role in ipairs({ "offense", "healing" }) do
        if GetFloatingSource(settings, role) == number then
            if RoleEnabled(settings, role) then return false end
            reserved = true
        end
    end
    return reserved
end

local function CombatGap(configuredGaps, index, defaultGap)
    local configured = type(configuredGaps) == "table" and configuredGaps[index] or nil
    return CombatInteger(configured, 0, editRange.gridGap, defaultGap)
end

local function CombatAxis(count, buttonSize, defaultGap, configuredGaps)
    local starts, gaps = { 0 }, {}
    for index = 1, count - 1 do
        local gap = CombatGap(configuredGaps, index, defaultGap)
        gaps[index] = gap
        starts[index + 1] = starts[index] + buttonSize + gap
    end
    return starts, gaps
end

local function AxisOffset(requested, origin, first, last, lower, upper)
    local minimum = ceil(lower - origin - first)
    local maximum = floor(upper - origin - last)
    local current = CombatInteger(requested, minimum, maximum, 0)
    return { minimum = minimum, maximum = maximum, current = max(minimum, min(maximum, current)) }
end

local function LayoutCombatBar(settings, width, height, bottom, originY, buttonSize, defaultGap, initialRise)
    local baseCount, rows, columns = GetCombatShape(settings)
    local extraCount, extensionEdge = GetCombatExtension(settings)
    local xStarts, columnGaps = CombatAxis(columns, buttonSize, defaultGap, settings.combatColumnGaps)
    local yStarts, rowGaps = CombatAxis(rows, buttonSize, defaultGap, settings.combatRowGaps)
    local nominalWidth = xStarts[columns] + buttonSize

    local positions, offsets = {}, {}
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    local savedOffsets = type(settings.combatButtonOffsets) == "table" and settings.combatButtonOffsets or {}
    local index = 0
    local function AddButton(x, y)
        index = index + 1
        local saved = savedOffsets[index]
        local dx = type(saved) == "table" and CombatInteger(saved.x, -editRange.buttonNudge, editRange.buttonNudge, 0) or 0
        local dy = type(saved) == "table" and CombatInteger(saved.y, -editRange.buttonNudge, editRange.buttonNudge, 0) or 0
        x, y = x + dx, y + dy
        positions[index], offsets[index] = { x = x, y = y }, { x = dx, y = dy }
        minX, minY = min(minX, x), min(minY, y)
        maxX, maxY = max(maxX, x + buttonSize), max(maxY, y + buttonSize)
    end

    for row = 1, rows do
        -- Leave at least one button for every remaining row.
        local rowCount = min(columns, baseCount - index - (rows - row))
        for column = 1, rowCount do
            AddButton(xStarts[column], yStarts[row])
        end
    end
    if extraCount > 0 then
        -- Keep the base grid's anchors and configured gaps. Each extension lane
        -- follows the existing row or column starts and grows away from the base.
        local vertical = extensionEdge == "left" or extensionEdge == "right"
        local positive = extensionEdge == "right" or extensionEdge == "top"
        local starts = vertical and yStarts or xStarts
        local gaps = vertical and columnGaps or rowGaps
        local configured = vertical and settings.combatColumnGaps or settings.combatRowGaps
        local boundary = vertical and columns or rows
        local edge
        if vertical then edge = positive and maxX or minX
        else edge = positive and maxY or minY end
        for first = 1, extraCount, #starts do
            local gap = CombatGap(configured, boundary, defaultGap)
            gaps[boundary] = gap
            boundary = boundary + 1
            edge = positive and edge + gap or edge - buttonSize - gap
            local laneCount = min(#starts, extraCount - first + 1)
            local start = floor((#starts - laneCount) / 2) + 1
            for i = start, start + laneCount - 1 do
                if vertical then AddButton(edge, starts[i]) else AddButton(starts[i], edge) end
            end
            if positive then edge = edge + buttonSize end
        end
    end

    local inset = max(2, min(9, floor(width / 200)))
    local availableWidth, availableHeight = width - 2 * inset, height - inset - bottom - max(0, initialRise)
    if availableWidth <= 1 or availableHeight <= 1 then return end

    -- Keep one unit of room when fitting so whole-unit group offsets can
    -- place the complete grid, even when its button edges are fractional.
    local fit = min(1, (availableWidth - 1) / (maxX - minX), (availableHeight - 1) / (maxY - minY))
    local originX = floor((width - nominalWidth * fit) / 2 + 0.5)
    local groupOffsets = {
        x = AxisOffset(settings.combatXOffset, originX, minX * fit, maxX * fit, inset, width - inset),
        y = AxisOffset(settings.combatOffset, originY, minY * fit, maxY * fit, bottom, height - inset),
    }
    for button, position in ipairs(positions) do
        position.x, position.y = (position.x - minX) * fit, (position.y - minY) * fit
        local offset = offsets[button]
        offset.x, offset.y = offset.x * fit, offset.y * fit
    end
    for boundary, gap in ipairs(columnGaps) do columnGaps[boundary] = gap * fit end
    for boundary, gap in ipairs(rowGaps) do rowGaps[boundary] = gap * fit end

    return {
        x = originX + groupOffsets.x.current + minX * fit,
        y = originY + groupOffsets.y.current + minY * fit,
        width = (maxX - minX) * fit,
        height = (maxY - minY) * fit,
        rows = rows,
        columns = columns,
        count = baseCount + extraCount,
        baseCount = baseCount,
        extraCount = extraCount,
        extensionEdge = extensionEdge,
        hideEmpty = settings.combatHideEmpty == true,
        buttonSize = buttonSize * fit,
        gap = defaultGap * fit,
        requestedGap = defaultGap,
        positions = positions,
        columnGaps = columnGaps,
        rowGaps = rowGaps,
        buttonOffsets = offsets,
    }, groupOffsets
end

local function SituationalTransform(settings, role)
    local group = settings.situationalGroups and settings.situationalGroups[role]
    group = type(group) == "table" and group or {}
    return CombatInteger(group.scale, editRange.groupMin, editRange.groupMax, 100) / 100,
        CombatInteger(group.x, -2000, 2000, 0), CombatInteger(group.y, -2000, 2000, 0)
end

local function TransformSituationalBar(rect, settings, role, width, height)
    local factor, x, y = SituationalTransform(settings, role)
    if factor == 1 and x == 0 and y == 0 then return end
    rect.x = width / 2 + (rect.x - width / 2) * factor + x
    rect.y = height / 2 + (rect.y - height / 2) * factor + y
    for _, key in ipairs({ "width", "height", "buttonSize", "gap" }) do
        rect[key] = rect[key] * factor
    end
    for _, offsets in ipairs({ rect.positions, rect.buttonOffsets }) do
        for _, point in ipairs(offsets) do point.x, point.y = point.x * factor, point.y * factor end
    end
    for _, gaps in ipairs({ rect.columnGaps, rect.rowGaps }) do
        for index, gap in ipairs(gaps) do gaps[index] = gap * factor end
    end
end

local function Compute(width, height, settings, previewRows)
    width, height = floor(width), floor(height)
    settings = settings or {}

    local centerX = width / 2
    local scale = ReferenceScale(width, height)
    local function Size(reference)
        return ScaledSize(reference, scale)
    end

    local padding, gap = Size(10), Size(defaultPadding)
    local tooltipGap, trackerShare, statusMinWidth = Size(8), 0.44, 100
    local buttonSize = IconSize(defaultIconSize, scale)
    -- Keep the widest row clear of the outer trim on both ends.
    local endClearance = Size(6)
    local maxCompression = Size(6) + 2 * endClearance
    local function CenterGap(split)
        local compression = min(1, split / defaultCenterGap) * maxCompression
        return gap + max(0, floor(split * (buttonSize + gap) - compression + 0.5))
    end
    local lowerGap = CenterGap(settings.centerGap or defaultCenterGap)
    local upperGap = CenterGap(settings.upperCenterGap or defaultUpperCenterGap)
    local defaultBarWidth = 12 * buttonSize + 11 * gap
    local clearance = padding + endClearance
    local defaultDeckWidth = 2 * (defaultBarWidth + clearance) + max(lowerGap, upperGap)
    local minimumSide = ceil((statusMinWidth - 0.5) / trackerShare) + 2 * padding + tooltipGap
    local halfDeckLimit = max(defaultDeckWidth, width - 2 * minimumSide) / 2 - clearance
    local bottomLeft = SizeDockedBar(settings, dockedBars[1], scale, halfDeckLimit - lowerGap / 2)
    local bottomRight = SizeDockedBar(settings, dockedBars[2], scale, halfDeckLimit - lowerGap / 2)
    local topLeft = SizeDockedBar(settings, dockedBars[3], scale, halfDeckLimit - upperGap / 2)
    local topRight = SizeDockedBar(settings, dockedBars[4], scale, halfDeckLimit - upperGap / 2)
    local lowerHalf = max(defaultBarWidth, bottomLeft.width, bottomRight.width) + lowerGap / 2
    local upperHalf = max(defaultBarWidth, topLeft.width, topRight.width) + upperGap / 2
    local actionWidth = 2 * (max(lowerHalf, upperHalf) + clearance)
    local actionX = floor(centerX - actionWidth / 2 + 0.5)
    local actionRight = actionX + actionWidth
    local sideWidth = width - actionRight
    if actionX <= 2 * padding or sideWidth <= 4 * padding then return end

    local chatHeight = GetChatHeight(width, height, settings.chatHeight)
    -- The side panels meet the dock's layout edges. Its painted inset
    -- leaves the same visible gap on both sides.
    local availableWidth = sideWidth - 2 * padding - tooltipGap
    local trackerWidth = floor(availableWidth * trackerShare + 0.5)
    local trackerPadding = Size(7)
    local infoWidth = min(Size(180), padding + trackerWidth)
    local layout = {
        battleCondition = settings.centerBattleOnEnemy
            and (not settings.immersiveMode or settings.immersiveFollowCenterTarget ~= false)
            and "[combat][@target,harm,nodead]" or "[combat]",
        chat = Rect(0, Size(3), actionX, chatHeight),
        bars = {},
    }

    -- The deck art has a transparent margin below its painted edge.
    local centerBottom = -Size(4)
    local lowerY = centerBottom + Size(23)
    local spacingShift = Size(3)
    local lowerHeight = max(bottomLeft.buttonSize, bottomRight.buttonSize)
    local upperHeight = max(topLeft.buttonSize, topRight.buttonSize)
    local upperY = lowerY + lowerHeight + Size(12) - spacingShift
    local topInset = Size(16) + spacingShift - Size(11)
    local fullTop = floor(upperY + upperHeight + topInset + 0.5)
    layout.xp = Rect(centerX - lowerHalf, centerBottom + Size(10), 2 * lowerHalf, Size(11))
    local function RowGeometry(mode)
        if mode == "none" then return layout.xp.y + layout.xp.height + Size(6), lowerY end
        if mode == "top" or mode == "bottom" then
            local rowHeight = mode == "top" and upperHeight or lowerHeight
            return floor(lowerY + rowHeight + topInset + 0.5), lowerY
        end
        return fullTop, upperY
    end
    local normal = settings.centerRows or "both"
    local battle = settings.combatCenterRows or normal
    if battle == "normal" then battle = normal end
    if previewRows then
        normal = previewRows
        layout.battleCondition = "[combat]"
    end
    local hasTop = Managed(settings, "topLeft") or Managed(settings, "topRight")
    local hasBottom = Managed(settings, "bottomLeft") or Managed(settings, "bottomRight")
    local function AvailableRows(mode)
        if mode == "none" then return mode end
        local top, bottom = hasTop and mode ~= "bottom", hasBottom and mode ~= "top"
        return top and (bottom and "both" or "top") or (bottom and "bottom" or "none")
    end
    normal, battle = AvailableRows(normal), AvailableRows(battle)
    local actionTop, normalUpperY = RowGeometry(normal)
    local combatTop, combatUpperY = RowGeometry(battle)
    local combatShift = combatTop - actionTop
    local tuck = not previewRows and (settings.immersiveMode and "both" or settings.centerHoverRows)
    local tuckTop = normal ~= "bottom" and (tuck == "top" or tuck == "both")
    local tuckBottom = normal ~= "top" and (tuck == "bottom" or tuck == "both")
    local showTop = (normal == "both" or normal == "top") and not tuckTop
    local showBottom = (normal == "both" or normal == "bottom") and not tuckBottom
    local travel = showTop and (showBottom and "both" or "top") or (showBottom and "bottom" or "none")
    local travelTop, travelUpperY = RowGeometry(travel)
    local travelShift = travelTop - actionTop
    layout.actions = Rect(actionX, centerBottom, actionWidth, actionTop - centerBottom)
    PlaceDockedBar(layout, bottomLeft, centerX - lowerGap / 2 - bottomLeft.width, lowerY, normal == "top", not showBottom)
    PlaceDockedBar(layout, bottomRight, centerX + lowerGap / 2, lowerY, normal == "top", not showBottom)
    PlaceDockedBar(layout, topLeft, centerX - upperGap / 2 - topLeft.width, normalUpperY, normal == "bottom", not showTop)
    PlaceDockedBar(layout, topRight, centerX + upperGap / 2, normalUpperY, normal == "bottom", not showTop)
    layout.bars[bottomLeft.bar].combatHidden = battle == "top" or battle == "none"
    layout.bars[bottomRight.bar].combatHidden = battle == "top" or battle == "none"
    layout.bars[topLeft.bar].combatHidden = battle == "bottom" or battle == "none"
    layout.bars[topRight.bar].combatHidden = battle == "bottom" or battle == "none"
    for _, position in ipairs(dockedBars) do
        local number = GetDockedBar(settings, position.key).bar
        if not Managed(settings, position.key) then layout.bars[number] = nil
        elseif normal == "none" then layout.bars[number].hidden = true end
    end
    -- Park tucked holders below the viewport so their bindings still work.
    local parked = -fullTop - Size(4)
    layout.travelLowerShift = tuckBottom and parked or 0
    layout.travelUpperShift = tuckTop and parked or travelUpperY - normalUpperY
    layout.actions.travelGrowth = travelShift
    layout.upperRowShift = combatUpperY - normalUpperY
    layout.actions.combatGrowth = combatShift
    layout.buttonSize, layout.gap = buttonSize, gap

    local portraitWidth, portraitHeight = Size(84), Size(76)
    local plateHeight = Size(20)
    local portraitInset = portraitWidth / 2 - Size(7)
    local meterLift = Size(2)
    local meterBaseY = actionTop + Size(26) + Size(2)
    local meterY = meterBaseY + meterLift
    local plateWidth = min(Size(284), max(1, floor(actionWidth / 2 - portraitInset - Size(176))))
    layout.upperDeck = Rect(actionX, actionTop, actionWidth, Size(60))
    PlaceShoulderButtons(layout)
    layout.portrait = Rect(centerX - portraitWidth / 2, actionTop + Size(1), portraitWidth, portraitHeight)
    layout.portrait.hitInset = Size(9)
    layout.portrait.circleLift = meterLift
    local portraitClearance = Size(100)
    layout.portrait.nameWidth = Size(94)
    layout.portrait.tabOverlap = Size(11)
    layout.portrait.tabLift = Size(4)
    layout.portrait.tabRailInset = layout.portrait.y - actionTop + 1
    layout.portrait.tabWidth = min(Size(57),
        portraitClearance - layout.portrait.nameWidth / 2 + layout.portrait.tabOverlap - Size(5))
    layout.portrait.tabHeight = meterY - layout.portrait.y - 1 - Size(2) - layout.portrait.tabLift
    layout.health = Rect(centerX - portraitInset - plateWidth, meterY, plateWidth, plateHeight)
    layout.honor = Rect(layout.health.x, layout.upperDeck.y + layout.upperDeck.height, plateWidth, plateHeight)
    layout.mana = Rect(centerX + portraitInset, meterY, plateWidth, plateHeight)
    local castX = layout.health.x + Size(4)
    local castWidth = min(Size(222), max(1, floor(centerX - portraitClearance - castX)))
    layout.cast = Rect(castX, actionTop + Size(6), castWidth, Size(15))
    local auraX = centerX + portraitClearance
    local auraWidth = min(Size(204), max(1, floor(layout.warhorse.x - auraX - Size(8))))
    layout.auras = Rect(auraX, actionTop, auraWidth, meterBaseY - actionTop)
    -- Reserve the party lane even when solo, including the largest party badge.
    local companionY = layout.upperDeck.y + layout.upperDeck.height + Size(32)
    -- Reserve space before combat so secure pet controls never need moving on roster changes.
    local _, instanceKind
    if IsInInstance then _, instanceKind = IsInInstance() end
    local honorLane = not (issecretvalue and issecretvalue(instanceKind)) and instanceKind == "pvp"
    local function CompanionRect(key, x, w, h, auraRise)
        local percent = CombatInteger(settings[key .. "Scale"], editRange.petMin, editRange.petMax, 100)
        local factor = percent / 100
        w, h = w * factor, h * factor
        local dx = AxisOffset(settings[key .. "X"], x, 0, w, 0, width)
        local left = x + dx.current
        local topInset = auraRise and h * auraRise / 26 or 0
        local bottom, top = -min(0, combatShift, travelShift), height - max(0, combatShift, travelShift)
        local requestedY = settings[key .. "Y"]
        local dy = AxisOffset(requestedY, companionY, 0, h + topInset, bottom, top)
        -- Keep room for all four markers, even before a party forms.
        local function CrossesMeter(meter)
            return left < meter.x + meter.width + Size(2) and left + w > meter.x - Size(2)
        end
        if honorLane and CrossesMeter(layout.health) then
            local clearance = layout.honor.y + plateHeight + 3
            if settings.partyCompassEnabled ~= false and settings.partyShowBattlegrounds ~= false then
                clearance = clearance + 24
            end
            if companionY + dy.current < clearance and companionY + dy.current + h + topInset > layout.honor.y then
                dy.current = min(dy.maximum, clearance - companionY)
            end
        end
        local belowMarkers = meterY + plateHeight - Size(3)
        local overlapsMarkers = settings.partyCompassEnabled ~= false and dy.current < 0
            and companionY + dy.current + h + topInset > belowMarkers
            and (CrossesMeter(layout.health) or CrossesMeter(layout.mana))
        if overlapsMarkers then
            dy.current = 0
        end
        local rect = Rect(left, companionY + dy.current, w, h)
        rect.offsetX, rect.offsetY, rect.percent = dx, dy, percent
        rect.overlapsPartyMarkers = overlapsMarkers
        return rect
    end
    local wideWidth = min(Size(342), actionRight - auraX - Size(8))
    layout.wideClassControls = CompanionRect("petCommands", auraX, wideWidth, Size(26))
    layout.hunterPet = CompanionRect("hunterPet", layout.health.x, Size(146), Size(26), 22)
    layout.activeTotems = Rect(auraX, companionY, 4 * Size(26) + 3 * Size(4), Size(26))
    layout.activeTotems.gap = Size(4)

    -- Keep the tracker, compact chat and tooltip space independent of the center row count.
    local infoBottom = floor(centerBottom + 3 + (fullTop - centerBottom - 3) * 4 / 135 + 0.5)
    local infoTop = floor(fullTop + layout.upperDeck.height * 54 / 57 + 0.5)
    local infoHeight = infoTop - infoBottom
    local trackerAtEdge = settings.trackerAtScreenEdge == true
    local infoX = trackerAtEdge and width - padding - infoWidth or actionRight
    layout.trackerOffsets = {
        x = AxisOffset(settings.trackerXOffset, infoX, 0, infoWidth, 0, width),
        y = AxisOffset(settings.trackerYOffset, infoBottom, 0, infoHeight, 0, height),
    }
    layout.info = Rect(infoX + layout.trackerOffsets.x.current,
        infoBottom + layout.trackerOffsets.y.current, infoWidth, infoHeight)
    local innerX, innerY = layout.info.x + trackerPadding, layout.info.y + padding
    local innerWidth, innerHeight = infoWidth - 2 * trackerPadding, infoHeight - 2 * padding
    if innerWidth >= 55 and innerHeight >= 48 then
        local statusLift, statusGap = Size(3), Size(8)
        local statusHeight = min(max(38, Size(46)), innerHeight - statusLift - statusGap - max(54, Size(72)))
        local trackerBottom = innerY
        if innerWidth >= statusMinWidth and statusHeight >= 32 then
            layout.status = Rect(innerX, innerY + statusLift, innerWidth, statusHeight)
            trackerBottom = layout.status.y + statusHeight + statusGap
        end
        layout.quest = Rect(innerX, trackerBottom, innerWidth, innerY + innerHeight - trackerBottom)
    end
    -- Use the actual free space on either side of the positioned tracker.
    local left, right = actionRight, width - padding
    local trackerOn = Managed(settings, "tracker")
    if trackerOn then
        local before = min(right, layout.info.x - tooltipGap)
        local after = max(left, layout.info.x + infoWidth + tooltipGap)
        local preferredWidth = max(minimumTooltipWidth, availableWidth - trackerWidth)
        if before - left > right - after then
            right = min(before, left + preferredWidth)
        else
            left = max(after, right - preferredWidth)
        end
    end
    local tooltipY, tooltipHeight = infoBottom, min(infoHeight, 180)
    local aboveTracker = trackerOn and right - left < minimumTooltipWidth
    if right - left < minimumTooltipWidth then
        local w = min(raisedTooltipWidth, width - 2 * padding)
        if aboveTracker then
            right = max(w, min(width, layout.info.x + infoWidth))
            tooltipY = layout.info.y + infoHeight + tooltipGap
        else
            right = actionRight
            tooltipY = fullTop + (companionY - actionTop) + Size(26) + tooltipGap
        end
        left = right - w
        tooltipY = min(tooltipY, height - padding - tooltipHeight)
    end
    layout.tooltip = Rect(left, tooltipY, right - left, tooltipHeight)
    layout.tooltip.aboveTracker = aboveTracker
    layout.tooltip.maxHeight = min(tooltipHeight * 1.5, height - tooltipY - padding)

    local hudTop = max(layout.portrait.y + portraitHeight, layout.upperDeck.y + layout.upperDeck.height)
    -- Keep the original grid origin for saved offsets. Dock motion is in canvas
    -- units, applied after the group transform so scale never magnifies travel.
    local reference = settings.situationalReference
    if type(reference) ~= "table" or type(reference.grid) ~= "number" or type(reference.items) ~= "number" then
        reference = { grid = hudTop, items = hudTop + combatShift }
        -- Older profiles scaled battle travel with the grid. Preserve that
        -- first battle position, even for layouts already resized by the user.
        for _, role in ipairs({ "offense", "healing" }) do
            reference[role] = combatShift * (SituationalTransform(settings, role) - 1)
        end
    end
    layout.situationalReference = reference
    layout.dockDelta = hudTop - reference.items
    local gridDelta = hudTop - reference.grid
    local initialRise = reference.items - reference.grid
    hudTop = reference.grid
    if RoleEnabled(settings, "offense") then
        local combatSize = IconSize(GetCombatSize(settings), scale)
        local offense = GetFloatingSource(settings, "offense")
        if layout.bars[offense] then return end
        layout.bars[offense], layout.combatOffsets = LayoutCombatBar(settings, width, height, hudTop + Size(6),
            hudTop + Size(12), combatSize, gap, initialRise)
        if not layout.bars[offense] then return end
    end
    if settings.healingBarEnabled then
        local source = GetFloatingSource(settings, "healing")
        if layout.bars[source] then return end
        local healing = type(settings.healingBar) == "table" and settings.healingBar or {}
        local healingSize = IconSize(GetCombatSize(healing), scale)
        local originY = hudTop + Size(12)
        if settings.floatingDisplay == "always" and layout.combatOffsets then
            -- Give simultaneously visible grids separate starting positions.
            local offensive = layout.bars[GetFloatingSource(settings, "offense")]
            originY = originY + offensive.height + gap
        end
        layout.bars[source], layout.healingOffsets = LayoutCombatBar(healing, width, height, hudTop + Size(6),
            originY, healingSize, gap, initialRise)
        if not layout.bars[source] then return end
    end

    for _, role in ipairs({ "offense", "healing" }) do
        if RoleEnabled(settings, role) then
            local rect = layout.bars[GetFloatingSource(settings, role)]
            TransformSituationalBar(rect, settings, role, width, height)
            rect.y = rect.y + (reference[role] or 0)
            -- Limit the common translation, never individual saved offsets.
            local low, high = -rect.y, height - rect.height - rect.y
            local function include(center, size)
                local bottom, top = center - size / 2, center + size / 2
                if bottom >= 0 and top <= height then
                    low = max(low, initialRise - bottom)
                    high = min(high, initialRise + height - top)
                end
            end
            if Dock.SituationalFrames then Dock.SituationalFrames:IncludeBounds(settings, role, height, include) end
            if Dock.TimerVisibility then Dock.TimerVisibility:IncludeBounds(settings, role, height, include) end
            if low > high then low, high = -rect.y, height - rect.height - rect.y end
            local function displacement(delta)
                return max(low, min(delta, high))
            end
            local base = displacement(gridDelta)
            if settings[role .. "FollowDock"] == false then
                base = displacement(initialRise + (settings[role .. "FixedDelta"] or 0))
                rect.combatShift, rect.travelShift = 0, 0
            else
                rect.combatShift = displacement(gridDelta + combatShift) - base
                rect.travelShift = displacement(gridDelta + travelShift) - base
            end
            rect.followDelta = base - initialRise
            rect.y = rect.y + base
        end
    end
    return layout
end

Dock.Layout = {
    Compute = Compute,
    SituationalTransform = SituationalTransform,
    ImmersiveActive = function(settings)
        return settings.immersiveMode == true
            and (settings.immersivePauseInCombat == false or not InCombatLockdown())
    end,
    Managed = Managed,
    IsNativeBar = IsNativeBar,
    MaxFloatingButtons = maxFloatingButtons,
    FloatingStorageSlots = floatingStorageSlots,
    DefaultCenterGap = defaultCenterGap,
    DefaultUpperCenterGap = defaultUpperCenterGap,
    DockedBars = dockedBars,
    AssignableBars = assignableBars,
    DockedBarLimits = dockedBarLimits,
    EditRange = editRange,
    GetDockedBar = GetDockedBar,
    RoleEnabled = RoleEnabled,
    GetBarOwner = GetBarOwner,
    GetFloatingSource = GetFloatingSource,
    GetCombatSize = GetCombatSize,
    GetCombatShape = GetCombatShape,
    GetCombatExtension = GetCombatExtension,
    GetCombatGapAxes = GetCombatGapAxes,
    GetChatHeight = GetChatHeight,
}
