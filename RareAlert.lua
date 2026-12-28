local addonName, ns = ...

-- The rare alert: when a living rare creature turns up (its marker on the
-- minimap, its nameplate, or you mouse over or target it), a banner at the
-- top of the screen names it, says how far and which way when the game
-- gives its position, and what GatherLog knows from before (when it was
-- last seen and how often it was killed), with a sound. Clicking the
-- banner puts a map pin on the rare; so do a key binding and /glog pin,
-- for a controller, where there's no pointer to click with. Each rare is
-- announced once every few minutes, not on every sighting.

local REPEAT_SECONDS = 5 * 60
local SHOW_SECONDS = 10
local ALERT_SOUND = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959
local DIRECTIONS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }

local announced = {}       -- name -> time it was last announced
local banner
local pinTarget            -- { mapID, x, y } for a click on the banner
local lastRare             -- { name, at, where = pinTarget }: for /glog pin and its key
local PIN_MINUTES = 10     -- after this, the rare has likely moved or died

-- What GatherLog knew about this rare before now: the record nearest the
-- player with that name on this map, if any.
function ns.RareHistory(name, mapID)
    local best
    for _, node in ipairs(ns.db.nodes[mapID] or {}) do
        if node.kind == "rare" and node.names and node.names[name] then
            if not best or (node.lastSeen or node.last or 0) > (best.lastSeen or best.last or 0) then best = node end
        end
    end
    return best
end

local function Ago(seconds)
    if seconds < 3600 then return "less than an hour ago" end
    if seconds < 86400 then
        local hours = math.floor(seconds / 3600)
        return hours == 1 and "an hour ago" or (hours .. " hours ago")
    end
    local days = math.floor(seconds / 86400)
    return days == 1 and "yesterday" or (days .. " days ago")
end

-- "120 yards north-east", from the player to a point on the map.
function ns.WayTo(mapID, x, y)
    local here, px, py = ns.GetPlayerPosition()
    if here ~= mapID or not px then return nil end
    local width, height = ns.GetMapSize(mapID)
    if not width then return nil end
    local east, north = (x - px) * width, (py - y) * height
    local yards = math.floor(math.sqrt(east * east + north * north) + 0.5)
    if yards < 15 then return "right here" end
    -- 0 is north, turning clockwise through east.
    local angle = math.atan2(east, north)
    local index = math.floor((angle / (2 * math.pi) * 8) + 0.5) % 8 + 1
    return ("%d yards %s"):format(yards, DIRECTIONS[index])
end

-- The banner's three lines, for a rare seen now.
function ns.RareAlertLines(name, mapID, x, y, level, elite)
    local first = "Rare: " .. name
    local details = {}
    if level then details[#details + 1] = "level " .. level end
    if elite then details[#details + 1] = "elite" end
    if #details > 0 then first = first .. " (" .. table.concat(details, ", ") .. ")" end
    local second = x and ns.WayTo(mapID, x, y) or "nearby"
    local node = ns.RareHistory(name, mapID)
    local third
    if not node then
        third = "The first time GatherLog has seen it."
    else
        local parts = {}
        local last = node.lastSeen or node.last
        if last and last > 0 then parts[#parts + 1] = "last seen " .. Ago(time() - last) end
        local kills = node.count or 0
        if kills > 0 then parts[#parts + 1] = kills == 1 and "killed once" or ("killed " .. kills .. " times") end
        local text = table.concat(parts, ", ")
        third = text ~= "" and (text:sub(1, 1):upper() .. text:sub(2) .. ".") or "Seen here before."
    end
    return first, second, third
end

local function CreateBanner()
    banner = CreateFrame("Button", "GatherLogRareBanner", UIParent)
    banner:SetSize(420, 64)
    banner:SetPoint("TOP", UIParent, "TOP", 0, -150)
    banner:SetFrameStrata("HIGH")
    banner:Hide()
    local bg = banner:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.10, 0.03, 0.07, 0.85)
    local edge = banner:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(4)
    edge:SetColorTexture(1, 0.35, 0.65, 1)
    banner.first = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    banner.first:SetPoint("TOP", 0, -8)
    banner.first:SetTextColor(1, 0.45, 0.72)
    banner.second = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    banner.second:SetPoint("TOP", banner.first, "BOTTOM", 0, -3)
    banner.third = banner:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    banner.third:SetPoint("TOP", banner.second, "BOTTOM", 0, -3)
    -- With a controller: how to pin it without a pointer.
    banner.hint = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    banner.hint:SetPoint("TOP", banner.third, "BOTTOM", 0, -3)
    banner.hint:SetTextColor(1, 0.82, 0)
    banner:RegisterForClicks("AnyUp")
    banner:SetScript("OnClick", function(self)
        ns.PinRare()
        self:Hide()
    end)
    banner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(pinTarget and "Click: a map pin on the rare" or "Click: close", 1, 1, 1)
        GameTooltip:Show()
    end)
    banner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A map pin on the rare (left alone while a route has the pin).
function ns.PinRare()
    if not pinTarget or (ns.GetRoute and ns.GetRoute()) then return false end
    if not (UiMapPoint and C_Map and C_Map.SetUserWaypoint) then return false end
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(pinTarget[1], pinTarget[2], pinTarget[3]))
    if ok and ns.TomTomPoint then ns.TomTomPoint(pinTarget[1], pinTarget[2], pinTarget[3], "Rare") end
    if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
    end
    return ok
end

-- Whether a controller is what's being used (the gamepad UI is on).
local function UsingController()
    local pad = ns.DPad
    return pad and pad.PadUI and pad.PadUI() and true or false
end

-- The banner's controller line: which key pins the rare, or how to get one.
function ns.RarePinHint()
    if not pinTarget or not UsingController() then return nil end
    local use = ns.UseKey and ns.UseKey()
    local key = GetBindingKey and GetBindingKey("GATHERLOG_PINRARE")
    if use and not (ns.GetRoute and ns.GetRoute()) then return ("Press %s to pin it on the map"):format(use) end
    if key then
        local name = GetBindingText and GetBindingText(key, "KEY_") or key
        return ("Press %s to pin it on the map"):format(name)
    end
    return 'To pin it, set a button: Key Bindings, "Use GatherLog with a controller"'
end

-- /glog pin and its key: a map pin on the last rare, with a word in chat
-- either way.
function ns.PinLastRare()
    local print = ns.Print or print
    if not lastRare or time() - lastRare.at > PIN_MINUTES * 60 then
        print("No rare to pin: none has turned up in the last " .. PIN_MINUTES .. " minutes.")
        return false
    end
    if not lastRare.where then
        print(("The game didn't say exactly where %s is, so there's no spot to pin."):format(lastRare.name))
        return false
    end
    if ns.GetRoute and ns.GetRoute() then
        print("A route is using the map pin. Type /glog stop first, then /glog pin.")
        return false
    end
    local saved = pinTarget
    pinTarget = lastRare.where
    local ok = ns.PinRare()
    pinTarget = saved
    if ok then
        if banner then banner:Hide() end
        print(("Map pin on %s."):format(lastRare.name))
    else
        print("The game wouldn't place a map pin here.")
    end
    return ok
end

-- The one controller button (Navigator.lua): pins the rare while its banner
-- is up. A route needs the map pin itself, so then it isn't offered.
function ns.PinShownRare()
    if not (banner and banner:IsShown() and pinTarget) or (ns.GetRoute and ns.GetRoute()) then return false end
    return ns.PinLastRare()
end

-- For the key binding (Bindings.xml).
function GatherLog_PinRare() ns.PinLastRare() end
BINDING_NAME_GATHERLOG_PINRARE = "Pin the last rare on the map"

-- Called by Kinds\Rares.lua before the sighting is recorded. x and y are
-- given when the game said exactly where the rare is.
function ns.RareSpotted(name, mapID, x, y, level, elite)
    if not (ns.db and ns.db.rareAlert) or not name or not mapID then return false end
    local now = time()
    if announced[name] and now - announced[name] < REPEAT_SECONDS then return false end
    announced[name] = now
    if not banner then CreateBanner() end
    local first, second, third = ns.RareAlertLines(name, mapID, x, y, level, elite)
    banner.first:SetText(first)
    banner.second:SetText(second)
    banner.third:SetText(third)
    pinTarget = x and { mapID, x, y } or nil
    lastRare = { name = name, at = now, where = pinTarget }
    local hint = ns.RarePinHint()
    banner.hint:SetText(hint or "")
    banner.hint:SetShown(hint ~= nil)
    banner:SetHeight(hint and 80 or 64)
    banner.shownAt = now
    banner:Show()
    if ns.db.rareSound and PlaySound then pcall(PlaySound, ALERT_SOUND, "Master") end
    if C_Timer and C_Timer.After then
        C_Timer.After(SHOW_SECONDS, function()
            if banner.shownAt == now then banner:Hide() end
        end)
    end
    return true
end

function ns.RareBanner() return banner end
