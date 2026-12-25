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

-- entry point of addon
local addonName, ns = ...
local Core, Text = ns.Core, ns.Text

-- print chat line with addon name prefix
function ns.Print(message)
    print(ns.Prefixed(message))
end

function ns.Shared()
    if type(NecrosisOGSharedDB) ~= "table" then NecrosisOGSharedDB = {} end
    ns.Core.MigrateShared(NecrosisOGSharedDB)
    return NecrosisOGSharedDB
end

-- smart rotation switch, keep same as tick in addons list
if Core.FEATURES.smartRotation then
    local SMART = "SmartRotation"

    local function Warlock() return select(2, UnitClass("player")) == "WARLOCK" end

    function ns.SmartRotationInstalled()
        return ns.Game.Plain(C_AddOns and C_AddOns.DoesAddOnExist, SMART) == true
    end

    local function Listed()
        local state = ns.Game.Plain(C_AddOns and C_AddOns.GetAddOnEnableState, SMART, UnitGUID and UnitGUID("player"))
        if type(state) ~= "number" then return nil end
        return state > 0
    end

    local function SetListed(on)
        local set = C_AddOns and (on and C_AddOns.EnableAddOn or C_AddOns.DisableAddOn)
        if not set or not pcall(set, SMART, UnitGUID and UnitGUID("player")) then return end
        pcall(C_AddOns.SaveAddOns)
        ns.db.smartListed = on
    end

    local function ReadList()
        if not ns.SmartRotationInstalled() then return end
        local listed = Listed()
        if listed == nil then return end
        if Core.ReadSmartList(ns.db, listed) then
            ns.UsageBy(nil, function() ns.SetSetting("alerts.glows.on", true) end)
        end
    end

    function ns.WriteSmartList()
        if not ns.db or ns.db.smartListed == nil or not ns.SmartRotationInstalled() or not Warlock() then return end
        local want = Core.SmartRotationRuns(ns.db)
        if want == Listed() then
            ns.db.smartListed = want
        else
            SetListed(want)
        end
    end

    function ns.ResetSmartList()
        if ns.SmartRotationInstalled() and Warlock() then SetListed(true) end
    end

    -- smart rotation ask if it should run
    function NecrosisOG_UseSmartRotation(hadSettings)
        if not ns.db then return nil end
        local warlock = Warlock()
        if warlock then ReadList() end
        local use, switchedOff = Core.UseSmartRotation(ns.db, ns.Shared(), hadSettings)
        if not warlock then return use end
        if switchedOff then ns.Print(Text.SMART_ROTATION_OFF) end
        ns.smartRotationAnswer = Core.SmartRotationRuns(ns.db)
        ns.WriteSmartList()
        return ns.smartRotationAnswer
    end

    function ns.SmartRotationLogin()
        if not ns.db or not ns.SmartRotationInstalled() or not Warlock() then return end
        local loaded = ns.Game.Plain(C_AddOns.IsAddOnLoaded, SMART) == true
        if loaded and rawget(_G, "SmartRotation_AsksNecrosis") == true then return end
        ReadList()
        if loaded then
            ns.smartRotationAnswer = true
        elseif Listed() == false then
            ns.smartRotationAnswer = false
        end
        ns.WriteSmartList()
    end
end

function ns.Prefixed(message)
    return Core.Gradient(Text.CHAT_PREFIX, Core.GRADIENT_TITLE) .. " " .. message
end

-- show line at top of screen with r, g, b color
function ns.Banner(message, red, green, blue)
    if not UIErrorsFrame or ns.Dead() then return end
    pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, ns.Prefixed(message), red, green, blue, 1.0)
end

function ns.TooltipsOn()
    return not (ns.db and ns.db.tooltips == false)
end

function ns.ApplyLanguage()
    local client = type(GetLocale) == "function" and GetLocale() or "enUS"
    local code = Core.ResolveLanguage(ns.db and ns.db.language, client, ns.Locales)
    local locale = ns.Locales[code]
    Core.MergeText(Text, ns.TextEnglish, locale and locale.text, Core.PLAIN_LETTER_LANGUAGES[code])
    Core.SetTimeUnits(Text.TIME_MIN, Text.TIME_HOUR, Text.TIME_DAY)
    Core.SetSoundSuffix(locale and locale.sound)
    ns.language, ns.clientLanguage = code, Core.ResolveLanguage(Core.LANGUAGE_AUTO, client, ns.Locales)
end

function ns.Version()
    return C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"
end

-- run all functions of list, by the order they added
function ns.Fire(list, ...)
    local handler = type(geterrorhandler) == "function" and geterrorhandler() or nil
    if not handler then
        for _, fn in ipairs(list) do fn(...) end
        return
    end
    local count = select("#", ...)
    if count == 0 then
        for _, fn in ipairs(list) do xpcall(fn, handler) end
        return
    end
    local args, current = { ... }, nil
    local function Run() return current(unpack(args, 1, count)) end
    for _, fn in ipairs(list) do
        current = fn
        xpcall(Run, handler)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_LOGIN" and ns.SmartRotationLogin then
        ns.SmartRotationLogin()
    elseif event == "ADDON_LOADED" and name == addonName then
        self:UnregisterEvent("ADDON_LOADED")
        ns.newCharacter = Core.IsNewSettings(NecrosisOGDB)
        if ns.newCharacter then
            NecrosisOGDB = Core.NewSettings()
        else
            NecrosisOGDB = Core.ApplyDefaults(Core.Migrate(NecrosisOGDB), Core.DEFAULTS)
        end
        ns.db = NecrosisOGDB
        ns.ApplyLanguage()
        ns.Fire(ns.onLoad, ns.db)
        if ns.Sounds and ns.Sounds.ApplyMutes then ns.Sounds.ApplyMutes() end
    end
end)

ns.onLoad = {}

ns.onSphere = {}

ns.onControlFailed = {}

ns.placing = false

ns.onPlacing = {}

ns.editMode = false
ns.onEditMode = {}

ns.onRecall = {}

ns.onDead = {}
local wasDead = false

-- true when player dead or ghost
function ns.Dead()
    return ns.Game.Dead() and not ns.placing and not ns.demoData
end

local function NoteDead()
    local dead = ns.Game.Dead()
    if dead == wasDead then return end
    wasDead = dead
    ns.Fire(ns.onDead, dead)
end

table.insert(ns.onSphere, function()
    local deadEvents = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD" }) do
        deadEvents:RegisterEvent(event)
    end
    deadEvents:SetScript("OnEvent", NoteDead)
    table.insert(ns.onPlacing, function() ns.Fire(ns.onDead, wasDead) end)
end)

ns.NoteDead = NoteDead

ns.onPetSpells = {}

ns.onSpellsChanged = {}

function ns.PetBank()
    return type(Enum) == "table" and type(Enum.SpellBookSpellBank) == "table" and Enum.SpellBookSpellBank.Pet or 1
end

local IsSecret, Plain, SpellName = ns.Game.IsSecret, ns.Game.Plain, ns.Game.SpellName

-- check spell in current pet book
function ns.PetKnows(spellID)
    return Plain(C_SpellBook.IsSpellKnown, spellID, ns.PetBank()) == true
end

-- read control spell ids from pet spellbook
function ns.LearnPetSpells()
    local book = C_SpellBook
    if type(book) ~= "table" or type(book.HasPetSpells) ~= "function" or type(book.GetSpellBookItemInfo) ~= "function" then
        return false
    end
    local count = Plain(book.HasPetSpells)
    if type(count) ~= "number" then return false end
    local items, bank = {}, ns.PetBank()
    for slot = 1, count do
        local got, info = pcall(book.GetSpellBookItemInfo, slot, bank)
        if got and type(info) == "table" and not IsSecret(info.spellID) and not IsSecret(info.name) then
            items[#items + 1] = { id = info.spellID, name = info.name }
        end
    end
    local added = false
    for key in pairs(Core.PET_SPELLS) do
        local got, name = pcall(C_Spell.GetSpellName, Core.SPELLS[key][1])
        if got and not IsSecret(name) and Core.LearnSpellIds(key, name, items) then added = true end
    end
    if added then
        ns.Fire(ns.onPetSpells)
    end
    return added
end

local petEvents = CreateFrame("Frame")
petEvents:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_PET" and unit ~= "player" then return end
    ns.LearnPetSpells()
    ns.Fire(ns.onSpellsChanged)
end)

table.insert(ns.onSphere, function()
    petEvents:RegisterEvent("SPELLS_CHANGED")
    petEvents:RegisterUnitEvent("UNIT_PET", "player")
    if Core.FEATURES.specTrackList then petEvents:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player") end
end)

local popUps = {}

function ns.AnimationsOn()
    local saved = ns.db and ns.db.animation
    return type(saved) ~= "table" or saved.on ~= false
end

function ns.AnimationSpeed()
    local saved = ns.db and ns.db.animation
    return Core.ClampAnimSpeed(type(saved) == "table" and saved.speed or nil)
end

local function ApplySpeed(group)
    if type(group.SetAnimationSpeedMultiplier) == "function" then group:SetAnimationSpeedMultiplier(ns.AnimationSpeed()) end
end

-- play animation group at chosen speed
function ns.PopUpAnimation(group)
    popUps[#popUps + 1] = group
    ApplySpeed(group)
    return group
end

function ns.SetAnimationsOn(on)
    ns.SetSetting("animation.on", on == true)
end

function ns.SetAnimationSpeed(value)
    ns.SetSetting("animation.speed", Core.ClampAnimSpeed(value))
    for _, group in ipairs(popUps) do ApplySpeed(group) end
end

function ns.SetPlacing(on)
    on = on == true and #ns.onPlacing > 0
    if ns.placing == on then return end
    ns.placing = on
    ns.Fire(ns.onPlacing, on)
end

local settingListeners = {}

-- fn(path, value) run when setting under prefix changed
function ns.OnSetting(prefix, fn)
    if type(prefix) == "table" then
        for _, each in ipairs(prefix) do ns.OnSetting(each, fn) end
        return
    end
    settingListeners[#settingListeners + 1] = { prefix = prefix, fn = fn }
end

ns.OnSetting({ "useSmartRotation", "alerts.glows.on" }, function()
    if ns.WriteSmartList then ns.WriteSmartList() end
end)

ns.OnSetting("sounds", function()
    if ns.Sounds and ns.Sounds.ApplyMutes then ns.Sounds.ApplyMutes() end
end)

function ns.Used(key, always)
    if ns.Usage then ns.Usage.Used(key, always) end
end

function ns.UsageBy(by, fn)
    if ns.Usage then return ns.Usage.By(by, fn) end
    fn()
end

-- write value to path in saved table then run listeners
function ns.SetSetting(path, value)
    local keys = Core.SplitPath(path)
    local holder = ns.db
    for i = 1, #keys - 1 do
        if type(holder[keys[i]]) ~= "table" then holder[keys[i]] = {} end
        holder = holder[keys[i]]
    end
    local old = holder[keys[#keys]]
    holder[keys[#keys]] = value
    if ns.Usage then ns.Usage.Set(path, old, value) end
    local heard = {}
    for _, listener in ipairs(settingListeners) do
        if Core.PathUnder(path, listener.prefix) then heard[#heard + 1] = listener.fn end
    end
    ns.Fire(heard, path, value)
end

local ALERT_NAMES = {
    antiFear = function() return string.format(Text.SET_ANTI_FEAR, SpellName(Core.SPELLS.fear[1]) or "") end,
    shadowTrance = function() return SpellName(Core.SHADOW_TRANCE_ID) or Text.SET_SHADOW_TRANCE end,
    decimation = function() return Text.SET_DECIMATION end,
    amplifyCurse = function() return SpellName(Core.SPELLS.amplifyCurse[1]) or Text.SET_AMPLIFY_CURSE end,
    revelation = function() return SpellName(Core.PROC_BUFFS.revelation[1]) or Text.SET_REVELATION end,
    shadowVulnerability = function() return Text.SET_SHADOW_VULNERABILITY end,
    shadowAndFlame = function() return Text.SET_SHADOW_AND_FLAME end,
    shadowFlameShadow = function() return string.format(Text.SET_SHADOW_FLAME_KIND, Text.SET_SHADOW_AND_FLAME, Text.SET_KIND_SHADOW) end,
    shadowFlameFire = function() return string.format(Text.SET_SHADOW_FLAME_KIND, Text.SET_SHADOW_AND_FLAME, Text.SET_KIND_FIRE) end,
    demonicCore = function() return SpellName(Core.PROC_BUFFS.demonicCore[1]) or Text.SET_DEMONIC_CORE end,
    backdraft = function() return SpellName(Core.PROC_BUFFS.backdraft[1]) or Text.SET_BACKDRAFT end,
    ruination = function() return SpellName(Core.PROC_BUFFS.ruination[1]) or Text.SET_RUINATION end,
    fiendishCruelty = function() return SpellName(Core.PROC_BUFFS.fiendishCruelty[1]) or Text.SET_FIENDISH_CRUELTY end,
    demonicArt = function() return SpellName(Core.PROC_BUFFS.demonicArt[1]) or Text.SET_DEMONIC_ART end,
    crashingChaos = function() return SpellName(Core.PROC_BUFFS.crashingChaos[1]) or Text.SET_CRASHING_CHAOS end,
}

function ns.AlertName(key) return ALERT_NAMES[key]() end

function ns.SetLocked(on)
    if on == true and ns.editMode then return end
    ns.db.locked = on == true
    ns.SetPlacing(not ns.db.locked)
end
