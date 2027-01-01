local _, Dock = ...

local View = {}
Dock.CompactChatView = View

local root, status, opacity, defaultFeedFont
local feedOpacity = 1
local tabFrames, feedLines = {}, {}
local inset, tabGap, tabHeight, minTabWidth = 7, 4, 25, 52
local labelInset, countInset = 5, 8
local statusHeight, statusInset = 44, 8
local isSecret = issecretvalue or function() return false end

local function ReadableNumber(value)
    return not isSecret(value) and type(value) == "number" and value == value
end

local function ReadFont(source, frame)
    if not source or not source.GetFont then return end
    local file, height, flags = source:GetFont()
    local scale, targetScale = frame:GetEffectiveScale(), root:GetEffectiveScale()
    if not isSecret(file) and file and ReadableNumber(height) and height > 0 and not isSecret(flags)
        and ReadableNumber(scale) and scale > 0 and ReadableNumber(targetScale) and targetScale > 0 then
        return file, height, flags, scale / targetScale
    end
end

local function FontString(parent, wrap)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetJustifyH("LEFT")
    text:SetWordWrap(wrap)
    return text
end

local function GetFeedLine(index)
    local text = feedLines[index]
    if not text then
        text = FontString(root, true)
        text:SetJustifyV("TOP")
        text:SetNonSpaceWrap(true)
        text:SetAlpha(feedOpacity)
        text:Hide()
        feedLines[index] = text
    end
    return text
end

local function UpdateStatus(panel)
    local rested = GetXPExhaustion()
    local formatXP = BreakUpLargeNumbers or tostring
    panel.rested:SetText(isSecret(rested) and "—" or formatXP(ReadableNumber(rested) and math.max(0, rested) or 0))

    local flagged, freeForAll = UnitIsPVP("player"), UnitIsPVPFreeForAll("player")
    if isSecret(flagged) or isSecret(freeForAll) then
        panel.pvp:SetText("—")
        panel.pvp:SetTextColor(0.82, 0.82, 0.82)
    elseif freeForAll or flagged then
        panel.pvp:SetText(freeForAll and "Free-for-all" or "Flagged")
        panel.pvp:SetTextColor(1, 0.65, 0.55)
    else
        panel.pvp:SetText("Unflagged")
        panel.pvp:SetTextColor(0.76, 0.84, 0.83)
    end
end

local function StatusRow(panel, label, offset)
    local name = FontString(panel, false)
    Dock.Fonts.Style(name, "dock")
    name:SetPoint("LEFT", panel, "LEFT", statusInset, offset)
    name:SetText(label)
    Dock.Theme.Color(name, "SetTextColor", "text", 1, 0.94, 0.84)
    local value = FontString(panel, false)
    Dock.Fonts.Style(value, "dock")
    value:SetPoint("LEFT", name, "RIGHT", 5, 0)
    value:SetPoint("RIGHT", panel, "RIGHT", -statusInset, offset)
    value:SetJustifyH("RIGHT")
    value:SetMaxLines(1)
    return value
end

local function BuildStatus()
    local panel = CreateFrame("Frame", "ForeverDockCompactChatStatus", root)
    panel:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", inset, inset)
    panel:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -inset, inset)
    panel:SetHeight(statusHeight)
    panel:EnableMouse(false)
    Dock.Theme.SetWindowSurface(panel, "tab", true)
    local divider = panel:CreateTexture(nil, "BORDER")
    divider:SetPoint("LEFT", panel, "LEFT", statusInset, 0)
    divider:SetPoint("RIGHT", panel, "RIGHT", -statusInset, 0)
    divider:SetHeight(1)
    Dock.Theme.Color(divider, "SetColorTexture", "accent", 0.68, 0.46, 0.26, 0.38)
    panel.rested = StatusRow(panel, "Rested XP", 10)
    Dock.Theme.Color(panel.rested, "SetTextColor", "highlight", 1, 0.86, 0.63)
    panel.pvp = StatusRow(panel, "PvP", -10)
    panel:RegisterEvent("PLAYER_ENTERING_WORLD")
    panel:RegisterEvent("UPDATE_EXHAUSTION")
    panel:RegisterEvent("PLAYER_XP_UPDATE")
    panel:RegisterEvent("PLAYER_FLAGS_CHANGED")
    panel:RegisterUnitEvent("UNIT_FACTION", "player")
    panel:SetScript("OnEvent", function(self, event, unit)
        if event == "PLAYER_FLAGS_CHANGED" and (isSecret(unit) or unit ~= "player") then return end
        if self:IsVisible() then UpdateStatus(self) end
    end)
    panel:Hide()
    return panel
end

local function Build()
    root = CreateFrame("Frame", "ForeverDockCompactChat", Dock.Canvas)
    root:SetFrameStrata("LOW")
    root:EnableMouse(false)
    Dock.Theme.SetWindowSurface(root, "chat", true)
    root.copy = Dock.Theme.Button(root, "chat")
    root.copy:SetSize(52, tabHeight)
    root.copy:SetPoint("TOPRIGHT", root, "TOPRIGHT", -inset, -inset)
    root.copy:SetText("Copy")
    root.copy:SetScript("OnClick", function()
        local lines = {}
        for _, text in ipairs(feedLines) do
            if text:IsShown() and text.feedEntry then lines[#lines + 1] = text.feedEntry.text end
        end
        Dock.ChatControls:OpenCopy(lines)
    end)
    local sample = GetFeedLine(1)
    defaultFeedFont = {sample:GetFont()}
end

local function GetTab(index)
    local frame = tabFrames[index]
    if not frame then
        frame = CreateFrame("Frame", nil, root)
        frame:EnableMouse(false)
        local backing = CreateFrame("Frame", nil, frame)
        backing:EnableMouse(false)
        backing:SetAllPoints(frame)
        backing:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
        Dock.Theme.SetWindowSurface(backing, "chatTab", true)
        frame.backing = backing
        frame.label = FontString(frame, false)
        frame.label:SetPoint("LEFT", frame, "LEFT", labelInset, 0)
        frame.label:SetJustifyH("CENTER")
        frame.label:SetMaxLines(1)
        frame.defaultFont = {frame.label:GetFont()}
        Dock.Theme.Color(frame.label, "SetTextColor", "text", 1, 0.94, 0.84)
        frame.count = FontString(frame, false)
        Dock.Fonts.Style(frame.count, "chat")
        frame.count:SetPoint("RIGHT", frame, "RIGHT", -countInset, 0)
        frame.count:SetJustifyH("RIGHT")
        Dock.Theme.Color(frame.count, "SetTextColor", "highlight", 1, 0.76, 0.46)
        tabFrames[index] = frame
    end
    return frame
end

local function ApplyTypography(frame, stockLabel, stockButton)
    local font, size, flags = unpack(frame.defaultFont)
    local r, g, b, a
    if stockLabel then
        local file, height, style, scale = ReadFont(stockLabel, stockButton)
        if file then font, size, flags = file, height * scale, style end
        r, g, b, a = stockLabel:GetTextColor()
    end
    if font then
        local face = Dock.Fonts.Face("chat",font)
        Dock.Fonts.ApplyFont(frame.label, face, Dock.Fonts.Size(size, "chat"), Dock.Fonts.Flags("chat", flags, false, face), "chat")
    end
    if not isSecret(r) and not isSecret(g) and not isSecret(b) and not isSecret(a) and r and g and b then
        Dock.Theme.UnbindColor(frame.label)
        frame.label:SetTextColor(r, g, b, a or 1)
    else
        Dock.Theme.Color(frame.label, "SetTextColor", "text", 1, 0.94, 0.84)
    end
end

local function ApplyTabStyle(frame, tab, overflow)
    local active = not overflow and tab.selected == true
    Dock.Theme.SetChatTabState(frame.backing, active, false)
    local stockButton = not overflow and tab.button
    ApplyTypography(frame, stockButton and stockButton.Text, stockButton)
end

local function FitTabColumns(width, wanted)
    return math.min(wanted, math.max(1, math.floor((width + tabGap) / (minTabWidth + tabGap))))
end

local function LayoutTabs(width, height, tabs, waking, compactWidth)
    local compactRows = math.max(1, math.min(2, math.floor((height - 2 * inset + tabGap) / (tabHeight + tabGap))))
    local compactColumns = FitTabColumns(compactWidth, math.ceil(#tabs / compactRows))
    local rows = waking and 1 or compactRows
    local columns = waking and FitTabColumns(width, #tabs) or compactColumns
    local slots = math.min(#tabs, columns * rows)
    if slots > 0 then
        local preferredWidth = math.max(minTabWidth, (compactWidth + tabGap) / compactColumns - tabGap)
        local slotWidth = math.min(84, preferredWidth, (width + tabGap) / columns - tabGap)
        for index = 1, slots do
            local tab = tabs[index]
            local overflow = index == slots and slots < #tabs
            local frame = GetTab(index)
            local column, row = (index - 1) % columns, math.floor((index - 1) / columns)
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", root, "TOPLEFT", inset + column * (slotWidth + tabGap),
                -inset - row * (tabHeight + tabGap))
            frame:SetSize(slotWidth, tabHeight)
            ApplyTabStyle(frame, tab, overflow)
            local firstWord = tab.label:match("%S+") or tab.label
            local label = overflow and ("+" .. (#tabs - slots + 1)) or tab.label
            frame.count:SetShown(not overflow)
            local countWidth = 0
            if not overflow then
                frame.count:SetText(tab.count > 99 and "99+" or tostring(tab.count))
                frame.count:SetAlpha(tab.count > 0 and 1 or 0.50)
                countWidth = math.ceil(frame.count:GetUnboundedStringWidth()) + 1
            end
            local nameWidth = math.max(1, slotWidth - labelInset - countInset - countWidth)
            frame.label:SetWidth(nameWidth)
            frame.label:SetText(label)
            if not overflow and frame.label:GetUnboundedStringWidth() > nameWidth then
                frame.label:SetText(firstWord)
            end
            frame:Show()
        end
    end
    for index = slots + 1, #tabFrames do tabFrames[index]:Hide() end
    return slots == 0 and 0 or math.ceil(slots / columns) * (tabHeight + tabGap) - tabGap
end

local function ColorByte(value)
    return math.floor(math.min(1, math.max(0, value)) * 255 + 0.5)
end

local function ReadChatColor(color)
    if isSecret(color) or type(color) ~= "table" then return end
    local r, g, b = color[1], color[2], color[3]
    if ReadableNumber(r) and ReadableNumber(g) and ReadableNumber(b) then return r, g, b end
end

local function InlineColor(r, g, b)
    return ("|cff%02x%02x%02x"):format(ColorByte(r), ColorByte(g), ColorByte(b))
end

local function ReadFeedFont(fontSource, overrideSize)
    local font, size, flags, scale = ReadFont(fontSource, fontSource)
    if not font then
        font, size, flags = unpack(defaultFeedFont)
        scale = 1
    end
    if not font then return end
    -- A managed chat frame already includes the dock size adjustment.
    local height = size
    if ReadableNumber(overrideSize) and overrideSize > 0 then height = Dock.Fonts.Size(overrideSize, "chat")
    elseif not fontSource then height = Dock.Fonts.Size(size, "chat") end
    local face = Dock.Fonts.Face("chat",font)
    return face, height * scale, Dock.Fonts.Flags("chat", flags, false, face)
end

local function LayoutFeed(width, height, feed, fontSource, overrideSize)
    for _, text in ipairs(feedLines) do text:Hide() end
    if not feed or #feed == 0 then return end

    local font, size, flags = ReadFeedFont(fontSource, overrideSize)
    local sample = GetFeedLine(1)
    if font then Dock.Fonts.ApplyFont(sample, font, size, flags, "chat") end
    local fontHeight = sample.GetLineHeight and sample:GetLineHeight() or select(2, sample:GetFont())
    local lineHeight = math.ceil(math.max(12, fontHeight) + 1)
    local top = inset + tabHeight + 6
    local remaining = math.floor((height - top - inset) / lineHeight)
    local used = 0
    local r, g, b = Dock.Theme.GetColor("highlight", 1, 0.76, 0.46)
    local fallbackColor = InlineColor(r, g, b)
    local defaultR, defaultG, defaultB = Dock.Theme.GetColor("text", 1, 0.94, 0.84)

    -- Reserve the visible lines for the newest messages, then lay them out in reading order.
    for index = #feed, 1, -1 do
        if remaining <= 0 then break end
        used = used + 1
        local entry, text = feed[index], GetFeedLine(used)
        text.feedEntry = entry
        if used > 1 and font then Dock.Fonts.ApplyFont(text, font, size, flags, "chat") end
        text:SetSize(width, remaining * lineHeight)
        text:SetMaxLines(remaining)
        local channelR, channelG, channelB = ReadChatColor(entry.color)
        if channelR then
            text:SetTextColor(channelR, channelG, channelB)
        else
            text:SetTextColor(defaultR, defaultG, defaultB)
        end
        local prefix = channelR and InlineColor(channelR, channelG, channelB) or fallbackColor
        text:SetFormattedText("%s%s|r  %s", prefix, entry.label, entry.text)
        text:Show()
        local lines = text.GetNumLines and text:GetNumLines() or math.ceil(text:GetStringHeight() / lineHeight)
        lines = math.min(remaining, math.max(1, lines))
        text:SetMaxLines(lines)
        text:SetHeight(lines * lineHeight)
        remaining = remaining - lines
    end
    for index = used, 1, -1 do
        local text = feedLines[index]
        text:ClearAllPoints()
        text:SetPoint("TOPLEFT", root, "TOPLEFT", inset, -top)
        top = top + text:GetHeight()
    end
end

local function CompactTabSpace(rect)
    local width = rect.width
    if PixelUtil and PixelUtil.GetNearestPixelSize then
        local snap, scale = PixelUtil.GetNearestPixelSize, Dock.Canvas:GetEffectiveScale()
        width = snap(rect.x + width, scale) - snap(rect.x, scale)
    end
    return math.max(1, width - 2 * inset)
end

function View:Render(rect, tabs, feed, fontSource, overrideSize, compactRect)
    if not root then Build() end
    Dock.Place(root, rect)
    root:Show()
    local width = math.max(1, root:GetWidth() - 2 * inset)
    local compactWidth = feed and CompactTabSpace(compactRect) or width
    local height = root:GetHeight()
    local copy = feed and #feed > 0 and Dock.Chat:GetIdleMode() == "expanded" and width >= minTabWidth + 56
    root.copy:SetShown(not not copy)
    local tabSpace = LayoutTabs(copy and width - 56 or width, height, tabs, feed ~= nil, compactWidth)
    local showStatus = not feed and height >= tabSpace + statusHeight + 3 * inset
    if showStatus then
        if not status then status = BuildStatus() end
        UpdateStatus(status)
    end
    if status then status:SetShown(showStatus) end
    LayoutFeed(width, height, feed, fontSource, overrideSize)
end

function View:CopySource()
    if root and root.copy:IsVisible() then return root, feedLines end
end

function View:Hide()
    if root then root:Hide() end
end

function View:SetOpacity(value)
    if root and value ~= opacity then
        opacity = value
        root:SetAlpha(value)
    end
end

function View:SetFeedOpacity(value)
    feedOpacity = value
    for _, text in ipairs(feedLines) do
        if text:IsShown() then
            local alpha = math.min(value, text.feedEntry.fade or 1)
            if text:GetAlpha() ~= alpha then text:SetAlpha(alpha) end
        end
    end
end
