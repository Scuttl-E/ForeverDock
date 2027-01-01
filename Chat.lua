local _, Dock = ...
local Chat = {}
Dock.Chat = Chat

local original, settings
local isSecret = issecretvalue or function() return false end
local defaultNotificationHold = 4
local defaultCompactHold = 1
Chat.NotificationHoldLimits = { 1, 15 }
Chat.CompactHoldLimits = { 0, 10 }
Chat.ExpandedHoldLimits = { 1, 60 }
Chat.WakeSources = {
    { "whisper", "Whispers (including Battle.net)", true, "Whispers" },
    { "social", "Say, guild and group chat", true, "Social chat" },
    { "channel", "Public channels (General, Trade)", true, "Channels" },
    { "loot", "Loot, money and currency", true, "Loot" },
    { "system", "Level-ups and system messages", true, "System" },
    { "other", "Other chat (including NPCs)", true, "Other chat" },
    { "xp", "Experience, reputation and honor", false, "XP and gains" },
    { "notice", "Channel notices (joins and leaves)", false, "Notices" },
    { "addon", "Add-on and unlabelled messages", false, "Add-on messages" },
    { "combat", "Combat messages in regular tabs", false, "Combat" },
}
local wakeDefaults = {}
for _, source in ipairs(Chat.WakeSources) do wakeDefaults[source[1]] = source[3] end
local nativeHeader, nativeBody, entryClickStrip, newTabButton, compactToggle, hiddenControls
local chatAlertsHooked, friendToastHooked
local controlGap = 4
local controlSize = 25
local friendToastInset = 8
local nativeIdleBottom, editBoxBottomPadding, descenderClearance = 8, 1, 2
Chat.GeometryFields = {
    { key = "left", label = "Left padding", minimum = 2, maximum = 40, default = 8 },
    { key = "right", label = "Right padding", minimum = 2, maximum = 40, default = 6 },
    { key = "top", label = "Top padding", minimum = 2, maximum = 40, default = 8 },
    { key = "bottom", label = "Bottom padding", minimum = 2, maximum = 40, default = nativeIdleBottom },
    { key = "inputHeight", label = "Extra input height", minimum = 0, maximum = 28, default = 0 },
}
local tabBackings, styledTabs, styledInputs = {}, {}, {}
local hookedTabs = setmetatable({}, { __mode = "k" })
local hookedInputs = setmetatable({}, { __mode = "k" })
local hookedMessageTabs = setmetatable({}, { __mode = "k" })
local unreadMarkers = setmetatable({}, { __mode = "k" })
local pendingUnreadMarkers = {}
local nativeTabsHooked, nativeFontHooked
local nativeBorderSuffixes = {
    "TopLeftTexture", "BottomLeftTexture", "TopRightTexture", "BottomRightTexture",
    "LeftTexture", "RightTexture", "TopTexture", "BottomTexture",
}

local function CapturePoints(frame)
    local points = {}
    for index = 1, frame:GetNumPoints() do
        points[index] = { frame:GetPoint(index) }
    end
    return points
end

local function RestorePoints(frame, points)
    local clear = frame.ClearAllPointsBase or frame.ClearAllPoints
    local set = frame.SetPointBase or frame.SetPoint
    clear(frame)
    for _, point in ipairs(points) do
        set(frame, point[1], point[2], point[3], point[4], point[5])
    end
end

local function ChattynatorWindow()
    local api = Chattynator and Chattynator.API
    if not (api and type(api.GetHyperlinkHandler) == "function") then return end
    -- The provider anchors its hyperlink handler to the first live chat window.
    local handler = api.GetHyperlinkHandler()
    if not (handler and type(handler.GetPoint) == "function") then return end
    local _, frame = handler:GetPoint(1)
    if frame and type(frame.GetID) == "function" and frame:GetParent() == handler and frame:GetID() == 1
        and type(frame.SavePosition) == "function" and type(frame.SaveSize) == "function"
        and frame.ButtonsBar and frame.TabsBar and frame.ScrollingMessagesWrapper
        and type(frame.ButtonsBar.Update) == "function"
        and type(frame.TabsBar.RefreshTabs) == "function" and ChatFrame1EditBox then
        return frame
    end
end

local function IgnoreGeometrySave()
end

local function NormalizeHold(seconds, default, limits)
    if type(seconds) ~= "number" or seconds ~= seconds then return default end
    local minimum, maximum = unpack(limits)
    return math.floor(math.max(minimum, math.min(maximum, seconds)) + 0.5)
end

function Chat:Init(currentSettings)
    settings = currentSettings
    self.pinnedOpen = false
    local chat = settings.appearance.chat
    if type(chat.notificationTabs) ~= "table" then chat.notificationTabs = {} end
    if type(chat.wakeSources) ~= "table" then chat.wakeSources = {} end
    if type(chat.compactFeedTabs) ~= "table" then chat.compactFeedTabs = {} end
    chat.notificationHold = NormalizeHold(chat.notificationHold, defaultNotificationHold, self.NotificationHoldLimits)
    if type(chat.wakeDurations) ~= "table" then chat.wakeDurations = { loot = 2 } end
    for source, seconds in pairs(chat.wakeDurations) do
        chat.wakeDurations[source] = wakeDefaults[source] ~= nil and type(seconds) == "number"
            and NormalizeHold(seconds, chat.notificationHold, self.NotificationHoldLimits) or nil
    end
    if chat.idleMode ~= "compact" and chat.idleMode ~= "expanded" and chat.idleMode ~= "full" then
        chat.idleMode = chat.compactIdle == true and "compact" or "full"
    end
    chat.compactIdle = nil
    chat.unpinnedMode = nil
    chat.compactFullHold = NormalizeHold(chat.compactFullHold, defaultCompactHold, self.CompactHoldLimits)
    chat.expandedRetention = chat.expandedRetention == "keep" and "keep" or "timed"
    chat.expandedHold = NormalizeHold(chat.expandedHold, chat.notificationHold, self.ExpandedHoldLimits)
end

function Chat:NotificationsEnabled()
    return not (Dock.Layout.ImmersiveActive(settings) and settings.immersiveWakeChat == false)
        and Dock.Appearance:HasOpacityRule("chat", "messages")
end

function Chat:GetNotificationHold(source)
    local chat = settings.appearance.chat
    return chat.wakeDurations[source] or chat.notificationHold
end

function Chat:CompactChannelLabelsEnabled()
    return settings.appearance.chat.compactChannelLabels ~= false
end

function Chat:FullChatShortLabelsEnabled()
    return settings.appearance.chat.fullChatShortLabels == true
end

function Chat:SetFullChatShortLabelsEnabled(enabled)
    settings.appearance.chat.fullChatShortLabels = enabled == true
    if original then Dock.Options:Refresh(settings) end
end

function Chat:PlayerLevelsEnabled()
    return settings.appearance.chat.playerLevels ~= false
end

function Chat:ClassColoursEnabled()
    return settings.appearance.chat.classColours ~= false
end

function Chat:HasDockedControls()
    return original ~= nil and original.native ~= nil
end

function Chat:IsNativeChat()
    return original ~= nil and original.editBox == nil
end

local function ChattynatorProfile()
    local profiles = CHATTYNATOR_CONFIG and CHATTYNATOR_CONFIG.Profiles
    return profiles and profiles[CHATTYNATOR_CURRENT_PROFILE]
end

function Chat:GetKeepMessagesVisible()
    if not original then return end
    if original.editBox then
        local profile = ChattynatorProfile()
        if profile and type(profile.enable_message_fade) == "boolean" and SlashCmdList and type(SlashCmdList.Chattynator) == "function" then
            return not profile.enable_message_fade
        end
    elseif original.frame.GetFading and original.frame.SetFading then
        return settings.appearance.chat.keepMessagesVisible ~= false
    end
end

function Chat:SetKeepMessagesVisible(enabled)
    local current = self:GetKeepMessagesVisible()
    if current == nil or current == enabled then return end
    if original.editBox then
        SlashCmdList.Chattynator("config enable_message_fade " .. tostring(not enabled))
    else
        settings.appearance.chat.keepMessagesVisible = enabled
        Dock.ChatFormat:SetWindows(GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES or { original.frame }, enabled)
    end
    Dock.Options:Refresh(settings)
end

function Chat:GetMessageFontSize()
    if not original then return end
    if original.editBox then
        local profile = ChattynatorProfile()
        local size = profile and profile.message_font_size
        if type(size) == "number" and SlashCmdList and type(SlashCmdList.Chattynator) == "function" then
            return size, 2, 40 -- Chattynator's Message Font Size slider range.
        end
    elseif FCF_SetChatWindowFontSize and CHAT_FONT_HEIGHTS and #CHAT_FONT_HEIGHTS > 0 then
        local _, size = original.frame:GetFont()
        if not isSecret(size) and type(size) == "number" then
            return math.floor(size + 0.5), CHAT_FONT_HEIGHTS[1], CHAT_FONT_HEIGHTS[#CHAT_FONT_HEIGHTS]
        end
    end
end

function Chat:AdjustMessageFontSize(step)
    local current, minimum, maximum = self:GetMessageFontSize()
    if not current then return end
    local size = math.max(minimum, math.min(maximum, current + step))
    if size == current then return end
    if original.editBox then
        -- Let the provider save the active profile and invalidate its rendered message rows.
        SlashCmdList.Chattynator("config message_font_size " .. size)
    else
        for _, frame in ipairs(GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES or { original.frame }) do
            if not frame.isTemporary then
                FCF_SetChatWindowFontSize(nil, frame, size)
                local window = original.native and original.native.windows[frame]
                if window and window.originalFont then
                    window.originalFont[2] = size
                    local face = Dock.Fonts.Face("chat", window.originalFont[1])
                    Dock.Fonts.ApplyFont(frame, face, size, Dock.Fonts.Flags("chat", window.originalFont[3], false, face), "chat")
                end
            end
        end
    end
    Dock.Options:Refresh(settings)
end

function Chat:CanAdjustGeometry(key)
    if not original then return false end
    if key == "inputHeight" then return self:HasDockedControls() end
    return (key == "left" or key == "right" or key == "top" or key == "bottom")
        and (original.editBox ~= nil or self:HasDockedControls())
end

function Chat:GetGeometryValue(key)
    for _, field in ipairs(self.GeometryFields) do
        if key == field.key then
            local geometry = settings and settings.chatGeometry
            local value = type(geometry) == "table" and geometry[key]
            if type(value) == "number" and value == value then
                return math.floor(math.max(field.minimum, math.min(field.maximum, value)) + 0.5)
            end
            if original and original.editBox and key ~= "inputHeight" then return 2 end
            return field.default
        end
    end
end

local function TabNotificationsEnabled(key, combat)
    local saved = settings.appearance.chat.notificationTabs[key]
    if type(saved) == "boolean" then return saved end
    return not combat
end

local function ReadTabLabel(text, fallback)
    if not isSecret(text) and type(text) == "string" and text ~= "" then return text end
    return fallback
end

local function PaintUnreadMarkers()
    local changes = pendingUnreadMarkers
    pendingUnreadMarkers = {}
    for tab, shown in pairs(changes) do
        local marker = unreadMarkers[tab]
        if shown and not marker and tab.CreateTexture then
            marker = tab:CreateTexture(nil, "OVERLAY", nil, 7)
            marker:SetPoint("TOPRIGHT", tabBackings[tab] or tab, "TOPRIGHT", -5, -5)
            marker:SetSize(4, 4)
            marker:SetColorTexture(1, 0.69, 0.27, 1)
            unreadMarkers[tab] = marker
        end
        if marker then marker:SetShown(shown) end
    end
end

local function SetUnreadMarker(tab, shown)
    -- Chattynator runs its tab callback before it renders messages. Paint on the next update.
    local schedule = not next(pendingUnreadMarkers)
    pendingUnreadMarkers[tab] = shown
    if schedule then C_Timer.After(0, PaintUnreadMarkers) end
end

local function MarkUnread(key, tab)
    local previous = original.unreadTabs[key]
    if previous == tab then return end
    if previous then SetUnreadMarker(previous, false) end
    original.unreadTabs[key] = tab
    SetUnreadMarker(tab, true)
end

local function ClearUnread(key)
    local tab = original.unreadTabs[key]
    if tab then
        SetUnreadMarker(tab, false)
        original.unreadTabs[key] = nil
    end
end

function Chat:MarkNativeUnread(frame)
    if not original or original.editBox or Dock.ChatFormat:IsCombatWindow(frame) then return end
    local dock = GENERAL_CHAT_DOCK
    if frame == (FCFDock_GetSelectedWindow(dock) or dock.primary) then return end
    local name = frame:GetName()
    local tab = name and _G[name .. "Tab"]
    if tab then MarkUnread(frame, tab) end
end

local function RefreshNativeUnread(dock)
    if not next(original.unreadTabs) then return end
    local selected = FCFDock_GetSelectedWindow(dock) or dock.primary
    local remaining = {}
    for _, frame in ipairs(dock.DOCKED_CHAT_FRAMES or { dock.primary }) do
        remaining[frame] = frame ~= selected
    end
    for frame in pairs(original.unreadTabs) do
        if not remaining[frame] then ClearUnread(frame) end
    end
end

local function ChattynatorNotificationTabs(frame)
    local profileName = CHATTYNATOR_CURRENT_PROFILE or ""
    local profile = ChattynatorProfile()
    local window = profile and profile.windows and profile.windows[frame:GetID()]
    local tabs, occurrences = {}, {}
    for index, tab in ipairs(frame.TabsBar.Tabs or {}) do
        if tab.isDraggable then
            local config = window and window.tabs and window.tabs[index]
            local label = ReadTabLabel(tab.GetText and tab:GetText(), ("Tab %d"):format(index))
            local name = config and config.name or label
            local combat = config and config.custom == "combat_log"
            occurrences[name] = (occurrences[name] or 0) + 1
            local key = ("chattynator:%q:%q:%d"):format(profileName, name, occurrences[name])
            tabs[#tabs + 1] = { key = key, label = label, enabled = TabNotificationsEnabled(key, combat),
                combat = combat, filter = tab.filter, button = tab, unreadKey = config or key,
                selected = frame.tabIndex == index }
        end
    end
    return tabs
end

local function NativeNotificationTab(frame)
    local name = frame:GetName()
    if not name then return end
    local key = "native:" .. name
    return key, TabNotificationsEnabled(key, Dock.ChatFormat:IsCombatWindow(frame))
end

function Chat:GetNotificationTabs()
    if not original then return {} end
    if original.editBox then return ChattynatorNotificationTabs(original.frame) end
    local tabs = {}
    for _, frame in ipairs(GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES or { original.frame }) do
        local key, enabled = NativeNotificationTab(frame)
        if key then
            local name = frame:GetName()
            local tab = _G[name .. "Tab"]
            local label = ReadTabLabel(tab and tab.Text and tab.Text:GetText(), name)
            tabs[#tabs + 1] = { key = key, label = label, enabled = enabled }
        end
    end
    return tabs
end

function Chat:CanUseCompactChat()
    return not not (original and original.native and original.compactTracker)
end

function Chat:GetIdleMode()
    return settings.appearance.chat.idleMode
end

function Chat:GetCompactFeedFontSize()
    if not self:CanUseCompactChat() then return end
    local size, minimum, maximum = self:GetMessageFontSize()
    if not size then return end
    local saved = settings.appearance.chat.compactFeedFontSize
    return saved or size, minimum, maximum, saved == nil
end

function Chat:GetCompactChatTabs()
    local tabs = {}
    if not self:CanUseCompactChat() then return tabs end
    local dock = original.native.tabs
    local selected = FCFDock_GetSelectedWindow(dock) or dock.primary
    local feedTabs = settings.appearance.chat.compactFeedTabs
    for _, frame in ipairs(dock.DOCKED_CHAT_FRAMES or { dock.primary }) do
        local name = frame:GetName()
        if name then
            local key = "native:" .. name
            local button = _G[name .. "Tab"]
            local label = ReadTabLabel(button and button.Text and button.Text:GetText(), name)
            local combat = not not Dock.ChatFormat:IsCombatWindow(frame)
            local enabled = feedTabs[key]
            if type(enabled) ~= "boolean" then
                enabled = (frame.ContainsMessageGroup and (frame:ContainsMessageGroup("PARTY") or frame:ContainsMessageGroup("GUILD")))
                    or label == (PARTY or "Party") or label == (GUILD or "Guild")
            end
            tabs[#tabs + 1] = { key = key, label = label, frame = frame, button = button, combat = combat,
                enabled = not combat and enabled, selected = selected == frame, count = Dock.CompactChat:GetUnread(frame) }
        end
    end
    return tabs
end

local function RefreshCompactTabs()
    local feedTabs = settings.appearance.chat.compactFeedTabs
    Dock.CompactChat:SetTabs(Chat:GetCompactChatTabs(), feedTabs.whispers == true)
end

local immersiveChat
local function RefreshCompactMode()
    immersiveChat = Dock.Layout.ImmersiveActive(settings)
    local mode = immersiveChat and "compact" or Chat:GetIdleMode()
    if Chat:CanUseCompactChat() and mode ~= "full" then
        Dock.CompactChat:Attach(original.native.rect, original.compactTracker, original.frame,
            settings.appearance.chat.compactFeedFontSize, mode)
        RefreshCompactTabs()
    else
        Dock.CompactChat:Detach()
    end
    if compactToggle then
        compactToggle:SetEnabled(mode ~= "full" and not immersiveChat)
        Dock.ChatControls:SetCompactToggleState(compactToggle, Chat.pinnedOpen,
            Dock.WindowSkins:IsEnabled("chat"))
    end
end

function Chat:SetIdleMode(mode)
    if mode ~= "compact" and mode ~= "expanded" and mode ~= "full" then return false end
    if mode ~= "full" and not self:CanUseCompactChat() then return false end
    self.pinnedOpen = false
    settings.appearance.chat.idleMode = mode
    RefreshCompactMode()
    Dock.Appearance:Apply()
    Dock.Options:Refresh(settings)
    return true
end

function Chat:TogglePinnedMode()
    if Dock.Layout.ImmersiveActive(settings) or not self:CanUseCompactChat() or self:GetIdleMode() == "full" then return false end
    self.pinnedOpen = not self.pinnedOpen
    Dock.ChatControls:SetCompactToggleState(compactToggle, self.pinnedOpen, Dock.WindowSkins:IsEnabled("chat"))
    Dock.Appearance:Apply()
    return true
end

function Chat:GetExpandedLifetime()
    local chat = settings.appearance.chat
    return chat.expandedRetention, chat.expandedHold
end

function Chat:SetExpandedLifetime(retention, seconds)
    if retention ~= "keep" and retention ~= "timed" then return false end
    local chat = settings.appearance.chat
    chat.expandedRetention = retention
    if seconds ~= nil then
        chat.expandedHold = NormalizeHold(seconds, chat.expandedHold, self.ExpandedHoldLimits)
    end
    Dock.Appearance:Apply()
    Dock.Options:Refresh(settings)
    return true
end

function Chat:GetCompactFullHold()
    return settings.appearance.chat.compactFullHold
end

function Chat:SetCompactFullHold(seconds)
    settings.appearance.chat.compactFullHold = NormalizeHold(seconds, defaultCompactHold, self.CompactHoldLimits)
    Dock.Appearance:Apply()
    Dock.Options:Refresh(settings)
end

function Chat:GetCompactFeedSources()
    if not self:CanUseCompactChat() then return {} end
    local sources = {}
    for _, tab in ipairs(self:GetCompactChatTabs()) do
        if not tab.combat then sources[#sources + 1] = tab end
    end
    local feedTabs = settings.appearance.chat.compactFeedTabs
    sources[#sources + 1] = { key = "whispers", label = "Whispers from matching chat tabs", enabled = feedTabs.whispers == true }
    return sources
end

function Chat:SetCompactFeedSourceEnabled(key, enabled)
    if type(enabled) ~= "boolean" then return false end
    for _, source in ipairs(self:GetCompactFeedSources()) do
        if source.key == key then
            settings.appearance.chat.compactFeedTabs[key] = enabled
            RefreshCompactTabs()
            Dock.Appearance:Apply()
            Dock.Options:Refresh(settings)
            return true
        end
    end
    return false
end

function Chat:SetCompactFeedFontSize(size)
    local current, minimum, maximum = self:GetCompactFeedFontSize()
    if not current or (size ~= nil and (type(size) ~= "number" or size ~= size)) then return false end
    settings.appearance.chat.compactFeedFontSize = size and math.max(minimum, math.min(maximum, math.floor(size + 0.5))) or nil
    RefreshCompactMode()
    Dock.Appearance:Apply()
    Dock.Options:Refresh(settings)
    return true
end

function Chat:ShouldNotifyTab(frame)
    if not (original and self:NotificationsEnabled()) then return end
    if original.editBox then
        if frame ~= COMBATLOG and frame ~= ChatFrame2 then return end
        for _, tab in ipairs(ChattynatorNotificationTabs(original.frame)) do
            if tab.combat and tab.enabled then return tab.key end
        end
        return
    end
    for _, window in ipairs(GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES or { original.frame }) do
        if frame == window then
            local key, enabled = NativeNotificationTab(frame)
            if enabled then return key end
            return
        end
    end
end

local function RefreshNotificationSettings()
    if original then
        Dock.Appearance:Apply()
        Dock.Options:Refresh(settings)
    end
end

function Chat:WakeSourceEnabled(key)
    local saved = settings.appearance.chat.wakeSources[key]
    if type(saved) == "boolean" then return saved end
    return wakeDefaults[key] == true
end

function Chat:SetWakeSource(key, enabled)
    if wakeDefaults[key] == nil then return end
    settings.appearance.chat.wakeSources[key] = not not enabled
    RefreshNotificationSettings()
end

function Chat:ClearMessageWake()
    if original then
        original.messageDeadlines = {}
        Dock.CompactChat:ClearWake()
        Dock.Appearance:Apply()
    end
end

function Chat:SetNotificationHold(seconds, source)
    if source and wakeDefaults[source] == nil then return end
    local chat = settings.appearance.chat
    local previous = self:GetNotificationHold(source)
    if source then
        chat.wakeDurations[source] = seconds and NormalizeHold(seconds, chat.notificationHold, self.NotificationHoldLimits)
    else
        chat.notificationHold = NormalizeHold(seconds, defaultNotificationHold, self.NotificationHoldLimits)
    end
    if original then
        local now = GetTime()
        local change = self:GetNotificationHold(source) - previous
        local function Adjust(kind, deadline)
            if now < deadline and (source == kind or (not source and not chat.wakeDurations[kind])) then
                return deadline + change
            end
            return deadline
        end
        for _, deadlines in pairs(original.messageDeadlines) do
            for kind, deadline in pairs(deadlines) do deadlines[kind] = Adjust(kind, deadline) end
        end
        Dock.CompactChat:AdjustWakeDurations(Adjust)
    end
    RefreshNotificationSettings()
end

function Chat:SetCompactChannelLabelsEnabled(enabled)
    settings.appearance.chat.compactChannelLabels = not not enabled
    if original then Dock.Options:Refresh(settings) end
end

function Chat:SetPlayerLevelsEnabled(enabled)
    settings.appearance.chat.playerLevels = not not enabled
    if original then Dock.Options:Refresh(settings) end
end

function Chat:SetClassColoursEnabled(enabled)
    settings.appearance.chat.classColours = not not enabled
    if original then Dock.Options:Refresh(settings) end
end

function Chat:SetTabNotifications(key, enabled)
    for _, tab in ipairs(self:GetNotificationTabs()) do
        if tab.key == key then
            settings.appearance.chat.notificationTabs[key] = not not enabled
            if not enabled then original.messageDeadlines[key] = nil end
            RefreshNotificationSettings()
            return
        end
    end
end

function Chat:OnIncomingMessage(key, source)
    if original and key and self:NotificationsEnabled() then
        local deadlines = original.messageDeadlines[key] or {}
        original.messageDeadlines[key] = deadlines
        deadlines[source or "default"] = GetTime() + self:GetNotificationHold(source)
    end
end

local function HasRecentMessage()
    if not (original and Chat:NotificationsEnabled()) then return false end
    if Dock.CompactChat:IsShowingWakeFeed() then return true end
    local now, recent = GetTime(), false
    for key, deadlines in pairs(original.messageDeadlines) do
        for source, deadline in pairs(deadlines) do
            if now < deadline then recent = true else deadlines[source] = nil end
        end
        if not next(deadlines) then original.messageDeadlines[key] = nil end
    end
    return recent
end

local function ChattynatorIsTyping()
    local input = original and original.editBox
    return input and Dock.ChatDestination.InputActive(input)
end

local function WatchChattynatorMessages(frame)
    local tabs = frame.TabsBar
    if hookedMessageTabs[tabs] or type(tabs.ApplyFlashing) ~= "function" or not GetFramesRegisteredForEvent then return end
    -- The provider's message monitor is anonymous. Find it once among the guild chat listeners.
    local monitor
    for _, listener in ipairs({ GetFramesRegisteredForEvent("CHAT_MSG_GUILD") }) do
        if type(listener.GetMessageRaw) == "function" and type(listener.GetMessageProcessed) == "function" then
            monitor = listener
            break
        end
    end
    if not monitor then return end

    hookedMessageTabs[tabs] = true
    local function RefreshUnread()
        if not (original and original.editBox and original.frame == frame and next(original.unreadTabs)) then return end
        -- RefreshTabs can recycle a button into a different tab.
        local remaining = {}
        for _, tab in ipairs(ChattynatorNotificationTabs(frame)) do
            if not tab.selected and not tab.combat and original.unreadTabs[tab.unreadKey] then
                remaining[tab.unreadKey] = tab.button
            end
        end
        for key in pairs(original.unreadTabs) do ClearUnread(key) end
        for key, button in pairs(remaining) do MarkUnread(key, button) end
    end
    hooksecurefunc(tabs, "RefreshTabs", function()
        RefreshUnread()
        Dock.Options:RefreshChatTabChoices()
    end)
    for _, method in ipairs({ "SetTabSelectedOnly", "SetTabSelectedAndFilter" }) do
        if type(frame[method]) == "function" then hooksecurefunc(frame, method, RefreshUnread) end
    end
    -- Chattynator calls this for every delivery batch, even when tab flashing is disabled.
    hooksecurefunc(tabs, "ApplyFlashing", function(bar, newMessages)
        if not (original and original.editBox and original.frame.TabsBar == bar and newMessages and newMessages > 0) then return end
        local wakeEnabled = Chat:NotificationsEnabled()
        local candidates = ChattynatorNotificationTabs(original.frame)
        for index = 1, newMessages do
            local data = monitor:GetMessageRaw(index)
            local info = data and data.typeInfo
            local event = info and info.event
            local source = info and Dock.ChatFormat:WakeSource(event, info.type)
            if source then
                local wake = wakeEnabled and Chat:WakeSourceEnabled(source)
                local unread = Dock.ChatFormat:IsUnreadSource(source)
                for _, tab in ipairs(candidates) do
                    if not tab.combat and tab.filter and ((wake and tab.enabled) or (unread and not tab.selected)) then
                        local ok, matches = pcall(tab.filter, data)
                        if ok and not isSecret(matches) and matches then
                            if wake and tab.enabled then Chat:OnIncomingMessage(tab.key, source) end
                            if unread and not tab.selected then MarkUnread(tab.unreadKey, tab.button) end
                        end
                    end
                end
            end
        end
    end)
end

local function InputVisible(input)
    local visible = input:IsVisible()
    return isSecret(visible) or visible
end

local function NativeChatInputActive()
    local state = original and original.native
    if not state then return false end
    for frame in pairs(state.windows) do
        local input = frame.editBox
        if input and Dock.ChatDestination.InputActive(input) then return true end
        if input and InputVisible(input) then
            local draft = input:GetText()
            if isSecret(draft) or (type(draft) == "string" and draft ~= "") then return true end
        end
    end
end

local function ChatMenuIsOpen()
    local open = ChatFrameMenuButton:IsMenuOpen()
    return isSecret(open) or open
end

local function RestoreCompactInput(state)
    if not state.compactMouse then return end
    for frame, mouse in pairs(state.compactMouse) do
        if mouse.enabled ~= nil then frame:EnableMouse(mouse.enabled) end
        if mouse.click ~= nil then frame:SetMouseClickEnabled(mouse.click) end
        if mouse.motion ~= nil then frame:SetMouseMotionEnabled(mouse.motion) end
        if mouse.wheel ~= nil then frame:EnableMouseWheel(mouse.wheel) end
    end
    state.compactMouse = nil
end

local function BlockCompactInput(state)
    local blocked = {}
    local function Block(frame)
        if not frame or blocked[frame] or (frame.IsProtected and frame:IsProtected()) then return end
        local mouse = {}
        if frame.IsMouseClickEnabled and frame.IsMouseMotionEnabled then
            mouse.click = frame:IsMouseClickEnabled()
            mouse.motion = frame:IsMouseMotionEnabled()
            frame:SetMouseClickEnabled(false)
            frame:SetMouseMotionEnabled(false)
        else
            mouse.enabled = frame:IsMouseEnabled()
            frame:EnableMouse(false)
        end
        if frame.IsMouseWheelEnabled then
            mouse.wheel = frame:IsMouseWheelEnabled()
            frame:EnableMouseWheel(false)
        end
        blocked[frame] = mouse
    end
    for _, frame in pairs({ state.tabs, state.tabs.scrollFrame, state.tabs.overflowButton,
        state.menu, state.social, newTabButton, compactToggle, entryClickStrip }) do Block(frame) end
    for frame, window in pairs(state.windows) do
        Block(frame)
        Block(window.tab)
        Block(window.combatHeader)
    end
    state.compactMouse = blocked
end

function Chat:UpdateCompactChat(x, y, elapsed)
    local state = original and original.native
    if not state then return false end
    local immersive = Dock.Layout.ImmersiveActive(settings)
    if immersiveChat ~= immersive then RefreshCompactMode() end
    local compact, fullFade, retainHover = false
    if self:CanUseCompactChat() and (immersive or self:GetIdleMode() ~= "full") then
        local pinned = not immersive and self.pinnedOpen
        compact, fullFade, retainHover = Dock.CompactChat:Update(x, y, pinned or NativeChatInputActive() or ChatMenuIsOpen(),
            self:GetCompactFullHold(), elapsed)
    else
        Dock.CompactChat:ReadVisibleTab(FCFDock_GetSelectedWindow(state.tabs) or state.tabs.primary)
    end
    if state.compactInputDirty or compact ~= (state.compactMouse ~= nil) then
        RestoreCompactInput(state)
        if compact then BlockCompactInput(state) end
        state.compactInputDirty = nil
    end
    local owner, lines
    if compact then
        owner, lines = Dock.CompactChatView:CopySource()
    else
        owner = FCFDock_GetSelectedWindow(state.tabs) or state.tabs.primary
    end
    Dock.ChatControls:UpdateCopyHover(owner, lines, x, y)
    return compact, fullFade, retainHover
end

local function SetNativeChatAppearance(rect, tabs)
    local frames = { tabs }
    if nativeBody and nativeBody:IsShown() then frames[#frames + 1] = nativeBody end
    local docked = tabs.DOCKED_CHAT_FRAMES or { tabs.primary }
    for _, frame in ipairs(docked) do
        frames[#frames + 1] = frame
    end
    Dock.ChatFormat:SetWindows(docked, Chat:GetKeepMessagesVisible())
    Dock.Appearance:SetGroup("chat", rect, frames, NativeChatInputActive, HasRecentMessage)
end

local function ScaleToUI(frame)
    local scale, canvas = frame:GetEffectiveScale(), Dock.Canvas:GetEffectiveScale()
    if isSecret(scale) or isSecret(canvas) or not scale or not canvas or scale <= 0 or canvas <= 0 then return 1 end
    return scale / canvas
end

local function ReadHeight(region)
    local height = region:GetHeight()
    if not isSecret(height) and type(height) == "number" then return height end
end

local function AlignFriendToast()
    local state = original and original.friendToast
    if not state then return end
    local toast = state.frame
    local shown = toast:IsShown()
    if isSecret(shown) or not shown then return end
    local bottom = toast:GetBottom()
    if isSecret(bottom) or not bottom then return end
    local scale = ScaleToUI(toast)
    state.points = CapturePoints(toast)
    -- Keep Blizzard's vertical placement and align the toast with the left chat margin.
    RestorePoints(toast, {{ "BOTTOMLEFT", Dock.Canvas, "BOTTOMLEFT",
        friendToastInset / scale, bottom - Dock.Canvas:GetBottom() / scale }})
end

local function PlaceWindow(frame, rect, left, right, bottom, top)
    local width, height = rect.width - left - right, rect.height - bottom - top
    if width <= 0 or height <= 0 then return nil, "The left panel is too small for chat." end
    local scale = ScaleToUI(frame)
    local x, y = (rect.x + left) / scale, (rect.y + bottom) / scale
    width, height = width / scale, height / scale
    local point, parent, relative, actualX, actualY
    local count = frame:GetNumPoints()
    if isSecret(count) then return true end
    if count == 1 then point, parent, relative, actualX, actualY = frame:GetPoint(1) end
    -- Leave the current placement intact until WoW exposes the geometry again.
    if isSecret(point) or isSecret(parent) or isSecret(relative) or isSecret(actualX) or isSecret(actualY) then return true end
    if point ~= "BOTTOMLEFT" or parent ~= Dock.Canvas or relative ~= "BOTTOMLEFT"
        or math.abs(actualX - x) > 0.05 or math.abs(actualY - y) > 0.05 then
        RestorePoints(frame, {{ "BOTTOMLEFT", Dock.Canvas, "BOTTOMLEFT", x, y }})
    end
    local actualWidth, actualHeight = frame:GetSize()
    if isSecret(actualWidth) or isSecret(actualHeight) then return true end
    if math.abs(actualWidth - width) > 0.05 or math.abs(actualHeight - height) > 0.05 then
        frame:SetSize(width, height)
    end
    return true
end

local function RefreshNativeContent(state)
    local frame = state.tabs.primary
    if state.placing or (InCombatLockdown() and frame:IsProtected()) then return true end
    local bottom, inputVisible = state.bottomPadding, false
    for _, window in pairs(state.windows) do
        local input = window.input
        if input and InputVisible(input) then
            inputVisible = true
            bottom = math.max(bottom, (ReadHeight(input) or window.inputHeight or 24) * ScaleToUI(input)
                + state.inputBottomPadding + descenderClearance + 1)
        end
    end
    entryClickStrip:SetShown(not inputVisible)
    -- Blizzard already shortens the docked Combat Log to make room for its filters.
    local top = state.headerHeight + state.topPadding + 3 * ScaleToUI(frame)
    state.placing = true
    local moved, reason = PlaceWindow(frame, state.rect, state.leftPadding, state.rightPadding, bottom, top)
    state.placing = nil
    return moved, reason
end

local function QueueNativePlacement()
    local state = original and original.native
    if not state or not state.rect or state.placing or state.placementQueued then return end
    state.placementQueued = true
    C_Timer.After(0, function()
        state.placementQueued = nil
        if original and original.native == state then RefreshNativeContent(state) end
    end)
end

local function PlaceChattynator(frame, rect)
    local scale = ScaleToUI(frame)
    -- Chattynator measures its tabs against the window width before applying the tabs' left inset.
    local offset = select(4, frame.TabsBar:GetPoint(1))
    local tabInset = not isSecret(offset) and math.max(0, offset or 0) * scale or 0
    local previousWidth = frame:GetWidth()
    -- The tabs sit at the window's top edge. The provider's outside toolbar can open above it.
    local moved, reason = PlaceWindow(frame, rect, Chat:GetGeometryValue("left"),
        Chat:GetGeometryValue("right") + tabInset, Chat:GetGeometryValue("bottom"), Chat:GetGeometryValue("top"))
    if not moved then return nil, reason end

    local editBox = ChatFrame1EditBox
    local inputScale = ScaleToUI(editBox)
    editBox:ClearAllPoints()
    editBox:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 2 / inputScale, 0)
    editBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2 / inputScale, 0)
    -- Reserve the full scaled edit box height inside the window, even before it has focus.
    local messages = frame.ScrollingMessagesWrapper
    messages:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0,
        ((ReadHeight(editBox) or 24) * inputScale + 6) / ScaleToUI(messages))
    frame.ButtonsBar:Update()
    local width = frame:GetWidth()
    if not isSecret(width) and not isSecret(previousWidth) and math.abs(width - previousWidth) > 0.01 then
        frame.TabsBar:RefreshTabs()
    end
    return true
end

local function AddChatMenuItem(description, label, button)
    if button and button.Click then
        local item = description:CreateButton(label, function() button:Click() end)
        item:SetEnabled(button:IsEnabled())
    end
end

local function HideNewTabTooltip(button)
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local function UpdateNewTabButton(button)
    local enabled = FCF_CanOpenNewWindow()
    button:SetEnabled(enabled)
    for _, stroke in ipairs(button.plusStrokes) do
        stroke:SetAlpha(enabled and 1 or 0.4)
    end
end

local function CreateNewTabButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(controlSize, controlSize)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    local horizontal = button:CreateTexture(nil, "OVERLAY")
    local vertical = button:CreateTexture(nil, "OVERLAY")
    horizontal:SetSize(13, 2)
    vertical:SetSize(2, 13)
    button.plusStrokes = { horizontal, vertical }
    for _, stroke in ipairs(button.plusStrokes) do
        stroke:SetPoint("CENTER")
        Dock.Theme.Color(stroke, "SetColorTexture", "accent", 1, 0.84, 0.56)
    end
    button:SetMotionScriptsWhileDisabled(true)
    button:SetScript("OnClick", function(self)
        if FCF_CanOpenNewWindow() then FCF_NewChatWindow() end
        UpdateNewTabButton(self)
    end)
    button:HookScript("OnEnter", function(self)
        for _, stroke in ipairs(self.plusStrokes) do
            Dock.Theme.Color(stroke, "SetColorTexture", "highlight", 1, 0.95, 0.81)
        end
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        GameTooltip:SetText("New Tab")
        if not self:IsEnabled() then
            GameTooltip:AddLine("Close an existing chat tab to make room.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function(self)
        for _, stroke in ipairs(self.plusStrokes) do
            Dock.Theme.Color(stroke, "SetColorTexture", "accent", 1, 0.84, 0.56)
        end
        HideNewTabTooltip(self)
    end)
    button:HookScript("OnShow", function(self)
        self:RegisterEvent("UPDATE_CHAT_WINDOWS")
        self:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
        UpdateNewTabButton(self)
    end)
    button:SetScript("OnEvent", UpdateNewTabButton)
    button:HookScript("OnHide", function(self)
        self:UnregisterAllEvents()
        HideNewTabTooltip(self)
    end)
    button:Hide()
    return button
end

local function ShowTabBacking(owner)
    local backing = tabBackings[owner]
    if not backing then
        backing = CreateFrame("Frame", nil, owner, "BackdropTemplate")
        backing:EnableMouse(false)
        backing:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", 1, 0)
        backing:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", -1, 0)
        backing:SetHeight(25)
        tabBackings[owner] = backing
    end
    Dock.Theme.SetWindowSurface(backing, "chatTab", Dock.WindowSkins:IsEnabled("chat"))
    backing:SetFrameLevel(math.max(0, owner:GetFrameLevel() - 1))
    backing:Show()
    return backing
end

function Chat:RefreshWindowSkin()
    local show = Dock.WindowSkins:IsEnabled("chat")
    if nativeBody then Dock.Theme.SetWindowSurface(nativeBody, "chat", show) end
    for _, backing in pairs(tabBackings) do Dock.Theme.SetWindowSurface(backing, "chatTab", show) end
    local state = original and original.native
    if state then
        Dock.ChatControls:SetStyled(newTabButton, "add", show)
        Dock.ChatControls:SetStyled(state.menu, "menu", show)
        Dock.ChatControls:SetStyled(state.social, "social", show)
        RefreshCompactMode()
    end
end

local function SuppressChatTexture(window, region)
    if region then
        window.stockTextures[region] = { shown = region:IsShown(), atlas = region:GetAtlas(), file = region:GetTexture() }
        -- The native hover fade can show these regions again. Keep their
        -- anchors intact but clear their artwork for the docked window.
        region:SetTexture(nil)
        region:Hide()
    end
end

local function DimRegion(window, region, alpha)
    if region then
        window.stockAlpha[region] = region:GetAlpha()
        region:SetAlpha(window.stockAlpha[region] * alpha)
    end
end

local function KeepTabReadable(tab, alpha)
    -- The dock frame sets the panel opacity. Avoid a second fade on its tabs.
    if styledTabs[tab] and not isSecret(alpha) and alpha < 1 then tab:SetAlpha(1) end
end

local function PaintTabBacking(window)
    Dock.Theme.SetChatTabState(window.tabBacking, window.activeTab, window.hovered)
end

local function SetTabHovered(tab, hovered)
    local window = styledTabs[tab]
    if not window then return end
    window.hovered = hovered
    PaintTabBacking(window)
end

local function TintNativeInput(input)
    local colors = styledInputs[input]
    if not colors then return end
    for _, region in pairs({ input.focusLeft, input.focusMid, input.focusRight }) do
        colors[region] = { region:GetVertexColor() }
        Dock.Theme.Color(region, "SetVertexColor", "accent", 1, 0.59, 0.28)
    end
end

local function OnNativeInputVisibility(input)
    local state = original and original.native
    if state and state.rect and styledInputs[input] then
        RefreshNativeContent(state)
    end
end

local function StyleNativeInput(window)
    local input = window.input
    if not input then return end
    local name = input:GetName()
    if name then
        for _, suffix in ipairs({ "Left", "Mid", "Right" }) do
            DimRegion(window, _G[name .. suffix], 0)
        end
    end
    window.inputHeight, window.inputTrimHeights = ReadHeight(input), {}
    for _, region in pairs({ input.focusLeft, input.focusMid, input.focusRight }) do
        window.inputTrimHeights[region] = ReadHeight(region)
    end
    styledInputs[input] = {}
    TintNativeInput(input)
    if not hookedInputs[input] then
        -- Blizzard repaints these textures when the outgoing channel changes.
        if input.SetFocusRegionVertexColors then
            hooksecurefunc(input, "SetFocusRegionVertexColors", TintNativeInput)
        end
        input:HookScript("OnShow", OnNativeInputVisibility)
        input:HookScript("OnHide", OnNativeInputVisibility)
        hookedInputs[input] = true
    end
end

local function SizeNativeInput(window, extraHeight)
    local input = window.input
    local current = ReadHeight(input)
    if not current then return end
    window.inputHeight = window.inputHeight or current
    local _, fontSize = input:GetFont()
    local readableHeight = 24
    if not isSecret(fontSize) and type(fontSize) == "number" then
        readableHeight = math.max(readableHeight, math.ceil(fontSize + 9))
    end
    local baseHeight = math.min(window.inputHeight, readableHeight)
    local height = baseHeight + extraHeight / ScaleToUI(input)
    if current ~= height then input:SetHeight(height) end
    for region, stockHeight in pairs(window.inputTrimHeights) do
        local trimHeight = baseHeight < window.inputHeight and math.min(baseHeight, stockHeight) or stockHeight
        if extraHeight > 0 then trimHeight = height end
        local actual = ReadHeight(region)
        if actual and actual ~= trimHeight then region:SetHeight(trimHeight) end
    end
end

local function StyleDockedWindow(frame, window)
    window.originalFont = Dock.Fonts.Style(frame, "chat")
    window.inputFont = Dock.Fonts.Style(window.input, "chat")
    window.stockTextures, window.stockAlpha = {}, {}
    -- Blizzard anchors the newest line at the frame's bottom edge. Extend only
    -- the font clipping area so the descenders clear that edge.
    local clip = frame.FontStringContainer
    if clip then
        window.textClip, window.textClipPoints = clip, CapturePoints(clip)
        RestorePoints(clip, {
            { "TOPLEFT", frame, "TOPLEFT", 0, 0 },
            { "BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, -descenderClearance / ScaleToUI(clip) },
        })
    end
    local name = frame:GetName()
    if name then
        SuppressChatTexture(window, frame.Background)
        for _, suffix in ipairs(nativeBorderSuffixes) do
            SuppressChatTexture(window, _G[name .. suffix])
        end
        local tab = _G[name .. "Tab"]
        if tab then
            -- Keep the native tab and its click handling while replacing its trim.
            for _, key in ipairs({
                "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight",
                "HighlightLeft", "HighlightMiddle", "HighlightRight",
            }) do
                DimRegion(window, tab[key], 0)
            end
            window.tabBacking = ShowTabBacking(tab)
            window.tab, window.tabAlpha = tab, tab:GetAlpha()
            window.tabFont = Dock.Fonts.Style(tab.Text, "chat", true)
            styledTabs[tab] = window
            if not hookedTabs[tab] then
                hooksecurefunc(tab, "SetAlpha", KeepTabReadable)
                tab:HookScript("OnEnter", function(self) SetTabHovered(self, true) end)
                tab:HookScript("OnLeave", function(self) SetTabHovered(self, false) end)
                tab:HookScript("OnHide", function(self) SetTabHovered(self, false) end)
                hookedTabs[tab] = true
            end
        end
    end

    StyleNativeInput(window)
end

local function FitCombatLogHeader(frame, window, state, geometryChanged)
    local header = frame.CombatLogQuickButtonFrame
    if not header then return end

    local firstPlacement = not window.combatHeader
    if firstPlacement then
        window.combatHeader = header
        window.combatHeaderPoints = CapturePoints(header)
        -- The dock panel supplies the backdrop behind the native quick filters.
        local background = CombatLogQuickButtonFrame_CustomTexture
        if background and background:GetParent() == header then DimRegion(window, background, 0) end
        -- Keep native refiltering and status updates running without drawing its transient bar.
        local progress = CombatLogQuickButtonFrame_CustomProgressBar
        if progress and progress:GetParent() == header then DimRegion(window, progress, 0) end
    end
    if geometryChanged or firstPlacement then
        local scale = ScaleToUI(header)
        RestorePoints(header, {
            { "TOPLEFT", nativeBody, "TOPLEFT", state.leftPadding / scale, -2 / scale },
            { "TOPRIGHT", nativeBody, "TOPRIGHT", -state.rightPadding / scale, -2 / scale },
        })
    end
end

local function RestoreDockedWindow(frame, window)
    if window.tabFont then Dock.Fonts.Restore(window.tab.Text, window.tabFont) end
    if window.originalFont then Dock.Fonts.Restore(frame, window.originalFont) end
    if window.inputFont then Dock.Fonts.Restore(window.input, window.inputFont) end
    Dock.ChatDestination:Detach(window.input)
    if window.tabBacking then window.tabBacking:Hide() end
    if window.combatHeader then RestorePoints(window.combatHeader, window.combatHeaderPoints) end
    if window.textClip then RestorePoints(window.textClip, window.textClipPoints) end
    for region, stock in pairs(window.stockTextures) do
        if not region:GetTexture() and not region:GetAtlas() then
            if stock.atlas then region:SetAtlas(stock.atlas)
            elseif stock.file then region:SetTexture(stock.file) end
        end
        region:SetShown(stock.shown)
    end
    for region, alpha in pairs(window.stockAlpha) do region:SetAlpha(alpha) end
    if window.tab then
        styledTabs[window.tab] = nil
        if FCFTab_UpdateAlpha then FCFTab_UpdateAlpha(frame) else window.tab:SetAlpha(window.tabAlpha) end
    end
    if window.clamped then frame:SetClampedToScreen(true) end
    if window.input then
        local colors = styledInputs[window.input]
        styledInputs[window.input] = nil
        for region, color in pairs(colors or {}) do
            Dock.Theme.UnbindColor(region)
            region:SetVertexColor(unpack(color))
        end
        if window.inputHeight then
            window.input:SetHeight(window.inputHeight)
            for region, height in pairs(window.inputTrimHeights) do region:SetHeight(height) end
        end
        RestorePoints(window.input, window.inputPoints)
    end
    for control, parent in pairs(window.scrollParents) do
        if control:GetParent() == hiddenControls then control:SetParent(parent) end
    end
    local rail = window.rail
    if window.railParent and rail:GetParent() == hiddenControls then
        rail:SetParent(window.railParent)
    end
end

local function UpdateTabAppearance(state, selected)
    for frame, window in pairs(state.windows) do
        local active = frame == selected
        local tab = window.tabBacking
        if tab and window.activeTab ~= active then
            window.activeTab = active
            PaintTabBacking(window)
            KeepTabReadable(window.tab, window.tab:GetAlpha())
        end
    end
end

local function AlignNativeTabs(state)
    local tabs = state.tabs
    local scrollChild = tabs.scrollFrame and tabs.scrollFrame:GetScrollChild()
    local reference = tabs.primary and _G[tabs.primary:GetName() .. "Tab"]
    if not scrollChild or not reference or not tabs.primary.isStaticDocked then return end

    -- Blizzard chains the scrollable tabs to the first one. Correct only its
    -- vertical offset so native horizontal scrolling and overflow still work.
    for _, frame in ipairs(tabs.DOCKED_CHAT_FRAMES or { tabs.primary }) do
        if not frame.isStaticDocked then
            local name = frame:GetName()
            local tab = name and _G[name .. "Tab"]
            if not tab or tab:GetNumPoints() ~= 1 or (InCombatLockdown() and tab:IsProtected()) then return end
            local point, relative, anchor, x, y = tab:GetPoint(1)
            if point ~= "LEFT" or relative ~= scrollChild or anchor ~= "LEFT" then return end
            local baseline, bottom = reference:GetBottom(), tab:GetBottom()
            if isSecret(baseline) or isSecret(bottom) or not baseline or not bottom then return end
            local delta = baseline * reference:GetEffectiveScale() / tab:GetEffectiveScale() - bottom
            if math.abs(delta) > 0.01 then
                local previous = state.tabAlignment
                local originalY = previous and previous.tab == tab and previous.applied == y and previous.original or y
                state.tabAlignment = { tab = tab, parent = relative, original = originalY, applied = y + delta }
                RestorePoints(tab, { { point, relative, anchor, x, y + delta } })
            end
            return
        end
    end
end

local function SafeTabValue(value)
    return not isSecret(value) and type(value) == "number"
end

-- Blizzard budgets at least 60 units per dynamic tab, even when its label
-- only needs 40. Crossing that threshold can turn two short tabs into one
-- visible double-width slot. Only reclaim the row if every ordinary tab fits.
local function RecoverNativeTabSpace(state)
    local dock = state.tabs
    local scroll, overflow, hint = dock.scrollFrame, dock.overflowButton, dock.RightTabHint
    if not (scroll and overflow and hint and overflow.list and dock.DOCKED_CHAT_FRAMES)
        or not InputUtil or not InputUtil.IsGamepadUIEnabled or InputUtil.IsGamepadUIEnabled() then return end

    local dockRight, scrollLeft = dock:GetRight(), scroll:GetLeft()
    local dockScale, scrollScale = dock:GetEffectiveScale(), scroll:GetEffectiveScale()
    local oldWidth = scroll:GetWidth()
    if not (SafeTabValue(dockRight) and SafeTabValue(scrollLeft)
        and SafeTabValue(dockScale) and SafeTabValue(scrollScale) and scrollScale > 0
        and SafeTabValue(oldWidth) and oldWidth > 0) then return end
    local available = dockRight * dockScale / scrollScale - scrollLeft
    local entries, needed = {}, 0
    for _, frame in ipairs(dock.DOCKED_CHAT_FRAMES) do
        if isSecret(frame.isStaticDocked) or isSecret(frame.isTemporary) then return end
        if not frame.isStaticDocked then
            -- Do not measure private whisper titles, temporary or protected tabs.
            local window = state.windows[frame]
            local tab = window and window.tab
            if frame.isTemporary or not tab or not tab.Text or not tab.Left or not tab.Right
                or (tab.IsForbidden and tab:IsForbidden()) or tab:IsProtected() then return end
            local target, kind = frame.chatTarget, frame.chatType
            if isSecret(target) or isSecret(kind)
                or (target and (kind == "WHISPER" or kind == "BN_WHISPER")) then return end
            local label = tab.Text:GetText()
            if isSecret(label) or type(label) ~= "string" or label == "" then return end
            local textWidth = tab.Text:GetUnboundedStringWidth()
            local left, right = tab.Left:GetWidth(), tab.Right:GetWidth()
            local padding, scale = tab.sizePadding, tab:GetEffectiveScale()
            if isSecret(padding) then return end
            padding = padding or 0
            if not (SafeTabValue(textWidth) and SafeTabValue(left) and SafeTabValue(right)
                and SafeTabValue(padding) and SafeTabValue(scale) and math.abs(scale - scrollScale) < 0.001) then return end
            -- Match PanelTemplates_TabResize's sides padding and minimum width.
            local width = math.ceil(math.max(textWidth + 20 + padding, left + right))
            needed = needed + width + (#entries > 0 and 1 or 0)
            entries[#entries + 1] = { tab = tab, width = width, padding = padding }
        end
    end
    if #entries == 0 or needed > available - 1 then return end

    for _, entry in ipairs(entries) do
        PanelTemplates_TabResize(entry.tab, entry.padding, entry.width)
    end
    -- Mirror Blizzard's non-overflow branch and keep all dynamic indices visible
    -- to its scroll/drag calculations, including an in-progress native resize.
    scroll:SetPoint("BOTTOMRIGHT")
    scroll.dynTabSize = math.min(oldWidth, available) / (#entries + 0.01)
    scroll:SetScript("OnUpdate", nil)
    scroll:SetHorizontalScroll(0)
    overflow.list:Hide()
    overflow:Hide()
    hint:ClearAllPoints()
    hint:SetPoint("BOTTOMLEFT", entries[#entries].tab, "BOTTOMRIGHT", 1, 0)
end

local function FitNativeTabLabels(state)
    if InCombatLockdown() then return end
    local overflow = state.tabs.overflowButton
    if not (PanelTemplates_TabResize and overflow) then return end
    local shown = overflow:IsShown()
    if isSecret(shown) then return end
    if shown then
        return RecoverNativeTabSpace(state)
    end

    -- Keep native widths when the dock needs its equal-width scrolling slots.
    for frame, window in pairs(state.windows) do
        local tab = window.tab
        if tab and tab.Text and not tab:IsProtected()
            and not isSecret(frame.isStaticDocked) and not isSecret(frame.isTemporary)
            and not frame.isStaticDocked and not frame.isTemporary then
            local label = tab.Text:GetText()
            local width, padding = tab:GetWidth(), tab.sizePadding
            if not isSecret(label) and type(label) == "string" and label ~= ""
                and SafeTabValue(width) and not isSecret(padding) then
                PanelTemplates_TabResize(tab, padding or 0, nil, nil, width)
            end
        end
    end
end

local function RefreshDockedWindows(geometryChanged, nativeLayout)
    local state = original and original.native
    if not state or not state.rect then return end
    AlignNativeTabs(state)
    local frame = state.tabs.primary
    local selected = FCFDock_GetSelectedWindow(state.tabs) or frame
    if InCombatLockdown() then
        UpdateTabAppearance(state, selected)
        return RefreshNativeContent(state)
    end
    local docked = {}
    local membershipChanged = false
    for _, frame in ipairs(state.tabs.DOCKED_CHAT_FRAMES or { state.tabs.primary }) do
        docked[frame] = true
        local window = state.windows[frame]
        local firstPlacement = not window
        if firstPlacement then
            membershipChanged = true
            local input = frame.editBox
            window = {
                clamped = frame:IsClampedToScreen(),
                input = input, inputPoints = input and CapturePoints(input),
                scrollParents = {},
            }
            state.windows[frame] = window
            Dock.ChatDestination:Attach(input, frame)
            StyleDockedWindow(frame, window)
            -- The native chat refresh can show the scroll controls again.
            -- Keep their bindings intact and suppress only their presentation.
            for _, control in pairs({ frame.ScrollBar, frame.ScrollToBottomButton }) do
                window.scrollParents[control] = control:GetParent()
                control:SetParent(hiddenControls)
            end
        end
        -- Edit Mode's clamp includes the old 32-unit left control rail.
        -- The dock already keeps this viewport inside the screen.
        if frame:IsClampedToScreen() then frame:SetClampedToScreen(false) end
        local rail = frame.buttonFrame
        if rail and rail:GetParent() ~= hiddenControls then
            window.rail, window.railParent = rail, rail:GetParent()
            rail:SetParent(hiddenControls)
        end
        if window.input and (firstPlacement or geometryChanged) then
            local inputScale = ScaleToUI(window.input)
            SizeNativeInput(window, state.extraInputHeight)
            RestorePoints(window.input, {
                { "BOTTOMLEFT", nativeBody, "BOTTOMLEFT", state.leftPadding / inputScale, state.inputBottomPadding / inputScale },
                { "BOTTOMRIGHT", nativeBody, "BOTTOMRIGHT", -state.rightPadding / inputScale, state.inputBottomPadding / inputScale },
            })
        end
        FitCombatLogHeader(frame, window, state, geometryChanged)
    end
    for frame, window in pairs(state.windows) do
        if not docked[frame] then
            membershipChanged = true
            RestoreDockedWindow(frame, window)
            state.windows[frame] = nil
        end
    end

    UpdateTabAppearance(state, selected)
    if nativeLayout then FitNativeTabLabels(state) end
    local moved, reason = RefreshNativeContent(state)
    if not moved then return nil, reason end
    if geometryChanged or membershipChanged then SetNativeChatAppearance(state.rect, state.tabs) end
    return true
end

local function CaptureNativeControls()
    local menu, tabs = ChatFrameMenuButton, GENERAL_CHAT_DOCK
    local menuWidth, menuHeight = menu:GetSize()
    local state = {
        menu = menu, menuParent = menu:GetParent(), menuPoints = CapturePoints(menu),
        menuWidth = menuWidth, menuHeight = menuHeight,
        tabs = tabs, tabPoints = CapturePoints(tabs), tuckedParents = {}, windows = {},
    }
    if hooksecurefunc and ChatAlertFrame and ChatAlertFrame.UpdateAnchors
        and QuickJoinToastButton and QuickJoinToastButton.SetToastDirection then
        state.alerts, state.social = ChatAlertFrame, QuickJoinToastButton
        state.socialPoints, state.toastDirection = CapturePoints(state.social), state.social.isOnRight
        state.socialWidth, state.socialHeight = state.social:GetSize()
    end

    -- The channels button lives in the rail. Voice controls anchor to it but
    -- have their own parents, so retain their native visibility separately.
    for _, control in pairs({ ChatFrameToggleVoiceDeafenButton, ChatFrameToggleVoiceMuteButton }) do
        state.tuckedParents[control] = control:GetParent()
    end
    return state
end

local function AlignSocialButton(alerts)
    local state = original and original.native
    if not state or state.alerts ~= alerts or state.menu:GetParent() ~= nativeHeader
        or not state.social:IsShown() then return end
    -- The native alert stack can re-anchor Social as toasts change.
    RestorePoints(state.social, {{ "LEFT", state.menu, "RIGHT", controlGap / ScaleToUI(state.social), 0 }})
end

local function WatchChatAlerts(alerts)
    if chatAlertsHooked then return end
    hooksecurefunc(alerts, "UpdateAnchors", function(self)
        AlignSocialButton(self)
        AlignFriendToast()
    end)
    chatAlertsHooked = true
end

local function WatchFriendToast(saved)
    local toast, alerts = BNToastFrame, ChatAlertFrame
    if not (toast and alerts and alerts.UpdateAnchors and hooksecurefunc) then return end
    saved.friendToast = { frame = toast }
    WatchChatAlerts(alerts)
    if not friendToastHooked then
        toast:HookScript("OnShow", function(self)
            local state = original and original.friendToast
            if state and state.frame == self then alerts:UpdateAnchors() end
        end)
        friendToastHooked = true
    end
    if toast:IsShown() then alerts:UpdateAnchors() end
end

local function PlaceNativeChat(saved, rect)
    local frame = saved.frame
    local state = saved.native
    if not state then
        state = CaptureNativeControls()
        saved.native = state
    end
    if not nativeHeader then
        nativeHeader = CreateFrame("Frame", nil, Dock.Canvas)
        nativeBody = CreateFrame("Frame", nil, Dock.Canvas, "BackdropTemplate")
        nativeBody:SetFrameStrata("BACKGROUND")
        nativeBody:EnableMouse(false)
        nativeBody:Hide()
        Dock.Theme.SetWindowSurface(nativeBody, "chat", Dock.WindowSkins:IsEnabled("chat"))
        entryClickStrip = CreateFrame("Button", nil, nativeBody)
        entryClickStrip:EnableMouse(ChatFrameUtil and type(ChatFrameUtil.OpenChat) == "function" or false)
        entryClickStrip:SetScript("OnClick", function()
            local chosen = FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK) or GENERAL_CHAT_DOCK.primary
            ChatFrameUtil.OpenChat("", chosen)
        end)
        newTabButton = CreateNewTabButton(nativeHeader)
        compactToggle = Dock.ChatControls:CreateCompactToggle(nativeHeader)
        hiddenControls = CreateFrame("Frame", nil, Dock.Canvas)
        hiddenControls:Hide()
        -- A native layout restore can move the message viewport after the tabs settle.
        hooksecurefunc(frame, "SetPoint", QueueNativePlacement)
        frame:HookScript("OnSizeChanged", QueueNativePlacement)
        hiddenControls:RegisterEvent("PLAYER_REGEN_ENABLED")
        hiddenControls:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
        hiddenControls:RegisterEvent("PLAYER_ENTERING_WORLD")
        hiddenControls:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_ENABLED" then RefreshDockedWindows() end
            QueueNativePlacement()
        end)
    end

    local menu, tabs = state.menu, state.tabs
    local chatScale, menuScale, tabScale = ScaleToUI(frame), menu:GetScale(), ScaleToUI(tabs)

    -- Keep the tabs and message text on the same interior line.
    local leftPadding = math.max(Chat:GetGeometryValue("left"), 2 * chatScale, 2 * tabScale)
    local rightPadding = Chat:GetGeometryValue("right")
    local bottomPadding = Chat:GetGeometryValue("bottom")
    local newTabScale = ScaleToUI(newTabButton)
    local menuRightInset = state.social and controlSize + controlGap or 0
    local trayWidth = menuRightInset + 2 * controlSize + controlGap
    local headerWidth = rect.width - leftPadding - rightPadding
    if headerWidth <= trayWidth + 8 then return nil, "The left panel is too narrow for the chat header." end
    local showCompactToggle = Chat:CanUseCompactChat() and headerWidth > trayWidth + controlSize + controlGap + 8
    if showCompactToggle then trayWidth = trayWidth + controlSize + controlGap end
    local headerHeight = math.max((tabs:GetHeight() + 6) * tabScale, controlSize)
    Dock.Place(nativeHeader, {
        x = rect.x + leftPadding, y = rect.y + rect.height - headerHeight - 2,
        width = headerWidth, height = headerHeight,
    })
    Dock.Place(nativeBody, {
        x = rect.x, y = rect.y, width = rect.width, height = rect.height - headerHeight - 1,
    })
    nativeBody:Show()
    RestorePoints(entryClickStrip, {
        { "BOTTOMLEFT", nativeBody, "BOTTOMLEFT", leftPadding, 0 },
        { "BOTTOMRIGHT", nativeBody, "BOTTOMRIGHT", -rightPadding, 0 },
    })
    entryClickStrip:SetHeight(bottomPadding)
    RestorePoints(tabs, {
        { "BOTTOMLEFT", nativeHeader, "BOTTOMLEFT", 0, 0 },
        { "BOTTOMRIGHT", nativeHeader, "BOTTOMRIGHT", -(trayWidth + 8) / tabScale, 0 },
    })

    if menu:GetParent() ~= nativeHeader then menu:SetParent(nativeHeader) end
    menu:SetSize(controlSize / menuScale, controlSize / menuScale)
    newTabButton:SetSize(controlSize / newTabScale, controlSize / newTabScale)
    RestorePoints(menu, {{ "RIGHT", nativeHeader, "RIGHT", -menuRightInset / menuScale, 0 }})
    RestorePoints(newTabButton, {{ "RIGHT", menu, "LEFT", -controlGap / newTabScale, 0 }})
    newTabButton:Show()
    compactToggle:SetSize(controlSize, controlSize)
    RestorePoints(compactToggle, {{ "RIGHT", newTabButton, "LEFT", -controlGap, 0 }})
    compactToggle:SetShown(showCompactToggle)
    for control in pairs(state.tuckedParents) do
        if control:GetParent() ~= hiddenControls then control:SetParent(hiddenControls) end
    end
    if state.social then
        local socialScale = ScaleToUI(state.social)
        state.social:SetSize(controlSize / socialScale, controlSize / socialScale)
        WatchChatAlerts(state.alerts)
        local toast = state.social.Toast
        state.social:SetToastDirection(not toast or rect.x + rect.width >= toast:GetWidth() * ScaleToUI(toast))
        state.alerts:UpdateAnchors()
    end
    if not state.menuHandle then
        state.menuHandle = Menu.ModifyMenu("MENU_CHAT_SHORTCUTS", function(owner, description)
            if owner ~= menu or original ~= saved then return end
            description:CreateButton("Copy chat", function()
                Dock.ChatControls:CopyTab(FCFDock_GetSelectedWindow(tabs) or tabs.primary)
            end)
            description:CreateButton("Jump to Latest", function()
                local selected = FCFDock_GetSelectedWindow(tabs) or tabs.primary
                selected:ScrollToBottom()
            end)
            AddChatMenuItem(description, "Chat Channels", ChatFrameChannelButton)
            local deafen, mute = ChatFrameToggleVoiceDeafenButton, ChatFrameToggleVoiceMuteButton
            if deafen and deafen:IsShown() then AddChatMenuItem(description, "Toggle Voice Deafen", deafen) end
            if mute and mute:IsShown() then AddChatMenuItem(description, "Toggle Voice Mute", mute) end
        end)
    end
    if not state.fontMenuHandle and CHAT_FONT_HEIGHTS and FCF_SetChatWindowFontSize and MenuUtil and MenuUtil.CreateRadio then
        state.fontMenuHandle = Menu.ModifyMenu("MENU_FCF_TAB", function(owner, description)
            local frame = FCF_GetChatFrameByID(owner:GetID())
            if state.windows[frame] then
                Dock.ChatFormat:AddFontSizeChoices(frame, description)
                description:CreateButton("Copy chat", function() Dock.ChatControls:CopyTab(frame) end)
            end
        end)
    end

    state.rect, state.headerHeight = rect, headerHeight
    state.leftPadding, state.rightPadding = leftPadding, rightPadding
    state.bottomPadding, state.topPadding = bottomPadding, Chat:GetGeometryValue("top")
    state.inputBottomPadding = editBoxBottomPadding + math.max(0, bottomPadding - nativeIdleBottom)
    state.extraInputHeight = Chat:GetGeometryValue("inputHeight")
    local moved, reason = RefreshDockedWindows(true)
    if moved then
        Chat:RefreshWindowSkin()
        Dock.Appearance:SetGroup("chatControls", rect, { newTabButton, menu, compactToggle, state.social }, ChatMenuIsOpen)
        FCFDock_OnPrimarySizeChanged(tabs)
        local overflow = tabs.overflowButton
        if overflow then
            state.overflowLevel = state.overflowLevel or overflow:GetFrameLevel()
            state.overflowStrata = state.overflowStrata or overflow:GetFrameStrata()
            overflow:SetFrameStrata("HIGH")
            local level = math.max(menu:GetFrameLevel(), compactToggle:GetFrameLevel(), newTabButton:GetFrameLevel())
            for _, window in pairs(state.windows) do
                if window.tab then level = math.max(level, window.tab:GetFrameLevel()) end
            end
            overflow:SetFrameLevel(math.max(state.overflowLevel, level + 2))
        end
    end
    return moved, reason
end

local function RestoreNativeChat(state)
    Dock.ChatControls:SetStyled(newTabButton, "add", false)
    Dock.ChatControls:SetStyled(state.menu, "menu", false)
    Dock.ChatControls:SetStyled(state.social, "social", false)
    if nativeBody then nativeBody:Hide() end
    if newTabButton then newTabButton:Hide() end
    if compactToggle then compactToggle:Hide() end
    if state.menuHandle then state.menuHandle:Unregister() end
    if state.fontMenuHandle then state.fontMenuHandle:Unregister() end
    if state.menu.CloseMenu then state.menu:CloseMenu() end
    for control, parent in pairs(state.tuckedParents) do
        if control:GetParent() == hiddenControls then control:SetParent(parent) end
    end
    for frame, window in pairs(state.windows) do
        RestoreDockedWindow(frame, window)
    end
    if state.menu:GetParent() == nativeHeader then
        state.menu:SetParent(state.menuParent)
        RestorePoints(state.menu, state.menuPoints)
    end
    state.menu:SetSize(state.menuWidth, state.menuHeight)
    if state.alerts then
        state.social:SetSize(state.socialWidth, state.socialHeight)
        state.social:SetToastDirection(state.toastDirection)
        RestorePoints(state.social, state.socialPoints)
        state.alerts:UpdateAnchors()
    end
    if state.overflowLevel and state.tabs.overflowButton then
        state.tabs.overflowButton:SetFrameStrata(state.overflowStrata)
        state.tabs.overflowButton:SetFrameLevel(state.overflowLevel)
    end
    RestorePoints(state.tabs, state.tabPoints)
    local align = state.tabAlignment
    if align and align.tab:GetNumPoints() == 1 then
        local point, parent, anchor, x, y = align.tab:GetPoint(1)
        if point == "LEFT" and parent == align.parent and anchor == "LEFT" and y == align.applied then
            RestorePoints(align.tab, { { point, parent, anchor, x, align.original } })
        end
    end
    FCFDock_OnPrimarySizeChanged(state.tabs)
end

function Chat:Apply(layout)
    if InCombatLockdown() then return nil, "Chat can only move outside combat." end
    local rect = layout.chat
    if not rect then return nil, "The left chat panel is unavailable." end
    local providerLoaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Chattynator")
    local frame
    if providerLoaded then
        frame = ChattynatorWindow()
        if not frame then return nil, "This Chattynator window layout is unavailable." end
    else
        frame = ChatFrame1
        if not (frame and GENERAL_CHAT_DOCK and GENERAL_CHAT_DOCK.primary == frame and frame.editBox) then
            return nil, "The native chat dock is unavailable."
        end
    end
    if original and original.frame ~= frame then
        local restored, reason = self:Relinquish()
        if not restored then return nil, reason end
    end
    if not original then
        local width, height = frame:GetSize()
        original = { frame = frame, width = width, height = height, points = CapturePoints(frame),
            messageDeadlines = {}, unreadTabs = {} }
        WatchFriendToast(original)
        if providerLoaded then
            original.editBox, original.messages = ChatFrame1EditBox, frame.ScrollingMessagesWrapper
            Dock.ChatDestination:Attach(original.editBox, ChatFrame1)
            original.inputPoints = CapturePoints(original.editBox)
            original.messagePoints = CapturePoints(original.messages)
            original.savePosition, original.saveSize = frame.SavePosition, frame.SaveSize
            -- Size changes and tab drags both call these provider methods. Keep dock geometry out of the profile.
            frame.SavePosition, frame.SaveSize = IgnoreGeometrySave, IgnoreGeometrySave
        end
    end
    if not providerLoaded and not nativeTabsHooked and FCFDock_UpdateTabs then
        hooksecurefunc("FCFDock_UpdateTabs", function(dock)
            if original and not original.editBox and dock == GENERAL_CHAT_DOCK then
                RefreshNativeUnread(dock)
                RefreshDockedWindows(nil, true)
                if original.native and (Dock.Layout.ImmersiveActive(settings) or Chat:GetIdleMode() ~= "full")
                    and Chat:CanUseCompactChat() then
                    original.native.compactInputDirty = true
                    RefreshCompactTabs()
                end
                Dock.Options:RefreshChatTabChoices()
            end
        end)
        nativeTabsHooked = true
    end
    if not providerLoaded and not nativeFontHooked and frame.SetFont then
        hooksecurefunc(frame, "SetFont", function() Dock.CompactChat:RefreshFeedFont() end)
        nativeFontHooked = true
    end
    Dock.ChatFormat:WatchCombatLog()
    if providerLoaded then
        local moved, reason = PlaceChattynator(frame, rect)
        if moved then
            WatchChattynatorMessages(frame)
            Dock.Appearance:SetGroup("chat", rect, { frame }, ChattynatorIsTyping, HasRecentMessage)
            Dock.Appearance:SetGroup("chatControls", nil, {})
        end
        return moved, reason
    end
    if frame.buttonFrame and ChatFrameMenuButton and Menu and Menu.ModifyMenu and FCFDock_OnPrimarySizeChanged then
        original.compactTracker = layout.info
        return PlaceNativeChat(original, rect)
    end

    -- Native tabs and docked windows follow ChatFrame1. Leave room for the edit box,
    -- scrollbar and the chat controls on whichever side Blizzard placed them.
    local scale = ScaleToUI(frame)
    local buttonsRight = frame.buttonSide == "right"
    local moved, reason = PlaceWindow(frame, rect,
        (buttonsRight and 12 or 42) * scale, (buttonsRight and 62 or 30) * scale,
        ((ReadHeight(frame.editBox) or 24) + 9) * ScaleToUI(frame.editBox),
        ((ReadHeight(GENERAL_CHAT_DOCK) or 22) + 10) * scale)
    if moved then
        SetNativeChatAppearance(rect, GENERAL_CHAT_DOCK)
        Dock.Appearance:SetGroup("chatControls", nil, {})
    end
    return moved, reason
end

function Chat:Relinquish()
    Dock.ChatControls:CloseCopy()
    if not original then return true end
    if InCombatLockdown() then return nil, "Chat can be restored when combat ends." end
    Dock.ChatFormat:SetWindows({})
    for key in pairs(original.unreadTabs) do ClearUnread(key) end
    local state = original
    local frame = state.frame
    local native = state.native
    Dock.ChatDestination:Detach(state.editBox)
    Dock.CompactChat:Detach(true)
    if native then RestoreCompactInput(native) end
    local friendToast = state.friendToast
    state.friendToast = nil
    state.native = nil
    local ok, reason = pcall(function()
        if friendToast and friendToast.points then RestorePoints(friendToast.frame, friendToast.points) end
        RestorePoints(frame, state.points)
        frame:SetSize(state.width, state.height)
        if state.editBox then
            RestorePoints(state.editBox, state.inputPoints)
            RestorePoints(state.messages, state.messagePoints)
            frame.ButtonsBar:Update()
            frame.TabsBar:RefreshTabs()
        end
    end)
    if native then
        local restored, nativeReason = pcall(RestoreNativeChat, native)
        if ok and not restored then ok, reason = false, nativeReason end
    end
    if frame.SavePosition == IgnoreGeometrySave then frame.SavePosition = state.savePosition end
    if frame.SaveSize == IgnoreGeometrySave then frame.SaveSize = state.saveSize end
    original = nil
    if not ok then return nil, tostring(reason) end
    return true
end
