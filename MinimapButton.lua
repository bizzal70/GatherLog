local _, ns = ...

local button = CreateFrame("Button", "GatherLogMinimapButton", Minimap)
button:SetSize(31, 31)
button:SetFrameStrata("MEDIUM")
button:SetFrameLevel(8)
button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:RegisterForDrag("LeftButton")
button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local background = button:CreateTexture(nil, "BACKGROUND")
background:SetSize(24, 24)
background:SetPoint("CENTER")
background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

local icon = button:CreateTexture(nil, "ARTWORK")
icon:SetSize(18, 18)
icon:SetPoint("CENTER")
icon:SetTexture("Interface\\Icons\\Trade_Mining")
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

local border = button:CreateTexture(nil, "OVERLAY")
border:SetSize(50, 50)
border:SetPoint("TOPLEFT")
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

local function UpdatePosition()
    local angle = ns.db.minimapAngle
    local radius = Minimap:GetWidth() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- Dragging slides the button around the rim of the minimap.
local function FollowCursor(self)
    -- Stop as soon as the mouse button is up, even if the game never sent
    -- OnDragStop (it can go missing when two buttons overlap); otherwise the
    -- button would keep following the cursor and drag along with another.
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        self:SetScript("OnUpdate", nil)
        return
    end
    local centerX, centerY = Minimap:GetCenter()
    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    ns.db.minimapAngle = math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)
    UpdatePosition()
end

button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", FollowCursor) end)
button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
button:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)

button:SetScript("OnClick", function(_, mouseButton)
    GameTooltip:Hide()   -- it would stay up over the window
    if mouseButton == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() then
        ns.StopRoute()
        ns.RefreshPins()
        ns.Print("Route stopped.")
    elseif mouseButton == "RightButton" then
        ns.TogglePins()
    else
        ns.ToggleWindow()
    end
end)

-- The icon greys out while the pins are hidden, as a reminder.
local function ShowPinsState(hidden)
    icon:SetDesaturated(hidden)
end
ns.OnPinsToggled(ShowPinsState)

button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("GatherLog")
    GameTooltip:AddLine("Left-click: open GatherLog", 1, 1, 1)
    GameTooltip:AddLine(ns.db.hidePins and "Right-click: show the pins again" or "Right-click: hide all pins", 1, 1, 1)
    GameTooltip:AddLine("Shift-right-click: stop the current route", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)

ns.onLogin[#ns.onLogin + 1] = UpdatePosition
ns.onLogin[#ns.onLogin + 1] = function() ShowPinsState(ns.db.hidePins) end
