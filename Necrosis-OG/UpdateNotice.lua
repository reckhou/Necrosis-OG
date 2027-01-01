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
local IsSecret, Plain, InCombat = ns.Game.IsSecret, ns.Game.Plain, ns.Game.InCombat

local PREFIX = "NOGSR"
local TAG = "NOG"
local OTHER = "SmartRotation"
local PROMOTE_TEXT = "PROMOTE_SMART_ROTATION"
local PROMOTE_DAYS = 3
local NOTICE_DAYS = 1
local CHANNEL_NAME = "NOGSRVersion"
local CHANNEL_SEND_DELAY = 2
local WITNESSES = 2
local MIN_LEVEL = 10
local CLAIMS_KEPT = 5

local BLOCKED = {}
local LOGIN_DELAY = 10
local GROUP_DELAY = 3
local ANSWER_DELAY = { 2, 8 }
local ANSWER_GAP = 60
local PING_GAP = 10
local PING_QUESTION = "PING:2"
local PING_DELAY = { 1, 8 }
local USE_QUESTION = "USE?:1"
local USE_DELAY = { 1, 30 }

local USE_AGAIN = 900
local USE_EXPIRES = 600
local USE_RETRY = 5
local CHANNELS = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true, CHANNEL = true }
local PING_CHANNELS = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true, CHANNEL = true, WHISPER = true }

local Notice = {}
ns.UpdateNotice = Notice

local told
local grouped, ready = false, false
local pending = {}
local answerDue = {}
local lastAnswer = {}
local lastPing = {}
local pongDue, pongAt = false, nil
local heardFrom = {}
local useWaiting
local useSentAt

local function Account()
    if type(NecrosisOGNewsDB) ~= "table" then NecrosisOGNewsDB = {} end
    return NecrosisOGNewsDB
end

local function Newer(version)
    if type(version) ~= "string" or not version:match("^%d+%.%d+%.%d+$") then return false end
    local mine = ns.Version()
    if not Core.NewerRelease(version, mine) then return false end
    local major, myMajor = tonumber(version:match("^(%d+)")), tonumber(mine:match("^(%d+)"))
    return myMajor ~= nil and major <= myMajor + 1
end

local BANNER_SECONDS, BANNER_FADE = 10, 1
local BANNER_MAX = 4

local function TwoLines(message)
    local best, bestEnd, nextStart
    local function Consider(stop, start)
        if start <= #message and (not best or math.abs(stop - #message / 2) < best) then
            best, bestEnd, nextStart = math.abs(stop - #message / 2), stop, start
        end
    end
    for stop, start in message:gmatch("[%.!]()%s+()") do Consider(stop - 1, start) end
    for start in message:gmatch("。()") do Consider(start - 1, start) end
    if not bestEnd then return message end
    return message:sub(1, bestEnd) .. "\n" .. message:sub(nextStart)
end

local function Banner(message)
    if ns.Dead and ns.Dead() then return end
    local banner = _G.NOGSRNoticeBanner
    if not banner then
        banner = CreateFrame("Frame", "NOGSRNoticeBanner", UIParent)
        banner.lines, banner.shownAt = {}, 0
        banner:SetFrameStrata("HIGH")
        banner:SetSize(1000, 80)
        banner:SetPoint("TOP", 0, -190)
        banner.texts = {}
        banner:SetScript("OnUpdate", function(self)
            local left = self.shownAt + BANNER_SECONDS + BANNER_FADE - GetTime()
            if left <= 0 then
                self.lines = {}
                for _, text in ipairs(self.texts) do text:Hide() end
                self:Hide()
            else
                self:SetAlpha(math.min(1, left / BANNER_FADE))
            end
        end)
    end
    banner.lines[#banner.lines + 1] = ns.Prefixed(TwoLines(message))
    while #banner.lines > BANNER_MAX do table.remove(banner.lines, 1) end
    local above
    for i, line in ipairs(banner.lines) do
        local text = banner.texts[i]
        if not text then
            text = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            text:SetWidth(1000)
            text:SetTextColor(1.0, 0.82, 0.0)
            banner.texts[i] = text
        end
        text:ClearAllPoints()
        if above then text:SetPoint("TOP", above, "BOTTOM", 0, -2) else text:SetPoint("TOP") end
        text:SetText(line)
        text:Show()
        above = text
    end
    for i = #banner.lines + 1, #banner.texts do banner.texts[i]:Hide() end
    banner.shownAt = GetTime()
    banner:SetAlpha(1)
    banner:Show()
end

local function Show(message)
    ns.Print(message)
    Banner(message)
end

local function Tell(version)
    if told and not Core.NewerRelease(version, told) then return end
    local account, now = Account(), Plain(GetServerTime)
    if type(now) == "number" and type(account.toldAt) == "number" and now >= account.toldAt
        and now - account.toldAt < NOTICE_DAYS * 86400 then return end
    told = version
    if type(now) == "number" then account.toldAt = now end
    Show(Text.UPDATE_AVAILABLE:format(version, ns.Version()))
end

local function GroupChannel()
    if Plain(IsInGroup, LE_PARTY_CATEGORY_INSTANCE or 2) == true then return "INSTANCE_CHAT" end
    if Plain(IsInRaid) == true then return "RAID" end
    if Plain(IsInGroup) == true then return "PARTY" end
    return nil
end

local function ChannelNumber()
    local number = Plain(GetChannelName, CHANNEL_NAME)
    return type(number) == "number" and number > 0 and number or nil
end

local function Send(channel)
    if not channel or ns.debugGroup then return end
    if InCombat() then
        pending[channel] = true
        return
    end
    pending[channel] = nil
    local target
    if channel == "CHANNEL" then
        target = ChannelNumber()
        if not target then return end
    end
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, TAG .. ":" .. ns.Version(), channel, target)
end

local function IsOurChannel(name)
    return type(name) == "string" and not IsSecret(name) and name:lower():find(CHANNEL_NAME:lower(), 1, true) ~= nil
end

local function HideNotice(_, _, _, _, _, channelName, _, _, _, _, baseName)
    return IsOurChannel(baseName) or IsOurChannel(channelName)
end

local function JoinChannel()
    if not ChannelNumber() then pcall(JoinTemporaryChannel, CHANNEL_NAME) end
    for window = 1, NUM_CHAT_WINDOWS or 10 do pcall(RemoveChatWindowChannel, window, CHANNEL_NAME) end
    C_Timer.After(CHANNEL_SEND_DELAY, function() Send("CHANNEL") end)
end

local function Vouched()
    local versions = {}
    for _, version in pairs(heardFrom) do versions[#versions + 1] = version end
    if #versions < WITNESSES then return nil end
    table.sort(versions, function(a, b) return Core.NewerRelease(a, b) end)
    return versions[WITNESSES]
end

local function Remember(name, version, channel)
    local account = Account()
    if type(account.claims) ~= "table" then account.claims = {} end
    local claims = account.claims
    for i = #claims, 1, -1 do
        local entry = claims[i]
        if type(entry) ~= "table" or entry.name == name then table.remove(claims, i) end
    end
    claims[#claims + 1] = { name = name, version = version, channel = channel, at = Plain(GetServerTime) }
    table.sort(claims, function(a, b) return Core.NewerRelease(a.version, b.version) end)
    while #claims > CLAIMS_KEPT do table.remove(claims) end
end

local function Plausible(name)
    if Plain(UnitExists, name) ~= true then return true end
    local ok, _, file = pcall(UnitClass, name)
    local level = Plain(UnitLevel, name)
    return ok and file == "WARLOCK" and type(level) == "number" and level >= MIN_LEVEL
end

function Notice.Report()
    local claims = type(Account().claims) == "table" and Account().claims or {}
    if #claims == 0 then return { "No newer versions heard." } end
    local lines = { "Players who sent the highest newer versions (highest first):" }
    for _, entry in ipairs(claims) do
        lines[#lines + 1] = string.format("%s: %s on %s%s", tostring(entry.name), tostring(entry.version),
            tostring(entry.channel), type(entry.at) == "number" and (", " .. date("%Y-%m-%d %H:%M", entry.at)) or "")
    end
    return lines
end

local function MayAsk(sender, what)
    local region = Plain(GetCurrentRegionName)
    if type(region) ~= "string" then return false end
    if Core.MayAskUsage(region, sender, Plain(GetNormalizedRealmName)) then return true end
    local account = Account()
    if type(account.strangers) ~= "table" then account.strangers = {} end
    Core.NoteStranger(account.strangers, sender, what, Plain(GetServerTime) or 0)
    return false
end

local function SendStrangers(number)
    local strangers = Account().strangers
    if type(strangers) ~= "table" then return end
    local message, held = Core.StrangersMessage(TAG, strangers)
    if not message then return end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, message, "CHANNEL", number)
    local results = Enum and Enum.SendAddonMessageResult
    if ok and results and (result == results.Success or result == results.ChannelThrottle) then
        for _ = 1, held do table.remove(strangers, 1) end
    end
end

local function UseWait() return math.random(USE_DELAY[1], USE_DELAY[2]) end

local SendUse

local function SendUseLater(seconds)
    C_Timer.After(seconds, function() SendUse() end)
end

SendUse = function()
    local waiting = useWaiting
    if not waiting then return end
    local now = GetTime()
    if now > waiting.expires then
        useWaiting = nil
        return
    end
    if Plain(C_ChatInfo.InChatMessagingLockdown) == true then
        waiting.held = true
        return
    end
    local message, number = ns.Usage.Message(), ChannelNumber()
    if not (message and number) then
        useWaiting = nil
        return
    end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, message, "CHANNEL", number)
    local results = Enum and Enum.SendAddonMessageResult
    if ok and results and not waiting.retried and result == results.AddonMessageThrottle then
        waiting.retried = true
        SendUseLater(USE_RETRY)
        return
    end
    useWaiting, useSentAt = nil, now
    SendStrangers(number)
end

local function AskedUse()
    local now = GetTime()
    if useWaiting and now <= useWaiting.expires then return end
    if useSentAt and now - useSentAt < USE_AGAIN then return end
    useWaiting = { expires = now + USE_EXPIRES }
    SendUseLater(UseWait())
end

local function UseFree()
    if useWaiting and useWaiting.held then
        useWaiting.held = nil
        SendUseLater(UseWait())
    end
end

local function PongOnChannel()
    if pongDue or (pongAt and GetTime() - pongAt < PING_GAP) then return end
    pongDue = true
    C_Timer.After(math.random(PING_DELAY[1], PING_DELAY[2]), function()
        pongDue = false
        local number = ChannelNumber()
        if not number or Plain(C_ChatInfo.InChatMessagingLockdown) == true then return end
        pongAt = GetTime()
        pcall(C_ChatInfo.SendAddonMessage, PREFIX, "PONG:" .. TAG .. ":" .. ns.Version(), "CHANNEL", number)
    end)
end

local function Heard(text, channel, sender)
    if IsSecret(text) or IsSecret(channel) or IsSecret(sender) then return end
    if type(text) ~= "string" or type(sender) ~= "string" then return end
    if BLOCKED[sender] or BLOCKED[Ambiguate(sender, "none")] then return end
    if text == USE_QUESTION then
        if channel == "CHANNEL" and ns.Usage and MayAsk(sender, "U") then AskedUse() end
        return
    end
    if (text == "PING" or text == PING_QUESTION) and PING_CHANNELS[channel] then
        if ns.Usage and not MayAsk(sender, "V") then return end
        if channel == "CHANNEL" then return PongOnChannel() end
        if Plain(C_ChatInfo.InChatMessagingLockdown) == true then return end
        local now = GetTime()
        if lastPing[sender] and now - lastPing[sender] < PING_GAP then return end
        lastPing[sender] = now
        pcall(C_ChatInfo.SendAddonMessage, PREFIX, "PONG:" .. TAG .. ":" .. ns.Version(), "WHISPER", sender)
        return
    end
    if not CHANNELS[channel] then return end
    local tag, version = text:match("^(%u+):(%d+%.%d+%.%d+)$")
    if tag ~= TAG then return end
    text = version
    local me = Plain(UnitName, "player")
    if me and Ambiguate(sender, "none") == me then return end
    local mine = ns.Version()
    if Newer(text) then
        local name = Ambiguate(sender, "none")
        if not Plausible(name) then return end
        Remember(sender, text, channel)
        if not Core.NewerRelease(heardFrom[name], text) then heardFrom[name] = text end
        local vouched = Vouched()
        if vouched then
            local account = Account()
            if not Core.NewerRelease(account.newest, vouched) then account.newest = vouched end
            Tell(account.newest)
        end
    end
    if not Core.NewerRelease(mine, text) then
        answerDue[channel] = nil
        return
    end
    local now = GetTime()
    if answerDue[channel] or (lastAnswer[channel] and now - lastAnswer[channel] < ANSWER_GAP) then return end
    answerDue[channel] = true
    C_Timer.After(math.random(ANSWER_DELAY[1], ANSWER_DELAY[2]), function()
        if not answerDue[channel] then return end
        answerDue[channel] = nil
        lastAnswer[channel] = GetTime()
        Send(channel)
    end)
end

local function Promote(account)
    if Core.IsRetail and Core.IsRetail() then return end
    local exists = Plain(C_AddOns and C_AddOns.DoesAddOnExist, OTHER)
    local now = Plain(GetServerTime)
    if exists ~= false or type(now) ~= "number" then return end
    if type(account.promoted) ~= "number" or now - account.promoted >= PROMOTE_DAYS * 86400 then
        account.promoted = now
        ns.Print(Text[PROMOTE_TEXT])
    end
end

local function LoggedIn()
    local account = Account()
    Promote(account)
    if account.newest ~= nil and not Newer(account.newest) then account.newest = nil end
    if account.newest then Tell(account.newest) end
    if Plain(IsInGuild) == true then Send("GUILD") end
    JoinChannel()
    ready = true
    grouped = GroupChannel() ~= nil
    if grouped then Send(GroupChannel()) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        local ok, _, class = pcall(UnitClass, "player")
        if not ok or class ~= "WARLOCK" or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
            self:UnregisterAllEvents()
            return
        end
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
        if type(ChatFrame_AddMessageEventFilter) == "function" then
            ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE", HideNotice)
            ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE_USER", HideNotice)
        end
        self:RegisterEvent("CHAT_MSG_ADDON")
        self:RegisterEvent("GROUP_ROSTER_UPDATE")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        if ns.Usage then pcall(self.RegisterEvent, self, "ADDON_RESTRICTION_STATE_CHANGED") end
        C_Timer.After(LOGIN_DELAY, LoggedIn)
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        if prefix == PREFIX then Heard(text, channel, sender) end
    elseif event == "GROUP_ROSTER_UPDATE" and ready then
        local channel = GroupChannel()
        if channel and not grouped then
            C_Timer.After(GROUP_DELAY, function() Send(GroupChannel()) end)
        end
        grouped = channel ~= nil
    elseif event == "PLAYER_REGEN_ENABLED" then
        for channel in pairs(pending) do Send(channel) end
        UseFree()
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        UseFree()
    end
end)

local testHook = {
    Hear = function(channel, senders, version, raw)
        local major = ns.Version():match("^(%d+)%.%d+")
        if not major then return false end
        version = version or ((tonumber(major) + 1) .. ".99.99")
        local account = Account()
        local saved, claims, savedAt = account.newest, account.claims, account.toldAt
        account.toldAt = nil
        told, heardFrom = nil, {}
        for _, sender in ipairs(senders) do Heard(raw and version or (TAG .. ":" .. version), channel, sender) end
        account.newest, account.claims, account.toldAt = saved, claims, savedAt
        local shown = told ~= nil
        told, heardFrom = nil, {}
        return shown
    end,
    Promote = function() ns.Print(Text[PROMOTE_TEXT]) end,
}

local probe = CreateFrame("Frame")
probe:RegisterEvent("PLAYER_LOGIN")
probe:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if Plain(C_AddOns and C_AddOns.IsAddOnLoaded, "NOGProbe") then _G.NecrosisOG_UpdateNoticeTest = testHook end
end)
