# ForeverDock

ForeverDock gives the action bars, chat, minimap and objective tracker in WoW: Forever a unified, customisable layout. A party tracker shows each member’s direction and distance, and a quest module keeps your current objective on the dock.

**2.0.111 is an early build.** In-game testing so far has been on Paladin only.

**Installation:** Copy the [ForeverDock folder](ForeverDock) into `World of Warcraft/_forever_/Interface/AddOns/` so that `ForeverDock.toc` sits directly inside `AddOns/ForeverDock/`. Open Quick setup in game with `/fd`.

## Player HUD

Health, class resource and XP share the center dock with your action bars and shortcuts to bags, mounts and menus. Choose one or two action rows, then choose which rows appear in battle.

[![Full dock with both action rows visible](docs/images/player-hud.jpg)](docs/images/player-hud.jpg)

## Immersive setup

For a more immersive view of the world, hide one or both action rows until you hover over the XP strip. Set panel opacity and adjust how quickly the dock appears or tucks away. Your portrait, health and resource bars stay in reach.

[![Immersive setup with both action rows hidden](docs/images/immersive-setup.jpg)](docs/images/immersive-setup.jpg)

## Situational action bars

Set the Offensive and Support bars to appear when you target an enemy or ally, or when you enter combat. Place each bar on screen, set the icon size, adjust the spacing between individual slots and extend the layout beyond 12 buttons.

[![Offensive bar above the regular dock with an enemy selected](docs/images/situational-action-bars.jpg)](docs/images/situational-action-bars.jpg)

## Compact chat and quest tracker module

**Compact chat** shows unread counts by tab. Selected messages can appear briefly in a rolling Chat feed. Choose Chat feed as your default to keep messages from your chosen sources together on screen. Press Enter from either mode to open Full chat with WoW’s tabs, chat history and a place to type.

**Quest tracker module** shows your current quest and objectives, plus gold, free bag slots, hearthstone cooldown and equipment durability. Its buttons open the tracker and quest log.

[![Compact chat and the quest tracker module in the same dock theme](docs/images/chat-and-quest-module.png)](docs/images/chat-and-quest-module.png)

Apply the ForeverDock theme to WoW’s built-in objective tracker and adjust its size, text and opacity. The dock’s Tracker button also supports Questie, Kaliel’s Tracker and Polestar’s guide window. For an unlisted tracker, enter its slash command in settings. Polestar and custom commands work outside combat.

## Party tracker

Class-coloured arrows beside your portrait show the direction and distance to each party member.

[![Party tracker at Eastwall](docs/images/party-tracker.jpg)](docs/images/party-tracker.jpg)

The close-up shows the arrows, names and distances on either side of the portrait.

[![Close-up of the party members’ directional arrows and distances](docs/images/party-tracker-detail.png)](docs/images/party-tracker-detail.png)

## Minimap add-on shortcuts

Right-click the ForeverDock minimap to open your add-on shortcuts. The menu brings together WoW’s add-on menu entries and supported minimap buttons, so you can select an add-on such as Questie or Baganator from one place.

[![The ForeverDock minimap in Astranaar with the add-on shortcuts menu open below it](docs/images/minimap-addons.png)](docs/images/minimap-addons.png)

## Quick setup

Type `/fd` to choose components, assign action bars and save named profiles. Select **Upgrade spell ranks** to replace lower-rank spells on your bars with the highest ranks you’ve learned. Each change is listed in chat. You can also resize the minimap and damage meter and use themed tooltips.

[![Quick setup and the situational action bar editor](docs/images/quick-setup.png)](docs/images/quick-setup.png)

## Six dock themes

Choose your theme in Quick setup.

[![All six center dock themes, one per row](docs/images/six-themes.jpg)](docs/images/six-themes.jpg)

## License

Original ForeverDock material uses the BSD 3-Clause license. The bundled libraries retain their own terms. [License and library credits](ForeverDock/LICENSE.txt)
