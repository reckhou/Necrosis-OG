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
    local slot = type(info) == "table" and Plain(info.GetActiveSpecGroup) or nil
    if Core.IsNumber(slot) and slot >= 1 and slot == math.floor(slot) then return slot end
    return 1
end

local function Announce()
    local timers = ns.db.timers
    applying = true
    ns.SetSetting("timers.trackOff", timers.trackOff)
    ns.SetSetting("timers.trackOrder", timers.trackOrder)
    applying = false
end

function TrackList.SyncSlot()
    if not ns.db or not ns.db.timers then return false end
    local changed, replaced = Core.SwapTrackSlot(ns.db.timers, TrackList.ActiveSlot())
    if replaced then Announce() end
    if changed then ns.SetSetting("timers.slot", ns.db.timers.slot) end
    return replaced
end

local function KnowsWrack()
    return Core.HighestKnown(Core.SPELLS.wrack, function(id)
        return ns.Buttons.IsKnown(id) or Plain(IsPlayerSpell, id) == true
    end) ~= nil
end

function TrackList.CheckWrack()
    if not ns.db or not ns.db.timers then return end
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
    if event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_ENTERING_WORLD" then TrackList.SyncSlot() end
    CheckSoon()
end)

table.insert(ns.onSphere, function()
    events:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    events:RegisterEvent("PLAYER_TALENT_UPDATE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    TrackList.SyncSlot()
end)

table.insert(ns.onSpellsChanged, CheckSoon)

ns.OnSetting("timers.trackOff", function(path)
    if not applying and Core.PathUnder(path, "timers.trackOff.immolate") then Core.TrackTouched(ns.db.timers) end
end)

ns.OnSetting("timers.wrackHelper", function() TrackList.CheckWrack() end)
