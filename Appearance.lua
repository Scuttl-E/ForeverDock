local _, Dock = ...
local Appearance = {}
Dock.Appearance = Appearance

Appearance.Conditions = {
    { key = "hover", label = "On hover" },
    { key = "combat", label = "In combat" },
    { key = "enemy", label = "Enemy selected (alive or dead)", more = true },
    { key = "livingEnemy", label = "Living enemy selected" },
    { key = "friendly", label = "Friendly target selected" },
    { key = "outOfCombat", label = "Out of combat", more = true },
    { key = "noTarget", label = "No target selected", more = true },
    { key = "anyTarget", label = "Any target selected", more = true },
    { key = "messages", label = "On matching messages", group = "chat" },
}
Appearance.Groups = {
    { key = "portrait", label = "Player portrait", minimum = 15 },
    { key = "playerBars", label = "Player & class bars", minimum = 15 },
    { key = "upperBackground", label = "Upper dock background" },
    { key = "utilities", label = "Dock buttons", minimum = 15 },
    { key = "actions", label = "Action bars", minimum = 15 },
    { key = "trayBackground", label = "Action tray background" },
    { key = "combat", label = "Offensive bar" },
    { key = "healing", label = "Support bar" },
    { key = "chat", label = "Chat" },
    { key = "chatControls", label = "Chat buttons", defaultCondition = "hover" },
    { key = "right", label = "Quest tracker module" },
    { key = "minimap", label = "Minimap" },
    { key = "meter", label = "Damage meter" },
}
Appearance.CenterGroup = { key = "center", label = "Center Dock", minimum = 15, legacyBase = 35,
    defaultCondition = "combat" }

local definitions, conditionKeys, groups = { center = Appearance.CenterGroup }, {}, {}
local centerParts = {
    portrait = true, playerBars = true, upperBackground = true,
    utilities = true, actions = true, trayBackground = true,
}
local centerGroup = {
    keepVisible = function()
        local utilities = groups.utilities
        return utilities and utilities.keepVisible and utilities.keepVisible()
    end,
}
for _, group in ipairs(Appearance.Groups) do
    definitions[group.key] = group
end
for _, condition in ipairs(Appearance.Conditions) do
    conditionKeys[condition.key] = condition
end

local currentSettings, preferences, watcher
local isSecret = issecretvalue or function() return false end

local function Percent(value, fallback, minimum, maximum)
    if type(value) ~= "number" or value ~= value then value = fallback end
    return math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
end

local function IsFloatingBar(key)
    return key == "combat" or key == "healing"
end

function Appearance.Minimum(key)
    local definition = definitions[key]
    return definition and definition.minimum or 0
end

function Appearance.ConditionAvailable(key, condition)
    local rule = conditionKeys[condition]
    if not definitions[key] or not rule then return false end
    return not rule.group or rule.group == key
end

local function LegacyCombatConditions()
    return { combat = true, hover = true, anyTarget = true }
end

local function LegacyConditions(setting, group, legacyCombatMode)
    if group.key == "combat" and legacyCombatMode then
        return legacyCombatMode == "always" and { always = true } or LegacyCombatConditions()
    end
    local saved = setting.conditions
    if type(saved) == "table" then
        if saved.always == true then return { always = true } end
        local conditions = {}
        for _, rule in ipairs(Appearance.Conditions) do
            local key = rule.key
            if key ~= "messages" and key ~= "anyTarget"
                and saved[key] == true and Appearance.ConditionAvailable(group.key, key) then
                conditions[key] = true
            end
        end
        if conditions.livingEnemy then conditions.enemy = nil end
        if IsFloatingBar(group.key) and conditions.enemy and conditions.friendly then
            conditions.enemy, conditions.friendly, conditions.anyTarget = nil, nil, true
        end
        return conditions
    end
    if setting.mode == "combatHover" then return { combat = true, hover = true } end
    if setting.mode == "hover" then return { hover = true } end
    if setting.mode == "always" then return { always = true } end
    if group.key == "combat" then return LegacyCombatConditions() end
    return { [group.defaultCondition or "always"] = true }
end

local function LegacyProfile(setting, group, legacyCombatMode)
    local key = group.key
    local minimum = Appearance.Minimum(key)
    local active = Percent(setting.opacity, 100, IsFloatingBar(key) and 15 or math.max(5, minimum), 100)
    local oldBase = Percent(setting.dim, group.legacyBase or minimum, minimum, active)
    if key == "combat" and legacyCombatMode then oldBase = 0 end
    local conditions = LegacyConditions(setting, group, legacyCombatMode)
    -- The old split bar used Active for every selected role whenever Otherwise was 0%.
    local selectedRoleOnly = currentSettings.healingBarEnabled and IsFloatingBar(key) and oldBase == 0
    setting.base = (conditions.always or selectedRoleOnly) and active or oldBase
    setting.rules = {}
    if not conditions.always then
        for _, rule in ipairs(Appearance.Conditions) do
            if conditions[rule.key] then
                setting.rules[#setting.rules + 1] = { condition = rule.key, opacity = active }
            end
        end
    end
    local canReveal = key == "center" or key == "utilities" or key == "chat" or key == "chatControls"
        or key == "minimap" or IsFloatingBar(key)
    if canReveal and active ~= setting.base then setting.revealOpacity = active end

    if key == "chat" then
        local wake = Percent(setting.notificationOpacity, active, 0, 100)
        if setting.notificationsEnabled ~= false and not conditions.always
            and not (conditions.combat and conditions.outOfCombat) then
            setting.rules[#setting.rules + 1] = { condition = "messages", opacity = wake }
        elseif wake ~= setting.base then
            setting.wakeOpacity = wake
        end
    end
end

local function InitGroup(group, legacyCombatMode)
    local key = group.key
    if type(preferences[key]) ~= "table" then preferences[key] = {} end
    local setting = preferences[key]
    if type(setting.base) ~= "number" and type(setting.rules) ~= "table" then
        LegacyProfile(setting, group, legacyCombatMode)
    else
        local minimum = Appearance.Minimum(key)
        setting.base = Percent(setting.base, 100, minimum, 100)
        local rules, seen = {}, {}
        for _, rule in ipairs(type(setting.rules) == "table" and setting.rules or {}) do
            if type(rule) == "table" and Appearance.ConditionAvailable(key, rule.condition) and not seen[rule.condition] then
                seen[rule.condition] = true
                rules[#rules + 1] = { condition = rule.condition, opacity = Percent(rule.opacity, setting.base, minimum, 100) }
            end
        end
        setting.rules = rules
        if setting.revealOpacity ~= nil then
            setting.revealOpacity = Percent(setting.revealOpacity, setting.base, math.max(5, minimum), 100)
        end
        if setting.wakeOpacity ~= nil then
            setting.wakeOpacity = Percent(setting.wakeOpacity, setting.base, 0, 100)
        end
        if key == "chat" and setting.hoverOpacity ~= nil then
            setting.hoverOpacity = Percent(setting.hoverOpacity, 100, 0, 100)
        end
    end
    setting.opacity, setting.dim, setting.conditions, setting.mode = nil, nil, nil, nil
    if key == "chat" then
        setting.notificationsEnabled, setting.notificationOpacity = nil, nil
    end
end

function Appearance:Init(settings)
    if type(settings.appearance) ~= "table" then settings.appearance = {} end
    if settings.centerVisibilityMode ~= "unified" then settings.centerVisibilityMode = "individual" end
    currentSettings, preferences = settings, settings.appearance
    for _, group in ipairs(self.Groups) do InitGroup(group, settings.combatMode) end
    InitGroup(self.CenterGroup)
    settings.combatMode = nil
end

function Appearance:ResetCombatVisibility()
    local setting = preferences.combat
    local opacity = setting.revealOpacity or math.max(15, setting.base)
    setting.base = currentSettings.healingBarEnabled and opacity or 0
    setting.rules = {}
    if not currentSettings.healingBarEnabled then
        for _, condition in ipairs({ "hover", "combat", "anyTarget" }) do
            setting.rules[#setting.rules + 1] = { condition = condition, opacity = opacity }
        end
    end
end

local function FindRule(setting, condition)
    for index, rule in ipairs(setting.rules) do
        if rule.condition == condition then return index, rule end
    end
end

function Appearance:HasOpacityRule(key, condition)
    local setting = preferences and preferences[key]
    return setting ~= nil and FindRule(setting, condition) ~= nil
end

function Appearance:SetBaseOpacity(key, value)
    local setting = preferences and preferences[key]
    if not setting then return false end
    local opacity = Percent(value, setting.base, Appearance.Minimum(key), 100)
    if opacity == setting.base then return false end
    setting.base, setting.revealOpacity = opacity, nil
    return true
end

function Appearance:SetOpacityRuleEnabled(key, condition, enabled)
    if not Appearance.ConditionAvailable(key, condition) then return false end
    local setting = preferences and preferences[key]
    if not setting then return false end
    local index = FindRule(setting, condition)
    if enabled and not index then
        local opacity = 100
        if key == "chat" and condition == "hover" then
            opacity, setting.hoverOpacity = setting.hoverOpacity or 100, nil
        elseif condition == "messages" and setting.wakeOpacity ~= nil then
            opacity, setting.wakeOpacity = setting.wakeOpacity, nil
        end
        setting.rules[#setting.rules + 1] = { condition = condition, opacity = opacity }
    elseif not enabled and index then
        if key == "chat" and condition == "hover" then setting.hoverOpacity = setting.rules[index].opacity end
        if condition == "messages" then setting.wakeOpacity = setting.rules[index].opacity end
        table.remove(setting.rules, index)
    else
        return false
    end
    return true
end

function Appearance:SetOpacityRule(key, condition, value)
    local setting = preferences and preferences[key]
    if not setting then return false end
    local _, rule = FindRule(setting, condition)
    if not rule then return false end
    local opacity = Percent(value, rule.opacity, Appearance.Minimum(key), 100)
    if opacity == rule.opacity then return false end
    rule.opacity = opacity
    return true
end

function Appearance:MoveOpacityRule(key, condition, direction)
    if direction ~= -1 and direction ~= 1 then return false end
    local setting = preferences and preferences[key]
    if not setting then return false end
    local index, rule = FindRule(setting, condition)
    if not index then return false end
    local nextIndex = index + direction
    if not setting.rules[nextIndex] then return false end
    setting.rules[index], setting.rules[nextIndex] = setting.rules[nextIndex], rule
    return true
end

local function RestoreFrame(frame, state)
    if state.applied ~= nil then
        local alpha = frame:GetAlpha()
        if not isSecret(alpha) and alpha == state.applied then
            frame:SetAlpha(state.original)
        end
    end
    state.original, state.applied, state.requested = nil, nil, nil
end

function Appearance:SetGroup(key, area, frames, keepVisible, notificationVisible)
    local group = groups[key] or { frames = {} }
    local selected, members = {}, {}
    for _, frame in ipairs(frames) do selected[frame] = true end
    for frame in pairs(selected) do
        local parent = frame:GetParent()
        while parent and not selected[parent] do parent = parent:GetParent() end
        if not parent then members[frame] = group.frames[frame] or {} end
    end
    for frame, state in pairs(group.frames) do
        if not members[frame] then RestoreFrame(frame, state) end
    end
    if area and next(members) then
        group.areas = area.x and { area } or area
        group.frames, group.keepVisible = members, keepVisible
        group.notificationVisible = notificationVisible
        groups[key] = group
    else
        groups[key] = nil
    end
end

local immersiveOnly = { objectiveImmersive = true, immersiveHideBuffs = true, immersiveHideDebuffs = true }

local function SetAuraGroup(key, frame)
    if currentSettings.immersiveMode and currentSettings[key] == true and frame then
        Appearance:SetGroup(key, { frame }, { frame })
    else
        Appearance:SetGroup(key, nil, {})
    end
end

local function IncludeAuraBounds(bounds, frame, canvasScale)
    if isSecret(frame) or not frame or not frame.GetRect or (frame.IsForbidden and frame:IsForbidden()) then return end
    local visible = frame:IsVisible()
    if isSecret(visible) or not visible then return end
    local left, bottom, width, height = frame:GetRect()
    if isSecret(left) or isSecret(bottom) or isSecret(width) or isSecret(height)
        or not left or not bottom or not width or not height or width <= 0 or height <= 0 then return end
    local scale = frame:GetEffectiveScale()
    if isSecret(scale) or not scale or scale <= 0 then return end
    scale = scale / canvasScale
    bounds.left = math.min(bounds.left, left * scale)
    bounds.bottom = math.min(bounds.bottom, bottom * scale)
    bounds.right = math.max(bounds.right, (left + width) * scale)
    bounds.top = math.max(bounds.top, (bottom + height) * scale)
end

local function IsAuraHovered(frame, x, y, canvasScale)
    if frame.IsForbidden and frame:IsForbidden() then return false end
    local visible = frame:IsVisible()
    if isSecret(visible) or not visible or isSecret(canvasScale) or not canvasScale or canvasScale <= 0 then return false end
    -- Aura buttons can extend outside the invisible container's own hit area.
    -- Take their live bounds so the gaps between icons also reveal the row.
    local container = frame.AuraContainer or frame
    local bounds = { left = math.huge, right = -math.huge, bottom = math.huge, top = -math.huge }
    local icons = frame.auraFrames
    if not Dock.IsReadableTable(icons) then
        if container.IsForbidden and container:IsForbidden() then return false end
        icons = { container:GetChildren() }
    end
    for _, icon in ipairs(icons) do
        IncludeAuraBounds(bounds, icon, canvasScale)
    end
    IncludeAuraBounds(bounds, frame.ConsolidatedBuffs, canvasScale)
    IncludeAuraBounds(bounds, frame.CollapseAndExpandButton, canvasScale)
    if bounds.left == math.huge then IncludeAuraBounds(bounds, container, canvasScale) end
    return x >= bounds.left and x < bounds.right and y >= bounds.bottom and y < bounds.top
end

local function Paint(frame, state, factor, absolute)
    if factor == 1 and not absolute then
        RestoreFrame(frame, state)
        return
    end
    local alpha = frame:GetAlpha()
    if isSecret(alpha) then return end
    if alpha ~= state.applied then
        state.original, state.applied = alpha, nil
    end
    local target = absolute and factor or state.original * factor
    if state.applied ~= nil and state.requested == target then return end
    if math.abs(alpha - target) >= 0.001 then
        frame:SetAlpha(target)
        -- WoW stores alpha in 1/255 steps. Remember the value it actually applied.
        local applied = frame:GetAlpha()
        if not isSecret(applied) then state.applied, state.requested = applied, target end
    end
end

local function IsHovered(areas, x, y, layoutState)
    for _, rect in ipairs(areas) do
        if rect.IsMouseOver then
            local visible = rect:IsVisible()
            if not isSecret(visible) and visible then
                local hovered = rect:IsMouseOver()
                if not isSecret(hovered) and hovered then return true end
            end
        elseif x >= rect.x and x < rect.x + rect.width then
            local shift, growth = 0, 0
            if Dock.CombatRows then shift, growth = Dock.CombatRows:GetOffsets(rect, layoutState) end
            local bottom = rect.y + shift
            if y >= bottom and y < bottom + rect.height + growth then return true end
        end
    end
    return false
end

local function TargetCondition()
    local exists = UnitExists("target")
    if isSecret(exists) then return false end
    if not exists then return "noTarget" end
    local enemy = UnitIsEnemy("player", "target")
    if not isSecret(enemy) and enemy then return "enemy" end
    local friendly = UnitIsFriend("player", "target")
    if not isSecret(friendly) and friendly then return "friendly" end
    return "neutral"
end

local function GroupIsHovered(key, group, x, y, layoutState)
    if key ~= "center" then return IsHovered(group.areas, x, y, layoutState) end
    for part in pairs(centerParts) do
        local member = groups[part]
        if member and IsHovered(member.areas, x, y, layoutState) then return true end
    end
    return false
end

local function HasLivingEnemy()
    local attackable = UnitCanAttack("player", "target")
    if isSecret(attackable) or not attackable then return false end
    local dead = UnitIsDeadOrGhost("target")
    return not isSecret(dead) and not dead
end

local function ResolveFactor(key, group, elapsed, x, y, inCombat, targetState, hoverOverride)
    local setting = preferences[key]
    local opacity = setting.base
    local floating = IsFloatingBar(key)
    local keepVisible = not floating and group.keepVisible and group.keepVisible()
    local reveal = keepVisible and (setting.revealOpacity or (opacity > 0 and opacity or 100))
    if floating then
        opacity = Dock.Bars:GetFloatingOpacity(key, GroupIsHovered(key, group, x, y, targetState.layoutState))
    elseif reveal and key ~= "chat" then
        opacity = reveal
    else
        for _, rule in ipairs(setting.rules) do
            local condition = rule.condition
            local matches
            if condition == "hover" then
                matches = hoverOverride == true or (hoverOverride == nil and GroupIsHovered(key, group, x, y, targetState.layoutState))
            elseif condition == "combat" then
                matches = inCombat
            elseif condition == "outOfCombat" then
                matches = not inCombat
            elseif condition == "messages" then
                matches = group.notificationVisible and group.notificationVisible()
            elseif condition == "livingEnemy" then
                if targetState.living == nil then targetState.living = HasLivingEnemy() end
                matches = targetState.living
            else
                if targetState.reaction == nil then targetState.reaction = TargetCondition() end
                local targetCondition = targetState.reaction
                matches = targetCondition == condition
                    or (condition == "anyTarget" and targetCondition and targetCondition ~= "noTarget")
            end
            if matches then
                opacity = rule.opacity
                break
            end
        end
        -- Typing keeps chat readable, but a brighter matching rule still takes effect.
        if reveal then opacity = math.max(opacity, reveal) end
    end
    local target = opacity / 100
    -- Reveal immediately. Protected holders are hidden immediately at 0%.
    group.factor = elapsed and group.factor and (not floating or target > 0)
        and math.max(target, group.factor - elapsed / 0.18) or target
    return group.factor
end

-- Fade the visual panels only. Secure row visibility and keybindings stay immediate.
local transition
function Appearance:BeginImmersiveFade()
    transition = { elapsed = 0, from = {} }
    for _, key in ipairs({ "meter", "right", "minimap", "chat", "chatControls",
        "objectiveImmersive", "immersiveHideBuffs", "immersiveHideDebuffs" }) do
        local group = groups[key]
        transition.from[key] = group and (group.displayFactor or group.factor) or 1
    end
end

local targetState = {}
local function Update(elapsed)
    local x, y = GetCursorPosition()
    local scale = Dock.Canvas:GetEffectiveScale()
    if not isSecret(x) and not isSecret(y) and not isSecret(scale)
        and type(x) == "number" and type(y) == "number" and type(scale) == "number" and scale > 0 then
        x, y = x / scale, y / scale
    else
        x, y = -1, -1
    end
    local inCombat = InCombatLockdown()
    local compactChat, fullChatFade, retainChatHover
    if Dock.Chat then compactChat, fullChatFade, retainChatHover = Dock.Chat:UpdateCompactChat(x, y, elapsed) end
    targetState.living, targetState.reaction = nil, nil
    targetState.layoutState = Dock.CombatRows and Dock.CombatRows:GetState() or (inCombat and "combat" or "normal")
    local immersive = Dock.Layout.ImmersiveActive(currentSettings)
    local tuckFloating = immersive and currentSettings.immersiveKeepSituational == false
    if Dock.CombatRows and (currentSettings.immersiveMode
        or (currentSettings.centerHoverRows and currentSettings.centerHoverRows ~= "off")) then
        local hovered = not inCombat and (GroupIsHovered("center", centerGroup, x, y, targetState.layoutState) or centerGroup.keepVisible())
        local hoveringBattleRows = immersive and not inCombat and targetState.layoutState == "combat"
            and groups.actions and GroupIsHovered("actions", groups.actions, x, y, targetState.layoutState)
        Dock.CombatRows:UpdateHover(x, y, hovered, hoveringBattleRows)
        targetState.layoutState = Dock.CombatRows:GetState()
    end
    local centerFactor
    if currentSettings.centerVisibilityMode == "unified" then
        centerFactor = ResolveFactor("center", centerGroup, elapsed, x, y, inCombat, targetState)
    end
    local progress
    if transition then
        transition.elapsed = transition.elapsed + (elapsed or 0)
        local t = transition.elapsed / 0.20
        if inCombat or t >= 1 then
            transition = nil
        else
            progress = t * t * (3 - 2 * t)
        end
    end
    local hideMinimap = false
    for key, group in pairs(groups) do
        local absolute = key == "chat"
        local chatGroup = absolute or key == "chatControls"
        local compactHidden = chatGroup and compactChat
        local hoverOverride
        if compactHidden then hoverOverride = false
        elseif chatGroup and retainChatHover then hoverOverride = true end
        if immersiveOnly[key] then
            local hovered
            if key == "objectiveImmersive" then
                hovered = GroupIsHovered(key, group, x, y, targetState.layoutState)
            else
                hovered = IsAuraHovered(group.areas[1], x, y, scale)
            end
            group.factor = (not immersive or hovered) and 1 or 0
        elseif centerFactor and centerParts[key] then
            group.factor = centerFactor
        else
            group.factor = ResolveFactor(key, group, elapsed, x, y, inCombat, targetState, hoverOverride)
        end
        -- Native or replacement chat may already be fully faded. The dock
        -- owns the chat panel's opacity until it returns the frames.
        if immersive and not immersiveOnly[key] then
            local panels = key == "meter" or key == "right" or key == "minimap"
            local battleTray = inCombat and (key == "actions" or key == "trayBackground")
                and targetState.layoutState == "combat"
            if panels or battleTray then
                local visible = (key == "minimap" and currentSettings.immersiveKeepMinimap == true)
                    or GroupIsHovered(key, group, x, y, targetState.layoutState) or (group.keepVisible and group.keepVisible())
                if key == "minimap" then
                    visible = visible or Dock.Minimap:IsOverHiddenTerrain(x, y)
                    hideMinimap = not visible
                end
                group.factor = visible and (group.factor > 0 and group.factor or 1) or 0
            elseif tuckFloating and IsFloatingBar(key) then
                if not GroupIsHovered(key, group, x, y, targetState.layoutState) then group.factor = 0 end
            elseif chatGroup then
                local visible = GroupIsHovered(key, group, x, y, targetState.layoutState)
                    or retainChatHover or (group.keepVisible and group.keepVisible())
                if absolute and compactChat then
                    visible = currentSettings.immersiveWakeChat ~= false and Dock.CompactChat:IsShowingWakeFeed()
                elseif absolute and not Dock.Chat:CanUseCompactChat() and group.notificationVisible then
                    visible = visible or group.notificationVisible()
                end
                group.factor = visible and (group.factor > 0 and group.factor or 1) or 0
            end
        end
        local display = group.factor
        local from = transition and transition.from[key]
        if from then
            display = from + (display - from) * progress
            if key == "minimap" and display > 0 then hideMinimap = false end
        end
        group.displayFactor = display
        if absolute and compactChat then Dock.CompactChatView:SetOpacity(display) end
        local factor = compactHidden and 0 or display * (chatGroup and fullChatFade or 1)
        local hiddenHolder = not tuckFloating and IsFloatingBar(key) and group.factor == 0 and Dock.Bars:GetCombatContainer(key)
        for frame, state in pairs(group.frames) do
            if frame == hiddenHolder then
                -- Leave the protected holder ready to show immediately when its secure state changes.
                RestoreFrame(frame, state)
            else
                local frameFactor = immersive and frame == Dock.Player.xp and 1 or factor
                Paint(frame, state, frameFactor, absolute)
            end
        end
        if absolute and not compactChat and Dock.CompactChat then Dock.CompactChat:ReadVisibleTab() end
    end
    if Dock.Minimap then Dock.Minimap:SetImmersiveHidden(hideMinimap) end
    Dock.Heading:Update(currentSettings, immersive, x, y, elapsed)
end

function Appearance:Apply()
    if not watcher then
        watcher = CreateFrame("Frame")
        -- Report the first failure immediately. Retry a failing update once per
        -- second and report distinct errors without flooding the Lua dialog.
        local delay, lastError = 0, nil
        watcher:SetScript("OnUpdate", function(_, elapsed)
            if delay > 0 then
                delay = delay - elapsed
                if delay > 0 then return end
            end
            local ok, detail = pcall(Update, elapsed)
            if ok then
                lastError = nil
                return
            end
            delay = 1
            if isSecret(detail) then detail = "restricted error detail" end
            if lastError ~= detail then
                lastError = detail
                error("ForeverDock / appearance update: " .. tostring(detail), 0)
            end
        end)
    end
    if currentSettings then
        Dock.ActionStyles.PlayerAuras(Dock.ActionStyles.Get(currentSettings, "playerAuraStyle"))
        SetAuraGroup("immersiveHideBuffs", BuffFrame)
        SetAuraGroup("immersiveHideDebuffs", DebuffFrame)
    end
    Update()
    watcher:Show()
end

function Appearance:Relinquish()
    Dock.ActionStyles.PlayerAuras("Native")
    Dock.Heading:Hide()
    transition = nil
    if watcher then watcher:Hide() end
    if Dock.Minimap then Dock.Minimap:SetImmersiveHidden(false) end
    for _, group in pairs(groups) do
        for frame, state in pairs(group.frames) do RestoreFrame(frame, state) end
    end
    groups = {}
    centerGroup.factor = nil
    return true
end
