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

local Core, Game = ns.Core, ns.Game
local Plain, IsSecret = Game.Plain, Game.IsSecret

local ImmuneList = {}
ns.ImmuneList = ImmuneList

local requests = {}
local lines = {}
local seq = 0
local queued = false
local targetSerial = 0
local changedAt
local plateNames = {}
local known
local listeners = {}
local wanted
local lastAsk = 0

local function Now() return type(GetTime) == "function" and GetTime() or 0 end

local function PlayerName()
    if type(GetUnitName) == "function" then
        local name = Plain(GetUnitName, "player", true)
        if type(name) == "string" and name ~= "" and name ~= UNKNOWN and name ~= UNKNOWNOBJECT then return name end
    end
    local name = Plain(UnitName, "player")
    if type(name) == "string" and name ~= "" and name ~= UNKNOWN and name ~= UNKNOWNOBJECT then return name end
    return nil
end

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
    if known and known.serial == targetSerial then return known.name end
    return nil
end

function ImmuneList.NameSource()
    if GoodName(Plain(UnitName, "target")) then return "game" end
    local plate = TargetPlate()
    if plate and plateNames[plate] then return "plate" end
    if known and known.serial == targetSerial then return "whisper" end
    return "none"
end

function ImmuneList.OnName(fn) listeners[#listeners + 1] = fn end

function ImmuneList.SetWanted(fn) wanted = fn end

function ImmuneList.TargetChanged()
    local now = Now()
    if changedAt == now then return end
    changedAt = now
    targetSerial = targetSerial + 1
    known = nil
end

function ImmuneList.Request(onName)
    for _, req in pairs(requests) do
        if req.serial == targetSerial and Now() - req.at <= 3 then
            req.callbacks[#req.callbacks + 1] = onName
            return true
        end
    end
    local recipient, playerGuid = PlayerName(), Plain(UnitGUID, "player")
    if not recipient or type(playerGuid) ~= "string" or playerGuid == "" then return false end
    if not (C_ChatInfo and type(C_ChatInfo.SendChatMessage) == "function") then return false end
    seq = seq + 1
    local token = tostring(seq)
    requests[token] = { playerGuid = playerGuid, expiresAt = Now() + Core.IMMUNE_WHISPER_TTL, callbacks = { onName },
        serial = targetSerial, at = Now() }
    local ok = pcall(C_ChatInfo.SendChatMessage, Core.FormatImmuneWhisper(token), "WHISPER", nil, recipient)
    if not ok then requests[token] = nil end
    return ok
end

local function Apply(token, name, senderGuid)
    local req = requests[token]
    if not req or senderGuid ~= req.playerGuid then return end
    requests[token] = nil
    if name == UNKNOWN or name == UNKNOWNOBJECT then return end
    if req.serial == targetSerial then
        known = { serial = targetSerial, name = name }
        local plate = TargetPlate()
        if plate then plateNames[plate] = name end
    end
    for _, callback in ipairs(req.callbacks) do
        if type(callback) == "function" then callback(name) end
    end
end

function ImmuneList.ChatHidden()
    return C_ChatInfo ~= nil and type(C_ChatInfo.InChatMessagingLockdown) == "function"
        and Plain(C_ChatInfo.InChatMessagingLockdown) == true
end

function ImmuneList.Ask()
    if ImmuneList.ChatHidden() or Now() - lastAsk < 1 then return false end
    lastAsk = Now()
    local serial = targetSerial
    return ImmuneList.Request(function(name)
        if serial ~= targetSerial then return end
        for _, fn in ipairs(listeners) do fn(name) end
    end)
end

local function Learn()
    if Plain(UnitExists, "target") ~= true or Plain(UnitCanAttack, "player", "target") ~= true then return end
    if ImmuneList.TargetName() or type(wanted) ~= "function" or not wanted() then return end
    ImmuneList.Ask()
end

function ImmuneList.Resolve()
    local now = Now()
    for token, req in pairs(requests) do
        if req.expiresAt < now then requests[token] = nil end
    end
    for lineId, expiresAt in pairs(lines) do
        if expiresAt < now then
            lines[lineId] = nil
        elseif C_ChatInfo and C_ChatInfo.GetChatLineText and C_ChatInfo.GetChatLineSenderGUID then
            local text = Plain(C_ChatInfo.GetChatLineText, lineId)
            local senderGuid = Plain(C_ChatInfo.GetChatLineSenderGUID, lineId)
            if type(text) == "string" and type(senderGuid) == "string" then
                lines[lineId] = nil
                local token, name = Core.ParseImmuneWhisper(text)
                if token and name then Apply(token, name, senderGuid) end
            end
        end
    end
end

local function QueueResolve()
    if queued or (not next(lines) and not next(requests)) then return end
    queued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, function() queued = false; ImmuneList.Resolve() end)
    else
        queued = false
        ImmuneList.Resolve()
    end
end

function ImmuneList.Filter(_, _, text, sender, ...)
    if not (type(text) == "string" and not IsSecret(text) and Core.IsImmuneWhisperText(text)) then
        local lineId = select(9, ...)
        if type(lineId) ~= "number" or IsSecret(lineId) then return false end
        if not Core.IsImmuneWhisperText(Plain(C_ChatInfo and C_ChatInfo.GetChatLineText, lineId)) then return false end
    end
    local guid = select(10, ...)
    local playerGuid = Plain(UnitGUID, "player")
    if type(guid) == "string" and not IsSecret(guid) and playerGuid and guid ~= playerGuid then return false end
    return true
end

local frame

function ImmuneList.Init()
    if frame then return end
    frame = CreateFrame("Frame")
    for _, event in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "ADDON_RESTRICTION_STATE_CHANGED",
        "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    frame:SetScript("OnEvent", function(_, event, ...)
        if event == "PLAYER_TARGET_CHANGED" then
            ImmuneList.TargetChanged()
            if C_Timer and C_Timer.After then C_Timer.After(0, Learn) else Learn() end
            return
        elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
            local unit = ...
            if type(unit) == "string" and not IsSecret(unit) then
                local name = event == "NAME_PLATE_UNIT_ADDED" and Plain(UnitName, unit) or nil
                plateNames[unit] = GoodName(name) and name or nil
            end
            return
        end
        if event == "ADDON_RESTRICTION_STATE_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
            QueueResolve()
            return
        end
        local text = ...
        local lineId = select(11, ...)
        local senderGuid = select(12, ...)
        if type(text) == "string" and not IsSecret(text) and type(senderGuid) == "string" and not IsSecret(senderGuid) then
            local token, name = Core.ParseImmuneWhisper(text)
            if token and name then Apply(token, name, senderGuid) end
        elseif next(requests) and type(lineId) == "number" and not IsSecret(lineId) then
            local count = 0
            for _ in pairs(lines) do count = count + 1 end
            if count < 32 then lines[lineId] = Now() + Core.IMMUNE_WHISPER_TTL end
        end
    end)
    local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if type(addFilter) == "function" then
        for _, event in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM" }) do
            if type(securecall) == "function" then securecall(addFilter, event, ImmuneList.Filter)
            else addFilter(event, ImmuneList.Filter) end
        end
    end
end
