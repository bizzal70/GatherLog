local _, ns = ...

-- Dead animals this character can skin: a glowing sign when one is close
-- ("Skin: Crag Boar"), and a mark on the minimap where each looted one was
-- left. Nothing to press.
--
-- Why not a glow on the body, as nodes have (Glow.lua): that glow hangs on a
-- nameplate, and the game gives a dead creature none, not even with "Always
-- show nameplates for soft interact target" on (recorded in game 31 Dec
-- 2026: the setting read 1, no plate for any body). What it does tell is
-- which one is in front of the player (its "soft interact" unit).

local GRACE = 0.4            -- seconds without one before the sign goes: walking past, the game drops and finds it again
local KEEP_SECONDS = 300     -- how long a mark stays: the body is gone by itself some time after
local MAX_BODIES = 40
local ICON = 30

---------------------------------------------------------------------------
-- Which body
---------------------------------------------------------------------------

local function Yes(fn, ...)
    if not fn then return false end
    local ok, value = pcall(fn, ...)
    return ok and ns.IsUsable(value) and value == true
end

-- Whether a unit is a dead creature this character can skin. The game says
-- so in its tooltip only ("Skinnable"); the line is red when the skill is
-- too low.
function ns.IsSkinnable(unit)
    if not Yes(UnitIsDead, unit) then return false end
    if ns.HasProfession and not ns.HasProfession("skin") then return false end
    if not (C_TooltipInfo and C_TooltipInfo.GetUnit) then return false end
    local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
    if not ok or not ns.IsUsable(data) or type(data) ~= "table" or type(data.lines) ~= "table" then return false end
    local word = UNIT_SKINNABLE_LEATHER or "Skinnable"
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if ns.IsUsable(text) and text == word then
            local color = line.leftColor
            local red = type(color) == "table" and ns.IsUsable(color.r) and ns.IsUsable(color.g)
                and color.r > 0.8 and color.g < 0.4
            return not red
        end
    end
    return false
end

-- The tooltip says "Skinnable" from the moment it dies, but it has to be
-- looted first (and until then the game's own loot sparkle is on it).
local function HasLoot(unit) return Yes(UnitHasLootInteraction, unit) end

local function GuidOf(unit)
    local ok, guid = pcall(UnitGUID, unit)
    if ok and ns.IsUsable(guid) and type(guid) == "string" and guid:find("^Creature%-") then return guid end
end

---------------------------------------------------------------------------
-- Where each was left (for the minimap: MinimapPins.lua)
---------------------------------------------------------------------------

-- Not saved: the bodies don't outlast a session either.
ns.skinBodies = ns.skinBodies or {}
ns.skinBodiesRevision = 0

local function Changed()
    ns.skinBodiesRevision = ns.skinBodiesRevision + 1
    ns.RefreshMinimapPins()
end

function ns.SkinBodyDone(guid)
    for index, body in ipairs(ns.skinBodies) do
        if body.guid == guid then
            table.remove(ns.skinBodies, index)
            Changed()
            return
        end
    end
end

-- The game doesn't say where a body is, only where the player is, so it is
-- noted when the player is close enough to skin it.
local function NoteBody(unit, guid, name)
    if not Yes(UnitIsInInteractRange, unit) then return end
    for _, body in ipairs(ns.skinBodies) do
        if body.guid == guid then return end
    end
    local mapID, x, y = ns.GetPlayerPosition()
    if not mapID then return end          -- no map position inside dungeons
    ns.skinBodies[#ns.skinBodies + 1] = { guid = guid, name = name, map = mapID, x = x, y = y, time = GetTime() }
    while #ns.skinBodies > MAX_BODIES do table.remove(ns.skinBodies, 1) end
    Changed()
end

-- Those to draw on a map; the old ones are dropped.
function ns.SkinBodiesOnMap(mapID)
    local now, found = GetTime(), {}
    for index = #ns.skinBodies, 1, -1 do
        local body = ns.skinBodies[index]
        if now - body.time > KEEP_SECONDS then
            table.remove(ns.skinBodies, index)
            ns.skinBodiesRevision = ns.skinBodiesRevision + 1
        elseif body.map == mapID then
            found[#found + 1] = body
        end
    end
    return found
end

---------------------------------------------------------------------------
-- The sign
---------------------------------------------------------------------------

local sign

-- Made without a parent and given one afterwards, as the glow is.
local function NewSign()
    local frame = CreateFrame("Frame")
    frame:Hide()
    frame:SetSize(230, 44)
    frame:SetParent(UIParent)
    -- Beside the character, clear of the game's buttons and of the body ahead.
    frame:SetPoint("CENTER", UIParent, "CENTER", 210, -10)
    frame:SetFrameStrata("LOW")
    frame:EnableMouse(false)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(ICON, ICON)
    frame.icon:SetPoint("LEFT", 14, 0)
    ns.SetKindPicture(frame.icon, "skin")
    local function Line(font, size)
        local text = frame:CreateFontString(nil, "OVERLAY", font)
        local file, height = text:GetFont()
        if file and type(height) == "number" then text:SetFont(file, math.max(size, height), "OUTLINE") end
        text:SetJustifyH("LEFT")
        return text
    end
    frame.name = Line("GameFontNormal", 16)
    frame.worth = Line("GameFontHighlight", 14)
    frame.worth:SetPoint("TOPLEFT", frame.name, "BOTTOMLEFT", 0, -2)
    local glow = ns.NewGlow()
    glow:SetParent(frame)
    glow:SetPoint("CENTER", frame.icon, "CENTER", 0, 0)
    frame.glow = glow
    return frame
end

local function ShowSign(name)
    sign = sign or NewSign()
    sign.gone = nil
    sign.name:SetText("Skin: " .. name)
    local worth = ns.db.nodeLabel ~= false and ns.NodeWorthText(name, "skin") or nil
    sign.worth:SetText(worth or "")
    sign.name:ClearAllPoints()
    sign.name:SetPoint("LEFT", sign.icon, "RIGHT", 16, worth and 9 or 0)
    ns.DrawGlow(sign.glow, "skin", true)
    -- The "marker" look is a picture of its own: not two of them.
    sign.icon:SetShown(sign.glow.shape ~= "marker")
    sign:Show()
end

local function HideSign()
    if not sign or not sign:IsShown() then return end
    ns.ClearGlow(sign.glow)
    sign:Hide()
    sign.gone = nil
end

function ns.SkinSign() return sign end   -- for the tests

---------------------------------------------------------------------------
-- Looking
---------------------------------------------------------------------------

local UNIT = "softinteract"
local told      -- the body the sound was played for

function ns.RefreshSkins()
    if not ns.db then return end
    if InCombatLockdown and InCombatLockdown() then HideSign() return end
    if ns.db.reachGlow then
        local guid = GuidOf(UNIT)
        if guid and ns.IsSkinnable(UNIT) then
            local name = UnitName(UNIT)
            if not HasLoot(UNIT) and ns.IsUsable(name) and name ~= "" then
                NoteBody(UNIT, guid, name)
                ShowSign(name)
                if told ~= guid then told = guid; ns.Reached(UNIT) end
                return
            end
        elseif guid and Yes(UnitIsDead, UNIT) then
            ns.SkinBodyDone(guid)         -- skinned, by whoever
            HideSign()
            return
        end
    else
        HideSign()
        return
    end
    -- None now. Gone after a moment, unless it is back by then.
    if not sign or not sign:IsShown() or sign.gone then return end
    if not C_Timer then HideSign() return end
    local mine = {}
    sign.gone = mine
    C_Timer.After(GRACE, function() if sign.gone == mine then HideSign() end end)
end

local function Look() ns.Try("skins", ns.RefreshSkins) end

local frame = CreateFrame("Frame")
frame.skinWatcher = true      -- for the tests
frame:SetScript("OnEvent", function(_, event)
    Look()
    -- Looted or skinned: the game says which a moment after the loot
    -- window closes.
    if event == "LOOT_CLOSED" and C_Timer then
        for _, wait in ipairs({ 0.3, 1 }) do C_Timer.After(wait, Look) end
    end
end)
for _, event in ipairs({ "PLAYER_SOFT_INTERACT_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "LOOT_CLOSED" }) do
    pcall(frame.RegisterEvent, frame, event)
end
