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

-- line up frame when drag, hold shift to snap
local _, ns = ...
local Core, Text = ns.Core, ns.Text

local Align = {}
ns.Align = Align

local GUIDE_ALPHA = 0.35
local GUIDE_ALPHA_SHIFT = 0.8
local GUIDE_WIDTH = 2

local targets = {}
local drag
local drags = 0
local guides

function Align.Add(frame)
    targets[#targets + 1] = frame
end

local function Edges(frame)
    local left, right, bottom, top = frame:GetLeft(), frame:GetRight(), frame:GetBottom(), frame:GetTop()
    if not (Core.IsNumber(left) and Core.IsNumber(right) and Core.IsNumber(bottom) and Core.IsNumber(top)) then
        return nil
    end
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return { left = left * scale, right = right * scale, bottom = bottom * scale, top = top * scale }
end

Align.Edges = Edges

local function Others(box, frames)
    local list = {}
    for _, frame in ipairs(frames or targets) do
        if frame ~= box and frame:IsVisible() then
            local edges = Edges(frame)
            if edges then list[#list + 1] = edges end
        end
    end
    return list
end

local function Screen()
    return { width = UIParent:GetWidth(), height = UIParent:GetHeight() }
end

local function Measure()
    local edges = Edges(drag.box)
    if not edges then return 0, 0, {} end
    return Core.SnapOffset(edges, drag.others, drag.screen and Screen() or nil)
end

local function CreateGuides()
    guides = CreateFrame("Frame", nil, UIParent)
    guides:SetAllPoints(UIParent)
    guides:SetFrameStrata("TOOLTIP")
    guides.vertical = guides:CreateTexture(nil, "OVERLAY")
    guides.vertical:SetColorTexture(0.75, 0.35, 1, 1)
    guides.vertical:SetSize(GUIDE_WIDTH, GUIDE_WIDTH)
    guides.horizontal = guides:CreateTexture(nil, "OVERLAY")
    guides.horizontal:SetColorTexture(0.75, 0.35, 1, 1)
    guides.horizontal:SetSize(GUIDE_WIDTH, GUIDE_WIDTH)
    guides.hint = guides:CreateFontString(nil, "OVERLAY", ns.Media.Font("GameFontNormalSmall", Core.DRAG_LABEL_SIZE, true))
    guides:Hide()
    guides:SetScript("OnUpdate", function() Align.Update() end)
end

function Align.Update()
    if not drag then return end
    local _, _, lines = Measure()
    local shift = IsShiftKeyDown() == true
    local alpha = shift and GUIDE_ALPHA_SHIFT or GUIDE_ALPHA
    local vertical, horizontal = guides.vertical, guides.horizontal
    vertical:SetShown(lines.x ~= nil)
    if lines.x then
        vertical:ClearAllPoints()
        vertical:SetPoint("TOP", UIParent, "TOPLEFT", lines.x, 0)
        vertical:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", lines.x, 0)
        vertical:SetAlpha(alpha)
    end
    horizontal:SetShown(lines.y ~= nil)
    if lines.y then
        horizontal:ClearAllPoints()
        horizontal:SetPoint("LEFT", UIParent, "BOTTOMLEFT", 0, lines.y)
        horizontal:SetPoint("RIGHT", UIParent, "BOTTOMRIGHT", 0, lines.y)
        horizontal:SetAlpha(alpha)
    end
    local near = lines.x ~= nil or lines.y ~= nil
    guides.hint:SetShown(near and not shift)
end

-- start show guide line for this drag
function Align.Start(moving, box, within)
    if not guides then CreateGuides() end
    drags = drags + 1
    box = box or moving
    drag = { moving = moving, box = box, others = Others(box, within), screen = within == nil }
    guides.hint:ClearAllPoints()
    guides.hint:SetPoint("TOP", box, "BOTTOM", 0, -4)
    guides.hint:SetText(Text.SNAP_HINT)
    guides.hint:Hide()
    guides.vertical:Hide()
    guides.horizontal:Hide()
    guides:Show()
end

-- stop drag, move frame on the line if shift hold
function Align.Finish()
    if not drag then return false, 0, 0 end
    local current = drag
    guides:Hide()
    local dx, dy = 0, 0
    if IsShiftKeyDown() then dx, dy = Measure() end
    drag = nil
    if dx == 0 and dy == 0 then return false, 0, 0 end
    local moving = current.moving
    local point, relativeTo, relativePoint, x, y = moving:GetPoint(1)
    if not point or not Core.IsNumber(x) or not Core.IsNumber(y) then return false, dx, dy end
    local scale = UIParent:GetEffectiveScale() / moving:GetEffectiveScale()
    moving:ClearAllPoints()
    moving:SetPoint(point, relativeTo or UIParent, relativePoint, x + dx * scale, y + dy * scale)
    return true, dx, dy
end

local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local RANK = {}
for i, name in ipairs(STRATA) do RANK[name] = i end
Align.LIFT = 2
local roots = {}
local own = {}
local lifted, pending = false, false

local function Walk(frame, fn, parent)
    fn(frame, parent)
    if frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do Walk(child, fn, frame) end
    end
end

local function Raised(strata)
    return STRATA[math.min(#STRATA, (RANK[strata] or RANK.MEDIUM) + Align.LIFT)]
end

local function ApplyLift()
    if ns.Game.InCombat() then
        pending = true
        return
    end
    pending = false
    local want = ns.placing == true
    if want then
        local found = {}
        for _, root in ipairs(roots) do
            Walk(root, function(frame)
                if own[frame] == nil then
                    own[frame] = frame:GetFrameStrata()
                    found[#found + 1] = frame
                end
            end)
        end
        for _, frame in ipairs(found) do frame:SetFrameStrata(Raised(own[frame])) end
    elseif lifted then
        for _, root in ipairs(roots) do
            Walk(root, function(frame, parent)
                if own[frame] then
                    frame:SetFrameStrata(own[frame])
                    own[frame] = nil
                elseif parent then
                    frame:SetFrameStrata(parent:GetFrameStrata())
                end
            end)
        end
    end
    lifted = want
end

-- unlocked frame draw on top of other ui
function Align.Lift(frame)
    roots[#roots + 1] = frame
    if lifted then ApplyLift() end
end

local cues = {}

local function HideCue(surface)
    if cues[surface] then cues[surface]:Hide() end
end

Align.HideCue = HideCue

local function CreatePurpleOverlay(parent, shape)
    local glow = parent:CreateTexture(nil, "OVERLAY")
    glow:SetAllPoints()
    glow:SetColorTexture(0.6, 0.25, 0.75, 0.4)
    glow:SetBlendMode("ADD")
    if shape == "round" then
        local mask = parent:CreateMaskTexture()
        mask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(glow)
        glow:AddMaskTexture(mask)
    end
    return glow
end

local function NewCue(surface, cover, shape)
    local cue = CreateFrame("Frame", nil, surface)
    cue:SetAllPoints(cover)
    cue:SetFrameLevel(surface:GetFrameLevel() + 20)
    cue.glow = CreatePurpleOverlay(cue, shape)
    cue.label = cue:CreateFontString(nil, "OVERLAY", ns.Media.Font("GameFontNormalSmall", Core.DRAG_LABEL_SIZE, true))
    cue.label:SetPoint("CENTER", cue, "CENTER", 0, 0)
    cue.label:SetTextColor(1, 1, 1)
    cue:Hide()
    return cue
end

local HALF_EDIT_FLASH = 0.2

function Align.NewEditFlash(parent)
    local flash = CreateFrame("Frame", nil, parent)
    flash:SetAllPoints(parent)
    flash:SetFrameLevel(parent:GetFrameLevel() + 10)
    flash.glow = CreatePurpleOverlay(flash, "round")
    flash:SetAlpha(0)
    flash:Hide()
    if type(flash.CreateAnimationGroup) == "function" then
        local group = ns.PopUpAnimation(flash:CreateAnimationGroup())
        local fadeIn = group:CreateAnimation("Alpha")
        if fadeIn.SetOrder then fadeIn:SetOrder(1) end
        fadeIn:SetFromAlpha(0)
        fadeIn:SetToAlpha(1)
        fadeIn:SetDuration(HALF_EDIT_FLASH)
        fadeIn:SetSmoothing("OUT")
        local fadeOut = group:CreateAnimation("Alpha")
        if fadeOut.SetOrder then fadeOut:SetOrder(2) end
        fadeOut:SetFromAlpha(1)
        fadeOut:SetToAlpha(0)
        fadeOut:SetDuration(HALF_EDIT_FLASH)
        fadeOut:SetSmoothing("IN")
        group:SetScript("OnFinished", function()
            flash:SetAlpha(0)
            flash:Hide()
        end)
        flash.group = group
    end
    return flash
end

function Align.PlayEditFlash(flash)
    if not flash then return end
    if flash.group and flash.group:IsPlaying() then return end
    if flash.instantTimer then return end
    if ns.AnimationsOn and not ns.AnimationsOn() then
        flash:SetAlpha(1)
        flash:Show()
        flash.instantTimer = true
        local function Done()
            flash.instantTimer = nil
            flash:SetAlpha(0)
            flash:Hide()
        end
        if C_Timer and C_Timer.After then C_Timer.After(HALF_EDIT_FLASH, Done) else Done() end
        return
    end
    flash:SetAlpha(1)
    flash:Show()
    if flash.group then flash.group:Play() end
end

local LOOP_HIGHLIGHT_HALF = 0.6

function Align.NewLoopHighlight(parent, shape)
    local hl = CreateFrame("Frame", nil, parent)
    hl:SetAllPoints(parent)
    hl:SetFrameLevel(parent:GetFrameLevel() + 10)
    hl.glow = CreatePurpleOverlay(hl, shape)
    hl:SetAlpha(0)
    hl:Hide()
    if type(hl.CreateAnimationGroup) == "function" then
        local group = hl:CreateAnimationGroup()
        group:SetLooping("BOUNCE")
        local pulse = group:CreateAnimation("Alpha")
        pulse:SetFromAlpha(0.15)
        pulse:SetToAlpha(1)
        pulse:SetDuration(LOOP_HIGHLIGHT_HALF)
        pulse:SetSmoothing("IN_OUT")
        hl.group = group
    end
    return hl
end

function Align.SetLoopHighlight(hl, on)
    if not hl then return end
    if on then
        hl:Show()
        if ns.AnimationsOn and not ns.AnimationsOn() then
            if hl.group then hl.group:Stop() end
            hl:SetAlpha(0.75)
        else
            hl:SetAlpha(1)
            if hl.group and not hl.group:IsPlaying() then hl.group:Play() end
        end
    else
        if hl.group then hl.group:Stop() end
        hl:SetAlpha(0)
        hl:Hide()
    end
end

-- hover make it bright, click open popout
function Align.Clickable(surface, key, anchor, shape, cover)
    local cue = NewCue(surface, cover or surface, shape)
    cues[surface] = cue
    local pressed
    surface:HookScript("OnEnter", function()
        if not ns.placing then return end
        cue.label:SetText(Text.CLICK_TO_EDIT)
        cue:Show()
    end)
    surface:HookScript("OnLeave", function() cue:Hide() end)
    surface:HookScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then pressed = drags end
    end)
    surface:HookScript("OnDragStart", function() pressed = nil end)
    surface:HookScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" then return end
        local was = pressed
        pressed = nil
        if was == drags and ns.placing and ns.FramePopout and ns.FramePopout.Open(key, anchor) then
            ns.Used("use.popout", true)
        end
    end)
    return cue
end

table.insert(ns.onPlacing, ApplyLift)
table.insert(ns.onPlacing, function(on)
    if on then return end
    for _, cue in pairs(cues) do cue:Hide() end
end)

local combatEnd = CreateFrame("Frame")
combatEnd:RegisterEvent("PLAYER_REGEN_ENABLED")
combatEnd:SetScript("OnEvent", function() if pending then ApplyLift() end end)

function Align.Cue(surface) return cues[surface] end
function Align.Dragging() return drag end
function Align.Guides() return guides end
