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
local Plain = ns.Game.Plain

local Usage = {}
ns.Usage = Usage

local byKey, byPath = {}, {}
for _, entry in ipairs(Core.USAGE_LIST) do
    byKey[entry.key] = entry
    if entry.path then byPath[entry.path] = entry end
end

local writer = 3

local function Today()
    local now = Plain(GetServerTime)
    return type(now) == "number" and math.floor(now / 86400) or nil
end

function Usage.By(by, fn)
    local before = writer
    writer = by
    local ok, problem = pcall(fn)
    writer = before
    if not ok then error(problem, 0) end
end

function Usage.Set(path, old, value)
    if not writer or old == value or not byPath[path] or not (ns.db and ns.db.usage) then return end
    ns.db.usage.by[path] = writer
end

function Usage.Used(key, always)
    if not byKey[key] or not (ns.db and ns.db.usage) then return end
    if not always and (ns.placing or ns.Silent()) then return end
    ns.db.usage.used[key] = Today()
end

table.insert(ns.onLoad, function(db)
    if db.usage.since then return end
    if not ns.newCharacter then Core.UsageMarkChanged(db) end
    db.usage.since = Today() or 0
end)

local function Loaded(name)
    return Plain(C_AddOns and C_AddOns.IsAddOnLoaded, name) == true
end

local STATES = {
    rotation = function()
        if ns.SmartRotationInCharge and ns.SmartRotationInCharge() then return "smart" end
        return Core.RotationOn(ns.db) and "own" or "none"
    end,
    smartRotation = function()
        if Loaded("SmartRotation") then return "loaded" end
        return ns.SmartRotationInstalled and ns.SmartRotationInstalled() and "installed" or "missing"
    end,
    preset = function() return Core.ActiveLayoutPreset(ns.db) or "own" end,
}

function Usage.Message()
    if not (ns.db and ns.db.usage) then return nil end
    local usage, today = ns.db.usage, Today()
    local letters = {}
    for i, entry in ipairs(Core.USAGE_LIST) do
        local value, by
        if entry.kind == "state" then
            value = STATES[entry.key]()
        else
            if entry.path then value = Core.UsageRead(ns.db, entry.path) end
            by = usage.by[entry.key]
            if entry.against then
                value = Core.UsageAgainst(value, Core.UsageRead(Core.DEFAULTS, entry.path))
                if not by and value ~= "default" then by = 1 end
            end
        end
        letters[i] = Core.UsageLetter(entry, value, by, Core.UsageRecency(usage.used[entry.key], today))
    end
    return string.format("USE:NOG:1:%s:%s/%s:%d:%s", ns.Version(), Plain(GetLocale) or "enUS", ns.language or "enUS",
        Core.UsageLevelGroup(Plain(UnitLevel, "player")), table.concat(letters))
end

local probe = CreateFrame("Frame")
probe:RegisterEvent("PLAYER_LOGIN")
probe:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if not Loaded("NOGProbe") then return end
    _G.NecrosisOG_UsageList = function() return Core.USAGE_LIST end
    _G.NecrosisOG_MayAskUsage = Core.MayAskUsage
end)
