local ns = LoadAddon(ADDON_DIR, "GatherLog")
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
check(near(shown[1].__point[4], 35) and near(shown[1].__point[5], 0), "node to the east sits right of centre")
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
check(hr ~= or_ or hg ~= og or hb ~= ob, "herb and ore pins use different colours")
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
UNITS.mouseover = { name = "Old Greyfang", class = "rareelite", level = 24 }
Fire("UPDATE_MOUSEOVER_UNIT")
local rares = ns.db.nodes[12]
check(rares and #rares == 1 and rares[1].kind == "rare" and rares[1].seen == 1 and rares[1].approx and rares[1].level == 24 and rares[1].elite, "mousing over a rare records a sighting with its level")
UNITS.nameplate3 = UNITS.mouseover
Fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
check(#rares == 1 and rares[1].seen == 1, "seeing the same rare again straight away is not counted twice")
P.x = 0.52
UNITS.target = { name = "Old Greyfang", class = "rareelite", level = 24, dead = true }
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
local toggles = 0
ns.ToggleSettings(GatherLogWindow, 41)
for _, f in ipairs(Frames()) do
    if rawget(f, "Refresh") and f.__scripts.OnClick and not rawget(f, "items") then
        f.__scripts.OnClick(f, "LeftButton"); f.__scripts.OnClick(f, "LeftButton"); toggles = toggles + 1
    end
end
check(toggles == 19, "every options checkbox toggles and toggles back (" .. toggles .. ")")
check(ns.db.showPins and ns.db.showMinimapPins and ns.db.beacon and ns.db.sound and ns.db.minimapDetect and ns.db.showKinds.rare
    and not ns.db.quiet and not ns.db.navHidden and not ns.db.navLocked, "options are back where they started")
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
    check(short <= 10 and printedSince(before, "/glog help all - every command") and not printedSince(before, "/glog tomtom"),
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
    local pinsWere, detectWas = ns.db.showMinimapPins, ns.db.minimapDetect
    check(ns.minimapWatching == true, "the minimap is watched while its pins are on")
    ns.db.showMinimapPins, ns.db.minimapDetect = false, true
    ns.RefreshMinimapPins()
    check(ns.minimapWatching == true, "and while blips are recorded from it, with its pins off")
    SlashCmdList.GATHERLOG("detect")
    check(not ns.db.minimapDetect and ns.minimapWatching == false, "with pins and recording both off, the minimap isn't watched at all")
    SlashCmdList.GATHERLOG("minimap")
    check(ns.db.showMinimapPins and ns.minimapWatching == true, "turning the pins back on watches it again")
    ns.db.showMinimapPins, ns.db.minimapDetect = pinsWere, detectWas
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
    check(GatherLogRareBanner.hint:IsShown() and hint:find("/glog pin", 1, true) and hint:find("Pin the last rare on the map", 1, true),
        "with a controller the banner says how to pin it: " .. hint)
    -- With a key set: that key.
    GetBindingKey = function(action) if action == "GATHERLOG_PINRARE" then return "PADRSHOULDER" end end
    GetBindingText = function(key) return key == "PADRSHOULDER" and "RB" or key end
    ns.RareSpotted("Foulmane", mapID, 0.3, 0.3)
    hint = GatherLogRareBanner.hint:GetText()
    check(hint == "Press RB to pin it on the map", "and names the key once one is set: " .. hint)
    -- The key (and /glog pin) puts the pin on it and says so.
    GatherLog_PinRare()
    check(WAYPOINT ~= nil and WAYPOINT[2] == 0.3 and not GatherLogRareBanner:IsShown(), "the key pins the last rare and closes the banner")
    check(tostring(PRINTED[#PRINTED]):find("Map pin on Foulmane", 1, true), "and says so in chat: " .. tostring(PRINTED[#PRINTED]))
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

    check(de.ClassifyNodeName("Silberblatt") == "herb" and de.ClassifyNodeName("Verkümmertes Silberblatt") == "herb", "a German herb name the client knows is recognised at login")
    check(de.ClassifyNodeName("Églantine") == "herb", "and one starting with an accented letter")
    check(de.ClassifyNodeName("Peacebloom") == "herb" and de.ClassifyNodeName("Wilted Peacebloom") == "herb", "the English herb names still work")
    check(requested[2447] and de.ClassifyNodeName("Friedensblume") == nil, "a herb name not cached yet is asked for")
    cache[2447] = "Friedensblume"
    Fire("GET_ITEM_INFO_RECEIVED", 2447, true)
    check(de.ClassifyNodeName("Welke Friedensblume") == "herb", "and recognised once it arrives")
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
