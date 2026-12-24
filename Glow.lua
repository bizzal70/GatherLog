local _, ns = ...

-- Makes herbs, ore, fishing pools, chests and the fishing bobber glow in
-- the world.
--
-- How: the game's interact markers (its "soft target" settings) give
-- nearby objects a nameplate, which follows the object on screen. A glow
-- of GatherLog's own is put on the plate of every node this character can
-- gather (chests and the bobber always), and the one in reach (the
-- object the interact key would use) glows brighter, with a sound if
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

-- Blizzard's own textures (Interface\Cooldown): a soft star and the
-- cooldown's finish burst.
local STAR = "Interface\\Cooldown\\star4"
local BURST = "Interface\\Cooldown\\starburst"
-- Where the glow sits: the plate floats above the object, so the glow is
-- set below it; the bobber's plate sits on the water.
local NODE_OFFSET, BOBBER_OFFSET = -55, 0

local glows = {}   -- plate -> its glow frame
local spare = {}   -- glow frames not in use

-- With the controller UI on, the game watches CreateFrame and a frame made
-- with a parent inside an open window taints it, so the frame is made
-- without one and parented afterwards.
local function NewGlow()
    local frame = CreateFrame("Frame")
    frame:Hide()
    frame:SetSize(64, 64)
    frame:EnableMouse(false)
    local soft = frame:CreateTexture(nil, "ARTWORK")
    soft:SetTexture(STAR)
    soft:SetPoint("CENTER")
    soft:SetSize(64, 64)
    if soft.SetBlendMode then soft:SetBlendMode("ADD") end
    local burst = frame:CreateTexture(nil, "OVERLAY")
    burst:SetTexture(BURST)
    burst:SetPoint("CENTER")
    burst:SetSize(40, 40)
    if burst.SetBlendMode then burst:SetBlendMode("ADD") end
    frame.soft, frame.burst = soft, burst

    -- A slow breath, and the burst turning.
    local breathe = soft:CreateAnimationGroup()
    if breathe.SetLooping then breathe:SetLooping("BOUNCE") end
    local fade = breathe:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.45); fade:SetToAlpha(1); fade:SetDuration(0.9)
    local spin = burst:CreateAnimationGroup()
    if spin.SetLooping then spin:SetLooping("REPEAT") end
    local turn = spin:CreateAnimation("Rotation")
    if turn then
        if turn.SetDegrees then turn:SetDegrees(-360) end
        turn:SetDuration(6)
    end
    frame.breathe, frame.spin = breathe, spin
    return frame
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
    frame.soft:SetVertexColor(r, g, b)
    frame.burst:SetVertexColor(r, g, b)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", plate, "BOTTOM", 0, kind == "bobber" and BOBBER_OFFSET or NODE_OFFSET)
    -- The one in reach: bigger.
    local picked = UnitIsUnit and UnitIsUnit(unit, "softinteract")
    local near = ns.IsUsable(picked) and picked == true
    frame:SetScale(near and 1.5 or 1)
    frame:Show()
    frame.breathe:Play()
    frame.spin:Play()
    return near
end

local function HideGlow(plate)
    local frame = plate and glows[plate]
    if not frame then return end
    frame.breathe:Stop()
    frame.spin:Stop()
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
    if ShowGlow(plate, unit, kind) and kind ~= "bobber" then Reached(unit, kind) end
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
