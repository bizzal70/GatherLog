# GatherLog

## 0.41.2

- **Fixed: AltGlance's craft plan card could cover the message about a find.** While the card is up and in the way, the message shows right under it. Otherwise it stays where you put it.

## 0.41.1

- **Fixed: the controller's yellow arrow could float outside the window** when a list was scrolled with the mouse wheel or the scroll bar. The cursor now moves along to the nearest line you can see.

## 0.41.0

- **New: a glowing sign for dead animals you can skin.** Walk up to one and "Skin: Crag Boar" lights up beside your character. Nothing to press.
  - It shows once the animal is looted, and only for characters with Skinning that is high enough. It stays away in a fight.
  - After you've skinned a kind of animal once, the sign also shows what its skin is worth: "Light Leather  40c each".
  - It uses the look and the sound you chose for nodes, and there is a preview of it under **Change look**. The color-blind colors have their own color for it.
  - It's a sign, not a glow on the body: the game doesn't let addons put one on a dead creature.
- **New: animals you haven't skinned yet are marked on the minimap,** so you can find your way back to them. The mark goes when the animal is skinned, or after five minutes. It doesn't work inside dungeons, where the game gives addons no position.
- The option is now called **Nodes, skins and the bobber glow**.
- New file: needs a full restart of the game (not just /reload).

## 0.40.0

- **New: choose how nodes glow.** In the options, press **Change look** beside "Nodes and the fishing bobber glow". A preview shows every choice as you make it, and it all works with a controller.
  - **Shape:** Sparkle (as before), Beam (a tall beam of light) or Marker (a picture of what it is).
  - **Size** and **brightness:** three steps each.
  - **Colors:** Gold (as before), By kind (the colors of the map pins) or Color-blind.
- **Easier if you're color-blind.** In the gold glow, a fishing pool and a chest look almost the same to many color-blind players. The Color-blind colors stay apart for the three common kinds of color blindness, and Marker doesn't need color at all.
- The one in reach still stands out in every shape: more twinkles, or bigger and pulsing.
- The page also says why far nodes don't glow: the game only shows addons the ones close to you.
- Nothing changes until you choose something else.
- New file: needs a full restart of the game (not just /reload).

## 0.39.0

- **New: the name and price of a node, right above it.** When you're close enough to gather, you see what it is and what it's worth: "Copper Vein", and under it "Copper Ore  96c each". Nothing to press.
- **It learns from what you gather.** The first time you mine a vein or pick a new herb, GatherLog remembers what came out, for all your characters. Until then you only see the name.
- **The price** comes from AuctionMate, JunkMate or Auctionator, when one of them has seen it in the last 30 days. Otherwise it says what a vendor pays.
- A vein or herb that's too hard for you says so, such as "Needs Mining 65".
- Don't want it? Untick "With the name and price of the one in reach" in the options. It needs the glow above it switched on.
- New file: needs a full restart of the game (not just /reload).

## 0.38.0

- **New: "Where should I go?"** GatherLog now opens with one clear answer: the best place for you right now, how many spots you know there, how to get there, and a big **Start** button (Y on a controller). Under it is the best place for each other thing your character can gather, each with its own Start.
- It only suggests what this character has the skill for, and says in words when a place is dangerous or belongs to the other faction.
- While a route runs, the page says which stop you're at, with Stop route beside it.
- With a controller, the cursor starts on **Start**. After you close a page such as Options, it goes back to the button that opened it instead of hanging in empty space.
- **All places** opens the lists as you know them: every zone and every kind. B, or "< Where should I go?" at the top, goes back.
- New players read what to do first, instead of an empty list.
- New file: needs a full restart of the game (not just /reload).
- **Easier to find in the game's addon list:** it now sits under one heading with the other addons, Bizzal's Forever Toolkit.

## 0.37.1

- **With a controller, Export and Import say what needs a keyboard, and why.** The on-screen keyboard no longer opens over Export by itself.
- The page with errors for a bug report says the same, and that a screenshot of it helps just as much.
- "How to use" has a solid background, so nothing shows through.

## 0.37.0

- **New: How to use.** One short page with pictures: what GatherLog remembers, how to choose where to go, how to start a route, and map notes. New players see it once, the first time they open the window. Everyone can open it with **How to use** at the top of the window, or `/glog how`.
- New file: needs a full restart of the game (not just /reload).

## 0.36.2

- **Your controller's own button names everywhere.** The map note box still said A, Y and B. A PlayStation controller now shows Cross, Circle, Square and Triangle there, and a Nintendo one its own letters.
- Also with the game's controller menus turned off: the names then follow the controller you hold.

## 0.36.1

- **Nothing is kept of deleted characters.** The flight paths saved for a character you deleted are erased by themselves. The places you found stay: they belong to all your characters.
- New file: needs a full restart of the game (not just /reload).

## 0.36.0

- **Use the route panel with a controller.** Choose **Use panel** in GatherLog's window while a route runs. The D-pad moves between Skip and Stop, A presses, and B gives your controller back; the panel stays. You can keep running meanwhile. A gold edge shows when the controller is in the panel. It never takes your buttons unless you ask, and a fight or loot gives them back at once.
- **One button for all of GatherLog.** Set "Use GatherLog with a controller" in Options, Key Bindings, AddOns. It does what fits: puts a map pin on the rare in the banner, goes into the route panel (and out again), or opens GatherLog. The panel and the banner show which button it is.
- **The route panel starts at the top of the screen with a controller,** not on top of your action buttons. If you've dragged it somewhere, it stays there.
- **Directions on the route panel are no longer cut off:** it widens to fit them. Stop now says "Route stopped."
- **The options page fits its window.** The last buttons hung below it, over the button hints.
- **Windows leave your buttons alone after a fight** until you've let go of them for a moment, and a window you can't see holds none.

## 0.35.0

- **Campfires and creatures are no longer saved as herbs or ore.** When you tried a herb without Herbalism, GatherLog saved whatever tooltip was on screen, even a bandit's or a campfire's. After that it took every campfire for a herb. Now it only saves a name it knows is a herb or an ore.
- **Wrong ones already saved are cleared, once, at your next login,** and it says how many. Real herb and ore spots stay, with all their counts. (English game only: in other languages the names can't be checked, but no new wrong ones are added. You can remove one by standing at it and typing `/glog forget herb`.)

## 0.34.0

- **With a controller, tooltips no longer cover the window.** With room beside the window, the tooltip sits there. With no room, as on a handheld, the list stays clear and the line of button hints says **X Details**: X shows the tooltip under or over the row you're on, and keeps showing it as you move. X again puts it away. X keeps its usual job when there is nothing to show.
- **The game's "Equipped" tooltip no longer lies on top of the window** unless you hold Shift or asked for details with X.

## 0.33.0

- **With a controller, a line under the window says what each button does right now,** and changes as you move. The pictures match your controller: Cross and Circle on PlayStation, A and B on Xbox, Nintendo's own letters. They only show while the game's controller cursor is on the window.
- The line at the top no longer runs under "This character has not learned Herbalism".
- Distances in the list of best places are shorter, so they are no longer cut off. The full trip is still at the bottom and in the tooltip.
- New file: needs a full restart of the game (not just /reload).

## 0.32.2

- **Fixed with a controller: B could stop working after you wrote a note.** Closing the note box, with Save or Cancel, didn't hand B and the cursor back to the game. Now it does.
- **Fixed: text running over itself in the list of best places.** The way there and the zone's levels no longer overlap; the levels always show in full, and the whole distance is at the bottom of the window when you pick the zone.

## 0.32.1

- **The glow now looks like the game's own sparkle on quest objects.** Instead of one big star, a few small warm twinkles flicker on and off and drift upwards around each herb, vein, chest, pool and your bobber, with a touch of that kind's color. The one in reach gets more of them.

## 0.32.0

- **Herbs, ore, fishing pools, chests and your fishing bobber now glow in the world.** A soft star sits on each one this character can gather, colored by kind, and the one in reach (the one your interact button would use) glows bigger. Herbs show from about 15 yards.
- It uses the game's own interact markers, so GatherLog turns those on. Your earlier settings are kept and come back when you turn the glow off (Options, or /glog glow). It can't change them in a fight, so then it waits for the fight to end.
- The game gives addons no signal when a fish bites, so the bobber glows the whole time it floats. Watch for the splash.
- Optional sound when a node comes into reach: /glog glow sound, or the box in Options.

## 0.31.6

- **B, A, X and Y no longer stop working after you close a window by touching the screen.** Back on the controller, the closed window still held them.

## 0.31.5

- With a mouse, the world map can be moved, zoomed and clicked again. Since 0.31.0 GatherLog's Alt-click note spot held the mouse from login, so the map showed "Click: add a map note here" and ignored everything else. It now takes the mouse only while Alt is held, and lets go whenever the map opens.

## 0.31.4

- Quests on the world map can be clicked with a controller again. In controller mode the game could report Alt as held, so GatherLog's Alt-click note spot took every click and only offered to add a note. Alt-click notes now work only with a mouse; with a controller use Add a note here or /glog note.

## 0.31.3

- A node you can't gather says why: "Peacebloom: Requires Herbalism. Spot saved.", not "Noted Peacebloom (not gathered)".
- A spotted node says "about here", not "rough spot".

## 0.31.2

- Gathering a node you'd only spotted before says "first time gathered here", not "visit 1".

## 0.31.1

- The finds banner isn't cut off any more: shorter words ("Spotted Silverleaf (rough spot)."), and it widens for long names.
- The minimap button's tooltip goes away when you press the button, so it no longer covers the window it opens (seen with a controller).

## 0.31.0

- **Map notes:** your own labeled spots on the world map and the minimap ("Rare spawns here", "Hidden cave entrance", "Buy ammo"). Every character on your account sees them; the tooltip says which character made a note and when.
  - **Add one where you stand:** `/glog note Buy ammo`, the new **Add a map note here** key (Key Bindings, AddOns, GatherLog), or **Add a note here** on the window's new **Notes** page. Without text, a small box opens with "Note" filled in: Enter saves, Escape cancels. With a controller: A on the box to type, Y saves, B cancels.
  - **Add one anywhere on the world map:** hold Alt and click the spot.
  - **The Notes page** (the **Notes** button in the window, or `/glog notes`) lists them by zone, the zone you're in first and the nearest first. **Guide me** points the route panel's arrow at a note (across zones too) and stops when you get there; **Change** edits its text; **Delete** asks once more first, and **Undo delete** (or `/glog notes undo`) brings it back. The D-pad moves up and down the list; B goes back to the lists.
  - **Cream square pins**, so a note never looks like a find. Two new rows in the options, **Map notes on the world map** and **Map notes on the minimap**, switch them off; **Hide pins** hides them along with everything else.
- `/glog help` lists `/glog note` and `/glog notes`.

## 0.30.1

- Under the hood: the shared controller files (PadClose.lua, DPad.lua) are now the same in every addon of the suite.
- Under the hood: README's "More from this author" list refreshed (handhelds like the Legion Go, current descriptions).
- Under the hood: when something inside the addon goes wrong, the error log keeps every answer the code was giving back (a function returning a gap, like 1, nil, 3, lost the 3).

## 0.30.0

- **A shorter `/glog help`:** it lists the seven everyday commands (open, route, skip/stop, add, forget/undo, hide, quiet). `/glog help all` lists every command.
- **"Could not read your position" says why:** inside a dungeon or other instance the game gives addons no map position, and some maps have no coordinates. The message now says which is likely.
- **Lighter in the background:**
  - With minimap pins and minimap recording both off, GatherLog no longer does any work for the minimap every frame.
  - The route panel works out the distance and text five times a second instead of twenty; the arrow still turns smoothly when you turn.
  - A skill-up (weapon skills too) no longer redraws both maps or re-reads the profession names; that only happens when you learn or drop a profession.

## 0.29.0

- **Pin a rare on the map without a mouse:** a new key binding, **Pin the last rare on the map** (Key Bindings, AddOns, GatherLog), and `/glog pin` put a map pin on the last rare the banner showed, up to 10 minutes later. Chat says it's pinned, or why it couldn't be.
- **With a controller, the rare banner says how:** it names your key ("Press RB to pin it on the map"), or how to set one.

## 0.28.6

- **Its page in the game's Options > AddOns is back:** the game refused to place the page's button (an error at every login), so the page wasn't listed. Fixed.

## 0.28.5

- **Saved records stay a sensible size.** At login, a node only ever spotted from a distance (never gathered, position a guess) that nobody has seen for six months is forgotten, and a map keeps at most 400 nodes of each kind (the least visited go first). Rares are never trimmed. Today's records are far below both limits, so nothing is lost now.
- **Less work when minimap markers change.** Markers that aren't a rare or treasure are read once, and a burst of marker changes is looked at once, half a second later.
- **An error in one of GatherLog's event handlers is noted in its error log** instead of interrupting the game.

## 0.28.4

- **The controller cursor does less in the background:** it only looks the window over while a controller is in use, and once a second (not four times) while it stays on one button.

## 0.28.3

- **No more "Interface action failed" when you loot during a fight.** GatherLog used to try to change the controller's B button while the loot window opened mid-fight, which the game refuses.
- **The route no longer races through stops that are close together.** When the next stop is already within reach as you arrive, it now waits until you step away and come back, instead of jumping stop to stop (with a sound each time) many times a second.
- **Smoother while gathering with the window open.** New records redraw the window at most once a second, and your profession skill is read once per redraw instead of once per node.
- **The minimap pins aren't redrawn while you stand still.** The world map redraws once per zoom instead of on every frame of it.
- **A looted rare counts as one kill.** The game sends two loot events per corpse, and both were being counted.
- **Errors from other addons cost less.** GatherLog only looks closely at an error when it could be its own.

## 0.28.2

- **The button on the game's Settings page closes that window cleanly.** It now presses the Settings window's own Close button, as you would, instead of closing it from the addon. Closing it from an addon could leave the controller stuck afterwards.

## 0.28.1

- **The controller's Y:** a grayed-out button no longer takes the Y (pressing it did nothing, and the game took the press for its own), and the game's yellow pointer is put away if it stays on screen after a window closes (it held the stick and D-pad until the screen was tapped).

## 0.28.0

- **Y presses Import** in the import window, with a controller; the button shows a Y.
- **The controller's D-pad moves through the windows:** A presses, B closes, and the cursor goes where you look: Up and Down keep to the same column, Left and Right to the same row, and back the way you came returns you.

## 0.27.1

- **Every failure goes in the error log:** when a part of GatherLog runs into trouble and carries on (the ones it used to catch quietly), that's now noted in the error log too, with which part it was, as well as Lua errors. `/glog errors` shows them; with your saved data shared, they can be read from either device.

## 0.27.0

- **Found a bug? Copy it:** when GatherLog hits a Lua error it now notes it (the last 25, repeats counted rather than repeated) and says so in chat once. `/glog errors` lists them, `/glog errors copy` opens them ready to copy into a comment on CurseForge or an issue on GitHub, and `/glog errors clear` empties the log. The game's own error handling is unchanged.

## 0.26.1

- **Better on game clients in other languages.** Herb tooltips and "skill too low" messages that name Herbalism or Mining in your language (such as "Kräuterkunde" on a German client) are now recognized, and herbs on the minimap are also recognized by their names in your language. The English names still work as before. See "Other languages" in the README for what stays English-only.

## 0.26.0

- **TomTom:** with TomTom installed, the next stop on a route (and a rare's map pin) gets TomTom's arrow too, as many players expect, and it's removed when the route stops. Untick "TomTom's arrow too" in the options, or `/glog tomtom`.

## 0.25.0

- **A route now carries on after a /reload,** or when you log back in on the same character within half an hour: same zone, same kind, at the stop you had reached, and chat says so ("Carrying on your route in Elwynn Forest: stop 4 of 12"). Stops you forgot in the meantime are left out. Stopping the route forgets it.

## 0.24.0

- **New: finds in a banner instead of chat.** "New node: Copper Vein in Elwynn Forest", "Peacebloom, visit 3" and the like now show in a small banner near the top of the screen, which fades after a few seconds (a new find replaces the one showing), so your chat stays clear. Drag the banner to move it; it remembers where. Hover it to keep it showing.
- Prefer chat? Untick "Show finds in a banner, not in chat" in the options, or type `/glog banner`. The quiet switch still silences finds altogether; errors and answers to commands always show in chat.

## 0.23.0

- **New: the rare alert.** When a living rare creature turns up (its marker on the minimap, its nameplate, or you mouse over or target it), a banner at the top of the screen names it with its level, says how far away and which way it is when the game gives its position, and what GatherLog knows from before ("Last seen 2 days ago, killed 2 times", or that it's the first time), with a sound. Click the banner for a map pin on the rare. Each rare is announced once every few minutes, and dead ones never.
- Settings under RARE ALERT in GatherLog's options (the banner, and its sound), or `/glog rares` and `/glog rares sound`. The quiet switch doesn't silence it.

## 0.22.0

- **A route follows one kind at a time.** `/glog route` used to mix ore, herbs, skinning spots, chests and rares into one route. Now it follows your own gathering profession's kind (ore for a miner, herbs for a herbalist), or the tab showing in the window if it is open. Name another kind to follow that instead: `/glog route herbs`, `/glog route ore`, `/glog route chests` (also `fish`, `skins`, `rares`). In the window, the tab you pick is the kind the route follows.
- **Forgetting a record is safer.** Forget only looks at the kind you are routing (or the window's tab), and says which record it means. Press the button twice, or type `/glog forget` twice within 10 seconds, to forget it. Changed your mind? `/glog undo`, or the new **Undo** button, brings the last one back.
- **The window opens on your own profession's tab**, not always on Ore.
- **Bigger Skip and Stop buttons on the route panel**, easy to hit on a touchscreen or with a controller's cursor. Hide the panel with `/glog panel` (the route keeps running on the maps), lock it in place with `/glog panel lock`, or put it back with `/glog panel reset`. It remembers where you put it.
- **New key bindings** (Key Bindings, AddOns, GatherLog): Open GatherLog, Route this zone, Skip this spot and Stop the route.
- **Quiet switch.** GatherLog no longer has to say something in chat for every node you gather or find: tick "Quiet" in its options, or type `/glog quiet`. Errors and answers to your commands still show.
- **Every window remembers where you put it and fits the screen.** The main window, the route panel and the export window are scaled down on small screens such as handhelds. `/glog reset`, or the button in the options, puts them all back.
- **GatherLog is listed in the game's options** (Esc, Options, AddOns), with buttons that open its window and its options.
- **Bug reports:** `/glog debug` now starts with the version, the game client, your professions, where you are and what is recorded. The help (`/glog help`) ends with where to report a problem.
- **Controller:** while the loot window is open, B is left to the loot window, even with a GatherLog window open. GatherLog never uses A, X or Y.
- New installs get a one-line welcome. Existing players won't see it.
- Nothing in your saved records changes.

## 0.21.4

- A herb or other node you couldn't gather (too low a skill, say) was noted as "(not mined)" whatever it was. It now says "(not gathered)", for every kind of node.

## 0.21.3

- **Controller:** when a fight starts, B goes straight back to its usual job, even with a GatherLog window open (it used to stay on closing the window until the fight ended). It closes the window again once the fight is over.

## 0.21.2

- **Controller:** the B button now closes GatherLog's windows, like the X and Escape. While one is open, B closes it; once it is closed, B does whatever you have it set to again.

## 0.21.1

- Fixed: the minimap button could keep following the mouse after a drag, and then move together with another addon's button sitting on top of it. It now stops the moment you let go.

## 0.21.0

- **GatherTrail is now GatherLog.** Another Forever addon on CurseForge is called "Gather Trail", installs into the same folder and also uses `/gt`, so the two could not be installed side by side. The slash command is now `/glog` (or `/gatherlog`), the folder is `GatherLog`, and the saved data is `GatherLogDB`. Nothing else changes. Entries below this one use the old name.

## 0.20.0

- Each character now sees pins only for the professions it has: ore for miners, herbs for herbalists, fishing pools for fishers, skinning spots for skinners. Chests and rares are shown to everyone, and the stops of a route you are following always show. Turn it off with the new "Only my professions' nodes" option or `/gt mine`.
- Nothing changes in what is recorded: every character still records every node it sees, points at or clicks, profession or not, and the whole account shares it. A miner logging in sees the ore your herbalist rode past.

## 0.19.0

- Hide all pins in one click, to declutter the maps: the new **Hide pins** button in the window's header, right-click on the minimap button, `/gt hide`, or a key binding (Key Bindings, AddOns, GatherTrail). Every node pin and travel marker goes from both the world map and the minimap; the same click brings them back exactly as they were. Stops on a route you are following stay visible. The minimap button's icon turns gray while pins are hidden.
- Stopping the route from the minimap button is now **Shift + right-click**.

## 0.18.2

- Every classic gathering node is now known by name: added Patch of Elemental Water (fishing) and Giant Clam (chests). All ores, herbs, fishing pools and chests from the original game are checked by the tests.

## 0.18.1

(0.18.0 was a packaging mistake: it held the same files as 0.17.3. This is the release it should have been.)

- Riding or running past nodes records every one you point at. A second node with the same name was ignored for 5 seconds, so on a mount most of a row of veins was missed. Sightings are now judged by place, as on the minimap.
- Walking up to a node records it even without the cursor on it, when the game highlights it for the interact key (soft targeting). Using a node with the interact key on a character without the profession counts as a failed attempt, as clicking it does.
- Forever's low-level herbs ("Wilted Peacebloom", "Stunted Silverleaf") are recognized from the start, on the minimap and in the world, by the classic herb name inside theirs.
- As always, what any character finds is shared with every character on the account.

## 0.17.3

- Pointing at nodes on the minimap is more reliable. Moving the cursor straight from one node to another of the same name (Peacebloom to Peacebloom) used to record only the first, because the game keeps the tooltip up with the same text the whole way; and a second node of the same name was ignored for 5 seconds. Each node is now judged by where it is, so every one is recorded, and resting on one still records it only once.
- The minimap tooltip is now checked every frame instead of ten times a second, so a quick sweep across a node is not missed.

## 0.17.2

- First release on CurseForge. No changes to the addon itself.

## 0.17.1

- Herbs are now recorded from the minimap. Pointing at a herb's minimap icon used to be ignored until that herb had been picked at least once, because a herb's name says nothing about being a herb (unlike "Copper Vein"). GatherTrail now knows the classic herb names from the start; a herb new to Forever is still learned the first time you pick it.

## 0.17.0 (beta)

First public version.

- Records ore, herbs, fishing pools, skinning spots, treasure chests and rare creatures as your characters find them, shared across the whole account.
- Learns from gathering, from failed attempts, from pointing at a node in the world or on the minimap, and from characters without the profession.
- Ranks the best zone for what you want, by how much is there, how tight a loop it makes, how far away it is, your level, your faction and your profession skill.
- Guides you there: an arrow, a marker in the world, numbered stops on the world map and pins on the minimap.
- Learns flight masters, zone crossings and transports as you travel, and plans trips over them.
- Options page, pin filters, export and import.
