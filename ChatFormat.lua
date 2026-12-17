local _, Dock = ...
local ChatFormat = {}
Dock.ChatFormat = ChatFormat

local windows = {}
local isSecret = issecretvalue or function() return false end
local sourcesByID, combatLogWatchStarted
local senderFilterRegistered
local playerMessages = {
    CHAT_MSG_SAY = true, CHAT_MSG_YELL = true, CHAT_MSG_CHANNEL = true,
    CHAT_MSG_GUILD = true, CHAT_MSG_OFFICER = true,
    CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true,
    CHAT_MSG_RAID = true, CHAT_MSG_RAID_LEADER = true, CHAT_MSG_RAID_WARNING = true,
    CHAT_MSG_INSTANCE_CHAT = true, CHAT_MSG_INSTANCE_CHAT_LEADER = true,
    CHAT_MSG_WHISPER = true, CHAT_MSG_WHISPER_INFORM = true,
}
local compactChannels = {
    CHAT_MSG_GUILD = "",
    CHAT_MSG_OFFICER = "O",
    CHAT_MSG_PARTY = "P",
    CHAT_MSG_PARTY_LEADER = "PL",
    CHAT_MSG_RAID = "R",
    CHAT_MSG_RAID_LEADER = "RL",
    CHAT_MSG_INSTANCE_CHAT = "I",
    CHAT_MSG_INSTANCE_CHAT_LEADER = "IL",
}

function ChatFormat:SupportsSenderFormatting()
    return ChatFrameUtil and ChatFrameUtil.AddSenderNameFilter and ChatFrameUtil.RemoveSenderNameFilter
        and type(GetPlayerInfoByGUID) == "function"
end

local function FormatSender(event, name, ...)
    if isSecret(event) or not playerMessages[event] or isSecret(name) or type(name) ~= "string" then return end
    local chat = Dock.Chat
    local showLevel, classColours = chat:PlayerLevelsEnabled(), chat:ClassColoursEnabled()
    if not (showLevel or classColours) then return end

    local guid = select(12, ...)
    if isSecret(guid) or type(guid) ~= "string" or guid:sub(1, 7) ~= "Player-" then return end
    local _, class, _, _, _, _, _, level = GetPlayerInfoByGUID(guid)
    if showLevel and not isSecret(level) and type(level) == "number" and level > 0 then
        local colour = name:match("^|c%x%x%x%x%x%x%x%x") or name:match("^|cn[%w_]+:") or ""
        local text = name:sub(#colour + 1)
        if not text:match("^%d+:") then name = colour .. level .. ":" .. text end
    end
    if classColours and not isSecret(class) and class and not name:find("|c", 1, true) then
        local colour = C_ClassColor.GetClassColor(class)
        if colour then name = colour:WrapTextInColorCode(name) end
    end
    return name
end

-- Extend Blizzard's existing tab menu, including choices another addon has already inserted.
function ChatFormat:AddFontSizeChoices(frame, root)
    local minimum, maximum = CHAT_FONT_HEIGHTS[1], CHAT_FONT_HEIGHTS[#CHAT_FONT_HEIGHTS]
    for _, submenu in root:EnumerateElementDescriptions() do
        local entries = {}
        for index, choice in submenu:EnumerateElementDescriptions() do
            local size = choice:GetData()
            if choice.IsRadio and choice:IsRadio() and type(size) == "number" then entries[size] = index end
        end
        if entries[minimum] and entries[maximum] then
            local function IsSelected(size)
                local _, height = frame:GetFont()
                return not isSecret(height) and type(height) == "number" and math.floor(height + 0.5) == size
            end
            local function Select(size)
                FCF_SetChatWindowFontSize(nil, frame, size)
            end
            -- Insert from the end so the recorded positions of earlier choices stay valid.
            local before = entries[maximum]
            for size = maximum - 1, minimum + 1, -1 do
                if entries[size] then
                    before = entries[size]
                else
                    submenu:Insert(MenuUtil.CreateRadio(FONT_SIZE_TEMPLATE:format(size), IsSelected, Select, size), before)
                end
            end
            return
        end
    end
end

function ChatFormat:IsCombatMessage(kind)
    if isSecret(kind) or type(kind) ~= "string" then return false end
    return kind:sub(1, 7) == "COMBAT_" or kind:sub(1, 10) == "COMBATLOG_" or kind:sub(1, 6) == "SPELL_"
        or kind:sub(1, 11) == "PET_BATTLE_" or kind:sub(1, 10) == "RAID_BOSS_"
        or kind == "COMBATLOG" or kind == "QUEST_BOSS_EMOTE" or kind == "ENCOUNTER_EVENT"
end

function ChatFormat:IsCombatWindow(frame)
    return frame and (frame == COMBATLOG or frame == ChatFrame2 or frame.CombatLogQuickButtonFrame ~= nil)
end

local sourcesByKind = {
    WHISPER = "whisper", WHISPER_INFORM = "whisper", BN_WHISPER = "whisper", BN_WHISPER_INFORM = "whisper",
    REPLY = "whisper", AFK = "whisper", DND = "whisper",
    LOOT = "loot", MONEY = "loot", CURRENCY = "loot", GUILD_ITEM_LOOTED = "loot",
    SYSTEM = "system", SKILL = "system", ACHIEVEMENT = "system", GUILD_ACHIEVEMENT = "system",
    PLAYER_LEVEL_UP = "system", PLAYER_LEVEL_CHANGED = "system",
    COMBAT_XP_GAIN = "xp", COMBAT_FACTION_CHANGE = "xp", COMBAT_HONOR_GAIN = "xp",
    CHANNEL_NOTICE = "notice", CHANNEL_NOTICE_USER = "notice", CHANNEL_JOIN = "notice",
    CHANNEL_LEAVE = "notice", CHANNEL_LIST = "notice",
    CHANNEL = "channel", COMMUNITIES_CHANNEL = "social", GUILD_DISCORD = "social", EMOTE = "social", TEXT_EMOTE = "social",
    ADDON = "addon", DUMP = "addon",
}
for event in pairs(playerMessages) do
    local kind = event:sub(10)
    if not sourcesByKind[kind] then sourcesByKind[kind] = "social" end
end

function ChatFormat:WakeSource(event, kind)
    if isSecret(event) or isSecret(kind) then return end
    if type(event) == "string" then
        if event:sub(1, 9) == "CHAT_MSG_" then kind = event:sub(10)
        elseif sourcesByKind[event] then return sourcesByKind[event] end
    end
    if type(kind) ~= "string" then return end
    if sourcesByKind[kind] then return sourcesByKind[kind] end
    if kind:match("^CHANNEL%d+$") then return "channel" end
    if self:IsCombatMessage(kind) then return "combat" end
    return "other"
end

local function SourceByTypeID(typeID)
    if type(typeID) ~= "number" or typeID <= 0 or not ChatTypeInfo then return end
    if not sourcesByID then
        sourcesByID = {}
        for chatType, info in pairs(ChatTypeInfo) do
            local id = info.id
            if type(id) == "number" and id > 0 then
                local source = ChatFormat:WakeSource(nil, chatType)
                if not sourcesByID[id] or sourcesByID[id] == "other" then sourcesByID[id] = source end
            end
        end
    end
    return sourcesByID[typeID]
end

local function DeliverySource(typeID, accessID, historyTypeID, event)
    if not isSecret(event) and type(event) == "string" and event:sub(1, 9) == "CHAT_MSG_" then
        return ChatFormat:WakeSource(event)
    end
    if not isSecret(event) and event == nil and not isSecret(typeID) and not isSecret(accessID)
        and not isSecret(historyTypeID) and accessID == nil and historyTypeID == nil then
        return SourceByTypeID(typeID) or "addon"
    end
end

function ChatFormat:IsUnreadSource(source)
    return source ~= nil and source ~= "combat" and source ~= "addon"
end

local function IsIncoming(frame, source, message, typeID, accessID, historyTypeID, event, eventArgs)
    if isSecret(message) or isSecret(typeID) or isSecret(accessID) or isSecret(historyTypeID)
        or isSecret(event) or isSecret(eventArgs) or type(message) ~= "string" then return false end
    if not source then return false end
    if (source == "combat" or source == "xp") and ChatFormat:IsCombatWindow(frame) then return true end
    return Dock.Chat:WakeSourceEnabled(source)
end

local function NotifyDelivery(frame, message, source, unread, wake, event, eventArgs, r, g, b, ...)
    if unread then Dock.Chat:MarkNativeUnread(frame) end
    if unread or wake then
        local lineID = Dock.IsReadableTable(eventArgs)
            and eventArgs[11]
        if isSecret(lineID) or type(lineID) ~= "number" or lineID <= 0 then lineID = nil end
        local whisper = not isSecret(event) and (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER")
        local body
        if wake and Dock.IsReadableTable(eventArgs) then
            local text = eventArgs[1]
            if not isSecret(text) and type(text) == "string" then body = text end
        end
        Dock.CompactChat:Deliver(frame, message, unread, wake, whisper, lineID, r, g, b, source, body)
    end
    if wake then Dock.Chat:OnIncomingMessage(wake, source) end
    return ...
end

local function HookCombatLog()
    local driver = CombatLogDriverFrame
    local order = Enum and Enum.CombatLogMessageOrder
    if not (driver and type(driver.OnCombatLogMessage) == "function" and order and order.Newest ~= nil) then return end
    -- The driver appends Newest and backfills Oldest. Only this path identifies native combat lines reliably.
    hooksecurefunc(driver, "OnCombatLogMessage", function(_, message, _, _, _, messageOrder)
        local frame = COMBATLOG or ChatFrame2
        local key = frame and Dock.Chat:ShouldNotifyTab(frame)
        if key and not isSecret(message) and type(message) == "string" and not isSecret(messageOrder)
            and messageOrder == order.Newest then
            Dock.Chat:OnIncomingMessage(key, "combat")
        end
    end)
end

function ChatFormat:WatchCombatLog()
    if combatLogWatchStarted then return end
    if CombatLogDriverFrame and type(CombatLogDriverFrame.OnCombatLogMessage) == "function" then
        combatLogWatchStarted = true
        HookCombatLog()
    elseif EventUtil and EventUtil.ContinueOnAddOnLoaded then
        combatLogWatchStarted = true
        EventUtil.ContinueOnAddOnLoaded("Blizzard_CombatLog", HookCombatLog)
    end
end

local function TimestampLength(message)
    local format = ChatFrameUtil and ChatFrameUtil.GetTimestampFormat and ChatFrameUtil.GetTimestampFormat()
    if not format or not (TimeUtil and TimeUtil.BetterDate and time) then return 0 end
    local now = time()
    for elapsed = 0, 1 do
        local timestamp = TimeUtil.BetterDate(format, now - elapsed)
        if message:sub(1, #timestamp) == timestamp then return #timestamp end
    end
    return 0
end

local function CompactMessage(message, event, eventArgs, fullChat)
    if isSecret(message) or isSecret(event) or isSecret(eventArgs) or type(message) ~= "string" then return message end
    local symbol = compactChannels[event]
    if symbol == nil and event ~= "CHAT_MSG_CHANNEL" then return message end
    if type(eventArgs) == "table" then
        if not Dock.IsReadableTable(eventArgs) then return message end
        -- Censored lines can be handed to AddMessage before formatting.
        local body = eventArgs[1]
        if isSecret(body) or body == message then return message end
    end

    local timestampLength = TimestampLength(message)
    local text = message:sub(timestampLength + 1)
    if event == "CHAT_MSG_CHANNEL" then
        local short = text:gsub("^(|Hchannel:channel:%d+|h)%[(%d+)%. [^%]]+%](|h )", "%1[%2]%3", 1)
        return message:sub(1, timestampLength) .. short
    end

    -- Read Blizzard's localized template, which places the sender after the prefix.
    local template = _G["CHAT_" .. event:sub(10) .. "_GET"]
    local senderStart = type(template) == "string"
        and (template:find("%s", 1, true) or template:find("%1$s", 1, true))
    if not senderStart or senderStart == 1 then return message end
    local prefix = template:sub(1, senderStart - 1)
    if text:sub(1, #prefix) ~= prefix then return message end
    if fullChat and symbol == "" then symbol = "G" end
    local shortPrefix = symbol == "" and "" or prefix:gsub("%[[^%]]+%]", "[" .. symbol .. "]", 1)
    return message:sub(1, timestampLength) .. shortPrefix .. text:sub(#prefix + 1)
end

local function HasSecretFields(args)
    for _, value in pairs(args) do
        if isSecret(value) then return true end
    end
    return false
end

local function QueueFullLabel(frame, state, message, event, args)
    if not Dock.Chat:FullChatShortLabelsEnabled() or not frame.TransformMessages
        or ChatFormat:IsCombatWindow(frame) or isSecret(message) or isSecret(event)
        or type(message) ~= "string" or type(event) ~= "string"
        or (not compactChannels[event] and event ~= "CHAT_MSG_CHANNEL") then return end
    if not Dock.IsReadableTable(args) then return end
    local id = args[11]
    if isSecret(id) or type(id) ~= "number" or id <= 0 or HasSecretFields(args) then return end
    local short = CompactMessage(message, event, args, true)
    if short == message then return end
    local pending = state.fullLabels
    if pending then
        pending[id] = { message = message, event = event, short = short }
        return
    end

    pending = { [id] = { message = message, event = event, short = short } }
    state.fullLabels = pending
    -- Run after native delivery and batch changes to the chat buffer.
    C_Timer.After(0, function()
        state.fullLabels = nil
        if windows[frame] ~= state or not Dock.Chat:FullChatShortLabelsEnabled() then return end
        local replacement
        local function Matches(text, r, g, b, typeID, accessID, historyTypeID, sourceEvent, eventArgs, ...)
            if isSecret(text) or isSecret(sourceEvent) or sourceEvent == nil or isSecret(r) or isSecret(g) or isSecret(b)
                or isSecret(typeID) or isSecret(accessID) or isSecret(historyTypeID) then return false end
            -- TransformMessages visits history too. Only inspect fields of candidate lines.
            if not Dock.IsReadableTable(eventArgs) then return false end
            local id = eventArgs[11]
            if isSecret(id) or type(id) ~= "number" then return false end
            local line = pending[id]
            if not line or line.event ~= sourceEvent or line.message ~= text
                or HasSecretFields(eventArgs) then return false end
            for index = 1, select("#", ...) do
                if isSecret((select(index, ...))) then return false end
            end
            replacement = line.short
            return true
        end
        frame:TransformMessages(Matches, function(_, ...)
            return replacement, ...
        end)
    end)
end

local deliveryHooks = setmetatable({}, { __mode = "k" })

local function AddWindow(frame)
    if windows[frame] or type(frame.AddMessage) ~= "function" then return end
    windows[frame] = {}
    if deliveryHooks[frame] then return end
    deliveryHooks[frame] = true
    if type(frame.MessageEventHandler) == "function" then
        hooksecurefunc(frame, "MessageEventHandler", function(self, event, message)
            local state = windows[self]
            if not state then return end
            local delivery = state.unclassified
            state.unclassified = nil
            if not delivery or isSecret(event) or type(event) ~= "string"
                or event:sub(1, 9) ~= "CHAT_MSG_" then return end
            local source = sourcesByKind[event:sub(10)]
            if source == "loot" then
                -- Bare receipts still contain the event text, possibly after a timestamp.
                if isSecret(message) or type(message) ~= "string" or message == ""
                    or delivery.message:sub(-#message) ~= message then return end
            elseif source ~= "notice" then return end
            local key = Dock.Chat:ShouldNotifyTab(self)
            local wake = key and Dock.Chat:WakeSourceEnabled(source) and key
            NotifyDelivery(self, delivery.message, source, true, wake, event, nil, delivery.r, delivery.g, delivery.b)
        end)
    end
    -- Never replace AddMessage. The native renderer must keep its secure call path.
    hooksecurefunc(frame, "AddMessage", function(self, message, ...)
        local state = windows[self]
        if state then
            -- Blizzard passes RGB, the chat type ID, history IDs, then the live event and its arguments.
            local typeID, accessID, historyTypeID, event, eventArgs = select(4, ...)
            local source = DeliverySource(typeID, accessID, historyTypeID, event)
            state.unclassified = nil
            if (not source or source == "addon") and not isSecret(event) and event == nil
                and not isSecret(message) and type(message) == "string" then
                local r, g, b = ...
                state.unclassified = { message = message, r = r, g = g, b = b }
                if not state.clearDeliveryQueued then
                    state.clearDeliveryQueued = true
                    C_Timer.After(0, function()
                        state.unclassified, state.clearDeliveryQueued = nil, nil
                    end)
                end
                -- Preserve standalone add-on delivery below. Bare loot is recovered by the secure post-hook.
            end
            local unread = ChatFormat:IsUnreadSource(source)
            local key = Dock.Chat:ShouldNotifyTab(self)
            local wake = key and IsIncoming(self, source, message, typeID, accessID, historyTypeID, event, eventArgs) and key
            QueueFullLabel(self, state, message, event, eventArgs)
            if Dock.Chat:CompactChannelLabelsEnabled() then
                message = CompactMessage(message, event, eventArgs)
            end
            if unread or wake then
                local r, g, b = ...
                return NotifyDelivery(self, message, source, unread, wake, event, eventArgs, r, g, b)
            end
        end
    end)
end

local function SetMessageVisibility(frame, state, keepVisible)
    if not (state and frame.GetFading and frame.SetFading) then return end
    if keepVisible then
        if frame:GetFading() then
            frame:SetFading(false)
            state.restoreFading = true
        end
    elseif state.restoreFading then
        if not frame:GetFading() then frame:SetFading(true) end
        state.restoreFading = nil
    end
end

function ChatFormat:SetWindows(docked, keepVisible)
    local wanted = {}
    for _, frame in ipairs(docked) do
        wanted[frame] = true
        AddWindow(frame)
        SetMessageVisibility(frame, windows[frame], keepVisible)
    end
    for frame, state in pairs(windows) do
        if not wanted[frame] then
            SetMessageVisibility(frame, state, false)
            windows[frame] = nil
        end
    end
    local wantedSenderFilter = next(windows) ~= nil and self:SupportsSenderFormatting()
    if wantedSenderFilter and not senderFilterRegistered then
        ChatFrameUtil.AddSenderNameFilter(FormatSender)
        senderFilterRegistered = true
    elseif not wantedSenderFilter and senderFilterRegistered then
        ChatFrameUtil.RemoveSenderNameFilter(FormatSender)
        senderFilterRegistered = nil
    end
end
