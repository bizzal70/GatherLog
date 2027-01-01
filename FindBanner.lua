local addonName, ns = ...

-- Everyday finds ("New node: Copper Vein in Elwynn Forest", "Peacebloom,
-- visit 3") in a small banner near the top of the screen instead of in
-- chat. A new find replaces the one showing; each fades after a few
-- seconds. Drag it to move it (it remembers where). Chosen in the options
-- ("Show finds in a banner, not in chat") or with /glog banner.

local SHOW_SECONDS = 4
local FADE_SECONDS = 1

local banner

local function CreateBanner()
    banner = CreateFrame("Frame", "GatherLogFindBanner", UIParent)
    banner:SetSize(360, 26)
    banner:SetFrameStrata("MEDIUM")
    banner:SetClampedToScreen(true)
    banner:SetMovable(true)
    banner:EnableMouse(true)
    banner:RegisterForDrag("LeftButton")
    banner:SetScript("OnDragStart", function(self) self:StartMoving() end)
    banner:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.SavePosition(self, "findBannerPosition")
    end)
    ns.RestorePosition(banner, "findBannerPosition", "TOP", 0, -220)
    banner:Hide()
    local bg = banner:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.06, 0.7)
    local edge = banner:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(3)
    edge:SetColorTexture(0.85, 0.63, 0.40, 1)
    banner.text = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    banner.text:SetPoint("LEFT", 10, 0)
    banner.text:SetPoint("RIGHT", -8, 0)
    banner.text:SetJustifyH("LEFT")
    banner.text:SetWordWrap(false)
    banner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("GatherLog", 0.85, 0.63, 0.40)
        GameTooltip:AddLine("Drag to move. /glog banner puts finds back in chat.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
        self.hovered = true
    end)
    banner:SetScript("OnLeave", function(self) GameTooltip:Hide(); self.hovered = nil end)
    -- Fades out after a while, unless the mouse is on it.
    banner:SetScript("OnUpdate", function(self, elapsed)
        self.age = (self.age or 0) + elapsed
        if self.hovered then self.age = 0; self:SetAlpha(1); return end
        if self.age > SHOW_SECONDS + FADE_SECONDS then
            self:Hide()
        elseif self.age > SHOW_SECONDS then
            self:SetAlpha(1 - (self.age - SHOW_SECONDS) / FADE_SECONDS)
        end
    end)
    ns.OnPositionsReset(function()
        if banner then ns.RestorePosition(banner, "findBannerPosition", "TOP", 0, -220) end
    end)
end

-- A frame's edges on the screen: left, right, bottom, top.
local function Edges(frame)
    local ok, left, right, bottom, top = pcall(function()
        local scale = frame:GetEffectiveScale()
        return frame:GetLeft() * scale, frame:GetRight() * scale, frame:GetBottom() * scale, frame:GetTop() * scale
    end)
    if ok then return left, right, bottom, top end
end

-- In its own place, or right under AltGlance's craft plan card while that
-- card would cover it (above the card when there's no room under it). The
-- place the player chose stays saved.
local function Place()
    ns.RestorePosition(banner, "findBannerPosition", "TOP", 0, -220)
    local card = _G.AltGlancePlanCard
    if type(card) ~= "table" or not card.IsVisible or not card:IsVisible() then return end
    local left, right, bottom, top = Edges(banner)
    local cardLeft, cardRight, cardBottom, cardTop = Edges(card)
    if not left or not cardLeft then return end
    if left >= cardRight or right <= cardLeft or bottom >= cardTop or top <= cardBottom then return end
    banner:ClearAllPoints()
    if cardBottom - (top - bottom) - 12 > 0 then
        banner:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -6)
    else
        banner:SetPoint("BOTTOMLEFT", card, "TOPLEFT", 0, 6)
    end
end

-- Shows one find; a newer one takes its place.
function ns.ShowFind(msg)
    if not banner then CreateBanner() end
    -- Wide enough for the words (a long zone or node name), within reason.
    banner:SetWidth(600)
    banner.text:SetText(msg)
    local ok, width = pcall(banner.text.GetStringWidth, banner.text)
    if not ok or type(width) ~= "number" then width = 0 end
    banner:SetWidth(math.max(360, math.min(600, math.ceil(width) + 22)))
    banner.age = 0
    banner:SetAlpha(1)
    -- Not while the mouse is on it: it may be being dragged.
    if not banner.hovered then Place() end
    banner:Show()
end

function ns.FindBanner() return banner end
