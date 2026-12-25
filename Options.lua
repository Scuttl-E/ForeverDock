local _, Dock = ...
local defaultLayout = Dock.Defaults.Layout
local Options = {}
Dock.Options = Options

local panelWidth, sidebarWidth, scrollGutter = 436, 169, 30
local windowWidth = sidebarWidth + panelWidth + scrollGutter
local pageOffset = 43
local ivory = { 0.94, 0.88, 0.75 }
local gold = { 0.88, 0.75, 0.52 }
local panel, panelHeight, settings, anchorRect, currentLayout
local panelDragging
local gridPage, themePicker, quickThemePicker
local centerMode, classControlsMode, classControlsHint
local partyCompassToggle, partyArrowColours, partyNameLength, partyBadgeSize
local wholeOpacity, partOpacity, refreshDockedSection
local sections = {
    { "Getting started", { "quick", "Quick setup" }, { "appearance", "Appearance" }, { "profiles", "Profiles" } },
    { "Dock", { "center", "Centre dock" }, { "immersive", "Immersive Mode" },
        { "assign", "Bar assignments" }, { "class", "Class controls" } },
    { "Combat", { "combat", "Situational layouts" }, { "units", "Unit frames" }, { "timers", "Cooldowns & timers" }, { "party", "Party tracker" } },
    { "Panels", { "chat", "Chat" }, { "tracker", "Dock quest tracker" }, { "objective", "WoW objective tracker" },
        { "minimap", "Minimap" }, { "meter", "Damage meter" }, { "tooltips", "Tooltips" } },
}
local pages = {}
local activePage = "quick"
local refreshQuick, refreshAssignments, refreshImmersive
local appearanceRows = {}
local ruleEditor, editingAppearance
local windowSkinToggles = {}
local tooltipOpacity
local minimapHint
local minimapCounters, headerSide, moveMap = {}, nil, nil
local notificationTabs, wakeSources, notificationHold, compactPreviewOptions, previewSummary
local timingDetails, timingToggle, timingRows = nil, nil, {}
local chatIdleMode, compactChatHold, compactChatSources, compactFeedSize, compactFeedMatch
local chatModeIntro, compactHoverOptions, chatFeedHint
local expandedLifetime, expandedRetention, expandedTiming, expandedHold
local chatSections, chatConditions = {}, {}
local chatPriority, chatProviderHint, chatNativeFormat, chatFormatHint
local compactDetails, incomingDetails, incomingHint
local messageTiming, alertTiming, alertDurationLabel, alertTimingHint
local incomingHeaderHeight = 53
local chatHeight, chatFontSize, keepMessagesVisible, compactChannelLabels
local playerLevels, classColours
local chatGeometryRows, resetChatGeometry = {}, nil
local dockedRows = {}
local upperGap, lowerGap, verticalOffset, horizontalOffset, combatBackground
local floatingEditor, floatingControls, visibilityControls, floatingDisplayDropdown
local layoutEditor = { view = "bar", sections = {}, tabs = {}, detailTabs = {} }
local sourceDropdown, visibilityHint, inactiveBarHint, targetRules
local enableBars = {}
local floatingOpacityHint, floatingLayout
local sourceOwners, sourceAvailability = {}, {}
local lastOffensiveEnabled, lastSupportEnabled
local lastSourceRole
local editedBar = "offense"
local floatingEditorOffset
local targetDropdowns = {}
local timerDropdowns = {}
local questControls = {}
local floatingNames = { offense = "Offensive", healing = "Support", none = "Neither" }
local floatingDisplayLabels = { always = "Always show enabled bars", targets = "Automatic", rules = "Opacity rules only", offense = "Always show Offensive", healing = "Always show Support" }
local sourceOwnerLabels = { offense = floatingNames.offense, healing = floatingNames.healing, floatingStorage = "Extra buttons" }
for _, position in ipairs(Dock.Layout.DockedBars) do sourceOwnerLabels[position.key] = position.label end
local combatGrid = { gaps = { column = {}, row = {} }, button = 1, preview = {} }
local gridGapsY, gridGapStep, gapRowsY = 216, 24, 68
local previewY, previewHeight = 133, 76
local extensionEdges = { { "left", "Left" }, { "right", "Right" }, { "top", "Top" }, { "bottom", "Bottom" } }
local floatingControlsY, gridEditorY = 92, 171

local function Place(control, parent, x, y, width, height)
    control:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    control:SetSize(width, height)
end

local function Label(parent, text, x, y, width, font, justify)
    local label = Dock.Fonts.Text("menu", parent, nil, "ARTWORK", font or "GameFontHighlightSmall")
    Place(label, parent, x, y, width, 20)
    label:SetJustifyH(justify or "LEFT")
    Dock.Theme.Color(label, "SetTextColor", font and "highlight" or "text", unpack(font and gold or ivory))
    label:SetText(text)
    return label
end

local function Divider(parent, y)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    Place(rule, parent, 14, y, panelWidth - 28, 1)
    Dock.Theme.Color(rule, "SetColorTexture", "accent", 0.71, 0.47, 0.24, 0.48)
end

local function Button(parent, text, x, y, width, click, style)
    local button = Dock.Theme.MenuButton(parent, style)
    Place(button, parent, x, y, width, 22)
    button:SetText(text)
    button:SetScript("OnClick", click)
    return button
end

local UI = {}
for _, style in ipairs({ "link", "primary", "danger", "disclosure", "quiet", "grip", "navigation" }) do
    UI[style] = function(parent, text, x, y, width, click)
        return Button(parent, text, x, y, width, click, style)
    end
end

local function Switch(parent, x, y, click)
    local button = Dock.Theme.ComponentSwitch(parent)
    Place(button, parent, x, y, 58, 23)
    button:SetScript("OnClick", click)
    return button
end

function UI.AddSkinToggle(page, key, x, y)
    local button = Switch(page, x, y, function()
        Dock:SetWindowSkinEnabled(key, not Dock.WindowSkins:Wanted(key))
    end)
    windowSkinToggles[key] = button
    return button
end

UI.counters = {}

function UI.NextNumber(current)
    local fields = {}
    for _, c in ipairs(UI.counters) do
        local box = c.value
        if c.enabled and box:IsVisible() and box:GetTop() and box:GetLeft() then
            fields[#fields + 1] = box
        end
    end
    table.sort(fields, function(a, b)
        if a:GetTop() == b:GetTop() then return a:GetLeft() < b:GetLeft() end
        return a:GetTop() > b:GetTop()
    end)
    for i, box in ipairs(fields) do
        if box == current then
            local nextBox = fields[(i - 1 + (IsShiftKeyDown() and -1 or 1)) % #fields + 1]
            nextBox:SetFocus()
            local scroll = layoutEditor.side and layoutEditor.side.content and layoutEditor.side.scroll or pages[activePage].scroll
            local delta = math.max(0, nextBox:GetTop() - scroll:GetTop()) +
                math.min(0, nextBox:GetBottom() - scroll:GetBottom())
            if delta ~= 0 then scroll:SetVerticalScroll(math.max(0, scroll:GetVerticalScroll() - delta)) end
            return
        end
    end
end

function UI.Counter(parent, x, y, width, adjust)
    local edge = width < 90 and 16 or 20
    local box = CreateFrame("EditBox", nil, parent)
    Place(box, parent, x + edge, y, width - edge * 2, 22)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    Dock.Fonts.Style(box, "menu")
    box:SetJustifyH("CENTER")
    box:SetMaxLetters(16)
    local c = { value = box }
    UI.counters[#UI.counters + 1] = c
    -- Keep all writes on the existing settings paths, including preview and combat guards.
    local function apply(value)
        if not c.enabled or not Dock:CanEditFloatingOpacity() then return end
        if value == "auto" and c.auto == "gap" then return adjust("auto") end
        if value == "auto" and c.auto == "letters" then value = 0 end
        if type(value) ~= "number" then return end
        value = math.max(c.low, math.min(c.high, math.floor(value / c.step + 0.5) * c.step))
        if c.auto == "letters" and value > 0 and value < 3 then value = 3 end
        if value ~= c.current then adjust(value - c.current) end
    end
    local function move(direction)
        if not c.enabled then return end
        box:ClearFocus()
        if c.auto == "letters" and direction < 0 and c.current == 3 then return apply(0) end
        apply(c.current + direction * (IsShiftKeyDown() and c.fast or c.step))
    end
    c.down = Button(parent, "-", x, y, edge, function() move(-1) end, "step")
    c.up = Button(parent, "+", x + width - edge, y, edge, function() move(1) end, "step")
    local fill = box:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(box)
    fill:SetColorTexture(0, 0, 0, 0.48)
    for _, side in ipairs({ "TOP", "BOTTOM" }) do
        local line = box:CreateTexture(nil, "BORDER")
        line:SetPoint(side .. "LEFT", c.down, side .. "LEFT")
        line:SetPoint(side .. "RIGHT", c.up, side .. "RIGHT")
        line:SetHeight(1)
        Dock.Theme.Color(line, "SetColorTexture", "accent", 0.8, 0.58, 0.4, 0.55)
    end
    local focus = box:CreateTexture(nil, "ARTWORK")
    focus:SetAllPoints(box)
    Dock.Theme.Color(focus, "SetColorTexture", "highlight", 1, 0.85, 0.6, 0.18)
    focus:Hide()
    local function commit()
        if not c.editing then return end
        local text = box:GetText():lower():match("^%s*(.-)%s*$")
        box:ClearFocus()
        if text == "auto" or text:match("^[+-]?%d*%.?%d+$") then apply(tonumber(text) or text) end
    end
    box:SetScript("OnEditFocusGained", function()
        if not c.enabled then box:ClearFocus() return end
        c.editing = true
        focus:Show()
        box:SetText(("%g"):format(c.current))
        box:HighlightText()
    end)
    box:SetScript("OnEditFocusLost", function()
        c.editing = false
        focus:Hide()
        box:SetText(c.display)
    end)
    box:SetScript("OnHide", function() if c.editing then box:ClearFocus() end end)
    box:SetScript("OnEscapePressed", function() box:ClearFocus() end)
    box:SetScript("OnEnterPressed", commit)
    box:SetScript("OnTabPressed", function()
        commit()
        UI.NextNumber(box)
    end)
    local function hint(self)
        if not c.enabled then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(("Range %g to %g   •   Step %g   •   Shift %g"):format(c.low, c.high, c.step, c.fast))
        GameTooltip:AddLine("Click the value to type. Enter applies, Escape cancels.")
        if c.auto == "letters" then GameTooltip:AddLine("Enter 3 to 8 letters or Auto.") end
        if c.auto == "gap" then GameTooltip:AddLine("Type Auto to use the default gap.") end
        if c.note then GameTooltip:AddLine(c.note) end
        GameTooltip:Show()
    end
    for _, control in ipairs({ c.down, box, c.up }) do
        control:SetScript("OnEnter", hint)
        control:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    end
    return c
end

function UI.SetCounter(c, current, low, high, fast, suffix, enabled, step, auto, note, automatic)
    enabled = (enabled == nil or enabled) and current ~= nil and not not Dock:CanEditFloatingOpacity()
    if c.editing and (not enabled or current ~= c.current or low ~= c.low or high ~= c.high) then
        c.value:ClearFocus()
    end
    c.current, c.low, c.high, c.fast, c.enabled = current, low, high, fast, enabled
    c.step, c.auto, c.note = step or 1, auto, note
    c.display = "—"
    if current ~= nil then
        if (auto == "letters" and current == 0) or automatic then
            c.display = "Auto"
        elseif suffix == "signed" then
            c.display = current == 0 and "0" or ("%+g"):format(current)
        else
            c.display = ("%g"):format(current) .. (suffix or "")
        end
    end
    if not c.editing then c.value:SetText(c.display) end
    c.value:EnableMouse(enabled)
    c.value:SetAlpha(enabled and 1 or 0.5)
    c.down:SetEnabled(enabled and current > low)
    c.up:SetEnabled(enabled and current < high)
end

function UI.SetRelative(c, value, origin, low, high, enabled)
    local base = math.max(low, math.min(high, origin))
    UI.SetCounter(c, value - base, low - base, high - base, 10, "signed", enabled)
end

local function FloatingSettings()
    return editedBar == "healing" and settings.healingBar or settings
end

local function FloatingGrid()
    if not Dock.Layout.RoleEnabled(settings, editedBar) then return end
    return currentLayout and currentLayout.bars[Dock.Layout.GetFloatingSource(settings, editedBar)]
end

local function ResolveAppearanceKey(key)
    return key == "combat" and editedBar == "healing" and "healing" or key
end

local function ChatTabDropdown(parent, y, width, title, getChoices, setChoice, summarize)
    local menu = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    Place(menu, parent, 140, y, width, 22)
    menu:SetDefaultText(title)
    local choices = {}
    menu:SetSelectionText(function()
        local names = {}
        for _, tab in ipairs(choices) do
            if tab.enabled then names[#names + 1] = tab.key == "whispers" and "Whispers" or tab.label end
        end
        if not summarize then
            return #names == 0 and "No tabs" or (#names == 1 and "1 tab" or #names .. " tabs")
        end
        if #names == 0 then return "None" end
        if #names > 3 then return ("%s, %s +%d"):format(names[1], names[2], #names - 2) end
        return table.concat(names, ", ")
    end)
    local function Generate(_, description)
        for _, tab in ipairs(getChoices(Dock.Chat)) do
            description:CreateCheckbox(tab.label, function(item) return item.enabled end,
                function(item) setChoice(Dock.Chat, item.key, not item.enabled) end, tab)
        end
    end
    menu:SetupMenu(Generate)
    function menu:RefreshChoices()
        local current = getChoices(Dock.Chat)
        local changed = #choices ~= #current
        for i, tab in ipairs(current) do
            local old = choices[i]
            if not old or tab.key ~= old.key or tab.label ~= old.label or tab.enabled ~= old.enabled then
                changed = true
                break
            end
        end
        if changed then
            choices = current
            self:SetupMenu(Generate)
        end
        self:Update()
        return current
    end
    return menu
end

function Options:RefreshChatTabChoices()
    if not notificationTabs or not compactChatSources or not pages.chat.scroll:IsVisible() then return end
    local tabs = notificationTabs:RefreshChoices()
    local sources = compactChatSources:RefreshChoices()
    if not compactPreviewOptions:IsVisible() then return end
    local waking = {}
    for _, tab in ipairs(tabs) do waking[tab.key] = tab.enabled end
    local names, hasWakeTab, whispers = {}, false, false
    for _, source in ipairs(sources) do
        if source.key == "whispers" then
            whispers = source.enabled and Dock.Chat:WakeSourceEnabled("whisper")
        elseif waking[source.key] then
            hasWakeTab = true
            if source.enabled then names[#names + 1] = source.label end
        end
    end
    local hasType = false
    for _, source in ipairs(Dock.Chat.WakeSources) do
        if Dock.Chat:WakeSourceEnabled(source[1]) then hasType = true; break end
    end
    local summary
    if not hasWakeTab then summary = "Choose a chat tab other than Combat Log to fill the feed."
    elseif not hasType then summary = "Choose a message type to fill the feed."
    else
        local from = table.concat(names, ", ")
        if #from > 32 then from = #names .. (#names == 1 and " tab" or " tabs") end
        if from ~= "" then
            summary = "Feed shows matches from " .. from .. (whispers and " and whispers." or ".")
        elseif whispers then
            summary = "Feed shows whispers from matching tabs."
        else
            summary = "Choose feed sources that match your chat tab filters."
        end
    end
    previewSummary:SetText(summary)
end

local function AddAppearanceHeading(page, y)
    Label(page, "Base opacity", 246, y, 78, "GameFontNormalSmall", "CENTER")
end

local function CanEditAppearance(key)
    if key == "combat" or key == "healing" then return Dock:CanEditFloatingOpacity() end
    if key == "chatControls" then return Dock.Chat:HasDockedControls() end
    return true
end

local function FloatingPreview()
    return settings.floatingDisplay == "always" or settings.floatingDisplay == editedBar
end

local function PositionPanel(rect)
    if panelDragging then return end
    local margin = 8
    local width, height = Dock.Canvas:GetSize()
    local scale = math.min(1, math.max(1, width - 2 * margin) / windowWidth,
        math.max(1, height - 2 * margin) / panelHeight)
    local x, y = rect.x, rect.y + rect.height + margin
    local saved = settings.optionsPosition
    if type(saved) == "table" and type(saved.x) == "number" and saved.x == saved.x
        and type(saved.y) == "number" and saved.y == saved.y then
        x, y = saved.x, saved.y
    end
    x = math.max(margin, math.min(x, width - windowWidth * scale - margin))
    y = math.max(margin, math.min(y, height - panelHeight * scale - margin))
    panel:SetScale(scale)
    panel:ClearAllPoints()
    panel:SetPoint("BOTTOMLEFT", Dock.Canvas, "BOTTOMLEFT", x / scale, y / scale)
end

local function StopPanelDrag()
    if not panelDragging then return end
    panelDragging = false
    panel:StopMovingOrSizing()
    local left, bottom = panel:GetLeft(), panel:GetBottom()
    local canvas = Dock.Canvas
    local canvasLeft, canvasBottom = canvas:GetLeft(), canvas:GetBottom()
    if left and bottom and canvasLeft and canvasBottom then
        -- Reported frame coordinates are in units of each frame's effective scale.
        local scale = panel:GetEffectiveScale() / canvas:GetEffectiveScale()
        settings.optionsPosition = { x = left * scale - canvasLeft, y = bottom * scale - canvasBottom }
    end
    PositionPanel(anchorRect)
end

local function UpdatePanelSize()
    local page = pages[activePage]
    local contentHeight = page.body and not page.body:IsShown() and 96 or page.height + ruleEditor.height
    local desired = activePage == "quick" and math.max(565, contentHeight + pageOffset + 12) or 565
    panelHeight = math.max(565, math.min(desired, Dock.Canvas:GetHeight() - 24))
    panel:SetSize(windowWidth, panelHeight)
    local visibleHeight = panelHeight - pageOffset - 12
    page.scroll:SetSize(panelWidth, visibleHeight)
    page.frame:SetSize(panelWidth, math.max(visibleHeight, contentHeight))
    local limit = math.max(0, contentHeight - visibleHeight)
    if page.scroll:GetVerticalScroll() > limit then page.scroll:SetVerticalScroll(limit) end
    if anchorRect then PositionPanel(anchorRect) end
end

local function SetRuleSpace(row, height)
    local below = row.below
    if below then
        below:ClearAllPoints()
        below:SetPoint("TOPLEFT", row.frame:GetParent(), "TOPLEFT", 0, -height)
    end
end

local function CloseOpacityRules()
    if not editingAppearance then return end
    local row = appearanceRows[editingAppearance]
    local profile = settings.appearance[ResolveAppearanceKey(editingAppearance)]
    row.rules:SetExpanded(false)
    row.rules:SetText(("Rules (%d)"):format(#profile.rules))
    SetRuleSpace(row, 0)
    editingAppearance, ruleEditor.height = nil, 0
    ruleEditor.moreExpanded = false
    ruleEditor.frame:Hide()
end

function Options.SetLayoutPreview(role)
    if role and not Dock:CanEditFloatingOpacity() then return false end
    Options.framePreview = nil
    Options.layoutPreview = role
    if not role and Options.dockPreview then Dock:SetDockPreview(nil) end
    Dock.Bars:SetEditingRole(role and Dock.Bars:GetCombatContainer(role) and role or nil)
    Dock.TimerVisibility:SetLayoutPreview(role)
    Dock.SituationalFrames:SetPreview(role)
    Dock.LootRolls:SetPreview(role)
    local toolbar = layoutEditor.toolbar
    if role then
        toolbar.title:SetText(role == "offense" and "Offensive layout" or "Support layout")
        panel:Hide()
        toolbar:Show()
    elseif toolbar and toolbar:IsShown() then
        layoutEditor.CloseInspector()
        toolbar:Hide()
        panel:Show()
    end
    return true
end

local function SetPage(page)
    if page ~= "units" and Options.framePreview then Options.SetLayoutPreview(nil) end
    if activePage == "combat" and page ~= "combat" and Options.layoutPreview then
        Options.SetLayoutPreview(nil)
    end
    if activePage == "timers" and page ~= "timers" then Dock.TimerVisibility:SetSelectedPreview(nil) end
    CloseOpacityRules()
    activePage = page
    for key, section in pairs(pages) do
        section.scroll:SetShown(key == page)
        section.marker:SetShown(key == page)
        section.tab.selection:SetShown(key == page)
    end
    if page == "appearance" then Options.RefreshFonts() else Options.RefreshFontButton() end
    if page == "center" then refreshDockedSection() end
    if page == "chat" then Options:RefreshChatTabChoices() end
    if page == "units" or page == "combat" or page == "timers" or page == "profiles" then Options:Refresh(settings) end
    UpdatePanelSize()
    pages[page].scroll:SetVerticalScroll(0)
end

local function FindRule(profile, condition)
    for _, rule in ipairs(profile.rules) do
        if rule.condition == condition then return rule end
    end
end

local function RefreshRuleEditor()
    if not editingAppearance then return end
    local key = ResolveAppearanceKey(editingAppearance)
    local profile = settings.appearance[key]
    local editable = CanEditAppearance(key)
    local minimum = Dock.Appearance.Minimum(key)
    local floating = key == "combat" or key == "healing"
    local warnings = floating and Dock.Bars:GetFloatingRuleWarnings(editedBar, profile)
    local nextY = 28
    local function PlaceCondition(condition, rule, priority)
        local row = ruleEditor.rows[condition]
        row.frame:ClearAllPoints()
        local warning = warnings and warnings[condition]
        local height = warning and rule and 42 or 25
        Place(row.frame, ruleEditor.frame, 0, nextY, panelWidth, height - 1)
        nextY = nextY + height
        row.warning:SetShown(not not warning)
        if warning then
            row.warning:ClearAllPoints()
            Place(row.warning, row.frame, rule and 54 or 206, rule and 21 or 1, 216, 19)
            row.warning:SetText(warning)
        end
        row.frame:Show()
        row.check:SetShown(condition ~= "messages")
        row.check:SetEnabled(not not editable and condition ~= "messages")
        row.check:SetChecked(rule ~= nil)
        row.opacity.value:SetShown(rule ~= nil)
        row.opacity.up:SetShown(rule ~= nil)
        row.opacity.down:SetShown(rule ~= nil)
        row.up:SetShown(rule ~= nil)
        row.down:SetShown(rule ~= nil)
        if rule then
            UI.SetCounter(row.opacity, rule.opacity, minimum, 100, 10, "%", editable)
            row.up:SetEnabled(editable and priority > 1)
            row.down:SetEnabled(editable and priority < #profile.rules)
        end
    end

    for index, rule in ipairs(profile.rules) do
        PlaceCondition(rule.condition, rule, index)
    end
    local moreAvailable = false
    for _, condition in ipairs(Dock.Appearance.Conditions) do
        if not FindRule(profile, condition.key) then
            if condition.key ~= "messages" and Dock.Appearance.ConditionAvailable(key, condition.key) and not condition.more then
                PlaceCondition(condition.key)
            else
                ruleEditor.rows[condition.key].frame:Hide()
                if condition.more and Dock.Appearance.ConditionAvailable(key, condition.key) then moreAvailable = true end
            end
        end
    end
    ruleEditor.more:SetShown(moreAvailable)
    if moreAvailable then
        ruleEditor.more:ClearAllPoints()
        Place(ruleEditor.more, ruleEditor.frame, 30, nextY, 142, 22)
        nextY = nextY + 25
        ruleEditor.more:SetExpanded(ruleEditor.moreExpanded)
        if ruleEditor.moreExpanded then
            for _, condition in ipairs(Dock.Appearance.Conditions) do
                if condition.more and Dock.Appearance.ConditionAvailable(key, condition.key) and not FindRule(profile, condition.key) then
                    PlaceCondition(condition.key)
                end
            end
        end
    end
    local note
    if key == "chat" and FindRule(profile, "messages") then
        note = "Change incoming alerts under Incoming messages."
    elseif floating then
        if not editable then
            note = "Edit bar opacity outside combat."
        elseif not FloatingPreview() then
            local hover = FindRule(profile, "hover")
            if hover then
                local zero = profile.base == 0
                for _, rule in ipairs(profile.rules) do zero = zero or rule.opacity == 0 end
                if zero then note = "Hover can switch between 0% and visible only outside combat." end
            end
        end
    end
    ruleEditor.note:ClearAllPoints()
    local noteY = nextY + 2
    Place(ruleEditor.note, ruleEditor.frame, 34, noteY, 388, 20)
    ruleEditor.note:SetText(note or "")
    ruleEditor.note:SetShown(note ~= nil)
    local height = note and noteY + 25 or noteY
    if height ~= ruleEditor.height then
        ruleEditor.height = height
        ruleEditor.frame:SetHeight(height)
        SetRuleSpace(appearanceRows[editingAppearance], height)
    end
end

local function ToggleOpacityRules(key)
    local opening = editingAppearance ~= key
    CloseOpacityRules()
    if opening then
        editingAppearance = key
        local row = appearanceRows[key].frame
        ruleEditor.frame:SetParent(row)
        ruleEditor.frame:ClearAllPoints()
        ruleEditor.frame:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, -3)
        ruleEditor.frame:Show()
    end
    Options:Refresh(settings)
    if opening then
        local scroll = layoutEditor.side and layoutEditor.side.content and layoutEditor.side.scroll or pages[activePage].scroll
        local editorBottom, scrollBottom = ruleEditor.frame:GetBottom(), scroll:GetBottom()
        if editorBottom and scrollBottom and editorBottom < scrollBottom then
            local needed = scroll:GetVerticalScroll() + scrollBottom - editorBottom + 4
            scroll:SetVerticalScroll(math.min(needed, scroll:GetVerticalScrollRange()))
        end
    end
end

local function AddAppearanceRow(page, group, y, label)
    local key = group.key
    local frame = CreateFrame("Frame", nil, page)
    Place(frame, page, 0, y, panelWidth, 22)
    appearanceRows[key] = {
        frame = frame,
        label = Label(frame, label or group.label, 14, 1, 214),
        base = UI.Counter(frame, 246, 0, 78, function(step)
            local scope = ResolveAppearanceKey(key)
            Dock:SetBaseOpacity(scope, settings.appearance[scope].base + step)
        end),
        rules = UI.disclosure(frame, "", 344, 0, 78, function() ToggleOpacityRules(key) end),
    }
end

local function AfterAppearance(page, key)
    -- Move the following controls together, keeping their spacing and alignment.
    local row = appearanceRows[key]
    local below = CreateFrame("Frame", nil, page)
    below:SetSize(panelWidth, 1)
    row.below = below
    SetRuleSpace(row, 0)
    return below
end

local function BuildOpacityEditor()
    local page = CreateFrame("Frame", nil, panel)
    page:SetWidth(panelWidth)
    page:Hide()
    ruleEditor = { frame = page, height = 0, rows = {}, labels = {} }
    ruleEditor.more = UI.disclosure(page, "More conditions", 30, 28, 142, function()
        ruleEditor.moreExpanded = not ruleEditor.moreExpanded
        Options:Refresh(settings)
    end)
    Label(page, "Rules run from the top. The first enabled match sets opacity.", 30, 4, 392)
    ruleEditor.note = Label(page, "", 30, 28, 392)
    for _, condition in ipairs(Dock.Appearance.Conditions) do
        local id = condition.key
        ruleEditor.labels[id] = condition.label
        local frame = CreateFrame("Frame", nil, page)
        local check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        Place(check, frame, 30, 0, 23, 23)
        check:SetHitRectInsets(0, -144, 0, 0)
        Label(frame, condition.label, 54, 1, 150)
        check:SetScript("OnClick", function()
            local key = ResolveAppearanceKey(editingAppearance)
            Dock:SetOpacityRuleEnabled(key, id, not Dock.Appearance:HasOpacityRule(key, id))
        end)
        ruleEditor.rows[id] = {
            frame = frame, check = check,
            warning = Label(frame, "", 206, 1, 216, "GameFontNormalSmall"),
            opacity = UI.Counter(frame, 206, 0, 80, function(step)
                local key = ResolveAppearanceKey(editingAppearance)
                local rule = FindRule(settings.appearance[key], id)
                if rule then Dock:SetOpacityRule(key, id, rule.opacity + step) end
            end),
            up = Button(frame, "Up", 300, 0, 56, function()
                Dock:MoveOpacityRule(ResolveAppearanceKey(editingAppearance), id, -1)
            end),
            down = Button(frame, "Down", 365, 0, 57, function()
                Dock:MoveOpacityRule(ResolveAppearanceKey(editingAppearance), id, 1)
            end),
        }
    end
end

local function AddDockMode(page, y)
    Label(page, "Apply opacity to", 14, y + 1, 123)
    centerMode = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(centerMode, page, 140, y, 200, 22)
    centerMode:SetupMenu(function(_, menu)
        local function selected(value) return settings.centerVisibilityMode == value end
        local function choose(value) Dock:SetCenterVisibilityMode(value) end
        menu:CreateRadio("Each dock part", selected, choose, "individual")
        menu:CreateRadio("Whole dock", selected, choose, "unified")
    end)
end

-- Style ordinary choices separately from the individual typeface samples.
local function MenuRadio(root, label, selected, choose, id)
    local entry = root:CreateRadio(label, selected, choose, id)
    entry:AddInitializer(function(button)
        if button.fontString then
            button.fontString:SetFontObject(Dock.Fonts.Button("menu", "GameFontHighlight"))
        end
    end)
end

local function ThemeDropdown(page, x, y, width)
    local picker = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Dock.Fonts.Style(picker.Text, "menu")
    Place(picker, page, x, y, width, 22)
    picker:SetupMenu(function(_, description)
        local function IsSelected(id) return settings.theme == id end
        local function Select(id) Dock:SetTheme(id) end
        for _, choice in ipairs(Dock.Theme.Choices) do
            MenuRadio(description, choice.label, IsSelected, Select, choice.id)
        end
    end)
    return picker
end

function Options.BuildFonts(page)
    local fonts, controls = Dock.Fonts, {}
    -- Each menu row gets its own face without changing shared Blizzard fonts.
    local choices = {}
    for _, item in ipairs(fonts.list) do
        local font = CreateFont("ForeverDockPicker" .. item[1])
        font:SetFontObject(GameFontHighlight)
        font:SetFont(fonts.Face("primary", STANDARD_TEXT_FONT, {primary=item[1]}), 14, "")
        choices[item[1]] = font
    end
    local help = {
        theme="Changes the artwork and colours of the dock and themed windows.",
        primary="Default typeface for ForeverDock. Component choices below can override it.",
        scale="Scales ForeverDock text relative to each component's own size. Does not resize Blizzard windows.",
        share="Makes bundled fonts available to compatible addons. Choose the font in each addon's own settings.",
        dock="Text on the centre dock, including the character name and resource bars.",
        actions="Keybinds, stack counts, macro names and cooldown numbers on docked, offensive and support bars. Also covers ForeverDock swing timers.",
        frames="Names on ForeverDock player, target and pet frames. Blizzard frames have a separate setting below.",
        chat="ForeverDock chat tabs, feed and managed chat windows. External chat addons control their own messages.",
        tips="Tooltip cards drawn by ForeverDock. Original game tooltips have a separate setting below.",
        tracker="The small quest panel on the dock. The expanded objective list is separate.",
        meter="Names, figures and headings on the ForeverDock damage meter.",
        party="Party members shown along the dock, separate from Blizzard party frames.",
        menu="ForeverDock options, buttons and menu labels.",
        ui="Main font for Blizzard windows. The settings below follow this choice unless you override them. Game leaves the existing font alone.",
        units="Blizzard player, target, focus and pet names and shared health and power text. Does not style floating nameplates.",
        plates="Names and cast text attached to Blizzard health bars above units.",
        world="Names floating above characters and creatures without a health bar. You may need to log out and back in.",
        combat="Damage and healing numbers that float over the world.",
        objective="The expanded list of tracked quests and objectives. The dock quest panel is separate.",
        quests="Quest titles, descriptions, dialogue and reward text using Blizzard quest fonts.",
        nativeTips="Shared Blizzard tooltip titles and body text. Does not replace custom addon tooltips.",
        nativeChat="Blizzard chat font templates. Dock chat settings and individual chat windows can override them.",
        nativeBars="Shared Blizzard number fonts used for quantities and keybinds. Use Action bars & timers for ForeverDock bars.",
        zone="Large area names displayed when entering a zone or subzone.",
        books="Blizzard book, letter and invoice text.",
    }
    local owners = {}
    local function hint(control, key, title)
        control:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(title)
            GameTooltip:AddLine(help[key], 1, 1, 1, true)
            if owners[key] then
                GameTooltip:AddLine("Change this font in " .. owners[key] .. ".", 1, .8, .4, true)
            end
            GameTooltip:Show()
        end)
        control:HookScript("OnLeave", function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
    end
    local function field(parent, key, title, y, width)
        Label(parent, title, 14, y, width)
        local hit = CreateFrame("Frame", nil, parent)
        Place(hit, parent, 14, y, width, 21)
        hit:EnableMouse(true)
        hint(hit, key, title)
    end
    local area = "primary"
    local function setting(key)
        if key == "Scale" and area == "primary" then return "scale" end
        if key == "Scale" or key == "Outline" or key == "Shadow" then return area .. key end
        return key
    end
    local refresh
    local function set(key, value)
        if InCombatLockdown() then return end
        settings.fonts = settings.fonts or {}
        if key == "area" then
            area = value
        elseif value == "inherit" then
            settings.fonts[setting(key)] = nil
        else
            settings.fonts[setting(key)] = value
        end
        refresh()
    end
    local function picker(page, key, label, y, default, items)
        field(page, key, label, y, 175)
        local menu = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
        Dock.Fonts.Style(menu.Text, "menu")
        Place(menu, page, 190, y, 232, 22)
        hint(menu, key, label)
        local gameLabel, gameFont
        if not items then
            local path, title = fonts.GameChoice(key)
            gameLabel = title
            gameFont = CreateFont("ForeverDockGamePicker" .. key)
            gameFont:SetFontObject(GameFontHighlight)
            if path then
                local ok, applied = pcall(gameFont.SetFont, gameFont, path, 14, "")
                if not ok or applied == false then
                    gameFont:SetFontObject(GameFontHighlight)
                    gameLabel = "Game (native font)"
                end
            end
        end
        menu:SetupMenu(function(_, root)
            local function selected(id)
                if key == "area" then return area == id end
                local fallback = setting(key) == "scale" and 100 or default
                return ((settings.fonts or {})[setting(key)] or fallback) == id
            end
            local function choose(id) set(key, id) end
            if items then
                for _, item in ipairs(items) do
                    if not (key == "area" and owners[item[1]]) and not (setting(key) == "scale" and item[1] == "inherit") then
                        MenuRadio(root, item[2], selected, choose, item[1])
                    end
                end
            else
                if default == "interface" then
                    MenuRadio(root, "Use general interface", selected, choose, "interface")
                end
                if key ~= "primary" then
                    MenuRadio(root, default == "match" and "Use primary font" or "Match ForeverDock", selected, choose, "match")
                end
                local function sample(title, id, font)
                    local entry = root:CreateRadio(title, selected, choose, id)
                    entry:AddInitializer(function(button)
                        if button.fontString then button.fontString:SetFontObject(font) end
                    end)
                end
                sample(gameLabel, "default", gameFont)
                for _, item in ipairs(fonts.list) do sample(item[2], item[1], choices[item[1]]) end
            end
        end)
        controls[key] = menu
    end
    field(page, "theme", "Theme", 44, 160)
    themePicker = ThemeDropdown(page, 190, 44, 232)
    hint(themePicker, "theme", "Theme")
    picker(page, "primary", "Primary font", 74, "DockExtended")
    local sizes = {}
    for n=85,115,5 do sizes[#sizes+1] = {n, n .. "%"} end
    picker(page, "scale", "Dock text size", 104, 100, sizes)
    field(page, "share", "Share fonts with other addons", 138, 314)
    local share = Switch(page, 364, 136, function() set("share", (settings.fonts or {}).share == false) end)
    hint(share, "share", "Share fonts with other addons")
    Divider(page, 169)
    local expanded = false
    local toggle = Button(page, "", 14, 179, 408, function()
        expanded = not expanded
        refresh()
        UpdatePanelSize()
    end)
    local rows = CreateFrame("Frame", nil, page)
    Place(rows, page, 0, 208, 436, 270)
    local components = {
        {"dock","Centre dock"}, {"actions","Action bars & timers"}, {"frames","Dock unit frames"},
        {"chat","Chat"}, {"tips","Tooltip cards"}, {"tracker","Dock quest tracker"},
        {"meter","Damage meter"}, {"party","Party tracker"}, {"menu","Menus"},
    }
    for i, item in ipairs(components) do picker(rows,item[1],item[2],(i-1)*30,"match") end
    local wow = CreateFrame("Frame", nil, page)
    Label(wow, "World of Warcraft", 14, 4, 408, "GameFontNormal")
    Label(wow, "Choose a general font, then override individual areas if needed. Game leaves existing fonts in place.", 14, 27, 408):SetHeight(40)
    local categories = {
        {"ui","General interface"}, {"units","Blizzard unit frames"}, {"plates","Nameplates"},
        {"world","Overhead world names"}, {"combat","Floating combat text"},
        {"objective","Objective tracker"}, {"quests","Quest log & dialogue"},
        {"nativeTips","Blizzard tooltips"}, {"nativeChat","Blizzard chat"},
        {"nativeBars","Blizzard bar numbers"}, {"zone","Zone names"}, {"books","Books & mail"},
    }
    local managed = {}
    for i, item in ipairs(categories) do
        local key, title, y = item[1], item[2], 72+(i-1)*30
        picker(wow, key, title, y, key == "ui" and "default" or "interface")
        managed[key] = Label(wow, "", 190, y, 232)
    end
    local effectsY = 76 + #categories * 30
    Divider(wow, effectsY)
    Label(wow, "Text size and effects", 14, effectsY + 10, 408, "GameFontNormal")
    Label(wow, "Choose an area to edit. Blizzard effects apply only where a custom font is active.", 14, effectsY + 32, 408):SetHeight(36)
    local areas = {{"primary","All dock text"}}
    for _, item in ipairs(components) do areas[#areas+1] = item end
    for _, item in ipairs(categories) do
        if item[1] ~= "world" and item[1] ~= "combat" then areas[#areas+1] = item end
    end
    help.area = "Select which settings to edit. All dock text and General interface set defaults for their respective groups."
    help.Scale = "Overrides the group size. Inherit uses Dock text size or the general interface size. Some fields have fixed limits."
    help.Outline = "Keep original preserves the normal outline for each label. Inherit follows the group setting."
    help.Shadow = "Adds a small dark shadow for contrast. Inherit follows the group setting."
    local scales = {{"inherit","Inherit"}}
    for _, item in ipairs(sizes) do scales[#scales+1] = item end
    picker(wow, "area", "Edit area", effectsY + 72, "primary", areas)
    picker(wow, "Scale", "Text size", effectsY + 102, "inherit", scales)
    picker(wow, "Outline", "Outline", effectsY + 132, "inherit", {
        {"inherit","Inherit"}, {"keep","Keep original"}, {"none","None"}, {"OUTLINE","Outline"}, {"THICKOUTLINE","Thick outline"},
    })
    picker(wow, "Shadow", "Shadow", effectsY + 162, "inherit", {
        {"inherit","Inherit"}, {"keep","Keep original"}, {"off","Off"}, {"on","On"},
    })
    local buttonsY = effectsY + 198
    local reload = UI.primary(panel, "Apply and reload UI", windowWidth - 405, 9, 147, function()
        if not InCombatLockdown() and fonts.Pending(settings) then (C_UI and C_UI.Reload or ReloadUI)() end
    end)
    Options.RefreshFontButton = function()
        local pending = fonts.Pending(settings)
        local combat = InCombatLockdown()
        reload:SetShown(activePage == "appearance" or pending)
        reload:SetEnabled(pending and not combat)
        reload.selection:SetShown(pending and not combat)
        reload:SetAlpha(pending and 1 or .45)
        reload:SetText(pending and (combat and "Reload after combat" or "Apply and reload UI") or "Fonts up to date")
    end
    local reset = Button(wow, "Reset font choices", 14, buttonsY, 185, function()
        if InCombatLockdown() then return end
        settings.fonts = nil
        refresh()
    end)
    refresh = function()
        local prefs, editable = settings.fonts or {}, not InCombatLockdown()
        for key, status in pairs(managed) do
            if editable then owners[key] = fonts.Owner(key) end
            local owner = owners[key]
            status:SetShown(owner ~= nil)
            if owner then status:SetText("Managed by " .. owner) end
            controls[key]:SetShown(not owner)
        end
        if owners[area] then area = "primary" end
        for _, menu in pairs(controls) do menu:Update() menu:SetEnabled(editable) end
        themePicker:SetEnabled(editable)
        share:SetEnabled(editable)
        Dock.Theme.SetSwitch(share, prefs.share ~= false)
        reset:SetEnabled(editable)
        Options.RefreshFontButton()
        rows:SetShown(expanded)
        toggle:SetText(expanded and "Hide component fonts" or "Customise component fonts")
        local y = expanded and 484 or 214
        wow:ClearAllPoints()
        Place(wow, page, 0, y, 436, buttonsY + 30)
        pages.appearance.height = y + buttonsY + 40
    end
    Options.RefreshFonts = refresh
    refresh()
end

local function BuildCenterPage(page, groups)
    Label(page, "Dock theme", 14, 43, 123)
    UI.link(page, "Appearance & fonts", 140, 42, 190, function() SetPage("appearance") end)
    Label(page, "Also applies to windows with ForeverDock styling enabled.", 14, 70, 408)
    Divider(page, 100)
    UI.link(page, "Class controls", 14, 113, 160, function() SetPage("class") end)
    Label(page, "Choose where class abilities appear.", 186, 114, 236)
    local classPage = pages.class.frame
    pages.class.height = 130
    Label(classPage, "Ability bar", 14, 46, 123)
    classControlsMode = CreateFrame("DropdownButton", nil, classPage, "WowStyle1DropdownTemplate")
    Place(classControlsMode, classPage, 140, 45, 270, 22)
    classControlsMode:SetupMenu(function(_, menu)
        local function selected(value) return settings.classControlsMode == value end
        local function choose(value) Dock:SetClassControlsMode(value) end
        menu:CreateRadio("On the dock (automatic)", selected, choose, "auto")
        menu:CreateRadio("Use WoW placement", selected, choose, "native")
    end)
    classControlsHint = Label(classPage, "", 14, 73, 408)
    classControlsHint:SetHeight(42)
    Label(page, "Dock shortcuts", 14, 168, 123)
    Button(page, "Assign keybindings", 140, 167, 190, function()
        if InCombatLockdown() then
            UIErrorsFrame:AddMessage("Assign keybindings after combat.", 1, 0.3, 0.2)
            return
        end
        Options:Close()
        Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID, "ForeverDock")
    end)
    Divider(page, 201)
    AddDockMode(page, 214)
    wholeOpacity = CreateFrame("Frame", nil, page)
    Place(wholeOpacity, page, 0, 249, panelWidth, 51)
    AddAppearanceHeading(wholeOpacity, 0)
    AddAppearanceRow(wholeOpacity, Dock.Appearance.CenterGroup, 23, "Whole dock")

    partOpacity = CreateFrame("Frame", nil, page)
    Place(partOpacity, page, 0, 249, panelWidth, 197)
    Label(partOpacity, "Dock parts", 14, 0, 120, "GameFontNormalSmall")
    AddAppearanceHeading(partOpacity, 0)
    local rows = partOpacity
    local entries = {
        { "portrait", "Player portrait" }, { "playerBars", "Player & class bars" },
        { "upperBackground", "Upper background" }, { "utilities", "Dock buttons" },
        { "actions", "Action buttons" }, { "trayBackground", "Tray background" },
    }
    for i, entry in ipairs(entries) do
        AddAppearanceRow(rows, groups[entry[1]], 23 + (i - 1) * 29, entry[2])
        if i < #entries then rows = AfterAppearance(rows, entry[1]) end
    end
end

function Options:RefreshImmersive()
    if refreshImmersive then refreshImmersive() end
end

local function BuildImmersivePage(page)
    local intro = Label(page, "Hover over the XP strip to reveal the docked action bars. Hover over a hidden panel to bring it back.", 14, 44, 408)
    intro:SetHeight(34)
    local switches = {}
    local y = 83
    for index, option in ipairs({
        { "immersiveMode", "Immersive Mode", false },
        { "immersiveKeepSituational", "Keep situational action bars visible", true,
            "Offensive and Support follow their usual targeting and combat rules." },
        { "immersiveFollowCenterTarget", "Follow Centre dock’s enemy-target rule", true,
            "Show battle rows for a living enemy if Centre dock is set to do so." },
        { "immersivePauseInCombat", "Pause Immersive Mode in combat", true,
            "Use your usual combat layout, then resume Immersive Mode when combat ends." },
        { "immersiveWakeChat", "Show incoming messages in Chat Feed", true },
        { "immersiveHideBuffs", "Hide player buffs until hover", false },
        { "immersiveHideDebuffs", "Hide player debuffs until hover", false },
    }) do
        local key, label, default, help = unpack(option)
        local function Enabled()
            if settings[key] == nil then return default end
            return settings[key] == true
        end
        Label(page, label, 14, y + 2, 285)
        local button = Dock.Theme.ComponentSwitch(page)
        Place(button, page, 310, y, 57, 25)
        button:SetScript("OnClick", function() Dock:SetImmersiveOption(key, not Enabled()) end)
        switches[index] = function() Dock.Theme.SetSwitch(button, Enabled()) end
        if help then
            Label(page, help, 14, y + 25, 408):SetHeight(28)
            y = y + 24
        end
        y = y + 39
    end
    local detail = Label(page, "Chat Feed uses your existing message filters and wake timers while chat is hidden.", 14, y + 4, 408)
    detail:SetHeight(34)
    y = y + 48
    Divider(page, y)
    Label(page, "Minimap and player compass", 14, y + 10, 408, "GameFontNormal")
    Label(page, "The gold needle points where you face. Choose Move, drag the dial, then choose Done. Reset restores automatic placement.", 14, y + 34, 408):SetHeight(38)
    y = y + 79
    local compass = Dock.Heading
    Label(page, "Immersive display", 14, y + 2, 160)
    local display = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(display, page, 176, y, 246, 22)
    display:SetupMenu(function(_, menu)
        local names = {compass="Compass only", map="Minimap only", both="Minimap and compass", none="Neither"}
        for _, mode in ipairs({"compass", "map", "both", "none"}) do
            menu:CreateRadio(names[mode], function(v) return compass:ImmersiveDisplay(settings) == v end,
                function(v)
                    if not Dock:CanEditFloatingOpacity() then return end
                    compass:Edit()
                    settings.immersiveKeepMinimap = v == "map" or v == "both"
                    settings.headingImmersive = v == "compass" or v == "both"
                    refreshImmersive()
                end, mode)
        end
    end)
    y = y + 34
    local function Toggle(label, field, default)
        local function enabled() return settings[field] == true or (settings[field] == nil and default) end
        Label(page, label, 14, y + 2, 160)
        local toggle = Switch(page, 176, y, function()
            settings[field] = not enabled()
            refreshImmersive()
        end)
        switches[#switches+1] = function() Dock.Theme.SetSwitch(toggle, enabled()) end
    end
    local function Position(field)
        local key = field .. "Pos"
        local move = UI.link(page, "Move", 247, y, 80, function()
            if compass:Editing(key) then compass:Edit()
            elseif Dock:CanEditFloatingOpacity() then compass:Edit(settings, key) end
            refreshImmersive()
        end)
        local reset = UI.quiet(page, "Reset", 335, y, 87, function()
            compass:Edit()
            settings[key] = nil
            refreshImmersive()
        end)
        switches[#switches+1] = function()
            move:SetText(compass:Editing(key) and "Done" or "Move")
            move:SetEnabled(Dock:CanEditFloatingOpacity())
            reset:SetEnabled(Dock:CanEditFloatingOpacity())
        end
        y = y + 34
    end
    Label(page, "Immersive compass position", 14, y + 2, 224)
    Position("headingImmersive")
    Toggle("Normal mode", "headingNormal", false)
    Position("headingNormal")
    Toggle("Hide on minimap hover", "headingHideOnHover", true)
    y = y + 34
    Label(page, "Compass size", 14, y + 2, 160)
    local size = UI.Counter(page, 176, y, 120, function(step)
        settings.headingSize = math.max(56, math.min(180, (settings.headingSize or 84) + step))
        refreshImmersive()
    end)
    y = y + 34
    Label(page, "Compass opacity", 14, y + 2, 160)
    local opacity = UI.Counter(page, 176, y, 120, function(step)
        settings.headingOpacity = math.max(0, math.min(100, (settings.headingOpacity or 100) + step))
        refreshImmersive()
    end)
    page:HookScript("OnHide", function() compass:Edit() end)
    refreshImmersive = function()
        display:Update()
        display:SetEnabled(Dock:CanEditFloatingOpacity())
        UI.SetCounter(opacity, settings.headingOpacity or 100, 0, 100, 5, "%")
        UI.SetCounter(size, settings.headingSize or 84, 56, 180, 5, "")
        for _, update in ipairs(switches) do update() end
    end
    return y + 44
end

local partyControls = {}
local function BuildPartyPage(page)
    local compass = Dock.PartyCompass
    Label(page, "Show party tracker", 14, 45, 175)
    partyCompassToggle = Switch(page, 204, 44, function()
        Dock:SetPartyCompassEnabled(settings.partyCompassEnabled == false)
    end)
    Label(page, "Shows up to four badges above health and mana.", 14, 74, 408)
    Divider(page, 103)
    Label(page, "Class-coloured arrows", 14, 119, 180)
    partyArrowColours = Switch(page, 204, 118, function()
        compass:SetClassColours(not compass:GetClassColours())
        Options:Refresh(settings)
    end)
    Label(page, "Maximum name letters", 14, 151, 180)
    partyNameLength = UI.Counter(page, 204, 150, 104, function(step)
        local current = compass:GetNameLetters()
        compass:SetNameLetters(current + step)
        Options:Refresh(settings)
    end)
    Label(page, "Badge size", 14, 183, 180)
    partyBadgeSize = UI.Counter(page, 204, 182, 104, function(step)
        compass:SetSizePercent(compass:GetSizePercent() + step)
        Options:Refresh(settings)
    end)
    Label(page, "Drag one party badge onto another to swap their positions.", 14, 218, 408)
    Divider(page, 248)
    Label(page, "Show badges in", 14, 258, 390, "GameFontNormal")
    for i, item in ipairs({
        { "partyShowParties", "Normal parties" }, { "partyShowDungeons", "Dungeons" },
        { "partyShowRaids", "Raids (my subgroup)" }, { "partyShowBattlegrounds", "Battlegrounds (my group)" },
        { "partyShowStatus", "Show dead / offline status" },
        { "partyHideNoDistance", "Hide without distances" },
    }) do
        local key, y = item[1], 286 + (i - 1) * 30
        Label(page, item[2], 14, y, 188)
        partyControls[key] = Switch(page, 204, y, function()
            settings[key] = settings[key] == false
            compass:RefreshTheme()
            Options:Refresh(settings)
        end)
    end
    Label(page, "WoW can withhold distances in raids, battlegrounds and dungeons. Badges return when at least one distance is available. Turn this off to keep names and status visible.", 14, 470, 408):SetHeight(52)
    Divider(page, 533)
    Label(page, "Blizzard raid frames", 14, 544, 390, "GameFontNormal")
    if not compass:HasRaidBuffs() then
        Label(page, "No tracked individual buffs for this class. Nearby group effects are excluded.", 14, 574, 408):SetHeight(46)
        return 630
    end
    Label(page, "Show my class buffs", 14, 574, 188)
    partyControls.raidBlessings = Switch(page, 204, 574, function()
        settings.raidBlessings = settings.raidBlessings == false
        compass:RefreshTheme()
        Options:Refresh(settings)
    end)
    Label(page, "Your buffs appear at bottom right, one position per type. Empty slots mean no visible cast from you. WoW may restrict buff data. Works with the tracker off.", 14, 605, 408):SetHeight(52)
    return 666
end

function Options:BuildPetControls(page)
    local rows = {}
    local y = 45
    local function AddGroup(title, key, layoutKey)
        Label(page, title, 14, y, 215, "GameFontNormal")
        local reset = UI.quiet(page, "Reset placement", 256, y - 2, 140, function()
            Dock:SetCompanionPlacement(key, "reset")
        end)
        y = y + 32
        for _, entry in ipairs({ {"Scale", "Size"}, {"X", "Horizontal offset"}, {"Y", "Vertical offset"} }) do
            local field = entry[1]
            Label(page, entry[2], 14, y + 1, 174)
            local function Bounds()
                local rect = currentLayout and currentLayout[layoutKey]
                if not rect then return 0, 0, 0 end
                if field == "Scale" then return rect.percent, 50, 200 end
                local axis = rect["offset" .. field]
                return axis.current, axis.minimum, axis.maximum
            end
            local counter = UI.Counter(page, 195, y, 115, function(direction)
                local value, low, high = Bounds()
                Dock:SetCompanionPlacement(key, field, math.max(low, math.min(high, value + direction)))
            end)
            rows[#rows + 1] = function()
                local editable = Dock:CanEditFloatingOpacity() and
                    (key ~= "petCommands" or settings.classControlsMode ~= "native")
                local value, low, high = Bounds()
                UI.SetCounter(counter, value, low, high, field == "Scale" and 5 or 10, field == "Scale" and "%" or "signed", editable)
                reset:SetEnabled(editable)
            end
            y = y + 27
        end
        y = y + 12
    end
    AddGroup("Pet portrait and bars", "hunterPet", "hunterPet")
    Divider(page, y)
    y = y + 13
    AddGroup("Pet command bar", "petCommands", "wideClassControls")
    Label(page, "Positive offsets move right or up. Shift-click to move 10 at a time.", 14, y, 408)
    local placementHint = Label(page, "", 14, y + 28, 408)
    placementHint:SetHeight(34)
    local hint = Label(page, "Choose On the dock above to move the command bar here.", 14, y + 65, 400)
    hint:SetHeight(38)
    self.RefreshPetControls = function()
        for _, refresh in ipairs(rows) do refresh() end
        local pet = currentLayout and currentLayout.hunterPet
        local commands = currentLayout and currentLayout.wideClassControls
        local blocked = settings.partyCompassEnabled ~= false and
            ((pet and pet.overlapsPartyMarkers) or (commands and commands.overlapsPartyMarkers
                and settings.classControlsMode ~= "native"))
        placementHint:SetText(blocked and "Party tracker is on. This position is reserved, so the pet controls sit above the markers." or "")
        hint:SetShown(settings.classControlsMode == "native")
    end
    return y + 108
end

local function BuildMeterPage(page, groups)
    Label(page, "Meter display", 14, 43, 146)
    Label(page, "Keep WoW’s damage meter enabled for data collection.", 14, 73, 425)
    Divider(page, 107)
    AddAppearanceHeading(page, 122)
    AddAppearanceRow(page, groups.meter, 147)
    local owner = page
    page = AfterAppearance(page, "meter")
    Divider(page, 200)
    local meter = Dock.MeterSizing
    local draft, toolbar, preview
    local defaults = {width=300, height=200, scale=100, x=12, y=-150, names=12, values=12,
        title=13, row=20, gap=2, background=82, bars=78, tint=95, auto=true, icons=true,
        rank=true, classes=true, border=true, percent=true, short=true, nameWidth=100}
    Label(page, "ForeverDock layout", 14, 210, 200, "GameFontNormal")
    Label(page, "After combat, hover for spells or click a player to pin their details.", 14, 239, 424)
    Label(page, "Gear opens settings and reset. Edit moves and resizes the meter.", 14, 262, 424)
    local function allowed()
        return Dock:CanEditFloatingOpacity() and Dock.Layout.Managed(settings, "meter")
    end
    local function finish(save)
        if save and allowed() then
            draft.enabled = true
            settings.meterDisplay = draft
        end
        meter:Discard()
        draft = nil
        if save and allowed() then Dock.WindowSkins:RefreshMeterDisplay() end
        panel:Show()
    end
    local function buildEditor()
        toolbar = CreateFrame("Frame", nil, Dock.Canvas)
        meter.toolbar = toolbar
        toolbar:SetFrameStrata("DIALOG")
        toolbar:SetSize(398, 480)
        toolbar:SetPoint("RIGHT", Dock.Canvas, "RIGHT", -16, 0)
        toolbar:SetClampedToScreen(true)
        toolbar:SetMovable(true)
        toolbar:EnableMouse(true)
        toolbar:RegisterForDrag("LeftButton")
        toolbar:SetScript("OnDragStart", function(self) self:StartMoving() end)
        toolbar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        Dock.Theme.PaintPanel(toolbar)
        Label(toolbar, "Damage meter   /   Sample data", 14, 10, 360, "GameFontNormal")
        Label(toolbar, "Drag either panel. Scroll the sample to see more rows.", 14, 34, 370)
        local counters, switches = {}, {}
        local function refresh()
            draft.header = draft.title+8
            draft.row = math.max(draft.row, draft.names+2, draft.values+2)
            preview = meter:Preview(draft)
            for key, c in pairs(counters) do
                UI.SetCounter(c, draft[key], c.min, c.max, c.jump, c.unit, true)
            end
            for key, b in pairs(switches) do Dock.Theme.SetSwitch(b, draft[key] == true) end
        end
        for i, preset in ipairs({{"Compact",220,14,10,1}, {"Standard",300,20,12,2}, {"Detailed",400,26,14,3}}) do
            Button(toolbar, preset[1], 14+(i-1)*126, 60, 118, function()
                draft.width, draft.row, draft.names, draft.values, draft.gap = preset[2],preset[3],preset[4],preset[4],preset[5]
                draft.icons, draft.percent = i ~= 1, i ~= 1
                draft.title, draft.scale, draft.height = preset[4]+1, 100, i == 1 and 130 or i == 2 and 200 or 300
                refresh()
            end)
        end
        for i, field in ipairs({
            {"width","Width",160,700}, {"height","Max height",80,600}, {"scale","Scale",50,150,"%"},
            {"title","Header text",9,22}, {"names","Names",8,22}, {"values","Values",8,22},
            {"row","Row height",10,40}, {"gap","Row gap",0,12}, {"background","Backdrop",0,100,"%"},
            {"bars","Bar opacity",0,100,"%"}, {"tint","Header fill",0,100,"%"}, {"nameWidth","Name width",20,100,"%"},
        }) do
            local key, x, y = field[1], 14+((i-1)%2)*191, 94+math.floor((i-1)/2)*27
            Label(toolbar, field[2], x,y,84)
            local c = UI.Counter(toolbar,x+84,y,96,function(step)
                draft[key] = math.max(field[3],math.min(field[4],draft[key]+step))
                refresh()
            end)
            c.min,c.max,c.unit,c.jump = field[3],field[4],field[5],field[4] >= 100 and 10 or 2
            counters[key] = c
        end
        for i, field in ipairs({{"auto","Fit rows"},{"icons","Class icons"},{"rank","Rank"},
            {"classes","Class colours"},{"border","Outline"},{"percent","Percentages"},{"short","Short values"},{"rate","DPS / HPS"}}) do
            local key, x, y = field[1],14+((i-1)%2)*191,256+math.floor((i-1)/2)*28
            Label(toolbar,field[2],x,y,114)
            switches[key] = Switch(toolbar,x+122,y,function()
                draft[key] = not draft[key]
                refresh()
            end)
        end
        Label(toolbar,"Choose the statistic and fight on the sample.",14,398,370)
        Label(toolbar,"WoW formats restricted totals. Percentages may be hidden.",14,416,370)
        Button(toolbar,"Reset",14,442,98,function() draft = Dock.CopyPreferences(defaults) refresh() end)
        Button(toolbar,"Cancel",124,442,98,function() finish(false) end)
        UI.primary(toolbar,"Save and show",234,442,150,function() finish(true) end)
        toolbar.refresh = refresh
        toolbar:RegisterEvent("PLAYER_REGEN_DISABLED")
        toolbar:SetScript("OnEvent",function(self) if self:IsShown() then meter:Discard() end end)
    end
    function Options.OpenMeterEditor()
        if not allowed() then return end
        SetPage("meter")
        draft = Dock.CopyPreferences(settings.meterDisplay or defaults)
        panel:Hide()
        if not toolbar then buildEditor() end
        toolbar.refresh()
        toolbar:Show()
        toolbar:SetFrameLevel(preview:GetFrameLevel()+10)
        preview:EnableMouse(true)
        preview:SetMovable(true)
        preview:RegisterForDrag("LeftButton")
        preview:SetScript("OnDragStart",function(self) self:StartMoving() end)
        preview:SetScript("OnDragStop",function(self)
            self:StopMovingOrSizing()
            draft.x = self:GetLeft()*draft.scale/100 - Dock.Canvas:GetLeft()
            draft.y = self:GetTop()*draft.scale/100 - Dock.Canvas:GetTop()
            toolbar.refresh()
        end)
    end
    local edit = UI.primary(page, "Edit meter layout", 14, 300, 194, Options.OpenMeterEditor)
    local native, custom
    local function refreshPage()
        local p = settings and settings.meterDisplay
        local selected = p and p.enabled or false
        edit:SetEnabled(allowed())
        native:SetEnabled(allowed())
        custom:SetEnabled(allowed())
        native.selection:SetShown(not selected)
        custom.selection:SetShown(selected)
    end
    local function choose(enabled)
        if not allowed() then return end
        settings.meterDisplay = settings.meterDisplay or Dock.CopyPreferences(defaults)
        settings.meterDisplay.enabled = enabled
        Dock.WindowSkins:RefreshMeterDisplay()
        refreshPage()
    end
    native = Button(owner, "WoW original", 144,42,135,function() choose(false) end,"tab")
    custom = Button(owner, "ForeverDock", 285,42,135,function() choose(true) end,"tab")
    Options.RefreshMeterPage = refreshPage
    owner:HookScript("OnShow", refreshPage)
    owner:RegisterEvent("PLAYER_REGEN_ENABLED")
    owner:RegisterEvent("PLAYER_REGEN_DISABLED")
    owner:SetScript("OnEvent",function(self) if self:IsVisible() then refreshPage() end end)
    return 350
end

local function BuildTooltipPage(page)
    Label(page, "Use dock theme", 14, 43, 146)
    UI.AddSkinToggle(page, "tooltips", 164, 42)
    Label(page, "Opacity", 14, 75, 146)
    local tooltip = Dock.Tooltip
    tooltipOpacity = UI.Counter(page, 164, 74, 110, function(step)
        tooltip:SetOpacity(tooltip:GetOpacity() + step)
        Options:Refresh(settings)
    end)
    return 112
end

local function BuildMinimapPage(page, groups)
    Label(page, "Style minimap and header", 14, 43, 146)
    UI.AddSkinToggle(page, "minimap", 164, 42)
    Label(page, "Add-on shortcuts", 14, 70, 180, "GameFontNormal")
    minimapHint = Label(page, "", 14, 89, 408)
    Divider(page, 118)
    AddAppearanceHeading(page, 130)
    AddAppearanceRow(page, groups.minimap, 156)
    local owner = page
    page = AfterAppearance(page, "minimap")
    Divider(page, 209)
    local sizingY = 220
    Label(page, "Map size and position", 14, sizingY, 180, "GameFontNormal")
    Label(page, "Shift-click + or − for a larger step.", 197, sizingY, 225)
    Label(page, "Header", 14, sizingY + 4 * 26, 180, "GameFontNormal")
    Label(page, "Width is relative to the map.", 197, sizingY + 4 * 26, 225)
    for i, field in ipairs(Dock.MinimapLayout.Fields) do
        local key = field[1]
        local y = sizingY + i * 26 + (i > 3 and 26 or 0)
        Label(page, field[2], 14, y, 170)
        minimapCounters[key] = UI.Counter(page, 192, y, 148, function(delta)
            Dock.MinimapLayout:SetValue(key, settings.minimapLayout[key] + delta)
            Options:RefreshTheme()
        end)
    end
    local placementY = sizingY + 52 + #Dock.MinimapLayout.Fields * 26
    Label(page, "Header placement", 14, placementY, 160)
    headerSide = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(headerSide, page, 192, placementY, 148, 22)
    headerSide:SetupMenu(function(_, menu)
        for _, below in ipairs({ false, true }) do
            menu:CreateRadio(below and "Below map" or "Above map", function()
                return settings.minimapLayout.below == below
            end, function()
                Dock.MinimapLayout:SetValue("below", below)
                Options:RefreshTheme()
            end)
        end
    end)
    moveMap = Button(page, "", 14, placementY + 32, 158, function()
        Dock.MinimapLayout:SetMoving(not Dock.MinimapLayout:IsMoving())
        Options:RefreshTheme()
    end)
    UI.quiet(page, "Reset position", 192, placementY + 32, 148, function()
        Dock.MinimapLayout:SetMoving(false)
        for _, key in ipairs({"right", "top"}) do Dock.MinimapLayout:SetValue(key, defaultLayout.minimapLayout[key]) end
        Options:RefreshTheme()
    end)
    pages.minimap.scroll:HookScript("OnHide", function() Dock.MinimapLayout:SetMoving(false) end)
    owner:HookScript("OnShow", function() Options:RefreshTheme() end)
    return placementY + 66
end

local function MakeSection(page, title, height, headerHeight)
    local section = CreateFrame("Frame", nil, page)
    section:SetWidth(panelWidth)
    Divider(section, 0)
    if title then Label(section, title, 14, 7, 312, "GameFontNormalSmall") end
    local details = CreateFrame("Frame", nil, section)
    Place(details, section, 0, headerHeight or 34, panelWidth, height)
    details:Hide()
    return section, details
end

local function AddChatSection(page, title, height)
    local section, details = MakeSection(page, nil, height)
    local toggle = UI.disclosure(section, title, 14, 3, 408, function()
        CloseOpacityRules()
        details:SetShown(not details:IsShown())
        Options:Refresh(settings)
    end)
    toggle:SetHeight(28)
    chatSections[#chatSections + 1] = { details = details, toggle = toggle }
    details:SetShown(#chatSections == 1)
    return details
end

local function PositionChatSections(native)
    local available = Dock.Chat:CanUseCompactChat()
    local mode = available and Dock.Chat:GetIdleMode() or "full"
    local compact, feed = mode == "compact", mode == "expanded"
    local preview = compact or feed
    local incoming = Dock.Chat:NotificationsEnabled()
    local timed = Dock.Chat:GetExpandedLifetime() == "timed"

    chatModeIntro:SetShown(available)
    chatSections[1].hint:SetShown(not available)
    compactDetails:SetShown(preview)
    compactDetails:SetHeight(compact and 35 or 28)
    compactHoverOptions:SetShown(compact)
    chatFeedHint:SetShown(feed)
    incomingHint:SetText(compact and "Matching messages can open a temporary feed."
        or feed and "Matching messages can appear in Chat Feed."
        or "Matching messages can change chat opacity.")
    incomingDetails:SetShown(incoming)
    incomingDetails:SetHeight(preview and 158 or 77)
    compactPreviewOptions:SetShown(preview and incoming)

    messageTiming:SetShown(incoming or feed)
    expandedLifetime:SetShown(feed)
    expandedTiming:SetShown(timed)
    alertTiming:SetShown(incoming)
    alertDurationLabel:SetText(compact and "Preview & alert duration" or "Alert duration")
    alertTimingHint:SetText(compact and "Sets the time for temporary previews and opacity alerts."
        or "Sets the time for opacity alerts.")
    local alertY = feed and (timed and 85 or 57) or 28
    local overridesHeight = timingDetails:IsShown() and timingDetails:GetHeight() or 0
    alertTiming:ClearAllPoints()
    Place(alertTiming, messageTiming, 0, alertY, panelWidth, 51 + overridesHeight)
    local timingHeight = alertY + (incoming and 52 + overridesHeight or 0)

    local intro = available and chatModeIntro:GetHeight() or 32
    local idle = compactDetails:GetParent()
    idle:ClearAllPoints()
    Place(idle, idle:GetParent(), 0, intro, panelWidth, 34)
    chatSections[1].details:SetHeight(intro + 34 + (preview and compactDetails:GetHeight() or 0))
    chatSections[2].details:SetHeight(incomingHeaderHeight + (incoming and incomingDetails:GetHeight() or 0))
    chatSections[3].details:SetHeight((incoming or feed) and timingHeight or 42)
    chatSections[3].hint:SetShown(not incoming and not feed)
    chatProviderHint:SetShown(not native)
    chatNativeFormat:SetShown(native)
    chatFormatHint:SetShown(not native)
    chatNativeFormat:GetParent():SetHeight(native and 186 or 104)
    local buttons = appearanceRows.chatControls.frame
    local hasButtons = Dock.Chat:HasDockedControls()
    buttons:SetShown(hasButtons)
    if editingAppearance == "chatControls" and not hasButtons then CloseOpacityRules() end
    local y = 42
    for _, section in ipairs(chatSections) do
        section.toggle:SetExpanded(section.details:IsShown())
        local header = section.details:GetParent()
        local height = 34 + (section.details:IsShown() and section.details:GetHeight() + 7 or 0)
        header:ClearAllPoints()
        Place(header, header:GetParent(), 0, y, panelWidth, height)
        y = y + height
    end
    return y + 6
end

function Options.BuildChatAppearance(root, groups, incomingToggle)
    local function RuleOpacity(parent, condition, x, y)
        return UI.Counter(parent, x, y, 78, function(step)
            local rule = FindRule(settings.appearance.chat, condition)
            if rule then Dock:SetOpacityRule("chat", condition, rule.opacity + step) end
        end)
    end
    local text = AddChatSection(root, "Text and formatting", 186)
    local style = AddChatSection(root, "Appearance and layout", 1)
    local page = style
    Divider(page, 0)
    Label(page, "Chat opacity", 14, 6, 240, "GameFontNormalSmall")
    AddAppearanceRow(page, groups.chat, 32, "Base opacity")
    local row = appearanceRows.chat
    local controls = row.frame
    controls:SetHeight(104)
    Label(controls, "Hover opacity", 14, 28, 123)
    chatConditions.hover = { toggle = Switch(controls, 140, 27, function()
        Dock:SetOpacityRuleEnabled("chat", "hover", not Dock.Appearance:HasOpacityRule("chat", "hover"))
    end), opacity = RuleOpacity(controls, "hover", 246, 27) }
    Label(controls, "Incoming message opacity", 14, 55, 220)
    chatConditions.messages = { toggle = incomingToggle, opacity = RuleOpacity(controls, "messages", 246, 54) }
    Label(controls, "Rule priority", 14, 82, 123)
    chatPriority = Label(controls, "", 140, 82, 198)
    row.rules:ClearAllPoints()
    Place(row.rules, controls, 344, 81, 78, 22)

    page = AfterAppearance(page, "chat")
    AddAppearanceRow(page, groups.chatControls, 145, "Chat button opacity")
    chatProviderHint = Label(page, "Chattynator controls its own background transparency.", 14, 145, 408)
    page = AfterAppearance(page, "chatControls")

    Label(text, "Message text size", 14, 1, 123)
    chatFontSize = UI.Counter(text, 140, 0, 110, function(step) Dock.Chat:AdjustMessageFontSize(step) end)
    Label(text, "Keep older chat lines visible", 14, 28, 190)
    keepMessagesVisible = Switch(text, 211, 27, function()
        Dock.Chat:SetKeepMessagesVisible(not Dock.Chat:GetKeepMessagesVisible())
    end)
    Label(text, "Older lines stay in the window. Window opacity still applies.", 14, 51, 408)
    chatFormatHint = Label(text, "Chattynator controls channel labels and sender names.", 14, 78, 408)
    chatNativeFormat = CreateFrame("Frame", nil, text)
    Place(chatNativeFormat, text, 0, 77, panelWidth, 109)
    Label(chatNativeFormat, "Short labels in Chat Feed", 14, 1, 190)
    compactChannelLabels = Switch(chatNativeFormat, 211, 0, function()
        Dock.Chat:SetCompactChannelLabelsEnabled(not Dock.Chat:CompactChannelLabelsEnabled())
    end)
    Label(chatNativeFormat, "Short labels in Full Chat", 14, 28, 190)
    chatNativeFormat.fullLabels = Switch(chatNativeFormat, 211, 27, function()
        Dock.Chat:SetFullChatShortLabelsEnabled(not Dock.Chat:FullChatShortLabelsEnabled())
    end)
    Label(chatNativeFormat, "Show sender level", 14, 55, 190)
    playerLevels = Switch(chatNativeFormat, 211, 54, function()
        Dock.Chat:SetPlayerLevelsEnabled(not Dock.Chat:PlayerLevelsEnabled())
    end)
    Label(chatNativeFormat, "Colour names by class", 14, 82, 190)
    classColours = Switch(chatNativeFormat, 211, 81, function()
        Dock.Chat:SetClassColoursEnabled(not Dock.Chat:ClassColoursEnabled())
    end)

    local layout = CreateFrame("Frame", nil, page)
    Place(layout, page, 0, 177, panelWidth, 1)
    Label(layout, "Theme window and tabs", 14, 1, 147)
    UI.AddSkinToggle(layout, "chat", 164, 0)
    Label(layout, "Panel height", 14, 28, 123)
    chatHeight = UI.Counter(layout, 140, 27, 110, function(step) Dock:AdjustChatHeight(step) end)
    local y = 54
    for _, field in ipairs(Dock.Chat.GeometryFields) do
        local key = field.key
        Label(layout, field.label, 14, y + 1, 123)
        chatGeometryRows[key] = UI.Counter(layout, 140, y, 110, function(step) Dock:AdjustChatGeometry(key, step) end)
        y = y + 26
    end
    resetChatGeometry = UI.quiet(layout, "Reset spacing", 14, y, 120, function() Dock:ResetChatGeometry() end)
    layout:SetHeight(y + 29)
    style:SetHeight(177 + y + 29)
end

local function BuildChatPage(page, groups)
    local root = page
    page = AddChatSection(root, "Chat mode", 1)
    chatSections[1].hint = Label(page, "Compact and Chat Feed require WoW’s built-in chat window.", 14, 0, 408)
    chatModeIntro = CreateFrame("Frame", nil, page)
    Place(chatModeIntro, page, 0, 0, panelWidth, 102)
    Label(chatModeIntro, "Compact", 14, 0, 80, "GameFontNormalSmall")
    Label(chatModeIntro, "A small info panel with unread counts and player status.", 96, 0, 326)
    Label(chatModeIntro, "Incoming messages can appear briefly in Chat Feed.", 96, 18, 326)
    Label(chatModeIntro, "Hover over the panel or press Enter for Full Chat.", 96, 36, 326)
    Label(chatModeIntro, "Chat Feed", 14, 58, 80, "GameFontNormalSmall")
    Label(chatModeIntro, "Shows messages from chosen sources together.", 96, 58, 326)
    Label(chatModeIntro, "Full Chat", 14, 76, 80, "GameFontNormalSmall")
    Label(chatModeIntro, "WoW tabs, chat history, and input.", 96, 76, 326)

    local idleSection
    idleSection, compactDetails = MakeSection(page, "Default chat mode", 54)
    chatIdleMode = CreateFrame("DropdownButton", nil, idleSection, "WowStyle1DropdownTemplate")
    Place(chatIdleMode, idleSection, 246, 5, 176, 22)
    chatIdleMode:SetupMenu(function(_, menu)
        local function selected(mode)
            return mode == (Dock.Chat:CanUseCompactChat() and Dock.Chat:GetIdleMode() or "full")
        end
        local function choose(mode) Dock.Chat:SetIdleMode(mode) end
        menu:CreateRadio("Compact", selected, choose, "compact")
        menu:CreateRadio("Chat Feed", selected, choose, "expanded")
        menu:CreateRadio("Full Chat", selected, choose, "full")
    end)
    compactHoverOptions = CreateFrame("Frame", nil, compactDetails)
    Place(compactHoverOptions, compactDetails, 0, 0, panelWidth, 29)
    Label(compactHoverOptions, "Keep Full Chat after hover", 14, 1, 210)
    compactChatHold = UI.Counter(compactHoverOptions, 246, 0, 110, function(step)
        Dock.Chat:SetCompactFullHold(Dock.Chat:GetCompactFullHold() + step)
    end)
    chatFeedHint = Label(compactDetails, "Press Enter to open Full Chat and type.", 14, 1, 408)

    page = AddChatSection(root, "Incoming messages", 1)
    local incomingSection
    incomingSection, incomingDetails = MakeSection(page, "Enable incoming alerts", 158, incomingHeaderHeight)
    Place(incomingSection, page, 0, 0, panelWidth, incomingHeaderHeight)
    local incomingToggle = Switch(incomingSection, 344, 6, function()
        Dock:SetOpacityRuleEnabled("chat", "messages", not Dock.Chat:NotificationsEnabled())
    end)
    incomingHint = Label(incomingSection, "", 14, 28, 408)
    Label(incomingDetails, "Chat tabs", 14, 1, 123)
    notificationTabs = ChatTabDropdown(incomingDetails, 0, 282, "Choose chat tabs",
        Dock.Chat.GetNotificationTabs, Dock.Chat.SetTabNotifications)
    Label(incomingDetails, "Message types", 14, 28, 123)
    wakeSources = CreateFrame("DropdownButton", nil, incomingDetails, "WowStyle1DropdownTemplate")
    Place(wakeSources, incomingDetails, 140, 27, 282, 22)
    wakeSources:SetDefaultText("Choose message types")
    wakeSources:SetSelectionText(function()
        local count, first = 0, nil
        for _, source in ipairs(Dock.Chat.WakeSources) do
            if Dock.Chat:WakeSourceEnabled(source[1]) then
                count = count + 1
                first = first or source[4]
            end
        end
        if count == 0 then return "No types" end
        return count == 1 and first or ("%s +%d"):format(first, count - 1)
    end)
    wakeSources:SetupMenu(function(_, description)
        local function checked(key) return Dock.Chat:WakeSourceEnabled(key) end
        local function toggle(key) Dock.Chat:SetWakeSource(key, not checked(key)) end
        for _, source in ipairs(Dock.Chat.WakeSources) do
            description:CreateCheckbox(source[2], checked, toggle, source[1])
        end
    end)
    Label(incomingDetails, "Match both filters. Combat Log uses its tab alone.", 14, 51, 408)

    compactPreviewOptions = CreateFrame("Frame", nil, incomingDetails)
    local preview = compactPreviewOptions
    Place(preview, incomingDetails, 0, 76, panelWidth, 81)
    Label(preview, "Show in feed", 14, 1, 125)
    compactChatSources = ChatTabDropdown(preview, 0, 282, "Choose feed sources",
        Dock.Chat.GetCompactFeedSources, Dock.Chat.SetCompactFeedSourceEnabled, true)
    previewSummary = Label(preview, "", 14, 25, 408)
    Label(preview, "Feed text size", 14, 52, 123)
    compactFeedSize = UI.Counter(preview, 140, 51, 110, function(step)
        local size = Dock.Chat:GetCompactFeedFontSize()
        if size then Dock.Chat:SetCompactFeedFontSize(size + step) end
    end)
    compactFeedMatch = Button(preview, "Match chat", 259, 51, 95, function()
        Dock.Chat:SetCompactFeedFontSize(nil)
    end)

    page = AddChatSection(root, "Message timing", 1)
    chatSections[3].hint = Label(page, "Enable incoming alerts or select Chat Feed to adjust timing.", 14, 0, 408)
    messageTiming = CreateFrame("Frame", nil, page)
    messageTiming:SetAllPoints(page)
    Divider(messageTiming, 0)
    Label(messageTiming, "Duration and fading", 14, 6, 240, "GameFontNormalSmall")
    expandedLifetime = CreateFrame("Frame", nil, messageTiming)
    Place(expandedLifetime, messageTiming, 0, 28, panelWidth, 52)
    Label(expandedLifetime, "Feed message lifetime", 14, 1, 220)
    expandedRetention = CreateFrame("DropdownButton", nil, expandedLifetime, "WowStyle1DropdownTemplate")
    Place(expandedRetention, expandedLifetime, 246, 0, 176, 22)
    expandedRetention:SetupMenu(function(_, menu)
        local function selected(retention) return Dock.Chat:GetExpandedLifetime() == retention end
        local function choose(retention) Dock.Chat:SetExpandedLifetime(retention) end
        menu:CreateRadio("Keep visible", selected, choose, "keep")
        menu:CreateRadio("Timed", selected, choose, "timed")
    end)
    expandedTiming = CreateFrame("Frame", nil, expandedLifetime)
    Place(expandedTiming, expandedLifetime, 0, 28, panelWidth, 24)
    Label(expandedTiming, "Feed time before fading", 14, 1, 220)
    expandedHold = UI.Counter(expandedTiming, 246, 0, 110, function(step)
        local retention, seconds = Dock.Chat:GetExpandedLifetime()
        Dock.Chat:SetExpandedLifetime(retention, seconds + step)
    end)

    alertTiming = CreateFrame("Frame", nil, messageTiming)
    alertDurationLabel = Label(alertTiming, "", 14, 1, 186)
    notificationHold = UI.Counter(alertTiming, 205, 0, 94, function(step)
        Dock.Chat:SetNotificationHold(Dock.Chat:GetNotificationHold() + step)
    end)
    timingDetails = CreateFrame("Frame", nil, alertTiming)
    Place(timingDetails, alertTiming, 0, 50, panelWidth, 29 + 26 * #Dock.Chat.WakeSources)
    timingDetails:Hide()
    timingToggle = UI.disclosure(alertTiming, "", 309, 0, 113, function()
        timingDetails:SetShown(not timingDetails:IsShown())
        Options:Refresh(settings)
    end)
    alertTimingHint = Label(alertTiming, "", 14, 25, 408)
    Label(timingDetails, "Override the default time for individual message types.", 14, 1, 408)
    for index, source in ipairs(Dock.Chat.WakeSources) do
        local key, y = source[1], 26 * index
        Label(timingDetails, key == "combat" and "Combat messages and Combat Log" or source[2], 14, y + 1, 205)
        local counter = UI.Counter(timingDetails, 223, y, 92, function(step)
            Dock.Chat:SetNotificationHold(Dock.Chat:GetNotificationHold(key) + step, key)
        end)
        local reset = Button(timingDetails, "", 323, y, 99, function()
            Dock.Chat:SetNotificationHold(nil, key)
        end)
        timingRows[key] = {counter = counter, reset = reset}
    end

    Options.BuildChatAppearance(root, groups, incomingToggle)
    return PositionChatSections(Dock.Chat:IsNativeChat())
end

local function AddQuestRoute(page, kind, y)
    local routes = Dock.QuestRoutes
    Label(page, kind == "tracker" and "Tracker provider" or "Quest Log button", 14, y, 125)
    local dropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(dropdown, page, 146, y, 260, 22)
    local edit = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    Place(edit, page, 22, y + 32, 296, 21)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(255)
    local hint = Label(page, "", 14, y + 29, 408)
    local autoHint = Label(page, kind == "tracker" and "Auto-detect prefers a supported add-on tracker, then WoW."
        or "Auto-detect checks for a supported add-on set up to replace L.", 14, y + 49, 408)
    local commandHelp = Label(page, "This button runs one slash command outside combat.", 14, y + 55, 408)
    local function Save()
        local text = edit:GetText():match("^%s*(.-)%s*$")
        if not routes.ValidCommand(text) then
            routes.Message("Enter one slash command, for example /questie journey.")
            return
        end
        routes.Preference(kind).command = text
        edit:ClearFocus()
    end
    local save = UI.primary(page, "Save", 333, y + 31, 72, Save)
    edit:SetScript("OnEnterPressed", Save)
    edit:SetScript("OnEscapePressed", function()
        edit:SetText(routes.Preference(kind).command)
        edit:ClearFocus()
    end)
    local function Update()
        local pref = routes.Preference(kind)
        dropdown:SetEnabled(Dock:CanEditFloatingOpacity())
        dropdown:SetDefaultText(routes.labels[pref.mode])
        dropdown:Update()
        local custom = pref.mode == "custom"
        edit:SetShown(custom)
        save:SetShown(custom)
        commandHelp:SetShown(custom)
        hint:SetShown(not custom)
        hint:SetHeight(20)
        autoHint:SetShown(pref.mode == "auto")
        if custom then
            if not edit:HasFocus() then edit:SetText(pref.command) end
        else
            local resolve = kind == "tracker" and routes.Tracker or routes.Journal
            local id, target, _, note = resolve()
            if note then
                autoHint:Hide()
                hint:SetHeight(38)
                hint:SetText(note)
            elseif id == "polestar" then
                hint:SetText("Shows or hides Polestar’s guide window outside combat.")
            elseif not target and id ~= "native" then
                hint:SetText(routes.labels[id] .. " is unavailable.")
            elseif not target and kind == "tracker" then
                hint:SetText("Loads WoW’s tracker when clicked.")
            else
                hint:SetText("Opens " .. (id == "native" and (kind == "tracker" and "WoW’s tracker" or "WoW’s quest log")
                    or routes.labels[id]) .. ".")
            end
        end
    end
    dropdown:SetupMenu(function(_, menu)
        for _, id in ipairs(routes.choices[kind]) do
            menu:CreateRadio(routes.labels[id], function() return routes.Preference(kind).mode == id end, function()
                Dock:SetQuestRouteMode(kind, id)
                Update()
            end)
        end
    end)
    questControls[kind] = Update
    page:HookScript("OnShow", Update)
end

local function BuildTrackerPage(page, groups)
    Label(page, "The dock panel shows your current quest, gold and bag space.", 14, 39, 408)
    AddAppearanceHeading(page, 63)
    AddAppearanceRow(page, groups.right, 84, "Dock tracker panel")
    page = AfterAppearance(page, "right")
    Label(page, "To hide in combat, add an In combat rule at 0%.", 14, 109, 408)
    Divider(page, 132)
    Label(page, "Dock panel position", 14, 139, 408, "GameFontNormalSmall")
    Label(page, "Swap tracker and tooltip areas. Offsets start at the default position.", 14, 160, 408)
    Label(page, "Placement", 14, 188, 123)
    local placement = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(placement, page, 140, 187, 260, 22)
    local function AtEdge(value) return (settings.trackerAtScreenEdge == true) == value end
    local function SetPlacement(value) Dock:SetTrackerAtScreenEdge(value) end
    placement:SetupMenu(function(_, menu)
        menu:CreateRadio("Tracker beside dock", AtEdge, SetPlacement, false)
        menu:CreateRadio("Tracker at screen edge", AtEdge, SetPlacement, true)
    end)
    local positionRows = {}
    for index, axis in ipairs({ "x", "y" }) do
        local y = 213 + (index - 1) * 26
        Label(page, axis == "x" and "Horizontal offset" or "Vertical offset", 14, y + 1, 123)
        positionRows[axis] = UI.Counter(page, 140, y, 130, function(step)
            Dock:AdjustTrackerPosition(axis, step)
        end)
    end
    local resetPosition = UI.quiet(page, "Reset offsets", 282, 239, 140, function() Dock:ResetTrackerPosition() end)
    questControls.position = function()
        placement:Update()
        local offsets = currentLayout and currentLayout.trackerOffsets
        if not offsets then return end
        local bases = { x = defaultLayout.trackerXOffset, y = defaultLayout.trackerYOffset }
        for axis, row in pairs(positionRows) do
            local bound = offsets[axis]
            UI.SetRelative(row, bound.current, bases[axis], bound.minimum, bound.maximum)
        end
        resetPosition:SetEnabled((settings.trackerXOffset or 0) ~= bases.x or (settings.trackerYOffset or 0) ~= bases.y)
    end
    Divider(page, 272)
    Label(page, "Button destinations", 14, 281, 408, "GameFontNormalSmall")
    UI.link(page, "Objective tracker settings", 146, 309, 260, function() SetPage("objective") end)
    Label(page, "Tracker button", 14, 310, 125)
    AddQuestRoute(page, "journal", 343)
    return 431
end

function Options:RefreshObjectiveTracker()
    if panel and activePage == "objective" and questControls.objectiveAppearance then
        questControls.tracker()
        questControls.objectiveAppearance()
    end
end

local function BuildObjectivePage(page)
    Label(page, "Style WoW’s quest list and choose what the dock’s Tracker button opens.", 14, 40, 408)
    AddQuestRoute(page, "tracker", 65)
    Divider(page, 140)
    Label(page, "Quest right-click command", 14, 150, 388)
    local routes = Dock.QuestRoutes
    local questCommand = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    Place(questCommand, page, 22, 174, 296, 21)
    questCommand:SetAutoFocus(false)
    questCommand:SetMaxLetters(255)
    local function RestoreQuestCommand()
        questCommand:SetText(routes.Preference("tracker").questCommand)
        questCommand:ClearFocus()
    end
    local function SaveQuestCommand()
        local text = questCommand:GetText():match("^%s*(.-)%s*$")
        if not routes.ValidCommand(text) then
            routes.Message("Enter one add-on slash command or leave the field blank.")
            return
        end
        routes.Preference("tracker").questCommand = text
        RestoreQuestCommand()
    end
    UI.primary(page, "Save", 333, 173, 72, SaveQuestCommand)
    questCommand:SetScript("OnEnterPressed", SaveQuestCommand)
    questCommand:SetScript("OnEscapePressed", RestoreQuestCommand)
    page:HookScript("OnShow", RestoreQuestCommand)
    local commandHelp = Label(page, "Optional override for right-clicking the dock quest. Use {questID} where your command expects a quest ID.", 14, 202, 408)
    commandHelp:SetHeight(34)
    Divider(page, 243)
    Label(page, "Blizzard tracker appearance", 14, 254, 290, "GameFontNormal")
    Label(page, "Use ForeverDock styling", 14, 289, 125)
    local switch = Dock.Theme.ComponentSwitch(page)
    Place(switch, page, 146, 287, 52, 26)
    switch:SetScript("OnClick", function()
        Dock:SetComponentEnabled("objectiveSkin", not Dock.Layout.Managed(settings, "objectiveSkin"))
    end)
    local hint = Label(page, "", 14, 314, 408)
    hint:SetHeight(34)

    local skin = Dock.ObjectiveSkin
    local controls = CreateFrame("Frame", nil, page)
    local rows = {}
    local rowHeight = 28
    local collapseY = #skin.Fields * rowHeight
    local resetY = collapseY + rowHeight + 4
    Place(controls, page, 0, 351, panelWidth, resetY + 26)
    for i, field in ipairs(skin.Fields) do
        local key, title = field[1], field[2]
        local y = (i - 1) * rowHeight
        Label(controls, title, 14, y + 1, 125)
        rows[key] = UI.Counter(controls, 146, y, 124, function(direction)
            skin:SetValue(key, skin:GetValue(key) + direction)
            questControls.objectiveAppearance()
        end)
    end
    Label(controls, "Hide when collapsed", 14, collapseY + 1, 125)
    local hideCollapsed = Dock.Theme.ComponentSwitch(controls)
    Place(hideCollapsed, controls, 146, collapseY, 52, 26)
    hideCollapsed:SetScript("OnClick", function()
        skin:SetHideCollapsed(not skin:HidesCollapsed())
        questControls.objectiveAppearance()
    end)
    Label(controls, "Reopen with the dock's Tracker button.", 206, collapseY + 1, 207)
    local reset = UI.quiet(controls, "Reset appearance", 146, resetY, 124, function()
        skin:Reset()
        questControls.objectiveAppearance()
    end)

    questControls.objectiveAppearance = function()
        local enabled = Dock.Layout.Managed(settings, "objectiveSkin")
        local editable = Dock:CanEditFloatingOpacity()
        Dock.Theme.SetSwitch(switch, enabled)
        switch:SetEnabled(editable)
        controls:SetShown(enabled)
        if not enabled then
            hint:SetText("Blizzard controls the appearance and position of its tracker.")
            return
        end
        if Dock.QuestRoutes.Tracker() == "native" then
            hint:SetText("Width scales text and icons together. Maximum height uses the space below the minimap.")
        else
            hint:SetText("These settings apply when you use Blizzard's tracker. Your selected tracker uses its own appearance.")
        end
        for _, field in ipairs(skin.Fields) do
            local key, low, high, suffix = field[1], field[4], field[5], field[7]
            local value = skin:GetValue(key)
            if key == "right" then
                UI.SetRelative(rows[key], value, defaultLayout.objectiveAppearance.right, low, high, editable)
            else
                local fast = key == "fontSize" and 2 or (key == "width" or key == "height") and 5 or 10
                UI.SetCounter(rows[key], value, low, high, fast, suffix, editable)
            end
        end
        Dock.Theme.SetSwitch(hideCollapsed, skin:HidesCollapsed())
        hideCollapsed:SetEnabled(editable)
        local appearance = settings.objectiveAppearance or {}
        local changed = skin:GetValue("width") ~= defaultLayout.objectiveAppearance.width
            or skin:GetValue("right") ~= defaultLayout.objectiveAppearance.right
        for key in pairs(appearance) do
            if defaultLayout.objectiveAppearance[key] == nil then changed = true end
        end
        reset:SetEnabled(editable and changed)
    end
    page:HookScript("OnShow", questControls.objectiveAppearance)
    return 351 + controls:GetHeight() + 8
end

layoutEditor.anchors = {"layout", "dock", "fixed"}
layoutEditor.anchorNames = {layout="Follow layout", dock="Follow centre dock", fixed="Fixed on screen"}

local function BuildTimerControls(page)
    layoutEditor.timers = page
    local timers = Dock.TimerVisibility
    local selected = timers.displays[1].key
    local swing = timers.displays[1].group == "swings"
    layoutEditor.SelectTimer = function(key)
        for _, display in ipairs(timers.displays) do
            if display.key == key then selected, swing = key, display.group == "swings" break end
        end
    end
    Label(page, "WoW handles timing. Choose a display to adjust its layout.", 14, 0, 408)
    local sourceHint = Label(page, "", 14, 26, 408)
    local help = Label(page, "", 14, 54, 408)
    help:SetHeight(38)
    local y = 97
    local dropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(dropdown, page, 195, y, 227, 22)
    Label(page, "Timer", 14, y, 174)
    dropdown:SetupMenu(function(_, description)
        for _, display in ipairs(timers.displays) do
            description:CreateRadio(display.label, function(key) return selected == key end, function(key)
                selected, swing = key, display.group == "swings"
                timers:SetSelectedPreview(nil)
                Options:Refresh(settings)
            end, display.key)
        end
    end)
    timerDropdowns[#timerDropdowns + 1] = dropdown
    y = y + 31
    local choices = {
        { key = "default", label = "Use WoW visibility" },
        { key = "enemy", label = "Follow Offensive" },
        { key = "friendly", label = "Follow Support" },
    }
    Label(page, "Visibility", 14, y, 174)
    local visibility = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(visibility, page, 195, y, 227, 22)
    visibility:SetupMenu(function(_, description)
        for _, choice in ipairs(choices) do
            description:CreateRadio(choice.label, function(mode) return Dock:GetTimerVisibility(selected) == mode end,
                function(mode) Dock:SetTimerVisibility(selected, mode) end, choice.key)
        end
    end)
    timerDropdowns[#timerDropdowns + 1] = visibility
    y = y + 35
    Label(page, "Position with ForeverDock", 14, y, 174)
    local placement = Dock.Theme.ComponentSwitch(page)
    Place(placement, page, 195, y - 3, 52, 26)
    placement:SetScript("OnClick", function()
        if timers:SetLayout(selected, not timers:HasLayout(selected)) then Options:Refresh(settings) end
    end)
    local preview = UI.primary(page, "Preview timer", 257, y - 3, 165, function()
        timers:SetSelectedPreview(timers:GetSelectedPreview() ~= selected and selected or nil)
        Options:Refresh(settings)
    end)
    y = y + 32
    Label(page, "Vertical position", 14, y, 174)
    local anchor = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(anchor, page, 195, y, 227, 22)
    anchor:SetupMenu(function(_, menu)
        for _, mode in ipairs(layoutEditor.anchors) do
            menu:CreateRadio(layoutEditor.anchorNames[mode], function(v) return timers:GetAnchor(selected) == v end,
                function(v) timers:SetAnchor(selected, v) end, mode)
        end
    end)
    timerDropdowns[#timerDropdowns + 1] = anchor
    y = y + 33
    Label(page, "Display size", 14, y, 174)
    local scale = UI.Counter(page, 195, y - 3, 115, function(step)
        timers:SetScale(selected, timers:GetScale(selected) + step)
        Options:Refresh(settings)
    end)
    y = y + 32
    local opacityLabel = Label(page, "Opacity (% of WoW)", 14, y, 174)
    local opacity = UI.Counter(page, 195, y - 3, 115, function(step)
        timers:SetOpacity(selected, timers:GetOpacity(selected) + step)
        Options:Refresh(settings)
    end)
    y = y + 32
    local resizeHint = Label(page, "", 14, y, 408)
    resizeHint:SetHeight(34)
    y = y + 48
    local reset = UI.quiet(page, "Reset position", 14, y, 152, function()
        timers:ResetPosition(selected)
        Options:Refresh(settings)
    end)
    local manager = UI.link(page, "Open WoW Cooldown Manager", 176, y, 246, function()
        if not Dock:CanEditFloatingOpacity() then return end
        timers:SetSelectedPreview(nil)
        Options:Refresh(settings)
        if not CooldownViewerSettings and C_AddOns and C_AddOns.LoadAddOn then
            C_AddOns.LoadAddOn("Blizzard_CooldownViewer")
        end
        local viewer = CooldownViewerSettings
        if viewer and viewer.ShowUIPanel then viewer:ShowUIPanel()
        else help:SetText("Cooldown Manager is unavailable. Enable it in WoW settings first.") end
    end)
    y = y + 36
    local styleLabel = Label(page, "Swing timer style", 14, y, 174)
    local style = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(style, page, 195, y - 3, 227, 22)
    style:SetupMenu(function(_, menu)
        for _, name in ipairs({"ForeverDock", "WoW"}) do
            menu:CreateRadio(name, function(value) return (timers:SwingStyle(selected) == "ForeverDock" and "ForeverDock" or "WoW") == value end, function(value)
                timers:SetSwingStyle(selected, value == "WoW")
                Options:Refresh(settings)
            end, name)
        end
    end)
    y = y + 32
    local dimensions = CreateFrame("Frame", nil, page)
    Place(dimensions, page, 14, y, 408, 26)
    local function Dimension(label, axis, x)
        Label(dimensions, label, x, 3, 72)
        return UI.Counter(dimensions, x + 75, 0, 115, function(step)
            timers:SetSwingDimension(selected, axis, timers:SwingDimension(selected, axis) + step)
            Options:Refresh(settings)
        end)
    end
    local width = Dimension("Width", "width", 0)
    local height = Dimension("Height", "height", 218)
    y = y + 32
    local reason = Label(page, "", 14, y, 408)
    reason:SetHeight(36)
    Options.RefreshTimerControls = function()
        local enabled, editable = timers:HasLayout(selected), Dock:CanEditFloatingOpacity()
        local size, alpha = timers:GetScale(selected), timers:GetOpacity(selected)
        reset:SetEnabled(editable and enabled)
        local inspecting = layoutEditor.side and layoutEditor.side.content == page
        preview:SetShown(not inspecting)
        manager:SetShown(not inspecting)
        dropdown:SetEnabled(not inspecting)
        manager:SetEnabled(editable)
        local mode = swing and timers:SwingStyle(selected)
        styleLabel:SetShown(swing)
        style:SetShown(swing)
        style:SetEnabled(editable and enabled)
        resizeHint:SetText(swing and "Drag the corner to scale everything. Width and Height stretch the bar without resizing the text. Set both to 100% to reset."
            or "Drag the preview to move it. Drag its lower-right handle to resize it.")
        dimensions:SetShown(swing)
        if swing then
            style:Update()
            local w, wMin, wMax = timers:SwingDimension(selected, "width")
            local h, hMin, hMax = timers:SwingDimension(selected, "height")
            UI.SetCounter(width, w, wMin, wMax, 10, "%", editable and enabled)
            UI.SetCounter(height, h, hMin, hMax, 10, "%", editable and enabled)
        end
        opacityLabel:SetText(mode == "ForeverDock" and "Display opacity" or "Opacity (% of WoW)")
        sourceHint:SetText(swing and "Enable swing timers in WoW. WoW handles timing."
            or "Choose tracked spells in WoW’s Cooldown Manager.")
        help:SetText(mode == "fallback" and "ForeverDock styling is unavailable for this timer. The preview and live bar use WoW styling."
            or mode == "ForeverDock" and "Your opacity applies directly. Red text indicates an out-of-range target."
            or swing and "WoW styling includes range dimming. Opacity scales the native appearance."
            or timers:Get(selected) == "default" and "Enable this display in WoW. Its normal visibility rules apply."
            or "Set visibility to Always in WoW. ForeverDock can hide a display, but cannot force WoW to show it.")
        reason:SetText(not editable and "Finish combat or Edit Mode to edit timers."
            or not enabled and "Turn on Position with ForeverDock to preview, move and resize this display."
            or "Reset position returns this display to its WoW anchor within the layout.")
        Dock.Theme.SetSwitch(placement, enabled)
        placement:SetEnabled(editable)
        anchor:SetEnabled(editable and enabled)
        visibility:SetEnabled(editable)
        preview:SetEnabled(editable and enabled)
        preview.selection:SetShown(not not timers:GetSelectedPreview())
        preview:SetText(timers:GetSelectedPreview() and "End preview" or "Preview timer")
        UI.SetCounter(scale, size, 50, 200, 5, "%", editable and enabled)
        UI.SetCounter(opacity, alpha, 5, 100, 10, "%", editable and enabled)
    end
    return y + 38
end

local function FloatingDropdown(parent, label, y, choices, isSelected, selectValue, labels, available, markDisabled)
    Label(parent, label, 14, y + 1, 182)
    local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    Place(dropdown, parent, 200, y, 222, 22)
    local function Populate(_, description)
        for _, value in ipairs(choices) do
            local enabled = not available or available(value)
            local text = (labels or floatingNames)[value]
            if markDisabled and not enabled then text = text .. " (off)" end
            local item = description:CreateRadio(text, isSelected, selectValue, value)
            if available then item:SetEnabled(enabled) end
        end
    end
    dropdown:SetupMenu(Populate)
    if available then dropdown.populateChoices = Populate end
    return dropdown
end

local function SourceMenu(description, destination, isSelected, selectBar)
    local docked = not floatingNames[destination]
    for _, bar in ipairs(Dock.Layout.AssignableBars) do
        local available = Dock:GetActionBarAvailability(bar)
        local owner = Dock.Layout.GetBarOwner(settings, bar)
        local label = "Action Bar " .. bar
        if owner == "floatingStorage" then
            label = label .. " (" .. sourceOwnerLabels[owner] .. ")"
            available = false
        elseif not available then
            label = label .. " (unavailable)"
        elseif owner and owner ~= destination then
            label = label .. " (" .. sourceOwnerLabels[owner] .. ")"
            available = docked and not floatingNames[owner]
        end
        description:CreateRadio(label, isSelected, selectBar, bar):SetEnabled(not not available)
    end
end

local function FloatingSourceMenu(_, description)
    SourceMenu(description, editedBar, function(bar)
        return Dock.Layout.GetFloatingSource(settings, editedBar) == bar
    end, function(bar)
        Dock:SetFloatingSource(editedBar, bar)
    end)
end

local function EditFloatingBar(role)
    if editedBar ~= role then
        CloseOpacityRules()
        if Options.layoutPreview then
            Options.SetLayoutPreview(role)
        end
        editedBar, combatGrid.button = role, 1
        Options:Refresh(settings)
    end
end

local function ToggleRole(role)
    local enabling = not Dock.Layout.RoleEnabled(settings, role)
    if Dock:SetSituationalBarEnabled(role, enabling) then
        if enabling then
            EditFloatingBar(role)
        elseif not Dock.Layout.RoleEnabled(settings, editedBar) then
            local other = role == "offense" and "healing" or "offense"
            if Dock.Layout.RoleEnabled(settings, other) then EditFloatingBar(other) end
        end
    end
end

local function TooltipPlacementWarning()
    if not Dock.Layout.Managed(settings, "tooltips") and Dock.Layout.Managed(settings, "tracker") and settings.trackerAtScreenEdge then
        return "WoW tooltips may cover the tracker. Choose “Tracker beside dock” in Dock quest tracker."
    end
end

local function DockRowMenus(parent, normalY, hoverY, battleY, triggerY)
    local function Menu(label, y, populate)
        Label(parent, label, 14, y + 1, 154)
        local control = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
        Place(control, parent, 171, y, 251, 22)
        if populate then control:SetupMenu(populate) end
        return control
    end
    local function RowOptions(inBattle)
        return function(_, menu)
            local function selected(value)
                return value == (inBattle and (settings.combatCenterRows or "normal") or settings.centerRows)
            end
            local function choose(value) Dock:SetCenterRows(value, inBattle) end
            if inBattle then menu:CreateRadio("Same as normal", selected, choose, "normal") end
            menu:CreateRadio("Both rows", selected, choose, "both")
            menu:CreateRadio("Top row only", selected, choose, "top")
            menu:CreateRadio("Bottom row only", selected, choose, "bottom")
        end
    end
    local normal = Menu("Rows shown normally", normalY, RowOptions(false))
    local hover = Menu("Hide until hover", hoverY)
    local battle = Menu("Rows shown in battle", battleY, RowOptions(true))
    local trigger = Menu("Apply battle visibility when", triggerY, function(_, menu)
        local function selected(value) return (settings.centerBattleOnEnemy == true) == value end
        local function choose(value) Dock:SetCenterBattleOnEnemy(value) end
        menu:CreateRadio("In combat", selected, choose, false)
        menu:CreateRadio("In combat or with a living enemy selected", selected, choose, true)
    end)
    local function hoverOptions(_, menu)
        local rows = settings.centerRows
        local function selected(value)
            local saved = settings.centerHoverRows
            -- A saved preference can include a row that is currently hidden.
            if rows ~= "both" then saved = (saved == rows or saved == "both") and rows or "off" end
            return value == saved
        end
        local function choose(value) Dock:SetCenterHoverRows(value) end
        menu:CreateRadio("Off", selected, choose, "off")
        if rows ~= "bottom" then menu:CreateRadio("Top row", selected, choose, "top") end
        if rows ~= "top" then menu:CreateRadio("Bottom row", selected, choose, "bottom") end
        if rows == "both" then menu:CreateRadio("Both rows (travel mode)", selected, choose, "both") end
    end
    local choicesForRows
    local controls = {normal, hover, battle, trigger}
    return function()
        if choicesForRows ~= settings.centerRows then
            choicesForRows = settings.centerRows
            hover:SetupMenu(hoverOptions)
        end
        local editable = Dock:CanEditFloatingOpacity()
        for _, control in ipairs(controls) do
            control:Update()
            control:SetEnabled(editable)
        end
    end
end

local function ConfirmProfileChange(message, action)
    local dialog = "FOREVERDOCK_PROFILE_CHANGE"
    if not StaticPopupDialogs[dialog] then
        StaticPopupDialogs[dialog] = {
            text = "%s", button1 = ACCEPT, button2 = CANCEL,
            OnAccept = function(_, callback) callback() end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
    end
    StaticPopup_Show(dialog, message, nil, action)
end

local function BuildProfileControls(page)
    Label(page, "Profiles for this character", 14, 43, 408, "GameFontNormal")
    Label(page, "Save a copy of your current layout, appearance and timer settings. WoW keeps your spells, keybindings and tracked cooldowns separately.", 14, 66, 408):SetHeight(40)
    local rows = {}
    local locked = "Finish combat or Edit Mode before changing profiles."
    local status = Label(page, "", 14, 335, 408)
    status:SetHeight(32)
    local function Refresh(editable)
        for slot, row in ipairs(rows) do
            local name = Dock:GetProfileName(slot)
            row.title:SetText(("Slot %d   ·   %s"):format(slot, name or "Empty"))
            row.load:SetShown(name ~= nil)
            row.overwrite:SetShown(name ~= nil)
            row.edit:SetText(name and "Rename" or "Save current setup")
            row.load:SetEnabled(editable)
            row.edit:SetEnabled(editable)
            row.overwrite:SetEnabled(editable)
            if not editable or row.original ~= name then row.editor:Hide() end
            row.actions:SetShown(not row.editor:IsShown())
        end
    end
    for slot = 1, Dock.ProfileSlots do
        local y = 112 + (slot - 1) * 74
        Divider(page, y)
        local row = { title = Label(page, "", 14, y + 5, 408, "GameFontNormalSmall") }
        rows[slot] = row
        local actions = CreateFrame("Frame", nil, page)
        local editor = CreateFrame("Frame", nil, page)
        row.actions, row.editor = actions, editor
        Place(actions, page, 0, y + 31, panelWidth, 26)
        Place(editor, page, 0, y + 31, panelWidth, 26)
        editor:Hide()
        local field = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
        Place(field, editor, 22, 0, 212, 22)
        field:SetAutoFocus(false)
        field:SetMaxLetters(26)
        editor:SetScript("OnHide", function() field:ClearFocus() end)
        local function Cancel()
            editor:Hide()
            actions:Show()
            status:SetText("")
        end
        local function Save()
            local name = field:GetText():match("^%s*(.-)%s*$")
            if name == "" or name:find("[%c|]") then
                status:SetText("Enter a name without line breaks or the | character.")
                return
            end
            if Dock:GetProfileName(slot) ~= row.original then Cancel() return end
            local update = row.original and Dock.RenameProfile or Dock.SaveProfile
            if not update(Dock, slot, name) then return end
            Cancel()
            Options:Refresh(settings)
            status:SetText(("Slot %d saved as ‘%s’."):format(slot, name))
        end
        field:SetScript("OnEnterPressed", Save)
        field:SetScript("OnEscapePressed", Cancel)
        UI.primary(editor, "Save", 244, 0, 83, Save)
        Button(editor, "Cancel", 335, 0, 87, Cancel)
        row.edit = Button(actions, "", 14, 0, 155, function()
            for _, other in ipairs(rows) do other.editor:Hide() other.actions:Show() end
            row.original = Dock:GetProfileName(slot)
            actions:Hide()
            editor:Show()
            field:SetText(row.original or "")
            field:SetFocus()
            field:HighlightText()
            status:SetText(row.original and "Renaming keeps the saved settings." or "Enter a name for this setup.")
        end)
        row.load = UI.primary(actions, "Load", 177, 0, 105, function()
            local name = Dock:GetProfileName(slot)
            ConfirmProfileChange(("Load ‘%s’? Your current setup will be available under Recovery."):format(name), function()
                if Dock:LoadProfile(slot) then status:SetText(("Loaded ‘%s’."):format(name)) end
            end)
        end)
        row.overwrite = UI.danger(actions, "Overwrite", 290, 0, 132, function()
            local name = Dock:GetProfileName(slot)
            ConfirmProfileChange(("Replace ‘%s’ in slot %d with your current setup?"):format(name, slot), function()
                if Dock:GetProfileName(slot) == name and Dock:SaveProfile(slot, name) then
                    status:SetText(("Updated ‘%s’."):format(name))
                end
            end)
        end)
    end
    Divider(page, 372)
    page:HookScript("OnHide", function()
        for _, row in ipairs(rows) do
            row.editor:Hide()
            row.actions:Show()
        end
        status:SetText("")
    end)
    Label(page, "Recovery", 14, 381, 408, "GameFontNormal")
    Label(page, "Restore the setup from before your last load or reset. Resetting keeps all saved slots.", 14, 405, 408):SetHeight(36)
    local restore = Button(page, "Restore previous setup", 14, 451, 198, function()
        ConfirmProfileChange("Restore the previous setup?", function()
            if Dock:RestoreProfile() then status:SetText("Previous setup restored.") end
        end)
    end)
    local reset = UI.danger(page, "Reset to defaults", 224, 451, 198, function()
        ConfirmProfileChange("Reset ForeverDock to defaults? Your saved profiles stay available.", function()
            if Dock:ResetProfile() then status:SetText("Default settings loaded.") end
        end)
    end)
    pages.profiles.height = 489
    return function(editable)
        Refresh(editable)
        restore:SetEnabled(editable and Dock:HasProfileRecovery())
        reset:SetEnabled(editable)
        if not editable then status:SetText(locked)
        elseif status:GetText() == locked then status:SetText("") end
    end
end

local function BuildQuickPage(page)
    local working = false
    local controls = {}
    local function Group(y, height)
        local frame = CreateFrame("Frame", nil, page)
        Place(frame, page, 0, y, panelWidth, height)
        return frame
    end
    local function Move(group, y)
        group:ClearAllPoints()
        group:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
    end
    Label(page, "Theme", 14, 45, 123)
    quickThemePicker = ThemeDropdown(page, 140, 44, 256)
    Label(page, "Spell ranks", 14, 76, 123)
    Label(page, "Uses your highest learned ranks on your bars.", 140, 102, 256)
    local result = Label(page, "", 140, 123, 270)
    result:SetHeight(30)
    result:Hide()
    local upgrade
    upgrade = UI.primary(page, "Upgrade spell ranks", 140, 72, 256, function()
        if working then return end
        working = true
        upgrade:SetText("Working…")
        upgrade:SetEnabled(false)
        result:SetText("Checking your action bars…")
        result:Show()
        refreshQuick()
        UpdatePanelSize()
        -- Give WoW a frame to paint the feedback before scanning the spellbook.
        C_Timer.After(0.05, function()
            local ok, message = pcall(Dock.UpgradeSpellRanks, Dock)
            working = false
            upgrade:SetText("Upgrade spell ranks")
            upgrade:SetEnabled(Dock:CanEditFloatingOpacity())
            result:SetText(ok and message or "Upgrade interrupted. See chat for details.")
            if not ok then DEFAULT_CHAT_FRAME:AddMessage("ForeverDock: " .. tostring(message)) end
        end)
    end)
    upgrade:SetHeight(29)

    local components = Group(0, 148)
    Divider(components, 33)
    Label(components, "Components", 14, 38, 200, "GameFontNormal")
    local lower = Group(150, 86)
    local function Component(parent, x, y, title, key, target)
        local role = key == "offense" or key == "healing"
        local function selected()
            if role then return Dock.Layout.RoleEnabled(settings, key) end
            if key == "party" then return settings.partyCompassEnabled ~= false end
            if key == "class" then return settings.classControlsMode ~= "native" end
            return Dock.Layout.Managed(settings, key)
        end
        Label(parent, title, x, y + 1, 103):SetHeight(24)
        local switch = Dock.Theme.ComponentSwitch(parent)
        Place(switch, parent, x + 104, y, 52, 26)
        switch:SetScript("OnClick", function()
            if role then ToggleRole(key)
            elseif key == "party" then Dock:SetPartyCompassEnabled(not selected())
            elseif key == "class" then Dock:SetClassControlsMode(selected() and "native" or "auto")
            else Dock:SetComponentEnabled(key, not selected()) end
        end)
        controls[#controls + 1] = function(editable)
            switch:SetEnabled(editable)
            Dock.Theme.SetSwitch(switch, selected())
        end
        if not target then return end
        UI.link(parent, "Edit", x + 160, y + 2, 41, function()
            if role then EditFloatingBar(key) end
            SetPage(target)
        end)
    end
    Component(components, 14, 60, "Party tracker", "party", "party")
    Component(components, 223, 60, "Dock quest tracker", "tracker", "tracker")
    Component(components, 14, 90, "Chat", "chat", "chat")
    Component(components, 223, 90, "Minimap", "minimap", "minimap")
    Component(components, 14, 120, "Damage meter", "meter", "meter")
    Component(components, 223, 120, "Tooltips", "tooltips", "tooltips")
    Component(lower, 14, 0, "Class controls", "class", "class")
    Component(lower, 223, 0, "Hide Blizzard bag bar", "hideBlizzardBagBar")
    Component(lower, 14, 60, "WoW tracker style", "objectiveSkin", "objective")
    Component(lower, 14, 30, "Offensive bar", "offense", "combat")
    Component(lower, 223, 30, "Support bar", "healing", "combat")
    local warning = Label(components, "", 223, 147, 199)
    warning:SetHeight(43)

    local bars = Group(245, 207)
    Divider(bars, 0)
    Label(bars, "Docked action bars", 14, 6, 200, "GameFontNormal")
    local refreshRows = DockRowMenus(bars, 33, 60, 87, 114)
    UI.link(bars, "Action bar assignments", 140, 144, 180, function() SetPage("assign") end):SetHeight(26)
    Label(bars, "Show macro names", 14, 180, 123)
    local macroNames = Dock.Theme.ComponentSwitch(bars)
    Place(macroNames, bars, 140, 175, 52, 26)
    macroNames:SetScript("OnClick", function()
        Dock:SetHideMacroNames(settings.hideMacroNames ~= true)
    end)
    controls[#controls + 1] = function(editable)
        macroNames:SetEnabled(editable)
        Dock.Theme.SetSwitch(macroNames, settings.hideMacroNames ~= true)
    end

    local profiles = Group(0, 42)
    Divider(profiles, 0)
    UI.link(profiles, "Manage profiles", 14, 10, 160, function() SetPage("profiles") end)
    Label(profiles, "Save, load or restore a setup.", 189, 11, 230)
    local refreshProfiles = BuildProfileControls(pages.profiles.frame)

    pages.quick.height = 535
    return function()
        local editable = Dock:CanEditFloatingOpacity()
        for _, update in ipairs(controls) do update(editable) end
        quickThemePicker:SetEnabled(editable)
        upgrade:SetEnabled(editable and not working)
        refreshRows()
        local note = TooltipPlacementWarning()
        warning:SetText(note or "")
        warning:SetShown(note ~= nil)
        local extra = note and 45 or 0
        local header = 94 + (result:IsShown() and 32 or 0)
        Move(components, header)
        Move(lower, 150 + header + extra)
        Move(bars, 245 + header + extra)
        local profileY = 245 + header + extra + bars:GetHeight()
        Move(profiles, profileY)
        refreshProfiles(editable)
        pages.quick.height = profileY + profiles:GetHeight()
    end
end

local function BuildAssignments(page)
    Label(page, "ForeverDock places and manages the bar. Choose WoW to position it in Edit Mode.", 14, 38, 408):SetHeight(34)
    Label(page, "Position", 14, 71, 105, "GameFontNormal")
    Label(page, "Action bar", 120, 71, 153, "GameFontNormal")
    Label(page, "Controlled by", 280, 71, 142, "GameFontNormal")
    local rows = {}
    local function Row(key, name, y, floating)
        Label(page, name, 14, y + 1, 105)
        local menu = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
        Place(menu, page, 120, y, 153, 22)
        local function source()
            if floating then return Dock.Layout.GetFloatingSource(settings, key) end
            return Dock.Layout.GetDockedBar(settings, key).bar
        end
        local function populate(_, description)
            SourceMenu(description, key, function(bar) return source() == bar end, function(bar)
                if floating then Dock:SetFloatingSource(key, bar) else Dock:SetDockedBar(key, bar) end
            end)
        end
        menu:SetupMenu(populate)
        local owner = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
        Place(owner, page, 280, y, 142, 22)
        local function managed()
            if floating then return Dock.Layout.RoleEnabled(settings, key) end
            return Dock.Layout.Managed(settings, key)
        end
        local function choose(value)
            if managed() == value then return end
            if floating then ToggleRole(key) else Dock:SetComponentEnabled(key, value) end
        end
        owner:SetupMenu(function(_, description)
            description:CreateRadio("ForeverDock", managed, function() choose(true) end)
            description:CreateRadio("WoW", function() return not managed() end, function() choose(false) end)
        end)
        rows[#rows + 1] = function(rebuild)
            if rebuild then menu:SetupMenu(populate) end
            menu:SetEnabled(Dock:CanEditFloatingOpacity())
            menu:SetDefaultText("Action Bar " .. source())
            menu:Update()
            owner:SetDefaultText(managed() and "ForeverDock" or "WoW")
            owner:Update()
            owner:SetEnabled(Dock:CanEditFloatingOpacity())
        end
    end
    for i, part in ipairs(Dock.Layout.DockedBars) do Row(part.key, part.label, 94 + (i - 1) * 26, false) end
    Label(page, "Choosing another centre position’s bar swaps the two assignments.", 14, 199, 408)
    Divider(page, 222)
    Label(page, "Situational bars", 14, 228, 408, "GameFontNormal")
    Row("offense", "Offensive", 253, true)
    Row("healing", "Support", 279, true)
    local storage = Label(page, "", 14, 308, 408)
    local native = Label(page, "", 14, 334, 408)
    native:SetHeight(30)
    pages.assign.height = 370
    return function(rebuild)
        for _, update in ipairs(rows) do update(rebuild) end
        local reserved = currentLayout and currentLayout.storageBar
        storage:SetText(reserved and ("Extra buttons use spare slots on WoW Action Bar " .. reserved .. ".")
            or Dock:GetFloatingStorageIssue() or "Extra-slot storage: unused.")
        local free = {}
        for _, number in ipairs(Dock.Layout.AssignableBars) do
            if currentLayout and not currentLayout.bars[number] and number ~= reserved then free[#free + 1] = tostring(number) end
        end
        native:SetText("WoW controls: " .. (#free > 0 and table.concat(free, ", ") or "no bars"))
    end
end

function Options.BuildSituationalFrameSection(parent, role)
    local frames = Dock.SituationalFrames
    local page = CreateFrame("Frame", nil, parent)
    Place(page, parent, 0, role and 65 or 42, panelWidth, 1)
    local section = { frame = page }
    layoutEditor.sections[role or "standalone"] = section
    local selected = frames.Entries[1]
    if role == "healing" then
        for _, entry in ipairs(frames.Entries) do
            if entry.role == role then selected = entry break end
        end
    end
    local tabs, blocks, refreshers = {}, {}, {}
    local function refresh() Options:Refresh(settings) end
    local function get(field) return frames:Read(settings, selected.key, field) end
    local function set(field, v)
        Dock:SetSituationalFrame(selected.key, field, v)
    end
    local y = 0
    local keep, native, previewButton
    if not role then
        Label(page, "Native WoW frames", 14, 0, 408, "GameFontNormal")
        Label(page, "Keep WoW player frame", 14, 28, 180)
        keep = Switch(page, 200, 27, function() Dock:SetNativeFrame("keepPlayerFrame", not settings.keepPlayerFrame) end)
        native = FloatingDropdown(page, "WoW target frame", 56, {"auto","keep","hide"},
            function(v) return (settings.nativeTargetMode or "auto") == v end,
            function(v) Dock:SetNativeFrame("nativeTargetMode", v) end,
            {auto="Automatic", keep="Always retain", hide="Always hide"})
        local help = Label(page, "", 14, 82, 408)
        help:SetHeight(32)
        section.help = help
        Divider(page, 120)
        Label(page, "Additional frames", 14, 129, 220, "GameFontNormal")
        previewButton = Button(page, "Preview frame", 278, 127, 144, function()
            if Options.framePreview then Options.framePreview = nil
            else Options.framePreview = selected.key end
            frames:SetPreview(Options.framePreview)
            refresh()
        end)
        y = 158
    end
    local width = role and 202 or 134
    local x = 14
    for _, entry in ipairs(frames.Entries) do
        if not role or entry.unit == "player" or entry.role == role then
            local choice = entry
            tabs[choice] = layoutEditor.Tab(page, choice.label, x, y, width, function()
                selected = choice
                if Options.framePreview then
                    Options.framePreview = get("Visibility") ~= "off" and selected.key or nil
                    frames:SetPreview(Options.framePreview)
                end
                refresh()
            end)
            x = x + width + 4
        end
    end
    y = y + 32
    local labels = {off="Off", always="Always", target="When targeted", combat="In combat",
        offense="Follow Offensive", healing="Follow Support", either="Follow either bar"}
    local menus, menuRows = {}, {}
    for entry in pairs(tabs) do
        local modeLabels = Dock.CopyPreferences(labels)
        if entry.unit == "target" then modeLabels.combat = "In combat with target" end
        local line = CreateFrame("Frame", nil, page)
        Place(line, page, 0, y, panelWidth, 24)
        menuRows[entry] = line
        menus[entry] = FloatingDropdown(line, "Visibility", 0, frames.Modes[entry.key],
            function(v) return get("Visibility") == v end, function(v) set("Visibility", v) end, modeLabels)
    end
    local hint = Label(page, "", 14, y + 25, 408)
    hint:SetHeight(30)
    local preset = FloatingDropdown(page, "Appearance preset", y + 59,
        {"classic","compact","minimal","minimalRows","nameplate","custom"},
        function(v) return frames:Preset(settings, selected.key) == v end,
        function(v) if v ~= "custom" then set("Appearance", v) end end,
        {classic="Classic",compact="Compact",minimal="Minimal",minimalRows="Minimal (two rows)",nameplate="Separate nameplate",custom="Custom"},
        function(v) return v ~= "custom" end)
    y = y + 90
    local body, row
    local function Block(title, open)
        local header, details = MakeSection(page, nil, 1)
        local toggle = UI.disclosure(header, title, 14, 3, 408, function()
            details:SetShown(not details:IsShown())
            refresh()
        end)
        toggle:SetHeight(28)
        details:SetShown(open == true)
        blocks[#blocks+1] = {header=header, toggle=toggle, details=details}
        body, row = details, 0
    end
    local function Next()
        row = row + 29
        body:SetHeight(row)
    end
    local function Toggle(label, field)
        Label(body, label, 14, row+1, 185)
        local control = Switch(body, 200, row, function() set(field, not get(field)) end)
        refreshers[#refreshers+1] = function(editable)
            Dock.Theme.SetSwitch(control, get(field) == true)
            control:SetEnabled(editable and (field ~= "KeepNative" or (selected.unit == "target"
                and (settings.nativeTargetMode or "auto") == "auto")))
        end
        Next()
    end
    local function Number(label, field, percent)
        Label(body, label, 14, row+1, 185)
        local counter = UI.Counter(body, 200, row, 145, function(delta) set(field, get(field)+delta) end)
        refreshers[#refreshers+1] = function(editable)
            local range = frames:Range(settings, selected.key, field)
            UI.SetCounter(counter, get(field), range[1], range[2], percent and 5 or 10,
                percent and "%" or (range[1] < 0 and "signed" or ""), editable)
        end
        Next()
    end
    local function Menu(label, field, choices, names)
        local menu = FloatingDropdown(body, label, row, choices,
            function(v) return get(field)==v end, function(v) set(field,v) end, names)
        refreshers[#refreshers+1] = function(editable)
            menu:Update()
            menu:SetEnabled(editable and (field ~= "ResourceText" or get("Resource")))
        end
        Next()
    end
    Block("Frame elements", true)
    Menu("Vertical position", "Anchor", layoutEditor.anchors, layoutEditor.anchorNames)
    Toggle("Show portrait", "Portrait")
    Toggle("Mirror frame (portrait right)", "Mirror")
    Toggle("Show mana or resource", "Resource")
    Menu("Name display", "Name", {"inside","stacked","above","hidden"},
        {inside="Inside health bar",stacked="Two rows in health bar",above="Separate bar above",hidden="Hidden"})
    Number("Frame opacity", "Opacity", true)
    local elements, elementHeight = body, row
    local retain = CreateFrame("Frame", nil, elements)
    Place(retain, elements, 0, row, panelWidth, 29)
    body, row = retain, 0
    Toggle("Keep WoW target frame", "KeepNative")
    Block("Size and position")
    local sizing = body
    section.selectFrame = function(key)
        for entry in pairs(tabs) do
            if entry.key == key then
                selected = entry
                sizing:Show()
                break
            end
        end
    end
    Number("Overall size", "Scale", true)
    Number("Frame width", "Width")
    Number("Health bar height", "Height")
    Number("Horizontal offset", "X")
    Number("Vertical offset", "Y")
    local reset = UI.quiet(body, "Reset position", 200, row, 145, function()
        Dock:SetSituationalFrame(selected.key, "Position", 0, 0)
    end)
    Next()
    Block("Text and values")
    local formats = {"none","percent","current","both"}
    local formatNames = {none="None",percent="Percentage",current="Current",both="Current / maximum"}
    Menu("Health text", "HealthText", formats, formatNames)
    Menu("Resource text", "ResourceText", formats, formatNames)
    Menu("Default / resource alignment", "Align", {"auto","LEFT","CENTER","RIGHT"},
        {auto="Match portrait side",LEFT="Left",CENTER="Centre",RIGHT="Right"})
    local alignments = {"auto","LEFT","CENTER","RIGHT"}
    local alignmentNames = {auto="Automatic",LEFT="Left",CENTER="Centre",RIGHT="Right"}
    Menu("Name alignment", "NameAlign", alignments, alignmentNames)
    Menu("Health text alignment", "HealthAlign", alignments, alignmentNames)
    local alignmentHint = Label(body, "Automatic centres two-row text. On one row, alignment is within each text's own space.", 14, row+1, 408)
    alignmentHint:SetHeight(30)
    Next()
    Next()
    Block("Buffs and debuffs")
    Toggle("Show buffs", "ShowBuffs")
    Toggle("Show debuffs", "ShowDebuffs")
    Toggle("Place above frame", "AuraAbove")
    Number("Buff and debuff size", "AuraScale", true)
    local footer = CreateFrame("Frame", nil, page)
    Divider(footer,0)
    Label(footer,"Copy appearance from",14,8,170)
    local copies = {}
    for _, entry in ipairs(frames.Entries) do
        local source = entry.key
        copies[entry] = UI.quiet(footer, "Copy " .. entry.label,14,34,134,function() set("Appearance",source) end)
    end
    local restore = UI.quiet(footer,"Reset appearance",278,7,144,function() set("Appearance","classic") end)
    Label(footer,"Position and visibility stay unchanged.",14,62,408)
    section.refresh = function()
        local editable = Dock:CanEditFloatingOpacity()
        local mode = get("Visibility")
        if not role then
            Dock.Theme.SetSwitch(keep, settings.keepPlayerFrame == true)
            keep:SetEnabled(editable)
            native:Update()
            native:SetEnabled(editable)
            section.help:SetText(settings.nativeTargetMode == "hide" and "Hide the WoW target even when no additional frame is visible."
                or settings.nativeTargetMode == "keep" and "Leave the WoW target frame under WoW or another addon's control."
                or "Keep the WoW target until a replacement appears. You can also retain it for individual targets.")
            previewButton:SetText(Options.framePreview and "End preview" or "Preview frame")
            previewButton:SetEnabled(editable and mode ~= "off")
        end
        for entry, tab in pairs(tabs) do
            tab.indicator:SetShown(entry == selected)
            menuRows[entry]:SetShown(entry == selected)
            if entry == selected then menus[entry]:Update() menus[entry]:SetEnabled(editable) end
        end
        local linked = mode == "offense" or mode == "healing" or mode == "either"
        hint:SetText(mode == "off" and "Choose a visibility setting to enable this frame."
            or (not role and Options.framePreview == selected.key) and "Drag the selected frame to edit it. The other frame is a reference only."
            or (role and linked and not frames:Follows(settings, selected, role)) and "Linked to the other layout. Switch layouts to preview this frame."
            or (mode == "either" and not settings.offenseBarEnabled and not settings.healingBarEnabled) and "Both action bars are off. Choose independent visibility or enable a bar."
            or ((mode=="offense" or mode=="healing") and not Dock.Layout.RoleEnabled(settings,mode)) and "The linked action bar is off. Enable it or choose independent visibility."
            or mode=="either" and "Uses the active layout. Both layouts share this frame's offsets."
            or (mode=="offense" or mode=="healing") and "Appears with the linked layout. Use Edit layout to move it."
            or (role and "Independent of this layout. Preview and drag it on the Unit frames page."
                or "Independent of situational bars. Select Preview frame to drag it."))
        preset:Update()
        preset:SetEnabled(editable)
        reset:SetEnabled(editable)
        restore:SetEnabled(editable)
        for _, fn in ipairs(refreshers) do fn(editable) end
        local individual = selected.unit == "target" and (settings.nativeTargetMode or "auto") == "auto"
        retain:SetShown(individual)
        elements:SetHeight(elementHeight + (individual and 29 or 0))
        local pos = y
        for _, block in ipairs(blocks) do
            local open = block.details:IsShown()
            block.toggle:SetExpanded(open)
            local h = 34 + (open and block.details:GetHeight()+5 or 0)
            block.header:ClearAllPoints()
            Place(block.header,page,0,pos,panelWidth,h)
            pos = pos + h
        end
        footer:ClearAllPoints()
        Place(footer,page,0,pos,panelWidth,90)
        local left = 14
        for _, entry in ipairs(frames.Entries) do
            local copy = copies[entry]
            copy:SetShown(entry ~= selected)
            if entry ~= selected then
                copy:ClearAllPoints()
                Place(copy,footer,left,34,196,22)
                copy:SetEnabled(editable)
                left = left + 208
            end
        end
        section.height = pos + 90
        page:SetHeight(section.height)
        if not role then pages.units.height = section.height + 42 end
    end
end

function layoutEditor.Tab(parent, text, x, y, width, click)
    local button = Button(parent, text, x, y, width, click, parent == layoutEditor.setup and "tab" or "secondary")
    local marker = button:CreateTexture(nil, "OVERLAY")
    marker:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 5, 2)
    marker:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -5, 2)
    marker:SetHeight(2)
    Dock.Theme.Color(marker, "SetColorTexture", "highlight", 0.95, 0.80, 0.48, 1)
    button.indicator = marker
    return button
end

function layoutEditor.BuildLoot(editor)
    local page = CreateFrame("Frame", nil, editor)
    layoutEditor.loot = page
    Place(page, editor, 0, 65, panelWidth, 410)
    local function config() return Dock.LootRolls:Config(editedBar) end
    local function refresh() Options:Refresh(settings) end
    local modes = { auto = "With situational bars", always = "Always", off = "Off" }
    local places = { tooltip = "Above tooltip area", tracker = "Above quest tracker", chat = "Above chat",
        left = "Left of layout", right = "Right of layout", custom = "Custom position", native = "WoW default" }
    local mode = FloatingDropdown(page, "Manage loot rolls", 0, { "auto", "always", "off" },
        function(v) return (settings.lootMode or "auto") == v end,
        function(v) settings.lootMode = v refresh() end, modes)
    Label(page, "Always also works when both situational bars are off.", 14, 27, 408)
    Label(page, "Separate Support placement", 14, 57, 215)
    local separate = Switch(page, 246, 56, function()
        if not settings.lootSeparate and not settings.lootSupport then
            settings.lootSupport = Dock.CopyPreferences(settings.lootShared)
        end
        settings.lootSeparate = not settings.lootSeparate
        refresh()
    end)
    local heading = Label(page, "", 14, 90, 406, "GameFontNormal")
    local place = FloatingDropdown(page, "Placement", 118,
        { "tooltip", "tracker", "chat", "right", "left", "custom", "native" },
        function(v) return config().place == v end,
        function(v)
            local c = config()
            if c.place ~= v then c.place, c.x, c.y = v, 0, 0 end
            refresh()
        end, places)
    local fields = {
        { "scale", "Scale", 50, 150, 5, "%" }, { "gap", "Gap", 0, 100, 5, "" },
        { "x", "Horizontal offset", -3000, 3000, 10, "signed" },
        { "y", "Vertical offset", -2000, 2000, 10, "signed" },
    }
    for i, field in ipairs(fields) do
        local key, y = field[1], 120 + i * 30
        Label(page, field[2], 14, y + 1, 180)
        field.control = UI.Counter(page, 200, y, 125, function(delta)
            local c = config()
            c[key] = c[key] + delta
            refresh()
        end)
    end
    Label(page, "Show samples in preview", 14, 273, 180)
    local show = Switch(page, 200, 272, function()
        settings.lootPreview = settings.lootPreview == false
        refresh()
    end)
    local reset = UI.quiet(page, "Reset position", 275, 272, 147, function()
        local c = config()
        c.place, c.x, c.y, c.gap = "tooltip", 0, 0, 12
        refresh()
    end)
    local help = Label(page, "", 14, 310, 406)
    help:SetHeight(65)
    layoutEditor.RefreshLoot = function()
        local c = config()
        if not c then return end
        local editable = Dock:CanEditFloatingOpacity()
        local active = Dock.LootRolls:CanPreview(editedBar)
        heading:SetText(settings.lootSeparate and (floatingNames[editedBar] .. " placement") or "Shared placement")
        mode:Update()
        place:Update()
        Dock.Theme.SetSwitch(separate, settings.lootSeparate == true)
        Dock.Theme.SetSwitch(show, settings.lootPreview ~= false)
        for _, control in ipairs({ mode, separate, place, reset, show }) do control:SetEnabled(editable) end
        for _, field in ipairs(fields) do
            local enabled = c.place ~= "native" and (field[1] ~= "gap" or c.place ~= "custom")
            UI.SetCounter(field.control, c[field[1]], field[3], field[4], field[5], field[6], enabled)
        end
        help:SetText(active and "Use Edit layout and drag the sample stack to set a custom position. Open rolls stay put until the stack clears."
            or "WoW controls this stack. Choose Always and a placement to preview rolls without situational bars.")
    end
end

local function BuildCombatPage(page, groups)
    Label(page, "General visibility", 14, 42, 280, "GameFontNormal")
    for index, role in ipairs({ "offense", "healing" }) do
        local x = index == 1 and 14 or 224
        Label(page, floatingNames[role] .. " bar", x, 73, 112)
        enableBars[role] = Switch(page, x + 118, 72, function()
            if Dock:SetSituationalBarEnabled(role, not Dock.Layout.RoleEnabled(settings, role)) and Options.layoutPreview then
                Options.SetLayoutPreview(Options.layoutPreview)
            end
        end)
    end
    visibilityControls = CreateFrame("Frame", nil, page)
    visibilityControls:SetAllPoints(page)
    floatingDisplayDropdown = FloatingDropdown(visibilityControls, "Visibility mode", 102,
        { "targets", "always", "rules", "offense", "healing" }, function(value) return settings.floatingDisplay == value end,
        function(value) Dock:SetFloatingDisplay(value) end, floatingDisplayLabels, function(value)
            return value == "always" or value == "targets" or (value == "rules" and settings.offenseBarEnabled ~= settings.healingBarEnabled)
                or Dock.Layout.RoleEnabled(settings, value)
        end)
    targetRules = CreateFrame("Frame", nil, visibilityControls)
    targetRules:SetAllPoints(visibilityControls)
    Divider(targetRules, 134)
    Label(targetRules, "Living enemy", 14, 139, 408, "GameFontNormal")
    layoutEditor.activation = FloatingDropdown(targetRules, "Enemy activation", 164,
        { "follow", "combat", "enemy" },
        function(value) return settings.floatingActivation == value end,
        function(value) Dock:SetFloatingActivation(value) end,
        { follow = "Follow Centre dock", combat = "In combat only", enemy = "Combat or living enemy" })
    layoutEditor.activationHint = Label(targetRules, "", 14, 217, 408)
    Divider(targetRules, 243)
    Label(targetRules, "Friendly target (including yourself)", 14, 248, 408, "GameFontNormal")
    Label(targetRules, "Selecting a friendly unit works even outside combat.", 14, 299, 408)
    for index, target in ipairs({ "enemy", "friendly" }) do
        local label = target == "enemy" and "Bar for enemies" or "Bar for friendlies"
        targetDropdowns[target] = FloatingDropdown(targetRules, label, index == 1 and 192 or 273,
            { "offense", "healing", "none" },
            function(value) return settings.floatingTargets[target] == value end,
            function(value) Dock:SetFloatingTarget(target, value) end, nil,
            function(value) return value == "none" or Dock.Layout.RoleEnabled(settings, value) end, true)
    end
    Divider(targetRules, 325)
    Label(targetRules, "In combat without a matching target", 14, 330, 408, "GameFontNormal")
    Label(targetRules, "Applies when your target dies, you clear it or you have no target.", 14, 352, 408)
    layoutEditor.fallback = FloatingDropdown(targetRules, "What to show", 379,
        { "none", "offense", "healing", "last" },
        function(value)
            local c = settings.floatingCombat
            return value == (c.offense and (c.healing and "last" or "offense") or (c.healing and "healing" or "none"))
        end, function(value) Dock:SetFloatingCombat(value) end,
        { none = "Hide both bars", offense = "Show Offensive", healing = "Show Support", last = "Keep last active bar" })
    visibilityHint = Label(page, "", 14, 224, 408)
    visibilityHint:SetHeight(36)
    visibilityHint:SetJustifyV("TOP")
    layoutEditor.setup = CreateFrame("Frame", nil, page)
    Divider(layoutEditor.setup, 0)
    Label(layoutEditor.setup, "Layout editor", 14, 7, 184, "GameFontNormal")
    UI.link(layoutEditor.setup, "Configure cooldowns & timers", 205, 4, 217, function() SetPage("timers") end)
    for index, role in ipairs({ "offense", "healing" }) do
        layoutEditor.tabs[role] = layoutEditor.Tab(layoutEditor.setup, floatingNames[role],
            14 + (index - 1) * 204, 32, 204, function() EditFloatingBar(role) end)
    end
    floatingEditor = CreateFrame("Frame", nil, layoutEditor.setup)
    floatingEditor:SetPoint("TOPLEFT", layoutEditor.setup, "TOPLEFT", 0, -65)
    floatingEditor:SetPoint("BOTTOMRIGHT", layoutEditor.setup, "BOTTOMRIGHT")
    layoutEditor.reset = UI.quiet(floatingEditor, "Reset group position", 14, 5, 128, function()
        Dock:SetSituationalGroup(editedBar, "position", 0, 0)
    end)
    Label(floatingEditor, "Follow dock", 147, 8, 76)
    layoutEditor.follow = Switch(floatingEditor, 222, 4, function()
        Dock:SetSituationalGroup(editedBar, "follow", settings[editedBar .. "FollowDock"] == false)
    end)
    combatGrid.editToggle = UI.primary(floatingEditor, "Edit layout", 284, 5, 138, function()
        if Options.SetLayoutPreview(editedBar) then Options:Refresh(settings) end
    end)
    local toolbar = CreateFrame("Frame", nil, Dock.Canvas)
    layoutEditor.toolbar = toolbar
    toolbar:Hide()
    toolbar:SetFrameStrata("DIALOG")
    toolbar:SetSize(492, 88)
    toolbar:SetPoint("TOP", Dock.Canvas, "TOP", 0, -55)
    toolbar:SetMovable(true)
    toolbar:SetClampedToScreen(true)
    toolbar:EnableMouse(true)
    toolbar:RegisterForDrag("LeftButton")
    toolbar:SetScript("OnDragStart", function(self) self:StartMoving() end)
    toolbar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    toolbar:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
    Dock.Theme.PaintPanel(toolbar)
    toolbar.title = Label(toolbar, "", 12, 13, 113, "GameFontNormal")
    Label(toolbar, "Click an item for settings. Drag to move it. Changes save as you edit.", 12, 36, 468)
    Label(toolbar, "Preview centre dock", 12, 60, 172)
    toolbar.rows = CreateFrame("DropdownButton", nil, toolbar, "WowStyle1DropdownTemplate")
    Place(toolbar.rows, toolbar, 186, 56, 294, 22)
    toolbar.rows:SetupMenu(function(_, menu)
        local names = {current="Current", top="One row", both="Two rows", none="Tucked"}
        for _, mode in ipairs({"current","top","both","none"}) do
            menu:CreateRadio(names[mode], function(v) return (Options.dockPreview or "current") == v end,
                function(v) Dock:SetDockPreview(v ~= "current" and v or nil) end, mode)
        end
    end)
    UI.primary(toolbar, "Done", 405, 8, 76, function()
        Options.SetLayoutPreview(nil)
        Options:Refresh(settings)
    end)
    layoutEditor.dragWhole = UI.grip(toolbar, "Drag whole layout", 130, 8, 130, function() end)
    layoutEditor.dragWhole:RegisterForDrag("LeftButton")
    layoutEditor.dragWhole:SetScript("OnDragStart", function(self) Dock.SituationalFrames:StartLayoutDrag(self, true) end)
    layoutEditor.dragWhole:SetScript("OnDragStop", function() Dock.SituationalFrames:FinishLayoutDrag() end)
    for index, view in ipairs({ "bar", "units", "loot" }) do
        layoutEditor.detailTabs[view] = layoutEditor.Tab(floatingEditor,
            view == "bar" and "Action bar" or view == "units" and "Unit frames" or "Loot rolls", 14 + (index - 1) * 78, 34, 77, function()
                CloseOpacityRules()
                layoutEditor.view = view
                Options:Refresh(settings)
            end)
    end
    layoutEditor.BuildLoot(floatingEditor)
    Label(floatingEditor, "Layout size", 251, 36, 76)
    local function AdjustLayoutSize(step)
        local factor = Dock.Layout.SituationalTransform(settings, editedBar)
        Dock:SetSituationalGroup(editedBar, "scale", math.floor(factor * 100 + 0.5) + step)
    end
    layoutEditor.scale = UI.Counter(floatingEditor, 330, 34, 92, AdjustLayoutSize)
    toolbar.scale = UI.Counter(toolbar, 274, 8, 115, AdjustLayoutSize)
    for _, role in ipairs({ "offense", "healing" }) do Options.BuildSituationalFrameSection(floatingEditor, role) end
    floatingEditor.sourceLabel = Label(floatingEditor, "Actions from WoW bar", 14, 63, 182)
    sourceDropdown = CreateFrame("DropdownButton", nil, floatingEditor, "WowStyle1DropdownTemplate")
    Place(sourceDropdown, floatingEditor, 200, 62, 222, 22)
    sourceDropdown:SetupMenu(FloatingSourceMenu)
    inactiveBarHint = Label(floatingEditor, "Turn this bar on in General visibility to edit its layout.", 14, 92, 408)
    floatingControls = CreateFrame("Frame", nil, floatingEditor)
    floatingControls:SetPoint("TOPLEFT", floatingEditor, "TOPLEFT", 0, -floatingControlsY)
    floatingControls:SetPoint("BOTTOMRIGHT", floatingEditor, "BOTTOMRIGHT")
    AddAppearanceHeading(floatingControls, 4)
    AddAppearanceRow(floatingControls, groups.combat, 25, "Bar opacity")
    floatingLayout = AfterAppearance(floatingControls, "combat")
    floatingOpacityHint = Label(floatingLayout, "", 14, 51, 408)
    Divider(floatingLayout, 78)
    Label(floatingLayout, "Position and layout", 14, 87, 220, "GameFontNormal")
    Label(floatingLayout, "Vertical offset", 14, 113, 88)
    verticalOffset = UI.Counter(floatingLayout, 102, 112, 110, function(step)
        Dock:AdjustOffset(step, "y", editedBar)
    end)
    Label(floatingLayout, "Horizontal offset", 224, 113, 98)
    horizontalOffset = UI.Counter(floatingLayout, 322, 112, 100, function(step)
        Dock:AdjustOffset(step, "x", editedBar)
    end)
    layoutEditor.resetBar = UI.quiet(floatingLayout, "Reset bar position", 224, 140, 198, function()
        Dock:ResetSituationalBarPosition(editedBar)
    end)
    Label(floatingLayout, "Bar background", 14, 141, 122)
    combatBackground = Switch(floatingLayout, 140, 140, function()
        Dock:ToggleCombatBackground(editedBar)
    end)
    return 137 + floatingControlsY + gridEditorY + gridGapsY
end

local function AddDockedBar(dockedPage, definition, y)
    local key = definition.key
    Label(dockedPage, definition.label, 14, y + 1, 105, "GameFontNormal")
    local assignment = CreateFrame("DropdownButton", nil, dockedPage, "WowStyle1DropdownTemplate")
    Place(assignment, dockedPage, 124, y, 146, 22)
    local function IsSelected(bar)
        return Dock.Layout.GetDockedBar(settings, key).bar == bar
    end
    local function SelectBar(bar)
        Dock:SetDockedBar(key, bar)
    end
    local function AssignmentMenu(_, description)
        SourceMenu(description, key, IsSelected, SelectBar)
    end
    assignment:SetupMenu(AssignmentMenu)
    Label(dockedPage, "Hide empty", 282, y, 80)
    local hideEmpty = Switch(dockedPage, 364, y, function() Dock:ToggleDockedBarEmpty(key) end)

    y = y + 28
    Label(dockedPage, "Icons", 14, y + 1, 38)
    Label(dockedPage, "Size", 148, y + 1, 34)
    Label(dockedPage, "Spacing", 290, y + 1, 53)
    dockedRows[key] = {
        assignment = assignment,
        assignmentMenu = AssignmentMenu,
        hideEmpty = hideEmpty,
        count = UI.Counter(dockedPage, 52, y, 77, function(step) Dock:AdjustDockedBar(key, "count", step) end),
        size = UI.Counter(dockedPage, 183, y, 92, function(step) Dock:AdjustDockedBar(key, "size", step) end),
        padding = UI.Counter(dockedPage, 346, y, 76, function(step) Dock:AdjustDockedBar(key, "padding", step) end),
    }
end

local function BuildDockedSection(page)
    local section = CreateFrame("Frame", nil, page)
    local baseHeight = 238
    Divider(section, 0)
    Label(section, "Docked action bars", 14, 9, 200, "GameFontNormal")
    local details = CreateFrame("Frame", nil, section)
    Label(section, "Choose which rows appear outside battle.", 14, 35, 408)
    local refreshRows = DockRowMenus(section, 59, 87, 162, 190)
    Label(section, "Hover over the XP strip to reveal hidden rows.", 14, 113, 408)
    Label(section, "Keybindings stay active. The upper dock and XP bar stay visible.", 14, 131, 408)
    Label(section, "The selected rows can appear for battle even when the mouse is away.", 14, 217, 408)
    local timing = CreateFrame("Frame", nil, section)
    local timingHeight = 117
    Place(timing, section, 0, baseHeight, panelWidth, timingHeight)
    Divider(timing, 0)
    Label(timing, "Hover timing", 14, 8, 200, "GameFontNormalSmall")
    local timers = {}
    for index, field in ipairs(Dock.CombatRows.HoverTimings) do
        local y = 28 + (index - 1) * 27
        Label(timing, field.label, 14, y + 1, 170)
        timers[index] = UI.Counter(timing, 190, y, 110, function(step)
            Dock:AdjustCenterHoverTiming(field, step / field.step)
        end)
    end
    Label(details, "Upper centre gap", 14, 9, 90)
    upperGap = UI.Counter(details, 109, 8, 100, function(step)
        Dock:SetCenterGap(settings.upperCenterGap + step, "upper")
    end)
    Label(details, "Lower centre gap", 224, 9, 90)
    lowerGap = UI.Counter(details, 322, 8, 100, function(step)
        Dock:SetCenterGap(settings.centerGap + step, "lower")
    end)
    Divider(details, 40)
    Label(details, "Selecting a bar already in the dock swaps the two positions.", 14, 48, 408)
    local y = 79
    for index, definition in ipairs(Dock.Layout.DockedBars) do
        if index > 1 then Divider(details, y - 7) end
        AddDockedBar(details, definition, y)
        y = y + 66
    end
    local sectionHeight = y + 1
    refreshDockedSection = function()
        refreshRows()
        local hoverRows = settings.centerHoverRows
        local showTiming = hoverRows ~= "off" and
            (settings.centerRows == "both" or hoverRows == "both" or hoverRows == settings.centerRows)
        timing:SetShown(showTiming)
        local editable = Dock:CanEditFloatingOpacity()
        for index, field in ipairs(Dock.CombatRows.HoverTimings) do
            local seconds = settings.centerHoverTiming[field.key]
            UI.SetCounter(timers[index], seconds, 0, field.max, field.key == "hold" and 1 or 0.25, " s", editable, field.step)
        end
        local contentY = baseHeight + (showTiming and timingHeight or 0)
        details:ClearAllPoints()
        Place(details, section, 0, contentY, panelWidth, sectionHeight)
        local sectionY = settings.centerVisibilityMode == "unified" and 308 or 453
        local height = contentY + sectionHeight
        section:ClearAllPoints()
        local extra = activePage == "center" and ruleEditor and ruleEditor.height or 0
        Place(section, page, 0, sectionY + extra, panelWidth, height)
        pages.center.height = sectionY + height
    end
    refreshDockedSection()
end

local function FormatUnits(value)
    return value == math.floor(value) and tostring(math.floor(value))
        or ("%.1f"):format(value)
end

local function RefreshButtonOffsets()
    local profile = FloatingSettings()
    local offsets = profile.combatButtonOffsets and profile.combatButtonOffsets[combatGrid.button]
    combatGrid.resetButton:SetEnabled(offsets ~= nil and Dock:CanEditFloatingOpacity())
    for _, axis in ipairs({ "x", "y" }) do
        local value = offsets and offsets[axis] or 0
        UI.SetCounter(combatGrid.nudge[axis], value, -32, 32, 5, "signed")
    end
end

local function RefreshCombatPreview(grid)
    local points = grid and grid.positions
    local scale, size, insetX, insetY
    if points and grid.width > 0 and grid.height > 0 then
        scale = math.min(1, (panelWidth - 44) / grid.width, (previewHeight - 12) / grid.height)
        size = grid.buttonSize * scale
        insetX = (panelWidth - 28 - grid.width * scale) / 2
        insetY = (previewHeight - grid.height * scale) / 2
    end
    for i, marker in ipairs(combatGrid.preview) do
        local point = scale and i <= grid.count and points[i]
        marker.frame:SetShown(point ~= nil and point ~= false)
        if point then
            marker.frame:ClearAllPoints()
            marker.frame:SetPoint("BOTTOMLEFT", combatGrid.previewPanel, "BOTTOMLEFT",
                insetX + point.x * scale, insetY + point.y * scale)
            marker.frame:SetSize(size, size)
            marker.label:SetShown(size >= 13)
            if i > (grid.baseCount or grid.count) then
                if i == combatGrid.button then
                    marker.fill:SetColorTexture(0.14, 0.64, 0.66, 0.96)
                else
                    marker.fill:SetColorTexture(0.13, 0.36, 0.40, 0.92)
                end
            elseif i == combatGrid.button then
                marker.fill:SetColorTexture(0.69, 0.44, 0.20, 0.92)
            else
                marker.fill:SetColorTexture(0.26, 0.21, 0.16, 0.92)
            end
        end
    end
end

local function CreateCombatPreview()
    local preview = CreateFrame("Frame", nil, gridPage)
    combatGrid.previewPanel = preview
    Place(preview, gridPage, 14, previewY, panelWidth - 28, previewHeight)
    local backdrop = preview:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints()
    backdrop:SetColorTexture(0.04, 0.03, 0.03, 0.55)
    for i = 1, Dock.Layout.MaxFloatingButtons do
        local marker = CreateFrame("Frame", nil, preview)
        local fill = marker:CreateTexture(nil, "ARTWORK")
        fill:SetAllPoints()
        local label = Dock.Fonts.Text("menu", marker, nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("CENTER")
        label:SetText(tostring(i))
        combatGrid.preview[i] = { frame = marker, fill = fill, label = label }
    end
end

local function AddCombatGapColumn(parent, axis, x, heading)
    Label(parent, heading, x, 43, 190, "GameFontNormalSmall")
    combatGrid.gaps[axis] = {}
    for index = 1, Dock.Layout.MaxFloatingButtons - 1 do
        local gapIndex = index
        local row = CreateFrame("Frame", nil, parent)
        Place(row, parent, x, gapRowsY + (index - 1) * gridGapStep, 198, gridGapStep)
        local label = Label(row, "", 0, 1, 94)
        combatGrid.gaps[axis][index] = {
            frame = row, label = label,
            counter = UI.Counter(row, 94, 0, 104, function(step)
                Dock:AdjustCombatGap(axis, gapIndex, step, editedBar)
            end),
        }
    end
end

local function CombatButtonMenu(_, description)
    local function IsSelected(index) return combatGrid.button == index end
    local function SelectButton(index)
        combatGrid.button = index
        RefreshButtonOffsets()
        RefreshCombatPreview(FloatingGrid())
    end
    for index = 1, combatGrid.menuCount do
        description:CreateRadio("Button " .. index, IsSelected, SelectButton, index)
    end
end

local function BuildCombatGridPage()
    gridPage = CreateFrame("Frame", nil, floatingLayout)
    gridPage:SetPoint("TOPLEFT", floatingLayout, "TOPLEFT", 0, -gridEditorY)
    gridPage:SetWidth(panelWidth)
    Divider(gridPage, 0)
    Label(gridPage, "Button grid", 14, 12, 220, "GameFontNormal")
    combatGrid.total = Label(gridPage, "", 245, 12, 177, nil, "RIGHT")
    local y = 46
    Label(gridPage, "Base slots", 14, y + 1, 57)
    Label(gridPage, "Rows", 146, y + 1, 39)
    Label(gridPage, "Columns", 278, y + 1, 53)
    combatGrid.count = UI.Counter(gridPage, 73, y, 64, function(step) Dock:AdjustCombatGrid("count", step, editedBar) end)
    combatGrid.rows = UI.Counter(gridPage, 186, y, 74, function(step) Dock:AdjustCombatGrid("rows", step, editedBar) end)
    combatGrid.columns = UI.Counter(gridPage, 347, y, 75, function(step)
        Dock:AdjustCombatGrid("columns", step, editedBar)
    end)

    y = y + 28
    Label(gridPage, "Icon size", 14, y + 1, 66)
    combatGrid.size = UI.Counter(gridPage, 84, y, 128, function(step) Dock:AdjustCombatSize(step, editedBar) end)
    Label(gridPage, "Hide empty slots", 224, y, 130)
    combatGrid.hideEmpty = Switch(gridPage, 364, y, function() Dock:ToggleCombatEmpty(editedBar) end)

    y = y + 28
    combatGrid.extraLabel = Label(gridPage, "Extra slots", 14, y + 1, 68)
    combatGrid.extra = UI.Counter(gridPage, 84, y, 128, function(step) Dock:AdjustCombatExtension(step, editedBar) end)
    combatGrid.edgeLabel = Label(gridPage, "Add to edge", 224, y + 1, 60)
    combatGrid.edge = CreateFrame("DropdownButton", nil, gridPage, "WowStyle1DropdownTemplate")
    Place(combatGrid.edge, gridPage, 287, y, 135, 22)
    combatGrid.edge:SetupMenu(function(_, description)
        local function IsSelected(value)
            local _, edge = Dock.Layout.GetCombatExtension(FloatingSettings())
            return edge == value
        end
        local function Select(value) Dock:SetCombatExtensionEdge(value, editedBar) end
        for _, option in ipairs(extensionEdges) do
            description:CreateRadio(option[2], IsSelected, Select, option[1])
        end
    end)

    CreateCombatPreview()
    combatGrid.storageIssue = Label(gridPage, "", 14, previewY + previewHeight + 3, 408)
    local gaps = CreateFrame("Frame", nil, gridPage)
    combatGrid.gapPanel = gaps
    combatGrid.expand = UI.disclosure(gridPage, "Advanced spacing", 14, gridGapsY, 408, function()
        combatGrid.expanded = not combatGrid.expanded
        Options:Refresh(settings)
    end)
    Label(gaps, "Adjust gaps between rows and columns, including the extra slots.", 14, 20, 408)
    AddCombatGapColumn(gaps, "column", 14, "Column gaps")
    AddCombatGapColumn(gaps, "row", 224, "Row gaps")
    combatGrid.noColumns = Label(gaps, "Single column", 14, gapRowsY, 190)
    combatGrid.noRows = Label(gaps, "Single row", 224, gapRowsY, 190)

    local nudge = CreateFrame("Frame", nil, gridPage)
    combatGrid.nudgePanel = nudge
    Divider(nudge, 0)
    Label(nudge, "Move one button", 14, 6, 180, "GameFontNormal")
    combatGrid.resetButton = UI.quiet(nudge, "Reset selected button", 14, 60, 185, function()
        Dock:ResetCombatButtonOffset(combatGrid.button, editedBar)
    end)
    combatGrid.nudgeHint = Label(nudge, "", 190, 6, 232, nil, "RIGHT")
    Label(nudge, "X", 172, 32, 18)
    Label(nudge, "Y", 303, 32, 18)
    combatGrid.nudge = {
        x = UI.Counter(nudge, 190, 31, 100, function(step)
            Dock:AdjustCombatButton(combatGrid.button, "x", step, editedBar)
        end),
        y = UI.Counter(nudge, 322, 31, 100, function(step)
            Dock:AdjustCombatButton(combatGrid.button, "y", step, editedBar)
        end),
    }
    local buttonSelect = CreateFrame("DropdownButton", nil, nudge, "WowStyle1DropdownTemplate")
    combatGrid.buttonSelect = buttonSelect
    Place(buttonSelect, nudge, 14, 31, 144, 22)
end

local function RefreshCombatGrid()
    if layoutEditor.view == "loot" then
        pages.combat.height = floatingEditorOffset + 475
        return
    end
    if not floatingControls:IsShown() then
        local section = layoutEditor.sections[editedBar]
        local height = section.frame:IsShown() and 65 + section.height or 122
        pages.combat.height = floatingEditorOffset + height
        return
    end
    local profile = FloatingSettings()
    local count, rows, columns = Dock.Layout.GetCombatShape(profile)
    local extra, edge = Dock.Layout.GetCombatExtension(profile)
    layoutEditor.resetBar:SetEnabled(Dock:CanEditFloatingOpacity())
    local grid = FloatingGrid()
    local gapRows, gapColumns = Dock.Layout.GetCombatGapAxes(profile, grid and grid.extraCount)
    local total = grid and grid.count or count + extra
    UI.SetCounter(combatGrid.count, count, 1, 12, 1)
    UI.SetCounter(combatGrid.rows, rows, 1, count, 1)
    UI.SetCounter(combatGrid.columns, columns, 1, count, 1)
    local canEditExtra = count == 12
    local extraAlpha = canEditExtra and 1 or 0.5
    combatGrid.extraLabel:SetAlpha(extraAlpha)
    combatGrid.edgeLabel:SetAlpha(extraAlpha)
    UI.SetCounter(combatGrid.extra, extra, 0, Dock.Layout.MaxFloatingButtons - count, 1, "", canEditExtra)
    combatGrid.edge:SetEnabled(canEditExtra)
    combatGrid.edge:Update()
    combatGrid.total:SetText(("%d %s total"):format(total, total == 1 and "button" or "buttons"))
    local issue = total < count + extra and Dock:GetFloatingStorageIssue()
    combatGrid.storageIssue:SetText(issue or "")
    local gapsY = gridGapsY + (issue and 23 or 0)
    combatGrid.expand:ClearAllPoints()
    Place(combatGrid.expand, gridPage, 14, gapsY, 408, 22)
    combatGrid.expand:SetExpanded(combatGrid.expanded)
    combatGrid.expand:SetText("Advanced spacing and individual offsets")
    gapsY = gapsY + 26
    combatGrid.gapPanel:SetShown(not not combatGrid.expanded)
    combatGrid.nudgePanel:SetShown(not not combatGrid.expanded)
    local gapsHeight = gapRowsY + math.max(1, gapRows - 1, gapColumns - 1) * gridGapStep
    combatGrid.gapPanel:ClearAllPoints()
    Place(combatGrid.gapPanel, gridPage, 0, gapsY, panelWidth, gapsHeight)
    local size, sizeLimits = profile.combatSize, Dock.Layout.DockedBarLimits.size
    UI.SetCounter(combatGrid.size, size, sizeLimits[1], sizeLimits[2], 5, "%")
    Dock.Theme.SetSwitch(combatGrid.hideEmpty, profile.combatHideEmpty == true)
    combatGrid.noColumns:SetShown(gapColumns == 1)
    combatGrid.noRows:SetShown(gapRows == 1)
    local function RefreshGaps(axis, total, base, values, actual, reverse)
        for index, gap in ipairs(combatGrid.gaps[axis]) do
            gap.frame:SetShown(index < total)
            if index < total then
                if reverse and index >= base then
                    gap.label:SetText(index == base and ("Before %s 1"):format(axis)
                        or ("Beyond extra %d"):format(index - base))
                else
                    gap.label:SetText(("After %s %d"):format(axis, index))
                end
                local explicit = values and values[index]
                local requested = explicit or (grid and grid.requestedGap) or (currentLayout and currentLayout.gap) or 0
                local applied = actual and actual[index]
                local note = applied and ("Actual gap " .. FormatUnits(applied))
                UI.SetCounter(gap.counter, requested, 0, 64, 5, "", true, 1, "gap", note, not explicit)
            end
        end
    end
    RefreshGaps("column", gapColumns, columns, profile.combatColumnGaps, grid and grid.columnGaps, edge == "left")
    RefreshGaps("row", gapRows, rows, profile.combatRowGaps, grid and grid.rowGaps, edge == "bottom")
    combatGrid.button = math.min(combatGrid.button, total)
    combatGrid.nudgeHint:SetText(extra > 0 and "Extra slots appear blue in the preview."
        or "Numbered left to right, from the bottom row.")
    combatGrid.buttonSelect:SetDefaultText("Button " .. combatGrid.button)
    if total ~= combatGrid.menuCount then
        combatGrid.menuCount = total
        combatGrid.buttonSelect:SetupMenu(CombatButtonMenu)
    end
    combatGrid.buttonSelect:Update()
    RefreshButtonOffsets()
    RefreshCombatPreview(grid)
    local nudgeY = gapsY + gapsHeight + 8
    combatGrid.nudgePanel:ClearAllPoints()
    Place(combatGrid.nudgePanel, gridPage, 0, nudgeY, panelWidth, 86)
    local gridHeight = combatGrid.expanded and nudgeY + 95 or gapsY + 8
    gridPage:SetHeight(gridHeight)
    pages.combat.height = floatingEditorOffset + floatingControlsY + gridEditorY + gridHeight
end

local function CreatePageScroll(side)
    local scroll = CreateFrame("ScrollFrame", nil, side or panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", side or panel, "TOPLEFT", side and 0 or sidebarWidth, side and -40 or -pageOffset)
    scroll.scrollBarHideable = true
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(),
            self:GetVerticalScroll() - delta * 36)))
    end)
    local frame = CreateFrame("Frame", nil, scroll)
    frame:SetSize(panelWidth, 1)
    scroll:SetScrollChild(frame)
    return scroll, frame
end

-- Move the existing settings into the inspector so edits use the same
-- validation, profile and refresh paths as the full options window.
function layoutEditor.CloseInspector()
    local side = layoutEditor.side
    if not side or not side.content then return end
    CloseOpacityRules()
    side:Hide()
    local content = side.content
    side.content = nil
    content:ClearAllPoints()
    if content == floatingEditor then
        content:SetParent(layoutEditor.setup)
        content:SetPoint("TOPLEFT", layoutEditor.setup, "TOPLEFT", 0, -65)
        content:SetPoint("BOTTOMRIGHT", layoutEditor.setup, "BOTTOMRIGHT")
        layoutEditor.view = side.previousView
        combatGrid.editToggle:Show()
    else
        content:SetParent(pages.timers.frame)
        Place(content, pages.timers.frame, 0, 46, panelWidth, pages.timers.height - 46)
    end
end

function layoutEditor.FitInspector()
    local side = layoutEditor.side
    if not side or not side.content then return end
    local height = side.content == floatingEditor and pages.combat.height - floatingEditorOffset + ruleEditor.height - 62
        or pages.timers.height - 46
    local visible = math.min(height, Dock.Canvas:GetHeight() - 110, 600)
    side:SetSize(panelWidth + scrollGutter, visible + 48)
    side.scroll:SetSize(panelWidth, visible)
    side.body:SetHeight(height)
    side.scroll:SetVerticalScroll(math.min(side.scroll:GetVerticalScroll(), math.max(0, height - visible)))
end

function layoutEditor.NewInspector()
    local side = CreateFrame("Frame", nil, Dock.Canvas)
    side:Hide()
    side:SetFrameStrata("DIALOG")
    side:SetClampedToScreen(true)
    side:SetMovable(true)
    side:EnableMouse(true)
    side:RegisterForDrag("LeftButton")
    side:SetScript("OnDragStart", function(self) self:StartMoving() end)
    side:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    side:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
    Dock.Theme.PaintPanel(side)
    side.title = Label(side, "", 14, 9, 290, "GameFontNormal")
    UI.quiet(side, "Close panel", panelWidth - 86, 8, 102, function()
        layoutEditor.CloseInspector()
        Options:Refresh(settings)
    end)
    Divider(side, 35)
    side.scroll, side.body = CreatePageScroll(side)
    return side
end

function Options:BindLayoutClick(frame, view, key)
    local pressed
    frame:HookScript("OnMouseDown", function(_, button)
        pressed = button == "LeftButton" and self.layoutPreview
    end)
    frame:HookScript("OnDragStart", function() pressed = nil end)
    frame:HookScript("OnHide", function() pressed = nil end)
    frame:HookScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" or not pressed or pressed ~= self.layoutPreview then return end
        pressed = nil
        if not Dock:CanEditFloatingOpacity() then return end
        layoutEditor.CloseInspector()
        local side = layoutEditor.side or layoutEditor.NewInspector()
        layoutEditor.side = side
        local timer = view == "timer"
        local content = timer and layoutEditor.timers or floatingEditor
        side.previousView, side.content = layoutEditor.view, content
        if timer then
            layoutEditor.SelectTimer(key)
            side.title:SetText("Cooldowns & timers")
        else
            layoutEditor.view = view
            if view == "units" then layoutEditor.sections[editedBar].selectFrame(key) end
            side.title:SetText(view == "units" and "Unit frames" or view == "loot" and "Loot rolls" or "Action bar")
            combatGrid.editToggle:Hide()
        end
        content:ClearAllPoints()
        content:SetParent(side.body)
        content:SetPoint("TOPLEFT", side.body, "TOPLEFT", 0, timer and 0 or 62)
        content:SetPoint("BOTTOMRIGHT", side.body, "BOTTOMRIGHT")
        local x = frame:GetCenter()
        local edge = x and x * frame:GetEffectiveScale() < Dock.Canvas:GetWidth() * Dock.Canvas:GetEffectiveScale() / 2
            and "RIGHT" or "LEFT"
        side:ClearAllPoints()
        side:SetPoint(edge, Dock.Canvas, edge, edge == "LEFT" and 12 or -12, 0)
        self:Refresh(settings)
        side.scroll:SetVerticalScroll(0)
        side:Show()
    end)
end

local function Build()
    local _, class = UnitClass("player")
    local hasPet = class == "HUNTER" or class == "WARLOCK"
    panel = CreateFrame("Frame", nil, Dock.Canvas)
    panel:Hide()
    panel:SetFrameStrata("DIALOG")
    Dock.Theme.PaintPanel(panel)
    panel:EnableMouse(true)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:SetDontSavePosition(true)

    local title = CreateFrame("Frame", nil, panel)
    Place(title, panel, 0, 0, windowWidth - 410, 38)
    title:EnableMouse(true)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnDragStart", function()
        panelDragging = true
        panel:StartMoving()
    end)
    title:SetScript("OnDragStop", StopPanelDrag)
    panel:HookScript("OnHide", function()
        StopPanelDrag()
        if Options.layoutPreview then return end
        Options.SetLayoutPreview(nil)
        Dock.TimerVisibility:SetSelectedPreview(nil)
    end)
    Label(title, "ForeverDock Options", 14, 11, windowWidth - 428, "GameFontNormal")
    UI.quiet(panel, "Reset window position", windowWidth - 250, 9, 165, function()
        settings.optionsPosition = nil
        PositionPanel(anchorRect)
    end)
    Button(panel, "Close", windowWidth - 74, 9, 60, function() Options:Close() end)
    local horizontal = panel:CreateTexture(nil, "ARTWORK")
    Place(horizontal, panel, 12, 38, windowWidth - 24, 1)
    Dock.Theme.Color(horizontal, "SetColorTexture", "accent", 0.71, 0.47, 0.24, 0.48)
    local vertical = panel:CreateTexture(nil, "ARTWORK")
    vertical:SetPoint("TOPLEFT", panel, "TOPLEFT", sidebarWidth, -pageOffset)
    vertical:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", sidebarWidth, 12)
    vertical:SetWidth(1)
    Dock.Theme.Color(vertical, "SetColorTexture", "accent", 0.71, 0.47, 0.24, 0.48)

    local y = pageOffset
    for _, section in ipairs(sections) do
        Label(panel, section[1], 16, y, sidebarWidth - 25, "GameFontNormal")
        y = y + 22
        for i = 2, #section do
            local key, title = unpack(section[i])
            if key == "class" and hasPet then title = "Class & pet controls" end
            local tab = UI.navigation(panel, title, 12, y, sidebarWidth - 22, function() SetPage(key) end)
            local marker = tab:CreateTexture(nil, "OVERLAY")
            marker:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -3)
            marker:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 2, 3)
            marker:SetWidth(3)
            Dock.Theme.Color(marker, "SetColorTexture", "highlight", 0.95, 0.80, 0.48, 1)
            local scroll, frame = CreatePageScroll()
            Label(frame, title, 14, 7, panelWidth - 28, "GameFontNormalLarge")
            -- Chat's first section already draws the line under its page title.
            if key ~= "chat" then Divider(frame, 34) end
            local sectionPage = { scroll = scroll, frame = frame, marker = marker, tab = tab }
            pages[key] = sectionPage
            if key == "chat" or key == "tracker" or key == "minimap" or key == "meter" or key == "tooltips" then
                local body = CreateFrame("Frame", nil, frame)
                body:SetAllPoints(frame)
                sectionPage.body = body
                local hint = key == "tracker" and "Turn on the dock quest tracker to show the current quest and player information."
                    or "Enable this panel to manage it with ForeverDock."
                sectionPage.offHint = Label(frame, hint, 14, 53, 408)
                sectionPage.offHint:SetHeight(32)
                Label(frame, "Enabled", 300, 7, 58)
                sectionPage.toggle = Switch(frame, 364, 6, function()
                    Dock:SetComponentEnabled(key, not Dock.Layout.Managed(settings, key))
                end)
            end
            y = y + 23
        end
        y = y + 4
    end

    local groups = {}
    for _, group in ipairs(Dock.Appearance.Groups) do groups[group.key] = group end
    refreshAssignments = BuildAssignments(pages.assign.frame)
    refreshQuick = BuildQuickPage(pages.quick.frame)
    Options.BuildFonts(pages.appearance.frame)
    pages.immersive.height = BuildImmersivePage(pages.immersive.frame)
    BuildCenterPage(pages.center.frame, groups)
    BuildDockedSection(pages.center.frame)
    pages.party.height = BuildPartyPage(pages.party.frame)
    if hasPet then
        local pets = CreateFrame("Frame", nil, pages.class.frame)
        Place(pets, pages.class.frame, 0, 100, panelWidth, 440)
        pages.class.height = 100 + Options:BuildPetControls(pets)
    end
    local timers = CreateFrame("Frame", nil, pages.timers.frame)
    Place(timers, pages.timers.frame, 0, 46, panelWidth, 1)
    pages.timers.height = 46 + BuildTimerControls(timers)
    timers:SetHeight(pages.timers.height - 46)
    pages.minimap.height = BuildMinimapPage(pages.minimap.body, groups)
    pages.meter.height = BuildMeterPage(pages.meter.body, groups)
    pages.tooltips.height = BuildTooltipPage(pages.tooltips.body)
    pages.combat.height = BuildCombatPage(pages.combat.frame, groups)
    Options.BuildSituationalFrameSection(pages.units.frame)
    pages.units.height = 650
    pages.chat.height = BuildChatPage(pages.chat.body, groups)
    pages.tracker.height = BuildTrackerPage(pages.tracker.body, groups)
    pages.objective.height = BuildObjectivePage(pages.objective.frame)
    BuildCombatGridPage()
    BuildOpacityEditor()
    panel:RegisterEvent("PLAYER_REGEN_ENABLED")
    panel:RegisterEvent("PLAYER_REGEN_DISABLED")
    panel:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            Dock.Heading:Edit()
            Options.SetLayoutPreview(nil)
            Dock.TimerVisibility:SetSelectedPreview(nil)
        end
        if self:IsShown() then Options:Refresh(settings) end
    end)
    SetPage("quick")
end

function Options:RefreshTheme()
    if themePicker then themePicker:Update() end
    if Options.RefreshFonts then Options.RefreshFonts() end
    if quickThemePicker then quickThemePicker:Update() end
    for key, button in pairs(windowSkinToggles) do
        Dock.Theme.SetSwitch(button, Dock.WindowSkins:Wanted(key))
    end
    if minimapHint then minimapHint:SetText(Dock.Minimap:Hint()) end
    if headerSide and settings and settings.minimapLayout then
        local layout = settings.minimapLayout
        for _, field in ipairs(Dock.MinimapLayout.Fields) do
            local value = layout[field[1]]
            local key = field[1]
            if key == "right" or key == "top" or key == "offset" then
                UI.SetRelative(minimapCounters[key], value, defaultLayout.minimapLayout[key], field[4], field[5])
            else
                local fast = (key == "width" or key == "gap") and 5 or 10
                UI.SetCounter(minimapCounters[key], value, field[4], field[5], fast, key == "width" and "%" or "")
            end
        end
        headerSide:SetDefaultText(layout.below and "Below map" or "Above map")
        headerSide:Update()
        moveMap:SetText(Dock.MinimapLayout:IsMoving() and "Lock position" or "Move minimap")
        moveMap:SetEnabled(Dock.MinimapLayout:IsActive())
    end
end

function layoutEditor.CanPreview(role)
    if Dock.LootRolls:CanPreview(role) and settings.lootPreview ~= false then return true end
    if Dock.Bars:GetCombatContainer(role) then return true end
    for _, entry in ipairs(Dock.SituationalFrames.Entries) do
        if Dock.SituationalFrames:Follows(settings, entry, role) then return true end
    end
    local timers = Dock.TimerVisibility
    local follow = role == "offense" and "enemy" or "friendly"
    for _, display in ipairs(timers.displays) do
        local key = display.key
        if timers:Get(key) == follow and timers:HasLayout(key) then return true end
    end
    return false
end

local function RefreshFloatingPage()
    local enabled = settings.offenseBarEnabled or settings.healingBarEnabled
    local switching = enabled and settings.floatingDisplay == "targets"
    if lastOffensiveEnabled == nil and not settings.offenseBarEnabled and settings.healingBarEnabled then
        editedBar = "healing"
    end
    local editingActive = Dock.Layout.RoleEnabled(settings, editedBar)
    local hintY = switching and 407 or (enabled and 134 or 104)
    local setupY = hintY + 47
    local offset = setupY + 65
    if offset ~= floatingEditorOffset then
        layoutEditor.setup:ClearAllPoints()
        layoutEditor.setup:SetPoint("TOPLEFT", pages.combat.frame, "TOPLEFT", 0, -setupY)
        layoutEditor.setup:SetPoint("BOTTOMRIGHT", pages.combat.frame, "BOTTOMRIGHT")
        floatingEditorOffset = offset
    end
    for role, toggle in pairs(enableBars) do
        local on = Dock.Layout.RoleEnabled(settings, role)
        Dock.Theme.SetSwitch(toggle, on)
    end
    if lastOffensiveEnabled ~= settings.offenseBarEnabled or lastSupportEnabled ~= settings.healingBarEnabled then
        floatingDisplayDropdown:SetupMenu(floatingDisplayDropdown.populateChoices)
        for _, menu in pairs(targetDropdowns) do menu:SetupMenu(menu.populateChoices) end
        lastOffensiveEnabled, lastSupportEnabled = settings.offenseBarEnabled, settings.healingBarEnabled
    end
    visibilityControls:SetShown(enabled)
    targetRules:SetShown(switching)
    if switching then
        layoutEditor.activation:Update()
        layoutEditor.fallback:Update()
        layoutEditor.activationHint:SetText(settings.floatingActivation == "follow"
            and (settings.centerBattleOnEnemy and "Centre dock activates in combat or when you select a living enemy."
                or "Centre dock activates in combat only.")
            or "This setting is independent of Centre dock.")
    end
    visibilityHint:ClearAllPoints()
    visibilityHint:SetPoint("TOPLEFT", pages.combat.frame, "TOPLEFT", 14, -hintY)
    local hint
    if not enabled then
        hint = "Both bars are off. Turn one on to edit its actions, or choose Unit frames to set those up separately."
    elseif switching then
        local offensive = settings.offenseBarEnabled and settings.floatingCombat.offense
        local support = settings.healingBarEnabled and settings.floatingCombat.healing
        if (settings.floatingCombat.offense or settings.floatingCombat.healing) and not (offensive or support) then
            hint = "The selected bar is switched off. No bar will appear."
        elseif offensive and support then
            hint = "Keep the last bar shown in this fight. Start with Offensive if neither bar has appeared yet."
        elseif offensive or support then
            hint = "Use the " .. (offensive and "Offensive" or "Support") .. " bar until a target selects another bar or combat ends."
        else
            hint = "Neither bar appears without a matching target."
        end
    elseif settings.floatingDisplay == "always" then
        hint = "Enabled action bars are always shown."
    elseif settings.floatingDisplay == "rules" then
        hint = "This single bar follows its opacity rules. Set an opacity to 0% to hide it."
    else
        hint = "Only the chosen action bar is always shown."
    end
    if not Dock:CanEditFloatingOpacity() then hint = "Finish combat or Edit Mode before editing or previewing this layout." end
    visibilityHint:SetText(hint)
    local editing = Options.layoutPreview
    combatGrid.editToggle.selection:SetShown(not not editing)
    local hasPreview = editing or layoutEditor.CanPreview(editedBar)
    combatGrid.editToggle:SetText(hasPreview and "Edit layout" or "Nothing to edit")
    combatGrid.editToggle:SetEnabled(not not hasPreview and Dock:CanEditFloatingOpacity())
    local barView = layoutEditor.view == "bar"
    layoutEditor.loot:SetShown(layoutEditor.view == "loot")
    if layoutEditor.view == "loot" then layoutEditor.RefreshLoot() end
    Dock.LootRolls:RefreshPreview()
    for role, tab in pairs(layoutEditor.tabs) do
        tab.indicator:SetShown(role == editedBar)
        tab.selection:SetShown(role == editedBar)
    end
    for view, tab in pairs(layoutEditor.detailTabs) do tab.indicator:SetShown(view == layoutEditor.view) end
    floatingEditor.sourceLabel:SetShown(barView)
    sourceDropdown:SetShown(barView)
    floatingControls:SetShown(editingActive and barView)
    inactiveBarHint:SetShown(barView and not editingActive)
    for _, role in ipairs({"offense", "healing"}) do
        local section = layoutEditor.sections[role]
        section.frame:SetShown(role == editedBar and layoutEditor.view == "units")
        if section.frame:IsShown() then section.refresh() end
    end
    local factor = Dock.Layout.SituationalTransform(settings, editedBar)
    local size, editable = math.floor(factor * 100 + 0.5), Dock:CanEditFloatingOpacity()
    layoutEditor.reset:SetEnabled(editable)
    layoutEditor.follow:SetEnabled(editable)
    Dock.Theme.SetSwitch(layoutEditor.follow, settings[editedBar .. "FollowDock"] ~= false)
    if editing then layoutEditor.toolbar.rows:Update() end
    UI.SetCounter(layoutEditor.scale, size, 50, 150, 5, "%", editable)
    if editing then UI.SetCounter(layoutEditor.toolbar.scale, size, 50, 150, 5, "%", editable) end
    appearanceRows.combat.label:SetText("Opacity when shown")
    floatingOpacityHint:SetText(editing and "The preview shows this bar at full opacity." or FloatingPreview() and "Always show bypasses opacity rules."
        or "An opacity of 0% hides the bar and releases its keybindings.")
    floatingDisplayDropdown:Update()
    if switching then
        for _, dropdown in pairs(targetDropdowns) do
            dropdown:Update()
        end
    end
end

local function RefreshSourceMenus()
    local ownersChanged = false
    for _, bar in ipairs(Dock.Layout.AssignableBars) do
        local owner = Dock.Layout.GetBarOwner(settings, bar)
        local available = not not Dock:GetActionBarAvailability(bar)
        if sourceOwners[bar] ~= owner or sourceAvailability[bar] ~= available then
            sourceOwners[bar], sourceAvailability[bar] = owner, available
            ownersChanged = true
        end
    end
    if ownersChanged or lastSourceRole ~= editedBar then
        sourceDropdown:SetupMenu(FloatingSourceMenu)
        lastSourceRole = editedBar
    end
    sourceDropdown:Update()
    refreshAssignments(ownersChanged)
    if ownersChanged then
        for _, row in pairs(dockedRows) do row.assignment:SetupMenu(row.assignmentMenu) end
    end
end

local function RefreshChatPage()
    local chat = Dock.Chat
    local native = chat:IsNativeChat()
    local keep = chat:GetKeepMessagesVisible()
    Dock.Theme.SetSwitch(keepMessagesVisible, keep == true)
    keepMessagesVisible:SetEnabled(keep ~= nil)
    Dock.Theme.SetSwitch(compactChannelLabels, chat:CompactChannelLabelsEnabled())
    Dock.Theme.SetSwitch(chatNativeFormat.fullLabels, chat:FullChatShortLabelsEnabled())
    local canFormat = native and Dock.ChatFormat:SupportsSenderFormatting()
    Dock.Theme.SetSwitch(playerLevels, canFormat and chat:PlayerLevelsEnabled())
    playerLevels:SetEnabled(not not canFormat)
    Dock.Theme.SetSwitch(classColours, canFormat and chat:ClassColoursEnabled())
    classColours:SetEnabled(not not canFormat)

    local profile = settings.appearance.chat
    for condition, controls in pairs(chatConditions) do
        local rule = FindRule(profile, condition)
        local saved = condition == "hover" and (profile.hoverOpacity or 100) or (profile.wakeOpacity or 100)
        local opacity = rule and rule.opacity or saved
        Dock.Theme.SetSwitch(controls.toggle, rule ~= nil)
        UI.SetCounter(controls.opacity, opacity, 0, 100, 10, "%", rule ~= nil)
    end
    local first = profile.rules[1]
    chatPriority:SetText(first and (ruleEditor.labels[first.condition] .. " first") or "Base opacity only")
    pages.chat.height = PositionChatSections(native)
    local wakeEnabled = chat:NotificationsEnabled()
    notificationTabs:SetEnabled(wakeEnabled and #chat:GetNotificationTabs() > 0)
    Options:RefreshChatTabChoices()
    wakeSources:SetEnabled(wakeEnabled)
    wakeSources:Update()
    local hold = chat:GetNotificationHold()
    local minimum, maximum = unpack(chat.NotificationHoldLimits)
    UI.SetCounter(notificationHold, hold, minimum, maximum, 5, " s", wakeEnabled)
    local overrides = 0
    for key, row in pairs(timingRows) do
        local seconds = chat:GetNotificationHold(key)
        local custom = profile.wakeDurations[key] ~= nil
        if custom then overrides = overrides + 1 end
        UI.SetCounter(row.counter, seconds, minimum, maximum, 5, " s")
        row.reset:SetEnabled(custom)
        row.reset:SetText(custom and "Use default" or "Default")
    end
    timingToggle:SetExpanded(timingDetails:IsShown())
    timingToggle:SetText(("By type (%d)"):format(overrides))

    local compactAvailable = chat:CanUseCompactChat()
    local compactActive = compactAvailable and chat:GetIdleMode() ~= "full"
    local feedEditable = compactActive and wakeEnabled
    chatIdleMode:Update()
    chatIdleMode:SetEnabled(compactAvailable)
    chatIdleMode:SetDefaultText(compactAvailable and "Choose a mode" or "Full Chat")
    local compactHold = chat:GetCompactFullHold()
    local minHold, maxHold = unpack(chat.CompactHoldLimits)
    UI.SetCounter(compactChatHold, compactHold, minHold, maxHold, 5, " s", compactActive)
    expandedRetention:Update()
    local _, seconds = chat:GetExpandedLifetime()
    local minExpanded, maxExpanded = unpack(chat.ExpandedHoldLimits)
    UI.SetCounter(expandedHold, seconds, minExpanded, maxExpanded, 5, " s")
    compactChatSources:SetEnabled(feedEditable)
    local feedSize, feedMin, feedMax, matchesChat = chat:GetCompactFeedFontSize()
    UI.SetCounter(compactFeedSize, feedSize, feedMin, feedMax, 2, "", feedEditable)
    compactFeedMatch:SetText(matchesChat and "Matching chat" or "Match chat")
    compactFeedMatch:SetEnabled(feedEditable and feedSize ~= nil and not matchesChat)


    local height, minimumHeight, maxHeight = Dock.Layout.GetChatHeight(
        Dock.Canvas:GetWidth(), Dock.Canvas:GetHeight(), settings.chatHeight)
    UI.SetCounter(chatHeight, height, minimumHeight, maxHeight, 10)
    local size, minSize, maxSize = chat:GetMessageFontSize()
    UI.SetCounter(chatFontSize, size, minSize, maxSize, 2)

    local geometryChanged = false
    for _, field in ipairs(chat.GeometryFields) do
        local editable = chat:CanAdjustGeometry(field.key)
        local value = chat:GetGeometryValue(field.key)
        UI.SetCounter(chatGeometryRows[field.key], editable and value or nil, field.minimum, field.maximum, 5)
        local saved = settings.chatGeometry[field.key] or field.default
        local baseline = defaultLayout.chatGeometry[field.key] or field.default
        if saved ~= baseline then geometryChanged = true end
    end
    resetChatGeometry:SetEnabled(geometryChanged)
end

function Options:Refresh(currentSettings, rect, layout)
    settings = currentSettings
    if rect then anchorRect = rect end
    if layout then currentLayout = layout end
    if not panel then return end

    if self.RefreshMeterPage then self.RefreshMeterPage() end
    if self.RefreshPetControls then self.RefreshPetControls() end
    for key, section in pairs(pages) do
        if section.toggle then
            local on = Dock.Layout.Managed(settings, key)
            if not on and key == activePage then CloseOpacityRules() end
            section.body:SetShown(on)
            if key == "tooltips" then section.offHint:SetText(TooltipPlacementWarning() or "WoW controls tooltips.") end
            section.offHint:SetShown(not on)
            Dock.Theme.SetSwitch(section.toggle, on)
        end
    end
    RefreshFloatingPage()
    if activePage == "units" then
        if self.framePreview and settings[self.framePreview .. "Visibility"] == "off" then
            self.framePreview = nil
            Dock.SituationalFrames:SetPreview(nil)
        end
        layoutEditor.sections.standalone.refresh()
    end
    refreshQuick()
    refreshImmersive()
    RefreshSourceMenus()
    local unified = settings.centerVisibilityMode == "unified"
    self:RefreshTheme()
    local opacity = Dock.Tooltip:GetOpacity()
    UI.SetCounter(tooltipOpacity, opacity, 0, 100, 10, "%")
    centerMode:Update()
    classControlsMode:Update()
    classControlsMode:SetEnabled(Dock:CanEditFloatingOpacity())
    Dock.Theme.SetSwitch(partyCompassToggle, settings.partyCompassEnabled ~= false)
    local compass = Dock.PartyCompass
    for key, control in pairs(partyControls) do Dock.Theme.SetSwitch(control, settings[key] ~= false) end
    Dock.Theme.SetSwitch(partyArrowColours, compass:GetClassColours())
    local letters, badgeSize = compass:GetNameLetters(), compass:GetSizePercent()
    UI.SetCounter(partyNameLength, letters, 0, 8, 1, "", true, 1, "letters")
    UI.SetCounter(partyBadgeSize, badgeSize, 75, 150, 5, "%")
    classControlsHint:SetText(settings.classControlsMode == "native" and "WoW handles placement for this character."
        or Dock.ClassControls:GetDescription())
    wholeOpacity:SetShown(unified)
    partOpacity:SetShown(not unified)
    if editingAppearance and ((activePage == "center" and (editingAppearance == "center") ~= unified)
        or (activePage == "combat" and not floatingControls:IsShown())) then
        CloseOpacityRules()
    end
    RefreshRuleEditor()
    refreshDockedSection()
    for _, update in pairs(questControls) do update() end
    for _, dropdown in ipairs(timerDropdowns) do dropdown:Update() end
    if Options.RefreshTimerControls then Options.RefreshTimerControls() end
    for key, row in pairs(appearanceRows) do
        local scope = ResolveAppearanceKey(key)
        local appearance = settings.appearance[scope]
        local editable = CanEditAppearance(scope)
        UI.SetCounter(row.base, appearance.base, Dock.Appearance.Minimum(scope), 100, 10, "%", editable)
        local expanded = editingAppearance == key
        row.rules:SetExpanded(expanded)
        row.rules:SetText(("Rules (%d)"):format(#appearance.rules))
        row.rules:SetEnabled(expanded or not not editable)
    end
    RefreshChatPage()

    local centerGap, upperCenterGap = settings.centerGap, settings.upperCenterGap
    UI.SetCounter(upperGap, upperCenterGap, 0, 2, 0.25, " slots", true, 0.05)
    UI.SetCounter(lowerGap, centerGap, 0, 2, 0.25, " slots", true, 0.05)
    local profile = FloatingSettings()
    local offsets = currentLayout and (editedBar == "healing" and currentLayout.healingOffsets
        or currentLayout.combatOffsets)
    local baseline = editedBar == "healing" and defaultLayout.healingBar or defaultLayout
    local function SetOffset(counter, axis, value, origin, minimum, maximum)
        local bounds = offsets and offsets[axis]
        if bounds then
            value, minimum, maximum = bounds.current, bounds.minimum, bounds.maximum
        end
        UI.SetRelative(counter, value, origin, minimum, maximum)
    end
    local halfWidth = math.floor(Dock.Canvas:GetWidth() / 2)
    SetOffset(verticalOffset, "y", profile.combatOffset or 0, baseline.combatOffset, -64, math.floor(Dock.Canvas:GetHeight() * 0.65))
    SetOffset(horizontalOffset, "x", profile.combatXOffset or 0, baseline.combatXOffset, -halfWidth, halfWidth)
    Dock.Theme.SetSwitch(combatBackground, profile.combatBackground == true)

    local limits = Dock.Layout.DockedBarLimits
    for key, row in pairs(dockedRows) do
        local bar = Dock.Layout.GetDockedBar(settings, key)
        row.assignment:SetDefaultText("Action Bar " .. bar.bar)
        row.assignment:Update()
        Dock.Theme.SetSwitch(row.hideEmpty, bar.hideEmpty)
        UI.SetCounter(row.count, bar.count, limits.count[1], limits.count[2], 1)
        UI.SetCounter(row.size, bar.size, limits.size[1], limits.size[2], 5, "%")
        UI.SetCounter(row.padding, bar.padding, limits.padding[1], limits.padding[2], 5)
    end
    RefreshCombatGrid()
    layoutEditor.FitInspector()
    UpdatePanelSize()
end

function Options:EditMeter()
    if not Dock:CanEditFloatingOpacity() or self.layoutPreview or Dock.MeterSizing:IsEditing() then return end
    if not panel then Build() end
    self:Refresh(settings, anchorRect, currentLayout)
    self.OpenMeterEditor()
end

function Options:Toggle(rect, currentSettings)
    settings = currentSettings
    anchorRect = rect
    if not panel then Build() end
    Dock.MeterSizing:Discard()
    if self.layoutPreview then
        Options.SetLayoutPreview(nil)
        self:Refresh(settings)
    elseif panel:IsShown() then
        self:Close()
    else
        SetPage("quick")
        self:Refresh(currentSettings, rect)
        panel:Show()
    end
end

function Options:Close()
    Dock.MeterSizing:Discard()
    if self.layoutPreview then Options.SetLayoutPreview(nil) end
    if panel then
        CloseOpacityRules()
        Dock.MinimapLayout:SetMoving(false)
        panel:Hide()
    end
end
