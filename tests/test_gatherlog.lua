local ns = LoadAddon(ADDON_DIR, "GatherLog")
FIRST_PANEL, FIRST_USE = GatherLogRoutePanel, GatherLog_Use   -- later tests load the addon again
local P = PLAYER
local function check(cond, what) if not cond then error("CHECK FAILED: " .. what, 2) end; io.write("pass  ", what, "\n") end
local function mine(name, guid, ok)
    Fire("UNIT_SPELLCAST_SENT", "player", name, guid, 7777)
    Fire(ok and "UNIT_SPELLCAST_SUCCEEDED" or "UNIT_SPELLCAST_INTERRUPTED", "player", guid, 7777)
end

-- saved data from an older version: a node, a thing once mistaken for a
-- node, and a bogus connection between the continent map and a zone
GatherLogDB = {
    nodes = {
        [2521] = { { x = 0.3632886409759522, y = 0.5979678630828857, count = 0, first = 1, last = 1, names = { ["Copper Vein"] = 1 } } },
        [77] = { { x = 0.5, y = 0.5, count = 0, seen = 1, approx = true, first = 1, last = 1, names = { Lodestone = 1 } } },
    },
    links = { { kind = "walk", count = 1,
        a = { map = 10, x = 0.5, y = 0.5, inst = 0, wx = 0, wy = 0 },
        b = { map = 1, x = 0.5, y = 0.5, inst = 0, wx = 0, wy = 0 } } },
}
Fire("ADDON_LOADED", "GatherLog"); Fire("PLAYER_LOGIN")
check(GatherLogDB and ns.db == GatherLogDB, "saved variables initialised")
check(#ns.db.nodes[2521] == 1, "records already saved are kept")
check(#ns.db.links == 0, "a connection recorded against the continent map is dropped")
check(#ns.db.nodes[77] == 0 and ns.ClassifyNodeName("Lodestone") == nil, "a Lodestone is no longer taken for an ore node, and the one recorded is removed")
check(ns.ClassifyNodeName("Small Thorium Vein") == "ore" and ns.ClassifyNodeName("Mithril Deposit") == "ore" and ns.ClassifyNodeName("Whirlpool") == nil and ns.ClassifyNodeName("Oil Spill") == "fish", "node names are matched on whole words")
ns.db.nodes[2521] = nil
check(ns.db.skipRecentMinutes == 10, "new settings get their defaults")
check(ns.db.onlyMyProfessions == true, "pins are limited to this character's professions by default")
-- The tests below draw pins for a character with no professions, so they
-- run with the limit off; it has its own tests further down.
ns.db.onlyMyProfessions = false
check(ns.db.version == ns.DATA_VERSION and ns.DATA_VERSION >= 2, "saved data from before version numbers is brought up to the current layout")
do
    local lodestone = { x = 0.5, y = 0.5, count = 0, seen = 1, names = { Lodestone = 1 } }
    local mined = { x = 0.6, y = 0.5, count = 2, names = { Lodestone = 2 } }
    local old = { version = 1, nodes = { [5] = { lodestone, mined } }, skills = { Lodestone = { gotAt = 1 } } }
    ns.MigrateData(old)
    check(old.version == ns.DATA_VERSION and #old.nodes[5] == 1 and old.nodes[5][1] == mined and old.skills.Lodestone == nil, "each layout step converts the data and records the new number")
    ns.MigrateData(old)
    check(old.version == ns.DATA_VERSION and #old.nodes[5] == 1, "data already at the current layout is left alone")
    local empty = { nodes = {}, skills = {} }
    ns.MigrateData(empty)
    check(empty.version == ns.DATA_VERSION, "a new account starts at the current layout")
    local newer = { version = ns.DATA_VERSION + 5, nodes = { [5] = { lodestone } }, skills = {} }
    ns.MigrateData(newer)
    check(newer.version == ns.DATA_VERSION + 5 and #newer.nodes[5] == 1 and ns.dataFromNewer == ns.DATA_VERSION + 5, "data from a newer version of the addon is not touched, and is flagged")
    ns.dataFromNewer = nil
    SlashCmdList.GATHERLOG("version")
    check(PRINTED[#PRINTED]:find("0.0.0-test, saved data layout " .. ns.DATA_VERSION, 1, true) ~= nil, "/glog version reports the addon version and data layout")
end
ns.db.skipRecentMinutes = 0   -- the route tests below revisit nodes at once; freshness has its own test

mine("Copper Vein", "g1", true)
check(#ns.db.nodes[1] == 1 and ns.db.nodes[1][1].count == 1, "successful mine recorded")
mine("Copper Vein", "g2", true)
check(#ns.db.nodes[1] == 1 and ns.db.nodes[1][1].count == 1, "second strike inside window not double counted")
Fire("UNIT_SPELLCAST_SENT", "player", nil, "g3", 1); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g3", 1)
check(#ns.db.nodes[1] == 1, "non-mining cast ignored")

P.x = 0.7
mine("Copper Vein", "g4", false)
check(#ns.db.nodes[1] == 2 and ns.db.nodes[1][2].fails == 1 and ns.db.nodes[1][2].count == 0 and not ns.db.nodes[1][2].approx, "interrupted cast recorded as exact failed attempt")

-- alt without mining hovers a node
P.x, P.y = 0.3, 0.3
GameTooltip.__shown = true; GameTooltipTextLeft1.__text = "Tin Vein"; GameTooltipTextLeft2.__text = "Requires Mining"
GameTooltip.__scripts.OnShow(GameTooltip)
local tin = ns.db.nodes[1][3]
check(tin and tin.seen == 1 and tin.approx == true and tin.count == 0, "hover sighting recorded as approximate")
check(not ns.ShowFind or (ns.FindBanner() and ns.FindBanner().text:GetText() or PRINTED[#PRINTED]):find("Spotted Tin Vein (about here).", 1, true), "and said in few words, so the banner isn't cut off")
P.x = 0.32
GameTooltip.__scripts.OnShow(GameTooltip)
check(#ns.db.nodes[1] == 3, "repeat sighting nearby merges")
-- alt right-clicks it
Fire("UI_ERROR_MESSAGE", 50, "Requires Mining")
check(#ns.db.nodes[1] == 3 and tin.fails == 1 and tin.approx == true, "skill error recorded as failed attempt, still approximate")
GameTooltip.__shown = false
-- miner later mines it 30 yards away
P.x = 0.33
mine("Tin Vein", "g5", true)
check(#ns.db.nodes[1] == 3 and tin.count == 1 and tin.approx == nil and tin.x == 0.33, "exact mine pins down approximate node")
-- hovering a non-node does nothing
GameTooltip.__shown = true; GameTooltipTextLeft1.__text = "Mailbox"; GameTooltipTextLeft2.__shown = false
GameTooltip.__scripts.OnShow(GameTooltip)
check(#ns.db.nodes[1] == 3, "non-node tooltip ignored")
GameTooltip.__shown = false

for i = 1, 8 do P.x, P.y = 0.1 + i * 0.09, 0.2 + ((i * 37) % 50) / 100; SlashCmdList.GATHERLOG("add Copper Vein") end
check(#ns.db.nodes[1] == 11, "manual adds")
P.map = 2
for i = 1, 3 do P.x, P.y = 0.2 + i * 0.02, 0.5; SlashCmdList.GATHERLOG("add Iron Deposit") end
P.map = 3; P.x, P.y = 0.5, 0.5; SlashCmdList.GATHERLOG("add Copper Vein")
check(ns.db.zones[2].Alliance == "hostile", "zone faction status recorded")

P.map, P.x, P.y = 1, 0.5, 0.5
local types, total = ns.GetNodeTypes()
check(total == 15 and #types == 3, "ore types: " .. #types .. " types, " .. total .. " nodes")
local ranked = ns.RankZones({})
check(#ranked == 3 and ranked[1].mapID == 1, "ranking puts current well-stocked zone first")
for _, z in ipairs(ranked) do io.write(("      %s nodes=%d loop=%d travel=%s tooHigh=%s pvp=%s score=%.2f\n"):format(z.name, z.nodeCount, z.loop, tostring(z.travel and math.floor(z.travel)), tostring(z.tooHigh), tostring(z.pvp), z.score)) end
local z2, z3
for _, z in ipairs(ranked) do if z.mapID == 2 then z2 = z elseif z.mapID == 3 then z3 = z end end
check(z2.tooHigh and z2.pvp == "hostile" and z2.travel, "level and faction flags on zone 2, reachable by land")
check(z3.travel == nil, "other continent has no land distance")
local ironOnly = ns.RankZones({ ["Iron Deposit"] = true })
check(#ironOnly == 1 and ironOnly[1].mapID == 2, "filter by ore type")

-- route sanity: every node once
local r = ranked[1].route
local seen = {}; for _, n in ipairs(r) do assert(not seen[n]); seen[n] = true end
check(#r == 11, "route visits each node once")

SlashCmdList.GATHERLOG("")
check(GatherLogWindow:IsShown(), "window opens")
-- click everything clickable in the UI
local clicks = 0
for _, f in ipairs(Frames()) do
    local label = rawget(f, "label")
    local isOptions = label and label.__text == "Options"   -- the options page has its own test
    if f.__scripts.OnClick and f.__shown ~= false and f ~= GatherLogMinimapButton and not isOptions then
        if not GatherLogWindow:IsShown() then SlashCmdList.GATHERLOG("") end
        if f.__scripts.OnEnter then f.__scripts.OnEnter(f) end   -- row and button tooltips
        f.__scripts.OnClick(f, "LeftButton"); clicks = clicks + 1
    end
end
check(clicks > 5, "clicked " .. clicks .. " UI controls without error")
ns.SelectWindowTab("ore")   -- clicking every tab left the window on the last one
if ns.db.hidePins then ns.SetPinsHidden(false) end   -- one of those was the Hide pins button
local mb = GatherLogMinimapButton
mb.__scripts.OnClick(mb, "LeftButton")
mb.__scripts.OnEnter(mb)
mb.__scripts.OnDragStart(mb); mb.__scripts.OnUpdate(mb, 0.1); mb.__scripts.OnDragStop(mb)
check(type(ns.db.minimapAngle) == "number", "minimap button drag")

-- beacon: the player's own pin is kept and restored
ns.StopRoute()
local ownPin = { 9, 0.1, 0.1 }
WAYPOINT = ownPin
ns.StartRoute(2, z2.route)
check(WAYPOINT[1] == 2 and WAYPOINT[2] == z2.route[1].x and SUPERTRACKED == true, "beacon placed on first node in another zone and tracked")
local nav = GatherLogNavigator
nav.__scripts.OnUpdate(nav, 0.2)
ns.StartRoute(3, z3.route); nav.__scripts.OnUpdate(nav, 0.2)
SlashCmdList.GATHERLOG("route")
local _, route, index = ns.GetRoute()
check(route and index == 1, "zone route started")
P.x, P.y = route[1].x + 0.3, route[1].y
nav.__scripts.OnUpdate(nav, 0.2)
check(select(3, ns.GetRoute()) == 1, "no advance while far from the node")
P.x, P.y = route[1].x, route[1].y
local soundsBefore = SOUNDS
nav.__scripts.OnUpdate(nav, 0.2)
check(select(3, ns.GetRoute()) == 2, "arrival advances route")
check(SOUNDS == soundsBefore + 1, "arrival plays a sound")
check(WAYPOINT[2] == route[2].x and WAYPOINT[3] == route[2].y, "beacon follows the route to the next node")
-- draw the arrow at a few headings
for _, facing in ipairs({ 0, 1.5, 3.1, 4.7, 6.2 }) do
    P.x, P.y, P.facing = route[2].x + 0.1, route[2].y + 0.2, facing
    nav.__scripts.OnUpdate(nav, 0.2)
end
SlashCmdList.GATHERLOG("beacon")
check(WAYPOINT == ownPin and not ns.db.beacon, "turning the beacon off restores the player's own pin")
SlashCmdList.GATHERLOG("beacon")
check(WAYPOINT[1] == 1 and SUPERTRACKED == true, "turning it back on re-places it")
-- client refuses the tracking call
Fire("ADDON_ACTION_FORBIDDEN", "GatherLog", "C_SuperTrack.SetSuperTrackedUserWaypoint()")
SUPERTRACKED = false
SlashCmdList.GATHERLOG("skip")
check(SUPERTRACKED == false and WAYPOINT[2] == route[3].x, "after a refusal: map pin still moves, tracking no longer attempted")
SlashCmdList.GATHERLOG("stop")
check(WAYPOINT == ownPin, "stopping the route restores the player's own pin")
-- the next stop is also within reach: it waits until you step away and back
do
    SlashCmdList.GATHERLOG("route")
    local _, r = ns.GetRoute()
    local savedX, savedY = r[2].x, r[2].y
    r[2].x, r[2].y = r[1].x, r[1].y
    P.x, P.y = r[1].x, r[1].y
    local s0 = SOUNDS
    nav.__scripts.OnUpdate(nav, 0.2)
    for _ = 1, 5 do nav.__scripts.OnUpdate(nav, 0.2) end
    check(select(3, ns.GetRoute()) == 2 and SOUNDS == s0 + 1, "a stop already in reach after arriving isn't raced through")
    P.x = r[1].x + 0.3; nav.__scripts.OnUpdate(nav, 0.2)
    P.x = r[1].x; nav.__scripts.OnUpdate(nav, 0.2)
    check(select(3, ns.GetRoute()) == 3 and SOUNDS == s0 + 2, "stepping away and back reaches it")
    r[2].x, r[2].y = savedX, savedY
    SlashCmdList.GATHERLOG("stop")
end
SlashCmdList.GATHERLOG("sound"); SlashCmdList.GATHERLOG("sound")
SlashCmdList.GATHERLOG("route")
_, route = ns.GetRoute()
WorldMapFrame.__shown = true
ns.RefreshPins()
for _, f in ipairs(Frames()) do if rawget(f, "node") and f.__scripts.OnEnter then f.__scripts.OnEnter(f); break end end
for _, cmd in ipairs({ "skip", "stats", "pins", "pins", "debug", "debug", "help", "forget", "stop", "route 5" }) do SlashCmdList.GATHERLOG(cmd) end
GatherLog_OnAddonCompartmentClick()
SHIFT_DOWN = true; mb.__scripts.OnClick(mb, "RightButton"); SHIFT_DOWN = false
check(ns.GetRoute() == nil, "shift-right-click on the minimap button stops the route")
check(true, "slash commands, pins and compartment entry ran")
-- world map route: numbered stops, legs, player line
P.map, P.x, P.y = 1, 0.5, 0.5
SlashCmdList.GATHERLOG("route")
local _, mapRoute, mapIndex = ns.GetRoute()
WorldMapFrame.__shown = true
ns.RefreshPins()
local stopPins, plainPins = 0, 0
for _, f in ipairs(Frames()) do
    if rawget(f, "label") and rawget(f, "node") and f.__shown then
        if rawget(f, "stop") then
            stopPins = stopPins + 1
            assert(f.label.__text == tostring(f.stop), "stop label")
            assert(mapRoute[f.stop] == f.node, "stop number matches route order")
            f.__scripts.OnEnter(f)
        else
            plainPins = plainPins + 1
            assert(f.label.__text == "", "plain pin has no number")
        end
    end
end
check(stopPins == #mapRoute and stopPins + plainPins == #ns.db.nodes[1], ("world map numbers %d stops and shows %d other nodes"):format(stopPins, plainPins))
for _, f in ipairs(Frames()) do
    if f.__scripts.OnUpdate then f.__scripts.OnUpdate(f, 0.2) end
end
P.map = 2; ns.RefreshPins()   -- viewing a map the route is not on
for _, f in ipairs(Frames()) do
    if f.__scripts.OnUpdate then f.__scripts.OnUpdate(f, 0.2) end
end
check(true, "map and player line redraw on and off the route's map")

-- minimap pins: stub minimap is 140 wide showing 100 yards, so 0.7 px per yard
ns.StopRoute()
P.map, P.y, P.facing = 5, 0.5, 0
P.x = 0.55; SlashCmdList.GATHERLOG("add Near Vein")   -- 50 yards east of centre
P.x = 0.90; SlashCmdList.GATHERLOG("add Far Vein")    -- 400 yards east
P.x = 0.50
local function minimapPins()
    local shown = {}
    for _, f in ipairs(Frames()) do
        if rawget(f, "minimapPin") and f.__shown then shown[#shown + 1] = f end
    end
    return shown
end
local function near(a, b) return math.abs(a - b) < 0.01 end
ns.RefreshMinimapPins()
local shown = minimapPins()
check(#shown == 1 and ns.NodeName(shown[1].node) == "Near Vein", "minimap shows the node in range and hides the one out of range")
check(near(shown[1].__point[4], 35) and near(shown[1].__point[5], 0), "node to the east sits right of center")
ns.MinimapPinsUnchanged()
check(ns.MinimapPinsUnchanged(), "standing still, the ten-a-second minimap redraw is skipped")
P.x = 0.51
check(not ns.MinimapPinsUnchanged(), "moving redraws it")
NOW = NOW + 3
check(not ns.MinimapPinsUnchanged(), "and it's redrawn every two seconds anyway")
P.x = 0.50
ROTATE_MINIMAP, P.facing = "1", math.pi / 2          -- facing west, so east is behind
ns.RefreshMinimapPins()
shown = minimapPins()
check(near(shown[1].__point[4], 0) and near(shown[1].__point[5], -35), "rotating minimap puts a node behind the player at the bottom")
ROTATE_MINIMAP, P.facing = "0", 0
ns.StartRoute(5, { ns.db.nodes[5][2] })
ns.RefreshMinimapPins()
shown = minimapPins()
local rim = shown[#shown]
check(#shown == 2 and ns.NodeName(rim.node) == "Far Vein" and near(rim.__point[4], 65) and near(rim.__point[5], 0), "route target out of range is held on the rim")
shown[1].__scripts.OnEnter(shown[1])
SlashCmdList.GATHERLOG("minimap")
check(#minimapPins() == 0, "minimap pins can be turned off")
SlashCmdList.GATHERLOG("minimap")
ns.StopRoute()

-- travel knowledge -------------------------------------------------------
local tick = TICKERS[1]
check(type(tick) == "function", "movement tracker started at login")
local function has(steps, i, text) return steps[i] and steps[i].text:find(text, 1, true) ~= nil end
local nav = GatherLogNavigator

-- flight masters: standing at Alpha in zone 1; Beta (zone 2) is learned but
-- never visited; Gamma is not learned
P.map, P.x, P.y = 1, 0.2, 0.2
TAXI_NODES = {
    { nodeID = 101, name = "Alpha", state = 0, position = CreateVector2D(0.84, 0.2) },
    { nodeID = 102, name = "Beta", state = 1, position = CreateVector2D(0.7, 0.5) },
    { nodeID = 103, name = "Gamma", state = 2, position = CreateVector2D(0.1, 0.5) },
}
Fire("TAXIMAP_OPENED")
local alpha, beta = ns.db.flights[101], ns.db.flights[102]
check(alpha and alpha.exact and alpha.map == 1 and alpha.x == 0.2, "flight master recorded where the character stands")
check(beta and not beta.exact and beta.map == 2 and near(beta.x, 0.5), "learned flight point placed on its zone map from the flight map")
check(ns.db.flights[103] == nil and ns.IsFlightKnown(101) and ns.IsFlightKnown(102) and not ns.IsFlightKnown(103), "unlearned flight point ignored")

-- walking across the border between zone 1 and zone 2
P.map, P.x, P.y = 1, 0.02, 0.5; tick()
P.map, P.x, P.y = 2, 0.99, 0.5; tick()
check(#ns.db.links == 1 and ns.db.links[1].kind == "walk", "walking between zones records a crossing")
P.map, P.x = 1, 0.02; tick()
check(#ns.db.links == 1 and ns.db.links[1].count == 2, "walking back reuses the same crossing")

-- things that must not create connections
ON_TAXI = true; P.map, P.x, P.y = 10, 0.5, 0.5; tick(); ON_TAXI = false; tick()
P.map, P.x = 5, 0.5; tick()   -- the same spot, reported first as the continent and then as its zone
check(#ns.db.links == 1, "the map flipping between continent and zone records no connection")
ON_TAXI = true; P.map, P.x = 5, 0.5; tick(); ON_TAXI = false; tick()
check(#ns.db.links == 1, "taking a flight records no connection")
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hearth", 1)
P.map, P.x = 1, 0.5; tick()
check(#ns.db.links == 1, "a teleport spell records no connection")
IS_DEAD = true; P.map, P.x = 2, 0.99; tick(); IS_DEAD = false; tick()
check(#ns.db.links == 1, "a corpse run records no connection")

-- planning: flying beats walking when the character knows the flights
P.map, P.x, P.y = 1, 0.6, 0.5
local steps, cost = ns.PlanTravel(2, 0.5, 0.5)
check(steps and #steps == 2 and has(steps, 1, "Alpha flight master") and has(steps, 2, "Fly to Beta"), "plan uses the flight: " .. ns.TravelSummary(steps))
PLAYER_GUID = "Player-2"   -- an alt who has learned no flights
steps = ns.PlanTravel(2, 0.5, 0.5)
check(steps and #steps == 2 and has(steps, 1, "crossing into Zone2") and has(steps, 2, "Cross into Zone2"), "alt without flights is sent over the crossing")
check(ns.PlanTravel(5, 0.5, 0.5) == nil, "no plan to a zone nothing connects to")
PLAYER_GUID = "Player-1"

-- a boat: carried while standing still, then a different continent
NOW = NOW + 300   -- well clear of the teleport spell above
ON_TAXI = true; P.map, P.x, P.y = 1, 0.9, 0.9; tick(); ON_TAXI = false   -- get to the dock without leaving a trace
SPEED = 7; tick()
SPEED = 0; P.x = 0.92; tick(); P.x = 0.95; tick()
P.map, P.x, P.y = 3, 0.1, 0.1; tick()
SPEED = 7
local boat = ns.db.links[2]
check(boat and boat.kind == "transport" and boat.a.map == 1 and near(boat.a.x, 0.9) and boat.b.map == 3, "transport recorded from where the ride began")
P.map, P.x, P.y = 1, 0.6, 0.5
steps = ns.PlanTravel(3, 0.5, 0.5)
check(steps and has(steps, 1, "transport to Zone3") and has(steps, 2, "Ride to Zone3"), "plan reaches another continent by the transport")

-- ranking now knows the way
ranked = ns.RankZones({})
for _, z in ipairs(ranked) do if z.mapID == 2 then z2 = z elseif z.mapID == 3 then z3 = z end end
check(z3.travel and z3.via:find("ride to Zone3", 1, true), "ranking reaches the other continent: " .. z3.via)
check(z2.via:find("fly to Beta", 1, true), "ranking uses the flight to zone 2: " .. z2.via)

-- guidance follows the trip, step by step
ns.StartRoute(2, z2.route)
local targetMap, target, travelling = ns.GetGuideTarget()
check(travelling and targetMap == 1 and target.text:find("Alpha", 1, true) and WAYPOINT[1] == 1, "route to another zone starts with the first travel step")
nav.__scripts.OnUpdate(nav, 0.2)
P.x, P.y = 0.2, 0.2
nav.__scripts.OnUpdate(nav, 0.2)
_, target, travelling = ns.GetGuideTarget()
check(travelling and target.text == "Fly to Beta", "arriving at the flight master moves on to the flight")
ns.RefreshMinimapPins()
WorldMapFrame.__shown = true; ns.RefreshPins()
local markers = 0
for _, f in ipairs(Frames()) do
    if rawget(f, "marker") and f.__shown then markers = markers + 1; f.__scripts.OnEnter(f) end
end
check(markers >= 3, "world map shows flight master, crossing and transport markers (" .. markers .. ")")
P.map, P.x, P.y = 2, beta.x, beta.y
Fire("PLAYER_CONTROL_GAINED")
targetMap, target, travelling = ns.GetGuideTarget()
check(not travelling and targetMap == 2 and target == z2.route[1], "landing in the destination zone hands over to the mining route")
SlashCmdList.GATHERLOG("travel")
ns.StopRoute()
SlashCmdList.GATHERLOG("travel clear")
check(#ns.db.links == 1 and ns.db.links[1].kind == "walk", "clearing transports keeps walked crossings")

-- herbalism ---------------------------------------------------------------
ON_TAXI = true; P.map, P.x, P.y = 6, 0.5, 0.5; tick(); ON_TAXI = false
Fire("UNIT_SPELLCAST_SENT", "player", "Peacebloom", "h1", 8888)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h1", 8888)
local herbs = ns.db.nodes[6]
check(#herbs == 1 and herbs[1].kind == "herb" and herbs[1].count == 1, "picking a herb records a herb node")
P.x = 0.505   -- a vein five yards from the herb
mine("Copper Vein", "h2", true)
check(#herbs == 2 and ns.NodeProfession(herbs[2]) == "ore" and herbs[1].count == 1, "a vein beside a herb is its own node")
P.x = 0.7
GameTooltip.__shown = true; GameTooltipTextLeft1.__text = "Silverleaf"
GameTooltipTextLeft2.__shown = true; GameTooltipTextLeft2.__text = "Requires Herbalism"
NOW = NOW + 10
GameTooltip.__scripts.OnShow(GameTooltip)
check(#herbs == 3 and herbs[3].kind == "herb" and herbs[3].seen == 1 and herbs[3].approx, "pointing at a herb without Herbalism records a sighting")
Fire("UI_ERROR_MESSAGE", 50, "Requires Herbalism")
check(#herbs == 3 and herbs[3].fails == 1, "a Herbalism skill error counts as a failed attempt on the herb")
GameTooltip.__shown = false
P.x = 0.3; SlashCmdList.GATHERLOG("add herb Mageroyal")
check(#herbs == 4 and herbs[4].kind == "herb" and ns.NodeName(herbs[4]) == "Mageroyal", "/glog add herb records a herb")

local herbTypes, herbTotal = ns.GetNodeTypes("herb")
check(#herbTypes == 3 and herbTotal == 3, "herb tab lists only herbs: " .. #herbTypes .. " types, " .. herbTotal .. " nodes")
local herbZones = ns.RankZones({}, "herb")
check(#herbZones == 1 and herbZones[1].mapID == 6 and herbZones[1].nodeCount == 3, "herb ranking counts only herb nodes")
local oreHere
for _, z in ipairs(ns.RankZones({}, "ore")) do if z.mapID == 6 then oreHere = z end end
check(oreHere and oreHere.nodeCount == 1, "ore ranking ignores the herbs in the same zone")
local hr, hg, hb = ns.NodeColor(herbs[1], false)
local or_, og, ob = ns.NodeColor(herbs[2], false)
check(hr ~= or_ or hg ~= og or hb ~= ob, "herb and ore pins use different colors")
-- fishing pools ----------------------------------------------------------
local function fish(guid)
    Fire("UNIT_SPELLCAST_SENT", "player", nil, guid, 9999)
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, 9999)
end
ON_TAXI = true; P.map, P.x, P.y, P.facing = 7, 0.5, 0.5, 0; tick(); ON_TAXI = false
NOW = NOW + 100
fish("f0")
check(ns.db.nodes[7] == nil, "fishing in open water records nothing")
GameTooltip.__shown = true; GameTooltipTextLeft1.__text = "Oily Blackmouth School"; GameTooltipTextLeft2.__shown = false
GameTooltip.__scripts.OnShow(GameTooltip)
local pools = ns.db.nodes[7]
check(pools and #pools == 1 and pools[1].kind == "fish" and pools[1].seen == 1 and pools[1].approx and pools[1].count == 0, "pointing at a pool records a sighting")
GameTooltip.__shown = false
NOW = NOW + 5
fish("f1")
check(#pools == 1 and pools[1].count == 1 and not pools[1].approx, "casting beside a pool just pointed at counts as fishing it")
check(near(pools[1].x, 0.5) and near(pools[1].y, 0.5 - 15 / 667), "the pool is placed out in front of the player, not under their feet")
NOW = NOW + 600
fish("f2")
check(pools[1].count == 1, "a cast long after pointing at the pool does not count")
P.x = 0.8; SlashCmdList.GATHERLOG("add fish Floating Wreckage")
check(#pools == 2 and pools[2].kind == "fish", "/glog add fish records a pool")
local poolTypes, poolTotal = ns.GetNodeTypes("fish")
check(#poolTypes == 2 and poolTotal == 2, "fish tab lists only pools")
local poolZones = ns.RankZones({}, "fish")
check(#poolZones == 1 and poolZones[1].mapID == 7, "fish ranking counts only pools")
WorldMapFrame.__shown = true; P.map = 7; ns.RefreshPins(); ns.RefreshMinimapPins()
for _, f in ipairs(Frames()) do
    if rawget(f, "node") and ns.NodeProfession(f.node) == "fish" and f.__shown and f.__scripts.OnEnter then f.__scripts.OnEnter(f) end
end

-- skinning ---------------------------------------------------------------
local function skin(mob, guid, loot)
    Fire("UNIT_SPELLCAST_SENT", "player", mob, guid, 6666)
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, 6666)
    if loot then LOOT = loot; Fire("LOOT_READY") end
end
local function runTimers() local pending = AFTERS; AFTERS = {}; for _, fn in ipairs(pending) do fn() end end
ON_TAXI = true; P.map, P.x, P.y = 8, 0.5, 0.5; tick(); ON_TAXI = false
skin("Young Forest Bear", "s1", { "Light Leather" })
local spots = ns.db.nodes[8]
check(spots and #spots == 1 and spots[1].kind == "skin" and spots[1].names["Light Leather"] == 1 and spots[1].mobs["Young Forest Bear"] == 1, "a skin is recorded under what it gave, with the creature noted")
runTimers()
check(#spots == 1 and spots[1].count == 1, "the fallback timer does not record the same skin twice")
P.x = 0.52   -- twenty yards on, seconds later
skin("Forest Spider", "s2", { "Light Leather", "Light Hide" })
check(#spots == 1 and spots[1].count == 2 and spots[1].names["Light Hide"] == 1 and spots[1].mobs["Forest Spider"] == 1, "a nearby skin moments later adds to the same spot")
P.x = 0.7
skin("Elder Bear", "s3", nil)
check(#spots == 1, "a skin with no loot seen yet is held back")
runTimers()
check(#spots == 2 and spots[2].names["Elder Bear"] == 1, "with no loot seen, the skin is recorded under the creature's name")
Fire("UNIT_SPELLCAST_SENT", "player", "Wolf", "s4", 6666); Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "s4", 6666); runTimers()
check(#spots == 2, "an interrupted skin records nothing")
GameTooltip.__shown = true; GameTooltipTextLeft1.__text = "Light Leather"; GameTooltipTextLeft2.__shown = false
GameTooltip.__scripts.OnShow(GameTooltip); GameTooltip.__shown = false
check(#spots == 2 and (spots[1].seen or 0) == 0, "an item tooltip for a skinned material is not mistaken for a node")
local skinTypes = ns.GetNodeTypes("skin")
check(#skinTypes == 3, "skins tab lists leather types (and the creature fallback)")
local leather = ns.RankZones({ ["Light Leather"] = true }, "skin")
check(#leather == 1 and leather[1].mapID == 8 and leather[1].nodeCount == 1, "skin ranking filters by material")
SlashCmdList.GATHERLOG("add skin Heavy Leather")
WorldMapFrame.__shown = true; ns.RefreshPins()
for _, f in ipairs(Frames()) do
    if rawget(f, "node") and ns.NodeProfession(f.node) == "skin" and f.__shown and f.__scripts.OnEnter then f.__scripts.OnEnter(f) end
end

-- minimap blips -----------------------------------------------------------
-- Stub minimap: centre (100,100), 140 wide, showing 100 yards; the cursor is
-- at (150,120), so it points 50 px right and 20 px up of centre.
ON_TAXI = true; P.map, P.x, P.y, P.facing = 9, 0.5, 0.5, 0; tick(); ON_TAXI = false
NOW = NOW + 100
-- The tooltip's owner is deliberately not the minimap: in the real client it
-- was not, and the first version of this recorded nothing because of it.
local owner = UIParent
GameTooltip.GetOwner = function() return owner end
MOUSE_OVER_MINIMAP = true
GameTooltip.__shown = true; GameTooltipTextLeft2.__shown = false
GameTooltipTextLeft1.__text = "|cffffffffCopper Vein|r\nSome Player"
GameTooltip.__scripts.OnShow(GameTooltip)   -- the in-world tooltip handler must leave this alone
check(ns.db.nodes[9] == nil, "a tooltip over the minimap is not treated as a node in the world")
ns.CheckMinimapTooltip()
local blips = ns.db.nodes[9]
local yardsPerPixel = 100 / 70
check(blips and #blips == 1 and ns.NodeName(blips[1]) == "Copper Vein" and blips[1].seen == 1 and blips[1].approx, "a node blip pointed at on the minimap is recorded; other names on the tooltip are not")
check(near(blips[1].x, 0.5 + 50 * yardsPerPixel / 1000) and near(blips[1].y, 0.5 - 20 * yardsPerPixel / 667), "the blip is placed where the cursor points, not where the player stands")
NOW = NOW + 10; ROTATE_MINIMAP, P.facing = "1", math.pi / 2   -- facing west: screen-right is north
GameTooltipTextLeft1.__text = "Tin Vein"
ns.CheckMinimapTooltip(); ns.CheckMinimapTooltip()   -- polled repeatedly while the cursor rests there
check(#blips == 2 and near(blips[2].x, 0.5 - 20 * yardsPerPixel / 1000) and near(blips[2].y, 0.5 - 50 * yardsPerPixel / 667), "a rotating minimap is turned back before placing the blip")
ROTATE_MINIMAP, P.facing = "0", 0
NOW = NOW + 10; GameTooltipTextLeft1.__text = "Stormwind Guard"
SlashCmdList.GATHERLOG("debug"); ns.CheckMinimapTooltip(); SlashCmdList.GATHERLOG("debug")
check(#blips == 2, "a minimap blip that is not a node is ignored")
check(PRINTED[#PRINTED - 1]:find("Stormwind Guard", 1, true) ~= nil, "debug mode says what the minimap tooltip read and why it was passed over")
NOW = NOW + 10; SlashCmdList.GATHERLOG("detect"); GameTooltipTextLeft1.__text = "Iron Deposit"
ns.CheckMinimapTooltip()
check(#blips == 2, "minimap recording can be turned off")
SlashCmdList.GATHERLOG("detect")
-- A herb never picked before: its minimap tooltip shows only its name, so
-- it must be known by name from the start (this was missed on live, where
-- the saved data started empty).
NOW = NOW + 10; GameTooltipTextLeft1.__text = "Earthroot"
check(ns.knownNames["Earthroot"] == nil, "Earthroot has never been picked")
ns.CheckMinimapTooltip()
local herbBlips = 0
for _, node in ipairs(blips) do if ns.NodeName(node) == "Earthroot" and ns.NodeProfession(node) == "herb" then herbBlips = herbBlips + 1 end end
check(herbBlips == 1 and #blips == 3, "a herb blip on the minimap is recorded as a herb by its name alone, before it has ever been picked")
check(ns.ClassifyNodeName("khadgar's whisker") == "herb" and ns.ClassifyNodeName("Black Lotus") == "herb",
    "herb names are matched whatever their capitals")
check(ns.ClassifyNodeName("Lotus Pond") == nil and ns.ClassifyNodeName("Stormwind Guard") == nil, "a name only partly like a herb's is not a herb")
-- Sliding the cursor from one herb to another of the same kind: the game
-- keeps the tooltip up with the same text the whole way (it re-sets it every
-- frame), and each herb must still be recorded. This was missed on live.
NOW = NOW + 10; CURSOR_Y = 40; GameTooltipTextLeft1.__text = "Briarthorn"   -- somewhere with no node yet
ns.CheckMinimapTooltip()
local function CountNamed(name)
    local count = 0
    for _, node in ipairs(blips) do if ns.NodeName(node) == name then count = count + 1 end end
    return count
end
check(CountNamed("Briarthorn") == 1, "a Briarthorn blip is recorded")
local firstBriar
for _, node in ipairs(blips) do if ns.NodeName(node) == "Briarthorn" then firstBriar = node end end
local seenBefore = firstBriar.seen
CURSOR_X = 152; NOW = NOW + 0.1; ns.CheckMinimapTooltip()
CURSOR_X = 149; NOW = NOW + 0.1; ns.CheckMinimapTooltip()
check(CountNamed("Briarthorn") == 1 and firstBriar.seen == seenBefore, "resting on one blip, with the cursor wobbling a little, records it once")
CURSOR_X = 60; NOW = NOW + 0.5; ns.CheckMinimapTooltip()   -- about 130 yards west, same text, tooltip never hidden
check(CountNamed("Briarthorn") == 2, "sliding straight on to a second Briarthorn records the second one too")
CURSOR_X = 105; NOW = NOW + 0.5; ns.CheckMinimapTooltip()   -- and a third, between them
check(CountNamed("Briarthorn") == 3, "and a third in a row")
CURSOR_X = 150; NOW = NOW + 0.5; ns.CheckMinimapTooltip()   -- back to the first
check(CountNamed("Briarthorn") == 3 and firstBriar.seen == seenBefore, "going back over a blip just recorded does not count it again")
NOW = NOW + 61; CURSOR_X = 151; ns.CheckMinimapTooltip()
check(CountNamed("Briarthorn") == 3 and firstBriar.seen == seenBefore, "a minute later it is still the same node, and sightings still count once per 10 minutes")
CURSOR_X, CURSOR_Y = 150, 120
-- our own minimap pin's tooltip names a node, and must not be read back in
NOW = NOW + 10; owner = { minimapPin = true }; GameTooltipTextLeft1.__text = "Silver Vein"
ns.CheckMinimapTooltip()
check(#blips == 6, "the addon's own pin tooltips are not recorded as blips")
owner = nil; GameTooltip.__shown = false; MOUSE_OVER_MINIMAP = false

-- treasure chests ---------------------------------------------------------
local function open(target, guid)
    Fire("UNIT_SPELLCAST_SENT", "player", target, guid, 5555)
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, 5555)
end
ON_TAXI = true; P.map, P.x, P.y = 11, 0.5, 0.5; tick(); ON_TAXI = false
NOW = NOW + 100
open("Rusty Lever", "c0")
check(ns.db.nodes[11] == nil, "opening something that is not a chest records nothing")
open("Battered Chest", "c1")
local chests = ns.db.nodes[11]
check(chests and #chests == 1 and chests[1].kind == "chest" and chests[1].count == 1, "opening a chest records it")
P.x = 0.7
GameTooltip.__shown = true; GameTooltipTextLeft1.__text = "Solid Chest"; GameTooltipTextLeft2.__shown = false
GameTooltip.__scripts.OnShow(GameTooltip); GameTooltip.__shown = false
check(#chests == 2 and chests[2].kind == "chest" and chests[2].seen == 1 and chests[2].approx, "pointing at a chest records a sighting")
P.x = 0.3; SlashCmdList.GATHERLOG("add chest Large Iron Bound Chest")
check(#chests == 3 and chests[3].kind == "chest", "/glog add chest records a chest")
local chestTypes = ns.GetNodeTypes("chest")
local chestZones = ns.RankZones({}, "chest")
check(#chestTypes == 3 and #chestZones == 1 and chestZones[1].mapID == 11, "chests tab lists and ranks only chests")
WorldMapFrame.__shown = true; ns.RefreshPins()
for _, f in ipairs(Frames()) do
    if rawget(f, "node") and ns.NodeProfession(f.node) == "chest" and f.__shown and f.__scripts.OnEnter then f.__scripts.OnEnter(f) end
end

-- rare creatures -----------------------------------------------------------
ON_TAXI = true; P.map, P.x, P.y = 12, 0.5, 0.5; tick(); ON_TAXI = false
NOW = NOW + 100
UNITS.target = { name = "Ordinary Wolf", class = "normal", level = 10 }
Fire("PLAYER_TARGET_CHANGED")
UNITS.target = { name = "Some Player", class = "rare", level = 60, player = true }
Fire("PLAYER_TARGET_CHANGED")
check(ns.db.nodes[12] == nil, "ordinary creatures and players are not recorded as rares")
UNITS.mouseover = { name = "Old Grayfang", class = "rareelite", level = 24 }
Fire("UPDATE_MOUSEOVER_UNIT")
local rares = ns.db.nodes[12]
check(rares and #rares == 1 and rares[1].kind == "rare" and rares[1].seen == 1 and rares[1].approx and rares[1].level == 24 and rares[1].elite, "mousing over a rare records a sighting with its level")
UNITS.nameplate3 = UNITS.mouseover
Fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
check(#rares == 1 and rares[1].seen == 1, "seeing the same rare again straight away is not counted twice")
P.x = 0.52
UNITS.target = { name = "Old Grayfang", class = "rareelite", level = 24, dead = true }
Fire("LOOT_READY")
check(#rares == 1 and rares[1].count == 1 and not rares[1].approx and rares[1].x == 0.52, "looting the dead rare counts as a kill and fixes its position")
Fire("LOOT_OPENED")
check(rares[1].count == 1, "the game's second loot event for the same corpse isn't a second kill"); Fire("LOOT_CLOSED")
UNITS.target = nil
VIGNETTES.v1 = { name = "Silvermane", atlasName = "VignetteKill", x = 0.8, y = 0.2 }
VIGNETTES.v2 = { name = "Glinting Hoard", atlasName = "VignetteLoot", x = 0.3, y = 0.7 }
VIGNETTES.v3 = { name = "Zone Event", atlasName = "VignetteEvent", x = 0.1, y = 0.1 }
Fire("VIGNETTES_UPDATED"); Fire("VIGNETTE_MINIMAP_UPDATED")
check(#rares == 1, "markers are looked at a moment later, once for a burst")
runTimers()
check(#rares == 3 and rares[2].x and not rares[2].approx and not rares[3].approx, "the game's minimap markers are recorded automatically at their exact place")
local byName = {}
for _, n in ipairs(rares) do byName[ns.NodeName(n)] = n end
check(byName.Silvermane.kind == "rare" and byName.Silvermane.x == 0.8 and byName["Glinting Hoard"].kind == "chest" and byName["Zone Event"] == nil, "a kill marker is a rare, a treasure marker is a chest, others are ignored")
local realInfo, looked = C_VignetteInfo.GetVignetteInfo, {}
C_VignetteInfo.GetVignetteInfo = function(guid) looked[guid] = true; return realInfo(guid) end
Fire("VIGNETTES_UPDATED"); runTimers()
C_VignetteInfo.GetVignetteInfo = realInfo
check(#rares == 3 and byName.Silvermane.seen == 1, "a marker is only recorded once")
check(not looked.v3, "a marker that's neither rare nor treasure isn't looked up again")
local rareZones = ns.RankZones({}, "rare")
check(#ns.GetNodeTypes("rare") == 2 and #rareZones == 1 and rareZones[1].nodeCount == 2, "rares tab lists and ranks only rares")
SlashCmdList.GATHERLOG("add rare Test Rare")
WorldMapFrame.__shown = true; ns.RefreshPins(); ns.RefreshMinimapPins()
for _, f in ipairs(Frames()) do
    if rawget(f, "node") and ns.NodeProfession(f.node) == "rare" and f.__shown and f.__scripts.OnEnter then f.__scripts.OnEnter(f) end
end

-- 1. pin filter -------------------------------------------------------------
local function shownPins(test)
    local count = 0
    for _, f in ipairs(Frames()) do
        if rawget(f, "node") and f.__shown and test(f) then count = count + 1 end
    end
    return count
end
local function isHerbMapPin(f) return rawget(f, "label") and ns.NodeProfession(f.node) == "herb" end
local function isHerbMiniPin(f) return rawget(f, "minimapPin") and ns.NodeProfession(f.node) == "herb" end
ns.StopRoute()
ON_TAXI = true; P.map, P.x, P.y = 6, 0.5, 0.5; tick(); ON_TAXI = false
WorldMapFrame.__shown = true; ns.RefreshPins(); ns.RefreshMinimapPins()
check(shownPins(isHerbMapPin) == 3 and shownPins(isHerbMiniPin) >= 1, "herb pins show on both maps by default")
SlashCmdList.GATHERLOG("show herb")
check(shownPins(isHerbMapPin) == 0 and shownPins(isHerbMiniPin) == 0, "/glog show herb hides herb pins on both maps")
check(shownPins(function(f) return rawget(f, "label") and ns.NodeProfession(f.node) == "ore" end) == 1, "other kinds stay visible")
ns.StartRoute(6, { ns.db.nodes[6][1] })
ns.RefreshPins()
check(shownPins(isHerbMapPin) == 1, "a hidden kind still shows the stops of the route being followed")
ns.StopRoute()
SlashCmdList.GATHERLOG("show herb")
check(ns.db.showKinds.herb == true, "the kind can be shown again")

-- 2. skill awareness -------------------------------------------------------
ON_TAXI = true; P.map, P.x, P.y = 13, 0.5, 0.5; tick(); ON_TAXI = false
check(ns.GetSkill("ore") == nil and ns.CanGather("Tin Vein", "ore") == "unknown", "a character without Mining has nothing ruled out")
SKILLS[186] = 40; ns.ForgetProfessions()   -- the game says the skill changed
check(ns.GetSkill("ore") == 40 and ns.GetSkill("herb") == nil, "profession skill is read for the right profession")
NOW = NOW + 100
mine("Copper Vein", "k1", true)
check(ns.db.skills["Copper Vein"].gotAt == 40 and ns.CanGather("Copper Vein", "ore") == "yes", "a successful gather records the skill it was done at")
P.x = 0.6
GameTooltip.GetOwner = function() return nil end
GameTooltip.__shown = true; GameTooltipTextLeft1.__text = "Tin Vein"; GameTooltipTextLeft2.__shown = true; GameTooltipTextLeft2.__text = "Mining"
Fire("UI_ERROR_MESSAGE", 50, "Requires Mining 65")
GameTooltip.__shown = false
local able, need = ns.CanGather("Tin Vein", "ore")
check(able == "no" and need == 65, "a skill error teaches the requirement")
P.x = 0.7; SlashCmdList.GATHERLOG("add Tin Vein")
P.x = 0.5
local skillZone
for _, z in ipairs(ns.RankZones({}, "ore")) do if z.mapID == 13 then skillZone = z end end
check(skillZone.nodeCount == 3 and skillZone.tooHard == 2, "ranking flags the nodes beyond this character's skill")
local tinOnly
for _, z in ipairs(ns.RankZones({ ["Tin Vein"] = true }, "ore")) do if z.mapID == 13 then tinOnly = z end end
check(tinOnly.score == 0, "a zone with only nodes the character cannot gather scores nothing")
SKILLS[186] = 70; ns.ForgetProfessions()   -- the game says the skill changed
check(ns.CanGather("Tin Vein", "ore") == "yes", "with enough skill the node counts again")
SKILLS[186] = nil; ns.ForgetProfessions()   -- the game says the skill changed

-- 4. freshness ---------------------------------------------------------------
ON_TAXI = true; P.map, P.x, P.y = 14, 0.1, 0.5; tick(); ON_TAXI = false
for i = 1, 3 do P.x = 0.1 + i * 0.2; SlashCmdList.GATHERLOG("add Iron Deposit") end
local fresh = ns.db.nodes[14]
ns.db.skipRecentMinutes = 10
check(ns.IsFresh(fresh[1]), "a node gathered just now is fresh")
fresh[2].lastMined = time() - 3600; fresh[3].lastMined = time() - 3600
P.x = 0.3
ns.StartRoute(14, { fresh[1], fresh[2], fresh[3] })
check(select(3, ns.GetRoute()) == 2, "a route starts past a stop gathered a moment ago")
SlashCmdList.GATHERLOG("skip"); SlashCmdList.GATHERLOG("skip")
check(select(3, ns.GetRoute()) == 2, "going round the loop passes the fresh stop by")
ns.db.skipRecentMinutes = 0
check(not ns.IsFresh(fresh[1]), "skipping can be turned off")
ns.db.skipRecentMinutes = 10
check(not ns.IsFresh(ns.db.nodes[8][1]), "skinning spots are never treated as used up")
WorldMapFrame.__shown = true; ns.RefreshPins()
for _, f in ipairs(Frames()) do
    if rawget(f, "label") and rawget(f, "node") and f.__shown then f.__scripts.OnEnter(f) end
end
ns.StopRoute()

-- 5. skinning score ----------------------------------------------------------
ON_TAXI = true; P.map, P.x, P.y = 15, 0.5, 0.5; tick(); ON_TAXI = false
SlashCmdList.GATHERLOG("add skin Rugged Leather")
local camp = ns.db.nodes[15][1]
local function campScore() for _, z in ipairs(ns.RankZones({}, "skin")) do if z.mapID == 15 then return z.score end end end
camp.count = 3; local few = campScore()
camp.count = 50; local many = campScore()
check(many > few * 3, ("a camp with 50 skins outranks one with 3 (%.1f against %.1f)"):format(many, few))

-- 6. data management ---------------------------------------------------------
local text, records = ns.ExportData()
check(text:sub(1, 10) == "GatherLog1" and records > 30, "export produces " .. records .. " records")
check(ns.ImportData("GatherTrail1") ~= nil and ns.ImportData("SomethingElse1") == nil, "text exported under the old name GatherTrail still imports")
local function snapshot()
    local nodes, visits = 0, 0
    for _, list in pairs(ns.db.nodes) do
        for _, n in ipairs(list) do nodes = nodes + 1; visits = visits + n.count + (n.seen or 0) + (n.fails or 0) end
    end
    local flights = 0; for _ in pairs(ns.db.flights) do flights = flights + 1 end
    return nodes, visits, flights, #ns.db.links
end
local n1, v1, f1, l1 = snapshot()
local added, merged, other = ns.ImportData(text)
local n2, v2, f2, l2 = snapshot()
check(added == 0 and merged == n1 and n2 == n1 and v2 == v1 and f2 == f1 and l2 == l1, "importing your own export changes nothing")
local kept = { nodes = ns.db.nodes, flights = ns.db.flights, links = ns.db.links, skills = ns.db.skills }
ns.db.nodes, ns.db.flights, ns.db.links, ns.db.skills = {}, {}, {}, {}
added, merged, other = ns.ImportData(text)
local n3, v3, f3, l3 = snapshot()
check(added == n1 and merged == 0 and n3 == n1 and v3 == v1 and f3 == f1 and l3 == l1, "importing into an empty account restores every record")
check(ns.db.nodes[8][1].mobs["Young Forest Bear"] == 1 and ns.db.nodes[6][1].kind == "herb" and ns.db.skills["Tin Vein"].need == 65, "kinds, creatures and skill notes survive the round trip")
check(ns.ImportData("hello") == nil, "text that is not an export is refused")
local before = ns.CountNodes(6, "herb")
check(before == 3 and ns.DeleteNodes(6, "herb") == 3 and ns.CountNodes(6, "herb") == 0 and ns.CountNodes(6, "ore") == 1, "deleting one kind in one zone leaves the rest")

-- hiding every pin at once ------------------------------------------------------
local function ShownNodePins()
    local count = 0
    for _, f in ipairs(Frames()) do
        if (rawget(f, "node") or rawget(f, "marker")) and f.__shown then count = count + 1 end
    end
    return count
end
SlashCmdList.GATHERLOG("stop")
if ns.db.hidePins then ns.SetPinsHidden(false) end   -- the click-everything test above pressed Hide pins
P.map, P.x, P.y = 1, 0.5, 0.5
WorldMapFrame.__shown = true; ns.RefreshPins(); ns.RefreshMinimapPins()
local shownBefore = ShownNodePins()
local kindsBefore, mapsBefore = ns.db.showKinds.herb, ns.db.showPins
check(shownBefore > 0, "pins are shown to begin with (" .. shownBefore .. ")")
mb.__scripts.OnClick(mb, "RightButton")
check(ns.db.hidePins and ShownNodePins() == 0, "right-click on the minimap button hides every pin on both maps")
check(ns.db.showKinds.herb == kindsBefore and ns.db.showPins == mapsBefore, "without changing the per-map or per-kind settings")
mb.__scripts.OnEnter(mb)
SlashCmdList.GATHERLOG("route")
WorldMapFrame.__shown = true; ns.RefreshPins(); ns.RefreshMinimapPins()
local _, hiddenRoute = ns.GetRoute()
check(hiddenRoute and ShownNodePins() > 0, "a route being followed still shows its stops while pins are hidden")
SlashCmdList.GATHERLOG("stop")
ns.RefreshPins(); ns.RefreshMinimapPins()
check(ShownNodePins() == 0, "and they go again when the route stops")
SlashCmdList.GATHERLOG("hide")
check(not ns.db.hidePins and ShownNodePins() == shownBefore, "/glog hide brings back exactly the pins there were")
GatherLog_TogglePins()
check(ns.db.hidePins, "the key binding hides them")
if not GatherLogWindow:IsShown() then SlashCmdList.GATHERLOG("") end
local pinsButton
for _, f in ipairs(Frames()) do
    local label = rawget(f, "label")
    if label and (label.__text == "Show pins" or label.__text == "Hide pins") and f.__scripts.OnClick then pinsButton = f end
end
check(pinsButton and pinsButton.label.__text == "Show pins", "the window's header button says Show pins while they are hidden")
pinsButton.__scripts.OnClick(pinsButton, "LeftButton")
check(not ns.db.hidePins and pinsButton.label.__text == "Hide pins" and ShownNodePins() == shownBefore, "and one click on it shows them again")
SlashCmdList.GATHERLOG("")
WorldMapFrame.__shown = false

-- pins only for this character's professions -----------------------------------
ON_TAXI = true; P.map, P.x, P.y = 41, 0.5, 0.5; tick(); ON_TAXI = false
NOW = NOW + 100
for kind, name in pairs({ ore = "Copper Vein", herb = "Peacebloom", fish = "Floating Wreckage", skin = "Light Leather", chest = "Battered Chest" }) do
    P.x = P.x + 0.05
    SlashCmdList.GATHERLOG("add " .. kind .. " " .. name)
end
P.x = 0.5
local function ShownKinds()
    local kinds = {}
    for _, f in ipairs(Frames()) do
        local node = rawget(f, "node")
        if node and f.__shown then kinds[ns.NodeProfession(node)] = true end
    end
    return kinds
end
local function Redraw() ns.ForgetProfessions(); ns.RefreshPins(); ns.RefreshMinimapPins() end
WorldMapFrame.__shown = true
Redraw()
local all = ShownKinds()
check(all.ore and all.herb and all.fish and all.skin and all.chest, "with the limit off every kind has pins")
SKILLS = {}
SlashCmdList.GATHERLOG("mine")
Redraw()
local none = ShownKinds()
check(ns.db.onlyMyProfessions and not none.ore and not none.herb and not none.fish and not none.skin,
    "a character without professions sees no ore, herb, fishing or skinning pins")
check(none.chest, "chests are shown to everyone")
SKILLS[182] = 1; ns.ForgetProfessions()   -- the game says the skill changed
Redraw()
local herbalist = ShownKinds()
check(herbalist.herb and not herbalist.ore and herbalist.chest, "learning Herbalism shows herb pins, and still no ore")
-- that herbalist still records ore it walks past, for the miners on the account
GameTooltip.GetOwner = function() return nil end
GameTooltip.__shown = true; GameTooltipTextLeft1.__text = "Tin Vein"; GameTooltipTextLeft2.__shown = true; GameTooltipTextLeft2.__text = "Requires Mining"
P.x = 0.9; NOW = NOW + 10
GameTooltip.__scripts.OnShow(GameTooltip)
GameTooltip.__shown = false; GameTooltipTextLeft2.__shown = false
local tinSeen
for _, node in ipairs(ns.db.nodes[41]) do if ns.NodeName(node) == "Tin Vein" then tinSeen = node end end
check(tinSeen and tinSeen.seen == 1, "a character without Mining still records the ore it points at, though it is not shown")
SKILLS[186] = 1; ns.ForgetProfessions()   -- the game says the skill changed
Redraw()
check(ShownKinds().ore, "a miner on the account sees it")
SKILLS[186] = nil; ns.ForgetProfessions()   -- the game says the skill changed
-- a route still shows its stops
SKILLS = {}
SlashCmdList.GATHERLOG("route")
Redraw()
check(ShownKinds().ore, "the stops of a route being followed are shown even without the profession")
SlashCmdList.GATHERLOG("stop")
SlashCmdList.GATHERLOG("mine")
Redraw()
check(not ns.db.onlyMyProfessions and ShownKinds().ore, "/glog mine turns the limit off again")
WorldMapFrame.__shown = false
SKILLS = {}

-- 3. options page ------------------------------------------------------------
if not GatherLogWindow:IsShown() then SlashCmdList.GATHERLOG("") end
OWN_WINDOW = GatherLogWindow     -- other copies of the addon are loaded further on
local toggles = 0
ns.ToggleSettings(GatherLogWindow, 41)
for _, f in ipairs(Frames()) do
    if rawget(f, "Refresh") and f.__scripts.OnClick and not rawget(f, "items") then
        f.__scripts.OnClick(f, "LeftButton"); f.__scripts.OnClick(f, "LeftButton"); toggles = toggles + 1
    end
end
check(toggles == 24, "every options checkbox toggles and toggles back (" .. toggles .. ")")
check(ns.db.showPins and ns.db.showMinimapPins and ns.db.beacon and ns.db.sound and ns.db.minimapDetect and ns.db.showKinds.rare
    and not ns.db.quiet and not ns.db.navHidden and not ns.db.navLocked and ns.db.showMapNotes and ns.db.showMinimapNotes,
    "options are back where they started")
-- every button on the page and in the export dialog
local pressed = 0
for _, f in ipairs(Frames()) do
    if rawget(f, "label") and not rawget(f, "node") and f.__scripts.OnClick and f.__shown and f.label.__text
        and f.label.__text ~= "Start route" and f.label.__text ~= "Options" then
        f.__scripts.OnClick(f, "LeftButton"); pressed = pressed + 1
    end
end
check(pressed >= 6, "options and data buttons run without error (" .. pressed .. ")")
ns.ToggleSettings(GatherLogWindow, 41)
if GatherLogWindow:IsShown() then SlashCmdList.GATHERLOG("") end
ns.db.skipRecentMinutes = 10

-- zone level ranges -------------------------------------------------------
local lo, hi, source = ns.GetZoneLevels(2)
check(lo == 30 and hi == 40 and source == "game", "the game's own level range is used when it gives one")
lo, hi, source = ns.GetZoneLevels(1436)
check(lo == 10 and hi == 20 and source == "book", "a zone the game says nothing about falls back to the original game's range")
check(ns.GetZoneLevels(2521) == nil, "a new zone with nothing seen in it has no range")
ON_TAXI = true; P.map, P.x, P.y = 2521, 0.5, 0.5; tick(); ON_TAXI = false
local function see(name, level, extra)
    UNITS.mouseover = { name = name, guid = name, class = "normal", level = level }
    for key, value in pairs(extra or {}) do UNITS.mouseover[key] = value end
    Fire("UPDATE_MOUSEOVER_UNIT")
end
for i = 1, 14 do see("Boar " .. i, 12 + i % 5) end
check(ns.GetZoneLevels(2521) == nil, "a handful of creatures is not enough to go on")
see("Stormwind Guard", 55, { friendly = true })
see("Some Player", 60, { player = true })
see("Rabbit", 1, { class = "trivial" })
see("Boar 1", 12)   -- already counted
check(ns.GetZoneLevels(2521) == nil, "guards, players, critters and repeats are not counted")
for i = 15, 30 do see("Wolf " .. i, 12 + i % 5) end
see("Stray Elite", 40, { class = "elite" })
lo, hi, source = ns.GetZoneLevels(2521)
check(lo == 12 and hi == 16 and source == "seen", ("enough creatures give a range, and one stray does not stretch it (%s-%s)"):format(tostring(lo), tostring(hi)))
SlashCmdList.GATHERLOG("add Copper Vein")
local learned
for _, z in ipairs(ns.RankZones({}, "ore")) do if z.mapID == 2521 then learned = z end end
check(learned and learned.minLevel == 12 and learned.levelSource == "seen" and not learned.tooHigh, "the ranking uses the learned range")
SlashCmdList.GATHERLOG("zone")
local exported = ns.ExportData()
ns.db.zones[2521].mobLevels = nil
ns.ImportData(exported)
lo, hi = ns.GetZoneLevels(2521)
check(lo == 12 and hi == 16, "creature levels survive export and import")
UNITS.mouseover = nil

-- Riding past nodes: every character that points at one, or walks up to
-- one, records it for the whole account.
ON_TAXI = true; P.map, P.x, P.y = 31, 0.1, 0.5; tick(); ON_TAXI = false
NOW = NOW + 100
GameTooltip.__shown = true; GameTooltipTextLeft2.__shown = true; GameTooltipTextLeft2.__text = "Requires Mining"
local passed = {}
for i = 1, 4 do
    P.x = 0.1 + i * 0.1   -- 100 yards on each second, mounted
    NOW = NOW + 1
    GameTooltipTextLeft1.__text = "Copper Vein"
    GameTooltip.__scripts.OnShow(GameTooltip)
end
check(ns.db.nodes[31] and #ns.db.nodes[31] == 4, "riding past four Copper Veins a second apart records all four")
local firstVein = ns.db.nodes[31][1]
P.x = 0.2; NOW = NOW + 1; GameTooltip.__scripts.OnShow(GameTooltip); GameTooltip.__scripts.OnShow(GameTooltip)
check(#ns.db.nodes[31] == 4 and firstVein.seen == 1, "pointing at the same vein again does not count it twice")
GameTooltip.__shown = false; GameTooltipTextLeft2.__shown = false

check(ns.ClassifyNodeName("Wilted Peacebloom") == "herb" and ns.ClassifyNodeName("Stunted Silverleaf") == "herb",
    "Forever's low-level herbs are known by the classic name inside theirs")
check(ns.ClassifyNodeName("Peacebloomer") == nil and ns.ClassifyNodeName("Mailbox") == nil, "a name only containing part of a herb's word is not a herb")

-- Every classic gathering node is recognised by its name alone, which is
-- all the minimap and the interact highlight give.
local everyNode = {
    ore = { "Copper Vein", "Tin Vein", "Silver Vein", "Iron Deposit", "Gold Vein", "Mithril Deposit",
        "Truesilver Deposit", "Dark Iron Deposit", "Small Thorium Vein", "Rich Thorium Vein",
        "Incendicite Mineral Vein", "Lesser Bloodstone Deposit", "Indurium Mineral Vein",
        "Ooze Covered Silver Vein", "Ooze Covered Gold Vein", "Ooze Covered Mithril Deposit",
        "Ooze Covered Truesilver Deposit", "Ooze Covered Thorium Vein", "Ooze Covered Rich Thorium Vein" },
    herb = { "Peacebloom", "Silverleaf", "Earthroot", "Mageroyal", "Briarthorn", "Stranglekelp", "Bruiseweed",
        "Wild Steelbloom", "Grave Moss", "Kingsblood", "Liferoot", "Fadeleaf", "Goldthorn", "Khadgar's Whisker",
        "Wintersbite", "Firebloom", "Purple Lotus", "Arthas' Tears", "Sungrass", "Blindweed", "Ghost Mushroom",
        "Gromsblood", "Golden Sansam", "Dreamfoil", "Mountain Silversage", "Plaguebloom", "Icecap", "Black Lotus",
        "Wilted Peacebloom", "Stunted Silverleaf" },
    fish = { "Floating Wreckage", "Oily Blackmouth School", "Lesser Oily Blackmouth School", "Firefin Snapper School",
        "Lesser Firefin Snapper School", "Sagefish School", "Lesser Sagefish School", "Greater Sagefish School",
        "School of Deviate Fish", "Stonescale Eel Swarm", "Patch of Elemental Water", "Floating Debris",
        "Schooner Wreckage", "Waterlogged Wreckage", "Bloodsail Wreckage", "Mixed Ocean School" },
    chest = { "Battered Chest", "Tattered Chest", "Solid Chest", "Large Battered Chest", "Large Solid Chest",
        "Large Iron Bound Chest", "Large Mithril Bound Chest", "Mithril Bound Trunk", "Giant Clam", "Practice Lockbox",
        "Battered Footlocker", "Dented Footlocker", "Mossy Footlocker", "Scarlet Footlocker" },
}
local misread = {}
for kind, names in pairs(everyNode) do
    for _, name in ipairs(names) do
        local got = ns.ClassifyNodeName(name)
        if got ~= kind then misread[#misread + 1] = ("%s -> %s"):format(name, tostring(got)) end
    end
end
check(#misread == 0, "every classic ore, herb, fishing pool and chest is known by name: " .. table.concat(misread, "; "))

-- the interact highlight, with no cursor on the node
P.x = 0.8; NOW = NOW + 1
UNITS.softinteract = { name = "Wilted Peacebloom", guid = "GameObject-0-1-2-3" }
do
    local watching = 0
    for _, f in ipairs(Frames()) do
        if rawget(f, "skinWatcher") then
            for _, event in ipairs({ "PLAYER_SOFT_INTERACT_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "LOOT_CLOSED" }) do
                if f.__events[event] then watching = watching + 1 end
            end
        end
    end
    check(watching == 4, "skins: the game's four events are listened to: " .. watching)
end
Fire("PLAYER_SOFT_INTERACT_CHANGED", "", "GameObject-0-1-2-3")
local walkedUp
for _, node in ipairs(ns.db.nodes[31]) do if ns.NodeName(node) == "Wilted Peacebloom" then walkedUp = node end end
check(walkedUp and walkedUp.kind == "herb" and walkedUp.seen == 1 and walkedUp.approx, "walking up to a herb records it, with no cursor on it")
Fire("PLAYER_SOFT_INTERACT_CHANGED", "", "GameObject-0-1-2-3")
check(walkedUp.seen == 1 and #ns.db.nodes[31] == 5, "the highlight flickering on the same herb counts once")
Fire("UI_ERROR_MESSAGE", 50, "Requires Herbalism")
check(walkedUp.fails == 1, "using it with the interact key without Herbalism counts as a failed attempt")
UNITS.softinteract = { name = "Stormwind Guard", guid = "Creature-0-1-2-3" }
Fire("PLAYER_SOFT_INTERACT_CHANGED", "", "Creature-0-1-2-3")
UNITS.softinteract = { name = "Mailbox", guid = "GameObject-0-9" }
Fire("PLAYER_SOFT_INTERACT_CHANGED", "", "GameObject-0-9")
check(#ns.db.nodes[31] == 5, "a highlighted creature, or an object that is not a node, records nothing")
UNITS.softinteract = nil
Fire("PLAYER_SOFT_INTERACT_CHANGED", "GameObject-0-9", "")
check(#ns.db.nodes[31] == 5, "the highlight going away records nothing")

-- the window's profession tabs
if not GatherLogWindow:IsShown() then SlashCmdList.GATHERLOG("") end
local tabClicks = 0
for _, f in ipairs(Frames()) do
    if rawget(f, "selected") and not rawget(f, "item") and f.__scripts.OnClick and f.__shown then
        f.__scripts.OnClick(f, "LeftButton"); tabClicks = tabClicks + 1
    end
end
check(tabClicks == 6, "all six tabs switch without error")
SlashCmdList.GATHERLOG("")

io.write("--- chat output sample ---\n"); for i = 1, math.min(8, #PRINTED) do io.write("  ", PRINTED[i], "\n") end

-- The controller's B button closes the addon's windows while they are shown.
do
    local bound = {}
    SetOverrideBinding = function(owner, _, key, command) bound[owner] = { key = key, command = command } end
    ClearOverrideBindings = function(owner) bound[owner] = nil end
    local w = CreateFrame("Frame", "PadCloseTestWindow", UIParent)
    w.HookScript = function(self, event, fn)
        local previous = self.__scripts[event]
        self.__scripts[event] = previous and function(...) previous(...); fn(...) end or fn
    end
    w:Hide()
    ns.CloseWithPadB(w, "PadCloseTestWindow")
    w:Show(); w.__scripts.OnShow(w)
    check(bound[w] and bound[w].key == "PAD2" and bound[w].command == "CLICK PadCloseTestWindowPadClose:LeftButton",
        "while a window is shown, the controller's B button is set to close it")
    w.padClose.__scripts.OnClick(w.padClose)
    check(not w:IsShown(), "pressing B closes it")
    w.__scripts.OnHide(w)
    check(bound[w] == nil, "and B gets its usual job back once it is closed")
end

-- When a fight starts, B is handed back at once, even with the window open.
do
    local bound = {}
    SetOverrideBinding = function(owner, _, key) bound[owner] = key end
    ClearOverrideBindings = function(owner) bound[owner] = nil end
    local w = CreateFrame("Frame", "PadFightTestWindow", UIParent)
    w.HookScript = function(self, event, fn)
        local previous = self.__scripts[event]
        self.__scripts[event] = previous and function(...) previous(...); fn(...) end or fn
    end
    w.GetName = function() return "PadFightTestWindow" end
    w:Hide()
    ns.CloseWithPadB(w, "PadFightTestWindow")
    w:Show(); w.__scripts.OnShow(w)
    check(bound[w] == "PAD2", "with the window open, B closes it")
    Fire("PLAYER_REGEN_DISABLED")
    check(bound[w] == nil, "when a fight starts, B is handed back at once")
    Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 12 do ns.DPad.WaitTick(nil, 0.1) end   -- thumbs still for a second
    check(bound[w] == "PAD2", "and borrowed again once the fight is over")
    -- Looting mid-fight: B was handed back already; no binding call now
    -- (the game refuses it in a fight and says "Interface action failed").
    Fire("PLAYER_REGEN_DISABLED"); IN_COMBAT = true
    local calls = 0
    local clear = ClearOverrideBindings
    ClearOverrideBindings = function(owner) calls = calls + 1; clear(owner) end
    Fire("LOOT_OPENED")
    check(calls == 0, "looting in a fight doesn't touch the bindings")
    Fire("LOOT_CLOSED"); IN_COMBAT = false; Fire("PLAYER_REGEN_ENABLED")
    ClearOverrideBindings = clear
    for _ = 1, 12 do ns.DPad.WaitTick(nil, 0.1) end
    check(bound[w] == "PAD2", "after the fight and the loot, B closes the window again")
    w:Hide(); w.__scripts.OnHide(w)
end

-- 0.22.0 ----------------------------------------------------------------------
local function closeWindow() if ns.IsWindowShown() then SlashCmdList.GATHERLOG("") end end
local function printedSince(before, text)
    for i = before + 1, #PRINTED do
        if PRINTED[i]:find(text, 1, true) then return true end
    end
    return false
end
local function labelled(text)
    for _, f in ipairs(Frames()) do
        local label = rawget(f, "label")
        if label and label.__text == text and f.__scripts.OnClick then return f end
    end
end
ns.db.skipRecentMinutes = 0
closeWindow()
SlashCmdList.GATHERLOG("stop")

-- Finds in a banner (the default since 0.24.0), or in chat.
do
    ON_TAXI = true; P.map, P.x, P.y = 61, 0.5, 0.5; tick(); ON_TAXI = false
    check(ns.db.findBanner, "finds go to the banner by default")
    local before = #PRINTED
    SlashCmdList.GATHERLOG("add Silverleaf")
    check(#PRINTED == before and GatherLogFindBanner and GatherLogFindBanner:IsShown()
        and GatherLogFindBanner.text:GetText():find("Silverleaf", 1, true), "a find shows in the banner, not in chat")
    GatherLogFindBanner.__scripts.OnUpdate(GatherLogFindBanner, 6)
    check(not GatherLogFindBanner:IsShown(), "and fades after a few seconds")
    -- AltGlance's craft plan card in the same place.
    local function At(frame, left, bottom, width, height)
        frame.GetLeft = function() return left end
        frame.GetRight = function() return left + width end
        frame.GetBottom = function() return bottom end
        frame.GetTop = function() return bottom + height end
    end
    local banner, card = GatherLogFindBanner, CreateFrame("Frame")
    ns.db.findBannerPosition = { "LEFT", "LEFT", 18, 69 }
    AltGlancePlanCard = card
    At(banner, 18, 500, 360, 26)
    At(card, 24, 480, 340, 100)
    card:Show()
    ns.ShowFind("Spotted Copper Vein.")
    check(banner.__point[1] == "TOPLEFT" and banner.__point[2] == card and banner.__point[3] == "BOTTOMLEFT", "under the craft plan card when that would cover it")
    check(ns.db.findBannerPosition[1] == "LEFT" and ns.db.findBannerPosition[4] == 69, "the player's own place stays saved")
    At(card, 24, 10, 340, 600)
    ns.ShowFind("Spotted Copper Vein.")
    check(banner.__point[1] == "BOTTOMLEFT" and banner.__point[2] == card, "above it when there's no room under it")
    At(card, 24, 100, 340, 100)
    ns.ShowFind("Spotted Copper Vein.")
    check(banner.__point[1] == "LEFT" and banner.__point[5] == 69, "a card elsewhere on the screen moves nothing")
    At(card, 24, 480, 340, 100)
    card:Hide()
    ns.ShowFind("Spotted Copper Vein.")
    check(banner.__point[1] == "LEFT" and banner.__point[5] == 69, "back in its own place once the card is closed")
    AltGlancePlanCard, ns.db.findBannerPosition = nil, nil
    ns.ShowFind("Spotted Copper Vein.")
    check(banner.__point[1] == "TOP", "without AltGlance nothing changes")
    SlashCmdList.GATHERLOG("banner")
    check(not ns.db.findBanner, "/glog banner puts finds back in chat")
    ns.db.nodes[61] = nil
end

-- The quiet switch: finds are still recorded, but say nothing in chat.
do
    ON_TAXI = true; P.map, P.x, P.y = 61, 0.5, 0.5; tick(); ON_TAXI = false
    local before = #PRINTED
    SlashCmdList.GATHERLOG("add Copper Vein")
    check(#PRINTED == before + 1, "a find prints a line in chat")
    SlashCmdList.GATHERLOG("quiet")
    check(ns.db.quiet, "/glog quiet turns quiet on")
    before = #PRINTED
    P.x = 0.6
    SlashCmdList.GATHERLOG("add Tin Vein")
    NOW = NOW + 200; P.x = 0.5
    SlashCmdList.GATHERLOG("add Copper Vein")
    check(#PRINTED == before and #ns.db.nodes[61] == 2,
        "with quiet on, finds are still recorded but print nothing")
    SlashCmdList.GATHERLOG("stop")
    check(#PRINTED == before + 1, "answers to commands still show while quiet")
    local bestMap = C_Map.GetBestMapForUnit
    C_Map.GetBestMapForUnit = function() return nil end
    before = #PRINTED
    SlashCmdList.GATHERLOG("add Copper Vein")
    C_Map.GetBestMapForUnit = bestMap
    check(printedSince(before, "Could not read your position"), "and so do errors")
    SlashCmdList.GATHERLOG("quiet")
    check(not ns.db.quiet, "/glog quiet turns it off again")
end

-- A route follows one kind at a time.
do
    ON_TAXI = true; P.map, P.x, P.y = 62, 0.5, 0.5; tick(); ON_TAXI = false
    for i, add in ipairs({ "Copper Vein", "Tin Vein", "herb Peacebloom", "herb Silverleaf", "herb Earthroot", "chest Battered Chest" }) do
        P.x = 0.1 * i
        SlashCmdList.GATHERLOG("add " .. add)
    end
    P.x = 0.5
    SKILLS = { [182] = 1 }; ns.ForgetProfessions()
    local function onlyKind(r, kind)
        for _, node in ipairs(r) do if ns.NodeProfession(node) ~= kind then return false end end
        return true
    end
    local before = #PRINTED
    SlashCmdList.GATHERLOG("route")
    local _, r, _, kind = ns.GetRoute()
    check(kind == "herb" and #r == 3 and onlyKind(r, "herb"), "a herbalist's /glog route follows only the herbs")
    check(printedSince(before, "/glog route ore"), "and says how to route another kind")
    SlashCmdList.GATHERLOG("route ore")
    _, r, _, kind = ns.GetRoute()
    check(kind == "ore" and #r == 2 and onlyKind(r, "ore"), "/glog route ore follows only the ore")
    SlashCmdList.GATHERLOG("route chests")
    _, r, _, kind = ns.GetRoute()
    check(kind == "chest" and #r == 1, "/glog route chests follows only the chests")
    before = #PRINTED
    SlashCmdList.GATHERLOG("route fishing")
    _, r, _, kind = ns.GetRoute()
    check(kind == "chest" and printedSince(before, "No fishing pools recorded"), "a kind with no records here says so and leaves the route alone")
    before = #PRINTED
    SlashCmdList.GATHERLOG("route bananas")
    check(printedSince(before, "no route for"), "a word that is not a kind is explained")
    SlashCmdList.GATHERLOG("route herbs 1")
    _, r, _, kind = ns.GetRoute()
    check(kind == "herb" and #r == 3, "a kind and a number of visits together")
    SKILLS = {}; ns.ForgetProfessions()
    ns.SelectWindowTab("chest")
    SlashCmdList.GATHERLOG("")
    SlashCmdList.GATHERLOG("route")
    _, r, _, kind = ns.GetRoute()
    check(kind == "chest", "while the window is open, its tab decides the kind")
    closeWindow()
    ns.SelectWindowTab("ore")
    SKILLS = { [186] = 1 }; ns.ForgetProfessions()
    GatherLog_RouteZone()
    _, r, _, kind = ns.GetRoute()
    check(kind == "ore" and #r == 2, "the Route this zone key binding follows a miner's ore")
    local index = select(3, ns.GetRoute())
    GatherLog_SkipStop()
    check(select(3, ns.GetRoute()) ~= index, "the Skip key binding skips a stop")
    GatherLog_StopRoute()
    check(ns.GetRoute() == nil, "the Stop key binding stops the route")
    -- "How to use": first, once, for a new player (HowTo.lua).
    do
    local page
    local function Heads() local all = {} for _, s in ipairs(page.steps) do local t = s.head:GetText() if t and t ~= "" then all[#all + 1] = t end end return table.concat(all, " / ") end
    local function Close() page:Hide(); page.__scripts.OnHide(page) end      -- the game says so when a window closes
        check(not ns.db.howToDue, "how to use: nothing by itself for players who had GatherLog")
        ns.db.howToDue = true
        IN_COMBAT = true
        ns.ToggleWindow()
        check(ns.IsWindowShown() and ns.db.howToDue, "how to use: not in a fight")
        ns.ToggleWindow()
        IN_COMBAT = false
        ns.ToggleWindow()
        page = ns.howToPage
        check(page and page:IsShown() and not ns.IsWindowShown() and not ns.db.howToDue, "how to use: first, before the window")
        check(Heads() == "Play as you always do / Choose where to go / Press Start / A place worth remembering?", "how to use: its steps: " .. Heads())
        check(page.steps[3].text:GetText():find("Skip and Stop are on", 1, true), "how to use: with a mouse, where Skip and Stop are")
        Close()
        check(ns.IsWindowShown(), "how to use: Got it goes on to the window")
        local padUI, nodes = ns.PadHints.PadUI, ns.db.nodes
        ns.PadHints.PadUI = function() return true end
        ns.db.nodes = {}
        GatherLogWindow.how.__scripts.OnClick(GatherLogWindow.how)
        check(page:IsShown() and page.steps[2].text:GetText():find("^After your first finds: pick") and page.steps[3].text:GetText():find("press Use panel", 1, true),
            "how to use: nothing found yet, and with a controller, it says so")
        ns.PadHints.PadUI, ns.db.nodes = padUI, nodes
        Close()
        ns.ToggleWindow()
    end
    -- "Where should I go?", the first page (Where.lua).
    do
        local keep = { ns.db.nodes, ns.HasProfession, ns.CanGather, ns.db.zones }
        if ns.IsWindowShown() then ns.ToggleWindow() end
        ns.StopRoute()
        local function Node(name, kind, x, y, count) return { x = x, y = y, names = { [name] = 1 }, kind = kind, count = count or 3, first = 1, last = 1, lastSeen = 1, seen = 1 } end
        local skills = { ore = true, herb = true, fish = true }
        ns.HasProfession = function(kind) return not ns.KINDS[kind].skill or skills[kind] == true end
        ns.CanGather = function(name) return name == "Mithril Deposit" and "no" or "yes" end
        P.map, P.x, P.y = 1, 0.5, 0.5
        ns.db.nodes = { [1] = { Node("Copper Vein", "ore", 0.5, 0.52), Node("Copper Vein", "ore", 0.52, 0.5), Node("Tin Vein", "ore", 0.53, 0.52),
                Node("Mithril Deposit", "ore", 0.1, 0.1), Node("Battered Chest", "chest", 0.5, 0.51, 9), Node("Light Leather", "skin", 0.5, 0.5, 9) },
            [2] = { Node("Peacebloom", "herb", 0.5, 0.5), Node("Mithril Deposit", "ore", 0.5, 0.5) } }
        local function Look() for _ = 1, 10 do ns.WhereStep() end end
        ns.ToggleWindow()
        local page, big, rows, more = ns.WherePage()
        check(ns.IsWhereShown() and not ns.IsListShown(), "where: the window opens on it")
        check(big.title:GetText() == "Looking...", "where: says it is looking, one kind a frame")
        Look()
        check(more.head:GetText() == "Where should I go?" and big.title:GetText() == "Mine ore in " .. ns.MapName(1), "where: one suggestion: " .. tostring(big.title:GetText()))
        check(big.spots:GetText() == "3 spots: Copper Vein and Tin Vein", "where: only what the character can gather: " .. big.spots:GetText())
        check(big.trip:GetText() == "You're already there.", "where: and how far")
        check(rows[1].place and rows[1].place.kind == "herb" and rows[1].title:GetText() == "Pick herbs in " .. ns.MapName(2), "where: then the other profession")
        check(rows[1].detail:GetText():find("angerous", 1, true) and rows[1].detail:GetText():find("other faction", 1, true), "where: with a warning in words: " .. rows[1].detail:GetText())
        check(rows[2].place and rows[2].place.kind == "chest" and not rows[3]:IsShown(), "where: chests after them, skins not without Skinning")
        check(more.missing:GetText():find("fishing pools", 1, true), "where: names what has no places yet")
        check(ns.whereBottom <= 438, "where: fits the window: " .. ns.whereBottom)
        check(big.start.yRank == 3 and big.start.label:GetText() == "Start", "where: Y presses Start")
        check(ns.DefaultKind() == "ore", "where: a typed route follows the profession, not a hidden tab")
        big.start.__scripts.OnClick(big.start)
        local map, route, _, kind = ns.GetRoute()
        check(map == 1 and kind == "ore" and #route == 3 and not ns.IsWindowShown(), "where: Start starts it and closes the window, " .. #route)
        ns.ToggleWindow(); Look()
        check(more.head:GetText():find("On your way: stop %d of 3") and more.stop:IsShown() and big.start.label:GetText() == "Start again", "where: on a route it says how far along")
        rows[1].start.__scripts.OnClick(rows[1].start)
        check(select(4, ns.GetRoute()) == "herb", "where: another place starts at once")
        ns.ToggleWindow(); Look()
        check(big.start.label:GetText() == "Go here instead", "where: another place would replace it")
        more.stop.__scripts.OnClick(more.stop); Look()
        check(ns.GetRoute() == nil and more.head:GetText() == "Where should I go?" and not more.stop:IsShown(), "where: Stop route")
        check(GatherLogWindow.padFirst() == big.start, "where: the controller's cursor starts on Start")
        check(ns.PlaceTrip({ name = "Westfall", via = "cross into Elwynn Forest, cross into Westfall" }) == "Walk through Elwynn Forest.", "where: the way there in plain words")
        check(ns.PlaceTrip({ name = "Westfall", via = "cross into Westfall" }) == "It's the next zone over.", "where: the zone next door")
        check(ns.PlaceTrip({ name = "Westfall", via = "fly to Sentinel Hill" }) == "Fly to Sentinel Hill.", "where: a flight is said as it is")
        do
            local fish = { kind = "fish", nodeCount = 2, score = 9 }
            local chests = { kind = "chest", nodeCount = 9, score = 1 }
            local ores = { kind = "ore", nodeCount = 20, score = 0.5 }
            local list = ns.SortPlaces({ fish, chests, ores })
            check(list[1] == ores and list[2] == chests and list[3] == fish, "where: two fishing pools don't beat nine chests, a real ore zone does")
        end
        -- Large text: nothing below the page's end.
        do
            local all = { big.title, big.spots, big.trip, more.missing }
            for _, row in ipairs(rows) do all[#all + 1] = row.title; all[#all + 1] = row.detail end
            for _, label in ipairs(all) do label.GetStringHeight = function() return 34 end end
            ns.RefreshWhere(); Look()
            check(ns.whereBottom <= 438 and rows[1]:IsShown(), "where: large text stays on the page: " .. ns.whereBottom)
            for _, label in ipairs(all) do label.GetStringHeight = nil end
            ns.RefreshWhere(); Look()
        end
        -- All places and back.
        more.all.__scripts.OnClick(more.all)
        check(GatherLogWindow.padFirst() ~= big.start and GatherLogWindow.padFirst() ~= nil, "where: on the lists, the cursor starts on a place")
        check(ns.IsListShown() and not ns.IsWhereShown() and GatherLogWindow.padHints().close == "Back", "where: All places shows the lists")
        check(GatherLogWindow.padBack() == true and ns.IsWhereShown(), "where: B goes back to it")
        check(GatherLogWindow.padBack() == false and GatherLogWindow.padHints().close == nil, "where: then B closes the window")
        ns.OpenNotes()
        check(ns.IsNotesPageShown() and not ns.IsWhereShown(), "where: gone while the notes are up")
        check(GatherLogWindow.padBack() == true and ns.IsWhereShown(), "where: back after them")
        ns.ShowOptionsPage()
        check(not ns.IsWhereShown(), "where: gone while the options are up")
        ns.ToggleWindow()
        -- Every opening puts the cursor on Start, not only the first one.
        do
            local start, asked = ns.DPad.Start, {}
            ns.DPad.Start = function(w) asked[#asked + 1] = w.padFirst() or "nothing" end
            for turn = 2, 4 do
                asked = {}
                ns.ToggleWindow(); Look()
                check(#asked == 1 and asked[1] == big.start, "where: opening number " .. turn .. " puts the cursor on Start, " .. #asked)
                ns.RefreshWhere(); Look()
                check(#asked == 1, "where: gathering with the window open leaves the cursor alone")
                ns.ToggleWindow()
            end
            ns.DPad.Start = start
        end
        -- Nothing found yet.
        ns.db.nodes = {}
        ns.ToggleWindow(); Look()
        check(big.title:GetText() == "No places yet" and not big.start:IsShown() and not rows[1]:IsShown() and big.spots:GetText():find("Just play", 1, true), "where: a new player reads what to do")
        ns.ToggleWindow()
        -- Only what is beyond this character's skill: not suggested.
        ns.db.nodes = { [1] = { Node("Mithril Deposit", "ore", 0.5, 0.5) } }
        ns.ToggleWindow(); Look()
        check(big.title:GetText() == "No places yet", "where: nothing it can't gather")
        ns.ToggleWindow()
        ns.db.nodes, ns.HasProfession, ns.CanGather, ns.db.zones = unpack(keep, 1, 4)
        ns.StopRoute()
    end
    GatherLog_ToggleWindow()
    check(ns.IsWindowShown(), "the Open key binding opens the window")
    GatherLog_ToggleWindow()
    check(BINDING_NAME_GATHERLOG_OPEN and BINDING_NAME_GATHERLOG_ROUTE and BINDING_NAME_GATHERLOG_SKIP
        and BINDING_NAME_GATHERLOG_STOP and BINDING_NAME_GATHERLOG_TOGGLEPINS, "every key binding has a name")
    local xml = assert(io.open(ADDON_DIR .. "/Bindings.xml", "r")); local bindings = xml:read("*a"); xml:close()
    for name, fn in pairs({ OPEN = "GatherLog_ToggleWindow", ROUTE = "GatherLog_RouteZone", SKIP = "GatherLog_SkipStop",
        STOP = "GatherLog_StopRoute", TOGGLEPINS = "GatherLog_TogglePins" }) do
        check(bindings:find('name="GATHERLOG_' .. name .. '"', 1, true) and bindings:find(fn .. "()", 1, true) and type(_G[fn]) == "function",
            "Bindings.xml has GATHERLOG_" .. name .. " calling " .. fn)
    end
    SKILLS = {}; ns.ForgetProfessions()
end

-- Forgetting the nearest record: one kind, two presses, and undo.
do
    ON_TAXI = true; P.map, P.x, P.y = 63, 0.5, 0.5; tick(); ON_TAXI = false
    SlashCmdList.GATHERLOG("add Copper Vein")
    P.x = 0.505
    SlashCmdList.GATHERLOG("add herb Peacebloom")
    local nodes = ns.db.nodes[63]
    local ore = nodes[1]
    SKILLS = { [186] = 1 }; ns.ForgetProfessions()
    local before = #PRINTED
    SlashCmdList.GATHERLOG("forget")
    check(#nodes == 2 and printedSince(before, "Copper Vein") and printedSince(before, "again"),
        "the first /glog forget only asks, and names the miner's ore, not the nearer herb")
    NOW = NOW + 11
    SlashCmdList.GATHERLOG("forget")
    check(#nodes == 2, "after 10 seconds the first one has lapsed, and it asks again")
    NOW = NOW + 3
    SlashCmdList.GATHERLOG("forget")
    check(#nodes == 1 and ns.NodeProfession(nodes[1]) == "herb", "typing it again within 10 seconds forgets the ore")
    SlashCmdList.GATHERLOG("undo")
    check(#nodes == 2 and nodes[1] == ore, "/glog undo brings it back as it was")
    before = #PRINTED
    SlashCmdList.GATHERLOG("undo")
    check(#nodes == 2 and printedSince(before, "nothing to undo"), "undo is one step only")
    SlashCmdList.GATHERLOG("forget herbs"); SlashCmdList.GATHERLOG("forget herbs")
    check(#nodes == 1 and nodes[1] == ore, "/glog forget herbs forgets the herb instead")
    SlashCmdList.GATHERLOG("undo")
    SlashCmdList.GATHERLOG("route herbs")
    before = #PRINTED
    SlashCmdList.GATHERLOG("forget")
    check(printedSince(before, "Peacebloom"), "while a route runs, forgetting works on the route's kind")
    SlashCmdList.GATHERLOG("forget")
    check(ns.GetRoute() == nil and #nodes == 1, "forgetting one of the route's stops stops the route")
    SlashCmdList.GATHERLOG("undo")
    check(#nodes == 2, "and undo brings that one back too")
    P.x = 0.9
    before = #PRINTED
    SlashCmdList.GATHERLOG("forget")
    check(#nodes == 2 and printedSince(before, "No ore node recorded within"), "with nothing near, nothing is forgotten")
    P.x = 0.5
    -- the button on the options page
    ns.SelectWindowTab("ore")
    SlashCmdList.GATHERLOG("")
    ns.ToggleSettings(GatherLogWindow, 41)
    local forget = labelled("Forget the nearest ore node")
    local undo = labelled("Undo")
    check(forget and undo, "the options page has the forget and undo buttons, naming the open tab's kind")
    forget.__scripts.OnClick(forget, "LeftButton")
    check(#nodes == 2 and forget.label.__text == "Press again to forget it", "the first press relabels the button and forgets nothing")
    runTimers()
    check(forget.label.__text == "Forget the nearest ore node", "the button goes back to normal after a few seconds")
    forget.__scripts.OnClick(forget, "LeftButton"); forget.__scripts.OnClick(forget, "LeftButton")
    check(#nodes == 1 and nodes[1] ~= ore, "pressing twice forgets the nearest ore")
    undo.__scripts.OnClick(undo, "LeftButton")
    check(#nodes == 2, "the Undo button brings it back")
    ns.ToggleSettings(GatherLogWindow, 41)
    closeWindow()
    SKILLS = {}; ns.ForgetProfessions()
    runTimers()
end

-- The route panel: big buttons, hide, lock, reset, and it remembers its place.
do
    local panel = GatherLogRoutePanel
    SlashCmdList.GATHERLOG("route ore")
    check(panel:IsShown(), "the route panel shows while a route runs")
    local skip, stop = labelled("Skip"), labelled("Stop")
    check(skip and stop, "the route panel has Skip and Stop buttons with words on them")
    SlashCmdList.GATHERLOG("panel")
    check(not panel:IsShown() and ns.GetRoute() ~= nil and GatherLogNavigator:IsShown(), "/glog panel hides the panel, and the route keeps running")
    SlashCmdList.GATHERLOG("panel")
    check(panel:IsShown(), "and shows it again")
    local moved = false
    panel.StartMoving = function() moved = true end
    SlashCmdList.GATHERLOG("panel lock")
    panel.__scripts.OnDragStart(panel)
    check(ns.db.navLocked and not moved, "a locked panel cannot be dragged")
    SlashCmdList.GATHERLOG("panel lock")
    panel.__scripts.OnDragStart(panel)
    check(not ns.db.navLocked and moved, "an unlocked one can")
    panel.GetPoint = function() return "TOPLEFT", nil, "TOPLEFT", 40, -50 end
    panel.__scripts.OnDragStop(panel)
    check(ns.db.navPosition and ns.db.navPosition[1] == "TOPLEFT" and ns.db.navPosition[3] == 40, "where it is dragged to is remembered")
    SlashCmdList.GATHERLOG("panel reset")
    check(ns.db.navPosition == nil and panel.__point[1] == "CENTER" and panel.__point[5] == -180, "/glog panel reset puts it back in its starting place")
    skip.__scripts.OnClick(skip, "LeftButton")
    stop.__scripts.OnClick(stop, "LeftButton")
    check(ns.GetRoute() == nil and not panel:IsShown(), "its Stop button stops the route and the panel goes")
end

-- Windows fit small screens and remember where they were put.
do
    local scales = {}
    local function recordScale(self, scale) scales[self] = scale end
    local window, panel = GatherLogWindow, GatherLogRoutePanel
    window.SetScale, panel.SetScale = recordScale, recordScale
    UIParent.GetWidth = function() return 700 end
    UIParent.GetHeight = function() return 400 end
    Fire("DISPLAY_SIZE_CHANGED")
    check(scales[window] and math.abs(scales[window] - 400 * 0.92 / 480) < 0.001, "on a small screen the window is scaled down to fit")
    check(scales[panel] == 1, "and what already fits is left at full size")
    UIParent.GetWidth = function() return 1920 end
    UIParent.GetHeight = function() return 1080 end
    Fire("UI_SCALE_CHANGED")
    check(scales[window] == 1, "on a big screen it is never scaled up")
    UIParent.GetWidth, UIParent.GetHeight = nil, nil
    window.GetPoint = function() return "TOPLEFT", nil, "TOPLEFT", 12, -34 end
    for _, f in ipairs(Frames()) do
        if f.__scripts.OnDragStop and f ~= panel and f ~= GatherLogMinimapButton and f ~= GatherLogDataDialog then
            f.__scripts.OnDragStop(f)
        end
    end
    check(ns.db.windowPosition and ns.db.windowPosition[1] == "TOPLEFT" and ns.db.windowPosition[4] == -34, "the main window remembers where it was dragged")
    local dialog = GatherLogDataDialog
    check(dialog and dialog.__scripts.OnDragStop, "the data dialog can be dragged")
    dialog.GetPoint = function() return "BOTTOM", nil, "BOTTOM", 0, 90 end
    dialog.__scripts.OnDragStop(dialog)
    check(ns.db.dialogPosition and ns.db.dialogPosition[4] == 90, "and remembers where")
    SlashCmdList.GATHERLOG("reset")
    check(ns.db.windowPosition == nil and ns.db.dialogPosition == nil and window.__point[1] == "CENTER" and dialog.__point[1] == "CENTER",
        "/glog reset puts every window back in its starting place")
end

-- An entry in the game's options, under AddOns.
do
    local registered
    Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) registered = { frame = frame, name = name }; return registered end,
        RegisterAddOnCategory = function(category) category.added = true end,
    }
    ns.RegisterOptionsCategory()
    check(registered and registered.name == "GatherLog" and registered.added, "GatherLog is listed in the game's AddOns options")
    local open
    for _, f in ipairs(Frames()) do
        if f.__text == "Open GatherLog's options" and f.__scripts.PostClick then open = f end
    end
    closeWindow()
    open.__scripts.PostClick(open)
    check(ns.IsWindowShown() and labelled("Back"), "its button opens GatherLog's window on the options page")
    ns.ToggleSettings(GatherLogWindow, 41)
    closeWindow()
    Settings = nil
end

-- Bug reports.
do
    GetBuildInfo = function() return "1.60.1", "70707", "Nov 1 2026", 16001 end
    ns.db.debug = false
    local before = #PRINTED
    SlashCmdList.GATHERLOG("debug")
    check(PRINTED[before + 1]:find("GatherLog 0.0.0-test", 1, true), "/glog debug starts with the version")
    check(printedSince(before, "70707") and printedSince(before, "Records:") and printedSince(before, "Route:"), "then the client build, the records and the route")
    check(ns.db.debug, "and turns on the debug messages")
    before = #PRINTED
    SlashCmdList.GATHERLOG("debug")
    check(not ns.db.debug and #PRINTED == before + 1, "a second /glog debug just turns them off")
    SlashCmdList.GATHERLOG("help")
    check(PRINTED[#PRINTED]:find("github.com/bizzal70/GatherLog/issues", 1, true), "the help ends with where to report a problem")
end

-- The controller: B is handed back while the loot window is open.
do
    local bound, keys = {}, {}
    SetOverrideBinding = function(owner, _, key) bound[owner] = key; keys[key] = true end
    ClearOverrideBindings = function(owner) bound[owner] = nil end
    local w = CreateFrame("Frame", "PadLootTestWindow", UIParent)
    w:Hide()
    ns.CloseWithPadB(w, "PadLootTestWindow")
    w:Show(); w.__scripts.OnShow(w)
    check(bound[w] == "PAD2", "with a window open, B closes it")
    Fire("LOOT_OPENED")
    check(bound[w] == nil, "while the loot window is open, B is the loot window's")
    w:Hide(); w.__scripts.OnHide(w); w:Show(); w.__scripts.OnShow(w)
    check(bound[w] == nil, "even for a window opened while looting")
    Fire("LOOT_CLOSED")
    check(bound[w] == "PAD2", "and it is borrowed again once the loot window closes")
    w:Hide(); w.__scripts.OnHide(w)
    Fire("LOOT_OPENED"); Fire("LOOT_CLOSED")
    check(bound[w] == nil, "but not for a window that was closed meanwhile")
    keys.PAD2 = nil
    check(next(keys) == nil, "B is the only controller button GatherLog ever borrows")
end

-- 0.30.0: a short /glog help, the cause when the position can't be read,
-- and less work in the background.
do
    local before = #PRINTED
    SlashCmdList.GATHERLOG("help")
    local short = #PRINTED - before
    check(short <= 11 and printedSince(before, "/glog help all - every command") and not printedSince(before, "/glog tomtom"),
        "/glog help shows the everyday commands and how to see the rest")
    check(PRINTED[#PRINTED]:find("github.com/bizzal70/GatherLog/issues", 1, true) and PRINTED[#PRINTED - 1]:find("/glog errors", 1, true),
        "and still ends with the errors line and where to report a problem")
    before = #PRINTED
    SlashCmdList.GATHERLOG("help all")
    check(#PRINTED - before > short and printedSince(before, "/glog tomtom") and printedSince(before, "/glog errors"),
        "/glog help all lists every command")
    before = #PRINTED
    SlashCmdList.GATHERLOG("nonsense")
    check(#PRINTED - before <= short and printedSince(before, "/glog help all") and not printedSince(before, "/glog tomtom"), "an unknown command shows the short help")

    local bestMap = C_Map.GetBestMapForUnit
    C_Map.GetBestMapForUnit = function() return nil end
    IsInInstance = function() return true, "party" end
    before = #PRINTED
    SlashCmdList.GATHERLOG("forget")
    check(printedSince(before, "Could not read your position: you're inside a dungeon or other instance"),
        "inside an instance, a missing position says why")
    IsInInstance = function() return false, "none" end
    before = #PRINTED
    SlashCmdList.GATHERLOG("add Copper Vein")
    check(printedSince(before, "so this node was not recorded: the game gives addons no map position here"),
        "elsewhere it names the likely causes")
    IsInInstance = nil
    C_Map.GetBestMapForUnit = bestMap

    -- The minimap's per-frame work stops when there's nothing for it to do.
    local pinsWere, detectWas, notesWere = ns.db.showMinimapPins, ns.db.minimapDetect, ns.db.showMinimapNotes
    ns.db.showMinimapNotes = false   -- map notes (0.31.0) have their own test
    check(ns.minimapWatching == true, "the minimap is watched while its pins are on")
    ns.db.showMinimapPins, ns.db.minimapDetect = false, true
    ns.RefreshMinimapPins()
    check(ns.minimapWatching == true, "and while blips are recorded from it, with its pins off")
    SlashCmdList.GATHERLOG("detect")
    check(not ns.db.minimapDetect and ns.minimapWatching == false, "with pins and recording both off, the minimap isn't watched at all")
    SlashCmdList.GATHERLOG("minimap")
    check(ns.db.showMinimapPins and ns.minimapWatching == true, "turning the pins back on watches it again")
    ns.db.showMinimapPins, ns.db.minimapDetect, ns.db.showMinimapNotes = pinsWere, detectWas, notesWere
    ns.RefreshMinimapPins()

    -- The route panel: the distance and text five times a second, not twenty.
    local navFrame = GatherLogNavigator
    local node = { x = P.x > 0.5 and 0.05 or 0.95, y = 0.5, count = 1, first = 0, last = 0, names = { ["Copper Vein"] = 1 } }
    ns.StartRoute(P.map, { node }, "ore", 1)
    local updates = ns.routeUpdates or 0
    for _ = 1, 3 do navFrame.__scripts.OnUpdate(navFrame, 0.05) end
    check((ns.routeUpdates or 0) == updates, "the route panel isn't worked out again within a fifth of a second")
    navFrame.__scripts.OnUpdate(navFrame, 0.05)
    check(ns.routeUpdates == updates + 1, "but is once it has passed")
    ns.StopRoute()

    -- Skill-ups (weapon skills too) only redo the profession work when the
    -- list of professions changed.
    local saved = SKILLS
    SKILLS = { [186] = 50 }
    Fire("SKILL_LINES_CHANGED")
    local pins, names = ns.pinRefreshesForSkills or 0, ns.professionNameReads or 0
    SKILLS[186] = 51
    Fire("SKILL_LINES_CHANGED"); Fire("SKILL_LINES_CHANGED")
    check((ns.pinRefreshesForSkills or 0) == pins and (ns.professionNameReads or 0) == names,
        "a skill-up doesn't redraw the maps or read the profession names again")
    SKILLS[182] = 1
    Fire("SKILL_LINES_CHANGED")
    check(ns.pinRefreshesForSkills == pins + 1 and ns.professionNameReads == names + 1,
        "learning a profession does")
    SKILLS = saved
    Fire("SKILL_LINES_CHANGED")
end

-- No welcome for an existing install; a new install gets one, and the
-- window opens on the character's own profession.
do
    local welcomed = false
    for _, line in ipairs(PRINTED) do if line:find("Welcome", 1, true) then welcomed = true end end
    check(not welcomed, "an existing install sees no welcome")
    GatherLogDB = nil
    SKILLS = { [182] = 1 }
    local before = #PRINTED
    local fresh = LoadAddon(ADDON_DIR, "GatherLog")
    Fire("ADDON_LOADED", "GatherLog"); Fire("PLAYER_LOGIN")
    local count = 0
    for i = before + 1, #PRINTED do if PRINTED[i]:find("Welcome", 1, true) then count = count + 1 end end
    check(count == 1, "a new install gets one welcome line")
    SlashCmdList.GATHERLOG("")
    check(fresh.GetWindowProfession() == "herb", "the window opens on the character's own profession")
    SKILLS = {}
end

-- 0.23.0: the rare alert.
do
    PLAYER.map, PLAYER.x, PLAYER.y = 1, 0.5, 0.5
    local mapID = 1
    local first, second, third = ns.RareAlertLines("Mother Fang", mapID, 0.5, 0.4, 10, true)
    check(first == "Rare: Mother Fang (level 10, elite)" and second:find("yards north$") and third == "The first time GatherLog has seen it.",
        "the banner names a new rare, how far and which way: " .. first .. " / " .. second .. " / " .. third)
    check(ns.WayTo(mapID, 0.6, 0.6):find("south%-east$") and ns.WayTo(mapID, 0.5, 0.5) == "right here", "directions follow the compass")
    ns.db.nodes[mapID] = ns.db.nodes[mapID] or {}
    table.insert(ns.db.nodes[mapID], { x = 0.5, y = 0.4, kind = "rare", names = { ["Mother Fang"] = 3 },
        lastSeen = time() - 2 * 86400, count = 2, first = 0, last = time() - 2 * 86400 })
    local _, _, again = ns.RareAlertLines("Mother Fang", mapID, 0.5, 0.4)
    check(again == "Last seen 2 days ago, killed 2 times.", "and what GatherLog knew from before: " .. again)

    local sounds = SOUNDS
    ns.db.rareAlert, ns.db.rareSound = true, true
    check(ns.RareSpotted("Mother Fang", mapID, 0.5, 0.4) and GatherLogRareBanner:IsShown() and SOUNDS == sounds + 1,
        "a rare turning up shows the banner with a sound")
    check(GatherLogRareBanner.first:GetText():find("Mother Fang", 1, true), "naming it")
    check(not ns.RareSpotted("Mother Fang", mapID, 0.5, 0.4), "the same rare isn't announced again within minutes")
    GatherLogRareBanner.__scripts.OnClick(GatherLogRareBanner)
    check(not GatherLogRareBanner:IsShown() and WAYPOINT ~= nil, "clicking the banner puts a map pin on it")
    WAYPOINT = nil
    ns.db.rareSound = false
    sounds = SOUNDS
    check(ns.RareSpotted("Snarlmane", mapID) and SOUNDS == sounds and GatherLogRareBanner.second:GetText() == "nearby",
        "the sound can be turned off; a rare seen by its nameplate is just nearby")
    ns.db.rareAlert = false
    check(not ns.RareSpotted("Gruff Swiftbite", mapID), "and the alert can be turned off")
    ns.db.rareAlert, ns.db.rareSound = true, true
    -- A dead rare isn't announced.
    UNITS.target = { name = "Fedfennel", class = "rare", level = 12, dead = true }
    Fire("PLAYER_TARGET_CHANGED")
    check(not GatherLogRareBanner.first:GetText():find("Fedfennel", 1, true), "a dead rare isn't announced")
    UNITS.target = { name = "Fedfennel", class = "rare", level = 12 }
    Fire("PLAYER_TARGET_CHANGED")
    check(GatherLogRareBanner.first:GetText():find("Fedfennel", 1, true), "a living one targeted is")
    UNITS.target = nil
end

-- 0.29.0: pinning the rare without a mouse: a key binding and /glog pin,
-- and the banner names them when a controller is in use.
do
    local realTime = time
    local clock = realTime() + 100000
    time = function() return clock end
    local mapID = 1
    -- A copy of its own, so the slash command and the key are this one's.
    local ns = LoadAddon(ADDON_DIR, "GatherLog")
    Fire("ADDON_LOADED", "GatherLog")
    ns.db.rareAlert = true
    WAYPOINT = nil
    -- With the mouse: no extra line.
    InputUtil = { IsGamepadUIEnabled = function() return false end }
    ns.RareSpotted("Rhahk'Zor", mapID, 0.3, 0.3)
    local GatherLogRareBanner = ns.RareBanner()
    check(not GatherLogRareBanner.hint:IsShown(), "with the mouse the banner has no key line (a click pins it)")
    -- With a controller and no key set: how to pin it.
    InputUtil = { IsGamepadUIEnabled = function() return true end }
    ns.RareSpotted("Mor'Ladim", mapID, 0.3, 0.3)
    local hint = GatherLogRareBanner.hint:GetText()
    check(GatherLogRareBanner.hint:IsShown() and not hint:find("/glog", 1, true) and hint:find("Use GatherLog with a controller", 1, true),
        "with a controller the banner says how to pin it: " .. hint)
    -- With a key set: that key.
    GetBindingKey = function(action) if action == "GATHERLOG_PINRARE" then return "PADRSHOULDER" end end
    GetBindingText = function(key) return key == "PADRSHOULDER" and "RB" or key end
    ns.RareSpotted("Foulmane", mapID, 0.3, 0.3)
    hint = GatherLogRareBanner.hint:GetText()
    check(hint == "Press RB to pin it on the map", "and names the key once one is set: " .. hint)
    -- The one controller button comes first, and pins it too.
    GetBindingKey = function(action) if action == "GATHERLOG_USE" then return "PADLTRIGGER" elseif action == "GATHERLOG_PINRARE" then return "PADRSHOULDER" end end
    GetBindingText = function(key) return key == "PADLTRIGGER" and "LT" or key end
    ns.RareSpotted("Foulmane Two", mapID, 0.4, 0.4)
    check(GatherLogRareBanner.hint:GetText() == "Press LT to pin it on the map", "the one GatherLog button is named first")
    WAYPOINT = nil
    GatherLog_Use()
    check(WAYPOINT ~= nil and WAYPOINT[2] == 0.4 and not GatherLogRareBanner:IsShown() and not ns.IsWindowShown(), "and pins the rare on the banner, nothing else")
    WAYPOINT = nil
    ns.RareSpotted("Foulmane", mapID, 0.3, 0.3)
    ns.RareSpotted("Foulmane Three", mapID, 0.3, 0.3)
    -- The key (and /glog pin) puts the pin on it and says so.
    GatherLog_PinRare()
    check(WAYPOINT ~= nil and WAYPOINT[2] == 0.3 and not GatherLogRareBanner:IsShown(), "the key pins the last rare and closes the banner")
    check(tostring(PRINTED[#PRINTED]):find("Map pin on Foulmane Three", 1, true), "and says so in chat: " .. tostring(PRINTED[#PRINTED]))
    check(BINDING_NAME_GATHERLOG_PINRARE == "Pin the last rare on the map", "the binding is named in Key Bindings")
    local h = assert(io.open(ADDON_DIR .. "/Bindings.xml", "r")); local xml = h:read("*a"); h:close()
    check(xml:find('name="GATHERLOG_PINRARE"', 1, true) and xml:find("GatherLog_PinRare()", 1, true), "Bindings.xml lists it")
    WAYPOINT = nil
    SlashCmdList.GATHERLOG("pin")
    check(WAYPOINT ~= nil, "/glog pin does the same")
    -- A rare seen only by its nameplate has no spot to pin.
    WAYPOINT = nil
    ns.RareSpotted("Sarkoth", mapID)
    SlashCmdList.GATHERLOG("pin")
    check(WAYPOINT == nil and tostring(PRINTED[#PRINTED]):find("exactly where Sarkoth is", 1, true),
        "with no exact spot it says why there's no pin: " .. tostring(PRINTED[#PRINTED]))
    -- Long after, there's nothing to pin.
    clock = clock + 11 * 60
    SlashCmdList.GATHERLOG("pin")
    check(WAYPOINT == nil and tostring(PRINTED[#PRINTED]):find("No rare to pin", 1, true), "ten minutes on, nothing to pin: " .. tostring(PRINTED[#PRINTED]))
    InputUtil, GetBindingKey, GetBindingText = nil, nil, nil
    time = realTime
    WAYPOINT = nil
end

-- 0.36.0: the route panel leaves the controller alone until asked.
do
    local nav, GatherLog_Use = FIRST_PANEL, FIRST_USE
    local saved = { InputUtil, GamepadMode, GetBindingKey, GetBindingText, SetOverrideBinding, ClearOverrideBindings, SmartNavigation, InCombatLockdown, C_Timer.After }
    local pad, fighting, list, bound, cursor = true, false, {}, {}, nil
    InputUtil = { IsGamepadUIEnabled = function() return pad end }
    InCombatLockdown = function() return fighting end
    C_Timer.After = function(_, fn) fn() end
    local manager = { shownFrames = list }
    function manager:FrameShown(f) list[#list + 1] = f end
    function manager:FrameHidden(f) for i, x in ipairs(list) do if x == f then table.remove(list, i) return end end end
    function manager:GetShownFrameCount() return #list end
    GamepadMode = { FrameControlsManager = manager }
    SmartNavigation = { RefreshButtonGroups = function() end, SetTargetButtonForFrame = function(_, frame, button) if frame == nav then cursor = button end end }
    SetOverrideBinding = function(owner, _, key) bound[owner] = bound[owner] or {}; bound[owner][key] = true end
    ClearOverrideBindings = function(owner) bound[owner] = nil end
    local function Has() for _, f in ipairs(list) do if f == nav then return true end end return false end
    local function Free() return not Has() and bound[nav] == nil and not nav.padBrowsing end
    local mapID = 77
    ns.db.nodes[77] = {
        { x = 0.1, y = 0.1, count = 3, first = 0, last = 0, names = { ["Copper Vein"] = 3 } },
        { x = 0.2, y = 0.2, count = 2, first = 0, last = 0, names = { ["Copper Vein"] = 2 } },
        { x = 0.3, y = 0.3, count = 1, first = 0, last = 0, names = { ["Tin Vein"] = 1 } },
    }
    GetBindingKey = function() end
    ns.db.toldUse = nil
    local told = #PRINTED
    ns.StartRoute(mapID, { ns.db.nodes[77][1], ns.db.nodes[77][2], ns.db.nodes[77][3] }, "ore", 1)
    nav.__scripts.OnShow(nav)
    check(nav:IsShown() and Free(), "browse: the panel is up and has none of the controller's buttons")
    local lines = table.concat(PRINTED, " ", told + 1)
    check(lines:find("Use panel", 1, true) and ns.db.toldUse, "browse: how to reach it is said")
    told = #PRINTED; ns.RefreshRoutePanel()
    check(#PRINTED == told, "browse: once")
    GetBindingKey = function(action) if action == "GATHERLOG_USE" then return "PADLTRIGGER" end end
    GetBindingText = function() return "LT" end

    ns.db.navPosition = nil; ns.RefreshRoutePanel()
    check(nav.__point[1] == "TOP" and nav.__point[5] == -70, "browse: with a controller it starts at the top, clear of the action buttons")
    ns.db.navPosition = { "LEFT", "LEFT", 5, 6 }; ns.RefreshRoutePanel(true)
    check(nav.__point[1] == "LEFT", "browse: where you dragged it still wins")
    ns.db.navPosition = nil
    local widths, words = {}, 260
    nav.SetWidth = function(_, w) widths[#widths + 1] = w end
    nav.title.GetUnboundedStringWidth = function() return words end
    ns.FitRoutePanel()
    check(widths[1] == 466, "browse: it widens so long directions fit: " .. tostring(widths[1]))
    words = 100; ns.FitRoutePanel(); words = 2000; ns.FitRoutePanel()
    check(#widths == 2 and widths[2] == 520, "browse: it doesn't shrink on the way, nor grow without end")
    nav.title.GetUnboundedStringWidth = function() return 0 end
    GatherLog_Use()
    check(Has() and bound[nav] and bound[nav].PAD2 and nav.padBrowsing, "browse: the button puts the controller in the panel")
    check(cursor and cursor.label:GetText() == "Skip", "browse: on Skip, not on Stop")
    local _, _, before = ns.GetRoute()
    cursor.__scripts.OnClick(cursor)
    local _, _, after = ns.GetRoute()
    check(after ~= before and Has(), "browse: A skips, and you stay in the panel")
    nav.padClose.__scripts.OnClick(nav.padClose)
    check(Free() and nav:IsShown(), "browse: B gives everything back, and the panel stays")
    nav.padClose.__scripts.OnClick(nav.padClose)
    check(nav:IsShown() and nav.SmartNavigationCloseHandler() == true and nav:IsShown(), "browse: a second B never closes the panel")
    GatherLog_Use(); check(Has(), "browse: in again")
    GatherLog_Use(); check(Free() and nav:IsShown(), "browse: the same button leaves")
    GatherLog_Use(); Fire("PLAYER_REGEN_DISABLED")
    check(Free(), "browse: a fight gives everything back")
    fighting = true; GatherLog_Use()
    check(Free() and tostring(PRINTED[#PRINTED]):find("Not in a fight", 1, true), "browse: not in a fight, and it says so")
    fighting = false; Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 15 do ns.DPad.WaitTick(nil, 0.1) end
    check(Free() and not ns.DPad.Waiting(nav), "browse: nor taken back by itself afterwards")
    GatherLog_Use(); Fire("LOOT_OPENED")
    check(Free(), "browse: loot gives everything back")
    Fire("LOOT_CLOSED"); check(Free(), "browse: and it stays so")
    GatherLog_Use(); ns.StopRoute(); nav.__scripts.OnHide(nav)
    check(Free() and not nav:IsShown(), "browse: stopping the route closes it and lets go")

    -- From the window: the footer's button. No route: the button opens it.
    GatherLog_Use()
    check(ns.IsWindowShown(), "browse: with no panel up, the button opens GatherLog")
    check(not ns.usePanelButton:IsShown(), "browse: no route, no Use panel")
    ns.StartRoute(mapID, { ns.db.nodes[77][1], ns.db.nodes[77][2] }, "ore", 1); nav.__scripts.OnShow(nav)
    ns.RefreshWindow()
    check(ns.usePanelButton:IsShown() and Free(), "browse: with a route, Use panel is there")
    ns.usePanelButton.__scripts.OnClick(ns.usePanelButton)
    check(not ns.IsWindowShown() and Has(), "browse: it closes the window and goes into the panel")
    GatherLog_Use()
    pad = false; GatherLog_Use()
    check(Free() and ns.IsWindowShown(), "browse: without a controller the button just opens GatherLog")
    ns.RefreshWindow(); check(not ns.usePanelButton:IsShown(), "browse: and there's no Use panel")
    ns.ShowOptionsPage()
    check(ns.optionsBottom <= 438 and ns.optionsRight <= 778, "browse: the options page ends inside its window: " .. ns.optionsBottom .. ", " .. ns.optionsRight)
    ns.ToggleWindow(); ns.StopRoute(); nav.__scripts.OnHide(nav)
    local h = assert(io.open(ADDON_DIR .. "/Bindings.xml", "r")); local xml = h:read("*a"); h:close()
    check(xml:find("GatherLog_Use()", 1, true) and BINDING_NAME_GATHERLOG_USE, "browse: it is in Key Bindings, with a name")
    ns.db.nodes[77] = nil
    InputUtil, GamepadMode, GetBindingKey, GetBindingText, SetOverrideBinding, ClearOverrideBindings, SmartNavigation, InCombatLockdown = unpack(saved, 1, 8)
    C_Timer.After = saved[9]
end

-- 0.25.0: a route carries on across a /reload.
do
    local realTime = time
    local clock = 2000000000
    time = function() return clock end
    PLAYER_GUID = "Player-1-0001"
    ns.db.nodes[77] = {
        { x = 0.1, y = 0.1, count = 3, first = 0, last = 0, names = { ["Copper Vein"] = 3 } },
        { x = 0.2, y = 0.2, count = 2, first = 0, last = 0, names = { ["Copper Vein"] = 2 } },
        { x = 0.3, y = 0.3, count = 1, first = 0, last = 0, names = { ["Tin Vein"] = 1 } },
    }
    local stops = { ns.db.nodes[77][1], ns.db.nodes[77][2], ns.db.nodes[77][3] }
    ns.StartRoute(77, stops, "ore", 1)
    ns.SkipNode()
    local _, _, index = ns.GetRoute()
    check(index == 2 and ns.db.activeRoute and ns.db.activeRoute.index == 2, "the route in progress is saved as it goes")

    -- The /reload: a new copy of the addon with the same saved records.
    local saved = ns.db  -- (an earlier test swapped GatherLogDB)
    for _, f in ipairs(Frames()) do f.__events = {} end
    local reloaded = LoadAddon(ADDON_DIR, "GatherLog")
    GatherLogDB = saved
    local before = #PRINTED
    Fire("ADDON_LOADED", "GatherLog"); Fire("PLAYER_LOGIN")
    local map, route, at, kind = reloaded.GetRoute()
    check(map == 77 and route and #route == 3 and at == 2 and kind == "ore", "after a /reload the route carries on at the same stop")
    local said = table.concat(PRINTED, " | ", before + 1)
    check(said:find("Carrying on your route", 1, true) and said:find("stop 2 of 3", 1, true), "and says so: " .. said)

    -- A stop forgotten meanwhile is left out; a stale or other character's route isn't resumed.
    reloaded.StopRoute()
    check(reloaded.db.activeRoute == nil, "stopping the route forgets it")
    reloaded.StartRoute(77, { reloaded.db.nodes[77][1], reloaded.db.nodes[77][2], reloaded.db.nodes[77][3] }, "ore", 3)
    table.remove(reloaded.db.nodes[77], 2)
    reloaded.StopRoute = reloaded.StopRoute
    local state = reloaded.db.activeRoute
    local function Reload()
        for _, f in ipairs(Frames()) do f.__events = {} end
        local again = LoadAddon(ADDON_DIR, "GatherLog")
        GatherLogDB = saved
        saved.activeRoute = state
        Fire("ADDON_LOADED", "GatherLog"); Fire("PLAYER_LOGIN")
        return again
    end
    local again = Reload()
    local _, route2, at2 = again.GetRoute()
    check(route2 and #route2 == 2 and at2 == 2, "a stop forgotten since is left out")
    again.StopRoute()
    clock = clock + 3600
    state.saved = clock - 3600
    again = Reload()
    check(again.GetRoute() == nil and saved.activeRoute == nil, "a route saved over half an hour ago isn't resumed")
    state.saved = clock
    PLAYER_GUID = "Player-1-0002"
    again = Reload()
    check(again.GetRoute() == nil, "nor one from another character")
    time = realTime
end

-- 0.26.0: TomTom's arrow along a route.
do
    local added, removed = {}, {}
    TomTom = {
        AddWaypoint = function(_, map, x, y, opts) added[#added + 1] = { map, x, y, opts.title }; return "uid" .. #added end,
        RemoveWaypoint = function(_, uid) removed[#removed + 1] = uid end,
    }
    PLAYER.map, PLAYER.x, PLAYER.y = 1, 0.5, 0.5
    ns.db.beacon = true
    local node = { x = 0.2, y = 0.3, count = 1, first = 0, last = 0, names = { ["Copper Vein"] = 1 } }
    ns.StartRoute(1, { node }, "ore", 1)
    check(#added >= 1 and added[#added][2] == 0.2 and added[#added][4] == "Copper Vein", "a route's stop gets TomTom's arrow too")
    ns.StopRoute()
    check(#removed >= 1, "and stopping the route removes it")
    TomTom = nil
end

-- 0.26.1: other languages. A German client: the professions and herbs are
-- also known by their German names, and the English ones still work.
do
    local saved = ns.db
    local realInfo, realSkills = GetProfessionInfo, SKILLS
    local cache = { [765] = "Silberblatt", [2450] = "Églantine" }
    local requested = {}
    C_Item = {
        GetItemNameByID = function(id) return cache[id] end,
        RequestLoadItemDataByID = function(id) requested[id] = true end,
    }
    local GERMAN = { [182] = "Kräuterkunde", [186] = "Bergbau", [393] = "Kürschnerei" }
    GetProfessionInfo = function(line) return GERMAN[line], "icon", 1, 300, 0, 0, line end
    SKILLS = { [182] = 1, [393] = 1 }
    C_TradeSkillUI = { GetTradeSkillDisplayName = function(line) return GERMAN[line] end }

    for _, f in ipairs(Frames()) do f.__events = {} end
    local de = LoadAddon(ADDON_DIR, "GatherLog")
    GatherLogDB = saved
    Fire("ADDON_LOADED", "GatherLog"); Fire("PLAYER_LOGIN")

    check(de.ClassifyNodeName("Silberblatt") == "herb" and de.ClassifyNodeName("Verkümmertes Silberblatt") == "herb", "a German herb name the client knows is recognized at login")
    check(de.ClassifyNodeName("Églantine") == "herb", "and one starting with an accented letter")
    check(de.ClassifyNodeName("Peacebloom") == "herb" and de.ClassifyNodeName("Wilted Peacebloom") == "herb", "the English herb names still work")
    check(requested[2447] and de.ClassifyNodeName("Friedensblume") == nil, "a herb name not cached yet is asked for")
    cache[2447] = "Friedensblume"
    Fire("GET_ITEM_INFO_RECEIVED", 2447, true)
    check(de.ClassifyNodeName("Welke Friedensblume") == "herb", "and recognized once it arrives")
    check(de.ClassifyNodeName("Friedensblumentee") == nil, "German names are matched as whole words too")

    P.map, P.x, P.y = 40, 0.5, 0.5
    GameTooltip.__shown = true; GameTooltipTextLeft1.__text = "Golddorn"
    GameTooltipTextLeft2.__shown = true; GameTooltipTextLeft2.__text = "Benötigt Kräuterkunde"
    NOW = NOW + 100
    Fire("UI_ERROR_MESSAGE", 50, "Benötigt Kräuterkunde")
    local herbs = de.db.nodes[40]
    check(herbs and #herbs == 1 and herbs[1].kind == "herb" and herbs[1].fails == 1, "a German Herbalism skill error counts as a failed attempt on the herb")
    P.x = 0.8
    GameTooltipTextLeft1.__text = "Zinnader"; GameTooltipTextLeft2.__text = "Benötigt Bergbau"
    Fire("UI_ERROR_MESSAGE", 50, "Benötigt Bergbau")
    check(#herbs == 2 and de.NodeProfession(herbs[2]) == "ore", "Mining's German name is known even without the profession, where the client offers it")
    P.x = 0.2
    GameTooltipTextLeft1.__text = "Wolf"; GameTooltipTextLeft2.__text = "Benötigt Kürschnerei"
    Fire("UI_ERROR_MESSAGE", 50, "Benötigt Kürschnerei")
    check(#herbs == 2, "Skinning, which never had profession words, is left as it was")
    GameTooltip.__shown = false

    GetProfessionInfo, SKILLS = realInfo, realSkills
    C_Item, C_TradeSkillUI = nil, nil
end

-- 0.35.0: a refusal only counts for something that reads as that kind, and
-- the wrong names saved before are cleared.
do
    local savedDB, knew = ns.db.nodes[77], {}
    P.map, P.x, P.y = 77, 0.2, 0.2
    ns.db.nodes[77] = {}
    local list = ns.db.nodes[77]
    NOW = NOW + 1000
    local function Tip(first, second)
        GameTooltip.__shown = first ~= nil
        GameTooltipTextLeft1.__shown, GameTooltipTextLeft1.__text = true, first or ""
        GameTooltipTextLeft2.__shown, GameTooltipTextLeft2.__text = second ~= nil, second or ""
    end
    for _, name in ipairs({ "Campfire", "Defias Bandit" }) do
        Tip(name, "Level 10 Humanoid")
        Fire("UI_ERROR_MESSAGE", 50, "Requires Herbalism")
        check(#list == 0 and ns.ClassifyNodeName(name) == nil and ns.db.skills[name] == nil, "refused with another tooltip up: " .. name .. " isn't saved as a herb")
    end
    -- An ore's tooltip up while a herb is refused: not a herb either.
    Tip("Tin Vein", "Mining")
    Fire("UI_ERROR_MESSAGE", 50, "Requires Herbalism")
    check(#list == 0, "nor an ore under the cursor")
    -- The herb used with the interact key is the one that counts.
    Tip("Defias Bandit", "Level 10 Humanoid")
    UNITS.softinteract = { name = "Mageroyal", guid = "GameObject-0-7" }
    Fire("UI_ERROR_MESSAGE", 50, "Requires Herbalism")
    check(#list == 1 and list[1].names.Mageroyal == 1 and not list[1].names["Defias Bandit"] and list[1].fails == 1, "the herb used with the interact key is saved, not the creature under the cursor")
    UNITS.softinteract = { name = "Campfire", guid = "GameObject-0-8" }
    P.x = 0.8
    Fire("UI_ERROR_MESSAGE", 50, "Requires Herbalism")
    check(#list == 1, "a highlighted campfire isn't saved")
    UNITS.softinteract = nil
    Tip(nil)
    ns.db.nodes[77] = savedDB

    local function Herb(names, count) return { x = 0.1, y = 0.1, kind = "herb", names = names, count = count or 0, seen = 1 } end
    local function Ore(names, count) return { x = 0.1, y = 0.1, names = names, count = count or 0 } end
    local both, mixed, amber, odd, veins = Herb({ Campfire = 2, Peacebloom = 1 }), Herb({ Peacebloom = 3, ["Defias Bandit"] = 1 }, 2),
        Ore({ ["Large Chunk of Amber"] = 1 }, 1), Herb({ ["Glowing Fern"] = 1 }), Ore({ ["Copper Vein"] = 4 }, 4)
    local chest = { x = 0.1, y = 0.1, kind = "chest", names = { ["Odd Crate"] = 1 }, count = 0 }
    local manual = Herb({ ["My secret spot"] = 1 }, 1)
    local db = { nodes = { [5] = { Herb({ Campfire = 1 }), both, mixed, Herb({ ["Copper Vein"] = 1 }), odd, chest, manual },
        [6] = { Ore({ ["Kobold Laborer"] = 1 }), amber, veins, Herb({ Campfire = 6 }) } },
        skills = { Campfire = {}, ["Defias Bandit"] = {}, ["Kobold Laborer"] = { lackedAt = 3 }, ["Copper Vein"] = { lackedAt = 2 },
            ["Large Chunk of Amber"] = { gotAt = 4 }, Peacebloom = { gotAt = 8 }, ["My secret spot"] = {} } }
    local spots, names = ns.TidyNames(db)
    check(spots == 4 and names == 4, "tidy: the wrong spots go: " .. spots .. " spots, " .. names .. " names")
    check(#db.nodes[5] == 5 and both.names.Peacebloom == 1 and not both.names.Campfire and mixed.count == 2 and mixed.names.Peacebloom == 3 and not mixed.names["Defias Bandit"],
        "tidy: a herb spot with a wrong name too keeps everything else")
    check(db.nodes[5][3] == odd and db.nodes[5][4] == chest and db.nodes[5][5] == manual and #db.nodes[6] == 2 and amber.names["Large Chunk of Amber"] and veins.names["Copper Vein"] == 4,
        "tidy: gathered, added by hand, only seen, and other kinds all stay")
    check(db.skills.Campfire == nil and db.skills["Kobold Laborer"] == nil and db.skills["Copper Vein"] and db.skills.Peacebloom.gotAt == 8, "tidy: and what was learned about real ones")
    check(ns.TidyNames(db) == 0, "tidy: a second time finds nothing")
    local realLocale = GetLocale
    GetLocale = function() return "deDE" end
    check(ns.TidyNames({ nodes = { [1] = { Herb({ Zinnader = 1 }) } }, skills = { Zinnader = {} } }) == 0, "tidy: not where the names can't be read")
    GetLocale = realLocale
end

-- Saved records are trimmed: old distant guesses go, and a map keeps at
-- most TRIM_PER_KIND of a kind, least visited first; rares always stay.
do
    local now = 1000000000
    local old = now - ns.TRIM_GUESS_SECONDS - 10
    local nodes = {
        { x = 0.1, y = 0.1, names = { Peacebloom = 1 }, kind = "herb", approx = true, count = 0, last = old },
        { x = 0.2, y = 0.1, names = { Peacebloom = 1 }, kind = "herb", approx = true, count = 0, last = now },
        { x = 0.3, y = 0.1, names = { Peacebloom = 1 }, kind = "herb", count = 0, last = old },
        { x = 0.4, y = 0.1, names = { Silvermane = 1 }, kind = "rare", approx = true, count = 0, last = old },
        { x = 0.5, y = 0.1, names = { Peacebloom = 1 }, kind = "herb", approx = true, count = 2, last = old },
    }
    local db = { nodes = { [999] = nodes } }
    local savedCap = ns.TRIM_PER_KIND
    check(ns.TrimNodes(db, now) == 1 and #nodes == 4 and nodes[1].x == 0.2, "an old guess nobody gathered is forgotten; recent, exact, gathered and rare ones stay")
    ns.TRIM_PER_KIND = 2
    check(ns.TrimNodes(db, now) == 1 and #nodes == 3 and nodes[2].x == 0.4 and nodes[3].count == 2,
        "past the cap, the least visited and longest unseen go first")
    ns.TRIM_PER_KIND = savedCap
end

-- 0.31.0: map notes, shared by every character on the account.
do
    local saved = ns.db
    local realUnitName = UnitName
    local who = "Dorian"
    UnitName = function(unit) if unit == "player" then return who end return realUnitName(unit) end
    local realGuid = PLAYER_GUID

    -- A fresh copy of the addon, with saved data from before notes existed.
    for _, f in ipairs(Frames()) do f.__events = {} end
    local N = LoadAddon(ADDON_DIR, "GatherLog")
    GatherLogDB = saved
    saved.notes, saved.showMapNotes, saved.showMinimapNotes = nil, nil, nil
    Fire("ADDON_LOADED", "GatherLog"); Fire("PLAYER_LOGIN")
    check(type(N.db.notes) == "table" and #N.db.notes == 0 and N.db.showMapNotes == true and N.db.showMinimapNotes == true,
        "notes start empty, and show on both maps")
    N.StopRoute()
    N.db.hidePins = false
    WorldMapFrame.__shown = false

    -- /glog note <text>
    P.map, P.x, P.y = 1, 0.4, 0.4
    local before = #PRINTED
    SlashCmdList.GATHERLOG("note Rare spawns here")
    local rare = N.db.notes[1]
    check(rare and rare.text == "Rare spawns here" and rare.map == 1 and rare.x == 0.4 and rare.y == 0.4
        and rare.by == "Dorian" and type(rare.at) == "number", "/glog note <text> adds a note where you stand, with who made it and when")
    check(printedSince(before, 'Map note added in Zone1: "Rare spawns here"'), "and says so in chat")

    -- No text: the box, with "Note" filled in.
    P.x, P.y = 0.6, 0.6
    SlashCmdList.GATHERLOG("note")
    local dialog = GatherLogNoteDialog
    local box = dialog and rawget(dialog, "editBox")
    check(dialog and dialog:IsShown() and box:GetText() == "Note" and #N.db.notes == 1, "/glog note with no text opens the box with Note filled in")
    check(rawget(dialog, "title").__text == "New map note" and rawget(dialog, "where").__text:find("Where you stand in Zone1", 1, true),
        "the box says what it's for and where: " .. tostring(rawget(dialog, "where").__text))
    P.x = 0.9   -- walking on while typing doesn't move the note
    box.__scripts.OnEnterPressed(box)
    local plain = N.db.notes[2]
    check(#N.db.notes == 2 and plain.text == "Note" and plain.x == 0.6 and not dialog:IsShown(),
        "Enter saves it, with the default text, where it was asked for")

    -- Cancelling: Escape in the box, or the controller's B.
    SlashCmdList.GATHERLOG("note")
    box:SetText("Something")
    box.__scripts.OnEscapePressed(box)
    check(not dialog:IsShown() and #N.db.notes == 2 and N.NoteDialogJob() == nil, "Escape cancels")
    SlashCmdList.GATHERLOG("note")
    local listed = false
    for _, name in ipairs(UISpecialFrames) do if name == "GatherLogNoteDialog" then listed = true end end
    local padClose = rawget(dialog, "padClose")
    check(listed and padClose, "the box closes with Escape and with the controller's B, like GatherLog's other windows")
    padClose.__scripts.OnClick(padClose)
    check(not dialog:IsShown() and #N.db.notes == 2, "B cancels")
    -- The controller's part runs as the box opens and closes (28 Dec 2026: a
    -- SetScript after it had wiped the closing half, so B stayed taken).
    do
        local set, clear, taken = SetOverrideBinding, ClearOverrideBindings, {}
        SetOverrideBinding = function(owner, _, key) taken[owner] = key end
        ClearOverrideBindings = function(owner) taken[owner] = nil end
        SlashCmdList.GATHERLOG("note"); dialog.__scripts.OnShow(dialog)
        check(taken[dialog] == "PAD2", "B is borrowed while the note box is open")
        dialog:Hide(); dialog.__scripts.OnHide(dialog)
        check(taken[dialog] == nil and N.NoteDialogJob() == nil, "and handed back when it closes")
        SetOverrideBinding, ClearOverrideBindings = set, clear
    end
    SlashCmdList.GATHERLOG("note")
    box:SetText("   ")
    N.SaveNoteDialog()
    check(#N.db.notes == 3 and N.db.notes[3].text == "Note", "an empty note is saved as Note")
    table.remove(N.db.notes, 3)

    check(N.CleanNoteText("  ") == "Note" and N.CleanNoteText(" a|cffff0000b\nc ") == "a/cffff0000b c"
        and #N.CleanNoteText(string.rep("x", 300)) == N.NOTE_MAX_LETTERS,
        "note text: trimmed, on one line, no color codes, at most 100 letters")

    -- The key binding.
    check(BINDING_NAME_GATHERLOG_ADDNOTE == "Add a map note here", "the key binding is named in Key Bindings")
    local h = assert(io.open(ADDON_DIR .. "/Bindings.xml", "r")); local xml = h:read("*a"); h:close()
    check(xml:find('name="GATHERLOG_ADDNOTE"', 1, true) and xml:find("GatherLog_AddNote()", 1, true), "Bindings.xml lists it")
    P.x, P.y = 0.3, 0.7
    GatherLog_AddNote()
    local job = N.NoteDialogJob()
    check(dialog:IsShown() and job and job.map == 1 and job.x == 0.3 and job.y == 0.7, "the key opens the box for a note where you stand")
    box.__scripts.OnEscapePressed(box)

    -- No position (inside a dungeon): nothing is added, and it says why.
    local bestMap = C_Map.GetBestMapForUnit
    C_Map.GetBestMapForUnit = function() return nil end
    before = #PRINTED
    SlashCmdList.GATHERLOG("note Somewhere")
    GatherLog_AddNote()
    check(#N.db.notes == 2 and not dialog:IsShown() and printedSince(before, "Could not read your position, so no note was added"),
        "where the game gives no position, no note is added and chat says why")
    C_Map.GetBestMapForUnit = bestMap

    -- Another character on the account: the same notes, by who made them.
    N.db.showMapNotes, N.db.showMinimapNotes = false, false
    N.RefreshPins(); N.RefreshMinimapPins()   -- (this copy's pins out of the way)
    who, PLAYER_GUID = "Altchar", "Player-1-0042"
    for _, f in ipairs(Frames()) do f.__events = {} end
    local A = LoadAddon(ADDON_DIR, "GatherLog")
    GatherLogDB = saved
    Fire("ADDON_LOADED", "GatherLog"); Fire("PLAYER_LOGIN")
    A.db.showMapNotes, A.db.showMinimapNotes = true, true
    check(#A.db.notes == 2 and A.db.notes[1].text == "Rare spawns here" and A.db.notes[1].by == "Dorian",
        "another character sees every note (saved for the whole account)")
    local lines = {}
    GameTooltip.AddLine = function(_, text) lines[#lines + 1] = text end
    A.ShowNoteTooltip(UIParent, A.db.notes[1])
    GameTooltip.AddLine = nil
    local tip = table.concat(lines, " | ")
    check(tip:find("Rare spawns here", 1, true) and tip:find("Map note by Dorian, " .. date("%Y-%m-%d"), 1, true),
        "its tooltip has the text, who made it and when: " .. tip)
    SlashCmdList.GATHERLOG("note Buy ammo")
    check(#A.db.notes == 3 and A.db.notes[3].by == "Altchar", "a note added on this character is marked as theirs")
    table.remove(A.db.notes, 3)

    -- Pins: their own switches, and the hide-all switch.
    local current = {}
    local function Shown(minimap)
        for k in pairs(current) do current[k] = nil end
        for _, n in ipairs(A.db.notes) do current[n] = true end
        local list = {}
        for _, f in ipairs(Frames()) do
            local n = rawget(f, "notePin")
            if n and current[n] and f.__shown and (rawget(f, "minimapNote") and true or false) == minimap then list[#list + 1] = f end
        end
        return list
    end
    WorldMapFrame.__shown = true
    P.map, P.x, P.y = 1, 0.45, 0.45
    A.RefreshPins()
    check(#Shown(false) == 2, "both notes show on the world map")
    check(rawget(Shown(false)[1], "node") == nil, "a note's pin is not a node's")
    A.db.showPins = false; A.RefreshPins()
    check(#Shown(false) == 2, "with the node pins off, notes still show: they have their own switch")
    A.db.showPins = true
    A.db.showMapNotes = false; A.RefreshPins()
    check(#Shown(false) == 0, "Map notes on the world map, off, hides them")
    A.db.showMapNotes = true; A.RefreshPins()
    A.RefreshMinimapPins()
    local mini = Shown(true)
    check(#mini == 1 and mini[1].notePin == A.db.notes[1], "the minimap shows the note in range (60 yards) and not the one out of it")
    mini[1].__scripts.OnEnter(mini[1])
    A.db.showMinimapNotes = false; A.RefreshMinimapPins()
    check(#Shown(true) == 0, "Map notes on the minimap, off, hides them there")
    A.db.showMinimapNotes = true
    A.db.showMinimapPins, A.db.minimapDetect = false, false
    A.RefreshMinimapPins()
    check(A.minimapWatching == true and #Shown(true) == 1, "with node pins off, the minimap still draws notes")
    A.db.showMinimapPins, A.db.minimapDetect = true, true
    A.SetPinsHidden(true)
    check(#Shown(false) == 0 and #Shown(true) == 0, "hiding all pins hides the notes too")
    A.SetPinsHidden(false)
    check(#Shown(false) == 2 and #Shown(true) == 1, "and showing them brings the notes back")

    -- The list: grouped by zone, yours first, then the nearest; nearest note first.
    local far = A.AddNote(3, 0.5, 0.5, "Far away")
    local nextDoor = A.AddNote(2, 0.9, 0.5, "Next door")
    local byMe = A.AddNote(1, 0.46, 0.45, "Right by me")
    local groups = A.NotesByZone()
    check(#groups == 3 and groups[1].map == 1 and groups[1].here and groups[2].map == 2 and groups[3].map == 3,
        "zones: the one you're in first, then the nearest, then those on another continent")
    check(groups[1].notes[1].note == byMe and groups[1].notes[2].note == A.db.notes[1] and groups[1].notes[3].note == A.db.notes[2],
        "in a zone, the nearest note first")
    check(groups[3].notes[1].yards == nil and groups[2].notes[1].yards and groups[2].notes[1].yards > 500,
        "a note in the next zone has a distance; one on another continent hasn't")

    -- The Notes page.
    if A.IsWindowShown() then A.ToggleWindow() end
    SlashCmdList.GATHERLOG("notes")
    local window = GatherLogWindow
    check(A.IsWindowShown() and A.IsNotesPageShown(), "/glog notes opens the window on its Notes page")
    local page = A.NotesPage()
    local shownLines = A.notesPageLines
    check(shownLines[1] == "zone:1" and shownLines[2] == byMe and shownLines[5] == "zone:2" and shownLines[6] == nextDoor
        and shownLines[7] == "zone:3" and shownLines[8] == far, "the page lists them under their zones in that order")
    check(rawget(page, "padCover") == true, "the page covers the lists for the controller's cursor too")
    local function RowFor(note)
        for _, f in ipairs(Frames()) do
            local entry = rawget(f, "entry")
            if entry and entry.note == note and f.__shown and rawget(f, "delete") then return f end
        end
    end
    local row = RowFor(nextDoor)
    check(row and row.guide.label.__text == "Guide me" and row.edit.label.__text == "Change" and row.delete.label.__text == "Delete",
        "each note has Guide me, Change and Delete")
    local column = rawget(row.guide, "padList")
    check(column and column.rows[row.guide.padIndex] == row.guide and column.rows[1] == RowFor(byMe).guide and type(column.Reveal) == "function",
        "the D-pad goes up and down each column of buttons, in list order, scrolling as it goes")
    column.Reveal(column, RowFor(far).guide)
    check(true, "bringing a row into view runs")
    check(window.padBack() == true and not A.IsNotesPageShown() and window:IsShown(), "the controller's B shuts the Notes page first")
    check(window.padBack() == false, "then B closes the window as before")
    A.OpenNotes()
    A.ShowOptionsPage()
    check(not A.IsNotesPageShown(), "opening the options page puts the Notes page away")
    A.OpenNotes()
    check(A.IsNotesPageShown(), "and the Notes page puts the options page away")

    -- Change a note's text.
    row = RowFor(rare)
    row.edit.__scripts.OnClick(row.edit)
    dialog = GatherLogNoteDialog   -- this copy's box
    box = rawget(dialog, "editBox")
    check(dialog:IsShown() and box:GetText() == "Rare spawns here" and rawget(dialog, "title").__text == "Change this note",
        "Change opens the box with the note's text")
    box:SetText("Rare: Foulmane, every 30 min")
    box.__scripts.OnEnterPressed(box)
    check(rare.text == "Rare: Foulmane, every 30 min" and rare.edited and rare.by == "Dorian" and rare.x == 0.4 and #A.db.notes == 5,
        "saving changes only the text")

    -- Delete: press twice; Undo brings it back.
    row = RowFor(nextDoor)
    row.delete.__scripts.OnClick(row.delete)
    check(#A.db.notes == 5 and RowFor(nextDoor).delete.label.__text:find("Sure?", 1, true), "the first Delete press only asks")
    NOW = NOW + A.NOTE_DELETE_SECONDS + 1
    RowFor(nextDoor).delete.__scripts.OnClick(RowFor(nextDoor).delete)
    check(#A.db.notes == 5, "a second press long after only asks again")
    before = #PRINTED
    RowFor(nextDoor).delete.__scripts.OnClick(RowFor(nextDoor).delete)
    check(#A.db.notes == 4 and RowFor(nextDoor) == nil and printedSince(before, 'Deleted the note "Next door"'),
        "pressed again straight away, it's deleted, and chat says how to undo")
    SlashCmdList.GATHERLOG("notes undo")
    check(#A.db.notes == 5 and A.db.notes[4] == nextDoor and RowFor(nextDoor) ~= nil, "/glog notes undo brings it back in its place")
    before = #PRINTED
    SlashCmdList.GATHERLOG("notes undo")
    check(printedSince(before, "no deleted note"), "with nothing to undo, it says so")
    A.PressDeleteNote(far); A.PressDeleteNote(far)
    local undoButton
    for _, f in ipairs(Frames()) do
        local label = rawget(f, "label")
        if label and label.__text == "Undo delete" and f.__shown then undoButton = f end
    end
    undoButton.__scripts.OnClick(undoButton)
    check(#A.db.notes == 5 and A.IsNotesPageShown(), "the page's Undo delete button does the same")

    -- Guide me: the route panel's arrow points at the note.
    A.StopRoute()
    row = RowFor(byMe)
    P.x, P.y = 0.2, 0.2
    row.guide.__scripts.OnClick(row.guide)
    local map, route, _, kind = A.GetRoute()
    local targetMap, target, travelling = A.GetGuideTarget()
    check(kind == "note" and map == 1 and #route == 1 and targetMap == 1 and target.x == byMe.x and target.y == byMe.y
        and target.note == byMe and not travelling, "Guide me points the navigator at the note")
    check(not A.IsWindowShown() and GatherLogRoutePanel:IsShown(), "and gets the window out of the way, with the route panel up")
    check(A.ForgetKind() ~= "note", "forgetting records still works on a kind of record while guided to a note")
    A.RefreshPins(); A.RefreshMinimapPins()
    before = #PRINTED
    SlashCmdList.GATHERLOG("debug"); SlashCmdList.GATHERLOG("debug")
    check(printedSince(before, "Route: guiding to a map note in Zone1"), "/glog debug says where it's guiding")
    check(saved.activeRoute == nil, "guidance to a note isn't saved as a route to resume")
    P.x, P.y = byMe.x + 0.005, byMe.y
    before = #PRINTED
    GatherLogNavigator.__scripts.OnUpdate(GatherLogNavigator, 1)
    check(A.GetRoute() == nil and printedSince(before, 'at your note "Right by me"'), "reaching the note ends the guidance, with a word in chat")
    A.GuideToNote(nextDoor)
    check(select(4, A.GetRoute()) == "note", "a note in another zone can be guided to")
    A.DeleteNote(nextDoor)
    check(A.GetRoute() == nil, "deleting the note being guided to stops the guidance")
    A.UndoDeleteNote()

    -- Alt-click on the world map.
    check(not A.noteCatcher:IsMouseEnabled(), "after login the frame over the map leaves the mouse to the map")
    A.noteCatcher.__mouse = true
    WorldMapFrame.__scripts.OnShow(WorldMapFrame)
    check(not A.noteCatcher:IsMouseEnabled(), "opening the map lets go of the mouse")
    IsAltKeyDown = function() return true end
    WorldMapFrame.GetNormalizedCursorPosition = function() return 0.25, 0.75 end
    P.map = 1
    local catcher = A.noteCatcher
    catcher.__scripts.OnMouseDown(catcher, "LeftButton")
    job = A.NoteDialogJob()
    check(dialog:IsShown() and job and job.map == 1 and job.x == 0.25 and job.y == 0.75
        and rawget(dialog, "where").__text:find("On the map in Zone1", 1, true), "Alt-click on the world map opens the box for a note at that spot")
    box:SetText("Hidden cave entrance")
    A.SaveNoteDialog()
    local cave = A.db.notes[#A.db.notes]
    check(cave.text == "Hidden cave entrance" and cave.x == 0.25 and cave.y == 0.75, "and saves it there")
    P.map = 10
    before = #PRINTED
    catcher.__scripts.OnMouseDown(catcher, "LeftButton")
    check(not dialog:IsShown() and printedSince(before, "Zoom the map in"), "on a continent's map it asks to zoom in to a zone")
    P.map = 1
    IsAltKeyDown = function() return true end
    GetCVarBool = function(name) return name == "GamePadEnable" end
    catcher.__scripts.OnMouseDown(catcher, "LeftButton")
    check(not dialog:IsShown(), "in controller mode Alt-click adds nothing")
    local mapOverlay = A.noteOverlay
    mapOverlay.__scripts.OnUpdate(mapOverlay, 1.5)
    check(not catcher:IsMouseEnabled(), "and the frame over the map never takes the clicks (quests stay clickable)")
    GetCVarBool = nil
    mapOverlay.__scripts.OnUpdate(mapOverlay, 1.5)
    check(catcher:IsMouseEnabled(), "with a mouse, holding Alt still lets it take the click")
    IsAltKeyDown = nil
    mapOverlay.__scripts.OnUpdate(mapOverlay, 0.05)
    check(not catcher:IsMouseEnabled(), "and lets go when Alt is let go")
    catcher.__scripts.OnMouseDown(catcher, "LeftButton")
    check(not dialog:IsShown(), "a click without Alt adds nothing")
    WorldMapFrame.GetNormalizedCursorPosition = nil

    -- The help.
    before = #PRINTED
    SlashCmdList.GATHERLOG("help")
    check(printedSince(before, "/glog note [text]") and printedSince(before, "/glog notes - your notes"), "the short help names /glog note and /glog notes")
    before = #PRINTED
    SlashCmdList.GATHERLOG("help all")
    check(printedSince(before, "/glog notes undo") and printedSince(before, "Alt-click the world map"), "/glog help all explains notes in full")

    A.StopRoute()
    if A.IsWindowShown() then A.ToggleWindow() end
    WorldMapFrame.__shown = false
    P.map, P.x, P.y = 1, 0.5, 0.5
    UnitName, PLAYER_GUID = realUnitName, realGuid
end

-- 0.31.2: "visit 1" read oddly for a vein only spotted before.
do
    local savedMap, savedX, savedY, chatter, said = P.map, P.x, P.y, ns.Chatter, nil
    ns.Chatter = function(text) said = text end
    P.map, P.x, P.y = 1, 0.913, 0.077
    ns.RecordNode("Copper Vein", "seen")
    ns.RecordNode("Copper Vein", "mined")
    check(said == "Copper Vein: first time gathered here.", "spotted, then gathered: " .. tostring(said))
    P.map, P.x, P.y, ns.Chatter = savedMap, savedX, savedY, chatter
end

-- A node you can't gather says why, in the game's words.
do
    local savedMap, savedX, savedY, chatter, said = P.map, P.x, P.y, ns.Chatter, nil
    ns.Chatter = function(text) said = text end
    P.map, P.x, P.y = 1, 0.871, 0.133
    ns.RecordNode("Peacebloom", "failed", true, "herb", nil, "Requires Herbalism.")
    check(said == "Peacebloom: Requires Herbalism. Spot saved.", "refused: the reason, and that the spot is kept: " .. tostring(said))
    P.x = 0.611
    ns.RecordNode("Peacebloom", "failed", false, "herb")
    check(said == "Didn't get Peacebloom. Spot saved.", "a cast that failed: " .. tostring(said))
    P.map, P.x, P.y, ns.Chatter = savedMap, savedX, savedY, chatter
end

-- 0.32.0: herbs, ore, chests and the fishing bobber glow on their plates.
do
    local cvars = { softTargetInteract = "1", SoftTargetIconGameObject = "0", SoftTargetInteractRange = "10", rotateMinimap = "0" }
    local realGet = C_CVar.GetCVar
    C_CVar.GetCVar = function(name) return cvars[name] end
    C_CVar.SetCVar = function(name, value) cvars[name] = value end
    check(ns.db.reachGlow == true and ns.db.reachSound == false, "the glow is on by default, its sound off")
    ns.db.markerSaved = nil
    local changed = ns.ApplyMarkers()
    check(changed == 3 and cvars.SoftTargetIconGameObject == "1" and cvars.softTargetInteract == "3" and cvars.SoftTargetInteractRange == "15", "the glow turns on the game's interact markers: " .. changed)
    check(ns.db.markerSaved.SoftTargetIconGameObject == "0" and ns.db.markerSaved.softTargetInteract == "1", "the player's earlier values are kept")
    check(ns.ApplyMarkers() == 0 and ns.db.markerSaved.softTargetInteract == "1", "applying again changes nothing and keeps the first saved values")
    ns.db.reachGlow = false
    ns.ApplyMarkers()
    check(cvars.SoftTargetIconGameObject == "0" and cvars.softTargetInteract == "1" and cvars.SoftTargetInteractRange == "10" and ns.db.markerSaved == nil, "turning it off puts the earlier values back")
    cvars.SoftTargetInteractRange = "30"
    ns.db.reachGlow = true
    local realLock = InCombatLockdown
    InCombatLockdown = function() return true end
    check(ns.ApplyMarkers() == 0 and cvars.SoftTargetIconGameObject == "0", "nothing is changed in a fight")
    InCombatLockdown = realLock
    ns.MarkersAfterFight()
    check(cvars.SoftTargetIconGameObject == "1", "it is done when the fight ends")
    check(cvars.SoftTargetInteractRange == "30", "a bigger interact range someone set stays")

    -- Plates: nameplate1 a herb (in reach), 2 ore, 3 a chest, 4 the bobber, 5 a mailbox.
    local plates = {}
    for i = 1, 5 do plates[i] = CreateFrame("Frame"); plates[i].UnitFrame = { unit = "nameplate" .. i } end
    local realPlates, realHas, realIsUnit = C_NamePlate, ns.HasProfession, UnitIsUnit
    C_NamePlate = {
        GetNamePlateForUnit = function(unit) return plates[tonumber(unit:match("%d+$") or 0)] end,
        GetNamePlates = function() local list = {}; for _, p in pairs(plates) do list[#list + 1] = p end; return list end,
    }
    ns.HasProfession = function(kind) return kind == "herb" end
    UNITS.nameplate1 = { name = "Silverleaf", guid = "GameObject-0-1-2-3-1618-9" }
    UNITS.nameplate2 = { name = "Copper Vein", guid = "GameObject-0-1-2-3-1731-9" }
    UNITS.nameplate3 = { name = "Battered Chest", guid = "GameObject-0-1-2-3-2843-9" }
    UNITS.nameplate4 = { name = "Fishing Bobber", guid = "GameObject-0-1-2-3-35591-9" }
    UNITS.nameplate5 = { name = "Mailbox", guid = "GameObject-0-1-2-3-32349-9" }
    UnitIsUnit = function(a, b) return a == "nameplate1" and b == "softinteract" end
    check(ns.IsBobber("nameplate4") and not ns.IsBobber("nameplate1"), "the bobber is known by its object number")
    check(ns.GlowKind("nameplate1") == "herb" and ns.GlowKind("nameplate2") == nil and ns.GlowKind("nameplate3") == "chest"
        and ns.GlowKind("nameplate4") == "bobber" and ns.GlowKind("nameplate5") == nil,
        "herbs glow for a herbalist, ore not without Mining, chests and the bobber always, a mailbox never")
    local count, reached, sounds = ns.glowCount, ns.reachGlows, SOUNDS
    NOW = NOW + 100
    for i = 1, 5 do ns.UpdateGlow("nameplate" .. i) end
    check(ns.glowCount == count + 3, "three plates glow: " .. (ns.glowCount - count))
    check(ns.reachGlows == reached + 1 and SOUNDS == sounds, "the herb in reach is noticed, with no sound by default")
    ns.RefreshGlows()
    check(ns.glowCount == count + 3 and ns.reachGlows == reached + 1, "looking again changes nothing, and the same herb isn't noticed twice")
    ns.PlateRemoved("nameplate3"); plates[3] = nil
    check(ns.glowCount == count + 2, "a plate going away takes its glow")
    UNITS.nameplate1 = { name = "Wilted Peacebloom", guid = "GameObject-0-1-2-3-1617-9" }
    ns.db.reachSound = true
    ns.UpdateGlow("nameplate1")
    check(ns.reachGlows == reached + 2 and SOUNDS == sounds + 1 and ns.glowCount == count + 2, "a new herb in reach, with the sound on, plays it")
    ns.db.reachGlow = false
    ns.ApplyMarkers()
    check(ns.glowCount == count, "turning the glow off takes every glow away")
    ns.db.reachGlow, ns.db.reachSound = true, false
    for i = 1, 5 do UNITS["nameplate" .. i] = nil end

    -- Skins.lua: a dead animal gets a sign, once it is looted.
    local realTip, lines, loot, near = C_TooltipInfo, {}, true, true
    C_TooltipInfo = { GetUnit = function() return { lines = lines } end }
    UnitHasLootInteraction = function(unit) return UNITS[unit] ~= nil and loot end
    UnitIsInInteractRange = function(unit) return UNITS[unit] ~= nil and near end
    ns.HasProfession = function(kind) return kind == "skin" end
    -- (An earlier block took every frame's events away.)
    local function Fire(event)
        for _, f in ipairs(Frames()) do if rawget(f, "skinWatcher") then f.__scripts.OnEvent(f, event) end end
    end
    AFTERS = {}
    local function RunAfters()
        local due = AFTERS
        AFTERS = {}
        for _, fn in ipairs(due) do fn() end
    end
    local function Shown() local sign = ns.SkinSign() return sign ~= nil and sign:IsShown() end
    local function Marks()
        ns.RefreshMinimapPins()
        local shown = 0
        for _, f in ipairs(Frames()) do if rawget(f, "skinBody") and f:IsShown() then shown = shown + 1 end end
        return shown
    end
    local realPins, realHide, realYields = ns.db.showMinimapPins, ns.db.hidePins, ns.db.yields
    ns.db.showMinimapPins, ns.db.hidePins, ns.db.yields = true, false, {}
    local boar = { name = "Crag Boar", guid = "Creature-0-1-2-3-1125-9" }
    local skinnable = { { leftText = "Crag Boar" }, { leftText = "Skinnable", leftColor = { r = 0.25, g = 0.75, b = 0.25 } } }
    UNITS.softinteract, lines = boar, skinnable
    Fire("PLAYER_SOFT_INTERACT_CHANGED")
    check(not Shown(), "skins: no sign for a living animal")
    boar.dead = true
    Fire("PLAYER_SOFT_INTERACT_CHANGED")
    check(not Shown() and #ns.skinBodies == 0, "skins: nor before it is looted, whatever its tooltip says")
    loot, near = false, false
    Fire("LOOT_CLOSED"); RunAfters()
    check(Shown() and ns.SkinSign().name:GetText() == "Skin: Crag Boar", "skins: looted: the sign, with its name")
    check(Marks() == 0, "skins: no mark from afar: the game doesn't say where the body is")
    near = true
    Fire("PLAYER_SOFT_INTERACT_CHANGED")
    check(Marks() == 1 and ns.skinBodies[1].name == "Crag Boar", "skins: close to it, it's marked on the minimap")
    Fire("PLAYER_SOFT_INTERACT_CHANGED")
    check(#ns.skinBodies == 1, "skins: one mark for one body")
    UNITS.softinteract = nil
    Fire("PLAYER_SOFT_INTERACT_CHANGED")
    check(Shown(), "skins: passing by, the sign doesn't flicker")
    UNITS.softinteract = boar; Fire("PLAYER_SOFT_INTERACT_CHANGED"); RunAfters()
    check(Shown(), "skins: back within a moment, it stays")
    UNITS.softinteract = nil
    Fire("PLAYER_SOFT_INTERACT_CHANGED"); RunAfters()
    check(not Shown() and Marks() == 1, "skins: walked off: no sign, the mark stays")
    ns.db.hidePins = true
    check(Marks() == 0, "skins: hidden with the other pins")
    ns.db.hidePins = false
    UNITS.softinteract = { name = "Wolf", guid = "Creature-0-1-2-3-69-7", dead = true }
    Fire("PLAYER_SOFT_INTERACT_CHANGED")
    check(Shown() and Marks() == 2, "skins: one you never fought or looted yourself gets the sign and a mark too")
    local lock = InCombatLockdown
    InCombatLockdown = function() return true end
    Fire("PLAYER_REGEN_DISABLED")
    check(not Shown(), "skins: no sign in a fight")
    InCombatLockdown = lock
    Fire("PLAYER_REGEN_ENABLED")
    check(Shown(), "skins: back after it")
    lines = { { leftText = "Wolf" }, { leftText = "Corpse" } }
    Fire("LOOT_CLOSED"); RunAfters()
    check(not Shown() and Marks() == 1, "skins: skinned: the sign and its mark go")
    lines = { { leftText = "Skinnable", leftColor = { r = 1, g = 0.13, b = 0.13 } } }
    Fire("PLAYER_SOFT_INTERACT_CHANGED")
    check(not Shown(), "skins: no sign when your Skinning is too low")
    lines[1].leftColor = nil
    Fire("PLAYER_SOFT_INTERACT_CHANGED")
    check(Shown(), "skins: no color from the game: the sign shows")
    ns.db.reachGlow = false; ns.ApplyMarkers()
    check(not Shown() and Marks() == 0, "skins: off with the glow")
    ns.db.reachGlow = true; ns.ApplyMarkers()
    check(Shown(), "skins: and on with it")
    for _, shape in ipairs({ "beam", "marker", "sparkle" }) do
        ns.db.glowShape = shape
        Fire("PLAYER_SOFT_INTERACT_CHANGED")
        check(ns.SkinSign().icon:IsShown() == (shape ~= "marker"), "skins: one picture with the look " .. shape)
    end
    local old = GetTime
    GetTime = function() return old() + 400 end
    check(Marks() == 0, "skins: the marks go after five minutes")
    GetTime = old
    UNITS.softinteract = { name = "Innkeeper", guid = "Creature-0-1-2-3-99-9" }
    Fire("PLAYER_SOFT_INTERACT_CHANGED"); RunAfters()
    check(not Shown(), "skins: no sign for a person")
    UNITS.softinteract, lines = boar, skinnable
    ns.HasProfession = function(kind) return kind == "herb" end
    Fire("PLAYER_SOFT_INTERACT_CHANGED"); RunAfters()
    check(not Shown(), "skins: only for a skinner")
    C_TooltipInfo = nil
    ns.HasProfession = function() return true end
    local errorsBefore = #(ns.db.errorLog or {})
    Fire("PLAYER_SOFT_INTERACT_CHANGED"); RunAfters()
    check(not Shown() and #(ns.db.errorLog or {}) == errorsBefore, "skins: a client without that tooltip shows none, and no error")
    C_TooltipInfo, UNITS.softinteract, UnitHasLootInteraction, UnitIsInInteractRange = realTip, nil, nil, nil
    ns.db.showMinimapPins, ns.db.hidePins, ns.db.yields = realPins, realHide, realYields
    for index = #ns.skinBodies, 1, -1 do ns.skinBodies[index] = nil end
    ns.RefreshMinimapPins()
    UNITS.nameplate1 = nil
    C_NamePlate, ns.HasProfession, UnitIsUnit = realPlates, realHas, realIsUnit
    C_CVar.GetCVar, C_CVar.SetCVar = realGet, nil
end

-- The name and price above the node in reach (Worth.lua).
do
    local keep = { C_Item, GetLootSlotInfo, GetLootSlotLink, GetLootSourceInfo, GetNumLootItems, C_NamePlate, UnitIsUnit, ns.HasProfession, ns.CanGather, ns.db.yields }
    local names = { [2770] = "Copper Ore", [2835] = "Rough Stone", [2447] = "Peacebloom", [765] = "Silverleaf", [774] = "Malachite" }
    local vendor = { [2770] = 5, [2835] = 2, [2447] = 10 }
    C_Item = setmetatable({ GetItemNameByID = function(id) return names[id] end,
        GetItemInfo = function(id) return names[id], nil, 1, 1, 1, "", "", 20, "", 1, vendor[id] or 0 end }, { __index = keep[1] })
    local drops, source = {}, "GameObject-0-1-2-3-1731-9"
    GetNumLootItems = function() return #drops end
    GetLootSlotInfo = function(slot) return "icon", names[drops[slot][1]], drops[slot][2] end
    GetLootSlotLink = function(slot) return "|Hitem:" .. drops[slot][1] .. "::::|h[x]|h" end
    GetLootSourceInfo = function() return source end
    ns.db.yields = nil
    local function Gather(name, kind, ...)
        drops = { ... }
        ns.NoteGather(name, kind)
        ns.NodeLoot(); ns.NodeLoot()   -- LOOT_READY, then LOOT_OPENED (events are switched off by now)
    end
    check(ns.NodeItem("Copper Vein", "ore") == nil and ns.NodeWorthText("Copper Vein", "ore") == nil, "worth: a vein never mined says nothing about its ore")
    check(ns.NodeItem("Peacebloom", "herb") == 2447 and ns.NodeItem("Wilted Peacebloom", "herb") == nil, "worth: a herb named like its item is known, a new one isn't guessed")
    Gather("Copper Vein", "ore", { 2835, 4 }, { 2770, 2 })
    check(ns.db.yields["Copper Vein"][2770].times == 1 and ns.db.yields["Copper Vein"][2770].total == 2, "worth: the same loot told twice counts once")
    check(ns.NodeItem("Copper Vein", "ore") == 2770, "worth: ore before stone, when both came once")
    Gather("Copper Vein", "ore", { 2770, 1 }); Gather("Copper Vein", "ore", { 774, 1 }, { 2770, 1 })
    check(ns.NodeItem("Copper Vein", "ore") == 2770, "worth: a gem now and then doesn't change it")
    source = "Creature-0-1-2-3-4-5"; Gather("Tin Vein", "ore", { 2835, 1 })
    check(ns.db.yields["Tin Vein"] == nil, "worth: a creature looted right after isn't the vein's")
    source = "GameObject-0-1-2-3-1731-9"
    ns.NoteGather("Tin Vein", "ore"); NOW = NOW + 10; ns.NodeLoot()
    check(ns.db.yields["Tin Vein"] == nil, "worth: nor loot much later")
    source = "Creature-0-1-2-3-4-5"; Gather("Crag Boar", "skin", { 2835, 1 })
    check(ns.NodeItem("Crag Boar", "skin") == 2835, "worth: what an animal's skin gives is learned the same way")
    source = "GameObject-0-1-2-3-1731-9"
    Gather("Battered Chest", "chest", { 2835, 1 })
    check(ns.db.yields["Battered Chest"] == nil, "worth: chests hold something else every time")

    -- Whose price.
    check(ns.NodeWorthText("Copper Vein", "ore") == "Copper Ore  a vendor pays 5c", "worth: no auction price, what a vendor pays: " .. tostring(ns.NodeWorthText("Copper Vein", "ore")))
    JunkMate_AuctionPrice = function(id) return id == 2770 and 96 or nil end
    check(ns.NodeWorthText("Copper Vein", "ore") == "Copper Ore  96c each", "worth: JunkMate's price")
    AuctionMate_PriceOf = function(id) return id == 2770 and 110 or nil end
    check(ns.NodeWorthText("Copper Vein", "ore") == "Copper Ore  1s 10c each", "worth: AuctionMate's first")
    check(ns.NodeWorthText("Peacebloom", "herb") == "a vendor pays 10c", "worth: a name isn't said twice")
    AuctionMate_PriceOf = function() error("broken") end
    check(ns.NodeWorthText("Copper Vein", "ore") == "Copper Ore  96c each", "worth: another addon's error is no trouble")
    AuctionMate_PriceOf, JunkMate_AuctionPrice = nil, nil
    Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function() return 90 end, GetAuctionAgeByItemID = function() return 40 end } } }
    check(ns.NodeWorthText("Copper Vein", "ore"):find("vendor", 1, true), "worth: a price 40 days old is left out")
    Auctionator.API.v1.GetAuctionAgeByItemID = function() return 2 end
    check(ns.NodeWorthText("Copper Vein", "ore") == "Copper Ore  90c each", "worth: Auctionator's alone will do")
    Auctionator = nil
    check(ns.Coins(12345) == "1g 23s" and ns.Coins(200) == "2s", "worth: short amounts")
    ns.CanGather = function() return "no", 65 end
    check(ns.NodeWorthText("Tin Vein", "ore") == "Needs Mining 65", "worth: too hard for this character, it says so")
    ns.CanGather = function() return "yes" end

    -- On the plate.
    local plates = {}
    for i = 1, 2 do plates[i] = CreateFrame("Frame"); plates[i].UnitFrame = { unit = "nameplate" .. i, name = CreateFrame("Frame") }; plates[i].UnitFrame.name:Hide() end
    C_NamePlate = { GetNamePlateForUnit = function(unit) return plates[tonumber(unit:match("%d+$"))] end, GetNamePlates = function() return plates end }
    ns.HasProfession = function() return true end
    UNITS.nameplate1 = { name = "Copper Vein", guid = "GameObject-0-1-2-3-1731-9" }
    UNITS.nameplate2 = { name = "Copper Vein", guid = "GameObject-0-1-2-3-1731-8" }
    local reach = 1
    UnitIsUnit = function(a, b) return a == "nameplate" .. reach and b == "softinteract" end
    ns.RefreshGlows()
    local label = ns.NodeLabel()
    check(label and label:IsShown() and label.plate == plates[1] and label.name:GetText() == "Copper Vein"
        and label.worth:GetText() == "Copper Ore  a vendor pays 5c", "label: on the node in reach only, its name and what it's worth")
    reach = 2; ns.RefreshGlows()
    check(label.plate == plates[2] and label:IsShown(), "label: goes along to the next one")
    plates[2].UnitFrame.name:Show(); ns.RefreshGlows()
    check(label.name:GetText() == "" and label.worth:GetText() ~= "", "label: the game's own name isn't doubled")
    reach = 9; ns.RefreshGlows()
    check(not label:IsShown() and label.plate == nil, "label: gone when nothing is in reach")
    reach = 1; ns.RefreshGlows(); ns.PlateRemoved("nameplate1")
    check(not label:IsShown(), "label: gone with the node")
    ns.db.nodeLabel = false; ns.RefreshGlows()
    check(not label:IsShown(), "label: the option turns it off")
    ns.db.nodeLabel = true
    UNITS.nameplate1, UNITS.nameplate2 = nil, nil
    plates = {}; ns.RefreshGlows()
    C_Item, GetLootSlotInfo, GetLootSlotLink, GetLootSourceInfo, GetNumLootItems, C_NamePlate, UnitIsUnit, ns.HasProfession, ns.CanGather, ns.db.yields = unpack(keep, 1, 10)
end

-- How nodes glow (GlowPage.lua).
do
    if not ns.IsWindowShown() then ns.ToggleWindow() end
    ns.ShowOptionsPage()
    ns.db.glowShape, ns.db.glowSize, ns.db.glowBright, ns.db.glowColors = nil, "huge", nil, nil
    check(ns.GlowChosen("glowShape") == "sparkle" and ns.GlowChosen("glowSize") == "medium", "glow look: older saved data, or a value it doesn't know: the usual look")
    ns.glowLookButton.__scripts.OnClick(ns.glowLookButton)
    local page = ns.glowPage
    check(ns.IsGlowPageShown() and page.padCover == true and OWN_WINDOW.padFirst() == page.rows[1].buttons[1], "glow look: opens over the options, the cursor on the shape chosen")
    check(ns.glowPageBottom <= 438, "glow look: fits the window: " .. ns.glowPageBottom)
    check(OWN_WINDOW.padHints().close == "Back", "glow look: B says Back")
    local combos = 0
    for a = 1, 3 do for b = 1, 3 do for c = 1, 3 do for d = 1, 3 do
        for row, choice in ipairs({ a, b, c, d }) do
            local button = page.rows[row].buttons[choice]
            button.__scripts.OnClick(button)
        end
        local shape = ns.GlowChosen("glowShape")
        for _, sample in ipairs(page.samples) do
            local on = 0
            for _, twinkle in ipairs(sample.glow.twinkles) do if twinkle.on then on = on + 1 end end
            assert((on > 0) == (shape == "sparkle") and sample.glow.beam:IsShown() == (shape == "beam") and sample.glow.marker:IsShown() == (shape == "marker"), "one shape at a time")
        end
        combos = combos + 1
    end end end end
    check(combos == 81, "glow look: every mix of choices draws, one shape at a time")
    for _, row in ipairs(page.rows) do
        local ticks = 0
        for _, button in ipairs(row.buttons) do if button.tick:IsShown() then ticks = ticks + 1 end end
        assert(ticks == 1, "one tick in each row")
    end
    check(OWN_WINDOW.padFirst() == page.rows[1].buttons[3], "glow look: with Marker chosen the cursor starts there")
    local seen = {}
    for _, kind in ipairs({ "ore", "herb", "fish", "chest", "skin" }) do seen[table.concat({ ns.GlowColor(kind) }, ",")] = true end
    local many = 0; for _ in pairs(seen) do many = many + 1 end
    check(many == 5, "glow look: the color-blind set has a color for each kind")
    ns.db.reachGlow = false; ns.HideGlowPage(); ns.ShowGlowPage()
    check(page.off:GetText():find("switched off", 1, true), "glow look: says so when the glow is off")
    ns.db.reachGlow = true
    check(OWN_WINDOW.padBack() == true and not ns.IsGlowPageShown() and ns.IsSettingsShown(), "glow look: B goes back to the options")
    ns.ShowGlowPage()
    ns.ToggleWindow(); ns.ToggleWindow()
    check(not ns.IsGlowPageShown() and not ns.IsSettingsShown(), "glow look: closed with the window, the next opening starts afresh")
    ns.ToggleWindow()
    for key, value in pairs(ns.GLOW_DEFAULTS) do ns.db[key] = value end
end

-- What a controller can't do is said, with what to do instead.
do
    local was = ns.PadHints.PadUI
    local function Pad(on) ns.PadHints.PadUI = function() return on end end
    Pad(true); ns.ShowErrorCopy()
    local copy, focus = _G.GatherLogErrorCopy, 0
    copy.box.SetFocus = function() focus = focus + 1 end
    ns.ShowErrorCopy()
    check(copy.how:GetText():find("takes a keyboard", 1, true) and copy.how:GetText():find("screenshot", 1, true) and focus == 0,
        "controller: the bug report page says copying takes a keyboard, and doesn't open one over itself")
    Pad(false); ns.ShowErrorCopy()
    check(copy.how:GetText():find("Press Ctrl+C", 1, true) and focus == 1, "mouse: the bug report page as before")
    copy:Hide()
    ns.PadHints.PadUI = was
end
