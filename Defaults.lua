local _, Dock = ...

-- Store actual geometry. The options show positional differences from this preset.
local layout = {
    centerGap = 0.75,
    upperCenterGap = 0.5,
    centerRows = "both",
    centerHoverRows = "off",
    immersiveMode = false,
    immersiveWakeChat = true,
    immersiveKeepMinimap = false,
    immersiveHideBuffs = false,
    immersiveHideDebuffs = false,
    immersiveKeepSituational = true,
    immersiveFollowCenterTarget = true,
    immersivePauseInCombat = true,
    combatCenterRows = "normal",
    centerBattleOnEnemy = true,
    centerHoverTiming = { reveal = 0, hold = 0.5, tuck = 0.25 },

    offenseBarEnabled = false,
    healingBarEnabled = false,
    floatingDisplay = "targets",
    combatXOffset = -24,
    combatOffset = 8,
    healingBar = { combatXOffset = 0, combatOffset = 2 },

    trackerAtScreenEdge = true,
    trackerXOffset = 8,
    trackerYOffset = 0,
    objectiveAppearance = { width = 90, right = 1 },
    minimapLayout = { size = 250, right = 4, top = 5, height = 26, width = 100, gap = 3, offset = 0, below = false },
    chatHeight = 250,
    chatGeometry = { bottom = 8, inputHeight = 4 },
    optionsPosition = { x = 49.40654373168945, y = 181.5111083984375 },
}

Dock.Defaults = { Layout = layout }

function Dock.Defaults.New()
    local settings = Dock.CopyPreferences(layout)
    -- Only new profiles and explicit resets get linked frames.
    settings.situationalPlayerVisibility = "either"
    settings.situationalEnemyVisibility = "offense"
    settings.situationalFriendlyVisibility = "healing"
    Dock.FrameExtras:Defaults(settings)
    settings.theme = Dock.Theme.Default
    settings.appearance = { center = { base = 100, rules = {} } }
    for _, group in ipairs(Dock.Appearance.Groups) do
        settings.appearance[group.key] = { base = 100, rules = {} }
    end
    local chat = settings.appearance.chat
    chat.idleMode = "compact"
    chat.rules[1] = { condition = "messages", opacity = 100 }
    return settings
end
