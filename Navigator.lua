local addonName, ns = ...

local ARROW_HALF_LENGTH = 20
local ARROW_HEAD_LENGTH = 16
local ARROW_HEAD_WIDTH = 13
local ARRIVE_SOUND = SOUNDKIT and SOUNDKIT.MAP_PING or 3175

local STEP_ARRIVE_YARDS = 30

local routeMap, route, routeIndex, routeKind
-- While the route's zone is somewhere else, the steps of the trip there
-- (flight masters, crossings, transports) come first.
local travel, travelIndex

-- What the arrow, beacon and pins should point at now: the map it is on,
-- the point itself, and whether it is a step of the trip rather than a node.
function ns.GetGuideTarget()
    if not route then return end
    if travel then
        local step = travel[travelIndex]
        return step.map, step, true
    end
    return routeMap, route[routeIndex], false
end

-- Plans the trip again from wherever the character is now. Called when the
-- route starts and whenever they change zone or land from a flight, so the
-- steps stay right after detours.
local function PlanTravel()
    travel, travelIndex = nil, nil
    if not route then return end
    local currentMap = C_Map.GetBestMapForUnit("player")
    if ns.IsUsable(currentMap) and currentMap == routeMap then return end
    local node = route[routeIndex]
    local steps = ns.PlanTravel(routeMap, node.x, node.y)
    if steps and #steps > 0 then
        travel, travelIndex = steps, 1
    end
end

---------------------------------------------------------------------------
-- In-world beacon: the game's own tracked map pin, moved to the next node.
---------------------------------------------------------------------------

local beaconSet = false
local savedWaypoint          -- the player's own pin, restored when the route ends
local beaconForbidden = false -- the client refused the tracking call this session
local beaconRetry = false     -- tracking was refused in combat; try again after


-- TomTom, when it's installed (many players expect its arrow): the same
-- spot as the map pin gets a TomTom waypoint too, removed with the pin.
-- Off with the "tomtom" setting.
local tomtomUid
function ns.TomTomClear()
    if tomtomUid and type(TomTom) == "table" and TomTom.RemoveWaypoint then
        pcall(TomTom.RemoveWaypoint, TomTom, tomtomUid)
    end
    tomtomUid = nil
end
function ns.TomTomPoint(mapID, x, y, title)
    ns.TomTomClear()
    if not (ns.db and ns.db.tomtom ~= false) or type(TomTom) ~= "table" or not TomTom.AddWaypoint then return false end
    local ok, uid = pcall(TomTom.AddWaypoint, TomTom, mapID, x, y,
        { title = title, persistent = false, minimap = true, world = true, from = "GatherLog" })
    if ok and uid then tomtomUid = uid end
    return ok and uid ~= nil
end
function ns.TomTomLoaded()
    return type(TomTom) == "table" and TomTom.AddWaypoint ~= nil
end

local function ClearBeacon()
    if not beaconSet then return end
    beaconSet = false
    ns.TomTomClear()
    C_Map.ClearUserWaypoint()
    if savedWaypoint then
        pcall(C_Map.SetUserWaypoint, savedWaypoint)
        savedWaypoint = nil
    end
end

local function UpdateBeacon()
    if not route then return end
    if not ns.db.beacon then
        ClearBeacon()
        return
    end
    local targetMap, target = ns.GetGuideTarget()
    if not UiMapPoint or not C_Map.CanSetUserWaypointOnMap(targetMap) then return end

    if not beaconSet and C_Map.HasUserWaypoint() then
        savedWaypoint = C_Map.GetUserWaypoint()
    end
    if not pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(targetMap, target.x, target.y)) then return end
    beaconSet = true
    ns.TomTomPoint(targetMap, target.x, target.y, target.names and next(target.names) or "GatherLog")

    -- The map pin alone is useful; tracking it is what draws the marker in
    -- the world. If the client refuses that call it reports it through the
    -- ADDON_ACTION events below, not through an error.
    if not beaconForbidden then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        if ns.db.debug then
            ns.Print("beacon tracking active: " .. tostring(C_SuperTrack.IsSuperTrackingUserWaypoint()))
        end
    end
end

ns.RefreshBeacon = UpdateBeacon

local ShowTarget

local watcher = CreateFrame("Frame")
watcher:SetScript("OnEvent", function(_, event, addon, functionName)
    if event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_CONTROL_GAINED" then
        if route then
            PlanTravel()
            ShowTarget()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if beaconRetry then
            beaconRetry = false
            UpdateBeacon()
        end
    elseif addon == addonName and ns.IsUsable(functionName) and functionName:find("SuperTrack", 1, true) then
        if event == "ADDON_ACTION_FORBIDDEN" then
            if not beaconForbidden then
                beaconForbidden = true
                ns.Print("This client does not let addons place the in-world marker. The arrow and the map pin still work.")
            end
        else
            beaconRetry = true
        end
    end
end)
for _, event in ipairs({ "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED", "PLAYER_REGEN_ENABLED",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_CONTROL_GAINED" }) do
    pcall(watcher.RegisterEvent, watcher, event)
end

---------------------------------------------------------------------------
-- Arrow panel
---------------------------------------------------------------------------

-- The panel can be hidden while the route still runs, so the work is done
-- by a separate invisible frame (the driver), shown for as long as there
-- is a route.
local NAV_WIDTH, NAV_HEIGHT = 330, 72
local NAV_MAX_WIDTH = 520
local NAV_POINT, NAV_X, NAV_Y = "CENTER", 0, -180
-- With a controller the action buttons are where that is, so it starts at
-- the top instead, just above the rare banner (RareAlert.lua).
local PAD_POINT, PAD_X, PAD_Y = "TOP", 0, -70
local nav
local function PlacePanel()
    if ns.PadHints.PadUI() then
        ns.RestorePosition(nav, "navPosition", PAD_POINT, PAD_X, PAD_Y)
    else
        ns.RestorePosition(nav, "navPosition", NAV_POINT, NAV_X, NAV_Y)
    end
end
local BUTTON_WIDTH, BUTTON_HEIGHT = 60, 34

local driver = CreateFrame("Frame", "GatherLogNavigator", UIParent)
driver:Hide()

nav = CreateFrame("Frame", "GatherLogRoutePanel", UIParent)
nav:SetSize(NAV_WIDTH, NAV_HEIGHT)
nav:SetPoint(NAV_POINT, UIParent, NAV_POINT, NAV_X, NAV_Y)
nav:SetMovable(true)
nav:SetClampedToScreen(true)
nav:EnableMouse(true)
nav:RegisterForDrag("LeftButton")
nav:SetScript("OnDragStart", function(self)
    if ns.db.navLocked then return end
    self:StartMoving()
end)
nav:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    ns.SavePosition(self, "navPosition")
end)
nav:Hide()
-- It is up while you play, so the controller goes in only when asked
-- (GatherLog_Use below; DPad.lua's Browse), and B gives it back.
nav.padAsk = true
nav.padHints = { close = "Done" }
ns.CloseWithPadB(nav, "GatherLogRoutePanel")

-- A gold edge while the controller is in the panel.
local edges = {}
for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true } }) do
    local edge = nav:CreateTexture(nil, "BORDER")
    edge:SetPoint(side[1])
    edge:SetPoint(side[2])
    if side[3] then edge:SetWidth(2) else edge:SetHeight(2) end
    edge:SetColorTexture(1, 0.82, 0.2, 1)
    edge:Hide()
    edges[#edges + 1] = edge
end

local background = nav:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(0, 0, 0, 0.6)

-- The arrow is three thick lines (shaft and two barbs) redrawn at the
-- current heading, so it needs no texture file. Up means straight ahead.
local arrow = CreateFrame("Frame", nil, nav)
arrow:SetSize(56, 56)
arrow:SetPoint("LEFT", nav, "LEFT", 4, 0)

local arrowLines = {}
for i = 1, 3 do
    local line = arrow:CreateLine(nil, "ARTWORK")
    line:SetThickness(5)
    line:SetColorTexture(1, 1, 1, 1)
    arrowLines[i] = line
end

local function DrawArrow(angle)
    -- Unit vector towards the node, and the one at right angles to it.
    local dx, dy = -math.sin(angle), math.cos(angle)
    local px, py = dy, -dx
    local headX, headY = dx * ARROW_HALF_LENGTH, dy * ARROW_HALF_LENGTH
    local baseX, baseY = headX - dx * ARROW_HEAD_LENGTH, headY - dy * ARROW_HEAD_LENGTH

    arrowLines[1]:SetStartPoint("CENTER", arrow, -headX, -headY)
    arrowLines[1]:SetEndPoint("CENTER", arrow, headX, headY)
    arrowLines[2]:SetStartPoint("CENTER", arrow, headX, headY)
    arrowLines[2]:SetEndPoint("CENTER", arrow, baseX + px * ARROW_HEAD_WIDTH, baseY + py * ARROW_HEAD_WIDTH)
    arrowLines[3]:SetStartPoint("CENTER", arrow, headX, headY)
    arrowLines[3]:SetEndPoint("CENTER", arrow, baseX - px * ARROW_HEAD_WIDTH, baseY - py * ARROW_HEAD_WIDTH)

    -- Green when heading straight at the node, through yellow, to red when
    -- it is directly behind.
    local off = math.abs((angle + math.pi) % (2 * math.pi) - math.pi) / math.pi
    local r, g = math.min(1, off * 2), math.min(1, (1 - off) * 2)
    for _, line in ipairs(arrowLines) do
        line:SetVertexColor(r, g, 0.1, 1)
    end
end

local title = nav:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", nav, "TOPLEFT", 66, -9)
title:SetPoint("RIGHT", nav, "RIGHT", -(BUTTON_WIDTH * 2 + 16), 0)
title:SetJustifyH("LEFT")
title:SetWordWrap(false)

local distanceText = nav:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
distanceText:SetPoint("LEFT", nav, "LEFT", 66, -2)
distanceText:SetJustifyH("LEFT")

local detail = nav:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
detail:SetPoint("BOTTOMLEFT", nav, "BOTTOMLEFT", 66, 9)
detail:SetPoint("RIGHT", nav, "RIGHT", -(BUTTON_WIDTH * 2 + 16), 0)
detail:SetJustifyH("LEFT")
detail:SetWordWrap(false)

-- As wide as its words need, so directions aren't cut off. It only grows
-- while a route runs, so Skip and Stop don't move about.
local function FitPanel()
    local need = 0
    for _, text in ipairs({ title, detail }) do
        local ok, width = pcall(function() return text.GetUnboundedStringWidth and text:GetUnboundedStringWidth() or text:GetStringWidth() end)
        if ok and type(width) == "number" and ns.IsUsable(width) and width > need then need = width end
    end
    local width = math.min(NAV_MAX_WIDTH, math.ceil(need) + 66 + BUTTON_WIDTH * 2 + 20)
    if width > (nav.fitWidth or NAV_WIDTH) then
        nav.fitWidth = width
        nav:SetWidth(width)
    end
end
ns.FitRoutePanel, nav.title = FitPanel, title   -- for the tests

-- Big enough to hit on a touchscreen or with a controller's cursor.
local function PanelButton(text, tooltip, onClick)
    local button = CreateFrame("Button", nil, nav)
    button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
    local fill = button:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.2, 0.2, 0.22, 0.9)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.2)
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("CENTER")
    label:SetText(text)
    button.label = label
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnter", function(self)
        if not ns.PadHints.Own(self, "ANCHOR_TOP") then return end
        GameTooltip:AddLine(tooltip, 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

function ShowTarget()
    local _, target, travelling = ns.GetGuideTarget()
    title:SetText(travelling and target.text or ns.NodeName(target))
    FitPanel()
    UpdateBeacon()
    ns.RefreshPins()
end

-- The next stop after one that was not gathered too recently to be worth
-- going back to. nil when every stop was.
local function NextStop(from)
    local index = from
    for _ = 1, #route do
        index = index % #route + 1
        if not ns.IsFresh(route[index]) then return index end
    end
end

-- The route in progress is saved as it goes, so a /reload (or logging
-- back in soon after) carries on with it: the zone, the kind, where each
-- stop is and which one is next, for this character.
local RESUME_SECONDS = 30 * 60

local function CharacterKey()
    local ok, guid = pcall(UnitGUID, "player")
    return ok and ns.IsUsable(guid) and guid or nil
end

local function SaveRoute()
    -- Guidance to a map note isn't carried across a /reload: its stop is
    -- not one of the records ResumeRoute matches against.
    if not route or routeKind == "note" then
        ns.db.activeRoute = nil
        return
    end
    local stops = {}
    for i, node in ipairs(route) do stops[i] = { node.x, node.y } end
    ns.db.activeRoute = { map = routeMap, kind = routeKind, index = routeIndex, stops = stops,
        character = CharacterKey(), saved = time() }
end

-- After arriving, the next stop may already be within reach (two herbs a
-- few steps apart): it only counts as reached once you've stepped away
-- from it and come back, so the route can't race through every stop.
local holdNext = false

local function Advance(arrived)
    holdNext = arrived and true or false
    routeIndex = NextStop(routeIndex) or (routeIndex % #route + 1)
    if arrived and ns.db.sound then
        pcall(PlaySound, ARRIVE_SOUND, "SFX")
    end
    ShowTarget()
    SaveRoute()
end

-- Moves the trip on to the given step, or ends it after the last one.
local function AdvanceTravel(index)
    if index > #travel then
        travel, travelIndex = nil, nil
    else
        travelIndex = index
    end
    if ns.db.sound then
        pcall(PlaySound, ARRIVE_SOUND, "SFX")
    end
    ShowTarget()
end

-- Reaching any later step counts too, so shortcuts are not punished.
local function CheckTravelProgress()
    for index = #travel, travelIndex, -1 do
        local step = travel[index]
        local sx, sy = ns.GetPlayerPositionOnMap(step.map)
        if sx and ns.Distance(step.map, sx, sy, step.x, step.y) < STEP_ARRIVE_YARDS then
            AdvanceTravel(index + 1)
            return true
        end
    end
    return false
end

local stopButton = PanelButton("Stop", "Stop the route", function()
    ns.StopRoute()
    ns.RefreshPins()
    ns.Print("Route stopped.")
end)
stopButton:SetPoint("RIGHT", nav, "RIGHT", -6, 0)

local skipButton = PanelButton("Skip", "Skip to the next stop", function()
    ns.SkipNode()
end)
skipButton:SetPoint("RIGHT", stopButton, "LEFT", -4, 0)

---------------------------------------------------------------------------
-- One controller button for GatherLog (Key Bindings, AddOns, GatherLog:
-- "Use GatherLog with a controller"). It does what fits now: pins the rare
-- on the banner, goes into the route panel (and out again), or opens the
-- window.
---------------------------------------------------------------------------

-- Under Skip and Stop: which button goes in, once one is set.
local useHint = nav:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
useHint:SetPoint("BOTTOMRIGHT", nav, "BOTTOMRIGHT", -8, 3)

-- The picture or name of the button set for it; nil when none is.
function ns.UseKey(size)
    local ok, key = pcall(function() return GetBindingKey and GetBindingKey("GATHERLOG_USE") end)
    if not ok or type(key) ~= "string" or key == "" then return nil end
    local atlas = not key:find("%-") and ns.PadHints.Atlas(key)
    if atlas then return ("|A:%s:%d:%d:0:0|a"):format(atlas, size or 16, size or 16) end
    return GetBindingText and GetBindingText(key, "KEY_") or key
end

function ns.RefreshUseHint()
    local key = ns.PadHints.PadUI() and not nav.padBrowsing and ns.UseKey(14)
    useHint:SetText(key and (key .. " Use") or "")
end

nav.padBrowse = function(on)
    for _, edge in ipairs(edges) do edge:SetShown(on and true or false) end
    ns.RefreshUseHint()
end

function ns.UseRoutePanel()
    if nav.padBrowsing then ns.DPad.Browse(nav, false) return true end
    return ns.DPad.Browse(nav, true, skipButton)
end

function GatherLog_Use()
    if nav.padBrowsing then ns.UseRoutePanel() return end
    if ns.PinShownRare and ns.PinShownRare() then return end
    if InCombatLockdown and InCombatLockdown() then
        ns.Print("Not in a fight: press it again when it's over.")
        return
    end
    if ns.IsWindowShown() then ns.ToggleWindow() return end
    if nav:IsShown() and ns.UseRoutePanel() then return end
    ns.ToggleWindow()
end
BINDING_NAME_GATHERLOG_USE = "Use GatherLog with a controller"

local function FormatSeconds(seconds)
    if seconds >= 60 then
        return ("%dm %02ds"):format(seconds / 60, seconds % 60)
    end
    return ("%ds"):format(seconds)
end

-- The distance, the text and arriving at a stop are worked out five times
-- a second, which is plenty at running or riding speed (a stop is reached
-- within a couple of yards). Only the arrow follows the camera more often,
-- and only when the player has actually turned: it reuses the direction
-- to the stop from the last full update.
ns.ROUTE_UPDATE_SECONDS = 0.2
local ARROW_UPDATE_SECONDS = 0.05
local elapsedTotal, arrowElapsed = 0, 0
local lastEast, lastSouth, lastFacing

local function TurnArrow()
    if not lastEast or not nav:IsShown() then return end
    local facing = GetPlayerFacing()
    if not ns.IsUsable(facing) or facing == lastFacing then return end
    lastFacing = facing
    DrawArrow(math.atan2(-lastEast, -lastSouth) - facing)
end

driver:SetScript("OnUpdate", function(self, elapsed)
    elapsedTotal = elapsedTotal + elapsed
    if elapsedTotal < ns.ROUTE_UPDATE_SECONDS then
        arrowElapsed = arrowElapsed + elapsed
        if arrowElapsed >= ARROW_UPDATE_SECONDS then
            arrowElapsed = 0
            TurnArrow()
        end
        return
    end
    elapsedTotal, arrowElapsed = 0, 0
    ns.routeUpdates = (ns.routeUpdates or 0) + 1   -- for the tests
    lastEast = nil

    if travel and CheckTravelProgress() then return end

    local targetMap, node, travelling = ns.GetGuideTarget()
    local px, py = ns.GetPlayerPositionOnMap(targetMap)
    if not px then
        distanceText:SetText("")
        detail:SetText("Travel to " .. ns.MapName(targetMap))
        arrow:Hide()
        return
    end

    local distance, east, south = ns.Distance(targetMap, px, py, node.x, node.y)
    if routeKind == "note" and not travelling and distance < ns.ARRIVE_YARDS then
        -- A map note is one place: reaching it ends the guidance.
        if ns.db.sound then pcall(PlaySound, ARRIVE_SOUND, "SFX") end
        local text = ns.NodeName(node)
        ns.StopRoute()
        ns.RefreshPins()
        ns.Print(("You're at your note \"%s\"."):format(text))
        return
    end
    if not travelling and distance < ns.ARRIVE_YARDS and #route > 1 then
        if not holdNext then
            Advance(true)
            return
        end
    elseif holdNext then
        holdNext = false
    end

    local speed = GetUnitSpeed("player")
    local eta = ns.IsUsable(speed) and speed > 0 and ("   " .. FormatSeconds(distance / speed)) or ""
    distanceText:SetText(("%d yd%s"):format(distance, eta))

    local inZone = px >= 0 and px <= 1 and py >= 0 and py <= 1
    if travelling then
        detail:SetText(("Step %d of %d to %s"):format(travelIndex, #travel, ns.MapName(routeMap)))
    elseif routeKind == "note" then
        detail:SetText(inZone and "Your map note" or ("Your map note in " .. ns.MapName(routeMap)))
    elseif inZone then
        detail:SetText(("Stop %d of %d   %s"):format(routeIndex, #route,
            node.approx and "approximate spot" or ("gathered %dx"):format(node.count)))
    else
        detail:SetText("In " .. ns.MapName(routeMap))
    end
    FitPanel()

    -- Facing is 0 at north and grows counter-clockwise, so the angle here
    -- is how far to the left of straight ahead the node lies.
    local facing = GetPlayerFacing()
    if not ns.IsUsable(facing) then
        arrow:Hide()
        return
    end
    DrawArrow(math.atan2(-east, -south) - facing)
    lastEast, lastSouth, lastFacing = east, south, facing
    arrow:Show()
end)

-- Shows the panel while a route runs, unless the player hid it. With
-- `place`, also puts it back where it was saved (or its starting place).
function ns.RefreshRoutePanel(place)
    if place or not ns.db.navPosition then PlacePanel() end
    nav:SetShown((route ~= nil and not ns.db.navHidden) and true or false)
    ns.RefreshUseHint()
    -- Once: how to reach Skip and Stop with a controller.
    if nav:IsShown() and not ns.db.toldUse and ns.PadHints.PadUI() and not ns.UseKey() then
        ns.db.toldUse = true
        ns.Print("With a controller: open GatherLog and choose \"Use panel\" for Skip and Stop. Or set one button for it: Options, Key Bindings, AddOns, GatherLog, \"Use GatherLog with a controller\".")
    end
end

-- kind: what the route follows ("ore", "herb", ...). startIndex: the stop
-- to begin at (a resumed route); otherwise the first one not fresh.
function ns.StartRoute(mapID, nodes, kind, startIndex)
    routeMap, route, routeIndex = mapID, nodes, 1
    holdNext = false
    routeKind = kind or (nodes[1] and ns.NodeProfession(nodes[1])) or nil
    if startIndex then
        routeIndex = math.max(1, math.min(startIndex, #nodes))
    elseif ns.IsFresh(route[1]) then
        routeIndex = NextStop(1) or 1
    end
    PlanTravel()
    ShowTarget()
    driver:Show()
    ns.RefreshRoutePanel()
    SaveRoute()
end

-- One place to go to, a map note (Notes.lua): a route with a single stop,
-- so the arrow panel, the beacon, the minimap's rim pin and the trip
-- between zones all work as they do for a route. Its kind is "note";
-- reaching it ends the guidance. The stop carries the note (stop.note).
function ns.GuideTo(mapID, x, y, title, note)
    local stop = { x = x, y = y, count = 0, names = { [title or "Map note"] = 1 }, note = note }
    ns.StartRoute(mapID, { stop }, "note", 1)
end

-- After a /reload, or logging back in within half an hour on the same
-- character: the saved route carries on at the stop it had reached. Stops
-- forgotten since are left out. Returns whether a route was resumed.
function ns.ResumeRoute()
    local saved = ns.db.activeRoute
    if type(saved) ~= "table" or route then return false end
    local fresh = type(saved.saved) == "number" and time() - saved.saved < RESUME_SECONDS
    if not fresh or not saved.character or saved.character ~= CharacterKey() then
        ns.db.activeRoute = nil
        return false
    end
    local nodes, index = {}, nil
    for i, stop in ipairs(saved.stops or {}) do
        for _, node in ipairs(ns.db.nodes[saved.map] or {}) do
            if math.abs(node.x - stop[1]) < 1e-6 and math.abs(node.y - stop[2]) < 1e-6 then
                nodes[#nodes + 1] = node
                if i <= (saved.index or 1) then index = #nodes end
                break
            end
        end
    end
    if #nodes == 0 then
        ns.db.activeRoute = nil
        return false
    end
    ns.StartRoute(saved.map, nodes, saved.kind, index or 1)
    ns.Print(("Carrying on your route in %s: stop %d of %d."):format(ns.MapName(saved.map), routeIndex, #route))
    return true
end

function ns.StopRoute()
    routeMap, route, routeIndex, routeKind = nil, nil, nil, nil
    if ns.db then ns.db.activeRoute = nil end
    travel, travelIndex = nil, nil
    ClearBeacon()
    driver:Hide()
    nav:Hide()
    nav.fitWidth = nil
    nav:SetWidth(NAV_WIDTH)
end

function ns.SkipNode()
    if not route then
        ns.Print("No route is active. Open /glog to start one.")
        return
    end
    if travel then
        AdvanceTravel(travelIndex + 1)
    else
        Advance(false)
    end
end

-- Returns the active route's map, node list, current index, and kind.
function ns.GetRoute()
    return routeMap, route, routeIndex, routeKind
end

-- Mining a node on the route moves the route on to the one after it.
function ns.OnNodeMined(node)
    if not route then return end
    for index, routeNode in ipairs(route) do
        if routeNode == node then
            routeIndex = index
            Advance(true)
            return
        end
    end
end

ns.onLogin[#ns.onLogin + 1] = function()
    PlacePanel()
    ns.RegisterFit(nav, NAV_WIDTH, NAV_HEIGHT)
    ns.OnPositionsReset(function() ns.RefreshRoutePanel(true) end)
    ns.Try("ResumeRoute", ns.ResumeRoute)
end
