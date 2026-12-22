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
local Core, Game, Text = ns.Core, ns.Game, ns.Text
local Plain, IsSecret, InCombat, SpellName = Game.Plain, Game.IsSecret, Game.InCombat, Game.SpellName

local TargetDebuffs = {}
ns.TargetDebuffs = TargetDebuffs

local ICON_SIZE = Core.TARGET_DEBUFF_ICON
local ICON_STEP = ICON_SIZE + Core.TARGET_DEBUFF_GAP
local FILTER = "HARMFUL|PLAYER"
local ICON_INSET = Core.MENU_ICON_INSET * ICON_SIZE / Core.MENU_ITEM_SIZE
local ROW_STEP = ICON_SIZE + Core.TARGET_BAR_GAP
local BAR_GAP = 2
local TIME_FONT = ns.Durations.TimeFont(Core.TARGET_DEBUFF_TIME_SIZE)
local BAR_FONT = ns.Media.Font("GameFontHighlightSmall", nil, true)
local KEY_FONT = ns.Durations.TimeFont(Core.TARGET_DEBUFF_KEY_SIZE)

local PROBE_WIDTH = ICON_SIZE + BAR_GAP + Core.TargetBarLength(Core.BAR_WIDTH_MAX)

local frame, header, overlay, shade, titleHolder, handle
local slots = {}
local slotsByFamily = {}
local allSlots = { persistent = {}, bars = {} }
local dueFamilies = {}
local nextSlotId = 0
local slotById = {}

local lastCombatEnd
local targetAlive
local graceTimer
local pendingRebuild = false
local pendingCombatUpdate = false
local pendingBindRefresh = false
local keysDirtyInFight = false
local dragging = false
local placing = false

local castHistory = {}
local barWrackChannel = false
local localWrackChannel = false
local barSiphonImmune = false
local lastDotFamily, lastDotAt
local immuneGuids = {}
local pendingImmuneAt
local targetName
local savedFamilies = {}
local lastDotName
local lastMark
local immuneHold
local recastWatch
local targetSerial = 0
local previewOn = false

local HAS_SIPHON = type(Core.SPELLS.siphonLife) == "table" and #Core.SPELLS.siphonLife > 0
local WRACK_IDS = Core.SPELLS.wrack and Core.SpellIdSet({ "wrack" }) or {}

local function Now() return type(GetTime) == "function" and GetTime() or 0 end
local function Knows(id) return id and Plain(C_SpellBook.IsSpellKnown, id) == true or false end
local function KnowsFamily(id) return Knows(id) or (id and Plain(IsPlayerSpell, id) == true or false) end

local function Settings()
    return ns.db and ns.db.timers and ns.db.timers.targetReminder or Core.DEFAULTS.timers.targetReminder
end

local function IsEnabled()
    local cfg = Settings()
    return cfg.on ~= false and Core.TargetUsesButtons(cfg.mode)
end

local function Mode()
    return Core.TargetDebuffModeOrDefault(Settings().mode) == "bars" and "bars" or "persistent"
end

local function IsClickable()
    local cfg = Settings()
    return cfg.clickable ~= false
end

local function ShowKeybinds()
    local cfg = Settings()
    return cfg.showKeybinds ~= false
end

local function IsWrackHeld()
    return Core.FEATURES.wrackHelper == true and (barWrackChannel or localWrackChannel)
end

local function TargetPlate()
    for i = 1, 40 do
        local token = "nameplate" .. i
        if Plain(UnitExists, token) == true and Plain(UnitIsUnit, token, "target") == true then return token end
    end
    return nil
end

local function HoldImmune()
    immuneHold = { serial = targetSerial, till = GetTime() + Core.ITEM_IMMUNE_HOLD }
end

local function ImmuneHeld()
    return immuneHold ~= nil and immuneHold.serial == targetSerial and GetTime() <= immuneHold.till
end

local function ImmuneKey()
    return Plain(UnitGUID, "target") or TargetPlate() or "target"
end

local function TargetImmuneKeys()
    return Core.ImmuneKeys(Plain(UnitGUID, "target"), targetName)
end

local function ReadSavedImmunity(rename)
    if rename then
        local name
        if ns.ImmuneList then name = ns.ImmuneList.TargetName() else name = Plain(UnitName, "target") end
        targetName = type(name) == "string" and name ~= "" and name or nil
    end
    local new = Core.ImmuneKnown(ns.Shared(), TargetImmuneKeys())
    local changed = false
    for family in pairs(new) do if not savedFamilies[family] then changed = true end end
    for family in pairs(savedFamilies) do if not new[family] then changed = true end end
    savedFamilies = new
    return changed
end

local function IsImmuneNow(familyKey)
    if familyKey == "siphonLife" then
        if not HAS_SIPHON then return false end
        if barSiphonImmune then return true end
        if Plain(UnitExists, "target") == true and type(UnitCreatureType) == "function" then
            local ok, _, typeID = pcall(UnitCreatureType, "target")
            if ok and not IsSecret(typeID) and typeID and Core.SIPHON_IMMUNE_TYPES and Core.SIPHON_IMMUNE_TYPES[typeID] then
                return true
            end
        end
    end
    if savedFamilies[familyKey] then return true end
    local mem = immuneGuids[ImmuneKey()]
    return mem ~= nil and mem[familyKey] == true
end

function TargetDebuffs.IsImmune(familyKey) return IsImmuneNow(familyKey) end

local function HasLivingHostileTarget()
    if Plain(UnitExists, "target") ~= true then return false end
    if Plain(UnitIsDeadOrGhost, "target") == true then return false end
    return Plain(UnitCanAttack, "player", "target") == true
end

local function TargetHistoryKey()
    local guid = Plain(UnitGUID, "target")
    return guid or "target"
end

local function Inside(region, parent, inset)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -inset)
    region:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset)
end

local BLIZZARD_BAR_COMMANDS = {
    { prefix = "ActionButton", cmd = "ACTIONBUTTON" },
    { prefix = "MultiBarBottomLeftButton", cmd = "MULTIACTIONBAR1BUTTON" },
    { prefix = "MultiBarBottomRightButton", cmd = "MULTIACTIONBAR2BUTTON" },
    { prefix = "MultiBarRightButton", cmd = "MULTIACTIONBAR3BUTTON" },
    { prefix = "MultiBarLeftButton", cmd = "MULTIACTIONBAR4BUTTON" },
    { prefix = "MultiBar5Button", cmd = "MULTIACTIONBAR5BUTTON" },
    { prefix = "MultiBar6Button", cmd = "MULTIACTIONBAR6BUTTON" },
    { prefix = "MultiBar7Button", cmd = "MULTIACTIONBAR7BUTTON" },
}

local function ActionText(slot)
    local reader = C_ActionBar and C_ActionBar.GetActionText or GetActionText
    return type(reader) == "function" and Plain(reader, slot) or nil
end

local function BindingTextFor(command)
    if type(command) ~= "string" or command == "" then return nil end
    local bound = type(GetBindingKey) == "function" and Plain(GetBindingKey, command) or nil
    if type(bound) ~= "string" or bound == "" then return nil end
    local text = type(GetBindingText) == "function" and Plain(GetBindingText, bound, 1) or bound
    return Core.ShortBindingText(text or bound)
end

local function ButtonBindingText(button)
    if type(button.GetHotkey) == "function" then
        local ok, hk = pcall(button.GetHotkey, button)
        if ok and not IsSecret(hk) and type(hk) == "string" and hk ~= "" then
            local short = Core.ShortBindingText(hk)
            if short then return short end
        end
    end
    local cmd = button.commandName or button.bindingAction
    if type(cmd) == "string" then
        local short = BindingTextFor(cmd)
        if short then return short end
    end
    local name = type(button.GetName) == "function" and button:GetName() or nil
    if type(name) == "string" then
        for _, bar in ipairs(BLIZZARD_BAR_COMMANDS) do
            local index = name:match("^" .. bar.prefix .. "(%d+)$")
            if index then
                local short = BindingTextFor(bar.cmd .. index)
                if short then return short end
            end
        end
        local clickShort = BindingTextFor("CLICK " .. name .. ":LeftButton")
        if clickShort then return clickShort end
    end
    local hotkey = button.HotKey
    if type(hotkey) == "table" and type(hotkey.GetText) == "function" then
        local ok, text = pcall(hotkey.GetText, hotkey)
        if ok and not IsSecret(text) and type(text) == "string" then
            local short = Core.ShortBindingText(text)
            if short then return short end
        end
    end
    return nil
end

local function SpellMatchesCastKey(spellID, castKey)
    if type(spellID) ~= "number" or IsSecret(spellID) then return false end
    if castKey == "searingPain" then
        local spName = SpellName(Core.SEARING_PAIN)
        local idName = SpellName(spellID)
        return spName ~= nil and idName == spName
    end
    local ranks = Core.SPELLS[castKey]
    if type(ranks) ~= "table" then return false end
    for _, id in ipairs(ranks) do
        if id == spellID then return true end
    end
    return false
end

local NOG_BINDABLE_KEYS = {
    baneOfAgony = true,
    curseOfWeakness = true,
    curseOfExhaustion = true,
}

local function MacroNamesSpell(macroIndex, castKey)
    if type(GetMacroBody) ~= "function" then return false end
    local body = Plain(GetMacroBody, macroIndex)
    if type(body) ~= "string" or body == "" then return false end
    local names = {}
    if castKey == "searingPain" then
        names[1] = SpellName(Core.SEARING_PAIN)
    else
        for _, id in ipairs(Core.SPELLS[castKey] or {}) do names[#names + 1] = SpellName(id) end
    end
    for line in string.gmatch(string.lower(body), "[^\r\n]+") do
        if string.find(line, "^%s*/cast") or string.find(line, "^%s*/use") or string.find(line, "^%s*/castsequence") then
            for _, name in ipairs(names) do
                if name and string.find(line, string.lower(name), 1, true) then return true end
            end
        end
    end
    return false
end

local runButtons, runSlots

local function BarButtons()
    return runButtons or ns.ActionButtons.Bar()
end

local function ActionInfo(slot)
    local cached = runSlots and runSlots[slot]
    if cached then return cached[1], cached[2], cached[3], cached[4] end
    local ok, kind, id, sub = pcall(GetActionInfo, slot)
    if runSlots then runSlots[slot] = { ok, kind, id, sub } end
    return ok, kind, id, sub
end

local function ResolveKeybind(familyKey, castKey, spellID)
    if not castKey then return nil end

    if ns.Bindings and ns.Bindings.Command then
        if NOG_BINDABLE_KEYS[castKey] then
            local text = BindingTextFor(ns.Bindings.Command(castKey))
            if text then return text end
        end
        if familyKey == "bane" then
            local text = BindingTextFor(ns.Bindings.Command("lastBane"))
            if text then return text end
        end
    end

    if ns.ActionButtons and ns.ActionButtons.Bar then
        for _, button in ipairs(BarButtons()) do
            local slot = ns.ActionButtons.Slot(button)
            if type(slot) == "number" and not IsSecret(slot) and type(GetActionInfo) == "function" then
                local ok, kind, id, sub = ActionInfo(slot)
                if ok and not IsSecret(kind) then
                    local matched = false
                    if kind == "spell" then
                        matched = SpellMatchesCastKey(id, castKey)
                    elseif kind == "macro" then
                        local macroName = ActionText(slot)
                        local macroSpell = type(GetMacroSpell) == "function" and Plain(GetMacroSpell, id) or nil
                        if sub == "spell" and SpellMatchesCastKey(id, castKey) then
                            matched = true
                        elseif macroSpell and SpellMatchesCastKey(macroSpell, castKey) then
                            matched = true
                        else
                            local index = macroName and type(GetMacroIndexByName) == "function"
                                and Plain(GetMacroIndexByName, macroName) or nil
                            if type(index) == "number" and index > 0 and MacroNamesSpell(index, castKey) then
                                matched = true
                            end
                        end
                        if not matched then
                            local macroKey = macroName and Core.MacroKeyOfName(macroName) or nil
                            if macroKey and macroKey == castKey then
                                matched = true
                                if ns.Bindings and ns.Bindings.Command then
                                    local nogText = BindingTextFor(ns.Bindings.Command(macroKey))
                                    if nogText then return nogText end
                                end
                            end
                        end
                    end
                    if matched then
                        local text = ButtonBindingText(button)
                        if text then return text end
                    end
                end
            end
        end
    end

    if type(GetNumMacros) == "function" and type(GetMacroInfo) == "function" then
        local counted, general, personal = pcall(GetNumMacros)
        if counted and type(general) == "number" and type(personal) == "number"
            and not IsSecret(general) and not IsSecret(personal) then
            local function Scan(first, last)
                for index = first, last do
                    local name = Plain(GetMacroInfo, index)
                    if type(name) == "string" and name ~= "" and MacroNamesSpell(index, castKey) then
                        local text = BindingTextFor("MACRO " .. name)
                        if text then return text end
                    end
                end
            end
            local text = Scan(1, general) or Scan(121, 120 + personal)
            if text then return text end
        end
    end

    local spellName = spellID and SpellName(spellID)
    if not spellName and castKey == "searingPain" then
        spellName = SpellName(Core.SEARING_PAIN)
    end
    if spellName then
        local text = BindingTextFor("SPELL " .. spellName)
        if text then return text end
    end
    return nil
end

local function PositionFrame()
    if not frame then return end
    local cfg = Settings()
    local def = Core.DEFAULTS.timers.targetReminder
    local scale = Core.ClampScale(cfg.scale) / Core.TargetScaleBase(cfg.mode)
    frame:SetScale(scale)
    if titleHolder then titleHolder:SetScale(1 / scale) end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER",
        Core.ClampTargetOffset(cfg.x, def.x) / scale,
        Core.ClampTargetOffset(cfg.y, def.y) / scale)
end

local function StopDrag()
    if not dragging then return end
    frame:StopMovingOrSizing()
    dragging = false
    ns.Align.Finish()
    local x, y = frame:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if not (Core.IsNumber(x) and Core.IsNumber(y) and Core.IsNumber(cx) and Core.IsNumber(cy)) then return end
    local cfg = Settings()
    local scale = Core.ClampScale(cfg.scale) / Core.TargetScaleBase(cfg.mode)
    cfg.x = Core.ClampTargetOffset(math.floor(x * scale - cx + 0.5))
    cfg.y = Core.ClampTargetOffset(math.floor(y * scale - cy + 0.5))
    PositionFrame()
end

local fadeDriver, fadeTarget

local function SetDisplayAlpha(target)
    fadeTarget = target
    local from = header:GetAlpha()
    if not (ns.AnimationsOn and ns.AnimationsOn()) or not header:IsShown() or math.abs(from - target) < 0.005 then
        if fadeDriver then fadeDriver:SetScript("OnUpdate", nil) end
        header:SetAlpha(target)
        return
    end
    fadeDriver = fadeDriver or CreateFrame("Frame")
    local step = (target - from) / Core.TARGET_FADE_SECONDS
    fadeDriver:SetScript("OnUpdate", function(self, elapsed)
        local now = header:GetAlpha() + step * elapsed
        if (step > 0 and now >= fadeTarget) or (step < 0 and now <= fadeTarget) then
            now = fadeTarget
            self:SetScript("OnUpdate", nil)
        end
        header:SetAlpha(now)
    end)
end

local function ApplyAlpha(entering)
    if not header then return end
    local cfg = Settings()
    local opacity = Core.ClampOpacity(cfg.opacity)
    if cfg.fadeOutOfCombat == true and not (entering or InCombat() or ns.placing or ns.demo or previewOn) then
        opacity = Core.TargetFadedOpacity(cfg.fadedOpacity, opacity)
    end
    SetDisplayAlpha(opacity / 100)
end

local function UpdatePlacement()
    if not frame then return end
    ApplyAlpha()
    placing = ns.placing == true and not InCombat()
    local shown = placing and IsEnabled()
    if not shown then StopDrag() end
    overlay:SetShown(shown)
    overlay:EnableMouse(shown)
    shade:SetShown(shown)
    titleHolder:SetShown(shown)
    handle:SetShown(shown)
    handle:EnableMouse(shown)
end

local function SafeState()
    local since = lastCombatEnd and (Now() - lastCombatEnd) or nil
    local instance = false
    if type(IsInInstance) == "function" then
        local ok, inInst = pcall(IsInInstance)
        if ok and not IsSecret(inInst) then instance = inInst == true end
    end
    local zoneType = type(GetZonePVPInfo) == "function" and Plain(GetZonePVPInfo) or nil
    return {
        inCombat = InCombat(),
        instance = instance,
        secondsSinceCombat = since,
        resting = type(IsResting) == "function" and Plain(IsResting) == true or false,
        zoneType = zoneType,
    }
end

local function TravelState()
    return {
        mounted = type(IsMounted) == "function" and Plain(IsMounted) == true or false,
        flying = type(IsFlying) == "function" and Plain(IsFlying) == true or false,
        onTaxi = type(UnitOnTaxi) == "function" and Plain(UnitOnTaxi, "player") == true or false,
    }
end

local function SyncPreviewHighlight()
    if not (frame and ns.Align and ns.Align.NewLoopHighlight) then return end
    local on = previewOn and IsEnabled() and frame:IsShown()
    if on then frame.tabHighlight = frame.tabHighlight or ns.Align.NewLoopHighlight(frame) end
    ns.Align.SetLoopHighlight(frame.tabHighlight, on)
end

local function UpdateVisibility()
    if not header then return end
    if InCombat() then
        pendingCombatUpdate = true
        return
    end
    local enabled = IsEnabled()
    if not enabled or (#slots == 0 and not placing and not ns.demo) then
        if type(UnregisterStateDriver) == "function" then
            UnregisterStateDriver(header, "visibility")
        end
        header:Hide()
        SyncPreviewHighlight()
        return
    end
    if placing or ns.demo or previewOn then
        if type(RegisterStateDriver) == "function" then
            RegisterStateDriver(header, "visibility", "show")
        end
        header:Show()
        frame:Show()
        SyncPreviewHighlight()
        return
    end
    local driver
    if Core.SafeAreaHides(true, SafeState()) or Core.TravelHides("targetDebuffs", TravelState()) then
        driver = "[combat] show; hide"
    else
        driver = "[combat] show; [mounted][flying] hide; show"
    end
    if type(RegisterStateDriver) == "function" then
        RegisterStateDriver(header, "visibility", driver)
    else
        header:Show()
    end
    frame:Show()
    SyncPreviewHighlight()
end

local function SetWarn(pulses, on)
    for _, pulse in ipairs(pulses) do
        if on then
            pulse.texture:Show()
            if not pulse.blink:IsPlaying() then pulse.blink:Play() end
        else
            pulse.blink:Stop()
            pulse.texture:Hide()
        end
    end
end

local function ShowsDue(slot)
    if ns.demo or previewOn or not dueFamilies[slot.familyKey] then return false end
    if IsImmuneNow(slot.familyKey) then return false end
    return HasLivingHostileTarget()
end

local function ShowsOff(slot)
    if ns.demo or previewOn or IsWrackHeld() then return false end
    if IsImmuneNow(slot.familyKey) then return false end
    return HasLivingHostileTarget()
end

local function ShowKey(slot)
    local text = slot.keyText
    local has = type(text) == "string" and text ~= ""
    local due = has and slot.due == true
    slot.keybind:SetText(has and text or "")
    slot.keybind:SetShown(has and not due)
    slot.dueKey:SetText(due and text or "")
    slot.dueKey:SetShown(due)
end

local function SetTimeColour(fontString, due)
    local r, g, b = 1, 1, 1
    if due then r, g, b = unpack(Core.TARGET_BAR_DUE_COLOUR) end
    pcall(fontString.SetTextColor, fontString, r, g, b)
end

local function SetBarColour(slot, bar, retried)
    local r, g, b
    if slot.due then
        r, g, b = unpack(Core.TARGET_BAR_DUE_COLOUR)
    else
        r, g, b = Core.RingColour(slot.castKey or slot.familyKey)
    end
    if pcall(bar.SetStatusBarColor, bar, r, g, b) then return end
    if retried or bar.colourRetry or not (C_Timer and C_Timer.After) then return end
    bar.colourRetry = true
    C_Timer.After(0, function()
        bar.colourRetry = nil
        SetBarColour(slot, bar, true)
    end)
end

local function ApplyDue(slot)
    slot.due = ShowsDue(slot)
    for _, text in ipairs(slot.timeTexts) do SetTimeColour(text, slot.due) end
    for _, bar in ipairs(slot.bars) do SetBarColour(slot, bar) end
    for _, blink in ipairs(slot.timeBlinks) do
        pcall(function()
            if not slot.due then
                blink:Stop()
            elseif not blink:IsPlaying() then
                blink:Play()
            end
        end)
    end
    SetWarn(slot.pulses, slot.due)
    SetWarn(slot.offPulses, not slot.due and ShowsOff(slot))
    ShowKey(slot)
end

local function ApplySlotState(slot)
    local button = slot.button
    local icon = slot.icon
    local immune = IsImmuneNow(slot.familyKey)
    local demo = ns.demo == true or previewOn
    local hostile = HasLivingHostileTarget()
    local clickable = IsClickable()

    if ns.Rings and ns.Rings.SetEnabled then
        ns.Rings.SetEnabled(slot.face, clickable and not immune and not demo)
    end

    if slot.immuneCross then
        slot.immuneCross:SetShown(immune and not demo)
    end

    if immune and not demo then
        if slot.blink then slot.blink:Stop() end
        icon:SetDesaturated(true)
        icon:SetAlpha(Core.TARGET_DEBUFF_IMMUNE_ALPHA)
        slot.keybind:SetAlpha(Core.TARGET_DEBUFF_IMMUNE_ALPHA)
        return
    end

    if demo then
        if slot.blink then slot.blink:Stop() end
        icon:SetDesaturated(false)
        icon:SetAlpha(slot.demoRunning and 1 or Core.TARGET_DEBUFF_READY_DIM)
        slot.keybind:SetAlpha(1)
        return
    end

    if not hostile then
        if slot.blink then slot.blink:Stop() end
        icon:SetDesaturated(true)
        icon:SetAlpha(Core.TARGET_DEBUFF_IDLE_DIM)
        slot.keybind:SetAlpha(1)
        return
    end

    icon:SetDesaturated(false)
    slot.keybind:SetAlpha(1)
    local hist = castHistory[TargetHistoryKey()]
    local castOnEnemy = hist and hist[slot.familyKey] == true
    if castOnEnemy and not IsWrackHeld() then
        icon:SetAlpha(1)
        if slot.blink and not slot.blink:IsPlaying() then slot.blink:Play() end
    else
        if slot.blink then slot.blink:Stop() end
        icon:SetAlpha(Core.TARGET_DEBUFF_READY_DIM)
    end
end

local function ApplyAllStates()
    for _, slot in ipairs(slots) do
        ApplySlotState(slot)
        ApplyDue(slot)
    end
    if ns.MissingDebuffs and ns.MissingDebuffs.TargetImmuneChanged then ns.MissingDebuffs.TargetImmuneChanged() end
end

local function BuildSpellState()
    local timers = ns.db and ns.db.timers or {}
    local buttons = ns.db and ns.db.buttons or {}
    local inGroup = ns.Assign and ns.Assign.InGroup and ns.Assign.InGroup() or false
    local assignedCurse = ns.Assign and ns.Assign.MyCurse and ns.Assign.MyCurse() or nil
    local witherKnown = Core.WITHER_TALENT and KnowsFamily(Core.WITHER_TALENT) or false
    return {
        isKnown = Knows,
        demonicBrandKnown = Core.DEMONIC_BRAND_TALENT and KnowsFamily(Core.DEMONIC_BRAND_TALENT) or false,
        lastInSlot = timers.lastInSlot,
        lastBane = buttons.lastBane,
        inGroup = inGroup,
        assignedCurse = assignedCurse,
        witherKnown = witherKnown,
        demo = ns.demo == true,
    }
end

local function ApplySlotSpell(slot, resolved)
    if InCombat() then
        slot.pendingResolved = resolved
        pendingCombatUpdate = true
        return
    end
    slot.pendingResolved = nil
    slot.resolved = resolved
    slot.castKey = resolved.castKey
    slot.iconSpell = resolved.iconSpell
    local spellAttr
    if ns.demo then
        slot.button:SetAttribute("type1", nil)
        slot.button:SetAttribute("spell1", nil)
    else
        spellAttr = resolved.castByName and SpellName(Core.SEARING_PAIN) or resolved.iconSpell
        slot.button:SetAttribute("type1", "spell")
        slot.button:SetAttribute("unit1", "target")
        slot.button:SetAttribute("spell1", spellAttr)
    end
    local texture = resolved.iconSpell and Plain(C_Spell.GetSpellTexture, resolved.iconSpell) or nil
    if texture then slot.icon:SetTexture(texture) end
    if ns.Rings then ns.Rings.SetKey(slot.face, resolved.castKey) end
    for _, bar in ipairs(slot.bars) do SetBarColour(slot, bar) end
    if ns.Tips and ns.Tips.Redraw then ns.Tips.Redraw(slot.button) end
end

local function UpdateKeybinds()
    pendingBindRefresh = false
    if not InCombat() then keysDirtyInFight = false end
    local show = ShowKeybinds()
    local reading = show and not ns.demo and ns.ActionButtons and ns.ActionButtons.Bar
    if reading then runButtons, runSlots = ns.ActionButtons.Bar(), {} end
    for i, slot in ipairs(slots) do
        if not show then
            slot.keyText = nil
        elseif ns.demo then
            slot.keyText = tostring(i)
        else
            slot.keyText = ResolveKeybind(slot.familyKey, slot.castKey, slot.iconSpell)
        end
        ShowKey(slot)
    end
    runButtons, runSlots = nil, nil
end

local function QueueKeybindRefresh()
    if InCombat() then keysDirtyInFight = true end
    if pendingBindRefresh then return end
    pendingBindRefresh = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0, UpdateKeybinds)
    else
        UpdateKeybinds()
    end
end

local function NewKeyLabel(holder)
    local label = holder:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(KEY_FONT)
    label:SetTextColor(Core.TARGET_DEBUFF_KEY_COLOUR[1], Core.TARGET_DEBUFF_KEY_COLOUR[2], Core.TARGET_DEBUFF_KEY_COLOUR[3])
    label:SetShadowColor(0, 0, 0, 1)
    label:SetShadowOffset(1, -1)
    label:SetJustifyH("RIGHT")
    label:Hide()
    local halo = {}
    for i, offset in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 }, { 0, -2 }, { 0, 2 }, { -2, 0 }, { 2, 0 } }) do
        local copy = holder:CreateFontString(nil, "ARTWORK")
        copy:SetFontObject(KEY_FONT)
        copy:SetTextColor(0, 0, 0)
        copy:SetJustifyH("RIGHT")
        copy:SetPoint("TOPRIGHT", label, "TOPRIGHT", offset[1], offset[2])
        copy:Hide()
        halo[i] = copy
    end
    local function FollowKey()
        local text = label:GetText()
        local shown = label:IsShown() and type(text) == "string" and text ~= ""
        for _, copy in ipairs(halo) do
            copy:SetText(shown and text or "")
            copy:SetShown(shown)
            copy:SetAlpha(label:GetAlpha() * 0.5)
        end
    end
    if type(hooksecurefunc) == "function" then
        for _, method in ipairs({ "SetText", "Show", "Hide", "SetShown", "SetAlpha" }) do
            pcall(hooksecurefunc, label, method, FollowKey)
        end
    end
    return label
end

local function NewPulse(texture)
    texture:SetColorTexture(0, 0, 0, 1)
    texture:Hide()
    return { texture = texture, blink = ns.Debuffs.CreateBlink(texture, 0, 1 - Core.FLASH_LOW) }
end

local function Call(object, method, ...)
    if not object or type(object[method]) ~= "function" then return false end
    return (pcall(object[method], object, ...))
end

local function CreateSlot(familyDef, mode)
    nextSlotId = nextSlotId + 1
    local bars = mode == "bars"
    local buttonName = "NecrosisOGTargetDebuffSlot" .. nextSlotId
    local button = CreateFrame("Button", buttonName, header, "SecureActionButtonTemplate")
    button:SetSize(ICON_SIZE, ICON_SIZE)
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("type1", "spell")
    button:SetAttribute("unit1", "target")

    local face = button
    if bars then
        face = CreateFrame("Frame", nil, button)
        face:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        face:SetSize(ICON_SIZE, ICON_SIZE)
    end

    local inset = ICON_INSET
    local icon = button:CreateTexture(nil, "ARTWORK")
    Inside(icon, face, inset)
    local mask = button:CreateMaskTexture()
    mask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)

    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints(face)
    ring:SetTexture(Core.UiTexture("Ring-01"))

    local barArea, barBackdrop
    if bars then
        barArea = CreateFrame("Frame", nil, button)
        barArea:SetPoint("TOPLEFT", face, "TOPRIGHT", BAR_GAP, -inset)
        barArea:SetSize(Core.TargetBarLength(nil), ICON_SIZE - 2 * inset)
        barArea:SetFrameLevel(button:GetFrameLevel() + 1)
        local backdrop = barArea:CreateTexture(nil, "BACKGROUND")
        backdrop:SetAllPoints(barArea)
        barBackdrop = backdrop
    end

    local auraHolder = CreateFrame("Frame", nil, button)
    auraHolder:SetAllPoints(face)
    auraHolder:SetFrameLevel(button:GetFrameLevel() + 2)

    local timeTexts, barList, timeBlinks = {}, {}, {}
    local slot
    local function DressAura(auraButton)
        local picture, cooldown, time = ns.Debuffs.IconFace(auraButton, ICON_SIZE, TIME_FONT, false)
        auraButton:SetIcon(picture)
        local options = { textFormatter = ns.Durations.Formatter(bars and "auraBar" or "aura") }
        if bars then
            time:SetText("")
            time:Hide()
            if cooldown then cooldown:Hide() end
            local bar = CreateFrame("StatusBar", nil, auraButton)
            bar:SetAllPoints(barArea)
            local fill = bar:CreateTexture(nil, "ARTWORK")
            ns.Media.DressBar(fill)
            bar:SetStatusBarTexture(fill)
            local barTime = bar:CreateFontString(nil, "OVERLAY")
            barTime:SetFontObject(BAR_FONT)
            barTime:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
            barTime:SetJustifyH("RIGHT")
            local interpolation = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate or 0
            local direction = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime or 1
            Call(auraButton, "SetDurationBar", bar, { interpolation = interpolation, direction = direction })
            if not Call(auraButton, "SetDurationText", barTime, options) then Call(auraButton, "SetDurationText", barTime) end
            barList[#barList + 1] = bar
            timeTexts[#timeTexts + 1] = barTime
            local made, blink = pcall(ns.Debuffs.CreateBlink, barTime)
            if made and blink then timeBlinks[#timeBlinks + 1] = blink end
        else
            if cooldown then Call(auraButton, "SetDurationCooldown", cooldown) end
            if not Call(auraButton, "SetDurationText", time, options) then Call(auraButton, "SetDurationText", time) end
            timeTexts[#timeTexts + 1] = time
        end
        if auraButton.EnableMouse then auraButton:EnableMouse(false) end
        if slot then ApplyDue(slot) end
    end

    local keyHolder
    local container = CreateFrame("AuraContainer", nil, auraHolder, "CustomAuraContainerTemplate")
    container:SetAllPoints(auraHolder)
    local function C(method, ...) Call(container, method, ...) end
    local axis = type(AnchorUtil) == "table" and AnchorUtil.FlowLayoutAxis or nil
    local flow = type(AnchorUtil) == "table" and AnchorUtil.FlowDirection or nil
    C("SetUnit", "target")
    C("SetFilter", FILTER)
    C("SetFlowLayoutAxis", axis and axis.Horizontal or 0)
    C("SetFlowLayoutAnchorPoint", "TOPLEFT")
    C("SetFlowLayoutGrowthDirection", flow and flow.Right or 1, flow and flow.Down or -1)
    C("SetFlowLayoutPadding", 0, 0, 0, 0)
    C("SetFlowLayoutMaximumLineSize", ICON_SIZE + 1)
    C("AddAuraGroup", familyDef.key, FILTER, {
        maxFrameCount = 1,
        candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = Core.SpellIdSet(familyDef.keys) },
        layout = { elementWidth = ICON_SIZE, elementHeight = ICON_SIZE, elementSpacing = 0, lineSpacing = 0 },
        initializeFrame = DressAura,
    })

    local cover = CreateFrame("Frame", nil, button)
    cover:SetAllPoints(face)
    cover:SetFrameLevel(button:GetFrameLevel() + 4)

    local warn = cover:CreateTexture(nil, "OVERLAY", nil, 1)
    Inside(warn, face, inset)
    local warnMask = cover:CreateMaskTexture()
    warnMask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    warnMask:SetAllPoints(warn)
    warn:AddMaskTexture(warnMask)
    local pulses = { NewPulse(warn) }
    if barArea then
        local barCover = CreateFrame("Frame", nil, button)
        barCover:SetAllPoints(barArea)
        barCover:SetFrameLevel(button:GetFrameLevel() + 6)
        local barWarn = barCover:CreateTexture(nil, "OVERLAY", nil, 1)
        barWarn:SetAllPoints(barArea)
        pulses[2] = NewPulse(barWarn)
    end

    local top = CreateFrame("Frame", nil, button)
    top:SetAllPoints(face)
    top:SetFrameLevel(button:GetFrameLevel() + 7)

    local LAYOUT = "DisableUntrustedLayoutScriptsTemplate"
    local probe
    local okProbe, made = pcall(CreateFrame, "AuraContainer", nil, button, "CustomAuraContainerTemplate," .. LAYOUT)
    if okProbe and made then
        probe = made
        local function P(method, ...) Call(probe, method, ...) end
        P("SetEnabled", false)
        probe:EnableMouse(false)
        probe:SetAlpha(0)
        P("SetFlowLayoutAxis", axis and axis.Horizontal or 0)
        P("SetFlowLayoutAnchorPoint", "TOPLEFT")
        P("SetFlowLayoutGrowthDirection", flow and flow.Right or 1, flow and flow.Down or -1)
        P("SetFlowLayoutPadding", 0, 0, 0, 0)
        P("SetFlowLayoutMaximumLineSize", PROBE_WIDTH + 1)
        P("AddAuraGroup", familyDef.key, FILTER, {
            maxFrameCount = 1,
            candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = Core.SpellIdSet(familyDef.keys) },
            layout = { elementWidth = PROBE_WIDTH, elementHeight = 1, elementSpacing = 0, lineSpacing = 0 },
            initializeFrame = function(auraButton)
                auraButton:SetSize(1, 1)
                auraButton:EnableMouse(false)
            end,
        })
        probe:SetPoint("TOPLEFT", face, "TOPLEFT", 0, 0)
        P("SetUnit", "target")
        P("SetEnabled", true)
    end
    local offPulses, offBar = {}, nil
    if probe then
        local offClip = CreateFrame("Frame", nil, button, LAYOUT)
        offClip:SetAllPoints(button)
        offClip:SetFrameLevel(button:GetFrameLevel() + 4)
        offClip:EnableMouse(false)
        offClip:SetClipsChildren(true)
        local offHolder = CreateFrame("Frame", nil, offClip, LAYOUT)
        offHolder:SetAllPoints(offClip)
        offHolder:EnableMouse(false)

        local offIcon = offHolder:CreateTexture(nil, "OVERLAY", nil, 1)
        offIcon:SetPoint("TOPLEFT", probe, "TOPRIGHT", inset, -inset)
        offIcon:SetSize(ICON_SIZE - 2 * inset, ICON_SIZE - 2 * inset)
        local offMask = offHolder:CreateMaskTexture()
        offMask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        Inside(offMask, face, inset)
        offIcon:AddMaskTexture(offMask)
        offPulses[1] = NewPulse(offIcon)
        if barArea then
            offBar = offHolder:CreateTexture(nil, "OVERLAY", nil, 1)
            offBar:SetPoint("TOPLEFT", probe, "TOPRIGHT", ICON_SIZE + BAR_GAP, -inset)
            offBar:SetSize(Core.TargetBarLength(nil), ICON_SIZE - 2 * inset)
            offPulses[2] = NewPulse(offBar)
        end
    end

    local keyClip = CreateFrame("Frame", nil, top, LAYOUT)
    keyClip:SetAllPoints(top)
    keyClip:EnableMouse(false)
    keyClip:SetClipsChildren(true)
    keyHolder = CreateFrame("Frame", nil, keyClip, LAYOUT)
    keyHolder:SetAllPoints(keyClip)
    keyHolder:EnableMouse(false)
    local keybind = NewKeyLabel(keyHolder)
    if probe then
        keybind:SetPoint("TOPRIGHT", probe, "TOPRIGHT", ICON_SIZE - 3, -3)
    else
        keybind:SetPoint("TOPRIGHT", top, "TOPRIGHT", -3, -3)
    end
    local dueHolder = CreateFrame("Frame", nil, top)
    dueHolder:SetAllPoints(top)
    dueHolder:EnableMouse(false)
    local dueKey = NewKeyLabel(dueHolder)
    dueKey:SetPoint("TOPRIGHT", top, "TOPRIGHT", -3, -3)

    local immuneCross
    do
        immuneCross = top:CreateTexture(nil, "OVERLAY")
        immuneCross:SetSize(16, 16)
        immuneCross:SetPoint("CENTER", top, "CENTER", 0, 0)
        immuneCross:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
        immuneCross:SetAlpha(0.85)
        immuneCross:Hide()
    end

    slot = {
        id = nextSlotId,
        mode = mode,
        familyKey = familyDef.key,
        def = familyDef,
        ids = Core.SpellIdSet(familyDef.keys),
        button = button,
        face = face,
        icon = icon,
        ring = ring,
        container = container,
        cover = cover,
        warn = warn,
        pulses = pulses,
        offPulses = offPulses,
        offBar = offBar,
        barArea = barArea,
        backdrop = barBackdrop,
        bars = barList,
        timeTexts = timeTexts,
        timeBlinks = timeBlinks,
        blink = ns.Debuffs.CreateBlink(icon),
        keybind = keybind,
        dueKey = dueKey,
        keyHolder = keyHolder,
        probe = probe,
        immuneCross = immuneCross,
    }
    if bars then
        slot.demoBar = CreateFrame("StatusBar", nil, barArea)
        slot.demoBar:SetAllPoints(barArea)
        local fill = slot.demoBar:CreateTexture(nil, "ARTWORK")
        ns.Media.DressBar(fill)
        slot.demoBar:SetStatusBarTexture(fill)
        slot.demoBar.time = slot.demoBar:CreateFontString(nil, "OVERLAY")
        slot.demoBar.time:SetFontObject(BAR_FONT)
        slot.demoBar.time:SetPoint("RIGHT", slot.demoBar, "RIGHT", -3, 0)
        slot.demoBar.span = ns.Durations.New()
        slot.demoBar.binding = ns.Durations.Text(slot.demoBar.time, "auraBar", "")
        slot.demoBar:Hide()
    else
        slot.demoIcon = ns.Debuffs.DemoIcon(button, ICON_SIZE, TIME_FONT, false, Core.FlashLead(familyDef.key), 3)
    end
    slotById[slot.id] = slot

    ns.RangeCover.AddSpell(cover, ICON_SIZE, button, function()
        if ns.demo or not HasLivingHostileTarget() then return nil end
        if IsImmuneNow(slot.familyKey) then return nil end
        local spellID = slot.castKey == "searingPain" and Core.SEARING_PAIN or slot.iconSpell
        return spellID, slot.castKey
    end)

    ns.Tips.Attach(button, function(tooltip)
        local spellID = slot.castKey == "searingPain" and Core.SEARING_PAIN or slot.iconSpell
        if not spellID then return false end
        local name = SpellName(spellID)
        if not name then return false end
        ns.Tips.Title(tooltip, name)
        if IsClickable() and not ns.demo then
            ns.Tips.Click(tooltip, Text.CLICK_LEFT, Text.ACT_CAST_ON_TARGET)
        end
        return true
    end)

    ns.Rings.Attach(face, button, familyDef.key, { icon = false })
    if face.ringFx and face.ringFx.frame then face.ringFx.frame:SetFrameLevel(button:GetFrameLevel() + 6) end
    local fx = face.ringFx
    if fx and fx.frame then
        local function Overlay(blend, r, g, b, alpha)
            local texture = fx.frame:CreateTexture(nil, "ARTWORK", nil, 1)
            Inside(texture, face, inset)
            texture:SetColorTexture(r, g, b, 1)
            texture:SetBlendMode(blend)
            texture:SetAlpha(alpha)
            local roundMask = fx.frame:CreateMaskTexture()
            roundMask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            roundMask:SetAllPoints(texture)
            texture:AddMaskTexture(roundMask)
            texture:Hide()
            return texture
        end
        local lift = Overlay("ADD", 1, 1, 1, Core.RING_ICON_LIFT * 0.5)
        local dim = Overlay("BLEND", 0, 0, 0, 1 - Core.RING_ICON_PRESSED)
        local over, pressed, keyDown = false, false, false
        local function Redraw()
            local on = not fx.disabled
            lift:SetShown(on and over and not (pressed or keyDown))
            dim:SetShown((on and pressed) or keyDown)
        end
        button.SetKeyDown = function(_, down)
            keyDown = down == true
            if ns.Rings and ns.Rings.SetKeyPressed then ns.Rings.SetKeyPressed(face, keyDown) end
            Redraw()
        end
        button:HookScript("OnEnter", function() over = true; Redraw() end)
        button:HookScript("OnLeave", function() over = false; pressed = false; Redraw() end)
        button:HookScript("OnMouseDown", function() pressed = true; Redraw() end)
        button:HookScript("OnMouseUp", function() pressed = false; Redraw() end)
        button:HookScript("OnHide", function() over, pressed = false, false; Redraw() end)
    end
    ns.Sounds.Button(button)

    return slot
end

local function Rebuild()
    if InCombat() then
        pendingRebuild = true
        return
    end
    pendingRebuild = false
    if not frame then return end

    local cfg = Settings()
    for _, byFamily in pairs(allSlots) do
        for _, slot in pairs(byFamily) do
            slot.button:Hide()
            if slot.container and slot.container.SetEnabled then
                pcall(slot.container.SetEnabled, slot.container, false)
            end
        end
    end
    slots = {}
    slotsByFamily = {}

    local enabled = IsEnabled()
    local mode = Mode()
    local barLength = Core.TargetBarLength(cfg.barWidth)
    local rowWidth = mode == "bars" and (ICON_SIZE + BAR_GAP + barLength) or ICON_SIZE
    local clickable = IsClickable()
    local spellState = BuildSpellState()

    if enabled then
        local off, order = ns.Game.TrackLists()
        for _, def in ipairs(Core.OrderEnemySlots(order)) do
            if not (off and off[def.key]) then
                local resolved = Core.TargetDebuffSpell(def.key, spellState)
                if resolved then
                    local slot = allSlots[mode][def.key]
                    if not slot then
                        slot = CreateSlot(def, mode)
                        allSlots[mode][def.key] = slot
                    end
                    local idx = #slots
                    slots[idx + 1] = slot
                    slotsByFamily[def.key] = slot
                    slot.button:ClearAllPoints()
                    if mode == "bars" then
                        slot.button:SetSize(rowWidth, ICON_SIZE)
                        slot.barArea:SetWidth(barLength)
                        local r, g, b = unpack(Core.TARGET_BAR_BACKDROP)
                        slot.backdrop:SetColorTexture(r, g, b, Core.ClampBarBackdrop(cfg.barBackdrop) / 100)
                        if slot.offBar then slot.offBar:SetWidth(barLength) end
                        slot.button:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -idx * ROW_STEP)
                    else
                        slot.button:SetPoint("TOPLEFT", header, "TOPLEFT", idx * ICON_STEP, 0)
                    end
                    slot.button:EnableMouse(clickable)
                    ApplySlotSpell(slot, resolved)
                    if slot.container and slot.container.SetEnabled then
                        pcall(slot.container.SetEnabled, slot.container, not (ns.demo or previewOn))
                    end
                    slot.button:Show()
                end
            end
        end
    end

    local count = math.max(1, #slots)
    local width, height
    if mode == "bars" then
        width, height = rowWidth, count * ICON_SIZE + (count - 1) * Core.TARGET_BAR_GAP
    else
        width, height = count * ICON_SIZE + (count - 1) * Core.TARGET_DEBUFF_GAP, ICON_SIZE
    end
    frame:SetSize(width, height)
    header:SetSize(width, height)
    PositionFrame()
    UpdatePlacement()
    UpdateVisibility()
    UpdateKeybinds()
    ApplyAllStates()
end

local function RunDemo(slot, start, length)
    if slot.demoBar then
        local bar = slot.demoBar
        ns.Durations.Set(bar.span, start, length)
        ns.Durations.Bar(bar, bar.span)
        ns.Durations.ShowText(bar.binding, bar.span)
        bar:SetStatusBarColor(Core.RingColour(slot.castKey or slot.familyKey))
        bar:Show()
        slot.demoRunning = true
        ApplySlotState(slot)
    else
        ns.Debuffs.RunDemoIcon(slot.demoIcon, slot.iconSpell or Core.SPELLS.corruption[1], start, length)
    end
end

local function StopDemo(slot)
    if slot.demoBar then
        ns.Durations.HideText(slot.demoBar.binding, slot.demoBar.time)
        slot.demoBar:Hide()
        slot.demoRunning = false
    else
        ns.Debuffs.StopDemoIcon(slot.demoIcon)
    end
end

local function ClearDemo()
    for _, byFamily in pairs(allSlots) do
        for _, slot in pairs(byFamily) do
            StopDemo(slot)
            if slot.demoRange then slot.demoRange:SetAlpha(0) end
        end
    end
end

local function StepDemo(step)
    local now = Now()
    for i, slot in ipairs(slots) do
        if i <= 2 then
            local len = 14 + i * 2
            local rem = ((len - (step * 2 + i * 3)) % len)
            if rem < 2 then rem = len - 1 end
            RunDemo(slot, now - (len - rem), len)
        elseif i == 3 then
            RunDemo(slot, now - 11, 14)
        else
            StopDemo(slot)
        end
        if not slot.demoRange then
            local tex = slot.cover:CreateTexture(nil, "OVERLAY", nil, 3)
            tex:SetPoint("CENTER", slot.face, "CENTER", 0, 0)
            tex:SetSize(ICON_SIZE * Core.SWIPE_WIDTH, ICON_SIZE * Core.SWIPE_HEIGHT)
            tex:SetTexture(Core.UiTexture("Swipe"))
            tex:SetVertexColor(1, 0, 0, 1)
            tex:SetAlpha(0)
            slot.demoRange = tex
        end
        slot.demoRange:SetAlpha(i == #slots and #slots > 1 and Core.FOCUS_RANGE_ALPHA or 0)
    end
end

function TargetDebuffs.Sample(parent, size)
    size = size or 32
    local off, order = ns.Game.TrackLists()
    local families = Core.EnemySlotsKnown(KnowsFamily, true, off, order)
    local gap = math.floor(Core.TARGET_DEBUFF_GAP * size / ICON_SIZE + 0.5)
    local step = size + gap
    local row = CreateFrame("Frame", nil, parent)
    local count = #families
    row:SetSize(math.max(1, count) * size + math.max(0, count - 1) * gap, size)
    local sampleTimes = { [1] = "14", [2] = "8" }
    local keyFont = ns.Media.Font("NumberFontNormalSmallGray", math.max(8, math.floor(Core.TARGET_DEBUFF_KEY_SIZE * size / ICON_SIZE + 0.5)), true)
    for i, family in ipairs(families) do
        local cell = CreateFrame("Frame", nil, row)
        cell:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * step, 0)
        local icon, _, timeText = ns.Debuffs.IconFace(cell, size, TIME_FONT)
        local spellID = Core.SPELLS[family.keys[1]] and Core.SPELLS[family.keys[1]][1]
        if spellID then icon:SetTexture(Plain(C_Spell.GetSpellTexture, spellID)) end
        if sampleTimes[i] then
            timeText:SetText(sampleTimes[i])
        end
        local kb = cell:CreateFontString(nil, "OVERLAY")
        kb:SetFontObject(keyFont)
        kb:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -2, -2)
        kb:SetText(tostring(i))
    end
    return row
end

local function OnPlayerCast(spellID)
    if ns.demo or previewOn then return end
    local familyKey = Core.EnemySlotOfSpell(spellID)
    local spellKey = familyKey and Core.EnemySlotSpellKey(familyKey, spellID) or nil
    if not familyKey and Core.DEMONIC_BRAND_TALENT and KnowsFamily(Core.DEMONIC_BRAND_TALENT) then
        local spName = SpellName(Core.SEARING_PAIN)
        if spName and SpellName(spellID) == spName then
            familyKey = "demonicBrand"
            spellKey = "demonicBrand"
        end
    end
    if not familyKey then
        local now = Now()
        TargetDebuffs.CheckStray()
        local item = Plain(IsPlayerSpell, spellID) == false
        TargetDebuffs.lastOther = { at = now, window = Core.OtherSpellWindow(spellID), item = item }
        if item and pendingImmuneAt and now - pendingImmuneAt <= Core.TIMER_IMMUNE_WINDOW then HoldImmune() end
        pendingImmuneAt = nil
        local mark = lastMark
        if item and mark and mark.serial == targetSerial and now - mark.at <= Core.ITEM_IMMUNE_SAME_MOMENT then
            lastMark = nil
            HoldImmune()
            if immuneGuids[mark.key] then immuneGuids[mark.key][mark.family] = nil end
            Core.ImmuneForget(ns.Shared(), mark.keys, mark.family)
            TargetDebuffs.RefreshImmunity()
        end
        return
    end
    lastDotFamily, lastDotAt = familyKey, Now()
    lastDotName = familyKey ~= "demonicBrand" and SpellName(spellID) or nil
    TargetDebuffs.CheckStray()
    local other = TargetDebuffs.lastOther
    TargetDebuffs.dotGuarded = other ~= nil and Core.ImmuneGuarded(other.at, other.window, lastDotAt)
    local texted = pendingImmuneAt and lastDotAt - pendingImmuneAt <= Core.TIMER_IMMUNE_WINDOW
    pendingImmuneAt = nil
    if TargetDebuffs.dotGuarded then
        if not texted then TargetDebuffs.WatchRecast(familyKey) end
    elseif texted then
        if not ImmuneHeld() then TargetDebuffs.ConfirmImmune(familyKey) end
    else
        TargetDebuffs.WatchRecast(familyKey)
    end
    if not IsEnabled() then return end
    local slot = slotsByFamily[familyKey]
    if not slot then return end

    local tKey = TargetHistoryKey()
    castHistory[tKey] = castHistory[tKey] or {}
    castHistory[tKey][familyKey] = true

    if (familyKey == "bane" or familyKey == "curse") and spellKey then
        ns.db.timers.lastInSlot = ns.db.timers.lastInSlot or {}
        if ns.db.timers.lastInSlot[familyKey] ~= spellKey then
            ns.db.timers.lastInSlot[familyKey] = spellKey
            if not InCombat() then
                local resolved = Core.TargetDebuffSpell(familyKey, BuildSpellState())
                if resolved then
                    ApplySlotSpell(slot, resolved)
                    QueueKeybindRefresh()
                end
            else
                pendingRebuild = true
            end
        end
    end
    ApplySlotState(slot)
end

function TargetDebuffs.SetDue(familyKey, due)
    if type(familyKey) ~= "string" then return end
    due = due == true
    if (dueFamilies[familyKey] == true) == due then return end
    dueFamilies[familyKey] = due or nil
    local slot = slotsByFamily[familyKey]
    if slot then ApplyDue(slot) end
end

function TargetDebuffs.IsDue(familyKey) return dueFamilies[familyKey] == true end

function TargetDebuffs.SetWrackChannel(active)
    active = active == true
    if active == barWrackChannel then return end
    barWrackChannel = active
    ApplyAllStates()
end

function TargetDebuffs.MarkImmune(familyKey, mark)
    local key = ImmuneKey()
    immuneGuids[key] = immuneGuids[key] or {}
    immuneGuids[key][familyKey] = true
    recastWatch = nil
    local keys = TargetImmuneKeys()
    if #keys > 0 then
        Core.ImmuneSave(ns.Shared(), keys, familyKey)
    elseif ns.ImmuneList then
        local serial = targetSerial
        ns.ImmuneList.Request(function(name)
            if mark and mark.undone then return end
            Core.ImmuneSave(ns.Shared(), Core.ImmuneKeys(nil, name), familyKey)
            if serial == targetSerial then
                targetName = targetName or name
                if ReadSavedImmunity(false) then ApplyAllStates() end
            end
        end)
    end
    ReadSavedImmunity(false)
    ApplyAllStates()
end

local function LastDotOn()
    if not lastDotName or not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "target", lastDotName, "HARMFUL|PLAYER")
    if not ok or IsSecret(aura) then return nil end
    return aura ~= nil
end

function TargetDebuffs.ConfirmImmune(familyKey)
    local on = LastDotOn()
    if on == true then
        recastWatch = nil
        return
    end
    local key, keys = ImmuneKey(), TargetImmuneKeys()
    local had = savedFamilies[familyKey] or (immuneGuids[key] and immuneGuids[key][familyKey]) or false
    lastMark = not had and { at = Now(), serial = targetSerial, key = key, keys = keys, family = familyKey } or nil
    TargetDebuffs.MarkImmune(familyKey, lastMark)
    if lastMark then
        TargetDebuffs.freshMarks = TargetDebuffs.freshMarks or {}
        TargetDebuffs.freshMarks[key] = TargetDebuffs.freshMarks[key] or {}
        TargetDebuffs.freshMarks[key][familyKey] = lastMark
    end
    if on ~= false or had or not (C_Timer and C_Timer.After) then return end
    local serial, name = targetSerial, lastDotName
    C_Timer.After(Core.IMMUNE_CONFIRM_DELAY, function()
        if serial ~= targetSerial or name ~= lastDotName or LastDotOn() ~= true then return end
        if immuneGuids[key] then immuneGuids[key][familyKey] = nil end
        Core.ImmuneForget(ns.Shared(), keys, familyKey)
        ReadSavedImmunity(false)
        ApplyAllStates()
    end)
end

function TargetDebuffs.StrayImmune()
    HoldImmune()
    local key = ImmuneKey()
    local fresh = TargetDebuffs.freshMarks and TargetDebuffs.freshMarks[key]
    if not fresh then return end
    TargetDebuffs.freshMarks[key] = nil
    local keys = TargetImmuneKeys()
    for familyKey, mark in pairs(fresh) do
        mark.undone = true
        if immuneGuids[key] then immuneGuids[key][familyKey] = nil end
        Core.ImmuneForget(ns.Shared(), mark.keys, familyKey)
        Core.ImmuneForget(ns.Shared(), keys, familyKey)
    end
    lastMark = nil
    ReadSavedImmunity(false)
    ApplyAllStates()
end

function TargetDebuffs.CheckStray()
    if not pendingImmuneAt or Now() - pendingImmuneAt <= Core.TIMER_IMMUNE_WINDOW then return end
    pendingImmuneAt = nil
    TargetDebuffs.StrayImmune()
end

function TargetDebuffs.RefreshImmunity()
    if ReadSavedImmunity(false) then ApplyAllStates() end
end

function TargetDebuffs.WatchRecast(familyKey)
    local key, keys = ImmuneKey(), TargetImmuneKeys()
    local mem = immuneGuids[key]
    if not (savedFamilies[familyKey] or (mem and mem[familyKey])) then return end
    local watch = { key = key, keys = keys, family = familyKey, serial = targetSerial }
    recastWatch = watch
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(Core.TIMER_IMMUNE_WINDOW + 0.1, function()
        if recastWatch ~= watch then return end
        recastWatch = nil
        if immuneGuids[watch.key] then immuneGuids[watch.key][watch.family] = nil end
        Core.ImmuneForget(ns.Shared(), watch.keys, watch.family)
        if watch.serial == targetSerial then
            ReadSavedImmunity(false)
            ApplyAllStates()
        end
    end)
end

function TargetDebuffs.SetTargetSiphonImmune(immune)
    immune = immune == true
    if immune == barSiphonImmune then return end
    barSiphonImmune = immune
    ApplyAllStates()
end

local keyFrame
local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }

local function PressedKeyText(key)
    if type(key) ~= "string" or MODIFIER_KEYS[key] then return nil end
    local full = key
    if IsShiftKeyDown() then full = "SHIFT-" .. full end
    if IsControlKeyDown() then full = "CTRL-" .. full end
    if IsAltKeyDown() then full = "ALT-" .. full end
    local text = type(GetBindingText) == "function" and Plain(GetBindingText, full, 1) or full
    return Core.ShortBindingText(text or full)
end

local heldKeys = {}
local watcher

local function ReleaseSlot(slot)
    heldKeys[slot] = nil
    if slot.button.SetKeyDown then slot.button:SetKeyDown(false) end
end

local KEY_HOLD_CAP = 3

local function Watch(_, elapsed)
    local any = false
    for slot, held in pairs(heldKeys) do
        held.age = held.age + elapsed
        local stillDown = type(IsKeyDown) == "function" and Plain(IsKeyDown, held.key)
        if stillDown == false or stillDown == nil or held.age > KEY_HOLD_CAP then
            ReleaseSlot(slot)
        else
            any = true
        end
    end
    if not any and watcher then watcher:SetScript("OnUpdate", nil) end
end

local function SetKeyDown(key, down)
    local text = PressedKeyText(key)
    if not text then return end
    for _, slot in ipairs(slots) do
        local label = slot.keyText
        if label and label == text and slot.button.SetKeyDown then
            if down then
                local held = heldKeys[slot]
                if held then held.age = 0 else heldKeys[slot] = { key = key, age = 0 } end
                slot.button:SetKeyDown(true)
                if watcher then watcher:SetScript("OnUpdate", Watch) end
            else
                ReleaseSlot(slot)
            end
        end
    end
end

local function EnsureKeyFrame()
    if keyFrame or InCombat() then return end
    local ok, made = pcall(CreateFrame, "Frame", nil, UIParent, "InsecureKeyboardInputPropagatorTemplate")
    if not ok or not made then return end
    keyFrame = made
    watcher = CreateFrame("Frame")
    pcall(made.EnableKeyboard, made, true)
    made:SetScript("OnKeyDown", function(_, key) SetKeyDown(key, true) end)
    made:SetScript("OnKeyUp", function(_, key) SetKeyDown(key, false) end)
end

function TargetDebuffs.Frame() return frame end
function TargetDebuffs.Header() return header end
function TargetDebuffs.Slots() return slots end

table.insert(ns.onSphere, function()
    frame = CreateFrame("Frame", "NecrosisOGTargetDebuffs", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:SetSize(ICON_SIZE, ICON_SIZE)
    frame:SetAlpha(ns.Dead() and 0 or 1)
    table.insert(ns.onDead, function() frame:SetAlpha(ns.Dead() and 0 or 1) end)

    header = CreateFrame("Frame", "NecrosisOGTargetDebuffsHeader", frame, "SecureHandlerStateTemplate")
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    header:SetSize(ICON_SIZE, ICON_SIZE)

    shade = frame:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(frame)
    shade:SetColorTexture(0.45, 0.15, 0.55, 0.35)
    shade:Hide()

    local title
    titleHolder, title = ns.Media.DragLabel(frame, frame, Text.SET_MISSING_TARGET)
    titleHolder:Hide()

    overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(frame)
    overlay:SetFrameLevel(frame:GetFrameLevel() + 20)
    overlay:RegisterForDrag("LeftButton")
    local function StartDrag()
        if placing then
            frame:StartMoving()
            dragging = true
            ns.Align.Start(frame)
        end
    end
    overlay:SetScript("OnDragStart", StartDrag)
    overlay:SetScript("OnDragStop", StopDrag)
    overlay:EnableMouse(false)
    overlay:Hide()

    handle = CreateFrame("Frame", nil, frame)
    handle:SetPoint("TOPLEFT", title, "TOPLEFT", -4, 2)
    handle:SetPoint("BOTTOMRIGHT", title, "BOTTOMRIGHT", 4, -2)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", StartDrag)
    handle:SetScript("OnDragStop", StopDrag)
    handle:EnableMouse(false)
    handle:Hide()

    ns.Align.Add(frame)
    ns.Align.Lift(frame)
    ns.Align.Clickable(overlay, "targetReminder", frame)
    ns.Align.Clickable(handle, "targetReminder", frame, nil, overlay)

    local events = CreateFrame("Frame")
    for _, ev in ipairs({
        "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "PLAYER_UPDATE_RESTING", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
        "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED",
        "UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "UPDATE_MACROS",
    }) do
        events:RegisterEvent(ev)
    end
    events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    events:RegisterUnitEvent("UNIT_COMBAT", "target")
    if ns.ImmuneList then
        ns.ImmuneList.Init()
        ns.ImmuneList.SetWanted(function() return Core.ImmuneHasNames(ns.Shared()) end)
        ns.ImmuneList.OnName(function(name)
            targetName = name
            if ReadSavedImmunity(false) then ApplyAllStates() end
        end)
    end
    events:RegisterUnitEvent("UNIT_HEALTH", "target")
    events:RegisterUnitEvent("UNIT_FLAGS", "target")
    events:RegisterUnitEvent("UNIT_FACTION", "target")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    if Core.FEATURES.wrackHelper then
        events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
        events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    end

    events:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, _, arg5)
        if event == "PLAYER_ENTERING_WORLD" then
            Rebuild()
        elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
            if type(arg1) == "string" then
                immuneGuids[arg1] = nil
                if TargetDebuffs.freshMarks then TargetDebuffs.freshMarks[arg1] = nil end
            end
        elseif event == "PLAYER_TARGET_CHANGED" then
            immuneGuids.target = nil
            if TargetDebuffs.freshMarks then TargetDebuffs.freshMarks.target = nil end
            pendingImmuneAt = nil
            targetSerial = targetSerial + 1
            recastWatch = nil
            if ns.ImmuneList then ns.ImmuneList.TargetChanged() end
            ReadSavedImmunity(true)
            targetAlive = HasLivingHostileTarget()
            ApplyAllStates()
        elseif event == "UNIT_HEALTH" or event == "UNIT_FLAGS" or event == "UNIT_FACTION" then
            local alive = HasLivingHostileTarget()
            if alive ~= targetAlive then
                targetAlive = alive
                ApplyAllStates()
            end
        elseif event == "PLAYER_REGEN_DISABLED" then
            UpdatePlacement()
            ApplyAlpha(true)
            UpdateVisibility()
        elseif event == "PLAYER_REGEN_ENABLED" then
            lastCombatEnd = Now()
            EnsureKeyFrame()
            castHistory = {}
            immuneGuids, TargetDebuffs.freshMarks = {}, nil
            pendingCombatUpdate = false
            if graceTimer and graceTimer.Cancel then graceTimer:Cancel() end
            if C_Timer and C_Timer.NewTimer then
                graceTimer = C_Timer.NewTimer(Core.SAFE_AREA_GRACE + 0.05, UpdateVisibility)
            elseif C_Timer and C_Timer.After then
                C_Timer.After(Core.SAFE_AREA_GRACE + 0.05, UpdateVisibility)
            end
            if pendingRebuild then
                Rebuild()
            else
                local spellChanged = false
                for _, byFamily in pairs(allSlots) do
                    for _, slot in pairs(byFamily) do
                        if slot.pendingResolved then
                            ApplySlotSpell(slot, slot.pendingResolved)
                            spellChanged = true
                        end
                    end
                end
                UpdatePlacement()
                UpdateVisibility()
                if spellChanged or keysDirtyInFight then QueueKeybindRefresh() end
                ApplyAllStates()
            end
        elseif event == "PLAYER_UPDATE_RESTING" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS"
            or event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_MOUNT_DISPLAY_CHANGED"
            or event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" then
            UpdateVisibility()
        elseif event == "UPDATE_BINDINGS" or event == "ACTIONBAR_SLOT_CHANGED" or event == "ACTIONBAR_PAGE_CHANGED"
            or event == "UPDATE_BONUS_ACTIONBAR" or event == "UPDATE_MACROS" then
            QueueKeybindRefresh()
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            local spellID = type(arg3) == "number" and arg3 or arg2
            if arg1 == "player" and type(spellID) == "number" and not IsSecret(spellID) then
                OnPlayerCast(spellID)
            end
        elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
            local spellID = type(arg3) == "number" and arg3 or arg2
            if arg1 == "player" and type(spellID) == "number" and not IsSecret(spellID) and WRACK_IDS[spellID] then
                localWrackChannel = true
                ApplyAllStates()
            end
        elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            if arg1 == "player" and localWrackChannel then
                localWrackChannel = false
                ApplyAllStates()
            end
        elseif event == "UNIT_COMBAT" then
            if arg1 == "target" and Core.IsImmuneText(arg2) then
                TargetDebuffs.CheckStray()
                local other = TargetDebuffs.lastOther
                local others = other and Core.ImmuneGuarded(other.at, other.window, Now())
                if lastDotFamily and (Now() - lastDotAt) <= Core.TIMER_IMMUNE_WINDOW then
                    if others and other.at >= lastDotAt then
                        recastWatch = nil
                        if other.item then HoldImmune() end
                    elseif TargetDebuffs.dotGuarded or ImmuneHeld() then
                        recastWatch = nil
                    else
                        TargetDebuffs.ConfirmImmune(lastDotFamily)
                    end
                elseif others then
                    if other.item then HoldImmune() end
                else
                    pendingImmuneAt = Now()
                    if C_Timer and C_Timer.After then
                        C_Timer.After(Core.TIMER_IMMUNE_WINDOW + 0.05, TargetDebuffs.CheckStray)
                    end
                end
            end
        end
    end)

    if ns.ActionButtons and ns.ActionButtons.OnChange then
        ns.ActionButtons.OnChange(QueueKeybindRefresh)
    end
    table.insert(ns.onSpellsChanged, function() Rebuild() end)
    if ns.Assign and ns.Assign.changed then
        table.insert(ns.Assign.changed, function()
            if InCombat() then pendingRebuild = true else Rebuild() end
        end)
    end
    table.insert(ns.onPlacing, function()
        UpdatePlacement()
        UpdateVisibility()
    end)
    table.insert(ns.onRecall, function(key)
        if key == nil or key == "targetReminder" then
            local cfg = Settings()
            local def = Core.DEFAULTS.timers.targetReminder
            cfg.x, cfg.y = def.x, def.y
            PositionFrame()
        end
    end)
    local function SetDemoData(on)
        ClearDemo()
        if on then
            local step = 0
            ns.DemoEvery(Core.DEMO.missingStep, function()
                StepDemo(step)
                step = step + 1
            end)
        end
        Rebuild()
    end
    table.insert(ns.onDemoData, SetDemoData)
    if ns.onPreview then
        table.insert(ns.onPreview, function(scope, on)
            if scope ~= "debuffs" then return end
            previewOn = on == true
            SetDemoData(on)
            SyncPreviewHighlight()
        end)
    end
    ns.OnSetting(Core.MISSING_SETTINGS, function()
        if C_Timer and C_Timer.After then C_Timer.After(0, Rebuild) else Rebuild() end
    end)

    Rebuild()
    EnsureKeyFrame()
    if C_Timer and C_Timer.After then
        C_Timer.After(1, function() Rebuild(); QueueKeybindRefresh() end)
        C_Timer.After(4, function() Rebuild(); QueueKeybindRefresh() end)
    end
end)

local immuneTest = {
    Lookup = function()
        ns.ImmuneList.Init()
        ns.ImmuneList.TargetChanged()
        return ns.ImmuneList.Ask() == true
    end,
    Immune = function(report)
        ns.ImmuneList.Init()
        return ns.ImmuneList.Request(function(name)
            local keys, family = Core.ImmuneKeys(nil, name), "probeTest"
            Core.ImmuneSave(ns.Shared(), keys, family)
            local known = Core.ImmuneKnown(ns.Shared(), keys)[family] == true
            Core.ImmuneForget(ns.Shared(), keys, family)
            report(name, known)
        end) == true
    end,
}

local immuneProbe = CreateFrame("Frame")
immuneProbe:RegisterEvent("PLAYER_LOGIN")
immuneProbe:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if ns.ImmuneList and ns.Game.Plain(C_AddOns and C_AddOns.IsAddOnLoaded, "NOGProbe") then
        _G.NecrosisOG_ImmuneTest = immuneTest
    end
end)
