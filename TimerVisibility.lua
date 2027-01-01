local _, Dock = ...

local Timers = {
    displays = {
        { key = "essential", label = "Essential Cooldowns", group = "cooldowns", frame = "EssentialCooldownViewer" },
        { key = "utility", label = "Utility Cooldowns", group = "cooldowns", frame = "UtilityCooldownViewer" },
        { key = "buffs", label = "Tracked Buffs", group = "cooldowns", frame = "BuffIconCooldownViewer" },
        { key = "bars", label = "Tracked Bars", group = "cooldowns", frame = "BuffBarCooldownViewer" },
        { key = "mainHand", label = "Main Hand", group = "swings", frame = "SwingTimerMainHandFrame" },
        { key = "offHand", label = "Off Hand", group = "swings", frame = "SwingTimerOffHandFrame" },
        { key = "ranged", label = "Ranged", group = "swings", frame = "SwingTimerRangedFrame" },
    },
}
Dock.TimerVisibility = Timers

local followers = { enemy = "offense", friendly = "healing" }
local known, masks = {}, {}
for _, display in ipairs(Timers.displays) do known[display.key] = display end
local rules, loader, previewFrame, profile, layoutPreview, selectedPreview
local owned, previews = {}, {}
local refreshQueued
local running = false
local isSecret = issecretvalue or function() return false end
local iconSizes = { essential = 50, utility = 30, buffs = 40, bars = 30 }

local function Number(value)
    return not isSecret(value) and type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function UpdateAlpha(frame, hidden, opacity)
    if frame.IsForbidden and frame:IsForbidden() then return end
    local alpha = frame:GetAlpha()
    if not Number(alpha) then return end
    local mask = masks[frame] or { native = alpha }
    if alpha ~= mask.applied then mask.native = alpha end
    local desired = hidden and 0 or mask.native * opacity
    -- Compare with WoW's rounded readback so refreshes never compound opacity.
    if alpha == mask.applied and desired == mask.requested then return end
    if alpha ~= desired then frame:SetAlpha(desired) end
    local applied = frame:GetAlpha()
    if not Number(applied) then return end
    mask.applied, mask.requested = applied, desired
    masks[frame] = mask
end

local function Unmask(frame, mask)
    masks[frame] = nil
    if frame.IsForbidden and frame:IsForbidden() then return end
    local alpha = frame:GetAlpha()
    if Number(alpha) and alpha == mask.applied and alpha ~= mask.native then
        frame:SetAlpha(mask.native)
    end
end

local function RestorePoint(frame, original)
    if frame.IsForbidden and frame:IsForbidden() then return end
    local scale = frame.SetScaleBase or frame.SetScale
    local clear = frame.ClearAllPointsBase or frame.ClearAllPoints
    local place = frame.SetPointBase or frame.SetPoint
    if original.width then frame:SetWidth(original.width) end
    if original.height then frame:SetHeight(original.height) end
    scale(frame, original.scale)
    clear(frame)
    for _, point in ipairs(original.points) do place(frame, unpack(point, 1, 5)) end
end

local function CanvasRatio(frame)
    local scale, canvas = frame:GetEffectiveScale(), Dock.Canvas:GetEffectiveScale()
    if Number(scale) and Number(canvas) and scale > 0 and canvas > 0 then return scale / canvas end
end

local function Capture(frame)
    local points = Dock.ReadNativePoints(frame)
    local scale = frame:GetScale()
    if not points or not Number(scale) or scale <= 0 then return end
    local x, y = frame:GetCenter()
    local ratio = CanvasRatio(frame)
    if not ratio then return end
    local w, h = Dock.Canvas:GetSize()
    return { points = points, scale = scale, ratio = ratio, x = Number(x) and x * ratio or w / 2,
        y = Number(y) and y * ratio or h / 2 }
end

-- Stretch the bar independently of the uniform frame and layout scales.
-- Leave untouched axes under WoW control, and remember each baseline once.
-- Absolute percentages of native size, not signed offsets. Keep a positive body
-- and a usable native inset when shrinking swing bars.
local limits = { width = {10, 400}, height = {50, 300} }
Timers.ScaleRange = {10, 300}

local function SizePercent(value, low, high)
    return Number(value) and math.max(low, math.min(high, value)) or 100
end

function Timers:SwingDimension(key, axis)
    local bounds = limits[axis]
    local value = self:HasLayout(key) and profile.timerLayouts[key][axis]
    local native = self:SwingStyle(key) ~= "ForeverDock"
    local low = native and (axis == "height" and 70 or 85) or bounds[1]
    return SizePercent(value, low, bounds[2]), low, bounds[2]
end

function Timers:SetSwingDimension(key, axis, value)
    if not Dock:CanEditFloatingOpacity() or not self:HasLayout(key) or not known[key]
        or known[key].group ~= "swings" or not limits[axis] or not Number(value) then return end
    local _, low, high = self:SwingDimension(key, axis)
    local percent = math.max(low, math.min(high, math.floor(value + 0.5)))
    profile.timerLayouts[key][axis] = percent ~= 100 and percent or nil
    self:RefreshLayout()
end

local function Stretch(frame, original, key, axis, current, set)
    local percent = Timers:SwingDimension(key, axis)
    if percent == 100 and not original[axis] then return end
    if not Number(current) or current <= 0 then return end
    local base = original[axis] or current
    local nativeMinimum = axis == "height" and 9 or 11
    local target = math.max(math.min(base, nativeMinimum), base * percent / 100)
    if math.abs(current - target) > 0.01 then set(frame, target) end
    original[axis] = percent ~= 100 and base or nil
end

local function Attachment(key)
    return Dock.CombatRows:Attachment(profile, followers[rules[key]], profile.timerLayouts[key].anchor)
end

function Timers:GetAnchor(key)
    local mode = self:HasLayout(key) and profile.timerLayouts[key].anchor
    return mode or (followers[rules[key]] and "layout" or "fixed")
end

function Timers:SetAnchor(key, mode)
    if not Dock:CanEditFloatingOpacity() or not self:HasLayout(key) then return end
    if mode ~= "dock" and mode ~= "fixed" and mode ~= "layout" then return end
    profile.timerLayouts[key].anchor = mode
    self:RefreshLayout()
end

local function Geometry(key, original)
    local saved = profile.timerLayouts[key]
    local role = followers[rules[key]]
    local factor, dx, dy = Dock.Layout.SituationalTransform(profile, role)
    local w, h = Dock.Canvas:GetSize()
    local x = Number(saved.x) and saved.x or original.x
    local y = Number(saved.y) and saved.y or original.y
    local scale = Timers:GetScale(key)
    return w / 2 + (x - w / 2) * factor + dx, h / 2 + (y - h / 2) * factor + dy, scale / 100 * factor
end

-- Reserve saved timer positions without querying native children or aura data.
function Timers:IncludeBounds(settings, role, height, include)
    local factor, _, dy = Dock.Layout.SituationalTransform(settings, role)
    for key, saved in pairs(settings.timerLayouts or {}) do
        if known[key] and type(saved) == "table" and Number(saved.y)
            and followers[(settings.timerVisibility or {})[key]] == role
            and (saved.anchor or "layout") == "layout" then
            local heightPercent = known[key].group == "swings" and
                SizePercent(saved.height, (settings.cooldownStyle == "Native" or saved.nativeStyle) and 70 or limits.height[1], limits.height[2]) or 100
            local size = (iconSizes[key] or 20) * heightPercent / 100
                * SizePercent(saved.scale, self.ScaleRange[1], self.ScaleRange[2]) / 100
            include(height / 2 + dy + (saved.y - height / 2) * factor, size * factor)
        end
    end
end

local function Previewing(key)
    return not InCombatLockdown() and not (EditModeManagerFrame and EditModeManagerFrame.editModeActive)
        and Timers:HasLayout(key)
        and (selectedPreview == key or (layoutPreview and followers[rules[key]] == layoutPreview))
end

local function CooldownItems(frame)
    if not frame or not frame.GetCooldownIDs or not C_CooldownViewer or not C_Spell then return end
    if not C_CooldownViewer.GetCooldownViewerCooldownInfo or not C_Spell.GetSpellTexture then return end
    local ids = frame:GetCooldownIDs()
    if not Dock.IsReadableTable(ids) then return end
    local items = {}
    for slot, id in ipairs(ids) do
        if Number(id) then
            local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(id)
            if Dock.IsReadableTable(info) then
                local spell = Number(info.overrideSpellID) and info.overrideSpellID or info.spellID
                local icon, name
                if Number(info.equipSlot) and GetInventoryItemTexture then
                    icon = GetInventoryItemTexture("player", info.equipSlot)
                    local id = GetInventoryItemID and GetInventoryItemID("player", info.equipSlot)
                    if Number(id) and C_Item and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(id) end
                end
                if not isSecret(icon) and not icon and Number(spell) then
                    icon = C_Spell.GetSpellTexture(spell)
                    if C_Spell.GetSpellName then name = C_Spell.GetSpellName(spell) end
                end
                if not isSecret(icon) and (type(icon) == "string" or Number(icon)) then
                    items[#items + 1] = {
                        slot = slot,
                        icon = icon,
                        name = not isSecret(name) and type(name) == "string" and name or "",
                    }
                end
            end
        end
    end
    return items, #ids
end

-- Both editor modes use inert artwork. Only Blizzard runs the swing clock.
local swings, failed = {}, {}

local function SwingView(parent, native, display, style)
    local view = CreateFrame("Frame", nil, parent)
    view:Hide()
    view:SetAllPoints(parent)
    local bar = CreateFrame("StatusBar", nil, view)
    view.bar = bar
    bar:SetMinMaxValues(0, 1)
    local label = Dock.Fonts.Text("actions", bar, nil, "OVERLAY", "GameFontHighlightSmall")
    local time = Dock.Fonts.Text("actions", bar, nil, "OVERLAY", "GameFontHighlightSmall")
    view.label, view.time = label, time
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    if native then
        -- Match SwingTimerFrameTemplate without registering another Edit Mode system.
        for _, atlas in ipairs({"ui-swingtimerbar-background", "ui-swingtimerbar-frame"}) do
            local texture = view:CreateTexture(nil, "BACKGROUND")
            texture:SetAtlas(atlas)
            texture:SetAllPoints(view)
        end
        bar:SetPoint("TOPLEFT", 5, -4)
        bar:SetPoint("BOTTOMRIGHT", -5, 4)
        bar:SetStatusBarTexture("ui-swingtimerbar-filling-" .. display.key:lower())
        local pip = bar:CreateTexture(nil, "OVERLAY")
        pip:SetAtlas("ui-swingtimerbar-pip", true)
        pip:SetPoint("RIGHT", bar:GetStatusBarTexture(), "RIGHT")
        local shadow = bar:CreateTexture(nil, "OVERLAY")
        shadow:SetAtlas("ui-swingtimerbar-textshadow-left")
        shadow:SetWidth(171)
        shadow:SetPoint("TOPLEFT")
        shadow:SetPoint("BOTTOMLEFT")
        label:SetPoint("LEFT", 10, 0)
        time:SetPoint("RIGHT", -10, 0)
    else
        local pip
        if style and style ~= "Native" then
            local well = view:CreateTexture(nil, "BACKGROUND")
            well:SetAllPoints()
            well:SetColorTexture(.035,.03,.025,.95)
            bar:SetStatusBarTexture("ui-swingtimerbar-filling-" .. display.key:lower())
            pip = Dock.ActionStyles.Timer(view, style)
        else
            local mask = Dock.Theme.Backdrop(view, "meter")
            bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            bar:GetStatusBarTexture():AddMaskTexture(mask)
            bar:SetStatusBarColor(0.65, 0.42, 0.18, 0.9)
        end
        local function Fit(_, w, h)
            if not Number(w) or not Number(h) then return end
            bar:ClearAllPoints()
            if pip then
                bar:SetPoint("TOPLEFT", view, 1, -1)
                bar:SetPoint("BOTTOMRIGHT", view, -1, 1)
                local size = math.max(1,h-3)
                pip:SetSize(style == "Classic" and math.min(size*.7,12) or 1.4, size)
                Dock.ActionStyles.Border(bar, bar, style, true)
            else
                bar:SetPoint("TOPLEFT", view, "TOPLEFT", w / 128, -h / 8)
                bar:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -w / 128, h / 8)
            end
            -- Only addon-owned swing artwork is adapted for very small sizes.
            -- Do not inspect protected/dynamic text or resize the native font.
            local narrow = Timers:SwingDimension(display.key, "width") < 85 or Timers:SwingDimension(display.key, "height") < 70
            if Number(w) and Number(h) then
                label:SetShown(not narrow or (w >= 90 and h >= 14))
                time:SetShown(not narrow or (w >= 36 and h >= 14))
            end
        end
        view:SetScript("OnSizeChanged", Fit)
        Fit(view, parent:GetSize())
        label:SetPoint("LEFT", 5, 0)
        label:SetPoint("RIGHT", time, "LEFT", -4, 0)
        time:SetPoint("RIGHT", view, "RIGHT", -6, 0)
    end
    label:SetText(display.label)
    return view
end

function Timers:SwingStyle(key)
    if not profile or profile.cooldownStyle == "Native" then return "WoW" end
    if not profile.cooldownStyle and (not self:HasLayout(key) or profile.timerLayouts[key].nativeStyle) then return "WoW" end
    local frame = _G[known[key].frame]
    if frame and (failed[frame] or not frame.StatusBar or not frame.StatusBar.TimeLabel) then return "fallback" end
    return "ForeverDock"
end

local function CopySwing(view)
    local source = view:GetParent().StatusBar
    -- Pass values straight to display widgets, including restricted combat values.
    view.bar:SetMinMaxValues(source:GetMinMaxValues())
    view.bar:SetValue(source:GetValue())
    view.time:SetText(source.TimeLabel:GetText())
    local r, g, b = source.TimeLabel:GetTextColor()
    view.label:SetTextColor(r, g, b)
    view.time:SetTextColor(r, g, b)
end

local function SyncSwing(view)
    if pcall(CopySwing, view) then return true end
    local frame = view:GetParent()
    failed[frame] = true
    view:Hide()
    if masks[frame] then Unmask(frame, masks[frame]) end
    Timers.QueueRefresh()
end

local function CreateLiveSwing(frame, display)
    local view = SwingView(frame, false, display, profile.cooldownStyle)
    view:SetIgnoreParentAlpha(true)
    view:SetScript("OnUpdate", SyncSwing)
    return view
end

local function ShowSwing(frame, display, enabled, hidden, opacity)
    local style = profile.cooldownStyle or "legacy"
    local cache = swings[frame] or {}
    swings[frame] = cache
    for name, other in pairs(cache) do
        if name ~= style then other:Hide() end
    end
    local view = cache[style]
    if not enabled or Timers:SwingStyle(display.key) ~= "ForeverDock" then
        if view then view:Hide() end
        return false
    end
    if not view then
        if InCombatLockdown() then return false end
        local ok, result = pcall(CreateLiveSwing, frame, display)
        if not ok then failed[frame] = true return false end
        view = result
        cache[style] = view
    end
    if hidden then
        view:Hide()
        return false
    end
    local visible = frame:IsVisible()
    if not isSecret(visible) and visible and not SyncSwing(view) then return false end
    view:SetAlpha(opacity)
    view:Show()
    return true
end

local function PaintSwing(body, display, frame, width, height)
    body:SetSize(width, height)
    local native = Timers:SwingStyle(display.key) ~= "ForeverDock"
    if body.swing then body.swing:Hide() end
    local key = native and "wowSample" or (profile.cooldownStyle or "dock").."Sample"
    local view = body[key] or SwingView(body, native, display, profile.cooldownStyle)
    body[key], body.swing = view, view
    view.bar:SetValue(0.62)
    view.time:SetText("1.2")
    local source = native and frame and frame.StatusBar
    if source and source.TimeLabel then
        view.label:SetText(frame.typeText or display.label)
        local alpha = source:GetAlpha()
        if Number(alpha) then view:SetAlpha(alpha) end
        local r, g, b = source.TimeLabel:GetTextColor()
        view.label:SetTextColor(r, g, b)
        view.time:SetTextColor(r, g, b)
    end
    view:Show()
end

local function CreateSampleItem(parent)
    local item = CreateFrame("Frame", nil, parent)
    local mask = Dock.Theme.Backdrop(item, "meter")
    item.icon = item:CreateTexture(nil, "ARTWORK")
    item.icon:SetPoint("TOPLEFT", 2, -2)
    item.fill = item:CreateTexture(nil, "ARTWORK")
    item.fill:AddMaskTexture(mask)
    item.fill:SetColorTexture(0.65, 0.42, 0.18, 0.9)
    item.label = Dock.Fonts.Text("actions", item, nil, "OVERLAY", "GameFontHighlightSmall")
    item.label:SetJustifyH("LEFT")
    item.label:SetWordWrap(false)
    item.time = Dock.Fonts.Text("actions", item, nil, "OVERLAY", "GameFontHighlightSmall")
    item.time:SetPoint("RIGHT", -6, 0)
    return item
end

local function CooldownSampleGrid(key, frame, count)
    local height = iconSizes[key]
    local iconScale = frame and frame.iconScale
    iconScale = Number(iconScale) and iconScale > 0 and iconScale or 1
    height = height * iconScale
    local width = height
    local tracksBars = key == "bars"
    if tracksBars then
        local base, ratio
        if frame then base, ratio = frame.baseBarWidth, frame.barWidthScale end
        width = (Number(base) and base > 0 and base or 220)
            * (Number(ratio) and ratio > 0 and ratio or 1) * iconScale
    end

    -- WoW lays out at least two slots, even when only one has a real icon.
    local slotCount = math.max(count or 0, 2)
    local orientation, direction, limit, padding
    if frame then
        orientation, direction = frame.orientationSetting, frame.iconDirection
        limit, padding = frame.iconLimit, frame.iconPadding
    end
    local orientations = Enum and Enum.CooldownViewerOrientation
    local directions = Enum and Enum.CooldownViewerIconDirection
    local horizontal = not Number(orientation) or not orientations or orientation == orientations.Horizontal
    local forward = not Number(direction) or not directions or direction == directions.Right
    local stride = slotCount
    if key ~= "buffs" and not tracksBars and Number(limit) and limit >= 1 then
        stride = math.min(slotCount, math.floor(limit))
    end
    local lanes = math.ceil(slotCount / stride)
    local columns, rows = stride, lanes
    if not horizontal then columns, rows = lanes, stride end
    local gap = Number(padding) and padding - (tracksBars and 2 or 4) or 3
    local stepX, stepY = math.max(1, width + gap), math.max(1, height + gap)
    return {
        width = width, height = height, stepX = stepX, stepY = stepY,
        totalWidth = width + (columns - 1) * stepX, totalHeight = height + (rows - 1) * stepY,
        horizontal = horizontal, forward = forward, stride = stride,
    }
end

local function PlaceCooldownSamples(items, grid)
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    for _, data in ipairs(items) do
        local primary = (data.slot - 1) % grid.stride
        local secondary = math.floor((data.slot - 1) / grid.stride)
        local x, y = primary * grid.stepX, secondary * grid.stepY
        if not grid.horizontal then x, y = secondary * grid.stepX, primary * grid.stepY end
        if not grid.forward and grid.horizontal then x = grid.totalWidth - grid.width - x end
        if grid.forward and not grid.horizontal then y = grid.totalHeight - grid.height - y end
        data.x, data.y = x, y
        minX, minY = math.min(minX, x), math.min(minY, y)
        maxX, maxY = math.max(maxX, x + grid.width), math.max(maxY, y + grid.height)
    end
    for _, data in ipairs(items) do
        data.x, data.y = data.x - minX, data.y - minY
    end
    return maxX - minX, maxY - minY,
        (minX + maxX - grid.totalWidth) / 2, (grid.totalHeight - minY - maxY) / 2
end

local function PaintSample(preview, display, frame)
    local body = preview.body
    local key = display.key
    local swing, bar = display.group == "swings", key == "bars"
    local width, height, items, message, totalWidth, totalHeight
    preview.offsetX, preview.offsetY = 0, 0
    if swing then
        width = 213 * Timers:SwingDimension(key, "width") / 100
        height = 20 * Timers:SwingDimension(key, "height") / 100
        if frame then
            local w, h = frame:GetSize()
            if Number(w) and w > 0 then width = w end
            if Number(h) and h > 0 then height = h end
        end
        return PaintSwing(body, display, frame, width, height)
    else
        local ok, configured, count = pcall(CooldownItems, frame)
        items = ok and configured or {}
        if #items == 0 then
            message = ok and count == 0 and "No spells assigned" or "Cooldown list unavailable"
            totalWidth, totalHeight = 200, 28
        else
            local grid = CooldownSampleGrid(key, frame, count)
            width, height = grid.width, grid.height
            totalWidth, totalHeight, preview.offsetX, preview.offsetY = PlaceCooldownSamples(items, grid)
        end
    end

    for index, data in ipairs(items) do
        local item = body.items[index] or CreateSampleItem(body)
        body.items[index] = item
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", body, "TOPLEFT", data.x, -data.y)
        item:SetSize(width, height)
        Dock.ActionStyles.Border(item, item, Dock.ActionStyles.Get(profile, "cooldownStyle"), bar)
        item.icon:SetTexture(data.icon)
        Dock.ActionStyles.Crop(item.icon, bar and "Native" or Dock.ActionStyles.Get(profile, "cooldownStyle"))
        item.icon:SetSize(height - 4, height - 4)
        local isBar = bar
        item.fill:SetShown(isBar)
        item.label:SetShown(isBar)
        item.time:SetShown(isBar)
        if isBar then
            local inset = height
            item.fill:ClearAllPoints()
            item.fill:SetPoint("TOPLEFT", inset, -height / 8)
            item.fill:SetSize(math.max(1, (width - inset - width / 128) * 0.62), math.max(1, height * 0.75))
            item.label:ClearAllPoints()
            item.label:SetPoint("LEFT", inset + 5, 0)
            item.label:SetPoint("RIGHT", item.time, "LEFT", -4, 0)
            item.label:SetText(data.name)
            item.time:SetText("8 s")
        end
        item:Show()
    end
    for index = #items + 1, #body.items do body.items[index]:Hide() end
    body.message:SetText(message or "")
    body:SetSize(totalWidth, totalHeight)
end

local function PlacePreview(preview, x, y, scale)
    preview.body:SetScale(scale)
    preview:SetSize(preview.body:GetWidth() * scale, preview.body:GetHeight() * scale)
    preview:ClearAllPoints()
    local anchor, dy = Attachment(preview.key)
    preview:SetPoint("CENTER", anchor, "BOTTOMLEFT",
        x + preview.offsetX * scale, y + dy + preview.offsetY * scale)
end

local function Pointer()
    local x, y = GetCursorPosition()
    local scale = Dock.Canvas:GetEffectiveScale()
    if Number(x) and Number(y) and Number(scale) and scale > 0 then return x / scale, y / scale end
end

local function StopPreviewDrag(preview, save)
    local drag = preview.drag
    if not drag then return end
    preview.drag = nil
    preview:SetScript("OnUpdate", nil)
    Dock.SituationalFrames:SetDragHighlight(preview, false)
    if not save or not Dock:CanEditFloatingOpacity() then return end
    if drag.resize then
        Timers:SetScale(preview.key, drag.percent)
    else
        Timers:Move(preview.key, drag.dx, drag.dy)
    end
    Dock.Options:Refresh(profile)
end

local function StartPreviewDrag(preview, resize)
    if not Dock:CanEditFloatingOpacity() then return end
    local cursorX, cursorY = Pointer()
    if not cursorX then return end
    local percent = Timers:GetScale(preview.key)
    local drag = { x = cursorX, y = cursorY, resize = resize, percent = percent, dx = 0, dy = 0 }
    preview.drag = drag
    Dock.SituationalFrames:SetDragHighlight(preview, true)
    local x, y, scale = preview.x, preview.y, preview.scale
    local w, h = preview:GetSize()
    preview:SetScript("OnUpdate", function()
        local mouseX, mouseY = Pointer()
        if not mouseX then return end
        local dx, dy = mouseX - drag.x, mouseY - drag.y
        if resize then
            local ratio = 1 + 2 * (dx * w - dy * h) / (w * w + h * h)
            drag.percent = math.max(Timers.ScaleRange[1], math.min(Timers.ScaleRange[2], math.floor(percent * ratio + 0.5)))
            PlacePreview(preview, x, y, scale * drag.percent / percent)
        else
            drag.dx, drag.dy = dx, dy
            PlacePreview(preview, x + dx, y + dy, scale)
        end
    end)
end

local function HidePreview(preview)
    if not preview then return end
    StopPreviewDrag(preview, false)
    Dock.SituationalFrames:SetDragHighlight(preview, false)
    preview:Hide()
end

local function ShowPreview(display, frame, x, y, scale)
    local key = display.key
    local preview = previews[key]
    if not preview then
        preview = CreateFrame("Frame", nil, Dock.Canvas)
        previews[key] = preview
        preview.key = key
        preview:SetClampedToScreen(true)
        preview:EnableMouse(true)
        preview:RegisterForDrag("LeftButton")
        preview:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" then Dock.SituationalFrames:SetDragHighlight(self, true) end
        end)
        preview:SetScript("OnMouseUp", function(self)
            if not self.drag then Dock.SituationalFrames:SetDragHighlight(self, false) end
        end)
        preview:SetScript("OnDragStart", function(self) StartPreviewDrag(self, false) end)
        preview:SetScript("OnDragStop", function(self) StopPreviewDrag(self, true) end)
        Dock.Options:BindLayoutClick(preview, "timer", key)
        preview.body = CreateFrame("Frame", nil, preview)
        preview.body:SetPoint("CENTER")
        preview.body.items = {}
        preview.body.message = Dock.Fonts.Text("actions", preview.body, nil, "OVERLAY", "GameFontHighlightSmall")
        preview.body.message:SetPoint("CENTER")
        local resize = Dock.Theme.Button(preview)
        resize:SetPoint("TOPLEFT", preview, "BOTTOMRIGHT")
        resize:SetSize(23, 21)
        resize:SetText("+")
        resize:RegisterForDrag("LeftButton")
        resize:SetScript("OnDragStart", function() StartPreviewDrag(preview, true) end)
        resize:SetScript("OnDragStop", function() StopPreviewDrag(preview, true) end)
        preview:Hide()
    end
    -- Lower only the layout-editor sample; the standalone timer preview
    -- keeps its existing DIALOG priority over the main options window.
    local strata=layoutPreview and "HIGH" or "DIALOG"
    if preview:GetFrameStrata()~=strata then preview:SetFrameStrata(strata) end
    if preview.drag then return end
    if display.group == "swings" or not preview:IsShown() or preview.source ~= frame or preview.dirty then
        PaintSample(preview, display, frame)
        preview.source, preview.dirty = frame, false
    end
    preview.x, preview.y, preview.scale = x, y, scale
    PlacePreview(preview, x, y, scale)
    local alpha = Timers:GetOpacity(key) / 100
    if display.group == "swings" and frame and masks[frame] and Timers:SwingStyle(key) ~= "ForeverDock" then
        alpha = alpha * masks[frame].native
    end
    preview.body:SetAlpha(alpha)
    preview:Show()
end

local function FallbackPosition(key)
    local w, h = Dock.Canvas:GetSize()
    for index, display in ipairs(Timers.displays) do
        if display.key == key then
            return { x = w / 2, y = h * 0.55 + (4 - index) * 40, ratio = 1 }
        end
    end
end

function Timers:HasLayout(key)
    return profile and type(profile.timerLayouts[key]) == "table"
end

function Timers:GetScale(key)
    local saved = self:HasLayout(key) and profile.timerLayouts[key].scale
    return Number(saved) and math.floor(math.max(self.ScaleRange[1], math.min(self.ScaleRange[2], saved)) + 0.5) or 100
end

function Timers:SetLayout(key, enabled)
    if not Dock:CanEditFloatingOpacity() or not known[key] or not profile then return false end
    if enabled and not self:HasLayout(key) then profile.timerLayouts[key] = { nativeStyle = not profile.cooldownStyle or nil }
    elseif not enabled then profile.timerLayouts[key] = nil end
    if not enabled and selectedPreview == key then selectedPreview = nil end
    self:Apply()
    return true
end

function Timers:SetScale(key, value)
    if not Dock:CanEditFloatingOpacity() or not self:HasLayout(key) or not Number(value) then return end
    profile.timerLayouts[key].scale = math.max(self.ScaleRange[1], math.min(self.ScaleRange[2], math.floor(value + 0.5)))
    self:RefreshLayout()
end

function Timers:GetOpacity(key)
    local saved = self:HasLayout(key) and profile.timerLayouts[key].opacity
    return Number(saved) and math.floor(math.max(5, math.min(100, saved)) + 0.5) or 100
end

function Timers:SetOpacity(key, value)
    if not Dock:CanEditFloatingOpacity() or not self:HasLayout(key) then return end
    profile.timerLayouts[key].opacity = math.max(5, math.min(100, value))
    self:Refresh()
end

function Timers:ResetPosition(key)
    if not Dock:CanEditFloatingOpacity() or not self:HasLayout(key) then return end
    local saved = profile.timerLayouts[key]
    saved.x, saved.y = nil, nil
    self:RefreshLayout()
end

function Timers:Move(key, dx, dy)
    if not Dock:CanEditFloatingOpacity() or not self:HasLayout(key) then return end
    local frame = _G[known[key].frame]
    local original = (frame and owned[frame]) or FallbackPosition(key)
    if not original then return end
    local saved = profile.timerLayouts[key]
    local factor = Dock.Layout.SituationalTransform(profile, followers[rules[key]])
    saved.x = (Number(saved.x) and saved.x or original.x) + dx / factor
    saved.y = (Number(saved.y) and saved.y or original.y) + dy / factor
    self:RefreshLayout()
end

function Timers:SetLayoutPreview(role)
    layoutPreview = role
    self:Refresh()
end

function Timers:SetSelectedPreview(key)
    selectedPreview = key and self:HasLayout(key) and Dock:CanEditFloatingOpacity() and key or nil
    self:Refresh()
end

function Timers:GetSelectedPreview()
    return selectedPreview
end

function Timers:RefreshLayout()
    if not profile then return end
    local editable = not InCombatLockdown() and not (EditModeManagerFrame and EditModeManagerFrame.editModeActive)
    for _, display in ipairs(self.displays) do
        local key, frame = display.key, _G[display.frame]
        local original, previewSource
        local previewed = Previewing(key)
        if frame and self:HasLayout(key) and editable and not (frame.IsForbidden and frame:IsForbidden()) then
            original = owned[frame] or Capture(frame)
            if original then
                owned[frame] = original
                previewSource = frame
                if display.group == "swings" then
                    local width, height = frame:GetSize()
                    Stretch(frame, original, key, "width", width, frame.SetWidth)
                    Stretch(frame, original, key, "height", height, frame.SetHeight)
                end
                local x, y, factor = Geometry(key, original)
                local anchor, dy = Attachment(key)
                y = y + dy
                local targetScale = original.scale * factor
                local currentScale = frame:GetScale()
                if Number(currentScale) and currentScale ~= targetScale then
                    local scale = frame.SetScaleBase or frame.SetScale
                    scale(frame, targetScale)
                end
                local ratio = CanvasRatio(frame)
                local current = Dock.ReadNativePoints(frame)
                local point = current and current[1]
                if ratio and current and (not point or #current ~= 1 or point[1] ~= "CENTER" or point[2] ~= anchor
                    or point[3] ~= "BOTTOMLEFT" or math.abs(point[4] - x / ratio) > 0.01
                    or math.abs(point[5] - y / ratio) > 0.01) then
                    local clear = frame.ClearAllPointsBase or frame.ClearAllPoints
                    local place = frame.SetPointBase or frame.SetPoint
                    clear(frame)
                    place(frame, "CENTER", anchor, "BOTTOMLEFT", x / ratio, y / ratio)
                end
            end
        else
            if editable and frame and owned[frame] then
                RestorePoint(frame, owned[frame])
                owned[frame] = nil
            end
        end
        if previewed then
            local baseline = original or FallbackPosition(key)
            local x, y, factor = Geometry(key, baseline)
            ShowPreview(display, previewSource, x, y, baseline.ratio * factor)
        else
            HidePreview(previews[key])
        end
    end
end

-- Include empty followers too. Their reserved dimensions outlive the active spells.
function Timers:IncludeRollBounds(role, include)
    if not rules then return end
    for _, display in ipairs(self.displays) do
        local key = display.key
        if followers[rules[key]] == role then
            local frame, sample = _G[display.frame], previews[key]
            local region = sample and sample:IsShown() and sample or frame
            if region and not (region.IsForbidden and region:IsForbidden()) then
                local x = region:GetCenter()
                local width = region:GetWidth()
                local ratio = CanvasRatio(region)
                if Number(x) and Number(width) and Number(ratio) then
                    local reserve = display.group == "swings" and 220 * math.min(1, self:SwingDimension(key, "width") / 100) or iconSizes[key] or 40
                    width = math.max(width, reserve)
                    include((x - width / 2) * ratio, width * ratio)
                end
            end
        end
    end
end

function Timers:AddLayoutPreviewRegions(role, regions)
    if not rules then return end
    for _, display in ipairs(self.displays) do
        local region = previews[display.key]
        if region and region:IsShown() and followers[rules[display.key]] == role then
            regions[#regions + 1] = { region, display.label }
        end
    end
end

function Timers:Init(settings)
    profile = settings
    if type(settings.timerLayouts) ~= "table" then settings.timerLayouts = {} end
    if settings.cooldownStyle ~= "Native" and settings.cooldownStyle ~= "Classic" and settings.cooldownStyle ~= "Modern" then
        settings.cooldownStyle = nil
        if not self:HasLegacyStyle() then settings.cooldownStyle = "Native" end
    end
    local saved = type(settings.timerVisibility) == "table" and settings.timerVisibility or {}
    rules = {}
    for key in pairs(known) do
        if followers[saved[key]] then rules[key] = saved[key] end
    end
    settings.timerVisibility = rules
end

function Timers:Get(key)
    return rules and rules[key] or "default"
end

function Timers:Set(key, mode)
    if not rules or not known[key] or (mode ~= "default" and not followers[mode]) then return false end
    rules[key] = followers[mode] and mode or nil
    self:Apply()
    return true
end

local function MarkSamplesDirty()
    for _, sample in pairs(previews) do sample.dirty = true end
end

-- Old profiles could mix native and custom swings. Respect those choices
-- until either shared selector is used, including a deliberate Native choice.
function Timers:HasLegacyStyle()
    if not profile or profile.cooldownStyle then return false end
    for _, display in ipairs(self.displays) do
        if display.group == "swings" and self:HasLayout(display.key)
            and not profile.timerLayouts[display.key].nativeStyle then return true end
    end
    return false
end

function Timers:SetStyle(value)
    if value ~= "Native" and value ~= "Classic" and value ~= "Modern" then return end
    if not Dock:CanEditFloatingOpacity() or not profile then return end
    profile.cooldownStyle = value
    for _, display in ipairs(self.displays) do
        local saved = profile.timerLayouts[display.key]
        if display.group == "swings" and type(saved) == "table" then saved.nativeStyle = nil end
    end
    failed = {}
    MarkSamplesDirty()
    if value == "Native" then Dock.ActionStyles.ClearViewers() end
    self:Apply()
end

function Timers.QueueRefresh()
    if not running or refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = nil
        Timers:Refresh()
    end)
end

function Timers:Refresh()
    if not running then return end
    local settings = CooldownViewerSettings
    if settings and settings ~= previewFrame then
        previewFrame = settings
        settings:HookScript("OnShow", Timers.QueueRefresh)
        settings:HookScript("OnHide", function()
            MarkSamplesDirty()
            Timers.QueueRefresh()
        end)
    end
    local preview = settings and settings:IsVisible()
    if isSecret(preview) then preview = false end
    local offenseVisible = Dock.Bars:IsCombatVisible("offense")
    local healingVisible = Dock.Bars:IsCombatVisible("healing")
    for _, display in ipairs(self.displays) do
        local frame = _G[display.frame]
        if frame then
            local mode = rules[display.key]
            local cooldown = display.group == "cooldowns"
            local hide = Previewing(display.key) or (mode and (not cooldown or not preview)
                and not ((mode == "enemy" and offenseVisible) or (mode == "friendly" and healingVisible)))
            local opacity = self:GetOpacity(display.key) / 100
            if cooldown then
                -- A restricted or changed Blizzard viewer must never interrupt the
                -- visibility pass for another display or prevent native fallback.
                pcall(Dock.ActionStyles.Viewer, frame, Dock.ActionStyles.Get(profile, "cooldownStyle"),
                    display.key=="bars", Timers.QueueRefresh)
            else
                local enabled = (self:HasLayout(display.key) or Dock.ActionStyles.Get(profile, "cooldownStyle") ~= "Native")
                    and not (EditModeManagerFrame and EditModeManagerFrame.editModeActive)
                    and not (frame.IsForbidden and frame:IsForbidden())
                if ShowSwing(frame, display, enabled, hide, opacity) then hide = true end
            end
            if hide or opacity < 1 then
                -- Touch only the frame's presentation. Blizzard owns its
                -- item pool, tooltip widgets and combat aura updates.
                UpdateAlpha(frame, not not hide, opacity)
            elseif masks[frame] then
                Unmask(frame, masks[frame])
            end
        end
    end
    self:RefreshLayout()
end

function Timers:Apply()
    if not next(rules) and not next(profile.timerLayouts) and Dock.ActionStyles.Get(profile, "cooldownStyle") == "Native" then
        self:Relinquish()
        return
    end
    if not loader then
        loader = CreateFrame("Frame")
        loader:SetScript("OnEvent", function(_, event)
            -- Retry only on a meaningful transition, never on the refresh
            -- queued by SyncSwing itself.
            if next(failed) and (event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_TARGET_CHANGED"
                or event == "PLAYER_EQUIPMENT_CHANGED") then
                failed = {}
            end
            if event == "COOLDOWN_VIEWER_DATA_LOADED" or event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED"
                or event == "SPELLS_CHANGED" or event == "PLAYER_EQUIPMENT_CHANGED"
                or event == "EDIT_MODE_LAYOUTS_UPDATED" then
                MarkSamplesDirty()
            end
            Timers.QueueRefresh()
        end)
    end
    loader:RegisterEvent("ADDON_LOADED")
    loader:RegisterEvent("PLAYER_REGEN_ENABLED")
    loader:RegisterEvent("PLAYER_REGEN_DISABLED")
    loader:RegisterEvent("PLAYER_TARGET_CHANGED")
    loader:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
    loader:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    loader:RegisterEvent("SPELLS_CHANGED")
    if C_CooldownViewer then
        loader:RegisterEvent("COOLDOWN_VIEWER_DATA_LOADED")
        loader:RegisterEvent("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED")
    end
    running = true
    self:Refresh()
end

function Timers:Relinquish()
    running = false
    failed = {}
    if loader then loader:UnregisterAllEvents() end
    selectedPreview, layoutPreview = nil, nil
    for _, preview in pairs(previews) do HidePreview(preview) end
    for frame, original in pairs(owned) do
        RestorePoint(frame, original)
        owned[frame] = nil
    end
    Dock.ActionStyles.ClearViewers()
    for _, cache in pairs(swings) do
        for _, view in pairs(cache) do view:Hide() end
    end
    for frame, mask in pairs(masks) do Unmask(frame, mask) end
    return true
end
