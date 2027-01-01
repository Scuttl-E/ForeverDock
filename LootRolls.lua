local _, Dock = ...
local Rolls = {}
Dock.LootRolls = Rolls

local profile, layout, lastRole, preview, sample
local watch = CreateFrame("Frame")
local hooked = {}
local stack, original, moving
local receipts, receiptPosition, receiptFloor = {}, nil, nil
local receiptWidth, receiptHeight = 300, 80
local isSecret = issecretvalue or function() return false end

local function Number(v)
    return not isSecret(v) and type(v) == "number" and v == v and math.abs(v) < math.huge
end

local function Config(role)
    local key = profile.lootSeparate and role == "healing" and "lootSupport" or "lootShared"
    return profile[key]
end

local function Enabled()
    if profile.lootMode == "always" then return true end
    return profile.lootMode ~= "off" and (Dock.Layout.RoleEnabled(profile, "offense")
        or Dock.Layout.RoleEnabled(profile, "healing"))
end

local function CurrentRole()
    if Dock.Bars:IsCombatVisible("offense") then return "offense" end
    if Dock.Bars:IsCombatVisible("healing") then return "healing" end
    if lastRole and Dock.Layout.RoleEnabled(profile, lastRole) then return lastRole end
    return Dock.Layout.RoleEnabled(profile, "healing") and not Dock.Layout.RoleEnabled(profile, "offense")
        and "healing" or "offense"
end

function Rolls:Remember(role)
    if not preview and not Dock.Options.layoutPreview and (role == "offense" or role == "healing") then lastRole = role end
end

local function IncludeRole(bounds, role)
    local rect = layout.bars[Dock.Layout.GetFloatingSource(profile, role)]
    local function include(x, width)
        bounds.left = math.min(bounds.left, x)
        bounds.right = math.max(bounds.right, x + width)
    end
    if rect and Dock.Layout.RoleEnabled(profile, role) then
        include(rect.x, rect.width)
        bounds.y = bounds.y or rect.y + Dock.CombatRows:GetOffsets(rect, Dock.CombatRows:GetState())
    end
    local factor, dx = Dock.Layout.SituationalTransform(profile, role)
    for _, entry in ipairs(Dock.SituationalFrames.Entries) do
        if Dock.SituationalFrames:Follows(profile, entry, role) then
            local scale = factor * Dock.SituationalFrames:Active(profile, entry.key, "Scale") / 100
            local frames = Dock.SituationalFrames
            local x = frames:Read(profile, entry.key, frames:Field(profile, entry.key, "X"))
            local center = Dock.Canvas:GetWidth() / 2 + dx + (entry.offset + x) * scale
            local bounds = frames:VisualBounds(profile, entry)
            include(center + bounds.left * scale, (bounds.right - bounds.left) * scale)
        end
    end
    Dock.TimerVisibility:IncludeRollBounds(role, include)
end

local function Dimensions(config)
    local frame = GroupLootFrame1
    local w, h = 256, 64
    if frame and not (frame.IsForbidden and frame:IsForbidden()) then
        local width, height = frame:GetSize()
        if Number(width) and width > 0 then w = width end
        if Number(height) and height > 0 then h = height end
    end
    local ratio = UIParent:GetEffectiveScale() / Dock.Canvas:GetEffectiveScale()
    local scale = config.scale / 100 * ratio
    return w * scale, (h + 6) * scale
end

local function Clamp(n, maximum)
    return math.max(5, math.min(n, maximum - 5))
end

-- All calculations use canvas units, including the draggable sample.
local function Position(role, config)
    local width, height = Dock.Canvas:GetSize()
    local w, step = Dimensions(config)
    local mode = config.place
    local x, y
    if mode == "custom" then
        x, y = (width - w) / 2, height / 2 - step / 2
    elseif mode == "left" or mode == "right" then
        local bounds = { left = math.huge, right = -math.huge }
        IncludeRole(bounds, role)
        if Dock.Bars:IsCombatVisible("offense") and Dock.Bars:IsCombatVisible("healing") then
            IncludeRole(bounds, role == "healing" and "offense" or "healing")
        end
        if bounds.left == math.huge then bounds.left, bounds.right = width / 2, width / 2 end
        local left, right = bounds.left - w - config.gap, bounds.right + config.gap
        local preferRight = mode == "right"
        if right + w > width - 5 and left >= 5 then preferRight = false
        elseif left < 5 and right + w <= width - 5 then preferRight = true end
        x, y = preferRight and right or left, bounds.y or height / 2
    else
        local area = mode == "chat" and layout.chat or mode == "tracker" and layout.info or layout.tooltip
        x = area.x + (area.width - w) / 2
        y = area.y + (area.maxHeight or area.height) + config.gap
    end
    return Clamp(x + config.x, width - w), Clamp(y + config.y, height - step * 4), w, step
end

local function Writable(frame)
    return not (frame.IsForbidden and frame:IsForbidden())
        and not (InCombatLockdown() and frame.IsProtected and frame:IsProtected())
end

local function Restore()
    if not original then return end
    local frame = original.frame
    if not Writable(frame) then return end
    moving = true
    frame:SetScale(original.scale)
    frame:ClearAllPoints()
    for _, p in ipairs(original.points) do frame:SetPoint(unpack(p, 1, 5)) end
    original, moving = nil, nil
end

local function PlaceStack()
    local frame = original.frame
    if not Writable(frame) then return end
    local scale = original.scale * stack.scale / 100
    local ratio = Dock.Canvas:GetEffectiveScale() / frame:GetEffectiveScale() * frame:GetScale() / scale
    local points = Dock.ReadNativePoints(frame)
    if not points then return end
    local p = points[1]
    if #points == 1 and p[1] == "BOTTOMLEFT" and p[2] == Dock.Canvas and p[3] == "BOTTOMLEFT"
        and math.abs(p[4] - stack.x * ratio) < 0.01 and math.abs(p[5] - stack.y * ratio) < 0.01
        and frame:GetScale() == scale then return end
    moving = true
    if frame:GetScale() ~= scale then frame:SetScale(scale) end
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", Dock.Canvas, "BOTTOMLEFT", stack.x * ratio, stack.y * ratio)
    moving = nil
end

local function RollCount()
    local count = 0
    for index = 1, 4 do
        local frame = _G["GroupLootFrame" .. index]
        if frame and not (frame.IsForbidden and frame:IsForbidden()) then
            local shown = frame:IsShown()
            if not isSecret(shown) and shown then count = count + 1 end
        end
    end
    return count
end

local function SyncRolls(count)
    if not profile or count == 0 then
        stack = nil
        Restore()
        Rolls:RefreshPreview()
        return
    end
    if sample then sample:Hide() end
    -- Decide once, including when this batch belongs to WoW.
    if stack then
        if original and stack.x then PlaceStack() end
        return
    end
    if original then Restore() end
    stack = {}
    if original then return end
    local frame = GroupLootContainer
    local role = CurrentRole()
    local config = Config(role)
    if not Enabled() or config.place == "native" or not frame or not Writable(frame) then return end
    local points, scale = Dock.ReadNativePoints(frame), frame:GetScale()
    if not points or #points == 0 or not Number(scale) or scale <= 0 then return end
    stack.x, stack.y, stack.width, stack.step = Position(role, config)
    stack.scale = config.scale
    original = { frame = frame, points = points, scale = scale }
    PlaceStack()
end

local function ReceiptBase(pos, count, unit, live)
    -- Leave the first roll's click area clear even when the last roll just closed.
    local top = pos.y + math.max(1, count) * pos.step - 6 * unit
    if live and count > 0 then
        local bottom = Dock.Canvas:GetBottom()
        for i = 1, 4 do
            local frame = _G["GroupLootFrame" .. i]
            if frame and Writable(frame) and Number(bottom) then
                local shown = frame:IsShown()
                if not isSecret(shown) and shown then
                    local edge, scale = frame:GetTop(), frame:GetEffectiveScale()
                    if Number(edge) and Number(scale) then
                        top = math.max(top, edge * scale / Dock.Canvas:GetEffectiveScale() - bottom)
                    end
                end
            end
        end
    end
    return top + 24 * unit
end

local function NextReceipt(pos, cursor, w, h, gap)
    local width, height = Dock.Canvas:GetSize()
    cursor.widest = math.max(cursor.widest, w)
    if cursor.y + h > height - 5 then
        local direction = pos.x + pos.width / 2 > width / 2 and -1 or 1
        cursor.column = cursor.column + direction * (cursor.widest + gap)
        cursor.y = math.min(pos.y, height - h - 5)
    end
    local x = Clamp(pos.x + cursor.column + (pos.width - w) / 2, width - w)
    local y = cursor.y
    cursor.y = y + h + gap
    return x, y
end

-- Blizzard reuses these alerts. Replace only their native BOTTOM point and
-- remember the latest native anchor each time the alert queue reflows.
local function SyncReceipts(count)
    local active = {}
    local function Collect(system)
        local pool = system and system.alertFramePool
        if not pool or not pool.EnumerateActive then return end
        for frame in pool:EnumerateActive() do
            if Writable(frame) then
                local shown = frame:IsShown()
                if not isSecret(shown) and shown then active[#active + 1] = frame end
            end
        end
    end
    if profile and Enabled() and (not stack or original) then
        Collect(LootAlertSystem)
        Collect(LootUpgradeAlertSystem)
    end
    if #active == 0 then
        receiptPosition, receiptFloor = nil, nil
    elseif stack then
        if receiptPosition ~= stack then receiptFloor = nil end
        receiptPosition = stack
    elseif not receiptPosition then
        local role = CurrentRole()
        local config = Config(role)
        receiptPosition = { scale = config.scale }
        if config.place ~= "native" then
            receiptPosition.x, receiptPosition.y, receiptPosition.width, receiptPosition.step = Position(role, config)
        end
    end
    local pos = receiptPosition
    local used = {}
    if pos and pos.x then
        local scaleUnit = pos.scale / 100 * UIParent:GetEffectiveScale() / Dock.Canvas:GetEffectiveScale()
        -- Avoid dropping an active toast under the mouse as rolls disappear.
        receiptFloor = math.max(receiptFloor or 0, ReceiptBase(pos, count, scaleUnit, true))
        local cursor = { y = receiptFloor, column = 0, widest = pos.width }
        for _, frame in ipairs(active) do
            local points = Dock.ReadNativePoints(frame)
            local p = points and #points == 1 and points[1]
            local w, h = frame:GetSize()
            local scale, effective = frame:GetScale(), frame:GetEffectiveScale()
            if p and p[1] == "BOTTOM" and Number(w) and Number(h) and w > 0 and h > 0
                and Number(scale) and scale > 0 and Number(effective) and effective > 0 then
                local saved = receipts[frame] or { scale = scale }
                if p[2] ~= Dock.Canvas then saved.point = p end
                if saved.point then
                    receipts[frame], used[frame] = saved, true
                    local target = saved.scale * pos.scale / 100
                    local unit = effective / scale * target / Dock.Canvas:GetEffectiveScale()
                    if frame.queue and frame.queue == LootAlertSystem then
                        receiptWidth, receiptHeight = w * unit / scaleUnit, h * unit / scaleUnit
                    end
                    local x, y = NextReceipt(pos, cursor, w * unit, h * unit, 12 * scaleUnit)
                    if scale ~= target then frame:SetScale(target) end
                    frame:SetPoint("BOTTOM", Dock.Canvas, "BOTTOMLEFT", x / unit + w / 2, y / unit)
                end
            end
        end
    end
    for frame, saved in pairs(receipts) do
        if not used[frame] and Writable(frame) then
            local points = Dock.ReadNativePoints(frame)
            if points and points[1] and points[1][2] == Dock.Canvas then
                frame:SetPoint(unpack(saved.point, 1, 5))
            end
            frame:SetScale(saved.scale)
            receipts[frame] = nil
        end
    end
end

local function Sync()
    local count = RollCount()
    SyncRolls(count)
    SyncReceipts(count)
end

local HookFrames
local function Queue()
    if moving or not (profile or original or next(receipts)) then return end
    watch:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        if profile then HookFrames() end
        Sync()
    end)
end

function HookFrames()
    if AlertFrame and AlertFrame.UpdateAnchors and not hooked[AlertFrame] then
        hooked[AlertFrame] = true
        hooksecurefunc(AlertFrame, "UpdateAnchors", Queue)
    end
    local container = GroupLootContainer
    if container and not hooked[container] and Writable(container) then
        hooked[container] = true
        container:HookScript("OnShow", Queue)
        container:HookScript("OnHide", Queue)
        hooksecurefunc(container, "SetPoint", function(frame)
            -- Yield if OneForAll applies a saved position of its own.
            if frame.ofaPlacing then
                if original and stack and Writable(frame) then
                    local saved = original
                    original = nil
                    frame:SetScale(saved.scale)
                end
                return
            end
            if original then Queue() end
        end)
    end
    for index = 1, 4 do
        local frame = _G["GroupLootFrame" .. index]
        if frame and not hooked[frame] and Writable(frame) then
            hooked[frame] = true
            frame:HookScript("OnShow", Queue)
            frame:HookScript("OnHide", Queue)
        end
    end
end

watch:SetScript("OnEvent", Queue)

local function StopSampleDrag(panel)
    local drag = panel and panel.dragging
    if not drag then return end
    panel.dragging = nil
    panel:StopMovingOrSizing()
    Dock.SituationalFrames:SetDragHighlight(panel, false)
    return drag
end

function Rolls:Apply(settings, geometry)
    if profile ~= settings then StopSampleDrag(sample) end
    profile, layout = settings, geometry
    profile.lootShared = profile.lootShared or { place = "tooltip", scale = 100, gap = 12, x = 0, y = 0 }
    if profile.lootSeparate and not profile.lootSupport then profile.lootSupport = Dock.CopyPreferences(profile.lootShared) end
    watch:RegisterEvent("START_LOOT_ROLL")
    watch:RegisterEvent("CANCEL_LOOT_ROLL")
    watch:RegisterEvent("PLAYER_REGEN_ENABLED")
    HookFrames()
    Queue()
end

function Rolls:Relinquish()
    profile, layout, preview, stack, lastRole = nil, nil, nil, nil, nil
    if sample then sample:Hide() end
    watch:UnregisterAllEvents()
    Restore()
    SyncReceipts(0)
    if original or next(receipts) then watch:RegisterEvent("PLAYER_REGEN_ENABLED") end
end

function Rolls:Config(role)
    return profile and Config(role)
end

function Rolls:CanPreview(role)
    return profile and Enabled() and Config(role).place ~= "native"
end

local function CreateSample()
    local panel = CreateFrame("Frame", nil, Dock.Canvas)
    panel:SetFrameStrata("HIGH") -- Below the movable layout settings and toolbar.
    panel:SetMovable(true)
    local function Start(handle)
        if panel.dragging or not preview or not profile or not Dock:CanEditFloatingOpacity() then return end
        panel.dragging = { handle = handle, role = preview, profile = profile, config = Config(preview) }
        Dock.SituationalFrames:SetDragHighlight(panel, true)
        panel:StartMoving()
    end
    local function Finish(handle)
        if not panel.dragging or panel.dragging.handle ~= handle then return end
        local drag = StopSampleDrag(panel)
        if not preview or preview ~= drag.role or profile ~= drag.profile
            or Config(preview) ~= drag.config or not Dock:CanEditFloatingOpacity() then return end
        local x, y = panel:GetLeft(), panel:GetBottom()
        if not Number(x) or not Number(y) then return end
        local config = drag.config
        local w, step = Dimensions(config)
        local ratio = panel:GetEffectiveScale() / Dock.Canvas:GetEffectiveScale()
        config.place = "custom"
        config.x = math.floor(x * ratio - (Dock.Canvas:GetWidth() - w) / 2 + 0.5)
        config.y = math.floor(y * ratio - (Dock.Canvas:GetHeight() - step) / 2 + 0.5)
        Dock.Options:Refresh(profile)
    end
    local function BindHandle(handle)
        handle:EnableMouse(true)
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart", Start)
        handle:SetScript("OnDragStop", Finish)
        handle:SetScript("OnHide", function() StopSampleDrag(panel) end)
        Dock.Options:BindLayoutClick(handle, "loot")
    end
    BindHandle(panel)
    panel.rows = {}
    for index, icon in ipairs({ 135274, 132775, 133345 }) do
        local row = CreateFrame("Frame", nil, panel)
        Dock.Theme.PaintPanel(row)
        local image = row:CreateTexture(nil, "ARTWORK")
        image:SetPoint("LEFT", 8, 0)
        image:SetSize(36, 36)
        image:SetTexture(icon)
        local title = Dock.Fonts.Text("dock", row, nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("LEFT", 54, 9)
        title:SetText("Sample loot roll " .. index)
        local choices = Dock.Fonts.Text("dock", row, nil, "OVERLAY", "GameFontHighlightSmall")
        choices:SetPoint("LEFT", 54, -9)
        choices:SetText("Need     Greed     Pass       45 s")
        panel.rows[index] = row
    end
    local receipt = CreateFrame("Frame", nil, panel)
    panel.receipt = receipt
    -- The received toast may sit beyond the root's rectangle (or in a new
    -- column). Give just that card its own handle; move the same root and
    -- leave the blank gap, layout geometry, and live loot frames untouched.
    BindHandle(receipt)
    Dock.Theme.PaintPanel(receipt)
    local icon = receipt:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(132775)
    icon:SetSize(36, 36)
    icon:SetPoint("LEFT", 12, 0)
    local title = Dock.Fonts.Text("dock", receipt, nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", 58, 9)
    title:SetText("Loot received")
    local item = Dock.Fonts.Text("dock", receipt, nil, "OVERLAY", "GameFontHighlightSmall")
    item:SetPoint("LEFT", 58, -9)
    item:SetText("Sample item")
    item:SetTextColor(0.4, 0.75, 1)
    return panel
end

function Rolls:SetPreview(role)
    if preview ~= role then StopSampleDrag(sample) end
    preview = role
    self:RefreshPreview()
end

function Rolls:RefreshPreview()
    if not preview or not self:CanPreview(preview) or profile.lootPreview == false or stack
        or not Dock:CanEditFloatingOpacity() then
        if sample then sample:Hide() end
        return
    end
    sample = sample or CreateSample()
    if sample.dragging then return end
    local config = Config(preview)
    local x, y, w, step = Position(preview, config)
    local scale = config.scale / 100 * UIParent:GetEffectiveScale() / Dock.Canvas:GetEffectiveScale()
    sample:SetScale(scale)
    sample:SetSize(w / scale, 3 * step / scale)
    sample:ClearAllPoints()
    sample:SetPoint("BOTTOMLEFT", Dock.Canvas, "BOTTOMLEFT", x / scale, y / scale)
    for index, row in ipairs(sample.rows) do
        row:SetSize(w / scale, step / scale - 6)
        row:SetPoint("BOTTOMLEFT", sample, "BOTTOMLEFT", 0, (index - 1) * step / scale)
    end
    local pos = { x = x, y = y, width = w, step = step }
    local cursor = { y = ReceiptBase(pos, #sample.rows, scale, false), column = 0, widest = w }
    local rx, ry = NextReceipt(pos, cursor, receiptWidth * scale, receiptHeight * scale, 12 * scale)
    sample.receipt:SetSize(receiptWidth, receiptHeight)
    sample.receipt:ClearAllPoints()
    sample.receipt:SetPoint("BOTTOMLEFT", sample, "BOTTOMLEFT", (rx - x) / scale, (ry - y) / scale)
    sample:Show()
end
