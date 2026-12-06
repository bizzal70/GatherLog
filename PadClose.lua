local _, ns = ...

-- The controller's B button (PAD2) closes this addon's windows, as Escape
-- and their X do: while a window is shown, B is bound to closing it, and it
-- gets its usual job back once the window hides. When a fight starts B is
-- handed back at once, and borrowed again once the fight is over. The same
-- happens while the loot window is open, which uses A, X and B itself.
-- Only B is ever borrowed: never A, X or Y.

local padWindows = {}
local padFrame = CreateFrame("Frame")

local inFight = false
local lootOpen = false
local function PadApply(window)
    if not (SetOverrideBinding and ClearOverrideBindings) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    ClearOverrideBindings(window)
    if window:IsShown() and not inFight and not lootOpen then
        SetOverrideBinding(window, true, "PAD2", "CLICK " .. window.padCloseName .. ":LeftButton")
    end
end

padFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" or event == "LOOT_OPENED" then
        -- A fight is starting: B goes back to its usual job now, the last
        -- moment the game allows a change, even with a window still open.
        -- Likewise while the loot window is open, so B closes that.
        if event == "LOOT_OPENED" then lootOpen = true else inFight = true end
        -- Looting mid-fight: B was already handed back when the fight
        -- started, and the game refuses binding changes now ("Interface
        -- action failed").
        if event == "LOOT_OPENED" and InCombatLockdown and InCombatLockdown() then return end
        for _, window in ipairs(padWindows) do
            if ClearOverrideBindings then pcall(ClearOverrideBindings, window) end
        end
    else
        if event == "LOOT_CLOSED" then lootOpen = false else inFight = false end
        for _, window in ipairs(padWindows) do ns.Try("PadApply", PadApply, window) end
    end
end)
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "LOOT_OPENED", "LOOT_CLOSED" }) do
    pcall(padFrame.RegisterEvent, padFrame, event)
end

-- window: the frame; name: its global name.
function ns.CloseWithPadB(window, name)
    if not window or type(name) ~= "string" or window.padCloseName then return end
    -- An invisible button for the binding to press: never placed on screen,
    -- and not clickable with the mouse.
    window.padCloseName = name .. "PadClose"
    local close = CreateFrame("Button", window.padCloseName, UIParent)
    close:EnableMouse(false)
    close:SetScript("OnClick", function() window:Hide() end)
    window.padClose = close
    padWindows[#padWindows + 1] = window
    window:HookScript("OnShow", function(self) ns.Try("PadApply", PadApply, self) end)
    window:HookScript("OnHide", function(self) ns.Try("PadApply", PadApply, self) end)
    -- The controller's cursor goes into the window too (DPad.lua).
    if ns.DPad then ns.DPad.Window(window) end
end
