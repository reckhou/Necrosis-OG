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
local Plain, SpellName = ns.Game.Plain, ns.Game.SpellName

local TrackList = {}
ns.TrackList = TrackList

local applying = false

function TrackList.ActiveSlot()
    local info = C_SpecializationInfo
    if type(info) == "table" then
        local reader = Core.FEATURES.specTrackList and info.GetSpecialization or info.GetActiveSpecGroup
        local slot = Plain(reader)
        if Core.IsNumber(slot) and slot >= 1 and slot == math.floor(slot) then return slot end
    end
    return 1
end

local function Announce()
    local timers = ns.db.timers
    applying = true
    ns.UsageBy(nil, function()
        ns.SetSetting("timers.trackOff", timers.trackOff)
        ns.SetSetting("timers.trackOrder", timers.trackOrder)
    end)
    applying = false
end

function TrackList.SyncSlot()
    if not ns.db or not ns.db.timers then return false end
    local slot = TrackList.ActiveSlot()
    local previous = ns.db.timers.slot
    local changed, replaced = Core.SwapTrackSlot(ns.db.timers, slot)
    if Core.FEATURES.specTrackList and changed and not replaced and Core.RETAIL_SPEC_DEFAULTS
        and Core.RETAIL_SPEC_DEFAULTS[slot] then
        local seed = Core.RETAIL_SPEC_DEFAULTS[slot]
        ns.db.timers.trackOff = Core.Copy(seed.trackOff)
        ns.db.timers.trackOrder = Core.Copy(seed.trackOrder)
        replaced = true
    end
    if replaced then Announce() end
    if changed then
        applying = true
        ns.UsageBy(nil, function()
            for _, path in ipairs(Core.SwapSlotSettings(ns.db, previous, slot)) do
                local value = ns.db
                for _, key in ipairs(Core.SplitPath(path)) do value = value[key] end
                ns.SetSetting(path, value)
            end
        end)
        applying = false
        ns.SetSetting("timers.slot", ns.db.timers.slot)
    end
    return replaced
end

local followed

local function FollowedList()
    local off, order, following = ns.Game.TrackLists()
    if not following then return "own" end
    local parts = {}
    for _, slot in ipairs(Core.OrderEnemySlots(order)) do
        parts[#parts + 1] = (off[slot.key] and "-" or "+") .. slot.key
    end
    return table.concat(parts, " ")
end

function TrackList.SyncFollowed()
    if not ns.db or not ns.db.timers then return end
    local now = FollowedList()
    if now == followed then return end
    followed = now
    Announce()
    local window = ns.SettingsWindow
    if window and window.RefreshControls then window.RefreshControls() end
end

local function KnowsWrack()
    return Core.HighestKnown(Core.SPELLS.wrack, function(id)
        return ns.Buttons.IsKnown(id) or Plain(IsPlayerSpell, id) == true
    end) ~= nil
end

function TrackList.CheckWrack()
    if not Core.FEATURES.wrackHelper or not ns.db or not ns.db.timers then return end
    local helper = ns.db.timers.wrackHelper
    local running = KnowsWrack() and (type(helper) ~= "table" or helper.on ~= false)
    local result = Core.WrackRuleStep(ns.db.timers, running)
    if not result then return end
    Announce()
    local name = SpellName(Core.SPELLS.immolate[1]) or "Immolate"
    ns.Print(string.format(result == "off" and Text.TRACK_IMMOLATE_OFF or Text.TRACK_IMMOLATE_ON, name, Text.SET_TRACK))
end

local pending = false

local function CheckSoon()
    if pending then return end
    pending = true
    local function Look()
        pending = false
        TrackList.CheckWrack()
    end
    if C_Timer and C_Timer.After then C_Timer.After(1, Look) else Look() end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_SPECIALIZATION_CHANGED"
        or event == "PLAYER_ENTERING_WORLD" then
        TrackList.SyncSlot()
    end
    CheckSoon()
end)

table.insert(ns.onSphere, function()
    if Core.FEATURES.specTrackList then
        events:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    else
        events:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
        events:RegisterEvent("PLAYER_TALENT_UPDATE")
    end
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    TrackList.SyncSlot()
    local watch = rawget(_G, "SmartRotation_WatchTrackList")
    if type(watch) == "function" then
        pcall(watch, TrackList.SyncFollowed)
        TrackList.SyncFollowed()
    end
end)

table.insert(ns.onSpellsChanged, CheckSoon)

ns.OnSetting("timers.trackOff", function(path)
    if not applying and Core.PathUnder(path, "timers.trackOff.immolate") then Core.TrackTouched(ns.db.timers) end
end)

ns.OnSetting("timers.wrackHelper", function() TrackList.CheckWrack() end)
