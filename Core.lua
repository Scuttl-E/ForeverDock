local addonName, Dock = ...
local active, applied, pending, editMode = false, false, false, false
local enteredWorld, applyQueued = false, false
local enablePartyCompassPending
local settings
local defaultLayout = Dock.Defaults.Layout
local recovery = CreateFrame("Frame")
local CheckRecovery, supportIssue
local supportCheckElapsed = 0
local lastError, chatIssue, storageIssue, currentLayout
local combatShapeFields = { count = "combatCount", rows = "combatRows", columns = "combatColumns" }
local combatGapFields = { row = "combatRowGaps", column = "combatColumnGaps" }
local combatOffsetFields = { y = "combatOffset", x = "combatXOffset" }
local nativeButtonCount, maxCombatGap, maxButtonNudge = 12, Dock.Layout.EditRange.gridGap, Dock.Layout.EditRange.buttonNudge
local maxFloatingButtons = Dock.Layout.MaxFloatingButtons
local storageCandidates = { 4, 5, 2, 3, 6, 7, 8 }
local extensionEdges = { left = true, right = true, top = true, bottom = true }
local floatingTargetDefaults = { enemy = "offense", friendly = "healing" }
local floatingRoles = { offense = true, healing = true, none = true }
local activations = { follow = true, combat = true, enemy = true }
local floatingDisplays = { always = true, targets = true, rules = true, offense = true, healing = true }

local function Print(message)
    print("|cffe5bd76ForeverDock:|r " .. message)
end

function Dock.Place(frame, rect)
    local x, y = rect.x, rect.y
    local width, height = rect.width, rect.height
    if PixelUtil and PixelUtil.GetNearestPixelSize then
        local snap = PixelUtil.GetNearestPixelSize
        local scale = Dock.Canvas:GetEffectiveScale()
        x, y = snap(x, scale), snap(y, scale)
        width, height = snap(rect.x + width, scale) - x, snap(rect.y + height, scale) - y
    end
    frame:ClearAllPoints()
    frame:SetSize(width, height)
    frame:SetPoint("BOTTOMLEFT", rect.rowAnchor or Dock.Canvas, "BOTTOMLEFT", x, y)
    if rect.trayTopAnchor then
        frame:SetPoint("TOPRIGHT", rect.trayTopAnchor, "BOTTOMLEFT", x + width, y + height)
    end
end

local function Readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function IsAssignableBar(id)
    for _, bar in ipairs(Dock.Layout.AssignableBars) do
        if id == bar then return true end
    end
    return false
end

local function ClampDockedValue(field, value)
    local limit = Dock.Layout.DockedBarLimits[field]
    return math.max(limit[1], math.min(limit[2], math.floor(value + 0.5)))
end

local function BoundedInteger(value, default, minimum, maximum)
    if type(value) ~= "number" or value ~= value then value = default end
    return math.max(minimum, math.min(maximum, math.floor(value + 0.5)))
end

local function InitCombatGrid(profile)
    profile.combatCount, profile.combatRows, profile.combatColumns = Dock.Layout.GetCombatShape(profile)
    profile.combatExtraCount, profile.combatExtraEdge = Dock.Layout.GetCombatExtension(profile)
    profile.combatSize = Dock.Layout.GetCombatSize(profile)
    profile.combatHideEmpty = profile.combatHideEmpty == true
    profile.combatBackground = profile.combatBackground == true
    for _, field in pairs(combatOffsetFields) do
        profile[field] = BoundedInteger(profile[field], 0, -10000, 10000)
    end
    for _, field in pairs(combatGapFields) do
        local saved, gaps = profile[field], {}
        if type(saved) == "table" then
            for index = 1, maxFloatingButtons - 1 do
                local value = saved[index]
                if type(value) == "number" and value == value then
                    gaps[index] = BoundedInteger(value, 0, 0, maxCombatGap)
                end
            end
        end
        profile[field] = gaps
    end
    local saved, offsets = profile.combatButtonOffsets, {}
    if type(saved) == "table" then
        for index = 1, maxFloatingButtons do
            local offset = saved[index]
            if type(offset) == "table" then
                local x = BoundedInteger(offset.x, 0, -maxButtonNudge, maxButtonNudge)
                local y = BoundedInteger(offset.y, 0, -maxButtonNudge, maxButtonNudge)
                if x ~= 0 or y ~= 0 then offsets[index] = { x = x, y = y } end
            end
        end
    end
    profile.combatButtonOffsets = offsets
end

local function InitDockedBars()
    local saved = type(settings.dockedBars) == "table" and settings.dockedBars or {}
    local slots, assigned = {}, {}
    for _, position in ipairs(Dock.Layout.DockedBars) do
        local slot = Dock.Layout.GetDockedBar(settings, position.key)
        local previous = saved[position.key]
        local bar = type(previous) == "table" and previous.bar
        slot.bar = nil
        if IsAssignableBar(bar) and not assigned[bar] then
            slot.bar, assigned[bar] = bar, true
        end
        slots[position.key] = slot
    end
    for _, position in ipairs(Dock.Layout.DockedBars) do
        local slot = slots[position.key]
        local bar = position.bar
        if not slot.bar and not assigned[bar] then slot.bar, assigned[bar] = bar, true end
    end
    for _, position in ipairs(Dock.Layout.DockedBars) do
        local slot = slots[position.key]
        if not slot.bar then
            for _, bar in ipairs(Dock.Layout.AssignableBars) do
                if not assigned[bar] then
                    slot.bar, assigned[bar] = bar, true
                    break
                end
            end
        end
    end
    settings.dockedBars = slots
end

local function InitFloatingSources()
    local saved = type(settings.floatingSources) == "table" and settings.floatingSources or {}
    local sources = {
        offense = IsAssignableBar(saved.offense) and saved.offense or 7,
        healing = IsAssignableBar(saved.healing) and saved.healing or 8,
    }
    settings.floatingSources = sources
    -- Preserve valid docked rows if a saved assignment is incomplete or duplicated.
    if Dock.Layout.RoleEnabled(settings, "offense") and Dock.Layout.GetBarOwner(settings, sources.offense) ~= "offense" then
        for _, bar in ipairs(Dock.Layout.AssignableBars) do
            if bar ~= sources.healing and not Dock.Layout.GetBarOwner(settings, bar) then
                sources.offense = bar
                break
            end
        end
    end
end

local function InitProfile(profile)
    settings = profile
    local existingProfile = next(settings) ~= nil
    if type(settings.components) ~= "table" then settings.components = {} end
    Dock.QuestRoutes.Init(settings)
    Dock.SituationalFrames:Init(settings)
    settings.theme = Dock.Theme.SetTheme(settings.theme)
    settings.classControlsMode = settings.classControlsMode == "native" and "native" or "auto"
    InitCombatGrid(settings)
    settings.healingBarEnabled = settings.healingBarEnabled == true or not existingProfile
    if settings.offenseBarEnabled == nil and not settings.healingBarEnabled and existingProfile then
        settings.floatingDisplay = settings.singleFloatingAlways and "offense" or "rules"
    end
    settings.singleFloatingAlways = nil
    settings.offenseBarEnabled = settings.offenseBarEnabled ~= false
    if type(settings.floatingCombat) ~= "table" then settings.floatingCombat = {} end
    if (settings.floatingDisplay == "rules" and settings.offenseBarEnabled == settings.healingBarEnabled)
        or ((settings.floatingDisplay == "offense" or settings.floatingDisplay == "healing")
            and not Dock.Layout.RoleEnabled(settings, settings.floatingDisplay)) then
        settings.floatingDisplay = "targets"
    end
    if not activations[settings.floatingActivation] then settings.floatingActivation = "follow" end
    if not floatingDisplays[settings.floatingDisplay] then settings.floatingDisplay = "targets" end
    if type(settings.healingBar) ~= "table" then settings.healingBar = {} end
    InitCombatGrid(settings.healingBar)
    local savedTargets = type(settings.floatingTargets) == "table" and settings.floatingTargets or {}
    settings.floatingTargets = {}
    for target, default in pairs(floatingTargetDefaults) do
        local role = savedTargets[target]
        settings.floatingTargets[target] = floatingRoles[role] and role or default
    end
    for key, default in pairs({ centerGap = Dock.Layout.DefaultCenterGap,
        upperCenterGap = Dock.Layout.DefaultUpperCenterGap }) do
        local gap = settings[key]
        if type(gap) ~= "number" or gap ~= gap or gap < 0 or gap > 2 then settings[key] = default end
    end
    if settings.centerRows ~= "top" and settings.centerRows ~= "bottom" then settings.centerRows = "both" end
    local hover = settings.centerHoverRows
    if hover ~= "top" and hover ~= "bottom" and hover ~= "both" then settings.centerHoverRows = "off" end
    Dock.CombatRows:Init(settings)
    if type(settings.centerBattleOnEnemy) ~= "boolean" then
        settings.centerBattleOnEnemy = defaultLayout.centerBattleOnEnemy
    end
    local battle = settings.combatCenterRows
    if battle ~= "both" and battle ~= "bottom" and battle ~= "top" then settings.combatCenterRows = "normal" end
    InitDockedBars()
    if not IsAssignableBar(settings.floatingStorage) or settings.floatingStorage == 1 then
        settings.floatingStorage = nil
    end
    InitFloatingSources()
    if type(settings.chatGeometry) ~= "table" then settings.chatGeometry = {} end
    Dock.Appearance:Init(settings)
    Dock.Chat:Init(settings)
    Dock.MinimapLayout:Init(settings)
    Dock.WindowSkins:Init(settings)
    Dock.Tooltip:Init(settings)
    Dock.TimerVisibility:Init(settings)
    if settings.npcServiceIcons~=true then settings.npcServiceIcons=nil end
    if settings.instanceFriendlyNamesOnly~=true then settings.instanceFriendlyNamesOnly=nil end
end

local function InitSettings()
    if settings then return end
    if type(ForeverDockDB) ~= "table" or not next(ForeverDockDB) then
        ForeverDockDB = Dock.Defaults.New()
    end
    InitProfile(ForeverDockDB)
end

local function UIVisibilityOwnsBars(candidate, profile)
    if not (C_AddOns and C_AddOns.IsAddOnLoaded("UIVisibility")) then return false end
    local db = UIVisibilityDB
    if type(db) ~= "table" then return true end
    local name = UnitName("player")
    local realm = GetRealmName()
    if Readable(name) and type(name) == "string" and name ~= "" and type(db.chars) == "table" then
        if not Readable(realm) or type(realm) ~= "string" or realm == "" then realm = "?" end
        local profile = db.chars[name .. " - " .. realm]
        if profile and profile.own then db = profile.settings end
    end
    local config = db and db.modules and db.modules.actionbars
    if not config then return true end
    if not config.enabled then return false end
    local function Conflict(id)
        local mode = config.modes and config.modes["bar" .. id]
        return mode and mode ~= "shown"
    end
    if candidate then return Conflict(candidate) end
    profile = profile or settings
    if (profile.offenseBarEnabled and Conflict(settings.floatingSources.offense))
        or (profile.healingBarEnabled and Conflict(settings.floatingSources.healing)) then return true end
    for _, position in ipairs(Dock.Layout.DockedBars) do
        if Dock.Layout.Managed(profile, position.key) and Conflict(settings.dockedBars[position.key].bar) then return true end
    end
    return false
end

function Dock:GetActionBarAvailability(bar)
    local valid, reason = self.Bars:ValidateAssignment(bar)
    if not valid then return nil, reason end
    if UIVisibilityOwnsBars(bar) then
        return nil, "UI Visibility is managing Action Bar " .. bar .. ". Check /uiv actionbars."
    end
    return true
end

local function CombatButtonCount(profile)
    local base = Dock.Layout.GetCombatShape(profile)
    return base + Dock.Layout.GetCombatExtension(profile)
end

local function NeedsStorage(profile)
    return (profile.offenseBarEnabled and CombatButtonCount(profile) > nativeButtonCount) or (profile.healingBarEnabled
        and CombatButtonCount(profile.healingBar) > nativeButtonCount)
end

local function CheckStorage(bar, existing)
    if Dock.Layout.IsNativeBar(settings, bar) then return nil, "That bar is reserved for WoW." end
    local owner = Dock.Layout.GetBarOwner(settings, bar)
    if owner and owner ~= "floatingStorage" then return nil, "That bar is assigned to another position." end
    return Dock.Bars:CheckStorageBar(bar, existing)
end

local function UsesExpandedStorage(profile)
    local legacyLimit = nativeButtonCount + 2
    return (profile.offenseBarEnabled and CombatButtonCount(profile) > legacyLimit)
        or (profile.healingBarEnabled and CombatButtonCount(profile.healingBar) > legacyLimit)
end

local function HasExpandedStorage(bar)
    local claims = ForeverDockProfiles and ForeverDockProfiles.expandedStorage
    return claims and claims[bar] == true
end

local function ChooseStorage(profile)
    profile = profile or settings
    if not NeedsStorage(profile) then return end
    local expands = UsesExpandedStorage(profile)
    local saved = settings.floatingStorage
    if saved then
        if CheckStorage(saved, true) then
            if expands and not HasExpandedStorage(saved) then
                local free, reason = Dock.ActionButtons:CheckStorageSlots(saved, 5, nativeButtonCount)
                if not free then return nil, reason end
            end
            return saved
        end
        -- Keep the saved source so the same actions and bindings return once
        -- the player frees the bar again.
        return nil, ("Extra buttons paused. WoW Action Bar %d is in use."):format(saved)
    end
    for _, bar in ipairs(storageCandidates) do
        if CheckStorage(bar, false) and (not expands or Dock.ActionButtons:CheckStorageSlots(bar, 5, nativeButtonCount)) then
            return bar
        end
    end
    return nil, expands and "Six extra slots per situational bar need an empty, hidden WoW action bar."
        or "Extra buttons need four free slots on a hidden WoW action bar."
end

local function CopyProfile(profile)
    local copy = {}
    for key, value in pairs(profile) do copy[key] = value end
    return copy
end

local function CapCombatExtension(profile)
    local copy = CopyProfile(profile)
    local base = Dock.Layout.GetCombatShape(profile)
    local extra = Dock.Layout.GetCombatExtension(profile)
    copy.combatExtraCount = math.min(extra, nativeButtonCount - base)
    return copy
end

local function ComputeLayout(profile)
    profile = profile or settings
    local storage, issue = ChooseStorage(profile)
    if issue then profile = CapCombatExtension(profile) end
    if issue and profile.healingBarEnabled then
        profile.healingBar = CapCombatExtension(profile.healingBar)
    end
    local layout = Dock.Layout.Compute(Dock.Canvas:GetWidth(), Dock.Canvas:GetHeight(), profile, Dock.Options.dockPreview)
    if layout and storage then
        layout.storageBar = storage
        layout.storageExpanded = UsesExpandedStorage(profile)
        local offenseSource = Dock.Layout.GetFloatingSource(settings, "offense")
        local offense = layout.bars[offenseSource]
        if profile.offenseBarEnabled and offense.count > nativeButtonCount then offense.storageBar, offense.storageRole = storage, "offense" end
        if profile.healingBarEnabled then
            local healing = layout.bars[Dock.Layout.GetFloatingSource(settings, "healing")]
            if healing.count > nativeButtonCount then healing.storageBar, healing.storageRole = storage, "healing" end
        end
    end
    return layout, issue
end

function Dock:GetFloatingStorageIssue()
    return storageIssue
end

local function ValidateFloatingBar(role)
    local bar = settings.floatingSources[role]
    local owner = Dock.Layout.GetBarOwner(settings, bar)
    if owner and owner ~= role then
        return nil, "Action Bar " .. bar .. " is in use. Under Situational action bars, choose a free WoW action bar for this bar."
    end
    return Dock:GetActionBarAvailability(bar)
end

local function InEditMode()
    return editMode or (EditModeManagerFrame and EditModeManagerFrame.editModeActive)
end

local function Restore()
    applied, currentLayout = false, nil
    Dock.Options:Close()
    local issues = {}
    for _, name in ipairs({ "Nameplates", "FlagCarriers", "LootRolls", "TimerVisibility", "Appearance", "Tooltip", "ObjectiveSkin", "QuestRoutes", "WindowSkins", "Chat", "Panels", "Player", "Portrait", "Controls", "PartyCompass", "ClassControls", "SituationalFrames", "Bars", "CombatRows" }) do
        local module = Dock[name]
        if module then
            local ok, restored, reason = pcall(module.Relinquish, module)
            if not ok or (not restored and reason) then
                issues[#issues + 1] = tostring(ok and reason or restored)
            end
        end
    end
    if #issues > 0 then
        Print("Disable ForeverDock in AddOns and reload to restore the original layout. " .. table.concat(issues, " "))
    end
end

local function Apply(requireCompleteLayout)
    if not active then return false end
    if InCombatLockdown() or InEditMode() then
        pending = true
        if not editMode and not InCombatLockdown() then recovery:SetScript("OnUpdate", CheckRecovery) end
        return false
    end
    pending = false
    if enablePartyCompassPending then
        settings.partyCompassEnabled = true
        enablePartyCompassPending = nil
    end
    local previousStorage = settings.floatingStorage
    local ok, failure = pcall(function()
        Dock.UpdateCanvas()
        local profile = settings
        local issue
        if settings.healingBarEnabled then
            local ready, reason = ValidateFloatingBar("healing")
            if not ready then
                if requireCompleteLayout then error(reason, 0) end
                issue = reason
                profile = CopyProfile(settings)
                profile.healingBarEnabled = false
                if issue ~= supportIssue then Print("Support bar paused. " .. reason) end
            end
        end
        supportIssue = issue
        recovery:SetScript("OnUpdate", issue and CheckRecovery or nil)
        if UIVisibilityOwnsBars(nil, profile) then
            error("UI Visibility is managing these bars. Open /uiv actionbars and turn off that module, then try /fd.", 0)
        end
        local layout, warning = ComputeLayout(profile)
        if requireCompleteLayout and warning then error(warning, 0) end
        if not layout then error("The current UI is too small for the dock.", 0) end
        Dock.CombatRows:Prepare(layout, settings)
        local moved, moveError = Dock.Bars:Apply(layout, profile)
        if not moved then error(moveError or "The native bars could not be positioned.", 0) end
        Dock.ActionStyles.RefreshAuras(settings)
        Dock.SituationalFrames:Apply(settings)
        local controlsPlaced, controlsError = Dock.ClassControls:Apply(layout, settings.classControlsMode)
        if not controlsPlaced then error(controlsError or "The class controls could not be placed.", 0) end
        Dock.PartyCompass:Apply(layout, settings)
        Dock.Player:Apply(layout, settings.immersiveMode == true, settings)
        Dock.Portrait:Apply(layout.portrait, layout, settings)
        Dock.QuestRoutes.SyncTrackerProvider()
        Dock.Panels:Apply(layout, profile)
        local chatEnabled = Dock.Layout.Managed(settings, "chat")
        local chatCall, chatPlaced, chatError
        if chatEnabled then chatCall, chatPlaced, chatError = pcall(Dock.Chat.Apply, Dock.Chat, layout) end
        if chatCall and chatPlaced then
            chatIssue = nil
        else
            local reason = chatEnabled and tostring(chatCall and chatError or chatPlaced) or nil
            local restored, restoreError = Dock.Chat:Relinquish()
            if not restored and restoreError then error(restoreError, 0) end
            Dock.Appearance:SetGroup("chat", nil, {})
            Dock.Appearance:SetGroup("chatControls", nil, {})
            if reason and chatIssue ~= reason then Print("Chat is using its own layout. " .. reason) end
            chatIssue = reason
        end
        Dock.Controls:Apply(layout, settings)
        if Dock.Layout.Managed(settings, "tooltips") then Dock.Tooltip:Apply(layout) else Dock.Tooltip:Relinquish() end
        Dock.WindowSkins:Apply()
        Dock.ObjectiveSkin:Apply(layout, settings)
        Dock.Appearance:Apply()
        Dock.TimerVisibility:Apply()
        Dock.LootRolls:Apply(settings, layout)
        if Dock.FlagCarriers then Dock.FlagCarriers:Apply(settings) end
        if layout.storageBar then
            settings.floatingStorage = layout.storageBar
        end
        if warning and warning ~= storageIssue then Print(warning) end
        storageIssue = warning
        Dock.Nameplates:Apply(settings)
        Dock.Options:Refresh(settings, layout.options, layout)
        if layout.storageExpanded then
            ForeverDockProfiles = ForeverDockProfiles or {}
            ForeverDockProfiles.expandedStorage = ForeverDockProfiles.expandedStorage or {}
            ForeverDockProfiles.expandedStorage[layout.storageBar] = true
        end
        settings.situationalReference = layout.situationalReference
        currentLayout, applied, lastError = layout, true, nil
    end)
    if not ok then
        settings.floatingStorage = previousStorage
        lastError = tostring(failure)
        active = false
        Restore()
        Print(tostring(failure))
        return false
    end
    return true
end

local function QueueApply()
    if not active or applyQueued then return end
    applyQueued = true
    C_Timer.After(0, function()
        applyQueued = false
        Apply()
    end)
end

-- Capability loss requests the normal, coalesced apply/recovery path.
-- Call once on a capability transition, never on every failed update.
function Dock:RequestNativeParityRefresh()
    QueueApply()
end

-- The exit callback can precede Blizzard clearing its Edit Mode flag.
-- Combat completion has its own event. Only poll for a missing Support source
-- while the rest of the dock is active and the source is actually paused.
CheckRecovery = function(self, elapsed)
    if not active or editMode or InCombatLockdown() then
        self:SetScript("OnUpdate", nil)
        return
    end
    if InEditMode() then return end
    if not pending then
        if not supportIssue then self:SetScript("OnUpdate", nil) return end
        supportCheckElapsed = supportCheckElapsed + elapsed
        if supportCheckElapsed < 1 then return end
        supportCheckElapsed = 0
        if not ValidateFloatingBar("healing") then return end
    end
    self:SetScript("OnUpdate", nil)
    QueueApply()
end

local function FloatingProfile(kind)
    if kind == "healing" then return settings.healingBarEnabled and settings.healingBar or nil end
    return settings.offenseBarEnabled and settings or nil
end

function Dock:OnCombatBarVisibilityChanged(visible, kind)
    if visible then Dock.LootRolls:Remember(kind) end
    if active and applied then
        Dock.SituationalFrames:Refresh()
        local profile = FloatingProfile(kind)
        Dock.Panels:ShowCombatBackdrop(visible and profile and profile.combatBackground, kind)
        Dock.TimerVisibility.QueueRefresh()
    end
end

function Dock:CanEditFloatingOpacity()
    return active and applied and not InCombatLockdown() and not InEditMode()
end

local function CanAdjust()
    if Dock:CanEditFloatingOpacity() then return true end
    Print("Adjust the dock outside combat with Edit Mode closed.")
    return false
end

Dock.ProfileSlots = 5

do
local function ProfileStore()
    if type(ForeverDockProfiles) ~= "table" then ForeverDockProfiles = {} end
    local store = ForeverDockProfiles
    if type(store.slots) ~= "table" then store.slots = {} end
    if type(store.saved) == "table" and next(store.saved) and not store.slots[1] then
        store.slots[1] = { name = "Saved profile", settings = store.saved }
    end
    store.saved = nil
    return store
end

local function ValidSlot(slot)
    return type(slot) == "number" and slot >= 1 and slot <= Dock.ProfileSlots and slot % 1 == 0
end

function Dock:GetProfileSlot(slot)
    if not ValidSlot(slot) then return nil end
    local entry = ProfileStore().slots[slot]
    if type(entry) == "table" and type(entry.name) == "string" and type(entry.settings) == "table" then
        return entry
    end
end

function Dock:GetProfileName(slot)
    local entry = self:GetProfileSlot(slot)
    return entry and entry.name
end

-- Compare only saved setup values. These two root fields are assigned by Apply,
-- not controls; keep them in the saved snapshot for backward-compatible loading.
local derived = { floatingStorage = true, situationalReference = true, situationalNameplateLegacy = true }
-- These old per-frame treatment fields have no effect on the unified font
-- settings. Ignore them in effective profile comparisons but retain bytes
-- in working and saved profiles for recovery / compatibility with old builds.
for _,role in ipairs({"situationalPlayer","situationalEnemy","situationalFriendly"}) do
    for _,orientation in ipairs({"","Vertical"}) do
        derived[role..orientation.."TextOutline"]=true
        if role~="situationalPlayer" then
            derived[role..orientation.."AssistOverrideTextOutline"]=true
        end
    end
end
-- These optional switches have explicit fallbacks in the corresponding getters.
-- Never treat nil as false in general (many defaults are true).
local implicit = {
    hideMacroNames = false, lootPreview = true, lootSeparate = false,
    headingHideOnHover = true, headingNormal = false,
    partyCompassClassColours = true, partyCompassEnabled = true, partyHideNoDistance = true,
    immersiveMode = false, immersiveKeepMinimap = false, immersiveWakeChat = true,
    immersiveFollowCenterTarget = true, immersivePauseInCombat = true,
    lootMode = "auto", flagCarrierOffsetX = 0,
    -- Optional class supplement controls stay off on existing profiles.
    -- Native parity and tooltip fallbacks are independent of these switches.
    dockMana = false, dockHappy = false, dockDismiss = false,
    keepPlayerFrame = false, instanceFriendlyNamesOnly = false, npcServiceIcons = false,
    dockHealthText = "legacy", dockResourceText = "legacy",
    nativeTargetMode = "keep",
    actionStyle = "Native", situationalStyle = "Native",
    auraStyle = "Native", playerAuraStyle = "Native",
}

-- These dictionaries have explicit getter defaults. Selecting a font area
-- alone can materialise an empty fonts table. Do not confuse that UI action
-- (or toggling a component off and back on) with changing a saved setup.
local empty = {}
local groups = { components = "enabled", windowSkins = "enabled", fonts = "fonts", appearance = "appearance" }
local fontDefaults = { primary = "DockExtended", share = true, scale = 100, ui = "default",
    objective = "interface", units = "interface", plates = "interface", combat = "interface",
    quests = "interface", books = "interface", zone = "interface", nativeTips = "interface",
    nativeChat = "interface", nativeBars = "interface", world = "interface",
    dock = "match", actions = "match", frames = "match", chat = "match", tips = "match",
    tracker = "match", meter = "match", party = "match", menu = "match" }
local chatFlags = { compactChannelLabels = true, fullChatShortLabels = false,
    playerLevels = true, classColours = true, keepMessagesVisible = true }

local function ImplicitValue(t, key, scope)
    if scope==true and key=="friendlyNpcPlateHealth" then return true end
    if scope == true then
        -- Without the minimap, a missing immersive compass setting means on.
        if key == "headingImmersive" then return not t.immersiveKeepMinimap end
        if key == "fonts" or key == "components" or key == "windowSkins" then return empty end
        if key == "cooldownStyle" then
            -- Missing still means the old per-swing style if any saved
            -- custom swing lacks its nativeStyle opt-out.
            local layouts=type(t.timerLayouts)=="table" and t.timerLayouts
            if layouts then
                for _,name in ipairs({"mainHand","offHand","ranged"}) do
                    local saved=layouts[name]
                    if type(saved)=="table" and not saved.nativeStyle then return nil end
                end
            end
            return "Native"
        end
        local value = implicit[key]
        if value ~= nil then return value end
        return Dock.SituationalFrames:ImplicitPreference(key)
    elseif scope == "enabled" then return true
    elseif scope == "fonts" then return fontDefaults[key]
    elseif scope == "chatFlags" then return chatFlags[key] end
end

local SameSetup
local function SameField(a, b, key, scope)
    -- This group has explicit per-role inheritance and a legacy root field.
    -- Compare the same policy the module reads, not the raw table layout.
    if scope == true and (key == "nameplates" or key == "friendlyNpcPlateHealth")
        and Dock.NameplateSettings then return Dock.NameplateSettings:SameProfile(a,b) end
    if scope == true and derived[key] then return true end
    local left, right = a[key], b[key]
    if left == nil then left = ImplicitValue(a, key, scope) end
    if right == nil then right = ImplicitValue(b, key, scope) end
    if scope=="fonts" and Dock.Fonts and Dock.Fonts.FramePreference then
        left=Dock.Fonts.FramePreference(key,left)
        right=Dock.Fonts.FramePreference(key,right)
    end
    local child = scope == true and groups[key] or (scope == "appearance" and key == "chat" and "chatFlags")
    return SameSetup(left, right, child)
end

SameSetup = function(a, b, scope)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for key in pairs(a) do if not SameField(a, b, key, scope) then return false end end
    for key in pairs(b) do
        if a[key] == nil and not SameField(a, b, key, scope) then return false end
    end
    return true
end

local function ComparableProfile(baseline)
    -- Legacy style conversion is a representation change, not a user edit.
    -- Normalize only a disposable copy; never rewrite the slot or its date.
    if Dock.SituationalFrames:HasLegacyNameplate(baseline) then
        baseline=Dock.CopyPreferences(baseline)
        Dock.SituationalFrames:Init(baseline)
    end
    return baseline
end

-- A loaded old slot may have an effective normalized baseline from ApplyProfile.
-- Other slots can be compared without loading them or touching live settings;
-- if their older raw values cannot be proven equivalent, keep actions available.
function Dock:ProfileMatchesCurrent(slot)
    local entry=self:GetProfileSlot(slot)
    if not entry or type(settings)~="table" then return false end
    local store=ProfileStore()
    local baseline=(slot==store.activeSlot and store.activeBaseline) or entry.settings
    if SameSetup(settings,ComparableProfile(baseline),true) then return true end
    -- Two older raw slots with the same saved setup remain equivalent when
    -- the current clean active one has already acquired normalized defaults.
    if slot~=store.activeSlot and store.activeBaseline
        and SameSetup(settings,ComparableProfile(store.activeBaseline),true) then
        local active=self:GetProfileSlot(store.activeSlot)
        if active then return SameSetup(active.settings,entry.settings,true) end
    end
    return false
end

function Dock:GetActiveProfile()
    local store=ProfileStore()
    if not self:GetProfileSlot(store.activeSlot) or type(settings)~="table" then return nil end
    return store.activeSlot,not self:ProfileMatchesCurrent(store.activeSlot)
end

function Dock:HasProfileRecovery()
    local recovery = ProfileStore().recovery
    return type(recovery) == "table" and next(recovery) ~= nil
end

function Dock:SaveProfile(slot, name)
    if not ValidSlot(slot) or type(name) ~= "string" or name == "" or not CanAdjust() then return false end
    local store = ProfileStore()
    store.slots[slot] = { name = name, settings = Dock.CopyPreferences(settings), savedAt = GetServerTime() }
    store.activeSlot, store.activeBaseline = slot, nil
    -- If this slot was overwritten after taking recovery, compare a restored
    -- setup against its new saved contents, not the former normalised baseline.
    if store.recoverySlot == slot then store.recoveryBaseline = nil end
    Print(("Profile '%s' saved."):format(name))
    return true
end

function Dock:RenameProfile(slot, name)
    local entry = self:GetProfileSlot(slot)
    if not entry or not CanAdjust() or type(name) ~= "string" or name == "" then return false end
    entry.name = name
    return true
end

local function ApplyProfile(profile, message, slot, baseline, loading)
    if not CanAdjust() then return false end
    local previous = settings
    local ok, issue = pcall(InitProfile, Dock.CopyPreferences(profile))
    if ok and Apply(true) then
        ForeverDockDB = settings
        local store = ProfileStore()
        store.recovery, store.recoverySlot, store.recoveryBaseline = previous, store.activeSlot, store.activeBaseline
        -- Older slots may lack fields initialised by today's addon. Capture the
        -- effective baseline only if necessary; never rewrite that saved slot.
        if loading and not SameSetup(settings, profile, true) then baseline = Dock.CopyPreferences(settings) end
        store.activeSlot, store.activeBaseline = slot, baseline
        Dock.Options:Refresh(settings)
        Print(message)
        if Dock.Fonts.Pending(settings) then Print("Reload the UI to apply profile fonts.") end
        return true
    end

    if not ok then Print(tostring(issue)) end
    InitProfile(previous)
    active = true
    if Apply() then Print("The previous setup is active.") end
    return false
end

function Dock:LoadProfile(slot)
    local entry = self:GetProfileSlot(slot)
    if not entry then return false end
    return ApplyProfile(entry.settings, ("Profile '%s' loaded."):format(entry.name), slot, nil, true)
end

function Dock:RestoreProfile()
    if not self:HasProfileRecovery() then return false end
    local store = ProfileStore()
    local slot = self:GetProfileSlot(store.recoverySlot) and store.recoverySlot or nil
    return ApplyProfile(store.recovery, "Previous setup restored.", slot, slot and store.recoveryBaseline)
end

function Dock:ResetProfile()
    return ApplyProfile(Dock.Defaults.New(), "ForeverDock defaults applied.")
end
end

function Dock:GetTimerVisibility(key)
    return Dock.TimerVisibility:Get(key)
end

function Dock:SetTimerVisibility(key, value)
    if not CanAdjust() or not Dock.TimerVisibility:Set(key, value) then return false end
    Dock.Options:Refresh(settings)
    return true
end

function Dock:UpgradeSpellRanks()
    if not CanAdjust() then return "Available outside combat with Edit Mode closed." end
    return Dock.SpellRanks.Upgrade(Dock.ActionButtons:GetPlacedSlots(settings), Print)
end

function Dock:SetTheme(id)
    local known
    for _, choice in ipairs(Dock.Theme.Choices) do
        if choice.id == id then
            known = true
            break
        end
    end
    if not known or not CanAdjust() then return false end
    if settings.theme ~= id then
        settings.theme = Dock.Theme.SetTheme(id)
        Dock.PartyCompass:RefreshTheme()
        Dock.WindowSkins:Refresh()
        Dock.Options:RefreshTheme()
    end
    return true
end

function Dock:SetWindowSkinEnabled(key, enabled)
    if not CanAdjust() or not Dock.WindowSkins:SetEnabled(key, enabled) then return false end
    Dock.Options:RefreshTheme()
    return true
end

local function ChangeOpacity(key, change, ...)
    if not active or not applied then return false end
    local floating = key == "combat" or key == "healing"
    if floating and not CanAdjust() then return false end
    if not change(Dock.Appearance, key, ...) then return false end
    if floating then Dock.Bars:ApplyVisibility(settings.appearance) end
    Dock.Appearance:Apply()
    Dock.Options:Refresh(settings)
    return true
end

function Dock:SetBaseOpacity(key, value)
    return ChangeOpacity(key, Dock.Appearance.SetBaseOpacity, value)
end

function Dock:SetOpacityRuleEnabled(key, condition, enabled)
    if not ChangeOpacity(key, Dock.Appearance.SetOpacityRuleEnabled, condition, enabled) then return false end
    if key == "chat" and condition == "messages" and not enabled then Dock.Chat:ClearMessageWake() end
    return true
end

function Dock:SetOpacityRule(key, condition, value)
    return ChangeOpacity(key, Dock.Appearance.SetOpacityRule, condition, value)
end

function Dock:MoveOpacityRule(key, condition, direction)
    return ChangeOpacity(key, Dock.Appearance.MoveOpacityRule, condition, direction)
end

function Dock:SetCenterVisibilityMode(mode)
    if not active or not applied or (mode ~= "unified" and mode ~= "individual") then return end
    if settings.centerVisibilityMode == mode then return end
    settings.centerVisibilityMode = mode
    Dock.Appearance:Apply()
    Dock.Options:Refresh(settings)
end

function Dock:SetCenterGap(gap, row)
    if active and not CanAdjust() then return end
    local key = row == "upper" and "upperCenterGap" or "centerGap"
    settings[key] = math.max(0, math.min(2, gap))
    return not active or Apply()
end

local function ChangeDockedBar(slot, field, value, swap)
    local previous = slot[field]
    if previous == value then return end
    slot[field] = value
    if swap then swap.bar = previous end
    if Apply() then return true end
    slot[field] = previous
    if swap then swap.bar = value end
    active = true
    Apply()
end

function Dock:SetDockedBar(position, bar)
    if not CanAdjust() then return end
    local slot = settings.dockedBars[position]
    if not slot or not IsAssignableBar(bar) or slot.bar == bar then return end
    local owner = Dock.Layout.GetBarOwner(settings, bar)
    if owner == "offense" or owner == "healing" or owner == "floatingStorage" then
        Print("Action Bar " .. bar .. " is assigned to a floating bar.")
        return
    end
    local valid, reason = Dock:GetActionBarAvailability(bar)
    if not valid then Print(reason or "That native action bar is unavailable.") return end
    local swap
    for _, other in pairs(settings.dockedBars) do
        if other.bar == bar then
            swap = other
            break
        end
    end
    return ChangeDockedBar(slot, "bar", bar, swap)
end

function Dock:AdjustDockedBar(position, field, delta)
    if not CanAdjust() then return end
    local slot = settings.dockedBars[position]
    if not slot or not Dock.Layout.DockedBarLimits[field] or type(delta) ~= "number" or delta ~= delta then return end
    return ChangeDockedBar(slot, field, ClampDockedValue(field, slot[field] + delta))
end

function Dock:ToggleDockedBarEmpty(position)
    if not CanAdjust() then return end
    local slot = settings.dockedBars[position]
    if slot and Dock.Bars:SetHideEmpty(slot.bar, not slot.hideEmpty) then
        slot.hideEmpty = not slot.hideEmpty
        Dock.Options:Refresh(settings)
    end
end

function Dock:AdjustChatHeight(delta)
    if not CanAdjust() then return end
    local current, minimum, limit = Dock.Layout.GetChatHeight(
        Dock.Canvas:GetWidth(), Dock.Canvas:GetHeight(), settings.chatHeight)
    local nextHeight = math.max(minimum, math.min(limit, current + delta))
    if nextHeight == current then return end
    settings.chatHeight = nextHeight ~= minimum and nextHeight or nil
    Apply()
end

-- A copy undo may need to remove a field to restore the profile's default,
-- rather than writing an explicit default value. Keep that within ApplySettings
-- so a failed apply still restores all touched fields atomically.
local CLEAR_PREFERENCE = {}
local function ApplySettings(profile, changes, checkStorage)
    local before, changed = {}, false
    for field, value in pairs(changes) do
        before[field] = profile[field]
        if value == CLEAR_PREFERENCE then value = nil end
        if value ~= profile[field] then changed = true end
        profile[field] = value
    end
    if not changed then return true end
    local warning
    if checkStorage then
        local _, issue = ChooseStorage()
        warning = issue
    end
    if not warning and Apply() then return true end
    for field in pairs(changes) do profile[field] = before[field] end
    if warning then
        Print(warning)
        return false
    end
    active = true
    Apply()
    return false
end

-- Nameplate changes do not reposition the rest of the dock. Keep saved
-- policy transactional if a new module unexpectedly rejects a refresh.
local function UpdateNameplatePolicy(method,...)
    if not CanAdjust() or not Dock.NameplateSettings:Enabled(settings) or not Dock.Nameplates:Available() then return false end
    local old=Dock.CopyPreferences(settings.nameplates)
    local legacy=settings.friendlyNpcPlateHealth
    local ok,changed=pcall(Dock.NameplateSettings[method],Dock.NameplateSettings,settings,...)
    if ok and changed then
        local applied,result=pcall(Dock.Nameplates.Apply,Dock.Nameplates,settings)
        if applied and result~=false then return true end
    end
    settings.nameplates=old;settings.friendlyNpcPlateHealth=legacy
    pcall(Dock.Nameplates.Apply,Dock.Nameplates,settings)
    return false
end
function Dock:SetNpcServiceIcons(value)
    if type(value)~="boolean" or not CanAdjust() then return false end
    if value and (not Dock.NameplateSettings:Enabled(settings) or not Dock.Nameplates:Available()) then return false end
    settings.npcServiceIcons=value or nil
    Dock.Nameplates:Apply(settings)
    return true
end
function Dock:SetInstanceFriendlyNamesOnly(value)
    if type(value)~="boolean" or not CanAdjust() then return false end
    if value and (not Dock.NameplateSettings:Enabled(settings) or not Dock.Nameplates:Available()) then return false end
    local controller=Dock.Nameplates.InstanceFriendlyNames
    if not controller then return false end
    settings.instanceFriendlyNamesOnly=value or nil
    controller:ExplicitRetry()
    controller:Policy(settings,Dock.NameplateSettings:Enabled(settings) and Dock.Nameplates:Available())
    return true
end
function Dock:SetNameplateSetting(scope,field,value)
    return UpdateNameplatePolicy("Set",scope,field,value)
end
function Dock:ResetNameplateScope(scope)
    return UpdateNameplatePolicy("Reset",scope)
end
function Dock:CopyNameplateScope(from,to)
    return UpdateNameplatePolicy("Copy",from,to)
end

function Dock:SetHideMacroNames(hidden)
    if type(hidden) ~= "boolean" or not CanAdjust() then return false end
    return ApplySettings(settings, { hideMacroNames = hidden })
end

function Dock:SetDockPreview(mode)
    if mode and (not self.Options.layoutPreview or not CanAdjust()
        or (mode ~= "top" and mode ~= "both" and mode ~= "none")) then return false end
    if self.Options.dockPreview == mode then return true end
    self.Options.dockPreview = mode
    -- Apply queues restoration when combat closes the editor.
    return Apply()
end

function Dock:SetSituationalGroup(role, field, value, vertical)
    if not CanAdjust() or (role ~= "offense" and role ~= "healing") then return false end
    local factor, x, y = Dock.Layout.SituationalTransform(settings, role)
    if field == "follow" and type(value) == "boolean" then
        local changes = { [role .. "FollowDock"] = value }
        if not value then changes[role .. "FixedDelta"] = self.CombatRows:CurrentDelta(settings, role) end
        return ApplySettings(settings, changes)
    end
    if field == "scale" then factor = BoundedInteger(value, factor * 100, Dock.Layout.EditRange.groupMin, Dock.Layout.EditRange.groupMax) / 100
    elseif field == "position" then
        x, y = BoundedInteger(value, x, -2000, 2000), BoundedInteger(vertical, y, -2000, 2000)
    else return false end
    local groups = Dock.CopyPreferences(settings.situationalGroups or {})
    groups[role] = { scale = factor * 100, x = x, y = y }
    return ApplySettings(settings, { situationalGroups = groups })
end

function Dock:ResetSituationalBarPosition(role)
    if not CanAdjust() or (role ~= "offense" and role ~= "healing") then return end
    local base = role == "healing" and defaultLayout.healingBar or defaultLayout
    return ApplySettings(FloatingProfile(role), { combatXOffset = base.combatXOffset, combatOffset = base.combatOffset })
end

function Dock:MoveSituationalBar(role, dx, dy)
    if not CanAdjust() then return false end
    local profile = FloatingProfile(role)
    local offsets = currentLayout and (role == "healing" and currentLayout.healingOffsets or currentLayout.combatOffsets)
    if not profile or not offsets then return false end
    local factor = Dock.Layout.SituationalTransform(settings, role)
    return ApplySettings(profile, {
        combatXOffset = BoundedInteger(offsets.x.current + dx / factor, 0, offsets.x.minimum, offsets.x.maximum),
        combatOffset = BoundedInteger(offsets.y.current + dy / factor, 0, offsets.y.minimum, offsets.y.maximum),
    })
end

function Dock:SetFlagCarrierOffset(value)
    if not CanAdjust() or type(value) ~= "number" then return false end
    local mover = self.FlagCarriers
    if not mover then return false end
    local range = mover.Range
    value = BoundedInteger(value, mover:GetOffset(settings), range[1], range[2])
    return ApplySettings(settings, { flagCarrierOffsetX = value == 0 and CLEAR_PREFERENCE or value })
end

function Dock:SetDetailPosition(key, field, x, y)
    local frames = Dock.SituationalFrames
    if not CanAdjust() or not frames.Modes[key] then return false end
    if field ~= "Cast" and field ~= "Assist" and field ~= "Points" then return false end
    return ApplySettings(settings, {
        [key..frames:Field(settings,key,field.."X")] = BoundedInteger(x,0,-2000,2000),
        [key..frames:Field(settings,key,field.."Y")] = BoundedInteger(y,0,-2000,2000),
    })
end

-- Miniature overrides are sparse, independent of the parent appearance.
-- The current parent orientation determines the owning preference keys.
-- Inherited values are never written by the renderer or by profile loading.
function Dock:SetMiniatureScale(key, value)
    local mini = self.MiniatureSettings
    if not mini or not CanAdjust() or not Readable(value) then return false end
    local stored = mini:ScaleKey(settings,key)
    if not stored then return false end
    if value == nil or value == "inherit" then
        return ApplySettings(settings, { [stored] = CLEAR_PREFERENCE })
    end
    local normalized = mini:NormalizeScale(value)
    if normalized == nil then return false end
    return ApplySettings(settings, { [stored] = normalized })
end

function Dock:SetMiniatureAppearance(key, field, value)
    local mini = self.MiniatureSettings
    if not mini or not CanAdjust() or not Readable(value) then return false end
    local stored = mini:Key(settings,key,field)
    if not stored then return false end
    if value == nil or value == "inherit" then
        return ApplySettings(settings, { [stored] = CLEAR_PREFERENCE })
    end
    local normalized = mini:Normalize(settings,key,field,value)
    if normalized == nil then return false end
    return ApplySettings(settings, { [stored] = normalized })
end

function Dock:ResetMiniatureAppearance(key)
    local mini = self.MiniatureSettings
    if not mini or not mini:IsTarget(key) or not CanAdjust() then return false end
    local changes = {}
    for _,stored in ipairs(mini:OverrideKeys(settings,key)) do changes[stored] = CLEAR_PREFERENCE end
    return ApplySettings(settings, changes)
end

local dockTextFormats = { legacy=true, none=true, current=true, percent=true, both=true, combined=true }
function Dock:SetDockResourceText(field, value)
    if not Readable(field) or not Readable(value)
        or (field ~= "dockHealthText" and field ~= "dockResourceText")
        or type(value) ~= "string" or not dockTextFormats[value] or not CanAdjust() then return false end
    return ApplySettings(settings, { [field] = value })
end

function Dock:SetNativeFrame(field, value)
    if not CanAdjust() then return false end
    for _, item in ipairs(Dock.FrameExtras.player) do
        if field == item[1] and type(value) == "boolean" then
            return ApplySettings(settings, { [field] = value })
        end
    end
    if (field == "keepPlayerFrame" and type(value) == "boolean")
        or (field == "nativeTargetMode" and (value == "keep" or value == "hide")) then
        return ApplySettings(settings, { [field] = value })
    end
    return false
end

function Dock:SetSituationalFrame(key, field, value, vertical)
    local frames = Dock.SituationalFrames
    if not CanAdjust() or not frames.Modes[key] then return false end
    if field == "Position" then
        return ApplySettings(settings, {
            [key .. frames:Field(settings, key, "X")] = BoundedInteger(value, 0, -2000, 2000),
            [key .. frames:Field(settings, key, "Y")] = BoundedInteger(vertical, 0, -2000, 2000),
        })
    elseif field == "ResetAppearance" then
        return ApplySettings(settings, frames:ResetAppearance(settings,key))
    elseif field=="Orientation" and value=="vertical" and not settings[key.."VerticalReady"] then
        local changes=frames:StartVertical(settings,key)
        changes[key.."Orientation"]="vertical"
        return ApplySettings(settings,changes)
    end
    field=frames:Field(settings,key,field)
    local minimum=field=="CaptionWidth" and 96 or (field=="PortraitSize" or field=="VerticalPortraitSize") and 16
    if minimum and type(value)=="number" and value>0 and value<minimum then value=minimum end
    local range = frames:Range(settings, key, field)
    if range and type(value) == "number" then
        value = BoundedInteger(value, frames:Read(settings, key, field), range[1], range[2])
    elseif not frames:Valid(key, field, value) then return false end
    return ApplySettings(settings, { [key .. field] = value })
end

-- Undo belongs to the current loaded profile only, and is not persisted. It
-- restores the latest copied fields that have not been independently edited.
local lastTargetCopy
function Dock:TargetCopyUndoInfo()
    if not lastTargetCopy or lastTargetCopy.profile ~= settings then
        lastTargetCopy = nil
        return
    end
    local available, skipped = 0, 0
    for _, change in ipairs(lastTargetCopy.fields) do
        if settings[change.key] == change.after then available = available + 1
        else skipped = skipped + 1 end
    end
    return lastTargetCopy.target, available, skipped
end

function Dock:CopyTargetAppearance(source, target, scope, expected)
    if not CanAdjust() then return false end
    local plan = self.SituationalFrames:TargetCopyPlan(settings, source, target, scope)
    -- Apply exactly what the displayed preview described, not a stale plan.
    if not plan or not expected or expected.profile ~= settings or expected.source ~= source
        or expected.target ~= target or expected.scope ~= scope
        or #expected.fields ~= #plan.fields or #plan.fields == 0 then return false end
    for i, change in ipairs(plan.fields) do
        local old = expected.fields[i]
        if old.key ~= change.key or old.before ~= change.before or old.after ~= change.after
            or old.rawBefore ~= change.rawBefore then return false end
    end
    if not ApplySettings(settings, plan.changes) then return false end
    lastTargetCopy = plan
    return true
end

function Dock:UndoTargetAppearanceCopy()
    if not CanAdjust() then return false end
    local target, available = self:TargetCopyUndoInfo()
    if not target or available == 0 then return false end
    local changes = {}
    for _, change in ipairs(lastTargetCopy.fields) do
        if settings[change.key] == change.after then
            changes[change.key] = change.rawBefore == nil and CLEAR_PREFERENCE or change.rawBefore
        end
    end
    if not ApplySettings(settings, changes) then return false end
    lastTargetCopy = nil
    return true
end

function Dock:IsImmersiveMode()
    return settings and settings.immersiveMode == true
end

function Dock:IsImmersiveActive()
    return settings and Dock.Layout.ImmersiveActive(settings)
end

local immersiveOptions = {
    immersiveMode = true, immersiveWakeChat = true, immersiveKeepMinimap = true,
    immersiveHideBuffs = true, immersiveHideDebuffs = true,
    immersiveKeepSituational = true, immersiveFollowCenterTarget = true, immersivePauseInCombat = true,
}

function Dock:SetImmersiveOption(key, enabled)
    if not immersiveOptions[key] or type(enabled) ~= "boolean" then return false end
    -- Cancelling a paused mode only changes the preference. Secure layout
    -- changes wait for the existing out-of-combat apply.
    if key == "immersiveMode" and not enabled and applied and active and InCombatLockdown()
        and settings.immersiveMode and settings.immersivePauseInCombat ~= false then
        settings.immersiveMode = false
        pending = true
        Dock.Player.portrait.immersiveTab.selectionFill:Hide()
        Dock.Options:RefreshImmersive()
        return true
    end
    if not CanAdjust() then return false end
    if key == "immersiveMode" and enabled ~= self:IsImmersiveMode() then
        self.Appearance:BeginImmersiveFade()
    end
    if not ApplySettings(settings, { [key] = enabled }) then return false end
    if settings.immersiveMode and settings.immersiveWakeChat == false then Dock.Chat:ClearMessageWake() end
    return true
end

function Dock:SetQuestRouteMode(kind, mode)
    if not CanAdjust() then return false end
    for _, choice in ipairs(Dock.QuestRoutes.choices[kind] or {}) do
        if mode == choice then return ApplySettings(Dock.QuestRoutes.Preference(kind), { mode = mode }) end
    end
    return false
end

local componentKeys = { nameplates = true, objectiveSkin = true, hideBlizzardBagBar = true, dockMicroMenu = true, chat = true, tracker = true, minimap = true, tooltips = true, meter = true }
for _, part in ipairs(Dock.Layout.DockedBars) do componentKeys[part.key] = true end

function Dock:SetComponentEnabled(key, enabled)
    if not componentKeys[key] or type(enabled) ~= "boolean" or not CanAdjust() then return false end
    local bar = settings.dockedBars[key]
    if enabled and bar then
        local ok, reason = self:GetActionBarAvailability(bar.bar)
        if not ok then Print(reason) return false end
    end
    if not enabled and key == "meter" then Dock.MeterSizing:Discard() end
    return ApplySettings(settings.components, { [key] = enabled })
end

function Dock:SetClassControlsMode(mode)
    if (mode ~= "auto" and mode ~= "native") or not CanAdjust() then return false end
    return ApplySettings(settings, { classControlsMode = mode })
end

function Dock:SetCompanionPlacement(key, field, value)
    if key ~= "petCommands" and key ~= "hunterPet" then return false end
    if not CanAdjust() then return false end
    if field == "reset" then
        return ApplySettings(settings, { [key .. "Scale"] = 100, [key .. "X"] = 0, [key .. "Y"] = 0 })
    end
    if field ~= "Scale" and field ~= "X" and field ~= "Y" then return false end
    return ApplySettings(settings, { [key .. field] = value })
end

function Dock:SetPartyCompassEnabled(enabled)
    if not active or not applied then return false end
    enabled = enabled == true
    local _, class = UnitClass("player")
    if class == "HUNTER" or class == "WARLOCK" then
        enablePartyCompassPending = nil
        if self:CanEditFloatingOpacity() then
            return ApplySettings(settings, { partyCompassEnabled = enabled })
        end
        -- The party badges can hide immediately. Showing them waits until
        -- the protected pet controls can be moved out of their space.
        if enabled then
            if settings.partyCompassEnabled == false then
                enablePartyCompassPending = true
                Print("Party tracker will turn on after combat.")
            end
        else
            settings.partyCompassEnabled = false
            Dock.PartyCompass:RefreshTheme()
        end
        pending = true
        QueueApply()
        Dock.Options:Refresh(settings)
        return true
    end
    settings.partyCompassEnabled = enabled
    Dock.PartyCompass:RefreshTheme()
    Dock.Options:Refresh(settings)
    return true
end

function Dock:AdjustChatGeometry(key, step)
    if not CanAdjust() or not Dock.Chat:CanAdjustGeometry(key) then return false end
    for _, field in ipairs(Dock.Chat.GeometryFields) do
        if field.key == key then
            local current = Dock.Chat:GetGeometryValue(key)
            local value = math.max(field.minimum, math.min(field.maximum, current + step))
            if value ~= current then return ApplySettings(settings.chatGeometry, { [key] = value }) end
            return true
        end
    end
    return false
end

function Dock:ResetChatGeometry()
    if not CanAdjust() then return false end
    return ApplySettings(settings, { chatGeometry = Dock.CopyPreferences(defaultLayout.chatGeometry) })
end

function Dock:SetTrackerAtScreenEdge(atEdge)
    if type(atEdge) ~= "boolean" or not CanAdjust() then return false end
    return ApplySettings(settings, { trackerAtScreenEdge = atEdge })
end

function Dock:AdjustTrackerPosition(axis, delta)
    if (axis ~= "x" and axis ~= "y") or type(delta) ~= "number" or delta ~= delta or not CanAdjust() then
        return false
    end
    local bounds = currentLayout.trackerOffsets[axis]
    local value = BoundedInteger(bounds.current + delta, bounds.current, bounds.minimum, bounds.maximum)
    local field = axis == "x" and "trackerXOffset" or "trackerYOffset"
    return ApplySettings(settings, { [field] = value })
end

function Dock:ResetTrackerPosition()
    if not CanAdjust() then return false end
    return ApplySettings(settings, { trackerXOffset = defaultLayout.trackerXOffset,
        trackerYOffset = defaultLayout.trackerYOffset })
end

function Dock:SetCenterRows(mode, duringCombat)
    local valid = mode == "both" or mode == "top" or mode == "bottom" or (duringCombat and mode == "normal")
    if not valid or not CanAdjust() then return false end
    if duringCombat then return ApplySettings(settings, { combatCenterRows = mode }) end
    if settings.centerRows == mode then return true end
    local remembered = {}
    for _, rows in ipairs({ "top", "bottom", "both" }) do
        local value = type(settings.hoverByRowLayout) == "table" and settings.hoverByRowLayout[rows]
        if value == "off" or value == "top" or value == "bottom" or value == "both" then remembered[rows] = value end
    end
    remembered[settings.centerRows] = settings.centerHoverRows
    return ApplySettings(settings, { centerRows = mode, centerHoverRows = remembered[mode] or settings.centerHoverRows,
        hoverByRowLayout = remembered })
end

function Dock:SetCenterHoverRows(mode)
    if (mode ~= "off" and mode ~= "top" and mode ~= "bottom" and mode ~= "both") or not CanAdjust() then return false end
    return ApplySettings(settings, { centerHoverRows = mode })
end

function Dock:AdjustCenterHoverTiming(field, step)
    if not CanAdjust() then return false end
    Dock.CombatRows:AdjustHoverTiming(field, step)
    Dock.Options:Refresh(settings)
    return true
end

function Dock:SetCenterBattleOnEnemy(enabled)
    if type(enabled) ~= "boolean" or not CanAdjust() then return false end
    return ApplySettings(settings, { centerBattleOnEnemy = enabled })
end

function Dock:SetSituationalBarEnabled(role, enabled)
    if (role ~= "offense" and role ~= "healing") or type(enabled) ~= "boolean" or not CanAdjust() then return false end
    if Dock.Layout.RoleEnabled(settings, role) == enabled then return true end
    if enabled then
        local ready, reason = ValidateFloatingBar(role)
        if not ready then Print(reason) return false end
    end
    local changes = { [role == "offense" and "offenseBarEnabled" or "healingBarEnabled"] = enabled }
    if settings.floatingDisplay == "rules" or (not enabled and settings.floatingDisplay == role) then
        changes.floatingDisplay = "targets"
    end
    return ApplySettings(settings, changes)
end

function Dock:SetFloatingCombat(mode)
    if not settings or not CanAdjust() then return false end
    if mode ~= "none" and mode ~= "offense" and mode ~= "healing" and mode ~= "last" then return false end
    return ApplySettings(settings.floatingCombat, {
        offense = mode == "offense" or mode == "last",
        healing = mode == "healing" or mode == "last",
    })
end

function Dock:SetFloatingSource(role, bar)
    if (role ~= "offense" and role ~= "healing") or not IsAssignableBar(bar) or not CanAdjust() then return false end
    local owner = Dock.Layout.GetBarOwner(settings, bar)
    if owner and owner ~= role then
        Print("Action Bar " .. bar .. " is already assigned. Choose a free WoW action bar.")
        return false
    end
    local ready, reason = self:GetActionBarAvailability(bar)
    if not ready then Print(reason) return false end
    return ApplySettings(settings.floatingSources, { [role] = bar })
end

function Dock:SetFloatingTarget(target, role)
    if not floatingTargetDefaults[target] or not floatingRoles[role]
        or not settings or not CanAdjust() or (role ~= "none" and not Dock.Layout.RoleEnabled(settings, role)) then return false end
    return ApplySettings(settings.floatingTargets, { [target] = role })
end

function Dock:SetFloatingActivation(mode)
    if not activations[mode] or not settings or not CanAdjust() then return false end
    return ApplySettings(settings, { floatingActivation = mode })
end

function Dock:SetFloatingDisplay(display)
    if not floatingDisplays[display] or not settings or not CanAdjust() then return false end
    if display == "rules" and settings.offenseBarEnabled == settings.healingBarEnabled then return false end
    if (display == "offense" or display == "healing") and not Dock.Layout.RoleEnabled(settings, display) then return false end
    return ApplySettings(settings, { floatingDisplay = display })
end

local function CanChangeCombatValue(delta)
    return type(delta) == "number" and delta == delta and CanAdjust()
end

function Dock:AdjustOffset(delta, axis, kind)
    axis = axis or "y"
    local field = combatOffsetFields[axis]
    if not field or not CanChangeCombatValue(delta) then return end
    local profile = FloatingProfile(kind)
    if not profile then return end
    local layout = ComputeLayout()
    local offsets = layout and layout[kind == "healing" and "healingOffsets" or "combatOffsets"]
    local bounds = offsets and offsets[axis]
    if not bounds then return end
    local value = BoundedInteger(bounds.current + delta, bounds.current, bounds.minimum, bounds.maximum)
    return ApplySettings(profile, { [field] = value })
end

function Dock:AdjustCombatGrid(field, delta, kind)
    local key = combatShapeFields[field]
    if not key or not CanChangeCombatValue(delta) then return end
    local profile = FloatingProfile(kind)
    if not profile then return end
    local shape = { combatCount = profile.combatCount, combatRows = profile.combatRows,
        combatColumns = profile.combatColumns }
    shape[key] = profile[key] + delta
    local count, rows, columns = Dock.Layout.GetCombatShape(shape, field)
    local extra = Dock.Layout.GetCombatExtension(profile)
    return ApplySettings(profile, { combatCount = count, combatRows = rows, combatColumns = columns,
        combatExtraCount = math.min(extra, maxFloatingButtons - count) }, count > profile.combatCount)
end

function Dock:AdjustCombatExtension(delta, kind)
    if not CanChangeCombatValue(delta) then return false end
    local profile = FloatingProfile(kind)
    if not profile then return false end
    local count = Dock.Layout.GetCombatExtension(profile)
    local nextCount = BoundedInteger(count + delta, count, 0, maxFloatingButtons - profile.combatCount)
    return ApplySettings(profile, { combatExtraCount = nextCount }, nextCount > count)
end

function Dock:SetCombatExtensionEdge(edge, kind)
    if not extensionEdges[edge] or not CanAdjust() then return false end
    local profile = FloatingProfile(kind)
    if not profile then return false end
    return ApplySettings(profile, { combatExtraEdge = edge })
end

function Dock:AdjustCombatSize(delta, kind)
    if not CanChangeCombatValue(delta) then return end
    local profile = FloatingProfile(kind)
    if profile then return ApplySettings(profile, { combatSize = ClampDockedValue("size", profile.combatSize + delta) }) end
end

function Dock:ToggleCombatEmpty(kind)
    if not CanAdjust() then return end
    local profile = FloatingProfile(kind)
    local source = Dock.Layout.GetFloatingSource(settings, kind == "healing" and "healing" or "offense")
    if profile and Dock.Bars:SetHideEmpty(source, not profile.combatHideEmpty) then
        profile.combatHideEmpty = not profile.combatHideEmpty
        Dock.Options:Refresh(settings)
        return true
    end
end

function Dock:AdjustCombatGap(axis, index, delta, kind)
    local field = combatGapFields[axis]
    if not field or not CanAdjust() then return end
    if delta ~= "auto" and (type(delta) ~= "number" or delta ~= delta) then return end
    local profile = FloatingProfile(kind)
    if not profile then return end
    local rows, columns = Dock.Layout.GetCombatGapAxes(profile)
    local limit = axis == "row" and rows or columns
    if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index >= limit then return end
    local gaps = {}
    for boundary, value in pairs(profile[field]) do gaps[boundary] = value end
    if delta == "auto" then
        gaps[index] = nil
        return ApplySettings(profile, { [field] = gaps })
    end
    local current = gaps[index]
    if current == nil then
        local layout = ComputeLayout()
        if not layout then return end
        current = layout.gap
    end
    local value = BoundedInteger(current + delta, current, 0, maxCombatGap)
    if value == current then return end
    gaps[index] = value
    return ApplySettings(profile, { [field] = gaps })
end

function Dock:ResetCombatButtonOffset(index, kind)
    if not CanAdjust() then return end
    local profile = FloatingProfile(kind)
    if not profile or not profile.combatButtonOffsets[index] then return end
    local offsets = Dock.CopyPreferences(profile.combatButtonOffsets)
    offsets[index] = nil
    return ApplySettings(profile, { combatButtonOffsets = offsets })
end

function Dock:AdjustCombatButton(index, axis, delta, kind)
    if not combatOffsetFields[axis] or not CanChangeCombatValue(delta) then return end
    local profile = FloatingProfile(kind)
    if not profile or type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > CombatButtonCount(profile) then return end
    local offsets = {}
    for button, value in pairs(profile.combatButtonOffsets) do offsets[button] = value end
    local old = offsets[index] or { x = 0, y = 0 }
    local value = BoundedInteger(old[axis] + delta, old[axis], -maxButtonNudge, maxButtonNudge)
    if value == old[axis] then return end
    local offset = { x = old.x, y = old.y }
    offset[axis] = value
    if offset.x ~= 0 or offset.y ~= 0 then offsets[index] = offset else offsets[index] = nil end
    return ApplySettings(profile, { combatButtonOffsets = offsets })
end

function Dock:ToggleCombatBackground(kind)
    if not CanAdjust() then return end
    local profile = FloatingProfile(kind)
    if profile then return ApplySettings(profile, { combatBackground = not profile.combatBackground }) end
end

local events = CreateFrame("Frame")
local function FinishEditMode()
    events:SetScript("OnUpdate", nil)
    editMode = false
    Dock.EditModePreview:Hide()
    if Dock.FlagCarriers then Dock.FlagCarriers:ResumePending() end
    QueueApply()
end

for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT",
    "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_REGEN_ENABLED",
}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(self, event, loadedAddon)
    if event == "ADDON_LOADED" then
        if loadedAddon==addonName then
            self:UnregisterEvent("ADDON_LOADED")
            Dock.Fonts.PrepareWorldFonts(ForeverDockDB)
        end
        return
    end
    if event=="PLAYER_LOGIN" then Dock.Fonts.CancelBlockedTestPreparation() end
    if event == "PLAYER_LOGIN" then
        InitSettings()
        Dock.Fonts.Start(settings)
        if EventRegistry and EventRegistry.RegisterCallback then
            EventRegistry:RegisterCallback("EditMode.Enter", function()
                editMode = true
                -- A native reset error can abort before Blizzard sends EditMode.Exit.
                if EditModeManagerFrame then
                    self:SetScript("OnUpdate", function()
                        local manager = EditModeManagerFrame
                        if not manager:IsShown() and not manager.editModeActive
                            and not (manager.IsEditModeLocked and manager:IsEditModeLocked()) then
                            FinishEditMode()
                        end
                    end)
                end
                if active and applied then
                    if not InCombatLockdown() then
                        local shown, issue = pcall(Dock.EditModePreview.Show, Dock.EditModePreview, currentLayout, settings)
                        Restore()
                        if not shown then
                            Dock.EditModePreview:Hide()
                            Print("The Edit Mode preview could not be drawn. " .. tostring(issue))
                        end
                    end
                    pending = true
                end
            end, Dock)
            EventRegistry:RegisterCallback("EditMode.Exit", FinishEditMode, Dock)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if not enteredWorld then
            enteredWorld, active = true, true
            QueueApply()
        end
    elseif event == "PLAYER_LOGOUT" then
        if active and applied and not InCombatLockdown() then
            active, pending = false, false
            Restore()
        end
    elseif active then
        if event == "PLAYER_REGEN_ENABLED" then
            if pending or supportIssue then QueueApply()
            elseif applied and not InEditMode() then Dock.Bars:RefreshVisibility() end
        elseif InCombatLockdown() or InEditMode() then
            pending = true
        elseif Dock.UpdateCanvas() then
            QueueApply()
        end
    end
end)

SLASH_FOREVERDOCK1 = "/fd"
SlashCmdList.FOREVERDOCK = function(message)
    InitSettings()
    local command, argument = (message or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if command == "" then command = applied and "options" or "on" end
    if command == "options" then
        if CanAdjust() and currentLayout then Dock.Options:Toggle(currentLayout.options, settings) end
    elseif command == "on" then
        if applied then Print("Dock already active.") return end
        if not active and (InCombatLockdown() or InEditMode()) then
            Print("Leave combat and close Edit Mode before turning the dock on.")
            return
        end
        active = true
        if Apply() then Print("Dock active. Use /fdo to turn it off for this session.") end
    elseif command == "off" then
        if not active then return end
        if applied and (InCombatLockdown() or InEditMode()) then
            Print("Leave combat and close Edit Mode before restoring the bars.")
            return
        end
        active, pending = false, false
        if applied then Restore() end
        Print("Dock off for this session. Disable ForeverDock in AddOns to keep it off after reload.")
    elseif command == "gap" then
        local row, amount = argument:match("^(%a+)%s+(.+)$")
        local gap = tonumber(amount or argument)
        if (row and row ~= "upper" and row ~= "lower") or not gap or gap ~= gap or gap < 0 or gap > 2 then
            Print(("Upper center gap %g slots, lower %g slots. Use /fd gap upper 0 to 2 or /fd gap lower 0 to 2.")
                :format(settings.upperCenterGap, settings.centerGap))
            return
        end
        if Dock:SetCenterGap(gap, row) then Print(("%s center gap set to %g slots.")
            :format(row == "upper" and "Upper" or "Lower", gap)) end
    elseif command == "reset" then
        if InCombatLockdown() or InEditMode() then return end
        settings.combatCount, settings.combatRows, settings.combatColumns = nativeButtonCount, 2, 6
        settings.combatExtraCount, settings.combatExtraEdge = 0, "right"
        settings.combatSize, settings.combatHideEmpty = Dock.Layout.GetCombatSize(), false
        settings.combatOffset, settings.combatXOffset = 0, 0
        settings.combatRowGaps, settings.combatColumnGaps, settings.combatButtonOffsets = {}, {}, {}
        Dock.Appearance:ResetCombatVisibility()
        settings.combatBackground = false
        if active then Apply() end
        Print("Offensive bar settings reset.")
    elseif command == "auracheck" then
        Dock.SituationalFrames:DiagnoseAuras(Print)
    elseif command == "fontcheck" then
        Dock.Fonts.Diagnose(Print, settings)
    elseif command == "partycheck" then
        Dock.PartyCompass:Diagnose(Print)
    elseif command == "status" then
        local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
        Print((version and ("Version " .. version .. ". ") or "") .. (applied and "Active." or "Inactive.") .. (lastError and (" Last error: " .. lastError) or ""))
    else
        Print((applied and "Active." or "Inactive.") .. " /fd on, off, options, gap, reset or status.")
    end
end

SLASH_FOREVERDOCKOFF1 = "/fdo"
SlashCmdList.FOREVERDOCKOFF = function() SlashCmdList.FOREVERDOCK("off") end
