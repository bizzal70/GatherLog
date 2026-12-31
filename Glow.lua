local _, ns = ...

-- Makes herbs, ore, fishing pools, chests and the fishing bobber glow in
-- the world. (Dead animals to skin can't: Skins.lua says why, and what
-- they have instead.)
--
-- How: the game's interact markers (its "soft target" settings) give
-- nearby objects a nameplate, which follows the object on screen. A glow
-- of GatherLog's own (small twinkles, like the game's quest sparkle, or
-- a beam or marker: GlowPage.lua has the choices) is put on the plate of every node this character can
-- gather (chests and the bobber always), and the one in reach (the
-- object the interact key would use) stands out more, with a sound if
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
    if ns.RefreshSkins then ns.RefreshSkins() end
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

-- What the player chose (GlowPage.lua). Each list is in the order it is shown.
ns.GLOW_CHOICES = {
    glowShape = { "sparkle", "beam", "marker" },
    glowSize = { "small", "medium", "large" },
    glowBright = { "soft", "normal", "bright" },
    glowColors = { "gold", "kind", "safe" },
}

local function Chosen(key)
    local value = ns.db and ns.db[key]
    for _, choice in ipairs(ns.GLOW_CHOICES[key]) do if choice == value then return value end end
    return ns.GLOW_DEFAULTS[key]
end
ns.GlowChosen = Chosen

ns.GLOW_DEFAULTS = { glowShape = "sparkle", glowSize = "medium", glowBright = "normal", glowColors = "gold" }

-- Colors that stay apart for the three common kinds of color blindness
-- (worked out with the Machado 2009 model: the closest two differ by 22 in
-- Lab, where 2 is just visible; in warm gold a pool and a chest differ by 3).
local SAFE = {
    ore = { 0.95, 0.45, 0 }, herb = { 0.20, 0.50, 1 }, fish = { 1, 0.90, 0.10 },
    chest = { 1, 1, 1 }, bobber = { 1, 1, 1 }, skin = { 0.70, 0.40, 0.60 },
}
-- Warm white-gold, like the quest sparkle, with a touch of the kind's color.
local GOLD = { 1, 0.9, 0.55 }
local TINT = 0.25

function ns.GlowColor(kind)
    local info = ns.KINDS and ns.KINDS[kind]
    local own = info and info.colors and info.colors[3] or kind == "bobber" and { 1, 1, 1 } or { 1, 0.85, 0.35 }
    local set = Chosen("glowColors")
    if set == "safe" then return unpack(SAFE[kind] or own) end
    if set == "kind" then return unpack(own) end
    return GOLD[1] * (1 - TINT) + own[1] * TINT, GOLD[2] * (1 - TINT) + own[2] * TINT, GOLD[3] * (1 - TINT) + own[3] * TINT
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
local SIZES = { small = 0.7, medium = 1, large = 1.5 }
-- How strong it is, and how many twinkles for each of today's.
local BRIGHT = { soft = { 0.5, 0.7 }, normal = { 0.9, 1 }, bright = { 1, 1.7 } }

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
    twinkle.Strength = function(alpha) fadeIn:SetToAlpha(alpha); fadeOut:SetFromAlpha(alpha) end
    local function Place()
        -- Anywhere in the oval, more often near its middle.
        local angle, reach = random() * 6.2832, math.sqrt(random())
        star:ClearAllPoints()
        star:SetPoint("CENTER", frame, "CENTER", math.cos(angle) * reach * AREA_W * frame.big / 2, math.sin(angle) * reach * AREA_H * frame.big / 2)
        local size = (9 + random() * 9) * frame.big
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

-- A fade in and out for a while, over and over.
local function Pulse(region, low, seconds)
    local group = region:CreateAnimationGroup()
    if group.SetLooping then group:SetLooping("BOUNCE") end
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1); fade:SetToAlpha(low); fade:SetDuration(seconds); fade:SetOrder(1)
    return group
end

-- On or off; one already going isn't started over at every look.
local function SetPulse(group, on)
    if not on then group:Stop()
    elseif not (group.IsPlaying and group:IsPlaying()) then group:Play() end
end

-- A beam of light: three soft strips, strong at the foot and gone at the top.
local BEAM_H, STRIPS = 90, { { 26, 0.22 }, { 14, 0.38 }, { 5, 0.85 } }
local function NewBeam(frame)
    local beam = CreateFrame("Frame", nil, frame)
    beam:EnableMouse(false)
    beam:SetPoint("BOTTOM", frame, "CENTER", 0, -10)
    beam.strips = {}
    for index in ipairs(STRIPS) do
        local strip = beam:CreateTexture(nil, "ARTWORK")
        strip:SetColorTexture(1, 1, 1, 1)
        if strip.SetBlendMode then strip:SetBlendMode("ADD") end
        strip:SetPoint("BOTTOM")
        beam.strips[index] = strip
    end
    beam.pulse = Pulse(beam, 0.45, 0.6)
    beam:Hide()
    return beam
end

local function DrawBeam(beam, near, big, strength, r, g, b)
    local wide, tall = big * (near and 1.5 or 1), BEAM_H * big * (near and 1.25 or 1)
    beam:SetSize(STRIPS[1][1] * wide, tall)
    for index, strip in ipairs(beam.strips) do
        strip:SetSize(STRIPS[index][1] * wide, tall)
        local alpha = STRIPS[index][2] * strength
        local ok = CreateColor and pcall(strip.SetGradient, strip, "VERTICAL", CreateColor(r, g, b, alpha), CreateColor(r, g, b, 0))
        if not ok then strip:SetColorTexture(r, g, b, alpha * 0.5) end
    end
    beam:Show()
    SetPulse(beam.pulse, near)
end

-- A marker: a picture of what it is, in a border of its color.
local MARKER = 26
local function NewMarker(frame)
    local marker = CreateFrame("Frame", nil, frame)
    marker:EnableMouse(false)
    marker:SetPoint("CENTER", frame, "CENTER", 0, 12)
    marker.border = marker:CreateTexture(nil, "BACKGROUND")
    marker.border:SetAllPoints()
    marker.dark = marker:CreateTexture(nil, "BORDER")
    marker.dark:SetColorTexture(0, 0, 0, 1)
    marker.dark:SetPoint("CENTER")
    marker.picture = marker:CreateTexture(nil, "ARTWORK")
    marker.picture:SetPoint("CENTER")
    marker.pulse = Pulse(marker, 0.55, 0.5)
    marker:Hide()
    return marker
end

local function DrawMarker(marker, kind, near, big, strength, r, g, b)
    local size = MARKER * big * (near and 1.35 or 1)
    local edge = math.max(2, size * 0.09)
    marker:SetSize(size, size)
    marker.border:SetColorTexture(r, g, b, 1)
    marker.dark:SetSize(size - edge * 2, size - edge * 2)
    marker.picture:SetSize(size - edge * 2 - 2, size - edge * 2 - 2)
    local shows = kind == "bobber" and "fish" or kind
    if marker.shows ~= shows then
        marker.shows = shows
        ns.SetKindPicture(marker.picture, shows)
    end
    marker:SetAlpha(strength)
    marker:Show()
    SetPulse(marker.pulse, near)
end

-- With the controller UI on, the game watches CreateFrame and a frame made
-- with a parent inside an open window taints it, so the frame is made
-- without one and parented afterwards.
local function NewGlow()
    local frame = CreateFrame("Frame")
    frame:Hide()
    frame:SetSize(AREA_W, AREA_H)
    frame:EnableMouse(false)
    frame.big = 1
    frame.twinkles = {}
    frame.beam, frame.marker = NewBeam(frame), NewMarker(frame)
    return frame
end
ns.NewGlow = NewGlow

local function SetTwinkles(frame, count, r, g, b, alpha)
    for index = #frame.twinkles + 1, count do frame.twinkles[index] = NewTwinkle(frame) end
    for index, twinkle in ipairs(frame.twinkles) do
        twinkle.star:SetVertexColor(r, g, b)
        if alpha then twinkle.Strength(alpha) end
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

-- Draws a kind's glow the way the player chose. `near`: the one in reach.
function ns.DrawGlow(frame, kind, near)
    local r, g, b = ns.GlowColor(kind)
    local shape, bright = Chosen("glowShape"), BRIGHT[Chosen("glowBright")]
    frame.big = SIZES[Chosen("glowSize")]
    frame.shape = shape
    if shape == "beam" then DrawBeam(frame.beam, near, frame.big, bright[1], r, g, b) else frame.beam:Hide() end
    if shape == "marker" then DrawMarker(frame.marker, kind, near, frame.big, bright[1], r, g, b) else frame.marker:Hide() end
    local count = shape == "sparkle" and math.floor((near and NEAR_TWINKLES or TWINKLES) * bright[2] + 0.5) or 0
    SetTwinkles(frame, count, r, g, b, bright[1])
    frame:Show()
end

function ns.ClearGlow(frame)
    SetTwinkles(frame, 0, 1, 1, 1)
    frame.beam:Hide()
    frame.marker:Hide()
    frame:Hide()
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
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", plate, "BOTTOM", 0, kind == "bobber" and BOBBER_OFFSET or NODE_OFFSET)
    -- The one in reach stands out: more twinkles, or bigger and pulsing.
    local picked = UnitIsUnit and UnitIsUnit(unit, "softinteract")
    local near = ns.IsUsable(picked) and picked == true
    ns.DrawGlow(frame, kind, near)
    return near
end

local function HideGlow(plate)
    if plate then ns.HideNodeLabel(plate) end
    local frame = plate and glows[plate]
    if not frame then return end
    ns.ClearGlow(frame)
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
ns.Reached = Reached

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
    ns.db.skinLog, ns.db.skinPlateSaved = nil, nil    -- left by a test version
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
