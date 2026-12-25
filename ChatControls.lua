local _, Dock = ...
local ChatControls = {}
Dock.ChatControls = ChatControls

local faces = {}
local atlas = "Interface\\AddOns\\ForeverDock\\Media\\ChatGlyphs.tga"
local columns = { add = 0, menu = 1, social = 2, compact = 3 }

local function Paint(face, hovered, pressed)
    local button = face:GetParent()
    local enabled = button:IsEnabled()
    face:SetAlpha(enabled and 1 or 0.45)
    face.hover:SetShown(enabled and hovered)
    face.glyph:ClearAllPoints()
    local shift = enabled and pressed and 1 or 0
    face.glyph:SetPoint("CENTER", face, "CENTER", face.offsetX + shift, face.offsetY - shift)
end

local function Build(button, role)
    local face = CreateFrame("Frame", nil, button)
    face:EnableMouse(false)
    face:SetAllPoints(button)
    face:SetFrameLevel(math.max(0, button:GetFrameLevel() - 1))
    Dock.Theme.SetWindowSurface(face, "tab", true)
    face.hover = face:CreateTexture(nil, "BORDER")
    face.hover:SetPoint("TOPLEFT", face, "TOPLEFT", 3, -3)
    face.hover:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -3, 3)
    Dock.Theme.Color(face.hover, "SetColorTexture", "highlight", 1, 0.88, 0.63, 0.17)
    face.glyph = face:CreateTexture(nil, "ARTWORK")
    face.glyph:SetTexture(atlas)
    face.glyph:SetTexCoord(columns[role] / 4, (columns[role] + 1) / 4, 0, 1)
    face.glyph:SetSize(17, 17)
    Dock.Theme.Color(face.glyph, "SetVertexColor", "highlight", 1, 0.85, 0.59)
    face.offsetX, face.offsetY = 0, 0
    if role == "social" and button.FriendCount then
        face.offsetX, face.offsetY = -2, 2
        face.badge = face:CreateTexture(nil, "OVERLAY")
        face.badge:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -2, 2)
        face.badge:SetSize(14, 8)
        Dock.Theme.Color(face.badge, "SetColorTexture", "shade", 0.14, 0.09, 0.06, 0.94)
    end
    button:HookScript("OnEnter", function() Paint(face, true, false) end)
    button:HookScript("OnLeave", function() Paint(face, false, false) end)
    button:HookScript("OnMouseDown", function() Paint(face, true, true) end)
    button:HookScript("OnMouseUp", function() Paint(face, button:IsMouseOver(), false) end)
    button:HookScript("OnDisable", function() Paint(face, false, false) end)
    button:HookScript("OnEnable", function() Paint(face, button:IsMouseOver(), false) end)
    faces[button] = face
    return face
end

function ChatControls:CreateCompactToggle(parent)
    local button = CreateFrame("Button", "ForeverDockCompactChatToggle", parent)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    Build(button, "compact")
    button:SetScript("OnClick", function(self)
        Dock.Chat:TogglePinnedMode()
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        GameTooltip:SetText(Dock.Chat.pinnedOpen and "Unpin full chat" or "Pin chat open")
        GameTooltip:Show()
    end)
    local function HideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("OnHide", HideTooltip)
    button:Hide()
    return button
end

function ChatControls:SetCompactToggleState(button, pinned, themed)
    local face = faces[button]
    Dock.Theme.SetWindowSurface(face, "tab", themed)
    face.glyph:SetAlpha(pinned and 1 or 0.62)
end

function ChatControls:SetStyled(button, role, enabled)
    if not button then return end
    local face = faces[button]
    if not face and not enabled then return end
    face = face or Build(button, role)
    if enabled then face:SetScale(Dock.Canvas:GetEffectiveScale() / button:GetEffectiveScale()) end
    if enabled and not face.saved then
        local saved = { textures = {}, counts = {} }
        face.saved = saved
        for _, region in ipairs({button:GetRegions()}) do
            if region:IsObjectType("Texture") and region ~= button.QuickKeybindHighlightTexture then
                -- Quick Join animates the alpha of its three built-in textures.
                -- Hide those regions and leave the native count and toast animations running.
                local animated = role == "social" and
                    (region == button.FriendsButton or region == button.QueueButton or region == button.FlashingLayer)
                saved.textures[region] = { animated = animated, shown = region:IsShown(), alpha = region:GetAlpha() }
                if animated or role == "add" then region:Hide() else region:SetAlpha(0) end
            end
        end
        for _, count in pairs({button.FriendCount, button.QueueCount}) do
            local points = {}
            for n = 1, count:GetNumPoints() do points[n] = {count:GetPoint(n)} end
            saved.counts[count] = { points = points, scale = count:GetTextScale() }
            count:ClearAllPoints()
            count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 2)
        end
        face:SetFrameLevel(math.max(0, button:GetFrameLevel() - 1))
        Paint(face, button:IsMouseOver(), false)
        face:Show()
    elseif not enabled and face.saved then
        face:Hide()
        for region, original in pairs(face.saved.textures) do
            if original.animated or role == "add" then region:SetShown(original.shown)
            else region:SetAlpha(original.alpha) end
        end
        for count, original in pairs(face.saved.counts) do
            count:SetTextScale(original.scale)
            count:ClearAllPoints()
            for _, point in ipairs(original.points) do count:SetPoint(unpack(point)) end
        end
        face.saved = nil
    end
    if enabled then
        for count, original in pairs(face.saved.counts) do
            count:SetTextScale(original.scale * face:GetScale() * 0.80)
        end
    end
end

-- Take a plain-text snapshot only on request. Never hook chat input or alter live links.
local copyPanel
local isSecret = issecretvalue or function() return false end

local function ReadLine(frame, index)
    local message, _, _, _, _, _, _, _, args = frame:GetMessageInfo(index)
    if isSecret(message) or type(message) ~= "string" or isSecret(args) then return end
    if type(args) == "table" then
        if not Dock.IsReadableTable(args) then return end
        local id = args[11]
        if isSecret(id) or isSecret(args[1]) then return end
        if type(id) == "number" and id > 0 and C_ChatInfo and C_ChatInfo.IsChatLineCensored then
            local censored = C_ChatInfo.IsChatLineCensored(id)
            if isSecret(censored) or censored then return end
        end
        return message, args[1]
    end
    return message
end

local function PlainText(text)
    return (text:gsub("||", "\001"):gsub("|H.-|h(.-)|h", "%1")
        :gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|K.-|k", "")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
        :gsub("|n", " "):gsub("\001", "|"):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Use the actual chat body when available. Expanded feed lines and older
-- history may only have the formatted sender and channel labels.
local function SelectMessage(box, text, body)
    if not isSecret(body) and type(body) == "string" then
        local plain = PlainText(body)
        if plain ~= "" and text:sub(-#plain) == plain then
            box:HighlightText(#text - #plain, #text)
            return
        end
    end
    local start = text:match("%]%s*:%s+()")
        or text:match("%]%s+whispers:%s+()")
        or text:match("%]%s+says:%s+()")
        or text:match("%]%s+yells:%s+()")
    if start and start <= #text then box:HighlightText(start - 1, #text)
    else box:HighlightText() end
end

local function SelectCopyText(panel, text)
    if panel.single then
        SelectMessage(panel.box, text, panel.body)
    elseif panel.linksOnly and not text:find("\n", 1, true) then
        panel.box:HighlightText()
    end
end

local function DisplayCopy(panel, linksOnly)
    local box = panel.box
    panel.linksOnly = linksOnly
    panel.filter:SetText(linksOnly and "All messages" or "Links only")
    local text = linksOnly and panel.links or panel.messages
    box:SetText(text)
    box:SetFocus()
    box:SetCursorPosition(0)
    panel.scroll:SetVerticalScroll(0)
    SelectCopyText(panel, text)
end

local function CreateCopyPanel()
    local panel = CreateFrame("Frame", nil, UIParent)
    panel:SetFrameStrata("DIALOG")
    panel:SetSize(530, 340)
    panel:SetPoint("CENTER")
    panel:EnableMouse(true)
    Dock.Theme.PaintPanel(panel)
    local title = Dock.Fonts.Text("chat", panel, nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -17)
    title:SetText("Copy chat")
    local hint = Dock.Fonts.Text("chat", panel, nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", 16, 14)
    local function Button(label, x, callback)
        local button = Dock.Theme.Button(panel, "chat")
        button:SetSize(108, 26)
        button:SetPoint("TOPRIGHT", x, -12)
        button:SetText(label)
        button:SetScript("OnClick", callback)
        return button
    end
    local function Close() panel:Hide() end
    Button("Close", -14, Close)
    panel.filter = Button("Links only", -130, function() DisplayCopy(panel, not panel.linksOnly) end)
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -50)
    scroll:SetPoint("BOTTOMRIGHT", -36, 38)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    Dock.Fonts.Style(box, "chat")
    box:SetSize(476, 252)
    scroll:SetScrollChild(box)
    -- Keep the EditBox selectable. Only user edits are reverted, so changing
    -- the selection and copying never reset the text or the scroll position.
    if box.SetSecurityDisablePaste then box:SetSecurityDisablePaste() end
    box:SetScript("OnTextChanged", function(self, userInput)
        if not userInput or not panel.messages then return end
        local offset = scroll:GetVerticalScroll()
        local original = panel.linksOnly and panel.links or panel.messages
        self:SetText(original)
        SelectCopyText(panel, original)
        scroll:SetVerticalScroll(offset)
    end)
    box:SetScript("OnEscapePressed", Close)
    box:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local offset = scroll:GetVerticalScroll()
        if -y < offset then scroll:SetVerticalScroll(math.max(0, -y))
        elseif h - y > offset + scroll:GetHeight() then scroll:SetVerticalScroll(h - y - scroll:GetHeight()) end
    end)
    panel.title, panel.hint = title, hint
    panel.scroll, panel.box = scroll, box
    panel:SetScript("OnHide", function()
        box:ClearFocus()
        box:SetText("")
        panel.links, panel.messages, panel.body, panel.single = nil, nil, nil, nil
    end)
    return panel
end

local function Link(word)
    local url = word:gsub("^[<%(%[%{\"']+", ""):gsub("[>%)%]%}\"',%.;!]+$", "")
    local lower = url:lower()
    if lower:match("^https?://.+") or lower:match("^www%.")
        or lower:match("^discord%.gg/.+") or lower:match("^discord%.com/invite/.+") then return url end
end

function ChatControls:OpenCopy(lines, single, body)
    local messages, links, seen = {}, {}, {}
    for _, line in ipairs(lines) do
        if not isSecret(line) and type(line) == "string" then
            local text = PlainText(line)
            if text ~= "" then messages[#messages + 1] = text end
            for word in text:gmatch("%S+") do
                local url = Link(word)
                if url and not seen[url] then
                    seen[url] = true
                    links[#links + 1] = url
                end
            end
        end
    end
    copyPanel = copyPanel or CreateCopyPanel()
    copyPanel:SetHeight(single and 184 or 340)
    copyPanel.box:SetHeight(single and 96 or 252)
    copyPanel.title:SetText(single and "Copy message" or "Copy chat")
    copyPanel.hint:SetText(single and "Press Ctrl+C to copy. Esc closes this window."
        or "Newest first. Select text and press Ctrl+C. Esc closes this window.")
    copyPanel.filter:SetShown(not single)
    copyPanel.messages = #messages > 0 and table.concat(messages, "\n") or "No readable messages available."
    copyPanel.links = table.concat(links, "\n")
    copyPanel.filter:SetEnabled(#links > 0)
    copyPanel.single, copyPanel.body = single, body
    copyPanel:Show()
    DisplayCopy(copyPanel, false)
end

function ChatControls:CopyTab(frame)
    local lines = {}
    if frame and frame.GetNumMessages and frame.GetMessageInfo and not (frame.IsForbidden and frame:IsForbidden()) then
        local ok, count = pcall(frame.GetNumMessages, frame)
        if ok and not isSecret(count) and type(count) == "number" then
            for index = count, math.max(1, count - 99), -1 do
                local readable, line = pcall(ReadLine, frame, index)
                if readable and line then lines[#lines + 1] = line end
            end
        end
    end
    self:OpenCopy(lines)
end

local cursorArt = {
    text = "Interface\\AddOns\\ForeverDock\\Media\\ChatCopyText",
    link = "Interface\\AddOns\\ForeverDock\\Media\\ChatCopyLink",
}
local cursorWatch = CreateFrame("Frame")
local defaultCursor, changing, owned, badge = true
cursorWatch:RegisterEvent("CURSOR_CHANGED")
cursorWatch:SetScript("OnEvent", function(_, _, normal)
    if changing then return end
    -- A native cursor change takes priority, including while still on the same line.
    owned = nil
    defaultCursor = not isSecret(normal) and normal == true
    if badge then badge:Hide() end
end)

local function ReleaseCursor()
    if badge then badge:Hide() end
    if owned then
        owned, changing = nil, true
        ResetCursor()
        changing = nil
    end
end

local function CopyCursor(kind, native, x, y)
    if native and SetCursor and ResetCursor then
        if badge then badge:Hide() end
        if owned ~= kind then
            changing = true
            SetCursor(cursorArt[kind])
            changing, owned = nil, kind
        end
        return
    end
    -- The world owns the pointer under click-through feeds. Keep its hotspot
    -- and mouse routing intact and attach the same artwork beside it.
    if owned then ReleaseCursor() end
    if not badge then
        badge = CreateFrame("Frame", nil, UIParent)
        badge:SetFrameStrata("TOOLTIP")
        badge:EnableMouse(false)
        badge:SetSize(23, 23)
        badge.icon = badge:CreateTexture(nil, "OVERLAY")
        badge.icon:SetAllPoints()
    end
    if badge.kind ~= kind then
        badge.icon:SetTexture(cursorArt[kind])
        badge.kind = kind
    end
    local scale = UIParent:GetEffectiveScale()
    badge:ClearAllPoints()
    badge:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 16, y / scale - 10)
    badge:Show()
end

local hover
local function ClearHover()
    ReleaseCursor()
    if not hover or not hover.line then return end
    hover:Hide()
    hover:ClearAllPoints()
    hover:UnregisterAllEvents()
    hover.raw, hover.first = nil, nil
    hover.owner, hover.feed, hover.line, hover.down = nil, nil, nil, nil
end

-- Match Blizzard's byte indices against the rendered string, before stripping markup.
local function Hit(owner, feed)
    if not defaultCursor then return end
    local held = GetCursorInfo()
    local targeting = SpellIsTargeting and SpellIsTargeting()
    if isSecret(held) or isSecret(targeting) or held or targeting then return end
    if not owner or (copyPanel and copyPanel:IsShown()) then return end
    local shown = owner:IsVisible()
    if isSecret(shown) or not shown then return end
    local alpha = owner:GetEffectiveAlpha()
    if isSecret(alpha) or alpha <= 0.05 then return end
    local foci = GetMouseFoci()
    if not Dock.IsReadableTable(foci) then return end
    local focus = foci[1]
    if isSecret(focus) or (focus and focus ~= WorldFrame and focus ~= owner and focus ~= owner.FontStringContainer) then return end
    local native = focus and focus ~= WorldFrame
    local lines = feed or owner.visibleLines
    if not Dock.IsReadableTable(lines) then return end
    local x, y = GetCursorPosition()
    if isSecret(x) or isSecret(y) then return end
    local scale = owner:GetEffectiveScale()
    if isSecret(scale) or scale <= 0 then return end
    for i, line in ipairs(lines) do
        if not isSecret(line) and line.FindCharacterIndexAtCoordinate then
            local visible = line:IsVisible()
            local opacity = line:GetAlpha()
            if not isSecret(visible) and visible and not isSecret(opacity) and opacity > 0.05 then
                local top, bottom = line:GetTop(), line:GetBottom()
                if not isSecret(top) and not isSecret(bottom) and top and bottom
                    and y >= bottom * scale and y <= top * scale then
                    local raw = line:GetText()
                    if isSecret(raw) or type(raw) ~= "string" then return end
                    local index, inside = line:FindCharacterIndexAtCoordinate(x / scale, y / scale)
                    if isSecret(index) or isSecret(inside) or not inside or not index then return end
                    local message, body
                    if feed then
                        message, body = line.feedEntry.text, line.feedEntry.body
                    else
                        local count, offset = owner:GetNumMessages(), owner:GetScrollOffset()
                        if isSecret(count) or isSecret(offset) then return end
                        message, body = ReadLine(owner, count - offset - i + 1)
                        if message ~= raw then return end
                    end
                    if isSecret(message) or type(message) ~= "string" then return end
                    for first, last in raw:gmatch("()|H.-|h.-|h()") do
                        if index >= first and index < last then return end
                    end
                    for first, word, last in raw:gmatch("()(%S+)()") do
                        if index >= first and index < last then
                            local link = Link(PlainText(word))
                            if link then
                                local start = raw:find(link, first, true)
                                if start and start < last and index >= start and index < start + #link then
                                    return line, link, x, y, nil, "link", native, start, raw
                                end
                            end
                            break
                        end
                    end
                    return line, message, x, y, body, "text", native
                end
            end
        end
    end
end

-- Observe clicks without an input overlay. Native hyperlinks, scrolling and
-- camera drags retain their normal handlers.
local function MouseEvent(self, event, button)
    if isSecret(button) or button ~= "RightButton" then return end
    local ok, line, message, x, y, body = pcall(Hit, self.owner, self.feed)
    local down = self.down
    self.down = nil
    if not ok or not line or line ~= self.line then return end
    if event == "GLOBAL_MOUSE_DOWN" then
        self.down = { message = message, x = x, y = y }
    elseif down and down.message == message and math.abs(down.x - x) <= 4 and math.abs(down.y - y) <= 4 then
        ClearHover()
        ChatControls:OpenCopy({message}, true, body)
    end
end

-- WoW returns one rectangle for each wrapped portion, relative to the
-- font string's bottom left. Never broaden a restricted span to the full line.
local function PaintHover(line, first, length)
    for _, texture in ipairs(hover.tints) do texture:Hide() end
    if not first then hover.full:Show() return end
    hover.full:Hide()
    local areas = line:CalculateScreenAreaFromCharacterSpan(first, first + length)
    if not Dock.IsReadableTable(areas) then return end
    for i, area in ipairs(areas) do
        if Dock.IsReadableTable(area) and not isSecret(area.left) and not isSecret(area.bottom)
            and not isSecret(area.width) and not isSecret(area.height) then
            local texture = hover.tints[i]
            if not texture then
                texture = hover:CreateTexture(nil, "ARTWORK")
                Dock.Theme.Color(texture, "SetColorTexture", "highlight", 1, 0.85, 0.59, 0.26)
                hover.tints[i] = texture
            end
            texture:ClearAllPoints()
            texture:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", area.left, area.bottom)
            texture:SetSize(area.width, area.height)
            texture:Show()
        end
    end
end

function ChatControls:UpdateCopyHover(owner, feed, x, y)
    if not owner or not GetMouseFoci or x < 0 or y < 0 or Dock.ChatFormat:IsCombatWindow(owner) then
        ClearHover()
        return
    end
    if owner.IsForbidden and owner:IsForbidden() then ClearHover() return end
    local over = owner:IsMouseOver()
    if isSecret(over) or not over then ClearHover() return end
    local ok, line, value, px, py, _, kind, native, first, raw = pcall(Hit, owner, feed)
    if not ok or not line then ClearHover() return end
    if not hover then
        hover = CreateFrame("Frame", nil, UIParent)
        hover:EnableMouse(false)
        hover:SetScript("OnEvent", MouseEvent)
        local tint = hover:CreateTexture(nil, "ARTWORK")
        hover.full, hover.tints = tint, {}
        tint:SetAllPoints()
        Dock.Theme.Color(tint, "SetColorTexture", "highlight", 1, 0.85, 0.59, 0.13)
    end
    CopyCursor(kind, native, px, py)
    if hover.line == line and hover.owner == owner and hover.first == first and hover.raw == raw then return end
    hover.first, hover.raw = first, raw
    hover:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale())
    pcall(PaintHover, line, first, #value)
    hover.owner, hover.feed, hover.line, hover.down = owner, feed, line, nil
    hover:ClearAllPoints()
    hover:SetAllPoints(line)
    hover:SetFrameStrata(owner:GetFrameStrata())
    hover:SetFrameLevel(owner:GetFrameLevel() + 1)
    hover:RegisterEvent("GLOBAL_MOUSE_DOWN")
    hover:RegisterEvent("GLOBAL_MOUSE_UP")
    hover:Show()
end

function ChatControls:CloseCopy()
    ClearHover()
    if copyPanel then copyPanel:Hide() end
end
