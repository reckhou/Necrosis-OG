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
local Core = ns.Core or {}
ns.Core = Core

local function isNumber(value) return type(value) == "number" and value == value end
Core.IsNumber = Core.IsNumber or isNumber

if not Core.Copy then
    local function copy(value)
        if type(value) ~= "table" then return value end
        local result = {}
        for key, inner in pairs(value) do result[key] = copy(inner) end
        return result
    end
    Core.Copy = copy
end

Core.TIMER_RESIST_WINDOW = Core.TIMER_RESIST_WINDOW or 1.5
Core.LATENCY_STEP = Core.LATENCY_STEP or 0.05
Core.LATENCY_MAX = Core.LATENCY_MAX or 1
Core.LATENCY_CHECK_SECONDS = Core.LATENCY_CHECK_SECONDS or 10
Core.FLASH_LEAD_SECONDS = Core.FLASH_LEAD_SECONDS or 5

Core.WRACK_DURATION = Core.WRACK_DURATION or 6
Core.WRACK_TICK = Core.WRACK_TICK or 1
Core.WRACK_GCD_FALLBACK = Core.WRACK_GCD_FALLBACK or 1.5
Core.WRACK_MIN_BREAK_TICKS = Core.WRACK_MIN_BREAK_TICKS or 2

Core.PREP_LEAD_SECONDS = Core.PREP_LEAD_SECONDS or 2.0
Core.PREP_COLOUR = Core.PREP_COLOUR or { 0.72, 0.35, 1.0 }
Core.PREP_ALPHA_MIN = Core.PREP_ALPHA_MIN or 0.15
Core.PREP_ALPHA_MAX = Core.PREP_ALPHA_MAX or 0.55
Core.DIM_COLOUR = Core.DIM_COLOUR or { 0.12, 0.04, 0.24 }
Core.DIM_ALPHA = Core.DIM_ALPHA or 0.55
Core.DIM_LIGHTUP_LEAD = Core.DIM_LIGHTUP_LEAD or 2.0
Core.RING_TEXTURE = Core.RING_TEXTURE or "Interface\\AddOns\\SmartRotation\\Assets\\PrepSquare.tga"
Core.RING_COLOUR = Core.RING_COLOUR or { 0.85, 0.45, 1.0 }
Core.RING_SIZE_MULT = Core.RING_SIZE_MULT or 2.0
Core.RING_ALPHA_MIN = Core.RING_ALPHA_MIN or 0.45
Core.RING_ALPHA_MAX = Core.RING_ALPHA_MAX or 1.0
Core.BLING_TEXTURE = Core.BLING_TEXTURE or "Interface\\Cooldown\\star4"
Core.BLING_COLOUR = Core.BLING_COLOUR or { 0.85, 0.95, 1.0 }
Core.BLING_SCALE = Core.BLING_SCALE or 2.2
Core.BLING_ALPHA_MAX = Core.BLING_ALPHA_MAX or 1.0
Core.BLING_IN_SECONDS = Core.BLING_IN_SECONDS or 0.10
Core.BLING_OUT_SECONDS = Core.BLING_OUT_SECONDS or 0.45
Core.BLING_DEGREES = Core.BLING_DEGREES or -120
Core.BLING_FLASH_ALPHA = Core.BLING_FLASH_ALPHA or 0.65
Core.BLING_DEBOUNCE = Core.BLING_DEBOUNCE or 0.4

function Core.LatencySeconds(ms)
    if not isNumber(ms) or ms <= 0 then return 0 end
    local steps = math.ceil(math.min(ms / 1000, Core.LATENCY_MAX) / Core.LATENCY_STEP - 1e-9)
    return steps * Core.LATENCY_STEP
end

function Core.AddLatency(lead, latency)
    if not isNumber(lead) or lead <= 0 then return lead end
    return lead + (latency or 0)
end

function Core.PrepAlpha(secondsLeft, lead)
    if not isNumber(secondsLeft) or not isNumber(lead) or lead <= 0 then return nil end
    if secondsLeft <= 0 or secondsLeft > lead then return nil end
    local progress = 1 - secondsLeft / lead
    return Core.PREP_ALPHA_MIN + (Core.PREP_ALPHA_MAX - Core.PREP_ALPHA_MIN) * progress
end

Core.TIMER_IMMUNE_WINDOW = Core.TIMER_IMMUNE_WINDOW or 0.5
Core.RESIST_TEXTS = Core.RESIST_TEXTS or { MISS = true, RESIST = true, IMMUNE = true, EVADE = true }

function Core.IsResist(action, school)
    return Core.RESIST_TEXTS[action] == true and school ~= 1
end

Core.DOT_RESIST_WINDOW = Core.DOT_RESIST_WINDOW or 0.5

Core.DOT_SCHOOLS = Core.DOT_SCHOOLS or { bane = 32, corruption = 32, siphonLife = 32, immolate = 4 }

function Core.SchoolMatchesDot(familyKey, school)
    local mask = Core.DOT_SCHOOLS[familyKey]
    if not mask then return true end
    if type(school) ~= "number" then return false end
    return math.floor(school / mask) % 2 == 1
end

Core.DIRECT_SPELL_SCHOOLS = Core.DIRECT_SPELL_SCHOOLS or {
    shadowBolt = 32, shadowburn = 32, wrack = 32,
    searingPain = 4, incinerate = 4, conflagrate = 4, soulFire = 4,
}
Core.DIRECT_SPELL_WINDOW = Core.DIRECT_SPELL_WINDOW or 2

function Core.DirectSpellSchool(spellID)
    for key, school in pairs(Core.DIRECT_SPELL_SCHOOLS) do
        for _, id in ipairs(Core.SPELLS and Core.SPELLS[key] or {}) do
            if id == spellID then return school end
        end
    end
    return nil
end

function Core.OwnSpellInFlight(familyKey, directSchool, directAt, dotAt)
    if type(directSchool) ~= "number" or type(directAt) ~= "number" or type(dotAt) ~= "number" then return false end
    local mask = Core.DOT_SCHOOLS[familyKey]
    if not mask or math.floor(directSchool / mask) % 2 ~= 1 then return false end
    return dotAt >= directAt and dotAt - directAt <= Core.DIRECT_SPELL_WINDOW
end

Core.IMMUNE_OTHER_WINDOW = Core.IMMUNE_OTHER_WINDOW or 1

Core.IMMUNE_CONFIRM_DELAY = Core.IMMUNE_CONFIRM_DELAY or 0.3

Core.ITEM_IMMUNE_HOLD = Core.ITEM_IMMUNE_HOLD or 15

Core.ITEM_IMMUNE_SAME_MOMENT = Core.ITEM_IMMUNE_SAME_MOMENT or 0.1
Core.TRAVEL_SPELLS = Core.TRAVEL_SPELLS or { "shadowBolt", "soulFire", "incinerate" }

function Core.OtherSpellWindow(spellID)
    for _, key in ipairs(Core.TRAVEL_SPELLS) do
        for _, id in ipairs(Core.SPELLS and Core.SPELLS[key] or {}) do
            if id == spellID then return Core.DIRECT_SPELL_WINDOW end
        end
    end
    return Core.IMMUNE_OTHER_WINDOW
end

function Core.ImmuneGuarded(otherAt, otherWindow, dotAt)
    if type(otherAt) ~= "number" or type(otherWindow) ~= "number" or type(dotAt) ~= "number" then return false end
    return dotAt >= otherAt and dotAt - otherAt <= otherWindow
end

function Core.IsDotResist(action, school, familyKey)
    if action == "EVADE" then return true end
    if Core.RESIST_TEXTS[action] ~= true or school == 1 then return false end
    if familyKey == nil then return true end
    return Core.SchoolMatchesDot(familyKey, school)
end

function Core.IsImmuneText(action)
    return action == "IMMUNE"
end

function Core.NpcIdFromGuid(guid)
    if type(guid) ~= "string" then return nil end
    local id = guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    return id and tonumber(id) or nil
end

function Core.ImmuneKeys(guid, name)
    local keys = {}
    local id = Core.NpcIdFromGuid(guid)
    if id then keys[#keys + 1] = "npc:" .. id end
    if type(name) == "string" and name ~= "" then keys[#keys + 1] = "name:" .. name end
    return keys
end

function Core.ImmuneHasNames(db)
    for key in pairs(type(db) == "table" and type(db.immune) == "table" and db.immune or {}) do
        if type(key) == "string" and key:sub(1, 5) == "name:" then return true end
    end
    return false
end

Core.SHARED_VERSION = 2

function Core.MigrateShared(db)
    if db.version ~= Core.SHARED_VERSION then db.immune = nil end
    db.version = Core.SHARED_VERSION
    if type(db.immune) ~= "table" then db.immune = {} end
    return db
end

local function ImmuneTable(db)
    if type(db) ~= "table" then return nil end
    if type(db.immune) ~= "table" then db.immune = {} end
    return db.immune
end

function Core.ImmuneKnown(db, keys)
    local set, list = {}, ImmuneTable(db)
    if not list then return set end
    for _, key in ipairs(keys or {}) do
        for family in pairs(list[key] or {}) do set[family] = true end
    end
    return set
end

function Core.ImmuneSave(db, keys, familyKey)
    local list = ImmuneTable(db)
    if not list or not familyKey then return false end
    local changed = false
    for _, key in ipairs(keys or {}) do
        list[key] = list[key] or {}
        if not list[key][familyKey] then list[key][familyKey] = true; changed = true end
    end
    return changed
end

function Core.ImmuneForget(db, keys, familyKey)
    local list = ImmuneTable(db)
    if not list then return false end
    local changed = false
    for _, key in ipairs(keys or {}) do
        if list[key] and list[key][familyKey] then
            list[key][familyKey] = nil
            changed = true
            if next(list[key]) == nil then list[key] = nil end
        end
    end
    return changed
end

function Core.ImmuneLines(db)
    local lines, list = {}, ImmuneTable(db)
    if not list then return lines end
    for key, families in pairs(list) do
        local names = {}
        for family in pairs(families) do names[#names + 1] = family end
        table.sort(names)
        if #names > 0 then lines[#lines + 1] = key .. ": " .. table.concat(names, ", ") end
    end
    table.sort(lines)
    return lines
end

Core.IMMUNE_WHISPER_PREFIX = "[Necrosis OG] Immunity recorded:"
Core.IMMUNE_WHISPER_MARK = "Immunity recorded"
Core.IMMUNE_WHISPER_TAG = "NOG"
Core.IMMUNE_WHISPER_TTL = 600

local function Pattern()
    return "^" .. (Core.IMMUNE_WHISPER_PREFIX:gsub("%p", "%%%0")) .. " (.+) %(automatic, please ignore " .. Core.IMMUNE_WHISPER_TAG .. "#(%d+)%)$"
end

local function PlainImmuneText(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", ""))
end

function Core.FormatImmuneWhisper(token)
    return Core.IMMUNE_WHISPER_PREFIX .. " %t (automatic, please ignore " .. Core.IMMUNE_WHISPER_TAG .. "#" .. tostring(token) .. ")"
end

function Core.IsImmuneWhisperText(text)
    if type(text) ~= "string" then return false end
    text = PlainImmuneText(text)
    return text:find(Core.IMMUNE_WHISPER_MARK, 1, true) ~= nil
        or text:find("%f[%w]" .. Core.IMMUNE_WHISPER_TAG .. "%s*#%s*%d") ~= nil
end

function Core.ParseImmuneWhisper(text)
    if type(text) ~= "string" then return nil, nil end
    local name, token = PlainImmuneText(text):match(Pattern())
    if not name then return nil, nil end
    while true do
        local rest = name:match("^%s*{[rR][tT][1-8]}%s*(.*)$")
        if not rest then break end
        name = rest
    end
    if name == "" or name:find("%%t") or name:find("[|\r\n]") then return nil, nil end
    return token, name
end

Core.DURATION_WORDS = Core.DURATION_WORDS or {
    { word = "sec", seconds = 1 }, { word = "sek", seconds = 1 }, { word = "seg", seconds = 1 },
    { word = "s", seconds = 1, whole = true },
    { word = "min", seconds = 60 },
    { word = "сек", seconds = 1 }, { word = "мин", seconds = 60 },
    { word = "초", seconds = 1 }, { word = "분", seconds = 60 },
    { word = "秒", seconds = 1 }, { word = "分钟", seconds = 60 }, { word = "分鐘", seconds = 60 },
}

local function LowerASCII(text) return (string.gsub(text, "[A-Z]", string.lower)) end
local function IsLatin(word) return string.find(word, "[\128-\255]") == nil end

function Core.AddDurationWord(format, seconds)
    if type(format) ~= "string" or not isNumber(seconds) then return end
    local word = string.gsub(format, "%%[%d%.]*[dfF]", "")
    word = LowerASCII((string.gsub(string.gsub(word, "\194\160", ""), "[ \t\r\n%.:]", "")))
    if word == "" then return end
    for _, entry in ipairs(Core.DURATION_WORDS) do
        if entry.word == word then return end
    end
    local latin = IsLatin(word)
    if latin and string.find(word, "[^a-z]") then return end
    table.insert(Core.DURATION_WORDS, { word = word, seconds = seconds, whole = latin and #word < 3 or nil })
end

local SPACES = { "\194\160", "\226\128\175", "\226\128\137", "\226\128\139" }

local function SkipSpaces(text, at)
    while true do
        local plain = string.match(text, "^[ \t\r\n]+", at)
        if plain then
            at = at + #plain
        else
            local moved = false
            for _, space in ipairs(SPACES) do
                if string.sub(text, at, at + #space - 1) == space then at, moved = at + #space, true; break end
            end
            if not moved then return at end
        end
    end
end

local function UnitAt(text, at)
    local lower = LowerASCII(string.sub(text, at, at + 23))
    local letters = string.match(lower, "^[a-z]*")
    for _, entry in ipairs(Core.DURATION_WORDS) do
        local word = entry.word
        if IsLatin(word) then
            if (entry.whole and letters == word) or (not entry.whole and string.sub(letters, 1, #word) == word) then
                return entry.seconds
            end
        elseif string.sub(lower, 1, #word) == word then
            return entry.seconds
        end
    end
    return nil
end

function Core.DurationsIn(description)
    local found = {}
    if type(description) ~= "string" then return found end
    for number, after in string.gmatch(description, "(%d+[%.,]?%d*)()") do
        local unit = UnitAt(description, SkipSpaces(description, after))
        local value = unit and tonumber((string.gsub(string.gsub(number, ",", "."), "%.$", "")))
        if value and value > 0 then found[#found + 1] = value * unit end
    end
    return found
end

function Core.ParseSpellLength(description)
    return Core.DurationsIn(description)[1]
end

function Core.ParseDebuffLength(description)
    local best
    for _, seconds in ipairs(Core.DurationsIn(description)) do
        if not best or seconds > best then best = seconds end
    end
    return best
end

Core.GRADIENT_HEADING = Core.GRADIENT_HEADING or {
    { 0xC0, 0x50, 0xFF }, { 0xE0, 0x50, 0xFF }, { 0xFF, 0x66, 0xF0 }, { 0xFF, 0x99, 0xF5 }, { 0xFF, 0xC4, 0xFF },
}
Core.GRADIENT_TITLE = Core.GRADIENT_TITLE or {
    { 0xFF, 0x00, 0xFF }, { 0xFF, 0x50, 0xFF }, { 0xFF, 0x99, 0xFF }, { 0xFF, 0xC4, 0xFF }, { 0xFF, 0xE2, 0xFF },
}
Core.GRADIENT_SPAN = Core.GRADIENT_SPAN or 9

if not Core.ColourAt then
    function Core.ColourAt(points, x)
        local first, last = points[1], points[#points]
        if x <= first[1] then return first[2], first[3], first[4] end
        if x >= last[1] then return last[2], last[3], last[4] end
        for i = 2, #points do
            local a, b = points[i - 1], points[i]
            if x <= b[1] then
                local t = (x - a[1]) / (b[1] - a[1])
                return a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t
            end
        end
        return last[2], last[3], last[4]
    end
end

if not Core.Gradient then
    local function GradientPoints(stops)
        local points = {}
        for i, stop in ipairs(stops) do
            points[i] = { #stops > 1 and (i - 1) / (#stops - 1) or 0, stop[1], stop[2], stop[3] }
        end
        return points
    end

    function Core.Gradient(text, stops, span, perCode)
        local letters = {}
        for letter in string.gmatch(text, "[%z\1-\127\194-\244][\128-\191]*") do letters[#letters + 1] = letter end
        local count = 0
        for _, letter in ipairs(letters) do
            if letter ~= " " then count = count + 1 end
        end
        if count == 0 then return text end
        local points = GradientPoints(stops)
        local out, place, last = {}, 0, nil
        for _, letter in ipairs(letters) do
            if letter ~= " " then
                local x = 0
                if count > 1 then
                    local run = math.min(count, span or Core.GRADIENT_SPAN) - 1
                    local block = (perCode and perCode > 1) and math.floor(place / perCode) * perCode or place
                    local at = block % (2 * run)
                    if at > run then at = 2 * run - at end
                    x = at / run
                end
                local r, g, b = Core.ColourAt(points, x)
                local code = string.format("|cff%02x%02x%02x", math.floor(r + 0.5), math.floor(g + 0.5),
                    math.floor(b + 0.5))
                if code ~= last then
                    out[#out + 1] = code
                    last = code
                end
                place = place + 1
            end
            out[#out + 1] = letter
        end
        out[#out + 1] = "|r"
        return table.concat(out)
    end
end

if not Core.SplitCommand then
    function Core.SplitCommand(message)
        if type(message) ~= "string" then return "", "" end
        local command, rest = message:match("^%s*(%S*)%s*(.-)%s*$")
        return (command or ""):lower(), rest or ""
    end
end
