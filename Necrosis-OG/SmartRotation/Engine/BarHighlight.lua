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
local Plain, IsSecret = Game.Plain, Game.IsSecret

local BarHighlight = ns.BarHighlight or {}
ns.BarHighlight = BarHighlight

local FILTER = "HARMFUL|PLAYER"
local LAYOUT = "DisableUntrustedLayoutScriptsTemplate"

local config = {}
local families = {}
local glows = {}
local shown = {}
local nativeRequired = false
local PROC_SPELLS = { shadowTrance = "shadowBolt", decimation = "soulFire" }
local procIds = {}
for key, spell in pairs(PROC_SPELLS) do
    for _, id in ipairs(Core.SPELLS[spell]) do procIds[id] = key end
end

local procOn = {}
local procGlows = {}
local procShown = {}
local scanPending = false

local WRACK_IDS = Core.SpellIdSet({ "wrack" })
local wrackKnown = false
local channelling = false

local otherChannel = false
local wrackStart, wrackEnd, wrackGcdEnd
local wrackEnds = {}
local channelMode
local procActive = {}
local rotGlows = {}
local rotShown = {}
local dimGlows = {}
local dimShown = {}
local boltRingFrames = {}
local boltRings = {}
local blingFrames = {}
local estimates = {}
local lastDot
local targetSerial = 0
local lengths = {}
local rotationTicker
local siphonPlace
local skips = {}
local immuneGuids = {}
local earlyPlace
local demoSet
local previewAll = false
local lastCast
local initialized = false
local eventsFrame
local trace
local lastTraceChoice, lastTraceChan
local lastTraceDims = {}

local function EmitTrace(kind, ...)
    if not trace then return end
    pcall(trace, kind, ...)
end

local function AdapterEnabled()
    return type(config.enabled) ~= "function" or config.enabled() == true
end

local function AdapterWrackEnabled()
    return type(config.wrackEnabled) ~= "function" or config.wrackEnabled() == true
end

local function AdapterPreset()
    if type(config.preset) == "function" then return Core.PresetKeyOrDefault(config.preset()) end
    return Core.DEFAULT_PRESET
end

local function AdapterTrackOff()
    if type(config.trackOff) == "function" then return config.trackOff() or {} end
    return {}
end

local function AdapterTrackOrder()
    if type(config.trackOrder) == "function" then return config.trackOrder() or {} end
    return {}
end

local function Knows(id) return Plain(C_SpellBook and C_SpellBook.IsSpellKnown, id) == true end
local function KnowsFamily(id) return Knows(id) or Plain(IsPlayerSpell, id) == true end

local function ReadFamilies()
    families = {}
    local trackOff, trackOrder = AdapterTrackOff(), AdapterTrackOrder()
    for _, slot in ipairs(Core.EnemySlotsKnown(KnowsFamily, false, trackOff, trackOrder)) do
        local family = { key = slot.key, ids = Core.SpellIdSet(slot.keys), casts = {}, spells = {} }
        if slot.talent then
            family.brand = Game.SpellName(Core.SEARING_PAIN)
            local name = Game.SpellName(Core.SPELLS[slot.keys[1]][1])
            if name then family.spells[1] = { name = name, ranks = Core.SPELLS[slot.keys[1]], key = slot.keys[1] } end
        else
            for _, key in ipairs(slot.keys) do
                for _, id in ipairs(Core.SPELLS[key]) do family.casts[id] = true end
                local name = Game.SpellName(Core.HighestKnown(Core.SPELLS[key], Knows))
                if name then family.spells[#family.spells + 1] = { name = name, ranks = Core.SPELLS[key], key = key } end
            end
        end
        families[#families + 1] = family
    end
    siphonPlace = nil
    for place, family in ipairs(families) do
        if family.key == "siphonLife" then siphonPlace = place end
    end
    wrackKnown = false
    for id in pairs(WRACK_IDS) do wrackKnown = wrackKnown or KnowsFamily(id) end
end

local function HelperOn()
    return wrackKnown and AdapterEnabled() and AdapterWrackEnabled()
end

local function UpdateReadability()
    nativeRequired = C_Secrets ~= nil and Plain(C_Secrets.ShouldAurasBeSecret) ~= false
    if nativeRequired or not (C_Secrets and C_Secrets.ShouldSpellAuraBeSecret) then return end
    for _, family in ipairs(families) do
        for _, spell in ipairs(family.spells) do
            for _, id in ipairs(spell.ranks) do
                if Plain(C_Secrets.ShouldSpellAuraBeSecret, id) ~= false then
                    nativeRequired = true
                    return
                end
            end
        end
    end
end

local function PlaceOfSpell(spellID)
    local name
    for place, family in ipairs(families) do
        if family.casts[spellID] then return place end
        if family.brand then
            name = name or Game.SpellName(spellID)
            if name == family.brand then return place end
        end
    end
    return nil
end

local function ActionSpell(slot)
    if type(slot) ~= "number" or IsSecret(slot) then return nil end
    local ok, kind, id, sub = pcall(GetActionInfo, slot)
    if not ok or IsSecret(kind) or IsSecret(id) or IsSecret(sub) then return nil end
    if kind == "spell" or (kind == "macro" and sub == "spell") then
        if type(id) == "number" then return id end
    end
    return nil
end

local function NewContainer(parent, family, width)
    local container = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate," .. LAYOUT)
    container:SetEnabled(false)
    container:EnableMouse(false)
    container:SetAlpha(0)
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    container:SetFlowLayoutAnchorPoint("TOPLEFT")
    container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Down)
    container:SetFlowLayoutPadding(0, 0, 0, 0)
    container:SetFlowLayoutMaximumLineSize(width + 1)
    container:AddAuraGroup(family.key, FILTER, {
        maxFrameCount = 1, candidateFilters = { includeSpellIDs = family.ids },
        layout = { elementWidth = width, elementHeight = 1, elementSpacing = 0, lineSpacing = 0 },
        initializeFrame = function(element)
            element:SetSize(1, 1)
            element:EnableMouse(false)
        end,
    })
    return container
end

local function Now() return Plain(GetTime) or 0 end

local function GetBling(button)
    local bling = blingFrames[button]
    if bling then return bling end
    local width, height = button:GetSize()
    local frame = CreateFrame("Frame", nil, button)
    frame:EnableMouse(false)
    frame:SetSize(width * Core.BLING_SCALE, height * Core.BLING_SCALE)
    frame:SetPoint("CENTER", button, "CENTER", 0, 0)
    if frame.SetFrameLevel and button.GetFrameLevel then
        frame:SetFrameLevel((button:GetFrameLevel() or 0) + 20)
    end
    local c = Core.BLING_COLOUR
    local tex = frame.CreateTexture and frame:CreateTexture(nil, "OVERLAY")
    local anim
    if tex then
        if tex.SetAllPoints then
            tex:SetAllPoints(frame)
        else
            tex:SetSize(width * Core.BLING_SCALE, height * Core.BLING_SCALE)
            tex:SetPoint("CENTER", frame, "CENTER", 0, 0)
        end
        if tex.SetTexture then tex:SetTexture(Core.BLING_TEXTURE) end
        if tex.SetVertexColor then tex:SetVertexColor(c[1], c[2], c[3], 1) end
        if tex.SetBlendMode then tex:SetBlendMode("ADD") end
        if tex.SetAlpha then tex:SetAlpha(0) end
        if tex.CreateAnimationGroup then
            anim = tex:CreateAnimationGroup()
            if anim.SetLooping then anim:SetLooping("NONE") end
            local total = Core.BLING_IN_SECONDS + Core.BLING_OUT_SECONDS
            local rot = anim:CreateAnimation("Rotation")
            if rot.SetDegrees then rot:SetDegrees(Core.BLING_DEGREES) end
            rot:SetDuration(total)
            rot:SetOrder(1)
            local popIn = anim:CreateAnimation("Scale")
            if popIn.SetOrigin then popIn:SetOrigin("CENTER", 0, 0) end
            if popIn.SetScaleFrom then popIn:SetScaleFrom(0.55, 0.55) end
            if popIn.SetScaleTo then popIn:SetScaleTo(1.15, 1.15) end
            popIn:SetDuration(Core.BLING_IN_SECONDS)
            popIn:SetOrder(1)
            if popIn.SetSmoothing then popIn:SetSmoothing("OUT") end
            local popOut = anim:CreateAnimation("Scale")
            if popOut.SetOrigin then popOut:SetOrigin("CENTER", 0, 0) end
            if popOut.SetScaleFrom then popOut:SetScaleFrom(1.15, 1.15) end
            if popOut.SetScaleTo then popOut:SetScaleTo(0.85, 0.85) end
            popOut:SetDuration(Core.BLING_OUT_SECONDS)
            popOut:SetOrder(2)
            if popOut.SetSmoothing then popOut:SetSmoothing("IN") end
            local fadeIn = anim:CreateAnimation("Alpha")
            fadeIn:SetFromAlpha(0)
            fadeIn:SetToAlpha(Core.BLING_ALPHA_MAX)
            fadeIn:SetDuration(Core.BLING_IN_SECONDS)
            fadeIn:SetOrder(1)
            if fadeIn.SetSmoothing then fadeIn:SetSmoothing("OUT") end
            local fadeOut = anim:CreateAnimation("Alpha")
            fadeOut:SetFromAlpha(Core.BLING_ALPHA_MAX)
            fadeOut:SetToAlpha(0)
            fadeOut:SetDuration(Core.BLING_OUT_SECONDS)
            fadeOut:SetOrder(2)
            if fadeOut.SetSmoothing then fadeOut:SetSmoothing("IN") end
        end
    end
    local coreTex = frame.CreateTexture and frame:CreateTexture(nil, "OVERLAY")
    local coreAnim
    if coreTex then
        coreTex:SetSize(width, height)
        coreTex:SetPoint("CENTER", frame, "CENTER", 0, 0)
        if coreTex.SetColorTexture then coreTex:SetColorTexture(c[1], c[2], c[3], 1) end
        if coreTex.SetBlendMode then coreTex:SetBlendMode("ADD") end
        if coreTex.SetAlpha then coreTex:SetAlpha(0) end
        if button.IconMask and coreTex.AddMaskTexture then pcall(coreTex.AddMaskTexture, coreTex, button.IconMask) end
        if coreTex.CreateAnimationGroup then
            coreAnim = coreTex:CreateAnimationGroup()
            if coreAnim.SetLooping then coreAnim:SetLooping("NONE") end
            local coreIn = coreAnim:CreateAnimation("Alpha")
            coreIn:SetFromAlpha(0)
            coreIn:SetToAlpha(Core.BLING_FLASH_ALPHA)
            coreIn:SetDuration(0.07)
            coreIn:SetOrder(1)
            if coreIn.SetSmoothing then coreIn:SetSmoothing("OUT") end
            local coreOut = coreAnim:CreateAnimation("Alpha")
            coreOut:SetFromAlpha(Core.BLING_FLASH_ALPHA)
            coreOut:SetToAlpha(0)
            coreOut:SetDuration(0.28)
            coreOut:SetOrder(2)
            if coreOut.SetSmoothing then coreOut:SetSmoothing("IN") end
        end
    end
    bling = { frame = frame, tex = tex, anim = anim, coreTex = coreTex, coreAnim = coreAnim }
    blingFrames[button] = bling
    return bling
end

local function PlayBling(button)
    local bling = GetBling(button)
    if not bling or not bling.anim then return end
    local now = Now()
    if bling.lastAt and now - bling.lastAt < Core.BLING_DEBOUNCE then return end
    bling.lastAt = now
    if bling.anim:IsPlaying() then bling.anim:Stop() end
    bling.anim:Play()
    if bling.coreAnim then
        if bling.coreAnim:IsPlaying() then bling.coreAnim:Stop() end
        bling.coreAnim:Play()
    end
end

local function NewGlow(button, place, all)
    local width, height = button:GetSize()
    local size = Core.BAR_GLOW_SIZE
    local clip = CreateFrame("Frame", nil, button, LAYOUT)
    clip:Hide()
    clip:EnableMouse(false)
    clip:SetClipsChildren(true)
    clip:SetSize(width * size, height * size)
    clip:SetPoint("CENTER", button, "CENTER", 0, 0)
    local start, widths
    if all then start, widths = Core.BarGlowAllChain(#families) else start, widths = Core.BarGlowChain(place) end
    local chain, before = {}, nil
    for i, length in ipairs(widths) do
        local container = NewContainer(clip, families[i], length)
        if before then
            container:SetPoint("TOPLEFT", before, "TOPRIGHT", 0, 0)
        else
            container:SetPoint("TOPLEFT", clip, "CENTER", start, 0)
        end
        chain[i], before = container, container
    end
    local alert = CreateFrame("Frame", nil, clip, "ActionButtonSpellAlertTemplate")
    alert:EnableMouse(false)
    alert:SetSize(width * size, height * size)
    return { button = button, place = place, all = all, clip = clip, chain = chain, alert = alert }
end

local function Skipped(place)
    return place ~= nil and skips[place] == true
end

local function ShiftOf(glow)
    local count = 0
    for place in pairs(skips) do
        if glow.all or place < glow.place then count = count + 1 end
    end
    return count * Core.BAR_GLOW_STEP
end

local function Play(glow, allowBling)
    local loop = glow.alert.ProcLoop
    if loop and not loop:IsPlaying() then loop:Play() end
    if allowBling and not glow.lit then
        glow.lit = true
        PlayBling(glow.button)
    elseif not allowBling then
        glow.lit = true
    end
end

local function ResetLit(glow)
    glow.lit = false
end

local function Place(glow, native, early)
    early = native and early or false
    local shift = native and ShiftOf(glow) or 0
    if glow.native == native and glow.shift == shift and glow.early == early then return end
    glow.alert:ClearAllPoints()
    local links = #glow.chain - (early and 1 or 0)
    if native and links > 0 then
        glow.alert:SetPoint("CENTER", glow.chain[links], "TOPRIGHT", shift, 0)
    else
        glow.alert:SetPoint("CENTER", glow.clip, "CENTER", 0, 0)
    end
    glow.native, glow.shift, glow.early = native, shift, early
end

local function Watch(glow, on)
    for _, container in ipairs(glow.chain) do
        if on then
            container:SetUnit("target")
            container:SetEnabled(true)
            container:UpdateAllAuras()
        else
            container:SetEnabled(false)
        end
    end
    glow.watching = on
end

local function Stop(glow)
    ResetLit(glow)
    glow.clip:Hide()
    if glow.watching then Watch(glow, false) end
end

local function IsOn(family)
    for _, spell in ipairs(family.spells) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "target", spell.name, FILTER)
        if not ok or IsSecret(aura) then return nil end
        if aura ~= nil then return true end
    end
    return false
end

local function NextPlace(early)
    for place, family in ipairs(families) do
        if not Skipped(place) then
            local on = IsOn(family)
            if on == nil then return nil end
            if not on or place == early then return place end
        end
    end
    return nil
end

local function TargetGuid() return Plain(UnitGUID, "target") end

function BarHighlight.TargetPlate()
    for i = 1, 40 do
        local token = "nameplate" .. i
        if Plain(UnitExists, token) == true and Plain(UnitIsUnit, token, "target") == true then return token end
    end
    return nil
end

function BarHighlight.TargetKey()
    return TargetGuid() or BarHighlight.TargetPlate()
end

local function TimeLeft(family, native, now)
    if not native then
        for _, spell in ipairs(family.spells) do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "target", spell.name, FILTER)
            if ok and type(aura) == "table" and not IsSecret(aura) then
                local ends = aura.expirationTime
                if type(ends) == "number" and not IsSecret(ends) and ends > 0 then return ends - now, spell.key, "aura" end
            end
        end
    end
    local cast = estimates.target and estimates.target[family.key]
    if not cast then
        local key = BarHighlight.TargetKey()
        cast = key and estimates[key] and estimates[key][family.key]
    end
    if cast then return cast.endsAt - now, cast.spellKey, "cast" end
    return nil
end

local CastTime

local function SoonPlace(native, now)
    local latency = Game.Latency()
    local preset = AdapterPreset()
    for place, family in ipairs(families) do
        local left, spellKey
        if not Skipped(place) then left, spellKey = TimeLeft(family, native, now) end
        if left and left > 0 then
            local lead
            if otherChannel then
                lead = CastTime(family, spellKey)
            else
                lead = Core.PresetFlashLead(family.key, spellKey, preset)
            end
            if lead > 0 and left <= Core.AddLatency(lead, latency) then return place end
        end
    end
    return nil
end

function CastTime(family, spellKey)
    local id = family.brand
    if not id then
        local spell = family.spells[1]
        for _, each in ipairs(family.spells) do
            if each.key == spellKey then spell = each end
        end
        id = spell and Core.HighestKnown(spell.ranks, Knows)
    end
    local info = id and Plain(C_Spell and C_Spell.GetSpellInfo, id)
    local ms = type(info) == "table" and info.castTime
    if type(ms) ~= "number" or IsSecret(ms) then return 0 end
    return ms / 1000
end

local function EarlyPlace(native, now)
    if demoSet or HelperOn() then return nil end
    local latency = Game.Latency()
    for place, family in ipairs(families) do
        local left, spellKey
        if not Skipped(place) then left, spellKey = TimeLeft(family, native, now) end
        if left and left > 0 then
            local cast = CastTime(family, spellKey)
            if cast > 0 and left <= Core.AddLatency(cast, latency) then return place end
        end
    end
    return nil
end

local function DebuffLength(spellID, family)
    if family.brand then return Core.DEMONIC_BRAND_SECONDS end
    if lengths[spellID] == nil then
        lengths[spellID] = Core.ParseDebuffLength(Plain(C_Spell and C_Spell.GetSpellDescription, spellID))
    end
    return lengths[spellID]
end

local function OnCast(spellID, castGUID)
    local sent
    if type(castGUID) == "string" and not IsSecret(castGUID) and BarHighlight.sentCasts then
        sent = BarHighlight.sentCasts[castGUID]
        BarHighlight.sentCasts[castGUID] = nil
    end
    if type(spellID) ~= "number" or IsSecret(spellID) then
        lastCast = "secret"
        BarHighlight.NoteOther(nil)
        return
    end
    local place = PlaceOfSpell(spellID)
    lastCast = tostring(spellID)
    if not place then
        BarHighlight.NoteDirect(spellID)
        BarHighlight.NoteOther(spellID)
        return
    end
    local sameTarget = not sent or sent.serial == targetSerial
    if sameTarget then
        local d = BarHighlight.lastDirect
        lastDot = { place = place, at = Now(), serial = targetSerial,
            guarded = d and families[place] and Core.OwnSpellInFlight(families[place].key, d.school, d.at, Now()) or false }
        local other = BarHighlight.lastOther
        lastDot.immuneGuarded = other ~= nil and Core.ImmuneGuarded(other.at, other.window, Now())
        BarHighlight.CheckStray()
        local pending = BarHighlight.pendingImmune
        BarHighlight.pendingImmune = nil
        local texted = pending and pending.serial == targetSerial and Now() - pending.at <= Core.TIMER_IMMUNE_WINDOW
        if lastDot.immuneGuarded then
            if not texted then BarHighlight.WatchRecast(place) end
        elseif texted then
            if not BarHighlight.ImmuneHeld() then BarHighlight.ConfirmImmune(place) end
        else
            BarHighlight.WatchRecast(place)
        end
    end
    local family = families[place]
    local length = DebuffLength(spellID, family)
    lastCast = lastCast .. " " .. family.key .. " " .. tostring(length)
    if not length then return end
    local cast = { endsAt = Now() + length - Game.Latency() / 2,
        spellKey = family.brand and "demonicBrand" or Core.EnemySlotSpellKey(family.key, spellID) }
    local key = sent and sent.key or BarHighlight.TargetKey()
    if sameTarget then
        estimates.target = estimates.target or {}
        estimates.target[family.key] = cast
    end
    if key then
        estimates[key] = estimates[key] or {}
        estimates[key][family.key] = cast
    end
    if trace then
        EmitTrace("ROT_EST", "set", family.key, cast.spellKey or "", length, cast.endsAt, Game.Latency())
    end
end

function BarHighlight.ImmuneKey()
    return BarHighlight.TargetKey() or "target"
end

function BarHighlight.CacheTargetName()
    local name
    if ns.ImmuneList then name = ns.ImmuneList.TargetName() else name = Plain(UnitName, "target") end
    BarHighlight.targetName = type(name) == "string" and name ~= "" and name or nil
end

function BarHighlight.TargetImmuneKeys()
    return Core.ImmuneKeys(TargetGuid(), BarHighlight.targetName)
end

function BarHighlight.NoteDirect(spellID)
    local school = Core.DirectSpellSchool(spellID)
    if school then BarHighlight.lastDirect = { school = school, at = Now() } end
end

function BarHighlight.NoteOther(spellID)
    local now = Now()
    local item = type(spellID) == "number" and not IsSecret(spellID) and Plain(IsPlayerSpell, spellID) == false
    BarHighlight.lastOther = { at = now, window = Core.OtherSpellWindow(spellID), item = item }
    BarHighlight.CheckStray()
    local pending, mark = BarHighlight.pendingImmune, BarHighlight.lastMark
    BarHighlight.pendingImmune = nil
    if not item then return end
    if pending and pending.serial == targetSerial and now - pending.at <= Core.TIMER_IMMUNE_WINDOW then
        BarHighlight.HoldImmune()
    end
    if mark and mark.serial == targetSerial and now - mark.at <= Core.ITEM_IMMUNE_SAME_MOMENT then
        BarHighlight.lastMark = nil
        BarHighlight.HoldImmune()
        if immuneGuids[mark.key] then immuneGuids[mark.key][mark.family] = nil end
        if type(config.immuneForget) == "function" then config.immuneForget(mark.keys, mark.family) end
        if BarHighlight.TakeBackMark() then BarHighlight.RefreshSoon() end
    end
end

function BarHighlight.HoldImmune()
    BarHighlight.immuneHold = { serial = targetSerial, till = Now() + Core.ITEM_IMMUNE_HOLD }
    if trace then EmitTrace("ROT_IMMUNE", "", "hold") end
end

function BarHighlight.StrayImmune()
    if trace then EmitTrace("ROT_IMMUNE", "", "stray") end
    BarHighlight.HoldImmune()
    local key = BarHighlight.ImmuneKey()
    local fresh = BarHighlight.freshMarks and BarHighlight.freshMarks[key]
    if not fresh then return false end
    BarHighlight.freshMarks[key] = nil
    local keys = BarHighlight.TargetImmuneKeys()
    for familyKey, mark in pairs(fresh) do
        mark.undone = true
        if immuneGuids[key] then immuneGuids[key][familyKey] = nil end
        if type(config.immuneForget) == "function" then
            config.immuneForget(mark.keys, familyKey)
            config.immuneForget(keys, familyKey)
        end
    end
    BarHighlight.lastMark = nil
    return BarHighlight.TakeBackMark()
end

function BarHighlight.CheckStray()
    local pending = BarHighlight.pendingImmune
    if not pending or Now() - pending.at <= Core.TIMER_IMMUNE_WINDOW then return false end
    BarHighlight.pendingImmune = nil
    return pending.serial == targetSerial and BarHighlight.StrayImmune()
end

function BarHighlight.ImmuneHeld()
    local hold = BarHighlight.immuneHold
    return hold ~= nil and hold.serial == targetSerial and Now() <= hold.till
end

local function ReadTargetImmunity()
    local mem = immuneGuids[BarHighlight.ImmuneKey()]
    local saved = type(config.immuneKnown) == "function" and config.immuneKnown(BarHighlight.TargetImmuneKeys()) or nil
    local byType = false
    local ok, _, typeID = pcall(UnitCreatureType, "target")
    if ok and not IsSecret(typeID) and type(typeID) == "number" then
        byType = Core.SIPHON_IMMUNE_TYPES[typeID] == true
    end
    local new, changed = {}, false
    for place, family in ipairs(families) do
        if (mem and mem[family.key]) or (saved and saved[family.key]) or (byType and place == siphonPlace) then
            new[place] = true
        end
    end
    for place in pairs(new) do if not skips[place] then changed = true end end
    for place in pairs(skips) do if not new[place] then changed = true end end
    if not changed then return false end
    local wasSiphon = siphonPlace ~= nil and skips[siphonPlace] == true
    skips = new
    local nowSiphon = siphonPlace ~= nil and skips[siphonPlace] == true
    if wasSiphon ~= nowSiphon and type(config.onSiphonImmune) == "function" then
        config.onSiphonImmune(nowSiphon)
    end
    if type(config.onImmune) == "function" then
        local byKey = {}
        for place in pairs(skips) do if families[place] then byKey[families[place].key] = true end end
        config.onImmune(byKey)
    end
    return true
end

local function DropResisted(action, school)
    if not lastDot or lastDot.serial ~= targetSerial or Now() - lastDot.at > Core.DOT_RESIST_WINDOW then
        return false
    end
    local family = families[lastDot.place]
    if not family or lastDot.guarded or not Core.IsDotResist(action, school, family.key) then return false end
    lastDot = nil
    local key = BarHighlight.TargetKey()
    if estimates.target then estimates.target[family.key] = nil end
    if key and estimates[key] then estimates[key][family.key] = nil end
    wrackEnds[family.key] = nil
    if trace then EmitTrace("ROT_EST", "drop", family.key, action or "", school or "") end
    return true
end

function BarHighlight.MarkImmune(place, mark)
    local family = families[place]
    if not family then return false end
    local key = BarHighlight.ImmuneKey()
    immuneGuids[key] = immuneGuids[key] or {}
    immuneGuids[key][family.key] = true
    local keys = BarHighlight.TargetImmuneKeys()
    if #keys > 0 then
        if type(config.immuneSave) == "function" then config.immuneSave(keys, family.key) end
    elseif ns.ImmuneList and type(config.immuneSave) == "function" then
        local serial = targetSerial
        ns.ImmuneList.Request(function(name)
            if mark and mark.undone then return end
            config.immuneSave(Core.ImmuneKeys(nil, name), family.key)
            if serial == targetSerial then
                BarHighlight.targetName = BarHighlight.targetName or name
                if ReadTargetImmunity() then BarHighlight.RefreshSoon() end
            end
        end)
    end
    return ReadTargetImmunity()
end

function BarHighlight.ConfirmImmune(place)
    local family = families[place]
    if not family then return false end
    local on = IsOn(family)
    if trace then EmitTrace("ROT_IMMUNE", family.key, on == nil and "hidden" or (on and "on" or "off")) end
    if on == true then return false end
    local key, keys = BarHighlight.ImmuneKey(), BarHighlight.TargetImmuneKeys()
    local known = type(config.immuneKnown) == "function" and config.immuneKnown(keys)
    local had = (immuneGuids[key] and immuneGuids[key][family.key]) or (known and known[family.key]) or false
    local mark = not had and { at = Now(), serial = targetSerial, key = key, keys = keys, family = family.key } or nil
    local changed = BarHighlight.MarkImmune(place, mark)
    BarHighlight.lastMark = mark
    if mark then
        BarHighlight.freshMarks = BarHighlight.freshMarks or {}
        BarHighlight.freshMarks[key] = BarHighlight.freshMarks[key] or {}
        BarHighlight.freshMarks[key][family.key] = mark
    end
    if on == false and not had and C_Timer and C_Timer.After then
        local serial = targetSerial
        C_Timer.After(Core.IMMUNE_CONFIRM_DELAY, function()
            if serial ~= targetSerial or families[place] ~= family or IsOn(family) ~= true then return end
            if trace then EmitTrace("ROT_IMMUNE", family.key, "on", "late") end
            if immuneGuids[key] then immuneGuids[key][family.key] = nil end
            if type(config.immuneForget) == "function" then config.immuneForget(keys, family.key) end
            if ReadTargetImmunity() then BarHighlight.RefreshSoon() end
        end)
    end
    return changed
end

function BarHighlight.TakeBackMark() return ReadTargetImmunity() end

function BarHighlight.ForgetImmune(key)
    if key == nil then
        immuneGuids, BarHighlight.freshMarks = {}, nil
    else
        immuneGuids[key] = nil
        if BarHighlight.freshMarks then BarHighlight.freshMarks[key] = nil end
    end
end

function BarHighlight.WatchRecast(place)
    local family = families[place]
    if not family then return end
    local key, keys = BarHighlight.ImmuneKey(), BarHighlight.TargetImmuneKeys()
    local marked = immuneGuids[key] and immuneGuids[key][family.key]
    local saved = type(config.immuneKnown) == "function" and config.immuneKnown(keys)
    if not marked and not (saved and saved[family.key]) then return end
    local token = {}
    BarHighlight.recast = { token = token, key = key, keys = keys, family = family.key, serial = targetSerial }
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(Core.TIMER_IMMUNE_WINDOW + 0.1, function()
        local r = BarHighlight.recast
        if not r or r.token ~= token then return end
        BarHighlight.recast = nil
        if immuneGuids[r.key] then immuneGuids[r.key][r.family] = nil end
        if type(config.immuneForget) == "function" then config.immuneForget(r.keys, r.family) end
        if r.serial == targetSerial and ReadTargetImmunity() then BarHighlight.RefreshSoon() end
    end)
end

local function OnTargetCombat(action, school)
    if IsSecret(action) or IsSecret(school) then return false end
    local dot = lastDot
    local dropped = DropResisted(action, school)
    if not Core.IsImmuneText(action) then return dropped end
    if BarHighlight.CheckStray() then dropped = true end
    if dot and dot.serial == targetSerial and Now() - dot.at <= Core.TIMER_IMMUNE_WINDOW then
        BarHighlight.recast = nil
        local since = BarHighlight.lastOther
        if since and since.at >= dot.at and Core.ImmuneGuarded(since.at, since.window, Now()) then
            if since.item then BarHighlight.HoldImmune() end
            return dropped
        end
        if dot.immuneGuarded or BarHighlight.ImmuneHeld() then return dropped end
        return BarHighlight.ConfirmImmune(dot.place) or dropped
    end
    local other = BarHighlight.lastOther
    if other and Core.ImmuneGuarded(other.at, other.window, Now()) then
        if other.item then BarHighlight.HoldImmune() end
        return dropped
    end
    BarHighlight.pendingImmune = { at = Now(), serial = targetSerial }
    if C_Timer and C_Timer.After then
        C_Timer.After(Core.TIMER_IMMUNE_WINDOW + 0.05, function()
            if BarHighlight.CheckStray() then BarHighlight.RefreshSoon() end
        end)
    end
    return dropped
end

local function PruneEstimates()
    local now = Now()
    for key, casts in pairs(estimates) do
        local any = false
        for family, cast in pairs(casts) do
            if cast.endsAt <= now then casts[family] = nil else any = true end
        end
        if not any then estimates[key] = nil end
    end
end

local function DemoNextPlace()
    if not demoSet then return nil end
    local allFamilies = type(config.demoAllFamilies) == "function" and config.demoAllFamilies()
        or Core.EnemySlotsKnown(KnowsFamily, true, AdapterTrackOff(), AdapterTrackOrder())
    return Core.DemoMissingNext(demoSet, allFamilies, families)
end

local function TargetOk()
    if not AdapterEnabled() then return false end
    if demoSet then return true end
    return Plain(UnitCanAttack, "player", "target") == true
        and Plain(UnitIsDeadOrGhost, "target") == false
end

local function ReadChannelTimes()
    if type(UnitChannelInfo) ~= "function" then return nil end
    local ok, _, _, _, startMS, endMS = pcall(UnitChannelInfo, "player")
    if ok and type(startMS) == "number" and type(endMS) == "number"
        and not IsSecret(startMS) and not IsSecret(endMS) and endMS > startMS then
        return startMS / 1000, endMS / 1000
    end
    return nil
end

local function UpdateWrackEnd()
    if not (channelling and wrackStart) then return false end
    local _, stop = ReadChannelTimes()
    if not stop or stop <= wrackStart or math.abs(stop - (wrackEnd or 0)) < 1e-3 then return false end
    wrackEnd = stop
    if trace then
        lastTraceChan = nil
        EmitTrace("ROT_CHAN", "update", "", wrackStart, wrackEnd, wrackGcdEnd, "", Game.Latency())
    end
    return true
end

local function ReadWrackChannel()
    local now = Now()
    local start, stop = ReadChannelTimes()
    if not start then
        start, stop = now, now + Core.WRACK_DURATION
    end
    local gcd = Core.WRACK_GCD_FALLBACK
    if C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local info = Plain(C_Spell.GetSpellCooldown, Core.GLOBAL_COOLDOWN_SPELL)
        local dur = type(info) == "table" and info.duration
        if type(dur) == "number" and not IsSecret(dur) and dur > 0 and dur <= Core.WRACK_GCD_FALLBACK then
            gcd = dur
        end
    end
    wrackStart, wrackEnd, wrackGcdEnd = start, stop, start + gcd
    wrackEnds = {}
    local native = not demoSet and (Game.InCombat() or nativeRequired)
    for place, family in ipairs(families) do
        if not Skipped(place) then
            local left, spellKey = TimeLeft(family, native, now)
            if left then wrackEnds[family.key] = { endsAt = now + left, spellKey = spellKey } end
        end
    end
    if trace then
        lastTraceChan = nil
        EmitTrace("ROT_CHAN", "start", "", wrackStart, wrackEnd, wrackGcdEnd, "", Game.Latency())
    end
end

local function ChannelPlan(native, now)
    if demoSet or not (HelperOn() and TargetOk() and channelling) then return nil end
    local latency = Game.Latency()
    local preset = AdapterPreset()
    local prepLead = Core.AddLatency(Core.PREP_LEAD_SECONDS, latency)
    local dots, unestimated = {}, false
    for place, family in ipairs(families) do
        if not Skipped(place) then
            local left, spellKey = TimeLeft(family, native, now)
            if not left then
                local snap = wrackEnds[family.key]
                if snap then left, spellKey = snap.endsAt - now, snap.spellKey end
            end
            if left then
                local lead = Core.AddLatency(Core.PresetFlashLead(family.key, spellKey, preset), latency)
                dots[#dots + 1] = {
                    place = place,
                    family = family.key,
                    spellKey = spellKey,
                    endTime = now + left,
                    lead = lead,
                }
            else
                unestimated = true
            end
        end
    end
    return Core.WrackChannelPlan({
        now = now,
        wrackStart = wrackStart,
        wrackEnd = wrackEnd,
        gcdEnd = wrackGcdEnd,
        prepLead = prepLead,
        preset = preset,
        bolt = procActive.shadowTrance == true,
        dots = dots,
        unestimated = unestimated,
    })
end

local function NonWrackPrepPlan(native, now)
    if demoSet or HelperOn() or not TargetOk() or earlyPlace ~= nil then return nil end
    if not native and NextPlace() ~= nil then return nil end
    local latency = Game.Latency()
    local prepLead = Core.AddLatency(Core.PREP_LEAD_SECONDS, latency)
    local dots = {}
    for place, family in ipairs(families) do
        if not Skipped(place) then
            local left, spellKey = TimeLeft(family, native, now)
            if not left or left <= 0 then return nil end
            local cast = CastTime(family, spellKey)
            local trigger = cast > 0 and Core.AddLatency(cast, latency) or 0
            dots[#dots + 1] = { place = place, left = left, trigger = trigger }
        end
    end
    return Core.NonWrackPrep(dots, prepLead)
end

local function CooldownOf(button)
    if button.cooldown then return button.cooldown end
    local name = button.GetName and button:GetName()
    return name and _G[name .. "Cooldown"] or nil
end

local function SetSwipeHidden(dim, hidden)
    hidden = hidden == true
    if dim.swipeHidden == hidden then return end
    dim.swipeHidden = hidden
    local cd = CooldownOf(dim.button)
    if cd and cd.SetDrawSwipe then
        pcall(cd.SetDrawSwipe, cd, not hidden)
    end
end

local function NewRing(button, width, height)
    local ring = CreateFrame("Frame", nil, button)
    ring:Hide()
    ring:EnableMouse(false)
    local rw, rh = width * Core.RING_SIZE_MULT, height * Core.RING_SIZE_MULT
    ring:SetSize(rw, rh)
    ring:SetPoint("CENTER", button, "CENTER", 0, 0)
    if ring.SetFrameLevel and button.GetFrameLevel then
        ring:SetFrameLevel((button:GetFrameLevel() or 0) + 15)
    end
    local ringAnim, ringScale, ringAlpha
    if ring.CreateTexture then
        local rc = Core.RING_COLOUR
        local ringTex = ring:CreateTexture(nil, "OVERLAY")
        ringTex:SetSize(rw, rh)
        ringTex:SetPoint("CENTER", ring, "CENTER", 0, 0)
        if ringTex.SetTexture then ringTex:SetTexture(Core.RING_TEXTURE) end
        if ringTex.SetVertexColor then ringTex:SetVertexColor(rc[1], rc[2], rc[3], 1) end
        if ringTex.SetBlendMode then ringTex:SetBlendMode("ADD") end
        if ringTex.SetAlpha then ringTex:SetAlpha(Core.RING_ALPHA_MIN) end
        ring.tex = ringTex
        if ringTex.CreateAnimationGroup then
            ringAnim = ringTex:CreateAnimationGroup()
            if ringAnim.SetLooping then ringAnim:SetLooping("NONE") end
            if ringAnim.SetToFinalAlpha then ringAnim:SetToFinalAlpha(true) end
            ringScale = ringAnim:CreateAnimation("Scale")
            if ringScale.SetOrigin then ringScale:SetOrigin("CENTER", 0, 0) end
            ringScale:SetOrder(1)
            if ringScale.SetSmoothing then ringScale:SetSmoothing("IN") end
            ringAlpha = ringAnim:CreateAnimation("Alpha")
            ringAlpha:SetOrder(1)
            if ringAlpha.SetSmoothing then ringAlpha:SetSmoothing("OUT") end
            if ringAnim.SetScript then
                ringAnim:SetScript("OnFinished", function()
                    if ringTex.SetAlpha then ringTex:SetAlpha(0) end
                    ring:Hide()
                end)
            end
        end
    end
    return ring, ringAnim, ringScale, ringAlpha
end

local function StartRing(holder, rem, lead)
    local dur = math.max(0.05, rem or 0.05)
    local late = dur < (lead or Core.DIM_LIGHTUP_LEAD) - 0.15
    if holder.ring then holder.ring:Show() end
    if holder.ringAnim and holder.ringScale and holder.ringAlpha then
        if holder.ringAnim:IsPlaying() then holder.ringAnim:Stop() end
        if holder.ringScale.SetSmoothing then holder.ringScale:SetSmoothing(late and "NONE" or "IN") end
        local endScale = 1 / Core.RING_SIZE_MULT
        local startAlpha = Core.RING_ALPHA_MIN
        if holder.ring.tex and holder.ring.tex.SetAlpha then holder.ring.tex:SetAlpha(startAlpha) end
        if holder.ringScale.SetScaleFrom then holder.ringScale:SetScaleFrom(1, 1) end
        if holder.ringScale.SetScaleTo then holder.ringScale:SetScaleTo(endScale, endScale) end
        holder.ringScale:SetDuration(dur)
        holder.ringAlpha:SetFromAlpha(startAlpha)
        holder.ringAlpha:SetToAlpha(Core.RING_ALPHA_MAX)
        holder.ringAlpha:SetDuration(dur)
        holder.ringAnim:Play()
    end
end

local function NewBoltRing(button)
    local width, height = button:GetSize()
    local ring, ringAnim, ringScale, ringAlpha = NewRing(button, width, height)
    return { button = button, ring = ring, ringAnim = ringAnim, ringScale = ringScale, ringAlpha = ringAlpha }
end

local function StopRing(holder)
    if holder.ringAnim and holder.ringAnim:IsPlaying() then holder.ringAnim:Stop() end
    if holder.ring then holder.ring:Hide() end
    holder.state = nil
end

local function NewDimMask(button, place)
    local family = families[place]
    local width, height = button:GetSize()
    local clip = CreateFrame("Frame", nil, button, LAYOUT)
    clip:Hide()
    clip:EnableMouse(false)
    clip:SetClipsChildren(true)
    clip:SetSize(width, height)
    clip:SetPoint("CENTER", button, "CENTER", 0, 0)
    local container = NewContainer(clip, family, Core.BAR_GLOW_STEP)
    container:SetPoint("TOPLEFT", clip, "CENTER", -Core.BAR_GLOW_STEP, 0)
    local mask = CreateFrame("Frame", nil, clip, LAYOUT)
    mask:EnableMouse(false)
    mask:SetSize(width, height)
    local c = Core.DIM_COLOUR
    if mask.CreateTexture then
        local tex = mask:CreateTexture(nil, "OVERLAY")
        if tex.SetColorTexture then tex:SetColorTexture(c[1], c[2], c[3], Core.DIM_ALPHA) end
        if tex.SetBlendMode then tex:SetBlendMode("BLEND") end
        if tex.SetAllPoints then
            tex:SetAllPoints(mask)
        else
            tex:SetPoint("TOPLEFT", mask, "TOPLEFT", 0, 0)
            tex:SetPoint("BOTTOMRIGHT", mask, "BOTTOMRIGHT", 0, 0)
        end
        if button.IconMask and tex.AddMaskTexture then pcall(tex.AddMaskTexture, tex, button.IconMask) end
        mask.tex = tex
    end
    local ring, ringAnim, ringScale, ringAlpha = NewRing(button, width, height)
    return { button = button, place = place, clip = clip, container = container, mask = mask,
        ring = ring, ringAnim = ringAnim, ringScale = ringScale, ringAlpha = ringAlpha }
end

local function PlaceDim(dim, native)
    if dim.native == native then return end
    dim.mask:ClearAllPoints()
    if native then
        dim.mask:SetPoint("CENTER", dim.container, "TOPRIGHT", 0, 0)
    else
        dim.mask:SetPoint("CENTER", dim.clip, "CENTER", 0, 0)
    end
    dim.native = native
end

local function WatchDim(dim, on)
    if on then
        dim.container:SetUnit("target")
        dim.container:SetEnabled(true)
        dim.container:UpdateAllAuras()
    else
        dim.container:SetEnabled(false)
    end
    dim.watching = on
end

local function StopDimFade(dim)
    if dim.ringAnim and dim.ringAnim:IsPlaying() then dim.ringAnim:Stop() end
    if dim.ring then dim.ring:Hide() end
end

local function StopDim(dim)
    StopDimFade(dim)
    dim.state = nil
    dim.clip:Hide()
    SetSwipeHidden(dim, false)
    if dim.watching then WatchDim(dim, false) end
end

local function DimPhase(family, place, native, now, cue)
    if HelperOn() and procActive.shadowTrance == true then
        local left = TimeLeft(family, native, now)
        return "dim", left, left, Core.DIM_LIGHTUP_LEAD, true
    end
    if cue and cue.mode == "break" and cue.place == place then
        return "ready", 0, 0, Core.DIM_LIGHTUP_LEAD
    end
    if cue and cue.mode == "prep" and cue.kind == "refresh" and cue.place == place then
        return "lighting", cue.left, cue.left, Core.DIM_LIGHTUP_LEAD, true
    end
    local left, spellKey = TimeLeft(family, native, now)
    if not left then return "dim", nil, nil, Core.DIM_LIGHTUP_LEAD end
    if cue then
        if left > 0 then return "dim", left, left, Core.DIM_LIGHTUP_LEAD end
        return "ready", 0, left, Core.DIM_LIGHTUP_LEAD
    end
    local latency = Game.Latency()
    local trigger
    if HelperOn() and not otherChannel then
        trigger = Core.AddLatency(Core.PresetFlashLead(family.key, spellKey, AdapterPreset()), latency)
    else
        local cast = CastTime(family, spellKey)
        trigger = cast > 0 and Core.AddLatency(cast, latency) or 0
    end
    local lead = Core.DIM_LIGHTUP_LEAD
    local rem = left - trigger
    if rem <= 0 then return "ready", 0, left, lead end
    if rem <= lead then return "lighting", rem, left, lead end
    return "dim", rem, left, lead
end

local function TraceChannelCue(cue)
    if not trace then return end
    if not cue then
        lastTraceChan = nil
        return
    end
    local fam = cue.family or (cue.place and families[cue.place] and families[cue.place].key)
        or (cue.kind == "bolt" and "shadowTrance") or ""
    local key = tostring(cue.mode) .. "|" .. fam .. "|" .. tostring(cue.place or "") .. "|" .. tostring(cue.at or "")
    if key == lastTraceChan then return end
    lastTraceChan = key
    EmitTrace("ROT_CHAN", cue.mode or "", fam, wrackStart or "", wrackEnd or "", wrackGcdEnd or "",
        cue.at or "", Game.Latency())
end

local function TraceChoice(mode, choice, place, native, now)
    if not trace then return end
    local fam = place and families[place]
    local famKey = fam and fam.key or (choice == "bolt" and "shadowTrance" or (choice == "wrack" and "wrack" or ""))
    local key = tostring(mode) .. "|" .. tostring(choice) .. "|" .. famKey .. "|" .. tostring(native)
    if key == lastTraceChoice then return end
    lastTraceChoice = key
    local left, spellKey, lead
    if fam then
        left, spellKey = TimeLeft(fam, native, now)
        if mode == "helper" then
            lead = Core.AddLatency(Core.PresetFlashLead(fam.key, spellKey, AdapterPreset()), Game.Latency())
        elseif left then
            local cast = CastTime(fam, spellKey)
            lead = cast > 0 and Core.AddLatency(cast, Game.Latency()) or 0
        end
    end
    EmitTrace("ROT_CHOICE", choice or "none", famKey, spellKey or "", left or "", lead or "", Game.Latency(),
        native and 1 or 0)
end

local function RefreshDims(native, now, cue, resync)
    local target = TargetOk() and not demoSet and not previewAll
    for _, dim in ipairs(dimShown) do
        local family = families[dim.place]
        if not target or not family or Skipped(dim.place) then
            StopDim(dim)
            if trace and family and lastTraceDims[family.key] ~= nil then
                lastTraceDims[family.key] = nil
                EmitTrace("ROT_DIM", family.key, "off", "", "")
            end
        else
            local phase, rem, left, lead, held = DimPhase(family, dim.place, native, now, cue)
            if not native and not (held and phase == "dim") and IsOn(family) ~= true then phase = "ready" end
            if trace and lastTraceDims[family.key] ~= phase then
                lastTraceDims[family.key] = phase
                EmitTrace("ROT_DIM", family.key, phase, rem or "", left or "")
            end
            if phase == "ready" then
                local wasDimmed = dim.state == "dim" or dim.state == "lighting"
                StopDimFade(dim)
                dim.clip:Hide()
                SetSwipeHidden(dim, false)
                if dim.watching then WatchDim(dim, false) end
                dim.state = "ready"
                if wasDimmed then PlayBling(dim.button) end
            elseif phase == "lighting" then
                if native and not held then
                    PlaceDim(dim, true)
                    if not dim.watching or resync then WatchDim(dim, true) end
                else
                    if dim.watching then WatchDim(dim, false) end
                    PlaceDim(dim, false)
                end
                dim.clip:Show()
                SetSwipeHidden(dim, false)
                if dim.state ~= "lighting" then
                    dim.state = "lighting"
                    StartRing(dim, rem, lead)
                end
            else
                if native and not held then
                    PlaceDim(dim, true)
                    if not dim.watching or resync then WatchDim(dim, true) end
                else
                    if dim.watching then WatchDim(dim, false) end
                    PlaceDim(dim, false)
                end
                if dim.state ~= "dim" then
                    StopDimFade(dim)
                    dim.state = "dim"
                end
                dim.clip:Show()
                SetSwipeHidden(dim, (not native) or held or (left ~= nil and left > 0))
            end
        end
    end
end

local function RefreshBoltRings(cue)
    local wanted = cue and cue.mode == "prep" and cue.kind == "bolt" and TargetOk() and not demoSet and not previewAll
    for _, holder in ipairs(boltRings) do
        if wanted then
            if holder.state ~= "lighting" then
                holder.state = "lighting"
                StartRing(holder, cue.left, Core.DIM_LIGHTUP_LEAD)
            end
        elseif holder.state then
            StopRing(holder)
        end
    end
end

local function BoltFirst(cue)
    return HelperOn() and TargetOk() and procActive.shadowTrance == true
        and (demoSet or not channelling or (cue ~= nil and cue.mode == "break"))
end

local function RefreshRotation(cue)
    if previewAll then
        local showWrack = HelperOn()
        for _, glow in ipairs(rotShown) do
            if glow.watching then Watch(glow, false) end
            Place(glow, false)
            local on = showWrack and glow.kind == "wrack"
            glow.alert:SetShown(on)
            glow.clip:SetShown(on)
            if on then Play(glow, true) else ResetLit(glow) end
        end
        BarHighlight.choice = nil
        return
    end
    local active = HelperOn() and TargetOk()
    local native = not demoSet and (Game.InCombat() or nativeRequired)
    local choice, soon
    local now = Now()
    local boltFirst = BoltFirst(cue)
    if active then
        soon = not demoSet and SoonPlace(native, now) or nil
        local missing
        if demoSet then missing = DemoNextPlace() elseif not native then missing = NextPlace() end
        choice = Core.RotationChoice({ channelling = not demoSet and channelling and not boltFirst or false,
            missing = missing, soon = soon, bolt = procActive.shadowTrance == true })
        if not demoSet then TraceChoice("helper", choice, choice == "refresh" and soon or missing, native, now) end
    elseif trace and not demoSet and HelperOn() then
        TraceChoice("helper", nil, nil, native, now)
    end
    for _, glow in ipairs(rotShown) do
        if active and native then
            if not glow.watching then Watch(glow, true) end
        elseif glow.watching then
            Watch(glow, false)
        end
        Place(glow, native and not (boltFirst and glow.kind == "bolt"))
        local on = choice ~= nil and glow.kind == choice and (choice ~= "refresh" or glow.place == soon)
        glow.alert:SetShown(on)
        glow.clip:SetShown(on)
        if on then Play(glow, true) else ResetLit(glow) end
    end
    BarHighlight.choice = choice
end

local Refresh

local function Tick()
    local native = Game.InCombat() or nativeRequired
    local now = Now()
    local cue
    if HelperOn() then
        if channelling and TargetOk() then
            cue = ChannelPlan(native, now)
            TraceChannelCue(cue)
            local mode = cue and cue.mode or nil
            if mode ~= channelMode then
                Refresh()
                return
            end
        else
            RefreshRotation()
        end
    elseif TargetOk() then
        if EarlyPlace(native, now) ~= earlyPlace then
            BarHighlight.Redraw()
            return
        end
    end
    RefreshDims(native, now, cue)
    RefreshBoltRings(cue)
end

local function UpdateTicker()
    local glowing = shown
    if HelperOn() then glowing = rotShown end
    local wanted = not demoSet and not previewAll and TargetOk() and (#glowing > 0 or #dimShown > 0)
    if wanted and not rotationTicker and C_Timer and C_Timer.NewTicker then
        rotationTicker = C_Timer.NewTicker(0.1, Tick)
    elseif not wanted and rotationTicker then
        rotationTicker:Cancel()
        rotationTicker = nil
    end
end

local function NewProcGlow(button, key)
    local width, height = button:GetSize()
    local alert = CreateFrame("Frame", nil, button, "ActionButtonSpellAlertTemplate")
    alert:EnableMouse(false)
    alert:SetSize(width * Core.BAR_GLOW_SIZE, height * Core.BAR_GLOW_SIZE)
    alert:SetPoint("CENTER", button, "CENTER", 0, 0)
    alert:Hide()
    return { button = button, key = key, alert = alert }
end

local function RefreshProcs()
    local enabled = AdapterEnabled()
    local helper = HelperOn()
    local channel = not demoSet and not previewAll and channelling
    for _, glow in ipairs(procShown) do
        local allowed
        if type(config.procGlowEnabled) == "function" then
            allowed = config.procGlowEnabled(glow.key) == true
        else
            allowed = enabled
        end
        local suppressed = not previewAll and helper and (channel or glow.key == "shadowTrance")
        local on = allowed and procOn[glow.key] == true and not suppressed
        glow.alert:SetShown(on)
        if on then Play(glow, true) else ResetLit(glow) end
    end
end

function BarHighlight.SetProcs(state, active)
    procOn, procActive = {}, {}
    for key in pairs(PROC_SPELLS) do
        procOn[key] = state and state[key] == true or nil
        procActive[key] = active and active[key] == true or nil
    end
    BarHighlight.Redraw()
end

function BarHighlight.RefreshImmunity()
    if ReadTargetImmunity() then BarHighlight.RefreshSoon() end
end

function BarHighlight.RefreshSoon()
    if Refresh then Refresh() end
end

Refresh = function(resync)
    local target = TargetOk()
    local native = not demoSet and (Game.InCombat() or nativeRequired)
    local now = Now()
    local nextPlace
    earlyPlace = nil
    if target then
        earlyPlace = EarlyPlace(native, now)
        if demoSet then nextPlace = DemoNextPlace() elseif not native then nextPlace = NextPlace(earlyPlace) end
    end
    local cue = ChannelPlan(native, now)
    TraceChannelCue(cue)
    channelMode = cue and cue.mode or nil
    if trace and not demoSet and not HelperOn() then
        if target then
            TraceChoice("basic", earlyPlace and "early" or (nextPlace and "missing" or "none"),
                earlyPlace or nextPlace, native, now)
        else
            TraceChoice("basic", nil, nil, native, now)
        end
    end
    local wrackHold = cue ~= nil and cue.mode ~= "break"
    if type(config.onWrackChannel) == "function" then
        config.onWrackChannel(wrackHold)
    end
    local preview = previewAll and AdapterEnabled()
    local hold = wrackHold or BoltFirst(cue)
    for _, glow in ipairs(shown) do
        if preview then
            if glow.watching then Watch(glow, false) end
            Place(glow, false)
            glow.alert:Show()
            glow.clip:Show()
            Play(glow, true)
        elseif not target then
            Stop(glow)
        elseif native then
            Place(glow, true, glow.place == earlyPlace)
            if not glow.watching or resync then Watch(glow, true) end
            local blocked = hold or Skipped(glow.place) or (earlyPlace ~= nil and glow.place > earlyPlace)
            glow.alert:Show()
            glow.clip:SetShown(not blocked)
            if not blocked then Play(glow, false) else ResetLit(glow) end
        else
            if glow.watching then Watch(glow, false) end
            Place(glow, false)
            local on = glow.place == nextPlace and not hold
            glow.alert:SetShown(on)
            glow.clip:SetShown(on)
            if on then Play(glow, true) else ResetLit(glow) end
        end
    end
    if resync then
        for _, glow in ipairs(rotShown) do
            if glow.watching then Watch(glow, true) end
        end
    end
    RefreshProcs()
    RefreshRotation(cue)
    RefreshDims(native, now, cue, resync)
    RefreshBoltRings(cue)
    UpdateTicker()
end

function BarHighlight.Redraw() Refresh() end

local function Scan()
    scanPending = false
    local wanted, missed, procWanted, rotWanted, dimWanted, boltWanted = {}, false, {}, {}, {}, {}
    local helper = HelperOn()
    local allKeys = {}
    for i, family in ipairs(families) do allKeys[i] = family.key end
    allKeys = table.concat(allKeys, ",")
    local function Helper(button, kind, place)
        local id = (button:GetName() or tostring(button)) .. "|" .. kind .. "|" .. (place or 0) .. "|" .. allKeys
        local glow = rotGlows[id]
        if not glow then
            local ok, made = pcall(NewGlow, button, place or 0, true)
            if ok then
                made.kind = kind
                glow = made
                rotGlows[id] = glow
            else
                missed = true
            end
        end
        if glow then rotWanted[glow] = true end
    end
    for _, button in ipairs(ns.ActionButtons.Bar()) do
        local spell = ActionSpell(ns.ActionButtons.Slot(button))
        if helper and spell then
            if WRACK_IDS[spell] then Helper(button, "wrack") end
            if procIds[spell] == "shadowTrance" then
                Helper(button, "bolt")
                local id = button:GetName() or tostring(button)
                local holder = boltRingFrames[id]
                if not holder then
                    local ok, made = pcall(NewBoltRing, button)
                    if ok then holder = made; boltRingFrames[id] = made else missed = true end
                end
                if holder then boltWanted[holder] = true end
            end
            local place = PlaceOfSpell(spell)
            if place then Helper(button, "refresh", place) end
        end
        local proc = spell and procIds[spell]
        if proc then
            local id = (button:GetName() or tostring(button)) .. "|" .. proc
            local ok, made = true, procGlows[id]
            if not made then ok, made = pcall(NewProcGlow, button, proc) end
            if ok then
                procGlows[id] = made
                procWanted[made] = true
            end
        end
        local place = spell and PlaceOfSpell(spell)
        if place then
            local dimId = (button:GetName() or tostring(button)) .. "|" .. place .. "|" .. families[place].key
            local dim = dimGlows[dimId]
            if not dim then
                local ok, made = pcall(NewDimMask, button, place)
                if ok then
                    dim = made
                    dimGlows[dimId] = dim
                else
                    missed = true
                end
            end
            if dim then dimWanted[dim] = true end
            local keys = {}
            for i = 1, place do keys[i] = families[i].key end
            local id = (button:GetName() or tostring(button)) .. "|" .. place .. "|" .. table.concat(keys, ",")
            local glow = glows[id]
            if not glow then
                local ok, made = pcall(NewGlow, button, place)
                if ok then
                    glow = made
                    glows[id] = glow
                else
                    missed = true
                end
            end
            if glow then wanted[glow] = true end
        end
    end
    for _, glow in ipairs(shown) do
        if not wanted[glow] then Stop(glow) end
    end
    shown = {}
    for _, glow in pairs(glows) do
        if wanted[glow] then shown[#shown + 1] = glow end
    end
    table.sort(shown, function(a, b) return a.place < b.place end)
    for _, glow in ipairs(procShown) do
        if not procWanted[glow] then
            ResetLit(glow)
            glow.alert:Hide()
        end
    end
    procShown = {}
    for glow in pairs(procWanted) do procShown[#procShown + 1] = glow end
    for _, glow in ipairs(rotShown) do
        if not rotWanted[glow] then Stop(glow) end
    end
    rotShown = {}
    for glow in pairs(rotWanted) do rotShown[#rotShown + 1] = glow end
    for _, dim in ipairs(dimShown) do
        if not dimWanted[dim] then StopDim(dim) end
    end
    dimShown = {}
    for dim in pairs(dimWanted) do dimShown[#dimShown + 1] = dim end
    for _, holder in ipairs(boltRings) do
        if not boltWanted[holder] then StopRing(holder) end
    end
    boltRings = {}
    for holder in pairs(boltWanted) do boltRings[#boltRings + 1] = holder end
    RefreshProcs()
    BarHighlight.retry = missed
    Refresh(true)
end

local function ScanSoon()
    if scanPending then return end
    scanPending = true
    C_Timer.After(0, Scan)
end

local function LoadLengths()
    for _, family in ipairs(families) do
        for _, spell in ipairs(family.spells) do
            local id = Core.HighestKnown(spell.ranks, Knows)
            if id then DebuffLength(id, family) end
        end
    end
end

function BarHighlight.Rebuild()
    if not initialized then return end
    ReadFamilies()
    LoadLengths()
    UpdateReadability()
    Scan()
end

function BarHighlight.SetDemoSet(set)
    demoSet = set
    if initialized then Refresh(true) end
end

function BarHighlight.SetPreview(on)
    local next = on == true
    if previewAll == next then return end
    previewAll = next
    if initialized then Refresh(true) end
end

function BarHighlight.Configure(adapter)
    config = type(adapter) == "table" and adapter or {}
end

function BarHighlight.SetTrace(fn)
    trace = type(fn) == "function" and fn or nil
    lastTraceChoice, lastTraceChan = nil, nil
    lastTraceDims = {}
end

function BarHighlight.HelperOn() return HelperOn() end
function BarHighlight.PresetKey() return AdapterPreset() end
function BarHighlight.Shown() return shown end
function BarHighlight.ProcShown() return procShown end
function BarHighlight.HelperShown() return rotShown end
function BarHighlight.DimShown() return dimShown end
function BarHighlight.BoltRings() return boltRings end
function BarHighlight.BlingOf(button) return blingFrames[button] end

function BarHighlight.Report()
    local Text = ns.Text or {}
    local native = Game.InCombat() or nativeRequired
    local now, latency = Now(), Game.Latency()
    local helper, preset = HelperOn(), AdapterPreset()
    local lit = {}
    for _, glow in ipairs(rotShown) do
        if glow.clip.IsShown and glow.clip:IsShown() then
            lit[#lit + 1] = glow.kind .. ":" .. ((glow.button.GetName and glow.button:GetName()) or "?")
        end
    end
    for _, dim in ipairs(dimShown) do
        if dim.clip.IsShown and dim.clip:IsShown() then
            lit[#lit + 1] = "dim:" .. ((dim.button.GetName and dim.button:GetName()) or "?")
        end
    end
    local chanState = channelling and (channelMode or "true") or "false"
    local stateFmt = Text.HELPER_REPORT_STATE
        or "Helper on %s (wrack %s, target %s, combat %s, native %s, channel %s, bolt %s, choice %s, glows %d, tick %s, lat %.2f, preset %s)"
    local dotFmt = Text.HELPER_REPORT_DOT or "  %s: left %s (%s), lead %.2f"
    local lastFmt = Text.HELPER_REPORT_LAST or "Last cast %s, guid %s, lit [%s]"
    local lines = { string.format(stateFmt, tostring(helper), tostring(wrackKnown), tostring(TargetOk()),
        tostring(Game.InCombat()), tostring(nativeRequired), chanState, tostring(procActive.shadowTrance == true),
        tostring(BarHighlight.choice), #rotShown, tostring(rotationTicker ~= nil), latency, tostring(preset)) }
    for _, family in ipairs(families) do
        local left, spellKey, source = TimeLeft(family, native, now)
        local lead = Core.PresetFlashLead(family.key, spellKey, helper and preset or false)
        lines[#lines + 1] = string.format(dotFmt, family.key, left and string.format("%.2f", left) or "-",
            source or "-", Core.AddLatency(lead, latency))
    end
    lines[#lines + 1] = string.format(lastFmt, tostring(lastCast), tostring(BarHighlight.TargetKey()), table.concat(lit, " "))
    return lines
end

function BarHighlight.Init(adapter)
    BarHighlight.Configure(adapter)
    if not initialized then
        initialized = true
        if ns.ImmuneList then
            ns.ImmuneList.Init()
            ns.ImmuneList.SetWanted(function()
                return type(config.immuneNamed) == "function" and config.immuneNamed() == true
            end)
            ns.ImmuneList.OnName(function(name)
                BarHighlight.targetName = name
                if trace then EmitTrace("ROT_TARGET", "whisper", "late") end
                if ReadTargetImmunity() then BarHighlight.RefreshSoon() end
            end)
        end
        if C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") end
        eventsFrame = CreateFrame("Frame")
        for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "ADDON_RESTRICTION_STATE_CHANGED",
            "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED",
            "UPDATE_BONUS_ACTIONBAR", "SPELLS_CHANGED" }) do
            eventsFrame:RegisterEvent(event)
        end
        for _, event in ipairs({ "UNIT_AURA", "UNIT_FLAGS", "UNIT_FACTION", "UNIT_HEALTH", "UNIT_COMBAT" }) do
            eventsFrame:RegisterUnitEvent(event, "target")
        end
        eventsFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
        eventsFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
        for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED",
            "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
            "UNIT_SPELLCAST_CHANNEL_UPDATE" }) do
            eventsFrame:RegisterUnitEvent(event, "player")
        end
        BarHighlight.sentCasts = {}
        local alive
        eventsFrame:SetScript("OnEvent", function(_, event, unit, second, spellID, fourth, school)
            if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
                if type(unit) == "string" then
                    immuneGuids[unit] = nil
                    estimates[unit] = nil
                end
            elseif event == "UNIT_COMBAT" then
                if OnTargetCombat(second, school) then Refresh() end
            elseif event == "UNIT_SPELLCAST_SENT" then
                if type(spellID) == "string" and not IsSecret(spellID)
                    and type(fourth) == "number" and not IsSecret(fourth) and PlaceOfSpell(fourth) then
                    BarHighlight.sentCasts[spellID] = { key = BarHighlight.TargetKey(), serial = targetSerial }
                end
            elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
                if type(second) == "string" and not IsSecret(second) and BarHighlight.sentCasts then
                    BarHighlight.sentCasts[second] = nil
                end
            elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
                OnCast(spellID, second)
                Tick()
            elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
                if UpdateWrackEnd() then Refresh() end
            elseif event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
                local wrack = type(spellID) == "number" and not IsSecret(spellID) and WRACK_IDS[spellID] == true
                local now = event == "UNIT_SPELLCAST_CHANNEL_START" and wrack
                local other = event == "UNIT_SPELLCAST_CHANNEL_START" and not wrack
                if other ~= otherChannel then
                    otherChannel = other
                    if not (now ~= channelling and (wrack or not now)) then Refresh() end
                end
                if now ~= channelling and (wrack or not now) then
                    channelling = now
                    if now then
                        ReadWrackChannel()
                    else
                        wrackStart, wrackEnd, wrackGcdEnd, channelMode = nil, nil, nil, nil
                        wrackEnds = {}
                        if trace then
                            lastTraceChan = nil
                            EmitTrace("ROT_CHAN", "stop", "", "", "", "", "", Game.Latency())
                        end
                    end
                    Refresh()
                end
            elseif event == "PLAYER_ENTERING_WORLD" then
                BarHighlight.ForgetImmune()
                estimates = {}
                BarHighlight.sentCasts = {}
                BarHighlight.CacheTargetName()
                ReadTargetImmunity()
                BarHighlight.Rebuild()
            elseif event == "SPELLS_CHANGED" then
                BarHighlight.Rebuild()
            elseif event == "PLAYER_TARGET_CHANGED" then
                local key = BarHighlight.TargetKey()
                targetSerial = targetSerial + 1
                BarHighlight.ForgetImmune("target")
                if ns.ImmuneList then ns.ImmuneList.TargetChanged() end
                BarHighlight.CacheTargetName()
                if trace then
                    EmitTrace("ROT_TARGET", ns.ImmuneList and ns.ImmuneList.NameSource() or "", TargetGuid() and "id" or "noid",
                        BarHighlight.TargetPlate() or "", #BarHighlight.TargetImmuneKeys(), Game.InCombat() and 1 or 0)
                end
                estimates.target = key and estimates[key] and Core.Copy(estimates[key]) or nil
                wrackEnds = {}
                alive = Plain(UnitIsDeadOrGhost, "target") == false
                ReadTargetImmunity()
                Refresh(true)
            elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
                C_Timer.After(0, function()
                    UpdateReadability()
                    Refresh(true)
                end)
            elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
                if event == "PLAYER_REGEN_DISABLED" then previewAll = false end
                if event == "PLAYER_REGEN_ENABLED" then
                    PruneEstimates()
                    BarHighlight.sentCasts = {}
                end
                if event == "PLAYER_REGEN_ENABLED" and BarHighlight.retry then
                    Scan()
                else
                    Refresh(true)
                end
            elseif event == "ACTIONBAR_SLOT_CHANGED" or event == "ACTIONBAR_PAGE_CHANGED"
                or event == "UPDATE_BONUS_ACTIONBAR" then
                ScanSoon()
            elseif event == "UNIT_HEALTH" then
                local now = Plain(UnitIsDeadOrGhost, "target") == false
                if now ~= alive then
                    alive = now
                    Refresh()
                end
            elseif event == "UNIT_AURA" then
                if not (Game.InCombat() or nativeRequired) then Refresh() end
            else
                Refresh()
            end
        end)
        ns.ActionButtons.OnChange(ScanSoon)
    end
    BarHighlight.Rebuild()
end
