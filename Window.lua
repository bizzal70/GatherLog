local _, ns = ...

local WIDTH, HEIGHT = 780, 480
local HEADER_HEIGHT, STATS_HEIGHT, FOOTER_HEIGHT = 40, 24, 54
local PADDING = 12
local TYPE_WIDTH, TYPE_ROW = 290, 24
local ZONE_WIDTH, ZONE_ROW = WIDTH - TYPE_WIDTH - PADDING * 3, 64
local LIST_TOP = HEADER_HEIGHT + STATS_HEIGHT + 30
local LIST_HEIGHT = HEIGHT - LIST_TOP - FOOTER_HEIGHT - PADDING
local SCORE_BAR_WIDTH = 86

local UI = ns.UI
local Fill, Gradient, Outline, Label, Heading = UI.Fill, UI.Gradient, UI.Outline, UI.Label, UI.Heading
local Num, Click, CreateButton, CreateList = UI.Num, UI.Click, UI.CreateButton, UI.CreateList
local ACCENT_R, ACCENT_G, ACCENT_B = unpack(UI.ACCENT)

local window, typeList, zoneList, contextLabel, statsLabel, emptyText
local skillLabel, optionsButton, pinsButton, notesButton
local summaryTitle, summaryDetail, startButton, mapButton, stopButton, panelButton
local zoneHeading
local tabs = {}
local profession = "ore"   -- which tab is showing; the key of a kind
local selectedTypes = {}
local selectedZone
local topScore = 1
-- The window opens on "Where should I go?" (Where.lua); the lists of every
-- place are behind it.
local onLists = false

---------------------------------------------------------------------------
-- Type rows: checkbox, colour swatch, name, node count
---------------------------------------------------------------------------

-- The swatch colour for one type of the open tab's kind.
local function Tint(name)
    local kind = ns.KINDS[profession]
    if kind.Tint then
        return kind.Tint(name)
    end
    return kind.tint[1], kind.tint[2], kind.tint[3]
end

local function BuildTypeRow(row)
    row.selected = Fill(row, ACCENT_R, ACCENT_G, ACCENT_B, 0.16)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.06)

    local box = CreateFrame("Frame", nil, row)
    box:SetSize(12, 12)
    box:SetPoint("LEFT", 8, 0)
    Fill(box, 0, 0, 0, 0.5)
    Outline(box, ACCENT_R, ACCENT_G, ACCENT_B, 0.7)
    row.check = box:CreateTexture(nil, "ARTWORK")
    row.check:SetPoint("TOPLEFT", 3, -3)
    row.check:SetPoint("BOTTOMRIGHT", -3, 3)
    row.check:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)

    row.swatch = row:CreateTexture(nil, "ARTWORK")
    row.swatch:SetSize(10, 10)
    row.swatch:SetPoint("LEFT", box, "RIGHT", 8, 0)

    row.name = Label(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", row.swatch, "RIGHT", 7, 0)
    row.name:SetPoint("RIGHT", -44, 0)
    row.count = Label(row, "GameFontHighlightSmall", "RIGHT")
    row.count:SetPoint("RIGHT", -8, 0)
    row.count:SetTextColor(0.72, 0.72, 0.72)
end

local function ConfigureTypeRow(row, item)
    local selected
    if item.any then
        selected = not next(selectedTypes)
        row.swatch:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
    else
        selected = selectedTypes[item.name] or false
        row.swatch:SetColorTexture(Tint(item.name))
    end
    row.name:SetText(item.name)
    -- A node type this character lacks the skill for is greyed, with the
    -- skill it needs if that is known.
    local able, need = "yes", nil
    if not item.any then
        able, need = ns.CanGather(item.name, profession)
    end
    if able == "no" then
        row.name:SetTextColor(0.55, 0.55, 0.55)
        row.count:SetText(need and ("|cffff5050needs %d|r"):format(need) or "|cffff5050skill too low|r")
    else
        row.name:SetTextColor(1, 1, 1)
        row.count:SetText(Num(item.nodes))
    end
    row.selected:SetShown(selected)
    row.check:SetShown(selected)
end

---------------------------------------------------------------------------
-- Zone cards: rank badge, name, score bar, details, level and faction tags
---------------------------------------------------------------------------

local PVP_TAGS = {
    hostile = "|cffff5050Hostile|r",
    contested = "|cffffa040Contested|r",
    friendly = "|cff50d050Friendly|r",
    sanctuary = "|cff50c0ffSanctuary|r",
}

local function LevelRange(zone)
    if zone.minLevel == zone.maxLevel then
        return tostring(zone.minLevel)
    end
    return zone.minLevel .. "-" .. zone.maxLevel
end

local function TagText(zone)
    local tags = {}
    if zone.minLevel then
        if zone.tooHigh then
            tags[#tags + 1] = "|cffff5050Level " .. LevelRange(zone) .. "|r"
        else
            tags[#tags + 1] = "|cffb0b0b0Level " .. LevelRange(zone) .. "|r"
        end
    end
    if zone.pvp and PVP_TAGS[zone.pvp] then
        tags[#tags + 1] = PVP_TAGS[zone.pvp]
    end
    if zone.tooHard > 0 then
        tags[#tags + 1] = ("|cffff5050Skill too low for %d|r"):format(zone.tooHard)
    end
    return table.concat(tags, "   ")
end

local function TravelText(zone)
    if not zone.travel then
        return "no known way there"
    elseif zone.here and zone.travel < 50 then
        return "you are here"
    elseif zone.via and zone.via ~= "" then
        return Num(zone.travel) .. " yd by known routes"
    elseif zone.here or zone.via then
        return Num(zone.travel) .. " yd away"
    end
    return Num(zone.travel) .. " yd in a straight line"
end

-- Short, for the list: "3,840+" is as the crow flies, so at least that far.
local function ShortTravel(zone)
    if not zone.travel then return "no known way" end
    if zone.here and zone.travel < 50 then return "you are here" end
    return Num(zone.travel) .. ((zone.here or zone.via) and " yd away" or "+ yd away")
end

-- Explains how the score was reached.
local function ZoneOnEnter(row)
    local zone = row.item
    if not zone then return end
    if not ns.PadHints.Own(row, "ANCHOR_RIGHT") then return end
    GameTooltip:AddLine(zone.name)
    GameTooltip:AddLine(("%s nodes: %s mined before, %s only spotted or attempted"):format(
        Num(zone.nodeCount), Num(zone.minedCount), Num(zone.nodeCount - zone.minedCount)), 1, 1, 1)
    GameTooltip:AddLine(("One lap of the loop: %s yd"):format(Num(zone.loop)), 1, 1, 1)
    GameTooltip:AddLine("Getting there: " .. TravelText(zone), 1, 1, 1)
    if zone.via and zone.via ~= "" then
        GameTooltip:AddLine(zone.via, 0.7, 0.7, 0.7, true)
    end
    if zone.minLevel then
        local sources = {
            game = "as the game reports it",
            seen = "going by the creatures seen there",
            book = "as it was in the original game; not yet confirmed here",
        }
        GameTooltip:AddLine(("Level %s, %s"):format(LevelRange(zone), sources[zone.levelSource]), 0.7, 0.7, 0.7, true)
    end
    if zone.tooHigh then
        GameTooltip:AddLine("That is above this character, so the score is cut heavily.", 1, 0.35, 0.35, true)
    end
    if zone.pvp == "hostile" then
        GameTooltip:AddLine("Hostile to this character's faction, so the score is cut.", 1, 0.35, 0.35, true)
    end
    if zone.tooHard > 0 then
        GameTooltip:AddLine(("%s of the nodes need more skill than this character has, and are not counted."):format(Num(zone.tooHard)), 1, 0.35, 0.35, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(("Score %.1f: reliable nodes per 1,000 yd, counting the trip and one lap."):format(zone.score), ACCENT_R, ACCENT_G, ACCENT_B, true)
    GameTooltip:Show()
end

local function BuildZoneRow(row)
    -- The card is inset so neighbouring cards have a gap between them.
    local card = CreateFrame("Frame", nil, row)
    card:SetPoint("TOPLEFT", 0, -2)
    card:SetPoint("BOTTOMRIGHT", 0, 2)
    Fill(card, 1, 1, 1, 0.045)
    row.selected = Fill(card, ACCENT_R, ACCENT_G, ACCENT_B, 0.14, "BORDER")
    row.stripe = card:CreateTexture(nil, "ARTWORK")
    row.stripe:SetPoint("TOPLEFT")
    row.stripe:SetPoint("BOTTOMLEFT")
    row.stripe:SetWidth(3)
    row.stripe:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetPoint("TOPLEFT", card)
    hover:SetPoint("BOTTOMRIGHT", card)
    hover:SetColorTexture(1, 1, 1, 0.05)

    local badge = CreateFrame("Frame", nil, card)
    badge:SetSize(26, 26)
    badge:SetPoint("LEFT", 12, 0)
    row.badgeFill = Fill(badge, 0, 0, 0, 0.45)
    Outline(badge, ACCENT_R, ACCENT_G, ACCENT_B, 0.6)
    row.rank = Label(badge, "GameFontNormal", "CENTER")
    row.rank:SetPoint("CENTER")

    row.title = Label(card, "GameFontNormalLarge")
    row.title:SetPoint("TOPLEFT", 48, -12)
    row.title:SetPoint("RIGHT", card, "RIGHT", -(SCORE_BAR_WIDTH + 60), 0)
    row.title:SetTextColor(1, 1, 1)

    row.detail = Label(card, "GameFontHighlightSmall")
    row.detail:SetPoint("BOTTOMLEFT", 48, 12)
    row.detail:SetTextColor(0.75, 0.75, 0.75)

    -- Score as a bar relative to the best zone, with the figure beside it.
    row.score = Label(card, "GameFontNormal", "RIGHT")
    row.score:SetPoint("TOPRIGHT", -10, -13)
    local track = CreateFrame("Frame", nil, card)
    track:SetSize(SCORE_BAR_WIDTH, 6)
    track:SetPoint("RIGHT", row.score, "LEFT", -8, 0)
    Fill(track, 0, 0, 0, 0.5)
    row.bar = track:CreateTexture(nil, "ARTWORK")
    row.bar:SetPoint("TOPLEFT")
    row.bar:SetPoint("BOTTOMLEFT")
    row.bar:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)

    row.tags = Label(card, "GameFontHighlightSmall", "RIGHT")
    row.tags:SetPoint("BOTTOMRIGHT", -10, 12)
    -- The levels matter more: a long way there is cut short before them (it is
    -- in full at the bottom of the window and in the tooltip).
    row.detail:SetPoint("BOTTOMRIGHT", row.tags, "BOTTOMLEFT", -10, 0)

    row:SetScript("OnEnter", ZoneOnEnter)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function ConfigureZoneRow(row, zone)
    local isSelected = zone == selectedZone
    row.rank:SetText(zone.rank)
    row.title:SetText(zone.name)
    row.detail:SetText(("%s nodes   %s yd loop   %s"):format(Num(zone.nodeCount), Num(zone.loop), ShortTravel(zone)))
    row.score:SetText(("%.1f"):format(zone.score))
    row.bar:SetWidth(math.max(1, SCORE_BAR_WIDTH * math.min(1, zone.score / topScore)))
    row.tags:SetText(TagText(zone))
    row.selected:SetShown(isSelected)
    row.stripe:SetShown(isSelected)
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

local function SelectionText()
    local names = {}
    for name in pairs(selectedTypes) do
        names[#names + 1] = name
    end
    if #names == 0 then return ns.KINDS[profession].any:lower() end
    table.sort(names)
    return table.concat(names, ", ")
end

local function UpdateFooter()
    local _, route = ns.GetRoute()
    stopButton:SetShown(route ~= nil)
    -- With a controller: into the route panel, for Skip and Stop.
    panelButton:SetShown(route ~= nil and not ns.db.navHidden and ns.PadHints.PadUI())

    if selectedZone then
        summaryTitle:SetText(("%s  |cffb0b0b0for %s|r"):format(selectedZone.name, SelectionText()))
        local via = selectedZone.via
        if via and via ~= "" then
            summaryDetail:SetText("Trip: " .. via)
        else
            summaryDetail:SetText(("%s nodes on a %s yd loop, %s"):format(
                Num(selectedZone.nodeCount), Num(selectedZone.loop), TravelText(selectedZone)))
        end
        startButton:Show()
        mapButton:Show()
    else
        summaryTitle:SetText("")
        summaryDetail:SetText("")
        startButton:Hide()
        mapButton:Hide()
    end
end

local function StatsText()
    local totalNodes, zones, flights, crossings, transports = 0, 0, 0, 0, 0
    for _, nodes in pairs(ns.db.nodes) do
        totalNodes = totalNodes + #nodes
        if #nodes > 0 then zones = zones + 1 end
    end
    for _ in pairs(ns.db.flights) do
        flights = flights + 1
    end
    for _, link in ipairs(ns.db.links) do
        if link.kind == "walk" then crossings = crossings + 1 else transports = transports + 1 end
    end
    return ("%s nodes in %s zones      %s flight masters      %s zone crossings      %s transports"):format(
        Num(totalNodes), Num(zones), Num(flights), Num(crossings), Num(transports))
end

-- Which page is up: Notes and Options lie over whichever was there.
local function PlaceWhere()
    if not window then return end
    if onLists or ns.IsNotesPageShown() or ns.IsSettingsShown() then
        ns.HideWherePage()
    elseif ns.IsWhereShown() then
        ns.RefreshWhere()
    else
        ns.ShowWherePage(window, HEADER_HEIGHT + 1, WIDTH - 2)
    end
end

local function Refresh()
    PlaceWhere()
    local level, faction = UnitLevel("player"), UnitFactionGroup("player")
    local mapID = C_Map.GetBestMapForUnit("player")
    contextLabel:SetText(("Level %s %s  |cff808080in|r  %s"):format(
        ns.IsUsable(level) and tostring(level) or "?",
        ns.IsUsable(faction) and faction or "",
        ns.IsUsable(mapID) and ns.MapName(mapID) or "an unknown place"))

    -- The open tab's profession and this character's skill in it, shown at
    -- the right of the strip under the header.
    local skillInfo = ns.KINDS[profession].skill
    local skillName = skillInfo and skillInfo.name
    if skillName then
        local skill = ns.GetSkill(profession)
        if skill then
            skillLabel:SetText(("%s |cffffffff%d|r"):format(skillName, skill))
        else
            skillLabel:SetText(("This character has not learned %s"):format(skillName))
        end
    else
        skillLabel:SetText("")
    end

    local kind = ns.KINDS[profession]
    for key, tab in pairs(tabs) do
        tab.selected:SetShown(key == profession)
    end
    zoneHeading:SetText(kind.heading)

    local types, total = ns.GetNodeTypes(profession)
    statsLabel:SetText(StatsText())

    local known = {}
    for _, entry in ipairs(types) do
        known[entry.name] = true
    end
    for name in pairs(selectedTypes) do
        if not known[name] then selectedTypes[name] = nil end
    end

    local items = { { any = true, name = kind.any, nodes = total } }
    for _, entry in ipairs(types) do
        items[#items + 1] = entry
    end
    typeList.items = items
    typeList.Refresh()

    local ranked = ns.RankZones(selectedTypes, profession)
    for rank, zone in ipairs(ranked) do
        zone.rank = rank
    end
    topScore = ranked[1] and ranked[1].score > 0 and ranked[1].score or 1
    -- Keep the chosen zone across refreshes; otherwise pick the best one.
    local previous = selectedZone and selectedZone.mapID
    selectedZone = ranked[1]
    for _, zone in ipairs(ranked) do
        if zone.mapID == previous then selectedZone = zone end
    end
    zoneList.items = ranked
    zoneList.Refresh()

    emptyText:SetShown(#ranked == 0)
    UpdateFooter()
end

local function OnTypeClicked(item)
    if item.any then
        for name in pairs(selectedTypes) do
            selectedTypes[name] = nil
        end
    else
        selectedTypes[item.name] = not selectedTypes[item.name] or nil
    end
    selectedZone = nil
    zoneList.offset = 0
    Refresh()
end

local function SelectProfession(key)
    if profession == key then return end
    profession = key
    for name in pairs(selectedTypes) do
        selectedTypes[name] = nil
    end
    selectedZone = nil
    typeList.offset, zoneList.offset = 0, 0
    Refresh()
end

-- One segment of the profession switch above the type list.
local function CreateTab(parent, key, width)
    local tab = CreateFrame("Button", nil, parent)
    tab:SetSize(width, 22)
    Fill(tab, 0, 0, 0, 0.35)
    tab.selected = Fill(tab, ACCENT_R, ACCENT_G, ACCENT_B, 0.45, "BORDER")
    Outline(tab, ACCENT_R, ACCENT_G, ACCENT_B, 0.45, "ARTWORK")
    local hover = tab:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.08)
    local label = Label(tab, "GameFontHighlightSmall", "CENTER")
    label:SetPoint("CENTER")
    label:SetText(ns.KINDS[key].label)
    tab:SetScript("OnClick", function()
        Click()
        SelectProfession(key)
    end)
    tab.key = key
    tabs[key] = tab
    return tab
end

local function OnZoneClicked(zone)
    selectedZone = zone
    zoneList.Refresh()
    UpdateFooter()
end

local function StartSelectedRoute()
    local zone = selectedZone
    if not zone then return end
    ns.StartRoute(zone.mapID, zone.route, profession)
    ns.RefreshPins()
    ns.Print(("Route to %s: %d %s, about %d yards per loop."):format(zone.name, #zone.route,
        ns.KINDS[profession].plural:lower(), zone.loop))
    window:Hide()
end

local function ShowSelectedOnMap()
    if not selectedZone then return end
    if InCombatLockdown() then
        ns.Print("The map cannot be opened from here during combat.")
        return
    end
    C_Map.OpenWorldMap(selectedZone.mapID)
end

local function StopActiveRoute()
    ns.StopRoute()
    ns.RefreshPins()
    ns.Print("Route stopped.")
    UpdateFooter()
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local function CreateCloseButton(parent)
    local close = CreateFrame("Button", nil, parent)
    close:SetSize(HEADER_HEIGHT, HEADER_HEIGHT)
    close:SetPoint("RIGHT")
    local hover = close:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(0.9, 0.2, 0.2, 0.45)
    -- The cross is two drawn strokes, so it needs no font glyph or texture.
    for _, direction in ipairs({ 1, -1 }) do
        local stroke = close:CreateLine(nil, "ARTWORK")
        stroke:SetThickness(2)
        stroke:SetColorTexture(0.9, 0.9, 0.9, 1)
        stroke:SetStartPoint("CENTER", close, -6, 6 * direction)
        stroke:SetEndPoint("CENTER", close, 6, -6 * direction)
    end
    close:SetScript("OnClick", function() window:Hide() end)
    return close
end

-- Opens or shuts the map notes page; the options page goes while it's up.
local function SetNotesOpen(open)
    if not window then return end
    if open then
        ns.HideSettings()
        optionsButton.label:SetText("Options")
        ns.ShowNotesPage(window, HEADER_HEIGHT + 1, WIDTH - 2, HEIGHT - HEADER_HEIGHT - 2)
        PlaceWhere()
    elseif ns.IsNotesPageShown() then
        ns.HideNotesPage()
        Refresh()
    end
    notesButton.label:SetText(open and "Back" or "Notes")
end

-- "Where should I go?" (true) or the lists of every place (false).
function ns.ShowWhere(on)
    onLists = not on
    if window and window:IsShown() then
        Refresh()
        if onLists and ns.DPad then ns.DPad.Start(window) end
    end
end

function ns.GetWindow() return window end

function ns.CloseWindow()
    if window then window:Hide() end
end

local function CreateWindow()
    window = CreateFrame("Frame", "GatherLogWindow", UIParent)
    window:SetSize(WIDTH, HEIGHT)
    ns.RestorePosition(window, "windowPosition")
    ns.OnPositionsReset(function() ns.RestorePosition(window, "windowPosition") end)
    -- Scaled down to fit a small screen, such as a handheld's.
    ns.RegisterFit(window, WIDTH, HEIGHT)
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:Hide()
    Gradient(window, "BACKGROUND", 0.035, 0.035, 0.045, 0.97, 0.085, 0.08, 0.085, 0.97)
    Outline(window, ACCENT_R, ACCENT_G, ACCENT_B, 0.55)
    -- Lets Escape close the window.
    tinsert(UISpecialFrames, "GatherLogWindow")

    ns.CloseWithPadB(_G["GatherLogWindow"], "GatherLogWindow")
    -- A soft dark rim outside the border, standing in for a drop shadow.
    local shadow = CreateFrame("Frame", nil, window)
    shadow:SetPoint("TOPLEFT", -3, 3)
    shadow:SetPoint("BOTTOMRIGHT", 3, -3)
    shadow:SetFrameLevel(math.max(0, (window:GetFrameLevel() or 1) - 1))
    Fill(shadow, 0, 0, 0, 0.45)

    -- Header: drag handle, icon, title, who and where, close.
    local header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_HEIGHT)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() window:StartMoving() end)
    header:SetScript("OnDragStop", function()
        window:StopMovingOrSizing()
        ns.SavePosition(window, "windowPosition")
    end)
    Gradient(header, "BACKGROUND", 0.11, 0.085, 0.06, 1, 0.22, 0.165, 0.11, 1)
    local rule = header:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    rule:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.8)

    local iconFrame = CreateFrame("Frame", nil, header)
    iconFrame:SetSize(26, 26)
    iconFrame:SetPoint("LEFT", 9, 0)
    Outline(iconFrame, ACCENT_R, ACCENT_G, ACCENT_B, 0.8, "OVERLAY")
    local icon = iconFrame:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexture("Interface\\Icons\\Trade_Mining")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local title = Label(header, "GameFontNormalLarge")
    title:SetPoint("LEFT", iconFrame, "RIGHT", 10, 0)
    title:SetText("GatherLog")
    title:SetTextColor(1, 0.9, 0.75)

    local close = CreateCloseButton(header)
    -- Opens the options page over the lists, and reads "Back" while it is up.
    optionsButton = CreateButton(header, "Options", 76, false, function()
        -- From the glow page it goes back to the options.
        if ns.IsGlowPageShown() then ns.HideGlowPage() return end
        SetNotesOpen(false)
        local open = ns.ToggleSettings(window, HEADER_HEIGHT + 1)
        optionsButton.label:SetText(open and "Back" or "Options")
        PlaceWhere()
    end)
    optionsButton:SetHeight(24)
    optionsButton:SetPoint("RIGHT", close, "LEFT", -4, 0)
    -- One click hides every pin on both maps; another brings them back.
    pinsButton = CreateButton(header, ns.db.hidePins and "Show pins" or "Hide pins", 86, false, function()
        ns.TogglePins()
    end)
    pinsButton:SetHeight(24)
    pinsButton:SetPoint("RIGHT", optionsButton, "LEFT", -4, 0)
    ns.OnPinsToggled(function(hidden) pinsButton.label:SetText(hidden and "Show pins" or "Hide pins") end)
    -- The map notes page (Notes.lua), over the lists like the options page;
    -- reads "Back" while it is up.
    notesButton = CreateButton(header, "Notes", 70, false, function()
        SetNotesOpen(not ns.IsNotesPageShown())
    end)
    notesButton:SetHeight(24)
    notesButton:SetPoint("RIGHT", pinsButton, "LEFT", -4, 0)
    -- With a controller, B shuts the notes page first, then the window.
    -- The controller's cursor starts on Start, or on the lists' chosen place.
    window.padFirst = function()
        if ns.IsGlowPageShown() then return ns.GlowPageFirst() end
        if ns.IsNotesPageShown() or ns.IsSettingsShown() then return nil end
        if ns.IsWhereShown() then return ns.WhereFirst() end
        for _, row in ipairs(zoneList.rows or {}) do
            if row:IsShown() then return row end
        end
    end

    -- From the lists it goes back to "Where should I go?".
    window.padHints = function()
        return { close = (ns.IsNotesPageShown() or ns.IsGlowPageShown() or onLists and not ns.IsSettingsShown()) and "Back" or nil }
    end
    window.padBack = function()
        if ns.IsGlowPageShown() then
            ns.HideGlowPage()
            return true
        end
        if ns.IsNotesPageShown() then
            SetNotesOpen(false)
            return true
        end
        if onLists and not ns.IsSettingsShown() then
            ns.ShowWhere(true)
            return true
        end
        return false
    end
    local how = CreateButton(header, "How to use", 92, false, function() ns.ShowHowTo(window) end)
    how:SetHeight(24)
    how:SetPoint("RIGHT", notesButton, "LEFT", -4, 0)
    window.how = how
    contextLabel = Label(header, "GameFontHighlight", "RIGHT")
    contextLabel:SetPoint("RIGHT", how, "LEFT", -10, 0)
    contextLabel:SetPoint("LEFT", title, "RIGHT", 10, 0)     -- cut short, never over the title
    contextLabel:SetWordWrap(false)

    -- A one-line count of what the account has learned so far.
    local stats = CreateFrame("Frame", nil, window)
    stats:SetPoint("TOPLEFT", 1, -(HEADER_HEIGHT + 1))
    stats:SetPoint("TOPRIGHT", -1, -(HEADER_HEIGHT + 1))
    stats:SetHeight(STATS_HEIGHT)
    Fill(stats, 0, 0, 0, 0.3)
    statsLabel = Label(stats, "GameFontDisableSmall")
    local where = CreateButton(stats, "< Where should I go?", 150, false, function() ns.ShowWhere(true) end)
    where:SetHeight(20)
    where:SetPoint("LEFT", PADDING, 0)
    window.where = where
    statsLabel:SetPoint("LEFT", where, "RIGHT", 12, 0)
    skillLabel = Label(stats, "GameFontDisableSmall", "RIGHT")
    skillLabel:SetPoint("RIGHT", -PADDING, 0)
    statsLabel:SetPoint("RIGHT", skillLabel, "LEFT", -12, 0)   -- cut short, never over it

    local kinds = ns.KindList()
    local tabWidth = (TYPE_WIDTH - 2 * (#kinds - 1)) / #kinds
    local previousTab
    for _, kind in ipairs(kinds) do
        local tab = CreateTab(window, kind.key, tabWidth)
        if previousTab then
            tab:SetPoint("LEFT", previousTab, "RIGHT", 2, 0)
        else
            tab:SetPoint("BOTTOMLEFT", window, "TOPLEFT", PADDING, -(LIST_TOP - 3))
        end
        previousTab = tab
    end

    typeList = CreateList(window, TYPE_WIDTH, LIST_HEIGHT, TYPE_ROW, BuildTypeRow, ConfigureTypeRow, OnTypeClicked)
    typeList:SetPoint("TOPLEFT", PADDING, -LIST_TOP)
    Fill(typeList, 0, 0, 0, 0.25)
    Outline(typeList, 1, 1, 1, 0.06)

    local zoneLeft = TYPE_WIDTH + PADDING * 2
    zoneHeading = Heading(window, "")
    zoneHeading:SetPoint("TOPLEFT", zoneLeft + 2, -(LIST_TOP - 16))
    local scoreHeading = Label(window, "GameFontDisableSmall", "RIGHT")
    scoreHeading:SetPoint("TOPRIGHT", -(PADDING + 10), -(LIST_TOP - 16))
    scoreHeading:SetText("score")

    zoneList = CreateList(window, ZONE_WIDTH, LIST_HEIGHT, ZONE_ROW, BuildZoneRow, ConfigureZoneRow, OnZoneClicked)
    zoneList:SetPoint("TOPLEFT", zoneLeft, -LIST_TOP)

    emptyText = zoneList:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER")
    emptyText:SetWidth(ZONE_WIDTH - 80)
    emptyText:SetText("Nothing recorded here yet.\n\nGather a node, or just point at one, on any character. The places you find them will be ranked here.")

    -- Footer: what is selected, and what to do with it.
    local footer = CreateFrame("Frame", nil, window)
    footer:SetPoint("BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", -1, 1)
    footer:SetHeight(FOOTER_HEIGHT)
    Fill(footer, 0, 0, 0, 0.35)
    local footerRule = footer:CreateTexture(nil, "ARTWORK")
    footerRule:SetPoint("TOPLEFT")
    footerRule:SetPoint("TOPRIGHT")
    footerRule:SetHeight(1)
    footerRule:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.35)

    startButton = CreateButton(footer, "Start route", 120, true, StartSelectedRoute)
    startButton:SetPoint("RIGHT", -PADDING, 0)
    mapButton = CreateButton(footer, "Show on map", 110, false, ShowSelectedOnMap)
    mapButton:SetPoint("RIGHT", startButton, "LEFT", -8, 0)
    stopButton = CreateButton(footer, "Stop route", 96, false, StopActiveRoute)
    stopButton:SetPoint("RIGHT", mapButton, "LEFT", -8, 0)
    panelButton = CreateButton(footer, "Use panel", 96, false, function()
        window:Hide()
        -- Once the window has let go of the controller.
        C_Timer.After(0.1, function() ns.UseRoutePanel() end)
    end)
    panelButton:SetPoint("RIGHT", stopButton, "LEFT", -8, 0)
    ns.usePanelButton = panelButton

    summaryTitle = Label(footer, "GameFontNormal")
    summaryTitle:SetPoint("TOPLEFT", PADDING + 2, -11)
    summaryTitle:SetPoint("RIGHT", panelButton, "LEFT", -10, 0)
    summaryTitle:SetTextColor(1, 1, 1)
    summaryDetail = Label(footer, "GameFontDisableSmall")
    summaryDetail:SetPoint("BOTTOMLEFT", PADDING + 2, 11)
    summaryDetail:SetPoint("RIGHT", panelButton, "LEFT", -10, 0)
end

function ns.ToggleWindow()
    if not window then
        -- The first time it opens, the window shows this character's own
        -- gathering profession: the first of ore, herbs, fishing and
        -- skinning it has, or ore if it has none.
        profession = ns.ProfessionKinds()[1] or profession
        CreateWindow()
    end
    if window:IsShown() then
        window:Hide()
    elseif not ns.HowToFirst(window) then
        ns.HideSettings()
        optionsButton.label:SetText("Options")
        SetNotesOpen(false)
        onLists = false
        ns.FreshWhere()
        Refresh()          -- before Show: with a controller, nothing may be made in an open window
        window:Show()
    end
end

-- The steps "How to use" shows (HowTo.lua).
local function Icon(name) return "Interface\\Icons\\" .. name end
ns.HOWTO = {
    title = "How to use GatherLog",
    back = "To see this again: How to use, at the top of GatherLog's window.",
    toggle = "ToggleWindow",
    shown = function() return ns.IsWindowShown() end,
    steps = function()
        local found = false
        for _, nodes in pairs(ns.db.nodes) do if next(nodes) then found = true break end end
        local pad = ns.PadHints.PadUI()
        return {
            { icon = Icon("Trade_Mining"), head = "Play as you always do",
                text = "GatherLog remembers every ore vein, herb, fishing pool, chest and rare you gather or point at. Nothing to press." },
            { icon = Icon("INV_Misc_Spyglass_02"), head = "Choose where to go",
                text = (found and "" or "After your first finds: ") .. (found and "Pick" or "pick")
                    .. " where to go in GatherLog's window. The best place for you is at the top. All places lists every one." },
            { icon = Icon("INV_Misc_Map_01"), head = "Press Start",
                text = "An arrow leads you from spot to spot, and they're numbered on the map. "
                    .. (pad and "To skip one or stop, press Use panel in GatherLog's window." or "Skip and Stop are on the arrow's panel.") },
            { icon = Icon("INV_Misc_Note_01"), head = "A place worth remembering?",
                text = "Press Notes, then Add a note here. It's on your map, for all your characters." },
        }
    end,
}

-- Opens the window on its map notes page (/glog notes).
function ns.OpenNotes()
    if not (window and window:IsShown()) then ns.ToggleWindow() end
    SetNotesOpen(true)
end

-- Which tab is open: "ore", "herb", "fish", "skin", "chest" or "rare".
function ns.GetWindowProfession()
    return profession
end

-- Switches the window to one kind's tab, on the lists.
function ns.SelectWindowTab(key)
    if not ns.KINDS[key] then return end
    ns.ShowWhere(false)
    if window then
        SelectProfession(key)
    else
        profession = key
    end
end

-- Whether the lists, with a kind's tab, are what's on show.
function ns.IsListShown()
    return onLists and ns.IsWindowShown()
end

function ns.IsWindowShown()
    return window ~= nil and window:IsShown() and true or false
end

-- Opens the window with its options page showing.
function ns.ShowOptionsPage()
    if not (window and window:IsShown()) then ns.ToggleWindow() end
    SetNotesOpen(false)
    if ns.ToggleSettings(window, HEADER_HEIGHT + 1) then
        optionsButton.label:SetText("Back")
    else
        -- It was already showing; the toggle hid it, so show it again.
        ns.ToggleSettings(window, HEADER_HEIGHT + 1)
        optionsButton.label:SetText("Back")
    end
    PlaceWhere()
end

-- Called when the saved data changes.
function ns.RefreshWindow()
    if window and window:IsShown() then
        Refresh()
    end
end

-- For new records while gathering: ranking every zone is slow once the
-- records span many zones, so redraw at most once a second.
local refreshPending, lastSoon = false, -10
function ns.RefreshWindowSoon()
    if not (window and window:IsShown()) or refreshPending then return end
    local wait = 1 - (GetTime() - lastSoon)
    if wait <= 0 then
        lastSoon = GetTime()
        Refresh()
        return
    end
    refreshPending = true
    C_Timer.After(wait, function()
        refreshPending = false
        lastSoon = GetTime()
        ns.RefreshWindow()
    end)
end
