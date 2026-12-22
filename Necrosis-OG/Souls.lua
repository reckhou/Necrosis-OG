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

local Souls = {}
ns.Souls = Souls

local IsSecret, Plain, InCombat = ns.Game.IsSecret, ns.Game.Plain, ns.Game.InCombat

local LAST_BAG = type(NUM_BAG_SLOTS) == "number" and NUM_BAG_SLOTS or 4
local LAST_BANK_BAG = LAST_BAG + (type(NUM_BANKBAGSLOTS) == "number" and NUM_BANKBAGSLOTS or 7)
local LOG_LIMIT = 40

local STONE_ITEM_KIND = {}
for _, id in ipairs(Core.HEALTHSTONES or {}) do STONE_ITEM_KIND[id] = "healthstone" end
for _, id in ipairs(Core.SOULSTONES or {}) do STONE_ITEM_KIND[id] = "soulstone" end

local hiddenNames = {}
local bagSnapshot = {}
local stoneSnapshot = {}
local surnameCache = {}
local targetRevision = 0
local targetNameCache
local pressedDrain
local whisperRequests = {}
local whisperLines = {}
local whisperSeq = 0
local whisperRefreshQueued = false
local lastWhisperStatus = "idle"

local capture
local sentHint
local pendingSpend
local pendingDestroy
local pendingStone
local pendingDemon
local pendingRefund
local bankOpen = false
local scanQueued = false
local prunedAtLogin = false
local prunePending = false
local encounterStartedAt
local lastEncounterEnd
local PromoteLateShard
local demonSentPet
local lastToggle
local PruneIfBagsRead
local gainedTiers = {}
local GAINED_TIER_KEEP = 8
local weaponHidden
local selfStoneHidden
local stoneUse
local altLockSuppressed = false
local debugLog = {}

local function Db()
    if not ns.db then return nil end
    if type(ns.db.souls) ~= "table" then
        ns.db.souls = { shards = {}, seen = {}, healthstones = {}, soulstones = {}, collection = {}, pity = 0, pvpPity = 0 }
    end
    local s = ns.db.souls
    s.shards = type(s.shards) == "table" and s.shards or {}
    s.seen = type(s.seen) == "table" and s.seen or {}
    s.healthstones = type(s.healthstones) == "table" and s.healthstones or {}
    s.soulstones = type(s.soulstones) == "table" and s.soulstones or {}
    s.collection = type(s.collection) == "table" and s.collection or {}
    s.weapon = type(s.weapon) == "table" and s.weapon or nil
    s.selfStone = type(s.selfStone) == "table" and s.selfStone or nil
    s.pity = type(s.pity) == "number" and s.pity or 0
    s.pvpPity = type(s.pvpPity) == "number" and s.pvpPity or 0
    return s
end

local function Log(msg)
    local stamp = string.format("%.2f", GetTime())
    debugLog[#debugLog + 1] = stamp .. " " .. tostring(msg)
    if #debugLog > LOG_LIMIT then table.remove(debugLog, 1) end
end

local function NowTime()
    if type(time) == "function" then return time() end
    return math.floor(GetTime())
end

function Souls.SuppressAltLock(on)
    altLockSuppressed = on == true
end

function Souls.DisplayOn()
    return not (ns.db and ns.db.sphere and ns.db.sphere.showSoulOrigin ~= true)
end

local function UnitFullName(unit)
    if ns.Stones and ns.Stones.UnitFullName then return ns.Stones.UnitFullName(unit) end
    local ok, name, second = pcall(UnitName, unit)
    if not ok or IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    if IsSecret(second) then second = nil end
    return Core.FullName(name, second, Plain(RegionalUniqueNamesEnabled) == true)
end

local function RawSecretName(unit)
    if type(UnitName) ~= "function" then return nil end
    local ok, name = pcall(UnitName, unit)
    if ok and name ~= nil and IsSecret(name) then return name end
    return nil
end

local function CreatureIdFromUnit(unit)
    local guid = Plain(UnitGUID, unit)
    if type(guid) ~= "string" then return nil end
    return tonumber(guid:match("Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
end

local function CurrentPlace()
    local ok, inInst, instType = pcall(IsInInstance)
    if not ok or IsSecret(inInst) then inInst, instType = false, nil end
    if IsSecret(instType) then instType = nil end
    if inInst == true and type(GetInstanceInfo) == "function" then
        local ok2, name, iType = pcall(GetInstanceInfo)
        if ok2 and not IsSecret(name) and type(name) == "string" and name ~= "" then
            return name, true, (not IsSecret(iType) and iType) or instType
        end
    end
    local zone = Plain(GetRealZoneText)
    return (type(zone) == "string" and zone ~= "" and zone or nil), (inInst == true), instType
end

local function ReadUnitMetadata(unit)
    local isPlayer = Plain(UnitIsPlayer, unit) == true
    local level = Plain(UnitLevel, unit)
    local playerLevel = Plain(UnitLevel, "player") or 60
    local trivialRange = type(UnitQuestTrivialLevelRange) == "function" and Plain(UnitQuestTrivialLevelRange, "player") or 7
    local difficulty = Core.SoulDifficulty(playerLevel, level, trivialRange)
    local delta = Core.SoulLevelDelta(playerLevel, level)
    local place, inInstance, instType = CurrentPlace()

    local plainName = UnitFullName(unit)
    local secretName = nil
    if not plainName and unit == "target" and targetNameCache and targetNameCache.revision == targetRevision
        and targetNameCache.isPlayer == isPlayer and targetNameCache.place == place then
        plainName = targetNameCache.name
    end
    if not plainName then
        secretName = RawSecretName(unit)
    elseif isPlayer and not plainName:find(" ", 1, true) and surnameCache[plainName] then
        plainName = surnameCache[plainName]
    end

    local rank, boss
    if isPlayer then
        local okC, _, classToken = pcall(UnitClass, unit)
        rank = (okC and not IsSecret(classToken) and type(classToken) == "string") and classToken or nil
        if Plain(UnitIsBossMob, unit) == true then
            boss = "general"
        end
    else
        rank = Plain(UnitClassification, unit)
        if Plain(UnitIsBossMob, unit) == true then
            if instType == "raid" then
                boss = "raid"
            elseif instType == "party" then
                boss = "dungeon"
            elseif instType == "pvp" then
                boss = "general"
            else
                boss = "world"
            end
        end
    end

    local creatureId = not isPlayer and CreatureIdFromUnit(unit) or nil
    local room
    if inInstance then
        local sub = Plain(GetSubZoneText)
        if type(sub) == "string" and sub ~= "" and sub ~= place then room = sub end
    end
    return {
        name = plainName,
        hiddenName = secretName,
        creatureId = creatureId,
        room = room,
        kind = isPlayer and "player" or "creature",
        level = level,
        delta = delta,
        rank = rank,
        boss = boss,
        place = place,
        difficulty = difficulty,
        inInstance = inInstance,
        instType = instType,
        targetRevision = targetRevision,
        pendingGuids = {},
        records = {},
    }
end

local function PlayerWhisperName()
    if type(GetUnitName) == "function" then
        local name = Plain(GetUnitName, "player", true)
        if type(name) == "string" and name ~= "" and name ~= UNKNOWN and name ~= UNKNOWNOBJECT then
            return name
        end
    end
    local name = Plain(UnitName, "player")
    if type(name) == "string" and name ~= "" and name ~= UNKNOWN and name ~= UNKNOWNOBJECT then
        return name
    end
    return nil
end

local function LinkCopiedRecord(srcRec, copyRec)
    if not srcRec or not copyRec or srcRec == copyRec then return end
    for _, req in pairs(whisperRequests) do
        local list = req.meta and req.meta.records
        if list then
            for i = 1, #list do
                if list[i] == srcRec then
                    list[#list + 1] = copyRec
                    break
                end
            end
        end
    end
end

local function RequestSoulWhisper(meta)
    if not meta or meta.whisperRequested then return end
    meta.whisperRequested = true
    if meta.targetRevision ~= targetRevision then
        lastWhisperStatus = "skipped (target changed)"
        return
    end
    local recipient = PlayerWhisperName()
    local playerGuid = Plain(UnitGUID, "player")
    if not recipient or type(playerGuid) ~= "string" or playerGuid == "" then
        lastWhisperStatus = "skipped (player identity unavailable)"
        return
    end
    if not (C_ChatInfo and type(C_ChatInfo.SendChatMessage) == "function") then
        lastWhisperStatus = "skipped (SendChatMessage unavailable)"
        return
    end
    whisperSeq = whisperSeq + 1
    local token = tostring(whisperSeq)
    whisperRequests[token] = {
        meta = meta,
        playerGuid = playerGuid,
        expiresAt = GetTime() + Core.SOUL_WHISPER_TTL,
    }
    local ok = pcall(C_ChatInfo.SendChatMessage, Core.FormatSoulWhisper(token), "WHISPER", nil, recipient)
    if not ok then
        whisperRequests[token] = nil
        lastWhisperStatus = "rejected by client"
    else
        lastWhisperStatus = "requested (" .. token .. ")"
    end
    Log("Soul whisper: " .. lastWhisperStatus)
end

local function ApplyWhisperName(token, name, senderGuid)
    local req = whisperRequests[token]
    if not req or senderGuid ~= req.playerGuid then return false end
    whisperRequests[token] = nil
    if name == UNKNOWN or name == UNKNOWNOBJECT then
        lastWhisperStatus = "reply had unusable name"
        return true
    end
    local db = Db()
    local meta = req.meta
    meta.name = name
    meta.hiddenName = nil
    local updated = 0
    if meta.records then
        for _, rec in ipairs(meta.records) do
            if type(rec) == "table" and not rec.name then
                rec.name = name
                updated = updated + 1
                if db then Core.RecordSoulCollection(db.collection, rec, meta.creatureId) end
            end
        end
    end
    if meta.pendingGuids then
        for _, guid in ipairs(meta.pendingGuids) do
            hiddenNames[guid] = nil
        end
    end
    lastWhisperStatus = "recovered: " .. name .. " (" .. updated .. " record(s))"
    Log("Soul whisper " .. lastWhisperStatus)
    if updated > 0 then
        if ns.SoulBags and ns.SoulBags.Refresh then ns.SoulBags.Refresh() end
        if ns.SoulBags and ns.SoulBags.RefreshBetterBags then ns.SoulBags.RefreshBetterBags() end
        if ns.Shards and ns.Shards.Button and ns.Tips then
            ns.Tips.Redraw(ns.Shards.Button())
        end
    end
    return true
end

function Souls.ResolvePendingWhispers()
    local now = GetTime()
    for token, req in pairs(whisperRequests) do
        if req.expiresAt < now then whisperRequests[token] = nil end
    end
    for lineId, expiresAt in pairs(whisperLines) do
        if expiresAt < now then
            whisperLines[lineId] = nil
        elseif C_ChatInfo and C_ChatInfo.GetChatLineText and C_ChatInfo.GetChatLineSenderGUID then
            local text = Plain(C_ChatInfo.GetChatLineText, lineId)
            local senderGuid = Plain(C_ChatInfo.GetChatLineSenderGUID, lineId)
            if type(text) == "string" and type(senderGuid) == "string" then
                whisperLines[lineId] = nil
                local token, name = Core.ParseSoulWhisper(text)
                if token and name then ApplyWhisperName(token, name, senderGuid) end
            end
        end
    end
end

local function QueueWhisperResolve()
    if whisperRefreshQueued or (not next(whisperLines) and not next(whisperRequests)) then return end
    whisperRefreshQueued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, function()
            whisperRefreshQueued = false
            Souls.ResolvePendingWhispers()
        end)
    else
        whisperRefreshQueued = false
        Souls.ResolvePendingWhispers()
    end
end

function Souls.FilterWhisperMessage(_, _, text, sender, ...)
    if not (type(text) == "string" and not IsSecret(text) and Core.IsSoulWhisperText(text)) then
        local lineId = select(9, ...)
        if type(lineId) ~= "number" or IsSecret(lineId) then return false end
        if not Core.IsSoulWhisperText(Plain(C_ChatInfo and C_ChatInfo.GetChatLineText, lineId)) then return false end
    end
    local guid = select(10, ...)
    local playerGuid = Plain(UnitGUID, "player")
    if type(guid) == "string" and not IsSecret(guid) and playerGuid and guid ~= playerGuid then return false end
    return true
end

local function OnAbilityPressed(spellId, skipDrain)
    if skipDrain or IsSecret(spellId) or type(spellId) ~= "number" then return end
    if not Core.IsDrainSoul(spellId) then return end
    local now = GetTime()
    if pressedDrain and pressedDrain.revision == targetRevision and pressedDrain.expires >= now then return end
    if Plain(UnitExists, "target") ~= true then return end
    local meta = ReadUnitMetadata("target")
    pressedDrain = { meta = meta, revision = targetRevision, expires = now + 2 }
    if not meta.name and meta.hiddenName then
        RequestSoulWhisper(meta)
    end
end

local function ResolveDrainUnit()
    if sentHint and (GetTime() - sentHint.at) <= 1.5 and type(sentHint.targetName) == "string" and sentHint.targetName ~= "" then
        for _, candidate in ipairs({ "mouseover", "focus", "target" }) do
            if Plain(UnitExists, candidate) == true then
                local cname = Plain(UnitName, candidate)
                if cname and (cname == sentHint.targetName or UnitFullName(candidate) == sentHint.targetName) then
                    return candidate
                end
            end
        end
    end
    if Plain(UnitExists, "target") == true then return "target" end
    if Plain(UnitExists, "mouseover") == true then return "mouseover" end
    if Plain(UnitExists, "focus") == true then return "focus" end
    return nil
end

local function CaptureActive(now)
    if not capture then return false end
    if not capture.stoppedAt then return true end
    return (now - capture.stoppedAt) <= Core.SOUL_CAPTURE_GRACE
end

local function SlotLocation(bag, slot)
    if ItemLocation and ItemLocation.CreateFromBagAndSlot then
        return ItemLocation:CreateFromBagAndSlot(bag, slot)
    end
    return { bagID = bag, slotIndex = slot }
end

local function GuidAt(bag, slot)
    if not (C_Item and C_Item.GetItemGUID) then return nil end
    local loc = SlotLocation(bag, slot)
    local guid = Plain(C_Item.GetItemGUID, loc)
    if type(guid) == "string" and guid ~= "" then return guid end
    return nil
end

local function ScanBagsInto(shards, stones)
    for bag = 0, LAST_BAG do
        local slots = Plain(C_Container and C_Container.GetContainerNumSlots, bag)
        if type(slots) == "number" and slots > 0 then
            for slot = 1, slots do
                local id = Plain(C_Container.GetContainerItemID, bag, slot)
                if id == Core.SOUL_SHARD_ITEM then
                    local guid = GuidAt(bag, slot)
                    if guid then shards[guid] = { bag = bag, slot = slot } end
                elseif id and STONE_ITEM_KIND[id] then
                    local guid = GuidAt(bag, slot)
                    if guid then stones[guid] = { bag = bag, slot = slot, kind = STONE_ITEM_KIND[id], id = id } end
                end
            end
        end
    end
end

local function BankBagIds()
    local ids = {}
    if Enum and Enum.BagIndex then
        if type(Enum.BagIndex.Bank) == "number" then ids[#ids + 1] = Enum.BagIndex.Bank end
        if type(Enum.BagIndex.CharacterBankTab_1) == "number" then
            for i = 1, 6 do
                local id = Enum.BagIndex["CharacterBankTab_" .. i]
                if type(id) == "number" then ids[#ids + 1] = id end
            end
        end
        if type(Enum.BagIndex.AccountBankTab_1) == "number" then
            for i = 1, 5 do
                local id = Enum.BagIndex["AccountBankTab_" .. i]
                if type(id) == "number" then ids[#ids + 1] = id end
            end
        end
    else
        ids[#ids + 1] = -1
    end
    for bag = LAST_BAG + 1, LAST_BANK_BAG do
        ids[#ids + 1] = bag
    end
    return ids
end

local function ScanBank()
    local db = Db()
    if not db or not bankOpen then return end
    for guid, loc in pairs(db.seen) do
        if loc == "bank" then db.seen[guid] = nil end
    end
    local seenBank = {}
    for _, bag in ipairs(BankBagIds()) do
        if not seenBank[bag] then
            seenBank[bag] = true
            local slots = Plain(C_Container and C_Container.GetContainerNumSlots, bag)
            if type(slots) == "number" and slots > 0 then
                for slot = 1, slots do
                    local id = Plain(C_Container.GetContainerItemID, bag, slot)
                    if id == Core.SOUL_SHARD_ITEM then
                        local guid = GuidAt(bag, slot)
                        if guid then db.seen[guid] = "bank" end
                    end
                end
            end
        end
    end
end

local function CursorClear()
    if type(CursorHasItem) == "function" and Plain(CursorHasItem) == true then return false end
    if type(GetCursorInfo) == "function" and GetCursorInfo() ~= nil then return false end
    return true
end

local function RemainingGuids(snapshot)
    local out = {}
    for guid in pairs(snapshot) do out[#out + 1] = guid end
    return out
end

local function PushGainedTier(tier)
    gainedTiers[#gainedTiers + 1] = { tier = tier or "unknown", at = GetTime() }
end

local function HandleAddedShards(added, now)
    local db = Db()
    if not db or #added == 0 then return end
    if bankOpen or not CursorClear() then
        for _, guid in ipairs(added) do
            if not db.shards[guid] then
                db.shards[guid] = Core.UnknownSoulRecord(NowTime())
            end
            db.seen[guid] = "bags"
        end
        return
    end

    if #added == 1 and pendingRefund and now <= pendingRefund.expiresAt then
        local guid = added[1]
        db.shards[guid] = pendingRefund.soul
        db.seen[guid] = "bags"
        if pendingRefund.hiddenName then hiddenNames[guid] = pendingRefund.hiddenName end
        PushGainedTier(pendingRefund.soul and pendingRefund.soul.tier or "unknown")
        Log("Shadowburn refund restored " .. guid)
        pendingRefund = nil
        return
    end

    local activeCap = CaptureActive(now) and capture or nil
    local gainedQuality = false
    for _, guid in ipairs(added) do
        if db.shards[guid] then
            db.seen[guid] = "bags"
            local t = db.shards[guid].tier or "unknown"
            PushGainedTier(t)
            if (Core.SOUL_TIER_RANK[t] or 0) >= 2 then gainedQuality = true end
        elseif activeCap then
            local rec
            if activeCap.previewTier and not activeCap.usedPreviewTier then
                activeCap.usedPreviewTier = true
                rec = Core.NewSoulRecord({
                    name = activeCap.name, kind = activeCap.kind, level = activeCap.level,
                    delta = activeCap.delta, rank = activeCap.rank, boss = activeCap.boss,
                    place = activeCap.place, room = activeCap.room, tier = activeCap.previewTier,
                }, NowTime())
            else
                rec = Core.NewSoulRecord(activeCap, NowTime(), nil, db)
            end
            db.shards[guid] = rec
            db.seen[guid] = "bags"
            db.last = rec
            Core.RecordSoulCollection(db.collection, rec, activeCap.creatureId)
            if activeCap.hiddenName then hiddenNames[guid] = activeCap.hiddenName end
            activeCap.pendingGuids[#activeCap.pendingGuids + 1] = guid
            activeCap.records = activeCap.records or {}
            activeCap.records[#activeCap.records + 1] = rec
            activeCap.lastShardAt = now
            PushGainedTier(rec.tier)
            if (Core.SOUL_TIER_RANK[rec.tier or "unknown"] or 0) >= 2 then gainedQuality = true end
            Log("Captured shard " .. guid .. " tier=" .. tostring(rec.tier))
            if PromoteLateShard then PromoteLateShard(activeCap, guid, rec, now) end
        else
            local rec = Core.UnknownSoulRecord(NowTime())
            db.shards[guid] = rec
            db.seen[guid] = "bags"
            PushGainedTier("unknown")
        end
    end
    if gainedQuality and ns.SoulBags and ns.SoulBags.RefreshBetterBags then
        ns.SoulBags.RefreshBetterBags()
    end
end

local function BindDemon(petGuid)
    local db = Db()
    if not db or not pendingDemon then return end
    db.demon = { guid = petGuid, soul = pendingDemon.soul }
    if pendingDemon.hiddenName then hiddenNames[petGuid] = pendingDemon.hiddenName end
    Log("Demon bound to pet " .. petGuid)
    pendingDemon = nil
end

local function BindDemonIfOut()
    if not pendingDemon then return end
    local petGuid = Plain(UnitGUID, "pet")
    if type(petGuid) == "string" and petGuid ~= "" and petGuid ~= pendingDemon.prevPetGuid then
        BindDemon(petGuid)
    end
end

local function HandleRemovedShards(removed, newShards, now)
    local db = Db()
    if not db or #removed == 0 then return end

    if pendingDestroy and (now - pendingDestroy.at) <= Core.SOUL_SPEND_WINDOW and #removed == 1 and not bankOpen and CursorClear() then
        local removedGuid = removed[1]
        if not pendingDestroy.guid or pendingDestroy.guid == removedGuid then
            local remaining = RemainingGuids(newShards)
            local destroyedRec, swappedGuid = Core.DestroySwapSoul(removedGuid, remaining, db.shards)
            if swappedGuid then
                hiddenNames[swappedGuid] = hiddenNames[removedGuid]
            end
            hiddenNames[removedGuid] = nil
            db.seen[removedGuid] = nil
            pendingDestroy = nil
            Log("Destroyed shard tier=" .. tostring(destroyedRec and destroyedRec.tier)
                .. (swappedGuid and (" swapped->" .. swappedGuid) or ""))
            return
        end
    end

    if pendingSpend and (now - pendingSpend.at) <= Core.SoulSpendWindow(pendingSpend.kind) and #removed == 1 and not bankOpen and CursorClear() then
        local removedGuid = removed[1]
        local remaining = RemainingGuids(newShards)
        local spentRec, allLocked, swappedGuid = Core.SpendSoul(removedGuid, remaining, db.shards)
        local spentHidden = hiddenNames[removedGuid]
        if swappedGuid then
            spentHidden = hiddenNames[swappedGuid]
            hiddenNames[swappedGuid] = hiddenNames[removedGuid]
        end
        hiddenNames[removedGuid] = nil
        db.seen[removedGuid] = nil

        if allLocked and spentRec and Souls.DisplayOn() then
            local name = Core.SoulDisplayName(spentRec, Text)
            ns.Print(string.format(Text.SOUL_ALL_LOCKED_SPENT, name))
        end

        local kind = pendingSpend.kind
        local spendPrevPet = pendingSpend.prevPetGuid
        pendingSpend = nil
        Log("Spent shard kind=" .. tostring(kind) .. " tier=" .. tostring(spentRec and spentRec.tier))

        if kind == "shadowburn" then
            pendingRefund = { soul = spentRec, hiddenName = spentHidden, at = now, expiresAt = now + Core.SOUL_SHADOWBURN_REFUND }
        elseif kind == "healthstone" or kind == "soulstone" then
            pendingStone = { kind = kind, soul = spentRec, hiddenName = spentHidden, at = now }
        elseif kind == "firestone" or kind == "spellstone" then
            local weaponSoul = Core.Copy and Core.Copy(spentRec) or spentRec
            LinkCopiedRecord(spentRec, weaponSoul)
            db.weapon = { kind = kind, soul = weaponSoul,
                at = (GetServerTime and GetServerTime()) or time() }
            weaponHidden = spentHidden
        elseif kind == "demon" then
            pendingDemon = { soul = spentRec, hiddenName = spentHidden, at = now, prevPetGuid = spendPrevPet }
            BindDemonIfOut()
        end
        return
    end

    for _, guid in ipairs(removed) do
        if db.seen[guid] ~= "bank" then
            db.shards[guid] = nil
            db.seen[guid] = nil
            hiddenNames[guid] = nil
        end
    end
end

local function HandleStoneChanges(newStones, now)
    local db = Db()
    if not db then return end
    for guid in pairs(stoneSnapshot) do
        if not newStones[guid] then
            db.healthstones[guid] = nil
            db.soulstones[guid] = nil
            hiddenNames[guid] = nil
        end
    end
    if pendingStone and (now - pendingStone.at) <= Core.SOUL_SPEND_WINDOW + 1 then
        for guid, info in pairs(newStones) do
            if not stoneSnapshot[guid] and info.kind == pendingStone.kind then
                local bucket = info.kind == "healthstone" and db.healthstones or db.soulstones
                local copy = Core.Copy and Core.Copy(pendingStone.soul) or pendingStone.soul
                LinkCopiedRecord(pendingStone.soul, copy)
                bucket[guid] = copy
                if pendingStone.hiddenName then hiddenNames[guid] = pendingStone.hiddenName end
                Log("Bound soul to " .. info.kind .. " " .. guid)
                pendingStone = nil
                break
            end
        end
    end
end

function Souls.ScanNow()
    local db = Db()
    if not db then return end
    scanQueued = false
    local now = GetTime()
    local newShards, newStones = {}, {}
    ScanBagsInto(newShards, newStones)

    local added, removed = {}, {}
    for guid in pairs(newShards) do
        if not bagSnapshot[guid] then added[#added + 1] = guid end
        db.seen[guid] = "bags"
    end
    for guid in pairs(bagSnapshot) do
        if not newShards[guid] then removed[#removed + 1] = guid end
    end

    if bankOpen then ScanBank() end
    HandleRemovedShards(removed, newShards, now)
    HandleAddedShards(added, now)
    HandleStoneChanges(newStones, now)

    bagSnapshot = newShards
    stoneSnapshot = newStones
    PruneIfBagsRead()

    if ns.SoulBags and ns.SoulBags.Refresh then ns.SoulBags.Refresh() end
    if ns.Shards and ns.Shards.Button and ns.Tips then
        ns.Tips.Redraw(ns.Shards.Button())
    end
end

PruneIfBagsRead = function()
    if not prunePending then return end
    local slots = Plain(C_Container and C_Container.GetContainerNumSlots, 0)
    if type(slots) ~= "number" or slots <= 0 then return end
    prunePending = false
    local bagSet = {}
    for guid in pairs(bagSnapshot) do bagSet[guid] = true end
    Core.PruneSouls(Db(), bagSet, Core.SOUL_CAP)
end

local function QueueScan()
    if scanQueued then return end
    scanQueued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(Core.SOUL_BAG_DEBOUNCE, function()
            if scanQueued then Souls.ScanNow() end
        end)
    else
        Souls.ScanNow()
    end
end

function Souls.ConsumeWispTiers(count)
    local out, now = {}, GetTime()
    local display = Souls.DisplayOn()
    while #gainedTiers > 0 and #out < (count or 1) do
        local entry = table.remove(gainedTiers, 1)
        if display and now - entry.at <= GAINED_TIER_KEEP then out[#out + 1] = entry.tier end
    end
    if count and #out >= count then
        for i = #gainedTiers, 1, -1 do
            if now - gainedTiers[i].at > GAINED_TIER_KEEP then table.remove(gainedTiers, i) end
        end
    end
    return out
end

function Souls.ConsumeWispTier()
    return Souls.ConsumeWispTiers(1)[1]
end

function Souls.Collection()
    local db = Db()
    return db and db.collection or {}
end

function Souls.GetByGuid(guid)
    local db = Db()
    if not db or not guid then return nil, nil end
    return db.shards[guid], hiddenNames[guid]
end

function Souls.HiddenName(guid)
    return guid and hiddenNames[guid] or nil
end

function Souls.GetByBagSlot(bag, slot)
    if type(bag) ~= "number" or type(slot) ~= "number" then return nil, nil, nil end
    local guid = GuidAt(bag, slot)
    if not guid then return nil, nil, nil end
    local rec, hidden = Souls.GetByGuid(guid)
    return rec, hidden, guid
end

function Souls.GetStoneByGuid(guid)
    local db = Db()
    if not db or not guid then return nil, nil end
    local rec = db.healthstones[guid] or db.soulstones[guid]
    return rec, hiddenNames[guid]
end

function Souls.GetWeaponSoul(itemId, itemGuid)
    local db = Db()
    if not db or not db.weapon or type(db.weapon.soul) ~= "table" then return nil, nil end
    local stones = ns.Stones and ns.Stones.State and select(2, ns.Stones.State())
    if not (stones and stones[db.weapon.kind]) then return nil, nil end
    if Plain(GetInventoryItemID, "player", Core.MAIN_HAND_SLOT) ~= itemId then return nil, nil end
    local slotGuid
    if ItemLocation and C_Item and C_Item.GetItemGUID then
        slotGuid = Plain(function()
            return C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(Core.MAIN_HAND_SLOT))
        end)
    end
    if type(itemGuid) == "string" and type(slotGuid) == "string" and itemGuid ~= slotGuid then return nil, nil end
    return db.weapon.soul, weaponHidden
end

function Souls.GetSelfStoneSoul()
    local db = Db()
    if not db or not db.selfStone or type(db.selfStone.soul) ~= "table" then return nil, nil end
    local now = (GetServerTime and GetServerTime()) or time()
    if type(db.selfStone.at) ~= "number" or now - db.selfStone.at > 31 * 60 then return nil, nil end
    return db.selfStone.soul, selfStoneHidden
end

local soulstoneUses

local function IsSoulstoneUse(spellId)
    if not soulstoneUses then soulstoneUses = Core.ToSet(Core.SOULSTONE_AURAS or {}) end
    return not IsSecret(spellId) and soulstoneUses[spellId] == true
end

function Souls.IsSoulstoneAura(spellId) return IsSoulstoneUse(spellId) end

function Souls.GetDemonSoul(unitGuid)
    local db = Db()
    if not db or not db.demon or not unitGuid then return nil, nil end
    if db.demon.guid == unitGuid then
        return db.demon.soul, hiddenNames[unitGuid]
    end
    return nil, nil
end

function Souls.NextSoul()
    if ns.demoData and Core.DEMO and Core.DEMO.nextSoul then
        return Core.DEMO.nextSoul, nil
    end
    local db = Db()
    if not db then return nil, nil end
    local guids = RemainingGuids(bagSnapshot)
    if #guids == 0 then
        local fresh = {}
        ScanBagsInto(fresh, {})
        bagSnapshot = fresh
        guids = RemainingGuids(fresh)
    end
    local guid, rec = Core.PickNextSoul(guids, db.shards)
    if not guid then return nil, nil end
    return rec, hiddenNames[guid], guid
end

function Souls.PickAutoDestroy(looseSlots)
    local db = Db()
    if not db then return nil end
    local entries = {}
    for _, place in ipairs(looseSlots or {}) do
        local guid = GuidAt(place.bag, place.slot)
        entries[#entries + 1] = { bag = place.bag, slot = place.slot, guid = guid }
    end
    return Core.PickAutoDestroyShard(entries, db.shards)
end

function Souls.HasUnlockedShard()
    if not (C_Item and C_Item.GetItemGUID) then return true end
    local db = Db()
    if not db then return true end
    local fresh = {}
    ScanBagsInto(fresh, {})
    local guids = RemainingGuids(fresh)
    if #guids == 0 then return false end
    return Core.HasUnlockedSoul(guids, db.shards)
end

function Souls.MarkPendingDestroy(bag, slot)
    if type(bag) ~= "number" or type(slot) ~= "number" then return end
    pendingDestroy = { guid = GuidAt(bag, slot), at = GetTime() }
end

function Souls.SpeechSoul(subject)
    local db = Db()
    if not db then return nil end
    if subject == "soulstone" then
        for guid in pairs(stoneSnapshot) do
            if db.soulstones[guid] then
                return Core.SoulSpeechText(db.soulstones[guid], Text)
            end
        end
    end
    local rec = Souls.NextSoul()
    return Core.SoulSpeechText(rec, Text)
end

function Souls.FormatShareText(record)
    local qualityIdx = Core.SOUL_TIER_QUALITY[record and record.tier or "unknown"] or 1
    local qualityDesc = _G["ITEM_QUALITY" .. qualityIdx .. "_DESC"] or Text.SOUL_UNKNOWN
    local className
    if record and record.kind == "player" and record.rank then
        className = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[record.rank]) or record.rank
    end
    return Core.SoulShareText(record, Text, qualityDesc, className)
end

function Souls.ClassInfo(classToken)
    if type(classToken) ~= "string" or classToken == "" then return nil end
    local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classToken]) or classToken
    local c = (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]) or (C_ClassColor and Plain(C_ClassColor.GetClassColor, classToken))
    local hex
    if type(c) == "table" and c.r and c.g and c.b then
        hex = string.format("|cff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
    end
    return { name = name, hex = hex }
end

function Souls.ToggleLockByGuid(guid)
    local db = Db()
    if not db or not guid then return false end
    local rec = db.shards[guid]
    if not rec then
        rec = Core.UnknownSoulRecord(NowTime())
        db.shards[guid] = rec
    end
    rec.locked = not rec.locked
    if ns.SoulBags and ns.SoulBags.Refresh then ns.SoulBags.Refresh() end
    if ns.Shards and ns.Shards.Button and ns.Tips then
        ns.Tips.Redraw(ns.Shards.Button())
    end
    if type(GameTooltip) == "table" and GameTooltip.IsShown and GameTooltip:IsShown() then
        local owner = GameTooltip.GetOwner and GameTooltip:GetOwner()
        if owner and owner.UpdateTooltip then owner:UpdateTooltip() end
    end
    Log("Toggled lock on " .. guid .. " -> " .. tostring(rec.locked))
    return true
end

local function ToggleOnce(guid)
    local now = GetTime()
    if lastToggle and lastToggle.guid == guid and now - lastToggle.at < 0.3 then return false end
    lastToggle = { guid = guid, at = now }
    return Souls.ToggleLockByGuid(guid)
end

function Souls.ToggleLock(bag, slot)
    if Plain(C_Container and C_Container.GetContainerItemID, bag, slot) ~= Core.SOUL_SHARD_ITEM then
        return false
    end
    local guid = GuidAt(bag, slot)
    if not guid then return false end
    return ToggleOnce(guid)
end

local function OnPickupContainerItem(bag, slot)
    if altLockSuppressed or not Souls.DisplayOn() then return end
    if type(IsAltKeyDown) ~= "function" or not IsAltKeyDown() then return end
    if type(GetMouseButtonClicked) == "function" then
        local btn = GetMouseButtonClicked()
        if btn and btn ~= "LeftButton" then return end
    end
    if Plain(C_Container and C_Container.GetContainerItemID, bag, slot) ~= Core.SOUL_SHARD_ITEM then
        local kind, itemId = GetCursorInfo and GetCursorInfo()
        if kind ~= "item" or itemId ~= Core.SOUL_SHARD_ITEM then return end
    end
    local guid
    if C_Cursor and C_Cursor.GetCursorItem and C_Item and C_Item.GetItemGUID then
        local loc = Plain(C_Cursor.GetCursorItem)
        if loc then guid = Plain(C_Item.GetItemGUID, loc) end
    end
    if not guid then
        for g, pos in pairs(bagSnapshot) do
            if pos.bag == bag and pos.slot == slot then guid = g; break end
        end
    end
    if not guid then guid = GuidAt(bag, slot) end
    if guid then
        ToggleOnce(guid)
        if type(ClearCursor) == "function" then ClearCursor() end
    end
end

local function IsSelfLootMessage(msg, author)
    local player = Plain(UnitName, "player")
    if type(author) == "string" and player and (author == player or author:match("^([^%-]+)") == player) then
        return true
    end
    for _, key in ipairs({ "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_SELF", "LOOT_ITEM_CREATED_SELF" }) do
        local fmt = _G[key]
        if type(fmt) == "string" then
            local prefix = fmt:match("^(.-)%%s")
            if prefix and prefix ~= "" and msg:sub(1, #prefix) == prefix then
                return true
            end
        end
    end
    return false
end

local function ActiveCapturePreviewRecord()
    local db = Db()
    if capture and CaptureActive(GetTime()) then
        if not capture.previewTier then
            capture.previewTier = Core.SoulRollTierWithPity(capture, db)
        end
        local name = capture.name
        local ended = lastEncounterEnd
        if ended and Core.SoulLateBossMatch(capture.startedAt, capture.stoppedAt, ended.at, GetTime()) then
            local boss = Core.MatchEncounterBoss(ended.name, ended.unitStatus, capture.creatureId)
            if boss then
                local raised = { tier = capture.previewTier }
                Core.SoulRaiseTier(raised, ended.kind)
                capture.previewTier = raised.tier
                name = boss
            end
        end
        return {
            name = name,
            kind = capture.kind,
            level = capture.level,
            delta = capture.delta,
            rank = capture.rank,
            boss = capture.boss,
            place = capture.place,
            room = capture.room,
            tier = capture.previewTier,
        }
    end
    return db and db.last or nil
end

local lootedByTitle = {}

local sharedByToken, sharedCount = {}, 0

local function NewToken(entry)
    sharedCount = sharedCount + 1
    local token = Core.SOUL_SHARE_TOKEN_BASE + sharedCount % Core.SOUL_SHARE_TOKEN_SPAN
    sharedByToken[token] = entry
    return token
end

function Souls.GetByTitle(title)
    if type(title) ~= "string" or title == "" then return nil, nil, nil end
    local db = Db()
    local entry = lootedByTitle[title]
    if entry then
        if entry.guid and db and db.shards[entry.guid] then
            return db.shards[entry.guid], hiddenNames[entry.guid], entry.guid
        end
        return entry.record, entry.hidden, nil
    end
    if db then
        for guid, rec in pairs(db.shards) do
            if Core.SoulTooltipTitle(rec, Text) == title then
                return rec, hiddenNames[guid], guid
            end
        end
    end
    return nil, nil, nil
end

local heldLoot, heldCount = {}, 0
local HELD_LOOT_MAX = 4

local function EncounterRunning()
    return type(IsEncounterInProgress) == "function" and Plain(IsEncounterInProgress) == true
end

local function BuildLootText(rec, guid, hidden, linkData)
    local title = Core.SoulTooltipTitle(rec, Text)
    lootedByTitle[title] = { guid = guid, record = rec, hidden = hidden }
    local token = NewToken({ record = rec, hidden = hidden, guid = guid })
    local link = Core.SoulTierHex(rec.tier) .. "|H" .. Core.SoulLinkWithToken(linkData, token) .. "|h[" .. title .. "]|h|r"
    local modified = Core.Gradient(Text.SOUL_LOOT_YOU_GET, Core.GRADIENT_HEADING) .. "|r " .. link
    if hidden ~= nil and not rec.name then
        local ok, named = pcall(function()
            local nameTitle = string.format(Text.SOUL_TITLE, hidden)
            return Core.Gradient(Text.SOUL_LOOT_YOU_GET, Core.GRADIENT_HEADING) .. "|r " .. Core.SoulTierHex(rec.tier)
                .. "|H" .. Core.SoulLinkWithToken(linkData, NewToken({ record = rec, hidden = hidden, guid = guid }))
                .. "|h[" .. nameTitle .. "]|h|r"
        end)
        if ok and named ~= nil then modified = named end
    end
    return modified
end

function Souls.FlushHeldLoot()
    if heldCount == 0 then return end
    local db = Db()
    local info = ChatTypeInfo and ChatTypeInfo.LOOT or { r = 1, g = 1, b = 1 }
    local lines = {}
    for lineId, h in pairs(heldLoot) do
        heldLoot[lineId] = nil
        local rec = (db and db.shards[h.guid]) or h.rec
        lines[#lines + 1] = BuildLootText(rec, h.guid, h.hidden, h.linkData)
    end
    heldCount = 0
    for _, text in ipairs(lines) do
        for i = 1, NUM_CHAT_WINDOWS or 10 do
            local frame = _G["ChatFrame" .. i]
            if frame and frame.AddMessage and frame:IsEventRegistered("CHAT_MSG_LOOT") then
                frame:AddMessage(text, info.r, info.g, info.b)
            end
        end
    end
end

function Souls.FilterLootMessage(_, _, msg, author, ...)
    if not Souls.DisplayOn() then return false end
    if type(msg) ~= "string" or IsSecret(msg) then return false end
    if not msg:find("item:" .. Core.SOUL_SHARD_ITEM .. ":", 1, true) then return false end
    if not IsSelfLootMessage(msg, author) then return false end

    Souls.ScanNow()
    local rec
    if capture and CaptureActive(GetTime()) and #capture.pendingGuids > 0 then
        local db = Db()
        rec = db and db.shards[capture.pendingGuids[#capture.pendingGuids]]
    end
    rec = rec or ActiveCapturePreviewRecord()
    local linkData = msg:match("|H(item:" .. Core.SOUL_SHARD_ITEM .. ":[^|]+)|h")
    if rec and linkData then
        local guid = capture and capture.pendingGuids[#capture.pendingGuids]
        local hidden
        if guid then
            hidden = hiddenNames[guid]
        elseif capture and CaptureActive(GetTime()) then
            hidden = capture.hiddenName
        end
        local lineId = select(9, ...)
        if guid and type(lineId) == "number" then
            local held = heldLoot[lineId]
            if held then return true end
            if EncounterRunning() then
                heldLoot[lineId] = { msg = msg, linkData = linkData, guid = guid, rec = rec, hidden = hidden }
                heldCount = heldCount + 1
                if C_Timer and C_Timer.After then C_Timer.After(HELD_LOOT_MAX, Souls.FlushHeldLoot) end
                return true
            end
        end
        return false, BuildLootText(rec, guid, hidden, linkData), author, ...
    end
    local function PaintLink(_, data, inner)
        return "|cffffffff|H" .. data .. "|h[" .. Core.Gradient(inner, Core.GRADIENT_HEADING) .. "|cffffffff]|h|r"
    end
    local modified = msg:gsub("(|c%x+|H(item:" .. Core.SOUL_SHARD_ITEM .. ":[^|]+)|h%[(.-)%]|h|r)", PaintLink)
    if modified == msg then
        modified = msg:gsub("(|H(item:" .. Core.SOUL_SHARD_ITEM .. ":[^|]+)|h%[(.-)%]|h)", PaintLink)
    end
    return false, modified, author, ...
end

local function TierWords()
    local words = {}
    local english = { poor = "common", common = "common", uncommon = "uncommon", rare = "rare", epic = "epic", legendary = "legendary" }
    for word, tier in pairs(english) do words[word] = tier end
    for tier, quality in pairs(Core.SOUL_TIER_QUALITY) do
        local desc = _G["ITEM_QUALITY" .. quality .. "_DESC"]
        if type(desc) == "string" and tier ~= "unknown" then words[string.lower(desc)] = tier end
    end
    return words
end

local function ShareFormats()
    local formats = { Text.SOUL_SHARE_TAG }
    local base = ns.TextEnglish and ns.TextEnglish.SOUL_SHARE_TAG
    if base and base ~= Text.SOUL_SHARE_TAG then formats[#formats + 1] = base end
    return formats
end

function Souls.GetShared(link)
    if type(link) ~= "string" then return nil end
    local entry = sharedByToken[Core.SoulLinkToken(link:match("item:[^|]*") or link) or 0]
    if entry and entry.record then
        local db = Db()
        local live = entry.guid and db and db.shards[entry.guid]
        return { record = live or entry.record, hidden = entry.hidden }
    end
    return entry
end

function Souls.FilterChatMessage(_, _, msg, ...)
    if not Souls.DisplayOn() or type(msg) ~= "string" or IsSecret(msg) then return false end
    if not msg:find("item:" .. Core.SOUL_SHARD_ITEM .. ":", 1, true) then return false end
    local words = TierWords()
    local modified = Core.RewriteSoulShares(msg, Core.SOUL_SHARD_ITEM, ShareFormats(), function(tierWord, body)
        local info = Core.SoulSharedInfo(tierWord, body, Text, words)
        if not info then return nil end
        return NewToken(info)
    end)
    if modified == msg then return false end
    return false, modified, ...
end

local function ActiveEditBox()
    if ChatFrameUtil and ChatFrameUtil.GetActiveWindow then
        local w = ChatFrameUtil.GetActiveWindow()
        if w then return w end
    end
    if type(ChatEdit_GetActiveWindow) == "function" then
        local w = ChatEdit_GetActiveWindow()
        if w then return w end
    end
    if CommunitiesFrame and CommunitiesFrame.ChatEditBox and CommunitiesFrame.ChatEditBox:HasFocus() then
        return CommunitiesFrame.ChatEditBox
    end
    return nil
end

local function CleanGradientShardLink(text)
    local unwrapped = text:gsub("|c%x%x%x%x%x%x%x%x(|Hitem:" .. Core.SOUL_SHARD_ITEM .. ":[^|]+|h.-|h)|r", "%1")
    return unwrapped:gsub("|H(item:" .. Core.SOUL_SHARD_ITEM .. ":[^|]+)(|h)(.-)(|h)", function(data, head, _, tail)
        return "|cffffffff|H" .. Core.SoulLinkStrip(data) .. head .. "[" .. Text.SOUL_SHARD_NAME .. "]" .. tail .. "|r"
    end)
end

local function BagSlotFromButton(btn)
    if type(btn) ~= "table" then return nil, nil end
    if type(btn.GetBagID) == "function" and type(btn.GetID) == "function" then
        local bag, slot = btn:GetBagID(), btn:GetID()
        if type(bag) == "number" and type(slot) == "number" then return bag, slot end
    end
    if type(btn.GetBankTabID) == "function" and type(btn.GetContainerSlotID) == "function" then
        local bag, slot = btn:GetBankTabID(), btn:GetContainerSlotID()
        if type(bag) == "number" and type(slot) == "number" then return bag, slot end
    end
    if type(btn.GetBag) == "function" and type(btn.GetID) == "function" then
        local bag, slot = btn:GetBag(), btn:GetID()
        if type(bag) == "number" and type(slot) == "number" then return bag, slot end
    end
    if type(btn.ARK_Data) == "table" and type(btn.ARK_Data.blizzard_id) == "number" and type(btn.GetID) == "function" then
        local slot = btn:GetID()
        if type(slot) == "number" then return btn.ARK_Data.blizzard_id, slot end
    end
    if type(btn.details) == "table" and type(btn.details.itemLocation) == "table" then
        local loc = btn.details.itemLocation
        if type(loc.bagID) == "number" and type(loc.slotIndex) == "number" then return loc.bagID, loc.slotIndex end
    end
    if type(btn.GetParent) == "function" and type(btn.GetID) == "function" then
        local parent = btn:GetParent()
        if parent and type(parent.GetID) == "function" then
            local bag, slot = parent:GetID(), btn:GetID()
            if type(bag) == "number" and type(slot) == "number" then return bag, slot end
        end
    end
    return nil, nil
end

function Souls.OnBagButtonClick(btn, mouseButton, bag, slot)
    if altLockSuppressed or not Souls.DisplayOn() or mouseButton ~= "LeftButton" then return end
    if type(IsAltKeyDown) ~= "function" or not IsAltKeyDown() then return end
    if type(bag) ~= "number" or type(slot) ~= "number" then bag, slot = BagSlotFromButton(btn) end
    if bag and slot then Souls.ToggleLock(bag, slot) end
end

local function HoveredShardGuid()
    local candidates = {}
    if type(GameTooltip) == "table" and GameTooltip.GetOwner then
        local owner = GameTooltip:GetOwner()
        if owner then candidates[#candidates + 1] = owner end
    end
    if type(GetMouseFoci) == "function" then
        local foci = GetMouseFoci()
        if type(foci) == "table" then
            for _, f in ipairs(foci) do candidates[#candidates + 1] = f end
        end
    elseif type(GetMouseFocus) == "function" then
        local f = GetMouseFocus()
        if f then candidates[#candidates + 1] = f end
    end
    for _, frame in ipairs(candidates) do
        local bag, slot = BagSlotFromButton(frame)
        if bag and slot and Plain(C_Container and C_Container.GetContainerItemID, bag, slot) == Core.SOUL_SHARD_ITEM then
            local guid = GuidAt(bag, slot)
            if guid then return guid end
        end
    end
    return nil
end

local insertingLink = false

local function OnInsertLink(text)
    if insertingLink or not Souls.DisplayOn() or type(text) ~= "string" then return end
    if not text:find("item:" .. Core.SOUL_SHARD_ITEM .. ":", 1, true) then return end
    local eb = ActiveEditBox()
    if not eb then return end

    insertingLink = true
    local shardPattern = "%[" .. Text.SOUL_SHARD_NAME:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1") .. "%]"
    if text:find("|Hitem:" .. Core.SOUL_SHARD_ITEM .. ":[^|]+|h.*|c%x%x%x%x%x%x%x%x", 1)
        or not text:find(shardPattern, 1) then
        local cur = eb.GetText and eb:GetText()
        if type(cur) == "string" and cur:find(text, 1, true) then
            local clean = CleanGradientShardLink(text)
            eb:SetText(cur:gsub(text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"), clean, 1))
        end
        insertingLink = false
        return
    end

    local guid = HoveredShardGuid()
    if guid then
        local rec = Souls.GetByGuid(guid)
        local suffix = " " .. Souls.FormatShareText(rec)
        if eb.Insert then eb:Insert(suffix) end
    end
    insertingLink = false
end

local function ResetSessionState()
    capture = nil
    pressedDrain = nil
    sentHint = nil
    pendingSpend = nil
    pendingDestroy = nil
    pendingStone = nil
    pendingDemon = nil
    pendingRefund = nil
    lastEncounterEnd = nil
end

PromoteLateShard = function(cap, guid, rec, now)
    local ended = lastEncounterEnd
    if not ended or not Core.SoulLateBossMatch(cap.startedAt, cap.stoppedAt, ended.at, now) then return end
    local bossName = Core.MatchEncounterBoss(ended.name, ended.unitStatus, cap.creatureId)
    if not bossName then return end
    local db = Db()
    rec.name = bossName
    Core.SoulRaiseTier(rec, ended.kind)
    if not cap.boss then rec.evidence = "timing" end
    hiddenNames[guid] = nil
    if db then Core.RecordSoulCollection(db.collection, rec, cap.creatureId) end
    for i, pending in ipairs(cap.pendingGuids) do
        if pending == guid then table.remove(cap.pendingGuids, i); break end
    end
    Log("Encounter promoted late shard -> " .. bossName)
end

local function PromoteEncounterSouls(encounterName, success, unitStatus)
    local _, _, instType = CurrentPlace()
    local bossKind = (instType == "raid") and "raid" or (instType == "pvp" and "general" or "dungeon")
    Log("Encounter end: " .. tostring(encounterName) .. " success=" .. tostring(success) .. " place=" .. tostring(instType)
        .. " pending=" .. tostring(capture and #capture.pendingGuids or 0))
    if success ~= 1 then return end
    lastEncounterEnd = { at = GetTime(), name = encounterName, unitStatus = unitStatus, kind = bossKind }
    local db = Db()
    if not db then return end
    local now = GetTime()

    if capture and #capture.pendingGuids > 0 then
        local byTiming = not capture.boss
        local matched = Core.SoulTimingMatchesBoss(capture.startedAt, capture.stoppedAt, capture.lastShardAt, now)
        local thisFight = not encounterStartedAt or (capture.startedAt or 0) >= encounterStartedAt
        if (capture.boss and thisFight) or matched then
            local bossName = Core.MatchEncounterBoss(encounterName, unitStatus, capture.creatureId)
            if bossName then
                for _, guid in ipairs(capture.pendingGuids) do
                    local rec = db.shards[guid]
                    if rec then
                        rec.name = bossName
                        Core.SoulRaiseTier(rec, bossKind)
                        if byTiming then rec.evidence = "timing" end
                        hiddenNames[guid] = nil
                        Core.RecordSoulCollection(db.collection, rec, capture.creatureId)
                    end
                end
                if db.last and capture.pendingGuids[#capture.pendingGuids] then
                    local lastRec = db.shards[capture.pendingGuids[#capture.pendingGuids]]
                    if lastRec then db.last = lastRec end
                end
                Log("Encounter promoted " .. tostring(#capture.pendingGuids) .. " shard(s) -> " .. bossName)
                capture.pendingGuids = {}
                Souls.FlushHeldLoot()
                if ns.SoulBags and ns.SoulBags.Refresh then ns.SoulBags.Refresh() end
                if ns.SoulBags and ns.SoulBags.RefreshBetterBags then ns.SoulBags.RefreshBetterBags() end
                if ns.Shards and ns.Shards.Button and ns.Tips then
                    ns.Tips.Redraw(ns.Shards.Button())
                end
            end
        end
    end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        local isInitialLogin = ...
        targetRevision = targetRevision + 1
        targetNameCache = nil
        Souls.ResolvePendingWhispers()
        ResetSessionState()
        bagSnapshot, stoneSnapshot = {}, {}
        ScanBagsInto(bagSnapshot, stoneSnapshot)
        if isInitialLogin or not prunedAtLogin then
            prunedAtLogin = true
            prunePending = true
        end
        PruneIfBagsRead()
        if ns.SoulBags and ns.SoulBags.Refresh then ns.SoulBags.Refresh() end
    elseif event == "PLAYER_LOGOUT" then
        Souls.ResolvePendingWhispers()
        ResetSessionState()
    elseif event == "PLAYER_TARGET_CHANGED" then
        targetRevision = targetRevision + 1
        pressedDrain = nil
        targetNameCache = nil
        local full = UnitFullName("target")
        if full then
            local place = CurrentPlace()
            local isPlayer = Plain(UnitIsPlayer, "target") == true
            targetNameCache = { name = full, revision = targetRevision, isPlayer = isPlayer, place = place }
            if not InCombat() and isPlayer then
                local short = Plain(UnitName, "target")
                if short and full ~= short then
                    surnameCache[short] = full
                end
            end
        end
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
        QueueWhisperResolve()
    elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
        local text = ...
        local lineId = select(11, ...)
        local senderGuid = select(12, ...)
        if type(text) == "string" and not IsSecret(text) and type(senderGuid) == "string" and not IsSecret(senderGuid) then
            local token, name = Core.ParseSoulWhisper(text)
            if token and name then ApplyWhisperName(token, name, senderGuid) end
        elseif next(whisperRequests) and type(lineId) == "number" and not IsSecret(lineId) then
            local count = 0
            for _ in pairs(whisperLines) do count = count + 1 end
            if count < 32 then
                whisperLines[lineId] = GetTime() + Core.SOUL_WHISPER_TTL
                lastWhisperStatus = "restricted; retained line " .. tostring(lineId)
                Log("Soul whisper " .. lastWhisperStatus)
            end
        end
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
        ScanBank()
        if ns.SoulBags and ns.SoulBags.Refresh then ns.SoulBags.Refresh() end
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
    elseif event == "BAG_UPDATE_DELAYED" then
        QueueScan()
    elseif event == "UNIT_SPELLCAST_SENT" then
        local _, targetName, _, spellId = ...
        if IsSoulstoneUse(spellId) then
            local own = Plain(UnitName, "player")
            local isSelf = IsSecret(targetName) == false and (targetName == nil or targetName == "" or targetName == own)
            stoneUse = nil
            if isSelf then
                for guid in pairs(stoneSnapshot) do
                    local rec = Db() and Db().soulstones[guid]
                    if rec then
                        stoneUse = { soul = Core.Copy and Core.Copy(rec) or rec, hidden = hiddenNames[guid] }
                        break
                    end
                end
            end
        end
        if Core.SoulSpenderKind(spellId) == "demon" then
            demonSentPet = Plain(UnitGUID, "pet")
        end
        if Core.IsDrainSoul(spellId) then
            sentHint = {
                spellId = spellId,
                targetName = not IsSecret(targetName) and targetName or nil,
                at = GetTime(),
            }
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        local _, _, spellId = ...
        if Core.IsDrainSoul(spellId) then
            local unit = ResolveDrainUnit()
            if unit then
                local meta
                if unit == "target" and pressedDrain and pressedDrain.revision == targetRevision and pressedDrain.expires >= GetTime() then
                    meta = pressedDrain.meta
                else
                    meta = ReadUnitMetadata(unit)
                end
                pressedDrain = nil
                meta.startedAt = GetTime()
                meta.pendingGuids = meta.pendingGuids or {}
                meta.records = meta.records or {}
                capture = meta
                if not meta.name and meta.hiddenName then
                    RequestSoulWhisper(meta)
                end
                Log("Drain Soul started on " .. tostring(meta.name or "hidden") .. " (" .. tostring(meta.kind) .. ")")
            end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        local _, _, spellId = ...
        if Core.IsDrainSoul(spellId) and capture and not capture.stoppedAt then
            capture.stoppedAt = GetTime()
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellId = ...
        if IsSoulstoneUse(spellId) then
            local db = Db()
            if db then
                db.selfStone = stoneUse and { soul = stoneUse.soul, at = (GetServerTime and GetServerTime()) or time() } or nil
                selfStoneHidden = stoneUse and stoneUse.hidden or nil
            end
            stoneUse = nil
        end
        if Core.IsSummonImp(spellId) then
            local db = Db()
            if db then db.demon = nil end
            pendingDemon = nil
            Log("Summon Imp cleared demon soul")
        else
            local kind = Core.SoulSpenderKind(spellId)
            if kind then
                pendingSpend = { kind = kind, spellId = spellId, at = GetTime() }
                if kind == "demon" then
                    pendingSpend.prevPetGuid = demonSentPet
                    demonSentPet = nil
                end
                Log("Pending spend kind=" .. kind)
            end
        end
    elseif event == "UNIT_PET" then
        if pendingDemon and (GetTime() - pendingDemon.at) <= Core.SOUL_SPEND_WINDOW then
            BindDemonIfOut()
        end
    elseif event == "ENCOUNTER_START" then
        encounterStartedAt = GetTime()
    elseif event == "ENCOUNTER_END" then
        local _, encounterName, _, _, success, unitStatus = ...
        PromoteEncounterSouls(encounterName, success, unitStatus)
    end
end)

function Souls.OnEvent(event, ...)
    local fn = events:GetScript("OnEvent")
    if fn then fn(events, event, ...) end
end

function Souls.DebugReport()
    local db = Db()
    local named, unknown, locked, banked, collected = 0, 0, 0, 0, 0
    if db then
        for _, rec in pairs(db.shards) do
            if rec.name then named = named + 1 else unknown = unknown + 1 end
            if rec.locked then locked = locked + 1 end
        end
        for _, loc in pairs(db.seen) do
            if loc == "bank" then banked = banked + 1 end
        end
        for _ in pairs(db.collection) do
            collected = collected + 1
        end
    end
    local pendingCount = capture and #capture.pendingGuids or 0
    local pendingWhispers, retainedLines = 0, 0
    for _ in pairs(whisperRequests) do pendingWhispers = pendingWhispers + 1 end
    for _ in pairs(whisperLines) do retainedLines = retainedLines + 1 end
    local restricted = C_RestrictedActions and Plain(C_RestrictedActions.IsAddOnRestrictionActive, 4)
    local lines = {
        string.format("Souls: named=%d, unknown=%d, locked=%d, banked=%d, collected=%d, pending=%d, mapRestricted=%s",
            named, unknown, locked, banked, collected, pendingCount, tostring(restricted == true)),
        string.format("  pendingWhispers=%d, retainedLines=%d, lastWhisper=%s",
            pendingWhispers, retainedLines, lastWhisperStatus),
    }
    for _, entry in ipairs(debugLog) do
        lines[#lines + 1] = "  " .. entry
    end
    return lines
end

Souls.SHARE_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_CHANNEL", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
}

local hooksInstalled = false

local function InstallHooks()
    if hooksInstalled then return end
    hooksInstalled = true
    if type(hooksecurefunc) == "function" then
        if C_Container and type(C_Container.PickupContainerItem) == "function" then
            hooksecurefunc(C_Container, "PickupContainerItem", OnPickupContainerItem)
        end
        if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then
            hooksecurefunc(ChatFrameUtil, "InsertLink", OnInsertLink)
        end
        if type(ChatEdit_InsertLink) == "function" and (not ChatFrameUtil or ChatEdit_InsertLink ~= ChatFrameUtil.InsertLink) then
            hooksecurefunc("ChatEdit_InsertLink", OnInsertLink)
        end
        if type(UseAction) == "function" then
            hooksecurefunc("UseAction", function(slot)
                if IsSecret(slot) or type(slot) ~= "number" then return end
                local ok, actionType, id = pcall(GetActionInfo, slot)
                if not ok then actionType, id = nil, nil end
                if IsSecret(actionType) then actionType = nil end
                if IsSecret(id) then id = nil end
                local spellId = C_ActionBar and type(C_ActionBar.GetSpell) == "function" and Plain(C_ActionBar.GetSpell, slot)
                if type(spellId) == "number" then
                    OnAbilityPressed(spellId, actionType == nil or actionType == "macro")
                elseif actionType == "spell" and type(id) == "number" then
                    OnAbilityPressed(id, false)
                end
            end)
        end
        if type(CastSpellByID) == "function" then
            hooksecurefunc("CastSpellByID", function(spellId) OnAbilityPressed(spellId, false) end)
        end
        if C_Spell and type(C_Spell.CastSpell) == "function" then
            hooksecurefunc(C_Spell, "CastSpell", function(spellId) OnAbilityPressed(spellId, false) end)
        end
    end
    local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if type(addFilter) == "function" then
        if type(securecall) == "function" then
            securecall(addFilter, "CHAT_MSG_LOOT", Souls.FilterLootMessage)
            securecall(addFilter, "CHAT_MSG_WHISPER", Souls.FilterWhisperMessage)
            securecall(addFilter, "CHAT_MSG_WHISPER_INFORM", Souls.FilterWhisperMessage)
        else
            addFilter("CHAT_MSG_LOOT", Souls.FilterLootMessage)
            addFilter("CHAT_MSG_WHISPER", Souls.FilterWhisperMessage)
            addFilter("CHAT_MSG_WHISPER_INFORM", Souls.FilterWhisperMessage)
        end
        for _, ev in ipairs(Souls.SHARE_EVENTS) do
            if type(securecall) == "function" then
                securecall(addFilter, ev, Souls.FilterChatMessage)
            else
                addFilter(ev, Souls.FilterChatMessage)
            end
        end
    end
end

local function RegUnit(ev, unit)
    if events.RegisterUnitEvent then
        events:RegisterUnitEvent(ev, unit)
    else
        events:RegisterEvent(ev)
    end
end

table.insert(ns.onLoad, function()
    InstallHooks()
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_LOGOUT")
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    events:RegisterEvent("BANKFRAME_OPENED")
    events:RegisterEvent("BANKFRAME_CLOSED")
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:RegisterEvent("ENCOUNTER_START")
    events:RegisterEvent("ENCOUNTER_END")
    events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("CHAT_MSG_WHISPER")
    events:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
    RegUnit("UNIT_SPELLCAST_SENT", "player")
    RegUnit("UNIT_SPELLCAST_CHANNEL_START", "player")
    RegUnit("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    RegUnit("UNIT_SPELLCAST_SUCCEEDED", "player")
    RegUnit("UNIT_PET", "player")
end)
