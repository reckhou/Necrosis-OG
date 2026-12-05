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

local Practice = {}
ns.Practice = Practice

local STATUS = Core.SUMMON_STATUS

function Practice.Mode() return ns.debugGroup and ns.debugGroup.mode or nil end

function Practice.Set(mode)
    if InCombatLockdown() then return false end
    ns.debugGroup = mode and Core.PracticeGroup(mode, ns.Text.DEMO_ZONE) or nil
    if ns.SoulstoneShortcut then ns.SoulstoneShortcut.Preview() end
    if ns.SummonQueue then ns.SummonQueue.PracticeChanged() end
    if ns.Controls and ns.Controls.Refresh then ns.Controls.Refresh() end
    return true
end

function Practice.Member(name)
    if not ns.debugGroup or type(name) ~= "string" then return nil end
    local wanted = name:lower()
    for _, member in ipairs(ns.debugGroup.members) do
        if member.name:lower() == wanted then return member end
    end
    return nil
end

local FIELDS = { near = "visible", online = "online", dead = "dead", phased = "phased" }

function Practice.SetState(name, field, value)
    local member, key = Practice.Member(name), FIELDS[field]
    if not member or not key then return false end
    member[key] = value == true
    if ns.SummonQueue then ns.SummonQueue.Update() end
    return true
end

function Practice.Roster()
    local list = {}
    for _, member in ipairs(ns.debugGroup and ns.debugGroup.members or {}) do
        list[#list + 1] = { name = member.name, class = member.class, role = member.role, near = member.visible,
            online = member.online }
    end
    return list
end

local ALLOWED = { NOGProbe = true }

local function Allowed(name)
    return ALLOWED[name] == true and C_AddOns ~= nil and type(C_AddOns.IsAddOnLoaded) == "function"
        and C_AddOns.IsAddOnLoaded(name) == true
end

local function CalledFrom(name)
    local stack = type(debugstack) == "function" and debugstack(3, 3, 0) or nil
    if type(stack) ~= "string" then return false end
    return stack:find("AddOns\\" .. name .. "\\", 1, true) ~= nil or stack:find("AddOns/" .. name .. "/", 1, true) ~= nil
end

local ACTIONS = {}

ACTIONS.roster = function() return Practice.Roster() end

ACTIONS.mode = function() return Practice.Mode() end

ACTIONS.chat = function(channel, sender, message)
    if not Practice.Member(sender) or (channel ~= "group" and channel ~= "whisper") then return false end
    return ns.SummonQueue.PracticeChat(channel, Practice.Member(sender).name, message)
end

ACTIONS.summon = function(name, word)
    local member, status = Practice.Member(name), STATUS[word]
    if not member or not status then return false end
    return ns.SummonQueue.PracticeStatus(member.name, status)
end

ACTIONS.state = function(name, field, value)
    return Practice.SetState(name, field, value == true or value == "true")
end

local function Bridge(addonName, action, ...)
    if not Allowed(addonName) or not CalledFrom(addonName) then return false end
    local fn = ACTIONS[action]
    if not fn or not ns.debugGroup and action ~= "mode" then return false end
    return true, fn(...)
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    for name in pairs(ALLOWED) do
        if Allowed(name) then
            _G.NecrosisOG_Practice = Bridge
            return
        end
    end
end)

Practice.Bridge = Bridge
