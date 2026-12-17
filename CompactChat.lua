local _, Dock = ...

local Compact = {}
Dock.CompactChat = Compact

local full, idle, wide, restingMode, mode, dirty
local tabs, byFrame, feed, selected
local unread = {}
local fontSource, fontSize, followWhispers
local wakeCursorX, wakeCursorY
local fullLeftAt, fullHovered
local feedOpacity = 0
local fadeInSeconds, fadeOutSeconds = 0.15, 1
local isSecret = issecretvalue or function() return false end
-- Retain enough one-line previews to fill even the tallest chat panel.
local maxFeedEntries = 64

local function Contains(rect, x, y)
    return x >= rect.x and x < rect.x + rect.width and y >= rect.y and y < rect.y + rect.height
end

local function PreviewMessage(message)
    return (message:gsub("|H[^|]*|h(.-)|h", "%1")
        :gsub("|T.-|t", ""):gsub("|A.-|a", "")
        :gsub("[%c]+", " "):gsub("^%s+", ""):gsub("%s+$", ""))
end

function Compact:Attach(chat, tracker, source, size, idleMode)
    if not full then
        tabs, byFrame, feed = {}, {}, feed or {}
    end
    full, restingMode = chat, idleMode
    fontSource, fontSize = source, size
    local width = math.min(tracker.width, chat.width)
    local height = math.min(tracker.height, chat.height)
    local mirror = Dock.Canvas:GetWidth() - tracker.x - tracker.width
    local x = math.max(chat.x, math.min(mirror, chat.x + chat.width - width))
    local y = math.max(chat.y, math.min(tracker.y, chat.y + chat.height - height))
    idle = { x = x, y = y, width = width, height = height }
    wide = { x = chat.x, y = y, width = chat.width, height = height }
    dirty = true
end

function Compact:Detach(keepFeed)
    if not keepFeed then feed = nil end
    if not full then return end
    full, idle, wide, restingMode, mode, dirty = nil, nil, nil, nil, nil, nil
    tabs, byFrame, selected = nil, nil, nil
    fontSource, fontSize, followWhispers = nil, nil, nil
    wakeCursorX, wakeCursorY = nil, nil
    fullLeftAt, fullHovered = nil, nil
    feedOpacity = 0
    Dock.CompactChatView:Hide()
end

local function FeedTab(frame, whisper)
    local tab = byFrame[frame]
    if tab and (tab.enabled or (whisper and followWhispers)) then return tab end
end

function Compact:SetTabs(descriptions, whispers)
    if not full then return end
    tabs, byFrame = descriptions, {}
    followWhispers = whispers
    selected = nil
    for _, tab in ipairs(tabs) do
        byFrame[tab.frame] = tab
        if tab.selected then selected = tab.frame end
    end
    for frame in pairs(unread) do
        if not byFrame[frame] then unread[frame] = nil end
    end
    for index = #feed, 1, -1 do
        local entry = feed[index]
        local tab = FeedTab(entry.frame, entry.whisper)
        if entry.otherFrames then
            for frame in pairs(entry.otherFrames) do tab = tab or FeedTab(frame, entry.whisper) end
        end
        if not tab then table.remove(feed, index)
        elseif not entry.whisper then entry.label = tab.label end
    end
    dirty = true
end

function Compact:RefreshFeedFont()
    dirty = true
end

function Compact:GetUnread(frame)
    return unread[frame] or 0
end

function Compact:IsShowingWakeFeed()
    return mode == "expanded" and #feed > 0
end

local function IsReadable(frame)
    local alpha = frame:GetAlpha()
    if isSecret(alpha) or not alpha or alpha <= 0 then return false end
    local visible = frame:IsVisible()
    return not isSecret(visible) and visible
end

function Compact:Deliver(frame, message, countUnread, wake, whisper, lineID, r, g, b, source, body)
    local tab = full and byFrame[frame]
    if not tab or tab.combat then return end
    local readingTab = mode == "full" and tab.selected and IsReadable(frame)
    if readingTab and restingMode ~= "expanded" then return end
    if countUnread and not readingTab then
        unread[frame] = (unread[frame] or 0) + 1
        dirty = true
    end
    if not wake or not FeedTab(frame, whisper) or isSecret(message) or type(message) ~= "string" then return end
    if lineID and C_ChatInfo and C_ChatInfo.IsChatLineCensored then
        local censored = C_ChatInfo.IsChatLineCensored(lineID)
        if isSecret(censored) or censored then return end
    end
    local text = PreviewMessage(message)
    if text == "" then return end
    if whisper and lineID then
        for _, entry in ipairs(feed) do
            if entry.whisper and entry.lineID == lineID then
                if frame ~= entry.frame then
                    entry.otherFrames = entry.otherFrames or {}
                    entry.otherFrames[frame] = true
                end
                return
            end
        end
    end
    local label = whisper and (WHISPER or "Whisper") or tab.label
    dirty = true
    local arrivedAt = GetTime()
    feed[#feed + 1] = { frame = frame, label = label, text = text, body = body, color = { r, g, b },
        source = source, arrivedAt = arrivedAt, deadline = arrivedAt + Dock.Chat:GetNotificationHold(source),
        whisper = whisper, lineID = whisper and lineID or nil }
    if #feed > maxFeedEntries then table.remove(feed, 1) end
end

function Compact:ClearWake()
    if not feed then return end
    feed = {}
    feedOpacity = 0
    dirty = true
end

function Compact:ReadVisibleTab(nativeFrame)
    local frame = nativeFrame or (mode == "full" and selected)
    if not frame or (not unread[frame] and (not feed or #feed == 0)) or not IsReadable(frame) then return end
    if unread[frame] then unread[frame], dirty = nil, true end
    if restingMode == "expanded" then return end
    for index = feed and #feed or 0, 1, -1 do
        local entry = feed[index]
        if entry.frame == frame or (entry.otherFrames and entry.otherFrames[frame]) then
            table.remove(feed, index)
            dirty = true
        end
    end
end

function Compact:AdjustWakeDurations(adjust)
    if not feed then return end
    for _, entry in ipairs(feed) do entry.deadline = adjust(entry.source, entry.deadline) end
end

function Compact:Update(x, y, forceOpen, fullHold, elapsed)
    if not full then return false end
    local hit = mode == "full" and full or (mode == "expanded" and wide or idle)
    if x ~= wakeCursorX or y ~= wakeCursorY then wakeCursorX, wakeCursorY = nil, nil end
    -- Only Compact opens by hover, and its temporary feed can widen under a stationary pointer.
    local opensOnHover = restingMode == "compact"
    local hover = opensOnHover and wakeCursorX == nil and Contains(hit, x, y)
    if forceOpen or hover then
        if mode ~= "full" then Dock.CompactChatView:Hide() end
        mode, feedOpacity = "full", 0
        fullLeftAt, fullHovered = nil, hover
        wakeCursorX, wakeCursorY = nil, nil
        return false
    end

    local now = GetTime()
    if mode == "full" then
        fullLeftAt = fullLeftAt or now
        local fadeTime = now - fullLeftAt - (opensOnHover and fullHold or 0)
        if fadeTime < fadeOutSeconds then
            return false, 1 - math.max(0, fadeTime) / fadeOutSeconds, fullHovered
        end
        fullLeftAt, fullHovered = nil, nil
    end

    local step = elapsed or 0
    local retention, expandedHold
    if restingMode == "expanded" then retention, expandedHold = Dock.Chat:GetExpandedLifetime() end
    for index = #feed, 1, -1 do
        local entry = feed[index]
        local deadline = expandedHold and entry.arrivedAt + expandedHold or entry.deadline
        if retention ~= "keep" and now >= deadline then
            entry.fade = mode == "expanded" and (entry.fade or feedOpacity) - step / fadeOutSeconds or 0
            if entry.fade <= 0 then
                table.remove(feed, index)
                dirty = true
            end
        else
            entry.fade = nil
        end
    end
    local nextMode = #feed > 0 and "expanded" or restingMode
    feedOpacity = #feed > 0 and math.min(1, feedOpacity + step / fadeInSeconds) or 0
    if opensOnHover and nextMode == "expanded" then
        if mode ~= "expanded" and Contains(wide, x, y) then wakeCursorX, wakeCursorY = x, y end
    else
        wakeCursorX, wakeCursorY = nil, nil
    end
    if nextMode ~= mode or dirty then
        for _, tab in ipairs(tabs) do tab.count = unread[tab.frame] or 0 end
        local rect = nextMode == "expanded" and wide or idle
        local ok, issue = pcall(Dock.CompactChatView.Render, Dock.CompactChatView, rect, tabs,
            nextMode == "expanded" and feed or nil, fontSource, fontSize, idle)
        if not ok then
            self:Detach()
            print("|cffe5bd76ForeverDock:|r Compact chat could not be displayed. " .. tostring(issue))
            return false
        end
        dirty = false
    end
    if nextMode == "expanded" then Dock.CompactChatView:SetFeedOpacity(feedOpacity) end
    mode = nextMode
    return true
end
