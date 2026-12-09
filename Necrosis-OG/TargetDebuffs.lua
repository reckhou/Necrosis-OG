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
local TIME_FONT = ns.Durations.TimeFont(Core.TARGET_DEBUFF_TIME_SIZE)
local KEY_FONT = ns.Durations.TimeFont(Core.TARGET_DEBUFF_KEY_SIZE)

local frame, header, overlay, shade, titleHolder, handle
local slots = {}
local slotsByFamily = {}
local allSlots = {}
local nextSlotId = 0
local slotById = {}

local latency = 0
local lastCombatEnd
local graceTimer
local pendingRebuild = false
local pendingCombatUpdate = false
local pendingBindRefresh = false
local dragging = false
local placing = false

local castHistory = {}
local warnSchedule
local barWrackChannel = false
local localWrackChannel = false
local barSiphonImmune = false
local lastSiphonCastAt
local immuneGuids = {}
local targetImmuneByHit = false

local HAS_SIPHON = type(Core.SPELLS.siphonLife) == "table" and #Core.SPELLS.siphonLife > 0
local WRACK_IDS = Core.SPELLS.wrack and Core.SpellIdSet({ "wrack" }) or {}
local SIPHON_IDS = HAS_SIPHON and Core.SpellIdSet({ "siphonLife" }) or {}

local function Now() return type(GetTime) == "function" and GetTime() or 0 end
local function Knows(id) return id and Plain(C_SpellBook.IsSpellKnown, id) == true or false end
local function KnowsFamily(id) return Knows(id) or (id and Plain(IsPlayerSpell, id) == true or false) end

local function Settings()
    return ns.db and ns.db.timers and ns.db.timers.targetReminder or Core.DEFAULTS.timers.targetReminder
end

local function IsEnabled()
    local cfg = Settings()
    return cfg.on ~= false and Core.TargetDebuffModeOrDefault(cfg.mode) == "persistent"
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

local function IsSiphonImmuneNow()
    if not HAS_SIPHON then return false end
    if barSiphonImmune or targetImmuneByHit then return true end
    local guid = Plain(UnitGUID, "target")
    if guid and immuneGuids[guid] then return true end
    if Plain(UnitExists, "target") == true and type(UnitCreatureType) == "function" then
        local ok, _, typeID = pcall(UnitCreatureType, "target")
        if ok and not IsSecret(typeID) and typeID and Core.SIPHON_IMMUNE_TYPES and Core.SIPHON_IMMUNE_TYPES[typeID] then
            return true
        end
    end
    return false
end

local function HasLivingHostileTarget()
    if Plain(UnitExists, "target") ~= true then return false end
    if Plain(UnitIsDeadOrGhost, "target") == true then return false end
    return Plain(UnitCanAttack, "player", "target") == true
end

local function TargetHistoryKey()
    local guid = Plain(UnitGUID, "target")
    return guid or "target"
end

local function InsetFor(size)
    return Core.MENU_ICON_INSET * size / Core.MENU_ITEM_SIZE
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
        for _, button in ipairs(ns.ActionButtons.Bar()) do
            local slot = ns.ActionButtons.Slot(button)
            if type(slot) == "number" and not IsSecret(slot) and type(GetActionInfo) == "function" then
                local ok, kind, id, sub = pcall(GetActionInfo, slot)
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
    local scale = Core.ClampScale(cfg.scale) / Core.TARGET_SCALE_BASE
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
    local scale = Core.ClampScale(cfg.scale) / Core.TARGET_SCALE_BASE
    cfg.x = Core.ClampTargetOffset(math.floor(x * scale - cx + 0.5))
    cfg.y = Core.ClampTargetOffset(math.floor(y * scale - cy + 0.5))
    PositionFrame()
end

local function UpdatePlacement()
    if not frame then return end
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
        return
    end
    if placing or ns.demo then
        if type(RegisterStateDriver) == "function" then
            RegisterStateDriver(header, "visibility", "show")
        end
        header:Show()
        frame:Show()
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
end

local function SetWarn(slot, on)
    if on then
        slot.warn:Show()
        if slot.warnBlink and not slot.warnBlink:IsPlaying() then slot.warnBlink:Play() end
    else
        if slot.warnBlink then slot.warnBlink:Stop() end
        slot.warn:Hide()
    end
end

local function UpdateWarn(id)
    local slot = slotById[id]
    if not slot then return end
    local now, endsAt = Now(), slot.endsAt
    local immune = slot.familyKey == "siphonLife" and IsSiphonImmuneNow()
    if not endsAt or now >= endsAt or not HasLivingHostileTarget() then
        slot.endsAt = nil
        SetWarn(slot, false)
        warnSchedule.Cancel(id)
        return
    end
    if IsWrackHeld() or immune then
        SetWarn(slot, false)
        warnSchedule.At(id, endsAt)
        return
    end
    local lead = slot.lead or Core.FlashLead(slot.familyKey, slot.castKey)
    if lead <= 0 then
        SetWarn(slot, false)
        warnSchedule.At(id, endsAt)
        return
    end
    local startAt = endsAt - Core.AddLatency(lead, latency)
    SetWarn(slot, now >= startAt)
    warnSchedule.At(id, now >= startAt and endsAt or startAt)
end

warnSchedule = ns.Durations.NewSchedule(UpdateWarn)

local function ApplySlotState(slot)
    local button = slot.button
    local icon = slot.icon
    local immune = slot.familyKey == "siphonLife" and IsSiphonImmuneNow()
    local demo = ns.demo == true
    local hostile = HasLivingHostileTarget()
    local clickable = IsClickable()

    if ns.Rings and ns.Rings.SetEnabled then
        ns.Rings.SetEnabled(button, clickable and not immune and not demo)
    end

    if slot.immuneCross then
        slot.immuneCross:SetShown(immune and not demo)
    end

    if immune and not demo then
        if slot.blink then slot.blink:Stop() end
        icon:SetDesaturated(true)
        icon:SetAlpha(Core.TARGET_DEBUFF_IMMUNE_ALPHA)
        if slot.keybind then slot.keybind:SetAlpha(Core.TARGET_DEBUFF_IMMUNE_ALPHA) end
        SetWarn(slot, false)
        return
    end

    if demo then
        if slot.blink then slot.blink:Stop() end
        icon:SetDesaturated(false)
        icon:SetAlpha(Core.TARGET_DEBUFF_READY_DIM)
        if slot.keybind then slot.keybind:SetAlpha(1) end
        return
    end

    if not hostile then
        if slot.blink then slot.blink:Stop() end
        icon:SetDesaturated(true)
        icon:SetAlpha(Core.TARGET_DEBUFF_IDLE_DIM)
        if slot.keybind then slot.keybind:SetAlpha(1) end
        return
    end

    icon:SetDesaturated(false)
    if slot.keybind then slot.keybind:SetAlpha(1) end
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
        UpdateWarn(slot.id)
    end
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
    if ns.Rings then ns.Rings.SetKey(slot.button, resolved.castKey) end
    if ns.Tips and ns.Tips.Redraw then ns.Tips.Redraw(slot.button) end
end

local function UpdateKeybinds()
    pendingBindRefresh = false
    local show = ShowKeybinds()
    for i, slot in ipairs(slots) do
        if not slot.keybind then break end
        if not show then
            slot.keybind:SetText("")
            slot.keybind:Hide()
        elseif ns.demo then
            slot.keybind:SetText(tostring(i))
            slot.keybind:Show()
        else
            local castKey = slot.castKey
            local spellID = slot.iconSpell
            local text = ResolveKeybind(slot.familyKey, castKey, spellID)
            if text and text ~= "" then
                slot.keybind:SetText(text)
                slot.keybind:Show()
            else
                slot.keybind:SetText("")
                slot.keybind:Hide()
            end
        end
    end
end

local function QueueKeybindRefresh()
    if pendingBindRefresh then return end
    pendingBindRefresh = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0, UpdateKeybinds)
    else
        UpdateKeybinds()
    end
end

local function CreateSlot(familyDef)
    nextSlotId = nextSlotId + 1
    local buttonName = "NecrosisOGTargetDebuffSlot" .. nextSlotId
    local button = CreateFrame("Button", buttonName, header, "SecureActionButtonTemplate")
    button:SetSize(ICON_SIZE, ICON_SIZE)
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("type1", "spell")
    button:SetAttribute("unit1", "target")

    local inset = InsetFor(ICON_SIZE)
    local icon = button:CreateTexture(nil, "ARTWORK")
    Inside(icon, button, inset)
    local mask = button:CreateMaskTexture()
    mask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)

    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints(button)
    ring:SetTexture(Core.UiTexture("Ring-01"))

    local auraHolder = CreateFrame("Frame", nil, button)
    auraHolder:SetAllPoints(button)
    auraHolder:SetFrameLevel(button:GetFrameLevel() + 2)

    local keyHolder
    local container = CreateFrame("AuraContainer", nil, auraHolder, "CustomAuraContainerTemplate")
    container:SetAllPoints(auraHolder)
    local function Call(method, ...)
        if type(container[method]) ~= "function" then return end
        pcall(container[method], container, ...)
    end
    local axis = type(AnchorUtil) == "table" and AnchorUtil.FlowLayoutAxis or nil
    local flow = type(AnchorUtil) == "table" and AnchorUtil.FlowDirection or nil
    Call("SetUnit", "target")
    Call("SetFilter", FILTER)
    Call("SetFlowLayoutAxis", axis and axis.Horizontal or 0)
    Call("SetFlowLayoutAnchorPoint", "TOPLEFT")
    Call("SetFlowLayoutGrowthDirection", flow and flow.Right or 1, flow and flow.Down or -1)
    Call("SetFlowLayoutPadding", 0, 0, 0, 0)
    Call("SetFlowLayoutMaximumLineSize", ICON_SIZE + 1)
    Call("AddAuraGroup", familyDef.key, FILTER, {
        maxFrameCount = 1,
        candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = Core.SpellIdSet(familyDef.keys) },
        layout = { elementWidth = ICON_SIZE, elementHeight = ICON_SIZE, elementSpacing = 0, lineSpacing = 0 },
        initializeFrame = function(auraButton)
            ns.Debuffs.RoundIcon(auraButton, ICON_SIZE, TIME_FONT, false, Core.FlashLead(familyDef.key))
            if auraButton.EnableMouse then auraButton:EnableMouse(false) end
        end,
    })

    local cover = CreateFrame("Frame", nil, button)
    cover:SetAllPoints(button)
    cover:SetFrameLevel(button:GetFrameLevel() + 4)

    local warn = cover:CreateTexture(nil, "OVERLAY", nil, 1)
    Inside(warn, button, inset)
    warn:SetColorTexture(0, 0, 0, 1)
    local warnMask = cover:CreateMaskTexture()
    warnMask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    warnMask:SetAllPoints(warn)
    warn:AddMaskTexture(warnMask)
    warn:Hide()

    local top = CreateFrame("Frame", nil, button)
    top:SetAllPoints(button)
    top:SetFrameLevel(button:GetFrameLevel() + 7)

    local LAYOUT = "DisableUntrustedLayoutScriptsTemplate"
    local probe
    local okProbe, made = pcall(CreateFrame, "AuraContainer", nil, button, "CustomAuraContainerTemplate," .. LAYOUT)
    if okProbe and made then
        probe = made
        local function P(method, ...)
            if type(probe[method]) == "function" then pcall(probe[method], probe, ...) end
        end
        P("SetEnabled", false)
        probe:EnableMouse(false)
        probe:SetAlpha(0)
        P("SetFlowLayoutAxis", axis and axis.Horizontal or 0)
        P("SetFlowLayoutAnchorPoint", "TOPLEFT")
        P("SetFlowLayoutGrowthDirection", flow and flow.Right or 1, flow and flow.Down or -1)
        P("SetFlowLayoutPadding", 0, 0, 0, 0)
        P("SetFlowLayoutMaximumLineSize", ICON_SIZE + 1)
        P("AddAuraGroup", familyDef.key, FILTER, {
            maxFrameCount = 1,
            candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = Core.SpellIdSet(familyDef.keys) },
            layout = { elementWidth = ICON_SIZE, elementHeight = 1, elementSpacing = 0, lineSpacing = 0 },
            initializeFrame = function(auraButton)
                auraButton:SetSize(1, 1)
                auraButton:EnableMouse(false)
            end,
        })
        probe:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        P("SetUnit", "target")
        P("SetEnabled", true)
    end
    local keyClip = CreateFrame("Frame", nil, top, LAYOUT)
    keyClip:SetAllPoints(top)
    keyClip:EnableMouse(false)
    keyClip:SetClipsChildren(true)
    keyHolder = CreateFrame("Frame", nil, keyClip, LAYOUT)
    keyHolder:SetAllPoints(keyClip)
    keyHolder:EnableMouse(false)
    local keybind = keyHolder:CreateFontString(nil, "OVERLAY")
    keybind:SetFontObject(KEY_FONT)
    keybind:SetTextColor(Core.TARGET_DEBUFF_KEY_COLOUR[1], Core.TARGET_DEBUFF_KEY_COLOUR[2], Core.TARGET_DEBUFF_KEY_COLOUR[3])
    keybind:SetShadowColor(0, 0, 0, 1)
    keybind:SetShadowOffset(1, -1)
    if probe then
        keybind:SetPoint("TOPRIGHT", probe, "TOPRIGHT", ICON_SIZE - 3, -3)
    else
        keybind:SetPoint("TOPRIGHT", top, "TOPRIGHT", -3, -3)
    end
    keybind:SetJustifyH("RIGHT")
    keybind:Hide()
    local halo = {}
    for i, offset in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 }, { 0, -2 }, { 0, 2 }, { -2, 0 }, { 2, 0 } }) do
        local copy = keyHolder:CreateFontString(nil, "ARTWORK")
        copy:SetFontObject(KEY_FONT)
        copy:SetTextColor(0, 0, 0)
        copy:SetJustifyH("RIGHT")
        copy:SetPoint("TOPRIGHT", keybind, "TOPRIGHT", offset[1], offset[2])
        copy:Hide()
        halo[i] = copy
    end
    local function FollowKey()
        local text = keybind:GetText()
        local shown = keybind:IsShown() and type(text) == "string" and text ~= ""
        for _, copy in ipairs(halo) do
            copy:SetText(shown and text or "")
            copy:SetShown(shown)
            copy:SetAlpha(keybind:GetAlpha() * 0.5)
        end
    end
    if type(hooksecurefunc) == "function" then
        for _, method in ipairs({ "SetText", "Show", "Hide", "SetAlpha" }) do
            pcall(hooksecurefunc, keybind, method, FollowKey)
        end
    end

    local immuneCross
    if familyDef.key == "siphonLife" then
        immuneCross = top:CreateTexture(nil, "OVERLAY")
        immuneCross:SetSize(16, 16)
        immuneCross:SetPoint("CENTER", top, "CENTER", 0, 0)
        immuneCross:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
        immuneCross:SetAlpha(0.85)
        immuneCross:Hide()
    end

    local slot = {
        id = nextSlotId,
        familyKey = familyDef.key,
        def = familyDef,
        ids = Core.SpellIdSet(familyDef.keys),
        button = button,
        icon = icon,
        ring = ring,
        container = container,
        cover = cover,
        warn = warn,
        warnBlink = ns.Debuffs.CreateBlink(warn, 0, 1 - Core.FLASH_LOW),
        blink = ns.Debuffs.CreateBlink(icon),
        keybind = keybind,
        keyHolder = keyHolder,
        probe = probe,
        immuneCross = immuneCross,
        demoIcon = ns.Debuffs.DemoIcon(button, ICON_SIZE, TIME_FONT, false, Core.FlashLead(familyDef.key), 3),
    }
    slotById[slot.id] = slot

    ns.RangeCover.AddSpell(cover, ICON_SIZE, button, function()
        if ns.demo or not HasLivingHostileTarget() then return nil end
        if slot.familyKey == "siphonLife" and IsSiphonImmuneNow() then return nil end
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

    ns.Rings.Attach(button, button, familyDef.key, { icon = false })
    if button.ringFx and button.ringFx.frame then button.ringFx.frame:SetFrameLevel(button:GetFrameLevel() + 6) end
    local fx = button.ringFx
    if fx and fx.frame then
        local function Overlay(blend, r, g, b, alpha)
            local texture = fx.frame:CreateTexture(nil, "ARTWORK", nil, 1)
            Inside(texture, button, inset)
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
            if ns.Rings and ns.Rings.SetKeyPressed then ns.Rings.SetKeyPressed(button, keyDown) end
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
    local scale = Core.ClampScale(cfg.scale) / Core.TARGET_SCALE_BASE
    local opacity = Core.ClampOpacity(cfg.opacity) / 100
    header:SetAlpha(opacity)

    for _, slot in pairs(allSlots) do
        slot.button:Hide()
        if slot.container and slot.container.SetEnabled then
            pcall(slot.container.SetEnabled, slot.container, false)
        end
    end
    slots = {}
    slotsByFamily = {}

    local enabled = IsEnabled()
    local clickable = IsClickable()
    local spellState = BuildSpellState()

    if enabled then
        local off = ns.db.timers.trackOff
        local order = ns.db.timers.trackOrder
        for _, def in ipairs(Core.OrderEnemySlots(order)) do
            if not (off and off[def.key]) then
                local resolved = Core.TargetDebuffSpell(def.key, spellState)
                if resolved then
                    local slot = allSlots[def.key]
                    if not slot then
                        slot = CreateSlot(def)
                        allSlots[def.key] = slot
                    end
                    local idx = #slots
                    slots[idx + 1] = slot
                    slotsByFamily[def.key] = slot
                    slot.button:ClearAllPoints()
                    slot.button:SetPoint("TOPLEFT", header, "TOPLEFT", idx * ICON_STEP, 0)
                    slot.button:EnableMouse(clickable)
                    ApplySlotSpell(slot, resolved)
                    if slot.container and slot.container.SetEnabled then
                        pcall(slot.container.SetEnabled, slot.container, not ns.demo)
                    end
                    slot.button:Show()
                end
            end
        end
    end

    local width = math.max(1, #slots) * ICON_SIZE + math.max(0, #slots - 1) * Core.TARGET_DEBUFF_GAP
    frame:SetSize(width, ICON_SIZE)
    header:SetSize(width, ICON_SIZE)
    PositionFrame()
    UpdatePlacement()
    UpdateVisibility()
    UpdateKeybinds()
    ApplyAllStates()
end

local function ClearDemo()
    for _, slot in pairs(allSlots) do
        ns.Debuffs.StopDemoIcon(slot.demoIcon)
        if slot.demoRange then slot.demoRange:SetAlpha(0) end
    end
end

local function StepDemo(step)
    local now = Now()
    for i, slot in ipairs(slots) do
        if i <= 2 then
            local len = 14 + i * 2
            local rem = ((len - (step * 2 + i * 3)) % len)
            if rem < 2 then rem = len - 1 end
            ns.Debuffs.RunDemoIcon(slot.demoIcon, slot.iconSpell or Core.SPELLS.corruption[1], now - (len - rem), len)
        elseif i == 3 then
            ns.Debuffs.RunDemoIcon(slot.demoIcon, slot.iconSpell or Core.SPELLS.corruption[1], now - 11, 14)
        else
            ns.Debuffs.StopDemoIcon(slot.demoIcon)
        end
        if not slot.demoRange then
            local tex = slot.cover:CreateTexture(nil, "OVERLAY", nil, 3)
            tex:SetPoint("CENTER", slot.button, "CENTER", 0, 0)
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
    local families = Core.EnemySlotsKnown(KnowsFamily, true, ns.db and ns.db.timers and ns.db.timers.trackOff,
        ns.db and ns.db.timers and ns.db.timers.trackOrder)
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
    if not IsEnabled() or ns.demo then return end
    if HAS_SIPHON and SIPHON_IDS[spellID] then
        lastSiphonCastAt = Now()
    end
    local familyKey = Core.EnemySlotOfSpell(spellID)
    local spellKey = familyKey and Core.EnemySlotSpellKey(familyKey, spellID) or nil
    if not familyKey and Core.DEMONIC_BRAND_TALENT and KnowsFamily(Core.DEMONIC_BRAND_TALENT) then
        local spName = SpellName(Core.SEARING_PAIN)
        if spName and SpellName(spellID) == spName then
            familyKey = "demonicBrand"
            spellKey = "demonicBrand"
        end
    end
    if not familyKey then return end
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

    local length = ns.Debuffs.DebuffLength(spellID)
    if length and length > 0 then
        local seenLate = latency / 2
        slot.castKey = spellKey or slot.castKey
        slot.lead = Core.FlashLead(familyKey, spellKey)
        slot.endsAt = Now() + math.max(0, length - seenLate)
        ApplySlotState(slot)
        UpdateWarn(slot.id)
    end
end

function TargetDebuffs.SetWrackChannel(active)
    active = active == true
    if active == barWrackChannel then return end
    barWrackChannel = active
    ApplyAllStates()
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
        local label = slot.keybind and slot.keybind:IsShown() and slot.keybind:GetText() or nil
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
    events:RegisterUnitEvent("UNIT_COMBAT", "target")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    if Core.FEATURES.wrackHelper then
        events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
        events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    end

    events:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, _, arg5)
        if event == "PLAYER_ENTERING_WORLD" then
            latency = ns.Debuffs.Latency()
            Rebuild()
        elseif event == "PLAYER_TARGET_CHANGED" then
            targetImmuneByHit = false
            ApplyAllStates()
        elseif event == "PLAYER_REGEN_DISABLED" then
            UpdatePlacement()
            UpdateVisibility()
        elseif event == "PLAYER_REGEN_ENABLED" then
            lastCombatEnd = Now()
            EnsureKeyFrame()
            castHistory = {}
            immuneGuids = {}
            targetImmuneByHit = false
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
                for _, slot in pairs(allSlots) do
                    if slot.pendingResolved then ApplySlotSpell(slot, slot.pendingResolved) end
                end
                UpdatePlacement()
                UpdateVisibility()
                QueueKeybindRefresh()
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
            if HAS_SIPHON and arg1 == "target" and lastSiphonCastAt
                and (Now() - lastSiphonCastAt) <= Core.TIMER_RESIST_WINDOW
                and Core.IsImmuneText(arg2, arg5) then
                targetImmuneByHit = true
                local guid = Plain(UnitGUID, "target")
                if guid then immuneGuids[guid] = true end
                ApplyAllStates()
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
    table.insert(ns.onDemoData, function(on)
        ClearDemo()
        if on then
            local step = 0
            ns.DemoEvery(Core.DEMO.missingStep, function()
                StepDemo(step)
                step = step + 1
            end)
        end
        Rebuild()
    end)
    ns.OnSetting(Core.MISSING_SETTINGS, function()
        local function Apply()
            latency = ns.Debuffs.Latency()
            Rebuild()
        end
        if C_Timer and C_Timer.After then C_Timer.After(0, Apply) else Apply() end
    end)

    Rebuild()
    EnsureKeyFrame()
    if C_Timer and C_Timer.After then
        C_Timer.After(1, function() Rebuild(); QueueKeybindRefresh() end)
        C_Timer.After(4, function() Rebuild(); QueueKeybindRefresh() end)
    end
end)
