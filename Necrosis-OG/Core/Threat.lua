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

-- threat ring math
local _, ns = ...
local Core = ns.Core
local isNumber = Core.IsNumber

Core.THREAT_FRAME = 80
Core.THREAT_SWEEP = 350
Core.THREAT_ALPHA_MIN = 0.8

function Core.ThreatPercent(scaledPercentage)
    if not isNumber(scaledPercentage) then return 0 end
    return math.max(0, math.min(100, scaledPercentage))
end

Core.THREAT_COLOUR_POINTS = { { 0, 0, 1, 0 }, { 0.5, 1, 1, 0 }, { 0.8, 1, 0, 0 }, { 1, 1, 0, 0 } }

function Core.ThreatColor(percent)
    return Core.ColourAt(Core.THREAT_COLOUR_POINTS, Core.ThreatPercent(percent) / 100)
end

Core.THREAT_STATE_COLOURS = { [0] = { 0, 1, 0 }, [1] = { 1, 1, 0 }, [2] = { 1, 0.6, 0 }, [3] = { 1, 0, 0 } }

function Core.ThreatStateColour(state)
    local colour = isNumber(state) and Core.THREAT_STATE_COLOURS[state] or nil
    if not colour then return nil end
    return colour[1], colour[2], colour[3]
end

function Core.ThreatAlpha(percent)
    local left = 1 - Core.ThreatPercent(percent) / 100
    return 1 - (1 - Core.THREAT_ALPHA_MIN) * left ^ 4
end

-- needle turn in radian, 0% point up and go clockwise
function Core.ThreatNeedleTurn(percent)
    return -math.rad(Core.THREAT_SWEEP * Core.ThreatPercent(percent) / 100)
end

Core.THREAT_TWITCH = {
    sway = 1.2,
    gap = { 0.35, 1.3 },
    small = { 2, 3.2 },
    big = { 4, 5.5 },
    bigChance = 0.3,
    shakes = { 7, 10 },
    fade = 0.13,
}

local function Between(range)
    return range[1] + (range[2] - range[1]) * math.random()
end

-- small shake of needle at full threat
function Core.ThreatTwitch(state, dt)
    local t = Core.THREAT_TWITCH
    state.time = (state.time or 0) + dt
    if state.time >= (state.nextAt or 0) then
        local size = Between(math.random() < t.bigChance and t.big or t.small)
        state.size = math.random() < 0.5 and -size or size
        state.shakes = Between(t.shakes)
        state.startAt = state.time
        state.nextAt = state.time + Between(t.gap)
    end
    local since = state.time - state.startAt
    local twitch = state.size * math.exp(-since / t.fade) * math.sin(2 * math.pi * state.shakes * since)
    local sway = t.sway * (0.6 * math.sin(state.time * 7.3) + 0.4 * math.sin(state.time * 12.9))
    return math.rad(twitch + sway)
end

Core.THREAT_EASE = 6
Core.THREAT_EASE_STOP = 0.2

function Core.ThreatEase(current, goal, dt, speed)
    goal = Core.ThreatPercent(goal)
    if not isNumber(current) then return goal end
    local gap = goal - current
    if math.abs(gap) < Core.THREAT_EASE_STOP then return goal end
    local rate = Core.THREAT_EASE * (isNumber(speed) and speed > 0 and speed or 1)
    local nextPercent = current + gap * (1 - math.exp(-rate * math.max(0, isNumber(dt) and dt or 0)))
    if math.abs(goal - nextPercent) < Core.THREAT_EASE_STOP then return goal end
    return nextPercent
end

Core.THREAT_FLASH_SECONDS = 0.8
Core.THREAT_FLASH_LOW = 0.85
Core.THREAT_FLASH_TINT = 0.35

local function FlashWave(elapsed)
    local part = (math.max(0, isNumber(elapsed) and elapsed or 0) / Core.THREAT_FLASH_SECONDS) % 1
    return part < 0.5 and part * 2 or (1 - part) * 2
end

function Core.ThreatFlashAlpha(elapsed)
    return 1 - (1 - Core.THREAT_FLASH_LOW) * FlashWave(elapsed)
end

function Core.ThreatFlashTint(elapsed)
    return Core.THREAT_FLASH_TINT * (1 - FlashWave(elapsed))
end

function Core.ThreatFlashColor(r, g, b, tint)
    local t = isNumber(tint) and math.max(0, math.min(1, tint)) or 0
    return r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t
end
