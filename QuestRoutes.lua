local _, Dock = ...

local Routes = {}
Dock.QuestRoutes = Routes
Routes.choices = {
    tracker = { "auto", "native", "questie", "kaliel", "polestar", "custom" },
    journal = { "auto", "native", "kerzo", "journey", "custom" },
}
Routes.labels = {
    auto = "Auto-detect", native = "WoW default", questie = "Questie", kaliel = "Kaliel's Tracker",
    polestar = "Polestar (guide window)",
    kerzo = "Kerzo Classic Quest Log", journey = "Questie Journey", custom = "Custom slash command",
}
local saved
local questieModules = {}
local providerActive, nativeLoadAttempted, observedQuestie
local hiddenParent, heldRoot, priorParent, releasedCompat, hookedCompat
local lastKind, lastFrame

function Routes.Init(settings)
    if type(settings.questButtons) ~= "table" then settings.questButtons = {} end
    saved = settings.questButtons
    for kind, choices in pairs(Routes.choices) do
        if type(saved[kind]) ~= "table" then saved[kind] = {} end
        local pref = saved[kind]
        local valid = false
        for _, id in ipairs(choices) do if pref.mode == id then valid = true end end
        if not valid then pref.mode = "auto" end
        if type(pref.command) ~= "string" then pref.command = "" end
    end
    local tracker = saved.tracker
    if type(tracker.questCommand) ~= "string" then tracker.questCommand = "" end
end

function Routes.Preference(kind)
    return saved[kind]
end

function Routes.QuestieModule(name)
    if not C_AddOns.IsAddOnLoaded("Questie") or not QuestieLoader then return end
    if questieModules[name] then return questieModules[name] end
    local ok, value = pcall(QuestieLoader.ImportModule, QuestieLoader, name)
    if ok and type(value) == "table" then questieModules[name] = value return value end
end

local function Usable(frame)
    return frame and (not frame.IsForbidden or not frame:IsForbidden())
end

local function NativeTracker()
    local frame = ObjectiveTrackerFrame
    if not Usable(frame) and ObjectiveTrackerManager and ObjectiveTrackerManager.GetContainerForModule and QuestObjectiveTracker then
        frame = ObjectiveTrackerManager:GetContainerForModule(QuestObjectiveTracker)
    end
    if Usable(frame) then return frame end
end

local function ActiveKaliel()
    return KalielsTracker and type(KalielsTracker.Toggle) == "function" and C_AddOns.IsAddOnLoaded("!KalielsTracker")
        and (type(KalielsTracker.IsEnabled) ~= "function" or KalielsTracker:IsEnabled())
end

local function ActiveQuestie()
    local db = Questie and Questie.db
    return db and db.profile and db.profile.trackerEnabled and db.char
end

function Routes.ProviderNote()
    if saved.tracker.mode ~= "native" then return end
    if ActiveKaliel() then
        return "Disable Kaliel's Tracker to use Blizzard's objective tracker."
    elseif ActiveQuestie() then
        local compat = Routes.QuestieModule("QuestieCompat")
        if not compat or type(compat.ShowWatchFrame) ~= "function" or type(compat.HideWatchFrame) ~= "function" then
            return "This Questie version requires its tracker to be disabled to use Blizzard's tracker."
        end
    end
end

function Routes.Minimize(frame)
    local button = frame and frame.Header and frame.Header.MinimizeButton
    if Usable(button) then return button end
end

function Routes.Tracker(loadOnClick)
    local mode = saved.tracker.mode
    if mode == "custom" then return mode end
    if mode == "polestar" then
        if not C_AddOns.IsAddOnLoaded("Polestar") then
            return mode, nil, nil, "Enable Polestar Guides in WoW’s AddOns menu to use its guide window."
        end
        local frame = PolestarGuideFrame
        return mode, Usable(frame) and frame or nil
    end
    local reason = mode == "native" and Routes.ProviderNote() or nil
    if reason then mode = "auto" end
    if mode == "kaliel" or mode == "auto" then
        if ActiveKaliel() then
            return "kaliel", KalielsTracker, nil, reason
        elseif mode == "kaliel" then return mode end
    end
    if mode == "questie" or mode == "auto" then
        local qt, char = Routes.QuestieModule("QuestieTracker"), ActiveQuestie()
        if qt and char and qt.started and type(qt.ToggleTracker) == "function" then
            return "questie", qt, char, reason
        end
        if qt and Questie and Questie.API and Questie.API.isReady == false and (char or mode == "questie") then
            return "questie", nil, nil, "Questie is starting. Its tracker will be available when loading finishes."
        end
        if mode == "questie" then
            local message = not qt and "Questie is not loaded."
                or not char and "The tracker is turned off in Questie."
                or "Questie has not finished setting up its tracker."
            return mode, nil, nil, message
        end
    end
    local frame = NativeTracker()
    if not frame and loadOnClick and not InCombatLockdown() and C_AddOns.LoadAddOn then
        local loaded, failure = C_AddOns.LoadAddOn("Blizzard_ObjectiveTracker")
        if not loaded then reason = failure end
        frame = NativeTracker()
    end
    return "native", frame, nil, reason
end

function Routes.ParentQuestie(frame, parent)
    local level = frame:GetFrameLevel()
    frame:SetParent(parent)
    frame:SetFrameLevel(level)
end

local function ReleaseOverride()
    if releasedCompat then
        local compat = releasedCompat
        releasedCompat = nil
        if ActiveQuestie() then compat.HideWatchFrame() end
    end
    if heldRoot and heldRoot:GetParent() == hiddenParent then Routes.ParentQuestie(heldRoot, priorParent) end
    heldRoot, priorParent = nil, nil
end

local function SyncOverride(kind, native, reason)
    local root = Questie_BaseFrame
    if saved.tracker.mode ~= "native" or kind ~= "native" or reason or not native or not ActiveQuestie() or not Usable(root) then
        ReleaseOverride()
        return
    end
    if heldRoot ~= root then
        ReleaseOverride()
        -- Release the dock button's combat gate before capturing Questie's actual parent.
        Dock.Panels:ReleaseQuestieGate()
        if not hiddenParent then
            hiddenParent = CreateFrame("Frame", nil, UIParent)
            hiddenParent:SetAllPoints(UIParent)
            hiddenParent:Hide()
        end
        heldRoot, priorParent = root, root:GetParent()
        Routes.ParentQuestie(root, hiddenParent)
        local compat = Routes.QuestieModule("QuestieCompat")
        releasedCompat = compat
        -- Questie reapplies its native suppression on quest and zone updates.
        -- Use its release API so its OnShow hook and combat deferral stay consistent.
        if hookedCompat ~= compat then
            hookedCompat = compat
            hooksecurefunc(compat, "HideWatchFrame", function()
                if releasedCompat == compat then compat.ShowWatchFrame() end
            end)
        end
        compat.ShowWatchFrame()
    end
end

local function ObserveQuestie()
    local tracker = Routes.QuestieModule("QuestieTracker")
    if not tracker or observedQuestie == tracker then return end
    observedQuestie = tracker
    local function Changed()
        if not providerActive then return end
        Routes.RefreshTrackerProvider()
        Dock.Panels:RefreshQuest()
    end
    -- Questie yields while building its tracker. A secure hook around Initialize
    -- prevents that coroutine from yielding across the native hook boundary.
    local api = Questie and Questie.API
    if api and not api.isReady and type(api.RegisterOnReady) == "function" then
        api.RegisterOnReady(Changed)
    end
    if type(tracker.Toggle) == "function" then
        hooksecurefunc(tracker, "Toggle", function()
            -- Questie's slash toggle updates its own frame without releasing its
            -- native OnShow suppression. Its adapter handles protected combat changes.
            if providerActive and not ActiveKaliel() then
                local compat = Routes.QuestieModule("QuestieCompat")
                if not ActiveQuestie() and compat and compat.ShowWatchFrame then compat.ShowWatchFrame()
                elseif saved.tracker.mode ~= "native" and compat and compat.HideWatchFrame then compat.HideWatchFrame() end
            end
            Changed()
        end)
    end
end

function Routes.RefreshTrackerProvider()
    if not providerActive or InCombatLockdown() then return end
    ObserveQuestie()
    local explicit = saved.tracker.mode == "native"
    local load = explicit and not nativeLoadAttempted
    nativeLoadAttempted = explicit -- LoadAddOn can dispatch ADDON_LOADED synchronously.
    local kind, frame, _, reason = Routes.Tracker(load)
    SyncOverride(kind, frame, reason)
    if kind ~= lastKind or frame ~= lastFrame then
        lastKind, lastFrame = kind, frame
        if Dock.ObjectiveSkin then Dock.ObjectiveSkin:Refresh() end
        Dock.Options:RefreshObjectiveTracker()
    end
end

function Routes.SyncTrackerProvider()
    providerActive = true
    Routes.RefreshTrackerProvider()
end

function Routes:Relinquish()
    providerActive, nativeLoadAttempted, lastKind, lastFrame = nil, nil, nil, nil
    ReleaseOverride()
end

function Routes.Journal()
    local mode = saved.journal.mode
    local binding = mode == "auto" and GetBindingAction("L", true)
    if mode == "journey" or binding == "QUESTIE_TOGGLE_JOURNEY" then
        local journey = Routes.QuestieModule("QuestieJourney")
        if journey and type(journey.ToggleJourneyWindow) == "function" and Questie and Questie.started then
            return "journey", journey
        elseif mode == "journey" then return mode end
    end
    if mode == "auto" or mode == "kerzo" then
        local journal = KerzosQuestLog
        if journal and journal.cfg and type(journal.CambiarVisibilidad) == "function" and
            (mode == "kerzo" or journal.cfg.OverrideAtajo or binding == "CLICK KQLBotonAtajo:LeftButton") then
            return "kerzo", journal
        elseif mode == "kerzo" then return mode end
    elseif mode == "custom" then return mode end
    return "native", QuestMapFrame
end

function Routes.Message(message)
    print("|cffe5bd76ForeverDock|r  " .. message)
end

local function SplitCommand(text)
    if type(text) ~= "string" or #text > 255 or text:find("[%c]") then return end
    local verb, args = text:match("^%s*(/[^%s/]+)%s*(.-)%s*$")
    if verb then return verb:upper(), args end
end

function Routes.ValidCommand(text)
    return text == "" or SplitCommand(text) ~= nil
end

local function SlashHandler(verb)
    if ChatFrameUtil and ChatFrameUtil.ImportAllListsToHash then ChatFrameUtil.ImportAllListsToHash() end
    return hash_SlashCmdList and hash_SlashCmdList[verb]
end

function Routes.KalielExpanded()
    local frame = KT_ObjectiveTrackerFrame
    if Usable(frame) and frame.IsCollapsed then return not frame:IsCollapsed() end
end

function Routes.ToggleKaliel(tracker)
    local expanded = Routes.KalielExpanded()
    if expanded == nil then tracker:Toggle() return end
    tracker:Toggle(not expanded)
    -- Kaliel remembers a manually collapsed header separately from its hidden flag.
    if not expanded and Routes.KalielExpanded() == false then
        local toggleHeader = SlashHandler("/KT")
        if toggleHeader then toggleHeader("", ChatFrame1EditBox) end
    end
end

function Routes.RunCommand(kind, command)
    if InCombatLockdown() then Routes.Message("Use this add-on command after combat.") return end
    local verb, args = SplitCommand(command or saved[kind].command)
    if not verb then
        Routes.Message("Enter an add-on slash command in Options > " .. (kind == "tracker" and "Objective tracker." or "Quest tracker module."))
        return
    end
    -- Use the normal slash registry so unknown input never becomes a chat message.
    local handler = SlashHandler(verb)
    if type(handler) ~= "function" or handler == hash_SlashCmdList["/RUN"] or handler == hash_SlashCmdList["/SCRIPT"] then
        Routes.Message("No supported add-on command is registered for " .. verb:lower() .. ".")
        return
    end
    local ok, err = pcall(handler, args, ChatFrame1EditBox)
    if not ok then Routes.Message("The add-on command failed: " .. tostring(err)) end
end

local function OpenBlizzardQuestMenu(owner, questID)
    if not (Menu and MenuUtil and MenuVariants and CreateAnchor and QuestUtil) then return false end
    local menu = MenuUtil.CreateRootMenuDescription(MenuVariants.GetDefaultContextMenuMixin())
    local function Populate(_, root)
        root:CreateTitle(C_QuestLog.GetTitleForQuestID(questID))
        local focused = C_SuperTrack.GetSuperTrackedQuestID() == questID
        local trackingLabel = focused and (STOP_SUPER_TRACK_QUEST or "Stop Focusing Quest") or (SUPER_TRACK_QUEST or "Focus Quest")
        root:CreateButton(trackingLabel, function() C_SuperTrack.SetSuperTrackedQuestID(focused and 0 or questID) end)
        local detailsLabel = QuestUtil.IsShowingQuestDetails(questID) and OBJECTIVES_HIDE_VIEW_IN_QUESTLOG
            or OBJECTIVES_VIEW_IN_QUESTLOG
        root:CreateButton(detailsLabel or "View in Quest Log", function() QuestUtil.OpenQuestDetails(questID) end)
        root:CreateButton(OBJECTIVES_SHOW_QUEST_MAP or "Show on Map", function()
            QuestMapFrame_OpenToQuestDetails(questID)
        end)
        if QuestUtil.CanRemoveQuestWatch() then
            root:CreateButton(OBJECTIVES_STOP_TRACKING or "Stop Tracking", function()
                C_QuestLog.RemoveQuestWatch(questID)
            end)
        end
        if IsInGroup() and C_QuestLog.IsPushableQuest(questID) then
            root:CreateButton(SHARE_QUEST or "Share Quest", function() QuestUtil.ShareQuest(questID) end)
        end
        if InputUtil and InputUtil.IsGamepadUIEnabled() then
            root:CreateButton(SHARE_IN_CHAT or "Link in Chat", function()
                local link = GetQuestLink(questID)
                if link and not ChatFrameUtil.InsertLink(link) then ChatFrameUtil.OpenChat(link) end
            end)
        end
        root:CreateButton(ABANDON_QUEST_ABBREV or "Abandon", function()
            QuestMapQuestOptions_AbandonQuest(questID)
        end)
    end
    Menu.PopulateDescription(Populate, owner, menu)
    Menu.GetManager():OpenMenu(owner, menu, CreateAnchor("BOTTOMRIGHT", owner, "TOPRIGHT", 0, 4))
    return true
end

local function OpenQuestieQuestMenu(owner, questID)
    local data = Routes.QuestieModule("TrackerData")
    local trackerMenu = Routes.QuestieModule("TrackerMenu")
    local builder = Routes.QuestieModule("QuestieMenuBuilder")
    if not (data and type(data.GetQuest) == "function" and trackerMenu
        and type(trackerMenu.GetMenuForQuest) == "function" and builder and type(builder.Show) == "function") then
        return false
    end
    local quest = data.GetQuest(questID)
    if not quest then return false end
    local entries = trackerMenu:GetMenuForQuest(quest)
    if not entries then return false end
    builder.Show(entries, owner, "BOTTOMRIGHT", "TOPRIGHT")
    return true
end

function Routes.OpenQuestMenu(owner, questID)
    if (issecretvalue and issecretvalue(questID)) or type(questID) ~= "number" or questID <= 0 then return end
    if InCombatLockdown() then Routes.Message("Open quest actions after combat.") return end
    local command = saved.tracker.questCommand
    if command ~= "" then
        Routes.RunCommand("tracker", (command:gsub("{questID}", tostring(questID))))
        return
    end
    local kind = Routes.Tracker()
    local open = kind == "native" and OpenBlizzardQuestMenu or kind == "questie" and OpenQuestieQuestMenu
    if open then
        local ok, shown = pcall(open, owner, questID)
        if ok and shown then return end
        if kind == "questie" then
            Routes.Message("Questie’s menu is unavailable for this quest. Check that Questie is up to date and tracking it.")
            return
        end
        Routes.Message("WoW’s quest menu is unavailable for this quest.")
        return
    end
    Routes.Message("Set a quest right-click command in Options > Objective tracker to use it here.")
end
