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

-- joins the add-on settings with the shared rotation glow
local _, ns = ...
local Core = ns.Core
local BarHighlight = ns.BarHighlight

local function BuildAdapter()
    return {
        enabled = function() return Core.RotationOn(ns.db) end,
        wrackEnabled = function()
            return ns.db ~= nil and ns.db.timers ~= nil and ns.db.timers.wrackHelper ~= nil
                and ns.db.timers.wrackHelper.on ~= false
        end,
        preset = function()
            return ns.db and ns.db.timers and ns.db.timers.preset or Core.DEFAULT_PRESET
        end,
        trackOff = function()
            return ns.db and ns.db.timers and ns.db.timers.trackOff or {}
        end,
        trackOrder = function()
            return ns.db and ns.db.timers and ns.db.timers.trackOrder or {}
        end,
        procGlowEnabled = function(key)
            local glows = ns.db and ns.db.alerts and ns.db.alerts.glows
            return glows ~= nil and glows.on ~= false and glows[key] ~= false
        end,
        onSiphonImmune = function(skipped)
            if ns.MissingDebuffs and ns.MissingDebuffs.SetTargetSiphonImmune then
                ns.MissingDebuffs.SetTargetSiphonImmune(skipped)
            end
        end,
        onWrackChannel = function(active)
            if ns.MissingDebuffs and ns.MissingDebuffs.SetWrackChannel then
                ns.MissingDebuffs.SetWrackChannel(active)
            end
        end,
    }
end

table.insert(ns.onSphere, function()
    BarHighlight.Init(BuildAdapter())
    table.insert(ns.onSpellsChanged, BarHighlight.Rebuild)
    if ns.onDemoData then
        table.insert(ns.onDemoData, function(on)
            if on then
                local step = 0
                ns.DemoEvery(Core.DEMO.missingStep, function()
                    local sets = Core.DEMO.missingSets
                    BarHighlight.SetDemoSet(sets[step % #sets + 1])
                    step = step + 1
                end)
            else
                BarHighlight.SetDemoSet(nil)
            end
        end)
    end
    ns.OnSetting(Core.BAR_HIGHLIGHT_SETTINGS, BarHighlight.Rebuild)
end)
