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
local Core = ns.Core

local list = {}
Core.USAGE_LIST = list

local function Add(page, kind, key, label, extra)
    local entry = extra or {}
    entry.page, entry.kind, entry.key, entry.label = page, kind, key, label
    if kind == "switch" or kind == "choice" then entry.path = key end
    list[#list + 1] = entry
end

local page

local function Switch(key, label, extra) Add(page, "switch", key, label, extra) end

local function Choice(key, label, options, names, parent)
    Add(page, "choice", key, label, { options = options, names = names, parent = parent })
end

local function State(key, label, options, names) Add(page, "state", key, label, { options = options, names = names }) end
local function Use(key, label) Add(page, "use", key, label) end

page = "DoT Displays"
local TARGET = "timers.targetReminder.on"
Switch(TARGET, "Debuffs on Target")
Choice("timers.targetReminder.mode", "Display Mode", { "persistent", "bars", "missing" },
    { "Always Show", "Bars", "Missing Only" }, TARGET)
Switch("timers.targetReminder.clickable", "Clickable", { parent = TARGET })
Switch("timers.targetReminder.showKeybinds", "Show Keybinds", { parent = TARGET })
Switch("timers.targetReminder.fadeOutOfCombat", "Fade Out of Combat", { parent = TARGET })
Switch("timers.multiOn", "Debuff Tracker")
Switch("timers.plateReminder.on", "Debuffs on Nameplates")
Switch("alerts.glows.on", "Action Bar Glows")
Switch("timers.barHighlight.on", "Rotation")

page = "Rotation"
State("rotation", "Rotation in Use", { "smart", "own", "none" },
    { "Smart Rotation", "Necrosis OG's Own", "None" })
State("smartRotation", "Smart Rotation", { "missing", "installed", "loaded" }, { "Missing", "Installed", "Loaded" })
Switch("timers.wrackHelper.on", "Wrack Helper")

page = "Frames"
Choice("skin", "Sphere Skin", { "Rose", "Bleu", "Orange", "Turquoise", "Violet1", "Violet2", "666", "X" })
Switch("sphere.showCount", "Show Soul Shards")
Switch("sphere.showThreat", "Show Threat Indicator")
Switch("sphere.soulOrbsAnimation", "Soul Orbs Animation")
Switch("sphere.showSoulOrigin", "Soul Shard Origin")
Switch("sphere.autoHide.hideInCombat", "Auto-Fade In Combat")
Switch("sphere.autoHide.hideOutOfCombat", "Auto-Fade Out of Combat")
Switch("timers.controlOn", "Control Timers")
Switch("timers.focusOn", "Control on Focus")
Switch("reminderBar.on", "Reminder Bar")
Switch("procBar.on", "Alert Bar")
for _, button in ipairs({
    { "weaponStone", "Weapon Stone Button" }, { "healthstone", "Healthstone Button" },
    { "soulstone", "Soulstone Button" }, { "utility", "Utility Button" }, { "mount", "Mount Button" },
    { "demons", "Demons Button" }, { "curses", "Curses Button" }, { "shards", "Soul Shards Button" },
}) do
    Switch("buttons.show." .. button[1], button[2], { use = true })
end

Switch("buttons.free", "Free Button Layout")
Switch("buttons.autoDestroy", "Destroy Extra Shards")

page = "Reminders"
for _, reminder in ipairs({
    { "armour", "Armour" }, { "healthstone", "Healthstone" }, { "soulLink", "Soul Link" }, { "demon", "Minion Is MIA" },
    { "sacrifice", "Demonic Sacrifice" }, { "weaponStone", "Firestone or Spellstone" }, { "weaponOil", "Wizard Oil" },
    { "soulstone", "Soulstone Ready" }, { "shards", "Low Soul Shards" }, { "food", "Food" }, { "flask", "Flask" },
    { "elixir", "Elixir" }, { "detectInvisibility", "Detect Invisibility" }, { "unendingBreath", "Unending Breath" },
}) do
    Switch("controlButtons." .. reminder[1] .. ".on", reminder[2] .. " Reminder", { use = true })
end

Switch("reminderBar.hideInCities", "Hide in Cities and Inns")
Switch("reminderBar.consumablesInDungeons", "Consumable Reminders in Dungeons")

page = "Alerts"
Switch("alerts.shadowTranceOn", "Shadow Trance")
Switch("alerts.amplifyCurseOn", "Amplify Curse")
Switch("alerts.antiFearOn", "Fear Immunity")
Switch("alerts.decimationOn", "Decimation")
Switch("alerts.shadowVulnerabilityOn", "Shadow Vulnerability")
Switch("alerts.shadowAndFlameOn", "Shadow and Flame")
Switch("alerts.revelationOn", "Revelation")
Switch("alerts.sacrificeOn", "Voidwalker Sacrifice Glow")
Switch("alerts.healthFunnelOn", "Health Funnel Glow")
Switch("alerts.glows.shadowTrance", "Shadow Trance Glow")
Switch("alerts.glows.decimation", "Decimation Glow")
Switch("soundsOn", "Sounds")
Switch("alerts.sounds.antiFear", "Fear Immunity Sound")
Switch("alerts.sounds.shadowTrance", "Shadow Trance Sound")
Switch("alerts.sounds.decimation", "Decimation Sound")
Switch("alerts.sounds.unendingBreath", "Unending Breath Sound")
Switch("alerts.sounds.soulstone", "Soulstone Ready Sound")

page = "Tools"
Use("use.summonQueue", "Summon Cast from the Queue")
Use("use.soulstoneList", "Soulstone Target List")
Use("use.assignOpened", "Group Assignments Opened")
Use("use.assignSent", "Group Assignments Sent")
Use("use.menuDemons", "Demons Menu Opened")
Use("use.menuUtility", "Utility Menu Opened")
Use("use.menuCurses", "Curses Menu Opened")
Use("use.macroMade", "Macro Dragged from Settings")
Use("use.keyBinding", "Key Binding Pressed")
Switch("summon.autoOpen", "Summon Queue Opens on a New Request")
Switch("speech.on", "Speech")

page = "Setup"
State("preset", "Layout Preset", { "minimal", "lite", "full", "own" }, { "Minimal", "Lite", "Full", "Own Mix" })
Use("use.settings", "Settings Window")
for _, tab in ipairs({ "general", "sphere", "buttons", "menus", "alerts", "reminders", "debuffs", "rotation",
    "controls", "speech" }) do
    Use("use.tab." .. tab, "Settings Tab: " .. tab:sub(1, 1):upper() .. tab:sub(2))
end

Use("use.editFrames", "Edit Frames")
Use("use.popout", "Frame Pop-out")
Use("use.demo", "Demo Mode")
Choice("textSize", "Text Size", { 80, 90, 100, 115, 130 })
Choice("windowScale", "Window Size", { 80, 90, 100, 110, 120, 130, 140, 150 })
Switch("animation.on", "Animations")
Switch("tooltips", "Show Tooltips")

Core.USAGE_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
Core.USAGE_NOT_LISTED = "-"
Core.USAGE_RECENT_DAYS = 7

function Core.UsageRecency(day, today)
    if type(day) ~= "number" then return 0 end
    if type(today) == "number" and today - day < Core.USAGE_RECENT_DAYS then return 2 end
    return 1
end

function Core.UsageLevelGroup(level)
    if type(level) ~= "number" or level < 10 then return 0 end
    return math.min(60, math.floor(level / 10) * 10)
end

function Core.UsageLetter(entry, value, by, used)
    local number
    if entry.kind == "choice" or entry.kind == "state" then
        local option
        for i, each in ipairs(entry.options) do
            if each == value then option = i - 1 break end
        end
        if not option then return Core.USAGE_NOT_LISTED end
        number = 4 * option + (by or 0)
    else
        number = (value == true and 1 or 0) + 2 * (by or 0) + 8 * (used or 0)
    end
    return Core.USAGE_ALPHABET:sub(number + 1, number + 1)
end

function Core.UsageRead(saved, path)
    local value = saved
    for _, key in ipairs(Core.SplitPath(path)) do
        if type(value) ~= "table" then return nil end
        value = value[key]
    end
    return value
end

function Core.UsageMarkChanged(saved)
    for _, entry in ipairs(list) do
        if entry.path and saved.usage.by[entry.key] == nil
            and Core.UsageRead(saved, entry.path) ~= Core.UsageRead(Core.DEFAULTS, entry.path) then
            saved.usage.by[entry.key] = 1
        end
    end
end
