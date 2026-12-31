local addonName, ns = ...

-- Two sightings closer than this are the same node.
ns.MERGE_YARDS = 12
-- A vein takes several strikes; strikes inside this window count as one visit.
ns.REVISIT_SECONDS = 120
-- A kind can widen that with mergeYards, where its position is looser.
-- Names versions before 0.14.2 recorded as ore because they contained
-- "Lode". A Lodestone is not a mining node.
local MISRECORDED = { Lodestone = true }

-- The layout of the saved data (records and settings alike). Whenever a
-- change means existing saved data has to be converted, raise this by one
-- and add the conversion to MIGRATIONS under the new number.
ns.DATA_VERSION = 2

-- MIGRATIONS[n] converts saved data from layout n - 1 to layout n. Each must
-- be safe to run on an account with no records at all.
local MIGRATIONS = {
    -- Layout 2: records of things mistaken for nodes are dropped.
    [2] = function(db)
        for _, nodes in pairs(db.nodes) do
            for index = #nodes, 1, -1 do
                local node = nodes[index]
                local onlyMistakes = next(node.names) ~= nil
                for name in pairs(node.names) do
                    if not MISRECORDED[name] then onlyMistakes = false end
                end
                if onlyMistakes and node.count == 0 then
                    table.remove(nodes, index)
                end
            end
        end
        for name in pairs(MISRECORDED) do
            db.skills[name] = nil
        end
    end,
}

-- Brings saved data up to the layout this version works with. Data saved
-- before the version number existed is layout 1. Data from a newer version
-- of the addon is left exactly as it is, and ns.dataFromNewer is set to its
-- layout so the player can be told.
function ns.MigrateData(db)
    local from = db.version or 1
    if from > ns.DATA_VERSION then
        ns.dataFromNewer = from
        return
    end
    for layout = from + 1, ns.DATA_VERSION do
        MIGRATIONS[layout](db)
        db.version = layout
    end
    db.version = ns.DATA_VERSION
end

-- "GatherLog 0.16.0, saved data layout 2"
function ns.VersionText()
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
    return ("GatherLog %s, saved data layout %d"):format(
        ns.IsUsable(version) and version or "(unknown version)", ns.db.version or 1)
end
-- A node spotted from a distance is matched to the same ore within this range.
ns.APPROX_YARDS = 60
-- The navigator moves on to the next node once you are this close.
ns.ARRIVE_YARDS = 20
ns.ROUTE_MAX_NODES = 60

ns.onLogin = {}
-- Every node name in the saved data, used to recognise nodes on sight.
ns.knownNames = {}

-- GatherLogDB is declared as SavedVariables (not SavedVariablesPerCharacter),
-- so every character on the account shares one node history.
local defaults = {
    debug = false,
    showPins = true,
    showMinimapPins = true,
    hidePins = false,   -- the one-click declutter; leaves the settings above alone
    onlyMyProfessions = true,   -- pins only for kinds this character can gather
    minimapDetect = true,
    -- Minutes a gathered node is left out of routes; 0 turns that off.
    skipRecentMinutes = 10,
    beacon = true,
    sound = true,
    minimapAngle = 3.6,
    quiet = false,      -- no chat line for every node gathered or found
    rareAlert = true,   -- a banner when a living rare turns up (RareAlert.lua)
    findBanner = true,  -- everyday finds in a small banner, not in chat (FindBanner.lua)
    rareSound = true,   -- and a sound with it
    navHidden = false,  -- the route panel is hidden; the route still runs
    navLocked = false,  -- the route panel cannot be dragged
    showMapNotes = true,      -- the player's map notes on the world map (Notes.lua)
    showMinimapNotes = true,  -- and on the minimap
    reachGlow = true,    -- nodes, chests, and the fishing bobber glow in the world (Glow.lua), a sign for animals to skin (Skins.lua)
    glowShape = "sparkle", glowSize = "medium", glowBright = "normal", glowColors = "gold",   -- how it looks (GlowPage.lua)
    nodeLabel = true,    -- the name and price above the node in reach (Worth.lua)
    reachSound = false,  -- a soft sound when a node comes into reach
}

function ns.Print(msg)
    print("|cffd9a066GatherLog|r: " .. tostring(msg))
end

-- Lines about everyday finds ("New node: ...", "Copper Vein, visit 3"):
-- in a small banner (FindBanner.lua) or in chat. The quiet switch silences
-- them; errors, answers to commands and debug output go through ns.Print
-- and always show in chat.
function ns.Chatter(msg)
    if ns.db and ns.db.quiet then return end
    if ns.db and ns.db.findBanner and ns.ShowFind then
        ns.ShowFind(msg)
        return
    end
    ns.Print(msg)
end

---------------------------------------------------------------------------
-- Window positions and size
---------------------------------------------------------------------------

-- Remembers where a window was put, under ns.db[key].
function ns.SavePosition(frame, key)
    local point, _, relativePoint, x, y = frame:GetPoint()
    if point then
        ns.db[key] = { point, relativePoint, x, y }
    end
end

-- Puts a window where it was last left, or at its starting place.
function ns.RestorePosition(frame, key, point, x, y)
    frame:ClearAllPoints()
    local saved = ns.db and ns.db[key]
    if type(saved) == "table" and saved[1] then
        frame:SetPoint(saved[1], UIParent, saved[2] or saved[1], saved[3] or 0, saved[4] or 0)
    else
        frame:SetPoint(point or "CENTER", UIParent, point or "CENTER", x or 0, y or 0)
    end
end

-- Scales a window down so it fits a small screen (a handheld, say), and
-- never up. Returns the scale used.
function ns.FitToScreen(frame, width, height)
    local ok, screenWidth, screenHeight = pcall(function() return UIParent:GetWidth(), UIParent:GetHeight() end)
    local scale = 1
    if ok and type(screenWidth) == "number" and type(screenHeight) == "number"
        and screenWidth > 0 and screenHeight > 0 then
        scale = math.min(1, screenWidth * 0.95 / width, screenHeight * 0.92 / height)
    end
    pcall(frame.SetScale, frame, scale)
    return scale
end

-- Windows that are fitted again whenever the screen size or UI scale changes.
local fitted = {}
function ns.RegisterFit(frame, width, height)
    fitted[#fitted + 1] = { frame, width, height }
    ns.FitToScreen(frame, width, height)
end

do
    local watcher = CreateFrame("Frame")
    watcher:SetScript("OnEvent", function()
        for _, entry in ipairs(fitted) do
            ns.Try("FitToScreen", ns.FitToScreen, entry[1], entry[2], entry[3])
        end
    end)
    for _, event in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) do
        pcall(watcher.RegisterEvent, watcher, event)
    end
end

-- Puts every window back in its starting place.
local resetListeners = {}
function ns.OnPositionsReset(listener) resetListeners[#resetListeners + 1] = listener end
function ns.ResetPositions()
    ns.db.windowPosition, ns.db.navPosition, ns.db.dialogPosition, ns.db.findBannerPosition = nil, nil, nil, nil
    ns.db.noteDialogPosition = nil
    for _, listener in ipairs(resetListeners) do pcall(listener) end
    ns.Print("Every GatherLog window is back in its starting place.")
end

-- Values can be secret on this client (mostly in combat). Secret values
-- cannot be compared or stored, so treat them as missing.
function ns.IsUsable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

-- Returns mapID, x, y (map coordinates 0-1), or nil if unavailable.
function ns.GetPlayerPosition(mapID)
    mapID = mapID or C_Map.GetBestMapForUnit("player")
    if not ns.IsUsable(mapID) then return end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not ns.IsUsable(pos) then return end
    local x, y = pos:GetXY()
    if not ns.IsUsable(x) or not ns.IsUsable(y) then return end
    return mapID, x, y
end

-- Said when ns.GetPlayerPosition comes back empty, with the likely cause,
-- so the player knows it isn't a bug: the game gives addons no map position
-- inside dungeons and other instances, and some maps have no coordinates.
function ns.NoPositionText(what)
    local inInstance = IsInInstance and select(1, IsInInstance())
    local cause = inInstance and ns.IsUsable(inInstance)
        and "you're inside a dungeon or other instance, where the game gives addons no map position"
        or "the game gives addons no map position here (inside dungeons and on some maps without coordinates)"
    return ("Could not read your position%s: %s."):format(what or "", cause)
end

local mapContinents = {}

local function GetMapContinent(mapID)
    local continentID = mapContinents[mapID]
    if continentID == nil then
        continentID = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(0.5, 0.5))
        continentID = ns.IsUsable(continentID) and continentID or false
        mapContinents[mapID] = continentID
    end
    return continentID
end

-- The player's position expressed in another map's coordinates, which may
-- fall outside 0-1 when the player is in a different zone. Returns nil when
-- the map is on another continent or the position is unavailable.
function ns.GetPlayerPositionOnMap(mapID)
    local _, x, y = ns.GetPlayerPosition(mapID)
    if x then return x, y end

    -- Convert through world coordinates, using the same pair of map
    -- functions in both directions so the result is self-consistent.
    local ownMap, ownX, ownY = ns.GetPlayerPosition()
    if not ownMap then return end
    local instanceID, worldX, worldY = ns.ToWorld(ownMap, ownX, ownY)
    if not instanceID or GetMapContinent(mapID) ~= instanceID then return end
    local _, pos = C_Map.GetMapPosFromWorldPos(instanceID, CreateVector2D(worldX, worldY), mapID)
    if not ns.IsUsable(pos) then return end
    x, y = pos:GetXY()
    if not ns.IsUsable(x) or not ns.IsUsable(y) then return end
    return x, y
end

local mapSizes = {}

-- Map size in yards, used to turn map coordinates into distances.
function ns.GetMapSize(mapID)
    local size = mapSizes[mapID]
    if not size then
        local width, height = C_Map.GetMapWorldSize(mapID)
        if not width or not height or width <= 0 or height <= 0 then
            width, height = 1500, 1000
        end
        size = { width, height }
        mapSizes[mapID] = size
    end
    return size[1], size[2]
end

-- Returns distance in yards, plus the east and south components.
function ns.Distance(mapID, x1, y1, x2, y2)
    local width, height = ns.GetMapSize(mapID)
    local dx, dy = (x2 - x1) * width, (y2 - y1) * height
    return math.sqrt(dx * dx + dy * dy), dx, dy
end

function ns.MapName(mapID)
    local info = C_Map.GetMapInfo(mapID)
    return info and info.name or ("map " .. tostring(mapID))
end

-- The ore type seen most often at this spot.
function ns.NodeName(node)
    local bestName, bestCount = "Unknown node", 0
    for name, count in pairs(node.names) do
        if count > bestCount then
            bestName, bestCount = name, count
        end
    end
    return bestName
end

-- Which profession gathers a node: "ore" or "herb". Nodes saved before
-- herbs were tracked have no field and are ore.
function ns.NodeProfession(node)
    return node.kind or "ore"
end

-- The nearest recorded node within maxYards, optionally of one profession.
local function NearestNode(mapID, x, y, maxYards, profession)
    local nodes = ns.db.nodes[mapID]
    if not nodes then return end
    local found, foundIndex, best = nil, nil, maxYards
    for index, node in ipairs(nodes) do
        if not profession or ns.NodeProfession(node) == profession then
            local distance = ns.Distance(mapID, x, y, node.x, node.y)
            if distance <= best then
                found, foundIndex, best = node, index, distance
            end
        end
    end
    return found, foundIndex
end

-- The recorded node of one kind at a place, if there is one.
function ns.FindNode(mapID, x, y, profession)
    return (NearestNode(mapID, x, y, ns.KINDS[profession].mergeYards or ns.MERGE_YARDS, profession))
end

-- Refills the list of node names recognised on sight from the saved data.
function ns.RebuildKnownNames()
    for name in pairs(ns.knownNames) do
        ns.knownNames[name] = nil
    end
    for _, nodes in pairs(ns.db.nodes) do
        for _, node in ipairs(nodes) do
            if not ns.KINDS[ns.NodeProfession(node)].notKnownByName then
                for name in pairs(node.names) do
                    ns.knownNames[name] = ns.NodeProfession(node)
                end
            end
        end
    end
end

-- Whether the maps should draw this node, going by its kind, by the
-- hide-all-pins switch, and (by default) by whether this character has the
-- profession for it. Stops on a route being followed are drawn anyway.
-- None of this affects recording: every character records every node it
-- sees or clicks, for the whole account.
function ns.IsKindShown(node)
    if ns.db.hidePins then return false end
    local kind = ns.NodeProfession(node)
    if ns.db.showKinds[kind] == false then return false end
    if ns.db.onlyMyProfessions and not ns.HasProfession(kind) then return false end
    return true
end

-- Hides every pin on both maps at once, or brings them back as they were.
-- The per-map and per-kind settings are not touched, so showing again
-- restores exactly what was shown before.
local pinsListeners = {}
function ns.OnPinsToggled(listener) pinsListeners[#pinsListeners + 1] = listener end

function ns.SetPinsHidden(hidden)
    ns.db.hidePins = hidden and true or false
    ns.RefreshPins()
    ns.RefreshMinimapPins()
    for _, listener in ipairs(pinsListeners) do listener(ns.db.hidePins) end
    ns.Print(ns.db.hidePins and "All pins hidden. Type /glog hide, or right-click the minimap button, to show them again."
        or "Pins shown.")
end

function ns.TogglePins()
    ns.SetPinsHidden(not ns.db.hidePins)
end

-- For the key binding (Bindings.xml).
function GatherLog_TogglePins()
    ns.TogglePins()
end
BINDING_HEADER_GATHERLOG = "GatherLog"
BINDING_NAME_GATHERLOG_TOGGLEPINS = "Hide or show all pins"

-- Whether a node was gathered so recently that a route should pass it by.
function ns.IsFresh(node)
    local minutes = ns.db.skipRecentMinutes or 0
    if minutes <= 0 or ns.KINDS[ns.NodeProfession(node)].neverStale or not node.lastMined then
        return false
    end
    return time() - node.lastMined < minutes * 60
end

-- Remembers whether this zone is friendly, contested or hostile for the
-- current character's faction, so other characters can be warned later.
local function RecordZoneStatus(mapID)
    local faction = UnitFactionGroup("player")
    local pvpType = C_PvP and C_PvP.GetZonePVPInfo and C_PvP.GetZonePVPInfo()
    if not ns.IsUsable(faction) or not ns.IsUsable(pvpType) then return end
    local zone = ns.db.zones[mapID]
    if not zone then
        zone = {}
        ns.db.zones[mapID] = zone
    end
    zone[faction] = pvpType
end

-- What each kind of evidence counts into, and how long before the same
-- node can be counted again.
local KINDS = {
    mined = { counter = "count", stamp = "lastMined", window = ns.REVISIT_SECONDS },
    failed = { counter = "fails", stamp = "lastFailed", window = ns.REVISIT_SECONDS },
    seen = { counter = "seen", stamp = "lastSeen", window = 600 },
}

-- Keeps the saved records from growing for ever. Run once per login:
--   * a node only ever spotted from a distance (never gathered or tried,
--     and its position approximate) that nobody has seen for half a year
--     is forgotten: it was most likely a passing guess;
--   * a map keeps at most TRIM_PER_KIND nodes of each kind, the least
--     visited and longest unseen going first.
-- Rares are never trimmed (they're seldom seen, and that's the point).
-- Returns how many were forgotten.
ns.TRIM_PER_KIND = 400
ns.TRIM_GUESS_SECONDS = 180 * 86400
function ns.TrimNodes(db, now)
    now = now or time()
    local removed = 0
    for _, nodes in pairs(db and db.nodes or {}) do
        if type(nodes) == "table" then
            local kept, byKind = {}, {}
            for _, node in ipairs(nodes) do
                local kind = ns.NodeProfession(node)
                local guess = node.approx and (node.count or 0) == 0 and (node.fails or 0) == 0
                    and now - (node.last or node.lastSeen or 0) > ns.TRIM_GUESS_SECONDS
                if guess and kind ~= "rare" then
                    removed = removed + 1
                else
                    kept[#kept + 1] = node
                    byKind[kind] = (byKind[kind] or 0) + 1
                end
            end
            for kind, count in pairs(byKind) do
                if kind ~= "rare" and count > ns.TRIM_PER_KIND then
                    local ofKind = {}
                    for _, node in ipairs(kept) do
                        if ns.NodeProfession(node) == kind then ofKind[#ofKind + 1] = node end
                    end
                    table.sort(ofKind, function(a, b)
                        if (a.count or 0) ~= (b.count or 0) then return (a.count or 0) < (b.count or 0) end
                        return (a.last or 0) < (b.last or 0)
                    end)
                    local drop = {}
                    for i = 1, count - ns.TRIM_PER_KIND do drop[ofKind[i]] = true end
                    local left = {}
                    for _, node in ipairs(kept) do
                        if drop[node] then removed = removed + 1 else left[#left + 1] = node end
                    end
                    kept = left
                end
            end
            if #kept ~= #nodes then
                for i = #nodes, 1, -1 do nodes[i] = nil end
                for i, node in ipairs(kept) do nodes[i] = node end
            end
        end
    end
    return removed
end

-- Records evidence of a node at the player's position.
--   kind:   "mined" (successful gather), "failed" (attempt that did not
--           succeed), or "seen" (spotted without gathering, e.g. by an alt).
--   approx: true when the player may be standing some way from the node.
--           A later exact sighting of the same node nearby replaces the
--           approximate position.
--   profession: "ore" (default), "herb", "fish", "skin", "chest" or "rare".
-- Returns the node the evidence was added to.
--   offset: where the node is relative to the player, instead of under
--           their feet. A number is yards straight ahead (a fishing pool is
--           out in the water); a table { east =, north = } is yards on the
--           map (a blip pointed at on the minimap); a table { x =, y = }
--           is a known place in map coordinates (a marker the game shows).
--   why: the game's own words for a refusal ("Requires Herbalism").
function ns.RecordNode(name, kind, approx, profession, offset, why)
    local info = KINDS[kind or "mined"]
    profession = profession or "ore"
    local mapID, x, y = ns.GetPlayerPosition()
    if mapID and offset then
        local width, height = ns.GetMapSize(mapID)
        if type(offset) == "table" and offset.x then
            x, y = offset.x, offset.y
        elseif type(offset) == "table" then
            -- Map y grows south.
            x = x + offset.east / width
            y = y - offset.north / height
        else
            local facing = GetPlayerFacing()
            if ns.IsUsable(facing) then
                -- Facing is 0 at north and grows counter-clockwise.
                x = x - math.sin(facing) * offset / width
                y = y - math.cos(facing) * offset / height
            end
        end
    end
    if not mapID then
        if kind ~= "seen" then
            ns.Print(ns.NoPositionText(", so this node was not recorded"))
        end
        return
    end

    local nodes = ns.db.nodes[mapID]
    if not nodes then
        nodes = {}
        ns.db.nodes[mapID] = nodes
    end

    local now = time()
    -- A herb beside a vein is a separate node, so only match the same profession.
    local node = NearestNode(mapID, x, y, ns.KINDS[profession].mergeYards or ns.MERGE_YARDS, profession)
    if not node then
        -- An approximate sighting belongs to any nearby node of that name,
        -- and an exact one pins down a nearby approximate node.
        local best = ns.APPROX_YARDS
        for _, candidate in ipairs(nodes) do
            if candidate.names[name] and ns.NodeProfession(candidate) == profession
                and (approx or candidate.approx) then
                local distance = ns.Distance(mapID, x, y, candidate.x, candidate.y)
                if distance <= best then
                    node, best = candidate, distance
                end
            end
        end
    end

    local isNew = not node
    if isNew then
        node = { x = x, y = y, count = 0, first = now, last = 0, names = {}, approx = approx or nil,
            kind = profession ~= "ore" and profession or nil }
        nodes[#nodes + 1] = node
    elseif node.approx and not approx then
        node.x, node.y, node.approx = x, y, nil
    end

    -- Each skinned creature is a separate find, so skins are never held back
    -- as repeats of one visit.
    local window = ns.KINDS[profession].repeatsAtOnce and 0 or info.window
    if now - (node[info.stamp] or 0) >= window then
        node[info.counter] = (node[info.counter] or 0) + 1
        node[info.stamp] = now
        node.names[name] = (node.names[name] or 0) + 1
        local quiet = ns.KINDS[profession].quietAfterFirst
        if quiet then
            -- Found over and over in one place: only the first is announced.
            if isNew then
                ns.Chatter(quiet:format(name, ns.MapName(mapID)))
            end
        elseif kind == "seen" then
            if isNew then
                -- Short: it shows in a small banner, and you know the zone.
                ns.Chatter(("Spotted %s%s."):format(name, approx and " (about here)" or ""))
            end
        elseif kind == "failed" then
            why = ns.IsUsable(why) and type(why) == "string" and why:gsub("%s*%.%s*$", "") or ""
            ns.Chatter(why ~= "" and ("%s: %s. Spot saved."):format(name, why) or ("Didn't get %s. Spot saved."):format(name))
        elseif isNew then
            ns.Chatter(("New node: %s in %s (%d known here)."):format(name, ns.MapName(mapID), #nodes))
        else
            -- Only ever spotted before: the first time it's gathered.
            ns.Chatter(node.count <= 1 and ("%s: first time gathered here."):format(name)
                or ("%s, visit %d."):format(name, node.count))
        end
    end
    node.last = now
    if not ns.KINDS[profession].notKnownByName then
        ns.knownNames[name] = profession
    end
    RecordZoneStatus(mapID)

    -- Only actually gathering a node moves a route past it; pointing at it
    -- from a distance does not.
    if (kind or "mined") == "mined" then
        ns.NoteGathered(name, profession)
        ns.OnNodeMined(node)
    end
    ns.RefreshPins()
    ns.RefreshWindowSoon()
    return node
end

---------------------------------------------------------------------------
-- Which kind a route follows
---------------------------------------------------------------------------

-- Words a player may type for each kind: "/glog route herbs".
local KIND_WORDS = {
    ore = "ore", ores = "ore", mining = "ore", mine = "ore", vein = "ore", veins = "ore",
    herb = "herb", herbs = "herb", herbalism = "herb",
    fish = "fish", fishing = "fish", pool = "fish", pools = "fish",
    skin = "skin", skins = "skin", skinning = "skin",
    chest = "chest", chests = "chest", treasure = "chest",
    rare = "rare", rares = "rare",
}
-- The word to suggest for each kind, and one of it in a sentence.
local KIND_SLASH = { ore = "ore", herb = "herbs", fish = "fish", skin = "skins", chest = "chests", rare = "rares" }
local KIND_ONE = { ore = "ore node", herb = "herb", fish = "fishing pool", skin = "skinning spot", chest = "chest", rare = "rare creature" }

function ns.KindFromWord(word)
    local key = type(word) == "string" and KIND_WORDS[word:lower()]
    if key and ns.KINDS[key] then return key end
end

-- One of a kind, in a sentence: "herb", "ore node", "fishing pool".
function ns.KindOne(kind)
    return KIND_ONE[kind] or ns.KINDS[kind].label:lower()
end
local KindOne = ns.KindOne

-- The kinds this character has the gathering profession for, in tab order
-- (ore, herbs, fishing, skinning). Empty when it has none, or the client
-- will not say.
function ns.ProfessionKinds()
    local kinds = {}
    for _, kind in ipairs(ns.KindList()) do
        if kind.skill and ns.GetSkill(kind.key) then
            kinds[#kinds + 1] = kind.key
        end
    end
    return kinds
end

-- The kind a route follows when none is named: the tab showing in the
-- window if its lists are open, otherwise this character's first gathering
-- profession, otherwise the window's last tab (ore to begin with).
function ns.DefaultKind()
    if ns.IsListShown and ns.IsListShown() then
        return ns.GetWindowProfession()
    end
    return ns.ProfessionKinds()[1] or (ns.GetWindowProfession and ns.GetWindowProfession()) or "ore"
end

-- How many records of each kind one zone has.
local function CountKinds(mapID)
    local counts = {}
    for _, node in ipairs(ns.db.nodes[mapID] or {}) do
        local kind = ns.NodeProfession(node)
        counts[kind] = (counts[kind] or 0) + 1
    end
    return counts
end

-- The other kind with the most records in a zone, to suggest instead.
local function OtherKind(counts, kind)
    local best, bestCount
    for _, info in ipairs(ns.KindList()) do
        local count = counts[info.key] or 0
        if info.key ~= kind and count > 0 and (not bestCount or count > bestCount) then
            best, bestCount = info.key, count
        end
    end
    return best
end

-- "/glog route", "/glog route herbs", "/glog route 3", "/glog route herbs 3".
-- A route follows one kind only.
function ns.StartZoneRoute(rest)
    local kind, minVisits
    for word in (rest or ""):gmatch("%S+") do
        if tonumber(word) then
            minVisits = tonumber(word)
        elseif ns.KindFromWord(word) then
            kind = ns.KindFromWord(word)
        else
            ns.Print(("GatherLog has no route for \"%s\". Use ore, herbs, fish, skins, chests or rares."):format(word))
            return
        end
    end
    kind = kind or ns.DefaultKind()
    minVisits = minVisits or 0
    local mapID, x, y = ns.GetPlayerPosition()
    if not mapID then
        ns.Print(ns.NoPositionText())
        return
    end
    local pool = {}
    for _, node in ipairs(ns.db.nodes[mapID] or {}) do
        if ns.NodeProfession(node) == kind and node.count >= minVisits then
            pool[#pool + 1] = node
        end
    end
    local plural = ns.KINDS[kind].plural:lower()
    local other = OtherKind(CountKinds(mapID), kind)
    local route, length = ns.BuildRoute(mapID, x, y, pool)
    if #route == 0 then
        if minVisits > 0 then
            ns.Print(("No %s gathered at least %d times recorded in %s yet."):format(plural, minVisits, ns.MapName(mapID)))
        else
            ns.Print(("No %s recorded in %s yet."):format(plural, ns.MapName(mapID)))
        end
        if other then
            ns.Print(("There are %s here: type /glog route %s."):format(ns.KINDS[other].plural:lower(), KIND_SLASH[other] or other))
        end
        return
    end
    ns.StartRoute(mapID, route, kind)
    ns.Print(("Route through %d %s in %s, about %d yards per loop.%s"):format(#route, plural, ns.MapName(mapID), length,
        other and (" For %s instead: /glog route %s."):format(ns.KINDS[other].plural:lower(), KIND_SLASH[other] or other) or ""))
end

-- For the key bindings (Bindings.xml).
function GatherLog_ToggleWindow() ns.ToggleWindow() end
function GatherLog_RouteZone() ns.StartZoneRoute("") end
function GatherLog_SkipStop() ns.SkipNode() end
function GatherLog_StopRoute()
    ns.StopRoute()
    ns.RefreshPins()
    ns.Print("Route stopped.")
end
BINDING_NAME_GATHERLOG_OPEN = "Open GatherLog"
BINDING_NAME_GATHERLOG_ROUTE = "Route this zone"
BINDING_NAME_GATHERLOG_SKIP = "Skip this spot"
BINDING_NAME_GATHERLOG_STOP = "Stop the route"

local function PrintStats()
    local zones, total = 0, 0
    for _, nodes in pairs(ns.db.nodes) do
        if #nodes > 0 then
            zones = zones + 1
            total = total + #nodes
        end
    end
    ns.Print(("%d nodes recorded across %d zones."):format(total, zones))

    local mapID = ns.GetPlayerPosition()
    local nodes = mapID and ns.db.nodes[mapID]
    if nodes and #nodes > 0 then
        local visits = 0
        for _, node in ipairs(nodes) do
            visits = visits + node.count
        end
        ns.Print(("%s: %d nodes, %d visits."):format(ns.MapName(mapID), #nodes, visits))
    end
end

---------------------------------------------------------------------------
-- Forgetting the nearest record: two presses, and one step of undo
---------------------------------------------------------------------------

local FORGET_YARDS = 30
-- How long "/glog forget" waits for the second one.
ns.FORGET_SLASH_SECONDS = 10

local pendingForget   -- { node =, expires = } after the first press
local lastForgotten   -- { node =, mapID =, index = } for /glog undo

-- The kind forgetting works on: the route's kind while one is followed,
-- otherwise the same kind a new route would follow.
function ns.ForgetKind()
    local _, route, _, routeKind = ns.GetRoute()
    -- (Guidance to a map note has the kind "note", which has no records.)
    if route and routeKind and ns.KINDS[routeKind] then return routeKind end
    return ns.DefaultKind()
end

-- The first press says which record would go; a second press within
-- `seconds` (default ns.FORGET_SLASH_SECONDS) on the same record forgets
-- it. Only records of one kind are considered. Returns "armed" or
-- "forgotten" and the node, or nothing when there is no record near.
function ns.ForgetNearest(kind, seconds)
    kind = kind or ns.ForgetKind()
    local mapID, x, y = ns.GetPlayerPosition()
    if not mapID then
        ns.Print(ns.NoPositionText())
        return
    end
    local node, index = NearestNode(mapID, x, y, FORGET_YARDS, kind)
    if not node then
        pendingForget = nil
        ns.Print(("No %s recorded within %d yards."):format(KindOne(kind), FORGET_YARDS))
        return
    end
    local now = GetTime()
    if not (pendingForget and pendingForget.node == node and now <= pendingForget.expires) then
        pendingForget = { node = node, expires = now + (seconds or ns.FORGET_SLASH_SECONDS) }
        ns.Print(("Forget the %s %s, %d yards away? %s"):format(KindOne(kind), ns.NodeName(node),
            ns.Distance(mapID, x, y, node.x, node.y),
            seconds and "Press again to forget it."
                or ("Type /glog forget again within %d seconds to forget it."):format(ns.FORGET_SLASH_SECONDS)))
        return "armed", node
    end
    pendingForget = nil
    table.remove(ns.db.nodes[mapID], index)
    lastForgotten = { node = node, mapID = mapID, index = index }
    local _, route = ns.GetRoute()
    for _, stop in ipairs(route or {}) do
        if stop == node then
            ns.StopRoute()
            ns.Print("The route stopped, because that was one of its stops.")
            break
        end
    end
    ns.RefreshPins()
    ns.RefreshWindow()
    ns.Print(("Forgot %s. Type /glog undo to bring it back."):format(ns.NodeName(node)))
    return "forgotten", node
end

-- Brings back the record forgotten last. Only the last one is kept, and
-- only until the game is closed or reloaded.
function ns.UndoForget()
    local last = lastForgotten
    if not last then
        ns.Print("There is nothing to undo.")
        return false
    end
    lastForgotten = nil
    local nodes = ns.db.nodes[last.mapID]
    if not nodes then
        nodes = {}
        ns.db.nodes[last.mapID] = nodes
    end
    table.insert(nodes, math.min(last.index, #nodes + 1), last.node)
    if not ns.KINDS[ns.NodeProfession(last.node)].notKnownByName then
        for name in pairs(last.node.names) do
            ns.knownNames[name] = ns.NodeProfession(last.node)
        end
    end
    ns.RefreshPins()
    ns.RefreshWindow()
    ns.Print(("Brought back %s."):format(ns.NodeName(last.node)))
    return true
end

function ns.CanUndoForget()
    return lastForgotten ~= nil
end

---------------------------------------------------------------------------
-- Bug reports
---------------------------------------------------------------------------

-- What /glog debug prints first: what is needed to make sense of a report.
local function PrintReport()
    ns.Print(ns.VersionText() .. ".")
    local ok, build, buildNumber, _, interface = pcall(GetBuildInfo)
    if ok and build then
        ns.Print(("Game client %s (build %s), interface %s."):format(tostring(build), tostring(buildNumber), tostring(interface)))
    end
    local professions = {}
    for _, key in ipairs(ns.ProfessionKinds()) do
        professions[#professions + 1] = ("%s %d"):format(ns.KINDS[key].skill.name, ns.GetSkill(key))
    end
    local level = UnitLevel("player")
    ns.Print(("Character: level %s, professions: %s."):format(ns.IsUsable(level) and tostring(level) or "?",
        #professions > 0 and table.concat(professions, ", ") or "none"))
    local mapID, x, y = ns.GetPlayerPosition()
    if mapID then
        ns.Print(("Zone: %s (map %d), at %.1f, %.1f."):format(ns.MapName(mapID), mapID, x * 100, y * 100))
    else
        ns.Print("Zone: the game is not giving your position.")
    end
    local total, here = {}, mapID and CountKinds(mapID) or {}
    for _, nodes in pairs(ns.db.nodes) do
        for _, node in ipairs(nodes) do
            local kind = ns.NodeProfession(node)
            total[kind] = (total[kind] or 0) + 1
        end
    end
    local parts = {}
    for _, info in ipairs(ns.KindList()) do
        parts[#parts + 1] = ("%s %d (%d here)"):format(info.label:lower(), total[info.key] or 0, here[info.key] or 0)
    end
    ns.Print("Records: " .. table.concat(parts, ", ") .. ".")
    local routeMap, route, routeIndex, routeKind = ns.GetRoute()
    if route and routeKind == "note" then
        ns.Print(("Route: guiding to a map note in %s."):format(ns.MapName(routeMap)))
    elseif route then
        ns.Print(("Route: %d %s in %s, at stop %d."):format(#route, ns.KINDS[routeKind or "ore"].plural:lower(),
            ns.MapName(routeMap), routeIndex))
    else
        ns.Print("Route: none.")
    end
    ns.Print(("Settings: quiet %s, pins hidden %s, only my professions %s, route panel %s."):format(
        ns.db.quiet and "on" or "off", ns.db.hidePins and "yes" or "no", ns.db.onlyMyProfessions and "on" or "off",
        ns.db.navHidden and "hidden" or (ns.db.navLocked and "locked" or "shown")))
end

-- Where problems are reported. ErrorLog.lua puts its "/glog errors" line
-- just above the help line that names it.
ns.ISSUES = "github.com/bizzal70/GatherLog/issues"

-- The short help: what most players use day to day. Everything else is in
-- "/glog help all", so a new player isn't met with thirty lines of chat.
local function PrintShortHelp()
    ns.Print("/glog - open the GatherLog window")
    ns.Print("/glog route - route through this zone's nodes (/glog route herbs, ore, fish, skins, chests or rares)")
    ns.Print("/glog skip - skip to the next stop; /glog stop - stop the route")
    ns.Print("/glog add - record a node where you stand (/glog add herb, fish, skin, chest or rare)")
    ns.Print("/glog forget - forget the nearest record (type it twice); /glog undo brings it back")
    ns.Print("/glog hide - hide all pins on both maps, or show them again")
    ns.Print("/glog quiet - no chat line for every find, or chat lines again")
    ns.Print("/glog note [text] - a note on the map where you stand; /glog notes - your notes")
    ns.Print("/glog help all - every command")
    ns.Print("Found a problem? Report it at " .. ns.ISSUES)
end

local function PrintHelp()
    ns.Print("/glog - open the GatherLog window")
    ns.Print("/glog route - route through one kind of node in this zone: your profession's, or the window's tab")
    ns.Print("/glog route herbs (or ore, fish, skins, chests, rares) [min times gathered] - route through that kind")
    ns.Print("/glog skip - skip to the next node on the route")
    ns.Print("/glog stop - stop the route")
    ns.Print("/glog panel - hide or show the route panel (/glog panel lock, /glog panel reset)")
    ns.Print("/glog reset - put every GatherLog window back in its starting place")
    ns.Print("/glog quiet - no chat line for every node gathered or found, or chat lines again")
    ns.Print("/glog stats - how many nodes are recorded")
    ns.Print("/glog version - the addon's version and the layout of its saved data")
    ns.Print("/glog zone - what is known about this zone's level and faction, and from where")
    ns.Print("/glog travel - how many flight masters and zone connections are recorded")
    ns.Print("/glog travel clear - forget recorded transports (boats and the like)")
    ns.Print("/glog show [kind] - show or hide one kind of pin: ore, herb, fish, skin, chest, rare")
    ns.Print("/glog hide - hide all pins on both maps, or show them again")
    ns.Print("/glog mine - show pins only for this character's professions, or for everything")
    ns.Print("/glog pins - show or hide nodes on the world map")
    ns.Print("/glog minimap - show or hide nodes on the minimap")
    ns.Print("/glog detect - record nodes you point at on the minimap, on or off")
    ns.Print("/glog beacon - turn the in-world marker on the next node on or off")
    ns.Print("/glog sound - turn the arrival sound on or off")
    ns.Print("/glog glow - herbs, ore, chests and the fishing bobber glow, with a sign for animals you can skin, on or off (/glog glow sound: a sound when one is in reach)")
    ns.Print("/glog add [name] - record an ore node where you stand (/glog add herb, fish, skin, chest or rare [name] for the others)")
    ns.Print("/glog forget - forget the nearest record of the kind you are routing (type it twice)")
    ns.Print("/glog undo - bring back the record you forgot last")
    ns.Print("/glog tomtom - TomTom's arrow along routes too, when TomTom is installed (on or off)")
    ns.Print("/glog banner - finds in a small banner, or in chat")
    ns.Print("/glog rares - the banner when a rare turns up, on or off (/glog rares sound for its sound)")
    ns.Print("/glog pin - a map pin on the last rare the banner showed")
    ns.Print("/glog note [text] - a note on the map where you stand (no text: a box asks for it). with a mouse, Alt-click the world map for a note there")
    ns.Print("/glog notes - your map notes, by zone: guide to one, change it or delete it (/glog notes undo brings back the last deleted)")
    ns.Print("/glog debug - facts for a bug report, and turn on messages about casts and tooltips")
    ns.Print("Found a problem? Report it at " .. ns.ISSUES)
end

SLASH_GATHERLOG1 = "/glog"
SLASH_GATHERLOG2 = "/gatherlog"
SlashCmdList.GATHERLOG = function(msg)
    local command, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()
    if command == "" then
        ns.ToggleWindow()
    elseif command == "how" or command == "howto" then
        ns.ShowHowTo(ns.IsWindowShown() and GatherLogWindow or nil)
    elseif command == "route" then
        ns.StartZoneRoute(rest)
    elseif command == "skip" then
        ns.SkipNode()
    elseif command == "stop" then
        GatherLog_StopRoute()
    elseif command == "panel" then
        local option = rest:lower()
        if option == "lock" then
            ns.db.navLocked = not ns.db.navLocked
            ns.Print(ns.db.navLocked and "Route panel locked: it can no longer be dragged. Type /glog panel lock again to unlock it."
                or "Route panel unlocked: drag it wherever you like.")
        elseif option == "reset" then
            ns.db.navPosition = nil
            ns.RefreshRoutePanel(true)
            ns.Print("Route panel back in its starting place.")
        else
            ns.db.navHidden = not ns.db.navHidden
            ns.Print(ns.db.navHidden and "Route panel hidden. A route still runs on the maps; type /glog panel to bring the panel back."
                or "Route panel shown while a route runs.")
        end
        ns.RefreshRoutePanel()
    elseif command == "reset" then
        ns.ResetPositions()
    elseif command == "quiet" then
        ns.db.quiet = not ns.db.quiet
        ns.Print(ns.db.quiet and "Quiet: no chat line for each node gathered or found. Type /glog quiet to have them back."
            or "Chat lines for each node gathered or found are back.")
    elseif command == "undo" then
        ns.UndoForget()
    elseif command == "tomtom" then
        ns.db.tomtom = ns.db.tomtom == false
        if not ns.db.tomtom then ns.TomTomClear() end
        ns.Print(ns.db.tomtom and ("TomTom's arrow points along routes too" .. (ns.TomTomLoaded() and "." or ", once TomTom is installed."))
            or "No TomTom waypoints from GatherLog.")
    elseif command == "banner" then
        ns.db.findBanner = not ns.db.findBanner
        ns.Print(ns.db.findBanner and "Finds show in a small banner near the top of the screen. Drag it to move it."
            or "Finds show in chat again.")
    elseif command == "rares" or command == "rare" then
        local sub = (rest or ""):lower()
        if sub == "sound" then
            ns.db.rareSound = not ns.db.rareSound
            ns.Print(ns.db.rareSound and "The rare alert plays a sound." or "The rare alert is silent.")
        else
            ns.db.rareAlert = not ns.db.rareAlert
            ns.Print(ns.db.rareAlert and "A banner announces rares as they turn up. /glog rares sound turns its sound off or on."
                or "No banner for rares. Type /glog rares to have it back.")
        end
    elseif command == "pin" then
        ns.PinLastRare()
    elseif command == "note" then
        -- The text as typed; none opens the box to type it in.
        ns.AddNoteHere(rest)
    elseif command == "notes" then
        if rest:lower() == "undo" then
            ns.UndoDeleteNote()
        else
            ns.OpenNotes()
        end
    elseif command == "stats" then
        PrintStats()
    elseif command == "version" then
        ns.Print(ns.VersionText() .. ".")
    elseif command == "zone" then
        ns.PrintZoneInfo()
    elseif command == "travel" then
        if rest:lower() == "clear" then
            -- Transports are the one kind of connection that can be learned
            -- wrongly (an unexplained jump looks like a boat ride).
            for index = #ns.db.links, 1, -1 do
                if ns.db.links[index].kind == "transport" then
                    table.remove(ns.db.links, index)
                end
            end
            ns.RefreshPins()
            ns.Print("Recorded transports cleared.")
        else
            ns.PrintTravelStats()
        end
    elseif command == "hide" then
        ns.TogglePins()
    elseif command == "mine" then
        ns.db.onlyMyProfessions = not ns.db.onlyMyProfessions
        ns.RefreshPins()
        ns.RefreshMinimapPins()
        ns.Print(ns.db.onlyMyProfessions
            and "Showing pins only for this character's professions (chests and rares always). Nodes are still recorded for all."
            or "Showing pins for every profession.")
    elseif command == "pins" then
        ns.db.showPins = not ns.db.showPins
        ns.RefreshPins()
        ns.Print("World map pins " .. (ns.db.showPins and "on." or "off."))
    elseif command == "minimap" then
        ns.db.showMinimapPins = not ns.db.showMinimapPins
        ns.RefreshMinimapPins()
        ns.Print("Minimap pins " .. (ns.db.showMinimapPins and "on." or "off."))
    elseif command == "detect" then
        ns.db.minimapDetect = not ns.db.minimapDetect
        ns.RefreshMinimapPins()
        ns.Print("Recording nodes pointed at on the minimap " .. (ns.db.minimapDetect and "on." or "off."))
    elseif command == "beacon" then
        ns.db.beacon = not ns.db.beacon
        ns.RefreshBeacon()
        ns.Print("In-world marker " .. (ns.db.beacon and "on." or "off."))
    elseif command == "glow" then
        if rest:lower() == "sound" then
            ns.db.reachSound = not ns.db.reachSound
            ns.Print("Sound when a node is in reach " .. (ns.db.reachSound and "on." or "off."))
        else
            ns.db.reachGlow = not ns.db.reachGlow
            ns.ApplyMarkers()
            ns.Print(ns.db.reachGlow and "Nodes, chests and the fishing bobber glow, and a sign lights up by an animal you can skin. (This turns on the game's interact markers; they go back to how they were when you turn it off.)"
                or "Glow off; your earlier game settings are back.")
        end
    elseif command == "sound" then
        ns.db.sound = not ns.db.sound
        ns.Print("Arrival sound " .. (ns.db.sound and "on." or "off."))
    elseif command == "add" then
        -- "/glog add herb Peacebloom" records a herb, and likewise for the
        -- other kinds; with no kind given it is ore.
        local kind, kindName = rest:match("^(%a+)%s*(.*)$")
        kind = kind and kind:lower()
        if kind ~= "ore" and ns.KINDS[kind] then
            ns.RecordNode(kindName ~= "" and kindName or ("Manual " .. kind), "mined", false, kind)
        else
            ns.RecordNode(rest ~= "" and rest or "Manual node")
        end
    elseif command == "forget" then
        ns.ForgetNearest(ns.KindFromWord(rest))
    elseif command == "show" then
        local kind = rest:lower()
        if ns.KINDS[kind] then
            ns.db.showKinds[kind] = not ns.db.showKinds[kind]
            ns.RefreshPins()
            ns.RefreshMinimapPins()
            ns.Print(("%s pins %s."):format(kind, ns.db.showKinds[kind] and "shown" or "hidden"))
        else
            ns.Print("Use /glog show ore, herb, fish, skin, chest or rare.")
        end
    elseif command == "debug" then
        if not ns.db.debug then PrintReport() end
        ns.db.debug = not ns.db.debug
        ns.Print(ns.db.debug and "Debug messages on: casts, tooltips and errors are printed. Type /glog debug again to stop them."
            or "Debug messages off.")
    elseif command == "help" and rest:lower() == "all" then
        PrintHelp()
    else
        PrintShortHelp()
    end
end

-- Entry in the minimap's addon list.
function GatherLog_OnAddonCompartmentClick()
    ns.ToggleWindow()
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end
        -- No saved data at all means a new install, which gets a welcome.
        ns.newInstall = GatherLogDB == nil
        GatherLogDB = GatherLogDB or {}
        for key, value in pairs(defaults) do
            if GatherLogDB[key] == nil then
                GatherLogDB[key] = value
            end
        end
        GatherLogDB.nodes = GatherLogDB.nodes or {}
        GatherLogDB.zones = GatherLogDB.zones or {}
        GatherLogDB.flights = GatherLogDB.flights or {}
        GatherLogDB.skills = GatherLogDB.skills or {}
        -- Which kinds of node are drawn on the maps.
        GatherLogDB.showKinds = GatherLogDB.showKinds or {}
        for kind in pairs(ns.KINDS) do
            if GatherLogDB.showKinds[kind] == nil then
                GatherLogDB.showKinds[kind] = true
            end
        end
        GatherLogDB.links = GatherLogDB.links or {}
        GatherLogDB.chars = GatherLogDB.chars or {}
        -- Map notes (Notes.lua): new in 0.31.0, a plain list, so no layout change.
        GatherLogDB.notes = GatherLogDB.notes or {}
        ns.db = GatherLogDB
        if ns.newInstall then ns.db.howToDue = true end    -- "How to use", once (HowTo.lua)
        ns.MigrateData(ns.db)
        -- Once: names saved as herbs or ore by mistake before 0.35.0.
        if not ns.db.tidied then
            local ok, spots = ns.Try("TidyNames", ns.TidyNames, ns.db)
            ns.db.tidied = true
            ns.tidiedSpots = ok and spots or 0   -- said at login
        end
        ns.Try("TrimNodes", ns.TrimNodes, ns.db)
        ns.RebuildKnownNames()
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        if ns.dataFromNewer then
            ns.Print(("Your saved records were written by a newer GatherLog (layout %d; this version understands %d). Update the addon before relying on it, or records may be misread."):format(
                ns.dataFromNewer, ns.DATA_VERSION))
        end
        for _, init in ipairs(ns.onLogin) do
            init()
        end
        -- Flight paths are kept for each character: a deleted one's go.
        C_Timer.After(10, function()
            ns.AskAccount(function() ns.Try("KeepRoster", ns.KeepRoster, ns.db, "chars") end)
        end)
        if (ns.tidiedSpots or 0) > 0 then
            ns.Print(("Removed %d spot%s saved as herbs or ore by mistake (a campfire, a creature). Your real ones are untouched."):format(
                ns.tidiedSpots, ns.tidiedSpots == 1 and "" or "s"))
            ns.tidiedSpots = nil
        end
        if ns.newInstall then
            ns.newInstall = nil
            ns.Print("Welcome! GatherLog remembers where your characters find ore, herbs and more, and routes you back. Type /glog to open it, or /glog help for commands.")
        end
    end
end)
