local _, Dock = ...
local defaultLayout = Dock.Defaults.Layout
local Options = {}
Dock.Options = Options

local panelWidth, sidebarWidth, scrollGutter = 436, 190, 30
local contentWidth = 520
local windowWidth = sidebarWidth + contentWidth + scrollGutter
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
    { "Dock", { "center", "Centre dock" }, { "docked", "Docked action bars" }, { "assign", "Bar assignments" },
        { "immersive", "Immersive mode" } },
    { "Combat", { "combat", "Situational action bars" }, { "units", "Unit frames" }, { "nameplates", "Nameplates" },
        { "timers", "Cooldowns & timers" }, { "loot", "Loot notifications" } },
    { "Group", { "party", "Party & raid" } },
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
local layoutEditor = { view = "bar", sections = {}, tabs = {}, componentTop = 32, inspectorCrop = 30 }
local sourceDropdown, visibilityHint, inactiveBarHint, targetRules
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
local floatingDisplayLabels = { always = "Always show both", targets = "Automatic", rules = "Opacity rules only", offense = "Offensive only", healing = "Support only" }
local sourceOwnerLabels = { offense = floatingNames.offense, healing = floatingNames.healing, floatingStorage = "Extra buttons" }
for _, position in ipairs(Dock.Layout.DockedBars) do sourceOwnerLabels[position.key] = position.label end
local combatGrid = { gaps = { column = {}, row = {} }, button = 1, preview = {} }
local gridGapsY, gridGapStep, gapRowsY = 302, 24, 68
local previewY, previewHeight = 219, 76
local extensionEdges = { { "left", "Left" }, { "right", "Right" }, { "top", "Top" }, { "bottom", "Bottom" } }
local floatingControlsY = layoutEditor.componentTop + 60

local function Place(control, parent, x, y, width, height)
    control:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    control:SetSize(width, height)
end

local UI = {}
function UI.Surface(widget,kind)
    local face=widget:CreateTexture(nil,"BACKGROUND",nil,-6)
    face:SetAllPoints(widget)
    if kind=="panel" then face:SetColorTexture(.102,.077,.086,.985)
    elseif kind=="primary" then face:SetColorTexture(.33,.16,.13,1)
    elseif kind=="danger" then face:SetColorTexture(.34,.10,.10,1)
    elseif kind=="field" then face:SetColorTexture(.073,.054,.063,1)
    else face:SetColorTexture(.17,.123,.137,1) end
    for _,edge in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
        local line=widget:CreateTexture(nil,"BACKGROUND",nil,-4)
        if edge=="TOP" or edge=="BOTTOM" then
            line:SetPoint(edge.."LEFT",widget,edge.."LEFT",1,0)
            line:SetPoint(edge.."RIGHT",widget,edge.."RIGHT",-1,0)
            line:SetHeight(1)
        else
            line:SetPoint("TOP"..edge,widget,"TOP"..edge,0,-1)
            line:SetPoint("BOTTOM"..edge,widget,"BOTTOM"..edge,0,1)
            line:SetWidth(1)
        end
        local bright=kind=="primary" or kind=="panel"
        line:SetColorTexture(.79,.55,.39,bright and .78 or .38)
    end
end

-- One small, font-independent alpha atlas for menu controls. The same optical
-- geometry is used at every menu font size and theme.
UI.menuGlyphAtlas = "Interface\\AddOns\\ForeverDock\\Media\\MenuGlyphs.tga"
UI.menuGlyphColumns = { down=0, plus=1, minus=2 }
function UI.SetMenuGlyph(glyph, kind)
    local index=UI.menuGlyphColumns[kind]
    glyph:SetTexCoord(index/4,(index+1)/4,0,1)
end

function UI.MenuGlyph(button, kind, anchor, x, r, g, b)
    local glyph=button:CreateTexture(nil,"OVERLAY",nil,2)
    glyph:SetTexture(UI.menuGlyphAtlas)
    UI.SetMenuGlyph(glyph,kind)
    glyph:SetSize(12,12)
    glyph:SetPoint("CENTER",button,anchor,x,0)
    glyph:SetVertexColor(r,g,b)
    -- Do not snap individual glyph edges independently at fractional UI scales.
    if glyph.SetSnapToPixelGrid then glyph:SetSnapToPixelGrid(false) end
    if glyph.SetTexelSnappingBias then glyph:SetTexelSnappingBias(0) end
    local function availability()
        glyph:SetAlpha(button:IsEnabled() and 1 or .45)
    end
    -- Native DropdownButton normally inherits Button enable/disable scripts.
    -- Keep compatibility with templates which expose SetEnabled but not those hooks.
    local enabledHook=not button.HasScript or button:HasScript("OnEnable")
    local disabledHook=not button.HasScript or button:HasScript("OnDisable")
    if enabledHook then button:HookScript("OnEnable",availability) end
    if disabledHook then button:HookScript("OnDisable",availability) end
    if (not enabledHook or not disabledHook) and hooksecurefunc then
        hooksecurefunc(button,"SetEnabled",availability)
    end
    button:HookScript("OnShow",availability)
    availability()
    return glyph
end

-- Keep the native dropdown and its selection, focus and menu behaviour.
function UI.Dropdown(parent)
    local menu=CreateFrame("DropdownButton",nil,parent,"WowStyle1DropdownTemplate")
    for _,region in ipairs({menu:GetRegions()}) do
        if region:IsObjectType("Texture") then region:SetAlpha(0) end
    end
    UI.Surface(menu,"select")
    if menu.Text then Dock.Fonts.Style(menu.Text,"menu",true) end
    UI.MenuGlyph(menu,"down","RIGHT",-12,.94,.73,.49)
    return menu
end

local function Label(parent, text, x, y, width, font, justify)
    local label = Dock.Fonts.Text("menu", parent, nil, "ARTWORK", font or "GameFontHighlightSmall")
    Place(label, parent, x, y, width, 20)
    label:SetJustifyH(justify or "LEFT")
    if font then label:SetTextColor(1,.84,.69) else label:SetTextColor(.96,.90,.84) end
    label:SetText(text)
    return label
end

local function Divider(parent, y, width)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    Place(rule, parent, 14, y, (width or panelWidth) - 28, 1)
    rule:SetColorTexture(.57,.37,.29,.52)
end

local function Button(parent, text, x, y, width, click, style)
    -- Start with the plain label and native click handling, without dock artwork.
    local button = Dock.Theme.MenuButton(parent, "navigation")
    local label=button:GetFontString()
    Dock.Theme.UnbindColor(label)
    Dock.Theme.UnbindColor(button.selection)
    label:SetTextColor(.97,.9,.84)
    button.selection:SetColorTexture(.78,.39,.24,style=="disclosure" and .15 or .35)
    local left=style=="navigation" or style=="disclosure"
    label:ClearAllPoints()
    label:SetPoint("LEFT",button,"LEFT",left and 9 or 1,0)
    label:SetPoint("RIGHT",button,"RIGHT",style=="disclosure" and -18 or -1,0)
    label:SetJustifyH(left and "LEFT" or "CENTER")
    if style~="navigation" and style~="tab" then UI.Surface(button,style) end
    if style=="disclosure" then
        local narrow=width<=40
        local mark=UI.MenuGlyph(button,"plus",narrow and "CENTER" or "RIGHT",narrow and 0 or -10,.95,.74,.5)
        function button:SetExpanded(on)
            self.selection:SetShown(not not on)
            UI.SetMenuGlyph(mark,on and "minus" or "plus")
        end
        button:SetExpanded(false)
    elseif style=="step" and (text=="+" or text=="-") then
        -- Retain the button's actual text for native semantics, replacing only
        -- its visible font glyph. The sign stays centred in 16/20px steppers.
        local function hideFont() label:SetAlpha(0) end
        UI.MenuGlyph(button,text=="+" and "plus" or "minus","CENTER",0,.97,.9,.84)
        button:HookScript("OnEnable",hideFont)
        button:HookScript("OnDisable",hideFont)
        button:HookScript("OnShow",hideFont)
        hideFont()
    end
    Place(button, parent, x, y, width, 22)
    button:SetText(text)
    button:SetScript("OnClick", click)
    return button
end


function UI.Heading(parent, text, x, y, width)
    local heading = Label(parent, text, x, y, width, "GameFontNormal")
    local line = parent:CreateTexture(nil, "BACKGROUND")
    line:SetPoint("TOPLEFT",heading,"BOTTOMLEFT")
    line:SetSize(width,1)
    line:SetColorTexture(.66,.43,.32,.46)
    heading:SetTextColor(.94,.73,.50)
    return heading
end
for _, style in ipairs({ "link", "primary", "danger", "disclosure", "quiet", "grip", "navigation" }) do
    UI[style] = function(parent, text, x, y, width, click)
        return Button(parent, text, x, y, width, click, style)
    end
end

UI.pageTips = {
    quick="Turn components on or off and jump to their settings.",
    appearance="Choose a theme and fonts for the dock, individual components and the WoW interface.",
    profiles="Save, load or restore a setup.",
    center="Set up the centre dock, health and resource text, shortcuts and opacity.",
    docked="Choose the rows shown normally, on hover and in battle. Set button size, spacing and macro names.",
    assign="Choose which WoW action bars supply docked and situational buttons.",
    immersive="Choose what stays visible while the dock is tucked away.",
    combat="Configure Offensive and Support bars. Bar visibility and switching apply to both layouts.",
    nameplates="Style overhead names, health bars and markers. WoW still supplies the nameplates.",
    units="Edit the shared Player frame alongside the Enemy or Friendly target. WoW frames can be shown independently.",
    timers="Choose which timers to show and which layout they follow.",
    loot="Place loot rolls and received items together or choose separate positions for each layout.",
    party="Configure party badges, raid buff indicators and battleground flag carriers.",
    chat="Configure chat tabs, messages, notifications and Compact mode.",
    minimap="Set up the dock minimap and its visibility.",
    meter="Choose how to display and position combat statistics.",
    tooltips="Adjust tooltip appearance and placement.",
    tracker="Set up the dock's quest panel and player information.",
    objective="Change how the WoW objective tracker appears.",
}
function UI.Tip(widget,title,message)
    widget:HookScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(message,1,1,1,true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave",function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
end


function UI.SetSwitch(button,on)
    local thumb=button.menuThumb
    if not thumb then return Dock.Theme.SetSwitch(button,on) end
    thumb:ClearAllPoints()
    thumb:SetPoint(on and "RIGHT" or "LEFT",button,on and "RIGHT" or "LEFT",on and -4 or 4,0)
    if on then thumb:SetColorTexture(.93,.72,.47) else thumb:SetColorTexture(.42,.34,.32) end
    local text=button:GetFontString()
    text:ClearAllPoints()
    text:SetPoint("LEFT",button,"LEFT",on and 2 or 17,0)
    text:SetPoint("RIGHT",button,"RIGHT",on and -17 or -2,0)
    button:SetText(on and "On" or "Off")
end

function UI.Switch(parent)
    local button=Button(parent,"",0,0,58,function()end,"field")
    button:ClearAllPoints()
    button.menuThumb=button:CreateTexture(nil,"OVERLAY")
    button.menuThumb:SetSize(11,15)
    button:HookScript("OnDisable",function(self)self:SetAlpha(.55)end)
    button:HookScript("OnEnable",function(self)self:SetAlpha(1)end)
    UI.SetSwitch(button,false)
    return button
end

local function Switch(parent, x, y, click)
    local button = UI.Switch(parent)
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
        if value == "auto" and (c.auto == "letters" or c.auto == "portrait" or c.auto == "caption" or c.auto=="slots") then value = 0 end
        if type(value) ~= "number" then return end
        value = math.max(c.low, math.min(c.high, math.floor(value / c.step + 0.5) * c.step))
        if c.auto == "letters" and value > 0 and value < 3 then value = 3 end
        if value ~= c.current then adjust(value - c.current) end
    end
    local function move(direction)
        if not c.enabled then return end
        box:ClearFocus()
        if c.auto == "letters" and direction < 0 and c.current == 3 then return apply(0) end
        local current = c.current
        if c.auto == "caption" then
            if direction < 0 and current <= 96 then return apply(0) end
            if current == 0 then current = c.autoSize end
        end
        if c.auto == "portrait" then
            if direction < 0 and current <= 16 then return apply(0) end
            if current == 0 then current = c.autoSize end
        end
        apply(current + direction * (IsShiftKeyDown() and c.fast or c.step))
    end
    c.down = Button(parent, "-", x, y, edge, function() move(-1) end, "step")
    c.up = Button(parent, "+", x + width - edge, y, edge, function() move(1) end, "step")
    UI.Surface(box,"field")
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
        if c.auto == "portrait" then GameTooltip:AddLine("Type Auto to follow the bars, or enter 16 to 64.") end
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
    local menu = UI.Dropdown(parent)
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
    local scale = math.min(1.06, math.max(1, width - 2 * margin) / windowWidth,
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
    if activePage=="nameplates" and Options.RefreshNameplateScale then Options.RefreshNameplateScale() end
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
    panelHeight = 650
    panel:SetSize(windowWidth, panelHeight)
    local wide = activePage=="combat" and layoutEditor.view=="units"
    local width = wide and contentWidth or panelWidth
    if page.header then
        if activePage~="nameplates" then
            local section=wide and layoutEditor.sections[editedBar]
            local scopeHeight=section and section.grid.scopeHeight or 36
            page.headerHeight = wide and (75 + scopeHeight + (layoutEditor.previewRankHeight or 0)) or 72
            if activePage=="combat" and layoutEditor.SizeHeaderControls then layoutEditor.SizeHeaderControls(wide) end
            page.title:SetText(wide and "Unit frames" or layoutEditor.view=="loot" and "Loot notifications" or "Situational action bars")
        end
        page.header:SetHeight(page.headerHeight)
        page.scroll:ClearAllPoints()
        page.scroll:SetPoint("TOPLEFT",page.header,"BOTTOMLEFT",activePage=="nameplates" and 0 or (contentWidth-width)/2,0)
    end
    local visibleHeight = panelHeight - pageOffset - 12 - (page.headerHeight or 0)
    page.scroll:SetSize(width, visibleHeight)
    page.frame:SetSize(width, math.max(visibleHeight, contentHeight))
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
    row.rules:SetText((editingAppearance == "combat" and "Opacity rules (%d)" or "Rules (%d)"):format(#profile.rules))
    SetRuleSpace(row, 0)
    editingAppearance, ruleEditor.height = nil, 0
    ruleEditor.moreExpanded = false
    ruleEditor.frame:Hide()
end

-- The inspector borrows the actual menu controls. Remember navigation state,
-- never the underlying settings: changes made in the inspector must survive Done.
function layoutEditor.RememberMenu(session)
    session.disclosures,session.selections={},{}
    local function remember(frame)
        if frame then session.disclosures[frame]=frame:IsShown() end
    end
    remember(layoutEditor.position)
    remember(visibilityControls)
    for role,section in pairs(layoutEditor.sections) do
        session.selections[role]=section.grid.selected
        remember(section.nativeDetails)
        for _,block in ipairs(section.grid.blocks) do remember(block.details) end
        remember(section.grid.miniatureDetails)
    end
    for _,group in pairs(combatGrid.groups) do remember(group.body) end
    session.rules,session.moreRules=editingAppearance,ruleEditor.moreExpanded
end

function layoutEditor.RestoreMenu(session)
    for frame,shown in pairs(session.disclosures) do frame:SetShown(shown) end
    for role,selected in pairs(session.selections) do layoutEditor.sections[role].grid.selected=selected end
    if session.rules then
        local row=appearanceRows[session.rules].frame
        editingAppearance=session.rules
        ruleEditor.moreExpanded=session.moreRules
        ruleEditor.frame:SetParent(row)
        ruleEditor.frame:ClearAllPoints()
        ruleEditor.frame:SetPoint("TOPLEFT",row,"BOTTOMLEFT",0,-3)
        ruleEditor.frame:Show()
    end
end

function Options.SetLayoutPreview(role,view,key)
    local entering=role and not Options.layoutPreview
    local session=layoutEditor.session
    if role and not Dock:CanEditFloatingOpacity() then return false end
    if entering then
        session={role=editedBar,view=layoutEditor.view,button=combatGrid.button,
            scroll=pages[activePage].scroll:GetVerticalScroll(),offsets={},
            pair=Options.framePreviewPair,frame=Options.framePreview,
            timer=layoutEditor.CurrentTimer(),timerPreview=Dock.TimerVisibility:GetSelectedPreview()}
        if activePage=="combat" and (not view or view==session.view) and role==session.role then
            local headings=layoutEditor.view=="units" and 30 or 0
            session.offsets[session.view]=math.max(0,session.scroll+headings)
        elseif activePage=="timers" then
            session.offsets.timer=math.max(0,session.scroll-46)
        end
        layoutEditor.RememberMenu(session)
        layoutEditor.session=session
    end
    if role then editedBar=role end
    Options.framePreview = nil
    Options.framePreviewPair = nil
    Options.layoutPreview = role
    if not role and Options.dockPreview then Dock:SetDockPreview(nil) end
    Dock.Bars:SetEditingRole(role and Dock.Bars:GetCombatContainer(role) and role or nil)
    Dock.TimerVisibility:SetSelectedPreview(nil)
    Dock.TimerVisibility:SetLayoutPreview(role)
    Dock.SituationalFrames:SetPreview(role)
    Dock.LootRolls:SetPreview(role)
    local toolbar = layoutEditor.toolbar
    if role then
        panel:Hide()
        toolbar:Show()
        if entering then
            layoutEditor.OpenInspector(view or layoutEditor.view,key)
        elseif session and session.viewing=="timer" then
            Dock.TimerVisibility:SetSelectedPreview(session.key)
        end
    elseif toolbar and toolbar:IsShown() then
        layoutEditor.CloseInspector()
        toolbar:Hide()
        layoutEditor.session=nil
        if session then
            editedBar,layoutEditor.view,combatGrid.button=session.role,session.view,session.button
            layoutEditor.RestoreMenu(session)
            layoutEditor.SelectTimer(session.timer)
            layoutEditor.returnScroll=session.scroll
        end
        panel:Show()
    end
    return true
end

function layoutEditor.Done()
    local session=layoutEditor.session
    Options.SetLayoutPreview(nil)
    if session and Dock:CanEditFloatingOpacity() then
        if session.pair then
            Options.SetFramePreview(session.pair,session.frame,session.pair.grid.partner(session.frame))
        elseif session.timerPreview then
            Dock.TimerVisibility:SetSelectedPreview(session.timerPreview)
        end
    end
    Options:Refresh(settings)
end

-- Pair appearance preview is separate from linked whole-layout editing.
function Options.StopFramePreview()
    if not Options.framePreview then return end
    Options.framePreview,Options.framePreviewPair=nil,nil
    Dock.SituationalFrames:SetPreview(nil)
    if layoutEditor.UpdatePreviewRank then layoutEditor.UpdatePreviewRank() end
end

function Options.SetFramePreview(owner,key,partner)
    if not Dock:CanEditFloatingOpacity() then return false end
    if Options.layoutPreview then
        Options.SetLayoutPreview(nil)
        layoutEditor.view="units"
    end
    Dock.TimerVisibility:SetSelectedPreview(nil)
    Options.framePreview,Options.framePreviewPair=key,owner
    Dock.SituationalFrames:SetPreview(key,partner)
    return true
end

-- Unit frames and loot share the situational workspace.
-- Context/section navigation never changes a saved layout or visibility.
function layoutEditor.RefreshSidebarSelection()
    local selected = activePage=="combat" and layoutEditor.view~="bar" and layoutEditor.view or activePage
    for key,section in pairs(pages) do
        section.marker:SetShown(key==selected)
        section.tab.selection:SetShown(key==selected)
    end
end

-- Navigation is local to this UI session. Keep each role and view independent.
UI.scrollPositions = {}
function UI.PageKey()
    if activePage=="combat" then return editedBar.."/"..layoutEditor.view end
    return activePage
end
function UI.RememberScroll()
    local page=pages[activePage]
    if page and page.scroll and not Options.layoutPreview then
        UI.scrollPositions[UI.PageKey()]=page.scroll:GetVerticalScroll()
    end
end
function UI.RestoreScroll()
    local scroll=pages[activePage].scroll
    scroll:UpdateScrollChildRect()
    scroll:SetVerticalScroll(math.min(UI.scrollPositions[UI.PageKey()] or 0,scroll:GetVerticalScrollRange()))
end

local function SetPage(requested)
    local page = (requested=="units" or requested=="loot") and "combat" or requested
    UI.RememberScroll()
    if Options.framePreview and (page~=activePage or page=="combat") then Options.StopFramePreview() end
    if Options.layoutPreview then Options.SetLayoutPreview(nil) layoutEditor.returnScroll=nil end
    if activePage == "timers" and page ~= "timers" then Dock.TimerVisibility:SetSelectedPreview(nil) end
    CloseOpacityRules()
    if page=="combat" then layoutEditor.view=requested=="combat" and "bar" or requested end
    activePage = page
    for key, section in pairs(pages) do
        if section.scroll then section.scroll:SetShown(key == page) end
        if section.header then section.header:SetShown(key==page) end
    end
    layoutEditor.RefreshSidebarSelection()
    if page == "appearance" then Options.RefreshFonts() else Options.RefreshFontButton() end
    if page == "nameplates" and Options.RefreshNameplates then Options.RefreshNameplates() end
    if page == "center" or page == "docked" then refreshDockedSection() end
    if page == "chat" then Options:RefreshChatTabChoices() end
    if page == "combat" or page == "timers" or page == "profiles" then Options:Refresh(settings) end
    UpdatePanelSize()
    UI.RestoreScroll()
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
    local combat = key == "combat"
    if combat then frame:SetHeight(54) end
    appearanceRows[key] = {
        frame = frame,
        label = Label(frame, label or group.label, 14, 1, 214),
        base = UI.Counter(frame, combat and 312 or 246, 0, combat and 110 or 78, function(step)
            local scope = ResolveAppearanceKey(key)
            Dock:SetBaseOpacity(scope, settings.appearance[scope].base + step)
        end),
        rules = UI.disclosure(frame, "", combat and 14 or 344, combat and 29 or 0, combat and 408 or 78, function() ToggleOpacityRules(key) end),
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
    centerMode = UI.Dropdown(page)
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
    local picker = UI.Dropdown(page)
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

Options.StyleGroups = {
    {"Action bars", "actionStyle"}, {"Situational action bars", "situationalStyle"},
    {"Cooldowns & timers", "cooldownStyle"}, {"Auras", "auraStyle"},
    {"Player buffs & debuffs", "playerAuraStyle"},
}

function Options.StylePicker(page, key, x, y, width)
    local picker = UI.Dropdown(page)
    Place(picker, page, x, y, width, 22)
    picker:SetupMenu(function(_, menu)
        local profile = settings
        local function selected(value)
            if key == "all" then
                if Dock.TimerVisibility:HasLegacyStyle() then return false end
                for _, entry in ipairs(Options.StyleGroups) do
                    if Dock.ActionStyles.Get(settings, entry[2]) ~= value then return false end
                end
                return true
            end
            if key == "cooldownStyle" and Dock.TimerVisibility:HasLegacyStyle() then return false end
            return Dock.ActionStyles.Get(settings, key) == value
        end
        local function selectStyle(value)
            if settings ~= profile or not Dock:CanEditFloatingOpacity() or selected(value) then return end
            local all = key == "all"
            for _, entry in ipairs(Options.StyleGroups) do
                local field = entry[2]
                if (all or key == field) and field ~= "cooldownStyle" then settings[field] = value end
            end
            if all or key == "actionStyle" or key == "situationalStyle" then Dock.Bars:RefreshStyles(settings) end
            if all or key == "auraStyle" then Dock.ActionStyles.RefreshAuras(settings) end
            if all or key == "playerAuraStyle" then Dock.ActionStyles.PlayerAuras(value) end
            if (all or key == "cooldownStyle") and (Dock.TimerVisibility:HasLegacyStyle()
                or Dock.ActionStyles.Get(settings,"cooldownStyle")~=value) then Dock.TimerVisibility:SetStyle(value) end
            Options:Refresh(settings)
        end
        for _, name in ipairs({"Native", "Classic", "Modern"}) do
            MenuRadio(menu, name, selected, selectStyle, name)
        end
    end)
    if key == "all" then
        picker:SetDefaultText("Mixed")
        UI.Tip(picker, "All icon styles", "Set all five styles below together. You can still change each one separately.")
    elseif key == "playerAuraStyle" then
        UI.Tip(picker, "Player buffs & debuffs", "Styles WoW’s on-screen buff and debuff icons, without changing their layout or interactions. Private auras stay native; restricted icons update when safe.")
    elseif key == "auraStyle" then
        UI.Tip(picker, "Auras", "Styles class auras, stances and forms on the dock, plus buffs and debuffs on all ForeverDock unit frames.")
    elseif key == "cooldownStyle" then
        picker:SetDefaultText("Existing timer styles")
        UI.Tip(picker, "Cooldowns & timers", "Shared with Appearance and Cooldowns. Applies to all cooldown icons, tracked bars and swing timers.")
    end
    return picker
end

function Options.BuildFonts(page)
    local fonts = Dock.Fonts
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
        frames="Names and values on ForeverDock player, enemy and friendly targets, target of target and pet frames. Blizzard frames have a separate setting below.",
        chat="ForeverDock chat tabs, feed and managed chat windows. External chat addons control their own messages.",
        tips="Tooltip cards drawn by ForeverDock. Original game tooltips have a separate setting below.",
        tracker="The small quest panel on the dock. The expanded objective list is separate.",
        meter="Names, figures and headings on the ForeverDock damage meter.",
        party="Party members shown along the dock, separate from Blizzard party frames.",
        menu="ForeverDock options, buttons and menu labels.",
        ui="Main font for Blizzard windows. The settings below follow this choice unless you override them. Game leaves the existing font alone.",
        units="Blizzard player, target, focus and pet names and shared health and power text. Does not style floating nameplates.",
        plates="Shared font and effects for overhead nameplates managed by the Nameplates component. Plain world names and targeted unit frames are separate.",
        world="Plain world names when no nameplate is shown. Minimum name size is a native WoW accessibility setting. Typography effects are shared experimental choices with floating combat text.",
        combat="Damage and healing numbers that float over the world. Typography effects are shared experimental choices with overhead names.",
        objective="The expanded list of tracked quests and objectives. The dock quest panel is separate.",
        quests="Quest titles, descriptions, dialogue and reward text using Blizzard quest fonts.",
        nativeTips="Shared Blizzard tooltip titles and body text. Does not replace custom addon tooltips.",
        nativeChat="Blizzard chat font templates. Dock chat settings and individual chat windows can override them.",
        nativeBars="Shared Blizzard number fonts used for quantities and keybinds. Use Action bars & timers for ForeverDock bars.",
        zone="Large area names displayed when entering a zone or subzone.",
        books="Blizzard book, letter and invoice text.",
    }
    local owners, ownershipKnown = {}, {}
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
    local function field(parent, key, title, y, width, x)
        x = x or 14
        local label = Label(parent, title, x, y, width)
        local hit = CreateFrame("Frame", nil, parent)
        Place(hit, parent, x, y, width, 21)
        hit:EnableMouse(true)
        hint(hit, key, title)
        return label
    end

    local components = {
        {"frames","Unit frames"}, {"dock","Centre dock"}, {"actions","Action bars & timers"},
        {"chat","Chat"}, {"tips","Tooltip cards"}, {"tracker","Dock quest tracker"},
        {"meter","Damage meter"}, {"party","Party tracker"}, {"menu","Menus"},
    }
    local categories = {
        {"ui","General interface"}, {"units","WoW unit frames"},
        {"world","Overhead names"}, {"combat","Floating combat text"},
        {"objective","Objective tracker"}, {"quests","Quest log & dialogue"},
        {"nativeTips","WoW tooltips"}, {"nativeChat","WoW chat"},
        {"nativeBars","WoW bar numbers"}, {"zone","Zone names"}, {"books","Books & mail"},
    }
    local function isGroup(key) return key == "primary" or key == "ui" or key == "worldText" end
    local native = {plates=true}
    for _, item in ipairs(categories) do native[item[1]] = true end
    local function faceDefault(key)
        if key == "primary" then return "DockExtended" end
        if key == "ui" then return "default" end
        return native[key] and "interface" or "match"
    end
    local function pref(key, suffix)
        return key == "primary" and suffix == "Scale" and "scale" or key .. (suffix or "")
    end
    local function readOwner(key)
        if not native[key] then return nil, true end
        local ok, owner = pcall(fonts.Owner, key)
        if not ok or (issecretvalue and issecretvalue(owner)) or (owner ~= nil and type(owner) ~= "string") then
            return nil, false
        end
        return owner, true
    end
    local function worldEffectsAvailable()
        if InCombatLockdown() then return false, "Change outside combat." end
        if type(fonts.WorldTextEffectsAvailable) ~= "function" then return false, "Unavailable in this client." end
        local ok, available, reason = pcall(fonts.WorldTextEffectsAvailable)
        if not ok or (issecretvalue and issecretvalue(available)) or available ~= true then
            if (issecretvalue and issecretvalue(reason)) or type(reason) ~= "string" then reason = "Unavailable in this client." end
            return false, reason
        end
        return true
    end
    local function canEdit(key)
        if InCombatLockdown() then return false end
        if key == "worldText" then return worldEffectsAvailable() end
        local owner, known = readOwner(key)
        return known and not owner
    end
    local function supportsSlug()
        if type(fonts.SupportsSlug) ~= "function" then return false end
        local ok, supported = pcall(fonts.SupportsSlug)
        return ok and not (issecretvalue and issecretvalue(supported)) and supported == true
    end
    local function slug(value) return value == "SLUG" or value == "SLUG,OUTLINE" or value == "OUTLINE,SLUG" end
    local function effectiveFace(key, prefs)
        local value = prefs[key] or faceDefault(key)
        if value == "interface" then value = prefs.ui or faceDefault("ui") end
        if value == "match" then value = prefs.primary or faceDefault("primary") end
        return value
    end
    local function effectiveOutline(key, prefs)
        local value = prefs[pref(key, "Outline")]
        if key == "worldText" then return value end
        if not value or value == "inherit" then
            value = prefs[(native[key] and "ui" or "primary") .. "Outline"]
        end
        return value
    end
    local function effectsApply(key, prefs)
        -- General interface supplies defaults to independently customised native areas.
        return not native[key] or key == "ui" or choices[effectiveFace(key, prefs)] ~= nil
    end

    local refresh, expanded
    local unitFontExpanded = false
    local nativeExpanded = false
    local function viewingUnitFonts()
        return layoutEditor.view == "units" and (activePage == "combat" or Options.layoutPreview)
    end
    local function fontChanged()
        refresh()
        -- The paired unit comparison and the layout inspector share the same
        -- rows. Refresh their actual height and selectors after an edit there.
        if viewingUnitFonts() then Options:Refresh(settings) end
    end
    local function set(key, suffix, value)
        if not canEdit(key) then return end
        if suffix and not effectsApply(key, settings.fonts or {}) then return end
        local field = pref(key, suffix)
        if suffix == "Outline" and slug(value) and key ~= "worldText" and not supportsSlug() then return end
        if suffix == "Shadow" and slug(effectiveOutline(key, settings.fonts or {}))
            and (key == "worldText" or supportsSlug() and not isGroup(key)) then
            return -- Keep the selected shadow, ready to use if Slug is switched off.
        end
        if value == "inherit" then
            if settings.fonts then settings.fonts[field] = nil end
        else
            settings.fonts = settings.fonts or {}
            settings.fonts[field] = value
        end
        fontChanged()
    end
    local function hasOverride(key, prefs)
        return prefs[key] ~= nil or prefs[pref(key,"Scale")] ~= nil
            or prefs[pref(key,"Outline")] ~= nil or prefs[pref(key,"Shadow")] ~= nil
    end
    local function resetArea(key)
        if not canEdit(key) or not settings.fonts then return end
        local prefs = settings.fonts
        for _, suffix in ipairs({"","Scale","Outline","Shadow"}) do prefs[pref(key,suffix)] = nil end
        fontChanged()
    end

    local gameChoices = {}
    local function fontPicker(parent, key, title, width)
        field(parent, key, title, 1, 168)
        local menu = UI.Dropdown(parent)
        Dock.Fonts.Style(menu.Text, "menu")
        Place(menu, parent, 185, 0, width, 22)
        hint(menu, key, title)
        if not gameChoices[key] then
            local path, gameLabel = fonts.GameChoice(key)
            local gameFont = CreateFont("ForeverDockGamePicker" .. key)
            gameFont:SetFontObject(GameFontHighlight)
            if path then
                local ok, applied = pcall(gameFont.SetFont, gameFont, path, 14, "")
                if not ok or applied == false then
                    gameFont:SetFontObject(GameFontHighlight)
                    gameLabel = "Game (native font)"
                end
            end
            gameChoices[key] = {font=gameFont, label=gameLabel}
        end
        local gameFont, gameLabel = gameChoices[key].font, gameChoices[key].label
        menu:SetupMenu(function(_, root)
            local function selected(id) return ((settings.fonts or {})[key] or faceDefault(key)) == id end
            local profile = settings
            local function choose(id) if profile == settings and not selected(id) then set(key, nil, id) end end
            if faceDefault(key) == "interface" then
                MenuRadio(root, "Follow WoW interface", selected, choose, "interface")
            end
            if key ~= "primary" then
                MenuRadio(root, "Follow Primary font", selected, choose, "match")
            end
            local function sample(label, id, font)
                local entry = root:CreateRadio(label, selected, choose, id)
                entry:AddInitializer(function(button)
                    if button.fontString then button.fontString:SetFontObject(font) end
                end)
            end
            sample(gameLabel, "default", gameFont)
            for _, item in ipairs(fonts.list) do sample(item[2], item[1], choices[item[1]]) end
        end)
        return menu
    end

    help.Scale = "Overrides the area's default text size. Some components have fixed size limits."
    help.Outline = "Default preserves each text's own template styling. Labels describe readable template metadata at the last reload; Mixed means different styles. Pending choices apply after reload. Slug uses smooth rendering without explicit shadow or monochrome."
    help.Shadow = "Default preserves each text's own shadow. Mixed means different shadows; Varies means source text can differ. Strong preserves the original On setting. Pending choices apply after reload. Slug suppresses shadow."
    local effectNames = {
        Outline={none="None",OUTLINE="Outline",THICKOUTLINE="Thick outline",SLUG="Slug",
            ["SLUG,OUTLINE"]="Slug + outline",["OUTLINE,SLUG"]="Slug + outline"},
        Shadow={off="None",subtle="Subtle",on="Strong"},
    }
    local function defaultDescription(key,suffix)
        if not effectsApply(key,settings.fonts or {}) then return "Not applied" end
        if suffix == "Shadow" and not isGroup(key) and slug(effectiveOutline(key,settings.fonts or {})) and supportsSlug() then
            return "Suppressed"
        end
        if type(fonts.DefaultEffect) ~= "function" then return "Unavailable" end
        local ok, label = pcall(fonts.DefaultEffect, key, suffix)
        return ok and not (issecretvalue and issecretvalue(label)) and type(label)=="string" and label or "Unavailable"
    end
    local function inheritedDescription(key,suffix)
        local prefs=settings.fonts or {}
        if not effectsApply(key,prefs) then return "Not applied" end
        local parent=native[key] and "ui" or "primary"
        if suffix == "Scale" then
            local scale=tonumber(prefs[parent.."Scale"]) or (parent=="primary" and tonumber(prefs.scale)) or 100
            return ("%g%%"):format(math.max(85,math.min(115,scale)))
        end
        if suffix == "Shadow" and slug(effectiveOutline(key,prefs)) and supportsSlug() then return "Suppressed" end
        local value=prefs[pref(parent,suffix)]
        -- Parent Default preserves each child's own templates, not an
        -- aggregate of unrelated components' defaults.
        local name=not (issecretvalue and issecretvalue(value)) and effectNames[suffix][value]
        if name then
            if suffix=="Outline" and (slug(value) or value=="OUTLINE,SLUG") and not supportsSlug() then
                return "Slug N/A"
            end
            return name
        end
        return defaultDescription(key,suffix)
    end
    local function effectPicker(parent, key, suffix, title, y)
        field(parent, suffix, title, y + 1, 137, 24)
        local menu = UI.Dropdown(parent)
        Dock.Fonts.Style(menu.Text, "menu")
        Place(menu, parent, 171, y, 227, 22)
        hint(menu, suffix, title)
        local group=isGroup(key)
        local fallback = group and suffix=="Scale" and 100 or "inherit"
        local function selectedMode()
            local value = (settings.fonts or {})[pref(key,suffix)]
            if group and suffix=="Scale" and value=="inherit" then value=nil end
            if group and suffix~="Scale" and value=="keep" then value="inherit" end
            if key=="worldText" and value=="default" then value="inherit" end
            if suffix=="Outline" and value=="OUTLINE,SLUG" then value="SLUG,OUTLINE" end
            return value or fallback
        end
        local function shortEffect(text,compact)
            if not compact then return text end
            return ({["Original shadow"]="Original",["Outline + mono"]="Mono outline",
                ["Thick + mono"]="Mono thick"})[text] or text
        end
        local function description(id, compact)
            if id=="inherit" and not group then
                local follow = native[key] and (compact and "WoW" or "Follow WoW interface")
                    or (compact and "Primary" or "Follow Primary")
                return follow .. " (" .. shortEffect(inheritedDescription(key,suffix),compact) .. ")"
            end
            if id=="keep" or (id=="inherit" and group and suffix~="Scale") then
                if key=="worldText" then return "Default (game)" end
                return "Default (" .. shortEffect(defaultDescription(key,suffix),compact) .. ")"
            end
            if suffix=="Scale" then return ("%g%%"):format(type(id)=="number" and id or 100) end
            local name=effectNames[suffix][id]
            if name and suffix=="Outline" and slug(id) and key ~= "worldText" and not supportsSlug() then return name .. " (N/A)" end
            if compact then return name or "Unavailable" end
            if suffix=="Outline" then
                if id=="OUTLINE" then return "Normal outline" end
            elseif id=="on" or id=="subtle" then
                return name.." shadow"
            end
            return name or "Unavailable"
        end
        menu:SetSelectionText(function() return description(selectedMode(),true) end)
        menu:SetupMenu(function(_, root)
            local items={}
            if suffix == "Scale" then
                if not group then items[#items+1] = "inherit" end
                for n=85,115,5 do items[#items+1] = n end
            elseif suffix == "Outline" then
                items={"inherit"}
                if not group then items[#items+1]="keep" end
                for _, id in ipairs({"none","OUTLINE","THICKOUTLINE","SLUG","SLUG,OUTLINE"}) do items[#items+1]=id end
            else
                items={"inherit"}
                if not group then items[#items+1]="keep" end
                for _, id in ipairs({"off","subtle","on"}) do items[#items+1]=id end
            end
            local function selected(id) return selectedMode() == id end
            local profile = settings
            local function choose(id) if profile == settings and not selected(id) then set(key, suffix, id) end end
            for _, id in ipairs(items) do
                local label=description(id,false)
                if suffix == "Outline" and slug(id) and key ~= "worldText" and not supportsSlug() then
                    local entry = root:CreateRadio(label, selected, choose, id)
                    if entry.SetEnabled then entry:SetEnabled(false) end
                else
                    MenuRadio(root, label, selected, choose, id)
                end
            end
        end)
        return menu
    end
    -- Keep the verified native accessibility CVar independent of experimental
    -- shared world-renderer font treatment preferences.
    local function worldNameSize()
        local unavailable = "Unavailable in this client."
        if type(fonts.WorldNameSize) ~= "function" then return nil, nil, false, unavailable end
        local ok, current, default, writable, reason = pcall(fonts.WorldNameSize)
        local function number(value)
            if (issecretvalue and issecretvalue(value)) or type(value) ~= "number"
                or value ~= value or value == math.huge or value == -math.huge then return nil end
            return value
        end
        if not ok then return nil, nil, false, unavailable end
        current, default = number(current), number(default)
        writable = current ~= nil and type(fonts.SetWorldNameSize) == "function"
            and not (issecretvalue and issecretvalue(writable)) and writable == true
        if (issecretvalue and issecretvalue(reason)) or type(reason) ~= "string" then
            if writable then reason = nil else reason = unavailable end
        end
        return current, default, writable, reason
    end

    local fontRows = {}
    local function addRow(parent, key, title, linked)
        local row = {key=key, title=title, linked=linked, frame=CreateFrame("Frame", nil, parent), effects={}}
        local frame = row.frame
        local world = key == "world"
        row.engineText = world or key == "combat"
        row.face = fontPicker(frame, key, title, 204)
        if native[key] then
            row.status = Label(frame, "", 185, 1, row.engineText and 204 or 237)
            row.status:SetHeight(26)
        end
        do
            row.toggle = UI.disclosure(frame, "", 395, 0, 27, function()
                if linked then
                    unitFontExpanded = not unitFontExpanded
                    fontChanged()
                else
                    if expanded == key then expanded = nil else expanded = key end
                    if row.size then row.sizeFailure = nil end
                    refresh()
                    UpdatePanelSize()
                end
            end)
            UI.Tip(row.toggle, title, row.engineText and "Experimental shared world text effects. Full WoW restart required."
                or "Text size, outline and shadow. Expand to adjust or reset this area.")
            row.detail = CreateFrame("Frame", nil, frame)
            Place(row.detail, frame, 14, 28, 408, 136)
            UI.Surface(row.detail, "field")
            if world then
                Label(row.detail, "Minimum name size", 10, 5, 222):SetHeight(24)
                row.size = UI.Counter(row.detail, 250, 5, 148, function(delta)
                    row.sizeFailure = nil
                    local current, _, writable = worldNameSize()
                    -- Re-read before every edit. A changed native value cannot
                    -- turn a stale edit/step into a different requested size.
                    if not row.detail:IsVisible() or not Dock:CanEditFloatingOpacity()
                        or not writable or current ~= row.size.current then
                        refresh()
                        return
                    end
                    local value = math.max(0, math.min(64, math.floor((current + delta) / 2 + .5) * 2))
                    if value ~= current then
                        local ok, accepted = pcall(fonts.SetWorldNameSize, value)
                        if not ok or (issecretvalue and issecretvalue(accepted)) or accepted ~= true then
                            row.sizeFailure = "WoW rejected size; try again outside combat."
                        end
                    end
                    refresh()
                end)
                row.sizeNote = Label(row.detail, "", 10, 33, 388)
                row.sizeNote:SetHeight(27)
                row.sizeStatus = Label(row.detail, "", 10, 63, 388)
                row.sizeStatus:SetHeight(28)
                row.detail:RegisterEvent("CVAR_UPDATE")
                row.detail:RegisterEvent("ADDON_LOADED")
                row.detail:RegisterEvent("PLAYER_REGEN_ENABLED")
                row.detail:RegisterEvent("PLAYER_REGEN_DISABLED")
                row.detail:SetScript("OnEvent", function(self, event, name)
                    if not self:IsVisible() then return end
                    if event == "CVAR_UPDATE" and ((issecretvalue and issecretvalue(name)) or type(name) ~= "string"
                        or name:lower() ~= "worldtextminsize") then return end
                    row.sizeFailure = nil
                    refresh()
                end)
            end
            if row.engineText then
                local shared = CreateFrame("Frame", nil, row.detail)
                row.shared = shared
                Place(shared, row.detail, 0, world and 65 or 0, 408, 180)
                Label(shared, "Experimental shared world text effects", 10, 4, 388, "GameFontNormal"):SetHeight(24)
                row.effects.Outline = effectPicker(shared, "worldText", "Outline", "Text treatment", 31)
                row.effects.Shadow = effectPicker(shared, "worldText", "Shadow", "Shadow", 58)
                row.note = Label(shared, "", 10, 86, 388)
                row.note:SetHeight(69)
                row.reset = Button(shared, "Reset font", 10, 158, 150, function() resetArea(key) end, "quiet")
                UI.Tip(row.reset, "Reset this font", "Restore this area's font preference only. Shared effects and native name size are unchanged.")
                row.resetShared = Button(shared, "Reset shared effects", 170, 158, 228, function()
                    if not canEdit("worldText") or not settings.fonts then return end
                    settings.fonts.worldTextOutline, settings.fonts.worldTextShadow = nil, nil
                    fontChanged()
                end, "quiet")
                UI.Tip(row.resetShared, "Reset shared effects", "Restore default treatment and shadow for both overhead names and floating combat text. Fonts and native name size are unchanged.")
            else
                -- The detail's left edge is inset; keep inputs aligned with the main font selector.
                local y = 5
                for _, item in ipairs({{"Scale","Text size"},{"Outline","Text treatment"},{"Shadow","Shadow"}}) do
                    row.effects[item[1]] = effectPicker(row.detail, key, item[1], item[2], y)
                    y = y + 27
                end
                row.note = Label(row.detail, "", 10, 86, 388)
                row.note:SetHeight(42)
                row.reset = Button(row.detail, "Reset this area", 10, 110, 145, function() resetArea(key) end, "quiet")
                UI.Tip(row.reset, "Reset this area", "Restore this area's default font, text size, outline and shadow. Other areas are unchanged.")
            end
        end
        if not linked then fontRows[key] = row end
        return row
    end

    field(page, "theme", "Theme", 44, 160)
    themePicker = ThemeDropdown(page, 185, 44, 237)
    hint(themePicker, "theme", "Theme")
    Divider(page, 75)
    Label(page, "Action, cooldown & aura styling", 14, 85, 408, "GameFontNormal")
    Label(page, "All icon styles", 14, 112, 170, "GameFontNormal")
    local styles = { Options.StylePicker(page, "all", 185, 110, 237) }
    Divider(page, 139)
    for i, entry in ipairs(Options.StyleGroups) do
        local y = 148 + (i-1)*30
        Label(page, entry[1], 14, y+2, 170)
        styles[i+1] = Options.StylePicker(page, entry[2], 185, y, 237)
    end
    Divider(page, 299)
    Label(page, "ForeverDock fonts", 14, 309, 180, "GameFontNormal")
    Label(page, "Font", 198, 309, 164, "GameFontNormalSmall")
    Label(page, "Effects", 362, 309, 60, "GameFontNormalSmall", "RIGHT")
    local primary = addRow(page, "primary", "Primary font")
    local componentRows = {}
    for _, item in ipairs(components) do componentRows[#componentRows+1] = addRow(page,item[1],item[2]) end
    local shareRow = CreateFrame("Frame", nil, page)
    field(shareRow, "share", "Share fonts with other addons", 2, 314)
    local share = Switch(shareRow, 364, 0, function()
        if InCombatLockdown() then return end
        settings.fonts = settings.fonts or {}
        settings.fonts.share = settings.fonts.share == false
        refresh()
    end)
    hint(share, "share", "Share fonts with other addons")

    local nameplates = CreateFrame("Frame", nil, page)
    Label(nameplates, "Nameplate text", 14, 0, 170, "GameFontNormal")
    Label(nameplates, "Font", 185, 0, 180, "GameFontNormalSmall")
    Label(nameplates, "Effects", 362, 0, 60, "GameFontNormalSmall", "RIGHT")
    local plateDescription=Label(nameplates,"",14,24,408)
    plateDescription:SetHeight(44)
    local plateFont = addRow(nameplates,"plates","Shared font")
    local plateLink=UI.link(nameplates,"Open Nameplates controls",185,0,237,function() SetPage("nameplates") end)
    local plateTop=0

    local nativeHeader = CreateFrame("Frame", nil, page)
    local nativeToggle = UI.disclosure(nativeHeader, "Other WoW fonts (original UI)", 14, 0, 408, function()
        nativeExpanded = not nativeExpanded
        if not nativeExpanded and native[expanded] and expanded ~= "plates" then expanded = nil end
        refresh()
        UpdatePanelSize()
    end)
    Label(nativeHeader, "Style WoW's own frames and windows that you keep instead of or alongside ForeverDock.", 14, 26, 408):SetHeight(44)
    local wow = CreateFrame("Frame", nil, page)
    Label(wow, "Area", 14, 0, 168, "GameFontNormalSmall")
    Label(wow, "Font", 185, 0, 180, "GameFontNormalSmall")
    Label(wow, "Effects", 362, 0, 60, "GameFontNormalSmall", "RIGHT")
    local nativeRows = {}
    for _, item in ipairs(categories) do nativeRows[#nativeRows+1] = addRow(wow,item[1],item[2]) end
    local function applyFonts()
        if InCombatLockdown() or not fonts.Pending(settings) then return end
        -- The inspector is a preview. Leave it cleanly before a requested reload.
        if Options.layoutPreview then layoutEditor.Done() end
        (C_UI and C_UI.Reload or ReloadUI)()
    end
    local function refreshApply(button, shown, exact)
        local pending, combat = fonts.Pending(settings), InCombatLockdown()
        if exact then button:SetShown(shown) else button:SetShown(shown or pending) end
        button:SetEnabled(pending and not combat)
        button.selection:SetShown(pending and not combat)
        button:SetAlpha(pending and 1 or .45)
        button:SetText(pending and (combat and "Reload after combat" or "Apply and reload UI") or "Fonts up to date")
    end
    local reload = UI.primary(panel, "Apply and reload UI", windowWidth - 405, 9, 147, applyFonts)
    Options.RefreshFontButton = function()
        refreshApply(reload, activePage == "appearance" or viewingUnitFonts())
    end
    local reset = Button(page, "Reset font choices", 14, 0, 185, function()
        if InCombatLockdown() then return end
        settings.fonts = nil
        refresh()
    end)
    local function refreshRow(row, open, visibleGroup)
        local key, prefs, editable = row.key, settings.fonts or {}, not InCombatLockdown()
        if editable then owners[key], ownershipKnown[key] = readOwner(key) end
        local known, owner = ownershipKnown[key] ~= false, owners[key]
        local available = known and not owner
        if row.status then
            row.status:SetShown(not available)
            row.status:SetText(owner and ("Managed by " .. owner) or "Font manager unavailable")
        end
        row.face:SetShown(available)
        if visibleGroup then row.face:Update() end
        row.face:SetEnabled(editable and available)
        if not available and open and not row.engineText then
            if row.linked then unitFontExpanded = false else expanded = nil end
            open = false
        end
        if row.toggle then
            row.toggle:SetShown(available or row.engineText)
            row.toggle:SetExpanded(open)
            if row.engineText then
                if open and visibleGroup then
                    local top = 0
                    if row.size then
                        local current, default, writable, reason = worldNameSize()
                        -- A face manager does not own this separate WoW accessibility CVar.
                        local enabled = editable and writable and Dock:CanEditFloatingOpacity()
                        UI.SetCounter(row.size, current, 0, 64, 10, nil, enabled, 2, nil,
                            "Native minimum character-name size. 0 removes the forced minimum.")
                        local note = default == 0 and "0 = game default. " or default and ("Game default: %g. "):format(default) or "0 removes minimum. "
                        row.sizeNote:SetText(note .. "Immediate; not in profiles.")
                        local status = not enabled and (reason or "Close Edit Mode to adjust.") or row.sizeFailure or ""
                        row.sizeStatus:SetText(status or "")
                        row.sizeStatus:SetShown(status ~= nil and status ~= "")
                        top = status and status ~= "" and 95 or 65
                    end
                    local writable, reason = worldEffectsAvailable()
                    local usingSlug = slug(effectiveOutline("worldText", prefs))
                    row.effects.Outline:Update()
                    row.effects.Shadow:Update()
                    row.effects.Outline:SetEnabled(writable)
                    row.effects.Shadow:SetEnabled(writable and not usingSlug)
                    local note = "Full restart required. NPC labels may ignore effects; combat text may also change."
                    if usingSlug and writable then note = note .. " Slug omits shadow." end
                    if not writable then note = note .. " " .. (reason or "Unavailable.") end
                    row.note:SetText(note)
                    local noteHeight = not writable and 90 or usingSlug and 69 or 51
                    row.note:SetHeight(noteHeight)
                    local bottom = 86 + noteHeight + 4
                    row.reset:ClearAllPoints()
                    row.resetShared:ClearAllPoints()
                    Place(row.reset, row.shared, 10, bottom, 150, 22)
                    Place(row.resetShared, row.shared, 170, bottom, 228, 22)
                    row.resetShared:SetEnabled(writable and (prefs.worldTextOutline ~= nil or prefs.worldTextShadow ~= nil))
                    row.shared:ClearAllPoints()
                    Place(row.shared, row.detail, 0, top, 408, bottom + 28)
                    row.detail:SetHeight(top + bottom + 28)
                    row.expandedHeight = 28 + top + bottom + 33
                end
            else
                local apply = effectsApply(key, prefs)
                local usingSlug = slug(effectiveOutline(key, prefs))
                local supported = usingSlug and supportsSlug()
                for suffix, menu in pairs(row.effects) do
                    if visibleGroup and open then menu:Update() end
                    menu:SetEnabled(editable and available and apply and (suffix ~= "Shadow" or not supported or isGroup(key)))
                end
                local note = not apply and "Choose a custom WoW font to apply these effects."
                    or usingSlug and not supported and "Slug is unavailable. Standard rendering is used; your preference is kept."
                    or supported and (isGroup(key) and "Slug omits shadow; other text may inherit this setting." or "Slug omits shadow. Your shadow choice is kept.")
                    or ""
                row.note:SetText(note)
                row.note:SetShown(note ~= "")
                row.reset:ClearAllPoints()
                Place(row.reset, row.detail, 10, note ~= "" and 129 or 86, 145, 22)
                row.detail:SetHeight(note ~= "" and 156 or 113)
                row.expandedHeight = note ~= "" and 190 or 147
            end
        else
            row.reset:SetShown(available)
        end
        row.reset:SetEnabled(editable and available and hasOverride(key, prefs))
        if row.detail then row.detail:SetShown(open) end
        local height = open and row.detail and row.expandedHeight or 30
        row.height = height
        return height
    end

    -- An alternate view of the exact same fonts row, not an independent
    -- setting or another renderer. The single disclosure state follows both
    -- Offensive and Support pairs; no saved frame or miniature field is touched.
    function Options.BuildSharedUnitFonts(parent, width)
        Label(parent,"Font & effects (all unit frames)",14,3,width-200,"GameFontNormal"):SetHeight(24)
        local helper = Label(parent,"Same as Appearance, including pets and miniatures. Individual outlines are now shared. Reload to apply.",14,29,width-28)
        helper:SetHeight(46)
        local row = addRow(parent,"frames","Font",true)
        local inspectorApply = UI.primary(parent,"Apply and reload UI",width-174,3,160,applyFonts)
        return function()
            local visible = viewingUnitFonts() and parent:IsVisible()
            local h = refreshRow(row,unitFontExpanded,visible)
            row.frame:ClearAllPoints()
            Place(row.frame,parent,(width-436)/2,78,436,h)
            -- Normal pages have the one global Apply control in the title bar.
            -- Layout editing hides that bar; use the same action here instead.
            refreshApply(inspectorApply,visible and not not Options.layoutPreview,true)
            return h+84
        end
    end

    refresh = function()
        local prefs, editable = settings.fonts or {}, not InCombatLockdown()
        for key, row in pairs(fontRows) do
            refreshRow(row,expanded == key,activePage == "appearance" and (key == "plates" or not native[key] or nativeExpanded))
        end
        themePicker:SetEnabled(editable)
        for _, picker in ipairs(styles) do
            picker:Update()
            picker:SetEnabled(Dock:CanEditFloatingOpacity())
        end
        share:SetEnabled(editable)
        UI.SetSwitch(share, prefs.share ~= false)
        reset:SetEnabled(editable)
        Options.RefreshFontButton()

        local function placeRow(row, parent, y)
            local height = row.height
            row.frame:ClearAllPoints()
            Place(row.frame, parent, 0, y, 436, height)
            return y + height
        end
        local y = placeRow(primary, page, 335)
        for _, row in ipairs(componentRows) do y = placeRow(row, page, y) end
        shareRow:ClearAllPoints()
        Place(shareRow, page, 0, y + 5, 436, 30)
        y = y + 42
        plateDescription:SetText(Dock.NameplateSettings and not Dock.NameplateSettings:Enabled(settings) and "Nameplates are off. Your choices stay saved until you enable the component." or "Shared by all overhead nameplates. Plain world names are separate.")
        local plateY = placeRow(plateFont, nameplates, 68)
        plateLink:ClearAllPoints()
        Place(plateLink,nameplates,185,plateY+2,237,22)
        plateY=plateY+32
        plateTop=y
        nameplates:ClearAllPoints()
        Place(nameplates, page, 0, y, 436, plateY)
        y = y + plateY + 8
        nativeHeader:ClearAllPoints()
        Place(nativeHeader, page, 0, y, 436, 74)
        nativeToggle:SetExpanded(nativeExpanded)
        y = y + 74
        wow:SetShown(nativeExpanded)
        if nativeExpanded then
            local nativeY = 24
            for _, row in ipairs(nativeRows) do
                nativeY = placeRow(row, wow, nativeY)
            end
            wow:ClearAllPoints()
            Place(wow, page, 0, y, 436, nativeY)
            y = y + nativeY + 8
        end
        reset:ClearAllPoints()
        Place(reset, page, 14, y + 8, 185, 22)
        local previousHeight = pages.appearance.height
        pages.appearance.height = y + 42
        if activePage == "appearance" and ruleEditor and previousHeight ~= pages.appearance.height then
            UpdatePanelSize()
        end
    end
    function Options.OpenNameplateFonts()
        expanded="plates"
        SetPage("appearance")
        refresh()
        local scroll=pages.appearance.scroll
        scroll:UpdateScrollChildRect()
        scroll:SetVerticalScroll(math.min(plateTop,scroll:GetVerticalScrollRange()))
    end
    Options.RefreshFonts = refresh
    refresh()
end

local function BuildCenterPage(page, groups)
    Label(page, "Dock theme", 14, 43, 123)
    UI.link(page, "Appearance & fonts", 140, 42, 190, function() SetPage("appearance") end)
    Label(page, "Also applies to windows with ForeverDock styling enabled.", 14, 70, 408)
    Divider(page, 100)
    Label(page,"Class abilities",14,106,123,"GameFontNormal")
    classControlsMode=UI.Dropdown(page)
    Place(classControlsMode,page,140,105,270,22)
    classControlsMode:SetupMenu(function(_, menu)
        local function selected(value) return settings.classControlsMode == value end
        local function choose(value) Dock:SetClassControlsMode(value) end
        menu:CreateRadio("On the dock (automatic)", selected, choose, "auto")
        menu:CreateRadio("Use WoW placement", selected, choose, "native")
    end)
    classControlsHint=Label(page,"",14,130,408)
    classControlsHint:SetHeight(34)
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
    local textMenus={}
    local formats={"legacy","none","current","percent","both","combined"}
    local formatNames={legacy="Label (values on hover)",none="None",current="Current",
        percent="Percentage",both="Current / maximum",combined="Current + percentage"}
    for i,item in ipairs({{"dockHealthText","Health text"},{"dockResourceText","Resource text"}}) do
        local field,label=item[1],item[2]
        local y=214+(i-1)*29
        Label(page,label,14,y+1,123)
        local menu=UI.Dropdown(page)
        Place(menu,page,140,y,270,22)
        menu:SetupMenu(function(_,description)
            local profile=settings
            for _,format in ipairs(formats) do
                description:CreateRadio(formatNames[format],function(v)return Dock.Player:TextFormat(settings,field)==v end,function(v)
                    if profile==settings and Dock:CanEditFloatingOpacity() then Dock:SetDockResourceText(field,v) end
                end,format)
            end
        end)
        textMenus[#textMenus+1]=menu
    end
    Options.RefreshDockTextControls=function()
        for _,menu in ipairs(textMenus) do
            menu:Update()
            menu:SetEnabled(Dock:CanEditFloatingOpacity())
        end
    end
    Divider(page, 269)
    AddDockMode(page, 281)
    wholeOpacity = CreateFrame("Frame", nil, page)
    Place(wholeOpacity, page, 0, 316, panelWidth, 51)
    AddAppearanceHeading(wholeOpacity, 0)
    AddAppearanceRow(wholeOpacity, Dock.Appearance.CenterGroup, 23, "Whole dock")

    partOpacity = CreateFrame("Frame", nil, page)
    Place(partOpacity, page, 0, 316, panelWidth, 197)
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
        local button = UI.Switch(page)
        Place(button, page, 310, y, 57, 25)
        button:SetScript("OnClick", function() Dock:SetImmersiveOption(key, not Enabled()) end)
        switches[index] = function() UI.SetSwitch(button, Enabled()) end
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
    local display = UI.Dropdown(page)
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
        switches[#switches+1] = function() UI.SetSwitch(toggle, enabled()) end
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
        settings.headingSize = math.max(32, math.min(256, (settings.headingSize or 84) + step))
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
        UI.SetCounter(size, settings.headingSize or 84, 32, 256, 5, "")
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
                if field == "Scale" then return rect.percent, Dock.Layout.EditRange.petMin, Dock.Layout.EditRange.petMax end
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

function Options:BuildClassIndicators(page, y)
    local _, class = UnitClass("player")
    local updates = {}
    for _, item in ipairs(Dock.FrameExtras.player) do
        if item[3] == class then
            local field = item[1]
            local title = field == "dockDismiss" and "Docked totem controls" or item[2]
            local function enabled() return settings[field] == true end
            Divider(page, y)
            y = y + 12
            Label(page, title, 14, y + 1, 300)
            local toggle = Switch(page, 350, y, function() Dock:SetNativeFrame(field, not enabled()) end)
            updates[#updates + 1] = function()
                UI.SetSwitch(toggle, enabled())
                toggle:SetEnabled(Dock:CanEditFloatingOpacity())
            end
            y = y + 32
            if field == "dockDismiss" then
                Label(page, "Off uses WoW placement. Individual totem dismissal remains available.", 14, y, 408):SetHeight(34)
                y = y + 38
            end
        end
    end
    local status = Label(page, "", 14, y, 408)
    status:SetHeight(52)
    status:Hide()
    self.RefreshClassIndicators = function()
        for _, update in ipairs(updates) do update() end
        local message = Dock.Companions and Dock.Companions.Status and Dock.Companions:Status()
        local show = type(message) == "string" and message ~= ""
        status:SetText(show and message or "")
        status:SetShown(show)
        UI.classHeight = y + (show and 58 or 0)
    end
    return y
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
        UI.Surface(toolbar,"panel")
        Label(toolbar, "Damage meter   /   Sample data", 14, 10, 360, "GameFontNormal")
        Label(toolbar, "Drag either panel. Scroll the sample to see more rows.", 14, 34, 370)
        local counters, switches = {}, {}
        local function refresh()
            draft.header = draft.title+8
            draft.row = math.max(draft.row, draft.names+2, draft.values+2)
            -- A tall row/header still needs room for at least one player.
            -- Budget the tallest header at the supported 115% font setting, too.
            local minHeight = math.max(80, math.ceil(math.max(24, draft.title * 1.15 + 10) + draft.row + 6))
            draft.height = math.max(draft.height, minHeight)
            preview = meter:Preview(draft)
            for key, c in pairs(counters) do
                local low, high = key == "height" and minHeight or c.min, c.max
                local w, h = Dock.Canvas:GetSize()
                if key == "width" then high = math.min(high, math.floor(w * 100 / draft.scale))
                elseif key == "height" then high = math.min(high, math.floor(h * 100 / draft.scale))
                elseif key == "scale" then high = math.min(high, math.floor(100 * math.min(w / draft.width, h / draft.height))) end
                UI.SetCounter(c, draft[key], low, math.max(low, high), c.jump, c.unit, true)
            end
            for key, b in pairs(switches) do UI.SetSwitch(b, draft[key] == true) end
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
            {"width","Width",160,1000}, {"height","Max height",80,600}, {"scale","Scale",25,200,"%"},
            {"title","Header text",9,28}, {"names","Names",8,28}, {"values","Values",8,28},
            {"row","Row height",10,54}, {"gap","Row gap",0,24}, {"background","Backdrop",0,100,"%"},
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
    headerSide = UI.Dropdown(page)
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

local function MakeSection(page, title, height, headerHeight, width)
    local section = CreateFrame("Frame", nil, page)
    section:SetWidth(width or panelWidth)
    Divider(section, 0, width)
    if title then Label(section, title, 14, 7, 312, "GameFontNormalSmall") end
    local details = CreateFrame("Frame", nil, section)
    Place(details, section, 0, headerHeight or 34, width or panelWidth, height)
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
    chatIdleMode = UI.Dropdown(idleSection)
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
    wakeSources = UI.Dropdown(incomingDetails)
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
    expandedRetention = UI.Dropdown(expandedLifetime)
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
    local dropdown = UI.Dropdown(page)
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
    local placement = UI.Dropdown(page)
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
    local switch = UI.Switch(page)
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
    local hideCollapsed = UI.Switch(controls)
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
        UI.SetSwitch(switch, enabled)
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
        UI.SetSwitch(hideCollapsed, skin:HidesCollapsed())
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
    layoutEditor.CurrentTimer=function() return selected end
    local edit=UI.primary(pages.timers.frame,"Edit layout",282,4,140,function()
        local rule=timers:Get(selected)
        local role=rule=="friendly" and "healing" or rule=="enemy" and "offense" or editedBar
        Options.SetLayoutPreview(role,"timer",selected)
    end)
    layoutEditor.SelectTimer = function(key)
        for _, display in ipairs(timers.displays) do
            if display.key == key then selected, swing = key, display.group == "swings" break end
        end
    end
    local picks={}
    local function group(title,groupKey,y)
        UI.Heading(page,title,14,y,408)
        local list={}
        for _,display in ipairs(timers.displays) do
            if display.group==groupKey then list[#list+1]=display end
        end
        local width=414/#list
        for i,display in ipairs(list) do
            local key=display.key
            local text=({essential="Essential",utility="Utility",buffs="Tracked buffs",bars="Tracked bars"})[key] or display.label
            local button=UI.quiet(page,text,14+(i-1)*width,y+25,width-6,function()
                layoutEditor.SelectTimer(key)
                timers:SetSelectedPreview(nil)
                Options:Refresh(settings)
            end)
            button:SetHeight(27)
            UI.Tip(button,display.label,"Select this display to edit its settings.")
            picks[key]={button=button,title=display.label}
        end
    end
    group("Swing timers","swings",0)
    group("Cooldown displays","cooldowns",60)
    -- A bounded illustration only. The existing Preview timer uses the real display.
    local well=CreateFrame("Frame",nil,page)
    Place(well,page,14,120,408,51)
    UI.Surface(well,"field")
    local sample=CreateFrame("Frame",nil,well)
    sample:SetPoint("CENTER",well,"CENTER")
    UI.Surface(sample,"select")
    local progress=sample:CreateTexture(nil,"ARTWORK")
    progress:SetPoint("TOPLEFT",sample,"TOPLEFT",1,-1)
    progress:SetPoint("BOTTOMLEFT",sample,"BOTTOMLEFT",1,1)
    local caption=Dock.Fonts.Text("menu",sample,nil,"OVERLAY","GameFontHighlightSmall")
    caption:SetPoint("CENTER",sample,"CENTER")
    local icons={}
    -- Example spell icons only. These never query the player's active spells.
    local samples={135932,136048,135940,132154,135975}
    for i=1,5 do
        icons[i]=well:CreateTexture(nil,"ARTWORK")
        icons[i]:SetTexture(samples[i])
    end
    local heading=Label(page,"",14,178,408,"GameFontNormal")
    local sourceHint=Label(page,"",14,201,408)
    local help=Label(page,"",14,222,408)
    help:SetHeight(38)
    local y=265
    local choices = {
        { key = "default", label = "Use WoW visibility" },
        { key = "enemy", label = "Follow Offensive" },
        { key = "friendly", label = "Follow Support" },
    }
    Label(page, "Visibility", 14, y, 174)
    local visibility = UI.Dropdown(page)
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
    local placement = UI.Switch(page)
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
    local anchor = UI.Dropdown(page)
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
    Label(page, "Cooldowns & timers", 14, y, 174)
    local style = Options.StylePicker(page, "cooldownStyle", 195, y - 3, 227)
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
        edit:SetEnabled(editable and enabled)
        preview:SetShown(not inspecting)
        manager:SetShown(not inspecting)
        for key,pick in pairs(picks) do
            pick.button.selection:SetShown(key==selected)
            pick.button:SetEnabled(not inspecting)
        end
        heading:SetText(picks[selected].title.." settings")
        manager:SetEnabled(editable)
        local mode = swing and timers:SwingStyle(selected)
        local bars=swing or selected=="bars"
        sample:SetShown(bars)
        local selectedStyle = Dock.ActionStyles.Get(settings, "cooldownStyle")
        local factor=size/100
        if bars then
            local w=swing and timers:SwingDimension(selected,"width") or 100
            local h=swing and timers:SwingDimension(selected,"height") or 100
            local width=math.min(380,math.max(36,2.15*w*factor))
            local height=math.min(39,math.max(6,.18*h*factor))
            sample:SetSize(width,height)
            Dock.ActionStyles.Border(sample, sample, selectedStyle, true)
            progress:SetWidth(width*.64)
            if swing and mode~="ForeverDock" then progress:SetColorTexture(.39,.33,.25)
            else progress:SetColorTexture(.65,.39,.16) end
            caption:SetText(picks[selected].title)
            caption:SetShown(height>=14 and width>=100)
            sample:SetAlpha(alpha/100)
        end
        local iconSize=math.min(37,math.max(10,26*factor))
        for i,icon in ipairs(icons) do
            icon:SetShown(not bars)
            Dock.ActionStyles.Crop(icon, selectedStyle)
            Dock.ActionStyles.Border(well, icon, not bars and selectedStyle or "Native", false)
            if not bars then
                icon:ClearAllPoints()
                icon:SetPoint("CENTER",well,"CENTER",(i-3)*(iconSize+4),0)
                icon:SetSize(iconSize,iconSize)
                icon:SetAlpha(alpha/100)
            end
        end
        style:Update()
        style:SetEnabled(editable)
        resizeHint:SetText(swing and "Drag the corner to scale everything. Width and Height stretch the bar without resizing the text. Set both to 100% to reset."
            or "Drag the preview to move it. Drag its lower-right handle to resize it.")
        dimensions:SetShown(swing)
        if swing then
            local w, wMin, wMax = timers:SwingDimension(selected, "width")
            local h, hMin, hMax = timers:SwingDimension(selected, "height")
            UI.SetCounter(width, w, wMin, wMax, 10, "%", editable and enabled)
            UI.SetCounter(height, h, hMin, hMax, 10, "%", editable and enabled)
        end
        opacityLabel:SetText(mode == "ForeverDock" and "Display opacity" or "Opacity (% of WoW)")
        sourceHint:SetText(swing and "Enable swing timers in WoW. WoW handles timing."
            or "Choose tracked spells in WoW’s Cooldown Manager.")
        help:SetText(mode == "fallback" and "ForeverDock style unavailable. Use Display size to shrink the WoW artwork."
            or mode == "ForeverDock" and "Your opacity applies directly. Red text indicates an out-of-range target."
            or swing and "WoW: width 85%+ and height 70%+. Use Display size to shrink further."
            or timers:Get(selected) == "default" and "Enable this display in WoW. Its normal visibility rules apply."
            or "Set visibility to Always in WoW. ForeverDock can hide a display, but cannot force WoW to show it.")
        reason:SetText(not editable and "Finish combat or Edit Mode to edit timers."
            or not enabled and "Turn on Position with ForeverDock to preview, move and resize this display."
            or "Reset position returns this display to its WoW anchor within the layout.")
        UI.SetSwitch(placement, enabled)
        placement:SetEnabled(editable)
        anchor:SetEnabled(editable and enabled)
        visibility:SetEnabled(editable)
        preview:SetEnabled(editable and enabled)
        preview.selection:SetShown(not not timers:GetSelectedPreview())
        preview:SetText(timers:GetSelectedPreview() and "End preview" or "Preview timer")
        UI.SetCounter(scale, size, timers.ScaleRange[1], timers.ScaleRange[2], 5, "%", editable and enabled)
        UI.SetCounter(opacity, alpha, 5, 100, 10, "%", editable and enabled)
    end
    return y + 38
end

local function FloatingDropdown(parent, label, y, choices, isSelected, selectValue, labels, available, markDisabled, roleGuard)
    Label(parent, label, 14, y + 1, 182)
    local dropdown = UI.Dropdown(parent)
    Place(dropdown, parent, 200, y, 222, 22)
    local function Populate(_, description)
        local menuRole,menuProfile=editedBar,settings
        for _, value in ipairs(choices) do
            local enabled = not available or available(value)
            local text = (labels or floatingNames)[value]
            if markDisabled and not enabled then text = text .. " (off)" end
            local item = description:CreateRadio(text, isSelected, function(v)
                if not roleGuard or (editedBar==menuRole and settings==menuProfile) then selectValue(v) end
            end, value)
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
    local role,profile = editedBar,settings
    SourceMenu(description, role, function(bar)
        return Dock.Layout.GetFloatingSource(settings, role) == bar
    end, function(bar)
        if editedBar==role and settings==profile then Dock:SetFloatingSource(role, bar) end
    end)
end

local function EditFloatingBar(role)
    if editedBar ~= role then
        UI.RememberScroll()
        local live=Options.framePreviewPair~=nil
        if live then Options.StopFramePreview() end
        Dock.TimerVisibility:SetSelectedPreview(nil)
        CloseOpacityRules()
        editedBar, combatGrid.button = role, 1
        if Options.layoutPreview then
            Options.SetLayoutPreview(role)
        else
            if live then
                local section=layoutEditor.sections[role]
                local selected=section.grid.selected
                Options.SetFramePreview(section,selected,section.grid.partner(selected))
            end
        end
        Options:Refresh(settings)
        if not Options.layoutPreview then UI.RestoreScroll() end
    end
end

local function ToggleRole(role)
    return Dock:SetSituationalBarEnabled(role, not Dock.Layout.RoleEnabled(settings, role))
end

local function TooltipPlacementWarning()
    if not Dock.Layout.Managed(settings, "tooltips") and Dock.Layout.Managed(settings, "tracker") and settings.trackerAtScreenEdge then
        return "WoW tooltips may cover the tracker. Choose “Tracker beside dock” in Dock quest tracker."
    end
end

local function DockRowMenus(parent, normalY, hoverY, battleY, triggerY)
    local function Menu(label, y, populate)
        Label(parent, label, 14, y + 1, 154)
        local control = UI.Dropdown(parent)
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
    local rows, editingSlot, initialEntry, initialName = {}, nil, nil, nil
    local locked = "Finish combat or Edit Mode before changing profiles."
    local summary = Label(page, "", 14, 40, 408, "GameFontNormal")
    summary:SetHeight(20)
    Label(page, "Times are local. WoW stores spells, keybindings and tracked cooldowns separately.", 14, 61, 408):SetHeight(34)
    local lockNote=Label(page,locked,14,97,408)
    lockNote:SetHeight(24)
    lockNote:Hide()

    local refresh
    local function Update()
        local before=pages.profiles.height
        refresh(Dock:CanEditFloatingOpacity())
        if activePage=="profiles" and pages.profiles.height~=before then UpdatePanelSize() end
    end
    local function StopEditing()
        local row=editingSlot and rows[editingSlot]
        editingSlot,initialEntry,initialName=nil,nil,nil
        if row then
            row.editor:Hide()
            row.note:SetText("")
        end
    end
    local function Cancel()
        StopEditing()
        Update()
    end
    local function Edit(slot,existing)
        if not Dock:CanEditFloatingOpacity() then return end
        local entry=Dock:GetProfileSlot(slot)
        if (entry~=nil)~=existing then return end
        StopEditing()
        editingSlot,initialEntry,initialName=slot,entry,entry and entry.name
        local row=rows[slot]
        row.field:SetText(initialName or "")
        row.note:SetText(initialName and "Rename only; saved settings and time stay the same." or "Enter a name for this setup.")
        Update()
        row.field:SetFocus()
        row.field:HighlightText()
    end
    local function SaveName(slot)
        if editingSlot~=slot then return end
        if not Dock:CanEditFloatingOpacity() then Cancel() return end
        local row=rows[slot]
        local name=row.field:GetText():match("^%s*(.-)%s*$")
        if name=="" or name:find("[%c|]") then
            row.note:SetText("Enter a name without line breaks or the | character.")
            return
        end
        local entry=Dock:GetProfileSlot(slot)
        if entry~=initialEntry or (entry and entry.name~=initialName) then Cancel() return end
        if entry and name==entry.name then Cancel() return end
        local update=entry and Dock.RenameProfile or Dock.SaveProfile
        if update(Dock,slot,name) then Cancel() end
    end

    local function CanChange(slot,entry,name)
        return Dock:CanEditFloatingOpacity() and entry~=nil and Dock:GetProfileSlot(slot)==entry
            and entry.name==name and not Dock:ProfileMatchesCurrent(slot)
    end
    local function Change(slot,save)
        local entry=Dock:GetProfileSlot(slot)
        local name=entry and entry.name
        if not CanChange(slot,entry,name) then return end
        StopEditing()
        Update()
        local message=save and ("Replace '%s' in slot %d with your current setup?"):format(name,slot)
            or ("Load '%s'? Your current setup will be available under Recovery."):format(name)
        ConfirmProfileChange(message,function()
            -- A slot can be renamed/replaced, the setup may now match, or
            -- combat may have started while the confirmation was open.
            if CanChange(slot,entry,name) then
                if save then Dock:SaveProfile(slot,name) else Dock:LoadProfile(slot) end
            end
            Update()
        end)
    end

    -- The native disabled font alone leaves our custom button plates looking active.
    -- Give available actions a resting theme tint, and inactive ones neutral ink
    -- and subdued chrome. This is deliberately local to the Profiles page.
    local function Availability(button,enabled,danger)
        enabled=not not enabled
        if button.profileAvailable==enabled then return end
        button.profileAvailable=enabled
        button:SetEnabled(enabled)
        button:SetAlpha(enabled and 1 or .78)
        if not danger then
            if not button.profileFill then
                local fill=button:CreateTexture(nil,"ARTWORK",nil,1)
                fill:SetPoint("TOPLEFT",button,"TOPLEFT",4,-4)
                fill:SetPoint("BOTTOMRIGHT",button,"BOTTOMRIGHT",-4,4)
                Dock.Theme.Color(fill,"SetColorTexture","accent",.75,.51,.28,.26)
                button.profileFill=fill
            end
            button.profileFill:SetShown(enabled)
        end
        local label=button:GetFontString()
        if label then
            label:SetAlpha(1)
            if enabled then Dock.Theme.Color(label,"SetTextColor","highlight",1,.9,.74)
            else Dock.Theme.Color(label,"SetTextColor","profileUnavailable",.69,.69,.69) end
        end
    end

    for slot=1,Dock.ProfileSlots do
        local group=CreateFrame("Frame",nil,page)
        group:SetSize(panelWidth,50)
        local title=Label(group,"",14,0,408,"GameFontNormal")
        title:SetWordWrap(true)
        title:SetNonSpaceWrap(true)
        title:SetMaxLines(3)
        title:SetJustifyV("TOP")
        local dateLabel=Label(group,"",14,1,408)
        dateLabel:SetJustifyV("TOP")
        dateLabel:SetAlpha(.8)
        dateLabel:SetWordWrap(false)
        local state=Label(group,"",232,22,190)
        state:SetHeight(22)
        state:SetWordWrap(false)
        local actions=CreateFrame("Frame",nil,group)
        Place(actions,group,0,20,panelWidth,22)
        local create=Button(actions,"Save",14,0,60,function() Edit(slot,false) end)
        local load=Button(actions,"Load",14,0,60,function() Change(slot,false) end)
        local overwrite=Button(actions,"Save",80,0,60,function() Change(slot,true) end)
        local rename=UI.quiet(actions,"Rename",146,0,76,function() Edit(slot,true) end)

        local editor=CreateFrame("Frame",nil,group)
        Place(editor,group,0,20,panelWidth,52)
        local field=CreateFrame("EditBox",nil,editor,"InputBoxTemplate")
        Place(field,editor,22,0,212,22)
        field:SetAutoFocus(false)
        field:SetMaxLetters(26)
        field:SetFontObject(GameFontHighlightSmall)
        Dock.Fonts.Style(field,"menu")
        editor:SetScript("OnHide",function() field:ClearFocus() end)
        field:SetScript("OnEnterPressed",function() SaveName(slot) end)
        field:SetScript("OnEscapePressed",Cancel)
        local note=Label(editor,"",14,24,408)
        note:SetHeight(28)
        UI.primary(editor,"Save",244,0,83,function() SaveName(slot) end)
        UI.quiet(editor,"Cancel",335,0,87,Cancel)
        editor:Hide()
        local rule=group:CreateTexture(nil,"ARTWORK")
        rule:SetHeight(1)
        rule:SetPoint("BOTTOMLEFT",group,"BOTTOMLEFT",14,4)
        rule:SetPoint("BOTTOMRIGHT",group,"BOTTOMRIGHT",-14,4)
        Dock.Theme.Color(rule,"SetColorTexture","accent",.71,.47,.24,.22)
        rule:SetShown(slot<Dock.ProfileSlots)
        rows[slot]={group=group,title=title,dateLabel=dateLabel,state=state,actions=actions,
            create=create,load=load,overwrite=overwrite,rename=rename,editor=editor,field=field,note=note}
    end

    local recovery=CreateFrame("Frame",nil,page)
    recovery:SetSize(panelWidth,92)
    Divider(recovery,0)
    Label(recovery,"Recovery",14,7,408,"GameFontNormal")
    Label(recovery,"Restore the setup from before your last load or reset. Resetting keeps all saved slots.",14,28,408):SetHeight(36)
    local restore=Button(recovery,"Restore previous setup",14,66,198,function()
        if not Dock:CanEditFloatingOpacity() or not Dock:HasProfileRecovery() then return end
        StopEditing()
        Update()
        ConfirmProfileChange("Restore the previous setup?",function()
            if Dock:CanEditFloatingOpacity() and Dock:HasProfileRecovery() then Dock:RestoreProfile() end
            Cancel()
        end)
    end)
    local reset=UI.danger(recovery,"Reset to defaults",224,66,198,function()
        if not Dock:CanEditFloatingOpacity() then return end
        StopEditing()
        Update()
        ConfirmProfileChange("Reset ForeverDock to defaults? Your saved profiles stay available.",function()
            if Dock:CanEditFloatingOpacity() then Dock:ResetProfile() end
            Cancel()
        end)
    end)
    local function Move(group,y)
        group:ClearAllPoints()
        group:SetPoint("TOPLEFT",page,"TOPLEFT",0,-y)
    end
    local function At(group,parent,y)
        group:ClearAllPoints()
        group:SetPoint("TOPLEFT",parent,"TOPLEFT",0,-y)
    end
    local function ValidMetric(value)
        return not (issecretvalue and issecretvalue(value))
            and type(value)=="number" and value>0 and value<100000
    end
    local function WidthOf(label,text)
        -- Only public, addon-owned profile names and dates go through here.
        local function read(method,...)
            if not method then return end
            local ok,value=pcall(method,label,...)
            if ok and ValidMetric(value) then return math.ceil(value) end
        end
        return read(label.GetUnboundedStringWidthForText,text)
            or read(label.GetUnboundedStringWidth) or read(label.GetStringWidth)
    end
    local function TextLine(label)
        local _,size=label:GetFont()
        return math.max(16,math.ceil((ValidMetric(size) and size or 14)*1.25)+2)
    end
    local function PlaceHeader(row,title,stamp)
        local w,gap=408,8
        row.title:SetText(title)
        row.title:SetWidth(w)
        row.title:SetWordWrap(false)
        row.dateLabel:SetText(stamp or "")
        row.dateLabel:SetShown(stamp~=nil)
        row.dateLabel:SetWidth(w)
        local titleWidth=WidthOf(row.title,title)
        local dateWidth=stamp and WidthOf(row.dateLabel,stamp)
        local line=TextLine(row.title)
        local dateLine=TextLine(row.dateLabel)
        local dateY=1
        -- A short name carries its own date, rather than pointing across a
        -- whole page to a separate column. Overflow stacks the date locally.
        local inline=stamp and titleWidth and dateWidth and titleWidth+gap+dateWidth+4<=w
        if inline then
            row.title:SetWidth(titleWidth+2)
            row.title:SetHeight(line)
            row.dateLabel:ClearAllPoints()
            row.dateLabel:SetPoint("TOPLEFT",row.title,"TOPRIGHT",gap-2,-dateY)
            row.dateLabel:SetWidth(dateWidth+2)
        else
            row.title:SetWordWrap(true)
            if not titleWidth or titleWidth>w then
                local h=row.title:GetStringHeight()
                if ValidMetric(h) then line=math.max(line,math.ceil(h)+2)
                elseif not titleWidth or titleWidth>w then
                    -- Old clients without font metrics: allow for long public
                    -- names without imposing a permanent three-line heading.
                    local _,size=row.title:GetFont()
                    local estimate=titleWidth or #title*(ValidMetric(size) and size or 14)
                    if estimate>w then line=line*3 end
                end
            end
            row.title:SetHeight(line)
            dateY=line
            row.dateLabel:ClearAllPoints()
            row.dateLabel:SetPoint("TOPLEFT",row.group,"TOPLEFT",14,-dateY)
        end
        row.dateLabel:SetHeight(dateLine)
        return stamp and math.max(line,dateY+dateLine) or line
    end

    refresh=function(editable)
        if activePage~="profiles" or not page:IsVisible() then return end
        local activeSlot,dirty=Dock:GetActiveProfile()
        if activeSlot then
            summary:SetText(dirty and ("Slot %d: unsaved changes"):format(activeSlot)
                or ("Active profile: slot %d (saved)"):format(activeSlot))
        else
            summary:SetText("Current setup: no active profile")
        end
        lockNote:SetShown(not editable)
        local y=99+(not editable and 24 or 0)
        for slot,row in ipairs(rows) do
            local entry=Dock:GetProfileSlot(slot)
            if editingSlot==slot and (not editable or initialEntry~=entry or (entry and entry.name~=initialName)) then StopEditing() end
            local editing=editingSlot==slot
            local matches=false
            if entry then
                if activeSlot==slot then matches=not dirty
                else matches=Dock:ProfileMatchesCurrent(slot) end
            end
            local title=("Slot %d: %s"):format(slot,entry and entry.name or "Empty")
            local savedAt=entry and entry.savedAt
            local stamp=entry and (type(savedAt)=="number" and date("%d %b %Y, %H:%M",savedAt) or "Not recorded")
            local header=PlaceHeader(row,title,stamp)
            local state=entry and (slot==activeSlot and (dirty and "Active · Unsaved changes" or "Active · Saved")
                or matches and "Matches current setup") or nil
            row.state:SetText(state or "")
            row.state:SetShown(state~=nil)
            row.state:ClearAllPoints()
            local actionY=header+2
            -- Status shares the button line. Allocate a separate line only
            -- while the inline naming editor actually needs the whole width.
            if state and editing then
                row.state:SetPoint("TOPLEFT",row.group,"TOPLEFT",14,-actionY)
                row.state:SetWidth(408)
                actionY=actionY+22
            else
                row.state:SetPoint("TOPLEFT",row.group,"TOPLEFT",232,-actionY)
                row.state:SetWidth(190)
            end
            row.state:SetAlpha(slot==activeSlot and 1 or .85)
            At(row.actions,row.group,actionY)
            At(row.editor,row.group,actionY)
            row.actions:SetShown(not editing)
            row.editor:SetShown(editing)
            row.create:SetShown(entry==nil)
            row.load:SetShown(entry~=nil)
            row.overwrite:SetShown(entry~=nil)
            row.rename:SetShown(entry~=nil)
            Availability(row.create,editable and entry==nil)
            Availability(row.load,editable and entry~=nil and not matches)
            Availability(row.overwrite,editable and entry~=nil and not matches)
            Availability(row.rename,editable and entry~=nil)
            Move(row.group,y)
            local height=actionY+(editing and 52 or 22)+10
            row.group:SetHeight(height)
            y=y+height
        end
        Move(recovery,y+4)
        pages.profiles.height=y+101
        Availability(restore,editable and Dock:HasProfileRecovery())
        Availability(reset,editable,true)
    end

    -- Some setters do not broadcast a general refresh. Re-evaluate all slots
    -- once a second only on the visible Profiles page, including matches
    -- while the active dirty indicator is unchanged. Leave name input alone.
    local elapsedSinceCheck=0
    page:HookScript("OnUpdate",function(_,elapsed)
        if activePage~="profiles" or not page:IsVisible() then return end
        elapsedSinceCheck=elapsedSinceCheck+elapsed
        if elapsedSinceCheck<1 then return end
        elapsedSinceCheck=0
        Update()
    end)
    page:HookScript("OnShow",Update)
    page:HookScript("OnHide",function()
        elapsedSinceCheck=0
        StopEditing()
    end)
    return refresh
end

-- The overhead-plate editor is independent of the targeted Unit frames page.
-- Navigation, sample selection, expanded sections and the copy source are UI
-- state only. All profile changes use the same guarded Core actions.
function Options.BuildNameplates(page,header)
    local S=Dock.NameplateSettings
    local roles={{"friendlyPlayer","Friendly players"},{"friendlyNpc","Friendly NPCs"},
        {"enemyPlayer","Enemy players"},{"enemyNpc","Enemy NPCs"}}
    local groups={{"look","Style & text"},{"size","Size & position"},{"indicators","Indicators"}}
    local scope,tab="friendlyPlayer","look"
    -- Preview-only state; never stored in profiles or applied to world plates.
    local previewState,previewCast,previewRank="normal","off","normal"
    local previewAura,previewMarker,previewCombat=true,false,true
    local states={{"normal","Normal"},{"target","Target"},{"focus","Focus"},{"hover","Hover"}}
    local casts={{"off","Off"},{"casting","Cast"},{"protected","Shield"},{"channel","Channel"}}
    local ranks={{"normal","Normal"},{"elite","Elite"},{"rare","Rare"},{"boss","Boss"}}
    local function playerScope() return scope=="friendlyPlayer" or scope=="enemyPlayer" end
    local showGame=false
    local refresh,gameFailure,inspectCVar,drawerTop
    local numeric={}
    local function endTyping() for _,c in ipairs(numeric)do if c.editing then c.value:ClearFocus() end end end
    local function title(list,id)
        for _,pair in ipairs(list) do if pair[1]==id then return pair[2] end end
        return ""
    end
    local function available()
        local api=Dock.Nameplates
        if not api or not api.Available then return false,"Native nameplates are unavailable." end
        local ok,why=api:Available()
        return ok==true,why
    end
    local function pageOpen() return activePage=="nameplates" and page:IsVisible() end
    local function canEdit()
        return pageOpen() and S:Enabled(settings) and Dock:CanEditFloatingOpacity() and available()
    end
    local function stillCurrent(profile,role,menuTab)
        return settings==profile and scope==role and tab==menuTab and canEdit()
    end
    local function placeRow(row,parent,x,y,w,h)
        row:ClearAllPoints(); Place(row,parent,x,y,w,h)
    end
    local function section(parent)
        return CreateFrame("Frame",nil,parent)
    end
    local function tipLabel(parent,text,x,y,w,h)
        local label=Label(parent,text,x,y,w)
        label:SetHeight(h); label:SetWordWrap(true); label:SetJustifyV("MIDDLE")
        return label
    end
    local master=Switch(header,364,6,function()
        if pageOpen() and Dock:CanEditFloatingOpacity() then Dock:SetComponentEnabled("nameplates",not S:Enabled(settings)) end
    end)
    Label(header,"Enabled",295,7,67)
    UI.Tip(master,"Nameplates","Off restores WoW's visuals and keeps your saved customizations. Native is a style, not the Off switch.")
    Label(header,"Type",14,43,49,"GameFontNormal")
    local scopeMenu=UI.Dropdown(header); Place(scopeMenu,header,65,40,169,25)
    local copy=UI.Dropdown(header); Place(copy,header,240,40,106,25)
    copy:SetSelectionText(function() return "Copy from" end)
    copy:SetupMenu(function(_,root)
        local profile,to=settings,scope
        for _,entry in ipairs(roles) do
            local from=entry[1]
            if from~=to then
                MenuRadio(root,entry[2],function() return false end,function()
                    if profile~=settings or scope~=to or not canEdit() then return end
                    ConfirmProfileChange(("Copy all settings from %s to %s, including health visibility?"):format(title(roles,from),title(roles,to)),function()
                        if profile==settings and scope==to and canEdit() then Dock:CopyNameplateScope(from,to);refresh() end
                    end)
                end,from)
            end
        end
    end)
    local reset=UI.quiet(header,"Reset",352,41,70,function()
        if not canEdit() or not S:HasOverrides(settings,scope) then return end
        local profile,role=settings,scope
        ConfirmProfileChange("Restore original settings for "..title(roles,role).."?",function()
            if profile==settings and role==scope and canEdit() then Dock:ResetNameplateScope(role);refresh() end
        end)
    end)
    scopeMenu:SetSelectionText(function()return title(roles,scope)end)
    scopeMenu:SetupMenu(function(_,root)
        for _,v in ipairs(roles)do MenuRadio(root,v[2],function(id)return scope==id end,function(id)
            if not pageOpen() or scope==id then return end
            endTyping();scope=id
            gameFailure=nil;refresh()
        end,v[1])end
    end)
    -- Keep the sample controls visibly separate from saved/game settings.
    local previewBox=section(header)
    Place(previewBox,header,10,70,416,178)
    UI.Surface(previewBox,"panel")
    local context=tipLabel(previewBox,"",8,4,400,24)
    context:SetTextColor(.94,.73,.50)
    local viewRow=section(previewBox)
    Place(viewRow,previewBox,260,32,152,144)
    local previewRows={}
    local function sampleRow(text)
        local host=section(viewRow);Place(host,viewRow,0,0,152,28)
        local caption=Label(host,text,0,3,52)
        caption:SetWordWrap(true)
        previewRows[#previewRows+1]={host=host,caption=caption}
        return host
    end
    local stateRow=sampleRow("State")
    local stateMenu=UI.Dropdown(stateRow);Place(stateMenu,stateRow,52,0,100,24)
    stateMenu:SetSelectionText(function()return title(states,previewState) end)
    stateMenu:SetupMenu(function(_,root)
        for _,v in ipairs(states)do MenuRadio(root,v[2],function(id)return previewState==id end,function(id)
            if pageOpen() then previewState=id;refresh() end
        end,v[1]) end
    end)
    previewRows[#previewRows].control=stateMenu;previewRows[#previewRows].kind="menu"
    UI.Tip(stateMenu,"Preview state","Compare normal, selected target, focus or hover styling. Preview only.")
    local castRow=sampleRow("Cast")
    local castMenu=UI.Dropdown(castRow);Place(castMenu,castRow,52,0,100,24)
    local function sampleNamesOnly()
        return scope=="friendlyPlayer" and inspectCVar and inspectCVar("nameplateShowOnlyNameForFriendlyPlayerUnits")==true
    end
    castMenu:SetSelectionText(function()return title(casts,previewCast)end)
    castMenu:SetupMenu(function(_,root)
        for _,v in ipairs(casts)do MenuRadio(root,v[2],function(id)return previewCast==id end,function(id)
            if pageOpen() and not sampleNamesOnly() then previewCast=id;refresh() end
        end,v[1]) end
    end)
    previewRows[#previewRows].control=castMenu;previewRows[#previewRows].kind="menu"
    UI.Tip(castMenu,"Sample cast bar","Off, interruptible cast, non-interruptible shield, or channel. Preview only.")
    local rankRow=sampleRow("Rank")
    local rankMenu=UI.Dropdown(rankRow);Place(rankMenu,rankRow,52,0,100,24)
    rankMenu:SetSelectionText(function()return playerScope() and "N/A" or title(ranks,previewRank)end)
    rankMenu:SetupMenu(function(_,root)
        for _,v in ipairs(ranks)do MenuRadio(root,v[2],function(id)return previewRank==id end,function(id)
            if pageOpen() and not playerScope() then previewRank=id;refresh() end
        end,v[1]) end
    end)
    previewRows[#previewRows].control=rankMenu;previewRows[#previewRows].kind="menu"
    UI.Tip(rankMenu,"Sample classification","Normal, Elite, Rare, or Boss NPC. A raid marker may take the place of a native classification icon. Preview only.")
    local auraRow=sampleRow("Auras")
    previewRows[#previewRows].caption:SetWidth(82)
    local auraSwitch=Switch(auraRow,94,0,function()
        if pageOpen() and not sampleNamesOnly() then previewAura=not previewAura;refresh() end
    end)
    previewRows[#previewRows].control=auraSwitch;previewRows[#previewRows].kind="switch"
    UI.Tip(auraSwitch,"Sample auras","Show example buffs, debuffs or control effects that WoW allows for this type. Preview only.")
    local markerRow=sampleRow("Raid marker")
    previewRows[#previewRows].caption:SetWidth(88)
    local markerSwitch=Switch(markerRow,94,0,function()
        if pageOpen() then previewMarker=not previewMarker;refresh() end
    end)
    previewRows[#previewRows].control=markerSwitch;previewRows[#previewRows].kind="switch"
    UI.Tip(markerSwitch,"Sample raid marker","Show a raid marker independently of the other sample indicators. Preview only.")
    local combatRow=sampleRow("Combat")
    previewRows[#previewRows].caption:SetWidth(88)
    local combatSwitch=Switch(combatRow,94,0,function()
        if pageOpen() and not sampleNamesOnly() and S:Get(settings,scope,"health")=="combat" then
            previewCombat=not previewCombat;refresh()
        end
    end)
    previewRows[#previewRows].control=combatSwitch;previewRows[#previewRows].kind="switch";previewRows[#previewRows].conditional=true
    UI.Tip(combatSwitch,"Sample combat","Simulate you or this unit entering or leaving combat. Only the preview is affected.")
    local sampleHost=section(previewBox); Place(sampleHost,previewBox,4,32,248,144)
    local sample=Dock.NameplatePreview:Create(sampleHost);sample:SetAllPoints(sampleHost)
    Options.RefreshNameplateScale=function()
        if header:IsVisible() and sample.RefreshScale then sample:RefreshScale() end
    end
    local tabs,bodies={},{}
    for i,entry in ipairs(groups)do
        local key=entry[1]
        local b=layoutEditor.Tab(header,entry[2],14+(i-1)*136,355,136,function()
            if not pageOpen() or tab==key then return end
            endTyping();tab=key;showGame=false
            refresh()
            pages.nameplates.scroll:SetVerticalScroll(0)
        end)
        tabs[key]=b;bodies[key]=section(page); Place(bodies[key],page,0,8,436,1)
    end
    local function measured(label,minimum)
        label:SetHeight(0)
        local ok,h=pcall(label.GetStringHeight,label)
        if not ok or (issecretvalue and issecretvalue(h)) or type(h)~="number" or h~=h or h<=0 or h==math.huge then h=minimum end
        h=math.max(minimum,math.ceil(h))
        label:SetHeight(h)
        return h
    end
    local function refreshSample()
        local boxY=70
        local sampleY=8+measured(context,24)
        local previewHeight=0
        local wide=false
        local conditional=S:Get(settings,scope,"health")=="combat" and not sampleNamesOnly()
        for _,r in ipairs(previewRows)do
            r.host:SetShown(not r.conditional or conditional)
            if not r.conditional or conditional then
                r.caption:SetWidth(r.kind=="menu" and 52 or 88)
                if measured(r.caption,20)>34 then wide=true end
            end
        end
        local controlsWidth=wide and 196 or 152
        local sampleWidth=408-controlsWidth-8
        for _,r in ipairs(previewRows)do
            if not r.conditional or conditional then
                local cx=r.kind=="menu" and (wide and 78 or 52) or controlsWidth-58
                r.caption:SetWidth(cx-2)
                placeRow(r.control,r.host,cx,0,controlsWidth-cx,r.kind=="menu" and 24 or 23)
                local h=math.max(28,measured(r.caption,20)+6)
                placeRow(r.host,viewRow,0,previewHeight,controlsWidth,h)
                previewHeight=previewHeight+h
            end
        end
        local boxHeight=sampleY+previewHeight+4
        placeRow(previewBox,header,10,boxY,416,boxHeight)
        placeRow(viewRow,previewBox,4+sampleWidth+8,sampleY,controlsWidth,previewHeight)
        stateMenu:Update();castMenu:Update();rankMenu:Update()
        castMenu:SetEnabled(not sampleNamesOnly());rankMenu:SetEnabled(not playerScope())
        UI.SetSwitch(auraSwitch,previewAura and not sampleNamesOnly());auraSwitch:SetEnabled(not sampleNamesOnly())
        UI.SetSwitch(markerSwitch,previewMarker)
        UI.SetSwitch(combatSwitch,previewCombat);combatSwitch:SetEnabled(conditional)
        placeRow(sampleHost,previewBox,4,sampleY,sampleWidth,previewHeight)
        sample:SetSize(sampleWidth,previewHeight)
        sample:Update(settings,scope,{state=previewState,cast=previewCast,rank=playerScope() and "normal" or previewRank,
            aura=previewAura,marker=previewMarker,combat=previewCombat})
        return boxY,boxHeight
    end
    local function revealDrawer()
        local scroll=pages.nameplates.scroll
        scroll:UpdateScrollChildRect()
        if drawerTop then scroll:SetVerticalScroll(math.min(drawerTop,scroll:GetVerticalScrollRange())) end
    end
    local updates={}
    local rows={look={},size={},indicators={}}
    local statusNow,statusFingerprint
    local effectiveNow
    local function liveStatus()
        if not S:Enabled(settings) or not available() then return nil end
        local result={}
        local layout=Dock.NameplateLayout
        if layout and layout.GetStatus then
            local ok,issues=pcall(layout.GetStatus,layout,scope)
            if ok and type(issues)=="table" then for k,v in pairs(issues) do result[k]=v end end
        end
        local style=Dock.NameplateStyle
        local artwork=S:Get(settings,scope,"style")
        local level=S:Get(settings,scope,"level")
        if style and style.LevelStatus and (artwork=="classic" or artwork=="modern") and level=="auto"
            and S:Get(settings,scope,"health")~="hide" then
            local ok,counts=pcall(style.LevelStatus,style,scope)
            if ok and type(counts)=="table" then
                local messages={
                    {"stock badge styled; close pad unavailable","Stock badge styled; close spacing unavailable."},
                    {"native badge artwork unavailable","Native badge artwork unavailable."},
                    {"native level art operation unavailable","Native level artwork operation unavailable."},
                    {"native level art unavailable","Native level artwork unavailable."},
                    {"close badge styled; opacity readback unavailable","Close badge styled; opacity could not be verified."}
                }
                local text={}
                for _,item in ipairs(messages)do
                    local count=counts[item[1]]
                    if type(count)=="number" and count>0 then
                        text[#text+1]=count>1 and (item[2].." ("..count.." plates)") or item[2]
                    end
                end
                if #text>0 then result.levelBadge={reason=table.concat(text," ")} end
            end
        end
        if next(result) then return result end
    end
    local function fingerprint(issues)
        local entries={}
        for key,issue in pairs(issues or {}) do
            if type(key)=="string" and type(issue)=="table" then
                entries[#entries+1]=key..":"..tostring(issue.requested)..":"..tostring(issue.applied)..":"..tostring(issue.reason)
            end
        end
        table.sort(entries)
        return table.concat(entries,"|")
    end
    local function row(group,y,label)
        local host=section(bodies[group]);Place(host,bodies[group],0,y,436,29)
        local caption=Label(host,label,14,2,143)
        caption:SetWordWrap(true)
        local r={host=host,caption=caption}
        rows[group][#rows[group]+1]=r
        return host,r
    end
    local function relayout(group)
        local y=0
        for _,r in ipairs(rows[group]) do
            local shown=not r.when or r.when()
            r.host:SetShown(shown)
            if shown then
                local height=math.max(30,measured(r.caption,20)+6)
                placeRow(r.host,bodies[group],0,y,436,height-1)
                y=y+height
            end
        end
        return y
    end
    local function issueText(key)
        local issue=statusNow and statusNow[key] or sample.fdSampleIssues and sample.fdSampleIssues[key]
        if type(issue)~="table" then return nil end
        local reason=issue.reason or "WoW limited this adjustment."
        if not (statusNow and statusNow[key]) then reason="Sample: "..reason end
        local applied=issue.applied
        if type(applied)=="number" then
            if key=="width" or key=="height" or key=="castScale" then
                return ("Applied %.1f%%. %s"):format(applied,reason)
            end
            return ("Applied %+.1f. %s"):format(applied,reason)
        end
        return reason
    end
    local function write(key,value)
        if canEdit() then Dock:SetNameplateSetting(scope,key,value);refresh() end
    end
    local function enumValue(profile,role,key)
        if key=="buffPosition" or key=="debuffPosition" then
            return S:AuraPosition(profile,role,key=="buffPosition" and "buff" or "debuff")
        end
        return S:Get(profile,role,key)
    end
    local function enum(group,y,key,label,choices,tip)
        local host,r=row(group,y,label)
        local menu=UI.Dropdown(host);Place(menu,host,164,0,258,24)
        menu:SetSelectionText(function() return title(choices,enumValue(settings,scope,key)) end)
        menu:SetupMenu(function(_,root)
            local profile,role,view=settings,scope,tab
            local function selected(id) return enumValue(profile,role,key)==id end
            local function choose(id)
                if stillCurrent(profile,role,view) and group==tab and menu:IsVisible() and effectiveNow(key) then write(key,id) end
            end
            for _,v in ipairs(choices)do
                if key~="nameColor" or v[1]~="class" or playerScope() or selected("class") then
                    MenuRadio(root,v[2],selected,choose,v[1])
                end
            end
        end)
        UI.Tip(menu,label,tip)
        updates[#updates+1]=function(editable)
            if group==tab then
                menu:Update();menu:SetEnabled(editable and effectiveNow(key))
            end
        end
        return r
    end
    local function separateAuras()
        return S:Get(settings,scope,"auraMode")=="separate"
    end
    local function auraDirection(kind)
        local pos=S:AuraPosition(settings,scope,kind)
        local layout=Dock.NameplateLayout
        if layout and layout.AuraDirection then return layout.AuraDirection(pos,kind) end
        return pos=="native" and (kind=="buff" and "left" or "above") or pos
    end
    effectiveNow=function(key)
        if scope=="friendlyPlayer" and inspectCVar and inspectCVar("nameplateShowOnlyNameForFriendlyPlayerUnits")==true then
            if key=="width" or key=="height" or key=="offsetX" or key=="offsetY" or key=="healthOpacity" or key=="castScale" or key=="auraScale" or key=="auraMode" or key=="buffPosition" or key=="debuffPosition" or key=="auraPosition" or key=="auraVisibility" or key=="auraX" or key=="auraY" or key=="auraOrder" or key=="namePosition" or key=="nameAlign" or key=="nameX" or key=="nameY" then return false end
        end
        if (key=="width" or key=="height" or key=="healthOpacity") and S:Get(settings,scope,"health")=="hide" then return false end
        if (key=="auraMode" or key=="buffPosition" or key=="debuffPosition" or key=="auraPosition" or key=="auraX" or key=="auraY" or key=="auraOrder") and S:Get(settings,scope,"auraVisibility")=="hide" then return false end
        if key=="auraPosition" and separateAuras() then return false end
        if (key=="buffPosition" or key=="debuffPosition") and not separateAuras() then return false end
        if key=="auraOrder" and auraDirection("buff")~=auraDirection("debuff") then return false end
        return true
    end
    local function addCounter(group,host,x,width,key,lo,hi,suffix,step,tip)
        local c=UI.Counter(host,x,0,width,function(delta)
            if group==tab and canEdit() and effectiveNow(key) then write(key,S:Get(settings,scope,key)+delta) end
        end)
        numeric[#numeric+1]=c
        updates[#updates+1]=function(editable)
            if group~=tab then return end
            UI.SetCounter(c,S:Get(settings,scope,key),lo,hi,step==1 and 5 or 10,suffix,editable and effectiveNow(key),step,nil,issueText(key) or tip)
        end
    end
    local function number(group,y,key,label,lo,hi,suffix,step,tip)
        local host=row(group,y,label)
        addCounter(group,host,164,258,key,lo,hi,suffix,step,tip)
    end
    local function nameOffsets()
        local host=row("look",150,"Name offset (px)")
        Label(host,"X",164,2,18)
        Label(host,"Y",296,2,18)
        addCounter("look",host,184,104,"nameX",-32,32,"signed",1,
            "Move the name right (positive) or left (negative), independently of the whole plate.")
        addCounter("look",host,316,106,"nameY",-32,32,"signed",1,
            "Move the name up (positive) or down (negative), independently of the whole plate.")
    end
    enum("look",0,"style","Artwork",{{"native","Native"},{"classic","Classic"},{"modern","Modern"}},
        "Native keeps WoW's artwork; Classic and Modern use ForeverDock artwork. All styles use the real nameplate.")
    enum("look",30,"health","Health bar",{{"native","Show"},{"hide","Hide"},{"combat","In combat"}},
        "Show follows WoW's available health bar. In combat shows it when you or the unit are fighting; if the unit's state is restricted, follow yours. Native names-only mode still takes priority.")
    number("look",60,"healthOpacity","Health bar opacity",0,100,"%",5,
        "Opacity of health-bar artwork only. Name, level, casts and auras stay readable.")
    enum("look",90,"level","Level display",{{"auto","With health bar"},{"inline","Beside the name"},{"hide","Hidden"}},
        "With health bar follows WoW when its bar is visible. Beside the name moves the level or boss skull next to the name.")
    enum("look",90,"namePosition","Name position",{{"native","WoW position"},{"inside","Inside health bar"},{"nameplate","Nameplate (top edge)"},{"above","Above health bar"},{"below","Below health bar"}},
        "Positions the name with any inline level or boss skull. Nameplate straddles the top edge. Without a health bar, Inside/Nameplate use above.")
    enum("look",120,"nameAlign","Name alignment",{{"native","Automatic"},{"LEFT","Left"},{"CENTER","Centre"},{"RIGHT","Right"},{"adaptive","Adaptive (left / centre)"}},
        "Adaptive aligns short names left and longer names centrally, including their inline level. If WoW restricts text measurement, it centres the name.")
    nameOffsets()
    enum("look",210,"nameColor","Name colour",{{"auto","Automatic"},{"native","WoW colour"},{"green","Green"},{"class","Class colour"},{"reaction","Reaction colour"}},
        "Automatic uses green for friendly NPCs and WoW's colours elsewhere. Class colour applies to players.")
    number("look",240,"nameOpacity","Name opacity",10,100,"%",5,"Name and inline level only; other plate details are unchanged.")
    local fontRow=row("look",270,"All nameplate fonts")
    local fonts=UI.link(fontRow,"Font & effects",164,1,258,function()
        if pageOpen() and Options.OpenNameplateFonts then Options.OpenNameplateFonts() end
    end)
    UI.Tip(fonts,"Font & effects","Opens the existing Appearance editor for nameplate text. Typeface, size, outline and shadow apply to all nameplates.")
    number("size",0,"width","Health bar width",75,125,"%",5,"Relative to WoW's current bar width.")
    number("size",30,"height","Health bar height",75,125,"%",5,"Relative to WoW's current bar height.")
    number("size",60,"offsetY","Plate vertical", -32,32,"signed",1,"Plate content in native layout units. Positive moves up.")
    number("size",90,"offsetX","Plate horizontal",-32,32,"signed",1,"Plate content in native layout units. Positive moves right.")
    local lookHint=tipLabel(bodies.look,"",14,0,408,32)
    local sizeHint=tipLabel(bodies.size,"",14,121,408,50)
    number("indicators",0,"markerScale","Raid marker size",50,150,"%",5,"Scales an existing native raid marker. Does not create a marker.")
    enum("indicators",30,"rank","Classification",{{"native","Show when available"},{"hide","Hidden"}},"Controls the native elite or rare marker. Boss skulls follow Level display.")
    number("indicators",60,"castScale","Cast bar height",50,150,"%",5,"Scales native cast bar height, where available.")
    enum("indicators",90,"auraVisibility","Buffs & debuffs",{{"native","WoW visibility"},{"hide","Hidden"}},
        "Hide ordinary buffs and debuffs for this type. Control and loss-of-control indicators remain native.")
    enum("indicators",120,"auraMode","Aura layout",{{"together","Shared preset"},{"separate","Separate presets"}},
        "Use one preset or give each aura group its own preset. WoW positions keep buffs left and debuffs above; other shared presets group them. Crowd-control indicators remain native.")
    local auraPositions={{"native","WoW position"},{"above","Above plate"},{"below","Below plate"},{"left","Left of plate"},{"right","Right of plate"}}
    local sharedPositions={{"native","WoW positions"},{"above","Above plate"},{"below","Below plate"},{"left","Left of plate"},{"right","Right of plate"}}
    enum("indicators",150,"auraPosition","Aura position",sharedPositions,
        "One position for both ordinary groups. WoW positions keep the native split.").when=function() return not separateAuras() end
    enum("indicators",150,"buffPosition","Buff position",auraPositions,
        "Position beneficial auras independently of debuffs.").when=separateAuras
    enum("indicators",180,"debuffPosition","Debuff position",auraPositions,
        "Position harmful auras independently of buffs.").when=separateAuras
    local function auraOffsets()
        local host=row("indicators",150,"Aura offset (px)")
        Label(host,"X",164,2,18)
        Label(host,"Y",296,2,18)
        addCounter("indicators",host,184,104,"auraX",-64,64,"signed",1,
            "Shared horizontal adjustment for both ordinary groups after automatic clearance. Positive moves right; negative moves left.")
        addCounter("indicators",host,316,106,"auraY",-64,64,"signed",1,
            "Shared vertical adjustment for both ordinary groups after automatic clearance. Positive moves up; negative moves down.")
    end
    auraOffsets()
    enum("indicators",180,"auraOrder","Aura order",{{"auto","Automatic"},{"debuff","Debuffs first"},{"buff","Buffs first"}},
        "Choose which ordinary aura group is closest to the plate when both groups use the same side. Separate sides have no shared order.")
    number("indicators",210,"auraScale","Aura size",50,150,"%",5,"Scales the native aura display, where available.")
    local indicatorHint=tipLabel(bodies.indicators,"WoW determines which icons are available.",14,124,408,40)
    local utility=section(page)
    local game=section(page);local live=section(game)
    local gameHead=UI.disclosure(utility,"WoW settings",14,0,408,function()
        if not pageOpen() then return end
        endTyping();showGame=not showGame;refresh()
        if showGame then revealDrawer() end
    end)
    UI.Tip(gameHead,"WoW settings / all profiles","Native, account/client-wide visibility and names-only settings. These are separate from ForeverDock's per-type choices.")
    Place(live,game,0,0,436,215)
    local gameTip=tipLabel(live,"",14,0,408,41)
    local nativeRows,nativeLayout={},{}
    -- These are game-owned settings, not profile fields. A click is the only
    -- code path that writes one. Never guess support from a CVar's name.
    inspectCVar=function(name)
        local get=C_CVar and C_CVar.GetCVar or GetCVar
        local info=C_CVar and C_CVar.GetCVarInfo or GetCVarInfo
        local set=C_CVar and C_CVar.SetCVar or SetCVar
        if type(get)~="function" then return end
        local ok,value=pcall(get,name)
        if not ok or (issecretvalue and issecretvalue(value)) then return end
        local state
        if value=="1" or value==1 then state=true elseif value=="0" or value==0 then state=false else return end
        if type(info)=="function" then
            local read,registered,_,_,_,locked,secure,readOnly=pcall(info,name)
            if not read or (issecretvalue and (issecretvalue(registered) or issecretvalue(locked) or issecretvalue(secure) or issecretvalue(readOnly)))
                or registered==nil or locked or secure or readOnly then return state end
        end
        return state,type(set)=="function" and set or nil
    end
    local function nativeRow(y,label,key,tip)
        local button
        local caption=Label(live,label,14,y+1,330)
        caption:SetWordWrap(true)
        button=Switch(live,364,y,function()
            local actual,set=inspectCVar(key)
            if not pageOpen() or not showGame or InCombatLockdown() or not available() or actual==nil or not set then return end
            local ok,accepted=pcall(set,key,actual and "0" or "1")
            local verified=inspectCVar(key)
            if ok and not (issecretvalue and issecretvalue(accepted)) and accepted~=false and verified==not actual then
                gameFailure=nil
            else gameFailure="WoW did not accept that change. Use WoW Nameplate settings." end
            refresh()
        end)
        UI.Tip(button,label,tip)
        nativeLayout[#nativeLayout+1]={caption=caption,button=button}
        nativeRows[#nativeRows+1]=function(ok)
            local state,set=inspectCVar(key)
            UI.SetSwitch(button,state==true);if state==nil then button:SetText("N/A") end
            button:SetEnabled(ok and state~=nil and set~=nil and not InCombatLockdown())
        end
    end
    nativeRow(43,"Show friendly NPC nameplates","nameplateShowFriendlyNpcs","WoW visibility setting. Hiding a plate can reveal plain floating world text instead.")
    nativeRow(73,"Show friendly player nameplates","nameplateShowFriendlyPlayers","WoW visibility setting for friendly players, not NPCs.")
    nativeRow(103,"Show enemy nameplates","nameplateShowEnemies","WoW visibility setting for enemy players and NPCs together.")
    nativeRow(133,"Friendly players: names only","nameplateShowOnlyNameForFriendlyPlayerUnits","WoW names-only mode hides the entire health bar, casts and other plate details. Turn this off to allow the full native bar.")
    local nativeLink=UI.link(live,"Open WoW Nameplate settings",14,170,408,function()
        if not pageOpen() or InCombatLockdown() then return end
        if Settings and Settings.OpenToCategory and Settings.NAMEPLATE_OPTIONS_CATEGORY_ID then
            local ok=pcall(Settings.OpenToCategory,Settings.NAMEPLATE_OPTIONS_CATEGORY_ID)
            if ok then Options:Close() end
        end
    end)
    refresh=function()
        local ok,why=available()
        local enabled=S:Enabled(settings);local editable=enabled and ok and Dock:CanEditFloatingOpacity()
        UI.SetSwitch(master,enabled);master:SetEnabled(Dock:CanEditFloatingOpacity())
        scopeMenu:Update()
        local previewHint
        if not enabled then previewHint="Off; WoW controls plates."
        elseif not ok then previewHint=(why or "Native plates unavailable.").." Saved appearance only."
        elseif not Dock:CanEditFloatingOpacity() then previewHint="Finish combat or Edit Mode to edit."
        elseif scope=="friendlyPlayer" and inspectCVar("nameplateShowOnlyNameForFriendlyPlayerUnits")==true then
            previewHint="Names-only mode on; see WoW settings."
        elseif S:Get(settings,scope,"health")=="hide" then previewHint="Health hidden; interactions unchanged."
        elseif S:Get(settings,scope,"health")=="combat" then previewHint="Combat simulates health visibility."
        else previewHint="Example controls, not game settings." end
        context:SetText("Preview only - "..previewHint)
        local boxY,boxHeight=refreshSample()
        statusNow=liveStatus()
        statusFingerprint=fingerprint(statusNow)
        reset:SetEnabled(editable and S:HasOverrides(settings,scope))
        copy:SetEnabled(editable)
        local tabY=boxY+boxHeight+6
        for i,entry in ipairs(groups)do
            local key=entry[1];local b=tabs[key]
            placeRow(b,header,14+(i-1)*136,tabY,136,24)
            b.selection:SetShown(key==tab); b.indicator:SetShown(key==tab);bodies[key]:SetShown(key==tab)
        end
        pages.nameplates.headerHeight=tabY+28
        header:SetHeight(pages.nameplates.headerHeight)
        local names={healthOpacity="Health opacity",level="Level display",levelBadge="Level badge",namePosition="Name position",nameAlign="Name alignment",nameX="Name X offset",nameY="Name Y offset",
            width="Bar width",height="Bar height",offsetX="Plate horizontal",offsetY="Plate vertical",castScale="Cast height",markerScale="Raid marker",auraScale="Aura size",auraVisibility="Buffs & debuffs",auraMode="Aura layout",auraPosition="Aura position",buffPosition="Buff position",debuffPosition="Debuff position",auraX="Aura X offset",auraY="Aura Y offset",auraOrder="Aura order"}
        local function liveNotice(keys)
            local out={}
            for _,key in ipairs(keys) do
                local issue=issueText(key)
                if issue then out[#out+1]=names[key]..": "..issue end
            end
            return #out>0 and ("Layout limits · "..table.concat(out,"\n")) or nil
        end
        local yEnd=relayout(tab)
        local hint=tab=="look" and lookHint or tab=="size" and sizeHint or indicatorHint
        if tab=="look" then
            hint:SetText(liveNotice({"healthOpacity","level","levelBadge","namePosition","nameAlign","nameX","nameY"})
                or (not effectiveNow("namePosition") and "WoW names-only mode controls name placement."
                or "Name and level controls affect this type only. Font & effects apply to all plates."))
        elseif tab=="size" then
            hint:SetText(not effectiveNow("offsetY") and "WoW names-only mode controls placement. Turn it off below to adjust size and offsets."
                or liveNotice({"width","height","offsetX","offsetY"})
                or (not effectiveNow("width") and "Health visuals are hidden. Plate offsets move content, not the world anchor.")
                or sample.fdLimitHint or "Offsets move content within the area WoW provides; they do not move the world anchor.")
        else
            hint:SetText(liveNotice({"castScale","markerScale","auraVisibility","auraMode","auraPosition","buffPosition","debuffPosition","auraX","auraY","auraOrder","auraScale"})
                or "WoW determines which markers, casts and auras are available.")
        end
        local hintH=measured(hint,32)
        placeRow(hint,bodies[tab],14,yEnd+4,408,hintH)
        local height=yEnd+hintH+10
        bodies[tab]:SetHeight(height)
        for _,update in ipairs(updates)do update(editable) end
        local y=height+16
        drawerTop=y
        placeRow(utility,page,0,y,436,24)
        gameHead:SetExpanded(showGame)
        y=y+28
        game:SetShown(showGame);live:SetShown(showGame)
        if showGame then
            gameTip:SetText(gameFailure or "WoW settings apply to all profiles. Turning ForeverDock nameplates off does not change them.")
            local nativeY=measured(gameTip,36)+7
            for _,row in ipairs(nativeLayout)do
                local captionH=measured(row.caption,24)
                local rowH=math.max(captionH,24)
                placeRow(row.caption,live,14,nativeY+(rowH-captionH)/2,330,captionH)
                placeRow(row.button,live,364,nativeY+(rowH-23)/2,58,23)
                nativeY=nativeY+rowH+6
            end
            placeRow(nativeLink,live,14,nativeY+7,408,22)
            local gameH=nativeY+33
            placeRow(game,page,0,y,436,gameH)
            live:SetHeight(gameH)
            for _,update in ipairs(nativeRows)do update(ok) end
            nativeLink:SetEnabled(not InCombatLockdown() and Settings and Settings.OpenToCategory and Settings.NAMEPLATE_OPTIONS_CATEGORY_ID~=nil)
            y=y+gameH
        end
        pages.nameplates.height=y+8
        if activePage=="nameplates" and ruleEditor and ruleEditor.height then UpdatePanelSize() end
    end
    page:RegisterEvent("CVAR_UPDATE")
    page:RegisterEvent("ADDON_LOADED")
    page:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    page:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    page:RegisterEvent("PLAYER_TARGET_CHANGED")
    local pageRefreshPending,statusRefreshPending=false,false
    function Options.NameplateLayoutStatusChanged()
        if not pageOpen() or statusRefreshPending then return end
        if fingerprint(liveStatus())==statusFingerprint then return end
        statusRefreshPending=true
        local roleAtSignal=scope
        local function finish()
            statusRefreshPending=false
            if pageOpen() and scope==roleAtSignal and fingerprint(liveStatus())~=statusFingerprint then refresh() end
        end
        if C_Timer and C_Timer.After then C_Timer.After(.05,finish) else finish() end
    end
    page:SetScript("OnEvent",function(_,event,key)
        if not pageOpen() then return end
        if event=="CVAR_UPDATE" and ((issecretvalue and issecretvalue(key)) or type(key)~="string" or key:lower():sub(1,9)~="nameplate") then return end
        if event=="NAME_PLATE_UNIT_ADDED" or event=="NAME_PLATE_UNIT_REMOVED" or event=="PLAYER_TARGET_CHANGED" then
            -- Read status after native layout/ownership callbacks, not on every frame.
            if pageRefreshPending then return end
            pageRefreshPending=true
            local function finish() pageRefreshPending=false;if pageOpen() then refresh() end end
            if C_Timer and C_Timer.After then C_Timer.After(.05,finish) else finish() end
        else refresh() end
    end)
    header:HookScript("OnShow",function() if activePage=="nameplates" then refresh() end end)
    Options.RefreshNameplates=refresh
    refresh()
end

local function BuildQuickPage(page)
    local working = false
    local controls, componentRows = {}, {}
    local function CaptionHeight(label, minimum)
        -- Text is addon-owned; let its actual menu font and wrapping determine
        -- the required height instead of guessing how many pixels it occupies.
        label:SetWordWrap(true)
        label:SetNonSpaceWrap(false)
        label:SetHeight(0)
        local ok,height=pcall(label.GetStringHeight,label)
        if not ok or (issecretvalue and issecretvalue(height)) or type(height)~="number" or height~=height or height<=0 then
            height=minimum
        end
        height=math.max(minimum,math.ceil(height))
        label:SetHeight(height)
        return height
    end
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
    local ranksHint=Label(page, "Uses your highest learned ranks on your bars.", 140, 102, 256)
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
            refreshQuick()
            if activePage=="quick" then UpdatePanelSize() end
            if not ok then DEFAULT_CHAT_FRAME:AddMessage("ForeverDock: " .. tostring(message)) end
        end)
    end)
    upgrade:SetHeight(29)

    local components = Group(0, 148)
    Divider(components, 33)
    Label(components, "Components", 14, 38, 200, "GameFontNormal")
    local lower = Group(150, 116)
    local function Component(parent, x, y, title, key, target)
        local role = key == "offense" or key == "healing"
        local function selected()
            if role then return Dock.Layout.RoleEnabled(settings, key) end
            if key == "party" then return settings.partyCompassEnabled ~= false end
            if key == "class" then return settings.classControlsMode ~= "native" end
            return Dock.Layout.Managed(settings, key)
        end
        local label=Label(parent, title, x, y + 1, 103)
        label:SetHeight(24)
        local switch = UI.Switch(parent)
        Place(switch, parent, x + 104, y, 52, 26)
        local row={x=x,label=label,switch=switch}
        componentRows[parent]=componentRows[parent] or {}
        componentRows[parent][y]=componentRows[parent][y] or {}
        table.insert(componentRows[parent][y],row)
        switch:SetScript("OnClick", function()
            if role then ToggleRole(key)
            elseif key == "party" then Dock:SetPartyCompassEnabled(not selected())
            elseif key == "class" then Dock:SetClassControlsMode(selected() and "native" or "auto")
            else Dock:SetComponentEnabled(key, not selected()) end
        end)
        controls[#controls + 1] = function(editable)
            switch:SetEnabled(editable)
            UI.SetSwitch(switch, selected())
        end
        if not target then return end
        row.edit=UI.link(parent, "Edit", x + 160, y + 2, 41, function()
            if role then EditFloatingBar(key) end
            SetPage(target)
        end)
    end
    local function ComponentHeight(parent, baseHeight)
        local rows=componentRows[parent]
        local offsets={}
        for y in pairs(rows) do offsets[#offsets+1]=y end
        table.sort(offsets)
        local extra=0
        for _,originalY in ipairs(offsets) do
            local entries=rows[originalY]
            local height=26
            for _,entry in ipairs(entries) do
                entry.height=CaptionHeight(entry.label,24)
                height=math.max(height,entry.height+2)
            end
            local y=originalY+extra
            for _,entry in ipairs(entries) do
                local x=entry.x
                entry.label:ClearAllPoints()
                Place(entry.label,parent,x,y+(height-entry.height)/2,103,entry.height)
                entry.switch:ClearAllPoints()
                Place(entry.switch,parent,x+104,y+(height-26)/2,52,26)
                if entry.edit then
                    entry.edit:ClearAllPoints()
                    Place(entry.edit,parent,x+160,y+(height-22)/2,41,22)
                end
            end
            extra=extra+height-26
        end
        return baseHeight+extra
    end
    Component(components, 14, 60, "Party tracker", "party", "party")
    Component(components, 223, 60, "Dock quest tracker", "tracker", "tracker")
    Component(components, 14, 90, "Chat", "chat", "chat")
    Component(components, 223, 90, "Minimap", "minimap", "minimap")
    Component(components, 14, 120, "Damage meter", "meter", "meter")
    Component(components, 223, 120, "Tooltips", "tooltips", "tooltips")
    Component(lower, 14, 0, "Class controls", "class", "center")
    Component(lower, 223, 0, "Bag drawer", "hideBlizzardBagBar")
    Component(lower, 14, 30, "Offensive bar", "offense", "combat")
    Component(lower, 223, 30, "Support bar", "healing", "combat")
    Component(lower, 14, 60, "WoW tracker style", "objectiveSkin", "objective")
    Component(lower, 223, 60, "Game menu", "dockMicroMenu")
    Component(lower, 14, 90, "Nameplates", "nameplates", "nameplates")
    local warning = Label(components, "", 223, 147, 199)
    warning:SetHeight(43)

    local shortcutStatus = Group(239, 1)
    local bagStatus = Label(shortcutStatus, "", 14, 0, 408)
    bagStatus:SetHeight(35)
    local microStatus = Label(shortcutStatus, "", 14, 0, 408)
    microStatus:SetHeight(35)
    local bars = Group(245, 73)
    Divider(bars, 0)
    UI.link(bars, "Docked action bars", 14, 9, 195, function() SetPage("docked") end)
    UI.link(bars, "Bar assignments", 224, 9, 198, function() SetPage("assign") end)
    UI.link(bars, "Appearance & fonts", 14, 38, 195, function() SetPage("appearance") end)
    UI.link(bars, "Unit frames", 224, 38, 198, function() SetPage("units") end)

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
        local hintHeight=CaptionHeight(ranksHint,20)
        local resultHeight=result:IsShown() and CaptionHeight(result,30) or 0
        result:ClearAllPoints()
        Place(result,page,140,103+hintHeight,270,math.max(30,resultHeight))
        local header=94+(hintHeight-20)+(resultHeight>0 and resultHeight+2 or 0)

        local componentsHeight=ComponentHeight(components,148)
        local note=TooltipPlacementWarning()
        warning:SetText(note or "")
        warning:SetShown(note~=nil)
        if note then
            local height=CaptionHeight(warning,43)
            warning:ClearAllPoints()
            Place(warning,components,223,componentsHeight-1,199,height)
            componentsHeight=componentsHeight+height+2
        end
        components:SetHeight(componentsHeight)
        Move(components,header)

        local lowerY=header+componentsHeight+2
        local lowerHeight=ComponentHeight(lower,116)
        lower:SetHeight(lowerHeight)
        Move(lower,lowerY)

        local statusHeight=0
        local function showStatus(label,message)
            local show=type(message)=="string" and message~=""
            label:SetText(show and message or "")
            label:SetShown(show)
            if show then
                local height=CaptionHeight(label,35)
                label:ClearAllPoints()
                Place(label,shortcutStatus,14,statusHeight,408,height)
                statusHeight=statusHeight+height+3
            end
        end
        local owner=Dock.Controls
        showStatus(bagStatus,owner and owner.BagStatus and owner:BagStatus())
        showStatus(microStatus,owner and owner.MicroMenuStatus and owner:MicroMenuStatus())
        local statusY=lowerY+lowerHeight+3
        Move(shortcutStatus,statusY)
        shortcutStatus:SetHeight(math.max(1,statusHeight))
        local barsY=statusY+statusHeight+6
        Move(bars,barsY)
        local profileY=barsY+bars:GetHeight()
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
        local menu = UI.Dropdown(page)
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
        local owner = UI.Dropdown(page)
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
    return Options.BuildPairedUnitFrames(parent, role)
end

function Options.BuildFrameComparison(parent, targetKey, owner)
    local frames = Dock.SituationalFrames
    local player = "situationalPlayer"
    local targets = {player, targetKey}
    local names = {[player]="Player", [targetKey]=targetKey=="situationalEnemy" and "Enemy" or "Friendly"}
    local titles = {[player]="Player", [targetKey]=names[targetKey].." target"}
    local panelWidth = contentWidth
    local col = {[player]=148,[targetKey]=331}
    local colWidth,rowHeight=174,29
    local function shadeColumns(host, segmented)
        local bands={}
        local function band()
            local result={}
            for _,key in ipairs(targets) do
                local bg=host:CreateTexture(nil,"BACKGROUND")
                local stripe
                if key==player then
                    Dock.Theme.Color(bg,"SetColorTexture","highlight",0.95,0.80,0.48,0.095)
                    stripe=host:CreateTexture(nil,"ARTWORK")
                    stripe:SetPoint("TOPLEFT",bg,"TOPLEFT")
                    stripe:SetPoint("BOTTOMLEFT",bg,"BOTTOMLEFT")
                    stripe:SetWidth(2)
                    Dock.Theme.Color(stripe,"SetColorTexture","accent",0.71,0.47,0.24,0.75)
                elseif key=="situationalEnemy" then
                    bg:SetColorTexture(0.94,0.38,0.20,0.045)
                else
                    bg:SetColorTexture(0.28,0.77,0.85,0.05)
                end
                result[key]={bg=bg,stripe=stripe}
            end
            return result
        end
        local function place(segment, first, last)
            for _,key in ipairs(targets) do
                local item=segment[key]
                item.bg:ClearAllPoints()
                item.bg:SetPoint("TOPLEFT",host,"TOPLEFT",col[key]-3,-first)
                if last then
                    item.bg:SetPoint("BOTTOMRIGHT",host,"TOPLEFT",col[key]+colWidth+3,-last)
                else
                    item.bg:SetPoint("BOTTOMRIGHT",host,"BOTTOMLEFT",col[key]+colWidth+3,0)
                end
                item.bg:Show()
                if item.stripe then item.stripe:Show() end
            end
        end
        if not segmented then
            place(band(),0)
            return
        end
        -- Reuse bands across refreshes; no new regions on normal menu updates.
        return function(ranges)
            for i,span in ipairs(ranges) do
                bands[i]=bands[i] or band()
                place(bands[i],span[1],span[2])
            end
            for i=#ranges+1,#bands do
                for _,item in pairs(bands[i]) do
                    item.bg:Hide()
                    if item.stripe then item.stripe:Hide() end
                end
            end
        end
    end
    local page=CreateFrame("Frame",nil,parent)
    Place(page,parent,0,0,panelWidth,1)
    local result={frame=page,selected=player}
    local blocks,topRows={},{}
    result.blocks=blocks
    local function refresh() Options:Refresh(settings) end
    local function get(key,field) return frames:Active(settings,key,field) end
    local function vertical(key) return get(key,"Orientation")=="vertical" end
    local function set(key,field,v,y) return Dock:SetSituationalFrame(key,frames:Field(settings,key,field),v,y) end
    local labels={
        Mount="Portrait mount",PowerLayout="Resource mode",CaptionWidth="Name width",PowerWidth="Power size",ValuePosition="Health position",
        Style="Frame style",Orientation="Orientation",PortraitSize="Portrait size",ResourceLeft="Resource side",Visibility="Show frame",Portrait="Portrait",Mirror="Portrait side",
        Resource="Resource bar",Name="Name display",ShowLevel="Show level",LargerName="Larger name",ClassColorName="Tint player name",ShowClass="Show class",Scale="Overall size",Width="Frame width",
        Height="Health height",Opacity="Opacity",HealthText="Health text",ResourceText="Resource text",
        HealthFeedback="Health feedback",
        Align="Base alignment",NameAlign="Name alignment",HealthAlign="Health alignment",
        BuffLimit="Max buffs",DebuffLimit="Max debuffs",AuraSlots="Icons per line",AuraGap="Icon spacing",AuraReverse="Reverse order",
        ShowBuffs="Show buffs",ShowDebuffs="Show debuffs",AuraSwipe="Duration swipe",AuraAbove="Aura position",AuraScale="Aura size",
        Anchor="Position anchor",X="Horizontal offset",Y="Vertical offset",
        Attention="Only show when",HealthBelow="Health below",LowHealthPulse="Low health pulse",PulseBelow="Pulse below",
    }
    local short={
        Visibility={combat="In combat",either="Follow either bar",target="When targeted",offense="Follow Offensive",healing="Follow Support"},
        Attention={none="No condition",health="Low health",debuff="Debuff",either="HP OR debuff",both="HP AND debuff"},
        Name={nameplate="Nameplate",plate="Attached",below="Below",hidden="Hidden",inside="Inside",stacked="Two rows",above="Above"},
        Anchor={layout="Layout",dock="Centre dock",fixed="Fixed"},
        HealthText={none="Off",current="Current",combined="Current + %",percent="Percent",both="Current / max"},Align={auto="Auto"},
    }
    short.ResourceText,short.NameAlign,short.HealthAlign=short.HealthText,short.Align,short.Align
    local percentages={Scale=true,Opacity=true,AuraScale=true,HealthBelow=true,PulseBelow=true}
    local value=get
    local function allowed(key,field,editable)
        local on=get(key,"Visibility")~="off"
        return editable and (field~="Attention" and field~="LowHealthPulse" and field~="HealthBelow" and field~="PulseBelow" or on)
            and (field~="HealthBelow" or frames:NeedsHealth(get(key,"Attention")))
            and (field~="PulseBelow" or get(key,"LowHealthPulse"))
            and (field~="ResourceText" or get(key,"Resource"))
            and (field~="ResourceLeft" or (get(key,"Resource") and get(key,"Orientation")=="vertical"))
            and ((field~="Mirror" and field~="PortraitSize") or get(key,"Portrait"))
            and ((field~="LargerName" and field~="ShowLevel" and field~="ShowClass" and field~="ClassColorName") or get(key,"Name")~="hidden")
    end
    local function Row(host,rows,field,height)
        local r={frame=CreateFrame("Frame",nil,host),height=height or rowHeight,cells={}}
        if field then Label(r.frame,labels[field] or field,14,1,130):SetHeight(r.height-2) end
        rows[#rows+1]=r
        return r
    end
    local function Dropdown(row,key)
        local m=UI.Dropdown(row.frame)
        Place(m,row.frame,col[key],3,colWidth,22)
        row.cells[key]=m
        return m
    end
    local function Menu(host,rows,field,choices,full,available,explain,visibleWhen)
        local r=Row(host,rows,field)
        for _,k in ipairs(targets) do
            local key=k

            local tips=explain and explain(key)
            local function labelsForFrame()
                return type(full)=="function" and full(key) or full
            end
            local menu=Dropdown(r,key)
            menu:SetSelectionText(function()
                local v=value(key,field)
                if field=="Name" and vertical(key) then return ({plate="Attached tag",nameplate="Nameplate",above="Above",below="Below",hidden="Hidden"})[v] end
                return short[field] and short[field][v] or labelsForFrame()[v]
            end)
            menu:SetTooltip(function(tooltip)
                GameTooltip_SetTitle(tooltip,names[key].." - "..labels[field])
                local selected=value(key,field)
                tooltip:AddLine(labelsForFrame()[selected] or "",1,1,1,true)
                if tips then tooltip:AddLine(tips[selected],1,.82,.5,true) end
            end)
            menu:SetupMenu(function(_,description)
                local profile=settings
                local fullLabels=labelsForFrame()
                local orientation=get(key,"Orientation")
                local destination=frames:Field(settings,key,field)
                local values=type(choices)=="function" and choices(key) or choices
                for _,v in ipairs(values) do
                    if tips and (v=="always" or v=="target") then description:CreateDivider() end
                    local item=description:CreateRadio(fullLabels[v],function(choice) return value(key,field)==choice end,
                        function(choice)
                            if profile==settings and editedBar==owner.role and get(key,"Orientation")==orientation and (not visibleWhen or visibleWhen(key))
                                and allowed(key,field,Dock:CanEditFloatingOpacity()) and (not available or available(choice)) then
                                set(key,destination,choice)
                            end
                        end,v)
                    if available then item:SetEnabled(available(v)) end
                    if tips and item.SetTooltip then
                        item:SetTooltip(function(tooltip) tooltip:AddLine(tips[v],1,1,1,true) end)
                    end
                end
            end)
        end
        r.refresh=function(editable)
            local any=false
            for key,m in pairs(r.cells) do
                local show=not visibleWhen or visibleWhen(key)
                m:SetShown(show)
                if show then m:Update() end
                m:SetEnabled(show and allowed(key,field,editable))
                any=any or show
            end
            r.frame:SetShown(any)
            return any and 0 or -r.height
        end
        return r
    end
    local function Toggle(host,rows,field,visibleWhen)
        local r=Row(host,rows,field)
        for _,k in ipairs(targets) do
            local key=k
            r.cells[key]=Switch(r.frame,col[key]+(colWidth-58)/2,3,function()set(key,field,not get(key,field))end)
        end
        r.refresh=function(editable)
            local any=false
            for key,c in pairs(r.cells) do
                local show=not visibleWhen or visibleWhen(key)
                c:SetShown(show)
                any=any or show
                UI.SetSwitch(c,get(key,field)==true)
                c:SetEnabled(show and allowed(key,field,editable))
            end
            r.frame:SetShown(any)
            return any and 0 or -r.height
        end
    end
    local function Number(host,rows,field,visibleWhen)
        local r=Row(host,rows,field)
        for _,k in ipairs(targets) do
            local key=k
            r.cells[key]=UI.Counter(r.frame,col[key],3,colWidth,function(delta)set(key,field,get(key,field)+delta)end)
        end
        r.refresh=function(editable)
            local any=false
            for key,c in pairs(r.cells) do
                local visible=not visibleWhen or visibleWhen(key)
                any=any or visible
                if visibleWhen then
                    for _,control in ipairs({c.value,c.up,c.down}) do control:SetShown(visible) end
                end
                local range=frames:Range(settings,key,frames:Field(settings,key,field))
                local portrait=field=="PortraitSize"
                local slots=field=="AuraSlots"
                local caption=field=="CaptionWidth"
                if caption then c.autoSize=math.max(124,get(key,"Width")) end
                if portrait then c.autoSize=frames:AutoPortraitSize(settings,key) end
                UI.SetCounter(c,get(key,field),range[1],range[2],percentages[field] and 5 or 10,
                    percentages[field] and "%" or (range[1]<0 and "signed" or ""),allowed(key,field,editable and visible),
                    1,slots and "slots" or portrait and "portrait" or caption and "caption" or nil,
                    slots and "Type Auto to fit the frame or enter 1 to 40." or caption and "Auto fits the attached tag to readable names. Enter 96 to 320 for a fixed width." or nil,(portrait or caption or slots) and get(key,field)==0)
            end
            if visibleWhen then
                r.frame:SetShown(any)
                return any and 0 or -r.height
            end
        end
    end
    local function Note(host,rows,message,height)
        local r=Row(host,rows,nil,height)
        r.neutral=true
        Label(r.frame,message,14,0,panelWidth-28):SetHeight(height)
    end
    local function Block(title, single, summary)
        local shell,details=MakeSection(page,nil,1,nil,panelWidth)
        local block={shell=shell,details=details,rows={},single=single,summary=summary}
        block.toggle=UI.disclosure(shell,title,14,3,panelWidth-28,function()
            details:SetShown(not details:IsShown()) refresh()
        end)
        block.toggle:SetHeight(28)
        if summary and single then
            block.caption=Label(block.toggle,"",180,4,286,nil,"RIGHT")
            block.caption:SetWordWrap(false)
        elseif summary then
            block.values={}
            for _,key in ipairs(targets) do
                local value=Label(block.toggle,"",col[key]-14,4,colWidth-14,nil,"CENTER")
                value:SetWordWrap(false)
                block.values[key]=value
            end
        end
        if not single then
            block.shade=shadeColumns(details,true)
            block.headings=CreateFrame("Frame",nil,details)
            Place(block.headings,details,0,0,panelWidth,22)
            for _,key in ipairs(targets) do
                Label(block.headings,titles[key],col[key],0,colWidth,"GameFontNormalSmall","CENTER")
            end
        end
        blocks[#blocks+1]=block
        return details,block.rows
    end
    local function Arrange(rows,pos,editable,shade)
        local ranges=shade and {}
        local start=0
        for _,r in ipairs(rows) do
            r.frame:ClearAllPoints()
            local extra=r.refresh and r.refresh(editable) or 0
            local h=r.height+(extra or 0)
            Place(r.frame,r.frame:GetParent(),0,pos,panelWidth,h)
            -- Interpret the actual arranged height, so collapsed or unavailable
            -- helper rows never leave seams or stale shading behind.
            if ranges and r.neutral and h>0 then
                if pos>start then ranges[#ranges+1]={start,pos} end
                start=pos+h
            end
            pos=pos+h
        end
        if ranges then
            if pos>start then ranges[#ranges+1]={start,pos} end
            shade(ranges)
        end
        return pos
    end
    local function MiniatureEditor(host, rows)
        local mini=Dock.MiniatureSettings
        local header=Row(host,rows,nil,32)
        local container=Row(host,rows,nil,0)
        local detail=CreateFrame("Frame",nil,container.frame)
        detail:Hide()
        result.miniatureDetails=detail
        local miniRows={}
        local current,fields
        local function appearance() return mini:Appearance(settings,targetKey) end
        local function resolved() return current or appearance() end
        local function raw(field) return mini:Raw(settings,targetKey,field) end
        local function available(field)
            if fields then return fields[field] end
            for _,name in ipairs(mini:Fields(appearance().Orientation)) do
                if name==field then return true end
            end
            return false
        end
        local function open()
            return get(targetKey,"Assist")==true and detail:IsShown()
        end
        local function commit(field,value)
            if not open() or not detail:IsVisible() or not Dock:CanEditFloatingOpacity() then return end
            return Dock:SetMiniatureAppearance(targetKey,field,value)
        end
        local button=UI.disclosure(header.frame,"Customize target of target",28,2,394,function()
            if get(targetKey,"Assist")==true and Dock:CanEditFloatingOpacity() then
                detail:SetShown(not detail:IsShown())
                refresh()
            end
        end)
        button:SetHeight(28)
        header.refresh=function(editable)
            local visible=get(targetKey,"Assist")==true
            header.frame:SetShown(visible)
            button:SetExpanded(detail:IsShown())
            button:SetEnabled(visible and editable)
            return visible and 0 or -header.height
        end

        local function miniRow(field,label,height)
            local row=Row(detail,miniRows,nil,height or 29)
            if label then Label(row.frame,label,28,4,166):SetHeight(row.height-4) end
            return row
        end
        local function rowState(row,field,visibleWhen,editable)
            local visible=available(field) and (not visibleWhen or visibleWhen(resolved()))
            row.frame:SetShown(visible)
            return visible, visible and editable or false
        end
        local function Heading(title)
            local row=miniRow(nil,nil,28)
            Divider(row.frame,1)
            Label(row.frame,title,28,9,390,"GameFontNormalSmall")
        end
        local function Menu(field,label,choices,labels,visibleWhen)
            local row=miniRow(field,label)
            local dropdown=UI.Dropdown(row.frame)
            Place(dropdown,row.frame,196,3,226,22)
            local function names()
                return type(labels)=="function" and labels(resolved()) or labels
            end
            local function list()
                return type(choices)=="function" and choices(resolved()) or choices
            end
            local function display(value)
                local map=names()
                return map[value] or tostring(value)
            end
            dropdown:SetSelectionText(function()
                local value=raw(field)
                if value==nil then return "Match: "..display(resolved()[field]) end
                return display(value)
            end)
            dropdown:SetTooltip(function(tooltip)
                GameTooltip_SetTitle(tooltip,label)
                tooltip:AddLine(raw(field)==nil and "Follows the target frame until changed." or "Independent miniature setting.",1,1,1,true)
                tooltip:AddLine("Current: "..display(resolved()[field]),1,.82,.5,true)
            end)
            dropdown:SetupMenu(function(_,description)
                local profile=settings
                local parentOrientation=get(targetKey,"Orientation")
                local miniOrientation=resolved().Orientation
                local function allowed()
                    return profile==settings and editedBar==owner.role and parentOrientation==get(targetKey,"Orientation")
                        and miniOrientation==appearance().Orientation and open() and detail:IsVisible() and Dock:CanEditFloatingOpacity()
                        and (not visibleWhen or visibleWhen(appearance()))
                end
                description:CreateRadio("Match target",function()return raw(field)==nil end,function()
                    if allowed() then commit(field,nil) end
                end,"inherit")
                for _,choice in ipairs(list()) do
                    description:CreateRadio(display(choice),function(v)return raw(field)==v end,function(v)
                        if allowed() and mini:Valid(settings,targetKey,field,v) then commit(field,v) end
                    end,choice)
                end
            end)
            row.refresh=function(editable)
                local visible,enabled=rowState(row,field,visibleWhen,editable)
                if visible then dropdown:Update() end
                dropdown:SetEnabled(enabled)
                return visible and 0 or -row.height
            end
        end
        local function Bool(field,label,visibleWhen,values)
            Menu(field,label,{true,false},values or {[true]="On",[false]="Off"},visibleWhen)
        end
        local function Independent(field,label,visibleWhen)
            local row=miniRow(field,label)
            local toggle=Switch(row.frame,364,3,function()
                commit(field,not appearance()[field])
            end)
            row.refresh=function(editable)
                local visible,enabled=rowState(row,field,visibleWhen,editable)
                UI.SetSwitch(toggle,resolved()[field]==true)
                toggle:SetEnabled(enabled)
                return visible and 0 or -row.height
            end
        end
        local function Number(field,label,visibleWhen,step,suffix,auto,independent)
            local row=miniRow(field,label)
            local counter=UI.Counter(row.frame,196,3,128,function(delta)
                if not open() then return end
                local app=appearance()
                local range=mini:Range(settings,targetKey,field)
                if not range or type(app[field])~="number" then return end
                commit(field,math.max(range[1],math.min(range[2],app[field]+delta)))
            end)
            local match=UI.quiet(row.frame,independent and "Default" or "Match target",330,3,92,function() commit(field,nil) end)
            row.refresh=function(editable)
                local visible,enabled=rowState(row,field,visibleWhen,editable)
                local range=visible and mini:Range(settings,targetKey,field)
                local value=visible and resolved()[field]
                local parentOrientation,orientation=get(targetKey,"Orientation"),resolved().Orientation
                if counter.editing and (counter.profile~=settings or counter.parentOrientation~=parentOrientation or counter.miniOrientation~=orientation) then
                    counter.value:ClearFocus()
                end
                counter.profile,counter.parentOrientation,counter.miniOrientation=settings,parentOrientation,orientation
                if range and type(value)=="number" then
                    if auto=="portrait" then
                        counter.autoSize=frames:MiniatureAutoPortraitSize(resolved())
                    elseif auto=="caption" then counter.autoSize=math.max(96,resolved().Width or 124) end
                    UI.SetCounter(counter,value,range[1],range[2],10,suffix or "",enabled,step or 1,auto,
                        independent and "Independent miniature data limit. Default restores its original value."
                            or raw(field)==nil and "Matches the target until adjusted." or "Independent miniature value. Match target restores inheritance.",
                        auto and value==0)
                else
                    UI.SetCounter(counter,nil,0,0,10,"",false)
                end
                match:SetEnabled(enabled and raw(field)~=nil)
                match:SetText(independent and "Default" or raw(field)==nil and "Matching" or "Match target")
                return visible and 0 or -row.height
            end
        end
        local function horizontal(a) return a.Orientation~="vertical" end
        local function isVertical(a) return not horizontal(a) end
        local function portrait(a)
            if horizontal(a) then return a.Portrait end
            return a.Mount~="hidden"
        end
        local function resource(a)
            if horizontal(a) then return a.Resource end
            return a.PowerLayout~="hidden"
        end
        local function hasName(a) return a.Name~="hidden" end
        local function auras(a) return a.ShowBuffs or a.ShowDebuffs end
        local intro=miniRow(nil,nil,50)
        Label(intro.frame,"Match target follows the current frame. Buffs, debuffs and indicators have independent settings.",28,1,394):SetHeight(44)
        local resetRow=miniRow(nil,nil,30)
        local reset=UI.quiet(resetRow.frame,"Reset customization",226,2,196,function()
            local profile,orientation=settings,get(targetKey,"Orientation")
            ConfirmProfileChange("Restore matching appearance and default indicator data? Miniature visibility, relative size and position stay as they are.",function()
                if profile==settings and orientation==get(targetKey,"Orientation") and open() and detail:IsVisible() then Dock:ResetMiniatureAppearance(targetKey) end
            end)
        end)
        resetRow.refresh=function(editable)
            local any=false
            for _,orientation in ipairs({"horizontal","vertical"})do
                for _,field in ipairs(mini:Fields(orientation))do
                    if raw(field)~=nil then any=true break end
                end
            end
            reset:SetEnabled(any and editable)
        end

        Heading("Frame and portrait")
        Menu("Orientation","Orientation",{"horizontal","vertical"},{horizontal="Horizontal",vertical="Vertical"})
        Menu("Style","Frame style",{"classic","modern"},{classic="Classic",modern="Modern"})
        Number("Width","Frame width",nil,4)
        Number("Height","Health height",nil,2)
        Bool("Portrait","Portrait",horizontal,{[true]="Show",[false]="Hide"})
        Menu("Mount","Portrait mount",{"top","bottom","hidden"},{top="Mounted top",bottom="Mounted bottom",hidden="Hidden"},isVertical)
        Bool("Mirror","Portrait side",function(a)return horizontal(a) and portrait(a)end,{[false]="Left",[true]="Right"})
        Number("PortraitSize","Portrait size",portrait,4,nil,"portrait")
        Bool("Resource","Resource bar",horizontal,{[true]="Show",[false]="Hide"})
        Menu("PowerLayout","Resource mode",{"attached","separate","bottom","hidden"},
            {attached="Attached strip",separate="Separate",bottom="Bottom bar",hidden="Hidden"},isVertical)
        Bool("ResourceLeft","Resource side",function(a)return isVertical(a) and resource(a) and a.PowerLayout~="bottom"end,{[true]="Left",[false]="Right"})
        Number("PowerWidth","Resource size",function(a)return isVertical(a) and resource(a)end,2)

        Heading("Text and values")
        Menu("Name","Name display",function(a)
            return isVertical(a) and {"plate","nameplate","above","below","hidden"} or {"inside","stacked","nameplate","above","hidden"}
        end,function(a)
            if isVertical(a) then return {plate="Attached tag",nameplate="Upright letters",above="Above",below="Below",hidden="Hidden"} end
            return {inside="Inside",stacked="Two rows",nameplate="Nameplate",above="Above",hidden="Hidden"}
        end)
        local alignments={"auto","LEFT","CENTER","RIGHT"}
        local alignmentNames={auto="Automatic",LEFT="Left",CENTER="Centre",RIGHT="Right"}
        Menu("Align","Base alignment",alignments,alignmentNames,hasName)
        Menu("NameAlign","Name alignment",alignments,alignmentNames,hasName)
        Bool("ShowLevel","Show level",hasName)
        Bool("ShowClass","Show class",hasName)
        Bool("ClassColorName","Tint player name",hasName)
        Bool("LargerName","Larger name",hasName)
        Number("CaptionWidth","Name width",function(a)return isVertical(a) and hasName(a) and a.Name~="nameplate"end,4,nil,"caption")
        local textFormats={"none","percent","current","both"}
        local formatNames={none="None",percent="Percentage",current="Current",both="Current / max",combined="Current + %"}
        Menu("HealthText","Health text",{"none","percent","current","both","combined"},formatNames)
        Menu("HealthAlign","Health alignment",alignments,alignmentNames,function(a)return a.HealthText~="none"end)
        Menu("ValuePosition","Health position",{"auto","inside","below"},{auto="Automatic",inside="Inside",below="Below"},
            function(a)return isVertical(a) and a.HealthText~="none"end)
        Menu("ResourceText","Resource text",textFormats,formatNames,resource)
        Bool("HealthFeedback","Health feedback")


        Heading("Buffs and debuffs")
        Independent("ShowBuffs","Show buffs")
        Independent("ShowDebuffs","Show debuffs")
        Bool("AuraSwipe","Duration swipe",auras)
        Menu("AuraAbove","Aura position",{true,false},function(a)
            return isVertical(a) and {[true]="Left",[false]="Right"} or {[true]="Above",[false]="Below"}
        end,auras)
        Number("AuraScale","Aura size",auras,5,"%")
        Number("BuffLimit","Max buffs",function(a)return a.ShowBuffs end,1,nil,nil,true)
        Number("DebuffLimit","Max debuffs",function(a)return a.ShowDebuffs end,1,nil,nil,true)
        Number("AuraSlots","Icons per line",auras,1,nil,"slots")
        Number("AuraGap","Icon spacing",auras)
        Bool("AuraReverse","Reverse order",auras)

        -- Include optional indicator controls only for the supported schema.
        local indicatorFields={{"Marker","Raid marker"},{"Rank","Elite / rare"},{"Quest","Quest target"},
            {"TargetLeader","Group leader"},{"TargetPvP","PvP flag"},{"Threat","Threat"},{"ThreatPercent","Threat percentage"}}
        local supported={}
        for _,orient in ipairs({"horizontal","vertical"})do
            for _,field in ipairs(mini:Fields(orient))do supported[field]=true end
        end
        local indicatorHeader
        for _,item in ipairs(indicatorFields)do
            if supported[item[1]] then
                if not indicatorHeader then Heading("Indicators");indicatorHeader=true end
                Independent(item[1],item[2],item[1]=="ThreatPercent" and function(a)return a.Threat end or nil)
            end
        end

        container.refresh=function(editable)
            local visible=open()
            container.frame:SetShown(visible)
            if not visible then return 0 end
            current=appearance()
            fields={}
            for _,field in ipairs(mini:Fields(current.Orientation)) do fields[field]=true end
            local height=Arrange(miniRows,0,editable)+5
            detail:ClearAllPoints()
            Place(detail,container.frame,0,0,panelWidth,height)
            current,fields=nil,nil
            return height
        end
    end

    local top=CreateFrame("Frame",nil,page)
    shadeColumns(top)
    -- The same controls move to the inspector, where there is no page header.
    local scope=CreateFrame("Frame",nil,pages.combat.header)
    result.scope=scope
    Place(scope,pages.combat.header,0,74,panelWidth,36)
    shadeColumns(scope)
    local headings,headingLabels,scopeLabels,inspectorLabels={},{},{},{}
    local scopeNames={[player]="Both layouts",[targetKey]=targetKey=="situationalEnemy" and "Offensive" or "Support"}
    local function labelHeight(label,minimum)
        label:SetHeight(0)
        local ok,h=pcall(label.GetStringHeight,label)
        if not ok or (issecretvalue and issecretvalue(h)) or type(h)~="number" or h~=h or h<=0 or h==math.huge then h=minimum end
        return math.max(minimum,math.ceil(h))
    end
    for _,k in ipairs(targets) do
        local key=k
        inspectorLabels[key]=Label(top,key==player and "Player (both)" or titles[key],col[key],3,colWidth,"GameFontNormalSmall","CENTER")
        headingLabels[key]=Label(scope,titles[key],col[key],0,colWidth,"GameFontNormal","CENTER")
        headingLabels[key]:SetWordWrap(true)
        headingLabels[key]:SetJustifyV("MIDDLE")
        scopeLabels[key]=Label(scope,scopeNames[key],col[key],22,colWidth,nil,"CENTER")
        scopeLabels[key]:SetWordWrap(true)
        scopeLabels[key]:SetJustifyV("MIDDLE")
        headings[key]=layoutEditor.Tab(scope,titles[key],col[key],0,colWidth,function()
            if not Dock:CanEditFloatingOpacity() then return end
            result.selected=key
            if Options.framePreviewPair==owner then
                Options.SetFramePreview(owner,key,key==player and targetKey or player)
            end
            refresh()
        end,"tab")
        headings[key]:SetHeight(22)
        headings[key]:GetFontString():SetWordWrap(true)
        UI.Tip(headings[key],"Select preview frame",
            "Click to choose which example can be dragged. Both columns' settings remain editable.")
    end
    Menu(top,topRows,"Visibility",function(key)
        if key==player and owner.role=="healing" then
            return {"healing","either","offense","always","combat","off"}
        end
        return frames.Modes[key]
    end,function(key)
        return {off="Off",always="Always",target="When targeted",
            combat=key==player and "In combat" or "In combat with target",
            offense="Follow Offensive",healing="Follow Support",either="Follow either bar"}
    end,nil,function(key)
        local target=key==player and "" or " Requires a "..(key=="situationalEnemy" and "hostile" or "friendly").." target."
        return {
            offense="Appears with the Offensive bar."..target,
            healing="Appears with the Support bar."..target,
            either="The same player frame follows whichever bar is visible.",
            always="Always visible, independently of both bars.",
            target="Appears even when both bars are hidden."..target,
            combat="Appears in combat independently of both bars."..target,
            off="Hidden during play and layout editing. Live preview can still show it for styling.",
        }
    end)
    local notice=Row(top,topRows,nil,0)
    for _,key in ipairs(targets) do notice.cells[key]=Label(notice.frame,"",col[key],1,colWidth,nil,"CENTER") end
    notice.refresh=function()
        local any=false
        for key,label in pairs(notice.cells) do
            local mode=get(key,"Visibility")
            local linked=(mode=="offense" or mode=="healing") and not Dock.Layout.RoleEnabled(settings,mode)
                or mode=="either" and not Dock.Layout.RoleEnabled(settings,"offense") and not Dock.Layout.RoleEnabled(settings,"healing")
            label:SetText(linked and "Linked bar is off" or "")
            label:SetShown(not not linked)
            any=any or linked
        end
        return any and 24 or 0
    end
    Menu(top,topRows,"Orientation",{"horizontal","vertical"},{horizontal="Horizontal",vertical="Vertical"})
    Menu(top,topRows,"Style",{"classic","modern"},{classic="Classic",modern="Modern"})
    local function horizontal(key) return not vertical(key) end

    local function summary(field,formatter)
        return function(key)
            local v=get(key,field)
            if formatter then return formatter(v,key) end
            return (short[field] and short[field][v]) or tostring(v)
        end
    end
    local body,rows=Block("Visibility rules",false,summary("Attention"))
    Menu(body,rows,"Attention",frames.AttentionModes,
        {none="No condition",health="Low health",debuff="Debuff",either="Health OR debuff",both="Health AND debuff"},nil,function()
        return {none="No extra condition on Show frame.",health="Health must be strictly below the chosen percentage. Unavailable health keeps the frame visible.",
            debuff="Any harmful aura WoW exposes, even when aura icons are off. Unavailable debuff data keeps the frame visible.",
            either="Low health OR a harmful aura. If debuff data is unavailable, use the health threshold.",both="Low health AND a harmful aura. If debuff data is unavailable, use the health threshold."}
    end)
    Number(body,rows,"HealthBelow",function(key)
        return get(key,"Visibility")~="off" and frames:NeedsHealth(get(key,"Attention"))
    end)
    Toggle(body,rows,"LowHealthPulse")
    Number(body,rows,"PulseBelow",function(key)
        return get(key,"Visibility")~="off" and get(key,"LowHealthPulse")
    end)
    local function AttentionNote(message, height, visibleWhen)
        local row=Row(body,rows,nil,height)
        row.neutral=true
        Label(row.frame,message,14,1,panelWidth-28):SetHeight(height-2)
        row.refresh=function()
            local visible=visibleWhen()
            row.frame:SetShown(visible)
            return visible and 0 or -row.height
        end
    end
    local function Some(predicate)
        for _,key in ipairs(targets) do
            if get(key,"Visibility")~="off" and predicate(key) then return true end
        end
        return false
    end
    AttentionNote("Show frame still applies; previews ignore conditions. If debuff data is unavailable, HP OR/AND uses health only; Debuff-only shows. If health is unavailable, show.",82,
        function()return Some(function(key)return get(key,"Attention")~="none" end)end)
    AttentionNote("Low-health visibility limits aura tooltips. HP OR debuff allows them with a known debuff.",56,
        function()return Some(function(key)return frames:NeedsHealth(get(key,"Attention")) end)end)
    AttentionNote("Preview shows both frames and a pulse example. Pulse is independent of visibility.",34,
        function()return Some(function(key)return get(key,"LowHealthPulse") end)end)

    body,rows=Block("Size & opacity",false,summary("Width",function(w,key)
        return w.." x "..get(key,"Height")
    end))
    body:Show()
    for _,f in ipairs({"Scale","Width","Height"}) do Number(body,rows,f) end
    Number(body,rows,"Opacity")

    body,rows=Block("Portrait & power",false,summary("Portrait",function(on,key)
        if get(key,"Resource") then return on and "Both" or "Resource only" end
        return on and "Portrait only" or "Neither"
    end))
    Toggle(body,rows,"Portrait",horizontal)
    Menu(body,rows,"Mirror",{false,true},{[false]="Left",[true]="Right"},nil,nil,horizontal)
    Menu(body,rows,"Mount",{"top","bottom","hidden"},{top="Mounted top",bottom="Mounted bottom",hidden="Hidden"},nil,nil,vertical)
    Number(body,rows,"PortraitSize")
    Toggle(body,rows,"Resource",horizontal)
    Menu(body,rows,"PowerLayout",{"attached","separate","bottom","hidden"},
        {attached="Attached strip",separate="Separate",bottom="Bottom bar",hidden="Hidden"},nil,nil,vertical)
    Menu(body,rows,"ResourceLeft",{false,true},{[false]="Right",[true]="Left"},nil,nil,function(key)
        return vertical(key) and get(key,"Resource") and get(key,"PowerLayout")~="bottom"
    end)
    Number(body,rows,"PowerWidth",function(key)return vertical(key) and get(key,"Resource")end)

    body,rows=Block("Name & text",false,summary("Name"))
    Menu(body,rows,"Name",function(key)
        return vertical(key) and {"plate","nameplate","above","below","hidden"} or {"inside","stacked","nameplate","above","hidden"}
    end,function(key)
        if vertical(key) then return {plate="Attached name tag",nameplate="Nameplate (upright letters)",above="Above frame",below="Below frame",hidden="Hidden"} end
        return {inside="Inside health bar",stacked="Two rows in health bar",nameplate="Nameplate (top edge)",above="Separate bar above",hidden="Hidden"}
    end)
    Toggle(body,rows,"LargerName")
    Toggle(body,rows,"ClassColorName")
    Toggle(body,rows,"ShowLevel")
    Toggle(body,rows,"ShowClass")
    Note(body,rows,"Show level and Show class work independently: Ethric 60 (Paladin). Upright names keep the level in the letter column.",44)
    Number(body,rows,"CaptionWidth",function(key)
        return vertical(key) and get(key,"Name")~="hidden" and get(key,"Name")~="nameplate"
    end)
    local aligns={"auto","LEFT","CENTER","RIGHT"}
    Menu(body,rows,"Align",aligns,{auto="Automatic",LEFT="Left",CENTER="Centre",RIGHT="Right"})
    local alignNames={auto="Automatic",LEFT="Left",CENTER="Centre",RIGHT="Right"}
    Menu(body,rows,"NameAlign",aligns,alignNames)
    -- A shared global font control belongs in a neutral row rather than
    -- each Player/Target column. The Appearance editor is still available.
    local sharedFontRow=Row(body,rows,nil,0)
    sharedFontRow.neutral=true
    local refreshSharedFont=Options.BuildSharedUnitFonts(sharedFontRow.frame,panelWidth)
    sharedFontRow.refresh=function() return refreshSharedFont() end

    body,rows=Block("Health & power",false,summary("HealthText"))
    local formats={"none","percent","current","both"}
    local formatNames={none="None",percent="Percentage",current="Current",both="Current / maximum"}
    formatNames.combined="Current + percentage"
    Menu(body,rows,"HealthText",{"none","percent","current","both","combined"},formatNames)
    Toggle(body,rows,"HealthFeedback")
    Note(body,rows,"Show incoming heals, shields and heal absorbs on the health bar.",32)
    Menu(body,rows,"ValuePosition",{"auto","inside","below"},{auto="Automatic",inside="Inside",below="Below"},nil,nil,
        function(key)return vertical(key) and get(key,"HealthText")~="none" end)
    Menu(body,rows,"ResourceText",formats,formatNames)
    Menu(body,rows,"HealthAlign",aligns,alignNames)
    Note(body,rows,"Auto follows the portrait side and centres vertical or two-row text.",32)
    body,rows=Block("Buffs & debuffs",false,summary("ShowBuffs",function(on,key)
        local buffs=on and get(key,"BuffLimit") or 0
        local debuffs=get(key,"ShowDebuffs") and get(key,"DebuffLimit") or 0
        return buffs.." buffs, "..debuffs.." debuffs"
    end))
    Toggle(body,rows,"ShowBuffs")
    Toggle(body,rows,"ShowDebuffs")
    Toggle(body,rows,"AuraSwipe")
    Menu(body,rows,"AuraAbove",{false,true},function(key)
        if get(key,"Orientation")=="vertical" then return {[false]="Right",[true]="Left"} end
        return {[false]="Below",[true]="Above"}
    end)
    Number(body,rows,"AuraScale")
    Number(body,rows,"BuffLimit",function(key)return get(key,"ShowBuffs") end)
    Number(body,rows,"DebuffLimit",function(key)return get(key,"ShowDebuffs") end)
    Number(body,rows,"AuraSlots")
    Number(body,rows,"AuraGap")
    Toggle(body,rows,"AuraReverse")
    Note(body,rows,"Auto fits each row or column to the frame. Extra lines grow away from the frame. Reverse order starts at the opposite end.",50)
    body,rows=Block("Position",false,summary("Anchor"))
    local positionDetails=body
    result.position=blocks[#blocks]
    Menu(body,rows,"Anchor",layoutEditor.anchors,layoutEditor.anchorNames)
    Number(body,rows,"X")
    Number(body,rows,"Y")
    local reset=Row(body,rows,"Reset position")
    for _,k in ipairs(targets) do
        local key=k
        reset.cells[key]=UI.quiet(reset.frame,"Reset",col[key],3,colWidth,function()set(key,"Position",0,0)end)
    end
    reset.refresh=function(editable)for _,c in pairs(reset.cells)do c:SetEnabled(editable)end end
    local extrasStart=#blocks+1
    local indicators
    for _, item in ipairs(Dock.FrameExtras.target) do
        local field = item[1]
        if field=="Cast" or field=="Assist" then
            body,rows=Block(item[2],true,function() return get(targetKey,field) and "On" or "Off" end)
            if field=="Assist" then
                Note(body,rows,"Matches the target frame until you customise individual settings.",32)
            end
        elseif not indicators then
            body,rows=Block("Indicators & markers",true,function()
                local count=0
                for _,entry in ipairs(Dock.FrameExtras.target) do
                    local id=entry[1]
                    if id~="Cast" and id~="Assist" and id~="ThreatPercent" and get(targetKey,id) then count=count+1 end
                end
                return count.." enabled"
            end)
            indicators=true
        end
        local percent = field == "ThreatPercent"
        local row=Row(body,rows)
        Label(row.frame,item[2],percent and 28 or 14,4,196)
        local toggle=Switch(row.frame,col[targetKey]+(colWidth-58)/2,3,function()
            if percent and not get(targetKey,"Threat") then return end
            set(targetKey,field,not get(targetKey,field))
        end)
        row.refresh=function(editable)
            local visible=not percent or get(targetKey,"Threat")==true
            row.frame:SetShown(visible)
            UI.SetSwitch(toggle,get(targetKey,field)==true)
            toggle:SetEnabled(editable and visible)
            return visible and 0 or -row.height
        end
        if item[3] then
            local adjust=Row(body,rows,nil,54)
            local counters={}
            local isMini=field=="Assist"
            local suffixes=isMini and {"X","Y"} or {"X","Y","Scale"}
            for i,suffix in ipairs(suffixes) do
                local name=field..suffix
                local left=isMini and (14+(i-1)*248) or (14+(i-1)*166)
                local width=isMini and 244 or 160
                Label(adjust.frame,({"Horizontal","Vertical","Size"})[i],left,2,width)
                counters[name]=UI.Counter(adjust.frame,left,21,width,function(delta)
                    set(targetKey,name,get(targetKey,name)+delta)
                end)
            end
            adjust.refresh=function(editable)
                local on=get(targetKey,field)==true
                adjust.frame:SetShown(on)
                if not on then return -adjust.height end
                for name,c in pairs(counters) do
                    local range=frames:Range(settings,targetKey,frames:Field(settings,targetKey,name))
                    UI.SetCounter(c,get(targetKey,name),range[1],range[2],10,range[1]<0 and "signed" or "%",editable)
                end
            end
            if isMini then
                local scaleRow=Row(body,rows)
                Label(scaleRow.frame,"Size relative to target",14,4,196)
                local size=UI.Counter(scaleRow.frame,col[targetKey],3,colWidth,function(delta)
                    local value=Dock.MiniatureSettings:RelativeScale(settings,targetKey)
                    Dock:SetMiniatureScale(targetKey,math.max(25,math.min(150,value+delta)))
                end)
                scaleRow.refresh=function(editable)
                    local on=get(targetKey,"Assist")==true
                    scaleRow.frame:SetShown(on)
                    if not on then return -scaleRow.height end
                    local orientation=get(targetKey,"Orientation")
                    if size.editing and (size.profile~=settings or size.parentOrientation~=orientation) then size.value:ClearFocus() end
                    size.profile,size.parentOrientation=settings,orientation
                    UI.SetCounter(size,Dock.MiniatureSettings:RelativeScale(settings,targetKey),25,150,10,"%",editable)
                end
                MiniatureEditor(body,rows)
            end
        end
    end
    local managementStart=#blocks+1
    body,rows=Block("Copy & reset")
    -- Each button copies FROM the named frame TO its column. Full appearance
    -- only: the destination's visibility, position, anchor and native policy stay.
    local copyRow=Row(body,rows,"Appearance")
    for _,k in ipairs(targets) do
        local key=k
        local source=key==player and targetKey or player
        copyRow.cells[key]=UI.quiet(copyRow.frame,names[source].." to "..names[key],col[key],3,colWidth,function()
            if not Dock:CanEditFloatingOpacity() then return end
            local plan=frames:TargetCopyPlan(settings,source,key,"full")
            if plan and #plan.fields>0 then
                Dock:CopyTargetAppearance(source,key,"full",plan)
                refresh()
            end
        end)
    end
    local copyHint=Label(copyRow.frame,"Choose the same orientation to copy.",148,1,355)
    copyRow.refresh=function(editable)
        local same=vertical(player)==vertical(targetKey)
        copyRow.neutral=not same
        copyHint:SetShown(not same)
        for key,c in pairs(copyRow.cells) do
            c:SetShown(same)
            local source=key==player and targetKey or player
            local plan=frames:TargetCopyPlan(settings,source,key,"full")
            local different=plan and #plan.fields>0
            c:SetText(different and (names[source].." to "..names[key]) or "Already matches")
            c:SetEnabled(editable and not not different)
        end
    end
    local undoRow=Row(body,rows,nil,0)
    undoRow.neutral=true
    local undo=UI.quiet(undoRow.frame,"Undo copy",14,2,118,function()
        local key=Dock:TargetCopyUndoInfo()
        if key==player or key==targetKey then Dock:UndoTargetAppearanceCopy() refresh()end
    end)
    local undoHint=Label(undoRow.frame,"",148,1,355)
    undoRow.refresh=function(editable)
        local key,count,skipped=Dock:TargetCopyUndoInfo()
        local available=(key==player or key==targetKey) and count>0
        undoRow.frame:SetShown(not not available)
        undo:SetEnabled(editable and available)
        undoHint:SetText(available and ("Copied to "..names[key]..(skipped>0 and "; later edits kept." or ".")) or "")
        return available and 27 or 0
    end
    local resetStyle=Row(body,rows,"Reset look")
    for _,k in ipairs(targets) do
        local key=k
        resetStyle.cells[key]=UI.quiet(resetStyle.frame,"Reset",col[key],3,colWidth,function()
            local profile=settings
            ConfirmProfileChange("Reset "..names[key].." "..get(key,"Orientation").." appearance and sizes? Position and visibility stay.",
                function()if profile==settings then set(key,"ResetAppearance",true)end end)
        end)
    end
    resetStyle.refresh=function(editable)
        for _,c in pairs(resetStyle.cells) do c:SetEnabled(editable) end
    end

    local targetHeading=UI.Heading(page,titles[targetKey].." only",14,0,panelWidth-28)
    local manageHeading=UI.Heading(page,"Frame settings",14,0,panelWidth-28)
    result.selectFrame=function(key)
        if key==player or key==targetKey then
            result.selected=key
            positionDetails:Show()
        end
    end
    result.partner=function(key)return key==player and targetKey or player end
    result.refresh=function()
        local editable=Dock:CanEditFloatingOpacity()
        local previewing=Options.framePreviewPair==owner
        local titleHeight,subHeight=22,14
        for key,button in pairs(headings) do
            headingLabels[key]:SetShown(not previewing)
            inspectorLabels[key]:SetShown(not not Options.layoutPreview)
            button:SetShown(previewing)
            button.indicator:SetShown(previewing and key==result.selected)
            button.selection:Hide()
            button:SetEnabled(editable)
            local label=scopeLabels[key]
            if previewing then
                -- Reserve the taller of both captions, so choosing which
                -- frame to drag never shifts the settings underneath.
                label:SetText(scopeNames[key].." · Drag preview")
                subHeight=math.max(subHeight,labelHeight(label,14))
                label:SetText(scopeNames[key].." · Reference")
                subHeight=math.max(subHeight,labelHeight(label,14))
            end
            local suffix=previewing and (key==result.selected and " · Drag preview" or " · Reference") or ""
            label:SetText(scopeNames[key]..suffix)
            titleHeight=math.max(titleHeight,labelHeight(headingLabels[key],20)+2)
            if previewing then titleHeight=math.max(titleHeight,labelHeight(button:GetFontString(),20)+2) end
            subHeight=math.max(subHeight,labelHeight(label,14))
        end
        for key,button in pairs(headings) do
            headingLabels[key]:ClearAllPoints()
            Place(headingLabels[key],scope,col[key],0,colWidth,titleHeight)
            button:ClearAllPoints()
            Place(button,scope,col[key],0,colWidth,titleHeight)
            button:GetFontString():SetHeight(titleHeight)
            scopeLabels[key]:ClearAllPoints()
            Place(scopeLabels[key],scope,col[key],titleHeight+1,colWidth,subHeight)
        end
        result.scopeHeight=titleHeight+1+subHeight
        scope:SetHeight(result.scopeHeight)
        top:ClearAllPoints()
        local y=Arrange(topRows,Options.layoutPreview and 30 or 0,editable)
        Place(top,page,0,0,panelWidth,y)
        y=y+4
        for index,block in ipairs(blocks)do
            local heading=index==extrasStart and targetHeading or index==managementStart and manageHeading
            if heading then
                heading:ClearAllPoints()
                Place(heading,page,14,y+5,panelWidth-28,20)
                y=y+30
            end
            block.shell:ClearAllPoints()
            local expanded=block.details:IsShown()
            block.toggle:SetExpanded(expanded)
            if block.caption then
                block.caption:SetShown(not expanded)
                if not expanded then block.caption:SetText(block.summary()) end
            elseif block.values then
                for key,label in pairs(block.values) do
                    label:SetShown(not expanded)
                    if not expanded then label:SetText(block.summary(key)) end
                end
            end
            if block.headings then block.headings:SetShown(not not Options.layoutPreview) end
            local h=Arrange(block.rows,block.headings and Options.layoutPreview and 24 or 3,editable and expanded,block.shade)
            block.details:SetHeight(h)
            h=34+(expanded and h+4 or 0)
            block.y=y
            Place(block.shell,page,0,y,panelWidth,h)
            y=y+h
        end
        result.height=y
        page:SetHeight(y)
    end
    return result
end

-- The same pair is used in the main page and in both existing layout
-- contexts (including the click-in-world inspector).
function Options.BuildPairedUnitFrames(parent,role)
    local panelWidth=contentWidth
    local page=CreateFrame("Frame",nil,parent)
    Place(page,parent,0,layoutEditor.componentTop,panelWidth,1)
    local section={frame=page,role=role}
    local targetKey=role=="healing" and "situationalFriendly" or "situationalEnemy"
    local grid=Options.BuildFrameComparison(page,targetKey,section)
    section.grid=grid
    local native,details=MakeSection(page,nil,119,nil,panelWidth)
    section.nativeDetails=details
    local nativeToggle=UI.disclosure(native,"WoW frames (both layouts)",14,3,panelWidth-28,function()
        details:SetShown(not details:IsShown()) Options:Refresh(settings)
    end)
    nativeToggle:SetHeight(28)
    Label(details,"Show WoW player frame",14,0,180)
    local keep=Switch(details,447,0,function()Dock:SetNativeFrame("keepPlayerFrame",not settings.keepPlayerFrame)end)
    local playerStatus=Label(details,"",14,28,408)
    playerStatus:SetHeight(35)
    local targetPolicy=CreateFrame("Frame",nil,details)
    Place(targetPolicy,details,0,28,panelWidth,91)
    Label(targetPolicy,"Show WoW target frame",14,0,180)
    local target=Switch(targetPolicy,447,0,function()
        local shown=Dock.SituationalFrames:NativeTargetMode(settings)=="keep"
        Dock:SetNativeFrame("nativeTargetMode",shown and "hide" or "keep")
    end)
    local help=Label(targetPolicy,"",14,27,panelWidth-28)
    help:SetHeight(55)
    local status=Label(targetPolicy,"",14,82,408)
    status:SetHeight(35)
    section.selectFrame=grid.selectFrame
    section.refresh=function()
        local editable=Dock:CanEditFloatingOpacity()
        local offset=0
        grid.refresh()
        grid.frame:ClearAllPoints()
        Place(grid.frame,page,0,offset,panelWidth,grid.height)
        local y=offset+grid.height+4
        UI.SetSwitch(keep,settings.keepPlayerFrame==true)
        keep:SetEnabled(editable)
        UI.SetSwitch(target,Dock.SituationalFrames:NativeTargetMode(settings)=="keep")
        target:SetEnabled(editable)
        help:SetText("These switches control Blizzard's frames in both layouts. If a ForeverDock frame causes problems, turn its WoW frame on here and set Show frame to Off above.")
        local playerStatusText=Dock.Portrait and Dock.Portrait.NativePlayerStatus and Dock.Portrait:NativePlayerStatus()
        local showPlayerStatus=type(playerStatusText)=="string" and playerStatusText~=""
        playerStatus:SetText(showPlayerStatus and playerStatusText or "")
        playerStatus:SetShown(showPlayerStatus)
        local playerSpacing=showPlayerStatus and 38 or 0
        local statusText=Dock.SituationalFrames.NativeTargetStatus and Dock.SituationalFrames:NativeTargetStatus()
        local showStatus=type(statusText)=="string" and statusText~="" and statusText~="Native target retained" and statusText~="Native target deliberately hidden offscreen"
        status:SetText(showStatus and statusText or "")
        status:SetShown(showStatus)
        local targetSpacing=showStatus and 38 or 0
        local spacing=playerSpacing+targetSpacing
        targetPolicy:ClearAllPoints()
        Place(targetPolicy,details,0,28+playerSpacing,panelWidth,91+targetSpacing)
        details:SetHeight(119+spacing)
        native:ClearAllPoints()
        nativeToggle:SetExpanded(details:IsShown())
        local h=34+(details:IsShown() and (119+spacing) or 0)
        Place(native,page,0,y,panelWidth,h)
        section.height=y+h
        page:SetHeight(section.height)
    end
    layoutEditor.sections[role]=section
    return section
end

function Options:CancelFramePreview()
    local section=self.framePreviewPair
    self.framePreview,self.framePreviewPair=nil,nil
    if layoutEditor.UpdatePreviewRank then layoutEditor.UpdatePreviewRank() end
    if section and panel and panel:IsShown() then
        layoutEditor.live.selection:Hide()
        layoutEditor.live:SetText("Preview frames")
        layoutEditor.live:SetEnabled(Dock:CanEditFloatingOpacity())
        section.refresh()
        UpdatePanelSize()
    end
end

function layoutEditor.Tab(parent, text, x, y, width, click, style)
    local button = Button(parent, text, x, y, width, click, style or ((parent == layoutEditor.setup or parent == layoutEditor.roleHeader or parent == pages.combat.header
        or (pages.nameplates and parent==pages.nameplates.header)) and "tab" or "secondary"))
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
    Place(page, editor, 0, layoutEditor.componentTop, panelWidth, 410)
    local function config() return Dock.LootRolls:Config(editedBar) end
    local function refresh() Options:Refresh(settings) end
    local modes = { auto = "With situational bars", always = "Always", off = "Off" }
    local places = { tooltip = "Above tooltip area", tracker = "Above quest tracker", chat = "Above chat",
        left = "Left of layout", right = "Right of layout", custom = "Custom position", native = "WoW default" }
    local mode = FloatingDropdown(page, "Loot mode (global)", 0, { "auto", "always", "off" },
        function(v) return (settings.lootMode or "auto") == v end,
        function(v) settings.lootMode = v refresh() end, modes)
    Label(page, "Always works with both bars off. Placement starts shared.", 14, 27, 408)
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
        end, places, nil, nil, true)
    local fields = {
        { "scale", "Scale", 25, 200, 5, "%" }, { "gap", "Gap", 0, 200, 5, "" },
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
        UI.SetSwitch(separate, settings.lootSeparate == true)
        UI.SetSwitch(show, settings.lootPreview ~= false)
        for _, control in ipairs({ mode, separate, place, reset, show }) do control:SetEnabled(editable) end
        for _, field in ipairs(fields) do
            local enabled = c.place ~= "native" and (field[1] ~= "gap" or c.place ~= "custom")
            UI.SetCounter(field.control, c[field[1]], field[3], field[4], field[5], field[6], enabled)
        end
        help:SetText(active and "Use Edit layout and drag the sample stack to set a custom position. Open rolls stay put until the stack clears."
            or "WoW controls this stack. Choose Always and a placement to preview rolls without situational bars.")
    end
end

local function BuildCombatPage(root, groups)
    local page = CreateFrame("Frame", nil, root)
    page:SetAllPoints(root)
    layoutEditor.roleHeader = page
    local header=pages.combat.header
    for index, role in ipairs({ "offense", "healing" }) do
        local tab = layoutEditor.Tab(header, floatingNames[role], 14 + (index-1)*126, 38, 122,
            function() EditFloatingBar(role) end)
        tab:SetHeight(29)
        layoutEditor.tabs[role] = tab
    end
    local position = CreateFrame("Frame", nil, page)
    Place(position, page, 0, 0, panelWidth, 64)
    position:Hide()
    layoutEditor.position = position
    layoutEditor.positionToggle = UI.disclosure(page, "Whole layout position & scale", 14, 0, 408, function()
        position:SetShown(not position:IsShown())
        Options:Refresh(settings)
    end)
    layoutEditor.positionToggle:SetHeight(26)
    UI.Tip(layoutEditor.positionToggle,"Whole layout","Adjust position and scale for the selected layout. Use Bar position or the frame Position section for individual changes.")
    layoutEditor.live=UI.quiet(header,"Preview frames",238,5,142,function()
        local section=layoutEditor.sections[editedBar]
        local grid=section.grid
        if Options.framePreviewPair==section then Options.StopFramePreview()
        else Options.SetFramePreview(section,grid.selected,grid.partner(grid.selected)) end
        Options:Refresh(settings)
    end)
    -- Classification of the enemy example is not a unit-frame setting.
    local previewRanks={{"normal","Normal"},{"elite","Elite"},{"rare","Rare"},{"rareelite","Rare elite"},{"worldboss","World boss"}}
    local rankRow=CreateFrame("Frame",nil,header)
    local rankRowWidth=contentWidth-28
    Place(rankRow,header,14,74,rankRowWidth,32)
    local rankShade=rankRow:CreateTexture(nil,"BACKGROUND",nil,-6)
    rankShade:SetAllPoints(rankRow)
    rankShade:SetColorTexture(.07,.05,.055,.34)
    local rankLabel=Label(rankRow,"Preview only: Enemy rank",10,4,rankRowWidth-210)
    rankLabel:SetWordWrap(true)
    rankLabel:SetJustifyV("MIDDLE")
    rankLabel:SetTextColor(.94,.73,.50)
    local rankMenu=UI.Dropdown(rankRow)
    Place(rankMenu,rankRow,rankRowWidth-194,4,184,25)
    local function previewRankAvailable()
        return activePage=="combat" and layoutEditor.view=="units" and editedBar=="offense"
            and Options.framePreviewPair~=nil and Options.framePreviewPair==layoutEditor.sections.offense
            and Dock.SituationalFrames:CanPreviewEnemyRank()
    end
    rankMenu:SetSelectionText(function()
        local current=Dock.SituationalFrames:GetPreviewRank("target","situationalEnemy")
        for _,choice in ipairs(previewRanks) do if choice[1]==current then return choice[2] end end
        return "Elite"
    end)
    rankMenu:SetupMenu(function(_,root)
        local owner=Options.framePreviewPair
        for _,choice in ipairs(previewRanks) do
            MenuRadio(root,choice[2],function(rank)
                return Dock.SituationalFrames:GetPreviewRank("target","situationalEnemy")==rank
            end,function(rank)
                if not previewRankAvailable() or not rankMenu:IsVisible() or owner~=Options.framePreviewPair then return end
                if Dock.SituationalFrames:SetEnemyPreviewRank(rank) then rankMenu:Update() end
            end,choice[1])
        end
    end)
    UI.Tip(rankMenu,"Preview rank","Change the classification shown on the enemy example only. Your actual targets and saved profiles are unchanged.")
    function layoutEditor.UpdatePreviewRank()
        local shown=previewRankAvailable()
        rankRow:SetShown(shown)
        rankMenu:SetEnabled(shown)
        local extra=0
        if shown then
            rankLabel:SetHeight(0)
            local ok,h=pcall(rankLabel.GetStringHeight,rankLabel)
            if not ok or (issecretvalue and issecretvalue(h)) or type(h)~="number" or h~=h or h<=0 or h==math.huge then h=20 end
            h=math.max(20,math.ceil(h))
            local menuHeight=math.max(25,math.min(34,h+4))
            local rowHeight=math.max(32,h+8,menuHeight+6)
            rankRow:SetHeight(rowHeight)
            rankLabel:ClearAllPoints()
            Place(rankLabel,rankRow,10,(rowHeight-h)/2,rankRowWidth-210,h)
            rankMenu:ClearAllPoints()
            Place(rankMenu,rankRow,rankRowWidth-194,(rowHeight-menuHeight)/2,184,menuHeight)
            rankMenu:Update()
            extra=rowHeight+6
        end
        -- Move the existing unit-column headings, not the role tabs or main
        -- buttons. Reclaim the exact space once the preview is closed.
        if layoutEditor.previewRankHeight~=extra then
            layoutEditor.previewRankHeight=extra
            for _,section in pairs(layoutEditor.sections) do
                local scope=section.grid and section.grid.scope
                if scope then
                    scope:ClearAllPoints()
                    scope:SetPoint("TOPLEFT",header,"TOPLEFT",0,-(74+extra))
                end
            end
        end
    end
    layoutEditor.UpdatePreviewRank()
    combatGrid.editToggle = UI.primary(header, "Edit layout", 388, 5, 118, function()
        Options.SetLayoutPreview(editedBar)
    end)
    combatGrid.editToggle:SetHeight(26)
    function layoutEditor.SizeHeaderControls(wide)
        if layoutEditor.wideHeader==wide then return end
        layoutEditor.wideHeader=wide
        local actionWidth=wide and 130 or 118
        layoutEditor.live:ClearAllPoints()
        Place(layoutEditor.live,header,238,5,wide and 130 or 142,wide and 26 or 22)
        combatGrid.editToggle:ClearAllPoints()
        Place(combatGrid.editToggle,header,contentWidth-14-actionWidth,5,actionWidth,26)
        for index,role in ipairs({"offense","healing"}) do
            local tab=layoutEditor.tabs[role]
            tab:ClearAllPoints()
            local x=wide and ((contentWidth-268)/2+(index-1)*138) or 14+(index-1)*126
            Place(tab,header,x,wide and 40 or 38,wide and 130 or 122,wide and 26 or 29)
        end
    end
    UI.Tip(layoutEditor.live,"Live preview","Both frames remain visible and editable. Click either heading to select which preview frame can be dragged.")
    UI.Tip(combatGrid.editToggle,"Edit layout","Drag components or click one to open its settings. Done brings you back to this menu.")
    layoutEditor.reset = UI.quiet(position, "Reset layout position", 14, 34, 198, function()
        Dock:SetSituationalGroup(editedBar,"position",0,0)
    end)
    layoutEditor.reset:HookScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("Reset whole layout position")
        GameTooltip:AddLine("Resets the selected layout's group offset. Keeps its scale, individual offsets and visibility.",1,1,1,true)
        GameTooltip:Show()
    end)
    layoutEditor.reset:HookScript("OnLeave",function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    Label(position, "Follow centre dock", 14, 4, 144)
    layoutEditor.follow = Switch(position, 158, 3, function()
        Dock:SetSituationalGroup(editedBar,"follow",settings[editedBar.."FollowDock"]==false)
    end)
    Label(position, "Layout scale", 224, 4, 96)
    layoutEditor.setup=CreateFrame("Frame",nil,page)
    floatingEditor=CreateFrame("Frame",nil,layoutEditor.setup)
    floatingEditor:SetPoint("TOPLEFT",layoutEditor.setup,"TOPLEFT",0,0)
    floatingEditor:SetPoint("BOTTOMRIGHT",layoutEditor.setup,"BOTTOMRIGHT")

    -- Shared rules travel with the action bar inspector, independently of
    -- the enabled-only controls and the optional opacity rule editor.
    local section = CreateFrame("Frame", nil, floatingEditor)
    layoutEditor.visibility = section
    local details = CreateFrame("Frame", nil, section)
    visibilityControls = details
    Place(details, section, 0, 32, panelWidth, 1)
    details:Hide()
    local toggle = UI.disclosure(section, "Bar visibility", 14, 0, 408, function()
        details:SetShown(not details:IsShown())
        Options:Refresh(settings)
        if details:IsShown() then
            local side = layoutEditor.side
            local scroll = side and side.content == floatingEditor and side.scroll or pages.combat.scroll
            scroll:UpdateScrollChildRect()
            local bottom, edge = details:GetBottom(), scroll:GetBottom()
            if bottom and edge and bottom < edge then
                scroll:SetVerticalScroll(math.min(scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll() + edge - bottom + 6))
            end
        end
    end)
    layoutEditor.activationToggle = toggle
    toggle:SetHeight(26)
    visibilityHint = Label(toggle, "", 145, 3, 237, nil, "RIGHT")
    Label(details, "These settings apply to both action bars. Unit frames have separate visibility settings.", 14, 0, 408):SetHeight(38)
    floatingDisplayDropdown=FloatingDropdown(details,"Visibility mode",43,
        {"targets","always","rules","offense","healing"},function(value)return settings.floatingDisplay==value end,
        function(value)Dock:SetFloatingDisplay(value)end,floatingDisplayLabels,function(value)
            return value=="always" or value=="targets" or (value=="rules" and settings.offenseBarEnabled~=settings.healingBarEnabled)
                or Dock.Layout.RoleEnabled(settings,value)
        end,true)
    floatingDisplayDropdown:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Visibility mode")
        GameTooltip:AddLine("Automatic switches bars by target and combat. Always show both shows only enabled bars. Offensive only and Support only keep one bar visible.", 1, 1, 1, true)
        GameTooltip:AddLine("Opacity rules only requires exactly one enabled bar and uses its rules instead of target switching.", 1, .8, .4, true)
        GameTooltip:Show()
    end)
    floatingDisplayDropdown:HookScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    targetRules=CreateFrame("Frame",nil,details)
    Place(targetRules,details,0,75,panelWidth,266)
    layoutEditor.activation=FloatingDropdown(targetRules,"Enemy activation",0,{"follow","combat","enemy"},
        function(v)return settings.floatingActivation==v end,function(v)Dock:SetFloatingActivation(v)end,
        {follow="Follow Centre dock",combat="In combat only",enemy="Combat or living enemy"})
    targetDropdowns.enemy=FloatingDropdown(targetRules,"Enemy target",28,{"offense","healing","none"},
        function(v)return settings.floatingTargets.enemy==v end,function(v)Dock:SetFloatingTarget("enemy",v)end,nil,
        function(v)return v=="none" or Dock.Layout.RoleEnabled(settings,v)end,true)
    layoutEditor.activationHint=Label(targetRules,"",14,55,408)
    layoutEditor.activationHint:SetHeight(32)
    Divider(targetRules,91)
    targetDropdowns.friendly=FloatingDropdown(targetRules,"Friendly target",99,{"offense","healing","none"},
        function(v)return settings.floatingTargets.friendly==v end,function(v)Dock:SetFloatingTarget("friendly",v)end,nil,
        function(v)return v=="none" or Dock.Layout.RoleEnabled(settings,v)end,true)
    Label(targetRules,"Includes selecting yourself, even outside combat.",14,126,408):SetHeight(26)
    Divider(targetRules,155)
    layoutEditor.fallback=FloatingDropdown(targetRules,"No match in combat",163,{"none","offense","healing","last"},
        function(v)
            local c=settings.floatingCombat
            return v==(c.offense and (c.healing and "last" or "offense") or (c.healing and "healing" or "none"))
        end,function(v)Dock:SetFloatingCombat(v)end,
        {none="Hide both bars",offense="Show Offensive",healing="Show Support",last="Keep last active bar"})
    layoutEditor.fallbackHint=Label(targetRules,"",14,190,408)
    layoutEditor.fallbackHint:SetHeight(36)
    layoutEditor.crossRouteHint=Label(targetRules,"",14,228,408)
    layoutEditor.crossRouteHint:SetHeight(38)
    local toolbar = CreateFrame("Frame", nil, Dock.Canvas)
    layoutEditor.toolbar = toolbar
    toolbar:Hide()
    toolbar:SetFrameStrata("DIALOG")
    toolbar:SetSize(492, 117)
    toolbar:SetPoint("TOP", Dock.Canvas, "TOP", 0, -12)
    toolbar:SetMovable(true)
    toolbar:SetClampedToScreen(true)
    toolbar:EnableMouse(true)
    toolbar:RegisterForDrag("LeftButton")
    toolbar:SetScript("OnDragStart", function(self) self:StartMoving() end)
    toolbar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    toolbar:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
    UI.Surface(toolbar,"panel")
    toolbar.roles={}
    for i,role in ipairs({"offense","healing"}) do
        toolbar.roles[role]=layoutEditor.Tab(toolbar,floatingNames[role],12+(i-1)*112,7,108,function()
            EditFloatingBar(role)
        end)
    end
    toolbar.settings=UI.quiet(toolbar,"Minimise",246,7,145,function()
        layoutEditor.ToggleSettings()
    end)
    local tools=CreateFrame("Frame",nil,toolbar)
    toolbar.tools=tools
    tools:SetAllPoints(toolbar)
    Label(tools, "Click for settings or drag to move. Changes save as you edit.", 12, 62, 468)
    Label(tools, "Preview centre dock", 12, 87, 172)
    toolbar.rows = UI.Dropdown(tools)
    Place(toolbar.rows, toolbar, 186, 85, 294, 22)
    toolbar.rows:SetupMenu(function(_, menu)
        local names = {current="Current", top="One row", both="Two rows", none="Tucked"}
        for _, mode in ipairs({"current","top","both","none"}) do
            menu:CreateRadio(names[mode], function(v) return (Options.dockPreview or "current") == v end,
                function(v) Dock:SetDockPreview(v ~= "current" and v or nil) end, mode)
        end
    end)
    UI.primary(toolbar,"Done",405,7,76,layoutEditor.Done)
    layoutEditor.dragWhole = UI.grip(tools, "Drag whole layout", 12, 35, 195, function() end)
    Label(tools,"Layout scale",233,37,118)
    layoutEditor.dragWhole:RegisterForDrag("LeftButton")
    layoutEditor.dragWhole:SetScript("OnDragStart", function(self) Dock.SituationalFrames:StartLayoutDrag(self, true) end)
    layoutEditor.dragWhole:SetScript("OnDragStop", function() Dock.SituationalFrames:FinishLayoutDrag() end)
    layoutEditor.BuildLoot(floatingEditor)
    local function AdjustLayoutSize(step)
        local factor = Dock.Layout.SituationalTransform(settings, editedBar)
        Dock:SetSituationalGroup(editedBar, "scale", math.floor(factor * 100 + 0.5) + step)
    end
    layoutEditor.scale = UI.Counter(position, 322, 3, 100, AdjustLayoutSize)
    toolbar.scale = UI.Counter(tools, 355, 34, 125, AdjustLayoutSize)
    for _, role in ipairs({ "offense", "healing" }) do Options.BuildSituationalFrameSection(floatingEditor, role) end
    local bar = CreateFrame("Frame", nil, floatingEditor)
    layoutEditor.bar = bar
    Place(bar, floatingEditor, 0, layoutEditor.componentTop, panelWidth, 58)
    Label(bar, "Enable action bar", 14, 2, 170)
    layoutEditor.enableBar = Switch(bar, 200, 1, function()
        if ToggleRole(editedBar) and Options.layoutPreview then Options.SetLayoutPreview(Options.layoutPreview) end
    end)
    layoutEditor.enableHint = Label(bar, "", 268, 2, 154, nil, "RIGHT")
    Label(bar, "WoW action bar", 14, 32, 182)
    sourceDropdown = UI.Dropdown(bar)
    Place(sourceDropdown, bar, 200, 31, 222, 22)
    sourceDropdown:SetupMenu(FloatingSourceMenu)
    inactiveBarHint = Label(floatingEditor, "Choose a source now. Enable the bar to edit its buttons. Unit frames and loot rolls are still available.", 14, floatingControlsY, 408)
    inactiveBarHint:SetHeight(52)
    floatingControls = CreateFrame("Frame", nil, floatingEditor)
    floatingControls:SetPoint("TOPLEFT", floatingEditor, "TOPLEFT", 0, -floatingControlsY)
    floatingControls:SetPoint("BOTTOMRIGHT", floatingEditor, "BOTTOMRIGHT")
    combatGrid.groups={}
    local function group(id,title,expanded)
        local shell,body=MakeSection(floatingControls,nil,1)
        local toggle=UI.disclosure(shell,title,14,3,408,function()
            if id=="appearance" and body:IsShown() then CloseOpacityRules() end
            body:SetShown(not body:IsShown())
            Options:Refresh(settings)
        end)
        toggle:SetHeight(28)
        local caption=Label(toggle,"",186,4,196,nil,"RIGHT")
        caption:SetWordWrap(false)
        combatGrid.groups[id]={shell=shell,body=body,toggle=toggle,caption=caption}
        if expanded then body:Show() end
        return body
    end
    gridPage=group("buttons","Button layout",true)
    group("spacing","Row & column spacing")
    group("nudge","Individual button offsets")
    local offsets=group("position","Bar position")
    local appearance=group("appearance","Appearance")
    AddAppearanceRow(appearance,groups.combat,4,"Opacity")
    floatingLayout=AfterAppearance(appearance,"combat")
    Label(floatingLayout, "Bar background", 14, 65, 220)
    combatBackground = Switch(floatingLayout, 364, 64, function()
        Dock:ToggleCombatBackground(editedBar)
    end)
    floatingOpacityHint = Label(floatingLayout, "", 14, 90, 408)
    floatingOpacityHint:SetHeight(34)
    Label(offsets,"Moves only this bar within the layout.",14,0,408)
    Label(offsets, "Vertical", 14, 28, 86)
    Label(offsets, "Horizontal", 224, 28, 90)
    verticalOffset = UI.Counter(offsets, 102, 27, 110, function(step)
        Dock:AdjustOffset(step, "y", editedBar)
    end)
    horizontalOffset = UI.Counter(offsets, 322, 27, 100, function(step)
        Dock:AdjustOffset(step, "x", editedBar)
    end)
    layoutEditor.resetBar = UI.quiet(offsets, "Reset bar position", 14, 57, 198, function()
        Dock:ResetSituationalBarPosition(editedBar)
    end)
    return 510 -- RefreshCombatGrid computes the active component height.
end

local function AddDockedBar(parent, definition)
    local key=definition.key
    local dockedPage=CreateFrame("Frame",nil,parent)
    Place(dockedPage,parent,0,202,panelWidth,188)
    Label(dockedPage,definition.label,14,0,215,"GameFontNormal")
    Label(dockedPage,"Action bar source",14,29,170)
    local assignment=UI.Dropdown(dockedPage)
    Place(assignment,dockedPage,204,28,218,22)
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
    Label(dockedPage,"Number of buttons",14,61,174)
    Label(dockedPage,"Button size",14,93,174)
    Label(dockedPage,"Button spacing",14,125,174)
    Label(dockedPage,"Hide empty buttons",14,157,174)
    local hideEmpty=Switch(dockedPage,364,156,function()Dock:ToggleDockedBarEmpty(key)end)
    dockedRows[key] = {
        assignment = assignment,
        assignmentMenu = AssignmentMenu,
        hideEmpty = hideEmpty,
        count = UI.Counter(dockedPage, 288, 60, 134, function(step) Dock:AdjustDockedBar(key, "count", step) end),
        size = UI.Counter(dockedPage, 288, 92, 134, function(step) Dock:AdjustDockedBar(key, "size", step) end),
        padding = UI.Counter(dockedPage, 288, 124, 134, function(step) Dock:AdjustDockedBar(key, "padding", step) end),
    }
    return dockedPage
end

local function BuildDockedSection(page)
    local cards={}
    UI.Heading(page,"Select a docked bar",14,41,408)
    local function choose(key)
        for id,card in pairs(cards) do
            card.button.selection:SetShown(id==key)
            card.body:SetShown(id==key)
            card.mark:SetShown(id==key)
        end
    end
    local order={topLeft=0,topRight=1,bottomLeft=2,bottomRight=3}
    for _,definition in ipairs(Dock.Layout.DockedBars) do
        local key=definition.key
        local idx=order[key]
        local button=UI.quiet(page,"",14+208*(idx%2),68+66*math.floor(idx/2),200,function()choose(key)end)
        button:SetHeight(60)
        Label(button,definition.label,9,5,84,"GameFontNormalSmall")
        local card={button=button,body=AddDockedBar(page,definition),slots={}}
        cards[key]=card
        card.name=Label(button,"",93,5,97,nil,"RIGHT")
        card.mark=button:CreateTexture(nil,"ARTWORK")
        Place(card.mark,button,1,1,2,58)
        card.mark:SetColorTexture(.94,.70,.42)
        for i=1,12 do
            local slot=button:CreateTexture(nil,"ARTWORK")
            Place(slot,button,10+(i-1)*15,33,12,12)
            slot:SetColorTexture(.74,.53,.37,.78)
            card.slots[i]=slot
        end
    end
    choose("bottomLeft")
    Label(page,"Choosing a bar already on the dock swaps the two positions.",14,387,408)
    local rowsToggle,section=MakeSection(page,nil,1)
    local rows=UI.disclosure(rowsToggle,"Row visibility & hover",14,3,408,function()
        section:SetShown(not section:IsShown())
        Options:Refresh(settings)
    end)
    rows:SetHeight(26)
    local baseHeight = 238
    UI.link(section, "Bar assignments", 255, 5, 167, function() SetPage("assign") end)
    local gapToggle,details=MakeSection(page,nil,78)
    local gaps=UI.disclosure(gapToggle,"Centre spacing & macro names",14,3,408,function()
        details:SetShown(not details:IsShown())
        Options:Refresh(settings)
    end)
    gaps:SetHeight(26)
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
    local y=40
    Divider(details, y)
    Label(details, "Show macro names", 14, y+10, 180)
    local macroNames = UI.Switch(details)
    Place(macroNames, details, 364, y+6, 52, 26)
    macroNames:SetScript("OnClick", function()
        Dock:SetHideMacroNames(settings.hideMacroNames ~= true)
    end)
    refreshDockedSection = function()
        refreshRows()
        local hoverRows = settings.centerHoverRows
        local showTiming = hoverRows ~= "off" and
            (settings.centerRows == "both" or hoverRows == "both" or hoverRows == settings.centerRows)
        timing:SetShown(showTiming)
        local editable = Dock:CanEditFloatingOpacity()
        macroNames:SetEnabled(editable)
        UI.SetSwitch(macroNames, settings.hideMacroNames ~= true)
        for index, field in ipairs(Dock.CombatRows.HoverTimings) do
            local seconds = settings.centerHoverTiming[field.key]
            UI.SetCounter(timers[index], seconds, 0, field.max, field.key == "hold" and 1 or 0.25, " s", editable, field.step)
        end
        for key,card in pairs(cards) do
            local bar=Dock.Layout.GetDockedBar(settings,key)
            card.name:SetText("Action Bar "..bar.bar)
            for i,slot in ipairs(card.slots) do slot:SetShown(i<=bar.count) end
        end
        local contentY=baseHeight+(showTiming and timingHeight or 0)
        section:SetHeight(contentY)
        rows:SetExpanded(section:IsShown())
        gaps:SetExpanded(details:IsShown())
        local h=34+(section:IsShown() and contentY or 0)
        rowsToggle:ClearAllPoints()
        Place(rowsToggle,page,0,419,panelWidth,h)
        gapToggle:ClearAllPoints()
        local g=34+(details:IsShown() and 80 or 0)
        Place(gapToggle,page,0,419+h,panelWidth,g)
        pages.docked.height=419+h+g+8
        local bottom=settings.centerVisibilityMode=="unified" and 375 or 520
        pages.center.height=bottom+(UI.classHeight or 0)
        if UI.classExtras then
            UI.classExtras:ClearAllPoints()
            local extra=activePage=="center" and ruleEditor and ruleEditor.height or 0
            Place(UI.classExtras,pages.center.frame,0,bottom+extra,panelWidth,math.max(1,UI.classHeight))
        end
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
        UI.SetCounter(combatGrid.nudge[axis], value, -Dock.Layout.EditRange.buttonNudge, Dock.Layout.EditRange.buttonNudge, 5, "signed")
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
    local function gridNumber(label,y,field)
        Label(gridPage,label,14,y+1,185)
        return UI.Counter(gridPage,288,y,134,function(step)Dock:AdjustCombatGrid(field,step,editedBar)end)
    end
    combatGrid.count=gridNumber("Base buttons",3,"count")
    combatGrid.rows=gridNumber("Rows",34,"rows")
    combatGrid.columns=gridNumber("Columns",65,"columns")
    Label(gridPage,"Button size",14,97,185)
    combatGrid.size=UI.Counter(gridPage,288,96,134,function(step)Dock:AdjustCombatSize(step,editedBar)end)
    Label(gridPage,"Hide empty slots",14,128,185)
    combatGrid.hideEmpty=Switch(gridPage,364,127,function()Dock:ToggleCombatEmpty(editedBar)end)
    combatGrid.extraLabel=Label(gridPage,"Extra buttons",14,159,185)
    combatGrid.extra=UI.Counter(gridPage,288,158,134,function(step)Dock:AdjustCombatExtension(step,editedBar)end)
    combatGrid.edgeLabel=Label(gridPage,"Place extra buttons",14,190,185)
    combatGrid.edge = UI.Dropdown(gridPage)
    Place(combatGrid.edge, gridPage, 288, 189, 134, 22)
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
    local gaps = combatGrid.groups.spacing.body
    Label(gaps, "Set row and column gaps, including extra slots.", 14, 20, 408)
    AddCombatGapColumn(gaps, "column", 14, "Column gaps")
    AddCombatGapColumn(gaps, "row", 224, "Row gaps")
    combatGrid.noColumns = Label(gaps, "Single column", 14, gapRowsY, 190)
    combatGrid.noRows = Label(gaps, "Single row", 224, gapRowsY, 190)

    local nudge = combatGrid.groups.nudge.body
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
    local buttonSelect = UI.Dropdown(nudge)
    combatGrid.buttonSelect = buttonSelect
    Place(buttonSelect, nudge, 14, 31, 144, 22)
end

local function SetComponentHeight(height)
    local section = layoutEditor.visibility
    local barView = layoutEditor.view == "bar"
    section:SetShown(barView)
    local mainBar=barView and not Options.layoutPreview
    layoutEditor.positionToggle:SetShown(mainBar)
    if not mainBar then
        if layoutEditor.position:IsShown() then
            layoutEditor.reopenPosition=true
            layoutEditor.position:Hide()
        end
    else
        if layoutEditor.reopenPosition then
            layoutEditor.position:Show()
            layoutEditor.reopenPosition=nil
        end
        local y=height+ruleEditor.height+floatingEditorOffset
        local toggle=layoutEditor.positionToggle
        toggle:ClearAllPoints()
        Place(toggle,layoutEditor.roleHeader,14,y+3,408,27)
        toggle:SetExpanded(layoutEditor.position:IsShown())
        layoutEditor.position:ClearAllPoints()
        Place(layoutEditor.position,layoutEditor.roleHeader,0,y+35,panelWidth,64)
        height=height+35+(layoutEditor.position:IsShown() and 64 or 0)
    end
    if barView then
        local sectionHeight = 34 + (visibilityControls:IsShown() and visibilityControls:GetHeight() or 0)
        section:ClearAllPoints()
        Place(section, floatingEditor, 0, height + ruleEditor.height, panelWidth, sectionHeight)
        height = height + sectionHeight
    end
    layoutEditor.componentHeight = height
    local bottom = floatingEditorOffset + height
    pages.combat.height = bottom + 10
end

local function RefreshCombatGrid()
    if layoutEditor.view == "loot" then
        SetComponentHeight(layoutEditor.componentTop + 410)
        return
    end
    if not floatingControls:IsShown() then
        local section = layoutEditor.sections[editedBar]
        local height = section.frame:IsShown() and layoutEditor.componentTop + section.height or floatingControlsY + 60
        SetComponentHeight(height)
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
    local issue = total < count + extra and Dock:GetFloatingStorageIssue()
    combatGrid.storageIssue:SetText(issue or "")
    combatGrid.storageIssue:SetHeight(36)
    local gapsHeight = gapRowsY + math.max(1, gapRows - 1, gapColumns - 1) * gridGapStep
    local size, sizeLimits = profile.combatSize, Dock.Layout.DockedBarLimits.size
    UI.SetCounter(combatGrid.size, size, sizeLimits[1], sizeLimits[2], 5, "%")
    UI.SetSwitch(combatGrid.hideEmpty, profile.combatHideEmpty == true)
    combatGrid.noColumns:SetShown(gapColumns == 1)
    combatGrid.noRows:SetShown(gapRows == 1)
    local function RefreshGaps(axis, total, base, values, actual, reverse)
        for index, gap in ipairs(combatGrid.gaps[axis]) do
            gap.frame:SetShown(index < total)
            if index < total then
                if reverse and index >= base then
                    gap.label:SetText(index == base and "Before first"
                        or ("After extra %d"):format(index - base))
                else
                    gap.label:SetText(("After %d"):format(index))
                end
                local explicit = values and values[index]
                local requested = explicit or (grid and grid.requestedGap) or (currentLayout and currentLayout.gap) or 0
                local applied = actual and actual[index]
                local note = applied and ("Actual gap " .. FormatUnits(applied))
                UI.SetCounter(gap.counter, requested, 0, Dock.Layout.EditRange.gridGap, 5, "", true, 1, "gap", note, not explicit)
            end
        end
    end
    RefreshGaps("column", gapColumns, columns, profile.combatColumnGaps, grid and grid.columnGaps, edge == "left")
    RefreshGaps("row", gapRows, rows, profile.combatRowGaps, grid and grid.rowGaps, edge == "bottom")
    combatGrid.button = math.min(combatGrid.button, total)
    combatGrid.nudgeHint:SetText(extra > 0 and "Extra slots are blue."
        or "Left to right, bottom row first.")
    combatGrid.buttonSelect:SetDefaultText("Button " .. combatGrid.button)
    if total ~= combatGrid.menuCount then
        combatGrid.menuCount = total
        combatGrid.buttonSelect:SetupMenu(CombatButtonMenu)
    end
    combatGrid.buttonSelect:Update()
    RefreshButtonOffsets()
    RefreshCombatPreview(grid)
    local y=2
    local function arrange(id,height,summary)
        local group=combatGrid.groups[id]
        local expanded=group.body:IsShown()
        group.toggle:SetExpanded(expanded)
        group.caption:SetText(summary)
        group.body:SetHeight(height)
        local h=34+(expanded and height+5 or 0)
        group.shell:ClearAllPoints()
        Place(group.shell,floatingControls,0,y,panelWidth,h)
        y=y+h
    end
    arrange("buttons",gridGapsY+(issue and 39 or 0),("%d buttons  /  %d%%"):format(total,profile.combatSize))
    arrange("spacing",gapsHeight,("%d rows  /  %d columns"):format(gapRows,gapColumns))
    arrange("nudge",86,"Button "..combatGrid.button)
    arrange("position",86,("X %s   Y %s"):format(profile.combatXOffset or 0,profile.combatOffset or 0))
    -- Opacity rules add their own height to the scroll area and switching section.
    arrange("appearance",128,settings.appearance[ResolveAppearanceKey("combat")].base.."% opacity")
    SetComponentHeight(floatingControlsY+y)
end

local function CreatePageScroll(side)
    local scroll = CreateFrame("ScrollFrame", nil, side or panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", side or panel, "TOPLEFT", side and 0 or sidebarWidth + (contentWidth-panelWidth)/2, side and -40 or -pageOffset)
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
        content:SetPoint("TOPLEFT", layoutEditor.setup, "TOPLEFT", 0, 0)
        content:SetPoint("BOTTOMRIGHT", layoutEditor.setup, "BOTTOMRIGHT")
        layoutEditor.view = side.previousView
    else
        content:SetParent(pages.timers.frame)
        Place(content, pages.timers.frame, 0, 46, panelWidth, pages.timers.height - 46)
    end
end

function layoutEditor.FitInspector()
    local side = layoutEditor.side
    if not side or not side.content then return end
    local height = side.content == floatingEditor and layoutEditor.componentHeight + ruleEditor.height - layoutEditor.inspectorCrop
        or pages.timers.height - 46
    local bottomMargin=side.belowToolbar and (side.belowToolbar+58) or 110
    local visible = math.max(1,math.min(height, Dock.Canvas:GetHeight() - bottomMargin, 600))
    local width=side.content==floatingEditor and layoutEditor.view=="units" and contentWidth or panelWidth
    side:SetScale((panelWidth+scrollGutter)/(width+scrollGutter))
    side:SetSize(width + scrollGutter, visible + 48)
    side.scroll:SetSize(width, visible)
    side.body:SetSize(width,height)
    side.hideSettings:ClearAllPoints()
    Place(side.hideSettings,side,width-113,8,130,22)
    side.rule:ClearAllPoints()
    Place(side.rule,side,14,35,width-28,1)
    side.scroll:SetVerticalScroll(math.min(side.scroll:GetVerticalScroll(), math.max(0, height - visible)))
end

function layoutEditor.NewInspector()
    local side = CreateFrame("Frame", nil, Dock.Canvas)
    side:Hide()
    -- Keep the settings above all layout-preview artwork. The toolbar is
    -- raised over our inspector separately, without using modal/menu strata.
    side:SetFrameStrata("DIALOG")
    side:SetClampedToScreen(true)
    side:SetMovable(true)
    side:EnableMouse(true)
    side:RegisterForDrag("LeftButton")
    side:SetScript("OnDragStart", function(self) self:StartMoving() end)
    side:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    side:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
    UI.Surface(side,"panel")
    side.title = Label(side, "", 14, 9, 290, "GameFontNormal")
    side.hideSettings=UI.quiet(side,"Minimise",panelWidth-113,8,130,layoutEditor.ToggleSettings)
    side.rule=side:CreateTexture(nil,"ARTWORK")
    Dock.Theme.Color(side.rule,"SetColorTexture","accent",0.71,0.47,0.24,0.48)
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
        layoutEditor.OpenInspector(view,key,frame)
    end)
end

-- The toolbar and inspector are siblings on DIALOG. Include the full owned
-- inspector tree, including hidden disclosures, so Done and Minimise cannot
-- be covered by its nested controls when a panel is dragged. Do this only
-- on open/restore, not on every settings refresh or drag update.
function layoutEditor.RaiseToolbar()
    local side,toolbar=layoutEditor.side,layoutEditor.toolbar
    local level=side:GetFrameLevel()
    local function include(frame)
        level=math.max(level,frame:GetFrameLevel())
        for _,child in ipairs({frame:GetChildren()}) do include(child) end
    end
    include(side)
    -- Small headroom for an expanded disclosure or newly created child.
    if toolbar:GetFrameLevel()<level+8 then toolbar:SetFrameLevel(level+8) end
end

function layoutEditor.ShowSettings(show)
    local toolbar=layoutEditor.toolbar
    if show then layoutEditor.RaiseToolbar() end
    layoutEditor.side:SetShown(show)
    toolbar.tools:SetShown(show)
    toolbar:SetHeight(show and 117 or 36)
    toolbar.settings:SetText(show and "Minimise" or "Show settings")
end

function layoutEditor.ToggleSettings()
    local side=layoutEditor.side
    if Options.layoutPreview and side and side.content then
        layoutEditor.ShowSettings(not side:IsShown())
    end
end

function layoutEditor.OpenInspector(view,key,frame)
    local session=layoutEditor.session
    if not session or not Dock:CanEditFloatingOpacity() then return end
    local side=layoutEditor.side or layoutEditor.NewInspector()
    layoutEditor.side=side
    if side.content then
        session.offsets[session.viewing]=side.scroll:GetVerticalScroll()
        layoutEditor.CloseInspector()
    end
    local timer=view=="timer"
    local content=timer and layoutEditor.timers or floatingEditor
    session.viewing,session.key=view,key
    side.previousView,side.content=layoutEditor.view,content
    if timer then
        layoutEditor.SelectTimer(key)
        side.title:SetText("Cooldowns & timers")
    else
        layoutEditor.view=view
        if view=="units" and key then layoutEditor.sections[editedBar].selectFrame(key) end
        side.title:SetText(view=="units" and "Unit frames" or view=="loot" and "Loot notifications" or "Action bar")
    end
    Dock.TimerVisibility:SetSelectedPreview(timer and key or nil)
    content:ClearAllPoints()
    content:SetParent(side.body)
    content:SetPoint("TOPLEFT",side.body,"TOPLEFT",0,timer and 0 or layoutEditor.inspectorCrop)
    content:SetPoint("BOTTOMRIGHT",side.body,"BOTTOMRIGHT")
    if not side.placed then
        local x=frame and frame:GetCenter()
        local edge=x and x*frame:GetEffectiveScale()<Dock.Canvas:GetWidth()*Dock.Canvas:GetEffectiveScale()/2
            and "RIGHT" or "LEFT"
        local canvas=Dock.Canvas
        local toolbar=layoutEditor.toolbar
        if canvas:GetWidth()<toolbar:GetWidth()+2*(panelWidth+scrollGutter+20) then
            -- On narrow screens start below, not on top of, the editor controls.
            local bottom=toolbar:GetBottom()
            local top=canvas:GetTop()
            local offset=top and bottom and top-bottom+8 or 55+toolbar:GetHeight()+8
            if offset<8 or offset>canvas:GetHeight()*.55 then offset=55+toolbar:GetHeight()+8 end
            side.belowToolbar=offset
            local corner="TOP"..edge
            side:SetPoint(corner,canvas,corner,edge=="LEFT" and 12 or -12,-offset)
        else
            side:SetPoint(edge,canvas,edge,edge=="LEFT" and 12 or -12,0)
        end
        side.placed=true
    end
    layoutEditor.ShowSettings(true)
    Options:Refresh(settings)
    side.scroll:UpdateScrollChildRect()
    local offset=session.offsets[view] or 0
    if view=="units" and key then
        local block=layoutEditor.sections[editedBar].grid.position
        offset=layoutEditor.componentTop-layoutEditor.inspectorCrop+block.y
    end
    side.scroll:SetVerticalScroll(math.min(offset,side.scroll:GetVerticalScrollRange()))
end

local function Build()
    local _, class = UnitClass("player")
    local hasPet = class == "HUNTER" or class == "WARLOCK"
    panel = CreateFrame("Frame", nil, Dock.Canvas)
    panel:Hide()
    panel:SetFrameStrata("DIALOG")
    UI.Surface(panel,"panel")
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
    horizontal:SetColorTexture(.56,.37,.29,.64)
    local vertical = panel:CreateTexture(nil, "ARTWORK")
    vertical:SetPoint("TOPLEFT", panel, "TOPLEFT", sidebarWidth, -pageOffset)
    vertical:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", sidebarWidth, 12)
    vertical:SetWidth(1)
    vertical:SetColorTexture(.56,.37,.29,.64)
    local shade=panel:CreateTexture(nil,"BACKGROUND",nil,-5)
    shade:SetPoint("TOPLEFT",panel,"TOPLEFT",2,-39)
    shade:SetPoint("BOTTOMRIGHT",panel,"BOTTOMLEFT",sidebarWidth,-2)
    shade:SetColorTexture(.04,.03,.04,.32)

    local y = pageOffset
    for _, section in ipairs(sections) do
        UI.Heading(panel, section[1], 16, y, sidebarWidth - 28)
        y = y + 22
        for i = 2, #section do
            local key, title = unpack(section[i])
            local tab = UI.navigation(panel, title, 12, y, sidebarWidth - 22, function() SetPage(key) end)
            if UI.pageTips[key] then UI.Tip(tab,title,UI.pageTips[key]) end
            local marker = tab:CreateTexture(nil, "OVERLAY")
            marker:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -3)
            marker:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 2, 3)
            marker:SetWidth(3)
            Dock.Theme.Color(marker, "SetColorTexture", "highlight", 0.95, 0.80, 0.48, 1)
            local scroll, frame
            if key ~= "units" and key ~= "loot" then
                scroll, frame = CreatePageScroll()
                if key~="combat" and key~="nameplates" then Label(frame, title, 14, 7, key=="timers" and 260 or panelWidth-28, "GameFontNormalLarge") end
                -- Chat's first section already draws the line under its page title.
                if key ~= "chat" and key~="combat" and key~="nameplates" then Divider(frame, 34) end
            end
            local sectionPage = { scroll = scroll, frame = frame, marker = marker, tab = tab }
            if key=="combat" then
                sectionPage.headerHeight=72
                local header=CreateFrame("Frame",nil,panel)
                sectionPage.header=header
                Place(header,panel,sidebarWidth,pageOffset,contentWidth,sectionPage.headerHeight)
                sectionPage.title=Label(header,title,14,7,220,"GameFontNormalLarge")
                Divider(header,70,contentWidth)
            elseif key=="nameplates" then
                local header=CreateFrame("Frame",nil,panel)
                sectionPage.header,sectionPage.headerHeight=header,385
                Place(header,panel,sidebarWidth+(contentWidth-panelWidth)/2,pageOffset,panelWidth,385)
                Label(header,title,14,7,250,"GameFontNormalLarge")
                Divider(header,34)
                header:Hide()
            end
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
            y = y + 24
        end
        y = y + 4
    end

    local groups = {}
    for _, group in ipairs(Dock.Appearance.Groups) do groups[group.key] = group end
    refreshAssignments = BuildAssignments(pages.assign.frame)
    refreshQuick = BuildQuickPage(pages.quick.frame)
    Options.BuildFonts(pages.appearance.frame)
    Options.BuildNameplates(pages.nameplates.frame,pages.nameplates.header)
    pages.immersive.height = BuildImmersivePage(pages.immersive.frame)
    BuildCenterPage(pages.center.frame, groups)
    BuildDockedSection(pages.docked.frame)
    pages.party.height = BuildPartyPage(pages.party.frame)
    do
        local details = pages.party.frame
        Divider(details, pages.party.height)
        local carrierRow=CreateFrame("Frame",nil,details)
        Place(carrierRow,details,0,pages.party.height+10,panelWidth,70)
        Label(carrierRow,"Battleground flag carriers",14,1,180)
        local mover=Dock.FlagCarriers
        local carrier=UI.Counter(carrierRow,200,0,120,function(step)
            Dock:SetFlagCarrierOffset(mover:GetOffset(settings)+step)
        end)
        local carrierReset=UI.quiet(carrierRow,"Default",335,0,87,function()Dock:SetFlagCarrierOffset(0)end)
        local carrierHint=Label(carrierRow,"",14,31,408)
        carrierHint:SetHeight(36)
        pages.party.height = pages.party.height + 88
        UI.RefreshFlagCarriers = function()
            local editable=Dock:CanEditFloatingOpacity()
            local x=mover:GetOffset(settings)
            UI.SetCounter(carrier,x,mover.Range[1],mover.Range[2],10,"signed",editable)
            carrierReset:SetEnabled(editable and x~=0)
            carrierHint:SetText(mover:Hint())
        end
    end
    UI.classExtras=CreateFrame("Frame",nil,pages.center.frame)
    UI.classHeight=0
    if hasPet then
        local pets=CreateFrame("Frame",nil,UI.classExtras)
        Place(pets,UI.classExtras,0,0,panelWidth,440)
        UI.classHeight=Options:BuildPetControls(pets)
        pets:SetHeight(UI.classHeight)
    end
    UI.classHeight=Options:BuildClassIndicators(UI.classExtras,UI.classHeight)
    local timers = CreateFrame("Frame", nil, pages.timers.frame)
    Place(timers, pages.timers.frame, 0, 46, panelWidth, 1)
    pages.timers.height = 46 + BuildTimerControls(timers)
    timers:SetHeight(pages.timers.height - 46)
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
        UI.SetSwitch(button, Dock.WindowSkins:Wanted(key))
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
        if Dock.SituationalFrames:InLayoutPreview(settings, entry, role) then return true end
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
    local switching=settings.floatingDisplay=="targets"
    local editingActive=Dock.Layout.RoleEnabled(settings,editedBar)
    UI.SetSwitch(layoutEditor.enableBar,editingActive)
    local live=Dock.Bars:IsCombatVisible(editedBar)
    layoutEditor.enableHint:SetText(not editingActive and "" or Options.layoutPreview == editedBar and "Preview"
        or not Dock.Bars:GetCombatContainer(editedBar) and "Unavailable"
        or live and "Visible" or "Hidden")
    if lastOffensiveEnabled~=settings.offenseBarEnabled or lastSupportEnabled~=settings.healingBarEnabled then
        floatingDisplayDropdown:SetupMenu(floatingDisplayDropdown.populateChoices)
        for _,menu in pairs(targetDropdowns)do menu:SetupMenu(menu.populateChoices)end
        lastOffensiveEnabled,lastSupportEnabled=settings.offenseBarEnabled,settings.healingBarEnabled
    end
    local targets=settings.floatingTargets
    local c=settings.floatingCombat
    visibilityHint:SetText("Both layouts  /  "..(floatingDisplayLabels[settings.floatingDisplay] or "Automatic"))
    layoutEditor.activationToggle:SetExpanded(visibilityControls:IsShown())
    targetRules:SetShown(switching)
    local cross=switching and (targets.enemy=="healing" or targets.friendly=="offense")
    local detailsHeight=75+(switching and (cross and 266 or 226) or 0)
    visibilityControls:SetHeight(detailsHeight)
    if switching then
        layoutEditor.activation:Update()
        layoutEditor.fallback:Update()
        layoutEditor.activationHint:SetText(settings.floatingActivation=="follow"
            and (settings.centerBattleOnEnemy and "Centre dock activates in combat or with a living enemy."
                or "Centre dock activates in combat only.")
            or "This setting is independent of Centre dock.")
        local offensive,support=settings.offenseBarEnabled and c.offense,settings.healingBarEnabled and c.healing
        layoutEditor.fallbackHint:SetText((c.offense or c.healing) and not(offensive or support)
            and "The chosen fallback bars are off. No action bar appears."
            or offensive and support and "Keep the last bar shown in the fight; start with Offensive."
            or offensive and "Show Offensive until a matching target or combat ends."
            or support and "Show Support until a matching target or combat ends."
            or "Neither bar appears without a matching target.")
        layoutEditor.crossRouteHint:SetShown(not not cross)
        layoutEditor.crossRouteHint:SetText(cross and "Cross-routing only changes bars. Linked Enemy/Friendly frames still follow Offensive/Support." or "")
    end
    local setupY = -layoutEditor.inspectorCrop
    if setupY~=floatingEditorOffset then
        layoutEditor.setup:ClearAllPoints()
        layoutEditor.setup:SetPoint("TOPLEFT",layoutEditor.roleHeader,"TOPLEFT",0,-setupY)
        layoutEditor.setup:SetPoint("BOTTOMRIGHT",layoutEditor.roleHeader,"BOTTOMRIGHT")
        floatingEditorOffset=setupY
    end
    local editing = Options.layoutPreview
    local units=layoutEditor.view=="units"
    layoutEditor.live:SetShown(units)
    layoutEditor.live:SetEnabled(Dock:CanEditFloatingOpacity())
    local livePreview=Options.framePreviewPair==layoutEditor.sections[editedBar]
    layoutEditor.live.selection:SetShown(livePreview)
    layoutEditor.live:SetText(livePreview and "End preview" or "Preview frames")
    layoutEditor.UpdatePreviewRank()
    combatGrid.editToggle.selection:SetShown(not not editing)
    local hasPreview = editing or layoutEditor.CanPreview(editedBar)
    combatGrid.editToggle:SetText(hasPreview and "Edit layout" or "Nothing to arrange")
    combatGrid.editToggle:SetEnabled(not not hasPreview and Dock:CanEditFloatingOpacity())
    local barView = layoutEditor.view == "bar"
    layoutEditor.loot:SetShown(layoutEditor.view == "loot")
    if layoutEditor.view == "loot" then layoutEditor.RefreshLoot() end
    Dock.LootRolls:RefreshPreview()
    for role, tab in pairs(layoutEditor.tabs) do
        local editTab=layoutEditor.toolbar.roles[role]
        editTab.indicator:SetShown(role==editedBar)
        editTab:SetEnabled(not editing or role==editedBar or layoutEditor.CanPreview(role))
        tab.indicator:SetShown(role == editedBar)
        tab.selection:Hide()
    end
    layoutEditor.bar:SetShown(barView)
    sourceDropdown:SetShown(barView)
    floatingControls:SetShown(editingActive and barView)
    inactiveBarHint:SetShown(barView and not editingActive)
    for _, role in ipairs({"offense", "healing"}) do
        local section = layoutEditor.sections[role]
        section.frame:SetShown(role == editedBar and layoutEditor.view == "units")
        section.grid.scope:SetShown(section.frame:IsShown())
        if section.frame:IsShown() then section.refresh() end
    end
    local factor = Dock.Layout.SituationalTransform(settings, editedBar)
    local size, editable = math.floor(factor * 100 + 0.5), Dock:CanEditFloatingOpacity()
    layoutEditor.reset:SetEnabled(editable)
    layoutEditor.follow:SetEnabled(editable)
    layoutEditor.enableBar:SetEnabled(editable)
    sourceDropdown:SetEnabled(editable)
    UI.SetSwitch(layoutEditor.follow, settings[editedBar .. "FollowDock"] ~= false)
    if editing then layoutEditor.toolbar.rows:Update() end
    UI.SetCounter(layoutEditor.scale, size, Dock.Layout.EditRange.groupMin, Dock.Layout.EditRange.groupMax, 5, "%", editable)
    if editing then UI.SetCounter(layoutEditor.toolbar.scale, size, Dock.Layout.EditRange.groupMin, Dock.Layout.EditRange.groupMax, 5, "%", editable) end
    floatingOpacityHint:SetText(editing and "The preview shows this bar at full opacity." or FloatingPreview() and "Always show bypasses opacity rules."
        or "An opacity of 0% hides the bar and releases its keybindings.")
    floatingDisplayDropdown:Update()
    floatingDisplayDropdown:SetEnabled(editable)
    layoutEditor.activation:SetEnabled(editable)
    layoutEditor.fallback:SetEnabled(editable)
    if switching then
        for _, dropdown in pairs(targetDropdowns) do
            dropdown:Update()
            dropdown:SetEnabled(editable)
        end
    end
    if activePage=="combat" then layoutEditor.RefreshSidebarSelection() end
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
    UI.SetSwitch(keepMessagesVisible, keep == true)
    keepMessagesVisible:SetEnabled(keep ~= nil)
    UI.SetSwitch(compactChannelLabels, chat:CompactChannelLabelsEnabled())
    UI.SetSwitch(chatNativeFormat.fullLabels, chat:FullChatShortLabelsEnabled())
    local canFormat = native and Dock.ChatFormat:SupportsSenderFormatting()
    UI.SetSwitch(playerLevels, canFormat and chat:PlayerLevelsEnabled())
    playerLevels:SetEnabled(not not canFormat)
    UI.SetSwitch(classColours, canFormat and chat:ClassColoursEnabled())
    classColours:SetEnabled(not not canFormat)

    local profile = settings.appearance.chat
    for condition, controls in pairs(chatConditions) do
        local rule = FindRule(profile, condition)
        local saved = condition == "hover" and (profile.hoverOpacity or 100) or (profile.wakeOpacity or 100)
        local opacity = rule and rule.opacity or saved
        UI.SetSwitch(controls.toggle, rule ~= nil)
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
    if self.RefreshNameplates and activePage=="nameplates" then self.RefreshNameplates() end
    if self.RefreshPetControls then self.RefreshPetControls() end
    if self.RefreshClassIndicators then self.RefreshClassIndicators() end
    for key, section in pairs(pages) do
        if section.toggle then
            local on = Dock.Layout.Managed(settings, key)
            if not on and key == activePage then CloseOpacityRules() end
            section.body:SetShown(on)
            if key == "tooltips" then section.offHint:SetText(TooltipPlacementWarning() or "WoW controls tooltips.") end
            section.offHint:SetShown(not on)
            UI.SetSwitch(section.toggle, on)
        end
    end
    RefreshFloatingPage()
    refreshQuick()
    refreshImmersive()
    RefreshSourceMenus()
    local unified = settings.centerVisibilityMode == "unified"
    self:RefreshTheme()
    local opacity = Dock.Tooltip:GetOpacity()
    UI.SetCounter(tooltipOpacity, opacity, 0, 100, 10, "%")
    centerMode:Update()
    if self.RefreshDockTextControls then self.RefreshDockTextControls() end
    classControlsMode:Update()
    classControlsMode:SetEnabled(Dock:CanEditFloatingOpacity())
    UI.SetSwitch(partyCompassToggle, settings.partyCompassEnabled ~= false)
    local compass = Dock.PartyCompass
    for key, control in pairs(partyControls) do UI.SetSwitch(control, settings[key] ~= false) end
    UI.SetSwitch(partyArrowColours, compass:GetClassColours())
    local letters, badgeSize = compass:GetNameLetters(), compass:GetSizePercent()
    UI.SetCounter(partyNameLength, letters, 0, 8, 1, "", true, 1, "letters")
    UI.SetCounter(partyBadgeSize, badgeSize, compass.SizeRange[1], compass.SizeRange[2], 5, "%")
    classControlsHint:SetText(settings.classControlsMode == "native" and "WoW handles placement for this character."
        or (Dock.ClassControls.Status and Dock.ClassControls:Status()) or Dock.ClassControls:GetDescription())
    wholeOpacity:SetShown(unified)
    partOpacity:SetShown(not unified)
    if editingAppearance and ((activePage == "center" and (editingAppearance == "center") ~= unified)
        or (activePage == "combat" and not floatingControls:IsShown())) then
        CloseOpacityRules()
    end
    RefreshRuleEditor()
    refreshDockedSection()
    UI.RefreshFlagCarriers()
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
        row.rules:SetText((key == "combat" and "Opacity rules (%d)" or "Rules (%d)"):format(#appearance.rules))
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
    UI.SetSwitch(combatBackground, profile.combatBackground == true)

    local limits = Dock.Layout.DockedBarLimits
    for key, row in pairs(dockedRows) do
        local bar = Dock.Layout.GetDockedBar(settings, key)
        row.assignment:SetDefaultText("Action Bar " .. bar.bar)
        row.assignment:Update()
        UI.SetSwitch(row.hideEmpty, bar.hideEmpty)
        UI.SetCounter(row.count, bar.count, limits.count[1], limits.count[2], 1)
        UI.SetCounter(row.size, bar.size, limits.size[1], limits.size[2], 5, "%")
        UI.SetCounter(row.padding, bar.padding, limits.padding[1], limits.padding[2], 5)
    end
    RefreshCombatGrid()
    layoutEditor.FitInspector()
    UpdatePanelSize()
    if layoutEditor.returnScroll then
        local scroll=pages[activePage].scroll
        scroll:UpdateScrollChildRect()
        scroll:SetVerticalScroll(math.min(layoutEditor.returnScroll,scroll:GetVerticalScrollRange()))
        layoutEditor.returnScroll=nil
    end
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
        layoutEditor.Done()
    elseif panel:IsShown() then
        self:Close()
    else
        SetPage(activePage=="combat" and layoutEditor.view~="bar" and layoutEditor.view or activePage)
        self:Refresh(currentSettings, rect)
        panel:Show()
    end
end

function Options:Close()
    Dock.MeterSizing:Discard()
    if self.layoutPreview then Options.SetLayoutPreview(nil) end
    layoutEditor.returnScroll=nil
    if panel then
        CloseOpacityRules()
        Dock.MinimapLayout:SetMoving(false)
        panel:Hide()
    end
end
