local addon, Dock = ...
local Fonts = {}
Dock.Fonts = Fonts
local dir = "Interface\\AddOns\\" .. addon .. "\\Media\\Fonts\\"
Fonts.list = {
    {"DockExtended", "Cabin Extended"}, {"Cabin", "Cabin"},
    {"NotoSans", "Noto Sans"}, {"Roboto", "Roboto"},
}
local files, active, gameFiles = {}, {}, {}
local secret = issecretvalue or function() return false end
local ResolveGameFile
local function loaded(name)
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name)
end

-- Native font metadata can be a symbolic name rather than an asset path.
-- Preserve concrete paths and only look up bare font-object aliases.
local function ConcreteFile(value)
    if secret(value) or type(value) ~= "string" then return end
    if value:match("^[%a_][%w_]*$") then return ResolveGameFile(value) end
    return value
end

function Fonts.Face(key, original, prefs)
    prefs = prefs or active
    local id = prefs[key]
    if not id or id == "match" then id = prefs.primary or "DockExtended" end
    return files[id] or ConcreteFile(original) or gameFiles[key] or gameFiles.primary
        or ConcreteFile(STANDARD_TEXT_FONT) or original or STANDARD_TEXT_FONT
end

local function effect(key, suffix, native)
    local value = key and active[key .. suffix]
    if value and value ~= "inherit" then return value end
    return active[(native and "ui" or "primary") .. suffix]
end

function Fonts.Flags(key, original, native)
    local mode = effect(key, "Outline", native)
    if not mode or mode == "keep" then return original or "" end
    local mono = (original or ""):find("MONOCHROME", 1, true)
    if mode == "none" then return mono and "MONOCHROME" or "" end
    return mono and ("MONOCHROME," .. mode) or mode
end

function Fonts.Shadow(obj, key, native)
    local mode = effect(key, "Shadow", native)
    if not (obj and obj.SetShadowOffset and obj.SetShadowColor) then return end
    if mode == "on" then
        obj:SetShadowColor(0, 0, 0, 1)
        obj:SetShadowOffset(1, -1)
    elseif mode == "off" then
        obj:SetShadowOffset(0, 0)
        obj:SetShadowColor(0, 0, 0, 0)
    end
end

-- Keep WoW's language fallback chain. A standalone SetFont can lose it
-- even when the requested file contains the characters.
local families, familyCount = {}, 0
local function MakeFamily(face, height)
    local members = {}
    for _, alphabet in ipairs({"roman", "russian", "korean", "simplifiedchinese", "traditionalchinese"}) do
        local path = face
        if alphabet ~= "roman" then
            local stock = GameFontNormalSmall:GetFontObjectForAlphabet(alphabet)
            path = stock and stock:GetFont()
            if not path then return end
        end
        members[#members+1] = {alphabet=alphabet, file=path, height=height, flags=Fonts.Flags("meter")}
    end
    familyCount = familyCount + 1
    return CreateFontFamily(addon .. "Multilingual" .. familyCount, members)
end

function Fonts.Multilingual(text, face, height)
    if CreateFontFamily and GameFontNormalSmall and GameFontNormalSmall.GetFontObjectForAlphabet then
        local key = face .. ":" .. height
        if families[key] == nil then
            local ok, family = pcall(MakeFamily, face, height)
            families[key] = ok and family or false
        end
        local family = families[key]
        if family then
            if text:GetFontObject() ~= family then
                local horizontal, vertical = text:GetJustifyH(), text:GetJustifyV()
                local r,g,b,a = text:GetTextColor()
                text:SetFontObject(family)
                text:SetJustifyH(horizontal)
                text:SetJustifyV(vertical)
                text:SetTextColor(r,g,b,a)
            end
            Fonts.Shadow(text, "meter")
            return
        end
    end
    text:SetFont(face, height, Fonts.Flags("meter"))
    Fonts.Shadow(text, "meter")
end

function Fonts.Size(size, key, native)
    local scale = tonumber(effect(key, "Scale", native))
    if not scale then scale = native and 100 or tonumber(active.scale) or 100 end
    return size * math.min(115, math.max(85, scale)) / 100
end

-- Only inspect font metadata. Names and combat values never determine a font.
function Fonts.Style(obj, key, preserveSize)
    if not (obj and obj.GetFont and obj.SetFont) then return end
    local file, size, flags = obj:GetFont()
    if secret(file) or secret(size) or secret(flags) or not file or not size then return end
    file = ConcreteFile(file)
    if not file then return end -- Do not style a font that could not be safely restored.
    local face, height = Fonts.Face(key, file), preserveSize and size or Fonts.Size(size, key)
    local styled = Fonts.Flags(key, flags)
    local previous
    if key == "chat" and obj.GetShadowOffset and obj.GetShadowColor and obj.SetShadowOffset and obj.SetShadowColor then
        previous = {offset={obj:GetShadowOffset()}, color={obj:GetShadowColor()}}
    end
    Fonts.Shadow(obj, key)
    if face == file and height == size and styled == (flags or "") and not previous then return end
    if obj:SetFont(face, height, styled) ~= false then return {file,size,flags or "", shadow=previous} end
end

function Fonts.Restore(obj, original)
    if not original then return end
    obj:SetFont(unpack(original))
    if original.shadow then
        obj:SetShadowOffset(unpack(original.shadow.offset))
        obj:SetShadowColor(unpack(original.shadow.color))
    end
end

-- Buttons change font objects on hover and disable. Keep our face in every state.
local buttonFonts = {}
function Fonts.Button(group, base)
    local key = (group or "menu") .. base
    if not buttonFonts[key] then
        local font = CreateFont(addon .. "Font" .. key)
        font:SetFontObject(_G[base])
        Fonts.Style(font, group or "menu")
        buttonFonts[key] = font
    end
    return buttonFonts[key]
end

function Fonts.Text(key, parent, ...)
    local text = parent:CreateFontString(...)
    Fonts.Style(text, key)
    return text
end

local native = {
    ui = {"GameFontNormal", "GameFontNormalSmall", "GameFontNormalLarge", "GameFontNormalHuge",
        "GameFontHighlight", "GameFontHighlightSmall", "GameFontHighlightLarge", "GameFontDisable",
        "GameFontDisableSmall", "GameFontDisableLarge",
        "SystemFont_Small", "SystemFont_Med1", "SystemFont_Med2", "SystemFont_Large"},
    units = {"TextStatusBarText", "TextStatusBarTextLarge", "PlayerName", "TargetFrameTextureFrameName",
        "FocusFrameTextureFrameName", "PetName"},
    plates = {"SystemFont_NamePlate", "SystemFont_NamePlateFixed", "SystemFont_LargeNamePlate",
        "SystemFont_LargeNamePlateFixed", "SystemFont_NamePlate_Outlined", "SystemFont_NamePlateCastBar"},
    combat = {"CombatTextFont", "CombatTextFontOutline"},
    quests = {"QuestFont", "QuestFont_Large", "QuestFont_Huge", "QuestFont_Super_Huge",
        "QuestFont_Shadow_Small", "QuestFont_Shadow_Huge", "QuestFont_Enormous", "QuestFontNormalSmall",
        "QuestFontHighlight", "QuestFontLeft", "QuestTitleFont", "QuestTitleFontBlackShadow"},
    books = {"MailTextFontNormal", "InvoiceTextFontNormal", "InvoiceTextFontSmall", "ItemTextFontNormal"},
    zone = {"ZoneTextFont", "SubZoneTextFont", "PVPInfoTextFont"},
    nativeTips = {"GameTooltipHeader", "GameTooltipHeaderText", "GameTooltipText", "GameTooltipTextSmall", "Tooltip_Med", "Tooltip_Small"},
    nativeChat = {"ChatFontNormal", "ChatFontSmall"},
    nativeBars = {"NumberFontNormal", "NumberFontNormalSmall", "NumberFontNormalSmallGray", "NumberFontNormalLarge"},
    world = {},
}
local globals = {ui="STANDARD_TEXT_FONT", plates="NAMEPLATE_FONT", world="UNIT_NAME_FONT", combat="DAMAGE_TEXT_FONT"}

-- Unset native categories inherit the interface preference. An explicit
-- "default" leaves that category alone, even when the parent is customised.
function Fonts.NativeFace(key)
    local id = active[key]
    if not id or id == "interface" then id = active.ui end
    if id == "match" then id = active.primary or "DockExtended" end
    return files[id]
end

function Fonts.Owner(key)
    if key == "plates" and loaded("Plater") then return "Plater" end
    if key == "combat" and loaded("PlateSCT") then return "PlateSCT" end
    if key == "nativeChat" and loaded("Chattynator") then return "Chattynator" end
    if key == "objective" then
        local kind = Dock.QuestRoutes.Tracker()
        if kind ~= "native" then return Dock.QuestRoutes.labels[kind] end
    end
    if key == "units" and loaded("BetterBlizzFrames") then
        local db = BetterBlizzFramesDB
        if Dock.IsReadableTable(db) and (db.changeUnitFrameFont or db.changeUnitFrameValueFont or db.changeAllFontsIngame) then
            return "BetterBlizzFrames"
        end
    end
end

local function ApplyNative(obj, face, key)
    if not (obj and obj.GetFont and obj.SetFont) then return end
    -- Preserve the other alphabets on Blizzard font families.
    if obj.GetFontObjectForAlphabet then
        local alphabet = GetLocale and GetLocale() == "ruRU" and "russian" or "roman"
        obj = obj:GetFontObjectForAlphabet(alphabet) or obj
    end
    local _, size, flags = obj:GetFont()
    if secret(size) or secret(flags) or not size then return end
    if key == "combat" then return obj:SetFont(face, size, flags or "") end
    obj:SetFont(face, Fonts.Size(size, key, true), Fonts.Flags(key, flags, true))
    Fonts.Shadow(obj, key, true)
end

-- File discovery is independent of rendering and of LibSharedMedia.
-- Never let an uninitialised FontString reject a known asset for every widget.
local function Discover()
    local missing = {}
    local check = C_UIFileAsset and C_UIFileAsset.IsKnownFile
    for _, font in ipairs(Fonts.list) do
        local path = dir .. font[1] .. ".ttf"
        local known = true
        if check then
            local ok, result = pcall(check, path)
            if ok and result == false then known = false end
        end
        if known then
            files[font[1]] = path
        else
            files[font[1]] = nil
            missing[#missing+1] = font[2]
        end
    end
    if #missing > 0 then print(addon .. " missing font files: " .. table.concat(missing, ", ")) end
end

local function ShareFonts()
    if active.share == false then return end
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not media then return end
    for _, font in ipairs(Fonts.list) do
        local path = files[font[1]]
        if path then
            local mask = media.LOCALE_BIT_western
            if font[1] ~= "Cabin" and mask and media.LOCALE_BIT_ruRU then mask = mask + media.LOCALE_BIT_ruRU end
            local ok = pcall(media.Register, media, "font", font[2] .. " (" .. addon .. ")", path, mask)
            if not ok then print(addon .. " could not share " .. font[2]) end
        end
    end
end

-- Report the font on the actual widget without reading any player or chat text.
local function CurrentFile(obj)
    if not obj or not obj.GetFont then return end
    local ok, path = pcall(obj.GetFont, obj)
    if ok and not secret(path) and type(path) == "string" then return path end
end

local function Filename(path)
    return path and path:match("[^/\\]+$") or "unavailable"
end

function Fonts.Diagnose(report, settings)
    if InCombatLockdown() then report("Check fonts outside combat.") return end
    local function inspect(label, key, obj)
        local id = active[key]
        if not id or id == "match" then id = active.primary or "DockExtended" end
        local requested = id == "default" and "game" or (files[id] and id or id .. " (missing)")
        report(label .. " requested " .. requested .. ", actual " .. Filename(CurrentFile(obj)))
    end
    inspect("Dock", "dock", Dock.Player.portrait and Dock.Player.portrait.label)
    inspect("Menu", "menu", buttonFonts.menuGameFontHighlightSmall)
    inspect("ChatFrame1", "chat", ChatFrame1)
    inspect("Meter", "meter", Dock.MeterSizing:NameLabel())
    Dock.ActionButtons:InspectFonts(Dock.Layout.GetFloatingSource(settings, "offense"), "Offensive", inspect)
    Dock.ActionButtons:InspectFonts(Dock.Layout.GetFloatingSource(settings, "healing"), "Support", inspect)
end

-- The client may return a font object name (e.g. GameFontWhite)
-- instead of a file. Follow these aliases before handing anything to SetFont.
ResolveGameFile = function(value)
    local seen = {}
    for _ = 1, 12 do
        if value == nil or secret(value) then return end
        local kind = type(value)
        if kind ~= "string" and kind ~= "table" and kind ~= "userdata" then return end
        if seen[value] then return end
        seen[value] = true
        if kind == "string" then
            local ext = value:lower():match("%.([%a%d]+)$")
            if ext == "ttf" or ext == "otf" or ext == "ttc" or ext == "fon" then
                local check = C_UIFileAsset and C_UIFileAsset.IsKnownFile
                if check then
                    local ok, known = pcall(check, value)
                    if ok and not secret(known) and known == false then return end
                end
                return value
            end
            value = _G[value]
        else
            local path = CurrentFile(value)
            if not path and value.GetFontObjectForAlphabet then
                local ok, font = pcall(value.GetFontObjectForAlphabet, value, "roman")
                if ok and not secret(font) then path = font end
            end
            value = path
        end
    end
end

-- Capture the original faces before applying any interface overrides.
local function CaptureGameFonts()
    gameFiles.primary = ResolveGameFile(STANDARD_TEXT_FONT) or ResolveGameFile(GameFontNormal)
        or ResolveGameFile(GameFontHighlight)
    for key, objects in pairs(native) do
        local path = globals[key] and ResolveGameFile(_G[globals[key]])
        if not path then
            for _, name in ipairs(objects) do
                path = ResolveGameFile(_G[name])
                if path then break end
            end
        end
        gameFiles[key] = path
    end
    gameFiles.objective = ResolveGameFile(ObjectiveTrackerLineFont)
end

function Fonts.GameChoice(key)
    local path = gameFiles[key] or gameFiles.primary
    if not path then return nil, "Game (native font)" end
    local name = Filename(path):gsub("%.[^%.]+$", "")
    local names = {FRIZQT__="Friz Quadrata", ARIALN="Arial Narrow", MORPHEUS="Morpheus", SKURRI="Skurri"}
    return path, "Game (" .. (names[name:upper()] or name) .. ")"
end

function Fonts.Start(settings)
    CaptureGameFonts()
    active = Dock.CopyPreferences(settings.fonts or {})
    Discover()
    ShareFonts()
    if InCombatLockdown() then return end
    for key, objects in pairs(native) do
        local face = Fonts.NativeFace(key)
        if face and not Fonts.Owner(key) then
            if globals[key] and _G[globals[key]] then _G[globals[key]] = face end
            if key == "units" then
                for _, unit in ipairs({"PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame"}) do
                    local frame = _G[unit]
                    if frame then pcall(ApplyNative, frame.name or frame.Name, face, key) end
                end
            end
            for _, name in ipairs(objects) do
                local ok = pcall(ApplyNative, _G[name], face, key)
                if not ok then print(addon .. " skipped font for " .. name) end
            end
        end
    end
end

-- Selecting the implicit default again should clear the pending indicator.
local defaults = {primary="DockExtended", scale=100, share=true, ui="default", objective="interface"}
for key in pairs(native) do
    if key ~= "ui" then defaults[key] = "interface" end
end
for _, key in ipairs({"dock","actions","frames","chat","tips","tracker","meter","party","menu"}) do
    defaults[key] = "match"
end

function Fonts.Pending(settings)
    local prefs = settings.fonts or {}
    for key, value in pairs(active) do
        local selected = prefs[key]
        if selected == nil then selected = defaults[key] end
        if selected ~= value then return true end
    end
    for key, value in pairs(prefs) do
        if active[key] == nil and defaults[key] ~= value then return true end
    end
    return false
end
