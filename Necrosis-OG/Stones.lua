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

local Stones = { changed = {}, casts = {} }
ns.Stones = Stones
local IsSecret, Plain = ns.Game.IsSecret, ns.Game.Plain
local STONES = {
    healthstone = { list = Core.HEALTHSTONES, create = "createHealthstone", art = "HealthstoneButton",
        name = "NecrosisOGHealthstoneButton", noStone = "NO_HEALTHSTONE", alwaysUse = true },
    soulstone = { list = Core.SOULSTONES, create = "createSoulstone", art = "SoulstoneButton",
        name = "NecrosisOGSoulstoneButton", noStone = "NO_SOULSTONE", onFriend = true, alwaysUse = true },
}
if Core.FEATURES.firestone then
    STONES.firestone = { list = Core.FIRESTONES, create = "createFirestone", art = "FirestoneButton",
        name = "NecrosisOGFirestoneButton", noStone = "NO_FIRESTONE", onWeapon = true }
end

if Core.FEATURES.spellstone then
    STONES.spellstone = { list = Core.SPELLSTONES, create = "createSpellstone", art = "SpellstoneButton",
        name = "NecrosisOGSpellstoneButton", noStone = "NO_SPELLSTONE", onWeapon = true }
end

Stones.KINDS = Core.STONE_KEYS or { "firestone", "spellstone", "healthstone", "soulstone" }

local function StoneList(kind)
    local list = {}
    for _, id in ipairs(STONES[kind].list) do list[#list + 1] = id end
    return list
end

local function BuildStoneLists()
    for kind, stone in pairs(STONES) do
        local list = StoneList(kind)
        stone.items = Core.ToSet(list)
        if kind == "soulstone" and Core.FEATURES.soulstoneDirectCast then
            local name = ns.Game.SpellName(Core.SPELLS.createSoulstone[1])
            stone.useMacro = Core.SoulstoneDirectMacro(name, nil, "friend")
            stone.selfMacro = Core.SoulstoneDirectMacro(name, nil, "me")
        else
            stone.useMacro = Core.UseMacro(list, stone.onFriend)
            stone.selfMacro = stone.onFriend and Core.UseMacro(list, true, true) or nil
        end
        if stone.onWeapon then stone.useMacro = stone.useMacro .. "\n/use " .. Core.MAIN_HAND_SLOT end
    end
end

local held = {}
local equipped = {}

local function ScanBags()
    local found = {}
    local lastBag = type(NUM_BAG_SLOTS) == "number" and NUM_BAG_SLOTS or 4
    for bag = 0, lastBag do
        local count = Plain(C_Container.GetContainerNumSlots, bag)
        if type(count) == "number" then
            for slot = 1, count do
                local id = Plain(C_Container.GetContainerItemID, bag, slot)
                if type(id) == "number" then
                    for kind, stone in pairs(STONES) do
                        if stone.items[id] and not found[kind] then found[kind] = { id = id, bag = bag, slot = slot } end
                    end
                end
            end
        end
    end
    return found
end

local function ReadEnchant(slotName, slotNumber)
    local slot = Enum and Enum.WeaponSlot and Enum.WeaponSlot[slotName] or slotNumber
    local enchants = Plain(C_Item and C_Item.GetWeaponEnchantInfo, slot)
    local ok, imbue, temp = pcall(Core.WeaponEnchants, enchants)
    if not ok then return nil, nil end
    return imbue, temp
end

local enchantSpan = {}

local function AttributedKind()
    local saved = ns.db.buttons.weaponStone
    if saved == "firestone" or saved == "spellstone" then return saved end
    local known = ns.Buttons and ns.Buttons.IsKnown or function() return false end
    return Stones.WeaponKind(known) or "firestone"
end

local hasMainHand = false

local oilOn = false
local oilEnding = nil
local applied = nil
local APPLIED_SECONDS = 20

local function LearnEnchant(id)
    if not applied then return end
    if GetTime() - applied.at > APPLIED_SECONDS then applied = nil return end
    if type(id) == "number" and id ~= applied.before then
        local learned = ns.db.buttons.stoneEnchants
        if type(learned) ~= "table" then learned = {} ns.db.buttons.stoneEnchants = learned end
        learned[id] = applied.kind
        applied = nil
    end
end

local function ReadEquipped()
    local found = {}
    enchantSpan = {}
    oilOn, oilEnding = false, nil
    hasMainHand = type(Plain(GetInventoryItemID, "player", Core.MAIN_HAND_SLOT)) == "number"
    local imbue, temp = ReadEnchant("MainHand", 0)
    if applied then
        if imbue then applied = nil
        elseif temp then LearnEnchant(temp.id)
        elseif GetTime() - applied.at > APPLIED_SECONDS then applied = nil end
    end
    local stone, oil = Core.StoneAndOil(imbue, temp, ns.db.buttons.stoneEnchants)
    if oil then
        oilOn = true
        if oil.left then oilEnding = GetTime() + oil.left end
    end
    if stone then
        local kind = AttributedKind()
        found[kind] = true
        if stone.left then
            local start, length, ending = Core.EnchantSpan(stone.left, GetTime())
            enchantSpan[kind] = { start = start, length = length, ending = ending }
        end
    end
    return found
end

local function CooldownItem(kind)
    if held[kind] then return held[kind].id end
    local saved = ns.db.buttons[kind]
    if type(saved) == "number" and saved > 0 then return saved end
    return nil
end

function Stones.Refresh()
    local found = ScanBags()
    held = found
    equipped = ReadEquipped()
    for kind, stone in pairs(held) do ns.db.buttons[kind] = stone.id end
    ns.Fire(Stones.changed)
end

function Stones.HasSoulstone()
    if Core.FEATURES.soulstoneDirectCast then
        return ns.Buttons ~= nil and ns.Buttons.IsKnown(Core.SPELLS.createSoulstone[1])
    end
    return held.soulstone ~= nil
end

function Stones.State() return held, equipped end

function Stones.HasMainHandWeapon() return hasMainHand end

function Stones.StoneOnWeapon() return equipped.firestone == true or equipped.spellstone == true end
function Stones.OilOnWeapon() return oilOn end
function Stones.OilEnding() return oilEnding end
function Stones.MainHandEnchanted() return Stones.StoneOnWeapon() or oilOn end

function Stones.BestOil()
    return Core.BestOil(Plain(UnitLevel, "player"), function(item)
        local count = Plain(C_Item and C_Item.GetItemCount, item)
        return type(count) == "number" and count > 0
    end)
end

function Stones.WeaponKind(isKnown)
    local function Learned(kind) return Core.HighestKnown(Core.SPELLS[STONES[kind].create], isKnown) ~= nil end
    local saved = ns.db.buttons.weaponStone
    if (saved == "firestone" or saved == "spellstone") and Learned(saved) then return saved end
    if Learned("spellstone") then return "spellstone" end
    if Learned("firestone") then return "firestone" end
    return nil
end

function Stones.NoteApplied(kind)
    if STONES[kind] and STONES[kind].onWeapon then
        ns.db.buttons.weaponStone = kind
        applied = nil
        if kind == "firestone" then
            local _, temp = ReadEnchant("MainHand", 0)
            applied = { kind = kind, before = temp and temp.id or 0, at = GetTime() }
        end
    end
end

function Stones.Definition(kind) return STONES[kind] end
function Stones.List(kind) return StoneList(kind) end

function Stones.TargetIsNotPlayer()
    return Plain(UnitExists, "target") == true and Plain(UnitIsPlayer, "target") == false
end

function Stones.SoulstoneCreate(createId)
    local name = createId and ns.Game.SpellCastName(createId)
    if not name then return nil end
    return { name = name, bestId = Core.SoulstoneOfCreate(createId) }
end

function Stones.UseOrCreateMacro(createId, selfOnly)
    if Core.FEATURES.soulstoneDirectCast then
        local name = ns.Game.SpellName(createId or Core.SPELLS.createSoulstone[1])
        return Core.SoulstoneDirectMacro(name, nil, selfOnly and "me" or "friend")
    end
    local create = Stones.SoulstoneCreate(createId)
    if not create then
        return selfOnly and STONES.soulstone.selfMacro or STONES.soulstone.useMacro
    end
    return Core.SoulstoneShortcutMacro(Stones.List("soulstone"), held.soulstone and held.soulstone.id, nil,
        selfOnly and "me" or "friend", create)
end

function Stones.UseMacro(kind)
    local stone = STONES[kind]
    if not stone then return nil end
    if kind == "soulstone" and Core.FEATURES.soulstoneDirectCast then
        local name = ns.Game.SpellName(Core.SPELLS.createSoulstone[1])
        return Core.SoulstoneDirectMacro(name, nil, Stones.TargetIsNotPlayer() and "me" or "friend")
    end
    if stone.selfMacro and Stones.TargetIsNotPlayer() then return stone.selfMacro end
    return stone.useMacro
end

local function GameCooldown(kind)
    if kind == "soulstone" and Core.FEATURES.soulstoneDirectCast then
        local spellID = Core.SPELLS.createSoulstone[1]
        if not spellID or type(C_Spell) ~= "table" or type(C_Spell.GetSpellCooldown) ~= "function" then return nil end
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
        if not ok or type(info) ~= "table" then return nil end
        return info.startTime, info.duration, IsSecret(info.startTime) or IsSecret(info.duration)
    end
    local id = CooldownItem(kind)
    if not id then return nil end
    local ok, start, duration = pcall(C_Container.GetItemCooldown, id)
    if not ok then return nil end
    return start, duration, IsSecret(start) or IsSecret(duration)
end

function Stones.Cooldown(kind)
    local span = enchantSpan[kind]
    if span and span.ending > GetTime() then
        return span.start, span.length, false, span.ending
    end
    local start, duration, hidden = GameCooldown(kind)
    if kind ~= "soulstone" or hidden then return start, duration, hidden end
    local left = start ~= nil and Core.CooldownLeft(start, duration, GetTime()) or 0
    local cooling, seconds, length = Stones.SoulstoneCoolingBySave()
    if cooling and seconds > left then return GetTime() + seconds - length, length, false end
    return start, duration, false
end

local function RememberSoulstoneLength()
    local _, duration, hidden = GameCooldown("soulstone")
    if not hidden and type(duration) == "number" and duration > 60 then ns.db.buttons.soulstoneLength = duration end
end

function Stones.SoulstoneCoolingBySave()
    local at, length = ns.db.buttons.soulstoneAt, ns.db.buttons.soulstoneLength
    if type(length) ~= "number" or length <= 0 then length = Core.SOULSTONE_COOLDOWN end
    if type(at) ~= "number" or at <= 0 then return false, 0, length end
    local left = at + length - ((GetServerTime and GetServerTime()) or time())
    return left > 0, math.max(0, left), length
end

function Stones.EnchantSpan(kind)
    local span = enchantSpan[kind]
    if not span or span.ending <= GetTime() then return nil end
    return span.start, span.length, CooldownItem(kind)
end

function Stones.UnitFullName(unit)
    if type(UnitName) ~= "function" then return nil end
    local ok, name, second = pcall(UnitName, unit)
    if not ok or IsSecret(name) or IsSecret(second) then return nil end
    if name == UNKNOWNOBJECT then return nil end
    return Core.FullName(name, second, Plain(RegionalUniqueNamesEnabled) == true)
end

function Stones.InGroup() return Plain(IsInGroup) == true end

local function ClassFile(unit)
    if type(UnitClass) ~= "function" then return nil end
    local ok, _, file = pcall(UnitClass, unit)
    if ok and not IsSecret(file) then return file end
    return nil
end

function Stones.Group()
    local members, complete = {}, true
    if not Stones.InGroup() then return members, false, complete end
    local raid = Plain(IsInRaid) == true
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if Plain(UnitExists, unit) == true and not (raid and Plain(UnitIsUnit, unit, "player") == true) then
            local name = Stones.UnitFullName(unit)
            if name then
                members[#members + 1] = { unit = unit, name = name, class = ClassFile(unit),
                    role = Plain(UnitGroupRolesAssigned, unit) or "NONE",
                    mainTank = Plain(GetPartyAssignment, "MAINTANK", unit) == true }
            else
                complete = false
            end
        end
    end
    return members, raid, complete
end

local previousTarget

function Stones.PreviousTarget() return previousTarget end
function Stones.ForgetPreviousTarget() previousTarget = nil end

local function IsSelf(name) return Core.SamePlayer(name, Stones.UnitFullName("player")) end

local function RosterName(members, name)
    for _, member in ipairs(members) do
        if member.name == name then return member.name end
    end
    for _, member in ipairs(members) do
        if Core.SamePlayer(member.name, name) then return member.name end
    end
    return nil
end

local function CheckPreviousTarget()
    if not previousTarget or ns.debugGroup then return end
    if not Stones.InGroup() then
        previousTarget = nil
        return
    end
    local members, _, complete = Stones.Group()
    if complete and not IsSelf(previousTarget) and not RosterName(members, previousTarget) then previousTarget = nil end
end

local SOULSTONE_USES = Core.ToSet(Core.SOULSTONE_AURAS)

local events = CreateFrame("Frame")

local pending

local function IsSoulstoneUse(spellID) return not IsSecret(spellID) and SOULSTONE_USES[spellID] == true end

local function SameCast(cast)
    if not pending then return false end
    return pending.cast == nil or IsSecret(cast) or cast == pending.cast
end

local function OnSoulstoneSent(target, cast)
    local hidden = IsSecret(target)
    if hidden or type(target) ~= "string" then target = "" end
    local recipient
    if target ~= "" then recipient = target elseif not hidden then recipient = Stones.UnitFullName("player") end
    pending = { target = target, recipient = recipient }
    if not IsSecret(cast) then pending.cast = cast end
    ns.Fire(Stones.casts, "sent", pending)
end

local function OnSoulstoneUsed()
    ns.db.buttons.soulstoneTarget = pending and pending.target or ""
    ns.db.buttons.soulstoneAt = (GetServerTime and GetServerTime()) or time()
    local recipient = pending and pending.recipient
    pending = nil
    if recipient and (ns.debugGroup or Stones.InGroup()) then
        local members = ns.debugGroup and ns.debugGroup.members or Stones.Group()
        local name = (IsSelf(recipient) and (Stones.UnitFullName("player") or recipient))
            or RosterName(members, recipient)
        if name then previousTarget = name end
    end
    ns.Fire(Stones.casts, "succeeded")
end

events:SetScript("OnEvent", function(_, event, unit, arg2, arg3, arg4)
    if event == "UNIT_SPELLCAST_SENT" then
        if unit == "player" and IsSoulstoneUse(arg4) then OnSoulstoneSent(arg2, arg3) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local spellID = arg3
        if unit == "player" and IsSoulstoneUse(spellID) then OnSoulstoneUsed() end
    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED"
        or event == "UNIT_SPELLCAST_FAILED" then
        if unit == "player" and IsSoulstoneUse(arg3) and SameCast(arg2) then
            if event ~= "UNIT_SPELLCAST_STOP" then pending = nil end
            ns.Fire(Stones.casts, "stopped")
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        CheckPreviousTarget()
    elseif event == "BAG_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then
        RememberSoulstoneLength()
        ns.Fire(Stones.changed)
    elseif event ~= "UNIT_INVENTORY_CHANGED" or unit == "player" then
        Stones.Refresh()
    end
end)

table.insert(ns.onLoad, BuildStoneLists)
table.insert(ns.onSphere, function()
    local eventsList = { "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_COOLDOWN",
        "GROUP_ROSTER_UPDATE" }
    if Core.FEATURES.soulstoneDirectCast then eventsList[#eventsList + 1] = "SPELL_UPDATE_COOLDOWN" end
    for _, event in ipairs(eventsList) do
        events:RegisterEvent(event)
    end
    for _, event in ipairs({ "UNIT_INVENTORY_CHANGED", "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED",
        "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
        events:RegisterUnitEvent(event, "player")
    end
    Stones.Refresh()
end)
