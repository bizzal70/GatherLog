# GatherLog

Remembers where your characters find things, works out the best place to go for more, and guides you there. An addon for World of Warcraft: Forever (client 1.60.x).

Formerly called GatherTrail. It was renamed in 0.21.0 because another Forever addon called "Gather Trail" uses the same folder name and the same `/gt` command. Type `/glog` now.

## What it tracks

| | Recorded when you |
|---|---|
| **Ore** | mine a vein, fail to, or point at one |
| **Herbs** | pick one, fail to, or point at one |
| **Fishing pools** | point at a pool, or fish it after pointing at it |
| **Skinning spots** | skin a creature (filed under the leather it gave) |
| **Treasure chests** | open one, or point at one |
| **Rare creatures** | see one, kill and loot one, or the game marks one on the minimap |

Every character on your account adds to the same history, including characters that cannot gather: pointing at a vein with a character who has no Mining still records it, and so does walking up to one when the game highlights it for the interact key. Everything recorded is shared with all your characters (the game saves it when you log out or `/reload`).

## Using it

Click the pickaxe button on the minimap, or type `/glog` (or `/gatherlog`).

New here? **How to use**, at the top of the window (or `/glog how`), is one short page with the few things to know. It shows by itself the first time a new player opens the window.

The window opens on **Where should I go?**: the best place for this character right now, how many spots you know there, how to get there, and **Start** (Y on a controller). Under it is the best place for each other thing the character can gather, each with its own Start. It suggests only what the character has the skill for, and says when a place is dangerous. An arrow then shows the way to the next stop, the game's own map marker is placed on it, and the route is drawn on the world map with numbered stops.

To choose for yourself, press **All places**:

1. Pick a tab (Ore, Herbs, Fish, Skins, Chests, Rares) and, if you like, one or more types in the list. The lists open on your own profession's tab.
2. The right side ranks the zones you have records in. Hover a zone to see how its score was reached.
3. Press **Start route**. B, or **< Where should I go?** at the top, goes back to the first page.

## In the world

- **Nodes glow** when you're near enough for the game to show them to the addon: ore and herbs you can gather, chests, and the fishing bobber. **Change look** in the options sets the shape (sparkle, beam or marker), size, brightness and colors, with a set for color-blind players and a live preview. Far nodes don't glow: the game only shows addons the ones close to you.
- **A glowing sign for animals you can skin.** Walk up to a dead animal you can skin and a sign lights up beside your character: "Skin: Crag Boar", and what its skin is worth. The game marks the body itself with its button. It shows once the animal is looted, not in a fight, and only if your Skinning is high enough. (The game doesn't let addons put a glow on a dead creature.)
- **Unskinned animals on the minimap.** Each one you walked up to and didn't skin keeps a small mark for up to five minutes, so you can find your way back. Not inside dungeons, where the game gives addons no position.
- **The one in reach shows its name and price** right above it, with nothing to press: "Copper Vein", and under it "Copper Ore  96c each". What a node gives is learned the first time you gather one. The price is the auction house's from [AuctionMate](https://www.curseforge.com/wow/addons/auctionmate), [JunkMate](https://www.curseforge.com/wow/addons/junkmate) or Auctionator when one of them has a recent one, else what a vendor pays. If your skill is too low, it says that instead.

Both can be switched off in the options.

## Routes follow one kind

A route follows one kind of thing at a time: ore, or herbs, or chests, never a mix. `/glog route` (or the Route this zone key) picks the kind like this:

1. If the GatherLog window is open on All places, the tab it shows.
2. Otherwise your character's gathering profession: ore for a miner, herbs for a herbalist. A character with both gets ore.
3. Otherwise the tab the window was last on (Ore to begin with).

To follow another kind, name it: `/glog route herbs`, `/glog route ore`, `/glog route fish`, `/glog route skins`, `/glog route chests` or `/glog route rares`. In the window, pick its tab. A number after it keeps only places gathered at least that often: `/glog route herbs 2`.

A route carries on after a `/reload`, or when you log back in on the same character within half an hour, at the stop you had reached.

## The route panel

While a route runs, a panel shows an arrow to the next stop, how far it is, and big **Skip** and **Stop** buttons. With a controller it starts at the top of the screen, clear of your action buttons. Drag it wherever you like; it remembers. `/glog panel` hides it (the route keeps running on the maps) or shows it again, `/glog panel lock` stops it being dragged by accident, and `/glog panel reset` puts it back. The same switches are in the options.

With a controller, choose **Use panel** in GatherLog's window: the D-pad moves between Skip and Stop, A presses, and B gives your controller back. You can keep running meanwhile. Or set one button for it, see [Controller and key bindings](#controller-and-key-bindings).

The ranking weighs how many nodes a zone has and how often they have been there, how short a loop they make, how far away the zone is, whether it is above your level or hostile to your faction, and whether you have the skill for the nodes.

GatherLog starts empty. It has no built-in database; everything it knows, it learned from your own play.

## Finds

Each node you gather or find ("New node: Copper Vein in Elwynn Forest", "Peacebloom, visit 3") shows in a small banner near the top of the screen that fades after a few seconds, so chat stays clear. Drag the banner to move it. Untick "Show finds in a banner, not in chat" in the options (or `/glog banner`) to have them in chat instead; the quiet switch (`/glog quiet`) silences them altogether.

## Rare alert

When a living rare creature turns up (its marker on the minimap, its nameplate, or you mouse over or target it), a banner at the top of the screen names it, says how far away and which way it is when the game gives its position, and what GatherLog knows from before: when it was last seen and how often it was killed. A sound plays with it. Click the banner for a map pin on the rare; with a controller, press the button you set for **Use GatherLog with a controller** (the banner names it), or type `/glog pin`. Each rare is announced once every few minutes. Turn the banner or its sound off under RARE ALERT in the options, or with `/glog rares` and `/glog rares sound`.

## Map notes

Your own labeled spots on the world map and the minimap: "Rare spawns here", "Hidden cave entrance", "Buy ammo". Every character on your account sees every note, and its tooltip says which character made it and when.

- **Add one where you stand:** `/glog note Rare spawns here`, or the **Add a map note here** key (Key Bindings, AddOns, GatherLog), or **Add a note here** on the window's **Notes** page. Without text, a small box opens with "Note" filled in: type over it and press Enter to save, Escape to cancel. With a controller, press A on the box to type, Y to save and B to cancel.
- **Add one anywhere on the world map:** hold Alt and click the spot (on a zone's map, not a continent's).
- **See them:** cream square pins on the world map and the minimap. Untick **Map notes on the world map** or **Map notes on the minimap** in the options to hide them; **Hide pins** hides them with everything else.
- **Manage them:** the **Notes** button in the window (or `/glog notes`) lists them by zone, the zone you're in first, nearest first. Each has **Guide me** (the route panel's arrow points you there, across zones too, and stops when you arrive), **Change** (its text) and **Delete** (press twice; **Undo delete** or `/glog notes undo` brings the last one back). With a controller the D-pad moves up and down the list, B goes back.

## Getting between zones

As you play it also records flight masters (when you open a flight map), the places you walk from one zone into another, and transports such as boats. A route to another zone then comes with steps: go to this flight master, fly there, cross here.

## Options

The **Options** button in the window, or these commands:

| Command | What it does |
|---|---|
| `/glog` | Open the window |
| `/glog route` | Route through one kind of node in the zone you are in (see above) |
| `/glog route herbs` (or `ore`, `fish`, `skins`, `chests`, `rares`) | Route through that kind |
| `/glog skip`, `/glog stop` | Skip to the next stop, or stop the route |
| `/glog panel` | Hide or show the route panel; `/glog panel lock` and `/glog panel reset` lock it or put it back |
| `/glog reset` | Put every GatherLog window back in its starting place |
| `/glog quiet` | No chat line for every node you gather or find (errors still show), or have them back |
| `/glog banner` | Finds in a small banner (the default), or in chat |
| `/glog rares` | The banner when a rare turns up on or off (`/glog rares sound` for its sound) |
| `/glog pin` | A map pin on the last rare the banner showed (also a key binding, for a controller) |
| `/glog note Buy ammo` | A map note where you stand; `/glog note` alone opens a box to type it in (also a key binding) |
| `/glog notes` | Your map notes, by zone: guide to one, change it or delete it. `/glog notes undo` brings back the last one deleted |
| `/glog show ore` (or `herb`, `fish`, `skin`, `chest`, `rare`) | Show or hide one kind of pin |
| `/glog mine` | Show pins only for this character's professions (the default; chests and rares always show), or for everything |
| `/glog hide` | Hide every pin on both maps, or show them again (also the **Hide pins** button, right-click on the minimap button, or a key binding) |
| `/glog pins`, `/glog minimap` | Show or hide pins on the world map or minimap |
| `/glog beacon`, `/glog sound` | The in-world marker, and the sound on reaching a stop |
| `/glog detect` | Record nodes you point at on the minimap |
| `/glog zone`, `/glog stats`, `/glog travel` | What is known about this zone, your records, and travel |
| `/glog forget` | Forget the nearest record of the kind you are routing (or the window's tab). Type it twice within 10 seconds; `/glog forget herbs` picks the kind |
| `/glog undo` | Bring back the record you forgot last |
| `/glog debug` | Facts for a bug report, and messages about what the game reports |
| `/glog help` | The everyday commands |
| `/glog help all` | List every command |

Export and import are on the Options page. An export is plain text you can keep as a backup or give to a friend; importing never loses anything you already have.

The Options page also has **Forget the nearest ...** (press it twice; it goes back to normal after 4 seconds) with an **Undo** button beside it. GatherLog is also listed in the game's own options (Esc, Options, AddOns), with buttons that open it.

Every GatherLog window remembers where you put it and is scaled down to fit a small screen, such as a handheld's.

## What is and is not proven

Confirmed working in the game during the Forever beta:

- Mining, herbs, skinning and treasure chests, including failed attempts
- Pointing at nodes in the world and at tracking blips on the minimap
- Profession skill, zone crossings on foot, and zone levels learned from the creatures you meet
- The window, the Options page and the minimap pins
- The name and price above a node in reach
- The sparkle, beam and marker glows, and the page to choose them

Written and tested outside the game, but not yet seen working in it:

- Fishing pools and rare creatures
- Flight masters and transports
- The marker in the world on the next stop

If one of these does not work for you, `/glog debug` prints the facts needed for a bug report (version, game client, professions, zone, records) and then what the game reports. Please report problems at [github.com/bizzal70/GatherLog/issues](https://github.com/bizzal70/GatherLog/issues).

## Known limits

- **Some things are English only.** Fishing pools, chests and ore blips on the minimap are recognized by English words in their names; see [Other languages](#other-languages).
- **Routes are straight lines.** The addon knows where things are, not what is in the way.
- **Minimap blips are not read automatically.** The game does not tell addons where its tracking blips are, so you have to point at one for it to be recorded. Herbs are recognized by name (the classic herbs are built in; a herb new to Forever is learned the first time you pick it).
- **Combat.** The game restricts what addons may read during combat; a record that cannot be made is skipped.
- **Square minimaps** are not supported; pins assume a round one.
- **Map notes** are not part of Export and Import yet, and there is no way to drop one on the world map with a controller (only Alt-click with a mouse); add it where you stand instead.

## Your data

Everything is saved on your own computer, in the game's saved-settings folder, as `GatherLog.lua`. Nothing is sent anywhere.

## Controller and key bindings

With the game's controller menus on, a line under the window says what each button does right now, with pictures that match your controller (Xbox, PlayStation or Nintendo). This page uses the Xbox names: on a PlayStation controller A is Cross, B is Circle, X is Square and Y is Triangle, and on a Nintendo one A and B, and X and Y, are the other way around.

With a game controller, the **B** button closes the GatherLog window and its data dialog, like the X and Escape do. While a window is open, B closes it; once it is closed, B goes back to whatever you have it set to. When a fight starts, or while the loot window is open, B goes straight back to its usual job, even with a GatherLog window open. On the window's Notes page and on All places, B goes back a page first. Y presses the main button where one shows a Y: **Import**, **Save** in the map note box, and **Add a note here** on the Notes page.

**One button for all of it:** set **Use GatherLog with a controller**. It puts a map pin on the rare in the banner, goes into the route panel (press it again, or B, to leave), or opens GatherLog, whichever fits. The panel never takes your buttons unless you ask, and a fight or loot gives them back at once.

A window that is still open after a fight leaves your buttons alone until you've let go of them for a moment.

Key Bindings, AddOns, GatherLog also has: **Open GatherLog**, **Route this zone**, **Skip this spot**, **Stop the route**, **Hide or show all pins**, **Pin the last rare on the map** and **Add a map note here**. Put them on controller buttons or keys as you like.

With a controller, tooltips keep off the window: beside it where there is room. Where there isn't, the button hints say **X Details**; X shows the tooltip under or over the row you're on, and X again puts it away.

## Other languages

GatherLog works on game clients in any language for mining, herb gathering and skinning: what you gather is recorded as usual.

Fishing pools, treasure chests opened by hand, and ore dots on the minimap are recognized in English only. Herb dots on the minimap should be recognized in your language too (not yet checked in game), and any herb is learned once you pick it. For anything that is missed, `/glog add fish`, `/glog add chest` and the like record it by hand where you stand.

## Found a bug?

If something goes wrong, GatherLog notes the Lua error and says so in chat once. Type `/glog errors` to see what it noted, or `/glog errors copy` to open it ready to copy (Ctrl+C), then paste it into a comment on the addon's CurseForge page or an [issue on GitHub](https://github.com/bizzal70/GatherLog/issues). Read it first: it can name items or characters. `/glog errors clear` empties the log.

## More from this author

Other small addons for World of Warcraft: Forever, all free:

- **[Bizzal's Forever Toolkit](https://www.curseforge.com/wow/addons/bizzals-forever-toolkit)** installs all of these at once with the CurseForge app, and shows in one window which you have, what each adds to the others, and when one needs updating.
- **[MailMate Forever](https://www.curseforge.com/wow/addons/mailmate-forever)** gives you a clean mail window: take everything in a press, and send to your own characters in a press.
- **[BagMate](https://www.curseforge.com/wow/addons/bagmate)** gives you a clean bank window and clean bags: move things in a press, put materials in all at once, and see what each of your characters keeps. Gear your SecondOpinion plan wants gets its own group.
- **[MouseTip](https://www.curseforge.com/wow/addons/mousetip)** shows tooltips at your mouse cursor, or in a corner of the screen when you use a controller.
- **[JunkMate](https://www.curseforge.com/wow/addons/junkmate)** sells junk and repairs at vendors, makes room for loot when your bags are full, and tidies your bank.
- **[AltGlance](https://www.curseforge.com/wow/addons/altglance)** shows all your characters at a glance: level, gold, rested and where you left them, with a profession planner that says what to send to whom.
- **[SwiftQuest](https://www.curseforge.com/wow/addons/swiftquest)** accepts quests and hands them in as soon as you talk to the quest giver, without ever choosing a reward for you, and points out which reward is an upgrade.
- **[SessionRecap](https://www.curseforge.com/wow/addons/sessionrecap)** keeps a running tally of your play session: gold, experience per hour, quests, gathering and loot.
- **[MacroKit](https://www.curseforge.com/wow/addons/macrokit)** adds ready-made macros for your class and spec, for all nine classes, and never overwrites your own.
- **[ZoomPad](https://www.curseforge.com/wow/addons/zoompad)** puts big + and - buttons on screen that zoom the camera, made for handheld touchscreens like the Legion Go and Steam Deck.
- **[GamepadMacros](https://www.curseforge.com/wow/addons/gamepadmacros)** adds ready-made macros for controller players, on a PC or a handheld like the Legion Go or Steam Deck: heal yourself, use a quest item, eat and drink, save and wear gear, leave a group, emotes.
- **[FDR - Flight Data Recorder](https://www.curseforge.com/wow/addons/fdr-flight-data-recorder)** times every flight-master flight and counts your next one down to landing.
- **[AuctionMate](https://www.curseforge.com/wow/addons/auctionmate)** gives you a clean auction house window: what to price things at, shopping lists, and which of your auctions are undercut. With SecondOpinion, its Upgrades tab shows the gear for sale that your AI picked.
- **[TalentMate](https://www.curseforge.com/wow/addons/talentmate)** picks a leveling talent build for your class and the tree you want, from Forever community guides, and says which talent to take with each new point, and why.
- **[SecondOpinion](https://www.curseforge.com/wow/addons/secondopinion)** records your fights, shows what to fix first with the evidence, and writes a report your own AI (Claude, ChatGPT, any chat) can coach you from. Its plan picks your gear: first at the auction house with AuctionMate, and grouped first in your bags with BagMate.
- **[RangeShade](https://www.curseforge.com/wow/addons/rangeshade)** shades action buttons red when your target is out of range, and flashes them when they're ready again.
- **[CooldownMate](https://www.curseforge.com/wow/addons/cooldownmate)** shows only your abilities on cooldown, in one bar you can drag anywhere, with a countdown, and your missing buffs above it. It works with macros and in fights.

## Installing

Install it from [CurseForge](https://www.curseforge.com/wow/addons/gatherlog) with the CurseForge app, or by hand: copy this folder into `World of Warcraft\_forever_\Interface\AddOns\` as `GatherLog`, restart the game, and enable GatherLog on the character select screen.

## Developing

- `tools\Link-Addon.ps1` links this folder into the game's AddOns folder, so edits are live after `/reload`.
- `python tests/run.py` runs the tests (`pip install lupa` once). They run the addon in real Lua 5.1 against a fake of the game's API.
- `tools\Publish.ps1 -Message "..."` runs the tests and pushes to GitHub. GitHub runs the tests again on every push.

## Releasing

`tools\Publish.ps1 -Message "Release x.y.z" -Tag vx.y.z` publishes and tags. The tag makes GitHub package the addon and attach the zip to a GitHub release. A tag with `beta` in it, such as `v0.17.0-beta1`, is released as a beta.

To also upload to CurseForge and Wago, two things are needed once:

1. Create the project on each site, then add its ID to `GatherLog.toc`:
   `## X-Curse-Project-ID: 123456` and `## X-Wago-ID: abc123`.
2. Create an upload token on each site and add it to this repository's secrets (Settings, Secrets and variables, Actions) as `CF_API_KEY` (or `CF_KEY`) and `WAGO_API_TOKEN`.

CurseForge is set up (project 1790426); Wago is not.

Before each release: raise `## Version:` in `GatherLog.toc` and add the version to `CHANGELOG.md`.

## License

MIT. See `LICENSE`.
