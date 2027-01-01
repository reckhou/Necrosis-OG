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

-- rules for soulstone target list
local _, ns = ...
local Core = ns.Core

-- full name with surname or realm
function Core.FullName(name, second, surnames)
    if type(name) ~= "string" or name == "" then return nil end
    if type(second) ~= "string" or second == "" then return name end
    return name .. (surnames and " " or "-") .. second
end

function Core.FirstName(name)
    if type(name) ~= "string" then return name end
    return string.match(name, "^[^ %-]+") or name
end

function Core.SamePlayer(a, b)
    if type(a) ~= "string" or type(b) ~= "string" or a == "" or b == "" then return false end
    if a == b then return true end
    local short, long = a, b
    if #short > #long then short, long = long, short end
    if string.find(short, "[ %-]") then return false end
    local after = string.sub(long, #short + 1, #short + 1)
    return string.sub(long, 1, #short) == short and (after == " " or after == "-")
end

function Core.ListsPlayer(names, name)
    for _, listed in ipairs(names) do
        if Core.SamePlayer(listed, name) then return true end
    end
    return false
end

Core.SOULSTONE_REVIVERS = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true }
Core.SOULSTONE_ROWS = 40

function Core.SoulstoneCandidates(members, isRaid, selfMember, assignedName, previousName)
    local assigned = false
    for _, member in ipairs(members) do
        if member.role == "TANK" or member.role == "HEALER" then assigned = true end
    end
    local tanks, healers, revivers = {}, {}, {}
    for _, member in ipairs(members) do
        if member.role == "TANK" or (isRaid and member.mainTank == true and member.role ~= "HEALER") then
            tanks[#tanks + 1] = member
        elseif assigned then
            if member.role == "HEALER" then healers[#healers + 1] = member end
        elseif Core.SOULSTONE_REVIVERS[member.class] == true then
            revivers[#revivers + 1] = member
        end
    end
    local function ByName(a, b) return string.lower(a.name or "") < string.lower(b.name or "") end
    local list = {}
    for _, group in ipairs({ healers, revivers, tanks }) do
        table.sort(group, ByName)
        for _, member in ipairs(group) do
            if #list < Core.SOULSTONE_ROWS then list[#list + 1] = member end
        end
    end
    local own = selfMember and type(selfMember.name) == "string" and selfMember.name ~= "" and selfMember or nil
    local chosen
    if type(assignedName) == "string" and assignedName ~= "" then
        for _, member in ipairs(members) do
            if Core.SamePlayer(member.name, assignedName) then chosen = member end
        end
        if not chosen and own and Core.SamePlayer(own.name, assignedName) then chosen = own end
    end
    -- previous target go to very top
    local previous
    if type(previousName) == "string" and previousName ~= "" then
        for _, member in ipairs(members) do
            if Core.SamePlayer(member.name, previousName) then previous = member end
        end
    end
    local ordered = {}
    if previous and previous ~= chosen then ordered[1] = previous end
    if chosen then
        local first = {}
        for key, value in pairs(chosen) do first[key] = value end
        first.assigned = true
        ordered[#ordered + 1] = first
    end
    local last = own and chosen ~= own and own or nil
    local room = Core.SOULSTONE_ROWS - (last and 1 or 0)
    for _, member in ipairs(list) do
        if #ordered < room and member ~= previous and not (chosen and Core.SamePlayer(member.name, assignedName))
            and not (own and Core.SamePlayer(member.name, own.name)) then
            ordered[#ordered + 1] = member
        end
    end
    if last then ordered[#ordered + 1] = last end
    return ordered
end

function Core.SoulstoneOfCreate(createId)
    for rank, id in ipairs(Core.SPELLS.createSoulstone) do
        if id == createId then return Core.SOULSTONES[rank] end
    end
    return nil
end

function Core.SoulstoneFooters(listed, previous, current)
    local before, now
    if previous and not Core.ListsPlayer(listed, previous) then before = previous end
    if current and not Core.ListsPlayer(listed, current) and not (before and Core.SamePlayer(before, current)) then
        now = current
    end
    return before, now
end

-- macro text of one row or button
function Core.SoulstoneShortcutMacro(items, firstId, name, how, create)
    local text = ""
    local unit = "[@target,help,nodead] "
    if how == "self" then
        text = "/target player"
        unit = "[@player] "
    elseif how == "friend" then
        unit = "[@target,help,nodead][@player] "
    elseif how == "me" then
        unit = "[@player] "
    elseif how ~= "target" then
        if type(name) ~= "string" or name == "" then return nil end
        text = "/cleartarget\n/targetexact " .. name
    end
    local order, seen = {}, {}
    if firstId then order[1], seen[firstId] = firstId, true end
    local best = create and create.bestId
    if best and not seen[best] then order[#order + 1], seen[best] = best, true end
    for i = #items, 1, -1 do
        if not seen[items[i]] then order[#order + 1], seen[items[i]] = items[i], true end
    end
    for _, id in ipairs(order) do
        local longer = (text == "" and "" or text .. "\n") .. "/use " .. unit .. "item:" .. id
        if #longer > Core.MACRO_LIMIT - (create and #("\n/cast " .. create.name) or 0) then break end
        text = longer
    end
    if create then text = text .. "\n/cast " .. create.name end
    return text
end

function Core.SoulstoneDirectMacro(spellName, name, how)
    if type(spellName) ~= "string" or spellName == "" then return nil end
    if how == "self" then return "/target player\n/cast [@player] " .. spellName end
    if how == "target" then return "/cast [@target,help,nodead] " .. spellName end
    if how == "friend" then return "/cast [@target,help,nodead][@player] " .. spellName end
    if how == "me" then return "/cast [@player] " .. spellName end
    if type(name) ~= "string" or name == "" then return nil end
    return "/cleartarget\n/targetexact " .. name .. "\n/cast [@target,help,nodead] " .. spellName
end

function Core.SoulstoneMismatchWarning(inGroup, previous, castTarget, fromShortcut)
    if not inGroup or fromShortcut or type(previous) ~= "string" or previous == "" then return false end
    if type(castTarget) ~= "string" or castTarget == "" then return false end
    return not Core.SamePlayer(previous, castTarget)
end

Core.SOULSTONE_SHORTCUT_CLICK = [[
    if button ~= "LeftButton" or IsModifierKeyDown() then return end
    local mode = self:GetAttribute("ssShortcut")
    if not mode or (mode == "group" and not PlayerInGroup()) then return end
    local frame = self:GetFrameRef("shortcut")
    if frame:IsShown() then
        frame:Hide()
    else
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOM", self, "TOP", 0, 8)
        frame:Show()
    end
    return false
]]

-- secure show only rows in view, so scroll also work in fight
Core.SOULSTONE_SHORTCUT_ROWS = [[
    local first, view = self:GetAttribute("ssoffset") or 0, self:GetAttribute("ssview") or 0
    local stride = self:GetAttribute("ssstride") or 0
    for i = 1, self:GetAttribute("sscount") or 0 do
        local row = self:GetFrameRef("row" .. i)
        if i > first and i <= first + view then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", "$parent", "TOPLEFT", 0, -(i - 1 - first) * stride)
            row:Show()
        else
            row:Hide()
        end
    end
    self:CallMethod("RowsMoved")
]]

Core.SOULSTONE_SHORTCUT_WHEEL = [[
    local last = (self:GetAttribute("sscount") or 0) - (self:GetAttribute("ssview") or 0)
    local offset = (self:GetAttribute("ssoffset") or 0) - delta
    if offset > last then offset = last end
    if offset < 0 then offset = 0 end
    self:SetAttribute("ssoffset", offset)
]] .. Core.SOULSTONE_SHORTCUT_ROWS

Core.SOULSTONE_SHORTCUT_SHOW = [[
    self:SetAttribute("ssoffset", 0)
]] .. Core.SOULSTONE_SHORTCUT_ROWS
