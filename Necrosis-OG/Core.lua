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

-- core logic, no wow api so can test it outside game
local _, ns = ...
local Core = {}
ns.Core = Core

Core.EDITION = "forever"
Core.FEATURES = {
    bagShards = true,
    threatRing = true,
    firestone = true,
    spellstone = true,
    raidAssign = true,
    practice = true,
    smartRotation = true,
    wrackHelper = true,
    plainDotGlow = true,
    soulwell = false,
    soulstoneDirectCast = false,
    partialShards = false,
    specTrackList = false,
    foodFallbackByName = false,
}

function Core.IsRetail() return Core.EDITION == "retail" end

Core.DEFAULTS = {
    version = 46,
    locked = false,
    soundsOn = true,
    sounds = { impSpeech = true },
    tooltips = true,
    skin = "Rose",
    font = "friz",
    textSize = 100,
    language = "auto",
    windowScale = 120,
    barTexture = "blizzard",
    sphere = {
        point = "CENTER", relativePoint = "CENTER", x = 149.33, y = -84.67,
        scale = 100,
        showCount = true,
        showThreat = true,
        soulOrbsAnimation = true,
        showSoulOrigin = false,
        lowShards = 3,
        rotation = 180,
        spacing = 1,
        distance = 1,
        buttonSize = 1.0,
        clicks = { left = "demonSkin", middle = "bags", ctrlLeft = "shadowWard", shiftLeft = "none" },
        autoHide = { hideInCombat = true, hideOutOfCombat = false, fadedAlpha = 0, delay = 2 },
        autoHideSphere = { fadedAlpha = 0.75, syncButtons = true },
    },
    buttons = {
        weaponStone = "",
        skipReplaceEnchant = false,
        lastSacrificed = "",
        sacrificeOwed = false,
        lastDemon = "",
        lastKept = "",
        petNow = "",
        petBefore = "",
        lastCurse = "",
        lastBane = "",
        lastUtility = "",
        healthstone = 0,
        soulstone = 0,
        soulstoneTarget = "",
        soulstoneLength = 0,
        soulstoneAt = 0,
        shardLimit = -1,
        autoDestroy = false,
        show = { weaponStone = true, healthstone = true, soulstone = true, utility = true,
            mount = true, demons = true, curses = true, shards = true },
        firestone = 0, spellstone = 0,
        menuDirection = { demons = "up", utility = "up", curses = "up" },
        menuOffset = { demons = { x = 0, y = 0 }, utility = { x = 0, y = 0 }, curses = { x = 0, y = 0 } },
        menuCloses = true,
        menuOrder = { demons = {}, utility = {}, curses = {} },
        menuOff = { demons = {}, utility = {}, curses = {} },
        ringOrder = {},
        free = false,
        places = {},
    },
    timers = {
        warnSound = true,
        sounds = { enslaveDemon = true },
        controlOn = false,
        scales = { focus = 100, multi = 100 },
        grow = { multi = "down" },
        focus = { point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = 1004, y = 675.5 },
        multi = { point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = 1311, y = 666.5 },
        focusOn = false,
        multiOn = false,
        trackOff = {},
        trackOrder = {},
        targetReminder = {
            on = false,
            mode = "persistent",
            clickable = true,
            showKeybinds = true,
            scale = 100,
            opacity = 100,
            missingScale = 130,
            missingOpacity = 60,
            barWidth = 100,
            fadeOutOfCombat = false,
            fadedOpacity = 20,
            barBackdrop = 30,
            x = 210,
            y = 48,
        },
        plateReminder = { on = false, scale = 150, opacity = 60, x = 3, y = 7 },
        barHighlight = { on = true },
        wrackHelper = { on = true },
        preset = "relaxed",
        focusOff = {},
        plateSettings = {},
        lastInSlot = {},
    },
    alerts = {
        antiFearOn = true,
        sounds = { antiFear = true, shadowTrance = true, decimation = true, unendingBreath = true,
            soulstone = true },
        shadowTranceOn = true, decimationOn = true, amplifyCurseOn = true, revelationOn = true,
        shadowVulnerabilityOn = true, shadowAndFlameOn = true,
        glows = { on = true, shadowTrance = true, decimation = true },
        sacrificeOn = true, sacrificeAt = 20, healthFunnelOn = true, healthFunnelAt = 30,
        lengths = {},
    },
    controlButtons = {
        armour = { on = true }, healthstone = { on = true },
        soulLink = { on = true }, demon = { on = true },
        sacrifice = { on = true, preferred = "", keep = "", remind = "" }, weaponStone = { on = true },
        weaponOil = { on = true },
        soulstone = { on = true }, shards = { on = true }, unendingBreath = { on = true },
        food = { on = true }, flask = { on = true }, elixir = { on = true }, detectInvisibility = { on = true },
    },
    reminderBar = { on = true, hideInCities = true, consumablesInDungeons = false, point = "CENTER", relativePoint = "BOTTOMLEFT", x = 838, y = 532.5, scale = 100, spacing = 0, opacity = 100 },
    procBar = { on = true, point = "CENTER", relativePoint = "BOTTOMLEFT", x = 841, y = 681.5, scale = 100, spacing = 0, opacity = 100 },
    animation = { on = true, speed = 1 },
    speech = { on = true, channel = "SAY", sets = {}, petNames = {}, off = {} },
    summon = { autoOpen = true, listen = { whisper = true, group = true },
        requestWords = "123\nsum\nsummon", x = 746, y = 40, mark = 0 },
    assign = { x = -300, y = 120 },
    settingsWindow = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 100, y = -100 },
    souls = { shards = {}, seen = {}, healthstones = {}, soulstones = {}, collection = {}, pity = 0, pvpPity = 0 },
    usage = { by = {}, used = {} },
}

Core.FIRST_RUN = {
    menuOrder = {
        demons = { "healthFunnel", "enslaveDemon", "demonicSacrifice", "imp", "voidwalker", "succubus", "incubus",
            "felhunter", "inferno", "ritualOfDoom", "soulLink", "senseDemons", "felDomination" },
        utility = { "shadowWard", "ritualOfSummoning", "demonSkin", "unendingBreath", "detectInvisibility",
            "eyeOfKilrogg", "lifeTap", "drainSoul", "drainMana", "banish", "fear", "howlOfTerror" },
        curses = { "curseOfElements", "baneOfAgony", "baneOfHavoc", "curseOfRecklessness", "curseOfWeakness",
            "curseOfTongues", "curseOfExhaustion", "baneOfDoom", "amplifyCurse" },
    },
    menuOff = {
        demons = { "soulLink", "senseDemons", "felDomination" },
        utility = { "lifeTap", "drainSoul", "drainMana", "banish", "fear", "howlOfTerror" },
        curses = {},
    },
    showSoulOrigin = true,
    speechOff = { "mount", "hearthstone" },
    trackOff = { "curse" },
    trackOrder = { "demonicBrand", "curse", "bane", "corruption", "siphonLife", "immolate" },
}

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, inner in pairs(value) do result[key] = copy(inner) end
    return result
end

Core.Copy = copy

-- "timers.focusOff.banish" -> { "timers", "focusOff", "banish" }
function Core.SplitPath(path)
    local keys = {}
    for key in string.gmatch(path, "[^%.]+") do keys[#keys + 1] = key end
    return keys
end

function Core.PathUnder(path, prefix)
    if prefix == "" or path == prefix then return true end
    return string.sub(path, 1, #prefix + 1) == prefix .. "."
end

-- fill missing or wrong type value from defaults
function Core.ApplyDefaults(saved, defaults)
    if type(saved) ~= "table" then return copy(defaults) end
    for key, default in pairs(defaults) do
        local value = saved[key]
        if type(value) ~= type(default) then
            saved[key] = copy(default)
        elseif type(default) == "table" then
            Core.ApplyDefaults(value, default)
        end
    end
    return saved
end

local STEPS_2026_11_21 = { scale = 10, buttonSize = 0.1, distance = 0.1 }

local function RoundField(table_, key, step)
    if type(table_) == "table" and Core.IsNumber(table_[key]) then table_[key] = Core.RoundToStep(table_[key], step) end
end

-- one step for each old version, take table from N to N + 1
Core.MIGRATIONS = {
    [34] = function(saved)
        local autoHide = type(saved.sphere) == "table" and saved.sphere.autoHide
        if type(autoHide) ~= "table" then return end
        local on = autoHide.on == true
        autoHide.hideOutOfCombat = on
        autoHide.hideInCombat = on and autoHide.combatShow == false
        autoHide.on, autoHide.combatShow = nil, nil
    end,
    [33] = function(saved)
        local buttons = saved.buttons
        if type(buttons) ~= "table" then return end
        buttons.sacAuras, buttons.sacAuraDemons = nil, nil
    end,
    [32] = function(saved)
        local sphere = saved.sphere
        if type(sphere) == "table" and Core.IsNumber(sphere.scale) then
            sphere.scale = Core.RoundToStep(sphere.scale / Core.SPHERE_FACTOR, STEPS_2026_11_21.scale)
        end
    end,
    [31] = function(saved)
        local votes = 0
        local reminders = type(saved.controlButtons) == "table" and saved.controlButtons or {}
        for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do
            local entry = reminders[key]
            if type(entry) == "table" then
                if not Core.CONTROL_BUTTONS[key].alwaysShow and entry.on ~= false then
                    votes = votes + (entry.safeHide == "off" and -1 or 1)
                end
                entry.safeHide = nil
            elseif not Core.CONTROL_BUTTONS[key].alwaysShow then
                votes = votes + 1
            end
        end
        if type(saved.reminderBar) ~= "table" then saved.reminderBar = {} end
        if type(saved.reminderBar.hideInCities) ~= "boolean" then saved.reminderBar.hideInCities = votes >= 0 end
    end,
    [30] = function(saved)
        if type(saved.buttons) == "table" then saved.buttons.autoFocus = nil end
    end,
    [29] = function(saved)
        local buttons = saved.buttons
        if type(buttons) == "table" and Core.IsNumber(buttons.shardLimit) then
            buttons.shardLimit = math.max(1, math.floor(buttons.shardLimit))
        end
    end,
    -- 25 -> 26: size sliders have new step, so round saved values
    [25] = function(saved)
        local size = STEPS_2026_11_21.scale
        RoundField(saved.sphere, "scale", size)
        RoundField(saved.sphere, "buttonSize", STEPS_2026_11_21.buttonSize)
        RoundField(saved.sphere, "distance", STEPS_2026_11_21.distance)
        if type(saved.timers) == "table" then
            RoundField(saved.timers.scales, "focus", size)
            RoundField(saved.timers.scales, "multi", size)
            RoundField(saved.timers.targetReminder, "scale", size)
            RoundField(saved.timers.plateReminder, "scale", size)
        end
        RoundField(saved.reminderBar, "scale", size)
        RoundField(saved.procBar, "scale", size)
    end,
    [28] = function(saved)
        local summon = saved.summon
        if type(summon) ~= "table" then return end
        local listen = summon.listen
        if type(listen) == "table" then
            listen.group = listen.party ~= false or listen.raid ~= false
            listen.party, listen.raid = nil, nil
        end
        if type(summon.requestWords) == "string" then
            summon.requestWords = table.concat(Core.SummonWords(summon.requestWords), "\n")
        end
        summon.on, summon.whisperOn, summon.whisperText = nil, nil, nil
    end,
    [27] = function(saved)
        local buttons = saved.buttons
        if type(buttons) ~= "table" then return end
        local show = type(buttons.show) == "table" and buttons.show or {}
        local order = type(buttons.ringOrder) == "table" and buttons.ringOrder or {}
        local chosen
        for _, slot in ipairs(order) do
            if (slot == "firestone" or slot == "spellstone") and show[slot] ~= false then chosen = slot; break end
        end
        chosen = chosen or (show.spellstone == false and "firestone" or "spellstone")
        show.weaponStone = show.firestone ~= false or show.spellstone ~= false
        show.firestone, show.spellstone = nil, nil
        buttons.show = show
        for i = #order, 1, -1 do
            if order[i] == chosen then order[i] = "weaponStone"
            elseif order[i] == "firestone" or order[i] == "spellstone" then table.remove(order, i) end
        end
        if type(buttons.places) == "table" then
            buttons.places.weaponStone = buttons.places[chosen]
            buttons.places.firestone, buttons.places.spellstone = nil, nil
        end
    end,
    [26] = function(saved)
        if type(saved.speech) == "table" then Core.DropOldSpeechDefaults(saved.speech.sets) end
    end,
    [35] = function(saved)
        local sounds = type(saved.alerts) == "table" and saved.alerts.sounds
        if type(sounds) == "table" then sounds.amplifyCurse = nil end
    end,
    [36] = function(saved)
        local alerts, timers = saved.alerts, saved.timers
        local glows = type(alerts) == "table" and alerts.glows
        if type(glows) ~= "table" or glows.on ~= false then return end
        local helper = type(timers) == "table" and timers.barHighlight
        if type(helper) == "table" and helper.on == false then return end
        glows.on, glows.shadowTrance, glows.decimation = true, false, false
        alerts.sacrificeOn, alerts.healthFunnelOn = false, false
    end,
    [37] = function(saved)
        if type(saved.buttons) == "table" then saved.buttons.learnedStones = nil end
    end,
    [38] = function(saved)
        if type(saved.timers) ~= "table" then return end
        if type(saved.timers.targetReminder) ~= "table" then saved.timers.targetReminder = {} end
        local target = saved.timers.targetReminder
        target.missingScale = Core.IsNumber(target.scale) and target.scale or 130
        target.missingOpacity = Core.IsNumber(target.opacity) and target.opacity or 60
        target.scale = 200
        target.opacity = 100
        if type(target.mode) ~= "string" then target.mode = "missing" end
    end,
    [39] = function(saved)
        local target = type(saved.timers) == "table" and saved.timers.targetReminder
        if type(target) ~= "table" or not Core.IsNumber(target.scale) then return end
        target.scale = math.max(Core.SCALE_MIN or 50, math.floor(target.scale / 2 + 0.5))
    end,
    [40] = function(saved)
        if type(saved.sphere) ~= "table" then saved.sphere = {} end
        saved.sphere.showSoulOrigin = false
    end,
    [41] = function(saved)
        local reminders = type(saved.controlButtons) == "table" and saved.controlButtons or {}
        for _, key in ipairs({ "elixir", "weaponOil" }) do
            if type(reminders[key]) == "table" then reminders[key].on = true end
        end
    end,
    [42] = function(saved)
        local buttons = type(saved.buttons) == "table" and saved.buttons or {}
        local offsets = type(buttons.menuOffset) == "table" and buttons.menuOffset or {}
        local directions = type(buttons.menuDirection) == "table" and buttons.menuDirection or {}
        local was = { demons = { "up", 2, 2 }, utility = { "left", 12, 30 }, curses = { "right", -3, 32 } }
        for menu, place in pairs(was) do
            local offset = offsets[menu]
            if (directions[menu] or "up") == place[1] and type(offset) == "table" then
                local x, y = Core.IsNumber(offset.x) and offset.x or 0, Core.IsNumber(offset.y) and offset.y or 0
                if x ~= 0 or y ~= 0 then offset.x, offset.y = x + place[2], y + place[3] end
            end
        end
    end,
    [43] = function(saved)
        local reminders = type(saved.controlButtons) == "table" and saved.controlButtons or {}
        local track = type(reminders.elixir) == "table" and reminders.elixir.track
        if type(track) == "table" then track.greaterIntellect = nil end
    end,
    [44] = function(saved)
        local function Place(order)
            local list = type(order) == "table" and order.utility
            if type(list) ~= "table" then return end
            for i = #list, 1, -1 do
                if list[i] == "consumables" then table.remove(list, i) end
            end
            for i, id in ipairs(list) do
                if id == "raidAssignments" then return table.insert(list, i, "consumables") end
            end
        end
        if type(saved.buttons) == "table" then Place(saved.buttons.menuOrder) end
        for _, stored in pairs(type(saved.slotSettings) == "table" and saved.slotSettings or {}) do
            if type(stored) == "table" then Place(stored["buttons.menuOrder"]) end
        end
    end,
    [45] = function(saved)
        local reminders = type(saved.controlButtons) == "table" and saved.controlButtons or {}
        local track = type(reminders.elixir) == "table" and reminders.elixir.track
        if type(track) == "table" then track.greaterFortitude = nil end
    end,
}

-- rotation glow need action bar glows on too
function Core.RotationOn(saved)
    return saved.alerts.glows.on ~= false and saved.timers.barHighlight.on ~= false
end

-- bring old saved table to the newest version, run before ApplyDefaults
function Core.Migrate(saved)
    if type(saved) ~= "table" or not Core.IsNumber(saved.version) then return saved end
    while saved.version < Core.DEFAULTS.version do
        local step = Core.MIGRATIONS[saved.version]
        if step then step(saved) end
        saved.version = saved.version + 1
    end
    return saved
end

Core.SOUND_LIST = {
    { title = "SETTINGS_TAB_ALERTS", entries = {
        { "alerts.sounds.shadowTrance", nil, "shadowTrance" },
        { "alerts.sounds.decimation", nil, "decimation" },
        { "alerts.sounds.antiFear", nil, "antiFear" },
    } },
    { title = "SETTINGS_TAB_CONTROLS", entries = {
        { "timers.warnSound", "SET_WARN_SOUND" },
        { "timers.sounds.enslaveDemon", "SET_SOUND_DEMON" },
    } },
    { title = "SETTINGS_TAB_REMINDERS", entries = {
        { "alerts.sounds.soulstone", "SET_SOUND_SOULSTONE" },
        { "alerts.sounds.unendingBreath", "SET_SOUND_BREATH" },
    } },
    { title = "SET_SOUND_MINIONS", entries = {
        { "sounds.impSpeech", "SET_SOUND_IMP_SPEECH" },
    } },
}

Core.MINION_SOUND_FILES = {
    impSpeech = { 552521, 552522, 552523, 552524, 552525, 552526, 552527, 552528, 552529, 552530, 552531, 552532, 552533 },
}

-- settings for new charactor
function Core.NewSettings()
    local db = copy(Core.DEFAULTS)
    for menu, order in pairs(Core.FIRST_RUN.menuOrder) do db.buttons.menuOrder[menu] = copy(order) end
    for menu, keys in pairs(Core.FIRST_RUN.menuOff) do
        for _, key in ipairs(keys) do db.buttons.menuOff[menu][key] = true end
    end
    for _, key in ipairs(Core.FIRST_RUN.trackOff) do db.timers.trackOff[key] = true end
    db.sphere.showSoulOrigin = Core.FIRST_RUN.showSoulOrigin
    for _, key in ipairs(Core.FIRST_RUN.speechOff) do db.speech.off[key] = true end
    db.timers.trackOrder = copy(Core.FIRST_RUN.trackOrder)
    db.timers.wrackRan = false
    db.welcomed = false
    if Core.FEATURES.smartRotation then db.useSmartRotation = true end
    return db
end

function Core.IsNewSettings(saved)
    return type(saved) ~= "table" or next(saved) == nil
end

function Core.UseSmartRotation(db, shared, hadSettings)
    if shared.hadSmartRotation == nil then shared.hadSmartRotation = hadSettings == true end
    if type(db.useSmartRotation) == "boolean" then return db.useSmartRotation, false end
    db.useSmartRotation = shared.hadSmartRotation == true
    return db.useSmartRotation, not db.useSmartRotation
end

function Core.ReadSmartList(db, listed)
    local changed = db.smartListed ~= nil and db.smartListed ~= listed
    if changed then
        db.useSmartRotation = listed
    elseif db.smartListed == nil and not listed then
        db.useSmartRotation = false
    end
    db.smartListed = listed
    return changed and listed and db.alerts.glows.on == false
end

function Core.SmartRotationRuns(db)
    return db.useSmartRotation ~= false and db.alerts.glows.on ~= false
end

Core.MEDIA_PATH = "Interface\\AddOns\\Necrosis-OG\\Media\\"

Core.SKIN_LIST = { "Rose", "Bleu", "Orange", "Turquoise", "Violet1", "Violet2", "666", "X" }

function Core.BuildDerivedCore()
    Core.SKINS = {}
    for _, skin in ipairs(Core.SKIN_LIST) do Core.SKINS[skin] = true end
end

Core.BuildDerivedCore()

function Core.BuildDerived()
    if Core.BuildDerivedCore then Core.BuildDerivedCore() end
    if Core.BuildDerivedSpells then Core.BuildDerivedSpells() end
    if Core.BuildDerivedLayout then Core.BuildDerivedLayout() end
    if Core.BuildDerivedBars then Core.BuildDerivedBars() end
end

Core.DEFAULT_SKIN = "Rose"
Core.SHARD_TEXTURE_MAX = 32

function Core.SkinOrDefault(skin)
    if Core.SKINS[skin] then return skin end
    return Core.DEFAULT_SKIN
end

Core.FONT_LIST = {
    { key = "friz", file = "Fonts\\FRIZQT__.TTF", text = "SET_FONT_FRIZ" },
    { key = "arialNarrow", file = "Fonts\\ARIALN.TTF", text = "SET_FONT_ARIAL_NARROW" },
    { key = "morpheus", file = "Fonts\\MORPHEUS.ttf", text = "SET_FONT_MORPHEUS" },
    { key = "skurri", file = "Fonts\\skurri.ttf", text = "SET_FONT_SKURRI" },
    { key = "nimrod", file = "Fonts\\NIM_____.ttf", text = "SET_FONT_NIMROD" },
    { key = "mok", file = "Fonts\\K_Pagetext.TTF", text = "SET_FONT_MOK" },
    { key = "f2002", file = "Fonts\\2002.ttf", text = "SET_FONT_2002" },
    { key = "f2002Bold", file = "Fonts\\2002B.ttf", text = "SET_FONT_2002_BOLD" },
    { key = "arHei", file = "Fonts\\ARHei.ttf", text = "SET_FONT_AR_HEI" },
    { key = "arKai", file = "Fonts\\ARKai_T.ttf", text = "SET_FONT_AR_KAI" },
    { key = "arKaiCombat", file = "Fonts\\ARKai_C.ttf", text = "SET_FONT_AR_KAI_COMBAT" },
}

Core.BAR_TEXTURE_LIST = {
    { key = "blizzard", file = "Interface\\TargetingFrame\\UI-StatusBar", text = "SET_BAR_BLIZZARD" },
    { key = "skills", file = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar", text = "SET_BAR_SKILLS" },
    { key = "raid", file = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill", text = "SET_BAR_RAID" },
    { key = "target", file = "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill", text = "SET_BAR_TARGET" },
    { key = "professions", file = "Interface\\Spellbook\\Professions-Progress-Fill", text = "SET_BAR_PROFESSIONS" },
    { key = "archaeology", file = "Interface\\Archeology\\Arch-Progress-Fill", text = "SET_BAR_ARCHAEOLOGY" },
    { key = "solid", file = "Interface\\Buttons\\WHITE8X8", solid = true, text = "SET_BAR_SOLID" },
}

Core.LSM_PREFIX = "lsm:"
Core.TEXT_SIZES = { 80, 90, 100, 115, 130 }
Core.WINDOW_SCALES = { 80, 90, 100, 110, 120, 130, 140, 150 }

function Core.MediaEntry(list, key)
    for _, entry in ipairs(list) do
        if entry.key == key then return entry end
    end
end

function Core.LsmName(key)
    if type(key) ~= "string" or string.sub(key, 1, #Core.LSM_PREFIX) ~= Core.LSM_PREFIX then return nil end
    local name = string.sub(key, #Core.LSM_PREFIX + 1)
    return name ~= "" and name or nil
end

-- normalize path for compare: lower case, one slash type, no extension
function Core.SamePath(path)
    if type(path) ~= "string" then return nil end
    path = string.gsub(string.lower(path), "/", "\\")
    path = string.gsub(path, "\\+", "\\")
    return (string.gsub(path, "%.[%a%d]+$", ""))
end

function Core.MediaChoices(list, lsm, label, works)
    local choices, seen = {}, {}
    for _, entry in ipairs(list) do
        if not works or works(entry) then
            choices[#choices + 1] = { entry.key, label(entry) }
            seen[Core.SamePath(entry.file)] = true
        end
    end
    if type(lsm) ~= "table" then return choices end
    local names = {}
    for name, file in pairs(lsm) do
        if type(name) == "string" and type(file) == "string" then names[#names + 1] = name end
    end
    table.sort(names, function(a, b) return string.lower(a) < string.lower(b) end)
    for _, name in ipairs(names) do
        local path = Core.SamePath(lsm[name])
        if not seen[path] then
            seen[path] = true
            choices[#choices + 1] = { Core.LSM_PREFIX .. name, name }
        end
    end
    return choices
end

function Core.TextSizeOrDefault(value)
    for _, size in ipairs(Core.TEXT_SIZES) do
        if size == value then return value end
    end
    return Core.DEFAULTS.textSize
end

function Core.WindowScaleOrDefault(value)
    for _, size in ipairs(Core.WINDOW_SCALES) do
        if size == value then return value end
    end
    return Core.DEFAULTS.windowScale
end

Core.LANGUAGES = {
    { "enUS", "English" }, { "deDE", "Deutsch" }, { "frFR", "Français" }, { "esES", "Español (EU)" },
    { "esMX", "Español (AL)" }, { "ptBR", "Português" }, { "ruRU", "Русский" }, { "koKR", "한국어" },
    { "zhCN", "简体中文" }, { "zhTW", "繁體中文" }, { "csCZ", "Ceština" },
}
Core.LANGUAGE_AUTO = "auto"

Core.LANGUAGE_FALLBACK = { esES = "esMX", esMX = "esES" }

function Core.LanguageName(code)
    for _, entry in ipairs(Core.LANGUAGES) do
        if entry[1] == code then return entry[2] end
    end
    return nil
end

local function LanguageAvailable(code, locales)
    return code == "enUS" or (type(locales) == "table" and type(locales[code]) == "table")
end

local function LanguageFile(code, locales)
    if not Core.LanguageName(code) then return nil end
    if LanguageAvailable(code, locales) then return code end
    local twin = Core.LANGUAGE_FALLBACK[code]
    if twin and LanguageAvailable(twin, locales) then return twin end
    return nil
end

-- pick saved language or language of game
function Core.ResolveLanguage(setting, client, locales)
    if setting ~= Core.LANGUAGE_AUTO then
        local code = LanguageFile(setting, locales)
        if code then return code end
    end
    return LanguageFile(client, locales) or "enUS"
end

function Core.LanguageOrDefault(value, locales)
    if value ~= Core.LANGUAGE_AUTO and LanguageAvailable(value, locales) and Core.LanguageName(value) then return value end
    return Core.LANGUAGE_AUTO
end

function Core.LanguageChoices(locales, autoText)
    local choices = { { Core.LANGUAGE_AUTO, autoText } }
    for _, entry in ipairs(Core.LANGUAGES) do
        if LanguageAvailable(entry[1], locales) then choices[#choices + 1] = { entry[1], entry[2] } end
    end
    return choices
end

function Core.MergeText(into, english, strings, plain)
    for key in pairs(into) do into[key] = nil end
    for key, value in pairs(english) do into[key] = value end
    if type(strings) == "table" then
        for key, value in pairs(strings) do
            if english[key] ~= nil and type(value) == "string" and value ~= "" then
                into[key] = plain and Core.PlainLetters(value) or value
            end
        end
    end
    return into
end

Core.PLAIN_LETTER_LANGUAGES = { csCZ = true }
Core.PLAIN_LETTERS = {
    ["\196\155"] = "e", ["\196\141"] = "c", ["\197\153"] = "r", ["\197\175"] = "u", ["\197\136"] = "n",
    ["\197\165"] = "t", ["\196\143"] = "d",
    ["\196\154"] = "E", ["\196\140"] = "C", ["\197\152"] = "R", ["\197\174"] = "U", ["\197\135"] = "N",
    ["\197\164"] = "T", ["\196\142"] = "D",
}

function Core.PlainLetters(text)
    return (text:gsub("[\196\197][\128-\191]", function(letter) return Core.PLAIN_LETTERS[letter] end))
end

Core.SOUND_DEFAULT = "En"
Core.soundSuffix = Core.SOUND_DEFAULT

function Core.SetSoundSuffix(suffix)
    Core.soundSuffix = type(suffix) == "string" and suffix ~= "" and suffix or Core.SOUND_DEFAULT
end

function Core.SoundFile(name)
    return name .. "-" .. Core.soundSuffix .. ".mp3"
end

function Core.SoundPath(name)
    return Core.MEDIA_PATH .. "Sounds\\" .. Core.SoundFile(name)
end

function Core.ScaledFontSize(size, percent)
    return math.max(6, math.floor(size * Core.TextSizeOrDefault(percent) / 100 + 0.5))
end

-- sphere texture for shard count
function Core.ShardTexture(skin, count)
    local index = 0
    if type(count) == "number" and count == count then
        index = math.max(0, math.min(Core.SHARD_TEXTURE_MAX, math.floor(count)))
    end
    return Core.MEDIA_PATH .. "Skins\\" .. Core.SkinOrDefault(skin) .. "\\Shard" .. index
end

Core.SOUL_SHARD_ITEM = 6265
Core.SOUL_SHARD_ICON = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02"
Core.HEARTHSTONE_ITEM = 6948
Core.SPHERE_SIZE = 58
Core.SPHERE_FACTOR = 1.5
Core.SCALE_MIN, Core.SCALE_MAX, Core.SCALE_STEP = 50, 200, 1
Core.SHARD_COUNT_MAX = 32

local function isNumber(value) return type(value) == "number" and value == value end
Core.IsNumber = isNumber

function Core.ClampScale(scale, fallback)
    if not isNumber(scale) then return fallback or 100 end
    return Core.RoundToStep(math.max(Core.SCALE_MIN, math.min(Core.SCALE_MAX, scale)), Core.SCALE_STEP)
end

function Core.ClampSphereScale(scale) return Core.ClampScale(scale, Core.DEFAULTS.sphere.scale) end

function Core.SphereFrameScale(scale) return Core.ClampSphereScale(scale) / 100 * Core.SPHERE_FACTOR end

function Core.ClampThreshold(threshold)
    if not isNumber(threshold) then return Core.DEFAULTS.sphere.lowShards end
    return math.max(0, math.min(Core.SHARD_COUNT_MAX, math.floor(threshold)))
end

-- count text like "07" and if it is red
function Core.ShardCountText(count, threshold, limit)
    if not isNumber(count) then count = 0 end
    count = math.max(0, math.floor(count))
    local text = (count < 10) and ("0" .. count) or tostring(count)
    local red = count < Core.ClampThreshold(threshold)
    if limit ~= nil then
        limit = Core.ShardLimit(limit)
        text = text .. "/" .. ((limit < 10) and ("0" .. limit) or tostring(limit))
        red = red or count > limit
    end
    return text, red
end

Core.ALERT_KEYS = { "shadowTrance", "amplifyCurse", "antiFear", "decimation", "shadowVulnerability",
    "shadowAndFlame", "revelation" }

Core.BREATH_TIMER = "BREATH"

Core.BREATH_SOUND_GAP = 30
Core.MIRROR_TIMER_SLOTS = 3

Core.SAFE_AREA_GRACE = 30
Core.REMINDER_DISMISS_SECONDS = 1800

-- if reminder should hide in city or inn now
function Core.SafeAreaHides(on, state)
    if on ~= true or type(state) ~= "table" or state.inCombat or state.instance then return false end
    if Core.SafeAreaGraceLeft(state.secondsSinceCombat) > 0 then return false end
    return state.resting == true or state.zoneType == "sanctuary"
end

function Core.TravelHides(key, state)
    local def = Core.CONTROL_BUTTONS[key]
    if (def and def.alwaysShow) or type(state) ~= "table" then return false end
    return state.mounted == true or state.flying == true or state.onTaxi == true
end

function Core.SafeAreaGraceLeft(secondsSinceCombat)
    if type(secondsSinceCombat) ~= "number" then return 0 end
    return math.max(0, Core.SAFE_AREA_GRACE - secondsSinceCombat)
end

Core.SHADOW_TRANCE_ID = 17941
