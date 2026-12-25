local _, Dock = ...
local Panels = {}
Dock.Panels = Panels
local Routes = Dock.QuestRoutes

local panels, controls = {}, {}
local questTitle, questScroll, questContent, questObjectives
local trackedQuestID
local trackerGate, gatedRoot, forwardedMinimize
local armedKind, armedTracker, armedChar, loadFailure
local pendingTracker, pendingExpanded
local questProgressTip, questProgressElapsed, questieStyleRegistered
local leftGuide, questTitleInset = 4, 14
local trackerButtonWidth, questLogWidth, buttonHeight, buttonGap = 68, 80, 21, 4

local function Panel(style)
    local frame = CreateFrame("Frame", nil, Dock.Canvas, "BackdropTemplate")
    frame:SetFrameStrata("BACKGROUND")
    if style then Dock.Theme.Backdrop(frame, style) end
    frame:EnableMouse(false)
    frame:Hide()
    return frame
end

local function PlaceQuestHeader()
    local tracker, log = controls.trackerToggle, controls.questLog
    local available = panels.quest:GetWidth() - 2 * leftGuide
    local trackerWidth, logWidth = math.min(trackerButtonWidth, available), math.min(questLogWidth, available)
    if available < trackerButtonWidth + questLogWidth + buttonGap then
        local shared = available - buttonGap
        trackerWidth = math.min(trackerButtonWidth, math.floor(shared * 0.46 + 0.5))
        logWidth = math.min(questLogWidth, shared - trackerWidth)
    end
    tracker:SetWidth(trackerWidth)
    tracker:SetText(trackerWidth >= 42 and "Tracker" or "T")
    log:SetWidth(logWidth)
    log:SetText(logWidth >= 56 and "Quest Log" or "Log")
    log:ClearAllPoints()
    log:SetPoint("TOPLEFT", leftGuide + trackerWidth + buttonGap, 0)
    local offset = -(buttonHeight + 4)
    questTitle:ClearAllPoints()
    questTitle:SetPoint("TOPLEFT", panels.quest, "TOPLEFT", questTitleInset, offset)
    questTitle:SetPoint("TOPRIGHT", panels.quest, "TOPRIGHT", -2, offset)
end

local function Readable(value)
    return not issecretvalue or not issecretvalue(value)
end


function Panels:ReleaseQuestieGate()
    if gatedRoot and gatedRoot:GetParent() == trackerGate then Routes.ParentQuestie(gatedRoot, UIParent) end
    gatedRoot = nil
end

-- Only this parent is toggled by the secure click during combat. Questie keeps
-- its own shown state, anchors and quest item buttons, including instance hides.
local function NativeSuppressed(frame)
    local alpha = frame:GetAlpha()
    return Readable(alpha) and alpha == 0
end

local function ConfigureTracker(kind, tracker, char, reason)
    armedKind, armedTracker, armedChar, loadFailure = kind, tracker, char, reason
    local button = controls.trackerToggle
    local root = char and Questie_BaseFrame
    if root and root.IsForbidden and root:IsForbidden() then root = nil end
    if gatedRoot and gatedRoot ~= root then
        Panels:ReleaseQuestieGate()
    end
    if root and root:GetParent() == UIParent then
        Routes.ParentQuestie(root, trackerGate)
        gatedRoot = root
    end
    local minimize = kind == "native" and tracker and tracker:IsShown() and not NativeSuppressed(tracker)
        and Routes.Minimize(tracker) or nil
    if forwardedMinimize ~= minimize then
        button:SetAttribute("clickbutton", minimize)
        forwardedMinimize = minimize
    end
    local action = minimize and "click" or (root and root:GetParent() == trackerGate and "toggletracker" or nil)
    if button:GetAttribute("type") ~= action then button:SetAttribute("type", action) end
end

local function TrackerExpanded(kind, tracker, char)
    if kind == "kaliel" and tracker then return Routes.KalielExpanded()
    elseif kind == "polestar" and tracker then
        local visible = tracker:IsVisible()
        if Readable(visible) then return visible end
    elseif kind == "questie" and char then
        return char.isTrackerExpanded and (not Questie_BaseFrame or Questie_BaseFrame:IsVisible())
    elseif kind == "native" and tracker then
        if not tracker:IsShown() or NativeSuppressed(tracker) then return false end
        if tracker.IsCollapsed then
            local collapsed = tracker:IsCollapsed()
            if Readable(collapsed) then return not collapsed end
        end
    end
end

local function RefreshTrackerTooltip()
    local expanded = TrackerExpanded(armedKind, armedTracker, armedChar)
    local verb = expanded == nil and "Toggle" or (expanded and "Collapse" or "Expand")
    local title = armedKind == "custom" and "Run tracker command" or
        verb .. " tracker (" .. (Routes.labels[armedKind] or "Blizzard") .. ")"
    if armedKind == "polestar" then title = (expanded and "Hide" or "Show") .. " Polestar guide window" end
    GameTooltip:SetText(title)
    if armedKind == "custom" then GameTooltip:AddLine(Routes.Preference("tracker").command) end
    if pendingTracker and pendingExpanded ~= expanded then
        GameTooltip:AddLine("Changes after combat. Click again to cancel.", 1, 0.82, 0.38, true)
    end
    GameTooltip:Show()
end

local function RefreshQuestButtons()
    if not InCombatLockdown() then ConfigureTracker(Routes.Tracker()) end
    local active = TrackerExpanded(armedKind, armedTracker, armedChar)
    Dock.Theme.SetDockToggleActive(controls.trackerToggle, active == true)
    local kind, journal = Routes.Journal()
    local visible
    if journal then
        if kind == "journey" then visible = journal:IsShown()
        else visible = journal:IsVisible() end
    end
    Dock.Theme.SetDockToggleActive(controls.questLog, visible == true)
end

local function SetTrackerExpanded(tracker, char, expanded)
    if char then
        if (not not char.isTrackerExpanded) ~= expanded then tracker.ToggleTracker() end
    elseif expanded and not tracker:IsShown() then
        tracker:Show()
        if tracker.SetCollapsed then tracker:SetCollapsed(false) end
    elseif tracker.SetCollapsed then
        local collapsed = tracker.IsCollapsed and tracker:IsCollapsed()
        if Readable(collapsed) and (collapsed == nil or collapsed == expanded) then tracker:SetCollapsed(not expanded) end
    end
end

local function ClickTracker()
    local kind, tracker, char = armedKind, armedTracker, armedChar
    local combat = InCombatLockdown()
    if kind == "custom" then Routes.RunCommand("tracker") return end
    if kind == "polestar" then
        -- Polestar can build the guide window lazily when its slash command opens it.
        if loadFailure then Routes.Message(loadFailure) else Routes.RunCommand("tracker", "/polestar") end
        return
    end
    if not tracker then
        if kind == "questie" and loadFailure then
            Routes.Message(loadFailure)
        else
            local reason = type(loadFailure) == "string" and (_G["ADDON_" .. loadFailure] or loadFailure)
            Routes.Message((Routes.labels[kind] or "Blizzard") .. " tracker is unavailable. " ..
                (reason or "Check Options > Objective tracker and that the tracker is enabled."))
        end
        return
    end
    if kind == "kaliel" then
        if combat then Routes.Message("Use Kaliel's Tracker after combat.") else Routes.ToggleKaliel(tracker) end
        return
    end
    if kind == "native" and NativeSuppressed(tracker) then
        Routes.Message("Blizzard's tracker is hidden. Disable the other add-on's tracker or choose it in Options > Objective tracker.")
        return
    end
    if kind == "native" and not combat and not tracker:IsShown() then
        if tracker.ShouldShowHeader and not tracker:ShouldShowHeader() then
            Routes.Message("Blizzard has no objective tracker available here.")
            return
        end
        if C_QuestLog.GetNumQuestWatches and C_QuestLog.GetNumQuestWatches() == 0 then
            Routes.Message("No watched quests. Track a quest in your Quest Log to populate Blizzard's tracker.")
        end
    end
    if forwardedMinimize then return end -- Blizzard already received the hardware click.
    local expanded
    if char then expanded = not not char.isTrackerExpanded else expanded = TrackerExpanded(kind, tracker) end
    if not char and not tracker.SetCollapsed and tracker.ToggleCollapsed and not combat then
        tracker:ToggleCollapsed()
    elseif expanded == nil then
        Routes.Message("The tracker has no available expand/collapse control.")
    elseif not combat then
        SetTrackerExpanded(tracker, char, not expanded)
    elseif pendingTracker == tracker then
        pendingTracker, pendingExpanded = nil, nil
    elseif not char or not expanded or (Questie_BaseFrame and Questie_BaseFrame:IsShown()) then
        pendingTracker, pendingExpanded = tracker, not expanded
    end
end

local function FinishTrackerClick()
    ClickTracker()
    RefreshQuestButtons()
    if GameTooltip:IsOwned(controls.trackerToggle) then RefreshTrackerTooltip() end
end

local function FinishCombatToggle()
    if InCombatLockdown() or (not pendingTracker and trackerGate:IsShown()) then return end
    if not trackerGate:IsShown() then trackerGate:Show() end
    local _, tracker, char = Routes.Tracker()
    if tracker and pendingTracker == tracker then SetTrackerExpanded(tracker, char, pendingExpanded) end
    pendingTracker, pendingExpanded = nil, nil
    if GameTooltip:IsOwned(controls.trackerToggle) then RefreshTrackerTooltip() end
end

local function FocusedQuestID()
    local id = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID()
    if not C_QuestLog or not Readable(id) or type(id) ~= "number" or id <= 0 then return end
    local inLog = C_QuestLog.IsOnQuest(id)
    if Readable(inLog) and inLog then return id end
end

local function HideQuestProgress(button)
    button:SetScript("OnUpdate", nil)
    questProgressElapsed = nil
    if questProgressTip then questProgressTip:Hide() end
end

local function RefreshQuestProgress(button)
    local inGroup = IsInGroup and IsInGroup()
    if not trackedQuestID or not Readable(inGroup) or not inGroup then
        questProgressTip:Hide()
        return
    end
    questProgressTip:SetOwner(button, "ANCHOR_NONE")
    questProgressTip:ClearAllPoints()
    questProgressTip:SetPoint("BOTTOMLEFT", button, "TOPLEFT")
    -- Use the same native progress renderer as Questie's tracker. It owns
    -- layout and completion markers, including for restricted tooltip data.
    if not questProgressTip:SetQuestPartyProgress(trackedQuestID, false, false) then
        questProgressTip:Hide()
    end
end

local function PollQuestProgress(button, elapsed)
    if not button:IsVisible() or not button:IsMouseOver() then
        HideQuestProgress(button)
        return
    end
    questProgressElapsed = questProgressElapsed + elapsed
    if questProgressElapsed >= 0.5 then
        questProgressElapsed = 0
        RefreshQuestProgress(button)
    end
end

local function ShowQuestProgress(button)
    if not trackedQuestID or not (C_TooltipInfo and type(C_TooltipInfo.GetQuestPartyProgress) == "function") then return end
    if not questProgressTip then
        questProgressTip = CreateFrame("GameTooltip", "ForeverDockQuestProgressTooltip", Dock.Canvas, "GameTooltipTemplate")
        questProgressTip:SetClampedToScreen(true)
        questProgressTip:Hide()
    end
    if type(questProgressTip.SetQuestPartyProgress) ~= "function" then return end
    if not questieStyleRegistered then
        local tooltips = Routes.QuestieModule("QuestieTooltips")
        if tooltips and type(tooltips.RegisterNativeQuestTooltip) == "function" then
            questieStyleRegistered = pcall(tooltips.RegisterNativeQuestTooltip, questProgressTip)
        end
    end
    questProgressElapsed = 0
    button:SetScript("OnUpdate", PollQuestProgress)
    RefreshQuestProgress(button)
end

local function QuestNavigationBlocked()
    return InCombatLockdown() or (InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled())
end

local function OnTrackedQuestClick(button, mouseButton)
    local id = FocusedQuestID()
    if not id or id ~= trackedQuestID then return end
    if mouseButton == "RightButton" then
        HideQuestProgress(button)
        Routes.OpenQuestMenu(button, id)
        return
    end

    if IsShiftKeyDown() then
        local link = GetQuestLink(id)
        if not Readable(link) or type(link) ~= "string" or link == "" then return end
        if ChatFrameUtil.GetActiveWindow() then
            ChatFrameUtil.InsertLink(link)
        else
            ChatFrameUtil.OpenChat(link)
        end
        return
    end

    if QuestNavigationBlocked() then return end
    if not (C_Map and C_Map.OpenWorldMap and C_QuestLog.SetSelectedQuest) then return end
    local mapID = GetQuestUiMapID and GetQuestUiMapID(id)
    if not Readable(mapID) or type(mapID) ~= "number" or mapID <= 0 then
        mapID = C_QuestLog.GetNextWaypoint and C_QuestLog.GetNextWaypoint(id)
    end
    if not Readable(mapID) or type(mapID) ~= "number" or mapID <= 0 then mapID = nil end

    -- Match Questie's Forever route so the client handles the map transition and pin refresh.
    C_QuestLog.SetSelectedQuest(id)
    C_Map.OpenWorldMap(mapID)
end

local function OpenQuestJournal()
    local kind, journal = Routes.Journal()
    if kind == "custom" then Routes.RunCommand("journal") return end
    if InCombatLockdown() then Routes.Message("Open the quest log after combat.") return end
    if kind == "journey" then
        if journal then journal:ToggleJourneyWindow() else Routes.Message("Questie Journey is unavailable.") end
        return
    end
    local id = FocusedQuestID()
    if kind == "kerzo" then
        if not journal or (journal.IsForbidden and journal:IsForbidden()) then
            Routes.Message("Kerzo Classic Quest Log is unavailable.") return
        end
        -- Use the handler Kerzo's shortcut calls. The first open can select a recent quest.
        local visible = journal:IsVisible()
        local closing = journal.LayoutEstaCerrando and journal:LayoutEstaCerrando()
        local opening = Readable(visible) and Readable(closing) and (not visible or closing)
        journal:CambiarVisibilidad()
        local list = journal.RegistroMisiones
        visible = journal:IsVisible()
        if id and opening and Readable(visible) and visible and list and type(list.SeleccionarMision) == "function" then
            -- Expand the quest's category first. Kerzo's list refresh substitutes
            -- the first visible quest if its selection is absent from the list.
            -- Expanding after selecting would therefore require a second open.
            if type(list.IrAMision) == "function" then list:IrAMision(id) end
            list:SeleccionarMision(id)
            journal:ActivarPanel("VisorDetalle", true)
            journal:Refrescar()
        end
    else
        if not OpenQuestLog and not ToggleQuestLog and C_AddOns.LoadAddOn then C_AddOns.LoadAddOn("Blizzard_WorldMap") end
        if ToggleQuestLog and (not OpenQuestLog or (QuestMapFrame and QuestMapFrame:IsVisible())) then
            ToggleQuestLog()
        elseif OpenQuestLog then
            if id and C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(id) end
            OpenQuestLog()
        else
            Routes.Message("Blizzard's quest log is unavailable.")
        end
    end
end

local function FocusedQuestText()
    local id = FocusedQuestID()
    if not id then return "No tracked quest" end
    local title = C_QuestLog.GetTitleForQuestID(id)
    if not Readable(title) or type(title) ~= "string" or title == "" then
        title = "Loading quest..."
    end
    local complete = C_QuestLog.IsComplete(id)
    if Readable(complete) and complete then
        return title, QUEST_WATCH_QUEST_READY or "Ready to turn in", id
    end
    local lines = {}
    local objectives = C_QuestLog.GetQuestObjectives(id)
    if Readable(objectives) and type(objectives) == "table" then
        for _, objective in ipairs(objectives) do
            if Readable(objective) and type(objective) == "table"
                and Readable(objective.text) and type(objective.text) == "string" then
                lines[#lines + 1] = objective.text
            end
        end
    end
    return title, table.concat(lines, "\n"), id
end

local function ScrollQuest(offset)
    local range = questScroll:GetVerticalScrollRange()
    local position = math.max(0, math.min(range, offset))
    questScroll:SetVerticalScroll(position)
    questScroll:EnableMouseWheel(range > 0)
end

local function ResizeQuestScroll(reset)
    local width, height = questScroll:GetSize()
    if width <= 0 or height <= 0 then return end
    local offset = reset and 0 or questScroll:GetVerticalScroll()
    questContent:SetWidth(width)
    questObjectives:SetWidth(math.max(1, width - leftGuide))
    questContent:SetHeight(math.max(height, math.ceil(questObjectives:GetStringHeight())))
    questScroll:UpdateScrollChildRect()
    ScrollQuest(offset)
end

function Panels:RefreshQuest(resized)
    if not panels.quest or not panels.quest:IsVisible() then return end
    if resized and not InCombatLockdown() then PlaceQuestHeader() end
    RefreshQuestButtons()
    local title, objectives, id = FocusedQuestText()
    if objectives then
        questTitle:SetTextColor(0.98, 0.78, 0.39)
    else
        questTitle:SetTextColor(0.72, 0.66, 0.52)
    end
    questTitle:SetText(title)
    questObjectives:SetText(objectives or "")
    local changed = id ~= trackedQuestID
    ResizeQuestScroll(changed)
    trackedQuestID = id
    controls.questMap:SetShown(id ~= nil)
    if changed and questProgressElapsed then RefreshQuestProgress(controls.questMap) end
    panels.quest.marker:SetShown(objectives ~= nil)
    panels.quest.markerCenter:SetShown(objectives ~= nil)
end

local function Build()
    panels.actions = Panel()
    panels.info = Panel()
    Dock.Theme.PaintTracker(panels.info)
    panels.combat = Panel("tray")
    panels.healing = Panel("tray")
    panels.quest = CreateFrame("Frame", nil, panels.info)
    panels.quest:EnableMouse(false)
    local elapsedSinceButtonRefresh = 0
    panels.quest:SetScript("OnUpdate", function(_, elapsed)
        elapsedSinceButtonRefresh = elapsedSinceButtonRefresh + elapsed
        if elapsedSinceButtonRefresh < 0.10 then return end
        elapsedSinceButtonRefresh = 0
        -- A provider can change its own visibility outside the dock.
        RefreshQuestButtons()
    end)
    local marker = panels.quest:CreateTexture(nil, "ARTWORK", nil, 0)
    marker:SetSize(6, 6)
    marker:SetRotation(math.pi / 4)
    Dock.Theme.Color(marker, "SetColorTexture", "accent", 0.95, 0.69, 0.28)
    local center = panels.quest:CreateTexture(nil, "ARTWORK", nil, 1)
    center:SetSize(3, 3)
    center:SetPoint("CENTER", marker)
    center:SetRotation(math.pi / 4)
    Dock.Theme.Color(center, "SetColorTexture", "shade", 0.23, 0.15, 0.06)
    panels.quest.marker, panels.quest.markerCenter = marker, center

    trackerGate = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    trackerGate:SetAllPoints(UIParent)
    trackerGate:EnableMouse(false)
    controls.trackerToggle = Dock.Theme.DockToggle(panels.quest, "SecureActionButtonTemplate")
    controls.trackerToggle:SetSize(trackerButtonWidth, buttonHeight)
    controls.trackerToggle:SetPoint("TOPLEFT", leftGuide, 0)
    controls.trackerToggle:SetText("Tracker")
    controls.trackerToggle:SetAttribute("useOnKeyDown", false)
    SecureHandlerSetFrameRef(controls.trackerToggle, "trackerGate", trackerGate)
    controls.trackerToggle:SetAttribute("_toggletracker", [[
        if SecureCmdOptionParse("[combat] yes") then
            local gate = self:GetFrameRef("trackerGate")
            if gate:IsShown() then gate:Hide() else gate:Show() end
        end
    ]])
    controls.trackerToggle:SetScript("PreClick", function()
        if not InCombatLockdown() then ConfigureTracker(Routes.Tracker(true)) end
    end)
    controls.trackerToggle:SetScript("PostClick", FinishTrackerClick)
    controls.trackerToggle:SetScript("OnEnter", function(button)
        GameTooltip_SetDefaultAnchor(GameTooltip, button)
        RefreshTrackerTooltip()
    end)
    controls.trackerToggle:SetScript("OnLeave", function(button)
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end)
    controls.trackerToggle:Show()

    controls.questLog = Dock.Theme.DockToggle(panels.quest)
    controls.questLog:SetSize(questLogWidth, buttonHeight)
    controls.questLog:SetText("Quest Log")
    controls.questLog:SetScript("OnClick", function()
        OpenQuestJournal()
        RefreshQuestButtons()
    end)
    controls.questLog:SetScript("OnEnter", function(button)
        GameTooltip_SetDefaultAnchor(GameTooltip, button)
        local kind = Routes.Journal()
        GameTooltip:SetText("Quest Log (" .. Routes.labels[kind] .. ")")
        if kind == "custom" then GameTooltip:AddLine(Routes.Preference("journal").command) end
        GameTooltip:Show()
    end)
    controls.questLog:SetScript("OnLeave", function(button)
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end)
    controls.questLog:Show()

    questTitle = Dock.Fonts.Text("tracker", panels.quest, nil, "ARTWORK", "GameFontNormal")
    questTitle:SetJustifyH("LEFT")
    questTitle:SetMaxLines(2)
    questTitle:SetWordWrap(true)
    questTitle:SetNonSpaceWrap(true)
    marker:SetPoint("TOPLEFT", questTitle, "TOPLEFT", -12, -4)

    controls.questMap = CreateFrame("Button", "ForeverDockTrackedQuestTitle", panels.quest)
    controls.questMap:SetAllPoints(questTitle)
    controls.questMap:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local titleHover = controls.questMap:CreateTexture(nil, "HIGHLIGHT")
    titleHover:SetAllPoints()
    Dock.Theme.Color(titleHover, "SetColorTexture", "highlight", 0.93, 0.73, 0.38, 0.14)
    controls.questMap:SetScript("OnClick", OnTrackedQuestClick)
    controls.questMap:SetScript("OnEnter", ShowQuestProgress)
    controls.questMap:SetScript("OnLeave", HideQuestProgress)
    controls.questMap:SetScript("OnHide", HideQuestProgress)
    controls.questMap:Hide()
    questScroll = CreateFrame("ScrollFrame", nil, panels.quest)
    questScroll:SetPoint("TOPLEFT", questTitle, "BOTTOMLEFT", leftGuide - questTitleInset, -4)
    questScroll:SetPoint("BOTTOMRIGHT", panels.quest, "BOTTOMRIGHT", 0, 0)
    questContent = CreateFrame("Frame", nil, questScroll)
    questContent:SetSize(1, 1)
    questScroll:SetScrollChild(questContent)
    questObjectives = Dock.Fonts.Text("tracker", questContent, nil, "ARTWORK", "GameFontHighlightSmall")
    questObjectives:SetPoint("TOPLEFT")
    questObjectives:SetJustifyH("LEFT")
    questObjectives:SetJustifyV("TOP")
    questObjectives:SetWordWrap(true)
    questObjectives:SetNonSpaceWrap(true)
    questObjectives:SetSpacing(2)
    Dock.Theme.Color(questObjectives, "SetTextColor", "text", 0.94, 0.92, 0.86)
    questScroll:EnableMouseWheel(false)
    questScroll:SetScript("OnMouseWheel", function(self, delta)
        ScrollQuest(self:GetVerticalScroll() - delta * math.min(32, self:GetHeight()))
    end)
    questScroll:SetScript("OnSizeChanged", function() ResizeQuestScroll(false) end)

    local questEvents = CreateFrame("Frame")
    for _, event in ipairs({ "SUPER_TRACKING_CHANGED", "QUEST_LOG_UPDATE",
        "QUEST_TURNED_IN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
        questEvents:RegisterEvent(event)
    end
    questEvents:RegisterEvent("ADDON_LOADED")
    questEvents:SetScript("OnEvent", function(_, event, addon)
        if event == "PLAYER_REGEN_ENABLED" then FinishCombatToggle() end
        if event ~= "ADDON_LOADED" or addon == "Questie" or addon == "Blizzard_WorldMap"
            or addon == "Blizzard_ObjectiveTracker" or addon == "!KalielsTracker" or addon == "Polestar"
            or addon == "Kerzo Classic Quest Log" then
            Routes.RefreshTrackerProvider()
            Panels:RefreshQuest()
        end
    end)
end

local function ApplyFloatingPanel(key, rect, background)
    local panel = panels[key]
    if rect then Dock.Place(panel, rect) end
    Panels:ShowCombatBackdrop(rect and background and Dock.Bars:IsCombatVisible(key), key)
    Dock.Appearance:SetGroup(key, rect, { panel, Dock.Bars:GetCombatContainer(key) })
end

function Panels:Apply(layout, settings)
    if not panels.actions then Build() end
    Dock.Place(panels.actions, layout.actions)
    panels.actions:Show()
    local trackerOn = Dock.Layout.Managed(settings, "tracker")
    if trackerOn then Dock.Place(panels.info, layout.info) end
    panels.info:SetShown(trackerOn)
    if not trackerOn then
        pendingTracker, pendingExpanded = nil, nil
        ConfigureTracker(nil)
        trackerGate:Show()
        HideQuestProgress(controls.questMap)
    end
    local trayBackground, upperBackground = Dock.Theme.PaintDeck(panels.actions, layout.upperDeck.height)
    local quest = trackerOn and layout.quest or nil
    panels.quest:SetShown(quest ~= nil)
    if quest then
        Dock.Place(panels.quest, quest)
    end
    Dock.Status:Apply(panels.info, trackerOn and layout.status or nil)
    ApplyFloatingPanel("combat", settings.offenseBarEnabled ~= false and layout.bars[settings.floatingSources.offense], settings.combatBackground)
    ApplyFloatingPanel("healing", settings.healingBarEnabled and layout.bars[settings.floatingSources.healing],
        settings.healingBar.combatBackground)
    local actionFrames = Dock.Bars:GetActionFrames()
    actionFrames[#actionFrames + 1] = Dock.Player.xp
    Dock.Appearance:SetGroup("actions", layout.actions, actionFrames)
    Dock.Appearance:SetGroup("trayBackground", layout.actions, trayBackground)
    Dock.Appearance:SetGroup("upperBackground", layout.upperDeck, { upperBackground })
    Dock.Appearance:SetGroup("right", layout.info, trackerOn and { panels.info } or {})
    self:RefreshQuest(true)
end

function Panels:ShowCombatBackdrop(visible, key)
    local panel = panels[key == "healing" and "healing" or "combat"]
    if panel then panel:SetShown(not not visible) end
end

function Panels:Relinquish()
    if trackerGate then
        pendingTracker, pendingExpanded = nil, nil
        ConfigureTracker(nil)
        trackerGate:Show()
    end
    if controls.questMap then HideQuestProgress(controls.questMap) end
    Dock.Status:Apply(panels.info)
    for _, frame in pairs(panels) do frame:Hide() end
end
