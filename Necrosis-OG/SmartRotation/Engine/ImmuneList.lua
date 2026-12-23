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
if ns.dormant then return end

local Game = ns.Game
local Plain, IsSecret = Game.Plain, Game.IsSecret

local ImmuneList = {}
ns.ImmuneList = ImmuneList

local plateNames = {}

local function GoodName(name)
    return type(name) == "string" and name ~= "" and name ~= UNKNOWN and name ~= UNKNOWNOBJECT
end

local function TargetPlate()
    for i = 1, 40 do
        local token = "nameplate" .. i
        if Plain(UnitExists, token) == true and Plain(UnitIsUnit, token, "target") == true then return token end
    end
    return nil
end

function ImmuneList.TargetName()
    local name, plate = Plain(UnitName, "target"), TargetPlate()
    if GoodName(name) then
        if plate then plateNames[plate] = name end
        return name
    end
    if plate and plateNames[plate] then return plateNames[plate] end
    return nil
end

function ImmuneList.NameSource()
    if GoodName(Plain(UnitName, "target")) then return "game" end
    local plate = TargetPlate()
    if plate and plateNames[plate] then return "plate" end
    return "none"
end

local frame

function ImmuneList.Init()
    if frame then return end
    frame = CreateFrame("Frame")
    for _, event in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    frame:SetScript("OnEvent", function(_, event, unit)
        if type(unit) == "string" and not IsSecret(unit) then
            local name = event == "NAME_PLATE_UNIT_ADDED" and Plain(UnitName, unit) or nil
            plateNames[unit] = GoodName(name) and name or nil
        end
    end)
end
