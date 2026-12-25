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

local _, ns = ...
local Core, Text = ns.Core, ns.Text
local Plain = ns.Game.Plain

local Window = {}
ns.ConsumableWindow = Window

local PADDING, TITLE_HEIGHT = 14, 24
local WIDTH, NAME_WIDTH = 320, 186
local HEADING_ROW, CHECK_ROW, NOTE_ROW = 18, 22, 14
local TITLES = { elixir = "TRACK_ELIXIRS_TITLE", flask = "TRACK_FLASKS_TITLE" }
local NOTES = { elixir = "TRACK_ELIXIRS_NOTE", flask = "TRACK_FLASKS_NOTE" }
local NAMES = { elixir = "NecrosisOGElixirsWindow", flask = "NecrosisOGFlasksWindow" }
local windows = {}

local function ShowNames(window)
    for _, row in ipairs(window.rows) do
        local name = Plain(C_Item.GetItemNameByID, row.item)
        if not name then C_Item.RequestLoadItemDataByID(row.item) end
        row.box.label:SetText(name or "")
    end
end

local function EntryRow(window, kind, entry, y)
    local box = ns.SettingsWindow.Check(window, PADDING - 2, -y, "",
        function() return ns.db.controlButtons[kind].track[entry.key] == true end,
        function(on) ns.SetSetting("controlButtons." .. kind .. ".track." .. entry.key, on) end, NAME_WIDTH)
    box:SetSize(CHECK_ROW, CHECK_ROW)
    local icon = box:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", box, "RIGHT", 2, 0)
    icon:SetTexture(Plain(C_Item.GetItemIconByID, entry.item))
    box.label:ClearAllPoints()
    box.label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    local effect = window:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    effect:SetPoint("RIGHT", window, "TOPRIGHT", -PADDING, -(y + CHECK_ROW / 2))
    effect:SetText(string.format(Text[entry.effect[1]], entry.effect[2], entry.effect[3]))
    window.rows[#window.rows + 1] = { item = entry.item, box = box }
end

local function Line(window, y, height)
    local line = window:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", window, "TOPLEFT", PADDING, -y)
    line:SetPoint("TOPRIGHT", window, "TOPRIGHT", -PADDING, -y)
    line:SetSize(1, height)
    line:SetColorTexture(0.78, 0.65, 0.35, 0.45)
end

local function Create(kind)
    local window = CreateFrame("Frame", NAMES[kind], UIParent, "BackdropTemplate")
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
    window.rows = {}

    local heading = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    heading:SetPoint("TOP", window, "TOP", 0, -PADDING)
    heading:SetText(Core.Gradient(Text[TITLES[kind]], Core.GRADIENT_TITLE))
    ns.SettingsWindow.FitText(heading, WIDTH - 40)
    Line(window, PADDING + TITLE_HEIGHT - 4, 1)

    local close = CreateFrame("Button", NAMES[kind] .. "Close", window, "UIPanelCloseButton")
    if close.SetFixedFrameLevel then close:SetFixedFrameLevel(false) end
    close:SetSize(26, 26)
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -5, -5)
    close:SetScript("OnClick", function() window:Hide() end)
    ns.Sounds.Button(close)

    local y = PADDING + TITLE_HEIGHT
    for _, group in ipairs(Core.TRACKED[kind]) do
        if group.label then
            local label = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
            label:SetPoint("TOPLEFT", window, "TOPLEFT", PADDING, -(y + 4))
            label:SetText(Text[group.label])
            y = y + HEADING_ROW
        end
        for _, entry in ipairs(group.items) do
            EntryRow(window, kind, entry, y)
            y = y + CHECK_ROW
        end
    end

    Line(window, y + 6, 1)
    y = y + 12
    for _, text in ipairs({ Text[NOTES[kind]], ns.Controls.ConsumableNote() }) do
        local note = window:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        note:SetPoint("TOP", window, "TOP", 0, -y)
        note:SetWidth(WIDTH)
        note:SetText(text)
        window.whereNote = note
        y = y + NOTE_ROW
    end
    window:SetSize(WIDTH + PADDING * 2, y + PADDING)

    window:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    window:SetScript("OnEvent", function(self) if self:IsShown() then ShowNames(self) end end)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, NAMES[kind]) end
    window:Hide()
    ns.Sounds.Window(window)
    if ns.AutoHide then ns.AutoHide.AddWindow(window) end
    windows[kind] = window
    return window
end

local function Place(window, settings)
    window:ClearAllPoints()
    local right, scale = Plain(settings.GetRight, settings), Plain(settings.GetEffectiveScale, settings)
    local screen, screenScale = Plain(UIParent.GetRight, UIParent), Plain(UIParent.GetEffectiveScale, UIParent)
    local own = Plain(window.GetEffectiveScale, window)
    if type(right) == "number" and type(scale) == "number" and type(screen) == "number"
        and type(screenScale) == "number" and type(own) == "number"
        and right * scale + (WIDTH + PADDING * 2 + 4) * own > screen * screenScale then
        window:SetPoint("TOPRIGHT", settings, "TOPLEFT", -4, 0)
    else
        window:SetPoint("TOPLEFT", settings, "TOPRIGHT", 4, 0)
    end
end

function Window.Hide()
    for _, window in pairs(windows) do
        if window:IsShown() then
            ns.Sounds.Hush(window)
            window:Hide()
        end
    end
end

function Window.Toggle(kind, settings)
    local window = windows[kind] or Create(kind)
    if window:IsShown() then return window:Hide() end
    Window.Hide()
    Place(window, settings)
    for _, row in ipairs(window.rows) do row.box:Refresh() end
    ShowNames(window)
    window.whereNote:SetText(ns.Controls.ConsumableNote())
    window:Show()
end

ns.OnSetting("reminderBar.consumablesInDungeons", function()
    for _, window in pairs(windows) do window.whereNote:SetText(ns.Controls.ConsumableNote()) end
end)
