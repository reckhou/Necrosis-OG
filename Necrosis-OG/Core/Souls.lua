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

Core.SOUL_CAP = 300
Core.SOUL_CAPTURE_GRACE = 3
Core.SOUL_SPEND_WINDOW = 2
Core.SOUL_SUMMON_SPEND_WINDOW = 120
Core.SOUL_SHADOWBURN_REFUND = 8
Core.SOUL_BOSS_TIMING_STOP = 5
Core.SOUL_BOSS_TIMING_SHARD = 8
Core.SOUL_BOSS_LATE_SHARD = 10
Core.SOUL_BAG_DEBOUNCE = 0.1
Core.SOUL_WHISPER_PREFIX = "[Necrosis OG] Soul recorded:"
Core.SOUL_WHISPER_MARK = "Soul recorded"
Core.SOUL_WHISPER_TAG = "NOG"
Core.SOUL_WHISPER_TTL = 600
Core.SOUL_PITY_CAPS = { green = 11, yellow = 11, orange = 6, red = 3, skull = 3 }
Core.SOUL_PVP_PITY_CAPS = { yellow = 13, orange = 4, red = 3, skull = 2 }

Core.SOUL_TIERS = { "unknown", "common", "uncommon", "rare", "epic", "legendary" }
Core.SOUL_TIER_RANK = { unknown = 0, common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 }
Core.SOUL_TIER_QUALITY = { unknown = 1, common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 }

Core.SOUL_TIER_COLOR = {
    unknown   = { 1.00, 1.00, 1.00 },
    common    = { 1.00, 1.00, 1.00 },
    uncommon  = { 0.12, 1.00, 0.00 },
    rare      = { 0.00, 0.44, 0.87 },
    epic      = { 0.64, 0.21, 0.93 },
    legendary = { 1.00, 0.50, 0.00 },
}

Core.SOUL_TIER_HEX = {}
for tier, c in pairs(Core.SOUL_TIER_COLOR) do
    Core.SOUL_TIER_HEX[tier] = string.format("|cff%02x%02x%02x",
        math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5))
end

local orbColor = Core.ORB_COLOR or { 0.71, 0.42, 1.0 }
Core.SOUL_WISP_COLOR = {
    unknown   = orbColor,
    common    = orbColor,
    uncommon  = { 0.30, 1.00, 0.30 },
    rare      = { 0.25, 0.85, 1.00 },
    epic      = { 1.00, 0.31, 0.85 },
    legendary = { 1.00, 0.69, 0.13 },
}

Core.SOUL_WISP_COUNT = {
    unknown   = 3,
    common    = 3,
    uncommon  = 3,
    rare      = 4,
    epic      = 5,
    legendary = 6,
}

Core.SOUL_SPENDER_SPELLS = {
    createHealthstone = "healthstone",
    createSoulstone   = "soulstone",
    voidwalker        = "demon",
    succubus          = "demon",
    incubus           = "demon",
    felhunter         = "demon",
    ritualOfSummoning = "summon",
    soulFire          = "spell",
    createFirestone   = "firestone",
    createSpellstone  = "spellstone",
    shadowburn        = "shadowburn",
}

local function BuildSpellMap(keys)
    local map = {}
    if not Core.SPELLS then return map end
    for key, kind in pairs(keys) do
        for _, id in ipairs(Core.SPELLS[key] or {}) do map[id] = kind end
    end
    return map
end

local drainSoulIds, summonImpIds, spenderIds

local function EnsureSpellMaps()
    if drainSoulIds then return end
    drainSoulIds = BuildSpellMap({ drainSoul = true })
    summonImpIds = BuildSpellMap({ imp = true })
    spenderIds = BuildSpellMap(Core.SOUL_SPENDER_SPELLS)
end

function Core.IsDrainSoul(spellId)
    EnsureSpellMaps()
    return drainSoulIds[spellId] == true
end

function Core.IsSummonImp(spellId)
    EnsureSpellMaps()
    return summonImpIds[spellId] == true
end

function Core.SoulSpenderKind(spellId)
    EnsureSpellMaps()
    return spenderIds[spellId]
end

function Core.SoulDifficulty(playerLevel, victimLevel, trivialRange)
    if type(victimLevel) ~= "number" then return "yellow" end
    if victimLevel < 0 then return "skull" end
    if type(playerLevel) ~= "number" or playerLevel <= 0 then return "yellow" end
    local delta = victimLevel - playerLevel
    if delta >= 5 then return "red" end
    if delta >= 3 then return "orange" end
    if delta >= -4 then return "yellow" end
    if -delta <= (type(trivialRange) == "number" and trivialRange or 7) then return "green" end
    return "grey"
end

function Core.SoulLevelDelta(playerLevel, victimLevel)
    if type(victimLevel) ~= "number" then return nil end
    if victimLevel < 0 then return "skull" end
    if type(playerLevel) ~= "number" or playerLevel <= 0 then return nil end
    return victimLevel - playerLevel
end

local CREATURE_BASE = {
    normal    = { "common", "uncommon" },
    elite     = { "uncommon", "rare" },
    rare      = { "rare", "epic" },
    rareelite = { "rare", "epic" },
}

local CREATURE_UPGRADE_CHANCE = {
    grey   = 0,
    green  = 1 / 7,
    yellow = 1 / 7,
    orange = 1 / 3,
    red    = 1 / 2,
    skull  = 1 / 2,
}

local CREATURE_DOUBLE_CHANCE = {
    grey   = 0,
    green  = 1 / 20,
    yellow = 1 / 20,
    orange = 1 / 6,
    red    = 1 / 4,
    skull  = 1 / 4,
}

local CREATURE_LADDER = { "common", "uncommon", "rare", "epic" }
local CREATURE_LADDER_INDEX = { common = 1, uncommon = 2, rare = 3, epic = 4 }

local PLAYER_ROLLS = {
    yellow = { 0.60, 0.90 },
    orange = { 0.40, 0.80 },
    red    = { 0.20, 0.70 },
    skull  = { 0.00, 0.50 },
}

function Core.SoulRollTierWithPity(info, pityState, random)
    if type(info) ~= "table" then return "unknown" end
    local rand = random or math.random
    local boss = info.boss
    if boss == "raid" or boss == "world" or boss == "general" then return "legendary" end
    if boss == "dungeon" then return "epic" end

    local diff = info.difficulty
    if not CREATURE_UPGRADE_CHANCE[diff] and diff ~= "grey" and diff ~= "green" then diff = "yellow" end

    if info.kind == "player" then
        if diff == "grey" then return "common" end
        if diff == "green" then return "uncommon" end
        local cuts = PLAYER_ROLLS[diff] or PLAYER_ROLLS.yellow
        local upChance = 1 - cuts[1]
        local cap = Core.SOUL_PVP_PITY_CAPS[diff] or Core.SOUL_PVP_PITY_CAPS.yellow
        local step = 1 / cap
        local p = (type(pityState) == "table" and type(pityState.pvpPity) == "number") and pityState.pvpPity or 0
        local tier
        if type(pityState) == "table" and (p + step + 1e-9) >= 1.0 then
            local epicShare = (cuts[2] - cuts[1]) / upChance
            tier = (rand() < epicShare) and "epic" or "legendary"
            pityState.pvpPity = 0
        else
            local r = rand()
            if r < cuts[1] then
                tier = "rare"
                if type(pityState) == "table" then pityState.pvpPity = p + step end
            elseif r < cuts[2] then
                tier = "epic"
                if type(pityState) == "table" then pityState.pvpPity = 0 end
            else
                tier = "legendary"
                if type(pityState) == "table" then pityState.pvpPity = 0 end
            end
        end
        return tier
    end

    if info.kind == "creature" then
        local rank = info.rank
        if rank == "worldboss" then return "legendary" end
        if not rank or rank == "" or rank == "trivial" or rank == "minus" then
            rank = info.inInstance and "elite" or "normal"
        end
        local pair = CREATURE_BASE[rank] or CREATURE_BASE.normal
        local chance = CREATURE_UPGRADE_CHANCE[diff] or 1 / 7
        if chance <= 0 then return pair[1] end

        local cap = Core.SOUL_PITY_CAPS[diff] or Core.SOUL_PITY_CAPS.yellow
        local step = 1 / cap
        local p = (type(pityState) == "table" and type(pityState.pity) == "number") and pityState.pity or 0
        local doubled = rand() < (CREATURE_DOUBLE_CHANCE[diff] or 0)
        local upgraded
        if doubled or (type(pityState) == "table" and (p + step + 1e-9) >= 1.0) then
            upgraded = true
        else
            upgraded = rand() < chance
        end
        if upgraded then
            if type(pityState) == "table" then pityState.pity = 0 end
            if doubled then
                return CREATURE_LADDER[math.min(#CREATURE_LADDER, CREATURE_LADDER_INDEX[pair[1]] + 2)]
            end
            return pair[2]
        end
        if type(pityState) == "table" then pityState.pity = p + step end
        return pair[1]
    end

    return "unknown"
end

function Core.SoulRollTier(info, random)
    return Core.SoulRollTierWithPity(info, nil, random)
end

function Core.SoulRaiseTier(record, bossKind)
    if type(record) ~= "table" then return end
    if bossKind then record.boss = bossKind end
    local target = (bossKind == "raid" or bossKind == "world" or bossKind == "general") and "legendary" or "epic"
    local curRank = Core.SOUL_TIER_RANK[record.tier or "unknown"] or 0
    if (Core.SOUL_TIER_RANK[target] or 0) > curRank then
        record.tier = target
    end
end

function Core.NewSoulRecord(info, now, random, pityState)
    info = info or {}
    local rank = info.rank
    if info.kind == "creature" and (not rank or rank == "" or rank == "trivial" or rank == "minus") then
        rank = info.inInstance and "elite" or "normal"
    end
    return {
        name     = type(info.name) == "string" and info.name ~= "" and info.name or nil,
        kind     = info.kind or "unknown",
        level    = type(info.level) == "number" and info.level or nil,
        delta    = info.delta,
        rank     = rank,
        boss     = info.boss,
        place    = type(info.place) == "string" and info.place ~= "" and info.place or nil,
        room     = type(info.room) == "string" and info.room ~= "" and info.room or nil,
        tier     = info.tier or Core.SoulRollTierWithPity(info, pityState, random),
        evidence = info.evidence,
        locked   = info.locked == true,
        time     = now or 0,
    }
end

function Core.UnknownSoulRecord(now)
    return { kind = "unknown", tier = "unknown", locked = false, time = now or 0 }
end

function Core.MatchEncounterBoss(encounterName, unitStatus, pendingCreatureId)
    if type(unitStatus) == "table" then
        local singleDead, deadCount = nil, 0
        for _, entry in ipairs(unitStatus) do
            if type(entry) == "table" and entry.remainingHealthPercent == 0 then
                if pendingCreatureId and entry.creatureID == pendingCreatureId and type(entry.creatureName) == "string" and entry.creatureName ~= "" then
                    return entry.creatureName
                end
                deadCount = deadCount + 1
                singleDead = entry.creatureName
            end
        end
        if deadCount == 1 and type(singleDead) == "string" and singleDead ~= "" then
            return singleDead
        end
    end
    return type(encounterName) == "string" and encounterName ~= "" and encounterName or nil
end

function Core.SoulLateBossMatch(channelStartAt, channelStopAt, encounterEndAt, shardAt)
    if type(encounterEndAt) ~= "number" or type(shardAt) ~= "number" then return false end
    if shardAt < encounterEndAt or shardAt - encounterEndAt > Core.SOUL_BOSS_LATE_SHARD then return false end
    if type(channelStopAt) == "number" then
        return math.abs(channelStopAt - encounterEndAt) <= Core.SOUL_BOSS_TIMING_STOP
    end
    return type(channelStartAt) == "number" and channelStartAt <= encounterEndAt + Core.SOUL_BOSS_TIMING_STOP
end

function Core.SoulTimingMatchesBoss(channelStartAt, channelStopAt, shardAt, killAt)
    if type(killAt) ~= "number" or type(shardAt) ~= "number" then return false end
    if math.abs(shardAt - killAt) > Core.SOUL_BOSS_TIMING_SHARD then return false end
    if type(channelStopAt) == "number" then
        return math.abs(channelStopAt - killAt) <= Core.SOUL_BOSS_TIMING_STOP
    end
    return type(channelStartAt) == "number" and channelStartAt <= killAt + Core.SOUL_BOSS_TIMING_STOP
end

local FALLBACK_UNKNOWN = { kind = "unknown", tier = "unknown", locked = false, time = 0 }

function Core.SoulSpendWindow(kind)
    if kind == "summon" then return Core.SOUL_SUMMON_SPEND_WINDOW end
    return Core.SOUL_SPEND_WINDOW
end

function Core.SoulSpendCompare(a, b, guidA, guidB)
    a = a or FALLBACK_UNKNOWN
    b = b or FALLBACK_UNKNOWN
    local lockA, lockB = a.locked == true, b.locked == true
    if lockA ~= lockB then return not lockA end
    local rankA = Core.SOUL_TIER_RANK[a.tier or "unknown"] or 0
    local rankB = Core.SOUL_TIER_RANK[b.tier or "unknown"] or 0
    if rankA ~= rankB then return rankA < rankB end
    local timeA, timeB = a.time or 0, b.time or 0
    if timeA ~= timeB then return timeA < timeB end
    return tostring(guidA or "") < tostring(guidB or "")
end

function Core.PickNextSoul(bagGuids, shardsTable)
    if type(bagGuids) ~= "table" or #bagGuids == 0 then return nil, nil, false end
    shardsTable = shardsTable or {}
    local bestGuid, bestRec
    local allLocked = true
    for _, guid in ipairs(bagGuids) do
        local rec = shardsTable[guid]
        if not rec or not rec.locked then allLocked = false end
        if not bestGuid or Core.SoulSpendCompare(rec, bestRec, guid, bestGuid) then
            bestGuid, bestRec = guid, rec
        end
    end
    return bestGuid, bestRec or Core.UnknownSoulRecord(0), allLocked
end

function Core.SpendSoul(removedGuid, remainingBagGuids, shardsTable)
    if not removedGuid then return nil, false, nil end
    shardsTable = shardsTable or {}
    local candidates = { removedGuid }
    for _, guid in ipairs(remainingBagGuids or {}) do
        if guid ~= removedGuid then candidates[#candidates + 1] = guid end
    end
    local chosenGuid, chosenRec, allLocked = Core.PickNextSoul(candidates, shardsTable)
    local removedRec = shardsTable[removedGuid]
    if chosenGuid and chosenGuid ~= removedGuid then
        shardsTable[chosenGuid] = removedRec
        shardsTable[removedGuid] = nil
        return chosenRec, allLocked, chosenGuid
    end
    shardsTable[removedGuid] = nil
    return removedRec or Core.UnknownSoulRecord(0), allLocked, nil
end

function Core.HasUnlockedSoul(bagGuids, shardsTable)
    if type(bagGuids) ~= "table" then return false end
    shardsTable = shardsTable or {}
    for _, guid in ipairs(bagGuids) do
        local rec = shardsTable[guid]
        if not rec or not rec.locked then return true end
    end
    return false
end

function Core.DestroySwapSoul(removedGuid, remainingBagGuids, shardsTable)
    if not removedGuid then return nil, nil end
    shardsTable = shardsTable or {}
    local candidates = { removedGuid }
    for _, guid in ipairs(remainingBagGuids or {}) do
        if guid ~= removedGuid then candidates[#candidates + 1] = guid end
    end
    local bestGuid, bestRec
    for _, guid in ipairs(candidates) do
        local rec = shardsTable[guid]
        if not (rec and rec.locked) then
            if not bestGuid or Core.SoulSpendCompare(rec, bestRec, guid, bestGuid) then
                bestGuid, bestRec = guid, rec
            end
        end
    end
    if not bestGuid then return nil, nil end
    local removedRec = shardsTable[removedGuid]
    if bestGuid ~= removedGuid then
        shardsTable[bestGuid] = removedRec
        shardsTable[removedGuid] = nil
        return bestRec or Core.UnknownSoulRecord(0), bestGuid
    end
    shardsTable[removedGuid] = nil
    return removedRec or Core.UnknownSoulRecord(0), nil
end

function Core.PickAutoDestroyShard(looseShards, shardsTable)
    if type(looseShards) ~= "table" then return nil end
    shardsTable = shardsTable or {}
    local bestEntry, bestRec
    for i = #looseShards, 1, -1 do
        local entry = looseShards[i]
        local rec = entry.guid and shardsTable[entry.guid] or nil
        if not (rec and rec.locked) then
            if not bestEntry then
                bestEntry, bestRec = entry, rec
            else
                local rA = Core.SOUL_TIER_RANK[(rec and rec.tier) or "unknown"] or 0
                local rB = Core.SOUL_TIER_RANK[(bestRec and bestRec.tier) or "unknown"] or 0
                local tA = (rec and rec.time) or 0
                local tB = (bestRec and bestRec.time) or 0
                if rA < rB or (rA == rB and tA < tB) then
                    bestEntry, bestRec = entry, rec
                end
            end
        end
    end
    return bestEntry
end

function Core.PruneSouls(soulsDb, bagGuidSet, cap)
    if type(soulsDb) ~= "table" then return 0 end
    soulsDb.shards = type(soulsDb.shards) == "table" and soulsDb.shards or {}
    soulsDb.seen = type(soulsDb.seen) == "table" and soulsDb.seen or {}
    bagGuidSet = bagGuidSet or {}
    cap = type(cap) == "number" and cap or Core.SOUL_CAP

    local dropped = 0
    for guid in pairs(soulsDb.shards) do
        if not bagGuidSet[guid] and soulsDb.seen[guid] ~= "bank" then
            soulsDb.shards[guid] = nil
            soulsDb.seen[guid] = nil
            dropped = dropped + 1
        end
    end
    for guid, loc in pairs(soulsDb.seen) do
        if not bagGuidSet[guid] and loc ~= "bank" then
            soulsDb.seen[guid] = nil
        end
    end

    local list = {}
    for guid, rec in pairs(soulsDb.shards) do
        list[#list + 1] = { guid = guid, rec = rec }
    end
    if #list > cap then
        table.sort(list, function(x, y)
            return Core.SoulSpendCompare(x.rec, y.rec, x.guid, y.guid)
        end)
        for i = 1, #list - cap do
            local guid = list[i].guid
            soulsDb.shards[guid] = nil
            soulsDb.seen[guid] = nil
            dropped = dropped + 1
        end
    end
    return dropped
end

local function StartsWithVowel(name)
    if type(name) ~= "string" then return false end
    return name:match("^[AEIOUaeiou]") ~= nil
end

function Core.SoulNeedsArticle(record)
    return type(record) == "table"
        and record.kind == "creature"
        and record.rank == "normal"
        and not record.boss
        and type(record.name) == "string"
        and record.name ~= ""
end

function Core.SoulWithArticle(name, text, capitalized)
    local key
    if capitalized then
        key = StartsWithVowel(name) and "SOUL_ARTICLE_CAP_AN" or "SOUL_ARTICLE_CAP_A"
    else
        key = StartsWithVowel(name) and "SOUL_ARTICLE_AN" or "SOUL_ARTICLE_A"
    end
    return string.format(text[key] or "%s", name)
end

function Core.SoulRankLabel(rank, text)
    if rank == "elite" then return text.SOUL_RANK_ELITE end
    if rank == "rare" then return text.SOUL_RANK_RARE end
    if rank == "rareelite" then return text.SOUL_RANK_RAREELITE end
    if rank == "normal" then return text.SOUL_RANK_NORMAL end
    return nil
end

function Core.SoulBossLabel(boss, text)
    if boss == "dungeon" then return text.SOUL_BOSS_DUNGEON end
    if boss == "raid" then return text.SOUL_BOSS_RAID end
    if boss == "world" then return text.SOUL_BOSS_WORLD end
    if boss == "general" then return text.SOUL_BOSS_GENERAL end
    return nil
end

function Core.SoulTierColour(tier)
    local c = Core.SOUL_TIER_COLOR[tier or "unknown"] or Core.SOUL_TIER_COLOR.unknown
    return c[1], c[2], c[3]
end

function Core.SoulTierHex(tier)
    return Core.SOUL_TIER_HEX[tier or "unknown"] or Core.SOUL_TIER_HEX.unknown
end

function Core.SoulFromPlace(record)
    if type(record.room) == "string" and record.room ~= "" then return record.room end
    if type(record.place) == "string" and record.place ~= "" then return record.place end
    return nil
end

function Core.SoulDisplayName(record, text)
    if type(record) ~= "table" or record.kind == "unknown" then return text.SOUL_UNKNOWN end
    if type(record.name) == "string" and record.name ~= "" then return record.name end
    local descriptor = Core.SoulBossLabel(record.boss, text) or Core.SoulRankLabel(record.rank, text) or text.SOUL_RANK_NORMAL
    local from = Core.SoulFromPlace(record)
    if from then
        return string.format(text.SOUL_HIDDEN_FROM, descriptor, from)
    end
    return string.format(text.SOUL_HIDDEN_PLAIN, descriptor)
end

function Core.SoulTooltipTitle(record, text)
    if type(record) ~= "table" or record.kind == "unknown" then return text.SOUL_UNKNOWN_TITLE end
    if type(record.name) == "string" and record.name ~= "" then
        return string.format(text.SOUL_TITLE, record.name)
    end
    return Core.SoulDisplayName(record, text)
end

function Core.SoulDetailLine(record, text, classInfo)
    if type(record) ~= "table" or record.kind == "unknown" then return nil end
    local bossLabel = Core.SoulBossLabel(record.boss, text)
    if bossLabel then return bossLabel end

    local isSkull = record.delta == "skull" or (type(record.level) == "number" and record.level < 0)
    if record.kind == "player" then
        local lvlText = isSkull and text.SOUL_LEVEL_UNKNOWN
            or (type(record.level) == "number" and string.format(text.SOUL_LEVEL, record.level) or text.SOUL_LEVEL_UNKNOWN)
        if type(classInfo) == "table" and type(classInfo.name) == "string" and classInfo.name ~= "" then
            local colored = classInfo.hex and (classInfo.hex .. classInfo.name .. "|r") or classInfo.name
            return lvlText .. " " .. colored
        end
        return lvlText
    end

    local hideRank = record.rank == "normal" or Core.SoulRankLabel(record.rank, text) == nil
    local rankLabel = Core.SoulRankLabel(record.rank, text)
    if isSkull or type(record.level) ~= "number" then
        if hideRank then return text.SOUL_LEVEL_UNKNOWN end
        return string.format(text.SOUL_LEVEL_RANK_UNKNOWN, rankLabel)
    end
    if hideRank then return string.format(text.SOUL_LEVEL, record.level) end
    return string.format(text.SOUL_LEVEL_RANK, record.level, rankLabel)
end

function Core.SoulShareText(record, text, qualityDesc, className)
    if type(record) ~= "table" or record.kind == "unknown" then
        return text.SOUL_SHARE_UNKNOWN
    end
    local parts = {}
    if type(record.name) == "string" and record.name ~= "" then
        parts[#parts + 1] = record.name
    else
        local desc = Core.SoulBossLabel(record.boss, text) or Core.SoulRankLabel(record.rank, text) or text.SOUL_RANK_NORMAL
        local from = Core.SoulFromPlace(record)
        if from then
            parts[#parts + 1] = string.format(text.SOUL_HIDDEN_LABEL, desc, from)
        else
            parts[#parts + 1] = desc
        end
    end

    local bossLabel = Core.SoulBossLabel(record.boss, text)
    if bossLabel then
        parts[#parts + 1] = bossLabel
    elseif record.kind == "player" then
        local lvl = (record.delta == "skull" or (type(record.level) == "number" and record.level < 0))
            and text.SOUL_LEVEL_UNKNOWN
            or (type(record.level) == "number" and string.format(text.SOUL_LEVEL, record.level) or nil)
        if lvl and className and className ~= "" then
            parts[#parts + 1] = lvl .. " " .. className
        elseif lvl then
            parts[#parts + 1] = lvl
        elseif className and className ~= "" then
            parts[#parts + 1] = className
        end
    else
        local lvl = (record.delta == "skull" or (type(record.level) == "number" and record.level < 0))
            and text.SOUL_LEVEL_UNKNOWN
            or (type(record.level) == "number" and string.format(text.SOUL_LEVEL, record.level) or nil)
        if lvl then
            if record.rank and record.rank ~= "normal" then
                local rankLabel = Core.SoulRankLabel(record.rank, text)
                parts[#parts + 1] = rankLabel and (lvl .. " " .. rankLabel) or lvl
            else
                parts[#parts + 1] = lvl
            end
        end
    end

    local tierWord = type(qualityDesc) == "string" and qualityDesc ~= "" and qualityDesc or text.SOUL_UNKNOWN
    return string.format(text.SOUL_SHARE_TAG, tierWord, table.concat(parts, ", "))
end

Core.SOUL_SHARE_TOKEN_BASE = 1000000000
Core.SOUL_SHARE_TOKEN_SPAN = 100000

local function SplitFields(data)
    local fields, pos = {}, 1
    while true do
        local e = data:find(":", pos, true)
        if not e then fields[#fields + 1] = data:sub(pos); break end
        fields[#fields + 1] = data:sub(pos, e - 1)
        pos = e + 1
    end
    return fields
end

function Core.SoulLinkToken(data)
    if type(data) ~= "string" then return nil end
    local n = tonumber(SplitFields(data)[9])
    if n and n >= Core.SOUL_SHARE_TOKEN_BASE and n < Core.SOUL_SHARE_TOKEN_BASE + Core.SOUL_SHARE_TOKEN_SPAN then
        return n
    end
    return nil
end

function Core.SoulLinkWithToken(data, token)
    local fields = SplitFields(data)
    for i = #fields + 1, 9 do fields[i] = "" end
    fields[9] = tostring(token)
    return table.concat(fields, ":")
end

function Core.SoulLinkStrip(data)
    if Core.SoulLinkToken(data) then return Core.SoulLinkWithToken(data, "") end
    return data
end

function Core.FormatToPattern(fmt)
    local escaped = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.-)")
    return "^" .. escaped .. "$"
end

function Core.SoulSharedInfo(tierWord, body, text, tierWords)
    if type(tierWord) ~= "string" or type(body) ~= "string" or body == "" then return nil end
    local tier = tierWords[string.lower(tierWord)] or "unknown"
    local name, rest = body:match("^(.-), (.+)$")
    if not name then name = body end
    local title
    local desc, place = name:match(Core.FormatToPattern(text.SOUL_HIDDEN_LABEL))
    if desc and place then
        title = string.format(text.SOUL_HIDDEN_FROM, desc, place)
    else
        title = string.format(text.SOUL_TITLE, name)
    end
    return { tier = tier, title = title, detail = rest }
end

function Core.RewriteSoulShares(msg, itemId, formats, register)
    if type(msg) ~= "string" then return msg end
    local patterns = {}
    for _, f in ipairs(formats) do patterns[#patterns + 1] = Core.FormatToPattern(f) end
    local out, pos = {}, 1
    while true do
        local s, e, data = msg:find("|H(item:" .. itemId .. ":[^|]*)|h%[[^%]]*%]|h", pos)
        if not s then break end
        local tail = e + 1
        if msg:sub(tail, tail + 1) == "|r" then tail = tail + 2 end
        local tag = msg:match("^%s*(%b())", tail)
        local token
        if tag then
            for _, pattern in ipairs(patterns) do
                local tierWord, body = tag:match(pattern)
                if tierWord then token = register(tierWord, body); break end
            end
        end
        if token then
            out[#out + 1] = msg:sub(pos, s + 1) .. Core.SoulLinkWithToken(data, token) .. msg:sub(s + 2 + #data, e)
        else
            out[#out + 1] = msg:sub(pos, s + 1) .. Core.SoulLinkStrip(data) .. msg:sub(s + 2 + #data, e)
        end
        pos = e + 1
    end
    out[#out + 1] = msg:sub(pos)
    return table.concat(out)
end

function Core.SoulSpeechText(record, text)
    if type(record) ~= "table" or record.kind == "unknown" then return text.SOUL_SPEECH_UNKNOWN end
    if type(record.name) == "string" and record.name ~= "" then
        return string.format(text.SOUL_TITLE, record.name)
    end
    local desc = Core.SoulBossLabel(record.boss, text) or Core.SoulRankLabel(record.rank, text)
    if desc then
        local lower = string.lower(desc)
        local withArticle = Core.SoulWithArticle(lower, text, false)
        local from = Core.SoulFromPlace(record)
        if from then
            return string.format(text.SOUL_SPEECH_HIDDEN_FROM, withArticle, from)
        end
        return string.format(text.SOUL_SPEECH_HIDDEN, withArticle)
    end
    local plainFrom = Core.SoulFromPlace(record)
    if plainFrom then
        return string.format(text.SOUL_SPEECH_PLAIN_FROM, plainFrom)
    end
    return text.SOUL_SPEECH_PLAIN
end

local COLLECTION_RANKS = {
    normal = true, elite = true, rare = true, rareelite = true, trivial = true, minus = true,
}

function Core.SoulCollectionType(record)
    if type(record) ~= "table" then return "normal" end
    if record.kind == "player" then return "player" end
    if (type(record.boss) == "string" and record.boss ~= "") or record.rank == "worldboss" then
        return "boss"
    end
    if type(record.rank) == "string" and COLLECTION_RANKS[record.rank] then
        return record.rank
    end
    return "normal"
end

function Core.RecordSoulCollection(collection, record, creatureId)
    if type(collection) ~= "table" or type(record) ~= "table" then return false end
    if record.kind == "unknown" then return false end
    local name = record.name
    if type(name) ~= "string" or name == "" then return false end

    local existing = collection[name]
    if existing then
        if type(record.boss) == "string" and record.boss ~= "" and existing.type ~= "boss" then
            existing.type = "boss"
            existing.boss = record.boss
        end
        if existing.creatureId == nil and type(creatureId) == "number" then
            existing.creatureId = creatureId
        end
        return false
    end

    local entry = {
        time = type(record.time) == "number" and record.time or 0,
        place = type(record.place) == "string" and record.place ~= "" and record.place or nil,
        level = type(record.level) == "number" and record.level or nil,
        type = Core.SoulCollectionType(record),
    }
    if record.kind == "player" and type(record.rank) == "string" and record.rank ~= "" then
        entry.class = record.rank
    end
    if type(record.boss) == "string" and record.boss ~= "" then
        entry.boss = record.boss
    end
    if type(creatureId) == "number" then
        entry.creatureId = creatureId
    end
    collection[name] = entry
    return true
end

function Core.StripRaidMarkers(value)
    if type(value) ~= "string" or value == "" then return nil end
    while true do
        local rest = value:match("^%s*{[rR][tT][1-8]}%s*(.*)$")
        if not rest then return value end
        if rest == "" then return nil end
        value = rest
    end
end

local SOUL_PATTERN = "^" .. (Core.SOUL_WHISPER_PREFIX:gsub("%p", "%%%0")) .. " (.+) %(automatic, please ignore " .. Core.SOUL_WHISPER_TAG .. "#(%d+)%)$"

local function PlainSoulText(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", ""))
end

function Core.FormatSoulWhisper(token)
    return Core.SOUL_WHISPER_PREFIX .. " %t (automatic, please ignore " .. Core.SOUL_WHISPER_TAG .. "#" .. tostring(token) .. ")"
end

function Core.IsSoulWhisperText(text)
    if type(text) ~= "string" then return false end
    text = PlainSoulText(text)
    return text:find(Core.SOUL_WHISPER_MARK, 1, true) ~= nil
        or text:find("%f[%w]" .. Core.SOUL_WHISPER_TAG .. "%s*#%s*%d") ~= nil
end

function Core.ParseSoulWhisper(text)
    if type(text) ~= "string" then return nil, nil end
    local raw, token = PlainSoulText(text):match(SOUL_PATTERN)
    if not raw then return nil, nil end
    local name = Core.StripRaidMarkers(raw)
    if not name or name == "" or name:find("%%t") or name:find("[|\r\n]") then
        return nil, nil
    end
    return token, name
end
