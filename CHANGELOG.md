## 0.5.0 Beta 25

- **Class abilities and cooldown artwork:** Refined Classic and Modern cooldown graphics across action bars, class abilities, forms and auras for better visibility. Reduced sweep opacity on Essential, Utility and Tracked Buff icons, making active abilities such as Paladin seals easier to identify without losing countdowns, stacks or charge indicators. Native-style cooldowns remain unchanged.
- **Nameplates:** Added optional permanent NPC service icons for flight masters, vendors, trainers and more. Buffs and debuffs have independent horizontal and vertical positioning. Refined boss classification icons and level presentation, improved styling consistency and performance when nameplates appear, update or are reused in combat, and corrected combat-entry level and conditional health-bar visibility. Added automatic friendly-player names-only mode for dungeons and raids, restoring normal preferences outside instances. Your selected nameplate font also carries over to supported native nameplates in dungeons and raids, with protected size and effects remaining under WoW's control.
- **Expanded party and raid functionality:** Your tracked class buffs now appear on raid-style five-player party frames as well as raid frames. Buff indicators remain above resource bars, with improved refresh after roster changes, death and zoning.
- **Party tracker:** Improved tracking across dungeon and world boundaries, avoiding misleading distance and direction readings when players cannot reliably be tracked.
- **General refinements:** Improved restoration of native settings and appearance, removed unused artwork and cleaned up redundant interface code while retaining existing profiles and preferences.

## 0.5.0 Beta 24

- **Expanded class support and native functionality:** A comprehensive review of class-specific controls, preserving access to native abilities, stances, forms, pets, summons and special action bars. Added Druid mana while shapeshifted, Hunter pet happiness and information, docked Shaman totems with native dismissal, Rogue/Druid combo points, and supported encounter resource bars and counters.
- **New artwork and enhanced unit frames:** Distinctive Classic and Modern artwork for elite, rare, rare elite and boss targets, threat-coloured portrait rims, cast bars and integrated quest, raid, PvP and group indicators. Customisable miniature target-of-target frames inherit the parent style or use independent settings. Improved preview controls and native targeting, right-click menus and tooltips.
- **New nameplate system:** Independently customise friendly players, friendly NPCs, enemy players and enemy NPCs with Native, Classic or Modern styles. Adjust health-bar visibility, colours, opacity, name and level placement, dimensions, aura positioning and indicators. A live-updating preview allows you to design and compare styles without a target.
- **Health and resource feedback:** Added incoming healing, damage absorbs, heal absorbs and temporary maximum-health changes to supported player, target and companion frames. Independently customise centre-dock health and power text.
- **Unified visual styling:** New Native, Classic and Modern designs for action bars, cooldowns, swing timers, class abilities and buff/debuff icons. Apply a consistent style across the interface or customise groups separately, with matching hover effects.
- **Fonts and text effects:** Added Overpass Bold, expanded font, size, outline, shadow and Slug rendering choices where supported, with a clearer distinction between ForeverDock components and original WoW UI text.
- **Redesigned options and layout editing:** A cleaner interface with dedicated component pages, improved previews, consistent controls, retained navigation and scroll position, a minimisable layout inspector and more intuitive positioning.
- **Expanded damage meter:** All ten supported native metrics, including DPS, HPS, Avoidable Damage Taken, Enemy Damage Taken and Deaths. Improved metric selection and formatting, access to native death recaps where available, and an option to restore WoW's original meter.
- **Compatibility and quality-of-life improvements:** Improved bag and micro-menu access, Quick Keybind mode, native frame ownership and restoration, restricted combat-data handling and tooltip behaviour. Numerous interface fixes while retaining existing profiles and customization choices.

## 0.5.0 Beta 23

- **Universal mount button** replaces the Warhorse shortcut. Left-click or use your existing keybinding to summon your mount. Right-click to choose from your character's collected mounts and learned class mounts. The tooltip shows the current mount and how to open the menu.
- **Automatic selection** prefers Charger over Warhorse and Dreadsteed over Felsteed once learned. You can also pin a specific mount for each character.
- **New mount artwork** adds six fantasy icons that match your dock theme. The original horse icon remains for Warhorse.

## 0.5.0 Beta 22

- **Unit frame names** can now use WoW class colours, with independent options to tint the player name and show the full class name in its own class colour. Level and class appear alongside the name (for example, Ethric 60 (Paladin)), with a slightly smaller level/class label. The new Larger name switch increases only the name text size. Upright name layouts keep the level in the letter column and show the class in the caption. NPCs and restricted unit data retain safe fallback text.
- **Buffs and debuffs** now have independent limits for Player, Friendly and Enemy frames in both orientations, replacing the previous six-of-each cap. Defaults are 24 buffs and 12 debuffs; each limit can be adjusted from 1 to 40. Choose Auto or a fixed number of icons per row/column, adjust icon spacing, or reverse the direction. Additional rows or columns grow away from the frame. WoW continues to handle live aura sorting, durations and supported tooltips.
- **Aura previews** show the full configured buff and debuff counts, including wrapping, spacing, growth direction and duration swipes. Player and Friendly show the buff group first; Enemy shows the debuff group first, matching the live group layout. Appearance settings are retained separately for horizontal and vertical frames and supported by the existing copy and reset controls.
- **Situational layout editing** separates Live preview (an on/off switch for paired unit frame appearance) from Edit layout (the positioning workspace). Role and component selection stay in a fixed header above the scrolling controls. Edit layout is also available from Cooldowns & timers and automatically opens the relevant movable settings panel. Switch Offensive/Support, hide or show settings, click another component to edit it, or move and scale the whole layout. Done returns to your previous component, expanded sections, scroll position and preview.
- **Combat logging** adds a small quill beside the dock's Options shortcut when WoW's Advanced Combat Logging setting is enabled. Click to start or stop native local combat logging; a red dot indicates recording and the tooltip reports its status. The shortcut does not enable Advanced Combat Logging or upload logs.
- **Damage meter history** removes the 12-fight display limit. The scrollable history menu lists every readable combat session WoW still has available, in native order, alongside Current and Overall. No change to WoW's recording, retention or reset behaviour.

## 0.5.0 Beta 21

- **Situational layouts & unit frames** have been reorganised into a clearer editor for Offensive and Support. Configure the action bar, layout position and scale, paired unit frames and loot placement separately. Preview and arrange the whole layout or edit an individual unit frame while seeing its counterpart. The Player frame is shared across both layouts; Enemy and Friendly targets retain their own settings.
- **Unit frame appearance** now has Classic and Modern styles with independently adjustable components instead of fixed appearance presets. Customise the portrait, name placement (including Nameplate and two-row layouts), health and resource values, alignment, text outlines and aura icons. Current health and percentage can be shown together. Copy appearance between compatible frames, with an undo option, without copying their position or visibility.
- **Vertical unit frames** have their own saved settings and positioning, independent of horizontal frames. Choose a compact vertical health bar, portrait placement, attached or separate power display, upright name text and left or right aura stacks. Restricted unit names use WoW's supported text display when individual letters cannot be read.
- **Conditional unit frame visibility** can show a frame only below a chosen health percentage, on a harmful debuff, or when either or both conditions apply. Add an independent low-health pulse warning. If WoW restricts debuff data, combined conditions fall back to the health threshold; debuff-only visibility remains visible.
- **Unit frame interaction** adds WoW's native right-click unit menus on custom health bars outside combat where the game permits them. Aura tooltips remain available when the frame is safely interactive. Fixed text outline switching and independent name/health alignment in Nameplate layouts.
- **Profiles** now offer five named save slots, local last-saved dates and an Active or Unsaved changes indicator. All profiles and Load, Save and Rename actions are visible directly; redundant Load and Save actions are disabled when the saved setup already matches. Previous saved profiles and recovery remain available.
- **Adjustment ranges** are wider across action bars, timers, dock spacing, chat padding, minimap, compass, party tracker, objective tracker, damage meter and loot placement. ForeverDock swing bars can shrink to 10% or grow to 400% of their normal width; native-style bars retain safe minimum sizes.
- **Battleground flag carriers** can be moved horizontally to the left without changing their native appearance or behaviour. The offset is saved with your profile.
- **Layout and compatibility** improvements account for vertical unit-frame and timer sizes when arranging linked elements and loot. New or explicitly reset profiles link Player, Enemy and Friendly frames to the appropriate layouts; existing visibility choices are retained.

## 0.5.0 Beta 20

- **Appearance & fonts** adds a choice of Cabin Extended (the new default, with Greek and Cyrillic support), Cabin, Noto Sans, Roboto or the game's original font. Set a primary face and independently override the dock, actions, unit frames, chat, tracker, meter, party display, tooltips and menus.
- **Font controls** offer 85–115% scaling, outline and shadow settings, optional LibSharedMedia sharing, and separate controls for Blizzard interface text, nameplates, unit names, combat text, objectives, quests, tooltips, chat, action counts, zone text and books. Where supported, other addons keep control of their own fonts. The fixed Apply & reload button highlights unapplied changes, and Game font choices show their actual native face safely.
- **Party Tracker** can hide when distance readings are unavailable, without losing the party roster. The new Show my class buffs option adds personal buff indicators to Blizzard raid frames for supported classes; restricted aura data is omitted when the game does not expose it.
- **Situational unit frames** add Minimal (two rows), with a continuous health bar behind the name and a separate health-value row. Name and health alignment can be set independently in all modes; automatic alignment and font-aware height preserve legibility.
- **Unit frame previews** show the player and corresponding enemy or friendly target together using their own saved appearance and position. Only the selected frame can be edited in an individual preview; full layout editing remains unchanged.
- **Chat** keeps short created tabs at their label widths when all fit, instead of forcing an unnecessary overflow slot after a font change. Genuine overflow still uses the native scrolling and overflow controls.
- **Flight paths** now show a Drop me off button when flying, which requests the game's early landing and disables itself after the request.
- **Quest Tracker** opens Kerzo Classic Quest Log on the currently tracked quest on the first click, expanding its category before refreshing the selection. The log still toggles closed normally.

## 0.5.0 Beta 19

- **Damage meter** fixes a Lua error when switching between Damage Done, Damage Taken and other views while WoW restricts combat data. Column spacing stays the same.
- **Short values** now uses WoW’s formatter for restricted combat totals so long numbers fit the meter. The editor also explains why percentages may be hidden.
- **Enemy and quest tooltips** now stay clear of the action bars when party progress adds extra lines. Tooltips that can’t wrap shrink to fit the available space and return to normal size when the extra information disappears.

## 0.5.0 Beta 18

- **Damage meter** now offers a choice of WoW original or ForeverDock. The custom view replaces the native window while Blizzard continues to record combat data. Keep WoW’s damage meter enabled.
- **Edit and move** opens a draggable sample meter with Compact, Standard and Detailed presets. Adjust width, maximum height, scale, row spacing, text sizes, colours and opacity. Fit rows lets the window grow with the list.
- **Meter header** lets you switch between damage, healing and other supported statistics, choose Current, Overall or a recent fight, and minimise the window.
- **Clearer rows** show DPS or HPS in brackets to one decimal place, followed by the total and optional percentage. Tighter, aligned columns leave more room for names. The meter checks for updates up to ten times per second in combat.
- **Spell breakdowns** are available after combat. Hover for a quick summary or click a player to pin a scrollable list. Percentages show each spell’s share of that player’s total. Click again to close or select another player to switch.
- **Meter settings** let you toggle ranks, class icons, DPS or HPS, percentages and short values. Reset data clears all sessions. Confirmation is on by default and can be switched off in the gear menu.
- **Edit Mode safety** removes the old sizing handoff that could trigger Lua errors. The custom editor uses sample data, and restricted combat details are omitted when WoW makes them unavailable.

## 0.5.0 Beta 17

- **Player compass** adds a themed dial with a gold needle that shows which way you are facing. It is click-through during play.
- **Immersive display** lets you choose Compass only, Minimap only, both or neither. New setups default to Compass only. If you previously kept the minimap visible, it stays visible on its own unless you choose both.
- **Compass placement** starts over the hidden minimap or beside a visible map. Enable the compass in normal mode separately and drag it to a different position in each mode.
- **Compass controls** let you adjust size and opacity, reset placement and choose whether the compass hides while you hover over the minimap.

## 0.5.0 Beta 16

- **Adaptive situational layouts** keep action bars, linked unit frames, cooldowns and swing timers together as the centre dock changes height in battle, on hover or in Immersive Mode.
- **Follow dock** is on by default for Offensive and Support. Turn it off separately for either layout to keep it at its current height.
- **Vertical position** lets each player, enemy or friendly frame and each managed timer follow its layout, follow the centre dock directly or stay fixed on screen.
- **Edit layout** now previews the centre dock in four states (Current, One row, Two rows and Tucked). Trying a different state leaves your saved dock visibility settings unchanged.
- **Existing layouts** retain their battle positioning. Resizing a layout no longer multiplies the distance it moves when the dock changes height. Linked elements move together near screen edges where space allows.
- **Combat transitions** use secure anchors to move managed timers with the dock while WoW continues to handle live cooldowns and swing timing.
- **Player and pet portraits** now open WoW’s native right-click menus directly, addressing a Lua warning when hovering over Target Marker.

## 0.5.0 Beta 15

- **Chat copying** is available in Full and Expanded Chat. Right-click a message to preselect the message without the timestamp, channel, level or sender. Press Ctrl+C to copy.
- **Web and Discord links** highlight separately, even when they wrap across lines. Right-click a link to select just the URL. New cursor symbols show what you can copy.
- **Copy chat** opens a read-only window where you can select text or filter to links only. Open it from the Full Chat menu, right-click a chat tab, or use Copy in Expanded Chat.
- **Loot received and item upgrade alerts** follow your loot roll placement and scale. They stay clear of roll buttons as rolls close. The layout editor now shows a sample receipt alongside the rolls.
- **Unit frames** have separate Show buffs and Show debuffs switches for the player, enemy and friendly targets. Existing settings carry over to both switches.
- **Quest Tracker** shows free general bag slots on the left and free reagent bag slots on the right. Hover over the counts for a labelled breakdown.

## 0.5.0 Beta 14

- **Edit layout** hides the options window while you work. Click a unit frame, action bar, timer or loot roll to open its settings alongside the layout. Drag individual items or move and scale the whole group.
- **Swing timers** now use ForeverDock styling by default when positioned by the addon. Choose WoW styling per timer, adjust width and height independently of overall scale, and preview either style. WoW still handles timing.
- Adjust opacity separately for cooldowns, tracked buffs and swing timers. ForeverDock swing bars keep your chosen opacity and use red text for out-of-range targets. They can fall back to WoW styling and retry after a temporary restriction.
- **Unit frames** can follow a situational layout or appear independently. Keep WoW's player and target frames alongside them, or hide them. Choose a preset, copy a frame's appearance, mirror the portrait, adjust opacity, or simplify the frame to a health bar.
- Customise names, health and resource text. Place buffs and debuffs above or below each frame. Fixed a sizing issue that could leave live aura icons invisible.
- **Situational bars** can follow the centre dock's enemy activation setting or use their own. Separate controls explain what appears for friendly targets and during combat without a matching target.
- **Loot rolls** default to stacking above the tooltip area when situational bars are enabled. Choose another anchor or drag the sample stack to a custom position. Share placement or set it separately for Offensive and Support. Open rolls stay put when you switch targets.
- **Party tracker** can show your five-person subgroup in raids and battlegrounds, with optional dead and offline indicators. The Honour bar moves above the tracker. Distances and arrows depend on the data WoW provides.
- **Chat** now has optional short labels in Full Chat, off by default. Restricted messages keep their original formatting. Chat settings expand independently, with Chat mode open initially.
- Reorganised the options menu, made buttons and switches easier to distinguish, and added direct number entry and finer adjustment steps. You can now rename saved profiles.
- Immersive Mode fades panels in and out. Refined button outlines, hover effects and bar fills.
- Fixed a repeated Lua error when replying to whispers. Added safeguards for restricted chat, tooltip, pet, summon and timer data. Added `/fd partycheck` and `/fd auracheck` to help diagnose tracker and enemy aura issues.

## 0.5.0 Beta 13

- **Situational layouts** puts shared visibility settings above the Offensive, Support and Timers tabs. Preview each layout together, drag individual pieces or move the whole layout, and resize it as a group.
- Add optional player and target frames to your situational layouts. Friendly and enemy targets have distinct colours. Position and resize the frames, show buffs and debuffs in a simplified icon strip, and choose whether to keep WoW’s target frame alongside them.
- Position and resize cooldowns, tracked buffs and swing timers from the Timers tab. Link them to Offensive or Support, or use WoW’s visibility. Preview your configured cooldown icons or a sample swing bar. The preview accounts for the space WoW reserves around a single cooldown icon.
- Battleground Honour progress now appears above the dock’s health bar.
- Fixed a PvP cast-bar error when WoW hides the interrupter’s name, and removed hooks into Blizzard’s cooldown items that could interfere with aura updates on entering combat.
- ForeverDock now clears its preview and restores the dock when WoW closes Edit Mode without sending the usual exit event.

## 0.5.0 Beta 12

- Offensive and Support bars now each support six extra slots, for up to 18 buttons per bar. Existing extra slots keep their assigned actions.
- Adjust the gaps between every row and column in the situational bar grid, including extra slots.
- Turn off **Show macro names** in Quick Setup to hide macro labels on docked and situational action buttons.

## 0.5.0 Beta 11

- Fixed a source of repeated Lua errors in battlegrounds by letting WoW display chat messages directly. Chat Feed alerts and unread counts are preserved, and short channel labels now apply to the Chat Feed.

## 0.5.0 Beta 10

- Fixed a Lua error that could occur when WoW processed chat during dungeon fights. Loot alerts, channel notices and unread counts still work through the Chat Feed.

## 0.5.0 Beta 9

- Fixed missing minimap terrain in some cities by keeping the map at full opacity while ForeverDock controls it. Turning the component off restores WoW's original opacity settings.

## 0.5.0 Beta 8

- Fixed an empty gap in the dock when targeting a living enemy in Immersive Mode. With the new **Follow Center dock’s enemy-target rule** switch on, battle rows appear as configured. Switch it off to keep the dock tucked until hover or combat. New and reset setups trigger battle rows in combat or with a living enemy selected.
- **Keep situational action bars visible** lets Offensive and Support follow their usual targeting rules in Immersive Mode.
- **Pause Immersive Mode in combat** restores your usual combat layout and automatically resumes Immersive Mode when combat ends. All three new switches are on by default.
- The settings sidebar now starts with **Quick setup**, **Center dock**, and **Immersive Mode**.

## 0.5.0 Beta 7

- Added **Immersive Mode**. Click the mountain button beside your portrait to tuck away the action bars, damage meter, minimap, quest trackers and chat. Hover over the XP strip to reveal the docked action bars, or over a hidden panel’s usual spot to bring it back. Your upper player HUD stays visible.
- The **Immersive Mode** settings page lets you keep the minimap visible, control incoming Chat feed alerts and hide player buffs or debuffs until hover. Chat feed alerts are on by default and use your existing filters and timers. Buffs and debuffs stay visible by default. Minimap tracking markers hide and return with the map.
- Added **Quick Profiles**. Click the stacked-card button beside your portrait to load a saved profile directly from the dock.
- The two portrait shortcuts have embossed icons, themed buttons that meet the dock rail, and tooltips in the dock’s shared tooltip area. The Menu bars and Options gear also use the matching embossed finish across all six themes.
- Gave docked auras, stances, forms and totem controls a little more vertical room. Hunter and Warlock pet commands keep their separate space above mana.

## 0.5.0 Beta 6

- Right-click the quest title in the dock’s **Quest tracker module** to open quest actions for WoW’s default tracker or Questie. The menu opens upward from the title so it fits near the bottom of the screen.
- **Objective tracker → Quest right-click command** lets you run a custom add-on slash command instead. Use `{questID}` where the command expects the current quest ID, or leave the field blank to use the built-in menu.
- Left-click still opens the quest map, and Shift-click still links the quest in chat.

## 0.5.0 Beta 5

- Warlocks can see their summoned demon’s portrait and health. Hunters and Warlocks now see pet resources and buffs or debuffs on the movable pet frame.
- Shamans can see active totem icons and countdowns above the mana side of the dock.
- Pet frames and command bars stay clear of party markers. Turning Party tracker off frees that space. Turning it back on lifts overlapping pet controls above the markers and preserves your chosen offsets.
- Tooltips move above the Quest tracker module when the gap beside the centre dock is too narrow. They draw in front of the open objective tracker. Turning off the module frees room beside the dock.
- Docked action bar icon count, size and spacing are always visible in **Center dock** settings.

## 0.5.0 Beta 4

- Hunters can see their summoned pet’s portrait, name and health above the player health bar, both in and out of combat.
- Active hunter hawks appear on the upper corners of the player portrait, each with its own countdown.
- Hunter and warlock pet commands sit above the mana bar. Open **Pet controls** in `/fd` to move or resize the command bar. Hunters can adjust the pet health frame separately.
- Party tracker markers stay at the same height, with two on each side of the portrait. Joining or leaving a party keeps the pet controls in their chosen positions.

## 0.5.0 Beta 3

- Corrected the CurseForge package layout so `ForeverDock.toc` sits directly in the installed ForeverDock folder.

## 0.5.0 Beta 2

- New setups default to Compact chat with incoming messages enabled. The Offensive and Support action bars start disabled.

## 0.5.0 Beta 1

- The GitHub build adopted the 0.5.0 beta version number.

## 2.0.111

- Initial CurseForge beta with a themed player HUD, customisable action bars, Compact chat and Chat feed, minimap shortcuts, a quest tracker module, party tracking, six themes and saved profiles.
