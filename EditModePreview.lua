local _, Dock = ...

local Preview = {}
Dock.EditModePreview = Preview

local root, deck
local rows = {}

local function PreviewFrame(name, parent)
    local frame = CreateFrame("Frame", name, parent)
    frame:EnableMouse(false)
    frame:Hide()
    return frame
end

local function PaintRow(number, rect, style, backdrop)
    local row = rows[number]
    if not row then
        row = PreviewFrame("ForeverDockEditModePreviewRow" .. number, root)
        row.backdrop = PreviewFrame(nil, row)
        row.backdrop:SetAllPoints(row)
        Dock.Theme.Backdrop(row.backdrop, "tray")
        row.slots = {}
        rows[number] = row
    end
    Dock.Place(row, rect)
    row.backdrop:SetShown(backdrop == true)
    for index = 1, rect.count do
        local slot = row.slots[index]
        if not slot then
            slot = PreviewFrame(nil, row)
            slot.icon = slot:CreateTexture(nil, "ARTWORK")
            slot.icon:SetAllPoints()
            slot.fdTrim = Dock.Theme.ButtonTrim(slot)
            slot.fdTrim:SetAlpha(0.82)
            slot.fdMask = Dock.Theme.MaskActionTextures(slot)
            row.slots[index] = slot
        end
        local position = rect.positions and rect.positions[index]
        local x = position and position.x or (index - 1) * (rect.buttonSize + rect.gap)
        local y = position and position.y or 0
        slot:SetSize(rect.buttonSize, rect.buttonSize)
        slot:ClearAllPoints()
        slot:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x, y)
        local icon = Dock.ActionButtons:GetEditModeIcon(number, index)
        Dock.ActionStyles.Icon(slot, style)
        slot.icon:SetTexture(icon)
        slot.icon:SetShown(icon ~= nil)
        slot:SetShown(icon ~= nil or not rect.hideEmpty)
    end
    for index = rect.count + 1, #row.slots do row.slots[index]:Hide() end
    row:Show()
end

-- Edit Mode releases the live secure anchors immediately after drawing the
-- preview. Bake the settled offsets into canvas coordinates before that handoff.
local function FixedRect(rect, state)
    local fixed = {}
    for key, value in pairs(rect) do fixed[key] = value end
    fixed.rowAnchor, fixed.trayTopAnchor = nil, nil
    local shift, growth = rect[state .. "Shift"] or 0, rect[state .. "Growth"] or 0
    if PixelUtil and PixelUtil.GetNearestPixelSize then
        local scale = Dock.Canvas:GetEffectiveScale()
        shift = PixelUtil.GetNearestPixelSize(shift, scale)
        growth = PixelUtil.GetNearestPixelSize(growth, scale)
    end
    fixed.y, fixed.height = rect.y + shift, rect.height + growth
    return fixed
end

function Preview:Show(layout, settings)
    if not root then
        root = PreviewFrame("ForeverDockEditModePreview", Dock.Canvas)
        root:SetAllPoints(Dock.Canvas)
        root:SetFrameStrata("BACKGROUND")
        deck = PreviewFrame(nil, root)
        deck:SetFrameLevel(root:GetFrameLevel())
    end
    local state = SecureCmdOptionParse(layout.battleCondition .. " combat; travel")
    Dock.Place(deck, FixedRect(layout.actions, state))
    Dock.Theme.PaintDeck(deck, layout.upperDeck.height)
    deck:Show()
    local upper = { xp = layout.xp }
    for _, key in ipairs({ "portrait", "health", "mana", "menu", "options", "warhorse", "bags" }) do
        upper[key] = FixedRect(layout[key], state)
    end
    Dock.Player:PaintEditModePreview(root, upper)
    Dock.Controls:PaintEditModePreview(root, upper)
    for _, row in pairs(rows) do row:Hide() end
    for _, position in ipairs(Dock.Layout.DockedBars) do
        local number = Dock.Layout.GetDockedBar(settings, position.key).bar
        local rect = layout.bars[number]
        if rect and not rect[state .. "Hidden"] then PaintRow(number, FixedRect(rect, state), Dock.ActionStyles.Get(settings, "actionStyle")) end
    end

    local floating = settings.floatingDisplay
    for _, role in ipairs({"offense", "healing"}) do
        if (floating == "always" or floating == role) and Dock.Bars:IsCombatVisible(role) then
            local source = Dock.Layout.GetFloatingSource(settings, role)
            local profile = role == "offense" and settings or settings.healingBar
            PaintRow(source, FixedRect(layout.bars[source], state), Dock.ActionStyles.Get(settings, "situationalStyle"), profile.combatBackground)
        end
    end
    root:Show()
end

function Preview:Hide()
    if root then root:Hide() end
end
