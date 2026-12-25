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

-- demons, utility and curses buttons with their menu
local _, ns = ...
local Core, Text = ns.Core, ns.Text
local Buttons = ns.Buttons

local Menus = {}
ns.Menus = Menus

local MENU_BODY = [[
    local menu = self:GetFrameRef("menu")
    if menu:IsShown() then
        menu:Hide()
    else
        for i = 1, 2 do
            local other = self:GetFrameRef("other" .. i)
            if other then other:Hide() end
        end
        menu:Show()
    end
    return false
]]

local GUARD_SUMMON = [[
    if self:GetAttribute("holdSummon") then
        self:SetAttribute("holdSummon", nil)
        return false
    end
]]
local TOGGLE_MENU = [[ if button ~= "LeftButton" then return end ]] .. MENU_BODY

local UTILITY_CLICK = [[
    if button == "RightButton" and self:GetAttribute("opensAssign") and not IsModifierKeyDown() then
        local window = self:GetFrameRef("assignWindow")
        if window then
            if window:IsShown() then window:Hide() else window:Show() end
        end
        return false
    end
]] .. TOGGLE_MENU

local WINDOW_ITEM_CLICK = [[
    local window = self:GetFrameRef("assignWindow")
    if window then
        if window:IsShown() then window:Hide() else window:Show() end
    end
    local menu = self:GetFrameRef("menu")
    if not menu:GetAttribute("keepOpen") then menu:Hide() end
    return false
]]

local REMINDER_CLICK = [[
    if button == "RightButton" and IsControlKeyDown() and not IsShiftKeyDown() and not IsAltKeyDown() then return end
    if button ~= "LeftButton" then return nil, true end
]] .. MENU_BODY

local CLOSE_WITH_OWNER = [[
    local menu = self:GetFrameRef("menu")
    if menu then menu:Hide() end
]]

local BEFORE_SPELL = [[ return nil, true ]]

local AFTER_SPELL = Core.KEEP_SUMMON .. [[
    local menu = self:GetFrameRef("menu")
    if not menu:GetAttribute("keepOpen") then menu:Hide() end
]]

local MENUS = {
    demons = { list = Core.DEMON_MENU, art = "PetMenuButton", name = "NecrosisOGDemonsButton",
        menuName = "NecrosisOGDemonsMenu", spell = #(Core.SPELLS.senseDemons or {}) > 0 and "senseDemons" or "imp" },
    utility = { list = Core.UTILITY_MENU, art = "BuffMenuButton", name = "NecrosisOGUtilityButton",
        menuName = "NecrosisOGUtilityMenu", classAtlas = "warlock" },
    curses = { list = Core.CURSE_MENU, art = "CurseMenuButton", name = "NecrosisOGCursesButton",
        menuName = "NecrosisOGCursesMenu", spell = #(Core.SPELLS.deathCoil or {}) > 0 and "deathCoil" or "curseOfWeakness" },
}
local MENU_KEYS = { "utility", "demons", "curses" }
local menusHighlight = false

local SpellName, IsSecret, Plain, InCombat = ns.Game.SpellName, ns.Game.IsSecret, ns.Game.Plain, ns.Game.InCombat

-- if spell is switched off on menus tab
local function EntryOff(menuKey, entry)
    local off = ns.db.buttons.menuOff
    return Core.MenuEntryOff(off and off[menuKey], entry)
end

local function SwitchedOff(menuKey, entryKey)
    for _, entry in ipairs(MENUS[menuKey].list) do
        if entry.keys[1] == entryKey then return EntryOff(menuKey, entry) end
    end
    return false
end

local function Last(menuKey, saved)
    if not Core.SPELLS[saved] or SwitchedOff(menuKey, saved) then return nil end
    return Core.HighestKnown(Core.SPELLS[saved], Buttons.IsKnown)
end

local function LastDemon() return Last("demons", ns.db.buttons.lastDemon) end
local function LastCurse() return Last("curses", ns.db.buttons.lastCurse) end

-- last utility spell cast, entry and spell id
local function LastUtility()
    if Core.UTILITY_WINDOW and ns.db.buttons.lastUtility == Core.MenuEntryId(Core.UTILITY_WINDOW) then
        return Core.UTILITY_WINDOW
    end
    if Core.UTILITY_SWITCH and ns.db.buttons.lastUtility == Core.MenuEntryId(Core.UTILITY_SWITCH) then
        if EntryOff("utility", Core.UTILITY_SWITCH) then return nil end
        return Core.UTILITY_SWITCH
    end
    local entry = Core.SphereClickEntry(ns.db.buttons.lastUtility)
    if entry and EntryOff("utility", entry) then return nil end
    local id = entry and Core.PickSpell(entry.keys, Buttons.IsKnown)
    if not id then return nil end
    return entry, id
end

-- amplify curse id for right click of the item, nil when curse is not amplified or not learned
local function Amplify(entry)
    if not Core.AMPLIFY_KEYS[entry.keys[1]] then return nil end
    return Core.HighestKnown(Core.SPELLS.amplifyCurse, Buttons.IsKnown)
end

local menus = {}
local previewMenu

local function OpensQueue(key)
    return key == "ritualOfSummoning" and ns.SummonQueue ~= nil and ns.SummonQueue.Takes()
end

local function QueueClick(key, mouse)
    if mouse == "RightButton" and OpensQueue(key) and not IsModifierKeyDown() then ns.SummonQueue.Toggle() end
end

local function ItemTooltip(item)
    return function(tooltip)
        Buttons.SpellTooltip(tooltip, item.spellID, Core.SPELLS[item.entry.keys[1]][1])
        if item.spellID and OpensQueue(item.entry.keys[1]) then
            ns.Tips.Click(tooltip, "right", Text.ACT_SUMMON_QUEUE)
        end
        if item.entry.demon and item.spellID then
            if Core.HighestKnown(Core.SPELLS.felDomination, Buttons.IsKnown) then
                ns.Tips.Click(tooltip, "right", Text.ACT_FAST_SUMMON)
            end
        end
        if item.entry.demon and item.spellID then
            local buff, risky = ns.Controls.SacrificeInfo(item.entry.keys[1])
            if risky and buff then ns.Tips.Note(tooltip, string.format(Text.TIP_SACRIFICE_RISK, buff)) end
        end
        local amplify = item.spellID and Amplify(item.entry)
        if amplify then
            ns.Tips.Click(tooltip, "right", string.format(Text.ACT_THEN, SpellName(amplify) or "?", SpellName(item.spellID) or "?"))
        end
    end
end

local DressRing = Buttons.DressRing

local function AnchorFace(item, dx, dy)
    item.face:ClearAllPoints()
    item.face:SetPoint("CENTER", item, "CENTER", dx or 0, dy or 0)
end

local function NewFace(item, menu)
    local face = CreateFrame("Frame", nil, menu.faceOwner)
    face:SetSize(Core.MENU_ITEM_SIZE, Core.MENU_ITEM_SIZE)
    face:SetScale(menu.faceScale or 1)
    if menu.faceStrata then face:SetFrameStrata(menu.faceStrata) end
    face:SetFrameLevel(item:GetFrameLevel())
    item.icon:SetParent(face)
    item.icon:ClearAllPoints()
    item.icon:SetAllPoints(face)
    face.icon = item.icon
    item.face = face
    AnchorFace(item)

    face.open = face:CreateAnimationGroup()
    face.open.move = face.open:CreateAnimation("Translation")
    face.open.move:SetDuration(Core.MENU_OPEN)
    face.open.move:SetSmoothing("OUT")
    ns.Bars.AlphaStep(face.open, 0, 1, Core.MENU_OPEN)
    ns.Bars.ScaleStep(face.open, Core.MENU_GROW_FROM, 1, Core.MENU_OPEN)
    face.open:SetScript("OnFinished", function() AnchorFace(item) end)

    face.close = face:CreateAnimationGroup()
    face.close:SetToFinalAlpha(true)
    face.close.move = face.close:CreateAnimation("Translation")
    face.close.move:SetDuration(Core.MENU_CLOSE)
    face.close.move:SetSmoothing("IN")
    ns.Bars.AlphaStep(face.close, 1, 0, Core.MENU_CLOSE)
    ns.Bars.ScaleStep(face.close, 1, Core.MENU_GROW_FROM, Core.MENU_CLOSE):SetSmoothing("IN")
    face.close:SetScript("OnFinished", function()
        face:Hide()
        AnchorFace(item)
    end)

    ns.PopUpAnimation(face.open)
    ns.PopUpAnimation(face.close)
    face:Hide()
    return face
end

-- face fly out from menu button when open
local function OpenFace(item)
    local face = item.face
    face.close:Stop()
    face.open:Stop()
    face:SetAlpha(1)
    face:Show()
    if not ns.AnimationsOn() then return AnchorFace(item) end
    local dx, dy = item.dx or 0, item.dy or 0
    AnchorFace(item, -dx, -dy)
    face.open.move:SetOffset(dx, dy)
    face.open:Play()
end

-- face fly back into button then hide
local function CloseFace(item)
    local face = item.face
    face.open:Stop()
    AnchorFace(item)
    if ns.AnimationsOn() and face:IsVisible() then
        face.close.move:SetOffset(-(item.dx or 0), -(item.dy or 0))
        face.close:Play()
    else
        face.close:Stop()
        face:Hide()
    end
end

-- grey when spell can not cast now
local function Shade(item)
    local usable = true
    if not ns.demo then
        if not item.spellID then
            usable = false
        elseif Plain(C_Spell.IsSpellUsable, item.spellID) == false then
            usable = false
        end
    end
    item.icon:SetDesaturated(not usable)
end

local shaded = {}

local cooldownLengths = {}
local armourKeys = Core.CONTROL_BUTTONS.armour and Core.CONTROL_BUTTONS.armour.spells

local BUFFS = {
    unendingBreath = { "unendingBreath" },
}
if armourKeys and armourKeys[1] then
    BUFFS[armourKeys[1]] = armourKeys
end

if #(Core.SPELLS.detectInvisibility or {}) > 0 then
    BUFFS.detectInvisibility = { "detectInvisibility" }
end

local function BuffDuration(keys)
    local auras = C_UnitAuras
    if not auras then return end
    for _, key in ipairs(keys) do
        for _, id in ipairs(Core.SPELLS[key]) do
            local aura = Plain(auras.GetPlayerAuraBySpellID, id)
            if aura then
                local instance, length = aura.auraInstanceID, aura.duration
                if not IsSecret(instance) and instance then
                    local duration = Plain(auras.GetAuraDuration, "player", instance)
                    if duration then return duration, not IsSecret(length) and length or nil end
                end
            end
        end
    end
end

local function NoteLength(id)
    local ok, info = pcall(C_Spell.GetSpellCooldown, id)
    if not ok or type(info) ~= "table" then return end
    local length = info.duration
    if IsSecret(length) or type(length) ~= "number" then return end
    if length > 2 then cooldownLengths[id] = length end
end

-- cooldown parts on the frame, size px square
local function NewCooldown(frame, size)
    local width, height = size * Core.SWIPE_WIDTH, size * Core.SWIPE_HEIGHT
    local dimFrame = CreateFrame("Frame", nil, frame)
    dimFrame:SetAllPoints(frame)
    dimFrame:SetFrameLevel(frame:GetFrameLevel() + 1)
    local dim = dimFrame:CreateTexture(nil, "OVERLAY")
    dim:SetPoint("CENTER", frame, "CENTER", 0, 0)
    dim:SetSize(width, height)
    dim:SetTexture(Core.UiTexture("Swipe"))
    dim:SetVertexColor(0, 0, 0, 1)
    dim:SetAlpha(0)
    local swipe = ns.Durations.NewSwipe(frame, { size = size, level = 4 })
    local text = ns.Durations.NewTimeText(frame, swipe)
    local cd = { swipe = swipe, dim = dim, text = text, binding = ns.Durations.Text(text, "cooldown", "") }
    swipe:SetScript("OnCooldownDone", function()
        dim:SetAlpha(0)
        ns.Durations.HideText(cd.binding, text)
    end)
    return cd
end

local function ClearCooldown(cd)
    pcall(cd.swipe.SetCooldown, cd.swipe, 0, 0)
    cd.dim:SetAlpha(0)
    ns.Durations.HideText(cd.binding, cd.text)
end

-- draw cooldown of spell id, or time left of your buff
local function DrawCooldown(cd, id, buff)
    if not cd then return end
    if ns.demo or not id then return ClearCooldown(cd) end
    local duration, length
    if buff then
        duration, length = BuffDuration(buff)
    else
        duration = Plain(C_Spell.GetSpellCooldownDuration, id, true)
        if duration and not InCombat() then NoteLength(id) end
        length = cooldownLengths[id]
    end
    if not duration then return ClearCooldown(cd) end
    local okZero, zero = pcall(duration.IsZero, duration)
    if not okZero then return ClearCooldown(cd) end
    local hidden = IsSecret(zero)
    if not hidden and zero == true then return ClearCooldown(cd) end
    pcall(cd.swipe.SetReverse, cd.swipe, buff ~= nil)
    pcall(cd.swipe.SetCooldownFromDurationObject, cd.swipe, duration, true)
    if buff then
        cd.dim:SetAlpha(0)
    elseif not hidden then
        cd.dim:SetAlpha(1 - Core.COOLDOWN_DIM)
    elseif not pcall(cd.dim.SetAlphaFromBoolean, cd.dim, zero, 0, 1 - Core.COOLDOWN_DIM) then
        cd.dim:SetAlpha(0)
    end
    ns.Durations.ColourByLength(cd, length)
    ns.Durations.ShowText(cd.binding, duration)
end

local function UpdateCooldown(item) DrawCooldown(item.cd, item.spellID, BUFFS[item.entry.keys[1]]) end

local function CreateItem(menu, header, entry, menuKey, after)
    local item = Buttons.NewSecureButton(nil, menu, Core.MENU_ITEM_SIZE)
    item.entry = entry
    item.menuKey = menuKey
    local face = NewFace(item, menu)
    if entry.gameIcon then
        DressRing(face, Core.MENU_ICON_INSET, entry.art)
    else
        item.icon:SetTexture(Core.UiTexture(entry.art .. "-01"))
    end
    ns.Rings.Attach(face, item, entry.gameIcon and entry.keys[1] or entry.art)
    item.cd = NewCooldown(face, Core.MENU_ITEM_SIZE)
    if ns.RangeCover then
        ns.RangeCover.AddSpell(face, Core.MENU_ITEM_SIZE, item, function() return item.spellID, entry.keys[1] end)
    end
    item:HookScript("OnShow", function()
        Shade(item)
        UpdateCooldown(item)
        OpenFace(item)
    end)
    shaded[#shaded + 1] = item
    item:HookScript("OnHide", function() CloseFace(item) end)
    item.tooltip = ItemTooltip(item)
    local key = entry.keys[1]
    if entry.demon or key == "ritualOfSummoning" then
        item.speechSubject = function(mouse)
            if not item.spellID or (mouse == "RightButton" and OpensQueue(key)) then return nil end
            return key, key == "ritualOfSummoning" and "target" or nil
        end
    end
    if key == "ritualOfSummoning" then
        item.onPostClick = function(_, mouse) QueueClick(key, mouse) end
        if ns.SummonQueue then ns.SummonQueue.AddCue(face) end
    end
    SecureHandlerSetFrameRef(item, "menu", menu)
    local guarded = entry.demon or key == "demonicSacrifice"
    if guarded then
        item.summonKey = function(mouse)
            if item.spellID and (mouse == "LeftButton" or mouse == "RightButton") then return key end
        end
    end
    header:WrapScript(item, "OnClick", guarded and GUARD_SUMMON .. BEFORE_SPELL or BEFORE_SPELL, after or AFTER_SPELL)
    item:Hide()
    return item
end

-- set actions and picture of one spell, return if it shows
local function RefreshItem(item)
    local id = Core.PickSpell(item.entry.keys, Buttons.IsKnown)
    item.spellID = id
    local actions = Buttons.CastActions(id)
    -- right click cast the same as left click, some spell have own right click
    actions.type2, actions.spell2, actions.macrotext2 = actions.type1, actions.spell1, actions.macrotext1
    local amplify = id and Amplify(item.entry)
    local amplifyName, curseName = amplify and SpellName(amplify), id and SpellName(id)
    if amplifyName and curseName then
        actions.type2, actions.macrotext2 = "macro", Core.AmplifyCast(amplifyName, curseName)
    end
    if item.entry.demon then
        local domination = id and Core.HighestKnown(Core.SPELLS.felDomination, Buttons.IsKnown)
        local dominationName, demonName = domination and SpellName(domination), id and SpellName(id)
        local full = Core.DemonSummonMacro(dominationName, demonName)
        Buttons.SummonActions(item, actions, full, full and Core.DemonSummonMacro(dominationName, demonName, false, true))
    end
    if actions.type2 == "macro" then actions.spell2 = false end
    if OpensQueue(item.entry.keys[1]) then actions.type2, actions.spell2, actions.macrotext2 = false, false, false end
    Buttons.SetActions(item, actions)
    if item.entry.gameIcon then
        item.icon:SetTexture(Plain(C_Spell.GetSpellTexture, id or Core.SPELLS[item.entry.keys[1]][1]))
        item.icon:SetTexCoord(0.06, 0.94, 0.1, 0.98)
    end
    Shade(item)
    UpdateCooldown(item)
    if ns.demo then return true end
    if EntryOff(item.menuKey, item.entry) then return false end
    return id ~= nil or Buttons.DemoMode()
end

local function WindowItemPicture(item)
    item.icon:SetTexture(Core.ASSIGN_MENU_ICON)
    item.icon:SetTexCoord(0.06, 0.94, 0.1, 0.98)
end

local function CreateWindowItem(menu, header)
    local item = Buttons.NewSecureButton(nil, menu, Core.MENU_ITEM_SIZE)
    item.entry = Core.UTILITY_WINDOW
    item.menuKey = "utility"
    local face = NewFace(item, menu)
    DressRing(face, Core.MENU_ICON_INSET, "Ring")
    ns.Rings.Attach(face, item, Core.MenuEntryId(Core.UTILITY_WINDOW))
    WindowItemPicture(item)
    item:HookScript("OnShow", function() OpenFace(item) end)
    item:HookScript("OnHide", function() CloseFace(item) end)
    item.tooltip = function(tooltip)
        ns.Tips.Title(tooltip, Text.ASSIGN_TITLE)
        ns.Tips.Click(tooltip, "left", Text.ACT_RAID_ASSIGNMENTS)
    end
    item.onPreClick = function(_, mouse)
        if mouse ~= "LeftButton" and mouse ~= "RightButton" then return end
        if ns.db.buttons.lastUtility ~= Core.MenuEntryId(Core.UTILITY_WINDOW) then
            ns.db.buttons.lastUtility = Core.MenuEntryId(Core.UTILITY_WINDOW)
            Buttons.Refresh()
        end
    end
    SecureHandlerSetFrameRef(item, "menu", menu)
    if ns.AssignWindow then ns.AssignWindow.Link(item) end
    header:WrapScript(item, "OnClick", WINDOW_ITEM_CLICK)
    item:Hide()
    return item
end

local BADGE_SIZE, BADGE_INSET, BADGE_INSET_RING = 20, 7, 9
local WHERE_ATLAS = { raids = "worldquest-icon-raid", dungeons = "worldquest-icon-dungeon" }
local AFTER_SWITCH = [[
    local menu = self:GetFrameRef("menu")
    if button ~= "RightButton" and not menu:GetAttribute("keepOpen") then menu:Hide() end
]]

local function WhereBadge(host, width, inset)
    local unit = width / Core.MENU_ITEM_SIZE
    local size = BADGE_SIZE * unit
    local badge = CreateFrame("Frame", nil, host)
    badge:SetSize(size, size)
    badge:SetPoint("CENTER", host, "TOPLEFT", inset * unit, -inset * unit)
    badge:SetFrameLevel(host:GetFrameLevel() + 4)
    badge.icon = badge:CreateTexture(nil, "ARTWORK")
    badge.icon:SetColorTexture(0.05, 0.05, 0.05, 1)
    Buttons.DressRing(badge, Core.MENU_ICON_INSET * size / Core.MENU_ITEM_SIZE, "Ring")
    badge.mark = badge:CreateTexture(nil, "ARTWORK", nil, 1)
    badge.mark:SetPoint("CENTER")
    badge.mark:SetSize(size * 0.8, size * 0.85)
    badge:Hide()
    return badge
end

local function ShowWhere(badge)
    badge.mark:SetAtlas(ns.Controls.ConsumablesInDungeons() and WHERE_ATLAS.dungeons or WHERE_ATLAS.raids)
    badge:Show()
end

local function SwitchPicture(icon)
    icon:SetTexture(Plain(C_Item.GetItemIconByID, Core.UTILITY_SWITCH.iconItem))
    icon:SetTexCoord(0.06, 0.94, 0.1, 0.98)
    icon:SetDesaturated(not ns.Controls.ConsumablesOn() and not ns.demo)
end

-- update icon of consumable switch
function Menus.ShowConsumableSwitch()
    local state = menus.utility
    local item = state and state.switchItem
    if not item then return end
    SwitchPicture(item.icon)
    item.lit:SetShown(ns.Controls.ConsumablesOn())
    ShowWhere(item.badge)
    ns.Tips.Redraw(item)
    if LastUtility() == Core.UTILITY_SWITCH then
        SwitchPicture(state.button.icon)
        ShowWhere(state.button.whereBadge)
        ns.Tips.Redraw(state.button)
    end
end

local function CreateSwitchItem(menu, header)
    local item = Buttons.NewSecureButton(nil, menu, Core.MENU_ITEM_SIZE)
    item.entry = Core.UTILITY_SWITCH
    item.menuKey = "utility"
    local face = NewFace(item, menu)
    DressRing(face, Core.MENU_ICON_INSET, "Ring")
    item.lit = ns.Rings.NewGlow(face, "supremePower")
    item.lit:Hide()
    ns.Rings.Attach(face, item, "supremePower")
    item.badge = WhereBadge(face, Core.MENU_ITEM_SIZE, BADGE_INSET)
    item:HookScript("OnShow", function()
        Menus.ShowConsumableSwitch()
        OpenFace(item)
    end)
    item:HookScript("OnHide", function() CloseFace(item) end)
    item.tooltip = function(tooltip)
        ns.Tips.Title(tooltip, Text.CONSUMABLE_SWITCH)
        ns.Tips.Line(tooltip, Text.TIP_CONSUMABLE_SWITCH)
        local combat = InCombat()
        if not combat then
            ns.Tips.Click(tooltip, "left", ns.Controls.ConsumablesOn() and Text.ACT_HIDE or Text.ACT_SHOW)
        end
        ns.Tips.Click(tooltip, "right", ns.Controls.ConsumablesInDungeons() and Text.ACT_CONSUMABLE_RAIDS
            or Text.ACT_CONSUMABLE_DUNGEONS)
        if combat then ns.Tips.Note(tooltip, Text.CONSUMABLE_SWITCH_IN_COMBAT) end
        ns.Tips.Note(tooltip, ns.Controls.ConsumableNote())
    end
    item.onPostClick = function(_, mouse)
        if mouse == "RightButton" then
            ns.SetSetting("reminderBar.consumablesInDungeons", not ns.Controls.ConsumablesInDungeons())
            return
        end
        if mouse ~= "LeftButton" or InCombat() then return end
        ns.Controls.ToggleConsumables()
        local id = Core.MenuEntryId(Core.UTILITY_SWITCH)
        if ns.db.buttons.lastUtility ~= id then
            ns.db.buttons.lastUtility = id
            Buttons.Refresh()
        end
    end
    SecureHandlerSetFrameRef(item, "menu", menu)
    header:WrapScript(item, "OnClick", BEFORE_SPELL, AFTER_SWITCH)
    item:Hide()
    return item
end

local PlaceMenu
local LinkReminder

-- menu name, left click and right click
local function MenuTooltip(key)
    local Tips = ns.Tips
    return function(tooltip)
        if key == "demons" then
            Tips.Title(tooltip, Text.TIP_DEMONS_TITLE)
            Tips.Click(tooltip, "left", Text.ACT_OPEN_MENU)
            local last = LastDemon()
            if last then Tips.Click(tooltip, "right", SpellName(last) or "?") end
            local buff, risky = ns.Controls.SacrificeInfo(last and ns.db.buttons.lastDemon)
            if buff then Tips.Note(tooltip, string.format(risky and Text.TIP_SACRIFICE_RISK or Text.TIP_SACRIFICE_ACTIVE, buff)) end
        elseif key == "curses" then
            Tips.Title(tooltip, Text.TIP_CURSES_TITLE)
            Tips.Click(tooltip, "left", Text.ACT_OPEN_MENU)
            local last = LastCurse()
            if last then Tips.Click(tooltip, "right", SpellName(last) or "?") end
        else
            Tips.Title(tooltip, Text.TIP_UTILITY_TITLE)
            Tips.Click(tooltip, "left", Text.ACT_OPEN_MENU)
            local entry, id = LastUtility()
            if Core.UTILITY_WINDOW and entry == Core.UTILITY_WINDOW then
                Tips.Click(tooltip, "right", Text.ACT_RAID_ASSIGNMENTS)
            elseif Core.UTILITY_SWITCH and entry == Core.UTILITY_SWITCH then
                Tips.Click(tooltip, "right", string.format(ns.Controls.ConsumablesOn() and Text.ACT_HIDE_WHAT
                    or Text.ACT_SHOW_WHAT, Text.CONSUMABLE_SWITCH))
            elseif id and OpensQueue(entry.keys[1]) then
                Tips.Click(tooltip, "right", Text.ACT_SUMMON_QUEUE)
            elseif id then
                Tips.Click(tooltip, "right", SpellName(id) or "?")
            end
        end
    end
end

local function GameIcon(def)
    if def.spell then
        local icon = Plain(C_Spell.GetSpellTexture, Core.SPELLS[def.spell][1])
        if icon then return "texture", icon end
    elseif def.classAtlas then
        local atlas = GetClassAtlas and GetClassAtlas(def.classAtlas) or ("classicon-" .. def.classAtlas)
        if not (C_Texture and C_Texture.GetAtlasInfo) or C_Texture.GetAtlasInfo(atlas) then return "atlas", atlas end
    end
    return nil
end

local function LastEntry(key)
    if key == "utility" then return (LastUtility()) end
    local last = key == "demons" and LastDemon() or key == "curses" and LastCurse()
    if not last then return nil end
    local saved = key == "demons" and ns.db.buttons.lastDemon or ns.db.buttons.lastCurse
    for _, entry in ipairs(MENUS[key].list) do
        if entry.keys[1] == saved then return entry end
    end
    return nil
end

local ShowRing = Buttons.ShowRing

-- button picture is last spell's, else game icon in grey ring
local function WearPicture(key)
    local button = menus[key].button
    local entry = LastEntry(key)
    button.icon:SetDesaturated(false)
    if button.whereBadge then button.whereBadge:Hide() end
    if Core.UTILITY_SWITCH and entry == Core.UTILITY_SWITCH then
        ShowRing(button, true)
        SwitchPicture(button.icon)
        ShowWhere(button.whereBadge)
        ns.Rings.SetKey(button, "supremePower")
        return nil
    end
    if Core.UTILITY_WINDOW and entry == Core.UTILITY_WINDOW then
        ShowRing(button, true)
        button.icon:SetTexture(Core.ASSIGN_MENU_ICON)
        button.icon:SetTexCoord(0.06, 0.94, 0.1, 0.98)
        ns.Rings.SetKey(button, Core.MenuEntryId(entry))
        return nil
    end
    local known = entry and Core.PickSpell(entry.keys, Buttons.IsKnown)
    if entry and entry.gameIcon then
        local id = known or Core.SPELLS[entry.keys[1]][1]
        local icon = Plain(C_Spell.GetSpellTexture, id)
        if icon then
            ShowRing(button, true)
            button.icon:SetTexture(icon)
            button.icon:SetTexCoord(0.06, 0.94, 0.1, 0.98)
            ns.Rings.SetKey(button, entry.keys[1])
            return known, BUFFS[entry.keys[1]]
        end
    elseif entry then
        ShowRing(button, false)
        button.icon:SetTexture(Core.UiTexture(entry.art .. "-01"))
        button.icon:SetTexCoord(0, 1, 0, 1)
        ns.Rings.SetKey(button, entry.art)
        return known, BUFFS[entry.keys[1]]
    end
    local kind, value = GameIcon(MENUS[key])
    if not kind then return end
    ShowRing(button, true)
    ns.Rings.SetKey(button, MENUS[key].spell or "classWarlock")
    if kind == "atlas" then
        button.icon:SetAtlas(value)
    else
        button.icon:SetTexture(value)
        button.icon:SetTexCoord(0.06, 0.94, 0.1, 0.98)
    end
end

local function WearGameIcon(key)
    local button = menus[key].button
    local entry = LastEntry(key)
    button.picturedKey = entry and entry.keys[1]
    button.cdSpell, button.cdBuff = WearPicture(key)
    DrawCooldown(button.cd, button.cdSpell, button.cdBuff)
    if ns.SummonQueue then ns.SummonQueue.RefreshCues() end
end

local function CreateMenu(key, sphere, header)
    local def = MENUS[key]
    local button = Buttons.NewSecureButton(def.name, sphere, Core.BUTTON_SIZE)
    button:SetScale(Core.BUTTON_SCALE)
    button.icon:SetTexture(Core.UiTexture(def.art .. "-01"))
    ns.Rings.Attach(button, button, def.art)
    button.cd = NewCooldown(button, Core.BUTTON_SIZE)
    button.tooltip = MenuTooltip(key)
    if key == "curses" and ns.RangeCover then
        ns.RangeCover.AddSpell(button, Core.BUTTON_SIZE, button, function()
            if button.cdSpell then return button.cdSpell, ns.db.buttons.lastCurse end
        end)
    end
    if key == "demons" then
        button.summonKey = function(mouse)
            if mouse == "RightButton" and LastDemon() then return ns.db.buttons.lastDemon end
        end
        button.speechSubject = button.summonKey
    end

    if key == "demons" then
        local pulse = ns.Rings.NewGlow(button, def.spell, true)
        pulse:SetFrameLevel(button:GetFrameLevel() + 6)
        pulse:Hide()
        pulse.beat = pulse:CreateAnimationGroup()
        pulse.beat:SetLooping("BOUNCE")
        local fade = pulse.beat:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(Core.STONE_PULSE_DIM)
        fade:SetDuration(Core.STONE_PULSE)
        if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
        button.pulse = pulse
    end

    local menu = CreateFrame("Frame", def.menuName, button, "SecureHandlerBaseTemplate")
    menu:SetSize(1, 1)
    menu:SetPoint("CENTER", button, "CENTER", 0, 0)
    menu:Hide()
    menu.faceOwner = button
    ns.Sounds.Menu(menu)
    if ns.AutoHide then ns.AutoHide.AddMenu(menu) end
    menu:HookScript("OnShow", function() ns.Used("use.menu" .. key:sub(1, 1):upper() .. key:sub(2)) end)
    menu:HookScript("OnHide", function()
        if previewMenu == key then previewMenu = nil end
    end)
    SecureHandlerSetFrameRef(button, "menu", menu)
    header:WrapScript(button, "OnClick", (key == "demons" and GUARD_SUMMON .. TOGGLE_MENU) or (key == "utility" and UTILITY_CLICK)
        or TOGGLE_MENU)
    header:WrapScript(button, "OnHide", CLOSE_WITH_OWNER)

    local items = {}
    for i, entry in ipairs(def.list) do items[i] = CreateItem(menu, header, entry, key) end
    menus[key] = { button = button, menu = menu, items = items }
    button.beforeClick = function() if not menu:IsShown() then PlaceMenu(key) end end
    if key == "utility" and Core.UTILITY_WINDOW then
        menus[key].windowItem = CreateWindowItem(menu, header)
        if ns.AssignWindow then ns.AssignWindow.Link(button) end
    end
    if key == "utility" and Core.UTILITY_SWITCH then
        button.whereBadge = WhereBadge(button, Core.BUTTON_SIZE, BADGE_INSET_RING)
        menus[key].switchItem = CreateSwitchItem(menu, header)
    end
    Buttons.AddSlot(key, button)
    if key == "utility" then
        local function LastKey()
            local entry = LastUtility()
            return entry and entry.keys[1]
        end
        button.onPostClick = function(_, mouse)
            QueueClick(LastKey(), mouse)
            if mouse == "RightButton" and not IsModifierKeyDown() and Core.UTILITY_SWITCH
                and LastUtility() == Core.UTILITY_SWITCH then
                ns.Controls.ToggleConsumables()
            end
        end
        if ns.SummonQueue then
            ns.SummonQueue.AddCue(button, function() return OpensQueue(button.picturedKey) end)
        end
    end
end

local function OrderedItems(key)
    local state = menus[key]
    local byEntry, ordered = {}, {}
    for _, item in ipairs(state.items) do byEntry[item.entry] = item end
    if state.windowItem then byEntry[state.windowItem.entry] = state.windowItem end
    if state.switchItem then byEntry[state.switchItem.entry] = state.switchItem end
    local list = key == "utility" and Core.UTILITY_ORDER or MENUS[key].list
    for _, entry in ipairs(Core.OrderMenu(list, ns.db.buttons.menuOrder[key])) do
        if byEntry[entry] then ordered[#ordered + 1] = byEntry[entry] end
    end
    return ordered
end

local function ScreenFit(anchor, item)
    local cx, cy = anchor:GetCenter()
    local screen = UIParent
    local from, to = item:GetEffectiveScale(), screen:GetEffectiveScale()
    if type(cx) ~= "number" or type(cy) ~= "number" or type(from) ~= "number" or type(to) ~= "number" or to <= 0 then
        return nil
    end
    local own = anchor:GetEffectiveScale()
    if type(own) ~= "number" then return nil end
    return cx * own / to, cy * own / to, from / to, screen:GetWidth(), screen:GetHeight()
end

PlaceMenu = function(key)
    local state = menus[key]
    local placed = state.placed
    if not placed or #placed == 0 or InCombat() then return end
    local shiftX, shiftY = Core.MenuShift(ns.db.buttons.menuOffset and ns.db.buttons.menuOffset[key])
    local direction = ns.db.buttons.menuDirection[key]
    local cx, cy, unit, w, h = ScreenFit(state.button, placed[1])
    if cx then direction = Core.MenuFlip(key, direction, #placed, shiftX, shiftY, cx, cy, unit, w, h) end
    for shown, item in ipairs(placed) do
        item:ClearAllPoints()
        local x, y = Core.MenuOffset(key, shown, direction)
        item.dx, item.dy = x + shiftX, y + shiftY
        item:SetPoint("CENTER", state.button, "CENTER", item.dx, item.dy)
    end
end

local function RefreshMenu(key)
    local state = menus[key]
    local shown = 0
    WearGameIcon(key)
    state.menu:SetAttribute("keepOpen", ns.db.buttons.menuCloses ~= true)
    local ordered, visible, spells = OrderedItems(key), {}, 0
    local windowItem, switchItem = state.windowItem, state.switchItem
    for i, item in ipairs(ordered) do
        if item ~= windowItem and item ~= switchItem then
            visible[i] = RefreshItem(item) and true or false
            if visible[i] then spells = spells + 1 end
        end
    end
    if windowItem then WindowItemPicture(windowItem) end
    if switchItem then Menus.ShowConsumableSwitch() end
    local placed = {}
    for i, item in ipairs(ordered) do
        if item == windowItem or item == switchItem then visible[i] = spells > 0 and not EntryOff(key, item.entry) end
        if visible[i] then
            shown = shown + 1
            placed[shown] = item
        end
    end
    state.placed = placed
    PlaceMenu(key)
    for i, item in ipairs(ordered) do
        if visible[i] then item:Show() else item:Hide() end
    end
    state.button.wanted = spells > 0
    if key == "utility" then
        local entry, id = LastUtility()
        if entry and OpensQueue(entry.keys[1]) then id = nil end
        local cast = Buttons.CastActions(id)
        Buttons.SetActions(state.button, { type2 = cast.type1, spell2 = cast.spell1, macrotext2 = cast.macrotext1,
            opensAssign = Core.UTILITY_WINDOW ~= nil and entry == Core.UTILITY_WINDOW })
    end
    if key == "demons" or key == "curses" then
        local last
        if key == "demons" then last = LastDemon() else last = LastCurse() end
        Buttons.SetActions(state.button, { type2 = last and "spell" or false, spell2 = last or false, macrotext2 = false })
    end
end

Buttons.OnCreate(function(sphere, header)
    for _, key in ipairs(MENU_KEYS) do CreateMenu(key, sphere, header) end
    for _, key in ipairs(MENU_KEYS) do
        local n = 0
        for _, other in ipairs(MENU_KEYS) do
            if other ~= key then
                n = n + 1
                SecureHandlerSetFrameRef(menus[key].button, "other" .. n, menus[other].menu)
            end
        end
    end
    LinkReminder()
end)

local PICK_AFTER = [[
    local owner = self:GetFrameRef("owner")
    local macro = self:GetAttribute("againmacro")
    local avoid = owner:GetAttribute("avoidDemon")
    local key = self:GetAttribute("demonKey")
    if macro and avoid ~= "unknown" and key ~= avoid and not (key == "incubus" and avoid == "succubus") then
        owner:SetAttribute("type2", "macro")
        owner:SetAttribute("summonfull", macro)
        owner:SetAttribute("summonkeep", self:GetAttribute("againkeep"))
        owner:SetAttribute("againart", self:GetAttribute("againart"))
    end
    local menu = self:GetFrameRef("menu")
    if not menu:GetAttribute("keepOpen") then menu:Hide() end
]] .. Core.KEEP_SUMMON

local picker

LinkReminder = function()
    if not (picker and menus.demons) then return end
    for _, item in ipairs(menus.demons.items) do SecureHandlerSetFrameRef(item, "owner", picker.owner) end
end

function Menus.SetPulse(key, on)
    local button = menus[key] and menus[key].button
    local pulse = button and button.pulse
    if not pulse then return end
    pulse:SetShown(on == true)
    if on then
        if not pulse.beat:IsPlaying() then pulse.beat:Play() end
    else
        pulse.beat:Stop()
    end
end

-- owner is demon reminder, header is secure header
function Menus.AttachDemonPicker(owner, header)
    local menu = CreateFrame("Frame", "NecrosisOGDemonReminderMenu", owner, "SecureHandlerBaseTemplate")
    menu:SetSize(1, 1)
    menu:SetPoint("CENTER", owner, "CENTER", 0, 0)
    menu:SetScale(Core.BUTTON_SCALE / Core.CONTROL_ICON_SCALE)
    menu:SetFrameStrata("HIGH")
    menu:Hide()
    ns.Sounds.Menu(menu)
    if ns.AutoHide then ns.AutoHide.AddMenu(menu) end
    menu.faceOwner, menu.faceScale, menu.faceStrata = owner, Core.BUTTON_SCALE / Core.CONTROL_ICON_SCALE, "HIGH"
    SecureHandlerSetFrameRef(owner, "menu", menu)
    header:WrapScript(owner, "OnClick", GUARD_SUMMON .. REMINDER_CLICK, Core.KEEP_SUMMON)
    header:WrapScript(owner, "OnHide", CLOSE_WITH_OWNER)
    local items = {}
    for _, entry in ipairs(Core.DEMON_MENU) do
        if entry.demon then
            local item = CreateItem(menu, header, entry, "demons", PICK_AFTER)
            SecureHandlerSetFrameRef(item, "owner", owner)
            items[#items + 1] = item
        end
    end
    picker = { owner = owner, menu = menu, items = items }
    owner.beforeClick = function() if not menu:IsShown() then Menus.PlacePicker() end end
    LinkReminder()
end

local function PlacePicker()
    local placed = picker and picker.placed
    if not placed or #placed == 0 or InCombat() then return end
    local sign = 1
    local cx, cy, unit, w, h = ScreenFit(picker.owner, placed[1])
    if cx and Core.DemonPickerFlip(#placed, cx, cy, unit, w, h) then sign = -1 end
    for shown, item in ipairs(placed) do
        item:ClearAllPoints()
        item.dx, item.dy = 0, sign * Core.DemonPickerOffset(shown)
        item:SetPoint("CENTER", picker.owner, "CENTER", item.dx, item.dy)
    end
end

function Menus.PlacePicker() PlacePicker() end

local function RefreshPicker()
    if not picker then return end
    picker.menu:SetAttribute("keepOpen", ns.db.buttons.menuCloses ~= true)
    local domination = Core.HighestKnown(Core.SPELLS.felDomination, Buttons.IsKnown)
    local dominationName = domination and SpellName(domination)
    picker.placed = {}
    local keep = {}
    for _, item in ipairs(picker.items) do
        local on = RefreshItem(item) and true or false
        keep[item] = on
        if on then
            picker.placed[#picker.placed + 1] = item
            local demonName = item.spellID and SpellName(item.spellID)
            item:SetAttribute("againmacro", demonName and Core.DemonAgainMacro(dominationName, demonName) or nil)
            item:SetAttribute("againkeep", demonName and Core.DemonAgainMacro(dominationName, demonName, true) or nil)
            item:SetAttribute("againart", item.entry.keys[1])
            item:SetAttribute("demonKey", item.entry.keys[1])
        end
    end
    PlacePicker()
    for _, item in ipairs(picker.items) do
        if keep[item] then item:Show() else item:Hide() end
    end
end

function Menus.Reflow()
    for _, key in ipairs(MENU_KEYS) do
        if menus[key] then PlaceMenu(key) end
    end
    PlacePicker()
end

Buttons.OnLaidOut(Menus.Reflow)

local function SyncMenuHighlight()
    if not (ns.Align and ns.Align.NewLoopHighlight) then return end
    for _, other in ipairs(MENU_KEYS) do
        local state = menus[other]
        if state then
            local active = menusHighlight and previewMenu == other and state.menu:IsShown()
            if state.button then
                local onBtn = active and state.button:IsShown()
                if onBtn then state.button.menuHighlight = state.button.menuHighlight or ns.Align.NewLoopHighlight(state.button, "round") end
                ns.Align.SetLoopHighlight(state.button.menuHighlight, onBtn)
            end
            for _, item in ipairs(state.items or {}) do
                if item.face then
                    local onItem = active and item:IsShown()
                    if onItem then item.face.menuHighlight = item.face.menuHighlight or ns.Align.NewLoopHighlight(item.face, "round") end
                    ns.Align.SetLoopHighlight(item.face.menuHighlight, onItem)
                end
            end
            for _, name in ipairs({ "windowItem", "switchItem" }) do
                local face = state[name] and state[name].face
                if face then
                    local onItem = active and state[name]:IsShown()
                    if onItem then face.menuHighlight = face.menuHighlight or ns.Align.NewLoopHighlight(face, "round") end
                    ns.Align.SetLoopHighlight(face.menuHighlight, onItem)
                end
            end
        end
    end
end

Buttons.OnRefresh(function()
    for _, key in ipairs(MENU_KEYS) do RefreshMenu(key) end
    RefreshPicker()
    SyncMenuHighlight()
end)

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, _, unit, _, spellID)
    if unit ~= "player" or IsSecret(spellID) then return end
    local demon, curse = Core.DemonKey(spellID), Core.CurseKey(spellID)
    local utility = Core.UtilityKey(spellID)
    local utilityEntry = utility and Core.SphereClickEntry(utility)
    if utilityEntry and EntryOff("utility", utilityEntry) then utility = nil end
    local menuCurse = curse
    if demon and SwitchedOff("demons", demon) then demon = nil end
    if menuCurse and SwitchedOff("curses", menuCurse) then menuCurse = nil end
    if utility and utility ~= ns.db.buttons.lastUtility then
        ns.db.buttons.lastUtility = utility
        Buttons.Refresh()
    end
    if demon and demon ~= ns.db.buttons.lastDemon then
        ns.db.buttons.lastDemon = demon
        Buttons.Refresh()
    elseif menuCurse and menuCurse ~= ns.db.buttons.lastCurse then
        ns.db.buttons.lastCurse = menuCurse
        Buttons.Refresh()
    end
    if curse and Core.IsBaneKey(curse) and ns.db.buttons.lastBane ~= curse then
        ns.db.buttons.lastBane = curse
        Buttons.Refresh()
    end
end)

table.insert(ns.onSphere, function() events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player") end)

local usableEvents = CreateFrame("Frame")
usableEvents:SetScript("OnEvent", function()
    for _, item in ipairs(shaded) do
        if item:IsVisible() then Shade(item) end
    end
end)

table.insert(ns.onSphere, function()
    usableEvents:RegisterEvent("SPELL_UPDATE_USABLE")
    usableEvents:RegisterEvent("BAG_UPDATE_DELAYED")
end)

local cooldownEvents = CreateFrame("Frame")

local function UpdateAllCooldowns()
    for _, item in ipairs(shaded) do
        if item:IsVisible() then UpdateCooldown(item) end
    end
    for _, key in ipairs(MENU_KEYS) do
        local button = menus[key] and menus[key].button
        if button then DrawCooldown(button.cd, button.cdSpell, button.cdBuff) end
    end
end

cooldownEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        Menus.Preview(nil)
        Menus.ShowConsumableSwitch()
        return
    end
    if event == "UNIT_AURA" then
        for _, item in ipairs(shaded) do
            if BUFFS[item.entry.keys[1]] and item:IsVisible() then UpdateCooldown(item) end
        end
        local button = menus.utility and menus.utility.button
        if button and button.cdBuff then DrawCooldown(button.cd, button.cdSpell, button.cdBuff) end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then Menus.ShowConsumableSwitch() end
    UpdateAllCooldowns()
    if event == "UNIT_SPELLCAST_SUCCEEDED" and C_Timer and C_Timer.After then C_Timer.After(0.3, UpdateAllCooldowns) end
end)

table.insert(ns.onSphere, function()
    cooldownEvents:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    cooldownEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
    cooldownEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
    cooldownEvents:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    cooldownEvents:RegisterUnitEvent("UNIT_AURA", "player")
end)

function Menus.Preview(key)
    if not key then
        local open = previewMenu
        previewMenu = nil
        local state = open and menus[open]
        if state and state.menu:IsShown() then
            if ns.Sounds and ns.Sounds.Hush then ns.Sounds.Hush(state.menu) end
            pcall(state.menu.Hide, state.menu)
        end
        SyncMenuHighlight()
        return
    end
    if InCombat() or not menus[key] then return end
    if previewMenu == key and menus[key].menu:IsShown() then
        SyncMenuHighlight()
        return
    end
    previewMenu = nil
    for _, other in ipairs(MENU_KEYS) do
        local state = menus[other]
        if other ~= key and state and state.menu:IsShown() then
            if ns.Sounds and ns.Sounds.Hush then ns.Sounds.Hush(state.menu) end
            pcall(state.menu.Hide, state.menu)
        end
    end
    previewMenu = key
    local menu = menus[key].menu
    if not menu:IsShown() then
        if ns.Sounds and ns.Sounds.HushShow then ns.Sounds.HushShow(menu) end
        menu:Show()
    end
    SyncMenuHighlight()
end

function Menus.EditFlash(key)
    local state = menus[key]
    if not (state and state.menu:IsShown() and ns.Align and ns.Align.NewEditFlash) then return end
    local function FlashItem(item)
        if item and item:IsShown() and item.face then
            item.face.editFlash = item.face.editFlash or ns.Align.NewEditFlash(item.face)
            ns.Align.PlayEditFlash(item.face.editFlash)
        end
    end
    for _, item in ipairs(state.items) do FlashItem(item) end
    FlashItem(state.windowItem)
    FlashItem(state.switchItem)
end

if ns.onPreview then
    table.insert(ns.onPreview, function(scope, on)
        if scope == "menus" then
            menusHighlight = on == true
            if not on then Menus.Preview(nil) else SyncMenuHighlight() end
        end
    end)
end

Menus.State = function(key) return menus[key] end
Menus.Picker = function() return picker end
Menus.PreviewKey = function() return previewMenu end

ns.OnSetting("reminderBar.consumablesInDungeons", function() Menus.ShowConsumableSwitch() end)
