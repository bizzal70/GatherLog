local _, ns = ...

-- A button on the game's Settings page that closes the Settings window and
-- then does `after`. It presses the Settings window's own Close button as a
-- secure click, so the close is the player's own, as if they had pressed it.
-- Closing it from addon code (HideUIPanel) can leave the controller stuck.
local function CloseSettingsThen(button, after)
    button:RegisterForClicks("AnyUp", "AnyDown")
    local function Arm()
        if InCombatLockdown and InCombatLockdown() then return end
        local close = SettingsPanel and SettingsPanel.CloseButton
        button:SetAttribute("type", close and "click" or nil)
        button:SetAttribute("clickbutton", close)
    end
    Arm()
    button:HookScript("OnShow", Arm)
    local last = -1
    button:SetScript("PostClick", function(...)
        local now = GetTime and GetTime() or 0
        if now - last < 0.3 then return end
        last = now
        after(...)
    end)
end

-- The options page inside the main window, and the export/import dialog.
-- Drawing helpers are shared from Window.lua through ns.UI.

-- Choices for how long a gathered node is left out of routes; 0 is never.
local SKIP_CHOICES = { 0, 5, 10, 15, 30 }

-- How long the forget button waits for its second press.
local FORGET_BUTTON_SECONDS = 4

local panel, dialog, editBox, dialogNote, importButton
local checkboxes = {}
local skipButton, deleteZoneButton, forgetButton, undoButton
local deleteArmed = false
local forgetPress = 0   -- counts presses, so an old reset timer does nothing

local function RefreshEverything()
    ns.RefreshPins()
    ns.RefreshMinimapPins()
    ns.RefreshBeacon()
    ns.RefreshRoutePanel()
end

---------------------------------------------------------------------------
-- Export / import dialog
---------------------------------------------------------------------------

local function CreateDialog()
    local UI = ns.UI
    dialog = CreateFrame("Frame", "GatherLogDataDialog", UIParent)
    dialog:SetSize(560, 380)
    ns.RestorePosition(dialog, "dialogPosition")
    ns.OnPositionsReset(function() ns.RestorePosition(dialog, "dialogPosition") end)
    ns.RegisterFit(dialog, 560, 380)
    dialog:SetFrameStrata("DIALOG")
    dialog:SetToplevel(true)
    dialog:EnableMouse(true)
    -- Dragged by any part outside the text box, and remembered.
    dialog:SetMovable(true)
    dialog:SetClampedToScreen(true)
    dialog:RegisterForDrag("LeftButton")
    dialog:SetScript("OnDragStart", function(self) self:StartMoving() end)
    dialog:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.SavePosition(self, "dialogPosition")
    end)
    dialog:Hide()
    UI.Fill(dialog, 0.05, 0.05, 0.06, 0.98)
    UI.Outline(dialog, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.6)
    tinsert(UISpecialFrames, "GatherLogDataDialog")

    ns.CloseWithPadB(_G["GatherLogDataDialog"], "GatherLogDataDialog")
    dialog.title = UI.Label(dialog, "GameFontNormalLarge")
    dialog.title:SetPoint("TOPLEFT", 14, -12)

    dialogNote = UI.Label(dialog, "GameFontHighlightSmall")
    dialogNote:SetPoint("TOPLEFT", 14, -36)
    dialogNote:SetPoint("RIGHT", -14, 0)

    local scroll = CreateFrame("ScrollFrame", nil, dialog)
    scroll:SetPoint("TOPLEFT", 12, -58)
    scroll:SetPoint("BOTTOMRIGHT", -12, 48)
    UI.Fill(scroll, 0, 0, 0, 0.55)

    editBox = CreateFrame("EditBox", nil, scroll)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    editBox:SetFontObject("GameFontHighlightSmall")
    editBox:SetWidth(530)
    editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(editBox)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() editBox:SetFocus() end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local target = (self:GetVerticalScroll() or 0) - delta * 40
        self:SetVerticalScroll(math.max(0, math.min(range, target)))
    end)

    local close = UI.CreateButton(dialog, "Close", 90, false, function() dialog:Hide() end)
    close:SetPoint("BOTTOMRIGHT", -12, 10)
    local selectAll = UI.CreateButton(dialog, "Select all", 100, false, function()
        editBox:SetFocus()
        editBox:HighlightText()
    end)
    selectAll:SetPoint("RIGHT", close, "LEFT", -8, 0)
    importButton = UI.CreateButton(dialog, "Import", 110, true, function()
        local added, merged, other = ns.ImportData(editBox:GetText())
        if not added then
            ns.Print(merged)
            return
        end
        ns.Print(("Import done: %d new nodes, %d already known, %d other records."):format(added, merged, other))
        dialog:Hide()
    end)
    importButton:SetPoint("RIGHT", selectAll, "LEFT", -8, 0)
    if ns.DPad then ns.DPad.Go(importButton) end
end

local function ShowExport()
    if not dialog then CreateDialog() end
    local text, count = ns.ExportData()
    dialog.title:SetText("Export")
    local pad = ns.PadHints.PadUI()
    dialogNote:SetText(("%d records. "):format(count)
        .. (pad and "Copying them takes a keyboard, which a controller doesn't have: press Select all, then Ctrl+C on the keyboard."
        or "Press Ctrl+C to copy them, then paste them wherever you want to keep or send them."))
    importButton:Hide()
    editBox:SetText(text)
    dialog:Show()
    if pad then return end      -- choosing the text brings up the on-screen keyboard
    editBox:SetFocus()
    editBox:HighlightText()
end

local function ShowImport()
    if not dialog then CreateDialog() end
    dialog.title:SetText("Import")
    dialogNote:SetText((ns.PadHints.PadUI() and "Pasting takes a keyboard, which a controller doesn't have: paste exported GatherLog data here with Ctrl+V, then press Import."
        or "Paste exported GatherLog data here (Ctrl+V), then press Import.") .. " Nothing you already have is lost.")
    importButton:Show()
    editBox:SetText("")
    dialog:Show()
    editBox:SetFocus()
end

---------------------------------------------------------------------------
-- Options page
---------------------------------------------------------------------------

local function CreateCheckbox(parent, text, get, set, r, g, b)
    local UI = ns.UI
    local box = CreateFrame("Button", nil, parent)
    box:SetSize(300, 21)
    local hover = box:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.05)

    local square = CreateFrame("Frame", nil, box)
    square:SetSize(14, 14)
    square:SetPoint("LEFT", 2, 0)
    UI.Fill(square, 0, 0, 0, 0.5)
    UI.Outline(square, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.7)
    local tick = square:CreateTexture(nil, "ARTWORK")
    tick:SetPoint("TOPLEFT", 3, -3)
    tick:SetPoint("BOTTOMRIGHT", -3, 3)
    tick:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)

    local label = UI.Label(box, "GameFontHighlight")
    if r then
        -- A swatch in the kind's pin colour.
        local swatch = box:CreateTexture(nil, "ARTWORK")
        swatch:SetSize(10, 10)
        swatch:SetPoint("LEFT", square, "RIGHT", 8, 0)
        swatch:SetColorTexture(r, g, b, 1)
        label:SetPoint("LEFT", swatch, "RIGHT", 7, 0)
    else
        label:SetPoint("LEFT", square, "RIGHT", 8, 0)
    end
    label:SetText(text)

    function box.Refresh()
        tick:SetShown(get() and true or false)
    end
    box:SetScript("OnClick", function()
        UI.Click()
        set(not get())
        box.Refresh()
        RefreshEverything()
    end)
    checkboxes[#checkboxes + 1] = box
    return box
end

local function SkipText()
    local minutes = ns.db.skipRecentMinutes or 0
    if minutes <= 0 then
        return "Routes revisit nodes straight away"
    end
    return ("Routes skip nodes gathered in the last %d min"):format(minutes)
end

local function CycleSkip()
    local current = ns.db.skipRecentMinutes or 0
    local nextChoice = SKIP_CHOICES[1]
    for index, minutes in ipairs(SKIP_CHOICES) do
        if minutes == current then
            nextChoice = SKIP_CHOICES[index % #SKIP_CHOICES + 1]
        end
    end
    ns.db.skipRecentMinutes = nextChoice
    skipButton.label:SetText(SkipText())
    ns.RefreshPins()
end

local function ForgetText()
    return ("Forget the nearest %s"):format(ns.KindOne(ns.GetWindowProfession()))
end

local function RefreshForgetButtons()
    if forgetButton then forgetButton.label:SetText(ForgetText()) end
    if undoButton then undoButton:SetAlpha(ns.CanUndoForget() and 1 or 0.4) end
end

-- Two presses, as with deleting a zone: the first relabels the button and
-- says in chat which record would go; it reverts after a few seconds.
local function ForgetPressed()
    forgetPress = forgetPress + 1
    local press = forgetPress
    local result = ns.ForgetNearest(ns.GetWindowProfession(), FORGET_BUTTON_SECONDS)
    if result == "armed" then
        forgetButton.label:SetText("Press again to forget it")
        C_Timer.After(FORGET_BUTTON_SECONDS, function()
            if press == forgetPress then RefreshForgetButtons() end
        end)
    else
        RefreshForgetButtons()
    end
end

local function UndoPressed()
    ns.UndoForget()
    RefreshForgetButtons()
end

local function ResetDeleteButton()
    deleteArmed = false
    if deleteZoneButton then
        deleteZoneButton.label:SetText("Delete this zone's records of the open tab")
    end
end

-- Two presses: the first says how many records would go, the second does it.
local function DeleteZoneRecords()
    local mapID = ns.GetPlayerPosition()
    local profession = ns.GetWindowProfession()
    if not mapID then
        ns.Print("Could not read which zone you are in.")
        return
    end
    if not deleteArmed then
        local count = ns.CountNodes(mapID, profession)
        if count == 0 then
            ns.Print(("There are no %s records in %s."):format(ns.KINDS[profession].plural:lower(), ns.MapName(mapID)))
            return
        end
        deleteArmed = true
        deleteZoneButton.label:SetText(("Press again to delete %d %s records in %s"):format(
            count, ns.KINDS[profession].plural:lower(), ns.MapName(mapID)))
        C_Timer.After(6, ResetDeleteButton)
        return
    end
    local removed = ns.DeleteNodes(mapID, profession)
    ns.Print(("Deleted %d records."):format(removed))
    ResetDeleteButton()
end

local function CreatePanel(window, topOffset)
    local UI = ns.UI
    panel = CreateFrame("Frame", nil, window)
    panel:SetPoint("TOPLEFT", 1, -topOffset)
    panel:SetPoint("BOTTOMRIGHT", -1, 1)
    panel:SetFrameLevel((window:GetFrameLevel() or 1) + 20)
    -- Opaque and mouse-enabled, so the lists underneath cannot be clicked.
    panel:EnableMouse(true)
    panel:Hide()
    UI.Fill(panel, 0.05, 0.05, 0.06, 1)
    panel:SetScript("OnHide", ResetDeleteButton)

    -- The left column has the most rows, so they sit a little closer.
    local left, right, top, line = 24, 380, -20, 22

    local mapsHeading = UI.Heading(panel, "SHOW ON THE MAPS")
    mapsHeading:SetPoint("TOPLEFT", left, top)
    local y = top - 22
    local function Place(box, x)
        box:SetPoint("TOPLEFT", x, y)
        y = y - line
    end
    Place(CreateCheckbox(panel, "Pins on the world map",
        function() return ns.db.showPins end, function(v) ns.db.showPins = v end), left)
    Place(CreateCheckbox(panel, "Pins on the minimap",
        function() return ns.db.showMinimapPins end, function(v) ns.db.showMinimapPins = v end), left)
    -- Your own map notes (Notes.lua), in their pins' cream colour.
    local nr, ng, nb = unpack(ns.NOTE_COLOR)
    Place(CreateCheckbox(panel, "Map notes on the world map",
        function() return ns.db.showMapNotes ~= false end, function(v) ns.db.showMapNotes = v end, nr, ng, nb), left)
    Place(CreateCheckbox(panel, "Map notes on the minimap",
        function() return ns.db.showMinimapNotes ~= false end, function(v) ns.db.showMinimapNotes = v end, nr, ng, nb), left)
    Place(CreateCheckbox(panel, "Only my professions' nodes",
        function() return ns.db.onlyMyProfessions end, function(v) ns.db.onlyMyProfessions = v end), left)
    y = y - 8
    for _, kind in ipairs(ns.KindList()) do
        local key = kind.key
        local r, g, b = unpack(kind.colors[3])
        Place(CreateCheckbox(panel, kind.plural,
            function() return ns.db.showKinds[key] end, function(v) ns.db.showKinds[key] = v end, r, g, b), left)
    end
    local routeNote = UI.Label(panel, "GameFontDisableSmall")
    routeNote:SetPoint("TOPLEFT", left, y - 4)
    routeNote:SetWidth(right - left - 16)
    routeNote:SetJustifyH("LEFT")
    routeNote:SetWordWrap(true)
    routeNote:SetText("Stops on your route always show.\nEvery character records every node it sees.")
    y = y - 44
    local rareHeading = UI.Heading(panel, "RARE ALERT")
    rareHeading:SetPoint("TOPLEFT", left, y)
    y = y - 22
    Place(CreateCheckbox(panel, "A banner when a rare turns up",
        function() return ns.db.rareAlert end, function(v) ns.db.rareAlert = v end), left)
    Place(CreateCheckbox(panel, "With a sound",
        function() return ns.db.rareSound end, function(v) ns.db.rareSound = v end), left)

    local versionNote = UI.Label(panel, "GameFontDisableSmall")
    versionNote:SetPoint("BOTTOMLEFT", left, 14)
    versionNote:SetText(ns.VersionText())

    local guideHeading = UI.Heading(panel, "GUIDANCE AND RECORDING")
    guideHeading:SetPoint("TOPLEFT", right, top)
    y = top - 22
    line = 21
    -- Everything here has to end above the window's edge (tested).
    local wide, half, pitch = 372, 182, 31
    Place(CreateCheckbox(panel, "In-world marker on the next stop",
        function() return ns.db.beacon end, function(v) ns.db.beacon = v end), right)
    Place(CreateCheckbox(panel, "TomTom's arrow too, when it's installed",
        function() return ns.db.tomtom ~= false end, function(v) ns.db.tomtom = v; if not v then ns.TomTomClear() end end), right)
    Place(CreateCheckbox(panel, "Sound on reaching a stop",
        function() return ns.db.sound end, function(v) ns.db.sound = v end), right)
    local glowLook = UI.CreateButton(panel, "Change look", 100, false, function() ns.ShowGlowPage(window, topOffset) end)
    glowLook:SetHeight(20)
    glowLook:SetPoint("TOPLEFT", right + 272, y)
    ns.glowLookButton = glowLook
    local glowBox = CreateCheckbox(panel, "Nodes and the fishing bobber glow",
        function() return ns.db.reachGlow end, function(v) ns.db.reachGlow = v; ns.ApplyMarkers() end)
    glowBox:SetWidth(264)
    Place(glowBox, right)
    Place(CreateCheckbox(panel, "With the name and price of the one in reach",
        function() return ns.db.nodeLabel ~= false end, function(v) ns.db.nodeLabel = v; ns.HideNodeLabel(); ns.RefreshGlows() end), right)
    Place(CreateCheckbox(panel, "Sound when a node is in reach",
        function() return ns.db.reachSound end, function(v) ns.db.reachSound = v end), right)
    Place(CreateCheckbox(panel, "Record nodes pointed at on the minimap",
        function() return ns.db.minimapDetect end, function(v) ns.db.minimapDetect = v end), right)
    Place(CreateCheckbox(panel, "Show finds in a banner, not in chat",
        function() return ns.db.findBanner end, function(v) ns.db.findBanner = v end), right)
    Place(CreateCheckbox(panel, "Quiet: nothing said for every find",
        function() return ns.db.quiet end, function(v) ns.db.quiet = v end), right)
    -- Two that belong together, on one line.
    CreateCheckbox(panel, "Lock it in place",
        function() return ns.db.navLocked end, function(v) ns.db.navLocked = v end):SetPoint("TOPLEFT", right + 190, y)
    Place(CreateCheckbox(panel, "Show the route panel",
        function() return not ns.db.navHidden end, function(v) ns.db.navHidden = not v end), right)
    y = y - 4
    skipButton = UI.CreateButton(panel, "", wide, false, CycleSkip)
    skipButton:SetPoint("TOPLEFT", right, y)
    y = y - 36

    local dataHeading = UI.Heading(panel, "YOUR RECORDS")
    dataHeading:SetPoint("TOPLEFT", right, y)
    y = y - 19
    local export = UI.CreateButton(panel, "Export", half, false, ShowExport)
    export:SetPoint("TOPLEFT", right, y)
    local import = UI.CreateButton(panel, "Import", half, false, ShowImport)
    import:SetPoint("LEFT", export, "RIGHT", 8, 0)
    y = y - pitch
    forgetButton = UI.CreateButton(panel, "", 288, false, ForgetPressed)
    forgetButton:SetPoint("TOPLEFT", right, y)
    undoButton = UI.CreateButton(panel, "Undo", 76, false, UndoPressed)
    undoButton:SetPoint("LEFT", forgetButton, "RIGHT", 8, 0)
    RefreshForgetButtons()
    y = y - pitch
    deleteZoneButton = UI.CreateButton(panel, "", wide, false, DeleteZoneRecords)
    deleteZoneButton:SetPoint("TOPLEFT", right, y)
    ResetDeleteButton()
    y = y - pitch
    local resetButton = UI.CreateButton(panel, "Put every window back in its place", wide, false, function() ns.ResetPositions() end)
    resetButton:SetPoint("TOPLEFT", right, y)
    ns.optionsBottom, ns.optionsRight = 28 - y, right + wide   -- for the tests
end

-- Shows or hides the options page over the main window's lists. Returns
-- whether it is now showing.
function ns.ToggleSettings(window, topOffset)
    if not panel then CreatePanel(window, topOffset) end
    ns.HideGlowPage()
    if panel:IsShown() then
        panel:Hide()
        ns.RefreshWindow()
        return false
    end
    for _, box in ipairs(checkboxes) do
        box.Refresh()
    end
    skipButton.label:SetText(SkipText())
    forgetPress = forgetPress + 1
    RefreshForgetButtons()
    panel:Show()
    return true
end

function ns.HideSettings()
    ns.HideGlowPage()
    if panel then panel:Hide() end
end

function ns.IsSettingsShown() return panel ~= nil and panel:IsShown() and true or false end

---------------------------------------------------------------------------
-- An entry in the game's own options (Esc, Options, AddOns)
---------------------------------------------------------------------------

local function RegisterOptionsCategory()
    if ns.optionsCategory then return end
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local page = CreateFrame("Frame")
    local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("GatherLog")
    local text = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    text:SetWidth(520)
    text:SetJustifyH("LEFT")
    text:SetText("Remembers where your characters find ore, herbs, fishing pools, skinning spots, chests and rares, ranks the best places to go, and routes you there. Its options are in its own window.")
    local open = CreateFrame("Button", nil, page, "UIPanelButtonTemplate,SecureActionButtonTemplate")
    open:SetSize(220, 26)
    -- A secure button can't be anchored to a line of text (the game refuses
    -- and the page is never listed): to the page, just below the text.
    open:SetPoint("TOPLEFT", text:GetParent(), "TOPLEFT", 16, -58 - math.max(15, text.GetStringHeight and tonumber((text:GetStringHeight())) or 30))
    open:SetText("Open GatherLog")
    CloseSettingsThen(open, function()
        if not ns.IsWindowShown() then ns.ToggleWindow() end
    end)
    local options = CreateFrame("Button", nil, page, "UIPanelButtonTemplate,SecureActionButtonTemplate")
    options:SetSize(220, 26)
    options:SetPoint("LEFT", open, "RIGHT", 8, 0)
    options:SetText("Open GatherLog's options")
    CloseSettingsThen(options, function()
        ns.ShowOptionsPage()
    end)
    local category = Settings.RegisterCanvasLayoutCategory(page, "GatherLog")
    Settings.RegisterAddOnCategory(category)
    ns.optionsCategory = category or true
end

function ns.RegisterOptionsCategory()
    return ns.Try("RegisterOptionsCategory", RegisterOptionsCategory)
end
ns.Try("RegisterOptionsCategory", RegisterOptionsCategory)
