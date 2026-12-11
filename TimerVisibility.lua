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
local canAccessTable = canaccesstable or function() return true end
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
    mask.applied = desired
    masks[frame] = mask
    if alpha ~= desired then frame:SetAlpha(desired) end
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
    local scale = frame.SetScaleBase or frame.SetScale
    local clear = frame.ClearAllPointsBase or frame.ClearAllPoints
    local place = frame.SetPointBase or frame.SetPoint
    scale(frame, original.scale)
    clear(frame)
    for _, point in ipairs(original.points) do place(frame, unpack(point, 1, 5)) end
end

local function Capture(frame)
    local points = Dock.ReadNativePoints(frame)
    local scale = frame:GetScale()
    if not points or not Number(scale) or scale <= 0 then return end
    local x, y = frame:GetCenter()
    local ratio = frame:GetEffectiveScale() / Dock.Canvas:GetEffectiveScale()
    local w, h = Dock.Canvas:GetSize()
    return { points = points, scale = scale, ratio = ratio, x = Number(x) and x * ratio or w / 2,
        y = Number(y) and y * ratio or h / 2 }
end

local function Geometry(key, original)
    local saved = profile.timerLayouts[key]
    local role = followers[rules[key]]
    local factor, dx, dy = Dock.Layout.SituationalTransform(profile, role)
    local w, h = Dock.Canvas:GetSize()
    local x = Number(saved.x) and saved.x or original.x
    local y = Number(saved.y) and saved.y or original.y
    local scale = Number(saved.scale) and math.max(50, math.min(200, saved.scale)) or 100
    return w / 2 + (x - w / 2) * factor + dx, h / 2 + (y - h / 2) * factor + dy, scale / 100 * factor
end

local function Previewing(key)
    return not InCombatLockdown() and not (EditModeManagerFrame and EditModeManagerFrame.editModeActive)
        and Timers:HasLayout(key)
        and (selectedPreview == key or (layoutPreview and followers[rules[key]] == layoutPreview))
end

local function ReadableTable(value)
    return not isSecret(value) and type(value) == "table" and canAccessTable(value)
end

local function CooldownItems(frame)
    if not frame or not frame.GetCooldownIDs or not C_CooldownViewer or not C_Spell then return end
    if not C_CooldownViewer.GetCooldownViewerCooldownInfo or not C_Spell.GetSpellTexture then return end
    local ids = frame:GetCooldownIDs()
    if not ReadableTable(ids) then return end
    local items = {}
    for slot, id in ipairs(ids) do
        if Number(id) then
            local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(id)
            if ReadableTable(info) then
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

local function CreateSampleItem(parent)
    local item = CreateFrame("Frame", nil, parent)
    Dock.Theme.Backdrop(item, "meter")
    item.icon = item:CreateTexture(nil, "ARTWORK")
    item.icon:SetPoint("TOPLEFT", 2, -2)
    item.fill = item:CreateTexture(nil, "ARTWORK")
    item.fill:SetColorTexture(0.65, 0.42, 0.18, 0.9)
    item.label = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    item.label:SetJustifyH("LEFT")
    item.label:SetWordWrap(false)
    item.time = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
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
        width, height = 213, 20
        if frame then
            local w, h = frame:GetSize()
            if Number(w) and w > 30 then width = w end
            if Number(h) and h > 0 then height = h end
        end
        totalWidth, totalHeight = width, height
        items = { { name = display.label, x = 0, y = 0 } }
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
        item.icon:SetShown(not swing)
        if not swing then
            item.icon:SetTexture(data.icon)
            item.icon:SetSize(height - 4, height - 4)
        end
        local isBar = swing or bar
        item.fill:SetShown(isBar)
        item.label:SetShown(isBar)
        item.time:SetShown(isBar)
        if isBar then
            local inset = swing and 2 or height
            item.fill:ClearAllPoints()
            item.fill:SetPoint("TOPLEFT", inset, -2)
            item.fill:SetSize(math.max(1, (width - inset - 2) * 0.62), math.max(1, height - 4))
            item.label:ClearAllPoints()
            item.label:SetPoint("LEFT", inset + 5, 0)
            item.label:SetPoint("RIGHT", item.time, "LEFT", -4, 0)
            item.label:SetText(data.name)
            item.time:SetText(swing and "1.2 s" or "8 s")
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
    preview:SetPoint("CENTER", Dock.Canvas, "BOTTOMLEFT",
        x + preview.offsetX * scale, y + preview.offsetY * scale)
end

local function Pointer()
    local x, y = GetCursorPosition()
    local scale = Dock.Canvas:GetEffectiveScale()
    return x / scale, y / scale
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
    local percent = Timers:GetScale(preview.key)
    local drag = { x = cursorX, y = cursorY, resize = resize, percent = percent, dx = 0, dy = 0 }
    preview.drag = drag
    Dock.SituationalFrames:SetDragHighlight(preview, true)
    local x, y, scale = preview.x, preview.y, preview.scale
    local w, h = preview:GetSize()
    preview:SetScript("OnUpdate", function()
        local mouseX, mouseY = Pointer()
        local dx, dy = mouseX - drag.x, mouseY - drag.y
        if resize then
            local ratio = 1 + 2 * (dx * w - dy * h) / (w * w + h * h)
            drag.percent = math.max(50, math.min(200, math.floor(percent * ratio + 0.5)))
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
        preview:SetFrameStrata("DIALOG")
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
        preview.body = CreateFrame("Frame", nil, preview)
        preview.body:SetPoint("CENTER")
        preview.body.items = {}
        preview.body.message = preview.body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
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
    if preview.drag then return end
    if not preview:IsShown() or preview.source ~= frame or preview.dirty then
        PaintSample(preview, display, frame)
        preview.source, preview.dirty = frame, false
    end
    preview.x, preview.y, preview.scale = x, y, scale
    PlacePreview(preview, x, y, scale)
    preview.body:SetAlpha(Timers:GetOpacity(key) / 100)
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

function Timers:GetNativeFrame(key)
    return known[key] and _G[known[key].frame]
end

function Timers:HasLayout(key)
    return profile and type(profile.timerLayouts[key]) == "table"
end

function Timers:GetScale(key)
    local saved = self:HasLayout(key) and profile.timerLayouts[key].scale
    return Number(saved) and math.floor(math.max(50, math.min(200, saved)) + 0.5) or 100
end

function Timers:SetLayout(key, enabled)
    if not Dock:CanEditFloatingOpacity() or not known[key] or not profile then return false end
    if enabled and not self:HasLayout(key) then profile.timerLayouts[key] = {}
    elseif not enabled then profile.timerLayouts[key] = nil end
    if not enabled and selectedPreview == key then selectedPreview = nil end
    self:Apply()
    return true
end

function Timers:SetScale(key, value)
    if not Dock:CanEditFloatingOpacity() or not self:HasLayout(key) then return end
    profile.timerLayouts[key].scale = math.max(50, math.min(200, value))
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
                local x, y, factor = Geometry(key, original)
                local targetScale = original.scale * factor
                local currentScale = frame:GetScale()
                if Number(currentScale) and currentScale ~= targetScale then
                    local scale = frame.SetScaleBase or frame.SetScale
                    scale(frame, targetScale)
                end
                local ratio = Dock.Canvas:GetEffectiveScale() / frame:GetEffectiveScale()
                local current = Dock.ReadNativePoints(frame)
                local point = current and current[1]
                if not point or #current ~= 1 or point[1] ~= "CENTER" or point[2] ~= Dock.Canvas
                    or point[3] ~= "BOTTOMLEFT" or math.abs(point[4] - x * ratio) > 0.01
                    or math.abs(point[5] - y * ratio) > 0.01 then
                    local clear = frame.ClearAllPointsBase or frame.ClearAllPoints
                    local place = frame.SetPointBase or frame.SetPoint
                    clear(frame)
                    place(frame, "CENTER", Dock.Canvas, "BOTTOMLEFT", x * ratio, y * ratio)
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

function Timers:AddLayoutPreviewRegions(role, regions)
    if not rules then return end
    for _, display in ipairs(self.displays) do
        local region = previews[display.key]
        if region and region:IsShown() and followers[rules[display.key]] == role then
            regions[#regions + 1] = { region, display.label }
        end
    end
end

function Timers:GetLayoutPreviewRegion(role)
    local regions = {}
    self:AddLayoutPreviewRegions(role, regions)
    return regions[1] and regions[1][1]
end

function Timers:Init(settings)
    profile = settings
    if type(settings.timerLayouts) ~= "table" then settings.timerLayouts = {} end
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
    if not next(rules) and not next(profile.timerLayouts) then
        self:Relinquish()
        return
    end
    if not loader then
        loader = CreateFrame("Frame")
        loader:SetScript("OnEvent", function(_, event)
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
    if loader then loader:UnregisterAllEvents() end
    selectedPreview, layoutPreview = nil, nil
    for _, preview in pairs(previews) do HidePreview(preview) end
    for frame, original in pairs(owned) do
        RestorePoint(frame, original)
        owned[frame] = nil
    end
    for frame, mask in pairs(masks) do Unmask(frame, mask) end
    return true
end
