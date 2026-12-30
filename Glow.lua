local _, ns = ...

-- Makes herbs, ore, fishing pools, chests and the fishing bobber glow in
-- the world.
--
-- How: the game's interact markers (its "soft target" settings) give
-- nearby objects a nameplate, which follows the object on screen. A glow
-- of GatherLog's own (small twinkles, like the game's quest sparkle) is
-- put on the plate of every node this character can
-- gather (chests and the bobber always), and the one in reach (the
-- object the interact key would use) gets more twinkles, with a sound if
-- wanted. Other Forever addons (Node Sight, Glowing Nodes) work this way.
--
-- The game settings changed are kept as they were and put back when the
-- option is turned off. They can't be changed in a fight, so that waits.
--
-- The game gives addons no signal when a fish bites, so the bobber glows
-- the whole time it floats; the splash is still the sign to press.

-- Looked up each time, so a client with only the old globals works too.
local function CVarGetter() return C_CVar and C_CVar.GetCVar or _G.GetCVar end
local function CVarSetter() return C_CVar and C_CVar.SetCVar or _G.SetCVar end

-- The game settings the glow needs, and the value each is set to.
--   softTargetInteract 3: the interact key for mouse and keyboard as well
--     as the controller, so the plates come on a PC too.
--   SoftTargetIconGameObject 1: plates (with the game's icon) on nearby
--     objects, not only the one in front.
--   SoftTargetInteractRange: herbs never get one past 15 yards, so 15 is
--     asked for; a bigger value someone set stays.
ns.MARKER_CVARS = {
    { name = "softTargetInteract", value = "3" },
    { name = "SoftTargetIconGameObject", value = "1" },
    { name = "SoftTargetInteractRange", value = "15", least = 15 },
}

local function InFight()
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

local function ReadCVar(name)
    local get = CVarGetter()
    if not get then return end
    local ok, value = pcall(get, name)
    if ok and ns.IsUsable(value) then return value end
end

local function WriteCVar(name, value)
    local set = CVarSetter()
    if not set then return false end
    local ok = pcall(set, name, value)
    return ok
end

-- Whether a setting already does what the glow needs.
local function Enough(cvar, now)
    if now == cvar.value then return true end
    if cvar.least then return (tonumber(now) or 0) >= cvar.least end
    return false
end

local waitingForFightEnd = false

-- Puts the game settings on or back to match the option. Returns how many
-- were changed.
function ns.ApplyMarkers()
    if not ns.db then return 0 end
    if InFight() then
        waitingForFightEnd = true
        return 0
    end
    local changed = 0
    if ns.db.reachGlow then
        ns.db.markerSaved = ns.db.markerSaved or {}
        for _, cvar in ipairs(ns.MARKER_CVARS) do
            local now = ReadCVar(cvar.name)
            if now and not Enough(cvar, now) then
                if ns.db.markerSaved[cvar.name] == nil then
                    ns.db.markerSaved[cvar.name] = now
                end
                if WriteCVar(cvar.name, cvar.value) then changed = changed + 1 end
            end
        end
    elseif ns.db.markerSaved then
        for name, value in pairs(ns.db.markerSaved) do
            if ReadCVar(name) ~= value and WriteCVar(name, value) then changed = changed + 1 end
        end
        ns.db.markerSaved = nil
    end
    ns.RefreshGlows()
    return changed
end

---------------------------------------------------------------------------
-- What glows
---------------------------------------------------------------------------

-- The fishing bobber's object ID, and the bobbers of the bobber toys.
local BOBBERS = { [35591] = true }

local function ObjectID(guid)
    if not ns.IsUsable(guid) or type(guid) ~= "string" or not guid:find("^GameObject%-") then return end
    -- GameObject-0-server-instance-zone-ID-spawn
    local id = select(6, strsplit("-", guid))
    return tonumber(id)
end

function ns.IsBobber(unit)
    local id = ObjectID(UnitGUID(unit))
    return id ~= nil and BOBBERS[id] == true
end

-- Which kind of glow an object's plate gets, or nil for none.
function ns.GlowKind(unit)
    local guid = UnitGUID(unit)
    if not ObjectID(guid) then return end
    if ns.IsBobber(unit) then return "bobber" end
    local name = UnitName(unit)
    if not ns.IsUsable(name) or name == "" then return end
    local kind = ns.ClassifyNodeName(name)
    if not kind then return end
    if kind ~= "chest" and kind ~= "rare" and ns.HasProfession and not ns.HasProfession(kind) then return end
    return kind
end

local function KindColour(kind)
    if kind == "bobber" then return 1, 1, 1 end
    local info = ns.KINDS and ns.KINDS[kind]
    if info and info.colors and info.colors[3] then return unpack(info.colors[3]) end
    return 1, 0.85, 0.35
end

---------------------------------------------------------------------------
-- The glow on a plate
---------------------------------------------------------------------------

-- The look: like the game's own sparkle on quest objects, a few small warm
-- twinkles around the object that flicker on and off and drift upwards,
-- each at its own moment. Blizzard's soft star (Interface\Cooldown\star4).
local STAR = "Interface\\Cooldown\\star4"
-- Where the twinkles sit: the plate floats above the object, so they are
-- set below it; the bobber's plate sits on the water.
local NODE_OFFSET, BOBBER_OFFSET = -45, 0
local AREA_W, AREA_H = 46, 30        -- the oval the twinkles appear in
local TWINKLES, NEAR_TWINKLES = 7, 12 -- how many: around a node, and the one in reach
-- Warm white-gold, like the quest sparkle, with a touch of the kind's colour.
local GOLD = { 1, 0.9, 0.55 }
local TINT = 0.25

local glows = {}   -- plate -> its glow frame
local spare = {}   -- glow frames not in use

local random = math.random

-- A twinkle: fades and grows in, then fades out while drifting up; when it
-- is done it moves to a new spot and comes back after a short pause.
local function NewTwinkle(frame)
    local star = frame:CreateTexture(nil, "OVERLAY")
    star:SetTexture(STAR)
    if star.SetBlendMode then star:SetBlendMode("ADD") end
    star:SetAlpha(0)
    local group = star:CreateAnimationGroup()
    local fadeIn = group:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0); fadeIn:SetToAlpha(0.95); fadeIn:SetDuration(0.3); fadeIn:SetOrder(1)
    local riseIn = group:CreateAnimation("Translation")
    riseIn:SetOffset(0, 4); riseIn:SetDuration(0.3); riseIn:SetOrder(1)
    local fadeOut = group:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(0.95); fadeOut:SetToAlpha(0); fadeOut:SetDuration(0.7); fadeOut:SetOrder(2)
    local riseOut = group:CreateAnimation("Translation")
    riseOut:SetOffset(0, 10); riseOut:SetDuration(0.7); riseOut:SetOrder(2)
    local twinkle = { star = star, group = group, first = { fadeIn, riseIn } }
    local function Place()
        -- Anywhere in the oval, more often near its middle.
        local angle, reach = random() * 6.2832, math.sqrt(random())
        star:ClearAllPoints()
        star:SetPoint("CENTER", frame, "CENTER", math.cos(angle) * reach * AREA_W / 2, math.sin(angle) * reach * AREA_H / 2)
        local size = 9 + random() * 9
        star:SetSize(size, size)
        local pause = random() * 0.9
        for _, animation in ipairs(twinkle.first) do
            if animation.SetStartDelay then animation:SetStartDelay(pause) end
        end
    end
    twinkle.Place = Place
    group:SetScript("OnFinished", function()
        if not twinkle.on then return end
        Place()
        group:Play()
    end)
    return twinkle
end

-- With the controller UI on, the game watches CreateFrame and a frame made
-- with a parent inside an open window taints it, so the frame is made
-- without one and parented afterwards.
local function NewGlow()
    local frame = CreateFrame("Frame")
    frame:Hide()
    frame:SetSize(AREA_W, AREA_H)
    frame:EnableMouse(false)
    frame.twinkles = {}
    for index = 1, NEAR_TWINKLES do frame.twinkles[index] = NewTwinkle(frame) end
    return frame
end

local function SetTwinkles(frame, count, r, g, b)
    for index, twinkle in ipairs(frame.twinkles) do
        twinkle.star:SetVertexColor(r, g, b)
        local wanted = index <= count
        if wanted and not twinkle.on then
            twinkle.on = true
            twinkle.Place()
            twinkle.group:Play()
        elseif not wanted and twinkle.on then
            twinkle.on = false
            twinkle.group:Stop()
            twinkle.star:SetAlpha(0)
        end
    end
end

ns.glowCount = 0       -- plates glowing now (for the tests and debug)
ns.reachGlows = 0      -- times a node came into reach (for the tests)

local function ShowGlow(plate, unit, kind)
    local frame = glows[plate]
    if not frame then
        frame = table.remove(spare) or NewGlow()
        frame:SetParent(plate)
        frame:SetFrameStrata("BACKGROUND")
        glows[plate] = frame
        ns.glowCount = ns.glowCount + 1
    end
    local r, g, b = KindColour(kind)
    r = GOLD[1] * (1 - TINT) + r * TINT
    g = GOLD[2] * (1 - TINT) + g * TINT
    b = GOLD[3] * (1 - TINT) + b * TINT
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", plate, "BOTTOM", 0, kind == "bobber" and BOBBER_OFFSET or NODE_OFFSET)
    -- The one in reach: more twinkles.
    local picked = UnitIsUnit and UnitIsUnit(unit, "softinteract")
    local near = ns.IsUsable(picked) and picked == true
    frame:Show()
    SetTwinkles(frame, near and NEAR_TWINKLES or TWINKLES, r, g, b)
    return near
end

local function HideGlow(plate)
    if plate then ns.HideNodeLabel(plate) end
    local frame = plate and glows[plate]
    if not frame then return end
    SetTwinkles(frame, 0, 1, 1, 1)
    frame:Hide()
    frame:ClearAllPoints()
    frame:SetParent(nil)
    glows[plate] = nil
    spare[#spare + 1] = frame
    ns.glowCount = ns.glowCount - 1
end

local function PlateFor(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if ok and ns.IsUsable(plate) then return plate end
end

local lastReach, lastReachTime

local function Reached(unit, kind)
    local name = UnitName(unit)
    if not ns.IsUsable(name) then return end
    local now = GetTime()
    if name == lastReach and lastReachTime and now - lastReachTime < 5 then return end
    lastReach, lastReachTime = name, now
    ns.reachGlows = ns.reachGlows + 1
    if ns.db.reachSound and PlaySound then
        local kit = SOUNDKIT and SOUNDKIT.MAP_PING
        if kit then pcall(PlaySound, kit) end
    end
end

-- Puts the right glow (or none) on a unit's plate.
function ns.UpdateGlow(unit)
    if type(unit) ~= "string" or not unit:find("^nameplate%d+$") then return end
    local plate = PlateFor(unit)
    if not plate then return end
    local kind = ns.db and ns.db.reachGlow and ns.GlowKind(unit)
    if not kind then
        HideGlow(plate)
        return
    end
    if ShowGlow(plate, unit, kind) and kind ~= "bobber" then
        Reached(unit, kind)
        local name = UnitName(unit)
        if ns.IsUsable(name) then ns.ShowNodeLabel(plate, name, kind) end
    else
        ns.HideNodeLabel(plate)
    end
end

function ns.PlateRemoved(unit) HideGlow(PlateFor(unit)) end

-- Every plate again: when the interact target changes, or an option does.
function ns.RefreshGlows()
    if not (ns.db and ns.db.reachGlow) then
        for plate in pairs(glows) do HideGlow(plate) end
        return
    end
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return end
    local seen = {}
    for _, plate in ipairs(plates) do
        local unitFrame = plate.UnitFrame
        local unit = unitFrame and unitFrame.unit
        if ns.IsUsable(unit) then
            seen[plate] = true
            ns.UpdateGlow(unit)
        end
    end
    for plate in pairs(glows) do
        if not seen[plate] then HideGlow(plate) end
    end
end

-- After a fight: the settings change that had to wait.
function ns.MarkersAfterFight()
    if waitingForFightEnd then
        waitingForFightEnd = false
        ns.ApplyMarkers()
    end
end

local frame = CreateFrame("Frame")
local events = {
    PLAYER_REGEN_ENABLED = function() ns.MarkersAfterFight() end,
    NAME_PLATE_UNIT_ADDED = function(unit) ns.UpdateGlow(unit) end,
    NAME_PLATE_UNIT_REMOVED = function(unit) ns.PlateRemoved(unit) end,
    PLAYER_SOFT_INTERACT_CHANGED = function() ns.RefreshGlows() end,
}
frame:SetScript("OnEvent", function(_, event, ...)
    ns.Try(event, events[event], ...)
end)
for event in pairs(events) do pcall(frame.RegisterEvent, frame, event) end

ns.onLogin[#ns.onLogin + 1] = function()
    ns.ApplyMarkers()
    -- Blizzard sets up a plate after the event fires; looking again then
    -- catches plates the event saw too early.
    if NamePlateDriverFrame and hooksecurefunc then
        if NamePlateDriverFrame.OnNamePlateAdded then
            hooksecurefunc(NamePlateDriverFrame, "OnNamePlateAdded", function(_, unit) ns.Try("plate added", ns.UpdateGlow, unit) end)
        end
        if NamePlateDriverFrame.OnSoftTargetUpdate then
            hooksecurefunc(NamePlateDriverFrame, "OnSoftTargetUpdate", function() ns.Try("soft target", ns.RefreshGlows) end)
        end
    end
end
