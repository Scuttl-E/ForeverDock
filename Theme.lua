local _, Dock = ...
local Theme = {}
Dock.Theme = Theme

local media = "Interface\\AddOns\\ForeverDock\\Media\\"

Theme.Default = "dreadforged"
Theme.Choices = {
    { id = "dreadforged", label = "Dreadforged Iron" },
    { id = "oak", label = "Brassbound Oak" },
    { id = "steel", label = "Forged Steel" },
    { id = "void", label = "Void Obsidian" },
    { id = "moonwood", label = "Kaldorei Moonwood" },
    { id = "sunstone", label = "Uldum Sunstone" },
}

local palettes = {
    oak = {},
    steel = {
        text = { 0.88, 0.92, 0.97 },
        highlight = { 0.88, 0.95, 1.00 },
        accent = { 0.58, 0.73, 0.88 },
        shade = { 0.10, 0.15, 0.21 },
    },
    void = {
        text = { 0.93, 0.90, 0.98 },
        highlight = { 0.88, 0.78, 0.99 },
        accent = { 0.69, 0.43, 0.89 },
        shade = { 0.16, 0.08, 0.24 },
        meterWell = { 0, 0, 0, 0.50 },
    },
    moonwood = {
        text = { 0.89, 0.95, 0.93 },
        highlight = { 0.79, 0.95, 0.91 },
        accent = { 0.47, 0.78, 0.71 },
        shade = { 0.12, 0.22, 0.21 },
        meterWell = { 0, 0, 0, 0.48 },
    },
    dreadforged = {
        text = { 0.96, 0.90, 0.86 },
        highlight = { 0.99, 0.82, 0.75 },
        accent = { 0.86, 0.37, 0.26 },
        actionTrim = { 138/255, 126/255, 125/255 }, -- Deck piping highlight
        shade = { 0.24, 0.10, 0.09 },
    },
    sunstone = {
        text = { 0.99, 0.95, 0.86 },
        highlight = { 1.00, 0.90, 0.66 },
        accent = { 0.88, 0.68, 0.38 },
        shade = { 0.08, 0.15, 0.26 },
        meterWell = { 0, 0, 0, 0.50 },
    },
}
local neutralColors = {
    surface = { 1, 1, 1 },
    recessed = { 0.70, 0.70, 0.70 },
    pressed = { 0.68, 0.68, 0.68 },
    disabled = { 0.45, 0.45, 0.45 },
}
local activeTheme = Theme.Default
local textureBindings = setmetatable({}, { __mode = "k" })
local colorBindings = setmetatable({}, { __mode = "k" })

local function TexturePath(asset)
    if activeTheme == "oak" then return asset end
    return media .. activeTheme .. "\\" .. asset:sub(#media + 1)
end

local function ApplyTexture(region, asset)
    region:SetTexture(TexturePath(asset[1]))
    if asset[2] ~= nil then region:SetTexCoord(unpack(asset, 2)) end
end

function Theme.SetTexture(region, asset, ...)
    local binding = { asset, ... }
    textureBindings[region] = binding
    ApplyTexture(region, binding)
end

function Theme.GetColor(role, r, g, b, a)
    if role == "actionTrim" and not palettes[activeTheme].actionTrim then role = "accent" end
    local color = activeTheme ~= "oak" and (palettes[activeTheme][role] or neutralColors[role])
    if color then return color[1], color[2], color[3], color[4] or a end
    return r, g, b, a
end

local function ApplyColor(region, binding)
    local r, g, b, a = Theme.GetColor(binding.role, unpack(binding.base))
    region[binding.method](region, r, g, b, a)
end

function Theme.Color(region, method, role, r, g, b, a)
    local binding = { method = method, role = role, base = { r, g, b, a or 1 } }
    colorBindings[region] = binding
    ApplyColor(region, binding)
end

function Theme.UnbindColor(region)
    colorBindings[region] = nil
end

function Theme.GetTheme()
    return activeTheme
end

function Theme.SetTheme(id)
    if type(id) ~= "string" or not palettes[id] then id = Theme.Default end
    if id == activeTheme then return id end
    activeTheme = id
    -- These are dock-owned regions, including textures attached to native action buttons.
    -- Swap their art in place so layout, opacity, click handling and button states stay intact.
    for region, asset in pairs(textureBindings) do ApplyTexture(region, asset) end
    for region, binding in pairs(colorBindings) do ApplyColor(region, binding) end
    return id
end

Theme.Wood = media .. "Walnut.tga"
Theme.MeterFill = media .. "MeterFill.tga"
Theme.ResourceFill = media .. "ResourceFill.tga"
Theme.MeterMask = media .. "MeterMask.tga"
Theme.ExperienceMask = media .. "ExperienceMask.tga"
Theme.PortraitRing = media .. "PortraitRing.tga"
Theme.PortraitWell = media .. "PortraitWell.tga"
Theme.Nameplate = media .. "Nameplate.tga"
Theme.BagsIcon = media .. "BagsIcon.tga"
Theme.WarhorseIcon = media .. "WarhorseIcon.tga"
Theme.MenuIcon = media .. "MenuIcon.tga"
Theme.OptionsIcon = media .. "OptionsIcon.tga"
local rim = media .. "BronzeRim.tga"
local sidePanel = media .. "SidePanel.tga"
local controlPlate = media .. "ControlPlate.tga"
local dockButton = media .. "DockButton.tga"
local deckTab = media .. "DeckTab.tga"
local meterChannel = media .. "MeterChannel.tga"
Theme.MeterChannel = meterChannel
local experienceChannel = media .. "ExperienceChannel.tga"
local deck = media .. "Deck.tga"
local tracker = media .. "Tracker.tga"
local buttonHighlight = { 0.88, 0.67, 0.38 }
local buttonHoverAlpha = 0.14

local panels = {
    side = { 10, 1.00, 1.00, 1.00, 0.98 },
    tray = { 9, 0.95, 0.91, 0.82, 1.00 },
    tooltip = { 7, 1.13, 1.03, 0.91, 1.00 },
    tab = { 6, 1.00, 0.91, 0.80, 1.00 },
    plaque = { 6, 1.07, 0.95, 0.80, 1.00 },
}

local columns, rows = { "LEFT", "LEFT", "RIGHT", "RIGHT" }, { "TOP", "TOP", "BOTTOM", "BOTTOM" }

local function PaintPanel(frame, look, asset, leftCut, topCut, outline, reusable, additive)
    local corner = look[1]
    local x, y = { 0, corner, -corner, 0 }, { 0, -corner, corner, 0 }
    local u, v = { 0, leftCut, 1 - leftCut, 1 }, { 0, topCut, 1 - topCut, 1 }
    for row = 1, 3 do
        for column = 1, 3 do
            if not outline or row ~= 2 or column ~= 2 then
                local index = (row - 1) * 3 + column
                local slice = reusable and reusable[index]
                if slice then
                    slice:ClearAllPoints()
                else
                    local layer = additive and "BORDER" or (outline and "ARTWORK" or "BACKGROUND")
                    slice = frame:CreateTexture(nil, layer, nil, outline and 0 or -7)
                    if additive then slice:SetBlendMode("ADD") end
                    if reusable then reusable[index] = slice end
                end
                Theme.SetTexture(slice, asset, u[column], u[column + 1], v[row], v[row + 1])
                slice:SetPoint("TOPLEFT", frame, rows[row] .. columns[column], x[column], y[row])
                slice:SetPoint("BOTTOMRIGHT", frame, rows[row + 1] .. columns[column + 1], x[column + 1], y[row + 1])
                if additive then
                    Theme.Color(slice, "SetVertexColor", "highlight", unpack(buttonHighlight))
                else
                    Theme.Color(slice, "SetVertexColor", "surface", look[2], look[3], look[4], look[5])
                end
            end
        end
    end
end

function Theme.PaintPanel(frame)
    Theme.Backdrop(frame, "side")
end

function Theme.PaintStatusPlate(frame)
    PaintPanel(frame, { 6, 0.91, 0.87, 0.81, 1 }, dockButton, 0.125, 0.25)
    local horizontal = frame:CreateTexture(nil, "BORDER")
    horizontal:SetPoint("LEFT", 7, 0)
    horizontal:SetPoint("RIGHT", -7, 0)
    horizontal:SetHeight(1)
    Theme.Color(horizontal, "SetColorTexture", "accent", 0.68, 0.46, 0.26, 0.33)
    local vertical = frame:CreateTexture(nil, "BORDER")
    vertical:SetPoint("TOP", 0, -4)
    vertical:SetPoint("BOTTOM", 0, 4)
    vertical:SetWidth(1)
    Theme.Color(vertical, "SetColorTexture", "accent", 0.68, 0.46, 0.26, 0.33)
end

function Theme.PaintTracker(frame)
    PaintPanel(frame, { 12, 1, 1, 1, 1 }, tracker, 12 / 180, 12 / 168)
end

function Theme.PaintMinimapRim(frame)
    -- The tracker edge slices also contain surface material inside the bevel.
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(media .. "MinimapRimMask.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(frame)
    local slices = {}
    PaintPanel(frame, { 8, 1, 1, 1, 1 }, tracker, 12 / 180, 12 / 168, true, slices)
    for _, slice in pairs(slices) do slice:AddMaskTexture(mask) end
end

local windowLooks = {
    chat = { 8, 1, 1, 1, 1 },
    chatTab = { 5, 1, 1, 1, 1 },
    tab = { 5, 1, 1, 1, 0.96 },
    tooltip = { 7, 1, 1, 1, 0.96 },
}

function Theme.SetChatTabState(frame, selected, hovered)
    local alpha = (selected and 0.32 or 0) + (hovered and buttonHoverAlpha or 0)
    if frame.chatTabGlowAlpha == alpha then return end
    frame.chatTabGlowAlpha = alpha
    for _, slice in ipairs(frame.chatTabGlow) do
        slice:SetAlpha(alpha)
        slice:SetShown(alpha > 0)
    end
end

local function PaintChatTab(frame, enabled)
    local look, asset, horizontalCut, verticalCut = windowLooks.chatTab, dockButton, 0.125, 0.25
    if not enabled then look, asset, horizontalCut, verticalCut = panels.tab, sidePanel, 14 / 64, 14 / 64 end
    PaintPanel(frame, look, asset, horizontalCut, verticalCut, false, frame.dockWindowSlices)
    frame.chatTabGlow = frame.chatTabGlow or {}
    -- Use the same shape and texture coordinates for light as for the button face.
    PaintPanel(frame, look, asset, horizontalCut, verticalCut, false, frame.chatTabGlow, true)
    if frame.chatTabGlowAlpha == nil then Theme.SetChatTabState(frame, false, false) end
end

-- Swap the artwork on the same nine textures. The fill and bevel then always
-- follow the same cut corners, including during theme and option changes.
function Theme.SetWindowSurface(frame, style, enabled)
    enabled = not not enabled
    if frame.dockWindowStyled == enabled then return end
    frame.dockWindowStyled = enabled
    frame.dockWindowSlices = frame.dockWindowSlices or {}
    if style == "chatTab" then
        PaintChatTab(frame, enabled)
    elseif enabled then
        PaintPanel(frame, windowLooks[style], tracker, 12 / 180, 12 / 168, false, frame.dockWindowSlices)
    elseif style == "chat" then
        -- SidePanel has transparency baked into its fill. Use a solid plate so
        -- the chat frame alone sets opacity, including at intermediate values.
        PaintPanel(frame, windowLooks.chat, controlPlate, 0.125, 0.25, false, frame.dockWindowSlices)
    else
        PaintPanel(frame, panels[style], sidePanel, 14 / 64, 14 / 64, false, frame.dockWindowSlices)
    end
end

function Theme.PaintMeterWindow(frame, slices)
    PaintPanel(frame, { 4, 1, 1, 1, 1 }, tracker, 12 / 180, 12 / 168, false, slices)
end

function Theme.StatusIconWell(frame)
    local well = frame:CreateTexture(nil, "BACKGROUND")
    Theme.SetTexture(well, dockButton)
    return well
end

local function PaintMeter(frame, texture, cap)
    local x = { 0, cap, -cap, 0 }
    local uv = { 0, 0.25, 0.75, 1 }
    for column = 1, 3 do
        local slice = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
        Theme.SetTexture(slice, texture, uv[column], uv[column + 1], 0, 1)
        slice:SetPoint("TOPLEFT", frame, "TOP" .. columns[column], x[column], 0)
        slice:SetPoint("BOTTOMRIGHT", frame, "BOTTOM" .. columns[column + 1], x[column + 1], 0)
    end
end

-- Keep the value range inside the two-unit lip of the 256 x 16 meter.
local function FitResourceMeter(shell, width, height)
    local meter = shell.resourceMeter
    local x, y = shell.flatInset or width / 128, shell.flatInset or height / 8
    meter:ClearAllPoints()
    meter:SetPoint("TOPLEFT", x, -y)
    meter:SetPoint("BOTTOMRIGHT", -x, y)
end

Theme.FitResourceMeter = FitResourceMeter

function Theme.ResourceMeter(shell)
    local mask, channel, well = Theme.Backdrop(shell, "meter")
    local meter = CreateFrame("StatusBar", nil, shell)
    meter:SetStatusBarTexture(Theme.ResourceFill)
    meter:GetStatusBarTexture():AddMaskTexture(mask)
    shell.resourceMeter = meter
    shell:SetScript("OnSizeChanged", FitResourceMeter)
    FitResourceMeter(shell, shell:GetWidth(), shell:GetHeight())
    return meter, mask, channel, well
end

function Theme.Backdrop(frame, style)
    if style == "meter" then
        local channel = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
        channel:SetAllPoints(frame)
        Theme.SetTexture(channel, meterChannel)

        -- Tint only the recess inside the shared health and power meter mask.
        local well = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
        well:SetAllPoints(channel)
        Theme.Color(well, "SetColorTexture", "meterWell", 0, 0, 0, 0)
        local mask = frame:CreateMaskTexture()
        mask:SetTexture(Theme.MeterMask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(channel)
        well:AddMaskTexture(mask)
        return mask, channel, well
    elseif style == "experience" then
        PaintMeter(frame, experienceChannel, 11)
    else
        PaintPanel(frame, panels[style], sidePanel, 14 / 64, 14 / 64)
    end
end

local function SizeTrayEdges(frame, _, height)
    -- Keep the atlas bevels at their design height until the XP-only tray
    -- needs the two edges to share the available space.
    local scale = math.min(frame.deckEdgeScale, math.max(0, height - 4) / 34)
    frame.deckArt[1]:SetHeight(16 * scale)
    frame.deckArt[3]:SetHeight(18 * scale)
end

function Theme.PaintDeck(frame, shoulderHeight)
    frame.deckEdgeScale = shoulderHeight / 60
    if not frame.deckArt then
        local top = frame:CreateTexture(nil, "BACKGROUND")
        local fill = frame:CreateTexture(nil, "BACKGROUND")
        local bottom = frame:CreateTexture(nil, "BACKGROUND")
        frame.deckArt = { top, fill, bottom }
        Theme.SetTexture(top, deck, 0, 1, 57 / 256, 73 / 256)
        Theme.SetTexture(fill, deck, 0, 1, 73 / 256, 174 / 256)
        Theme.SetTexture(bottom, deck, 0, 1, 174 / 256, 192 / 256)
        top:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, 0)
        top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, 0)
        bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 3)
        bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 3)
        fill:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
        fill:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")

        frame.deckShoulder = frame:CreateTexture(nil, "BACKGROUND")
        Theme.SetTexture(frame.deckShoulder, deck, 0, 1, 0, 57 / 256)
        frame:HookScript("OnSizeChanged", SizeTrayEdges)
    end
    SizeTrayEdges(frame, frame:GetWidth(), frame:GetHeight())
    local shoulder = frame.deckShoulder
    shoulder:ClearAllPoints()
    shoulder:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 1, 0)
    shoulder:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, shoulderHeight)
    return frame.deckArt, shoulder
end

function Theme.ButtonTrim(button)
    local trim = button:CreateTexture(nil, "OVERLAY", nil, -2)
    trim:SetAllPoints(button)
    Theme.SetTexture(trim, rim)
    return trim
end

local actionChamfer = media .. "ActionChamfer.tga"
local actionPulse = media .. "ActionPulse.tga"

function Theme.MaskActionTextures(frame)
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(actionChamfer, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" then
            region:AddMaskTexture(mask)
        end
    end
    return mask
end

local function ShapeCooldown(cooldown, red, alpha)
    if alpha then cooldown:SetSwipeTexture(actionChamfer, red, 0, 0, alpha) end
    cooldown:SetUseCircularEdge(true)
    cooldown:SetBlingTexture(actionPulse, 1, 1, 1, 1)
end

function Theme.SkinActionButton(button, swipeAlpha)
    local trim = Theme.ButtonTrim(button)
    local mask = Theme.MaskActionTextures(button)
    -- Cooldown widgets draw their own sweep independently of the icon textures.
    ShapeCooldown(button.cooldown, 0, swipeAlpha)
    if button.lossOfControlCooldown then
        ShapeCooldown(button.lossOfControlCooldown, 0.17, 0.64)
    end
    if button.chargeCooldown then
        -- The charge indicator uses the moving edge with its swipe disabled.
        ShapeCooldown(button.chargeCooldown)
    end
    return trim, mask
end

local function BuildButton(parent, secureTemplate, name, group)
    local button = CreateFrame("Button", name, parent, secureTemplate)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", 1, 0)
    label:SetPoint("RIGHT", -1, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    button:SetFontString(label)
    local normal = Dock.Fonts.Button(group, "GameFontHighlightSmall")
    button:SetNormalFontObject(normal)
    button:SetHighlightFontObject(normal)
    button:SetDisabledFontObject(Dock.Fonts.Button(group, "GameFontDisableSmall"))
    Theme.Color(label, "SetTextColor", "highlight", 1.00, 0.86, 0.63)
    return button
end

local function MenuFill(button, role, alpha, inset, layer)
    local function Tint()
        local fill = button:CreateTexture(nil, layer or "ARTWORK")
        if role == "danger" then
            fill:SetColorTexture(0.78, 0.12, 0.10, alpha)
        else
            Theme.Color(fill, "SetColorTexture", role, 0.94, 0.76, 0.53, alpha)
        end
        return fill
    end
    local middle = Tint()
    if not inset then
        middle:SetAllPoints(button)
        return middle
    end
    -- Anchor each end to the middle so fractional UI scales cannot open seams.
    middle:SetPoint("TOPLEFT", button, "TOPLEFT", 2.625, -4)
    middle:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2.625, 4)
    local edges = { middle }
    for _, side in ipairs({ "TOP", "BOTTOM" }) do
        local edge = Tint()
        local opposite = side == "TOP" and "BOTTOM" or "TOP"
        edge:SetPoint(side .. "LEFT", button, side .. "LEFT", 3.75, side == "TOP" and -2.625 or 2.625)
        edge:SetPoint(opposite .. "RIGHT", middle, side .. "RIGHT", -1.125, 0)
        edges[#edges + 1] = edge
    end
    function edges:SetShown(shown)
        for _, region in ipairs(self) do region:SetShown(shown) end
    end
    return edges
end

local function Highlight(button, plate)
    if plate then
        MenuFill(button, "highlight", 0.11, true, "HIGHLIGHT")
        return button
    end
    button:SetHighlightTexture("Interface\\Buttons\\WHITE8X8", "ADD")
    local highlight = button:GetHighlightTexture()
    highlight:ClearAllPoints()
    highlight:SetPoint("TOPLEFT", 4, -4)
    highlight:SetPoint("BOTTOMRIGHT", -4, 4)
    Theme.Color(highlight, "SetVertexColor", "highlight", 0.90, 0.75, 0.52, 0.10)
    return button
end

function Theme.Button(parent, group)
    local button = BuildButton(parent, nil, nil, group)
    PaintPanel(button, { 6, 0.88, 0.85, 0.79, 1 }, controlPlate, 0.125, 0.25)
    return Highlight(button, true)
end

local function SetExpanded(button, expanded)
    if button.expanded == expanded then return end
    button.expanded = expanded
    local angle = expanded and -math.pi / 2 or 0
    for i, stroke in ipairs(button.chevron) do
        local sign = i == 1 and 1 or -1
        stroke:ClearAllPoints()
        stroke:SetPoint("CENTER", button, "RIGHT", -9 + (expanded and sign * 2 or 0), expanded and 0 or sign * 2)
        stroke:SetRotation(angle - sign * math.pi / 4)
    end
    button.selection:SetShown(expanded)
end

function Theme.MenuButton(parent, style, group)
    if not style then return Theme.Button(parent, group) end
    local raised = style == "primary" or style == "danger"
    local button = raised and Theme.Button(parent, group) or Highlight(BuildButton(parent, nil, nil, group), style == "link" or style == "quiet")
    local label = button:GetFontString()
    if style == "navigation" or style == "disclosure" or style == "tab" or style == "primary" then
        button.selection = MenuFill(button, "highlight", style == "tab" and 0.30 or 0.17, raised)
        button.selection:SetShown(false)
    end
    if style == "primary" or style == "tab" or style == "step" or style == "grip" then
        MenuFill(button, "accent", style == "primary" and 0.28 or 0.13, raised)
    elseif style == "link" or style == "quiet" then
        local quiet = style == "quiet"
        PaintPanel(button, { 6, 0.91, 0.87, 0.81, quiet and 0.22 or 0.34 }, controlPlate, 0.125, 0.25)
        MenuFill(button, "highlight", quiet and 0.08 or 0.13, true)
        if quiet then label:SetAlpha(0.82) end
    elseif style == "danger" then
        MenuFill(button, "danger", 0.24, true)
    end
    if style == "navigation" or style == "disclosure" then
        label:ClearAllPoints()
        label:SetPoint("LEFT", style == "navigation" and 11 or 4, 0)
        label:SetPoint("RIGHT", style == "navigation" and -2 or -16, 0)
        label:SetJustifyH("LEFT")
    end
    if style == "disclosure" then
        button.chevron, button.SetExpanded = {}, SetExpanded
        for i = 1, 2 do
            local stroke = button:CreateTexture(nil, "OVERLAY")
            stroke:SetSize(7, 2)
            Theme.Color(stroke, "SetColorTexture", "highlight", 1, 0.85, 0.6)
            button.chevron[i] = stroke
        end
        button:SetExpanded(false)
    elseif style == "grip" then
        local grip = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        Theme.Color(grip, "SetTextColor", "highlight", 1, 0.85, 0.6)
        grip:SetPoint("LEFT", 3, 0)
        grip:SetText("::")
        label:SetPoint("LEFT", 12, 0)
    end
    return button
end

local function BuildSkinnedButton(parent, texture, secureTemplate, name, group)
    local button = BuildButton(parent, secureTemplate, name, group)
    local asset = TexturePath(texture)
    button:SetNormalTexture(asset)
    button:SetPushedTexture(asset)
    button:SetDisabledTexture(asset)
    button:SetHighlightTexture(asset, "ADD")
    local normal, pushed = button:GetNormalTexture(), button:GetPushedTexture()
    local disabled, highlight = button:GetDisabledTexture(), button:GetHighlightTexture()
    local binding = { texture }
    textureBindings[normal], textureBindings[pushed] = binding, binding
    textureBindings[disabled], textureBindings[highlight] = binding, binding
    Theme.Color(pushed, "SetVertexColor", "pressed", 0.72, 0.65, 0.57)
    Theme.Color(disabled, "SetVertexColor", "disabled", 0.49, 0.45, 0.41)
    Theme.Color(highlight, "SetVertexColor", "highlight",
        buttonHighlight[1], buttonHighlight[2], buttonHighlight[3], buttonHoverAlpha)
    return button
end

function Theme.DeckTab(parent, secureTemplate, name, group)
    return BuildSkinnedButton(parent, deckTab, secureTemplate, name, group or "dock")
end

local portraitTab = media .. "PortraitTab.tga"

function Theme.PortraitTabWell(frame)
    local well = frame:CreateTexture(nil, "BACKGROUND")
    well:SetAllPoints(frame)
    -- The open inner edge uses the same colour at every column.
    Theme.SetTexture(well, portraitTab, 0.875, 0.875, 0, 1)
end

function Theme.PortraitTab(parent, icon, mirrored)
    local button = BuildSkinnedButton(parent, portraitTab)
    local left, right = 0, 1
    if mirrored then left, right = 1, 0 end
    for _, region in ipairs({button:GetNormalTexture(), button:GetPushedTexture(),
        button:GetDisabledTexture(), button:GetHighlightTexture()}) do
        Theme.SetTexture(region, portraitTab, left, right, 0, 1)
    end
    local fill = button:CreateTexture(nil, "ARTWORK")
    fill:SetAllPoints(button)
    Theme.SetTexture(fill, portraitTab, left, right, 0, 1)
    Theme.Color(fill, "SetVertexColor", "accent", 0.87, 0.55, 0.24, 0.65)
    fill:SetBlendMode("ADD")
    fill:Hide()
    button.selectionFill = fill
    local glyph = button:CreateTexture(nil, "OVERLAY")
    Theme.SetTexture(glyph, media .. icon)
    button.glyph = glyph
    return button
end

local function AddActiveMark(button)
    local active = button:CreateTexture(nil, "OVERLAY")
    active:SetPoint("BOTTOM", 0, 3)
    active:SetSize(14, 2)
    Theme.Color(active, "SetColorTexture", "accent", 0.87, 0.55, 0.24, 0.95)
    active:Hide()
    button.activeMark = active
end

function Theme.DockToggle(parent, secureTemplate)
    local button = BuildSkinnedButton(parent, dockButton, secureTemplate, nil, "tracker")
    AddActiveMark(button)
    return button
end

-- The on and off plates share the same silhouette and metal bevel.
-- Switches use a semantic color pair in every theme. Giving each native
-- button-state texture the selected artwork avoids an ARTWORK-layer overlay
-- competing with normal, pushed, disabled or highlight textures. Do not put
-- these four regions in the theme texture registry: a theme refresh must not
-- recolor or replace the red/black state. The grip and label stay theme-owned.
local switchOff = media .. "dreadforged\\ControlPlate.tga"
local switchOn = media .. "dreadforged\\SwitchOn.tga"

local function PaintSwitchArt(button, selected)
    local asset = selected and switchOn or switchOff
    if not button.switchArt then
        button:SetNormalTexture(asset)
        button:SetPushedTexture(asset)
        button:SetDisabledTexture(asset)
        button:SetHighlightTexture(asset, "ADD")
        button.switchArt = { button:GetNormalTexture(), button:GetPushedTexture(),
            button:GetDisabledTexture(), button:GetHighlightTexture() }
        local normal, pushed, disabled, highlight = unpack(button.switchArt)
        normal:SetVertexColor(1, 1, 1, 1)
        pushed:SetVertexColor(0.84, 0.84, 0.84, 1)
        disabled:SetVertexColor(0.70, 0.70, 0.70, 1)
        highlight:SetVertexColor(1, 1, 1, 0.12)
    elseif button.switchAsset ~= asset then
        for _, region in ipairs(button.switchArt) do region:SetTexture(asset) end
    end
    button.switchAsset = asset
end

local function PaintSwitchAvailability(button)
    local alpha = button:IsEnabled() and 1 or 0.66
    button.switchThumb:SetAlpha(alpha)
    button:GetFontString():SetAlpha(alpha)
end

function Theme.ComponentSwitch(parent)
    local button = BuildButton(parent)
    local thumb = button:CreateTexture(nil, "OVERLAY", nil, -1)
    thumb:SetSize(14, 18)
    Theme.SetTexture(thumb, media .. "SwitchGrip.tga")
    button.switchThumb = thumb
    button:HookScript("OnEnable", PaintSwitchAvailability)
    button:HookScript("OnDisable", PaintSwitchAvailability)
    Theme.SetSwitch(button, false)
    return button
end

function Theme.SetSwitch(button, selected)
    selected = not not selected
    PaintSwitchArt(button, selected)
    PaintSwitchAvailability(button)
    local side = selected and "RIGHT" or "LEFT"
    local thumb = button.switchThumb
    thumb:ClearAllPoints()
    thumb:SetPoint(side, button, side, selected and -4 or 4, 0)
    local label = button:GetFontString()
    label:ClearAllPoints()
    label:SetPoint("LEFT", button, "LEFT", selected and 4 or 19, 0)
    label:SetPoint("RIGHT", button, "RIGHT", selected and -19 or -4, 0)
    button:SetText(selected and "On" or "Off")
end

function Theme.SetDockToggleActive(button, active)
    active = not not active
    if button.activeMark:IsShown() == active then return end
    local normal = button:GetNormalTexture()
    if active then
        Theme.Color(normal, "SetVertexColor", "highlight", 1, 0.86, 0.67)
    else
        Theme.UnbindColor(normal)
        normal:SetVertexColor(1, 1, 1)
    end
    button.activeMark:SetShown(active)
end
