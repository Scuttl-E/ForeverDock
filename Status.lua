local _, Dock = ...
local Status = {}
Dock.Status = Status

local hearthstone = 6948
local isSecret = issecretvalue or function() return false end
local goldColor = { 0.99, 0.81, 0.45 }
local bagColor = { 0.94, 0.88, 0.75 }
local readyColor = { 0.74, 0.88, 0.63 }
local damagedColor = { 0.94, 0.43, 0.35 }
local unavailableColor = { 0.65, 0.57, 0.46 }
local grid, moneyCell, bagCell, hearthCell, durabilityCell
local cooldownEnd, shownSeconds

local function ReadableNumber(value)
    return not isSecret(value) and type(value) == "number" and value >= 0 and value < math.huge
end

local function Tooltip()
    local tip = GameTooltip
    return tip and not (tip.IsForbidden and tip:IsForbidden()) and tip or nil
end

local function UpdateTooltip(tip, cell)
    tip:SetText(cell.title .. "\n" .. cell.detail)
    tip:Show()
end

local function SetValue(cell, text, detail, color)
    cell.value:SetText(text)
    cell.value:SetTextColor(unpack(color))
    if cell.detail == detail then return end
    cell.detail = detail
    local tip = Tooltip()
    if tip and tip:IsOwned(cell) and tip:IsShown() then UpdateTooltip(tip, cell) end
end

local function ShortGold(copper, gold)
    if gold >= 1000 then
        local unit, suffix = 1000, "k"
        if gold >= 1000000 then unit, suffix = 1000000, "m" end
        local rounded = math.floor(gold / unit * 10) / 10
        return (string.format("%.1f%s", rounded, suffix):gsub("%.0([km])$", "%1"))
    elseif gold == 0 and copper > 0 then
        return "<1g"
    end
    return gold .. "g"
end

local function RefreshMoney()
    local copper = GetMoney and GetMoney()
    if not ReadableNumber(copper) then
        SetValue(moneyCell, "—", "Unavailable", unavailableColor)
        return
    end
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper / 100) % 100
    local exactGold = BreakUpLargeNumbers and BreakUpLargeNumbers(gold) or tostring(gold)
    SetValue(moneyCell, ShortGold(copper, gold), ("%sg %02ds %02dc"):format(exactGold, silver, copper % 100), goldColor)
end

local function GeneralSlots(getFreeSlots, bags)
    local free = 0
    for index = bags.Backpack or 0, NUM_BAG_SLOTS or 4 do
        if index ~= bags.ReagentBag then
            local slots, family = getFreeSlots(index)
            if not ReadableNumber(slots) or isSecret(family) then return end
            if family == 0 or family == nil then free = free + slots end
        end
    end
    return free
end

local function RefreshBags()
    local bags = Enum and Enum.BagIndex or {}
    local getFree = C_Container and C_Container.GetContainerNumFreeSlots
    local general = getFree and GeneralSlots(getFree, bags)
    local reagents = getFree and bags.ReagentBag and getFree(bags.ReagentBag)
    if not ReadableNumber(reagents) then reagents = nil end
    local detail = ("Left · General items: %s\nRight · Reagent bag: %s"):format(
        general or "Unavailable", reagents or "Unavailable")
    local value = bagCell.value
    local function Display(gap)
        return (general or "—") .. gap .. "|cff988471|||r" .. gap .. "|cff97d8ce" .. (reagents or "—") .. "|r"
    end
    SetValue(bagCell, Display(" "), detail, bagColor)
    local available = bagCell:GetWidth() - bagCell.well:GetWidth() - 3
    if value:GetUnboundedStringWidth() > available then value:SetText(Display("")) end
    -- At minimum width, give a three-digit count the icon's space before shrinking text.
    local width = value:GetUnboundedStringWidth()
    local showIcon = width <= available
    bagCell.well:SetShown(showIcon)
    bagCell.icon:SetShown(showIcon)
    value:ClearAllPoints()
    if showIcon then
        value:SetPoint("LEFT", bagCell.well, "RIGHT", 3, 0)
    else
        value:SetPoint("CENTER", bagCell, "CENTER")
    end
    value:SetScale(math.min(1, bagCell:GetWidth() / math.max(1, width)))
end

local function StopCooldown()
    cooldownEnd, shownSeconds = nil, nil
    grid:SetScript("OnUpdate", nil)
end

local function RefreshCooldownClock()
    local now = GetTime()
    if not ReadableNumber(now) then
        StopCooldown()
        SetValue(hearthCell, "—", "Cooldown unavailable", unavailableColor)
        return
    end
    local remaining = math.ceil(cooldownEnd - now)
    if remaining <= 0 then
        StopCooldown()
        SetValue(hearthCell, "Ready", "Off cooldown", readyColor)
    elseif remaining ~= shownSeconds then
        shownSeconds = remaining
        local timer = ("%d:%02d"):format(math.floor(remaining / 60), remaining % 60)
        SetValue(hearthCell, timer, timer .. " remaining", goldColor)
    end
end

local function RefreshHearthstone()
    StopCooldown()
    local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(hearthstone)
    if not ReadableNumber(count) or not C_Item.GetItemCooldown then
        SetValue(hearthCell, "—", "Unavailable", unavailableColor)
    elseif count == 0 then
        SetValue(hearthCell, "—", "No Hearthstone in your bags", unavailableColor)
    else
        local startTime, duration, enabled = C_Item.GetItemCooldown(hearthstone)
        if not ReadableNumber(startTime) or not ReadableNumber(duration) or isSecret(enabled) or enabled ~= true then
            SetValue(hearthCell, "—", "Cooldown unavailable", unavailableColor)
        elseif duration == 0 then
            SetValue(hearthCell, "Ready", "Off cooldown", readyColor)
        else
            cooldownEnd = startTime + duration
            grid:SetScript("OnUpdate", RefreshCooldownClock)
            RefreshCooldownClock()
        end
    end
end

local function RefreshDurability()
    local lowest
    if GetInventoryItemDurability then
        for slot = INVSLOT_FIRST_EQUIPPED or 1, INVSLOT_LAST_EQUIPPED or 19 do
            local current, maximum = GetInventoryItemDurability(slot)
            if ReadableNumber(current) and ReadableNumber(maximum) and maximum > 0 then
                lowest = math.min(lowest or 1, current / maximum)
            end
        end
    end
    if not lowest then
        SetValue(durabilityCell, "—", "Unavailable", unavailableColor)
        return
    end
    local percent = ("%d%%"):format(math.floor(lowest * 100 + 0.5))
    local color = lowest < 0.20 and damagedColor or (lowest < 0.50 and goldColor or readyColor)
    SetValue(durabilityCell, percent, "Lowest equipped item: " .. percent, color)
end

local function Refresh()
    RefreshMoney()
    RefreshBags()
    RefreshHearthstone()
    RefreshDurability()
end

local function HideTooltip(cell)
    local tip = Tooltip()
    if tip and tip:IsOwned(cell) then tip:Hide() end
end

local function NewCell(title, texture, itemID)
    local cell
    if itemID then
        cell = CreateFrame("Button", nil, grid, "SecureActionButtonTemplate")
        cell:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
        cell:SetAttribute("type1", "item")
        cell:SetAttribute("item1", "item:" .. itemID)
        local highlight = cell:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        Dock.Theme.Color(highlight, "SetColorTexture", "highlight", 0.93, 0.73, 0.38, 0.14)
    else
        cell = CreateFrame("Frame", nil, grid)
    end
    cell.title, cell.detail = title, "Unavailable"
    cell:SetMouseClickEnabled(itemID ~= nil)
    cell:SetMouseMotionEnabled(true)
    cell:SetScript("OnEnter", function(self)
        local tip = Tooltip()
        if tip then
            GameTooltip_SetDefaultAnchor(tip, self)
            UpdateTooltip(tip, self)
        end
    end)
    cell:SetScript("OnLeave", HideTooltip)
    cell:SetScript("OnHide", HideTooltip)

    cell.well = Dock.Theme.StatusIconWell(cell)
    cell.well:SetPoint("LEFT", 0, 0)
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    if texture == Dock.Theme.BagsIcon then
        Dock.Theme.SetTexture(cell.icon, texture)
    elseif texture then
        cell.icon:SetTexture(texture)
    end
    cell.icon:SetPoint("CENTER", cell.well, "CENTER")
    cell.value = Dock.Fonts.Text("dock", cell, nil, "OVERLAY", "GameFontHighlightSmall")
    cell.value:SetJustifyH("LEFT")
    cell.value:SetWordWrap(false)
    cell.value:SetPoint("LEFT", cell.well, "RIGHT", 3, 0)
    cell.value:SetPoint("RIGHT", 0, 0)
    return cell
end

local function Build(parent)
    grid = CreateFrame("Frame", nil, parent)
    grid:Hide()
    Dock.Theme.PaintStatusPlate(grid)
    moneyCell = NewCell("Gold", "Interface\\MoneyFrame\\UI-GoldIcon")
    bagCell = NewCell("Free bag slots", Dock.Theme.BagsIcon)
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(hearthstone)
    if not ReadableNumber(icon) or icon == 0 then icon = "Interface\\Icons\\INV_Misc_Rune_01" end
    hearthCell = NewCell("Hearthstone", icon, hearthstone)
    hearthCell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    durabilityCell = NewCell(DURABILITY or "Durability")
    durabilityCell.icon:SetAtlas("SpellIcon-256x256-Repair", false)
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN",
        "PLAYER_EQUIPMENT_CHANGED", "UPDATE_INVENTORY_DURABILITY" }) do
        grid:RegisterEvent(event)
    end
    grid:SetScript("OnEvent", function(self, event)
        if not self:IsVisible() then return end
        if event == "PLAYER_MONEY" then
            RefreshMoney()
        elseif event == "BAG_UPDATE_DELAYED" then
            RefreshBags()
            RefreshHearthstone()
        elseif event == "BAG_UPDATE_COOLDOWN" then
            RefreshHearthstone()
        elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UPDATE_INVENTORY_DURABILITY" then
            RefreshDurability()
        else
            Refresh()
        end
    end)
end

local function PlaceCell(cell, x, y, width, height, wellSize)
    cell:ClearAllPoints()
    cell:SetPoint("TOPLEFT", grid, "TOPLEFT", x, y)
    cell:SetSize(width, height)
    cell.well:SetSize(wellSize, wellSize)
    cell.icon:SetSize(wellSize - 3, wellSize - 3)
end

function Status:Apply(parent, rect)
    if not rect then
        if grid then
            grid:Hide()
            StopCooldown()
        end
        return
    end
    if not grid then Build(parent) end
    Dock.Place(grid, rect)
    local insetX, columnGap = 4, 4
    local insetY = rect.height >= 40 and 4 or 2
    local rowGap = insetY
    local width = (rect.width - 2 * insetX - columnGap) / 2
    local height = (rect.height - 2 * insetY - rowGap) / 2
    -- Reserve room for short readouts such as "Ready" at the minimum width.
    local wellSize = math.min(17, height, width - 31)
    local right, bottom = insetX + width + columnGap, -insetY - height - rowGap
    PlaceCell(moneyCell, insetX, -insetY, width, height, wellSize)
    PlaceCell(bagCell, right, -insetY, width, height, wellSize)
    PlaceCell(hearthCell, insetX, bottom, width, height, wellSize)
    PlaceCell(durabilityCell, right, bottom, width, height, wellSize)
    grid:Show()
    Refresh()
end
