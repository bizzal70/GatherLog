local _, ns = ...

local PIN_SIZE, TARGET_SIZE = 9, 13
local EDGE_INSET = 5
-- Minimap diameter in yards at each zoom level, used only when the client
-- cannot report its view radius directly.
local OUTDOOR_DIAMETERS = { [0] = 466.67, 400, 333.33, 266.67, 200, 133.33 }

local GetCVar = C_CVar and C_CVar.GetCVar or GetCVar

local holder = CreateFrame("Frame", nil, Minimap)
holder:SetAllPoints(Minimap)
holder:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)

local pins = {}

local function PinOnEnter(self)
    ns.ShowNodeTooltip(self, self.node, "ANCHOR_LEFT")
end

local function PinOnLeave()
    GameTooltip:Hide()
end

local function AcquirePin(index)
    local pin = pins[index]
    if not pin then
        pin = CreateFrame("Frame", nil, holder)
        pin.minimapPin = true
        -- Dark rim so the pin stays readable over any terrain.
        local rim = pin:CreateTexture(nil, "BACKGROUND")
        rim:SetAllPoints()
        rim:SetColorTexture(0, 0, 0, 0.9)
        pin.texture = pin:CreateTexture(nil, "ARTWORK")
        pin.texture:SetPoint("TOPLEFT", 1, -1)
        pin.texture:SetPoint("BOTTOMRIGHT", -1, 1)
        ns.RoundPin(pin, rim, pin.texture)
        pin:SetScript("OnEnter", PinOnEnter)
        pin:SetScript("OnLeave", PinOnLeave)
        -- Hover only, so clicks still reach the minimap underneath.
        if pin.SetMouseClickEnabled then
            pin:SetMouseClickEnabled(false)
        end
        pins[index] = pin
    end
    return pin
end

-- How many yards the minimap shows from its centre to its edge.
local function ViewRadius()
    if C_Minimap and C_Minimap.GetViewRadius then
        local radius = C_Minimap.GetViewRadius()
        if ns.IsUsable(radius) and radius > 0 then return radius end
    end
    local zoom = Minimap:GetZoom()
    return (OUTDOOR_DIAMETERS[ns.IsUsable(zoom) and zoom or 0] or OUTDOOR_DIAMETERS[0]) / 2
end

-- With a rotating minimap, up is the way the player faces instead of
-- north. Returns the sine and cosine of that turn (0 and 1 when fixed).
local function Rotation()
    if GetCVar("rotateMinimap") == "1" then
        local facing = GetPlayerFacing()
        if ns.IsUsable(facing) then
            return math.sin(facing), math.cos(facing)
        end
    end
    return 0, 1
end

-- Map notes (Notes.lua) have their own pins: square, cream, and marked
-- notePin (not minimapPin), so the blip recorder below leaves their
-- tooltips alone and they never count as nodes.
local notePins = {}
local NOTE_SIZE = 9

local function AcquireNotePin(index)
    local pin = notePins[index]
    if not pin then
        pin = CreateFrame("Frame", nil, holder)
        pin.minimapNote = true   -- for the tests: which map it's on
        local rim = pin:CreateTexture(nil, "BACKGROUND")
        rim:SetAllPoints()
        rim:SetColorTexture(0, 0, 0, 0.95)
        pin.texture = pin:CreateTexture(nil, "ARTWORK")
        pin.texture:SetPoint("TOPLEFT", 1.5, -1.5)
        pin.texture:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
        pin.texture:SetColorTexture(unpack(ns.NOTE_COLOR))
        pin:SetScript("OnEnter", function(self)
            if self.notePin then ns.ShowNoteTooltip(self, self.notePin, "ANCHOR_LEFT") end
        end)
        pin:SetScript("OnLeave", PinOnLeave)
        if pin.SetMouseClickEnabled then
            pin:SetMouseClickEnabled(false)
        end
        notePins[index] = pin
    end
    return pin
end

-- Animals looted but not skinned yet (Skins.lua): a small picture of a skin,
-- so they look like nothing else on the map.
ns.skinBodies = ns.skinBodies or {}
local bodyPins = {}
local BODY_SIZE = 14

local function AcquireBodyPin(index)
    local pin = bodyPins[index]
    if not pin then
        pin = CreateFrame("Frame", nil, holder)
        pin.minimapPin = true      -- its tooltip is not a node's
        pin.skinBody = true        -- for the tests
        pin:SetSize(BODY_SIZE, BODY_SIZE)
        local rim = pin:CreateTexture(nil, "BACKGROUND")
        rim:SetAllPoints()
        rim:SetColorTexture(0, 0, 0, 0.95)
        pin.texture = pin:CreateTexture(nil, "ARTWORK")
        pin.texture:SetPoint("TOPLEFT", 1, -1)
        pin.texture:SetPoint("BOTTOMRIGHT", -1, 1)
        ns.SetKindPicture(pin.texture, "skin")
        ns.RoundPin(pin, rim, pin.texture)
        pin:SetScript("OnEnter", function(self)
            if not self.body or not ns.PadHints.Own(self, "ANCHOR_LEFT") then return end
            GameTooltip:AddLine(self.body.name)
            GameTooltip:AddLine("Not skinned yet", 1, 1, 1)
            GameTooltip:Show()
        end)
        pin:SetScript("OnLeave", PinOnLeave)
        if pin.SetMouseClickEnabled then
            pin:SetMouseClickEnabled(false)
        end
        bodyPins[index] = pin
    end
    return pin
end

-- With the glow on and the minimap's pins showing.
local function BodiesWanted()
    return ns.db.reachGlow and ns.db.showMinimapPins and not ns.db.hidePins and #ns.skinBodies > 0 or false
end

-- Whether the minimap has notes to draw at all.
local function NotesWanted()
    return ns.db.showMinimapNotes ~= false and not ns.db.hidePins and ns.db.notes ~= nil and #ns.db.notes > 0
end

local function Update()
    local used, usedNotes, usedBodies = 0, 0, 0
    local mapID, px, py = ns.GetPlayerPosition()
    local showNodes, showNotes = ns.db.showMinimapPins and true or false, NotesWanted()

    if mapID and (showNodes or showNotes) then
        local halfWidth = Minimap:GetWidth() / 2
        local pixelsPerYard = halfWidth / ViewRadius()
        local edge = halfWidth - EDGE_INSET
        local sinF, cosF = Rotation()

        -- East and south yards from the player to minimap pixels.
        local function ToMinimap(east, south)
            local north = -south
            local x = (east * cosF + north * sinF) * pixelsPerYard
            local y = (north * cosF - east * sinF) * pixelsPerYard
            return x, y, math.sqrt(x * x + y * y)
        end

        local function Place(node, east, south, isTarget)
            local x, y, length = ToMinimap(east, south)
            if length > edge then
                -- Out of range: only the route's next stop stays, pinned to
                -- the rim in its direction.
                if not isTarget then return end
                x, y = x / length * edge, y / length * edge
            end
            used = used + 1
            local pin = AcquirePin(used)
            pin.node = node
            local size = isTarget and TARGET_SIZE or PIN_SIZE
            pin:SetSize(size, size)
            if node.travel then
                pin.texture:SetColorTexture(1, 1, 1, 1)
            else
                pin.texture:SetColorTexture(ns.NodeColor(node, isTarget))
            end
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", Minimap, "CENTER", x, y)
            pin:Show()
        end

        -- The next stop, or the next step of the trip to the route's zone.
        local routeMap, target = ns.GetGuideTarget()

        if showNotes then
            for _, note in ipairs(ns.NotesOnMap(mapID)) do
                -- The note being guided to is drawn as the route's target
                -- below (when node pins are on), not twice.
                if not (showNodes and target and target.note == note) then
                    local _, east, south = ns.Distance(mapID, px, py, note.x, note.y)
                    local x, y, length = ToMinimap(east, south)
                    if length <= edge then
                        usedNotes = usedNotes + 1
                        local pin = AcquireNotePin(usedNotes)
                        pin.notePin = note
                        pin:SetSize(NOTE_SIZE, NOTE_SIZE)
                        pin:ClearAllPoints()
                        pin:SetPoint("CENTER", Minimap, "CENTER", x, y)
                        pin:Show()
                    end
                end
            end
        end

        if showNodes then
            for _, node in ipairs(ns.db.nodes[mapID] or {}) do
                if node ~= target and ns.IsKindShown(node) then
                    local _, east, south = ns.Distance(mapID, px, py, node.x, node.y)
                    Place(node, east, south, false)
                end
            end

            if BodiesWanted() then
                for _, body in ipairs(ns.SkinBodiesOnMap(mapID)) do
                    local _, east, south = ns.Distance(mapID, px, py, body.x, body.y)
                    local x, y, length = ToMinimap(east, south)
                    if length <= edge then
                        usedBodies = usedBodies + 1
                        local pin = AcquireBodyPin(usedBodies)
                        pin.body = body
                        pin:ClearAllPoints()
                        pin:SetPoint("CENTER", Minimap, "CENTER", x, y)
                        pin:Show()
                    end
                end
            end

            -- Drawn last so it sits on top. It may be in another zone.
            if target then
                local tx, ty = px, py
                if routeMap ~= mapID then
                    tx, ty = ns.GetPlayerPositionOnMap(routeMap)
                end
                if tx then
                    local _, east, south = ns.Distance(routeMap, tx, ty, target.x, target.y)
                    Place(target, east, south, true)
                end
            end
        end
    end

    for index = used + 1, #pins do
        pins[index]:Hide()
    end
    for index = usedNotes + 1, #notePins do
        notePins[index]:Hide()
        notePins[index].notePin = nil
    end
    for index = usedBodies + 1, #bodyPins do
        bodyPins[index]:Hide()
        bodyPins[index].body = nil
    end
end

---------------------------------------------------------------------------
-- Recording nodes from the game's own minimap blips
--
-- The client does not tell addons where its tracking blips are, so they
-- cannot be read automatically. What it does do is show a tooltip naming
-- the blip under the cursor, and the cursor's place on the minimap gives
-- the blip's place in the world.
---------------------------------------------------------------------------

-- How far east and north of the player the cursor is pointing, in yards.
local function CursorOffsetYards()
    local centerX, centerY = Minimap:GetCenter()
    if not centerX then return end
    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local x, y = cursorX / scale - centerX, cursorY / scale - centerY
    local yardsPerPixel = ViewRadius() / (Minimap:GetWidth() / 2)
    local sinF, cosF = Rotation()
    return (x * cosF - y * sinF) * yardsPerPixel, (x * sinF + y * cosF) * yardsPerPixel
end

-- Strips colour codes and inline icons from a line of tooltip text.
local function CleanName(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The game re-sets the minimap tooltip every frame while the cursor is on
-- the minimap, so it stays up, with the same text, as the cursor slides
-- from one Peacebloom to the next. Whether a blip is new is therefore
-- decided by place, not by the text changing (ns.NotedRecently: a name is
-- recorded unless the same name was just noted close to where the cursor
-- now points).

-- The tooltip text last looked at, so debug mode reports each text once.
-- false means the text was there but the client would not let it be read.
local lastText

-- Looks at the tooltip while the cursor is over the minimap. This is polled
-- rather than hooked: which frame the client says owns a blip's tooltip,
-- and whether showing it fires a script, both vary between clients, but
-- "the cursor is on the minimap and a tooltip is up" does not.
local function CheckMinimapTooltip()
    if not ns.db.minimapDetect or not GameTooltip:IsShown() or not Minimap:IsMouseOver() then
        lastText = nil
        return
    end
    -- Our own pins and button put up tooltips over the minimap too.
    local owner = GameTooltip:GetOwner()
    if owner and (owner.minimapPin or owner.notePin or owner == GatherLogMinimapButton) then return end

    local text = GameTooltipTextLeft1:GetText()
    if not ns.IsUsable(text) then
        if ns.db.debug and text ~= nil and lastText ~= false then
            ns.Print("minimap tooltip: the game is not letting addons read its text")
        end
        lastText = text ~= nil and false or nil
        return
    end
    local newText = text ~= lastText
    lastText = text

    local east, north = CursorOffsetYards()
    if not east then return end
    local mapID, px, py = ns.GetPlayerPosition()
    if not mapID then return end
    local width, height = ns.GetMapSize(mapID)
    -- Where the cursor points, on the zone map (map y grows south).
    local x, y = px + east / width, py - north / height

    -- Several blips under the cursor are listed one per line.
    for line in text:gmatch("[^\n]+") do
        local name = CleanName(line)
        local profession = name ~= "" and ns.ClassifyNodeName(name)
        if ns.db.debug and name ~= "" and newText then
            ns.Print(("minimap tooltip: \"%s\" is %s"):format(name, profession or "not a node name I know"))
        end
        if profession and not ns.NotedRecently(name, mapID, x, y) then
            -- A minimap pixel is a few yards wide, so the place is close
            -- but not exact; gathering the node later pins it down.
            ns.RecordNode(name, "seen", true, profession, { x = x, y = y })
        end
    end
end

ns.CheckMinimapTooltip = CheckMinimapTooltip

-- Standing still with nothing new: the pins are where they were, so the
-- ten-a-second redraw is skipped (it loops over every node in the zone).
-- Redrawn anyway every two seconds, in case a pin's colour changed.
local lastKey, lastDrawn = nil, 0
local function Unchanged()
    local mapID, px, py = ns.GetPlayerPosition()
    local facing = GetCVar("rotateMinimap") == "1" and GetPlayerFacing() or 0
    if not ns.IsUsable(facing) then facing = 0 end
    local _, target = ns.GetGuideTarget()
    local nodes = mapID and ns.db.nodes[mapID]
    local key = ("%s:%s:%s:%.3f:%s:%s:%s:%s:%s:%s:%s"):format(tostring(mapID), tostring(px), tostring(py), facing,
        tostring(ViewRadius()), tostring(target), nodes and #nodes or 0, tostring(ns.db.showMinimapPins),
        tostring(NotesWanted()), tostring(ns.notesRevision or 0), tostring(ns.skinBodiesRevision or 0))
    local now = GetTime()
    if key == lastKey and now - lastDrawn < 2 then return true end
    lastKey, lastDrawn = key, now
    return false
end

ns.MinimapPinsUnchanged = Unchanged   -- for the tests

local elapsedTotal = 0
local function OnUpdate(_, elapsed)
    -- The tooltip is looked at every frame, so sweeping the cursor
    -- quickly across a blip still catches it; the pins are redrawn
    -- ten times a second.
    CheckMinimapTooltip()
    if not (ns.db.showMinimapPins or NotesWanted()) then return end
    elapsedTotal = elapsedTotal + elapsed
    if elapsedTotal < 0.1 then return end
    elapsedTotal = 0
    if Unchanged() then return end
    Update()
end

-- The per-frame work only runs while there is something to do: pins to
-- draw (nodes, or map notes), or blips to record. With all of them off it
-- is switched off entirely.
-- (While the minimap itself is hidden the game doesn't run it at all,
-- since the holder is the minimap's child.)
local loggedIn = false
local function Watch()
    if not loggedIn then return end
    local wanted = (ns.db.showMinimapPins or ns.db.minimapDetect or NotesWanted()) and true or false
    holder:SetScript("OnUpdate", wanted and OnUpdate or nil)
    ns.minimapWatching = wanted   -- for the tests
end

-- A settings change redraws the pins and decides whether to keep watching.
ns.RefreshMinimapPins = function()
    Update()
    Watch()
end

ns.onLogin[#ns.onLogin + 1] = function()
    loggedIn = true
    Watch()
end
