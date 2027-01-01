local _, Dock = ...

local Bars = {}
Dock.Bars = Bars

-- A row keeps its own secure holder across changes of position or purpose.
-- Blizzard continues to own the actions and saved binding commands.
local names = {"MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight",
    "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7"}
local rows = {}
for number, name in ipairs(names) do rows[number] = { number = number, stockName = name } end
local offense, healing
local special = "[petbattle][vehicleui][overridebar][possessbar][shapeshift]"
local centerVisibility = special .. " hide; show"
local isSecret = issecretvalue or function() return false end
local activateOnEnemy
local activeAppearance, routes, combatRoles, floatingDisplay, selector, selectorRule, hoverWatcher
local stateOpacity, hoverOverrides = {}, {}
local editingRole, editCleanupPending

function Bars:GetActionFrames()
    local frames = {}
    for _, row in ipairs(rows) do
        if row.role == "center" then frames[#frames + 1] = row.holder end
    end
    return frames
end

function Bars:GetCombatContainer(key)
    local row = offense
    if key == "healing" then row = healing end
    return row and row.role == "floating" and row.holder or nil
end

function Bars:IsCombatVisible(key)
    local holder = self:GetCombatContainer(key)
    return activeAppearance ~= nil and holder ~= nil and holder:IsVisible()
end

local function Notify(row)
    if row and (row == offense or row == healing) and Dock.OnCombatBarVisibilityChanged then
        local key = row == healing and "healing" or "offense"
        Dock:OnCombatBarVisibilityChanged(Bars:IsCombatVisible(key), key)
    end
end

local function EnsureHolder(row)
    if row.holder then return end
    local name = "ForeverDockRow" .. row.number
    local holder = CreateFrame("Frame", name, Dock.Canvas, "SecureHandlerStateTemplate")
    holder:SetFrameStrata("LOW")
    holder:EnableMouse(false)
    holder:Hide()
    row.holder = holder
    local function OnVisibility()
        if row.role == "floating" then Notify(row) end
    end
    holder:HookScript("OnShow", OnVisibility)
    holder:HookScript("OnHide", OnVisibility)
end

local function Visibility(row, rule)
    if row.visibility == rule then return end
    if rule then
        RegisterStateDriver(row.holder, "visibility", rule)
    else
        UnregisterStateDriver(row.holder, "visibility")
        row.holder:Hide()
    end
    row.visibility = rule
end

local function ClearSelector()
    if selectorRule then
        UnregisterStateDriver(selector, "floating")
        selector:SetAttribute("state-floating", "none")
        selectorRule = nil
    end
end

-- In this order the clauses also distinguish dead enemies, neutral units and no target.
local targets = {
    { test = "harm,nodead", route = "enemy", enemy = true, livingEnemy = true, anyTarget = true },
    { test = "help", route = "friendly", friendly = true, anyTarget = true },
    { test = "harm", enemy = true, anyTarget = true },
    { test = "exists", anyTarget = true },
    { noTarget = true },
}

local function Candidates(target, combat)
    if floatingDisplay == "offense" or floatingDisplay == "healing" then return floatingDisplay end
    if floatingDisplay == "rules" then return offense and "offense" or "healing" end
    if target.livingEnemy and not combat and not activateOnEnemy then return end
    local assigned = routes and routes[target.route]
    if (assigned == "offense" and offense) or (assigned == "healing" and healing) then return assigned end
    if combat and combatRoles then
        local support = healing and combatRoles.healing and "healing" or nil
        if offense and combatRoles.offense then return "offense", support end
        return support
    end
end

local function Matches(key, target, combat, hover)
    return target[key] or (key == "combat" and combat) or (key == "outOfCombat" and not combat)
        or (key == "hover" and hover)
end

function Bars:GetFloatingRuleWarnings(role, profile)
    local warnings, possible, reachable = {}, {}, {}
    if floatingDisplay == "always" or floatingDisplay == "offense" or floatingDisplay == "healing" then
        for _, condition in ipairs(Dock.Appearance.Conditions) do
            warnings[condition.key] = "Inactive while Always show is selected"
        end
        return warnings
    end
    for _, target in ipairs(targets) do
        for _, combat in ipairs({false, true}) do
            local first, second = Candidates(target, combat)
            if role == first or role == second then
                for _, hover in ipairs({false, true}) do
                    local winner
                    for _, rule in ipairs(profile.rules) do
                        if Matches(rule.condition, target, combat, hover) then winner = rule.condition; break end
                    end
                    for _, condition in ipairs(Dock.Appearance.Conditions) do
                        local key = condition.key
                        if Matches(key, target, combat, hover) then
                            possible[key] = true
                            if not winner or winner == key then reachable[key] = true end
                        end
                    end
                end
            end
        end
    end
    for _, condition in ipairs(Dock.Appearance.Conditions) do
        local key = condition.key
        if not possible[key] then warnings[key] = "Inactive with these visibility settings"
        elseif not reachable[key] then warnings[key] = "Earlier rules take priority" end
    end
    return warnings
end

local function BuildFloatingDriver()
    local clauses, states, choices, hoverRules = { special .. " none" }, {}, {}, {}
    if editingRole then
        clauses[#clauses + 1] = "[nocombat] edit" .. editingRole
    end
    if floatingDisplay == "always" then
        clauses[#clauses + 1] = "always"
        return table.concat(clauses, "; "), states, choices, hoverRules
    end
    local function OpacityState(role, target, combat)
        if not role then return "none" end
        local profile = activeAppearance[role == "offense" and "combat" or "healing"]
        local index, percent = #profile.rules + 1, profile.base
        if floatingDisplay == role then
            percent = math.max(15, profile.revealOpacity or (profile.base > 0 and profile.base or 100))
        else
            local hovered = not combat and hoverWatcher and hoverWatcher[role]
            for i, rule in ipairs(profile.rules) do
                if rule.condition == "hover" then hoverRules[role] = { index = i, opacity = rule.opacity } end
                if Matches(rule.condition, target, combat, hovered) then
                    index, percent = i, rule.opacity
                    break
                end
            end
        end
        if percent <= 0 then return "none" end
        local token = role .. string.char(96 + index)
        states[token] = { role = role, index = index, opacity = percent }
        return token
    end
    for _, combat in ipairs({true, false}) do
        for _, target in ipairs(targets) do
            local first, second = Candidates(target, combat)
            local primary = OpacityState(first, target, combat)
            local alternate = second and OpacityState(second, target, combat)
            local state = (combat and "fight" or "peace") .. primary .. (alternate or "")
            choices[state] = { primary = primary, alternate = alternate, combat = combat }
            local condition = target.test and ("@target," .. target.test .. (combat and ",combat" or "")) or (combat and "combat")
            clauses[#clauses + 1] = (condition and ("[" .. condition .. "] ") or "") .. state
        end
    end
    return table.concat(clauses, "; "), states, choices, hoverRules
end

local function SelectFloatingRow()
    if not selector then
        selector = CreateFrame("Frame", "ForeverDockFloatingSelector", Dock.Canvas, "SecureHandlerStateTemplate")
        selector:SetAttribute("_onstate-floating", [[
            newstate = newstate or "none"
            local token = self:GetAttribute(newstate .. "-first")
            if self:GetAttribute("last-role") == "healing" then
                token = self:GetAttribute(newstate .. "-second") or token
            end
            local role = token and self:GetAttribute(token)
            if newstate == "editoffense" or newstate == "edithealing" then
                role = newstate == "editoffense" and "offense" or "healing"
                token = "editing"
            elseif newstate == "always" then
                token = "always"
            end
            self:SetAttribute("shown-match", token)
            if self:GetAttribute(newstate .. "-combat") then
                if role then self:SetAttribute("last-role", role) end
            else
                self:SetAttribute("last-role", nil)
            end
            local offense = self:GetAttribute("use-offense") and self:GetFrameRef("offense")
            local healing = self:GetAttribute("use-healing") and self:GetFrameRef("healing")
            local showOffense = role == "offense" or newstate == "always"
            local showHealing = role == "healing" or newstate == "always"
            if offense and not showOffense then offense:Hide() end
            if healing and not showHealing then healing:Hide() end
            if offense and showOffense then offense:Show() end
            if healing and showHealing then healing:Show() end
        ]])
    end
    if not selectorRule then
        selector:SetAttribute("use-offense", offense ~= nil)
        selector:SetAttribute("use-healing", healing ~= nil)
        if offense then selector:SetFrameRef("offense", offense.holder) end
        if healing then selector:SetFrameRef("healing", healing.holder) end
    end
    local rule, choices
    rule, stateOpacity, choices, hoverOverrides = BuildFloatingDriver()
    if rule ~= selectorRule then
        for token, match in pairs(stateOpacity) do selector:SetAttribute(token, match.role) end
        for state, choice in pairs(choices) do
            selector:SetAttribute(state .. "-first", choice.primary)
            selector:SetAttribute(state .. "-second", choice.alternate)
            selector:SetAttribute(state .. "-combat", choice.combat)
        end
        RegisterStateDriver(selector, "floating", rule)
        selectorRule = rule
    end
end

local function CursorInFloatingBars()
    local x, y = GetCursorPosition()
    local scale = Dock.Canvas:GetEffectiveScale()
    if isSecret(x) or isSecret(y) or isSecret(scale) or type(x) ~= "number"
        or type(y) ~= "number" or type(scale) ~= "number" or scale <= 0 then return false, false end
    x, y = x / scale, y / scale
    local function Inside(row)
        local rect = row and row.rect
        if not rect then return false end
        local shift = rect.rowAnchor and Dock.CombatRows:GetOffsets(rect, Dock.CombatRows:GetState()) or 0
        local bottom = rect.y + shift
        return x >= rect.x and x < rect.x + rect.width and y >= bottom and y < bottom + rect.height
    end
    return Inside(offense), Inside(healing)
end

local function UpdateHover()
    if hoverWatcher and hoverWatcher:IsShown() and not InCombatLockdown() then
        local offenseHovered, healingHovered = CursorInFloatingBars()
        if hoverWatcher.offense ~= offenseHovered or hoverWatcher.healing ~= healingHovered then
            hoverWatcher.offense, hoverWatcher.healing = offenseHovered, healingHovered
            SelectFloatingRow()
        end
    end
end

local function SetHover(enabled)
    if enabled and not hoverWatcher then
        hoverWatcher = CreateFrame("Frame", nil, Dock.Canvas)
        local elapsed = 0
        hoverWatcher:SetScript("OnUpdate", function(_, delta)
            elapsed = elapsed + delta
            if elapsed >= 0.05 then elapsed = 0; UpdateHover() end
        end)
    end
    if hoverWatcher then
        if enabled then
            hoverWatcher.offense, hoverWatcher.healing = CursorInFloatingBars()
        else
            hoverWatcher.offense, hoverWatcher.healing = false, false
        end
        hoverWatcher:SetShown(enabled)
    end
end

function Bars:GetFloatingOpacity(key, hovered)
    if not selectorRule or not self:IsCombatVisible(key) then return 0 end
    local role = key == "healing" and "healing" or "offense"
    local state = selector:GetAttribute("shown-match")
    if not isSecret(state) then
        if state == "editing" then return 100 end
        if state == "always" then
            local profile = activeAppearance[role == "offense" and "combat" or "healing"]
            return math.max(15, profile.revealOpacity or (profile.base > 0 and profile.base or 100))
        end
    end
    local match = not isSecret(state) and stateOpacity[state]
    if not match or match.role ~= role then
        -- Even if the winning state cannot be read, a visible holder needs a visible hitbox.
        return math.max(15, activeAppearance[role == "offense" and "combat" or "healing"].base)
    end
    local hover = hovered and InCombatLockdown() and hoverOverrides[role]
    if hover and hover.opacity > 0 and hover.index < match.index then
        return hover.opacity
    end
    return match.opacity
end

function Bars:ApplyVisibility(appearance)
    if InCombatLockdown() then return nil, "Visibility can be configured after combat." end
    local edited = editingRole == "offense" and offense or (editingRole == "healing" and healing)
    if not edited then editingRole = nil end
    Dock.ActionButtons:SetEditingBar(edited and edited.number)
    editCleanupPending = nil
    if not offense and not healing then
        SetHover(false)
        ClearSelector()
        return true
    end
    activeAppearance = appearance
    local function HasHover(profile)
        for _, rule in ipairs(profile.rules) do
            if rule.condition == "hover" then return true end
        end
        return false
    end
    local useRules = floatingDisplay == "targets" or floatingDisplay == "rules"
    SetHover(useRules and ((offense and HasHover(appearance.combat)) or healing ~= nil and HasHover(appearance.healing)))
    if offense then Visibility(offense, nil) end
    if healing then Visibility(healing, nil) end
    SelectFloatingRow()
    Notify(offense)
    Notify(healing)
    return true
end

function Bars:GetEditingRole()
    return editingRole
end

function Bars:SetEditingRole(role)
    if role and (InCombatLockdown() or not self:GetCombatContainer(role)) then return false end
    if editingRole == role then return true end
    editingRole = role
    if InCombatLockdown() then
        editCleanupPending = true
    elseif activeAppearance then
        self:ApplyVisibility(activeAppearance)
        Dock.Appearance:Apply()
    end
    return true
end

function Bars:RefreshVisibility()
    if editCleanupPending and activeAppearance and not InCombatLockdown() then self:ApplyVisibility(activeAppearance) end
    UpdateHover()
    Notify(offense)
    Notify(healing)
end

function Bars:ValidateAssignment(number)
    if not rows[number] then return nil, "Choose an action bar from 1 to 8." end
    if not _G[names[number]] then return nil, "Native Action Bar " .. number .. " is unavailable." end
    return true
end

function Bars:CheckStorageBar(number, existing)
    if number == 1 or not rows[number] then return nil, "Choose an unused action bar from 2 to 8." end
    local valid, reason
    if Dock.GetActionBarAvailability then
        valid, reason = Dock:GetActionBarAvailability(number)
    else
        valid, reason = self:ValidateAssignment(number)
    end
    if not valid then return nil, reason end

    local row, bar = rows[number], _G[names[number]]
    if (bar.IsForbidden and bar:IsForbidden()) or (bar.HasAnyForbiddenAspects and bar:HasAnyForbiddenAspects()) then
        return nil, "Action Bar " .. number .. " is unavailable."
    end
    local parent = bar:GetParent()
    if isSecret(parent) or parent ~= (row.claimedParent or UIParent) then
        return nil, "Action Bar " .. number .. " is managed by another interface."
    end
    local shown = bar:IsShown()
    if isSecret(shown) or shown then return nil, "Hide Action Bar " .. number .. " in WoW Edit Mode first." end
    -- WoW can hide the frame during a special UI even when its normal bar is enabled.
    if Settings and type(Settings.GetValue) == "function" then
        local enabled = Settings.GetValue("PROXY_SHOW_ACTIONBAR_" .. number)
        if isSecret(enabled) or enabled then return nil, "Turn off Action Bar " .. number .. " in WoW's settings first." end
    end
    if not existing then return Dock.ActionButtons:CheckStorageSlots(number, 1, 4) end
    return true
end

function Bars:Validate(layout, offenseNumber, healingNumber, settings)
    -- The Forever action bar controller also yields when its keyboard/mouse UI is inactive.
    if InputUtil and InputUtil.IsMKBUIEnabled and not InputUtil.IsMKBUIEnabled() then
        return nil, "ForeverDock requires WoW's keyboard and mouse action bars. Turn off the gamepad UI to use the dock."
    end
    if type(RegisterStateDriver) ~= "function" or type(UnregisterStateDriver) ~= "function" then
        return nil, "Secure action bar state drivers are unavailable."
    end
    if not layout or not layout.bars or (offenseNumber and not layout.bars[offenseNumber]) or (healingNumber and not layout.bars[healingNumber]) then
        return nil, "The layout is missing a floating bar."
    end
    local centers, needsStorage = 0, false
    for number, rect in pairs(layout.bars) do
        if not rows[number] or not _G[names[number]] then return nil, "A native action bar is unavailable." end
        local floating = number == offenseNumber or number == healingNumber
        if type(rect.count) ~= "number" or rect.count < 1 or rect.count > (floating and Dock.Layout.MaxFloatingButtons or 12) or rect.count % 1 ~= 0
            or type(rect.buttonSize) ~= "number" or rect.buttonSize <= 0 then
            return nil, "Invalid action bar size or count."
        end
        if floating then
            if not rect.positions or #rect.positions ~= rect.count then return nil, "Incomplete floating grid." end
            if rect.count > 12 then
                needsStorage = true
                if not rect.storageBar or rect.storageBar ~= layout.storageBar
                    or rect.storageRole ~= (number == offenseNumber and "offense" or "healing") then
                    return nil, "The floating grid is missing valid storage for its extra actions."
                end
            end
        else
            centers = centers + 1
        end
    end
    local expected = 0
    for _, part in ipairs(Dock.Layout.DockedBars) do
        if Dock.Layout.Managed(settings, part.key) then expected = expected + 1 end
    end
    if centers ~= expected then return nil, "Each dock position needs a different action bar." end
    if needsStorage then
        if layout.bars[layout.storageBar] then return nil, "The extra button storage is already in use." end
        return self:CheckStorageBar(layout.storageBar, true)
    end
    if layout.storageBar then return nil, "No floating grid is using the extra button storage." end
    return true
end

local function SamePlacement(previous, rect)
    return previous and previous.rowAnchor == rect.rowAnchor and previous.x == rect.x and previous.y == rect.y
        and previous.width == rect.width and previous.height == rect.height
end

local function SameButtonLayout(previous, rect)
    if not previous or previous.count ~= rect.count or previous.buttonSize ~= rect.buttonSize
        or previous.gap ~= rect.gap or previous.storageBar ~= rect.storageBar
        or previous.storageRole ~= rect.storageRole then return false end
    local before, after = previous.positions, rect.positions
    if not before or not after then return before == after end
    for i, p in ipairs(after) do
        if before[i].x ~= p.x or before[i].y ~= p.y then return false end
    end
    return true
end

local function RetireButtons(row)
    Visibility(row, nil)
    if row.holder then row.holder:Hide() end
    local ok, reason = Dock.ActionButtons:Release(row.number)
    if not ok then return nil, reason end
    row.role, row.rect, row.hideEmpty, row.aboveMiddle = nil, nil, nil, nil
    return true
end

local function ClaimStock(row)
    if row.claimed then return true end
    row.claimed = true -- Also release an incomplete claim if the client raises an error.
    local bar = _G[row.stockName]
    local ok, reason = Dock.StockBars:Claim(row.number, bar)
    if ok and bar.GetParent then row.claimedParent = bar:GetParent() end
    return ok, reason
end

local function ReleaseStock(row)
    if not row.claimed then return true end
    local ok, reason = Dock.StockBars:Release(row.number)
    if ok then row.claimed, row.claimedParent = nil, nil end
    return ok, reason
end

local function Place(row, rect, role, battleCondition)
    EnsureHolder(row)
    local previous = row.rect
    row.role = role -- Mark partial allocations for release by Core's rollback.
    if not SamePlacement(previous, rect) then Dock.Place(row.holder, rect) end
    local aboveMiddle = rect.y + rect.height / 2 > Dock.Canvas:GetHeight() / 2
    if not SameButtonLayout(previous, rect) or row.aboveMiddle ~= aboveMiddle then
        local ok, reason = Dock.ActionButtons:Place(row.holder, row.number, rect)
        if not ok then return nil, reason end
    elseif row.hideEmpty ~= rect.hideEmpty then
        local ok, reason = Dock.ActionButtons:SetHideEmpty(row.number, rect.hideEmpty)
        if not ok then return nil, reason end
    end
    row.rect, row.hideEmpty, row.aboveMiddle = rect, rect.hideEmpty, aboveMiddle
    if role == "center" then
        local rule = rect.hidden and "hide" or centerVisibility
        if rect.combatHidden ~= nil and rect.combatHidden ~= rect.hidden then
            rule = special .. " hide; " .. battleCondition .. (rect.combatHidden and " hide; show" or " show; hide")
        end
        Visibility(row, rule)
    end
    return true
end

function Bars:RefreshStyles(settings)
    for _, row in ipairs(rows) do
        if row.role then
            local key = row.role == "center" and "actionStyle" or "situationalStyle"
            Dock.ActionButtons:StyleRow(row.number, Dock.ActionStyles.Get(settings, key))
        end
    end
end

function Bars:Apply(layout, settings)
    if InCombatLockdown() then return nil, "Action bar changes can be applied after combat." end
    local split = settings.healingBarEnabled == true
    local offenseNumber = Dock.Layout.RoleEnabled(settings, "offense") and Dock.Layout.GetFloatingSource(settings, "offense") or nil
    local healingNumber = split and Dock.Layout.GetFloatingSource(settings, "healing") or nil
    local valid, problem = self:Validate(layout, offenseNumber, healingNumber, settings)
    if not valid then return nil, problem end
    Dock.ActionButtons:SetHideMacroNames(settings.hideMacroNames == true)
    if offense ~= rows[offenseNumber] or healing ~= rows[healingNumber] then
        -- Drop the old secure references before any holder can change roles.
        -- Reregistering also applies the current target to the new holders.
        ClearSelector()
    end
    offense, healing = rows[offenseNumber], rows[healingNumber]
    activateOnEnemy = settings.floatingActivation == "enemy"
        or (settings.floatingActivation ~= "combat" and settings.centerBattleOnEnemy)
    routes, combatRoles = settings.floatingTargets, settings.floatingCombat
    floatingDisplay = settings.floatingDisplay or (split and "targets" or "rules")
    for _, row in ipairs(rows) do
        local rect = layout.bars[row.number]
        local floating = row == offense or row == healing
        local role = rect and (floating and "floating" or "center")
        if row.role and row.role ~= role then
            local ok, reason = RetireButtons(row)
            if not ok then return nil, reason end
        end
        if role or row.number == layout.storageBar then
            local ok, reason = ClaimStock(row)
            if not ok then return nil, reason end
            if role then
                ok, reason = Place(row, rect, role, layout.battleCondition)
                if not ok then return nil, reason end
            end
        else
            local ok, reason = ReleaseStock(row)
            if not ok then return nil, reason end
        end
    end
    self:RefreshStyles(settings)
    return self:ApplyVisibility(settings.appearance)
end

function Bars:SetHideEmpty(number, hidden)
    local row = rows[number]
    if not row or not row.rect then return nil, "The row is inactive." end
    local ok, reason = Dock.ActionButtons:SetHideEmpty(number, hidden)
    if ok then row.hideEmpty = hidden end
    return ok, reason
end

function Bars:Relinquish()
    if InCombatLockdown() then return nil, "Action bars can be released after combat." end
    editingRole, editCleanupPending = nil, nil
    Dock.ActionButtons:SetEditingBar(nil)
    activeAppearance, routes, combatRoles, floatingDisplay = nil, nil, nil, nil
    SetHover(false)
    ClearSelector()
    local errors = {}
    local function Finish(fn, row)
        local called, ok, reason = pcall(fn, row)
        if not called or not ok then errors[#errors + 1] = tostring(called and reason or ok) end
    end
    for _, row in ipairs(rows) do
        if row.role then Finish(RetireButtons, row) end
        if row.claimed then Finish(ReleaseStock, row) end
    end
    if #errors > 0 then return nil, table.concat(errors, " ") end
    return true
end
