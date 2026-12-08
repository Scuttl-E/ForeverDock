local _, Dock = ...

local Skins = {}
Dock.WindowSkins = Skins
Skins.Panels = {
    { key = "chat", label = "Chat window and tabs" },
    { key = "minimap", label = "Square minimap" },
    { key = "meter", label = "Damage meter" },
    { key = "tooltips", label = "Tooltip border" },
}

local preferences, profile, active
local isSecret = issecretvalue or function() return false end
local meterWindows = setmetatable({}, { __mode = "k" })
local fonts = setmetatable({}, { __mode = "k" })
local meterOwner
local optionsPanelHooked, hiddenOptionsBackground
local events = CreateFrame("Frame")

local function HideOverflowingOptionsBackground(panel)
    if not active or hiddenOptionsBackground or not (panel.Bg and panel.Bg:IsShown()) then return end
    local panelRight, panelBottom = panel:GetRight(), panel:GetBottom()
    if not panelRight or not panelBottom then return end
    for _, region in ipairs({panel:GetRegions()}) do
        if region.GetAtlas and region:GetAtlas() == "Options_InnerFrame" and region:IsShown() then
            local right, bottom = region:GetRight(), region:GetBottom()
            -- Forever's fixed-size inner atlas can spill past the native panel.
            if (right and right > panelRight + 1) or (bottom and bottom < panelBottom - 1) then
                region:Hide()
                hiddenOptionsBackground = region
            end
            return
        end
    end
end

function Skins:Init(settings)
    if type(settings.windowSkins) ~= "table" then settings.windowSkins = {} end
    preferences, profile = settings.windowSkins, settings
end

function Skins:Wanted(key)
    return preferences[key] ~= false
end

function Skins:IsEnabled(key)
    return active and Dock.Layout.Managed(profile, key) and self:Wanted(key)
end

local function Artwork(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:EnableMouse(false)
    return frame
end

local function StyleFont(text)
    if not text then return end
    -- FontManager publishes the selected General UI face here, including Cabin (FM).
    local desired = STANDARD_TEXT_FONT
    local path, size, flags = text:GetFont()
    if isSecret(path) or isSecret(size) or isSecret(flags) or isSecret(desired)
        or type(desired) ~= "string" or desired == "" or type(path) ~= "string"
        or type(size) ~= "number" or size <= 0 or path == desired then return end
    local original = fonts[text]
    if not original or path ~= original.applied then original = { path = path } end
    text:SetFont(desired, size, flags)
    if text:GetFont() == desired then
        original.applied = desired
        fonts[text] = original
    end
end

local function StyleEntry(entry)
    local bar = entry and entry.StatusBar
    if bar then
        StyleFont(bar.Name)
        StyleFont(bar.Value)
    end
end

local function StyleMeterText(window)
    StyleFont(window.SessionTimer)
    StyleFont(window.DamageMeterTypeDropdown and window.DamageMeterTypeDropdown.TypeName)
    StyleFont(window.SessionDropdown and window.SessionDropdown.SessionName)
    StyleFont(window.MinimizeContainer.NotActive)
    StyleEntry(window.MinimizeContainer.LocalPlayerEntry)
end

local function FitMeterBody(skin)
    if not skin.active then return end
    local container = skin.body:GetParent()
    local scroll = container.ScrollBox
    local extent, visible = scroll:GetDerivedExtent(), scroll:GetVisibleExtent()
    local count = scroll:GetDataProviderSize()
    if isSecret(extent) or isSecret(visible) or isSecret(count) then
        skin.body:Hide()
        return
    end
    local height = 0
    if count > 0 and visible > 0 and extent > 0 then
        -- The list starts two units below the header. Leave four at the foot
        -- for the rim and Blizzard's pinned local-player row on a full list.
        height = math.min(extent, visible) + 6
    elseif container.NotActive then
        local message = container.NotActive:GetText()
        if not isSecret(message) and message and message ~= "" then
            local textHeight = container.NotActive:GetStringHeight()
            if not isSecret(textHeight) and textHeight > 0 then height = math.ceil(textHeight) + 8 end
        end
    end
    if height > 0 and skin.body:GetHeight() ~= height then skin.body:SetHeight(height) end
    skin.body:SetShown(height > 0)
end

local function PlaceHeaderControl(skin, control, point, relative, relativePoint, x, y)
    if not control or not relative or skin.anchors[control] then return end
    -- Leave native placement intact until every anchor can be read and restored.
    local points = Dock.ReadNativePoints(control)
    if not points or #points == 0 then return end
    skin.anchors[control] = points
    control:ClearAllPoints()
    control:SetPoint(point, relative, relativePoint, x, y)
    return true
end

local function Stroke(face, w, h, x, rotation)
    local stroke = face:CreateTexture(nil, "ARTWORK")
    stroke:SetSize(w, h)
    stroke:SetPoint("CENTER", face, "CENTER", x or 0, 0)
    if rotation then stroke:SetRotation(rotation) end
    Dock.Theme.Color(stroke, "SetColorTexture", "highlight", 0.98, 0.82, 0.50)
    return stroke
end

local function HeaderFace(skin, button, role)
    if not button then return end
    local face = skin.faces[button]
    if not face then
        face = Artwork(button)
        face:SetFrameLevel(button:GetFrameLevel())
        face:SetSize(18, 18)
        if role == "session" then
            face:SetPoint("LEFT", button, "LEFT")
            face:SetPoint("RIGHT", button, "RIGHT")
        else
            face:SetPoint("CENTER", button, "CENTER")
        end
        Dock.Theme.SetWindowSurface(face, "tab", true)
        local hover = face:CreateTexture(nil, "BORDER")
        hover:SetPoint("TOPLEFT", face, "TOPLEFT", 3, -3)
        hover:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -3, 3)
        Dock.Theme.Color(hover, "SetColorTexture", "highlight", 1, 0.86, 0.56, 0.20)
        hover:Hide()
        button:HookScript("OnEnter", function() hover:Show() end)
        button:HookScript("OnLeave", function() hover:Hide() end)
        if role == "type" then
            Stroke(face, 6, 2, -2, -math.pi / 4)
            Stroke(face, 6, 2, 2, math.pi / 4)
        elseif role == "settings" then
            local icon = face:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("CENTER", face, "CENTER")
            icon:SetSize(15, 15)
            Dock.Theme.SetTexture(icon, Dock.Theme.OptionsIcon)
        elseif role == "minimize" then
            Stroke(face, 8, 2)
            local vertical = Stroke(face, 2, 8)
            local window = button:GetParent()
            local function Sync() vertical:SetShown(window:IsMinimized()) end
            hooksecurefunc(window, "SetMinimized", Sync)
            Sync()
        end
        skin.faces[button] = face
    end
    -- Text such as the current session is still rendered by the native control.
    for _, region in ipairs({button:GetRegions()}) do
        if region:IsObjectType("Texture") then
            skin.originalArt[region] = region:GetAlpha()
            region:SetAlpha(0)
        end
    end
    face:Show()
end

local function StyleMeterWindow(window)
    local container = window.MinimizeContainer
    if not (window.Header and container and container.ScrollBox) then return end
    local skin = meterWindows[window]
    if not skin then
        local header = Artwork(window)
        header:SetAllPoints(window.Header)
        header:SetFrameLevel(window:GetFrameLevel())
        Dock.Theme.PaintMeterWindow(header)

        -- Parenting this to the native body makes the rim collapse with the session list.
        local body = Artwork(container)
        body:SetFrameLevel(container:GetFrameLevel())
        body:SetPoint("TOPLEFT", window.Header, "BOTTOMLEFT")
        body:SetPoint("TOPRIGHT", window.Header, "BOTTOMRIGHT")
        Dock.Theme.PaintMeterWindow(body)

        skin = { header = header, body = body, anchors = {}, faces = {}, originalArt = {} }
        meterWindows[window] = skin
        local scrollBox = container.ScrollBox
        scrollBox:RegisterCallback(BaseScrollBoxEvents.OnLayout, FitMeterBody, skin)
        scrollBox:RegisterCallback(BaseScrollBoxEvents.OnSizeChanged, FitMeterBody, skin)
        hooksecurefunc(window, "UpdateNotActiveText", function() FitMeterBody(skin) end)
        if scrollBox and ScrollUtil and ScrollUtil.AddInitializedFrameCallback then
            ScrollUtil.AddInitializedFrameCallback(scrollBox, function(_, entry)
                if Skins:IsEnabled("meter") then
                    if skin.font ~= STANDARD_TEXT_FONT then
                        skin.font = STANDARD_TEXT_FONT
                        StyleMeterText(window)
                    end
                    StyleEntry(entry)
                end
            end, skin)
        end
    end

    local typeButton = window.DamageMeterTypeDropdown
    if not InCombatLockdown() then
        PlaceHeaderControl(skin, window.SessionTimer, "LEFT", window.Header, "LEFT", 6, 0)
        PlaceHeaderControl(skin, typeButton, "LEFT", window.SessionTimer, "RIGHT", 0, 0)
        PlaceHeaderControl(skin, window.MinimizeButton, "RIGHT", window.Header, "RIGHT", -6, 0)
        PlaceHeaderControl(skin, window.SettingsDropdown, "CENTER", window.MinimizeButton, "CENTER", -24, 0)
        PlaceHeaderControl(skin, window.SessionDropdown, "RIGHT", window.SettingsDropdown, "CENTER", -15, 0)
        if typeButton and window.SessionDropdown
            and PlaceHeaderControl(skin, typeButton.TypeName, "LEFT", typeButton, "RIGHT", 1, 0) then
            typeButton.TypeName:SetPoint("RIGHT", window.SessionDropdown, "LEFT", -5, 0)
        end
    end

    if not skin.active then
        skin.active = true
        HeaderFace(skin, typeButton, "type")
        HeaderFace(skin, window.MinimizeButton, "minimize")
        HeaderFace(skin, window.SettingsDropdown, "settings")
        HeaderFace(skin, window.SessionDropdown, "session")
        if container.NotActive then
            skin.labelJustify = container.NotActive:GetJustifyV()
            container.NotActive:SetJustifyV("TOP")
        end
        if container.Background then
            skin.backgroundShown = container.Background:IsShown()
            container.Background:Hide()
        end
    end
    local alpha = window.Header:GetAlpha()
    if skin.headerAlpha == nil or alpha ~= 0 then skin.headerAlpha = alpha end
    window.Header:SetAlpha(0)
    skin.header:Show()
    FitMeterBody(skin)
    skin.font = STANDARD_TEXT_FONT
    StyleMeterText(window)
    local scrollBox = window.MinimizeContainer.ScrollBox
    if scrollBox and scrollBox.ForEachFrame then scrollBox:ForEachFrame(StyleEntry) end
end

local function RestoreMeter()
    for window, skin in pairs(meterWindows) do
        skin.active = false
        skin.header:Hide()
        skin.body:Hide()
        if skin.headerAlpha ~= nil and window.Header:GetAlpha() == 0 then
            window.Header:SetAlpha(skin.headerAlpha)
        end
        skin.headerAlpha = nil
        if skin.backgroundShown then window.MinimizeContainer.Background:Show() end
        skin.backgroundShown = nil
        if skin.labelJustify then window.MinimizeContainer.NotActive:SetJustifyV(skin.labelJustify) end
        skin.labelJustify = nil
        for _, face in pairs(skin.faces) do face:Hide() end
        for region, alpha in pairs(skin.originalArt) do
            region:SetAlpha(alpha)
            skin.originalArt[region] = nil
        end
        for control, points in pairs(skin.anchors) do
            control:ClearAllPoints()
            for _, point in ipairs(points) do control:SetPoint(unpack(point, 1, 5)) end
            skin.anchors[control] = nil
        end
    end
    for text, original in pairs(fonts) do
        local path, size, flags = text:GetFont()
        if not isSecret(path) and not isSecret(size) and not isSecret(flags) and path == original.applied then
            text:SetFont(original.path, size, flags)
        end
        fonts[text] = nil
    end
end

local function RefreshMeter()
    local styled = Skins:IsEnabled("meter")
    if not styled then RestoreMeter() end
    if not active or not Dock.Layout.Managed(profile, "meter") or not (DamageMeter and DamageMeter.ForEachSessionWindow and DamageMeter.SetupSessionWindow) then
        Dock.Appearance:SetGroup("meter", nil, {})
        return
    end
    if meterOwner ~= DamageMeter then
        meterOwner = DamageMeter
        hooksecurefunc(DamageMeter, "SetupSessionWindow", function()
            if not active then return end
            if InCombatLockdown() then
                events:RegisterEvent("PLAYER_REGEN_ENABLED")
            else
                RefreshMeter()
            end
        end)
    end
    local areas, windows = {}, {}
    DamageMeter:ForEachSessionWindow(function(window)
        if styled then StyleMeterWindow(window) end
        windows[#windows + 1] = window
        areas[#areas + 1] = window.Header or window
        local skin = meterWindows[window]
        areas[#areas + 1] = styled and skin and skin.body or window.MinimizeContainer
    end)
    Dock.Appearance:SetGroup("meter", areas, windows)
end

function Skins:Refresh()
    Dock.Chat:RefreshWindowSkin()
    Dock.Tooltip:RefreshWindowSkin()
    Dock.Minimap:SetEnabled(self:IsEnabled("minimap"))
    local mapFrames = {}
    if active and Dock.Layout.Managed(profile, "minimap") then
        for _, frame in pairs({MinimapCluster, Minimap, HybridMinimap, GameTimeFrame, TimeManagerClockButton}) do
            mapFrames[#mapFrames + 1] = frame
        end
    end
    local mapAreas = {Minimap}
    for _, region in pairs({HybridMinimap, Dock.MinimapLayout:GetHeaderFrame(), MinimapCluster and MinimapCluster.ZoneTextButton,
        MinimapCluster and MinimapCluster.Tracking, GameTimeFrame, TimeManagerClockButton}) do
        mapAreas[#mapAreas + 1] = region
    end
    Dock.Appearance:SetGroup("minimap", mapAreas, mapFrames, function() return Dock.MinimapLayout:IsMoving() end)
    RefreshMeter()
end

function Skins:SetEnabled(key, enabled)
    for _, panel in ipairs(self.Panels) do
        if key == panel.key then
            preferences[key] = not not enabled
            self:Refresh()
            return true
        end
    end
    return false
end

function Skins:Apply()
    active = true
    events:RegisterEvent("ADDON_LOADED")
    if SettingsPanel then
        if optionsPanelHooked ~= SettingsPanel then
            SettingsPanel:HookScript("OnShow", HideOverflowingOptionsBackground)
            optionsPanelHooked = SettingsPanel
        end
        if SettingsPanel:IsShown() then HideOverflowingOptionsBackground(SettingsPanel) end
    end
    self:Refresh()
end

function Skins:Relinquish()
    active = false
    events:UnregisterAllEvents()
    if hiddenOptionsBackground then
        hiddenOptionsBackground:Show()
        hiddenOptionsBackground = nil
    end
    self:Refresh()
    return true
end

events:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_REGEN_ENABLED" then
        events:UnregisterEvent(event)
        if active then Skins:Refresh() end
    elseif name == "Blizzard_DamageMeter" or name == "Blizzard_TimeManager" or name == "Blizzard_HybridMinimap"
        or name == "Leatrix_Plus" or name == "FontManager" then
        C_Timer.After(0, function()
            if not active then return end
            if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED")
            else Skins:Refresh() end
        end)
    end
end)
