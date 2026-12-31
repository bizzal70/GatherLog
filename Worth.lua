local _, ns = ...

-- The node in reach, in words: its name, and what one of what it gives is
-- worth ("Copper Ore  96c each"), above the node while you're close enough
-- to gather it. Nothing to press.
--
-- What a node gives is learned from the player's own loot: a vein's name
-- doesn't say which item comes out, and Forever has nodes of its own
-- ("Wilted Peacebloom"). A herb named exactly like its item is known at once.
--
-- The price is the auction house's when one of the addons that keep prices
-- has a recent one (AuctionMate, JunkMate or Auctionator), else what a
-- vendor pays, and then it says so.

local LOOT_SECONDS = 4      -- how long after the gathering cast its loot counts
local FRESH_DAYS = 30       -- an auction price older than this is left out
local KEEP_SECONDS = 10     -- the same node's words are worked out again after this
local ABOVE = 20            -- over the game's own icon on the plate

---------------------------------------------------------------------------
-- What a node gives
---------------------------------------------------------------------------

local gathered   -- { name =, time = }: a node just gathered, its loot not seen yet

function ns.NoteGather(name, kind)
    gathered = (kind == "ore" or kind == "herb" or kind == "skin") and { name = name, kind = kind, time = GetTime() } or nil
end

local function Loot()
    local node = gathered
    if not node then return end
    if GetTime() - node.time > LOOT_SECONDS then gathered = nil return end
    if not (GetNumLootItems and GetLootSlotLink) then return end
    local count = GetNumLootItems()
    if not ns.IsUsable(count) or count == 0 then return end
    local found = {}
    for slot = 1, count do
        -- Only what came out of a node, not a creature looted right after
        -- (for a skin, only what came off a creature).
        local source = GetLootSourceInfo and GetLootSourceInfo(slot)
        local ours = not (ns.IsUsable(source) and type(source) == "string") or source:find(node.kind == "skin" and "^Creature" or "^GameObject") ~= nil
        if ours and node.kind == "skin" and ns.IsUsable(source) and ns.SkinBodyDone then ns.SkinBodyDone(source) end
        local link = ours and GetLootSlotLink(slot)
        local id = ns.IsUsable(link) and type(link) == "string" and tonumber(link:match("item:(%d+)"))
        if id then
            local _, _, quantity = GetLootSlotInfo(slot)
            quantity = ns.IsUsable(quantity) and tonumber(quantity) or 1
            found[id] = (found[id] or 0) + quantity
        end
    end
    if not next(found) then return end
    gathered = nil          -- the game tells of the same loot twice
    ns.db.yields = ns.db.yields or {}
    local yield = ns.db.yields[node.name] or {}
    ns.db.yields[node.name] = yield
    for id, quantity in pairs(found) do
        local item = yield[id] or { times = 0, total = 0 }
        yield[id] = item
        item.times, item.total = item.times + 1, item.total + quantity
    end
end

local function ItemName(id)
    if not (C_Item and C_Item.GetItemNameByID) then return end
    local ok, name = pcall(C_Item.GetItemNameByID, id)
    if ok and ns.IsUsable(name) and type(name) == "string" and name ~= "" then return name end
end

local function SharesWord(node, item)
    for word in (item or ""):lower():gmatch("[^%s]+") do
        if #word > 2 and (" " .. node:lower() .. " "):find(" " .. word .. " ", 1, true) then return true end
    end
    return false
end

-- The main thing a node of that name gives: what it gave most often. A
-- stone or a second herb that has come along just as often loses to the one
-- that shares a word with the node ("Copper Ore" of "Copper Vein").
-- Nil when nothing is known yet.
function ns.NodeItem(name, kind)
    local best, bestTimes, bestShares, bestTotal
    for id, item in pairs(ns.db.yields and ns.db.yields[name] or {}) do
        local shares = SharesWord(name, ItemName(id)) and 1 or 0
        if not best or item.times > bestTimes
            or item.times == bestTimes and (shares > bestShares or shares == bestShares and item.total > bestTotal) then
            best, bestTimes, bestShares, bestTotal = id, item.times, shares, item.total
        end
    end
    if best then return best end
    for _, id in ipairs(kind == "herb" and ns.KINDS.herb.nameItemIDs or {}) do
        if ItemName(id) == name then return id end
    end
end

---------------------------------------------------------------------------
-- What it is worth
---------------------------------------------------------------------------

local function Price(value)
    return ns.IsUsable(value) and type(value) == "number" and value > 0 and value or nil
end

-- Copper for one, and whether that is only a vendor's price.
function ns.ItemWorth(id)
    for _, ask in ipairs({ "AuctionMate_PriceOf", "JunkMate_AuctionPrice" }) do
        if type(_G[ask]) == "function" then
            local ok, each = pcall(_G[ask], id)
            each = ok and Price(each)
            if each then return each, false end
        end
    end
    local api = type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1
    if api and api.GetAuctionPriceByItemID then
        local ok, each = pcall(api.GetAuctionPriceByItemID, "GatherLog", id)
        local okAge, days
        if api.GetAuctionAgeByItemID then okAge, days = pcall(api.GetAuctionAgeByItemID, "GatherLog", id) end
        local old = okAge and type(days) == "number" and days > FRESH_DAYS
        each = ok and not old and Price(each)
        if each then return each, false end
    end
    if C_Item and C_Item.GetItemInfo then
        local ok, each = pcall(function() return (select(11, C_Item.GetItemInfo(id))) end)
        each = ok and Price(each)
        if each then return each, true end
    end
end

function ns.Coins(copper)
    copper = math.floor(copper + 0.5)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if gold == 0 and rest > 0 then parts[#parts + 1] = rest .. "c" end
    return table.concat(parts, " ")
end

-- The line under the name, or nil when there is nothing to say.
function ns.NodeWorthText(name, kind)
    local info = ns.KINDS[kind]
    if info and info.skill then
        local can, need = ns.CanGather(name, kind)
        if can == "no" then
            return need and ("Needs %s %d"):format(info.skill.name, need) or ("Your %s is too low"):format(info.skill.name), true
        end
    end
    local id = ns.NodeItem(name, kind)
    local item = id and ItemName(id)
    if not item then return end
    local each, vendor = ns.ItemWorth(id)
    if not each then return item ~= name and item or nil end
    -- Named like its item: the name isn't said twice.
    local start = item == name and "" or item .. "  "
    return start .. (vendor and ("a vendor pays " .. ns.Coins(each)) or (ns.Coins(each) .. " each"))
end

---------------------------------------------------------------------------
-- On the node
---------------------------------------------------------------------------

local label

-- Made without a parent, as the glow is (Glow.lua says why).
local function NewLabel()
    local frame = CreateFrame("Frame")
    frame:Hide()
    frame:SetSize(10, 10)
    frame:EnableMouse(false)
    local function Line(font, size)
        local text = frame:CreateFontString(nil, "OVERLAY", font)
        local file, height = text:GetFont()
        if file and type(height) == "number" then text:SetFont(file, math.max(size, height), "OUTLINE") end
        text:SetJustifyH("CENTER")
        return text
    end
    frame.worth = Line("GameFontHighlight", 14)
    frame.worth:SetPoint("BOTTOM", frame, "BOTTOM", 0, 0)
    frame.name = Line("GameFontNormal", 15)
    return frame
end

-- The game names some objects on their plates itself: not a second time.
local function GameNamesIt(plate)
    local text = plate.UnitFrame and plate.UnitFrame.name
    if not (text and text.IsShown) then return false end
    local ok, shown = pcall(text.IsShown, text)
    return ok and ns.IsUsable(shown) and shown == true
end

function ns.ShowNodeLabel(plate, name, kind)
    if ns.db.nodeLabel == false then return ns.HideNodeLabel() end
    label = label or NewLabel()
    local now, named = GetTime(), GameNamesIt(plate)
    if label.plate == plate and label.node == name and label.named == named and now - label.at < KEEP_SECONDS then return end
    if label.plate ~= plate then
        label:SetParent(plate)
        label:SetFrameStrata("BACKGROUND")
        label:SetFrameLevel((plate:GetFrameLevel() or 1) + 10)     -- over a tall beam
        label:ClearAllPoints()
        label:SetPoint("BOTTOM", plate, "TOP", 0, ABOVE)
    end
    label.plate, label.node, label.named, label.at = plate, name, named, now
    local worth, cannot = ns.NodeWorthText(name, kind)
    label.worth:SetText(worth or "")
    label.worth:SetTextColor(1, cannot and 0.45 or 1, cannot and 0.35 or 1)
    label.name:SetText(named and "" or name)
    label.name:ClearAllPoints()
    if worth then label.name:SetPoint("BOTTOM", label.worth, "TOP", 0, 2) else label.name:SetPoint("BOTTOM", label, "BOTTOM", 0, 0) end
    label:Show()
end

-- Off this plate, or off whichever it is on.
function ns.HideNodeLabel(plate)
    if not label or not label.plate or (plate and label.plate ~= plate) then return end
    label:Hide()
    label:ClearAllPoints()
    label:SetParent(nil)
    label.plate, label.node = nil, nil
end

-- For the tests.
function ns.NodeLabel() return label end
ns.NodeLoot = Loot

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function() ns.Try("what a node gives", Loot) end)
pcall(frame.RegisterEvent, frame, "LOOT_READY")
pcall(frame.RegisterEvent, frame, "LOOT_OPENED")
