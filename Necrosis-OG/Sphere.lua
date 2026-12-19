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

-- the sphere, show shard count and threat ring
local _, ns = ...
local Core, Text = ns.Core, ns.Text

local Sphere = {}
ns.Sphere = Sphere

local frame, body, fill, glow, arrivalFlash, countText, ring, needle
local GLOW_ALPHA = 0.4
local lastCount = 0
local knownCount
local heldCount
local shownTexture
local flashRemaining = 0
local flashDriver
local layoutPending = false
local warnedThisFight = false

local demoShards, demoThreat

local IsSecret, InCombat = ns.Game.IsSecret, ns.Game.InCombat

local function ApplyLayout()
    local saved = ns.db.sphere
    frame:ClearAllPoints()
    frame:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
    frame:SetScale(Core.SphereFrameScale(saved.scale))
end

local function Placed()
    if ns.Buttons and ns.Buttons.Refresh then ns.Buttons.Refresh() end
end

-- apply layout now, or wait after combat
function Sphere.RequestLayout()
    if not frame then return end
    if InCombat() then
        layoutPending = true
        return false
    end
    layoutPending = false
    ApplyLayout()
    Placed()
    return true
end

local function SavePosition()
    local point, _, relativePoint, x, y = frame:GetPoint()
    local saved = ns.db.sphere
    saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
end

local previewShown = false

function Sphere.SetPreviewShown(shown)
    previewShown = shown
    countText:SetShown(ns.db.sphere.showCount == true and not shown)
end

local function ApplyShards(count, immediate)
    if not Core.FEATURES.bagShards and ns.Shards and ns.Shards.ApplyToSphere then
        local tex = ns.Shards.ApplyToSphere(body or frame, fill, glow, countText, ns.db.skin, count, immediate)
        if tex then shownTexture = tex end
        Sphere.SetPreviewShown(previewShown)
        return
    end
    shownTexture = Core.ShardTexture(ns.db.skin, count)
    fill:SetTexture(shownTexture)
    glow:SetTexture(shownTexture)
    local threshold = Core.ClampThreshold(ns.db.sphere.lowShards)
    local limit = ns.Shards and ns.Shards.Limit() or Core.ShardLimit(ns.db.buttons.shardLimit)
    local shownLimit = ns.Shards and ns.Shards.ShownLimit(limit) or nil
    local text = Core.ShardCountText(count, threshold, shownLimit)
    local ratio = 0
    if count >= threshold then
        ratio = count >= limit and 1 or (count - threshold) / (limit - threshold)
    end
    countText:SetText(text)
    countText:SetTextColor(Core.TitleColourAt(ratio))
    Sphere.SetPreviewShown(previewShown)
end

function Sphere.Flash()
    if not arrivalFlash or not shownTexture or not ns.AnimationsOn() then return end
    arrivalFlash:SetTexture(shownTexture)
    arrivalFlash:SetAlpha(0.85)
    arrivalFlash:Show()
    flashRemaining = Core.ORB_FLASH_SECONDS
    if not flashDriver then flashDriver = CreateFrame("Frame", nil, frame) end
    flashDriver:SetScript("OnUpdate", function(self, delta)
        if not ns.AnimationsOn() then
            flashRemaining = 0
            arrivalFlash:SetAlpha(0)
            arrivalFlash:Hide()
            self:SetScript("OnUpdate", nil)
            return
        end
        flashRemaining = flashRemaining - (delta or 0) * ns.AnimationSpeed()
        if flashRemaining <= 0 then
            flashRemaining = 0
            arrivalFlash:SetAlpha(0)
            arrivalFlash:Hide()
            self:SetScript("OnUpdate", nil)
            return
        end
        arrivalFlash:SetAlpha(0.85 * (flashRemaining / Core.ORB_FLASH_SECONDS))
    end)
end

function Sphere.UpdateShards(immediate)
    if not frame then return end
    if demoShards ~= nil then
        ApplyShards(demoShards, immediate)
        return
    end
    if not Core.FEATURES.bagShards and ns.Shards and ns.Shards.Count then
        local count = ns.Shards.Count()
        if count == nil then
            heldCount = nil
            ApplyShards(nil, true)
            return
        end
        ns.Shards.SetLastKnown(count)
        lastCount = count
        local prev = knownCount
        knownCount = count
        local gained = prev ~= nil and Core.OrbGain(prev, count) or 0
        if not immediate and gained > 0 and ns.Orbs then
            local targetCount, held = count, heldCount or prev
            if ns.Orbs.Launch(gained, function()
                if demoShards ~= nil then return end
                if heldCount then
                    local landed = math.max(heldCount, math.min(targetCount, knownCount))
                    heldCount = landed < knownCount and landed or nil
                    ApplyShards(landed, false)
                end
                Sphere.Flash()
            end) then
                heldCount = held
                return
            end
        end
        if count ~= prev then heldCount = nil end
        ApplyShards(heldCount, immediate)
        return
    end
    local ok, count = pcall(C_Item.GetItemCount, Core.SOUL_SHARD_ITEM)
    if not ok or IsSecret(count) or type(count) ~= "number" then count = lastCount end
    lastCount = count
    local prev = knownCount
    knownCount = count
    local gained = prev ~= nil and Core.OrbGain(prev, count) or 0
    if not immediate and gained > 0 and ns.Orbs then
        if ns.Souls and ns.Souls.ScanNow then ns.Souls.ScanNow() end
        local targetCount, held = count, heldCount or prev
        local function Land()
            if demoShards ~= nil then return end
            if heldCount then
                local landed = math.max(heldCount, math.min(targetCount, knownCount))
                heldCount = landed < knownCount and landed or nil
                ApplyShards(landed)
            end
            Sphere.Flash()
        end
        local tiers = ns.Souls and ns.Souls.ConsumeWispTiers and ns.Souls.ConsumeWispTiers(gained) or {}
        if #tiers < gained and ns.Souls and ns.Souls.ConsumeWispTiers and C_Timer and C_Timer.After
            and ns.Souls.DisplayOn and ns.Souls.DisplayOn() and ns.Orbs.Enabled and ns.Orbs.Enabled() then
            heldCount = held
            C_Timer.After(0.25, function()
                if ns.Souls.ScanNow then ns.Souls.ScanNow() end
                local late = ns.Souls.ConsumeWispTiers(gained - #tiers)
                for i = 1, #late do tiers[#tiers + 1] = late[i] end
                if not ns.Orbs.Launch(gained, Land, nil, nil, tiers) then
                    heldCount = nil
                    ApplyShards(knownCount)
                end
            end)
            return
        end
        if ns.Orbs.Launch(gained, Land, nil, nil, tiers) then
            heldCount = held
            return
        end
    end
    if count ~= prev then heldCount = nil end
    ApplyShards(heldCount or count)
end

local function ThreatSituation()
    if not UnitExists("target") then return 0, false end
    local ok, isTanking, _, scaled = pcall(UnitDetailedThreatSituation, "player", "target")
    if not ok then return 0, false end
    local percent = IsSecret(scaled) and 0 or Core.ThreatPercent(scaled)
    local aggro = not IsSecret(isTanking) and isTanking == true
    return percent, aggro
end

local shownPercent
local goalPercent
local hasAggro = false
local flashElapsed = 0

local drawnR, drawnG, drawnB, drawnA

local function DrawSegments(percent, tint, flashAlpha)
    local r, g, b = Core.ThreatColor(percent)
    if tint and tint > 0 then r, g, b = Core.ThreatFlashColor(r, g, b, Core.ThreatTintStep(tint)) end
    local alpha = Core.ThreatAlpha(percent)
    if r ~= drawnR or g ~= drawnG or b ~= drawnB or alpha ~= drawnA then
        drawnR, drawnG, drawnB, drawnA = r, g, b, alpha
        for _, segment in ipairs(ring.segments) do segment:SetVertexColor(r, g, b, alpha) end
    end
    ring.segmentFrame:SetAlpha(flashAlpha or 1)
end

local function DrawThreat(percent, tint, flashAlpha)
    shownPercent = percent
    DrawSegments(percent, tint, flashAlpha)
    local x, y, angle = Core.NeedleOffset(Core.SPHERE_SIZE, percent)
    needle:ClearAllPoints()
    needle:SetPoint("CENTER", ring, "CENTER", x, y)
    needle:SetRotation(angle)
end

-- read threat again, needle glide to new value
function Sphere.UpdateThreat(snap)
    if not ring then return end
    local combat = InCombat()
    if not ns.db.sphere.showThreat or (not combat and demoThreat == nil) then
        ring:Hide()
        shownPercent, goalPercent, hasAggro, flashElapsed = nil, nil, false, 0
        return
    end
    local aggro
    if combat then
        goalPercent, aggro = ThreatSituation()
    else
        goalPercent, aggro = demoThreat, demoThreat >= 100
    end
    if aggro ~= hasAggro then
        hasAggro = aggro
        flashElapsed = 0
        if not aggro and shownPercent ~= nil then DrawSegments(shownPercent, 0, 1) end
    end
    local tint = hasAggro and Core.ThreatFlashTint(flashElapsed) or 0
    local flashAlpha = hasAggro and Core.ThreatFlashAlpha(flashElapsed) or 1
    if goalPercent ~= shownPercent and (snap or shownPercent == nil or not ns.AnimationsOn()) then
        DrawThreat(goalPercent, tint, flashAlpha)
    end
    ring:Show()
end

local function CreateRing()
    ring = CreateFrame("Frame", nil, body)
    local size = Core.SPHERE_SIZE + Core.RING_THICKNESS * 2 + 20
    ring:SetSize(size, size)
    ring:SetPoint("CENTER", body, "CENTER", 0, 0)
    ring:SetFrameLevel(frame:GetFrameLevel() + 2)
    ring.segments = {}
    ring.segmentFrame = CreateFrame("Frame", nil, ring)
    ring.segmentFrame:SetAllPoints(ring)
    for i, place in ipairs(Core.RingSegments(Core.SPHERE_SIZE)) do
        local segment = ring.segmentFrame:CreateTexture(nil, "OVERLAY", nil, 0)
        segment:SetTexture("Interface\\Buttons\\WHITE8X8")
        segment:SetSize(Core.RING_SEGMENT_WIDTH, Core.RING_SEGMENT_HEIGHT)
        segment:SetPoint("CENTER", ring.segmentFrame, "CENTER", place.x, place.y)
        segment:SetRotation(place.rotation)
        ring.segments[i] = segment
    end
    needle = ring:CreateTexture(nil, "OVERLAY", nil, 7)
    needle:SetTexture("Interface\\Buttons\\WHITE8X8")
    needle:SetSize(10, Core.RING_SEGMENT_HEIGHT)
    needle:SetVertexColor(1, 1, 1, 1)
    local elapsed = 0
    ring:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= 0.2 then
            elapsed = 0
            Sphere.UpdateThreat()
        end
        if hasAggro then flashElapsed = flashElapsed + delta end
        local tint = hasAggro and Core.ThreatFlashTint(flashElapsed) or 0
        local flashAlpha = hasAggro and Core.ThreatFlashAlpha(flashElapsed) or 1
        if goalPercent ~= nil and shownPercent ~= goalPercent then
            DrawThreat(Core.ThreatEase(shownPercent, goalPercent, delta, ns.AnimationSpeed()), tint, flashAlpha)
        elseif hasAggro and shownPercent ~= nil then
            DrawSegments(shownPercent, tint, flashAlpha)
        end
    end)
    ring:Hide()
end

local overlay

local function OverlayMouse(on)
    if not overlay then return end
    overlay:EnableMouse(on)
    if not on then ns.Align.HideCue(overlay) end
end

local function CreateOverlay(dragStart, dragStop)
    overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(frame)
    overlay:SetFrameLevel(frame:GetFrameLevel() + 20)
    local shade = overlay:CreateTexture(nil, "OVERLAY")
    shade:SetAllPoints()
    shade:SetColorTexture(0.45, 0.15, 0.55, 0.35)
    local mask = overlay:CreateMaskTexture()
    mask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(shade)
    shade:AddMaskTexture(mask)
    overlay.shade = shade
    overlay.label = ns.Media.DragLabel(overlay, overlay, Text.SETTINGS_TAB_SPHERE)
    OverlayMouse(not InCombat())
    overlay:RegisterForDrag("LeftButton")
    overlay:SetScript("OnDragStart", function() dragStart(frame) end)
    overlay:SetScript("OnDragStop", function() dragStop(frame) end)
    overlay:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then ns.SettingsWindow.Toggle() end
    end)
    ns.Align.Clickable(overlay, "sphere", frame, "round")
    overlay:SetShown(ns.placing == true)
end

table.insert(ns.onPlacing, function(on)
    if not overlay then return end
    OverlayMouse(not InCombat())
    overlay:SetShown(on == true)
end)

local function RegisterPopout()
    if not ns.FramePopout then return end
    ns.FramePopout.Register("sphere", {
        title = "SETTINGS_TAB_SPHERE",
        anchor = frame,
        margin = function() return 60 * Core.SphereFrameScale(ns.db.sphere.scale) end,
        reset = function() Sphere.ResetPosition() end,
        build = function(rows)
            local saved = function() return ns.db.sphere end
            rows:Slider(Text.SET_SPHERE_SCALE, Core.SCALE_MIN, Core.SCALE_MAX, Core.SCALE_STEP,
                function() return Core.ClampSphereScale(saved().scale) end,
                function(value) Sphere.SetScale(value) end, "percent")
            local skins = {}
            for i, skin in ipairs(Core.SKIN_LIST) do skins[i] = { skin, Text["SET_SKIN_" .. string.upper(skin)] } end
            rows:Dropdown(Text.SET_SKIN, skins, function() return Core.SkinOrDefault(ns.db.skin) end,
                function(value) ns.SetSetting("skin", value) end)
            rows:Check(Text.SET_SHOW_COUNT, function() return saved().showCount end,
                function(on) ns.SetSetting("sphere.showCount", on) end)
    local lowMax = Core.FEATURES.bagShards and Core.SHARD_COUNT_MAX or (Core.SOUL_SHARDS_MAX or 5)
            rows:Slider(Text.SET_LOW_SHARDS, 0, lowMax, 1,
                function() return Core.ClampThreshold(saved().lowShards) end,
                function(value) ns.SetSetting("sphere.lowShards", value) end, nil, nil,
                function() return saved().showCount == true end)
            rows:Check(Text.SET_SHOW_THREAT, function() return saved().showThreat end,
                function(on) ns.SetSetting("sphere.showThreat", on) end)
            if ns.Buttons and ns.Buttons.PopoutRows then ns.Buttons.PopoutRows(rows) end
        end,
    })
end

local function Create()
    frame = CreateFrame("Button", "NecrosisOGSphere", UIParent)
    frame:SetSize(Core.SPHERE_SIZE, Core.SPHERE_SIZE)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:RegisterForClicks("RightButtonUp")

    body = CreateFrame("Frame", nil, frame)
    body:SetAllPoints(frame)
    body:SetFrameLevel(frame:GetFrameLevel())
    if body.EnableMouse then body:EnableMouse(false) end

    fill = body:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    glow = body:CreateTexture(nil, "ARTWORK")
    glow:SetAllPoints()
    glow:SetBlendMode("ADD")
    glow:SetAlpha(GLOW_ALPHA)
    glow:Hide()
    arrivalFlash = body:CreateTexture(nil, "ARTWORK", nil, 1)
    arrivalFlash:SetAllPoints()
    arrivalFlash:SetBlendMode("ADD")
    arrivalFlash:SetAlpha(0)
    arrivalFlash:Hide()

    countText = body:CreateFontString(nil, "OVERLAY", ns.Media.Font("GameFontNormalSmall", nil, true))
    countText:SetPoint("CENTER", body, "CENTER", 0, 0)

    local function DragStart(self)
        if ns.db.locked then return end
        if InCombat() then
            if not warnedThisFight then
                warnedThisFight = true
                ns.Print(Text.NO_MOVE_IN_COMBAT)
            end
            return
        end
        self:StartMoving()
        ns.Align.Start(self)
    end
    local function DragStop(self)
        self:StopMovingOrSizing()
        ns.Align.Finish()
        SavePosition()
        Placed()
    end
    frame:SetScript("OnDragStart", DragStart)
    frame:SetScript("OnDragStop", DragStop)
    frame:SetScript("OnClick", function(_, button)
        if button == "RightButton" then ns.SettingsWindow.Toggle() end
    end)
    ns.Sounds.Button(frame)

    CreateRing()
    CreateOverlay(DragStart, DragStop)
    RegisterPopout()
    ns.Align.Add(frame)
    ns.Align.Lift(frame)
    ApplyLayout()
end

local handlers = {}

handlers.BAG_UPDATE_DELAYED = Core.FEATURES.bagShards and function() Sphere.UpdateShards() end or nil

handlers.PLAYER_REGEN_DISABLED = function()
    OverlayMouse(false)
    Sphere.UpdateThreat()
end

handlers.PLAYER_REGEN_ENABLED = function()
    OverlayMouse(true)
    warnedThisFight = false
    if layoutPending then Sphere.RequestLayout() end
    Sphere.UpdateThreat()
end

handlers.PLAYER_TARGET_CHANGED = function() Sphere.UpdateThreat() end
handlers.UNIT_THREAT_SITUATION_UPDATE = function() Sphere.UpdateThreat() end
handlers.UNIT_THREAT_LIST_UPDATE = function() Sphere.UpdateThreat() end

local UNIT_EVENTS = { UNIT_THREAT_SITUATION_UPDATE = "player" }

local events = CreateFrame("Frame")

local function IsWarlock()
    local ok, _, class = pcall(UnitClass, "player")
    return ok and class == "WARLOCK"
end

events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event, ...)
    if event ~= "PLAYER_ENTERING_WORLD" then
        handlers[event](...)
        return
    end
    if not frame then
        if not ns.db or not IsWarlock() then
            self:UnregisterAllEvents()
            return
        end
        Create()
        for name in pairs(handlers) do
            if UNIT_EVENTS[name] then self:RegisterUnitEvent(name, UNIT_EVENTS[name]) else self:RegisterEvent(name) end
        end
        ns.Fire(ns.onSphere, frame)
        ns.SetPlacing(not ns.db.locked)
    end
    Sphere.UpdateShards(true)
    Sphere.UpdateThreat()
end)

table.insert(ns.onDemoData, function(on)
    if not frame then return end
    if not on then
        demoShards, demoThreat, heldCount = nil, nil, nil
        if ns.Orbs then ns.Orbs.Clear() end
        Sphere.UpdateShards(true)
        Sphere.UpdateThreat()
        return
    end
    local shardStep, prevDemo, demoTierIndex = 0, nil, 0
    ns.DemoEvery(Core.DEMO.shardStep, function()
        local maxDemoShards = Core.DEMO.shardsMax or Core.SHARD_COUNT_MAX
        local nextCount = Core.DemoBounce(shardStep, maxDemoShards)
        if prevDemo ~= nil and nextCount < prevDemo and ns.Orbs and ns.Orbs.ActiveCount() > 0 then return end
        local gained = prevDemo ~= nil and nextCount > prevDemo
        prevDemo = nextCount
        shardStep = shardStep + 1
        if gained and ns.Orbs and ns.Orbs.DemoOrigin then
            local ox, oy = ns.Orbs.DemoOrigin()
            demoTierIndex = demoTierIndex % #Core.SOUL_TIERS + 1
            if ox and ns.Orbs.Launch(1, function()
                if demoShards == nil then return end
                demoShards = nextCount
                ApplyShards(nextCount)
                Sphere.Flash()
            end, ox, oy, Core.SOUL_TIERS[demoTierIndex]) then
                return
            end
        end
        demoShards = nextCount
        Sphere.UpdateShards(true)
    end)
    local levels, index = Core.DEMO.threatLevels, 1
    ns.DemoEvery(Core.DEMO.threatStep, function()
        demoThreat = levels[index]
        Sphere.UpdateThreat(index == 1)
        index = index % #levels + 1
    end)
end)

-- put sphere back to default place
function Sphere.ResetPosition()
    local saved, defaults = ns.db.sphere, Core.DEFAULTS.sphere
    local scale = saved.scale
    saved.point, saved.relativePoint, saved.x, saved.y = defaults.point, defaults.relativePoint, defaults.x, defaults.y
    saved.scale = defaults.scale
    Sphere.SetScale(scale)
end

function Sphere.ResetPositions()
    local saved, defaults = ns.db.sphere, Core.DEFAULTS.sphere
    saved.point, saved.relativePoint, saved.x, saved.y = defaults.point, defaults.relativePoint, defaults.x, defaults.y
    saved.scale = defaults.scale
    ns.Fire(ns.onRecall)
    if frame then Sphere.RequestLayout() end
end

local resetPending = false

function Sphere.ResetAll()
    if InCombat() then
        ns.Print(Text.RESET_IN_COMBAT)
        return
    end
    resetPending = true
end

local leaving = CreateFrame("Frame")
leaving:RegisterEvent("PLAYER_LOGOUT")
leaving:SetScript("OnEvent", function()
    if resetPending then NecrosisOGDB = {} end
end)

-- return false if must wait combat end
function Sphere.SetScale(scale)
    local saved = ns.db.sphere
    local newScale = Core.ClampSphereScale(scale)
    local ratio = Core.ClampSphereScale(saved.scale) / newScale
    local half = Core.SPHERE_SIZE / 2
    local anchorX = (saved.point:find("RIGHT") and half) or (saved.point:find("LEFT") and -half) or 0
    local anchorY = (saved.point:find("TOP") and half) or (saved.point:find("BOTTOM") and -half) or 0
    saved.x = anchorX + (saved.x - anchorX) * ratio
    saved.y = anchorY + (saved.y - anchorY) * ratio
    saved.scale = newScale
    return Sphere.RequestLayout() ~= false
end

function Sphere.LayoutPending() return layoutPending end

-- light up when mouse over
function Sphere.SetHighlight(on)
    if glow then glow:SetShown(on == true) end
end

function Sphere.SetVisualAlpha(alpha)
    if body then body:SetAlpha(alpha) end
    local button = ns.Buttons and ns.Buttons.SphereButton and ns.Buttons.SphereButton()
    if button then button:SetAlpha(alpha) end
end

function Sphere.EditFlash()
    if not frame or not ns.Align or not ns.Align.NewEditFlash then return end
    local target = body or frame
    target.editFlash = target.editFlash or ns.Align.NewEditFlash(target)
    ns.Align.PlayEditFlash(target.editFlash)
end

local function SetLoopHighlight(on)
    if not frame or not ns.Align or not ns.Align.NewLoopHighlight then return end
    local target = body or frame
    target.tabHighlight = target.tabHighlight or ns.Align.NewLoopHighlight(target, "round")
    ns.Align.SetLoopHighlight(target.tabHighlight, on == true)
end

if ns.onPreview then
    table.insert(ns.onPreview, function(scope, on)
        if scope == "sphere" then SetLoopHighlight(on) end
    end)
end

Sphere.Frame = function() return frame, fill, countText, ring, needle, glow, arrivalFlash end
Sphere.Visual = function() return body end
Sphere.Overlay = function() return overlay end

ns.OnSetting({ "sphere.showCount", "sphere.lowShards", "skin" }, function() Sphere.UpdateShards(true) end)
ns.OnSetting("sphere.showThreat", function() Sphere.UpdateThreat() end)
