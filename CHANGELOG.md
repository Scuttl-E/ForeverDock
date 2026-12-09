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
