local _, Dock = ...
local Card = {}
Dock.TooltipCard = Card

local frame, viewport, content
local opacity = 1
local fadeRemaining
local fadeDuration = 0.2
local rows, snapshot = {}, nil
local horizontalInset, verticalInset, bottomClearance = 16, 14, 2
local isSecret = issecretvalue or function() return false end
local isSecretTable = issecrettable or function() return false end

function Card:RefreshWindowSkin(shown)
    if frame then Dock.Theme.SetWindowSurface(frame, "tooltip", shown) end
end

function Card:SetOpacity(alpha)
    opacity = alpha
    if frame then frame:SetAlpha(alpha * (fadeRemaining and fadeRemaining / fadeDuration or 1)) end
end

local function Build()
    frame = CreateFrame("Frame", "ForeverDockTooltipCard", Dock.Canvas)
    frame:SetAlpha(opacity)
    frame:Hide()
    frame:SetFrameStrata("TOOLTIP")
    frame:EnableMouse(false)
    Card:RefreshWindowSkin(Dock.WindowSkins:IsEnabled("tooltips"))
    viewport = CreateFrame("Frame", nil, frame)
    viewport:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -7)
    content = CreateFrame("Frame", nil, viewport)
    -- Keep the inset independent of the text scale.
    content:SetPoint("TOPLEFT", viewport, "TOPLEFT")
end

local function ReadLine(region, source, key)
    if not region then return nil end
    local shown = region:IsShown()
    if isSecret(shown) then return false end
    if not shown then return nil end
    local text = region:GetText()
    if isSecret(text) then return false end
    if type(text) ~= "string" then return nil end
    local file, size, flags = region:GetFont()
    local r, g, b, a = region:GetTextColor()
    if isSecret(file) or isSecret(size) or isSecret(flags) or isSecret(r) or isSecret(g)
        or isSecret(b) or isSecret(a) or not file or not size then return false end
    local clipped = region.IsTruncated and region:IsTruncated()
    clipped = not isSecret(clipped) and clipped == true
    -- Some producers shorten the displayed string itself. Use the full
    -- tooltip-data text only when its prefix matches what the player sees.
    local prefix = text:match("^(.-)%.%.%.$") or text:match("^(.-)…$")
    if prefix and prefix ~= "" and not isSecret(source) and type(source) == "table" and not isSecretTable(source) then
        local full = source[key]
        if not isSecret(full) and type(full) == "string" and #full > #prefix and full ~= text
            and full:sub(1, #prefix) == prefix then
            text, clipped = full, true
        end
    end
    return { text, file, size, flags or "", r, g, b, a }, clipped
end

local function ReadTooltip(tip, dockSkin, world)
    local types = Enum and Enum.TooltipDataType
    if not types or not tip.GetPrimaryTooltipData then return end
    local data = tip:GetPrimaryTooltipData()
    if isSecret(data) or type(data) ~= "table" or isSecretTable(data)
        or isSecret(data.type) or data.type == nil then return end
    local kind = data.type
    if world then
        if kind ~= types.Unit and kind ~= types.Object then return end
    elseif kind ~= types.Spell and kind ~= types.Item and kind ~= types.CompanionPet then
        return
    end
    -- Keep native tooltips that contain attached frames, instructions or other
    -- content beyond the ordinary text lines. Inline colors and icons are text.
    for _, child in ipairs({ tip:GetChildren() }) do
        if isSecret(child) then return end
        if child ~= tip.NineSlice and child ~= dockSkin and not (world and kind == types.Unit and child == tip.StatusBar) then
            local shown = child:IsShown()
            if isSecret(shown) or shown then return end
        end
    end
    local extra = tip.BottomFontString
    if extra and extra:IsShown() then return end
    local count = tip:NumLines()
    if isSecret(count) or type(count) ~= "number" or count < 1 then return end
    local name, result, clipped = tip:GetName(), {}, false
    local sourceLines = data.lines
    -- Questie can replace or append lines, so the raw payload's indices do
    -- not necessarily match the rendered quest rows.
    if world or isSecret(sourceLines) or type(sourceLines) ~= "table" or isSecretTable(sourceLines) then
        sourceLines = nil
    end
    for index = 1, count do
        local source = sourceLines and sourceLines[index]
        local left, leftClipped = ReadLine(_G[name .. "TextLeft" .. index], source, "leftText")
        local right, rightClipped = ReadLine(_G[name .. "TextRight" .. index], source, "rightText")
        if not left or right == false then return end
        result[index] = { left, right }
        clipped = clipped or leftClipped or rightClipped
    end
    return result, clipped or data.type == types.CompanionPet
end

local function SameLine(first, second)
    if not first or not second then return first == second end
    for index = 1, 7 do
        if first[index] ~= second[index] then return false end
    end
    return true
end

local function SameText(first, second)
    if not second or #first ~= #second then return false end
    for index, row in ipairs(first) do
        if not (SameLine(row[1], second[index][1]) and SameLine(row[2], second[index][2])) then return false end
    end
    return true
end

local function NewLine(justify)
    local line = content:CreateFontString(nil, "ARTWORK")
    line:SetJustifyH(justify)
    line:SetJustifyV("TOP")
    line:SetWordWrap(true)
    line:SetNonSpaceWrap(true)
    return line
end

local function SetLine(line, data)
    line:SetFont(data[2], data[3], data[4])
    line:SetTextColor(data[5], data[6], data[7], data[8])
    line:SetText(data[1])
    line:Show()
end

local function PrepareRows(lines)
    for index, data in ipairs(lines) do
        if not rows[index] then rows[index] = { left = NewLine("LEFT"), right = NewLine("RIGHT") } end
        local row = rows[index]
        SetLine(row.left, data[1])
        row.fontHeight = data[1][3]
        if data[2] and data[2][1] ~= "" then
            SetLine(row.right, data[2])
            row.rightWidth = math.ceil(row.right:GetUnboundedStringWidth()) + 1
        else
            row.right:Hide()
            row.rightWidth = nil
        end
    end
    for index = #lines + 1, #rows do
        rows[index].left:Hide()
        rows[index].right:Hide()
    end
end

local function LayoutRows(count, width, place)
    local y = 0
    for index = 1, count do
        local row = rows[index]
        local left, right = row.left, row.right
        local rightWidth = row.rightWidth and math.min(row.rightWidth, math.floor(width * 0.45)) or 0
        left:SetWidth(width - rightWidth - (rightWidth > 0 and 8 or 0))
        if rightWidth > 0 then right:SetWidth(rightWidth) end
        if place then
            left:ClearAllPoints()
            left:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
            if rightWidth > 0 then
                right:ClearAllPoints()
                right:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
            end
        end
        y = y + math.ceil(math.max(row.fontHeight, left:GetStringHeight(),
            rightWidth > 0 and right:GetStringHeight() or 0)) + 1
    end
    return y
end

local function Render(lines, rect, compact, nativeScale)
    PrepareRows(lines)
    local width = rect.width - horizontalInset
    local chromeHeight = verticalInset + bottomClearance
    local height = rect.maxHeight - chromeHeight
    local function Fits(scale)
        if content:GetScale() ~= scale then content:SetScale(scale) end
        local actualScale = content:GetScale()
        return LayoutRows(#lines, width / actualScale) * actualScale <= height
    end

    if not Fits(nativeScale or 1) then
        if nativeScale then return false end
        -- Measure at each candidate's actual scale because wrapping and line
        -- height can change with the font's pixel metrics.
        local low, high = 0, 1
        for _ = 1, 8 do
            local candidate = (low + high) / 2
            if Fits(candidate) then
                low = candidate
            else
                high = candidate
            end
        end
        if low == 0 or not Fits(low) then return false end
    end

    local scale = content:GetScale()
    local logicalWidth = width / scale
    local logicalHeight = LayoutRows(#lines, logicalWidth, true)
    local renderedHeight = logicalHeight * scale
    if renderedHeight > height then return false end
    local cardHeight = math.min(rect.maxHeight, math.ceil(renderedHeight + chromeHeight))
    if not compact then cardHeight = math.max(rect.height, cardHeight) end
    frame:SetSize(rect.width, cardHeight)
    viewport:SetSize(width, cardHeight - verticalInset)
    content:SetSize(logicalWidth, logicalHeight)
    return true
end

function Card:Refresh(tip, rect, dockSkin, needsWrap, compact, nativeScale, aboveTracker)
    if rect.width <= 50 or rect.height <= 25 then return false end
    local lines, clipped = ReadTooltip(tip, dockSkin, nativeScale ~= nil)
    if not lines or not (needsWrap or clipped) then return false end
    compact = compact or clipped or false
    if not frame then Build() end
    local before = self.rect
    if before ~= rect then
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", Dock.Canvas, "BOTTOMLEFT", rect.x, rect.y)
        if not before or rect.width ~= before.width or rect.height ~= before.height or rect.maxHeight ~= before.maxHeight then
            snapshot = nil
        end
        self.rect = rect
    end
    if self.compact ~= compact or self.nativeScale ~= nativeScale or not SameText(lines, snapshot) then
        if not Render(lines, rect, compact, nativeScale) then
            snapshot = nil
            return false
        end
        snapshot, self.compact, self.nativeScale = lines, compact, nativeScale
    end
    local wasShown = frame:IsShown()
    if not wasShown then frame:Show() end
    if aboveTracker and (before ~= rect or not wasShown) then frame:Raise() end
    return true, compact
end

function Card:Hide()
    if not frame then return end
    if fadeRemaining then
        fadeRemaining = nil
        frame:SetScript("OnUpdate", nil)
        frame:SetAlpha(opacity)
    end
    if not frame:IsShown() then return end
    frame:Hide()
    snapshot = nil
end

local function UpdateFade(_, elapsed)
    fadeRemaining = fadeRemaining - elapsed
    if fadeRemaining <= 0 then
        Card:Hide()
    else
        frame:SetAlpha(opacity * fadeRemaining / fadeDuration)
    end
end

function Card:FadeOut()
    if not frame or not frame:IsShown() or fadeRemaining then return end
    fadeRemaining = fadeDuration
    frame:SetScript("OnUpdate", UpdateFade)
end
