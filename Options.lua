local _, Dock = ...
local defaultLayout = Dock.Defaults.Layout
local Options = {}
Dock.Options = Options

local panelWidth, sidebarWidth, scrollGutter = 436, 154, 30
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
    { "Dock", { "quick", "Quick setup" }, { "center", "Center dock" }, { "immersive", "Immersive Mode" }, { "assign", "Bar assignments" },
        { "combat", "Situational layouts" }, { "party", "Party tracker" } },
    { "Panels", { "chat", "Chat" }, { "tracker", "Quest tracker module" }, { "objective", "Objective tracker" }, { "minimap", "Minimap" },
        { "meter", "Damage meter" }, { "tooltips", "Tooltips" } },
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
local compactDetails, incomingDetails, incomingHint, opacityPanel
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
local enableBars, combatToggles = {}, {}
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
local floatingDisplayLabels = { always = "Always show enabled bars", targets = "Target and combat settings", rules = "Opacity rules only", offense = "Always show Offensive", healing = "Always show Support" }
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
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
    Place(label, parent, x, y, width, 20)
    label:SetJustifyH(justify or "LEFT")
    Dock.Theme.Color(label, "SetTextColor", font and "highlight" or "text", unpack(font and gold or ivory))
    label:SetText(text)
    return label
end

local function RelativeOffset(value, baseline, minimum, maximum)
    if minimum then baseline = math.max(minimum, math.min(maximum, baseline)) end
    local delta = value - baseline
    return delta == 0 and "0" or ("%+g"):format(delta)
end

local function Divider(parent, y)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    Place(rule, parent, 14, y, panelWidth - 28, 1)
    Dock.Theme.Color(rule, "SetColorTexture", "accent", 0.71, 0.47, 0.24, 0.48)
end

local function Button(parent, text, x, y, width, click)
    local button = Dock.Theme.Button(parent)
    Place(button, parent, x, y, width, 22)
    button:SetText(text)
    button:SetScript("OnClick", click)
    return button
end

local function AddSkinToggle(page, key, x, y, width)
    local button = Button(page, "", x, y, width, function()
        Dock:SetWindowSkinEnabled(key, not Dock.WindowSkins:Wanted(key))
    end)
    windowSkinToggles[key] = button
    return button
end

local function Counter(parent, x, y, width, adjust)
    local buttonWidth = 22
    return {
        down = Button(parent, "-", x, y, buttonWidth, function() adjust(-1) end),
        value = Label(parent, "", x + buttonWidth, y + 1, width - 2 * buttonWidth, nil, "CENTER"),
        up = Button(parent, "+", x + width - buttonWidth, y, buttonWidth, function() adjust(1) end),
    }
end

local function SetCounter(counter, display, canDecrease, canIncrease)
    counter.value:SetText(display)
    counter.down:SetEnabled(canDecrease)
    counter.up:SetEnabled(canIncrease)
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
    panelHeight = math.max(425, math.min(desired, Dock.Canvas:GetHeight() - 24))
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
    row.rules:SetText(("Rules (%d)"):format(#profile.rules))
    SetRuleSpace(row, 0)
    editingAppearance, ruleEditor.height = nil, 0
    ruleEditor.moreExpanded = false
    ruleEditor.frame:Hide()
end

function Options.SetLayoutPreview(role)
    if role and not Dock:CanEditFloatingOpacity() then return false end
    Dock.Bars:SetEditingRole(role and Dock.Bars:GetCombatContainer(role) and role or nil)
    Options.layoutPreview = role
    Dock.TimerVisibility:SetLayoutPreview(role)
    Dock.SituationalFrames:SetPreview(role)
    return true
end

local function SetPage(page)
    if activePage == "combat" and page ~= "combat" and Options.layoutPreview then
        Options.SetLayoutPreview(nil)
    end
    if activePage == "combat" and page ~= "combat" then Dock.TimerVisibility:SetSelectedPreview(nil) end
    CloseOpacityRules()
    activePage = page
    for key, section in pairs(pages) do
        section.scroll:SetShown(key == page)
        section.marker:SetShown(key == page)
    end
    if page == "center" then refreshDockedSection() end
    if page == "chat" then Options:RefreshChatTabChoices() end
    if page == "combat" then Options:Refresh(settings) end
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
            SetCounter(row.opacity, rule.opacity .. "%", editable and rule.opacity > minimum,
                editable and rule.opacity < 100)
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
        ruleEditor.more:SetText(ruleEditor.moreExpanded and "Fewer conditions" or "More conditions")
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
        note = "On matching messages uses the Incoming messages switch."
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
        local scroll = pages[activePage].scroll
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
        base = Counter(frame, 246, 0, 78, function(step)
            local scope = ResolveAppearanceKey(key)
            Dock:SetBaseOpacity(scope, settings.appearance[scope].base + 5 * step)
        end),
        rules = Button(frame, "", 344, 0, 78, function() ToggleOpacityRules(key) end),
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
    ruleEditor.more = Button(page, "More conditions", 30, 28, 142, function()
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
            opacity = Counter(frame, 206, 0, 80, function(step)
                local key = ResolveAppearanceKey(editingAppearance)
                local rule = FindRule(settings.appearance[key], id)
                if rule then Dock:SetOpacityRule(key, id, rule.opacity + 5 * step) end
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

local function ThemeDropdown(page, x, y, width)
    local picker = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(picker, page, x, y, width, 22)
    picker:SetupMenu(function(_, description)
        local function IsSelected(id) return settings.theme == id end
        local function Select(id) Dock:SetTheme(id) end
        for _, choice in ipairs(Dock.Theme.Choices) do
            description:CreateRadio(choice.label, IsSelected, Select, choice.id)
        end
    end)
    return picker
end

local function BuildCenterPage(page, groups)
    Label(page, "Dock theme", 14, 43, 123)
    themePicker = ThemeDropdown(page, 140, 42, 190)
    Label(page, "Also applies to windows with ForeverDock styling enabled.", 14, 70, 408)
    Divider(page, 100)
    Label(page, "Class controls", 14, 114, 123)
    classControlsMode = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(classControlsMode, page, 140, 113, 200, 22)
    classControlsMode:SetupMenu(function(_, menu)
        local function selected(value) return settings.classControlsMode == value end
        local function choose(value) Dock:SetClassControlsMode(value) end
        menu:CreateRadio("On the dock (automatic)", selected, choose, "auto")
        menu:CreateRadio("Use WoW placement", selected, choose, "native")
    end)
    classControlsHint = Label(page, "", 14, 139, 408)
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
        { "immersiveFollowCenterTarget", "Follow Center dock’s enemy-target rule", true,
            "Show battle rows for a living enemy if Center dock is set to do so." },
        { "immersivePauseInCombat", "Pause Immersive Mode in combat", true,
            "Use your usual combat layout, then resume Immersive Mode when combat ends." },
        { "immersiveWakeChat", "Show incoming messages in Chat feed", true },
        { "immersiveKeepMinimap", "Keep minimap visible", false },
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
    local detail = Label(page, "Chat feed uses your existing message filters and wake timers while chat is hidden.", 14, y + 4, 408)
    detail:SetHeight(34)
    refreshImmersive = function()
        for _, update in ipairs(switches) do update() end
    end
    return y + 44
end

local function BuildPartyPage(page)
    local compass = Dock.PartyCompass
    Label(page, "Show party tracker", 14, 45, 175)
    partyCompassToggle = Button(page, "", 204, 44, 90, function()
        Dock:SetPartyCompassEnabled(settings.partyCompassEnabled == false)
    end)
    Label(page, "Shows up to four badges above health and mana.", 14, 74, 408)
    Divider(page, 103)
    Label(page, "Class-colored arrows", 14, 119, 180)
    partyArrowColours = Button(page, "", 204, 118, 90, function()
        compass:SetClassColours(not compass:GetClassColours())
        Options:Refresh(settings)
    end)
    Label(page, "Maximum name letters", 14, 151, 180)
    partyNameLength = Counter(page, 204, 150, 104, function(step)
        local current = compass:GetNameLetters()
        local nextLimit = current == 0 and 3 or current + step
        compass:SetNameLetters(nextLimit < 3 and 0 or nextLimit)
        Options:Refresh(settings)
    end)
    Label(page, "Badge size", 14, 183, 180)
    partyBadgeSize = Counter(page, 204, 182, 104, function(step)
        compass:SetSizePercent(compass:GetSizePercent() + step * 5)
        Options:Refresh(settings)
    end)
    Label(page, "Drag one party badge onto another to swap their positions.", 14, 218, 408)
    return 250
end

function Options:BuildPetControls(page)
    local rows = {}
    local y = 45
    local function AddGroup(title, key, layoutKey)
        Label(page, title, 14, y, 215, "GameFontNormal")
        local reset = Button(page, "Reset placement", 256, y - 2, 140, function()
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
            local counter = Counter(page, 195, y, 115, function(direction)
                local value, low, high = Bounds()
                local step = field == "Scale" and 5 or (IsShiftKeyDown() and 20 or 1)
                Dock:SetCompanionPlacement(key, field, math.max(low, math.min(high, value + step * direction)))
            end)
            rows[#rows + 1] = function()
                local editable = Dock:CanEditFloatingOpacity() and
                    (key ~= "petCommands" or settings.classControlsMode ~= "native")
                local value, low, high = Bounds()
                local display = field == "Scale" and (value .. "%") or ("%+d"):format(value)
                SetCounter(counter, display, editable and value > low, editable and value < high)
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
    Label(page, "Positive offsets move right or up. Shift-click to move 20 at a time.", 14, y, 408)
    local placementHint = Label(page, "", 14, y + 28, 408)
    placementHint:SetHeight(34)
    local hint = Label(page, "Choose On the dock under Center dock → Class controls to move the command bar.", 14, y + 65, 400)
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
    Label(page, "Use dock theme", 14, 43, 146)
    AddSkinToggle(page, "meter", 164, 42, 85)
    Label(page, "Styles WoW’s built-in damage meter.", 14, 73, 408)
    Divider(page, 107)
    AddAppearanceHeading(page, 122)
    AddAppearanceRow(page, groups.meter, 147)
    local owner = page
    page = AfterAppearance(page, "meter")
    Divider(page, 200)
    Label(page, "Main window size", 14, 211, 150, "GameFontNormal")
    local sizing = Dock.MeterSizing
    local rows, pending = {}, {}
    local function RefreshSize()
        local editable, hint = sizing:Status()
        for key, counter in pairs(rows) do
            local value, low, high = sizing:Read(key)
            SetCounter(counter, value and tostring(value) or "—", editable and value and value > low,
                editable and value and value < high)
        end
        for key, marker in pairs(pending) do marker:SetShown(sizing:HasDraft(key)) end
        local changed = sizing:HasDraft()
        page.sizeHint:SetText(changed and "Apply before leaving this page, then save in WoW Edit Mode."
            or "Shift-click + or − to adjust by 10.")
        page.sizeStatus:SetText(hint)
        page.sizeEditor:SetText(changed and "Apply in WoW Edit Mode" or "Open WoW Edit Mode")
        page.sizeEditor:SetEnabled(sizing:CanOpenEditor() and (not changed or editable) or false)
    end
    for i, field in ipairs({ { "FrameWidth", "Width" }, { "FrameHeight", "Maximum height" } }) do
        local key, y = field[1], 243 + (i - 1) * 28
        Label(page, field[2], 14, y + 1, 140)
        pending[key] = Label(page, "Pending", 287, y + 1, 100, "GameFontNormalSmall")
        rows[key] = Counter(page, 164, y, 115, function(step)
            sizing:Adjust(key, step * (IsShiftKeyDown() and 10 or 1))
            RefreshSize()
        end)
    end
    page.sizeEditor = Button(page, "Open WoW Edit Mode", 164, 300, 180, function() sizing:OpenEditor() end)
    page.sizeHint = Label(page, "", 14, 326, 408)
    page.sizeStatus = Label(page, "", 14, 350, 408)
    Label(page, "The themed window grows with the visible rows up to this height.", 14, 375, 408)
    owner:HookScript("OnShow", RefreshSize)
    owner:HookScript("OnHide", function() sizing:Discard() end)
    for _, event in ipairs({ "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "ADDON_LOADED" }) do
        owner:RegisterEvent(event)
    end
    owner:SetScript("OnEvent", function(self, event, name)
        if self:IsVisible() and (event ~= "ADDON_LOADED" or name == "Blizzard_DamageMeter") then RefreshSize() end
    end)
    RefreshSize()
    return 402
end

local function BuildTooltipPage(page)
    Label(page, "Use dock theme", 14, 43, 146)
    AddSkinToggle(page, "tooltips", 164, 42, 85)
    Label(page, "Opacity", 14, 75, 146)
    local tooltip = Dock.Tooltip
    tooltipOpacity = Counter(page, 164, 74, 110, function(step)
        tooltip:SetOpacity(tooltip:GetOpacity() + 5 * step)
        Options:Refresh(settings)
    end)
    return 112
end

local function BuildMinimapPage(page, groups)
    Label(page, "Use ForeverDock minimap", 14, 43, 146)
    AddSkinToggle(page, "minimap", 164, 42, 85)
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
        local key, step = field[1], field[6]
        local y = sizingY + i * 26 + (i > 3 and 26 or 0)
        Label(page, field[2], 14, y, 170)
        minimapCounters[key] = Counter(page, 192, y, 148, function(delta)
            local multiplier = IsShiftKeyDown() and 10 or 1
            Dock.MinimapLayout:SetValue(key, settings.minimapLayout[key] + step * delta * multiplier)
            Options:RefreshTheme()
        end)
    end
    local placementY = sizingY + 52 + #Dock.MinimapLayout.Fields * 26
    Label(page, "Header placement", 14, placementY, 160)
    headerSide = Button(page, "", 192, placementY, 148, function()
        Dock.MinimapLayout:SetValue("below", not settings.minimapLayout.below)
        Options:RefreshTheme()
    end)
    moveMap = Button(page, "", 14, placementY + 32, 158, function()
        Dock.MinimapLayout:SetMoving(not Dock.MinimapLayout:IsMoving())
        Options:RefreshTheme()
    end)
    pages.minimap.scroll:HookScript("OnHide", function() Dock.MinimapLayout:SetMoving(false) end)
    owner:HookScript("OnShow", function() Options:RefreshTheme() end)
    return placementY + 66
end

local function MakeChatSection(page, title, height, headerHeight)
    local section = CreateFrame("Frame", nil, page)
    section:SetWidth(panelWidth)
    Divider(section, 0)
    Label(section, title, 14, 7, 312, "GameFontNormalSmall")
    local details = CreateFrame("Frame", nil, section)
    Place(details, section, 0, headerHeight or 34, panelWidth, height)
    details:Hide()
    return section, details
end

local function AddChatSection(page, title, height)
    local section, details = MakeChatSection(page, title, height)
    local toggle = Button(section, "Show", 344, 6, 78, function()
        details:SetShown(not details:IsShown())
        Options:Refresh(settings)
    end)
    chatSections[#chatSections + 1] = { details = details, toggle = toggle }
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
    compactDetails:SetShown(preview)
    compactDetails:SetHeight(compact and 35 or 28)
    compactHoverOptions:SetShown(compact)
    chatFeedHint:SetShown(feed)
    incomingHint:SetText(compact and "Matching messages can open a temporary feed."
        or feed and "Matching messages can appear in Chat feed."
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

    local y = 40 + (available and chatModeIntro:GetHeight() or 0)
    local function Position(details, headerHeight)
        local section = details:GetParent()
        local height = (headerHeight or 34) + (details:IsShown() and details:GetHeight() or 0)
        section:ClearAllPoints()
        Place(section, section:GetParent(), 0, y, panelWidth, height)
        y = y + height
    end
    Position(compactDetails)
    Position(incomingDetails, incomingHeaderHeight)
    if incoming or feed then
        messageTiming:ClearAllPoints()
        Place(messageTiming, messageTiming:GetParent(), 0, y, panelWidth, timingHeight)
        y = y + timingHeight
    end
    opacityPanel:ClearAllPoints()
    Place(opacityPanel, opacityPanel:GetParent(), 0, y, panelWidth, 1)
    local featureHeight = y
    chatProviderHint:SetShown(not native)
    chatNativeFormat:SetShown(native)
    chatFormatHint:SetShown(not native)
    chatNativeFormat:GetParent():SetHeight(native and 159 or 104)
    local buttons = appearanceRows.chatControls.frame
    local hasButtons = Dock.Chat:HasDockedControls()
    buttons:SetShown(hasButtons)
    if editingAppearance == "chatControls" and not hasButtons then CloseOpacityRules() end
    y = 177
    for _, section in ipairs(chatSections) do
        section.toggle:SetText(section.details:IsShown() and "Hide" or "Show")
        Position(section.details)
    end
    return featureHeight + y + 6
end

local function BuildChatPage(page, groups)
    chatModeIntro = CreateFrame("Frame", nil, page)
    Place(chatModeIntro, page, 0, 40, panelWidth, 102)
    Label(chatModeIntro, "Compact", 14, 0, 80, "GameFontNormalSmall")
    Label(chatModeIntro, "A small info panel with unread counts and player status.", 96, 0, 326)
    Label(chatModeIntro, "Incoming messages can appear briefly in Chat feed.", 96, 18, 326)
    Label(chatModeIntro, "Hover over the panel or press Enter for Full chat.", 96, 36, 326)
    Label(chatModeIntro, "Chat feed", 14, 58, 80, "GameFontNormalSmall")
    Label(chatModeIntro, "Shows messages from chosen sources together.", 96, 58, 326)
    Label(chatModeIntro, "Full chat", 14, 76, 80, "GameFontNormalSmall")
    Label(chatModeIntro, "WoW tabs, chat history, and input.", 96, 76, 326)

    local idleSection
    idleSection, compactDetails = MakeChatSection(page, "Default chat mode", 54)
    chatIdleMode = CreateFrame("DropdownButton", nil, idleSection, "WowStyle1DropdownTemplate")
    Place(chatIdleMode, idleSection, 246, 5, 176, 22)
    chatIdleMode:SetupMenu(function(_, menu)
        local function selected(mode)
            return mode == (Dock.Chat:CanUseCompactChat() and Dock.Chat:GetIdleMode() or "full")
        end
        local function choose(mode) Dock.Chat:SetIdleMode(mode) end
        menu:CreateRadio("Compact", selected, choose, "compact")
        menu:CreateRadio("Chat feed", selected, choose, "expanded")
        menu:CreateRadio("Full chat", selected, choose, "full")
    end)
    compactHoverOptions = CreateFrame("Frame", nil, compactDetails)
    Place(compactHoverOptions, compactDetails, 0, 0, panelWidth, 29)
    Label(compactHoverOptions, "Keep full chat after hover", 14, 1, 210)
    compactChatHold = Counter(compactHoverOptions, 246, 0, 110, function(step)
        Dock.Chat:SetCompactFullHold(Dock.Chat:GetCompactFullHold() + step)
    end)
    chatFeedHint = Label(compactDetails, "Press Enter to open full chat and type.", 14, 1, 408)

    local incomingSection
    incomingSection, incomingDetails = MakeChatSection(page, "Incoming messages", 158, incomingHeaderHeight)
    local incomingToggle = Button(incomingSection, "", 344, 6, 78, function()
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
    compactFeedSize = Counter(preview, 140, 51, 110, function(step)
        local size = Dock.Chat:GetCompactFeedFontSize()
        if size then Dock.Chat:SetCompactFeedFontSize(size + step) end
    end)
    compactFeedMatch = Button(preview, "Match chat", 259, 51, 95, function()
        Dock.Chat:SetCompactFeedFontSize(nil)
    end)

    messageTiming = CreateFrame("Frame", nil, page)
    Divider(messageTiming, 0)
    Label(messageTiming, "Message timing", 14, 6, 240, "GameFontNormalSmall")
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
    expandedHold = Counter(expandedTiming, 246, 0, 110, function(step)
        local retention, seconds = Dock.Chat:GetExpandedLifetime()
        Dock.Chat:SetExpandedLifetime(retention, seconds + step)
    end)

    alertTiming = CreateFrame("Frame", nil, messageTiming)
    alertDurationLabel = Label(alertTiming, "", 14, 1, 186)
    notificationHold = Counter(alertTiming, 205, 0, 94, function(step)
        Dock.Chat:SetNotificationHold(Dock.Chat:GetNotificationHold() + step)
    end)
    timingDetails = CreateFrame("Frame", nil, alertTiming)
    Place(timingDetails, alertTiming, 0, 50, panelWidth, 29 + 26 * #Dock.Chat.WakeSources)
    timingDetails:Hide()
    timingToggle = Button(alertTiming, "", 309, 0, 113, function()
        timingDetails:SetShown(not timingDetails:IsShown())
        Options:Refresh(settings)
    end)
    alertTimingHint = Label(alertTiming, "", 14, 25, 408)
    Label(timingDetails, "Override the default time for individual message types.", 14, 1, 408)
    for index, source in ipairs(Dock.Chat.WakeSources) do
        local key, y = source[1], 26 * index
        Label(timingDetails, key == "combat" and "Combat messages and Combat Log" or source[2], 14, y + 1, 205)
        local counter = Counter(timingDetails, 223, y, 92, function(step)
            Dock.Chat:SetNotificationHold(Dock.Chat:GetNotificationHold(key) + step, key)
        end)
        local reset = Button(timingDetails, "", 323, y, 99, function()
            Dock.Chat:SetNotificationHold(nil, key)
        end)
        timingRows[key] = {counter = counter, reset = reset}
    end

    local function RuleOpacity(parent, condition, x, y)
        return Counter(parent, x, y, 78, function(step)
            local rule = FindRule(settings.appearance.chat, condition)
            if rule then Dock:SetOpacityRule("chat", condition, rule.opacity + 5 * step) end
        end)
    end
    opacityPanel = CreateFrame("Frame", nil, page)
    page = opacityPanel
    Divider(page, 0)
    Label(page, "Chat opacity", 14, 6, 240, "GameFontNormalSmall")
    AddAppearanceRow(page, groups.chat, 32, "Base opacity")
    local row = appearanceRows.chat
    local controls = row.frame
    controls:SetHeight(104)
    Label(controls, "Hover opacity", 14, 28, 123)
    chatConditions.hover = { toggle = Button(controls, "", 140, 27, 78, function()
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

    local text = AddChatSection(page, "Message text and names", 159)
    Label(text, "Message text size", 14, 1, 123)
    chatFontSize = Counter(text, 140, 0, 110, function(step) Dock.Chat:AdjustMessageFontSize(step) end)
    Label(text, "Keep older chat lines visible", 14, 28, 190)
    keepMessagesVisible = Button(text, "", 211, 27, 110, function()
        Dock.Chat:SetKeepMessagesVisible(not Dock.Chat:GetKeepMessagesVisible())
    end)
    Label(text, "Older lines stay in the window. Window opacity still applies.", 14, 51, 408)
    chatFormatHint = Label(text, "Chattynator controls channel labels and sender names.", 14, 78, 408)
    chatNativeFormat = CreateFrame("Frame", nil, text)
    Place(chatNativeFormat, text, 0, 77, panelWidth, 82)
    Label(chatNativeFormat, "Short Chat Feed labels", 14, 1, 123)
    compactChannelLabels = Button(chatNativeFormat, "", 140, 0, 110, function()
        Dock.Chat:SetCompactChannelLabelsEnabled(not Dock.Chat:CompactChannelLabelsEnabled())
    end)
    Label(chatNativeFormat, "Show sender level", 14, 28, 123)
    playerLevels = Button(chatNativeFormat, "", 140, 27, 110, function()
        Dock.Chat:SetPlayerLevelsEnabled(not Dock.Chat:PlayerLevelsEnabled())
    end)
    Label(chatNativeFormat, "Colour names by class", 14, 55, 123)
    classColours = Button(chatNativeFormat, "", 140, 54, 110, function()
        Dock.Chat:SetClassColoursEnabled(not Dock.Chat:ClassColoursEnabled())
    end)

    local layout = AddChatSection(page, "Window size and style", 1)
    Label(layout, "Theme window and tabs", 14, 1, 147)
    AddSkinToggle(layout, "chat", 164, 0, 85)
    Label(layout, "Panel height", 14, 28, 123)
    chatHeight = Counter(layout, 140, 27, 110, function(step) Dock:AdjustChatHeight(step) end)
    local y = 54
    for _, field in ipairs(Dock.Chat.GeometryFields) do
        local key = field.key
        Label(layout, field.label, 14, y + 1, 123)
        chatGeometryRows[key] = Counter(layout, 140, y, 110, function(step) Dock:AdjustChatGeometry(key, step) end)
        y = y + 26
    end
    resetChatGeometry = Button(layout, "Reset spacing", 14, y, 120, function() Dock:ResetChatGeometry() end)
    layout:SetHeight(y + 29)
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
    local save = Button(page, "Save", 333, y + 31, 72, Save)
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
    AddAppearanceHeading(page, 42)
    AddAppearanceRow(page, groups.right, 63, "Dock tracker panel")
    page = AfterAppearance(page, "right")
    Label(page, "To hide in combat, add an In combat rule at 0%.", 14, 95, 408)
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
        positionRows[axis] = Counter(page, 140, y, 130, function(step)
            Dock:AdjustTrackerPosition(axis, step * (IsShiftKeyDown() and 32 or 1))
        end)
    end
    local resetPosition = Button(page, "Reset offsets", 282, 239, 140, function() Dock:ResetTrackerPosition() end)
    questControls.position = function()
        placement:Update()
        local offsets = currentLayout and currentLayout.trackerOffsets
        if not offsets then return end
        local bases = { x = defaultLayout.trackerXOffset, y = defaultLayout.trackerYOffset }
        for axis, row in pairs(positionRows) do
            local bound = offsets[axis]
            SetCounter(row, RelativeOffset(bound.current, bases[axis], bound.minimum, bound.maximum),
                bound.current > bound.minimum, bound.current < bound.maximum)
        end
        resetPosition:SetEnabled((settings.trackerXOffset or 0) ~= bases.x or (settings.trackerYOffset or 0) ~= bases.y)
    end
    Divider(page, 272)
    Label(page, "Button destinations", 14, 281, 408, "GameFontNormalSmall")
    Button(page, "Objective tracker settings", 146, 309, 260, function() SetPage("objective") end)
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
    AddQuestRoute(page, "tracker", 48)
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
    Button(page, "Save", 333, 173, 72, SaveQuestCommand)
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
        local key, title, step = field[1], field[2], field[6]
        local y = (i - 1) * rowHeight
        Label(controls, title, 14, y + 1, 125)
        rows[key] = Counter(controls, 146, y, 124, function(direction)
            skin:SetValue(key, skin:GetValue(key) + step * direction)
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
    local reset = Button(controls, "Reset appearance", 146, resetY, 124, function()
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
            local display = key == "right" and RelativeOffset(value, defaultLayout.objectiveAppearance.right) or value .. suffix
            SetCounter(rows[key], display, editable and value > low, editable and value < high)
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

local function BuildTimerControls(page)
    local timers = Dock.TimerVisibility
    local selected = timers.displays[1].key
    Label(page, "Set up each swing timer or cooldown display.", 14, 0, 408)
    Label(page, "Choose tracked spells in WoW’s Cooldown Manager.", 14, 26, 408)
    Label(page, "Enable timers in WoW first. To follow Offensive or Support, set the timer to Always in WoW.", 14, 56, 408):SetHeight(34)
    local y = 97
    local dropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    Place(dropdown, page, 195, y, 227, 22)
    Label(page, "Timer", 14, y, 174)
    dropdown:SetupMenu(function(_, description)
        for _, display in ipairs(timers.displays) do
            description:CreateRadio(display.label, function(key) return selected == key end, function(key)
                selected = key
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
    local preview = Button(page, "Preview timer", 257, y - 3, 165, function()
        timers:SetSelectedPreview(timers:GetSelectedPreview() ~= selected and selected or nil)
        Options:Refresh(settings)
    end)
    y = y + 32
    Label(page, "Display size", 14, y, 174)
    local scale = Counter(page, 195, y - 3, 115, function(step)
        timers:SetScale(selected, timers:GetScale(selected) + step * 5)
        Options:Refresh(settings)
    end)
    y = y + 32
    Label(page, "Display opacity", 14, y, 174)
    local opacity = Counter(page, 195, y - 3, 115, function(step)
        timers:SetOpacity(selected, timers:GetOpacity(selected) + step * 5)
        Options:Refresh(settings)
    end)
    y = y + 32
    Label(page, "Drag the preview to move it. Drag its lower-right handle to resize it.", 14, y, 408):SetHeight(34)
    Options.RefreshTimerControls = function()
        local enabled, editable = timers:HasLayout(selected), Dock:CanEditFloatingOpacity()
        local size, alpha = timers:GetScale(selected), timers:GetOpacity(selected)
        Dock.Theme.SetSwitch(placement, enabled)
        placement:SetEnabled(editable)
        visibility:SetEnabled(editable)
        preview:SetEnabled(editable and enabled)
        preview:SetText(timers:GetSelectedPreview() and "End preview" or "Preview timer")
        SetCounter(scale, size .. "%", editable and enabled and size > 50, editable and enabled and size < 200)
        SetCounter(opacity, alpha .. "%", editable and enabled and alpha > 5, editable and enabled and alpha < 100)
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
    local wasShowingTimers = layoutEditor.showTimers
    layoutEditor.showTimers = false
    Dock.TimerVisibility:SetSelectedPreview(nil)
    if editedBar ~= role or wasShowingTimers then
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
        return "WoW tooltips may cover the tracker. Choose “Tracker beside dock” in Quest tracker module."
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

local function BuildProfileControls(section)
    Divider(section, 0)
    Label(section, "Profiles for this character", 14, 6, 250, "GameFontNormal")

    Label(section, "Profile slot", 14, 30, 85)
    local picker = CreateFrame("DropdownButton", nil, section, "WowStyle1DropdownTemplate")
    Place(picker, section, 105, 29, 317, 22)

    Label(section, "Profile name", 14, 58, 85)
    local nameField = CreateFrame("EditBox", nil, section, "InputBoxTemplate")
    Place(nameField, section, 105, 57, 184, 22)
    nameField:SetAutoFocus(false)
    nameField:SetMaxLetters(26)

    local status = Label(section, "", 14, 115, 408)
    local selected = 1
    local loadProfile
    local function UpdateLoadButton()
        loadProfile:SetEnabled(picker:IsEnabled() and Dock:GetProfileName(selected) ~= nil)
    end
    local function SelectSlot(value)
        selected = value
        nameField:SetText(Dock:GetProfileName(value) or "")
        nameField:ClearFocus()
        status:SetText("")
        picker:Update()
        UpdateLoadButton()
    end
    local function IsSelected(value) return selected == value end
    local function PopulateSlots(_, menu)
        for slot = 1, Dock.ProfileSlots do
            local name = Dock:GetProfileName(slot)
            local label = name and ("%d. %s"):format(slot, name) or ("Slot %d (empty)"):format(slot)
            menu:CreateRadio(label, IsSelected, SelectSlot, slot)
        end
    end

    local saveProfile
    local function Save()
        if not saveProfile:IsEnabled() then return end
        local name = nameField:GetText():match("^%s*(.-)%s*$")
        if name == "" or name:find("[%c|]") then
            status:SetText(name == "" and "Enter a profile name." or "Profile names cannot contain |.")
            return
        end
        local slot = selected
        local function SaveSlot()
            if not Dock:SaveProfile(slot, name) then return end
            picker:SetupMenu(PopulateSlots)
            picker:Update()
            if selected == slot then nameField:SetText(name) end
            UpdateLoadButton()
            status:SetText(("Profile ‘%s’ saved."):format(name))
        end
        local existing = Dock:GetProfileName(slot)
        nameField:ClearFocus()
        if existing then
            ConfirmProfileChange(("Replace ‘%s’ in slot %d with your current setup?"):format(existing, slot), SaveSlot)
        else
            SaveSlot()
        end
    end
    saveProfile = Button(section, "Save profile", 299, 56, 123, Save)
    nameField:SetScript("OnEnterPressed", Save)
    nameField:SetScript("OnEscapePressed", function() SelectSlot(selected) end)

    loadProfile = Button(section, "Load profile", 14, 85, 125, function()
        local slot = selected
        local name = Dock:GetProfileName(slot)
        if not name then return end
        ConfirmProfileChange(("Load ‘%s’? You can restore your current setup afterward."):format(name), function()
            if Dock:LoadProfile(slot) then SelectSlot(slot) end
        end)
    end)
    local reset = Button(section, "Reset to defaults", 146, 85, 135, function()
        ConfirmProfileChange("Reset ForeverDock to defaults? Your saved profiles stay available.", function()
            if Dock:ResetProfile() then status:SetText("") end
        end)
    end)
    local restore = Button(section, "Restore previous setup", 288, 85, 134, function()
        ConfirmProfileChange("Restore the setup from before the last profile change?", function()
            if Dock:RestoreProfile() then status:SetText("") end
        end)
    end)

    picker:SetupMenu(PopulateSlots)
    SelectSlot(selected)
    return function(editable)
        local hasRecovery = Dock:HasProfileRecovery()
        picker:SetEnabled(editable)
        saveProfile:SetEnabled(editable)
        UpdateLoadButton()
        reset:SetEnabled(editable)
        restore:SetShown(hasRecovery)
        restore:SetEnabled(editable and hasRecovery)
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
    upgrade = Button(page, "Upgrade spell ranks", 140, 72, 256, function()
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
        Button(parent, "Edit", x + 160, y + 2, 39, function()
            if role then EditFloatingBar(key) end
            SetPage(target)
        end)
    end
    Component(components, 14, 60, "Party tracker", "party", "party")
    Component(components, 223, 60, "Quest tracker module", "tracker", "tracker")
    Component(components, 14, 90, "Chat", "chat", "chat")
    Component(components, 223, 90, "Minimap", "minimap", "minimap")
    Component(components, 14, 120, "Damage meter", "meter", "meter")
    Component(components, 223, 120, "Tooltips", "tooltips", "tooltips")
    Component(lower, 14, 0, "Class controls", "class", "center")
    Component(lower, 223, 0, "Hide Blizzard bag bar", "hideBlizzardBagBar")
    Component(lower, 14, 60, "Objective tracker skin", "objectiveSkin", "objective")
    Component(lower, 14, 30, "Offensive bar", "offense", "combat")
    Component(lower, 223, 30, "Support bar", "healing", "combat")
    local warning = Label(components, "", 223, 147, 199)
    warning:SetHeight(43)

    local bars = Group(245, 207)
    Divider(bars, 0)
    Label(bars, "Docked action bars", 14, 6, 200, "GameFontNormal")
    local refreshRows = DockRowMenus(bars, 33, 60, 87, 114)
    Button(bars, "Action bar assignments", 140, 144, 180, function() SetPage("assign") end):SetHeight(26)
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

    local profiles = Group(0, 138)
    local refreshProfiles = BuildProfileControls(profiles)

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
        refreshProfiles(editable and not working)
        pages.quick.height = profileY + profiles:GetHeight()
    end
end

local function BuildAssignments(page)
    Label(page, "ForeverDock places and manages the bar. Choose World of Warcraft to use its native position and move it in Edit Mode.", 14, 38, 408):SetHeight(34)
    Label(page, "Position", 14, 71, 105, "GameFontNormal")
    Label(page, "Action bar", 120, 71, 177, "GameFontNormal")
    Label(page, "Controlled by", 304, 71, 118, "GameFontNormal")
    local rows = {}
    local function Row(key, name, y, floating)
        Label(page, name, 14, y + 1, 105)
        local menu = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
        Place(menu, page, 120, y, 177, 22)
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
        local toggle = Button(page, "", 304, y, 118, function()
            if floating then ToggleRole(key) else Dock:SetComponentEnabled(key, not Dock.Layout.Managed(settings, key)) end
        end)
        rows[#rows + 1] = function(rebuild)
            if rebuild then menu:SetupMenu(populate) end
            menu:SetDefaultText("Action Bar " .. source())
            menu:Update()
            local on = floating and Dock.Layout.RoleEnabled(settings, key) or (not floating and Dock.Layout.Managed(settings, key))
            toggle:SetText(on and "ForeverDock" or "World of Warcraft")
        end
    end
    for i, part in ipairs(Dock.Layout.DockedBars) do Row(part.key, part.label, 94 + (i - 1) * 26, false) end
    Label(page, "Choosing another center position’s bar swaps the two assignments.", 14, 199, 408)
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
    local page = CreateFrame("Frame", nil, parent)
    Place(page, parent, 0, 65, 436, 1)
    local refreshers, y = {}, 0
    for _, entry in ipairs(Dock.SituationalFrames.Entries) do
        if entry.role == role then
            local key = entry.key
            Label(page, entry.label, 14, y + 10, 190, "GameFontNormal")
            local toggle = Dock.Theme.ComponentSwitch(page)
            Place(toggle, page, 210, y + 7, 52, 26)
            toggle:SetScript("OnClick", function() Dock:SetSituationalFrame(key, "", settings[key] ~= true) end)
            refreshers[#refreshers + 1] = function()
                local editable = Dock:CanEditFloatingOpacity()
                toggle:SetEnabled(editable)
                Dock.Theme.SetSwitch(toggle, settings[key] == true)
            end
            y = y + 44
            for _, item in ipairs({ {"Scale", "Size"}, {"X", "Horizontal offset"}, {"Y", "Vertical offset"},
                {"AuraScale", "Buff and debuff size"} }) do
                local field, label = item[1], item[2]
                local scale = field == "Scale" or field == "AuraScale"
                local function Current() return settings[key .. field] or (scale and 100 or 0) end
                Label(page, label, 14, y + 1, 175)
                local counter = Counter(page, 195, y, 115, function(direction)
                    local step = scale and 5 or (IsShiftKeyDown() and 20 or 1)
                    Dock:SetSituationalFrame(key, field, Current() + direction * step)
                end)
                refreshers[#refreshers + 1] = function()
                    local value, editable = Current(), Dock:CanEditFloatingOpacity()
                    SetCounter(counter, scale and (value .. "%") or ("%+d"):format(value),
                        editable and value > (scale and 50 or -2000), editable and value < (scale and 200 or 2000))
                end
                y = y + 27
            end
            local function AddSwitch(label, field)
                Label(page, label, 14, y + 2, 180)
                local switch = Dock.Theme.ComponentSwitch(page)
                Place(switch, page, 195, y, 52, 26)
                switch:SetScript("OnClick", function()
                    Dock:SetSituationalFrame(key, field, settings[key .. field] ~= true)
                end)
                refreshers[#refreshers + 1] = function()
                    switch:SetEnabled(Dock:CanEditFloatingOpacity())
                    Dock.Theme.SetSwitch(switch, settings[key .. field] == true)
                end
                y = y + 27
            end
            AddSwitch("Show buffs and debuffs", "ShowAuras")
            if entry.unit == "target" then AddSwitch("Keep WoW target frame", "KeepNative") end
            y = y + 10
        end
    end
    layoutEditor.sections[role] = { frame = page, height = y, refresh = function()
        for _, refresh in ipairs(refreshers) do refresh() end
    end }
end

function layoutEditor.Tab(parent, text, x, y, width, click)
    local button = Button(parent, text, x, y, width, click)
    local marker = button:CreateTexture(nil, "OVERLAY")
    marker:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 5, 2)
    marker:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -5, 2)
    marker:SetHeight(2)
    Dock.Theme.Color(marker, "SetColorTexture", "highlight", 0.95, 0.80, 0.48, 1)
    button.indicator = marker
    return button
end

local function BuildCombatPage(page, groups)
    Label(page, "Shared bar settings", 14, 42, 280, "GameFontNormal")
    for index, role in ipairs({ "offense", "healing" }) do
        local x = index == 1 and 14 or 224
        Label(page, floatingNames[role] .. " bar", x, 73, 112)
        enableBars[role] = Button(page, "", x + 118, 72, 80, function()
            if Dock:SetSituationalBarEnabled(role, not Dock.Layout.RoleEnabled(settings, role)) and Options.layoutPreview then
                Options.SetLayoutPreview(Options.layoutPreview)
            end
        end)
    end
    visibilityControls = CreateFrame("Frame", nil, page)
    visibilityControls:SetAllPoints(page)
    floatingDisplayDropdown = FloatingDropdown(visibilityControls, "Bar visibility", 102,
        { "targets", "always", "rules", "offense", "healing" }, function(value) return settings.floatingDisplay == value end,
        function(value) Dock:SetFloatingDisplay(value) end, floatingDisplayLabels, function(value)
            return value == "always" or value == "targets" or (value == "rules" and settings.offenseBarEnabled ~= settings.healingBarEnabled)
                or Dock.Layout.RoleEnabled(settings, value)
        end)
    targetRules = CreateFrame("Frame", nil, visibilityControls)
    targetRules:SetAllPoints(visibilityControls)
    for index, target in ipairs({ "enemy", "friendly" }) do
        local label = target == "enemy" and "A living enemy" or "A friendly unit (including me)"
        targetDropdowns[target] = FloatingDropdown(targetRules, label, 133 + (index - 1) * 28,
            { "offense", "healing", "none" },
            function(value) return settings.floatingTargets[target] == value end,
            function(value) Dock:SetFloatingTarget(target, value) end, nil,
            function(value) return value == "none" or Dock.Layout.RoleEnabled(settings, value) end, true)
    end
    Label(targetRules, "In combat with no match", 14, 194, 182)
    for index, role in ipairs({ "offense", "healing" }) do
        combatToggles[role] = Button(targetRules, "", index == 1 and 200 or 314, 193, 108, function()
            Dock:SetFloatingCombat(role, not settings.floatingCombat[role])
        end)
    end
    visibilityHint = Label(page, "", 14, 224, 408)
    visibilityHint:SetHeight(36)
    visibilityHint:SetJustifyV("TOP")
    layoutEditor.setup = CreateFrame("Frame", nil, page)
    Divider(layoutEditor.setup, 0)
    Label(layoutEditor.setup, "Layout setup", 14, 7, 280, "GameFontNormal")
    for index, role in ipairs({ "offense", "healing", "timers" }) do
        layoutEditor.tabs[role] = layoutEditor.Tab(layoutEditor.setup, floatingNames[role] or "Timers",
            14 + (index - 1) * 139, 32, 130, function()
                if role ~= "timers" then
                    EditFloatingBar(role)
                    return
                end
                if layoutEditor.showTimers then return end
                CloseOpacityRules()
                Options.SetLayoutPreview(nil)
                layoutEditor.showTimers = true
                Options:Refresh(settings)
            end)
    end
    layoutEditor.timers = CreateFrame("Frame", nil, layoutEditor.setup)
    Place(layoutEditor.timers, layoutEditor.setup, 0, 65, panelWidth, 1)
    layoutEditor.timerHeight = BuildTimerControls(layoutEditor.timers)
    floatingEditor = CreateFrame("Frame", nil, layoutEditor.setup)
    floatingEditor:SetPoint("TOPLEFT", layoutEditor.setup, "TOPLEFT", 0, -65)
    floatingEditor:SetPoint("BOTTOMRIGHT", layoutEditor.setup, "BOTTOMRIGHT")
    floatingEditor.title = Label(floatingEditor, "", 14, 7, 124, "GameFontNormal")
    combatGrid.editToggle = Button(floatingEditor, "Preview layout", 284, 5, 138, function()
        if Options.layoutPreview then
            Options.SetLayoutPreview(nil)
        elseif Dock:CanEditFloatingOpacity() then
            Options.SetLayoutPreview(editedBar)
        end
        Options:Refresh(settings)
    end)
    layoutEditor.dragWhole = Button(floatingEditor, "Drag whole layout", 145, 5, 130, function() end)
    layoutEditor.dragWhole:RegisterForDrag("LeftButton")
    layoutEditor.dragWhole:SetScript("OnDragStart", function(self) Dock.SituationalFrames:StartLayoutDrag(self, true) end)
    layoutEditor.dragWhole:SetScript("OnDragStop", function() Dock.SituationalFrames:FinishLayoutDrag() end)
    for index, view in ipairs({ "bar", "units" }) do
        layoutEditor.detailTabs[view] = layoutEditor.Tab(floatingEditor,
            view == "bar" and "Action bar" or "Unit frames", 14 + (index - 1) * 89, 34, 85, function()
                CloseOpacityRules()
                layoutEditor.view = view
                Options:Refresh(settings)
            end)
    end
    Label(floatingEditor, "Layout size", 200, 36, 96)
    layoutEditor.scale = Counter(floatingEditor, 308, 34, 114, function(step)
        local factor = Dock.Layout.SituationalTransform(settings, editedBar)
        Dock:SetSituationalGroup(editedBar, "scale", math.floor(factor * 100 + 0.5) + 5 * step)
    end)
    for _, role in ipairs({ "offense", "healing" }) do Options.BuildSituationalFrameSection(floatingEditor, role) end
    floatingEditor.sourceLabel = Label(floatingEditor, "Actions from WoW bar", 14, 63, 182)
    sourceDropdown = CreateFrame("DropdownButton", nil, floatingEditor, "WowStyle1DropdownTemplate")
    Place(sourceDropdown, floatingEditor, 200, 62, 222, 22)
    sourceDropdown:SetupMenu(FloatingSourceMenu)
    inactiveBarHint = Label(floatingEditor, "Turn this bar on in Shared bar settings to edit its layout.", 14, 92, 408)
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
    verticalOffset = Counter(floatingLayout, 102, 112, 110, function(step)
        Dock:AdjustOffset(8 * step, "y", editedBar)
    end)
    Label(floatingLayout, "Horizontal offset", 224, 113, 98)
    horizontalOffset = Counter(floatingLayout, 322, 112, 100, function(step)
        Dock:AdjustOffset(8 * step, "x", editedBar)
    end)
    combatBackground = Button(floatingLayout, "", 14, 140, 198, function()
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
    local hideEmpty = Button(dockedPage, "", 282, y, 140, function() Dock:ToggleDockedBarEmpty(key) end)

    y = y + 28
    Label(dockedPage, "Icons", 14, y + 1, 38)
    Label(dockedPage, "Size", 148, y + 1, 34)
    Label(dockedPage, "Spacing", 290, y + 1, 53)
    dockedRows[key] = {
        assignment = assignment,
        assignmentMenu = AssignmentMenu,
        hideEmpty = hideEmpty,
        count = Counter(dockedPage, 52, y, 77, function(step) Dock:AdjustDockedBar(key, "count", step) end),
        size = Counter(dockedPage, 183, y, 92, function(step) Dock:AdjustDockedBar(key, "size", 5 * step) end),
        padding = Counter(dockedPage, 346, y, 76, function(step) Dock:AdjustDockedBar(key, "padding", step) end),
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
        timers[index] = Counter(timing, 190, y, 110, function(step)
            Dock:AdjustCenterHoverTiming(field, step)
        end)
    end
    Label(details, "Upper center gap", 14, 9, 90)
    upperGap = Counter(details, 109, 8, 100, function(step)
        Dock:SetCenterGap(settings.upperCenterGap + 0.25 * step, "upper")
    end)
    Label(details, "Lower center gap", 224, 9, 90)
    lowerGap = Counter(details, 322, 8, 100, function(step)
        Dock:SetCenterGap(settings.centerGap + 0.25 * step, "lower")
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
            SetCounter(timers[index], ("%g s"):format(seconds), editable and seconds > 0,
                editable and seconds < field.max)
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
    for _, axis in ipairs({ "x", "y" }) do
        local value = offsets and offsets[axis] or 0
        SetCounter(combatGrid.nudge[axis], ("%+g"):format(value), value > -32, value < 32)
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
        local label = marker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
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
            counter = Counter(row, 94, 0, 104, function(step)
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
    combatGrid.count = Counter(gridPage, 73, y, 64, function(step) Dock:AdjustCombatGrid("count", step, editedBar) end)
    combatGrid.rows = Counter(gridPage, 186, y, 74, function(step) Dock:AdjustCombatGrid("rows", step, editedBar) end)
    combatGrid.columns = Counter(gridPage, 347, y, 75, function(step)
        Dock:AdjustCombatGrid("columns", step, editedBar)
    end)

    y = y + 28
    Label(gridPage, "Icon size", 14, y + 1, 66)
    combatGrid.size = Counter(gridPage, 84, y, 128, function(step) Dock:AdjustCombatSize(5 * step, editedBar) end)
    combatGrid.hideEmpty = Button(gridPage, "", 224, y, 198, function() Dock:ToggleCombatEmpty(editedBar) end)

    y = y + 28
    combatGrid.extraLabel = Label(gridPage, "Extra slots", 14, y + 1, 68)
    combatGrid.extra = Counter(gridPage, 84, y, 128, function(step) Dock:AdjustCombatExtension(step, editedBar) end)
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
    Label(gaps, "Block spacing", 14, 0, 408, "GameFontNormal")
    Label(gaps, "Adjust gaps between rows and columns, including the extra slots.", 14, 20, 408)
    AddCombatGapColumn(gaps, "column", 14, "Column gaps")
    AddCombatGapColumn(gaps, "row", 224, "Row gaps")
    combatGrid.noColumns = Label(gaps, "Single column", 14, gapRowsY, 190)
    combatGrid.noRows = Label(gaps, "Single row", 224, gapRowsY, 190)

    local nudge = CreateFrame("Frame", nil, gridPage)
    combatGrid.nudgePanel = nudge
    Divider(nudge, 0)
    Label(nudge, "Move one button", 14, 6, 180, "GameFontNormal")
    combatGrid.nudgeHint = Label(nudge, "", 190, 6, 232, nil, "RIGHT")
    Label(nudge, "X", 172, 32, 18)
    Label(nudge, "Y", 303, 32, 18)
    combatGrid.nudge = {
        x = Counter(nudge, 190, 31, 100, function(step)
            Dock:AdjustCombatButton(combatGrid.button, "x", step, editedBar)
        end),
        y = Counter(nudge, 322, 31, 100, function(step)
            Dock:AdjustCombatButton(combatGrid.button, "y", step, editedBar)
        end),
    }
    local buttonSelect = CreateFrame("DropdownButton", nil, nudge, "WowStyle1DropdownTemplate")
    combatGrid.buttonSelect = buttonSelect
    Place(buttonSelect, nudge, 14, 31, 144, 22)
end

local function RefreshCombatGrid()
    if not floatingControls:IsShown() then
        local section = layoutEditor.sections[editedBar]
        local height = layoutEditor.showTimers and layoutEditor.timerHeight
            or (section.frame:IsShown() and 65 + section.height or 122)
        pages.combat.height = floatingEditorOffset + height
        return
    end
    local profile = FloatingSettings()
    local count, rows, columns = Dock.Layout.GetCombatShape(profile)
    local extra, edge = Dock.Layout.GetCombatExtension(profile)
    local grid = FloatingGrid()
    local gapRows, gapColumns = Dock.Layout.GetCombatGapAxes(profile, grid and grid.extraCount)
    local total = grid and grid.count or count + extra
    SetCounter(combatGrid.count, tostring(count), count > 1, count < 12)
    SetCounter(combatGrid.rows, tostring(rows), rows > 1, rows < count)
    SetCounter(combatGrid.columns, tostring(columns), columns > 1, columns < count)
    local canEditExtra = count == 12
    local extraAlpha = canEditExtra and 1 or 0.5
    combatGrid.extraLabel:SetAlpha(extraAlpha)
    combatGrid.extra.value:SetAlpha(extraAlpha)
    combatGrid.edgeLabel:SetAlpha(extraAlpha)
    SetCounter(combatGrid.extra, tostring(extra), canEditExtra and extra > 0,
        canEditExtra and count + extra < Dock.Layout.MaxFloatingButtons)
    combatGrid.edge:SetEnabled(canEditExtra)
    combatGrid.edge:Update()
    combatGrid.total:SetText(("%d %s total"):format(total, total == 1 and "button" or "buttons"))
    local issue = total < count + extra and Dock:GetFloatingStorageIssue()
    combatGrid.storageIssue:SetText(issue or "")
    local gapsY = gridGapsY + (issue and 23 or 0)
    local gapsHeight = gapRowsY + math.max(1, gapRows - 1, gapColumns - 1) * gridGapStep
    combatGrid.gapPanel:ClearAllPoints()
    Place(combatGrid.gapPanel, gridPage, 0, gapsY, panelWidth, gapsHeight)
    local size, sizeLimits = profile.combatSize, Dock.Layout.DockedBarLimits.size
    SetCounter(combatGrid.size, size .. "%", size > sizeLimits[1], size < sizeLimits[2])
    combatGrid.hideEmpty:SetText(profile.combatHideEmpty and "Hide empty slots: On" or "Hide empty slots: Off")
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
                local requested = values and values[index] or grid and grid.requestedGap
                local applied = actual and actual[index] or requested
                local display = applied and FormatUnits(applied) or "Auto"
                if requested and applied and math.abs(requested - applied) > 0.01 then
                    display = FormatUnits(requested) .. " → " .. display
                end
                SetCounter(gap.counter, display, not requested or requested > 0, not requested or requested < 64)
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
    Place(combatGrid.nudgePanel, gridPage, 0, nudgeY, panelWidth, 57)
    local gridHeight = nudgeY + 66
    gridPage:SetHeight(gridHeight)
    pages.combat.height = floatingEditorOffset + floatingControlsY + gridEditorY + gridHeight
end

local function CreatePageScroll()
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", sidebarWidth, -pageOffset)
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

local function Build()
    local _, class = UnitClass("player")
    if class == "HUNTER" or class == "WARLOCK" then
        table.insert(sections[1], { "companions", "Pet controls" })
    end
    panel = CreateFrame("Frame", nil, Dock.Canvas)
    panel:Hide()
    panel:SetFrameStrata("DIALOG")
    Dock.Theme.PaintPanel(panel)
    panel:EnableMouse(true)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:SetDontSavePosition(true)

    local title = CreateFrame("Frame", nil, panel)
    Place(title, panel, 0, 0, windowWidth - 86, 38)
    title:EnableMouse(true)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnDragStart", function()
        panelDragging = true
        panel:StartMoving()
    end)
    title:SetScript("OnDragStop", StopPanelDrag)
    panel:HookScript("OnHide", function()
        StopPanelDrag()
        Options.SetLayoutPreview(nil)
        Dock.TimerVisibility:SetSelectedPreview(nil)
    end)
    Label(title, "ForeverDock Options", 14, 11, 300, "GameFontNormal")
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
        Label(panel, section[1], 16, y, sidebarWidth - 25, "GameFontNormalSmall")
        y = y + 23
        for i = 2, #section do
            local key, title = unpack(section[i])
            local tab = Button(panel, title, 12, y, sidebarWidth - 22, function() SetPage(key) end)
            local marker = tab:CreateTexture(nil, "OVERLAY")
            marker:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -3)
            marker:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 2, 3)
            marker:SetWidth(3)
            Dock.Theme.Color(marker, "SetColorTexture", "highlight", 0.95, 0.80, 0.48, 1)
            local scroll, frame = CreatePageScroll()
            Label(frame, title, 14, 7, panelWidth - 28, "GameFontNormalLarge")
            -- Chat's first section already draws the line under its page title.
            if key ~= "chat" then Divider(frame, 34) end
            local sectionPage = { scroll = scroll, frame = frame, marker = marker }
            pages[key] = sectionPage
            if key == "chat" or key == "tracker" or key == "minimap" or key == "meter" or key == "tooltips" then
                local body = CreateFrame("Frame", nil, frame)
                body:SetAllPoints(frame)
                sectionPage.body = body
                local hint = key == "tracker" and "The ForeverDock tracker module is off."
                    or "ForeverDock is off for this component. Its own interface controls it."
                sectionPage.offHint = Label(frame, hint, 14, 53, 408)
                sectionPage.offHint:SetHeight(32)
                sectionPage.toggle = Button(frame, "", 302, 6, 120, function()
                    Dock:SetComponentEnabled(key, not Dock.Layout.Managed(settings, key))
                end)
            end
            y = y + 25
        end
        y = y + 7
    end

    local groups = {}
    for _, group in ipairs(Dock.Appearance.Groups) do groups[group.key] = group end
    refreshAssignments = BuildAssignments(pages.assign.frame)
    refreshQuick = BuildQuickPage(pages.quick.frame)
    pages.immersive.height = BuildImmersivePage(pages.immersive.frame)
    BuildCenterPage(pages.center.frame, groups)
    BuildDockedSection(pages.center.frame)
    pages.party.height = BuildPartyPage(pages.party.frame)
    if pages.companions then pages.companions.height = Options:BuildPetControls(pages.companions.frame) end
    pages.minimap.height = BuildMinimapPage(pages.minimap.body, groups)
    pages.meter.height = BuildMeterPage(pages.meter.body, groups)
    pages.tooltips.height = BuildTooltipPage(pages.tooltips.body)
    pages.combat.height = BuildCombatPage(pages.combat.frame, groups)
    pages.chat.height = BuildChatPage(pages.chat.body, groups)
    pages.tracker.height = BuildTrackerPage(pages.tracker.body, groups)
    pages.objective.height = BuildObjectivePage(pages.objective.frame)
    BuildCombatGridPage()
    BuildOpacityEditor()
    panel:RegisterEvent("PLAYER_REGEN_ENABLED")
    panel:RegisterEvent("PLAYER_REGEN_DISABLED")
    panel:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            Options.SetLayoutPreview(nil)
            Dock.TimerVisibility:SetSelectedPreview(nil)
        end
        if self:IsShown() and (activePage == "combat" or activePage == "quick" or activePage == "center" or activePage == "objective" or activePage == "tracker" or activePage == "companions") then Options:Refresh(settings) end
    end)
    SetPage("quick")
end

function Options:RefreshTheme()
    if themePicker then themePicker:Update() end
    if quickThemePicker then quickThemePicker:Update() end
    for key, button in pairs(windowSkinToggles) do
        button:SetText(Dock.WindowSkins:Wanted(key) and "On" or "Off")
    end
    if minimapHint then minimapHint:SetText(Dock.Minimap:Hint()) end
    if headerSide and settings and settings.minimapLayout then
        local layout = settings.minimapLayout
        for _, field in ipairs(Dock.MinimapLayout.Fields) do
            local value = layout[field[1]]
            local key = field[1]
            local display = (key == "right" or key == "top" or key == "offset")
                and RelativeOffset(value, defaultLayout.minimapLayout[key])
                or tostring(value) .. (key == "width" and "%" or "")
            SetCounter(minimapCounters[key], display, value > field[4], value < field[5])
        end
        headerSide:SetText(layout.below and "Below map" or "Above map")
        moveMap:SetText(Dock.MinimapLayout:IsMoving() and "Lock position" or "Move minimap")
        moveMap:SetEnabled(Dock.MinimapLayout:IsActive())
    end
end

function layoutEditor.CanPreview(role)
    if Dock.Bars:GetCombatContainer(role) then return true end
    for _, entry in ipairs(Dock.SituationalFrames.Entries) do
        if entry.role == role and settings[entry.key] == true then return true end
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
    local hintY = switching and 224 or (enabled and 134 or 104)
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
        toggle:SetText(on and "On" or "Off")
        combatToggles[role]:SetText(floatingNames[role] .. (on and settings.floatingCombat[role] and ": On" or ": Off"))
        combatToggles[role]:SetEnabled(on)
    end
    if lastOffensiveEnabled ~= settings.offenseBarEnabled or lastSupportEnabled ~= settings.healingBarEnabled then
        floatingDisplayDropdown:SetupMenu(floatingDisplayDropdown.populateChoices)
        for _, menu in pairs(targetDropdowns) do menu:SetupMenu(menu.populateChoices) end
        lastOffensiveEnabled, lastSupportEnabled = settings.offenseBarEnabled, settings.healingBarEnabled
    end
    visibilityControls:SetShown(enabled)
    targetRules:SetShown(switching)
    visibilityHint:ClearAllPoints()
    visibilityHint:SetPoint("TOPLEFT", pages.combat.frame, "TOPLEFT", 14, -hintY)
    local hint
    if not enabled then
        hint = "Both action bars are off. You can still set up unit frames and timers."
    elseif switching then
        if settings.offenseBarEnabled and settings.healingBarEnabled and settings.floatingCombat.offense and settings.floatingCombat.healing then
            hint = "A matching target takes priority. Otherwise, keep the last bar shown this fight, starting with Offensive."
        else
            hint = "A matching target takes priority. Otherwise, the combat switches above decide which bar can appear."
        end
    elseif settings.floatingDisplay == "always" then
        hint = "Enabled action bars are always shown."
    elseif settings.floatingDisplay == "rules" then
        hint = "This single bar follows its opacity rules. Set an opacity to 0% to hide it."
    else
        hint = "Only the chosen action bar is always shown."
    end
    visibilityHint:SetText(hint)
    local editing = Options.layoutPreview
    floatingEditor.title:SetText(floatingNames[editedBar] .. " layout")
    local hasPreview = editing or layoutEditor.CanPreview(editedBar)
    combatGrid.editToggle:SetText(editing and "End preview" or (hasPreview and "Preview layout" or "Nothing to preview"))
    combatGrid.editToggle:SetEnabled(not not hasPreview and Dock:CanEditFloatingOpacity())
    layoutEditor.dragWhole:SetShown(editing ~= nil)
    local barView = layoutEditor.view == "bar"
    local showTimers = layoutEditor.showTimers == true
    floatingEditor:SetShown(not showTimers)
    layoutEditor.timers:SetShown(showTimers)
    for role, tab in pairs(layoutEditor.tabs) do
        tab.indicator:SetShown(role == (showTimers and "timers" or editedBar))
    end
    for view, tab in pairs(layoutEditor.detailTabs) do tab.indicator:SetShown(view == layoutEditor.view) end
    floatingEditor.sourceLabel:SetShown(barView)
    sourceDropdown:SetShown(barView)
    floatingControls:SetShown(not showTimers and editingActive and barView)
    inactiveBarHint:SetShown(barView and not editingActive)
    for role, section in pairs(layoutEditor.sections) do
        section.frame:SetShown(role == editedBar and not barView)
        if role == editedBar then section.refresh() end
    end
    local factor = Dock.Layout.SituationalTransform(settings, editedBar)
    local size, editable = math.floor(factor * 100 + 0.5), Dock:CanEditFloatingOpacity()
    SetCounter(layoutEditor.scale, size .. "%", editable and size > 50, editable and size < 150)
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
    keepMessagesVisible:SetText(keep == nil and "Unavailable" or (keep and "On" or "Off"))
    keepMessagesVisible:SetEnabled(keep ~= nil)
    compactChannelLabels:SetText(chat:CompactChannelLabelsEnabled() and "On" or "Off")
    local canFormat = native and Dock.ChatFormat:SupportsSenderFormatting()
    playerLevels:SetText(canFormat and (chat:PlayerLevelsEnabled() and "On" or "Off") or "Unavailable")
    playerLevels:SetEnabled(not not canFormat)
    classColours:SetText(canFormat and (chat:ClassColoursEnabled() and "On" or "Off") or "Unavailable")
    classColours:SetEnabled(not not canFormat)

    local profile = settings.appearance.chat
    for condition, controls in pairs(chatConditions) do
        local rule = FindRule(profile, condition)
        local saved = condition == "hover" and (profile.hoverOpacity or 100) or (profile.wakeOpacity or 100)
        local opacity = rule and rule.opacity or saved
        controls.toggle:SetText(rule and "On" or "Off")
        controls.opacity.value:SetAlpha(rule and 1 or 0.5)
        SetCounter(controls.opacity, opacity .. "%", rule ~= nil and opacity > 0, rule ~= nil and opacity < 100)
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
    SetCounter(notificationHold, ("%d s"):format(hold), wakeEnabled and hold > minimum, wakeEnabled and hold < maximum)
    local overrides = 0
    for key, row in pairs(timingRows) do
        local seconds = chat:GetNotificationHold(key)
        local custom = profile.wakeDurations[key] ~= nil
        if custom then overrides = overrides + 1 end
        SetCounter(row.counter, ("%d s"):format(seconds), seconds > minimum, seconds < maximum)
        row.reset:SetEnabled(custom)
        row.reset:SetText(custom and "Use default" or "Default")
    end
    timingToggle:SetText(timingDetails:IsShown() and "Hide type times" or ("By type (%d)"):format(overrides))

    local compactAvailable = chat:CanUseCompactChat()
    local compactActive = compactAvailable and chat:GetIdleMode() ~= "full"
    local feedEditable = compactActive and wakeEnabled
    chatIdleMode:Update()
    chatIdleMode:SetEnabled(compactAvailable)
    chatIdleMode:SetDefaultText(compactAvailable and "Choose a mode" or "Full chat")
    local compactHold = chat:GetCompactFullHold()
    local minHold, maxHold = unpack(chat.CompactHoldLimits)
    SetCounter(compactChatHold, ("%d s"):format(compactHold),
        compactActive and compactHold > minHold, compactActive and compactHold < maxHold)
    expandedRetention:Update()
    local _, seconds = chat:GetExpandedLifetime()
    local minExpanded, maxExpanded = unpack(chat.ExpandedHoldLimits)
    SetCounter(expandedHold, ("%d s"):format(seconds), seconds > minExpanded, seconds < maxExpanded)
    compactChatSources:SetEnabled(feedEditable)
    local feedSize, feedMin, feedMax, matchesChat = chat:GetCompactFeedFontSize()
    SetCounter(compactFeedSize, feedSize and tostring(feedSize) or "—",
        feedEditable and feedSize ~= nil and feedSize > feedMin, feedEditable and feedSize ~= nil and feedSize < feedMax)
    compactFeedMatch:SetText(matchesChat and "Matching chat" or "Match chat")
    compactFeedMatch:SetEnabled(feedEditable and feedSize ~= nil and not matchesChat)


    local height, minimumHeight, maxHeight = Dock.Layout.GetChatHeight(
        Dock.Canvas:GetWidth(), Dock.Canvas:GetHeight(), settings.chatHeight)
    SetCounter(chatHeight, tostring(height), height > minimumHeight, height < maxHeight)
    local size, minSize, maxSize = chat:GetMessageFontSize()
    SetCounter(chatFontSize, size and tostring(size) or "—",
        size ~= nil and size > minSize, size ~= nil and size < maxSize)

    local geometryChanged = false
    for _, field in ipairs(chat.GeometryFields) do
        local editable = chat:CanAdjustGeometry(field.key)
        local value = chat:GetGeometryValue(field.key)
        SetCounter(chatGeometryRows[field.key], editable and tostring(value) or "—",
            editable and value > field.minimum, editable and value < field.maximum)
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

    if self.RefreshPetControls then self.RefreshPetControls() end
    for key, section in pairs(pages) do
        if section.toggle then
            local on = Dock.Layout.Managed(settings, key)
            if not on and key == activePage then CloseOpacityRules() end
            section.body:SetShown(on)
            if key == "tooltips" then section.offHint:SetText(TooltipPlacementWarning() or "WoW controls tooltips.") end
            section.offHint:SetShown(not on)
            section.toggle:SetText(on and "ForeverDock: On" or "ForeverDock: Off")
        end
    end
    RefreshFloatingPage()
    refreshQuick()
    refreshImmersive()
    RefreshSourceMenus()
    local unified = settings.centerVisibilityMode == "unified"
    self:RefreshTheme()
    local opacity = Dock.Tooltip:GetOpacity()
    SetCounter(tooltipOpacity, opacity .. "%", opacity > 0, opacity < 100)
    centerMode:Update()
    classControlsMode:Update()
    partyCompassToggle:SetText(settings.partyCompassEnabled == false and "Off" or "On")
    local compass = Dock.PartyCompass
    partyArrowColours:SetText(compass:GetClassColours() and "On" or "Off")
    local letters, badgeSize = compass:GetNameLetters(), compass:GetSizePercent()
    SetCounter(partyNameLength, letters == 0 and "Auto" or tostring(letters), letters > 0, letters < 8)
    SetCounter(partyBadgeSize, badgeSize .. "%", badgeSize > 75, badgeSize < 150)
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
        SetCounter(row.base, appearance.base .. "%", editable and appearance.base > Dock.Appearance.Minimum(scope),
            editable and appearance.base < 100)
        local expanded = editingAppearance == key
        row.rules:SetText(expanded and "Hide rules" or ("Rules (%d)"):format(#appearance.rules))
        row.rules:SetEnabled(expanded or not not editable)
    end
    RefreshChatPage()

    local centerGap, upperCenterGap = settings.centerGap, settings.upperCenterGap
    SetCounter(upperGap, ("%g slots"):format(upperCenterGap), upperCenterGap > 0, upperCenterGap < 2)
    SetCounter(lowerGap, ("%g slots"):format(centerGap), centerGap > 0, centerGap < 2)
    local profile = FloatingSettings()
    local offsets = currentLayout and (editedBar == "healing" and currentLayout.healingOffsets
        or currentLayout.combatOffsets)
    local baseline = editedBar == "healing" and defaultLayout.healingBar or defaultLayout
    local function SetOffset(counter, axis, value, origin, minimum, maximum)
        local bounds = offsets and offsets[axis]
        if bounds then
            value, minimum, maximum = bounds.current, bounds.minimum, bounds.maximum
        end
        SetCounter(counter, RelativeOffset(value, origin, minimum, maximum), value > minimum, value < maximum)
    end
    local halfWidth = math.floor(Dock.Canvas:GetWidth() / 2)
    SetOffset(verticalOffset, "y", profile.combatOffset or 0, baseline.combatOffset, -64, math.floor(Dock.Canvas:GetHeight() * 0.65))
    SetOffset(horizontalOffset, "x", profile.combatXOffset or 0, baseline.combatXOffset, -halfWidth, halfWidth)
    combatBackground:SetText(profile.combatBackground and "Background: On" or "Background: Off")

    local limits = Dock.Layout.DockedBarLimits
    for key, row in pairs(dockedRows) do
        local bar = Dock.Layout.GetDockedBar(settings, key)
        row.assignment:SetDefaultText("Action Bar " .. bar.bar)
        row.assignment:Update()
        row.hideEmpty:SetText(bar.hideEmpty and "Hide empty slots: On" or "Hide empty slots: Off")
        SetCounter(row.count, tostring(bar.count), bar.count > limits.count[1], bar.count < limits.count[2])
        SetCounter(row.size, bar.size .. "%", bar.size > limits.size[1], bar.size < limits.size[2])
        SetCounter(row.padding, tostring(bar.padding), bar.padding > limits.padding[1], bar.padding < limits.padding[2])
    end
    RefreshCombatGrid()
    UpdatePanelSize()
end

function Options:Toggle(rect, currentSettings)
    settings = currentSettings
    anchorRect = rect
    if not panel then Build() end
    if panel:IsShown() then
        self:Close()
    else
        SetPage("quick")
        self:Refresh(currentSettings, rect)
        panel:Show()
    end
end

function Options:Close()
    if panel then
        CloseOpacityRules()
        Dock.MinimapLayout:SetMoving(false)
        panel:Hide()
    end
end
