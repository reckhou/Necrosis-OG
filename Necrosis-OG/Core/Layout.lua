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
local isNumber = Core.IsNumber

Core.BUTTON_SLOTS = { "soulstone", "healthstone", "utility", "curses", "demons", "shards", "mount", "weaponStone" }
Core.BUTTON_SIZE = 34

Core.BUTTON_SCALE = 1.11
Core.BUTTON_SIZE_MIN, Core.BUTTON_SIZE_MAX, Core.BUTTON_SIZE_STEP = 0.5, 2.0, 0.01

Core.BUTTON_RADIUS = 42 * 1.05
Core.BUTTON_FIRST_ANGLE = 225

function Core.BuildDerivedLayout()
    Core.BUTTON_ANGLE_STEP = 360 / #Core.BUTTON_SLOTS
end

Core.BuildDerivedLayout()

Core.ROTATION_MIN, Core.ROTATION_MAX, Core.ROTATION_STEP = 0, 360, 1
Core.SPACING_MIN, Core.SPACING_MAX, Core.SPACING_STEP = 0.5, 2.0, 0.01
Core.DISTANCE_MIN, Core.DISTANCE_MAX, Core.DISTANCE_STEP = 0.8, 2.0, 0.02
Core.MENU_ITEM_SIZE = 40
Core.MENU_ITEM_STEP = 35

Core.MENU_ICON_INSET = 7

function Core.RoundToStep(value, step)
    if not isNumber(value) then return value end
    local rounded = math.floor(value / step + 0.5) * step
    return tonumber(string.format("%.4f", rounded))
end

local function Clamp(value, low, high, step, default)
    if not isNumber(value) then return default end
    return Core.RoundToStep(math.max(low, math.min(high, value)), step)
end

Core.ClampValue = Clamp

function Core.ClampRotation(value)
    return Clamp(value, Core.ROTATION_MIN, Core.ROTATION_MAX, Core.ROTATION_STEP, Core.DEFAULTS.sphere.rotation)
end

function Core.ClampSpacing(value)
    return Clamp(value, Core.SPACING_MIN, Core.SPACING_MAX, Core.SPACING_STEP, Core.DEFAULTS.sphere.spacing)
end

function Core.ClampDistance(value)
    return Clamp(value, Core.DISTANCE_MIN, Core.DISTANCE_MAX, Core.DISTANCE_STEP, Core.DEFAULTS.sphere.distance)
end

function Core.ClampButtonSize(value)
    return Clamp(value, Core.BUTTON_SIZE_MIN, Core.BUTTON_SIZE_MAX, Core.BUTTON_SIZE_STEP, Core.DEFAULTS.sphere.buttonSize)
end

function Core.ButtonScale(size)
    return Core.BUTTON_SCALE * Core.ClampButtonSize(size)
end

function Core.ButtonOffsets(count, rotation, spacing, distance)
    local defaults = Core.DEFAULTS.sphere
    rotation, spacing, distance = Core.ClampRotation(rotation), Core.ClampSpacing(spacing), Core.ClampDistance(distance)
    local first = Core.BUTTON_FIRST_ANGLE + (rotation - defaults.rotation)
    local step = Core.BUTTON_ANGLE_STEP * spacing / defaults.spacing
    local radius = Core.BUTTON_RADIUS * distance / defaults.distance
    local offsets = {}
    for i = 1, count do
        local angle = math.rad(first - (i - 1) * step)
        offsets[i] = { x = radius * math.cos(angle), y = radius * math.sin(angle) }
    end
    return offsets
end

Core.MENU_DIRECTIONS = { "up", "down", "left", "right" }
Core.MENU_DEFAULT_DIRECTION = { demons = "up", utility = "up", curses = "up" }

local UPSTREAM_DIRECTION = { demons = "up", utility = "left", curses = "right" }
local DIRECTION_STEPS = { up = { 0, 1 }, down = { 0, -1 }, left = { -1, 0 }, right = { 1, 0 } }
Core.MENU_FIRST_DISTANCE = 36

Core.DEMONS_CALIBRATION = { x = -53, y = -5 }

function Core.MenuDirection(menu, direction)
    if DIRECTION_STEPS[direction] then return direction end
    return Core.MENU_DEFAULT_DIRECTION[menu] or "up"
end

function Core.MenuOffset(menu, i, direction)
    direction = Core.MenuDirection(menu, direction)
    local step = (i - 1) * Core.MENU_ITEM_STEP
    if direction == UPSTREAM_DIRECTION[menu] then
        if menu == "demons" then return 55 + Core.DEMONS_CALIBRATION.x, 43 + Core.DEMONS_CALIBRATION.y + step end
        if menu == "curses" then return 33 + step, 32 end
        return -24 - step, 30
    end
    local d = DIRECTION_STEPS[direction]
    local distance = Core.MENU_FIRST_DISTANCE + step
    return d[1] * distance, d[2] * distance
end

local function Overshoot(x, y, half, w, h)
    return math.max(0, half - x) + math.max(0, x + half - w) + math.max(0, half - y) + math.max(0, y + half - h)
end

local OPPOSITE = { up = "down", down = "up", left = "right", right = "left" }

function Core.MenuFlip(menu, direction, count, shiftX, shiftY, cx, cy, unit, w, h)
    direction = Core.MenuDirection(menu, direction)
    if count < 1 or type(cx) ~= "number" or type(cy) ~= "number" or type(unit) ~= "number" or unit <= 0
        or type(w) ~= "number" or type(h) ~= "number" then
        return direction
    end
    local half = Core.MENU_ITEM_SIZE / 2 * unit
    local function Over(dir)
        local total = 0
        for _, i in ipairs({ 1, count }) do
            local x, y = Core.MenuOffset(menu, i, dir)
            total = total + Overshoot(cx + (x + shiftX) * unit, cy + (y + shiftY) * unit, half, w, h)
        end
        return total
    end
    local own = Over(direction)
    if own > 0 and Over(OPPOSITE[direction]) < own then return OPPOSITE[direction] end
    return direction
end

function Core.DemonPickerFlip(count, cx, cy, unit, w, h)
    if count < 1 or type(cx) ~= "number" or type(cy) ~= "number" or type(unit) ~= "number" or unit <= 0
        or type(w) ~= "number" or type(h) ~= "number" then
        return false
    end
    local half = Core.MENU_ITEM_SIZE / 2 * unit
    local up = Overshoot(cx, cy + Core.DemonPickerOffset(count) * unit, half, w, h)
    local down = Overshoot(cx, cy - Core.DemonPickerOffset(count) * unit, half, w, h)
    return up > 0 and down < up
end

Core.MENU_SHIFT_MIN, Core.MENU_SHIFT_MAX, Core.MENU_SHIFT_STEP = -100, 100, 1

function Core.ClampMenuShift(value)
    return Clamp(value, Core.MENU_SHIFT_MIN, Core.MENU_SHIFT_MAX, Core.MENU_SHIFT_STEP, 0)
end

function Core.MenuShift(saved)
    if type(saved) ~= "table" then return 0, 0 end
    return Core.ClampMenuShift(saved.x), Core.ClampMenuShift(saved.y)
end

function Core.MenuEntryId(entry) return entry.keys[1] end

Core.SPHERE_CLICKS = {
    { key = "left", prefix = "", button = "1", text = "CLICK_LEFT" },
    { key = "middle", prefix = "", button = "3", text = "CLICK_MIDDLE" },
    { key = "ctrlLeft", prefix = "ctrl-", button = "1", text = "CLICK_CTRL" },
    { key = "shiftLeft", prefix = "shift-", button = "1", text = "CLICK_SHIFT" },
}

function Core.SphereClickEntry(value)
    for _, entry in ipairs(Core.UTILITY_MENU) do
        if Core.MenuEntryId(entry) == value then return entry end
    end
    return nil
end

function Core.SphereClick(key, value)
    if value == "none" or value == "bags" or Core.SphereClickEntry(value) then return value end
    return Core.DEFAULTS.sphere.clicks[key]
end

function Core.OrderMenu(list, saved)
    local byId, used, ordered = {}, {}, {}
    for _, entry in ipairs(list) do byId[Core.MenuEntryId(entry)] = entry end
    if type(saved) == "table" then
        for _, id in ipairs(saved) do
            if byId[id] and not used[id] then
                used[id] = true
                ordered[#ordered + 1] = byId[id]
            end
        end
    end
    for _, entry in ipairs(list) do
        local id = Core.MenuEntryId(entry)
        if not used[id] then
            used[id] = true
            ordered[#ordered + 1] = entry
        end
    end
    return ordered
end

function Core.MenuEntryOff(saved, entry)
    return type(saved) == "table" and saved[Core.MenuEntryId(entry)] == true
end

function Core.OrderSlots(saved)
    local entries = {}
    for i, slot in ipairs(Core.BUTTON_SLOTS) do entries[i] = { keys = { slot } } end
    local ordered = {}
    for i, entry in ipairs(Core.OrderMenu(entries, saved)) do ordered[i] = entry.keys[1] end
    return ordered
end

function Core.MoveSlot(saved, from, to)
    local entries = {}
    for i, slot in ipairs(Core.BUTTON_SLOTS) do entries[i] = { keys = { slot } } end
    return Core.MoveInOrder(entries, saved, from, to)
end

function Core.MoveInOrder(list, saved, from, to)
    local ids = {}
    for i, entry in ipairs(Core.OrderMenu(list, saved)) do ids[i] = Core.MenuEntryId(entry) end
    if not ids[from] or not ids[to] or from == to then return ids end
    local id = table.remove(ids, from)
    table.insert(ids, to, id)
    return ids
end

function Core.DragSlot(down, rowHeight, count)
    if not isNumber(down) or not isNumber(rowHeight) or rowHeight <= 0 or not isNumber(count) or count < 1 then return 1 end
    return math.max(1, math.min(math.floor(count), math.floor(down / rowHeight) + 1))
end

function Core.DragPlace(index, from, to)
    if index == from then return to end
    if from < to and index > from and index <= to then return index - 1 end
    if from > to and index >= to and index < from then return index + 1 end
    return index
end

function Core.DragSource(place, from, to)
    if place == to then return from end
    if from < to and place >= from and place < to then return place + 1 end
    if from > to and place > to and place <= from then return place - 1 end
    return place
end

Core.DRAG_EASE = 22

Core.DRAG_LABEL_SIZE = 12

function Core.EaseToward(current, goal, dt, speed)
    if not isNumber(current) or not isNumber(goal) then return goal end
    local gap = goal - current
    if math.abs(gap) < 0.5 then return goal end
    local rate = Core.DRAG_EASE * (isNumber(speed) and speed > 0 and speed or 1)
    return current + gap * (1 - math.exp(-rate * math.max(0, isNumber(dt) and dt or 0)))
end

Core.SNAP_DISTANCE = 12

local function Nearest(candidates, distance)
    local best, line = nil, nil
    for _, each in ipairs(candidates) do
        if math.abs(each.move) <= distance and (best == nil or math.abs(each.move) < math.abs(best)) then
            best, line = each.move, each.line
        end
    end
    return best or 0, line
end

function Core.SnapOffset(box, others, screen, distance)
    distance = distance or Core.SNAP_DISTANCE
    local cx, cy = (box.left + box.right) / 2, (box.bottom + box.top) / 2
    local xs, ys = {}, {}
    if screen then
        xs[1] = { move = screen.width / 2 - cx, line = screen.width / 2 }
        ys[1] = { move = screen.height / 2 - cy, line = screen.height / 2 }
    end
    for _, other in ipairs(others or {}) do
        local ocx, ocy = (other.left + other.right) / 2, (other.bottom + other.top) / 2
        xs[#xs + 1] = { move = ocx - cx, line = ocx }
        xs[#xs + 1] = { move = other.left - box.left, line = other.left }
        xs[#xs + 1] = { move = other.right - box.right, line = other.right }
        xs[#xs + 1] = { move = other.right - box.left, line = other.right }
        xs[#xs + 1] = { move = other.left - box.right, line = other.left }
        ys[#ys + 1] = { move = ocy - cy, line = ocy }
        ys[#ys + 1] = { move = other.top - box.top, line = other.top }
        ys[#ys + 1] = { move = other.bottom - box.bottom, line = other.bottom }
        ys[#ys + 1] = { move = other.top - box.bottom, line = other.top }
        ys[#ys + 1] = { move = other.bottom - box.top, line = other.bottom }
    end
    local dx, lineX = Nearest(xs, distance)
    local dy, lineY = Nearest(ys, distance)
    return dx, dy, { x = lineX, y = lineY }
end

function Core.TempEnchant(enchants)
    if type(enchants) ~= "table" then return false, nil end
    for _, enchant in pairs(enchants) do
        if type(enchant) == "table" and enchant.hasEnchant == true and enchant.enchantType ~= 1 then
            local left = isNumber(enchant.timeLeft) and enchant.timeLeft > 0 and enchant.timeLeft / 1000 or nil
            return true, left, isNumber(enchant.enchantID) and enchant.enchantID > 0 and enchant.enchantID or nil
        end
    end
    return false, nil, nil
end

Core.ENCHANT_TEMPORARY, Core.ENCHANT_IMBUE = 2, 3

function Core.WeaponEnchants(enchants)
    local imbue, temp
    if type(enchants) == "table" then
        for _, enchant in pairs(enchants) do
            if type(enchant) == "table" and enchant.hasEnchant == true then
                local found = {
                    left = isNumber(enchant.timeLeft) and enchant.timeLeft > 0 and enchant.timeLeft / 1000 or nil,
                    id = isNumber(enchant.enchantID) and enchant.enchantID > 0 and enchant.enchantID or nil }
                if enchant.enchantType == Core.ENCHANT_IMBUE then imbue = imbue or found
                elseif enchant.enchantType == Core.ENCHANT_TEMPORARY then temp = temp or found end
            end
        end
    end
    return imbue, temp
end

function Core.EnchantOwner(id, learned)
    if type(id) ~= "number" or type(learned) ~= "table" or next(learned) == nil then return nil end
    if learned[id] then return learned[id] end
    return "other"
end

Core.ENCHANT_LENGTH = 7200

function Core.EnchantSpan(left, now)
    local length = math.max(Core.ENCHANT_LENGTH, left)
    return now - (length - left), length, now + left
end

Core.TIME_UNITS = { min = "m", hour = "h", day = "d" }

Core.AGO_LIMIT = 7200

function Core.AgoText(seconds)
    if not isNumber(seconds) or seconds > Core.AGO_LIMIT then return nil end
    local units = Core.TIME_UNITS
    local minutes = math.max(0, math.floor(seconds / 60))
    if minutes >= 60 then return math.floor(minutes / 60) .. units.hour .. (minutes % 60) .. units.min end
    return minutes .. units.min
end

function Core.CooldownText(remaining)
    if not isNumber(remaining) or remaining <= 0 then return "" end
    local units = Core.TIME_UNITS
    if remaining >= 3600 then return math.floor(remaining / 3600 + 0.5) .. units.hour end
    if remaining >= 60 then return math.floor(remaining / 60) .. units.min end
    return tostring(math.ceil(remaining))
end

function Core.AuraText(remaining)
    if not isNumber(remaining) or remaining <= 0 then return "" end
    local units = Core.TIME_UNITS
    if remaining >= 86400 * 1.5 then return math.ceil(remaining / 86400) .. units.day end
    if remaining >= 3600 * 1.5 then return math.ceil(remaining / 3600) .. units.hour end
    if remaining >= 60 * 1.5 then return math.ceil(remaining / 60) .. units.min end
    return tostring(math.floor(remaining))
end

Core.AURA_TEXT_RULES = {
    { threshold = 0, step = 1, rounding = "Down", format = "%d" },
    { threshold = 90, format = "%dm", components = { { div = 60, step = 1, rounding = "Up" } } },
    { threshold = 5400, format = "%dh", components = { { div = 3600, step = 1, rounding = "Up" } } },
    { threshold = 129600, format = "%dd", components = { { div = 86400, step = 1, rounding = "Up" } } },
}

Core.BAR_TENTHS_BELOW = 2

function Core.WithTenths(rules)
    local first = {}
    for name, value in pairs(rules[1]) do first[name] = value end
    first.threshold = Core.BAR_TENTHS_BELOW
    local made = { { threshold = 0, step = 0.1, rounding = "Down", format = "%.1f" }, first }
    for i = 2, #rules do made[#made + 1] = rules[i] end
    return made
end

Core.AURA_BAR_TEXT_RULES = Core.WithTenths(Core.AURA_TEXT_RULES)

Core.COOLDOWN_TEXT_RULES = {
    { threshold = 0, step = 1, rounding = "Up", format = "%d" },
    { threshold = 60, format = "%dm", components = { { div = 60, step = 1, rounding = "Down" } } },
    { threshold = 3600, format = "%dh", components = { { div = 3600, step = 1, rounding = "Nearest" } } },
}

local UNIT_RULES = {
    { Core.AURA_TEXT_RULES[2], "min" }, { Core.AURA_TEXT_RULES[3], "hour" }, { Core.AURA_TEXT_RULES[4], "day" },
    { Core.COOLDOWN_TEXT_RULES[2], "min" }, { Core.COOLDOWN_TEXT_RULES[3], "hour" },
}
local ENGLISH_UNITS = { min = "m", hour = "h", day = "d" }

function Core.SetTimeUnits(min, hour, day)
    local function Unit(key, value)
        Core.TIME_UNITS[key] = type(value) == "string" and value ~= "" and value or ENGLISH_UNITS[key]
    end
    Unit("min", min)
    Unit("hour", hour)
    Unit("day", day)
    for _, entry in ipairs(UNIT_RULES) do
        entry[1].format = "%d" .. Core.TIME_UNITS[entry[2]]:gsub("%%", "%%%%")
    end
end

Core.COOLDOWN_RED_WINDOW = 120
Core.COOLDOWN_FLASH_LEAD = 30

function Core.CooldownTextPoints(total)
    if not isNumber(total) or total <= 0 then total = Core.COOLDOWN_RED_WINDOW end
    local window = math.min(total, Core.COOLDOWN_RED_WINDOW)
    local half = Core.FLASH_SECONDS / 2
    local steps = math.floor(math.min(Core.COOLDOWN_FLASH_LEAD, window) / half)
    local function point(x, opacity)
        local fade = math.min(1, x / window)
        return { x, 1, fade, fade, opacity }
    end
    local points = {}
    for step = 0, steps do points[#points + 1] = point(step * half, step % 2 == 0 and 1 or Core.FLASH_LOW) end
    if points[#points][1] < window then points[#points + 1] = point(window, 1) end
    points[#points + 1] = { Core.FLASH_FAR_SECONDS, 1, 1, 1, 1 }
    return points
end

function Core.CooldownLeft(start, duration, now)
    if not (isNumber(start) and isNumber(duration) and isNumber(now)) then return 0 end
    if start <= 0 or duration <= 2 then return 0 end
    return math.max(0, start + duration - now)
end

Core.AUTO_HIDE = { delay = 2, fadeOut = 0.25, fadeIn = 0.1 }
Core.AUTO_HIDE_DELAY_MIN, Core.AUTO_HIDE_DELAY_MAX, Core.AUTO_HIDE_DELAY_STEP = 0, 5, 1

function Core.ClampAutoHideDelay(value)
    return Clamp(value, Core.AUTO_HIDE_DELAY_MIN, Core.AUTO_HIDE_DELAY_MAX, Core.AUTO_HIDE_DELAY_STEP,
        Core.DEFAULTS.sphere.autoHide.delay)
end

Core.FADED_ALPHA_MIN, Core.FADED_ALPHA_MAX, Core.FADED_ALPHA_STEP = 0, 0.9, 0.01
Core.FADED_ALPHA_MIN_FREE = 0.1

function Core.FadedAlphaMin(free)
    return free and Core.FADED_ALPHA_MIN_FREE or Core.FADED_ALPHA_MIN
end

function Core.ClampFadedAlpha(value, free)
    local low = Core.FadedAlphaMin(free)
    return Clamp(value, low, Core.FADED_ALPHA_MAX, Core.FADED_ALPHA_STEP,
        math.max(low, Core.DEFAULTS.sphere.autoHide.fadedAlpha))
end

function Core.AutoHideHeld(state)
    local over, fades
    if state.free then over = state.over else over = state.ringOver end
    if state.combat then fades = state.hideInCombat else fades = state.hideOutOfCombat end
    if not fades and state.syncButtons == true and Core.ClampSphereFadedAlpha(state.sphereFadedAlpha) < 1 then
        fades = true
    end
    return (not fades or state.demo or state.placing or state.settings or state.menu or state.sphereOver or over)
        and true or false
end

function Core.AutoHideFloor(state)
    local ownFades
    if state.combat then ownFades = state.hideInCombat else ownFades = state.hideOutOfCombat end
    local floor = ownFades and Core.ClampFadedAlpha(state.fadedAlpha, state.free) or 1
    if state.syncButtons == true then
        floor = math.min(floor, Core.ClampSphereFadedAlpha(state.sphereFadedAlpha))
    end
    return floor
end

function Core.AutoHideTarget(state)
    local delay = Core.ClampAutoHideDelay(state.delay)
    if Core.AutoHideHeld(state) or (state.idle or 0) < delay then return 1 end
    return Core.AutoHideFloor(state)
end

function Core.AutoHideStep(alpha, target, floor, dt, speed)
    if not speed or alpha == target then return target end
    local rising = target > alpha
    local span = 1 - floor
    if span <= 0 then span = 1 end
    local step = span * speed * math.max(0, dt) / (rising and Core.AUTO_HIDE.fadeIn or Core.AUTO_HIDE.fadeOut)
    if rising then return math.min(target, alpha + step) end
    return math.max(target, alpha - step)
end

Core.SPHERE_FADED_ALPHA_MIN, Core.SPHERE_FADED_ALPHA_MAX, Core.SPHERE_FADED_ALPHA_STEP = 0, 1, 0.01

function Core.ClampSphereFadedAlpha(value)
    return Clamp(value, Core.SPHERE_FADED_ALPHA_MIN, Core.SPHERE_FADED_ALPHA_MAX, Core.SPHERE_FADED_ALPHA_STEP,
        Core.DEFAULTS.sphere.autoHideSphere.fadedAlpha)
end

function Core.SphereAutoHideHeld(state)
    local fadedAlpha = Core.ClampSphereFadedAlpha(state.fadedAlpha)
    local over = state.sphereOver or (not state.free and state.ringOver)
    return (fadedAlpha >= 1 or state.demo or state.placing or state.settings or state.menu or over)
        and true or false
end

function Core.SphereAutoHideTarget(state)
    local delay = Core.ClampAutoHideDelay(state.delay)
    if Core.SphereAutoHideHeld(state) or (state.idle or 0) < delay then return 1 end
    return Core.ClampSphereFadedAlpha(state.fadedAlpha)
end

Core.FRAME_LIST = {
    { key = "sphere", paths = {}, label = "SETTINGS_TAB_SPHERE", popouts = { "sphere" }, locked = true },
    { key = "alertBar", paths = { "procBar.on" }, label = "SET_PROC_BAR", popouts = { "alertBar" } },
    { key = "reminderBar", paths = { "reminderBar.on" }, label = "SET_REMINDER_BAR", popouts = { "reminderBar" } },
    { key = "barHighlight", paths = { "alerts.glows.on" }, label = "SET_ACTION_BAR_GLOWS" },
    { key = "multi", paths = { "timers.multiOn" }, label = "SET_DEBUFF_TRACKER", popouts = { "multi" } },
    { key = "control", paths = { "timers.controlOn" }, label = "SET_CONTROL_TIMERS", popouts = { "multi" } },
    { key = "targetReminder", paths = { "timers.targetReminder.on" }, label = "SET_MISSING_TARGET", popouts = { "targetReminder" } },
    { key = "plateReminder", paths = { "timers.plateReminder.on" }, label = "SET_MISSING_PLATE", popouts = { "plateReminder" } },
    { key = "focus", paths = { "timers.focusOn" }, label = "SET_FOCUS_ON", popouts = { "focus" } },

}

Core.LAYOUT_PRESET_ORDER = { "minimal", "lite", "full" }
Core.LAYOUT_PRESETS = {
    full = {
        label = "UNLOCK_PRESET_FULL",
        frames = { alertBar = true, reminderBar = true, multi = true, control = true, focus = true, targetReminder = true, plateReminder = true, barHighlight = true },
        extra = { { path = "timers.barHighlight.on", value = true } },
    },
    lite = {
        label = "UNLOCK_PRESET_LITE",
        frames = { alertBar = true, reminderBar = true, multi = false, control = false, focus = false, targetReminder = false, plateReminder = false, barHighlight = true },
        extra = { { path = "timers.barHighlight.on", value = true } },
    },
    minimal = {
        label = "UNLOCK_PRESET_MINIMAL",
        frames = { alertBar = false, reminderBar = false, multi = false, control = false, focus = false, targetReminder = false, plateReminder = false, barHighlight = false },
        extra = {
            { path = "sphere.autoHide.hideInCombat", value = true },
            { path = "sphere.autoHide.hideOutOfCombat", value = true },
            { path = "sphere.autoHide.fadedAlpha", value = 0 },
        },
    },
}

local function ReadPath(saved, path)
    if type(saved) ~= "table" then return nil end
    local cur = saved
    for _, key in ipairs(Core.SplitPath(path)) do
        if type(cur) ~= "table" then return nil end
        cur = cur[key]
    end
    return cur
end

local function PathOn(saved, path)
    local value = ReadPath(saved, path)
    if value == nil then return ReadPath(Core.DEFAULTS, path) == true end
    return value == true
end

function Core.FrameOn(saved, entry)
    if type(entry) ~= "table" then return false end
    if entry.locked then return true end
    if type(entry.paths) ~= "table" then return false end
    for _, path in ipairs(entry.paths) do
        if PathOn(saved, path) then return true end
    end
    return false
end

function Core.ActiveLayoutPreset(saved)
    for _, presetKey in ipairs(Core.LAYOUT_PRESET_ORDER) do
        local preset = Core.LAYOUT_PRESETS[presetKey]
        local matches = true
        for _, entry in ipairs(Core.FRAME_LIST) do
            if not entry.locked then
                local want = preset.frames[entry.key] == true
                for _, path in ipairs(entry.paths) do
                    if PathOn(saved, path) ~= want then
                        matches = false
                        break
                    end
                end
                if not matches then break end
            end
        end
        if matches then return presetKey end
    end
    return nil
end

function Core.PresetChanges(presetKey)
    local preset = Core.LAYOUT_PRESETS[presetKey]
    if not preset then return nil end
    local changes = {}
    for _, entry in ipairs(Core.FRAME_LIST) do
        if not entry.locked then
            local value = preset.frames[entry.key] == true
            for _, path in ipairs(entry.paths) do
                changes[#changes + 1] = { path = path, value = value }
            end
        end
    end
    for _, change in ipairs(preset.extra or {}) do
        changes[#changes + 1] = { path = change.path, value = change.value }
    end
    return changes
end

function Core.PopoutPlace(edges, width, height, screenWidth, screenHeight, gap)
    local rightRoom, leftRoom = screenWidth - edges.right - gap, edges.left - gap
    local right = rightRoom >= width or (leftRoom < width and rightRoom >= leftRoom)
    local left = right and edges.right + gap or edges.left - gap - width
    left = math.max(0, math.min(screenWidth - width, left))
    local top = math.max(height, math.min(screenHeight, edges.top))
    return left, top
end

Core.FRAME_TAB = {
    sphere = "sphere",
    alertBar = "alerts",
    reminderBar = "reminders",
    multi = "debuffs",
    control = "controls",
    targetReminder = "debuffs",
    plateReminder = "debuffs",
    focus = "controls",
}

local function RectOverlap(a, b)
    local w = math.min(a.right, b.right) - math.max(a.left, b.left)
    local h = math.min(a.top, b.top) - math.max(a.bottom, b.bottom)
    if w <= 0 or h <= 0 then return 0 end
    return w * h
end

local function TotalOverlap(rect, list)
    local area = 0
    for _, other in ipairs(list) do area = area + RectOverlap(rect, other) end
    return area
end

function Core.AsidePlace(window, avoid, screen, gap)
    if type(window) ~= "table" or type(avoid) ~= "table" or #avoid == 0 or type(screen) ~= "table" then
        return window and window.left, window and window.top, false
    end
    gap = gap or 12
    local covLeft, covRight, covBottom, covTop
    for _, rect in ipairs(avoid) do
        if RectOverlap(window, rect) > 0 then
            covLeft = covLeft and math.min(covLeft, rect.left) or rect.left
            covRight = covRight and math.max(covRight, rect.right) or rect.right
            covBottom = covBottom and math.min(covBottom, rect.bottom) or rect.bottom
            covTop = covTop and math.max(covTop, rect.top) or rect.top
        end
    end
    if not covLeft then return window.left, window.top, false end
    local w = window.right - window.left
    local h = window.top - window.bottom
    local maxLeft = math.max(0, screen.width - w)
    local minTop = math.min(screen.height, h)
    local function Candidate(rawLeft, rawTop)
        local left = math.max(0, math.min(maxLeft, rawLeft))
        local top = math.max(minTop, math.min(screen.height, rawTop))
        local rect = { left = left, right = left + w, bottom = top - h, top = top }
        local dist = math.abs(left - window.left) + math.abs(top - window.top)
        return { left = left, top = top, overlap = TotalOverlap(rect, avoid), dist = dist }
    end
    local function Sides(l, r, b, t)
        return {
            Candidate(r + gap, window.top),
            Candidate(l - gap - w, window.top),
            Candidate(window.left, t + gap + h),
            Candidate(window.left, b - gap),
        }
    end
    local best
    local function Consider(candidates)
        for _, cand in ipairs(candidates) do
            if not best then
                best = cand
            elseif (cand.overlap == 0) ~= (best.overlap == 0) then
                if cand.overlap == 0 then best = cand end
            elseif cand.overlap == 0 then
                if cand.dist < best.dist then best = cand end
            else
                if cand.overlap < best.overlap - 1e-6
                    or (math.abs(cand.overlap - best.overlap) <= 1e-6 and cand.dist < best.dist) then
                    best = cand
                end
            end
        end
    end
    Consider(Sides(covLeft, covRight, covBottom, covTop))
    if best.overlap > 0 then
        local allLeft, allRight, allBottom, allTop = avoid[1].left, avoid[1].right, avoid[1].bottom, avoid[1].top
        for i = 2, #avoid do
            allLeft = math.min(allLeft, avoid[i].left)
            allRight = math.max(allRight, avoid[i].right)
            allBottom = math.min(allBottom, avoid[i].bottom)
            allTop = math.max(allTop, avoid[i].top)
        end
        Consider(Sides(allLeft, allRight, allBottom, allTop))
    end
    return best.left, best.top, true
end

local PLATE_STYLE = { modern = 0, block = 2, healthFocus = 3, castFocus = 4, classic = 6 }
local PLATE_SCALES = { { 0.75, 0.8 }, { 1, 1 }, { 1.25, 1.25 }, { 1.4, 1.4 }, { 1.6, 1.6 } }
Core.PLATE_FALLBACK_WIDTH, Core.PLATE_FALLBACK_HEIGHT = 190, 45

function Core.SamplePlate(style, size)
    style = style or PLATE_STYLE.modern
    local classic = style == PLATE_STYLE.classic
    local scale = PLATE_SCALES[size] or PLATE_SCALES[2]
    local across, up = scale[1], scale[2]
    if classic then across = up end
    local cast
    if classic then
        cast = 10
    elseif style == PLATE_STYLE.castFocus or style == PLATE_STYLE.block then
        cast = 16
    else
        cast = 6
    end
    if not (classic or style == PLATE_STYLE.block or style == PLATE_STYLE.castFocus) then cast = cast + 10 end
    local health
    if classic then
        health = 10
    elseif style == PLATE_STYLE.modern or style == PLATE_STYLE.block or style == PLATE_STYLE.healthFocus then
        health = 20
    else
        health = 13
    end
    return {
        barLeft = (12 + (classic and 3.5 or 0)) * across,
        barRight = (12 + (classic and 20.75 or 0)) * across,
        barBottom = (cast + (classic and 4 or 2)) * up,
        barHeight = health * up,
        nameInside = style == PLATE_STYLE.modern or style == PLATE_STYLE.block,
        nameGap = (classic and 4 or 2) * up,
        fontHeight = (classic and 10 or 14) * up,
    }
end
