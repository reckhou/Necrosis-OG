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

-- spell data and rules
local _, ns = ...
local Core = ns.Core

Core.DECIMATION_TALENT = Core.DECIMATION_TALENT or 440870

Core.NIGHTFALL_TALENT = Core.NIGHTFALL_TALENT or 18094
Core.NIGHTFALL_TALENTS = { Core.NIGHTFALL_TALENT, 18095 }

Core.SPELLS = {
    createHealthstone = { 6201, 6202, 5699, 11729, 11730 },
    createSoulstone = { 693, 20752, 20755, 20756, 20757 },
    felDomination = { 18708 },
    healthFunnel = { 755, 3698, 3699, 3700, 11693, 11694, 11695 }, senseDemons = { 5500 },
    lifeTap = { 1454, 1455, 1456, 11687, 11688, 11689 },
    drainSoul = { 1120, 8288, 8289, 11675 },
    drainMana = { 5138, 6226, 11703, 11704 },
    soulLink = { 19028 }, demonicSacrifice = { 18788 },
    demonicPact = { 425464 },
    imp = { 688 }, voidwalker = { 697 }, succubus = { 712 }, incubus = { 713 }, felhunter = { 691 },
    inferno = { 1122 }, ritualOfDoom = { 18540 },
    demonSkin = { 687, 696 },
    demonArmor = { 706, 1086, 11733, 11734, 11735 },
    unendingBreath = { 5697 },
    detectInvisibility = { 132, 2970, 11743 },
    eyeOfKilrogg = { 126 },
    ritualOfSummoning = { 698 },
    shadowWard = { 6229, 11739, 11740 },
    banish = { 710, 18647 },
    enslaveDemon = { 1098, 11725, 11726 },
    fear = { 5782, 6213, 6215 },
    deathCoil = { 6789, 17925, 17926 },
    howlOfTerror = { 5484, 17928 },
    seduction = { 6358 },
    sacrifice = { 7812 },
    createFirestone = { 6366, 17951, 17952, 17953 },
    createSpellstone = { 2362, 17727, 17728 },
    felsteed = { 5784 }, dreadsteed = { 23161 },
    shadowBolt = { 686, 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307 },
    soulFire = { 6353, 17924 },
    conflagrate = { 17962, 18930, 18931, 18932, 1293817, 1293818 },
    shadowburn = { 17877, 18867, 18868, 18869, 18870, 18871 },
    wrack = { 1316697 },
    amplifyCurse = { 18288 },
    curseOfWeakness = { 702, 1108, 6205, 7646, 11707, 11708 },
    curseOfRecklessness = { 704, 7658, 7659, 11717 },
    curseOfTongues = { 1714, 11719 },
    curseOfExhaustion = { 18223 },
    curseOfElements = { 440892, 1311676, 1311677, 1311680 },
    baneOfAgony = { 980, 1014, 6217, 11711, 11712, 11713 },
    baneOfDoom = { 603 },
    baneOfHavoc = { 1225228 },
    corruption = { 172, 6222, 6223, 7648, 11671, 11672, 25311 },
    immolate = { 348, 707, 1094, 2941, 11665, 11667, 11668, 25309 },
    siphonLife = { 18265, 18879, 18880, 18881 },
    demonicBrand = { 1293696 },
}

Core.CURSE_KEYS = { "curseOfWeakness", "baneOfAgony", "curseOfTongues", "curseOfExhaustion", "curseOfElements",
    "curseOfRecklessness", "baneOfDoom" }
-- curses that Amplify Curse make stronger
Core.AMPLIFY_LIST = { "curseOfWeakness", "baneOfAgony", "curseOfExhaustion" }

Core.PLAIN_CURSE_KEYS = { "curseOfElements", "curseOfWeakness", "curseOfTongues", "curseOfExhaustion", "curseOfRecklessness" }
Core.BANE_KEYS = { "baneOfAgony", "baneOfDoom" }

-- set of all rank ids of spells by keys
function Core.SpellIdSet(keys)
    local set = {}
    for _, key in ipairs(keys or {}) do
        for _, id in ipairs(Core.SPELLS[key] or {}) do set[id] = true end
    end
    return set
end

Core.FOCUS_ICONS = {
    { key = "banish", spell = "banish", row = 1, fit = "banish", switch = "banish", flash = "always" },
    { key = "seduction", spell = "seduction", row = 1, fit = "seduction", pet = true, switch = "seduction" },
    { key = "fear", spell = "fear", row = 1, fit = "fear", switch = "fear", flash = "always" },
    { key = "curseOfRecklessness", spell = "curseOfRecklessness", row = 1, fit = "fear", rankOne = true, switch = "fear",
        gates = { "fear" } },
    { key = "curseOfWeakness", spell = "curseOfWeakness", row = 1, fit = "fear", rankOne = true, switch = "fear",
        gates = { "fear", "curseOfRecklessness" } },
    { key = "deathCoil", spell = "deathCoil", row = 1, fit = "fear", switch = "deathCoil" },
}

Core.FOCUS_SWITCHES = { "banish", "fear", "seduction", "deathCoil" }

function Core.FocusIconOn(key, off)
    local def = Core.FOCUS_ICON_BY_KEY[key]
    if not def then return false end
    return not (type(off) == "table" and off[def.switch] == true)
end

Core.FOCUS_ROW_COUNT = 1

Core.FOCUS_ICON, Core.FOCUS_ICON_GAP = 40, -4
Core.FOCUS_HANDLE = 18  -- px high

Core.FOCUS_TIME_SIZE = 16

Core.FOCUS_RANGE_ALPHA, Core.FOCUS_RANGE_SECONDS = 0.5, 0.2

Core.NO_RANGE_COVER = { ritualOfSummoning = true }

function Core.TakesRangeCover(key)
    return type(key) == "string" and not Core.NO_RANGE_COVER[key]
end

function Core.FocusFlashOn(def, casted)
    if def.gates then return false end
    return def.flash == "always" or casted == true
end

-- key -> { col, row } for each shown icon
function Core.FocusLayout(shown)
    local places, cols = {}, {}
    for _, def in ipairs(Core.FOCUS_ICONS) do
        if shown[def.key] then
            local col = cols[def.row] or 0
            places[def.key] = { col = col, row = def.row - 1 }
            cols[def.row] = col + 1
        end
    end
    return places
end

function Core.FocusIconIds(def) return Core.SpellIdSet({ def.spell }) end

-- spell id to cast, rank 1 or highest known rank
function Core.FocusIconSpell(def, isKnown, everything)
    local ranks = Core.SPELLS[def.spell]
    local highest = Core.HighestKnown(ranks, isKnown)
    if not highest and not everything then return nil end
    if def.rankOne then return ranks[1] end
    return highest or ranks[#ranks]
end

function Core.FocusIconOfSpell(spellID)
    for _, def in ipairs(Core.FOCUS_ICONS) do
        if Core.FocusIconIds(def)[spellID] then return def.key end
    end
    return nil
end

function Core.FocusIconFits(key, typeID)
    local def = Core.FOCUS_ICON_BY_KEY[key]
    local fit = def and def.fit
    if fit == "banish" or fit == "seduction" then return Core.CONTROL_TARGET_TYPES[fit][typeID] == true end
    if fit == "fear" then return Core.FEAR_IMMUNE_TYPES[typeID] ~= true end
    return true
end

Core.DEMONIC_BRAND_TALENT = 1293695

Core.SEARING_PAIN = 5676
Core.DEMONIC_BRAND_SECONDS = 10
Core.ENEMY_SLOTS = {
    { key = "bane", keys = Core.BANE_KEYS },
    { key = "curse", keys = Core.PLAIN_CURSE_KEYS },
    { key = "corruption", keys = { "corruption" } },
    { key = "siphonLife", keys = { "siphonLife" } },
    { key = "immolate", keys = { "immolate" } },
    { key = "demonicBrand", keys = { "demonicBrand" }, talent = Core.DEMONIC_BRAND_TALENT },
}

Core.SIPHON_IMMUNE_TYPES = { [9] = true }

function Core.OrderEnemySlots(saved)
    local entries, byKey = {}, {}
    for i, slot in ipairs(Core.ENEMY_SLOTS) do
        entries[i] = { keys = { slot.key } }
        byKey[slot.key] = slot
    end
    local ordered = {}
    for i, entry in ipairs(Core.OrderMenu(entries, saved)) do ordered[i] = byKey[entry.keys[1]] end
    return ordered
end

function Core.MoveEnemySlot(saved, from, to)
    local entries = {}
    for i, slot in ipairs(Core.ENEMY_SLOTS) do entries[i] = { keys = { slot.key } } end
    return Core.MoveInOrder(entries, saved, from, to)
end

-- one slot, is it known
function Core.EnemySlotKnown(slot, isKnown)
    if slot.talent then return isKnown(slot.talent) == true end
    for _, key in ipairs(slot.keys or {}) do
        if Core.HighestKnown(Core.SPELLS[key] or {}, isKnown) then return true end
    end
    return false
end

-- the columns which charactor knows a spell for
function Core.EnemySlotsKnown(isKnown, everything, off, order)
    local slots = {}
    for _, slot in ipairs(Core.OrderEnemySlots(order)) do
        local known = everything or Core.EnemySlotKnown(slot, isKnown)
        if known and not (off and off[slot.key]) then slots[#slots + 1] = slot end
    end
    return slots
end

function Core.EnemySlotOfSpell(spellID)
    for _, slot in ipairs(Core.ENEMY_SLOTS) do
        if Core.SpellIdSet(slot.keys)[spellID] then return slot.key end
    end
    return nil
end

Core.BAR_GLOW_STEP = 100
Core.BAR_GLOW_SIZE = 1.4

-- start offset and widths of the chain for one place
function Core.BarGlowChain(place)
    local widths = {}
    for i = 1, place - 1 do widths[i] = Core.BAR_GLOW_STEP end
    widths[place] = place * Core.BAR_GLOW_STEP
    return -(place - 1) * Core.BAR_GLOW_STEP, widths
end

function Core.BarGlowAllChain(count)
    local widths = {}
    for i = 1, count do widths[i] = Core.BAR_GLOW_STEP end
    return -count * Core.BAR_GLOW_STEP, widths
end

function Core.RotationChoice(state)
    if state.channelling then return nil end
    if state.bolt then return "bolt" end
    if state.missing then return "missing" end
    if state.soon then return "refresh" end
    return "wrack"
end

function Core.BarGlowOffset(place, isOn)
    local x, widths = Core.BarGlowChain(place)
    for i, width in ipairs(widths) do
        if isOn(i) then x = x + width end
    end
    return x
end

function Core.EnemySlotSpellKey(slotKey, spellID)
    for _, slot in ipairs(Core.ENEMY_SLOTS) do
        if slot.key == slotKey then
            for _, key in ipairs(slot.keys or {}) do
                for _, id in ipairs(Core.SPELLS[key] or {}) do
                    if id == spellID then return key end
                end
            end
        end
    end
    return nil
end

Core.FOCUS_MACRO_KEYS = { "fear", "banish", "enslaveDemon", "seduction", "deathCoil" }
Core.FOCUS_MACROS = { fear = "NOG Fear", banish = "NOG Banish", enslaveDemon = "NOG Subjugate", seduction = "NOG Seduction",
    deathCoil = "NOG Death Coil" }
Core.STONE_MACRO_KEYS = { "healthstone", "hearthstone" }
Core.STONE_MACROS = { healthstone = "NOG Healthstone", hearthstone = "NOG Hearthstone" }
Core.STONE_MACRO_SPELLS = { healthstone = "createHealthstone" }

Core.CURSE_MACRO_KEYS = Core.AMPLIFY_LIST
Core.CURSE_MACROS = { curseOfWeakness = "NOG Weakness", baneOfAgony = "NOG Agony", curseOfExhaustion = "NOG Exhaustion" }

Core.PET_MACRO_KEYS = { "sacrifice" }
Core.PET_MACROS = { sacrifice = "NOG Sacrifice" }

Core.MARK_MACRO_KEYS = { "mark" }
Core.MARK_MACROS = { mark = "NOG Mark" }
Core.MARK_BUTTON = "NecrosisOGMark"
Core.ASSIGN_TOGGLE_BUTTON = "NecrosisOGAssignToggle"

Core.MARK_MACRO_ICON = "Ability_Hunter_SniperShot"

function Core.MarkMacroBody() return "/click [btn:2] " .. Core.ASSIGN_TOGGLE_BUTTON .. "; " .. Core.MARK_BUTTON end

Core.MACRO_ROW = { "banish", "enslaveDemon", "fear", "deathCoil", "seduction", "sacrifice", "healthstone", "hearthstone",
    "baneOfAgony", "curseOfWeakness", "curseOfExhaustion", "mark" }

-- find the macro key from the macro name
function Core.MacroKeyOfName(name)
    for _, names in ipairs({ Core.FOCUS_MACROS, Core.STONE_MACROS, Core.CURSE_MACROS, Core.PET_MACROS, Core.MARK_MACROS }) do
        for key, macro in pairs(names) do
            if macro == name then return key end
        end
    end
    return nil
end

function Core.AmplifyCast(amplifyName, curseName)
    if not amplifyName then return "/cast " .. curseName end
    return "/cast " .. amplifyName .. "\n/cast " .. curseName
end

function Core.AmplifyMacroBody(amplifyName, curseName)
    return "#showtooltip " .. curseName .. "\n" .. Core.AmplifyCast(amplifyName, curseName)
end

-- macro text, set focus to enemy target then cast
function Core.FocusMacroBody(spellName)
    return "#showtooltip\n/focus [@mouseover,harm,nodead][harm]\n/cast [@mouseover,harm,nodead][] " .. spellName
end

Core.SOULSTONE_AURAS = { 20707, 20762, 20763, 20764, 20765 }

-- flask and elixir player can tick, best one first
Core.TRACKED = {
    flask = {
        { any = true, items = {
            { key = "supremePower", item = 13512, buff = 17628, on = true, effect = { "EFFECT_DAMAGE", 150 } },
            { key = "aggression", item = 274274, buff = 1293741, effect = { "EFFECT_HYJAL_CRIT", 2 } },
            { key = "swiftness", item = 274276, buff = 1293743, effect = { "EFFECT_HYJAL_HASTE", 2 } },
            { key = "accuracy", item = 274273, buff = 1293740, effect = { "EFFECT_HYJAL_HIT", 2 } },
            { key = "chromatic", item = 13513, buff = 17629, effect = { "EFFECT_RESIST", 25 } },
        } },
    },
    elixir = {
        { label = "GROUP_SPELL_DAMAGE", items = {
            { key = "greaterArcane", item = 13454, buff = 17539, on = true, effect = { "EFFECT_PLUS", 35 } },
            { key = "arcane", item = 9155, buff = 11390, effect = { "EFFECT_PLUS", 20 } },
        } },
        { label = "GROUP_SHADOW_DAMAGE", items = {
            { key = "shadowPower", item = 9264, buff = 11474, on = true, effect = { "EFFECT_PLUS", 40 } },
        } },
        { label = "GROUP_FIRE_DAMAGE", items = {
            { key = "firePower", item = 6373, buff = 7844, effect = { "EFFECT_PLUS", 10 } },
        } },
        { label = "GROUP_CRIT", any = true, items = {
            { key = "owl", item = 250337, buff = 1250940, on = true, effect = { "EFFECT_CRIT_INTELLECT", 2, 25 } },
            { key = "whale", item = 250348, buff = 1250981, effect = { "EFFECT_CRIT_SPIRIT", 2, 25 } },
            { key = "sages", item = 250338, buff = 1250941, effect = { "EFFECT_CRIT_SPIRIT", 2, 25 } },
            { key = "mongoose", item = 13452, buff = 17538, effect = { "EFFECT_CRIT_AGILITY", 2, 25 } },
            { key = "grizzly", item = 250351, buff = 1250986, effect = { "EFFECT_CRIT_STRENGTH", 2, 25 } },
        } },
        { label = "GROUP_MANA", items = {
            { key = "greaterMageblood", item = 250341, buff = 1250948, on = true, effect = { "EFFECT_PER_5", 20 } },
            { key = "mageblood", item = 20007, buff = 24363, effect = { "EFFECT_PER_5", 12 } },
            { key = "wickedRegeneration", item = 250336, buff = 1250932, effect = { "EFFECT_HEALTH_MANA" } },
        } },
        { label = "GROUP_HEALTH", items = {
            { key = "greaterFortitude", item = 250335, buff = 1250931, on = true, effect = { "EFFECT_PLUS", 400 } },
            { key = "trollsBlood", item = 20004, buff = 24361, effect = { "EFFECT_HEALTH_PER_5", 20 } },
            { key = "plainTrollsBlood", item = 3826, buff = 3223, effect = { "EFFECT_HEALTH_PER_5", 12 } },
        } },
    },
}

local function BuffsOf(kind)
    local ids, track = {}, {}
    for _, group in ipairs(Core.TRACKED[kind]) do
        for _, entry in ipairs(group.items) do
            ids[#ids + 1] = entry.buff
            track[entry.key] = entry.on == true
        end
    end
    Core.DEFAULTS.controlButtons[kind].track = track
    return ids
end

Core.FLASK_AURAS = BuffsOf("flask")
Core.ELIXIR_AURAS = BuffsOf("elixir")

-- which ticked group have no buff, and which run out first
function Core.ReadTracked(groups, track, read)
    local state = { ticked = 0, missing = {} }
    for _, group in ipairs(groups) do
        local wanted, on, hidden, endless, latest, running = { label = group.label }, false, false, false, nil, nil
        for _, entry in ipairs(group.items) do
            if track[entry.key] then wanted[#wanted + 1] = entry end
        end
        for _, entry in ipairs(group.items) do
            if track[entry.key] or (group.any and #wanted > 0) then
                local ending = read(entry.buff)
                if ending == nil then
                    hidden = true
                elseif ending then
                    on = true
                    if ending == 0 then
                        endless = true
                    elseif not latest or ending > latest then
                        latest, running = ending, entry
                    end
                end
            end
        end
        if #wanted > 0 then
            state.ticked = state.ticked + 1
            state.first = state.first or wanted
            if on then
                if latest and not endless and (not state.ending or latest < state.ending) then
                    state.ending, state.running = latest, running
                end
            elseif hidden then
                state.hidden = true
            else
                state.missing[#state.missing + 1] = wanted
            end
        end
    end
    return state
end

function Core.PickTracked(state, has)
    local lists = #state.missing > 0 and state.missing or { state.running and { state.running } or state.first }
    for _, list in ipairs(lists) do
        for _, entry in ipairs(list) do
            if has(entry.item) then return entry.item end
        end
    end
    local wanted = lists[1] and lists[1][1]
    return nil, wanted and wanted.item or nil
end

-- wizard oil, best first, with level it need
Core.WIZARD_OILS = { { item = 20749, level = 45 }, { item = 20750, level = 40 }, { item = 20746, level = 30 },
    { item = 20744, level = 5 } }

function Core.BestOil(level, has)
    for _, oil in ipairs(Core.WIZARD_OILS) do
        if (type(level) ~= "number" or level >= oil.level) and has(oil.item) then return oil.item end
    end
    return nil
end

-- spell damage food buff
Core.WELL_FED_AURAS = { 1249520 }

Core.EATING_AURAS = { 1249516, 1131 }

Core.CONSUMABLES = {
    food = { { buff = 1249520, item = 13933, damage = 28 }, { buff = 1249520, item = 13935, damage = 28 } },
}

-- weak food not count
function Core.StrongEnough(points, least)
    if not least or type(points) ~= "table" then return true end
    local best
    for _, value in ipairs(points) do
        if type(value) == "number" and (not best or value > best) then best = value end
    end
    return not best or best <= 1 or best >= least
end

function Core.PickConsumable(list, has)
    for _, entry in ipairs(list) do
        if has(entry.item) then return entry.item end
    end
    return nil
end

Core.CONTROL_BUTTON_KEYS = { "armour", "healthstone", "soulLink", "demon", "sacrifice", "weaponStone", "weaponOil",
    "soulstone",
    "shards", "food", "flask", "elixir", "detectInvisibility", "unendingBreath" }
Core.SOULLINK_AURAS = { 25228, 19028 }

Core.SACRIFICE_BUFFS = {
    [18789] = "imp",
    [18790] = "voidwalker",
    [18791] = "succubus",
    [18792] = "felhunter",
}

Core.SACRIFICE_AURAS = {}
for id in pairs(Core.SACRIFICE_BUFFS) do Core.SACRIFICE_AURAS[#Core.SACRIFICE_AURAS + 1] = id end
table.sort(Core.SACRIFICE_AURAS)

function Core.SacrificedDemon(aura)
    return aura ~= nil and Core.SACRIFICE_BUFFS[aura] or nil
end

function Core.RemindChoice(saved, last, soulLink)
    if saved and saved ~= "" and saved ~= "default" then return saved end
    if last and last ~= "" then return last end
    if not soulLink then return "imp" end
end

function Core.SameDemon(a, b)
    if a == b then return true end
    return (a == "succubus" and b == "incubus") or (a == "incubus" and b == "succubus")
end

-- succubus and incubus give same buff, check which one player use
function Core.SacrificeToRemember(aura, lastDemon, knows)
    local demon = Core.SacrificedDemon(aura)
    if demon ~= "succubus" then return demon end
    if lastDemon == "incubus" then return "incubus" end
    if type(knows) == "function" and not knows("succubus") and knows("incubus") then return "incubus" end
    return demon
end

function Core.SacrificeRisk(key, aura, pact)
    if not aura or not key then return false end
    local demon = Core.SacrificedDemon(aura)
    return not pact or not demon or demon == key or (demon == "succubus" and key == "incubus")
end

function Core.SacrificeReplaceRisk(aura, family)
    if not aura then return false end
    local demon = Core.SacrificedDemon(aura)
    return not demon or demon ~= family
end

Core.DEMON_SUMMON_KEYS = { "imp", "voidwalker", "succubus", "incubus", "felhunter" }
Core.CONTROL_BUTTONS = {
    armour = { spells = { "demonSkin", "demonArmor" }, art = "Ring", gameIcon = true, missing = "buff", warn = true },
    healthstone = { spells = { "createHealthstone" }, art = "Ring", gameIcon = true,
        missing = "stone", stone = "healthstone" },
    soulLink = { spells = { "soulLink" }, art = "Ring", gameIcon = true, missing = "buff",
        auras = Core.SOULLINK_AURAS, needsPet = true },
    demon = { spells = Core.DEMON_SUMMON_KEYS, art = "Ring", gameIcon = true,
        missing = "demon", label = "SET_ALERT_DEMON" },
    sacrifice = { spells = { "demonicSacrifice" }, art = "Ring", gameIcon = true, missing = "buff",
        auras = Core.SACRIFICE_AURAS, needsPet = true, requires = "demonicPact", pulseMenu = "demons" },
    weaponStone = { spells = { "createFirestone", "createSpellstone" }, art = "Ring", gameIcon = true,
        missing = "enchant", label = "SET_ALERT_WEAPON_STONE", warn = true },
    weaponOil = { spells = {}, iconItem = 20750, ring = "oil", art = "Ring", gameIcon = true, missing = "oil",
        label = "SET_ALERT_OIL", raidOnly = true, beforeBoss = true, warn = true },
    soulstone = { spells = { "createSoulstone" }, art = "Ring", gameIcon = true,
        missing = "soulstoneReady", auras = Core.SOULSTONE_AURAS, label = "SET_ALERT_SOULSTONE", warn = true },
    shards = { spells = { "drainSoul" }, art = "Ring", gameIcon = true, ring = "soulShard",
        missing = "shards", label = "SET_ALERT_SHARDS", lowestRank = true },
    food = { spells = {}, auras = Core.WELL_FED_AURAS, icon = Core.WELL_FED_AURAS[1], ring = "food", art = "Ring", gameIcon = true,
        missing = "buff", label = "SET_ALERT_FOOD", raidOnly = true, beforeBoss = true, use = "food", warn = true, minPoints = 28,
        eating = Core.EATING_AURAS },
    flask = { spells = {}, auras = Core.FLASK_AURAS, icon = Core.FLASK_AURAS[1], iconItem = 13512, ring = "supremePower", art = "Ring",
        gameIcon = true, missing = "buff", label = "SET_ALERT_FLASK", raidOnly = true, beforeBoss = true, use = "flask",
        warn = true },
    elixir = { spells = {}, auras = Core.ELIXIR_AURAS, icon = Core.ELIXIR_AURAS[1], ring = "elixir", art = "Ring",
        iconItem = 13454, gameIcon = true, missing = "buff", label = "SET_ALERT_ELIXIR", raidOnly = true, beforeBoss = true,
        use = "elixir", warn = true },
    detectInvisibility = { spells = { "detectInvisibility" }, art = "Ring", gameIcon = true, missing = "buff",
        seenOnly = true, self = true, warn = true },
    unendingBreath = { spells = { "unendingBreath" }, art = "Ring", gameIcon = true, missing = "breath", alwaysShow = true },
}

function Core.DemonAgainMacro(dominationName, demonName, keep)
    return Core.DemonSummonMacro(dominationName, demonName, true, keep)
end

-- fel domination then summon, in one click
function Core.DemonSummonMacro(dominationName, demonName, combatOnly, keep)
    if not demonName then return nil end
    if not dominationName then return "/cast " .. demonName end
    local when = combatOnly and " [combat]" or ""
    local stop = keep and "" or ("/stopcasting" .. when .. "\n")
    return "/cast" .. when .. " " .. dominationName .. "\n" .. stop .. "/cast " .. demonName
end

Core.KEEP_SUMMON = [[
    local keep = self:GetAttribute("summonkeep")
    if keep then self:SetAttribute("macrotext2", keep) end
    local owner = self:GetFrameRef("owner")
    local ownerKeep = owner and owner:GetAttribute("summonkeep")
    if ownerKeep then owner:SetAttribute("macrotext2", ownerKeep) end
]]

function Core.DemonPickerOffset(i)
    local reminderHalf = Core.BUTTON_SIZE / 2 * Core.CONTROL_ICON_SCALE / Core.BUTTON_SCALE
    return reminderHalf + Core.MENU_ITEM_SIZE / 2 + (i - 1) * Core.MENU_ITEM_STEP
end

function Core.DemonArt(key)
    for _, entry in ipairs(Core.DEMON_MENU) do
        if entry.demon and entry.keys[1] == key then return entry.art end
    end
    return nil
end

function Core.DemonKeyOfArt(art)
    for _, entry in ipairs(Core.DEMON_MENU) do
        if entry.demon and entry.art == art then return entry.keys[1] end
    end
    return nil
end

-- if the no demon alert show
function Core.NoDemonAlert(state)
    if state.petOut or state.dead or state.mounted or state.onTaxi then return false end
    if state.sacrificed and not state.pact then return false end
    return true
end

-- demon to summon, last one or best learned
function Core.DemonToSummon(known, last, sacrificedKey, avoidSacrificed)
    local avoid = avoidSacrificed and sacrificedKey ~= "" and sacrificedKey or nil
    local function allowed(key)
        return known[key] and key ~= avoid and not (avoid == "succubus" and key == "incubus")
    end
    if allowed(last) then return last end
    for _, key in ipairs(Core.DEMON_SUMMON_KEYS) do
        if allowed(key) then return key end
    end
    return nil
end

Core.CONTROL_SPELLS = { "banish", "fear", "enslaveDemon", "deathCoil", "howlOfTerror", "seduction" }
Core.PET_CONTROL_SPELLS = { seduction = true }

Core.PET_SPELLS = { seduction = true, sacrifice = true }

function Core.LearnSpellIds(key, name, items)
    local ranks = Core.SPELLS[key]
    if not ranks or type(name) ~= "string" or name == "" then return false end
    local added = false
    for _, item in ipairs(items or {}) do
        if item.name == name and type(item.id) == "number" then
            local known = false
            for _, id in ipairs(ranks) do if id == item.id then known = true end end
            if not known then
                ranks[#ranks + 1] = item.id
                added = true
            end
        end
    end
    return added
end

Core.SOULSTONE_USE_SPELL = Core.SOULSTONE_AURAS[1]

Core.SOULSTONE_COOLDOWN = 1800

Core.HEALTHSTONES = { 5512, 5511, 5509, 5510, 9421, 19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013 }
Core.SOULSTONES = { 5232, 16892, 16893, 16895, 16896 }

Core.FIRESTONES = { 1254, 13699, 13700, 13701 }
Core.SPELLSTONES = { 5522, 13602, 13603 }
Core.MAIN_HAND_SLOT = 16

function Core.StoneTarget(onFriend, selfOnly)
    if selfOnly then return "[@player] " end
    return onFriend and "[@target,help,nodead][@player] " or ""
end

-- one /use line per item id
function Core.UseMacro(items, onFriend, selfOnly)
    local target = Core.StoneTarget(onFriend, selfOnly)
    local lines = {}
    for i, id in ipairs(items) do lines[i] = "/use " .. target .. "item:" .. id end
    return table.concat(lines, "\n")
end

Core.STONE_KEYS = { "healthstone", "soulstone", "firestone", "spellstone" }
local STONE_CREATE_TABLES = {
    healthstone = { spells = "createHealthstone", itemsKey = "HEALTHSTONES", improved = true },
    soulstone = { spells = "createSoulstone", itemsKey = "SOULSTONES" },
    firestone = { spells = "createFirestone", itemsKey = "FIRESTONES" },
    spellstone = { spells = "createSpellstone", itemsKey = "SPELLSTONES" },
}

function Core.StonesOfCreate(kind, createId)
    local def = STONE_CREATE_TABLES[kind]
    local ranks = def and Core.SPELLS[def.spells]
    local items = def and Core[def.itemsKey]
    if not ranks or not items or #items == 0 or not createId then return nil end
    for rank, id in ipairs(ranks) do
        if id == createId then
            if not def.improved then return { items[rank] } end
            local imp = #ranks + (rank - 1) * 2
            return { items[rank], items[imp + 1], items[imp + 2] }
        end
    end
    return nil
end

Core.MACRO_LIMIT = 255

function Core.BoundMacro(items, onFriend, firstId, createLine, limit, selfOnly, priorityIds)
    limit = limit or Core.MACRO_LIMIT
    local target = Core.StoneTarget(onFriend, selfOnly)
    local order, seen = {}, {}
    local function Put(id)
        if id and not seen[id] then order[#order + 1], seen[id] = id, true end
    end
    Put(firstId)
    if type(priorityIds) == "table" then
        for _, id in ipairs(priorityIds) do Put(id) end
    end
    for i = #items, 1, -1 do Put(items[i]) end
    local lines, length = {}, 0
    local function Add(line)
        local cost = #line + (#lines > 0 and 1 or 0)
        if length + cost > limit then return end
        lines[#lines + 1] = line
        length = length + cost
    end
    if createLine then Add(createLine) end
    for _, id in ipairs(order) do Add("/use " .. target .. "item:" .. id) end
    return table.concat(lines, "\n")
end

function Core.ToSet(list)
    local set = {}
    for _, value in ipairs(list) do set[value] = true end
    return set
end

function Core.HighestKnown(ranks, isKnown)
    for i = #ranks, 1, -1 do
        if isKnown(ranks[i]) then return ranks[i] end
    end
    return nil
end

function Core.LowestKnown(ranks, isKnown)
    for i = 1, #ranks do
        if isKnown(ranks[i]) then return ranks[i] end
    end
    return nil
end

-- highest known rank of last known spell, and its key
function Core.PickSpell(keys, isKnown)
    for i = #keys, 1, -1 do
        local id = Core.HighestKnown(Core.SPELLS[keys[i]] or {}, isKnown)
        if id then return id, keys[i] end
    end
    return nil, nil
end

Core.MOUNT_SWIPE = 1.5
Core.GLOBAL_COOLDOWN_SPELL = 61304

function Core.SteedRank(spellID)
    for rank, key in ipairs({ "felsteed", "dreadsteed" }) do
        for _, id in ipairs(Core.SPELLS[key] or {}) do
            if id == spellID then return rank end
        end
    end
    return nil
end

-- mounts the button pick from: favourites, else best steed, else all mount. usable mount first
function Core.MountPool(mounts, bookSteed)
    local bookRank = bookSteed and Core.SteedRank(bookSteed.spellID) or 0
    local function Gather(needUsable)
        local favourites, any, steed, best = {}, {}, nil, 0
        if bookRank > 0 and (bookSteed.usable or not needUsable) then
            steed, best = bookSteed, bookRank - 0.5
        end
        for _, mount in ipairs(mounts) do
            if mount.collected and not mount.hidden and (mount.usable or not needUsable) then
                any[#any + 1] = mount
                if mount.favourite then favourites[#favourites + 1] = mount end
                local rank = Core.SteedRank(mount.spellID)
                if rank and rank > best then steed, best = mount, rank end
            end
        end
        if #favourites > 0 then return favourites end
        if steed then return { steed } end
        return any
    end
    local pool = Gather(true)
    if #pool == 0 then pool = Gather(false) end
    return pool
end

function Core.MountInPool(pool, spellID)
    for _, mount in ipairs(pool) do
        if mount.spellID == spellID then return mount end
    end
    return nil
end

function Core.NextMount(pool, avoid, roll)
    local choices = {}
    for _, mount in ipairs(pool) do
        if mount.spellID ~= avoid then choices[#choices + 1] = mount end
    end
    if #choices == 0 then return pool[1] end
    return choices[roll(#choices)]
end

-- macro of mount button, name is nil then only dismount
function Core.MountMacro(name)
    if not name then return "/dismount [mounted]" end
    return "/cast [nomounted] " .. name .. "\n/dismount [mounted]"
end

function Core.CurseKey(spellID)
    for _, key in ipairs(Core.CURSE_KEYS) do
        for _, id in ipairs(Core.SPELLS[key] or {}) do
            if id == spellID then return key end
        end
    end
    return nil
end

function Core.UtilityKey(spellID)
    for _, entry in ipairs(Core.UTILITY_MENU) do
        for _, key in ipairs(entry.keys) do
            for _, id in ipairs(Core.SPELLS[key] or {}) do
                if id == spellID then return Core.MenuEntryId(entry) end
            end
        end
    end
    return nil
end

function Core.IsBaneKey(key)
    for _, bane in ipairs(Core.BANE_KEYS) do
        if bane == key then return true end
    end
    return false
end

function Core.CanTradeTo(exists, isPlayer, isFriend, isSelf)
    return exists == true and isPlayer == true and isFriend == true and isSelf == false
end

function Core.DemonKey(spellID)
    for _, entry in ipairs(Core.DEMON_MENU) do
        if entry.demon then
            for _, id in ipairs(Core.SPELLS[entry.keys[1]] or {}) do
                if id == spellID then return entry.keys[1] end
            end
        end
    end
    return nil
end

Core.DEMON_MENU = {
    { keys = { "imp" }, art = "Ring", gameIcon = true, demon = true },
    { keys = { "voidwalker" }, art = "Ring", gameIcon = true, demon = true },
    { keys = { "succubus" }, art = "Ring", gameIcon = true, demon = true },
    { keys = { "incubus" }, art = "Ring", gameIcon = true, demon = true },
    { keys = { "felhunter" }, art = "Ring", gameIcon = true, demon = true },
    { keys = { "inferno" }, art = "Ring", gameIcon = true, demon = true },
    { keys = { "ritualOfDoom" }, art = "Ring", gameIcon = true, demon = true },
    { keys = { "felDomination" }, art = "Ring", gameIcon = true },
    { keys = { "healthFunnel" }, art = "Ring", gameIcon = true },
    { keys = { "senseDemons" }, art = "Ring", gameIcon = true },
    { keys = { "soulLink" }, art = "Ring", gameIcon = true },
    { keys = { "demonicSacrifice" }, art = "Ring", gameIcon = true },
    { keys = { "enslaveDemon" }, art = "Ring", gameIcon = true },
}
Core.UTILITY_MENU = {
    { keys = { "demonSkin", "demonArmor" }, art = "Ring", gameIcon = true },
    { keys = { "unendingBreath" }, art = "Ring", gameIcon = true },
    { keys = { "detectInvisibility" }, art = "Ring", gameIcon = true },
    { keys = { "eyeOfKilrogg" }, art = "Ring", gameIcon = true },
    { keys = { "ritualOfSummoning" }, art = "Ring", gameIcon = true },
    { keys = { "shadowWard" }, art = "Ring", gameIcon = true },
    { keys = { "banish" }, art = "Ring", gameIcon = true },
    { keys = { "lifeTap" }, art = "Ring", gameIcon = true },
    { keys = { "drainSoul" }, art = "Ring", gameIcon = true },
    { keys = { "drainMana" }, art = "Ring", gameIcon = true },
    { keys = { "howlOfTerror" }, art = "Ring", gameIcon = true },
    { keys = { "fear" }, art = "Ring", gameIcon = true },
}

Core.UTILITY_WINDOW = { keys = { "raidAssignments" } }

Core.UTILITY_SWITCH = { keys = { "consumables" }, iconItem = 13512 }

Core.CURSE_MENU = {
    { keys = { "amplifyCurse" }, art = "Ring", gameIcon = true },
    { keys = { "curseOfWeakness" }, art = "Ring", gameIcon = true },
    { keys = { "baneOfAgony" }, art = "Ring", gameIcon = true },
    { keys = { "curseOfTongues" }, art = "Ring", gameIcon = true },
    { keys = { "curseOfExhaustion" }, art = "Ring", gameIcon = true },
    { keys = { "curseOfElements" }, art = "Ring", gameIcon = true },
    { keys = { "curseOfRecklessness" }, art = "Ring", gameIcon = true },
    { keys = { "baneOfDoom" }, art = "Ring", gameIcon = true },
    { keys = { "baneOfHavoc" }, art = "Ring", gameIcon = true },
}

function Core.BuildDerivedSpells()
    Core.CURSE_IDS = {}
    for _, key in ipairs(Core.CURSE_KEYS or {}) do
        for _, id in ipairs(Core.SPELLS[key] or {}) do Core.CURSE_IDS[#Core.CURSE_IDS + 1] = id end
    end

    Core.AMPLIFY_KEYS, Core.AMPLIFY_IDS = {}, {}
    for _, key in ipairs(Core.AMPLIFY_LIST or {}) do
        Core.AMPLIFY_KEYS[key] = true
        for _, id in ipairs(Core.SPELLS[key] or {}) do Core.AMPLIFY_IDS[id] = true end
    end
    Core.CURSE_MACRO_KEYS = Core.AMPLIFY_LIST or {}

    Core.FOCUS_ICON_BY_KEY = {}
    Core.FOCUS_MAX_PER_ROW = 0
    local counts = {}
    for _, def in ipairs(Core.FOCUS_ICONS or {}) do
        Core.FOCUS_ICON_BY_KEY[def.key] = def
        counts[def.row] = (counts[def.row] or 0) + 1
        Core.FOCUS_MAX_PER_ROW = math.max(Core.FOCUS_MAX_PER_ROW, counts[def.row])
    end

    Core.SACRIFICE_AURAS = {}
    for id in pairs(Core.SACRIFICE_BUFFS or {}) do Core.SACRIFICE_AURAS[#Core.SACRIFICE_AURAS + 1] = id end
    table.sort(Core.SACRIFICE_AURAS)

    Core.SOULSTONE_USE_SPELL = Core.SOULSTONE_AURAS and Core.SOULSTONE_AURAS[1] or nil

    if Core.CONTROL_BUTTONS then
        if Core.CONTROL_BUTTONS.soulLink then Core.CONTROL_BUTTONS.soulLink.auras = Core.SOULLINK_AURAS end
        if Core.CONTROL_BUTTONS.demon then Core.CONTROL_BUTTONS.demon.spells = Core.DEMON_SUMMON_KEYS end
        if Core.CONTROL_BUTTONS.sacrifice then Core.CONTROL_BUTTONS.sacrifice.auras = Core.SACRIFICE_AURAS end
        if Core.CONTROL_BUTTONS.soulstone then Core.CONTROL_BUTTONS.soulstone.auras = Core.SOULSTONE_AURAS end
        if Core.CONTROL_BUTTONS.food then
            Core.CONTROL_BUTTONS.food.auras = Core.WELL_FED_AURAS
            Core.CONTROL_BUTTONS.food.icon = Core.WELL_FED_AURAS and Core.WELL_FED_AURAS[1] or nil
        end
        if Core.CONTROL_BUTTONS.flask then
            Core.CONTROL_BUTTONS.flask.auras = Core.FLASK_AURAS
            Core.CONTROL_BUTTONS.flask.icon = Core.FLASK_AURAS and (Core.FLASK_AURAS[3] or Core.FLASK_AURAS[1]) or nil
        end
    end

    Core.UTILITY_ORDER = {}
    for i, entry in ipairs(Core.UTILITY_MENU or {}) do Core.UTILITY_ORDER[i] = entry end
    if Core.UTILITY_SWITCH then Core.UTILITY_ORDER[#Core.UTILITY_ORDER + 1] = Core.UTILITY_SWITCH end
    if Core.UTILITY_WINDOW then Core.UTILITY_ORDER[#Core.UTILITY_ORDER + 1] = Core.UTILITY_WINDOW end
end

Core.BuildDerivedSpells()

function Core.UiTexture(name)
    return Core.MEDIA_PATH .. "UI\\" .. name
end
