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
