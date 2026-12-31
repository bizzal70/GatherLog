local _, ns = ...

-- How nodes glow: the shape, size, brightness and colors, with a preview
-- that changes as you choose. Opened from the options ("Change look"), it
-- lies over them; B or Back goes back to them.

local LEFT, RIGHT = 24, 408          -- the choices, the preview
local WIDE, GAP = 114, 6             -- a choice's button
local PREVIEW_W, PREVIEW_H = 346, 250

local ROWS = {
    { key = "glowShape", head = "SHAPE",
        words = { sparkle = "Sparkle", beam = "Beam", marker = "Marker" },
        says = {
            sparkle = "Small twinkles, like the game's own quest sparkle.",
            beam = "A tall beam of light above it.",
            marker = "A picture of what it is, so you don't need the color to tell.",
        } },
    { key = "glowSize", head = "SIZE", words = { small = "Small", medium = "Medium", large = "Large" } },
    { key = "glowBright", head = "BRIGHTNESS", words = { soft = "Soft", normal = "Normal", bright = "Bright" } },
    { key = "glowColors", head = "COLORS",
        words = { gold = "Gold", kind = "By kind", safe = "Color-blind" },
        says = {
            gold = "Warm gold, nearly the same for everything.",
            kind = "Each kind in the color of its pins on the map.",
            safe = "Colors that stay easy to tell apart if you're color-blind.",
        } },
}

local SAMPLES = {
    { kind = "ore", words = "Ore" }, { kind = "herb", words = "Herbs" }, { kind = "fish", words = "Fish" },
    { kind = "skin", words = "Skins" }, { kind = "chest", words = "Chests" }, { kind = "ore", words = "In reach", near = true },
}

local page

local function Height(label, least)
    local height = label.GetStringHeight and tonumber((label:GetStringHeight())) or 0
    return math.max(least, height)
end

local function Refresh()
    for _, row in ipairs(page.rows) do
        local now = ns.GlowChosen(row.key)
        for _, button in ipairs(row.buttons) do
            local on = button.choice == now
            button.tick:SetShown(on)
            button.label:SetTextColor(1, on and 0.82 or 1, on and 0.4 or 1)
        end
        if row.says then row.hint:SetText(row.says[now]) end
    end
    for _, sample in ipairs(page.samples) do ns.DrawGlow(sample.glow, sample.kind, sample.near) end
    page.off:SetText(ns.db.reachGlow and "" or "The glow is switched off. Tick it in the options to see this in the world.")
end

-- Laid out by the words' real heights: with large text the lines are taller.
local function Layout()
    local y = -16
    page.title:SetPoint("TOPLEFT", LEFT, y)
    y = y - Height(page.title, 12) - 14
    page.preview:SetPoint("TOPLEFT", RIGHT, y)
    for _, row in ipairs(page.rows) do
        row.head:SetPoint("TOPLEFT", LEFT, y)
        y = y - Height(row.head, 10) - 5
        for index, button in ipairs(row.buttons) do
            button:SetPoint("TOPLEFT", LEFT + (index - 1) * (WIDE + GAP), y)
        end
        y = y - 28
        if row.says then
            -- Room for the longest of its lines, so nothing moves as you choose.
            local most = 12
            for _, says in pairs(row.says) do row.hint:SetText(says); most = Height(row.hint, most) end
            row.hint:SetPoint("TOPLEFT", LEFT, y - 5)
            y = y - 5 - most
        end
        y = y - 13
    end
    page.note:SetPoint("TOPLEFT", LEFT, y - 2)
    ns.glowPageBottom = -y + 2 + Height(page.note, 12)      -- for the tests
end

-- Made without a parent and put in the window when it is whole: with a
-- controller, nothing may be made inside an open window.
local function Create(window, topOffset)
    local UI = ns.UI
    page = CreateFrame("Frame")
    page:Hide()
    page:EnableMouse(true)
    page.padCover = true
    UI.Fill(page, 0.05, 0.05, 0.06, 1)
    page.title = UI.Label(page, "GameFontNormal")
    page.title:SetText("How nodes glow")
    page.rows = {}
    for _, row in ipairs(ROWS) do
        row.head = UI.Heading(page, row.head)
        row.buttons = {}
        for index, choice in ipairs(ns.GLOW_CHOICES[row.key]) do
            local button = UI.CreateButton(page, row.words[choice], WIDE, false, function()
                ns.db[row.key] = choice
                Refresh()
                ns.RefreshGlows()
            end)
            button.choice = choice
            -- A tick as well as a color, for the one chosen.
            button.tick = button:CreateTexture(nil, "ARTWORK")
            button.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            button.tick:SetSize(22, 22)
            button.tick:SetPoint("LEFT", 1, 0)
            row.buttons[index] = button
        end
        if row.says then
            row.hint = UI.Label(page, "GameFontHighlightSmall")
            row.hint:SetWidth(WIDE * 3 + GAP * 2)
            row.hint:SetWordWrap(true)
            row.hint:SetTextColor(0.75, 0.75, 0.75)
        end
        page.rows[#page.rows + 1] = row
    end

    local preview = CreateFrame("Frame", nil, page)
    preview:SetSize(PREVIEW_W, PREVIEW_H)
    -- Grass-dark, not black: the colors show as they do in the world.
    UI.Fill(preview, 0.16, 0.20, 0.13, 1)
    UI.Outline(preview, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.35)
    page.preview = preview
    page.samples = {}
    local step = PREVIEW_W / #SAMPLES
    for index, sample in ipairs(SAMPLES) do
        local x = step * (index - 0.5)
        local words = UI.Label(preview, "GameFontHighlightSmall", "CENTER")
        words:SetText(sample.words)
        words:SetPoint("BOTTOM", preview, "BOTTOMLEFT", x, 14)
        local glow = ns.NewGlow()
        glow:SetParent(preview)
        glow:SetPoint("CENTER", preview, "BOTTOMLEFT", x, 66)
        page.samples[index] = { kind = sample.kind, near = sample.near or false, glow = glow }
    end
    page.off = UI.Label(page, "GameFontHighlight")
    page.off:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", 0, -10)
    page.off:SetWidth(PREVIEW_W)
    page.off:SetWordWrap(true)
    page.note = UI.Label(page, "GameFontHighlightSmall")
    page.note:SetWidth(WIDE * 3 + GAP * 2)
    page.note:SetWordWrap(true)
    page.note:SetText("Only what is close to you glows: the game doesn't show addons the rest. An animal you can skin gets a glowing sign beside your character.")

    page:SetParent(window)
    page:SetPoint("TOPLEFT", 1, -topOffset)
    page:SetPoint("BOTTOMRIGHT", -1, 1)
    page:SetFrameLevel((window:GetFrameLevel() or 1) + 40)      -- over the options
    ns.glowPage = page
end

function ns.ShowGlowPage(window, topOffset)
    if not page then Create(window, topOffset) end
    Layout()
    Refresh()
    page:Show()
end

function ns.HideGlowPage()
    if not (page and page:IsShown()) then return end
    page:Hide()
    for _, sample in ipairs(page.samples) do ns.ClearGlow(sample.glow) end
end

function ns.IsGlowPageShown() return page ~= nil and page:IsShown() and true or false end

-- Where the controller's cursor starts: the shape chosen now.
function ns.GlowPageFirst()
    for _, button in ipairs(page.rows[1].buttons) do
        if button.choice == ns.GlowChosen("glowShape") then return button end
    end
end
