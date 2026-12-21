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
    version = "3.6.1",
    featureVersion = "3.6.0",
    intro = "NEWS_INTRO",
    fixes = {},
    highlights = {
        { "NEWS_360_SOULS", "NEWS_360_SOULS_BODY" },
        { "NEWS_360_ELIXIR", "NEWS_360_ELIXIR_BODY" },
    },
    releases = {
        { version = "3.6.0", items = {
            { "NEWS_360_SOULS", "NEWS_360_SOULS_BODY" },
            { "NEWS_360_ELIXIR", "NEWS_360_ELIXIR_BODY" },
        } },
        { version = "3.5.0", items = {
            { "NEWS_350_SOULS", "NEWS_350_SOULS_BODY" },
            { "NEWS_350_PERF", "NEWS_350_PERF_BODY" },
        } },
        { version = "3.4.0", items = {
            { "NEWS_340_PREVIEWS", "NEWS_340_PREVIEWS_LIST_BODY" },
        } },
        { version = "3.3.0", items = {
            { "NEWS_330_SLOTS", "NEWS_330_SLOTS_LIST_BODY" },
            { "NEWS_330_IMMUNE", "NEWS_330_IMMUNE_BODY" },
        } },
        { version = "3.2.0", items = {
            { "NEWS_320_DEBUFFS", "NEWS_320_DEBUFFS_LIST_BODY" },
            { "NEWS_320_LANGUAGE", "NEWS_320_LANGUAGE_LIST_BODY" },
        } },
        { version = "3.1.0", items = {
            { "NEWS_310_DEBUFFS", "NEWS_310_DEBUFFS_LIST_BODY" },
        } },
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
