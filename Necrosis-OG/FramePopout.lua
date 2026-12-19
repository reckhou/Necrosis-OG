-- Necrosis OG: a Warlock add-on for World of Warcraft: Forever.
-- Copyright (C) 2026 reckhou
-- A remake of Necrosis LdC (Infernal, Lomig and Nyx).
-- Original sphere skins by Eliah. Includes high-resolution artwork from
-- Necrosis Classic, with thanks to kricklen, and to urnati for the artwork
-- update in 7.2.
--
-- This program is free software. You can redistribute it and modify it
-- under the terms of the GNU General Public License as published by the
-- Free Software Foundation, either version 2 of the License or any later version.
--
-- This program is distributed in the hope that it will be useful, but WITHOUT ANY
-- WARRANTY, including the implied warranties of MERCHANTABILITY and FITNESS FOR
-- A PARTICULAR PURPOSE. See the GNU General Public License for details.
--
-- You should have received a copy of the GNU General Public License with this
-- program. If you did not, see <https://www.gnu.org/licenses/>.
--
-- SPDX-License-Identifier: GPL-2.0-or-later

-- popout window, size and look of one frame
local _, ns = ...
local Core, Text = ns.Core, ns.Text
local InCombat = ns.Game.InCombat

local Popout = {}
ns.FramePopout = Popout

local PADDING, TITLE_HEIGHT = 14, 24
local BODY_TOP = PADDING + TITLE_HEIGHT

local WIDTH = 236
local LEVEL = 100
local SLIDER_ROW, DROPDOWN_ROW, CHECK_ROW, BUTTON_ROW, HEADING_ROW = 46, 46, 28, 28, 26
local FOOTER_GAP, FOOTER_HEIGHT, FOOTER_BUTTON_GAP = 6, 20, 4
local FOOTER_ROWS_HEIGHT = FOOTER_HEIGHT * 2 + FOOTER_BUTTON_GAP
local GAP = 12
local NAME = "NecrosisOGFramePopout"
local EDIT_FRAMES = "NecrosisOGUnlockFrame"

local defs = {}
local pages = {}
local window, current, currentTab
local switching, closingForLock, hidingForCombat = false, false, false

-- each frame add its own page here
function Popout.Register(key, def)
    defs[key] = def
end

function Popout.Title(key)
    local def = defs[key]
    if not def then return nil end
    local titleKey = type(def.title) == "function" and def.title() or def.title
    return titleKey and Text[titleKey] or nil
end

function Popout.IsRegistered(key) return defs[key] ~= nil end

local Rows = {}
Rows.__index = Rows

function Rows:Add(height, shown)
    local row = CreateFrame("Frame", nil, self.body)
    row:SetSize(WIDTH, height)
    self.list[#self.list + 1] = { frame = row, height = height, shown = shown }
    return row
end

function Rows:Layout()
    local y = 0
    for _, item in ipairs(self.list) do
        local on = item.shown == nil or item.shown() == true
        item.frame:SetShown(on)
        if on then
            item.frame:ClearAllPoints()
            item.frame:SetPoint("TOPLEFT", self.body, "TOPLEFT", 0, -y)
            y = y + item.height
        end
    end
    self.body:SetSize(WIDTH, math.max(1, y))
    return y
end

function Rows:Heading(text)
    local row = self:Add(HEADING_ROW)
    return ns.SettingsWindow.Heading(row, text, -6, WIDTH)
end

function Rows:Slider(text, low, high, step, get, set, kind, opts, shown)
    local row = self:Add(SLIDER_ROW, shown)
    local options = { width = WIDTH }
    for name, value in pairs(opts or {}) do options[name] = value end
    return ns.SettingsWindow.Slider(row, 0, -16, text, low, high, step, get, set, kind, options)
end

function Rows:Check(text, get, set, shown)
    local row = self:Add(CHECK_ROW, shown)
    return ns.SettingsWindow.Check(row, -2, 0, text, get, set, WIDTH - 28)
end

function Rows:Dropdown(text, choices, get, set, shown)
    local row = self:Add(DROPDOWN_ROW, shown)
    return ns.SettingsWindow.Dropdown(row, 0, 0, text, choices, get, set, WIDTH)
end

function Rows:Button(text, onClick, enabled, shown)
    local row = self:Add(BUTTON_ROW, shown)
    return ns.SettingsWindow.PushButton(row, 0, 0, text, onClick, WIDTH, enabled)
end

local function Fit()
    local page = current and pages[current]
    if not page then return end
    local height = page.rows:Layout()
    window:SetSize(WIDTH + PADDING * 2, BODY_TOP + height + FOOTER_GAP * 2 + 1 + FOOTER_ROWS_HEIGHT + PADDING)
end

local function Refresh()
    if not window then return end
    window.reset:SetEnabled(not InCombat())
end

local heldEditFrames = false

local function HoldEditFrames()
    if type(UISpecialFrames) ~= "table" then return end
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == EDIT_FRAMES then
            table.remove(UISpecialFrames, i)
            heldEditFrames = true
        end
    end
end

local function ReturnEditFrames()
    if not heldEditFrames or (window and window:IsShown()) then return end
    heldEditFrames = false
    table.insert(UISpecialFrames, EDIT_FRAMES)
end

local function UpdateHeading()
    if not (window and current) then return end
    local hasInfo = defs[current] and defs[current].info ~= nil
    window.heading:ClearAllPoints()
    window.heading:SetPoint("TOP", window, "TOP", hasInfo and -9 or 0, -PADDING)
    window.heading:SetText(Core.Gradient(Popout.Title(current), Core.GRADIENT_TITLE))
    ns.SettingsWindow.FitText(window.heading, WIDTH - (hasInfo and 58 or 40))
end

local function Create()
    window = CreateFrame("Frame", NAME, UIParent, "BackdropTemplate")
    ns.SettingsWindow.TrackScale(window)
    window:SetFrameStrata("FULLSCREEN_DIALOG")
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    if window.SetBackdrop then window:SetBackdrop(ns.UnlockPanel.BACKDROP) end
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    if ns.WindowStack then ns.WindowStack.Register(window, "window") end
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)

    window.heading = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    window.heading:SetPoint("TOP", window, "TOP", 0, -PADDING)
    window.heading:SetJustifyH("CENTER")

    local divider = window:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", window, "TOPLEFT", PADDING, -(PADDING + TITLE_HEIGHT - 4))
    divider:SetPoint("TOPRIGHT", window, "TOPRIGHT", -PADDING, -(PADDING + TITLE_HEIGHT - 4))
    divider:SetSize(1, 1)
    divider:SetColorTexture(0.78, 0.65, 0.35, 0.45)

    local close = CreateFrame("Button", NAME .. "Close", window, "UIPanelCloseButton")
    if close.SetFixedFrameLevel then close:SetFixedFrameLevel(false) end
    close:SetSize(26, 26)
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -5, -5)
    close:SetScript("OnClick", function() window:Hide() end)
    ns.Sounds.Button(close)
    window.close = close

    local footerRule = window:CreateTexture(nil, "ARTWORK")
    footerRule:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", PADDING, PADDING + FOOTER_ROWS_HEIGHT + FOOTER_GAP)
    footerRule:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -PADDING, PADDING + FOOTER_ROWS_HEIGHT + FOOTER_GAP)
    footerRule:SetSize(1, 1)
    footerRule:SetColorTexture(1, 1, 1, 0.16)

    local more = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    more:SetSize(WIDTH, FOOTER_HEIGHT)
    more:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", PADDING, PADDING + FOOTER_HEIGHT + FOOTER_BUTTON_GAP)
    more:SetText(Text.POPOUT_MORE_SETTINGS)
    ns.SettingsWindow.FitButton(more)
    more:SetScript("OnClick", function()
        local targetTab = currentTab or (current and Core.FRAME_TAB and Core.FRAME_TAB[current])
        if targetTab and ns.SettingsWindow and ns.SettingsWindow.OpenTab then
            ns.SettingsWindow.OpenTab(targetTab)
        end
    end)
    ns.Sounds.Button(more)
    window.more = more

    local reset = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    reset:SetSize(WIDTH, FOOTER_HEIGHT)
    reset:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", PADDING, PADDING)
    reset:SetText(Text.SET_RESET_POSITION)
    ns.SettingsWindow.FitButton(reset)
    reset:SetScript("OnClick", function()
        local def = current and defs[current]
        if def and not InCombat() then
            def.reset()
            ns.SettingsWindow.RefreshControls()
        end
    end)
    ns.Sounds.Button(reset)
    window.reset = reset

    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, NAME) end
    window:Hide()
    window:HookScript("OnShow", HoldEditFrames)
    window:SetScript("OnHide", function()
        if C_Timer and C_Timer.After then C_Timer.After(0, ReturnEditFrames) else ReturnEditFrames() end
        local closedTab = currentTab or (current and Core.FRAME_TAB and Core.FRAME_TAB[current])
        local silentLock = closingForLock
        closingForLock = false
        if not switching and not hidingForCombat and not silentLock and closedTab and ns.SettingsWindow then
            local settingsFrame = ns.SettingsWindow.Frame and ns.SettingsWindow.Frame()
            local openTab = ns.SettingsWindow.CurrentTabKey and ns.SettingsWindow.CurrentTabKey()
            if settingsFrame and settingsFrame:IsShown() and openTab == closedTab and ns.SettingsWindow.Close then
                ns.SettingsWindow.Close()
            end
        end
        if not switching and ns.SettingsWindow and ns.SettingsWindow.SyncPreview then
            ns.SettingsWindow.SyncPreview()
        end
    end)
    ns.Sounds.Window(window)
    window:RegisterEvent("PLAYER_REGEN_DISABLED")
    window:RegisterEvent("PLAYER_REGEN_ENABLED")
    window:SetScript("OnEvent", function(_, event)
        reset:SetEnabled(event == "PLAYER_REGEN_ENABLED")
        if event == "PLAYER_REGEN_DISABLED" and window:IsShown() then
            hidingForCombat = true
            ns.Sounds.Hush(window)
            window:Hide()
            hidingForCombat = false
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(0, ns.SettingsWindow.RefreshControls)
        else
            ns.SettingsWindow.RefreshControls()
        end
    end)

    ns.SettingsWindow.Watch(function()
        Refresh()
        if window:IsShown() then
            UpdateHeading()
            Fit()
        end
    end)
end

local function Page(key)
    local page = pages[key]
    if page then return page end
    local def = defs[key]
    local body = CreateFrame("Frame", nil, window)
    body:SetPoint("TOPLEFT", window, "TOPLEFT", PADDING, -BODY_TOP)
    page = { body = body, rows = setmetatable({ body = body, list = {} }, Rows) }
    def.build(page.rows)
    if def.info then
        page.info = ns.SettingsWindow.InfoIcon(window, window.heading, function() return Popout.Title(key) end, def.info)
    end
    pages[key] = page
    return page
end

-- put it beside the frame which side have room
local function Place(def, anchor)
    if type(anchor) == "function" then anchor = anchor() end
    local margin = def.margin and def.margin() or 0
    local edges = anchor and anchor:IsVisible() and ns.Align.Edges(anchor) or nil
    if not edges then
        local panel = ns.UnlockPanel.Frame()
        edges = panel and panel:IsShown() and ns.Align.Edges(panel) or nil
        margin = 0
    end
    window:ClearAllPoints()
    if not edges then
        window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        return
    end
    local scale = window:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local left, top = Core.PopoutPlace(edges, window:GetWidth() * scale, window:GetHeight() * scale,
        UIParent:GetWidth(), UIParent:GetHeight(), GAP + margin)
    window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale)
end

-- show the page of one frame
function Popout.Open(key, anchor, tab)
    local def = defs[key]
    if not def or not ns.placing then return false end
    if not window then Create() end
    local page = Page(key)
    for other, each in pairs(pages) do
        each.body:SetShown(other == key)
        if each.info then each.info:SetShown(other == key) end
    end
    switching = window:IsShown()
    current = key
    currentTab = tab or (Core.FRAME_TAB and Core.FRAME_TAB[key])
    UpdateHeading()
    window:Show()
    if ns.WindowStack then ns.WindowStack.BringToFront(window) end
    switching = false
    ns.SettingsWindow.RefreshControls()
    Fit()
    Place(def, anchor or def.anchor)
    if ns.SettingsWindow and ns.SettingsWindow.SyncPreview then
        ns.SettingsWindow.SyncPreview()
    end
    if ns.SettingsWindow and ns.SettingsWindow.MoveAside then
        ns.SettingsWindow.MoveAside()
    end
    return page ~= nil
end

function Popout.Close(fromLock)
    if window then
        closingForLock = fromLock == true
        window:Hide()
        closingForLock = false
    end
end

function Popout.Current()
    return window and window:IsShown() and current or nil
end

function Popout.CurrentTab()
    return window and window:IsShown() and currentTab or nil
end

function Popout.PreviewScope()
    local open = Popout.Current()
    if not open then return nil end
    if open == "sphere" then return "sphere" end
    if open == "alertBar" then return "alerts" end
    if open == "reminderBar" then return "reminders" end
    if open == "focus" then return "controls" end
    if open == "multi" then return currentTab == "controls" and "controls" or "debuffs" end
    if open == "targetReminder" or open == "plateReminder" then return "debuffs" end
    return nil
end

table.insert(ns.onPlacing, function(on)
    if not on then Popout.Close(true) end
end)

ns.OnSetting("", function()
    if window and window:IsShown() then
        Refresh()
        UpdateHeading()
        Fit()
    end
end)

function Popout.Frame() return window end
function Popout.Page(key) return pages[key] end
