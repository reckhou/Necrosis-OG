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
local Core, Game = ns.Core, ns.Game
local MissingDebuffs = {}
ns.MissingDebuffs = MissingDebuffs
local known, byUnit, byBase = {}, {}, {}
local filter = "HARMFUL|PLAYER"
local nativeRequired = false
local wrackChannel = false
local targetSiphonImmune = false
local demoSet
local previewTarget = false
local sample
local plateMetrics
local TARGET_SIZE, PLATE_SIZE = 18, 14

local function Knows(id) return Game.Plain(C_SpellBook.IsSpellKnown, id) == true end

local function KnowsFamily(id) return Knows(id) or Game.Plain(IsPlayerSpell, id) == true end

-- collect the debuff which warlock know, by slot order
local function ReadSpellbook()
    known = {}
    local off, order = Game.TrackLists()
    for _, slot in ipairs(Core.OrderEnemySlots(order)) do
        local family = { key = slot.key, ids = Core.SpellIdSet(slot.keys) }
        for _, key in ipairs(off[slot.key] and {} or slot.keys) do
            local ranks, id = Core.SPELLS[key], nil
            if slot.talent then
                if KnowsFamily(slot.talent) then id = ranks[1] end
            else
                id = Core.HighestKnown(ranks, Knows)
            end
            local name = Game.SpellName(id)
            local texture = id and Game.Plain(C_Spell.GetSpellTexture, id)
            if name and texture then
                family[#family + 1] = { key = key, name = name, texture = texture, ranks = ranks }
            end
        end
        if #family > 0 then known[#known + 1] = family end
    end
end

-- check which aura can read in this client
local function UpdateReadability()
    local restricted = C_Secrets and Game.Plain(C_Secrets.ShouldAurasBeSecret) ~= false
    nativeRequired = restricted or false
    for _, family in ipairs(known) do
        for _, spell in ipairs(family) do
            spell.readable = not restricted
            if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
                spell.readable = true
                for _, id in ipairs(spell.ranks) do
                    if Game.Plain(C_Secrets.ShouldSpellAuraBeSecret, id) ~= false then
                        nativeRequired = true
                        spell.readable = false
                        break
                    end
                end
            end
        end
    end
end

-- icon of the debuff unit not have, else nil
local function MissingTexture(unit, family)
    local texture = family[1].texture
    local last = ns.db.timers.lastInSlot[family.key]
    for _, spell in ipairs(family) do
        if not spell.readable then return nil end
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, spell.name, filter)
        if not ok or Game.IsSecret(aura) or aura ~= nil then return nil end
        if spell.key == last then texture = spell.texture end
    end
    return texture
end

local layoutTemplate = "DisableUntrustedLayoutScriptsTemplate"

local function NewContainer(cell, family, width, anchor, grow)
    local container = CreateFrame("AuraContainer", nil, cell, "CustomAuraContainerTemplate," .. layoutTemplate)
    container:SetEnabled(false)
    container:EnableMouse(false)
    container:SetAlpha(0)
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    container:SetFlowLayoutAnchorPoint(anchor)
    container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[grow], AnchorUtil.FlowDirection.Down)
    container:SetFlowLayoutPadding(0, 0, 0, 0)
    container:SetFlowLayoutMaximumLineSize(width + 1)
    container:AddAuraGroup(family.key, filter, {
        maxFrameCount = 1, candidateFilters = { includeSpellIDs = family.ids },
        layout = { elementWidth = width, elementHeight = 1, elementSpacing = 0, lineSpacing = 0 },
        initializeFrame = function(button)
            button:SetSize(1, 1)
            button:EnableMouse(false)
        end,
    })
    return container
end

local function CreateNativeCell(strip, family)
    local step = strip.size + 2
    local cell = CreateFrame("Frame", nil, strip, layoutTemplate)
    cell:Hide()
    cell:SetSize(strip.size, strip.size)
    cell:EnableMouse(false)
    local container = NewContainer(cell, family, step, "TOPRIGHT", "Left")
    container:SetPoint("TOPRIGHT", cell, "TOPLEFT", step, 0)
    cell.half = NewContainer(cell, family, step / 2, "TOPLEFT", "Right")
    local clip = CreateFrame("Frame", nil, cell, layoutTemplate)
    clip:EnableMouse(false)
    clip:SetClipsChildren(true)
    clip:SetSize(step, strip.size)
    clip:SetPoint("TOPRIGHT", container, "TOPLEFT", -1, 0)
    cell.icon = clip:CreateTexture(nil, "ARTWORK")
    cell.icon:SetAllPoints(cell)
    cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cell.icon:SetAlpha(strip.alpha)
    cell.container, cell.family = container, family.key
    return cell
end

local function StopCell(cell)
    cell:Hide()
    cell.container:SetEnabled(false)
    cell.half:SetEnabled(false)
    cell.active = false
end

local function Hang(frame, key, point, to, toPoint, x)
    local mark = frame[key]
    if mark and mark.to == to and mark.x == x then return end
    frame:ClearAllPoints()
    frame:SetPoint(point, to, toPoint, x, 0)
    frame[key] = { to = to, x = x }
end

-- put the cells in one row, centre
local function ChainCells(strip, chain)
    local step = strip.size + 2
    local start = (#Core.ENEMY_SLOTS - #chain) * step / 2
    for i, cell in ipairs(chain) do
        cell.slot = i
        local before = chain[i - 1]
        if before then
            Hang(cell.half, "hung", "TOPLEFT", before.half, "TOPRIGHT", 0)
        else
            Hang(cell.half, "hung", "TOPLEFT", strip, "TOPLEFT", start)
        end
    end
    for i, cell in ipairs(chain) do
        local before = chain[i - 1]
        if before then
            Hang(cell, "hung", "TOPLEFT", before.container, "TOPLEFT", 0)
        else
            Hang(cell, "hung", "TOPLEFT", chain[#chain].half, "TOPRIGHT", 0)
        end
    end
end

local function PlaceIcons(strip, textures, keys)
    local step = strip.size + 2
    local start = (#Core.ENEMY_SLOTS - #textures) * step / 2
    for i, icon in ipairs(strip.icons) do
        if textures[i] then
            icon:ClearAllPoints()
            icon:SetPoint("LEFT", strip, "LEFT", start + (i - 1) * step, 0)
            icon:SetTexture(textures[i])
            icon.family = keys and keys[i]
            icon:Show()
        else
            icon.family = nil
            icon:Hide()
        end
    end
end

local function RefreshDemo(strip)
    local textures = {}
    if strip.enabled then
        local off, order = Game.TrackLists()
        local families = Core.EnemySlotsKnown(KnowsFamily, not previewTarget, off, order)
        for _, index in ipairs(demoSet) do
            local family = families[index]
            if family then
                textures[#textures + 1] = Game.Plain(C_Spell.GetSpellTexture, Core.SPELLS[family.keys[1]][1])
            end
        end
    end
    for _, cell in pairs(strip.cells) do
        if cell and cell.active then StopCell(cell) end
    end
    PlaceIcons(strip, textures)
    strip:SetShown(#textures > 0 or (strip.enabled and strip.placing == true))
    if strip == byUnit.target and ns.Align and ns.Align.NewLoopHighlight then
        local on = previewTarget and strip.enabled == true and strip:IsShown()
        if on then strip.tabHighlight = strip.tabHighlight or ns.Align.NewLoopHighlight(strip) end
        ns.Align.SetLoopHighlight(strip.tabHighlight, on)
    end
end

-- immune debuff family of unit, nil when none
local function ImmuneFamilies(unit)
    if unit == "target" or Game.Plain(UnitIsUnit, unit, "target") == true then
        local isImmune = ns.TargetDebuffs and ns.TargetDebuffs.IsImmune
        if not isImmune then return nil end
        local set
        for _, family in ipairs(known) do
            if isImmune(family.key) then
                set = set or {}
                set[family.key] = true
            end
        end
        return set
    end
    if not (Core.ImmuneKeys and Core.ImmuneKnown and ns.Shared) then return nil end
    local keys = Core.ImmuneKeys(Game.Plain(UnitGUID, unit), Game.Plain(UnitName, unit))
    if #keys == 0 then return nil end
    local set = Core.ImmuneKnown(ns.Shared(), keys)
    return next(set) ~= nil and set or nil
end

-- show missing debuff icon for one unit
local function Refresh(unit, resync)
    local strip = byUnit[unit]
    if not strip then return end
    if demoSet and (not previewTarget or unit == "target") then return RefreshDemo(strip) end
    strip.alive = Game.Plain(UnitIsDeadOrGhost, unit) == false
    local enemy = strip.enabled and strip.alive and Game.Plain(UnitCanAttack, "player", unit) == true
        and Game.Plain(UnitAffectingCombat, unit) == true
    local combat = Game.InCombat()
    local native = enemy and (combat or nativeRequired)
    if not strip.creatureType then
        local ok, _, creatureType = pcall(UnitCreatureType, unit)
        if ok and not Game.IsSecret(creatureType) and type(creatureType) == "number" then
            strip.creatureType = creatureType
        end
    end
    local skipSiphon = wrackChannel or Core.SIPHON_IMMUNE_TYPES[strip.creatureType] == true
        or (targetSiphonImmune and (unit == "target" or Game.Plain(UnitIsUnit, unit, "target") == true))
    local immune = enemy and ImmuneFamilies(unit) or nil
    local chain, textures, keys = {}, {}, {}
    for _, family in ipairs(known) do
        local cell = strip.cells[family.key]
        local show = enemy and (family.key ~= "siphonLife" or not skipSiphon) and not (immune and immune[family.key])
        if cell == nil and (enemy or not combat) then
            local ok, frame = pcall(CreateNativeCell, strip, family)
            cell = ok and frame or false
            strip.cells[family.key] = cell
        end
        if show and native and cell then
            local texture = family[1].texture
            for _, spell in ipairs(family) do
                if spell.key == ns.db.timers.lastInSlot[family.key] then texture = spell.texture end
            end
            cell.icon:SetTexture(texture)
            if cell.unit ~= unit or not cell.active or resync then
                for _, container in ipairs({ cell.container, cell.half }) do
                    container:SetUnit(unit)
                    container:SetEnabled(true)
                end
                cell:Show()
                cell.container:UpdateAllAuras()
                cell.half:UpdateAllAuras()
                cell.unit, cell.active = unit, true
            end
            cell.wanted = true
            chain[#chain + 1] = cell
        elseif show and not native then
            textures[#textures + 1] = MissingTexture(unit, family)
            keys[#textures] = family.key
        end
    end
    if #chain > 0 then ChainCells(strip, chain) end
    PlaceIcons(strip, textures, keys)
    local shown = #textures > 0
    for _, cell in pairs(strip.cells) do
        if cell and cell.wanted then
            shown = true
            cell.wanted = nil
        elseif cell and cell.active then
            StopCell(cell)
        end
    end
    strip:SetShown(shown or (strip.enabled and strip.placing == true))
    if strip == byUnit.target and ns.Align and ns.Align.NewLoopHighlight then
        local on = previewTarget and strip.enabled == true and strip:IsShown()
        if on then strip.tabHighlight = strip.tabHighlight or ns.Align.NewLoopHighlight(strip) end
        ns.Align.SetLoopHighlight(strip.tabHighlight, on)
    end
end

function MissingDebuffs.SetWrackChannel(active)
    if ns.TargetDebuffs and ns.TargetDebuffs.SetWrackChannel then
        ns.TargetDebuffs.SetWrackChannel(active)
    end
    if active == wrackChannel then return end
    wrackChannel = active
    for unit in pairs(byUnit) do Refresh(unit) end
end

local lastImmune = ""

function MissingDebuffs.TargetImmuneChanged()
    local set, list = ImmuneFamilies("target"), {}
    for _, family in ipairs(known) do
        if set and set[family.key] then list[#list + 1] = family.key end
    end
    local now = table.concat(list, ",")
    if now == lastImmune then return end
    lastImmune = now
    for unit in pairs(byUnit) do
        if unit == "target" or Game.Plain(UnitIsUnit, unit, "target") == true then Refresh(unit) end
    end
end

function MissingDebuffs.SetTargetSiphonImmune(immune)
    if ns.TargetDebuffs and ns.TargetDebuffs.SetTargetSiphonImmune then
        ns.TargetDebuffs.SetTargetSiphonImmune(immune)
    end
    immune = immune == true
    if immune == targetSiphonImmune then return end
    targetSiphonImmune = immune
    for unit in pairs(byUnit) do Refresh(unit) end
end

local function NewStrip(parent, size)
    local strip = CreateFrame("Frame", nil, parent)
    strip:EnableMouse(false)
    strip:SetSize(#Core.ENEMY_SLOTS * (size + 2) - 2, size)
    strip.size, strip.cells, strip.icons = size, {}, {}
    strip.flashing = {}
    strip.alpha, strip.scale, strip.enabled = 0.5, 1, true
    for i = 1, #Core.ENEMY_SLOTS do
        local icon = strip:CreateTexture(nil, "ARTWORK")
        icon:SetSize(size, size)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetAlpha(strip.alpha)
        icon:Hide()
        strip.icons[i] = icon
    end
    strip:Hide()
    return strip
end

local function Look(strip)
    return strip == byUnit.target and ns.db.timers.targetReminder or ns.db.timers.plateReminder
end

local function PositionTarget()
    local strip, look, default = byUnit.target, ns.db.timers.targetReminder, Core.DEFAULTS.timers.targetReminder
    strip:ClearAllPoints()
    strip:SetPoint("CENTER", UIParent, "CENTER", Core.ClampTargetOffset(look.x, default.x) / strip.scale,
        Core.ClampTargetOffset(look.y, default.y) / strip.scale)
end

local function PositionPlate(strip, base)
    local look = ns.db.timers.plateReminder
    strip:ClearAllPoints()
    strip:SetPoint("CENTER", base, "BOTTOM", Core.ClampPlateOffset(look.x) / strip.scale,
        Core.ClampPlateOffset(look.y, Core.DEFAULTS.timers.plateReminder.y) / strip.scale)
end

local function TargetIsMissingMode()
    local look = ns.db and ns.db.timers and ns.db.timers.targetReminder
    if not look then return false end
    return look.on ~= false and Core.TargetDebuffModeOrDefault(look.mode) == "missing"
end

local function ApplyLook(strip, base)
    local look = Look(strip)
    local isTarget = strip == byUnit.target
    strip.enabled = isTarget and TargetIsMissingMode() or (not isTarget and look.on ~= false)
    local scaleVal = isTarget and look.missingScale or look.scale
    local opacityVal = isTarget and look.missingOpacity or look.opacity
    strip.scale = Core.ClampScale(scaleVal) / 100
    strip:SetScale(strip.scale)
    if strip.title then strip.title:SetScale(1 / strip.scale) end
    strip.alpha = Core.ClampOpacity(opacityVal) / 100
    for _, icon in ipairs(strip.icons) do icon:SetAlpha(strip.alpha) end
    for _, cell in pairs(strip.cells) do
        if cell then cell.icon:SetAlpha(strip.alpha) end
    end
    if isTarget then
        PositionTarget()
    elseif base then
        PositionPlate(strip, base)
    end
end

local SAMPLE_ICONS = 3

local function Positive(value) return Core.IsNumber(value) and value > 0 end

local function ReadPlate(base)
    local width = Game.Plain(base.GetWidth, base)
    local height = Game.Plain(base.GetHeight, base)
    local scale = Game.Plain(base.GetEffectiveScale, base)
    if Positive(width) and Positive(height) and Positive(scale) then
        return { width = width, height = height, scale = scale }
    end
end

local function RememberPlate(unit, base)
    if Game.Plain(UnitCanAttack, "player", unit) == true then plateMetrics = ReadPlate(base) or plateMetrics end
end

local function CVarNumber(name)
    return C_CVar and tonumber(Game.Plain(C_CVar.GetCVar, name)) or nil
end

local function PlateMetrics()
    for unit, strip in pairs(byUnit) do
        if unit ~= "target" and strip.base and Game.Plain(UnitCanAttack, "player", unit) == true
            and Game.Plain(UnitIsUnit, unit, "target") ~= true then
            local now = ReadPlate(strip.base)
            if now then return now end
        end
    end
    if plateMetrics then return plateMetrics end
    local width, height
    if C_NamePlate.GetNamePlateSize then
        local ok, w, h = pcall(C_NamePlate.GetNamePlateSize)
        if ok and not Game.IsSecret(w) and not Game.IsSecret(h) and Positive(w) and Positive(h) then
            width, height = w, h
        end
    end
    local scale = UIParent:GetEffectiveScale()
    for _, name in ipairs({ "nameplateGlobalScale", "nameplateScale" }) do
        local value = CVarNumber(name)
        if Positive(value) then scale = scale * value end
    end
    return { width = width or Core.PLATE_FALLBACK_WIDTH, height = height or Core.PLATE_FALLBACK_HEIGHT, scale = scale }
end

local function DrawPlate(plate)
    local look = Core.SamplePlate(CVarNumber("nameplateStyle"), CVarNumber("nameplateSize"))
    plate.bar:ClearAllPoints()
    plate.bar:SetPoint("BOTTOMLEFT", plate, "BOTTOMLEFT", look.barLeft, look.barBottom)
    plate.bar:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", -look.barRight, look.barBottom)
    plate.bar:SetHeight(look.barHeight)
    plate.name:ClearAllPoints()
    if look.nameInside then
        plate.name:SetPoint("LEFT", plate.bar, "LEFT", 4, 0)
    else
        plate.name:SetPoint("BOTTOM", plate.bar, "TOP", 0, look.nameGap)
    end
    plate.name:SetTextHeight(look.fontHeight)
end

local function StopSampleDrag()
    local strip = sample and sample.strip
    if not (strip and strip.dragging) then return end
    strip:StopMovingOrSizing()
    strip.dragging = false
    local x, y = strip:GetCenter()
    local cx, bottom = sample:GetCenter(), sample:GetBottom()
    local _, dx, dy = ns.Align.Finish()
    if Core.IsNumber(x) and Core.IsNumber(y) and Core.IsNumber(cx) and Core.IsNumber(bottom) then
        local toPlate = UIParent:GetEffectiveScale() / sample:GetEffectiveScale()
        local default = Core.DEFAULTS.timers.plateReminder.y
        ns.SetSetting("timers.plateReminder.x", Core.ClampPlateOffset(x * strip.scale - cx + (dx or 0) * toPlate))
        ns.SetSetting("timers.plateReminder.y",
            Core.ClampPlateOffset(y * strip.scale - bottom + (dy or 0) * toPlate, default))
        if ns.SettingsWindow then ns.SettingsWindow.RefreshControls() end
    end
    PositionPlate(strip, sample)
end

-- sample nameplate for set up when unlocked
local function CreateSample()
    local plate = CreateFrame("Frame", "NecrosisOGSamplePlate", UIParent)
    plate:SetFrameStrata("MEDIUM")
    plate:SetMovable(true)
    plate:SetClampedToScreen(true)
    plate:EnableMouse(true)
    plate:RegisterForDrag("LeftButton")
    plate:SetScript("OnDragStart", function(self) self:StartMoving() end)
    plate:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    plate:SetPoint("TOP", UIParent, "TOP", -120, -140)

    local bar = CreateFrame("Frame", nil, plate)
    local edge = bar:CreateTexture(nil, "BACKGROUND")
    edge:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0, 0, 0, 0.85)
    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetAllPoints()
    fill:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
    fill:SetVertexColor(0.85, 0.12, 0.1)
    plate.bar = bar
    plate.name = bar:CreateFontString(nil, "OVERLAY", "SystemFont_NamePlate")
    plate.name:SetText(ns.Text.SAMPLE_PLATE_NAME)

    local strip = NewStrip(plate, PLATE_SIZE)
    strip.base = plate
    plate.strip = strip
    strip:SetFrameLevel(plate:GetFrameLevel() + 5)
    strip:SetMovable(true)
    strip:EnableMouse(true)
    strip:RegisterForDrag("LeftButton")
    strip:SetScript("OnDragStart", function(self)
        if not ns.placing then return end
        self:StartMoving()
        self.dragging = true
        ns.Align.Start(self, self, { plate.bar })
    end)
    strip:SetScript("OnDragStop", StopSampleDrag)
    strip.shade = strip:CreateTexture(nil, "BACKGROUND")
    strip.shade:SetAllPoints()
    strip.shade:SetColorTexture(0.45, 0.15, 0.55, 0.35)
    ns.Align.Clickable(strip, "plateReminder", plate)
    ns.Align.Clickable(plate, "plateReminder", plate)
    ns.Align.Lift(plate)
    plate:Hide()
    return plate
end

local function HideSample()
    if not sample then return end
    StopSampleDrag()
    sample:Hide()
end

local function RefreshSample()
    if not (ns.placing and not Game.InCombat() and ns.db.timers.plateReminder.on ~= false) then return HideSample() end
    sample = sample or CreateSample()
    if not sample:IsShown() then
        local metrics = PlateMetrics()
        sample:SetSize(metrics.width, metrics.height)
        sample:SetScale(metrics.scale / UIParent:GetEffectiveScale())
        sample:ClearAllPoints()
        sample:SetPoint("TOP", UIParent, "TOP", -120, -140)
        DrawPlate(sample)
    end
    local strip = sample.strip
    if not strip.dragging then ApplyLook(strip, sample) end
    local textures = {}
    local off, order = Game.TrackLists()
    for _, family in ipairs(Core.EnemySlotsKnown(KnowsFamily, true, off, order)) do
        if #textures < SAMPLE_ICONS then
            textures[#textures + 1] = Game.Plain(C_Spell.GetSpellTexture, Core.SPELLS[family.keys[1]][1])
        end
    end
    PlaceIcons(strip, textures)
    strip:Show()
    sample:Show()
end

local function StopDrag(strip)
    if not strip.dragging then return end
    strip:StopMovingOrSizing()
    strip.dragging = false
    ns.Align.Finish()
    local x, y = strip:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if not (Core.IsNumber(x) and Core.IsNumber(y) and Core.IsNumber(cx) and Core.IsNumber(cy)) then return end
    local look = ns.db.timers.targetReminder
    look.x = Core.ClampTargetOffset(math.floor(x * strip.scale - cx + 0.5))
    look.y = Core.ClampTargetOffset(math.floor(y * strip.scale - cy + 0.5))
    PositionTarget()
end

local function UpdatePlacement()
    local strip = byUnit.target
    strip.placing = ns.placing and not Game.InCombat()
    local shown = strip.placing and TargetIsMissingMode()
    if not shown then StopDrag(strip) end
    strip:EnableMouse(shown)
    strip.title:SetShown(shown)
    strip.shade:SetShown(shown)
    strip.handle:SetShown(shown)
    strip.handle:EnableMouse(shown)
end

-- strip for the target frame
local function CreateTarget()
    local strip = NewStrip(UIParent, TARGET_SIZE)
    byUnit.target = strip
    ns.Align.Add(strip)
    ns.Align.Lift(strip)
    strip:SetFrameStrata("MEDIUM")
    strip:SetMovable(true)
    strip:SetClampedToScreen(true)
    strip:RegisterForDrag("LeftButton")
    local function StartDrag()
        if strip.placing then
            strip:StartMoving()
            strip.dragging = true
            ns.Align.Start(strip)
        end
    end
    local function EndDrag() StopDrag(strip) end
    strip:SetScript("OnDragStart", StartDrag)
    strip:SetScript("OnDragStop", EndDrag)
    strip.shade = strip:CreateTexture(nil, "BACKGROUND")
    strip.shade:SetAllPoints()
    strip.shade:SetColorTexture(0.45, 0.15, 0.55, 0.35)
    local title
    strip.title, title = ns.Media.DragLabel(strip, strip, ns.Text.SET_MISSING_TARGET)
    strip.handle = CreateFrame("Frame", nil, strip)
    strip.handle:SetPoint("TOPLEFT", title, "TOPLEFT", -4, 2)
    strip.handle:SetPoint("BOTTOMRIGHT", title, "BOTTOMRIGHT", 4, -2)
    strip.handle:RegisterForDrag("LeftButton")
    strip.handle:SetScript("OnDragStart", StartDrag)
    strip.handle:SetScript("OnDragStop", EndDrag)
    ns.Align.Clickable(strip, "targetReminder", strip)
    ns.Align.Clickable(strip.handle, "targetReminder", strip, nil, strip)
    strip.handle:EnableMouse(false)
    strip.handle:Hide()
    ApplyLook(strip)
    UpdatePlacement()
    Refresh("target")
    table.insert(ns.onPlacing, function()
        UpdatePlacement()
        Refresh("target")
        RefreshSample()
    end)
    table.insert(ns.onRecall, function(key)
        local defaults = Core.DEFAULTS.timers
        if key == nil or key == "targetReminder" then
            local target = ns.db.timers.targetReminder
            target.x, target.y = defaults.targetReminder.x, defaults.targetReminder.y
            PositionTarget()
        end
        if key == nil or key == "plateReminder" then
            local plate = ns.db.timers.plateReminder
            plate.x, plate.y = defaults.plateReminder.x, defaults.plateReminder.y
            for _, other in pairs(byBase) do PositionPlate(other, other.base) end
            if sample then PositionPlate(sample.strip, sample) end
        end
    end)
end

local function RegisterPopouts()
    if not ns.FramePopout then return end
    ns.FramePopout.Register("targetReminder", {
        title = "SET_MISSING_TARGET",
        anchor = function()
            if Core.TargetUsesButtons(ns.db.timers.targetReminder.mode)
                and ns.TargetDebuffs and ns.TargetDebuffs.Frame then
                return ns.TargetDebuffs.Frame()
            end
            return byUnit.target
        end,
        reset = function() ns.Fire(ns.onRecall, "targetReminder") end,
        build = function(rows)
            local function Of() return ns.db.timers.targetReminder end
            local function IsPersistent() return Core.TargetUsesButtons(Of().mode) end
            local function IsBars() return Core.TargetDebuffModeOrDefault(Of().mode) == "bars" end
            local function OutOfCombat() return not Game.InCombat() end
            local modeDropdown = rows:Dropdown(ns.Text.SET_TARGET_DEBUFFS_MODE,
                function()
                    return {
                        { "persistent", ns.Text.TARGET_MODE_PERSISTENT },
                        { "bars", ns.Text.TARGET_MODE_BARS },
                        { "missing", ns.Text.TARGET_MODE_MISSING },
                    }
                end,
                function() return Core.TargetDebuffModeOrDefault(Of().mode) end,
                function(value)
                    if not Game.InCombat() then
                        ns.SetSetting("timers.targetReminder.mode", value)
                    end
                end)
            if modeDropdown and ns.SettingsWindow and ns.SettingsWindow.GreyedBy then
                ns.SettingsWindow.GreyedBy(modeDropdown, OutOfCombat)
            end
            local clickableCheck = rows:Check(ns.Text.SET_TARGET_CLICKABLE,
                function() return Of().clickable ~= false end,
                function(value)
                    if not Game.InCombat() then
                        ns.SetSetting("timers.targetReminder.clickable", value)
                    end
                end,
                IsPersistent)
            if clickableCheck and ns.SettingsWindow and ns.SettingsWindow.GreyedBy then
                ns.SettingsWindow.GreyedBy(clickableCheck, OutOfCombat)
            end
            rows:Check(ns.Text.SET_TARGET_KEYBINDS,
                function() return Of().showKeybinds ~= false end,
                function(value) ns.SetSetting("timers.targetReminder.showKeybinds", value) end,
                IsPersistent)
            rows:Slider(ns.Text.SET_SIZE, Core.SCALE_MIN, Core.SCALE_MAX, Core.SCALE_STEP,
                function()
                    return Core.ClampScale(IsPersistent() and Of().scale or Of().missingScale)
                end,
                function(value)
                    local field = IsPersistent() and "scale" or "missingScale"
                    ns.SetSetting("timers.targetReminder." .. field, Core.ClampScale(value))
                end, "percent")
            rows:Slider(ns.Text.SET_BAR_OPACITY, Core.OPACITY_MIN, Core.OPACITY_MAX, Core.OPACITY_STEP,
                function()
                    return Core.ClampOpacity(IsPersistent() and Of().opacity or Of().missingOpacity)
                end,
                function(value)
                    local field = IsPersistent() and "opacity" or "missingOpacity"
                    ns.SetSetting("timers.targetReminder." .. field, Core.ClampOpacity(value))
                end, "percent")
            rows:Slider(ns.Text.SET_BAR_WIDTH, Core.BAR_WIDTH_MIN, Core.BAR_WIDTH_MAX, 1,
                function() return Core.ClampBarWidth(Of().barWidth) end,
                function(value) ns.SetSetting("timers.targetReminder.barWidth", Core.ClampBarWidth(value)) end,
                "percent", nil, IsBars)
            rows:Slider(ns.Text.SET_BAR_BACKDROP, 0, 100, 1,
                function() return Core.ClampBarBackdrop(Of().barBackdrop) end,
                function(value) ns.SetSetting("timers.targetReminder.barBackdrop", Core.ClampBarBackdrop(value)) end,
                "percent", nil, IsBars)
            rows:Check(ns.Text.SET_TARGET_FADE,
                function() return Of().fadeOutOfCombat == true end,
                function(value) ns.SetSetting("timers.targetReminder.fadeOutOfCombat", value == true) end,
                IsPersistent)
            rows:Slider(ns.Text.SET_AUTO_HIDE_FADED, 0, 99, 1,
                function() return Core.TargetFadedOpacity(Of().fadedOpacity, Of().opacity) end,
                function(value)
                    ns.SetSetting("timers.targetReminder.fadedOpacity", Core.TargetFadedOpacity(value, Of().opacity))
                end,
                "percent", nil, function() return IsPersistent() and Of().fadeOutOfCombat == true end)
        end,
    })
    ns.FramePopout.Register("plateReminder", {
        title = "SET_MISSING_PLATE",
        anchor = function() return sample end,
        reset = function() ns.Fire(ns.onRecall, "plateReminder") end,
        build = function(rows)
            local function Of() return ns.db.timers.plateReminder end
            rows:Slider(ns.Text.SET_SIZE, Core.SCALE_MIN, Core.SCALE_MAX, Core.SCALE_STEP,
                function() return Core.ClampScale(Of().scale) end,
                function(value) ns.SetSetting("timers.plateReminder.scale", Core.ClampScale(value)) end, "percent")
            rows:Slider(ns.Text.SET_BAR_OPACITY, Core.OPACITY_MIN, Core.OPACITY_MAX, Core.OPACITY_STEP,
                function() return Core.ClampOpacity(Of().opacity) end,
                function(value) ns.SetSetting("timers.plateReminder.opacity", Core.ClampOpacity(value)) end, "percent")
            local function Offset(text, axis)
                local default = Core.DEFAULTS.timers.plateReminder[axis]
                rows:Slider(text, Core.PLATE_OFFSET_MIN, Core.PLATE_OFFSET_MAX, Core.PLATE_OFFSET_STEP,
                    function() return Core.ClampPlateOffset(Of()[axis], default) end,
                    function(value) ns.SetSetting("timers.plateReminder." .. axis, Core.ClampPlateOffset(value)) end)
            end
            Offset(ns.Text.SET_MENU_SHIFT_X, "x")
            Offset(ns.Text.SET_MENU_SHIFT_Y, "y")
        end,
    })
end

local casts = {}

-- remember we cast it on this unit, for flash
local function Remember(unit, strip, key)
    strip.flashing[key] = true
    local guid = Game.Plain(UnitGUID, unit)
    if guid then
        casts[guid] = casts[guid] or {}
        casts[guid][key] = true
    end
end

local function Recall(unit, strip)
    strip.flashing = {}
    strip.creatureType = nil
    local guid = Game.Plain(UnitGUID, unit)
    for key in pairs(guid and casts[guid] or {}) do strip.flashing[key] = true end
end

-- player cast a debuff spell, flash it icon
local function OnCast(spellID)
    local key = Core.EnemySlotOfSpell(spellID)
    if not key and #(Core.SPELLS.demonicBrand or {}) > 0 and KnowsFamily(Core.DEMONIC_BRAND_TALENT) then
        local name = Game.SpellName(spellID)
        if name and name == Game.SpellName(Core.SEARING_PAIN) then
            key = Core.EnemySlotOfSpell(Core.SPELLS.demonicBrand[1])
        end
    end
    if not key then return end
    for unit, strip in pairs(byUnit) do
        if unit == "target" or Game.Plain(UnitIsUnit, unit, "target") == true then Remember(unit, strip, key) end
    end
end

local function Detach(unit)
    local strip = byUnit[unit]
    if strip then
        strip:Hide()
        for _, cell in pairs(strip.cells) do
            if cell and cell.active then StopCell(cell) end
        end
        strip.unit, byUnit[unit] = nil, nil
    end
end

local function AttachPlate(unit, base)
    Detach(unit)
    if not base or base:IsForbidden() then return end
    local strip = byBase[base]
    if not strip then
        strip = NewStrip(base, PLATE_SIZE)
        strip.base = base
        byBase[base] = strip
    elseif strip.unit then
        Detach(strip.unit)
    end
    strip.unit, byUnit[unit] = unit, strip
    RememberPlate(unit, base)
    Recall(unit, strip)
    ApplyLook(strip, base)
end

local function RefreshAll()
    UpdateReadability()
    for unit, strip in pairs(byUnit) do
        ApplyLook(strip, strip.base)
        if unit == "target" then UpdatePlacement() end
        if not Game.InCombat() then
            for key, cell in pairs(strip.cells) do
                if cell == false then strip.cells[key] = nil end
            end
        end
        Refresh(unit, true)
    end
    RefreshSample()
end

local function SyncFrames()
    for unit in pairs(byUnit) do
        if unit ~= "target" then Detach(unit) end
    end
    for _, base in ipairs(C_NamePlate.GetNamePlates()) do
        if not base:IsForbidden() and base.GetUnit then
            local unit = Game.Plain(base.GetUnit, base)
            if Core.NameplateIndex(unit) then AttachPlate(unit, base) end
        end
    end
    RefreshAll()
end

table.insert(ns.onSphere, function()
    if C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") end
    CreateTarget()
    RegisterPopouts()
    ReadSpellbook()
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED",
        "NAME_PLATE_UNIT_REMOVED", "UNIT_AURA", "UNIT_FLAGS", "UNIT_FACTION", "UNIT_HEALTH",
        "ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
        events:RegisterEvent(event)
    end
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    local flasher = CreateFrame("Frame")
    local function Fade(icon, alpha)
        if icon.flashAlpha ~= alpha then
            icon.flashAlpha = alpha
            icon:SetAlpha(alpha)
        end
    end
    flasher:SetScript("OnUpdate", function()
        local now = GetTime()
        for _, group in pairs(byUnit) do
            local flashing = group.flashing
            local still = not next(flashing)
            for i, icon in ipairs(group.icons) do
                if still then
                    Fade(icon, group.alpha)
                else
                    local on = icon.family and flashing[icon.family]
                    Fade(icon, on and group.alpha * Core.FlashFactor(now, (i - 1) * Core.MISSING_FLASH_STEP) or group.alpha)
                end
            end
            for _, cell in pairs(group.cells) do
                if cell and cell.slot then
                    if still then
                        Fade(cell.icon, group.alpha)
                    else
                        local on = flashing[cell.family]
                        Fade(cell.icon, on and group.alpha * Core.FlashFactor(now, (cell.slot - 1) * Core.MISSING_FLASH_STEP)
                            or group.alpha)
                    end
                end
            end
        end
    end)
    local allDue = false
    local function RefreshAllNextFrame()
        if allDue then return end
        allDue = true
        C_Timer.After(0, function()
            allDue = false
            RefreshAll()
        end)
    end
    events:SetScript("OnEvent", function(_, event, unit, ...)
        if event == "PLAYER_ENTERING_WORLD" then
            ReadSpellbook()
            SyncFrames()
        elseif event == "PLAYER_TARGET_CHANGED" then
            Recall("target", byUnit.target)
            Refresh("target", true)
        elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
            RefreshAllNextFrame()
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            local spellID = select(2, ...)
            if unit == "player" and type(spellID) == "number" and not Game.IsSecret(spellID) then OnCast(spellID) end
        elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
            if event == "PLAYER_REGEN_ENABLED" then
                casts = {}
                for _, group in pairs(byUnit) do group.flashing = {} end
            end
            if event == "PLAYER_REGEN_ENABLED" then RefreshAllNextFrame() else RefreshAll() end
            if event == "PLAYER_REGEN_DISABLED" then HideSample() end
        elseif not Game.IsSecret(unit) and type(unit) == "string" then
            if event == "NAME_PLATE_UNIT_REMOVED" then
                Detach(unit)
            elseif event == "NAME_PLATE_UNIT_ADDED" then
                AttachPlate(unit, Game.Plain(C_NamePlate.GetNamePlateForUnit, unit))
                Refresh(unit, true)
            elseif event == "UNIT_HEALTH" then
                local group = byUnit[unit]
                if group and group.alive ~= (Game.Plain(UnitIsDeadOrGhost, unit) == false) then Refresh(unit) end
            elseif byUnit[unit] then
                Refresh(unit)
                if event == "UNIT_AURA" or event == "UNIT_FLAGS" then
                    if unit == "target" then
                        local host = Game.Plain(C_NamePlate.GetNamePlateForUnit, "target")
                        local plate = byBase[host]
                        if plate and plate.unit then Refresh(plate.unit) end
                    elseif Game.Plain(UnitIsUnit, unit, "target") == true then
                        Refresh("target")
                    end
                end
            end
        end
    end)
    table.insert(ns.onSpellsChanged, function()
        ReadSpellbook()
        RefreshAll()
    end)
    table.insert(ns.onDemoData, function(on)
        previewTarget = false
        demoSet = nil
        if on then
            local step = 0
            ns.DemoEvery(Core.DEMO.missingStep, function()
                local sets = Core.DEMO.missingSets
                demoSet = sets[step % #sets + 1]
                step = step + 1
                for unit in pairs(byUnit) do Refresh(unit) end
            end)
        end
        for unit in pairs(byUnit) do Refresh(unit, true) end
    end)
    if ns.onPreview then
        table.insert(ns.onPreview, function(scope, on)
            if scope ~= "debuffs" then return end
            previewTarget = on == true
            if on then
                demoSet = {}
                for i = 1, #Core.ENEMY_SLOTS do demoSet[i] = i end
                Refresh("target")
            else
                demoSet = nil
                Refresh("target", true)
            end
        end)
    end
    ns.OnSetting(Core.MISSING_SETTINGS, function()
        ReadSpellbook()
        RefreshAll()
    end)
    SyncFrames()
end)

function MissingDebuffs.TargetFrame() return byUnit.target end
