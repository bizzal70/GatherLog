local _, ns = ...

-- "Where should I go?": the first page of the window. One suggestion with
-- a Start button, and under it the best place for each other thing this
-- character can gather. The lists behind it (Window.lua) show every place.
--
-- The ranking (Analysis.lua) works out a route through every zone, so one
-- kind is looked up per frame: all of them at once could stall the game on
-- a handheld.

local MAX_ROWS = 5          -- places under the big one
local BOTTOM = 430          -- what the page has room for

-- What to do there, and a picture: the icon of an item the kind gives.
local WORDS = {
    ore = { "Mine ore in %s", item = 2770 },
    herb = { "Pick herbs in %s", item = 2447 },
    fish = { "Fish in %s", item = 6303 },
    skin = { "Skin creatures in %s", item = 2318 },
    chest = { "Look for chests in %s", atlas = "VignetteLoot" },
    rare = { "Look for rare creatures in %s", atlas = "VignetteKill" },
}

local page, big, rows, headLabel, whyLabel, orLabel, missLabel, stopButton, panelButton, allButton
local queue, places, watcher = {}, {}, nil
local aim = false           -- put the cursor on Start once the answer is there

---------------------------------------------------------------------------
-- What to suggest
---------------------------------------------------------------------------

-- The kinds worth suggesting: this character's gathering professions, and
-- chests and rares, which need none.
function ns.WhereKinds()
    local kinds = {}
    for _, kind in ipairs(ns.KindList()) do
        if not kind.skill or ns.HasProfession(kind.key) then kinds[#kinds + 1] = kind.key end
    end
    return kinds
end

-- The best place for one kind, or nil when none is known that this
-- character has the skill for.
function ns.BestPlace(kind)
    local zone = ns.RankZones({}, kind, true)[1]
    if zone then zone.kind = kind end
    return zone
end

-- Professions first, best first; chests and rares after them. They're
-- found by chance, so they are the big one only when there is nothing else.
-- A place with only a few spots waits below the ones with more.
local FEW = 5
function ns.SortPlaces(list)
    table.sort(list, function(a, b)
        local manyA, manyB = a.nodeCount >= FEW, b.nodeCount >= FEW
        if manyA ~= manyB then return manyA end
        local craftA, craftB = ns.KINDS[a.kind].skill ~= nil, ns.KINDS[b.kind].skill ~= nil
        if craftA ~= craftB then return craftA end
        if a.score ~= b.score then return a.score > b.score end
        return ns.KINDS[a.kind].order < ns.KINDS[b.kind].order
    end)
    return list
end

function ns.PlaceTitle(place)
    local words = WORDS[place.kind]
    return (words and words[1] or (ns.KINDS[place.kind].plural .. " in %s")):format(place.name)
end

-- "51 spots, mostly Copper Vein and Tin Vein"
-- short: one name, for the small rows.
function ns.PlaceSpots(place, short)
    local counts, names = {}, {}
    for _, node in ipairs(place.route) do
        local name = ns.NodeName(node)
        if name then
            if not counts[name] then counts[name] = 0; names[#names + 1] = name end
            counts[name] = counts[name] + 1
        end
    end
    table.sort(names, function(a, b) return counts[a] > counts[b] or (counts[a] == counts[b] and a < b) end)
    local text = place.nodeCount == 1 and "1 spot" or (ns.UI.Num(place.nodeCount) .. " spots")
    if #names == 1 then return text .. ": " .. names[1] end
    if #names == 2 then return ("%s: %s and %s"):format(text, names[1], names[2]) end
    if #names > 2 and short then return ("%s, mostly %s"):format(text, names[1]) end
    if #names > 2 then return ("%s, mostly %s and %s"):format(text, names[1], names[2]) end
    return text
end

function ns.PlaceTrip(place)
    if place.here then return "You're already there." end
    if place.via and place.via ~= "" then
        -- All on foot: "Walk through Elwynn Forest to Westfall."
        local lands, walk = {}, true
        for step in (place.via .. ", "):gmatch("(.-), ") do
            local land = step:match("^cross into (.+)$")
            if land then lands[#lands + 1] = land else walk = false end
        end
        if walk and #lands > 0 and lands[#lands] == place.name then
            table.remove(lands)
            if #lands == 0 then return "It's the next zone over." end
            return "Walk through " .. table.concat(lands, ", then ") .. "."
        end
        return place.via:sub(1, 1):upper() .. place.via:sub(2) .. "."
    end
    if not place.travel then return "GatherLog doesn't know a way there yet." end
    local yards = math.max(10, math.floor(place.travel / 10 + 0.5) * 10)
    if place.via then return ("About %s yards from you."):format(ns.UI.Num(yards)) end
    return ("At least %s yards from you."):format(ns.UI.Num(yards))
end

-- What to look out for, or nil.
function ns.PlaceWarning(place)
    local parts = {}
    if place.tooHigh then
        -- "book": the original game's levels, not yet seen for real here.
        parts[#parts + 1] = (place.levelSource == "book" and "May be dangerous: level %s." or "Dangerous: level %s."):format(place.minLevel == place.maxLevel and place.minLevel
            or (place.minLevel .. " to " .. place.maxLevel))
    end
    if place.pvp == "hostile" then parts[#parts + 1] = "The other faction's land." end
    return #parts > 0 and table.concat(parts, " ") or nil
end

local function Start(place)
    if not place then return end
    ns.StartRoute(place.mapID, place.route, place.kind)
    ns.RefreshPins()
    ns.Print(("%s: follow the arrow. %s"):format(ns.PlaceTitle(place), ns.PlaceTrip(place)))
    ns.CloseWindow()
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local PAD = 24

local function Picture(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return icon
end

local function SetPicture(icon, kind)
    local item = WORDS[kind] and WORDS[kind].item
    local get = C_Item and C_Item.GetItemIconByID
    local ok, texture
    if item and get then ok, texture = pcall(get, item) end
    if ok and ns.IsUsable(texture) then
        icon:SetTexture(texture)
    else
        -- The game's own map picture for it, else a dot in its map color.
        local atlas = WORDS[kind] and WORDS[kind].atlas
        local known = atlas and C_Texture and C_Texture.GetAtlasInfo and select(2, pcall(C_Texture.GetAtlasInfo, atlas))
        if type(known) == "table" and icon.SetAtlas then
            icon:SetAtlas(atlas)
        else
            icon:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
            icon:SetVertexColor(unpack(ns.KINDS[kind].colors[2]))
            icon:SetTexCoord(0, 1, 0, 1)
            return
        end
    end
    icon:SetVertexColor(1, 1, 1)
    if ok and ns.IsUsable(texture) then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
end

ns.SetKindPicture = SetPicture     -- for the markers in the world (Glow.lua)

local function Text(parent, font, width)
    local label = ns.UI.Label(parent, font)
    label:SetWordWrap(true)
    label:SetWidth(width)
    return label
end

-- A label's real height: with a larger text size a line is taller.
local function Height(label, least)
    local height = label.GetStringHeight and tonumber((label:GetStringHeight())) or 0
    return math.max(least, height)
end

local function CreateRow(index, width)
    local UI = ns.UI
    local row = CreateFrame("Frame", nil, page)
    row:SetSize(width, 42)
    UI.Fill(row, 1, 1, 1, 0.045)
    row.icon = Picture(row, 26)
    row.icon:SetPoint("LEFT", 10, 0)
    row.start = UI.CreateButton(row, "Start", 90, false, function() Start(row.place) end)
    row.start:SetPoint("RIGHT", -10, 0)
    row.title = UI.Label(row, "GameFontHighlight")
    row.title:SetPoint("TOPLEFT", 48, -6)
    row.title:SetPoint("RIGHT", row.start, "LEFT", -10, 0)
    row.detail = UI.Label(row, "GameFontHighlightSmall")
    row.detail:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
    row.detail:SetWidth(width - 48 - 90 - 20)
    row.detail:SetWordWrap(true)
    row.detail:SetTextColor(0.75, 0.75, 0.75)
    return row
end

local function CreatePage(window, topOffset, width)
    local UI = ns.UI
    page = CreateFrame("Frame", nil, window)
    page:SetPoint("TOPLEFT", 1, -topOffset)
    page:SetPoint("BOTTOMRIGHT", -1, 1)
    page:SetFrameLevel((window:GetFrameLevel() or 1) + 10)     -- under Notes and Options
    page:EnableMouse(true)
    page.padCover = true
    page:Hide()
    UI.Fill(page, 0.05, 0.05, 0.06, 1)
    local inner = width - PAD * 2

    big = CreateFrame("Frame", nil, page)
    big:SetPoint("TOPLEFT", PAD, -48)
    big:SetWidth(inner)
    UI.Fill(big, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.10)
    UI.Outline(big, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.55)
    -- Made first: the controller's cursor starts here.
    big.start = UI.CreateButton(big, "Start", 170, true, function() Start(big.place) end)
    big.start:SetHeight(34)
    if ns.DPad then ns.DPad.Go(big.start, 3) end
    big.icon = Picture(big, 44)
    big.icon:SetPoint("TOPLEFT", 16, -16)
    big.title = Text(big, "GameFontNormalLarge", inner - 92)
    big.title:SetPoint("TOPLEFT", 76, -14)
    big.spots = Text(big, "GameFontHighlight", inner - 92)
    big.trip = Text(big, "GameFontHighlight", inner - 92)
    big.warning = Text(big, "GameFontHighlight", inner - 92)
    big.warning:SetTextColor(1, 0.45, 0.35)

    headLabel = UI.Label(page, "GameFontNormalLarge")
    headLabel:SetPoint("TOPLEFT", PAD, -16)

    allButton = UI.CreateButton(page, "All places", 110, false, function() ns.ShowWhere(false) end)
    allButton:SetPoint("TOPRIGHT", -PAD, -10)
    stopButton = UI.CreateButton(page, "Stop route", 100, false, function()
        ns.StopRoute()
        ns.RefreshPins()
        ns.Print("Route stopped.")
        ns.RefreshWindow()
    end)
    stopButton:SetPoint("RIGHT", allButton, "LEFT", -8, 0)
    panelButton = UI.CreateButton(page, "Use panel", 100, false, function()
        ns.CloseWindow()
        -- Once the window has let go of the controller.
        C_Timer.After(0.1, function() ns.UseRoutePanel() end)
    end)
    panelButton:SetPoint("RIGHT", stopButton, "LEFT", -8, 0)
    headLabel:SetPoint("RIGHT", panelButton, "LEFT", -10, 0)

    whyLabel = UI.Label(page, "GameFontDisableSmall")
    whyLabel:SetText("Many spots close together, and a short way there.")
    orLabel = UI.Heading(page, "OR INSTEAD")
    missLabel = Text(page, "GameFontDisableSmall", inner)

    rows = {}
    for index = 1, MAX_ROWS do rows[index] = CreateRow(index, inner) end

    watcher = CreateFrame("Frame", nil, page)
    watcher:SetScript("OnUpdate", function() ns.Try("where", ns.WhereStep) end)
    watcher:Hide()
end

local function List(names)
    if #names < 2 then return names[1] or "" end
    return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end

local function Draw()
    local routeMap, route, index, routeKind = ns.GetRoute()
    local onRoute = route ~= nil and routeKind ~= "note"
    headLabel:SetText(onRoute and ("On your way: stop %d of %d"):format(index or 1, #route) or "Where should I go?")
    stopButton:SetShown(route ~= nil)
    panelButton:SetShown(route ~= nil and not ns.db.navHidden and ns.PadHints.PadUI())

    local looking = #queue > 0
    local place = not looking and places[1] or nil
    big.place = place
    big.start:SetShown(place ~= nil)
    big.icon:SetShown(place ~= nil)
    whyLabel:SetShown(place ~= nil and place.nodeCount >= 5 and place.travel ~= nil and not place.tooHigh)
    local title, spots, trip, warning
    if looking then
        title, spots, trip = "Looking...", "", ""
    elseif place then
        SetPicture(big.icon, place.kind)
        title, spots, trip, warning = ns.PlaceTitle(place), ns.PlaceSpots(place), ns.PlaceTrip(place), ns.PlaceWarning(place)
        big.start.label:SetText(not route and "Start"
            or routeMap == place.mapID and routeKind == place.kind and "Start again" or "Go here instead")
    else
        title = "No places yet"
        spots = "Just play. GatherLog remembers every ore vein, herb, fishing pool, chest and rare creature you gather or point at, on any of your characters."
        trip = "After your first find, this page says where to go for more."
    end
    big.title:SetText(title)
    big.spots:SetText(spots)
    big.trip:SetText(trip)
    big.warning:SetText(warning or "")

    -- Laid out by the text's real height, so larger text fits.
    local y = 14 + Height(big.title, 16) + 7
    for _, label in ipairs({ big.spots, big.trip, big.warning }) do
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", 76, -y)
        if (label:GetText() or "") ~= "" then y = y + Height(label, 13) + 4 end
    end
    if place then
        big.start:ClearAllPoints()
        big.start:SetPoint("TOPLEFT", 76, -(y + 6))
        whyLabel:ClearAllPoints()
        whyLabel:SetPoint("LEFT", big.start, "RIGHT", 14, 0)
        whyLabel:SetPoint("RIGHT", big, "RIGHT", -10, 0)
        y = y + 6 + 34
    end
    big:SetHeight(y + 14)

    y = 48 + y + 14 + 14
    local others = looking and 0 or math.max(0, math.min(MAX_ROWS, #places - 1))
    orLabel:SetShown(others > 0)
    orLabel:ClearAllPoints()
    orLabel:SetPoint("TOPLEFT", PAD, -y)
    if others > 0 then y = y + Height(orLabel, 11) + 7 end
    for i = 1, MAX_ROWS do
        local row, other = rows[i], i <= others and places[i + 1] or nil
        row.place = other
        row:SetShown(other ~= nil)
        if other then
            SetPicture(row.icon, other.kind)
            row.title:SetText(ns.PlaceTitle(other))
            local careful = ns.PlaceWarning(other)
            row.detail:SetText((careful and ("|cffff7359%s|r  "):format(careful) or "") .. ns.PlaceSpots(other, true) .. ".  " .. ns.PlaceTrip(other))
            local height = 6 + Height(row.title, 12) + 3 + Height(row.detail, 10) + 7
            -- Very large text: what doesn't fit is still in All places.
            if y + height > BOTTOM then
                row:Hide()
                row.place = nil
                height = 0
            end
            row:SetHeight(math.max(1, height))
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", PAD, -y)
            if height > 0 then y = y + height + 4 end
        end
    end

    -- What this character could gather but has no places for yet.
    local missing = {}
    if not looking and place then
        for _, key in ipairs(ns.WhereKinds()) do
            local found = false
            for _, one in ipairs(places) do found = found or one.kind == key end
            if not found and ns.KINDS[key].skill then missing[#missing + 1] = ns.KINDS[key].plural:lower() end
        end
    end
    missLabel:SetText(#missing > 0 and ("No places for %s that you have the skill for yet. They show up here once you find some."):format(List(missing)) or "")
    missLabel:ClearAllPoints()
    missLabel:SetPoint("TOPLEFT", PAD, -(y + 4))
    local fits = y + 4 + Height(missLabel, 10) <= BOTTOM
    missLabel:SetShown(#missing > 0 and fits)
    if #missing > 0 and fits then y = y + 4 + Height(missLabel, 10) end
    ns.whereBottom = y          -- for the tests
end

-- Looks up one kind; the last one puts the page together.
function ns.WhereStep()
    local kind = table.remove(queue, 1)
    if kind then places[#places + 1] = ns.BestPlace(kind) end
    if #queue == 0 then
        watcher:Hide()
        ns.SortPlaces(places)
        Draw()
        if aim then
            aim = false
            if ns.DPad then ns.DPad.Start(ns.GetWindow()) end
        end
    end
end

-- Looks again. What was on the page stays until the new answer is there,
-- so it doesn't blink while you gather.
function ns.RefreshWhere()
    if not (page and page:IsShown()) then return end
    if #queue > 0 then return end
    local first = #places == 0
    local kinds = ns.WhereKinds()
    if not next(kinds) then places, aim = {}, false; Draw(); return end
    places, queue = {}, kinds
    if first then Draw() end
    watcher:Show()
end

function ns.ShowWherePage(window, topOffset, width)
    if not page then CreatePage(window, topOffset, width) end
    if page:IsShown() then return end
    page:Show()
    places, queue, aim = {}, {}, true
    ns.RefreshWhere()
end

function ns.HideWherePage()
    if page then page:Hide() end
end

-- The window opens: ask afresh, you may be somewhere else by now.
-- The page itself stays shown while its window is closed, so ShowWherePage
-- doesn't run again: the cursor is asked for here too.
function ns.FreshWhere()
    places, queue, aim = {}, {}, true
end

function ns.IsWhereShown() return page ~= nil and page:IsShown() and true or false end

-- Where the controller's cursor starts: the big Start, or All places while
-- nothing is found yet.
function ns.WhereFirst()
    if #queue > 0 then return nil end
    return big.start:IsShown() and big.start or allButton
end

-- For the tests.
function ns.WherePage() return page, big, rows, { head = headLabel, missing = missLabel, stop = stopButton, all = allButton } end
