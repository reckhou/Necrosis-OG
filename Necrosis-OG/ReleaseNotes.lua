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

-- what's new card of this version
local _, ns = ...
local Core = ns.Core

ns.ReleaseNotes = {
    version = "3.0.6",
    featureVersion = "3.0.0",
    intro = "NEWS_INTRO",
    fixes = {
        { version = "3.0.1", rows = {
            { "NEWS_FIX_WRACK", "NEWS_FIX_WRACK_BODY" },
            { "NEWS_FIX_STONE", "NEWS_FIX_STONE_BODY" },
            { "NEWS_FIX_ALERTS", "NEWS_FIX_ALERTS_BODY" },
            { "NEWS_FIX_ANIM", "NEWS_FIX_ANIM_BODY" },
            { "NEWS_FIX_ROTATION", "NEWS_FIX_ROTATION_BODY" },
        } },
        { version = "3.0.4", rows = {
            { "NEWS_FIX_SMART_ROTATION", "NEWS_FIX_SMART_ROTATION_BODY" },
        } },
        { version = "3.0.6", rows = {
            { "NEWS_FIX_BUFF_REMINDERS", "NEWS_FIX_BUFF_REMINDERS_BODY" },
        } },
    },
    highlights = {
        { "NEWS_DEBUFFS", "NEWS_DEBUFFS_BODY" },
        { "NEWS_INTERFACE", "NEWS_INTERFACE_BODY" },
        { "NEWS_REMINDERS", "NEWS_REMINDERS_BODY" },
        { "NEWS_ASSIGN", "NEWS_ASSIGN_BODY" },
    },
    discord = "https://discord.gg/5rdUVj5c7A",
}

local function Parts(version)
    if type(version) ~= "string" then return end
    local major, minor, patch = version:match("^(%d+)%.(%d+)%.(%d+)$")
    if major then return tonumber(major), tonumber(minor), tonumber(patch) end
end

-- is current verison newer then the seen one
function Core.NewerRelease(current, seen)
    local a, b, c = Parts(current)
    if not a then return false end
    local x, y, z = Parts(seen)
    if not x then return true end
    if a ~= x then return a > x end
    if b ~= y then return b > y end
    return c > z
end
