local _, ns = ...

-- Map notes: the player's own labelled spots on the world map and the
-- minimap ("Rare spawns here", "Hidden cave entrance", "Buy ammo"). They
-- are saved in GatherLogDB, which is account-wide, so every character sees
-- every note; each note remembers which character made it and when.
--
--   db.notes = { { map =, x =, y =, text =, by =, at =, edited = }, ... }
--
-- Adding one: /glog note <text>, the "Add a map note here" key, the Add
-- button on the window's Notes page, or Alt-click on the world map
-- (MapPins.lua). Without text, a small box asks for it (it works with a
-- controller: the cursor goes into it, Y saves, B cancels).
-- The Notes page lists them by zone, this zone first, and each can be
-- guided to (the route panel's arrow, Navigator.lua), changed or deleted
-- (press twice; Undo brings the last one back).

ns.NOTE_DEFAULT = "Note"
ns.NOTE_MAX_LETTERS = 100
-- How long a Delete press waits for the second press.
ns.NOTE_DELETE_SECONDS = 4

local lastDeleted   -- { note =, index = }: one step of undo, this session only

---------------------------------------------------------------------------
-- The notes themselves
---------------------------------------------------------------------------

-- Trimmed, on one line, without the "|" that would start a colour or link
-- code, and not longer than the box allows. Empty becomes the default.
function ns.CleanNoteText(text)
    text = type(text) == "string" and text or ""
    text = text:gsub("[\r\n\t]+", " "):gsub("|", "/"):gsub("^%s+", ""):gsub("%s+$", "")
    if #text > ns.NOTE_MAX_LETTERS then
        text = text:sub(1, ns.NOTE_MAX_LETTERS):gsub("%s+$", "")
    end
    if text == "" then text = ns.NOTE_DEFAULT end
    return text
end

local function CharacterName()
    local ok, name = pcall(UnitName, "player")
    if ok and ns.IsUsable(name) and name ~= "" then return name end
end

-- Every change redraws what shows notes.
function ns.NotesChanged()
    ns.notesRevision = (ns.notesRevision or 0) + 1
    ns.RefreshPins()
    ns.RefreshMinimapPins()
    if ns.RefreshNotesPage then ns.RefreshNotesPage() end
end

function ns.AddNote(mapID, x, y, text)
    if not (mapID and x and y) then return end
    local note = { map = mapID, x = x, y = y, text = ns.CleanNoteText(text), by = CharacterName(), at = time() }
    ns.db.notes[#ns.db.notes + 1] = note
    ns.NotesChanged()
    return note
end

function ns.EditNote(note, text)
    if not note then return end
    note.text = ns.CleanNoteText(text)
    note.edited = time()
    ns.NotesChanged()
    return note
end

local function IndexOf(note)
    for index, other in ipairs(ns.db.notes) do
        if other == note then return index end
    end
end

function ns.DeleteNote(note)
    local index = IndexOf(note)
    if not index then return false end
    table.remove(ns.db.notes, index)
    lastDeleted = { note = note, index = index }
    -- Guidance to a note that's gone stops (also while on the way to its zone).
    local _, route, _, kind = ns.GetRoute()
    if kind == "note" and route and route[1] and route[1].note == note then ns.StopRoute() end
    ns.NotesChanged()
    return true
end

-- Brings back the note deleted last, in its old place in the list.
function ns.UndoDeleteNote()
    local last = lastDeleted
    if not last then
        ns.Print("There is no deleted note to bring back.")
        return false
    end
    lastDeleted = nil
    table.insert(ns.db.notes, math.min(last.index, #ns.db.notes + 1), last.note)
    ns.NotesChanged()
    ns.Print(("Brought back the note \"%s\"."):format(last.note.text))
    return true
end

function ns.CanUndoDeleteNote()
    return lastDeleted ~= nil
end

-- The notes on one map, for the pins.
function ns.NotesOnMap(mapID)
    local found = {}
    for _, note in ipairs(ns.db and ns.db.notes or {}) do
        if note.map == mapID then found[#found + 1] = note end
    end
    return found
end

-- Yards from the player to a note, when the game lets that be worked out
-- (the same zone, or another on the same continent).
local function YardsTo(note)
    local px, py = ns.GetPlayerPositionOnMap(note.map)
    if not px then return nil end
    return (ns.Distance(note.map, px, py, note.x, note.y))
end

-- The notes grouped by zone for the list: the zone you're in first, then
-- the nearest zones, then the ones the distance can't be worked out for
-- (another continent), by name. In each zone, the nearest note first.
--   { { map =, name =, here =, yards =, notes = { { note =, yards = } } } }
function ns.NotesByZone()
    local hereMap = ns.GetPlayerPosition()
    local groups, byMap = {}, {}
    for _, note in ipairs(ns.db.notes or {}) do
        local group = byMap[note.map]
        if not group then
            group = { map = note.map, name = ns.MapName(note.map), here = note.map == hereMap, notes = {} }
            byMap[note.map] = group
            groups[#groups + 1] = group
        end
        local yards = YardsTo(note)
        group.notes[#group.notes + 1] = { note = note, yards = yards }
        if yards and (not group.yards or yards < group.yards) then group.yards = yards end
    end
    local function Before(a, b, aName, bName)
        if a and b and a ~= b then return a < b end
        if (a ~= nil) ~= (b ~= nil) then return a ~= nil end
        return aName < bName
    end
    for _, group in ipairs(groups) do
        table.sort(group.notes, function(a, b)
            if a.yards == b.yards and a.note.text == b.note.text then return (a.note.at or 0) > (b.note.at or 0) end
            return Before(a.yards, b.yards, a.note.text, b.note.text)
        end)
    end
    table.sort(groups, function(a, b)
        if a.here ~= b.here then return a.here end
        return Before(a.yards, b.yards, a.name, b.name)
    end)
    return groups
end

---------------------------------------------------------------------------
-- Tooltip (both maps and the list)
---------------------------------------------------------------------------

function ns.NoteByText(note)
    local when = note.at and date("%Y-%m-%d", note.at) or nil
    if note.by and when then return ("Map note by %s, %s"):format(note.by, when) end
    if when then return "Map note, " .. when end
    return "Map note"
end

function ns.ShowNoteTooltip(owner, note, anchor)
    if not ns.PadHints.Own(owner, anchor or "ANCHOR_RIGHT") then return end
    GameTooltip:AddLine(note.text, 1, 0.93, 0.6, true)
    GameTooltip:AddLine(ns.NoteByText(note), 1, 1, 1)
    if note.edited then
        GameTooltip:AddLine("Changed " .. date("%Y-%m-%d", note.edited), 0.7, 0.7, 0.7)
    end
    local yards = YardsTo(note)
    if yards then GameTooltip:AddLine(("%d yards from you"):format(yards), 0.7, 0.7, 0.7) end
    GameTooltip:AddLine("Guide to it, change or delete it: Notes, in GatherLog's window", 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Guiding to a note: the route panel's arrow, the map pin and the
-- minimap point at it, as at a route's stop (Navigator.lua).
---------------------------------------------------------------------------

function ns.GuideToNote(note)
    if not note or not IndexOf(note) then return false end
    local _, route, _, kind = ns.GetRoute()
    local stopped = route ~= nil and kind ~= "note"
    ns.GuideTo(note.map, note.x, note.y, note.text, note)
    ns.RefreshPins()
    local way = ns.WayTo(note.map, note.x, note.y)
    ns.Print(("Guiding you to your note \"%s\" in %s%s.%s"):format(note.text, ns.MapName(note.map),
        way and (", " .. way) or "", stopped and " The route you were on was stopped." or ""))
    return true
end

---------------------------------------------------------------------------
-- The box for a note's text
---------------------------------------------------------------------------

local DIALOG_WIDTH, DIALOG_HEIGHT = 400, 158
local dialog, editBox, saveButton
local pending   -- { map =, x =, y =, where = } for a new note, or { note = } to change one

local function SaveDialog()
    if not pending then dialog:Hide(); return end
    local text = editBox:GetText()
    local job = pending
    pending = nil
    dialog:Hide()
    if job.note then
        ns.EditNote(job.note, text)
        ns.Print(("Note changed: \"%s\"."):format(job.note.text))
    else
        local note = ns.AddNote(job.map, job.x, job.y, text)
        if note then
            ns.Print(("Map note added in %s: \"%s\". /glog notes lists them all."):format(ns.MapName(note.map), note.text))
        end
    end
end
ns.SaveNoteDialog = SaveDialog   -- for the tests

local function CreateDialog()
    local UI = ns.UI
    dialog = CreateFrame("Frame", "GatherLogNoteDialog", UIParent)
    dialog:SetSize(DIALOG_WIDTH, DIALOG_HEIGHT)
    ns.RestorePosition(dialog, "noteDialogPosition", "CENTER", 0, 120)
    ns.OnPositionsReset(function() ns.RestorePosition(dialog, "noteDialogPosition", "CENTER", 0, 120) end)
    ns.RegisterFit(dialog, DIALOG_WIDTH, DIALOG_HEIGHT)
    -- Above the world map, for a note added there.
    dialog:SetFrameStrata("DIALOG")
    dialog:SetToplevel(true)
    dialog:EnableMouse(true)
    dialog:SetMovable(true)
    dialog:SetClampedToScreen(true)
    dialog:RegisterForDrag("LeftButton")
    dialog:SetScript("OnDragStart", function(self) self:StartMoving() end)
    dialog:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.SavePosition(self, "noteDialogPosition")
    end)
    dialog:Hide()
    UI.Fill(dialog, 0.05, 0.05, 0.06, 0.98)
    UI.Outline(dialog, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.6)
    -- Escape and the controller's B cancel, as in GatherLog's other windows.
    tinsert(UISpecialFrames, "GatherLogNoteDialog")
    ns.CloseWithPadB(_G["GatherLogNoteDialog"], "GatherLogNoteDialog")

    dialog.title = UI.Label(dialog, "GameFontNormalLarge")
    dialog.title:SetPoint("TOPLEFT", 14, -12)
    dialog.where = UI.Label(dialog, "GameFontHighlightSmall")
    dialog.where:SetPoint("TOPLEFT", 14, -36)
    dialog.where:SetPoint("RIGHT", -14, 0)
    dialog.where:SetTextColor(0.75, 0.75, 0.75)

    editBox = CreateFrame("EditBox", "GatherLogNoteDialogText", dialog)
    editBox:SetSize(DIALOG_WIDTH - 28, 30)
    editBox:SetPoint("TOPLEFT", 14, -56)
    editBox:SetAutoFocus(false)
    editBox:SetMaxLetters(ns.NOTE_MAX_LETTERS)
    editBox:SetFontObject("GameFontHighlight")
    editBox:SetTextInsets(8, 8, 0, 0)
    UI.Fill(editBox, 0, 0, 0, 0.6)
    UI.Outline(editBox, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.5)
    -- Enter saves; Escape cancels (the box has the keyboard, so Escape
    -- reaches it before the window list).
    editBox:SetScript("OnEnterPressed", function() SaveDialog() end)
    editBox:SetScript("OnEscapePressed", function() pending = nil; dialog:Hide() end)
    dialog.editBox = editBox

    local hint = UI.Label(dialog, "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 14, -92)
    hint:SetPoint("RIGHT", -14, 0)
    hint:SetText("Enter saves, Escape cancels. Every character on this account sees it.")
    dialog.hint = hint

    local cancel = UI.CreateButton(dialog, "Cancel", 96, false, function() pending = nil; dialog:Hide() end)
    cancel:SetPoint("BOTTOMRIGHT", -12, 12)
    saveButton = UI.CreateButton(dialog, "Save", 110, true, SaveDialog)
    saveButton:SetPoint("RIGHT", cancel, "LEFT", -8, 0)
    -- Y saves, with a controller (the button shows a Y).
    if ns.DPad then ns.DPad.Go(saveButton) end

    -- HookScript, not SetScript: that would wipe the part that hands the
    -- controller's B and cursor back when the dialog closes.
    dialog:HookScript("OnHide", function()
        pending = nil
        if editBox.ClearFocus then editBox:ClearFocus() end
    end)
end

local function UsingController()
    local pad = ns.DPad
    return pad and pad.PadUI and pad.PadUI() and true or false
end

-- job: { map, x, y, where } for a new note (where: how to say the place),
-- or { note } to change one.
function ns.OpenNoteDialog(job)
    if not job then return end
    if not dialog then CreateDialog() end
    local text, place
    if job.note then
        dialog.title:SetText("Change this note")
        text = job.note.text
        place = ("In %s, at %.1f, %.1f"):format(ns.MapName(job.note.map), job.note.x * 100, job.note.y * 100)
    else
        dialog.title:SetText("New map note")
        text = ns.NOTE_DEFAULT
        place = ("%s in %s, at %.1f, %.1f"):format(job.where or "Here", ns.MapName(job.map), job.x * 100, job.y * 100)
    end
    dialog.where:SetText(place)
    dialog.hint:SetText(UsingController()
        and ns.PadHints.Fill("{A} on the box to type. {Y} saves, {B} cancels. Every character on this account sees it.", 18)
        or "Enter saves, Escape cancels. Every character on this account sees it.")
    -- Shown first: hiding it (from a box already open) clears the job.
    dialog:Hide()
    pending = job
    editBox:SetText(text)
    dialog:Show()
    -- Typing replaces the text straight away; with a controller the
    -- game's own keyboard comes up when the box is chosen. On the next
    -- frame, so the letter of a key that opened the box (the key binding)
    -- doesn't land in it.
    local function Focus()
        if pending == job and dialog:IsShown() then
            editBox:SetFocus()
            editBox:HighlightText()
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, Focus) else Focus() end
    return dialog
end

function ns.NoteDialog() return dialog end
function ns.NoteDialogJob() return pending end

-- A note where the player stands: with text, at once; without, the box
-- asks for it (with "Note" filled in).
function ns.AddNoteHere(text)
    local mapID, x, y = ns.GetPlayerPosition()
    if not mapID then
        ns.Print(ns.NoPositionText(", so no note was added"))
        return
    end
    if type(text) == "string" and text:match("%S") then
        local note = ns.AddNote(mapID, x, y, text)
        ns.Print(("Map note added in %s: \"%s\". /glog notes lists them all."):format(ns.MapName(mapID), note.text))
        return note
    end
    ns.OpenNoteDialog({ map = mapID, x = x, y = y, where = "Where you stand" })
end

-- A note at a spot picked on the world map (Alt-click). Only on a zone's
-- map: a note on a continent or the world would be off by miles.
function ns.AddNoteOnMap(mapID, x, y)
    if not (mapID and x and y) or x < 0 or x > 1 or y < 0 or y > 1 then return false end
    local info = C_Map.GetMapInfo(mapID)
    if info and type(info.mapType) == "number" and info.mapType < 3 then
        ns.Print("Zoom the map in to a zone first: a note goes on a zone's map.")
        return false
    end
    ns.OpenNoteDialog({ map = mapID, x = x, y = y, where = "On the map" })
    return true
end

-- For the key binding (Bindings.xml).
function GatherLog_AddNote() ns.AddNoteHere() end
BINDING_NAME_GATHERLOG_ADDNOTE = "Add a map note here"

---------------------------------------------------------------------------
-- The Notes page, laid over the window's lists like the options page
---------------------------------------------------------------------------

local ROW_HEIGHT, HEAD_HEIGHT = 38, 26
local page, scroll, content, thumb, emptyText, countLabel, undoButton, addButton
local pageWidth, listHeight = 776, 360
local noteRows, headRows = {}, {}
-- The D-pad goes up and down each column of buttons, scrolling as it goes
-- (DPad.lua reads padList and padIndex).
local columns = { guide = { rows = {} }, edit = { rows = {} }, delete = { rows = {} } }
local armed   -- { note =, expires = }: Delete pressed once

local function Scroll(to)
    local range = math.max(0, (content.height or 0) - listHeight)
    to = math.max(0, math.min(range, to or 0))
    scroll.offset = to
    scroll:SetVerticalScroll(to)
    if range > 0 then
        thumb:SetHeight(math.max(12, listHeight * listHeight / content.height))
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -1, -(listHeight - thumb:GetHeight()) * to / range)
        thumb:Show()
    else
        thumb:Hide()
    end
end

-- Scrolls the list so a button the D-pad came to is in view.
local function Reveal(_, button)
    local row = button.padRow
    if not row or not row.top then return end
    local at = scroll.offset or 0
    if row.top < at then
        Scroll(row.top)
    elseif row.top + ROW_HEIGHT > at + listHeight then
        Scroll(row.top + ROW_HEIGHT - listHeight)
    end
end
for _, column in pairs(columns) do column.Reveal = Reveal end

local function DeleteLabel(note)
    if armed and armed.note == note and GetTime() <= armed.expires then return "|cffff6060Sure?|r" end
    return "Delete"
end

-- Two presses: the first asks, the second deletes. Undo brings it back.
-- Returns "armed" or "deleted".
function ns.PressDeleteNote(note)
    if not note then return end
    if armed and armed.note == note and GetTime() <= armed.expires then
        armed = nil
        ns.DeleteNote(note)
        ns.Print(("Deleted the note \"%s\". Undo (or /glog notes undo) brings it back."):format(note.text))
        return "deleted"
    end
    armed = { note = note, expires = GetTime() + ns.NOTE_DELETE_SECONDS }
    local press = armed
    if C_Timer and C_Timer.After then
        C_Timer.After(ns.NOTE_DELETE_SECONDS, function()
            if armed == press then armed = nil; ns.RefreshNotesPage() end
        end)
    end
    ns.RefreshNotesPage()
    return "armed"
end

local function NoteDetail(entry)
    local note = entry.note
    local parts = {}
    if entry.yards then
        parts[#parts + 1] = entry.yards < 15 and "right here" or (ns.UI.Num(entry.yards) .. " yd away")
    end
    parts[#parts + 1] = note.by and ("by %s, %s"):format(note.by, date("%Y-%m-%d", note.at or 0))
        or date("%Y-%m-%d", note.at or 0)
    return table.concat(parts, "   ")
end

local function ColumnButton(row, column, text, width, onClick)
    local button = ns.UI.CreateButton(row, text, width, false, function() onClick(row.entry and row.entry.note) end)
    button:SetHeight(26)
    button.padList = column
    button.padRow = row
    return button
end

local function CreateNoteRow(index)
    local UI = ns.UI
    local row = CreateFrame("Frame", nil, content)
    row:SetHeight(ROW_HEIGHT)
    row:EnableMouse(true)
    UI.Fill(row, 1, 1, 1, 0.04)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.05)
    -- A small square in the note pins' colour, so the list matches the maps.
    local swatch = row:CreateTexture(nil, "ARTWORK")
    swatch:SetSize(9, 9)
    swatch:SetPoint("LEFT", 10, 0)
    swatch:SetColorTexture(unpack(ns.NOTE_COLOR))

    row.delete = ColumnButton(row, columns.delete, "Delete", 74, function(note) ns.PressDeleteNote(note) end)
    row.delete:SetPoint("RIGHT", -6, 0)
    row.edit = ColumnButton(row, columns.edit, "Change", 74, function(note)
        if note then ns.OpenNoteDialog({ note = note }) end
    end)
    row.edit:SetPoint("RIGHT", row.delete, "LEFT", -6, 0)
    row.guide = ColumnButton(row, columns.guide, "Guide me", 92, function(note)
        if note and ns.GuideToNote(note) and ns.IsWindowShown() then
            -- Out of the way, so the arrow can be followed (as Start route does).
            ns.ToggleWindow()
        end
    end)
    row.guide:SetPoint("RIGHT", row.edit, "LEFT", -6, 0)

    row.text = UI.Label(row, "GameFontHighlight")
    row.text:SetPoint("TOPLEFT", 26, -5)
    row.text:SetPoint("RIGHT", row.guide, "LEFT", -12, 0)
    row.detail = UI.Label(row, "GameFontDisableSmall")
    row.detail:SetPoint("BOTTOMLEFT", 26, 6)
    row.detail:SetPoint("RIGHT", row.guide, "LEFT", -12, 0)

    row:SetScript("OnEnter", function(self)
        if self.entry then ns.ShowNoteTooltip(self, self.entry.note, "ANCHOR_RIGHT") end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    noteRows[index] = row
    return row
end

local function CreateHeadRow(index)
    local UI = ns.UI
    local row = CreateFrame("Frame", nil, content)
    row:SetHeight(HEAD_HEIGHT)
    row.name = UI.Label(row, "GameFontNormal")
    row.name:SetPoint("BOTTOMLEFT", 6, 5)
    row.name:SetTextColor(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3])
    row.count = UI.Label(row, "GameFontDisableSmall")
    row.count:SetPoint("LEFT", row.name, "RIGHT", 10, 0)
    local rule = row:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("BOTTOMLEFT", 0, 1)
    rule:SetPoint("BOTTOMRIGHT", 0, 1)
    rule:SetHeight(1)
    rule:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.3)
    headRows[index] = row
    return row
end

-- What the page shows, for the tests: the zones and notes in order.
ns.notesPageLines = {}

function ns.RefreshNotesPage()
    if not (page and page:IsShown()) then return end
    local groups = ns.NotesByZone()
    local lines = {}
    local y, used, heads, zones = 0, 0, 0, 0
    for _, column in pairs(columns) do
        for i = #column.rows, 1, -1 do column.rows[i] = nil end
    end
    for _, group in ipairs(groups) do
        zones = zones + 1
        heads = heads + 1
        local head = headRows[heads] or CreateHeadRow(heads)
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        head:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        head.name:SetText(group.name)
        head.count:SetText(("%d %s%s"):format(#group.notes, #group.notes == 1 and "note" or "notes",
            group.here and "   you are here" or ""))
        head:Show()
        lines[#lines + 1] = "zone:" .. group.map
        y = y + HEAD_HEIGHT
        for _, entry in ipairs(group.notes) do
            used = used + 1
            local row = noteRows[used] or CreateNoteRow(used)
            row.entry, row.top = entry, y
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
            row:SetPoint("RIGHT", content, "RIGHT", -8, 0)
            row.text:SetText(entry.note.text)
            row.detail:SetText(NoteDetail(entry))
            row.delete.label:SetText(DeleteLabel(entry.note))
            for key, column in pairs(columns) do
                local button = row[key]
                column.rows[used] = button
                button.padIndex = used
            end
            row:Show()
            lines[#lines + 1] = entry.note
            y = y + ROW_HEIGHT + 2
        end
        y = y + 6
    end
    for i = used + 1, #noteRows do noteRows[i]:Hide(); noteRows[i].entry = nil end
    for i = heads + 1, #headRows do headRows[i]:Hide() end
    content.height = y
    content:SetHeight(math.max(1, y))
    Scroll(scroll.offset)
    ns.notesPageLines = lines

    local total = #ns.db.notes
    countLabel:SetText(total == 0 and "Shared by all your characters."
        or ("%d %s in %d %s, shared by all your characters."):format(total, total == 1 and "note" or "notes",
            zones, zones == 1 and "zone" or "zones"))
    emptyText:SetShown(total == 0)
    undoButton:SetAlpha(ns.CanUndoDeleteNote() and 1 or 0.4)
end

local function CreatePage(window, topOffset, width, height)
    local UI = ns.UI
    pageWidth = width or pageWidth
    page = CreateFrame("Frame", nil, window)
    page:SetPoint("TOPLEFT", 1, -topOffset)
    page:SetPoint("BOTTOMRIGHT", -1, 1)
    page:SetFrameLevel((window:GetFrameLevel() or 1) + 20)
    -- Opaque and mouse-enabled, so the lists underneath can't be clicked,
    -- and a cover for the controller's cursor (DPad.lua), so it doesn't
    -- wander onto them either.
    page:EnableMouse(true)
    page.padCover = true
    page:Hide()
    UI.Fill(page, 0.05, 0.05, 0.06, 1)
    page:SetScript("OnHide", function() armed = nil end)

    local heading = UI.Heading(page, "MAP NOTES")
    heading:SetPoint("TOPLEFT", 24, -16)
    countLabel = UI.Label(page, "GameFontHighlightSmall")
    countLabel:SetPoint("TOPLEFT", 24, -34)
    countLabel:SetTextColor(0.75, 0.75, 0.75)

    undoButton = UI.CreateButton(page, "Undo delete", 110, false, function() ns.UndoDeleteNote() end)
    undoButton:SetPoint("TOPRIGHT", -16, -12)
    addButton = UI.CreateButton(page, "Add a note here", 150, true, function() ns.AddNoteHere() end)
    addButton:SetPoint("RIGHT", undoButton, "LEFT", -8, 0)
    -- Y adds a note where you stand while the page is up. The box's Save
    -- (rank 1) wins over it while the box is open.
    if ns.DPad then ns.DPad.Go(addButton, 2) end

    local top = 56
    listHeight = (height or (listHeight + top + 12)) - top - 12
    scroll = CreateFrame("ScrollFrame", nil, page)
    scroll:SetPoint("TOPLEFT", 16, -top)
    scroll:SetPoint("BOTTOMRIGHT", -16, 12)
    scroll.offset = 0
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(pageWidth - 32, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        Scroll((scroll.offset or 0) - delta * (ROW_HEIGHT + 2) * 2)
    end)
    thumb = page:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(3)
    thumb:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.6)
    thumb:Hide()

    emptyText = page:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER", 0, -20)
    emptyText:SetWidth(pageWidth - 160)
    emptyText:SetText("No map notes yet.\n\nStand somewhere worth remembering and press Add a note here, or type /glog note Rare spawns here. With a mouse, Alt-click a spot on the world map.\n\nEvery character on this account sees every note.")
end

-- Shown over the window's lists (Window.lua decides which page is up).
function ns.ShowNotesPage(window, topOffset, width, height)
    if not page then CreatePage(window, topOffset, width, height) end
    armed = nil
    page:Show()
    scroll.offset = 0
    ns.RefreshNotesPage()
    return page
end

function ns.HideNotesPage()
    if page then page:Hide() end
end

function ns.IsNotesPageShown()
    return page ~= nil and page:IsShown() and true or false
end

function ns.NotesPage() return page end
