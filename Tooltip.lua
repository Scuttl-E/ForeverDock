local _, Dock = ...
local Tooltip = {}
Dock.Tooltip = Tooltip
local Card = Dock.TooltipCard

local anchor, unitAnchor, dockPoint, unitPoint
local slot, worldSlot, unitSlot, current
local skins, observed = {}, {}
local fadedHealthBar, savedHealthAlpha
local savedScale, appliedScale
local priorStrata, priorLevel, raisedLevel
local preferences, nativeSuppressed
local nativeAlphas = setmetatable({}, { __mode = "k" })
local unitLeftInset, unitBottomInset = 8, 17
local isSecret = issecretvalue or function() return false end

local function IsPositiveNumber(value)
    return not isSecret(value) and type(value) == "number" and value > 0 and value < math.huge
end

local function IsAccessible(tip)
    return tip and not (tip.IsForbidden and tip:IsForbidden())
        and not (tip.HasAnyForbiddenAspects and tip:HasAnyForbiddenAspects())
end

local function ApplyNativeAlpha(tip)
    local state = nativeAlphas[tip]
    if not state or not IsAccessible(tip) then return end
    local alpha, shown = tip:GetAlpha(), tip:IsShown()
    if isSecret(alpha) or isSecret(shown) or type(alpha) ~= "number" then return end
    if alpha ~= state.applied then state.original = alpha end
    local original = state.original or alpha
    local target = original
    if tip == GameTooltip and nativeSuppressed then
        target = 0
    elseif slot and shown then
        target = original * Tooltip:GetOpacity() / 100
    end
    if math.abs(alpha - target) > 0.000001 then
        state.writing = true
        local ok = pcall(tip.SetAlpha, tip, target)
        state.writing = nil
        if not ok then return end
        alpha = tip:GetAlpha()
    end
    state.applied = alpha
    return original
end

local function ObserveAlpha(tip)
    if nativeAlphas[tip] then return end
    local state = {}
    nativeAlphas[tip] = state
    -- Preserve native alpha changes, including fades, before applying our multiplier.
    hooksecurefunc(tip, "SetAlpha", function()
        if state.writing then return end
        state.applied = nil
        ApplyNativeAlpha(tip)
    end)
    tip:HookScript("OnShow", ApplyNativeAlpha)
    tip:HookScript("OnHide", ApplyNativeAlpha)
    ApplyNativeAlpha(tip)
end

local function SuppressNative(tip)
    local original = ApplyNativeAlpha(tip)
    if IsPositiveNumber(original) then
        nativeSuppressed = true
        if not ApplyNativeAlpha(tip) then nativeSuppressed = nil end
    end
    return nativeSuppressed
end

local function RevealNative(tip)
    if not nativeSuppressed then return end
    nativeSuppressed = nil
    ApplyNativeAlpha(tip)
end

local function OpacityPercent(value)
    if type(value) ~= "number" or value ~= value then return 100 end
    return math.max(0, math.min(100, math.floor(value + 0.5)))
end

function Tooltip:Init(settings)
    preferences = settings
    preferences.tooltipOpacity = OpacityPercent(preferences.tooltipOpacity)
end

function Tooltip:GetOpacity()
    return preferences and preferences.tooltipOpacity or 100
end

function Tooltip:SetOpacity(value)
    preferences.tooltipOpacity = OpacityPercent(value)
    Card:SetOpacity(self:GetOpacity() / 100)
    for tip in pairs(nativeAlphas) do ApplyNativeAlpha(tip) end
end

local function RestoreSkin(tip)
    local skin = skins[tip or GameTooltip]
    if not skin then return end
    skin.frame:Hide()
    for art, alpha in pairs(skin.alphas) do
        if IsAccessible(art) then
            local value = art:GetAlpha()
            if not isSecret(value) and value == 0 then art:SetAlpha(alpha) end
        end
        skin.alphas[art] = nil
    end
end

local function MuteArt(skin, art)
    if not IsAccessible(art) then return end
    local alpha = art:GetAlpha()
    if IsPositiveNumber(alpha) then
        skin.alphas[art] = alpha
        art:SetAlpha(0)
    end
end

local function ShowSkin(tip)
    if not slot or not IsAccessible(tip) then return end
    local themed = Dock.WindowSkins:IsEnabled("tooltips")
    local inDock = tip == GameTooltip and current and not current.card
    local slice = tip.NineSlice
    if not IsAccessible(slice) then return end
    local shown = slice:IsShown()
    if isSecret(shown) then return end
    if not shown or (not themed and not inDock) or (tip == GameTooltip and current and current.card) then
        RestoreSkin(tip)
        return
    end
    local skin = skins[tip]
    if not skin then
        local level = tip:GetFrameLevel()
        if isSecret(level) then return end
        local frame = CreateFrame("Frame", nil, tip)
        frame:EnableMouse(false)
        frame:SetFrameLevel(math.max(0, level - 1))
        frame:SetAllPoints(tip)
        skin = {frame = frame, alphas = {}}
        skins[tip] = skin
    end
    Dock.Theme.SetWindowSurface(skin.frame, "tooltip", themed)
    -- Preserve native show/hide decisions while replacing only decorative art.
    MuteArt(skin, slice)
    MuteArt(skin, tip.TopOverlay)
    MuteArt(skin, tip.BottomOverlay)
    if not skin.frame:IsShown() then skin.frame:Show() end
end

local function Observe(tip)
    if isSecret(tip) or not IsAccessible(tip) or not tip.NineSlice or tip.IsEmbedded or observed[tip] then return end
    observed[tip] = true
    ObserveAlpha(tip)
    tip:HookScript("OnShow", ShowSkin)
    tip:HookScript("OnHide", RestoreSkin)
    if tip:IsShown() then ShowSkin(tip) end
end

local tooltipNames = {
    "GameTooltip", "BuffFrameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2", "EmbeddedItemTooltip",
    "GameSmallHeaderTooltip", "GameNoHeaderTooltip",
}

function Tooltip:RefreshWindowSkin()
    local enabled = Dock.WindowSkins:IsEnabled("tooltips")
    if slot then
        for _, name in ipairs(tooltipNames) do Observe(_G[name]) end
    end
    for tip, skin in pairs(skins) do
        if IsAccessible(tip) then
            Dock.Theme.SetWindowSurface(skin.frame, "tooltip", enabled)
            if slot and tip:IsShown() then ShowSkin(tip) else RestoreSkin(tip) end
        end
    end
    Card:RefreshWindowSkin(enabled)
end

local function ReadPoint(tip)
    local count = tip:GetNumPoints()
    if isSecret(count) or count ~= 1 then return end
    local point, relative, relativePoint, x, y = tip:GetPoint(1)
    if isSecret(point) or isSecret(relative) or isSecret(relativePoint) or isSecret(x) or isSecret(y) then return end
    return { point, relative, relativePoint, x or 0, y or 0 }
end

local function SamePoint(a, b)
    return a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
        and math.abs(a[4] - b[4]) < 0.1 and math.abs(a[5] - b[5]) < 0.1
end

local function IsDockPoint(point)
    return SamePoint(point, dockPoint) or SamePoint(point, unitPoint)
end

local function WritePoint(tip, point)
    tip:ClearAllPoints()
    tip:SetPoint(point[1], point[2], point[3], point[4], point[5])
end

local function IsCurrentOwner(tip)
    local owner = tip:GetOwner()
    return not isSecret(owner) and owner == current.owner
end

local function HasExternalHealthBar(tip)
    local bar = tip.StatusBar
    if not IsAccessible(bar) then return false end
    local shown = bar:IsShown()
    return not isSecret(shown) and shown
end

local function WorldTooltip(tip)
    local types = Enum and Enum.TooltipDataType
    if types and tip.GetPrimaryTooltipData then
        local ok, data = pcall(tip.GetPrimaryTooltipData, tip)
        if ok and Dock.IsReadableTable(data) then
            local kind = data.type
            if not isSecret(kind) and kind ~= nil then
                return kind == types.Unit or kind == types.Object, kind == types.Unit
            end
        end
    end
    if tip.GetUnit then
        local ok, _, unit = pcall(tip.GetUnit, tip)
        if ok and not isSecret(unit) and type(unit) == "string" and unit ~= "" then return true, true end
    end
    -- Our secure unit surfaces use the same default-anchor SetUnit path as
    -- world hover. If the tooltip data and GetUnit are restricted, its
    -- positively identified owner still establishes the unit presentation.
    -- A readable non-unit tooltip type always takes precedence above.
    if current.dockUnit then return true, true end
    -- A mouseover in the world can have restricted data, including its type.
    return current.owner == UIParent or current.owner == WorldFrame, false
end

local function RestoreHealthBar()
    local bar, before = fadedHealthBar, savedHealthAlpha
    fadedHealthBar, savedHealthAlpha = nil, nil
    if not IsAccessible(bar) then return end
    local alpha = bar:GetAlpha()
    if not isSecret(alpha) and alpha == 0 then bar:SetAlpha(before) end
end

local function FadeHealthBar(bar)
    if bar ~= fadedHealthBar then RestoreHealthBar() end
    if not IsAccessible(bar) then return end
    local alpha = bar:GetAlpha()
    if IsPositiveNumber(alpha) then
        -- Keep Blizzard's health watch intact while omitting the bar from the dock.
        bar:SetAlpha(0)
        fadedHealthBar, savedHealthAlpha = bar, alpha
    end
end

local function DockFit(tip, unit, world)
    local useInset = not current.side and slot.width > unitLeftInset and slot.height > unitBottomInset
        and (unit or HasExternalHealthBar(tip))
    local destination = (not world and current.point) or (useInset and unitPoint or dockPoint)
    local inset = destination == unitPoint
    local effectiveScale, uiScale = tip:GetEffectiveScale(), Dock.Canvas:GetEffectiveScale()
    local width, height = tip:GetSize()
    local factor, exceedsBase, ratio = 1, false
    if IsPositiveNumber(effectiveScale) and IsPositiveNumber(uiScale)
        and IsPositiveNumber(width) and IsPositiveNumber(height) then
        ratio = effectiveScale / uiScale
        -- Measure refreshed world content at its original size, even if an
        -- earlier party update forced the native tooltip to shrink.
        if world and appliedScale then
            local scale = tip:GetScale()
            if IsPositiveNumber(scale) and math.abs(scale - appliedScale) < 0.0001 then
                ratio = ratio * savedScale / scale
            end
        end
        local availableWidth = slot.width - (inset and unitLeftInset or 0)
        local bottomInset = inset and unitBottomInset or 0
        local widthFactor = availableWidth / (width * ratio)
        local effectiveHeight = height * ratio
        exceedsBase = widthFactor < 0.9999 or (not world and effectiveHeight > slot.height - bottomInset)
        local maxHeight = world and worldSlot.maxHeight or slot.maxHeight
        factor = math.min(1, widthFactor, (maxHeight - bottomInset) / effectiveHeight)
    end
    return destination, factor, exceedsBase, ratio
end

local function RestoreNativeScale()
    local previous, applied = savedScale, appliedScale
    savedScale, appliedScale = nil, nil
    if not previous or not IsAccessible(GameTooltip) then return end
    local scale = GameTooltip:GetScale()
    if IsPositiveNumber(scale) and math.abs(scale - applied) < 0.0001 then GameTooltip:SetScale(previous) end
end

local function FitNative(tip, factor, world)
    if factor >= 0.9999 then
        if world then RestoreNativeScale() end
        return
    end
    local scale = tip:GetScale()
    if not IsPositiveNumber(scale) then return end
    if not appliedScale or math.abs(scale - appliedScale) >= 0.0001 then savedScale = scale end
    local nextScale = (world and savedScale or scale) * factor
    if math.abs(scale - nextScale) < 0.0001 then return end
    tip:SetScale(nextScale)
    local actualScale = tip:GetScale()
    appliedScale = IsPositiveNumber(actualScale) and actualScale or nextScale
end

-- Some tracker providers allow their own window to use the tooltip strata.
-- Raise the docked tooltip once and give its original layer back on handoff.
local function SetTrackerLayer(tip, raised)
    if raised and not priorStrata then
        priorStrata, priorLevel = tip:GetFrameStrata(), tip:GetFrameLevel()
        if priorStrata ~= "TOOLTIP" then tip:SetFrameStrata("TOOLTIP") end
        tip:Raise()
        raisedLevel = tip:GetFrameLevel()
    elseif not raised and priorStrata then
        if tip:GetFrameLevel() == raisedLevel then tip:SetFrameLevel(priorLevel) end
        if priorStrata ~= "TOOLTIP" and tip:GetFrameStrata() == "TOOLTIP" then tip:SetFrameStrata(priorStrata) end
        priorStrata, priorLevel, raisedLevel = nil, nil, nil
    end
end

local function ClearTracking(tip, fadeCard)
    pcall(fadeCard and Card.FadeOut or Card.Hide, Card)
    pcall(RestoreNativeScale)
    pcall(SetTrackerLayer, tip, false)
    pcall(RestoreSkin)
    pcall(RestoreHealthBar)
    pcall(RevealNative, tip)
    current = nil
end

local function RestorePosition(tip)
    if not (current and IsAccessible(tip) and IsCurrentOwner(tip)) then return end
    if not current.placing then
        local anchorType = tip:GetAnchorType()
        if isSecret(anchorType) or anchorType ~= "ANCHOR_NONE" or not IsDockPoint(ReadPoint(tip)) then return end
    end
    if current.side then
        tip:SetAnchorType(current.side, current.x, current.y)
    else
        WritePoint(tip, current.original)
    end
end

local function IsComparisonShown()
    return (ShoppingTooltip1 and ShoppingTooltip1:IsShown())
        or (ShoppingTooltip2 and ShoppingTooltip2:IsShown())
end

local function PlaceTooltip(tip, anchorType, point)
    current.placing = true
    if anchorType ~= "ANCHOR_NONE" then tip:SetAnchorType("ANCHOR_NONE") end
    WritePoint(tip, point)
    current.placing = nil
end

local function UpdateTooltip(tip)
    if not IsAccessible(tip) or not tip:IsShown() then
        ClearTracking(tip)
        return
    end
    if current.fading then
        -- The world tooltip clears its unit data before it starts fading.
        -- Keep the bar hidden until the fade ends or new content is shown.
        pcall(FadeHealthBar, fadedHealthBar)
        return
    end
    if not IsCurrentOwner(tip) then
        ClearTracking(tip)
        return
    end
    local anchorType = tip:GetAnchorType()
    if isSecret(anchorType) then
        ClearTracking(tip)
        return
    end
    local point = ReadPoint(tip)
    local inSlot = anchorType == "ANCHOR_NONE" and IsDockPoint(point)
    local atOriginal = (current.side and anchorType == current.side)
        or (anchorType == "ANCHOR_NONE" and SamePoint(point, current.original))
    if not inSlot and not atOriginal then
        -- Another UI element intentionally repositioned it.
        ClearTracking(tip)
        return
    end

    if IsComparisonShown() then
        Card:Hide()
        SetTrackerLayer(tip, false)
        current.card, current.dirty = nil, true
        pcall(RestoreNativeScale)
        if Dock.WindowSkins:IsEnabled("tooltips") then ShowSkin(tip) else RestoreSkin(tip) end
        pcall(RestoreHealthBar)
        if inSlot then RestorePosition(tip) end
        RevealNative(tip)
    else
        local world, unit
        if not current.side then world, unit = WorldTooltip(tip) end
        world = world == true
        if world ~= (current.world == true) then
            current.point, current.wrapped, current.compact = nil, nil, nil
            current.card, current.dirty = nil, true
            current.world = world
            if world then RestoreNativeScale() end
        end
        local destination, factor, exceedsBase, ratio = current.point or dockPoint, 1, false
        if not current.card or current.dirty then destination, factor, exceedsBase, ratio = DockFit(tip, unit, world) end
        if current.dirty or (not world and not current.card and factor < 0.9999 and not appliedScale) then
            current.dirty, current.card = nil, nil
            local wrappingRect = world and (destination == unitPoint and unitSlot or worldSlot) or slot
            if (not world or (exceedsBase and ratio)) and (nativeSuppressed or IsPositiveNumber(ApplyNativeAlpha(tip))) then
                local ok, visible, compact = pcall(Card.Refresh, Card, tip, wrappingRect, skins[tip] and skins[tip].frame,
                    current.wrapped or exceedsBase, world or current.compact, world and ratio or nil, slot.aboveTracker)
                current.card = ok and visible and SuppressNative(tip)
                if current.card then current.wrapped, current.compact = true, compact end
            end
        end
        if current.card then
            SetTrackerLayer(tip, false)
            ApplyNativeAlpha(tip)
            RestoreSkin()
            pcall(RestoreNativeScale)
            pcall(RestoreHealthBar)
            local cardPoint = world and destination or dockPoint
            current.point = cardPoint
            if not inSlot or not SamePoint(point, cardPoint) then PlaceTooltip(tip, anchorType, cardPoint) end
            return
        end
        Card:Hide()
        SetTrackerLayer(tip, slot.aboveTracker)
        -- Keep restricted party progress and embedded widgets native, but
        -- constrain their complete frame to the same lane as the wrapped card.
        FitNative(tip, factor, world)
        current.point = destination
        if not inSlot or not SamePoint(point, destination) then PlaceTooltip(tip, anchorType, destination) end
        if not pcall(ShowSkin, tip) then pcall(RestoreSkin) end
        pcall(FadeHealthBar, unit and tip.StatusBar or nil)
        RevealNative(tip)
    end
end

local function Track(tip, state, anchorType)
    if current and current.owner == state.owner then
        state.point = current.point
        state.card, state.wrapped, state.compact = current.card, current.wrapped, current.compact
        state.world = current.world
        state.fading = current.fading
    else
        ClearTracking(tip)
    end
    state.dirty = true
    current = state
    if not IsComparisonShown() then
        -- A new tooltip can still carry the previous one's size. Reveal it
        -- after Blizzard's next update, once fit, placement and skin agree.
        if state.point then
            PlaceTooltip(tip, anchorType, state.point)
        else
            SuppressNative(tip)
        end
    end
end

local function IsDockUnitOwner(owner)
    if isSecret(owner) or not owner then return false end
    local ok, result = pcall(function()
        if not IsAccessible(owner) then return false end
        local secure, unit = owner.dockSecureUnit, owner.unit
        return not isSecret(secure) and secure == true and not isSecret(unit)
            and (unit == "player" or unit == "target" or unit == "targettarget")
    end)
    return ok and result == true
end

local function TrackDefaultAnchor(tip, owner)
    if not slot or isSecret(tip) or tip ~= GameTooltip or isSecret(owner) or not IsAccessible(tip) then return end
    local anchorType = tip:GetAnchorType()
    if isSecret(anchorType) or anchorType ~= "ANCHOR_NONE" then return end
    local point = ReadPoint(tip)
    local defaultContainer = GameTooltipDefaultContainer or SharedTooltipDefaultContainer
    if not point or not defaultContainer or point[2] ~= defaultContainer then
        return
    end
    Track(tip, { owner = owner, original = point, dockUnit = IsDockUnitOwner(owner) }, anchorType)
end

local function TrackActionAnchor(tip, owner, anchorType, x, y)
    if not slot or isSecret(owner) or not owner or isSecret(anchorType)
        or (anchorType ~= "ANCHOR_LEFT" and anchorType ~= "ANCHOR_RIGHT")
        or isSecret(x) or isSecret(y) or not IsAccessible(tip) then return end
    if not Dock.ActionButtons:OwnsButton(owner) then
        local bar, index = owner.bar, owner.index
        if isSecret(bar) or not bar or isSecret(index) or type(index) ~= "number"
            or not bar.actionButtons or bar.actionButtons[index] ~= owner then return end
    end
    local actualType = tip:GetAnchorType()
    if isSecret(actualType) or actualType ~= anchorType then return end
    -- Blizzard uses side anchors for action buttons with Enhanced Tooltips off.
    Track(tip, { owner = owner, side = anchorType, x = x or 0, y = y or 0 }, anchorType)
end

local function RelinquishTooltip(tip, fadeCard)
    pcall(RestorePosition, tip)
    ClearTracking(tip, fadeCard)
end

local function InstallHooks()
    if anchor then return true end
    if not GameTooltip or type(GameTooltip_SetDefaultAnchor) ~= "function" or type(hooksecurefunc) ~= "function" then
        return false
    end
    anchor = CreateFrame("Frame", nil, Dock.Canvas)
    anchor:EnableMouse(false)
    dockPoint = { "BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0 }
    unitAnchor = CreateFrame("Frame", nil, Dock.Canvas)
    unitAnchor:EnableMouse(false)
    unitAnchor:SetSize(1, 1)
    unitAnchor:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -unitLeftInset, unitBottomInset)
    unitPoint = { "BOTTOMRIGHT", unitAnchor, "BOTTOMRIGHT", 0, 0 }
    ObserveAlpha(GameTooltip)
    -- Auras, comparison windows and item links have independent owners. Their
    -- backdrops can refresh while visible without changing owner or anchor.
    if type(SharedTooltip_SetBackdropStyle) == "function" then
        hooksecurefunc("SharedTooltip_SetBackdropStyle", function(tip, _, embedded)
            if not slot or isSecret(tip) or isSecret(embedded) or not IsAccessible(tip) then return end
            if embedded or tip.IsEmbedded then RestoreSkin(tip); return end
            if observed[tip] then
                if tip:IsShown() then ShowSkin(tip) end
            else
                -- Late-loaded Blizzard tooltips can acquire their first backdrop
                -- during OnLoad, before they have an owner or visible contents.
                local name = tip:GetName()
                for _, standard in ipairs(tooltipNames) do
                    if standard == name then Observe(tip); break end
                end
            end
        end)
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("Tooltip.OnShown", function(_, tip)
            if slot and Dock.WindowSkins:IsEnabled("tooltips") then Observe(tip) end
        end, Tooltip)
    end
    GameTooltip:HookScript("OnUpdate", function(tip)
        if current and not pcall(UpdateTooltip, tip) then RelinquishTooltip(tip) end
    end)
    GameTooltip:HookScript("OnSizeChanged", function()
        if current then current.dirty = true end
    end)
    GameTooltip:HookScript("OnShow", function()
        if not current then Card:Hide() end
    end)
    hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tip, owner)
        if not pcall(TrackDefaultAnchor, tip, owner) then RelinquishTooltip(GameTooltip) end
    end)
    if type(GameTooltip.SetAnchorType) == "function" and type(GameTooltip.SetOwner) == "function" then
        hooksecurefunc(GameTooltip, "SetOwner", function(tip, owner, anchorType, x, y)
            if current and (isSecret(owner) or owner ~= current.owner) then ClearTracking(tip) end
            if not pcall(TrackActionAnchor, tip, owner, anchorType, x, y) then RelinquishTooltip(tip) end
        end)
    end
    hooksecurefunc(GameTooltip, "Show", function(tip)
        ApplyNativeAlpha(tip)
        if not current then ShowSkin(tip); return end
        current.dirty, current.fading = true, nil
        if (not current.point or current.card) and not IsComparisonShown() then
            if not pcall(SuppressNative, tip) then RelinquishTooltip(tip) end
        end
    end)
    if type(GameTooltip.FadeOut) == "function" then
        hooksecurefunc(GameTooltip, "FadeOut", function(tip)
            if not current then return end
            if current.world and current.card and IsAccessible(tip) then
                -- WoW starts its own rendered fade on mouse-out. Only the wrapped
                -- card should be visible once it has taken over this world tooltip.
                current.fadeCardOnHide = true
                tip:Hide()
            elseif fadedHealthBar then
                current.fading = true
            end
        end)
    end
    GameTooltip:HookScript("OnHide", function(tip)
        RelinquishTooltip(tip, current and current.fadeCardOnHide)
    end)
    return true
end

function Tooltip:Apply(layout)
    local rect = layout.tooltip
    if not rect or rect.width <= 0 or rect.height <= 0 then
        self:Relinquish()
        return
    end
    if not InstallHooks() then return end
    Dock.Place(anchor, rect)
    if slot and (rect.width ~= slot.width or rect.height ~= slot.height or rect.maxHeight ~= slot.maxHeight) then
        pcall(RestoreNativeScale)
    end
    slot = rect
    Card:SetOpacity(self:GetOpacity() / 100)
    local top = Dock.Canvas:GetHeight() - 8
    worldSlot = { x = rect.x, y = rect.y, width = rect.width, height = rect.height, maxHeight = top - rect.y }
    unitSlot = { x = rect.x, y = rect.y + unitBottomInset, width = rect.width - unitLeftInset,
        height = rect.height - unitBottomInset, maxHeight = top - rect.y - unitBottomInset }
    if current then current.dirty = true else Card:Hide() end
end

function Tooltip:Relinquish()
    slot = nil
    if not anchor then return end
    RelinquishTooltip(GameTooltip)
    for tip in pairs(skins) do RestoreSkin(tip) end
    for tip in pairs(nativeAlphas) do ApplyNativeAlpha(tip) end
end
