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
local Core, Text = ns.Core, ns.Text
local Buttons = ns.Buttons
local Bars = ns.Bars

local Controls = {}
ns.Controls = Controls

local NAMES = { armour = "NecrosisOGArmourButton", healthstone = "NecrosisOGHealthstoneAlertButton",
    soulLink = "NecrosisOGSoulLinkAlertButton", demon = "NecrosisOGDemonAlertButton",
    sacrifice = "NecrosisOGSacrificeAlertButton", weaponStone = "NecrosisOGWeaponStoneAlertButton",
    weaponOil = "NecrosisOGWizardOilAlertButton",
    soulstone = "NecrosisOGSoulstoneAlertButton", shards = "NecrosisOGShardsAlertButton",
    unendingBreath = "NecrosisOGBreathAlertButton",
    food = "NecrosisOGFoodAlertButton", flask = "NecrosisOGFlaskAlertButton", elixir = "NecrosisOGElixirAlertButton",
    detectInvisibility = "NecrosisOGDetectInvisibilityAlertButton" }

local TITLES = { healthstone = "TIP_ALERT_HEALTHSTONE_TITLE", soulstone = "TIP_ALERT_SOULSTONE_TITLE",
    demon = "TIP_DEMONS_TITLE" }
local TIPS = { armour = "TIP_ALERT_NOT_ON", healthstone = "TIP_ALERT_HEALTHSTONE", soulLink = "TIP_ALERT_NOT_ON",
    demon = "TIP_ALERT_DEMON", sacrifice = "TIP_ALERT_NOT_ON", weaponStone = "TIP_ALERT_WEAPON_STONE",
    weaponOil = "TIP_ALERT_OIL", soulstone = "TIP_ALERT_SOULSTONE", shards = "TIP_ALERT_SHARDS", unendingBreath = "TIP_ALERT_BREATH",
    food = "TIP_ALERT_NOT_ON", flask = "TIP_ALERT_NOT_ON", elixir = "TIP_ALERT_NOT_ON", detectInvisibility = "TIP_ALERT_NOT_ON" }
local CLICKS = { armour = "ACT_CAST", healthstone = "ACT_CREATE", soulLink = "ACT_CAST",
    sacrifice = "ACT_CAST", soulstone = "ACT_USE_FRIEND", unendingBreath = "ACT_CAST_SELF",
    detectInvisibility = "ACT_CAST_SELF" }
local Tips = ns.Tips
local SOUND = 8959
local buttons = {}
local bar

local function Saved(key) return ns.db.controlButtons[key] end

local IsSecret, Plain, SpellName, InCombat = ns.Game.IsSecret, ns.Game.Plain, ns.Game.SpellName, ns.Game.InCombat

local function StoneShiftDown()
    return IsShiftKeyDown() and not IsControlKeyDown() and not Plain(IsAltKeyDown)
end

local function WeaponStonePicture(button)
    local kind = (StoneShiftDown() and button.shiftKind) or button.stoneKind or "firestone"
    if kind == button.shownStoneKind then return end
    button.shownStoneKind = kind
    local def = ns.Stones.Definition(kind)
    local held = ns.Stones.State()[kind]
    local icon = held and C_Item and Plain(C_Item.GetItemIconByID, held.id)
    if not icon then
        local id = Core.PickSpell({ def.create }, Buttons.IsKnown) or Core.SPELLS[def.create][1]
        icon = Plain(C_Spell.GetSpellTexture, id)
    end
    button.item.face.icon:SetTexture(icon or Core.UiTexture(def.art .. "-02"))
    if icon then button.item.face.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94) else button.item.face.icon:SetTexCoord(0, 1, 0, 1) end
    Bars.SetRing(button.item, def.art)
end

local function StoneActionText(kind, use)
    if not kind then return end
    local name = kind == "firestone" and Text.SET_BUTTON_FIRESTONE or Text.SET_BUTTON_SPELLSTONE
    return string.format(use and Text.ACT_APPLY_STONE or Text.ACT_CREATE_STONE, name)
end

local function ReminderTitle(key, button)
    local def = Core.CONTROL_BUTTONS[key]
    return (TITLES[key] and Text[TITLES[key]]) or (def.label and Text[def.label]) or SpellName(button.spellID)
        or SpellName(Core.SPELLS[def.spells[#def.spells]][1]) or ""
end

local UpdateShown, ArmUse, ReadTracked

local nameAwaited = {}

local function ItemName(item, button)
    if not (item and C_Item) then return nil end
    local name = Plain(C_Item.GetItemNameByID, item)
    if not name then
        nameAwaited[item] = button
        C_Item.RequestLoadItemDataByID(item)
    end
    return name
end

local test
local TEST_SECONDS = 3600

local function ItemBuff(item)
    for kind, groups in pairs(Core.TRACKED) do
        for _, group in ipairs(groups) do
            for _, entry in ipairs(group.items) do
                if entry.item == item then return entry.buff, kind end
            end
        end
    end
    return Core.WELL_FED_AURAS[1], "food"
end

local function FakeBuff(buff, seconds)
    test.buffs[buff] = seconds and GetTime() + seconds or nil
    for i = #test.given, 1, -1 do
        if test.given[i] == buff then table.remove(test.given, i) end
    end
    if seconds then
        table.insert(test.given, buff)
        C_Timer.After(seconds + 0.1, function() UpdateShown() end)
    end
end

local function TestDrink(item)
    local buff, kind = ItemBuff(item)
    if kind == "flask" then
        for _, id in ipairs(Core.FLASK_AURAS) do FakeBuff(id, nil) end
    end
    FakeBuff(buff, TEST_SECONDS)
    UpdateShown()
end

local dismissedUntil = {}

local function DismissClick(mouse)
    return mouse == "RightButton" and IsControlKeyDown() and not IsShiftKeyDown() and not Plain(IsAltKeyDown)
end

local function Dismiss(key, button)
    local due = GetTime() + Core.REMINDER_DISMISS_SECONDS
    dismissedUntil[key] = due
    ns.Print(string.format(Text.REMINDER_DISMISSED, ReminderTitle(key, button), Core.REMINDER_DISMISS_SECONDS / 60))
    if not Buttons.Refresh() then UpdateShown() end
    C_Timer.After(Core.REMINDER_DISMISS_SECONDS, function()
        if dismissedUntil[key] == due and GetTime() >= due then
            dismissedUntil[key] = nil
            Buttons.Refresh()
        end
    end)
end

local function Tooltip(tooltip, key, button)
    Tips.Title(tooltip, ReminderTitle(key, button))
    if button.warning and (Controls.ReadyChecking() or Core.CONTROL_BUTTONS[key].beforeBoss) then
        Tips.Line(tooltip, string.format(Text.TIP_ALERT_EXPIRING_MINUTES, Core.WarnWindow(true, nil, key) / 60))
    elseif button.warning then
        Tips.Line(tooltip, string.format(Text.TIP_ALERT_EXPIRING, Core.UsualWarnWindow(key)))
    else
        local use = Core.CONTROL_BUTTONS[key].use
        local missing = { food = Text.TIP_ALERT_FOOD, flask = Text.TIP_ALERT_FLASK, elixir = Text.TIP_ALERT_ELIXIR }
        local line = key == "demon" and button.guiding and Text.TIP_GUIDED_DEMON or missing[use] or Text[TIPS[key]]
        if use == "food" then line = string.format(line, Core.CONTROL_BUTTONS[key].minPoints) end
        if use == "elixir" then
            local names = {}
            for _, wanted in ipairs(ReadTracked(Core.CONTROL_BUTTONS[key]).missing) do names[#names + 1] = Text[wanted.label] end
            if #names > 0 then line = string.format(Text.TIP_ALERT_MISSING, table.concat(names, ", ")) end
        end
        Tips.Line(tooltip, line)
    end
    if Core.CONTROL_BUTTONS[key].noClick then
        Tips.Click(tooltip, "ctrlRight", string.format(Text.ACT_REMINDER_DISMISS, Core.REMINDER_DISMISS_SECONDS / 60))
        Tips.Note(tooltip, Text.REMINDER_RAID_ONLY_NOTE)
        return
    end
    if key == "demon" then
        Tips.Click(tooltip, "left", Text.ACT_CHOOSE_DEMON)
        if button.spellID then Tips.Click(tooltip, "right", SpellName(button.spellID) or "?") end
        Tips.Click(tooltip, "ctrlRight", string.format(Text.ACT_REMINDER_DISMISS, Core.REMINDER_DISMISS_SECONDS / 60))
        if button.spellID then
            local buff, risky = Controls.SacrificeInfo(button.demonKey)
            if risky and buff then Tips.Note(tooltip, string.format(Text.TIP_SACRIFICE_RISK, buff)) end
            local domination = Core.HighestKnown(Core.SPELLS.felDomination, Buttons.IsKnown)
            if domination then
                Tips.Note(tooltip, string.format(Text.TIP_DOMINATION_IN_COMBAT, SpellName(domination) or "?"))
            end
        end
    elseif key == "weaponStone" then
        Tips.Click(tooltip, "any", StoneActionText(button.stoneKind, button.useKind))
        Tips.Click(tooltip, "shift", StoneActionText(button.shiftKind, button.shiftUse))
    elseif key == "weaponOil" then
        if button.oilItem then
            local name = ItemName(button.oilItem, button) or Text.SET_ALERT_OIL
            Tips.Click(tooltip, "any", string.format(Text.ACT_APPLY_STONE, name))
        end
    elseif key == "soulstone" and ns.SoulstoneShortcut
        and ns.SoulstoneShortcut.Listing(button:GetAttribute("ssShortcut")) then
        Tips.Click(tooltip, "left", Text.ACT_SOULSTONE_TARGET)
        if not Core.FEATURES.soulstoneDirectCast then Tips.Click(tooltip, "right", Text.ACT_CREATE) end
    elseif key == "soulstone" then
        Tips.Click(tooltip, "any", (button.useKind or Core.FEATURES.soulstoneDirectCast) and Text.ACT_USE_FRIEND or Text.ACT_CREATE)
    elseif Core.CONTROL_BUTTONS[key].use then
        if button.useItem then
            local name = ItemName(button.useItem, button) or ReminderTitle(key, button)
            Tips.Click(tooltip, "shift", string.format(Text.ACT_USE_ITEM, name))
        end
    elseif key == "shards" then
        local name = SpellName(button.spellID) or SpellName(Core.SPELLS.drainSoul[1]) or "?"
        Tips.Click(tooltip, "any", string.format(Text.ACT_CAST_RANK1, name))
    else
        Tips.Click(tooltip, "any", Text[CLICKS[key]])
    end
    if key ~= "demon" and not Core.CONTROL_BUTTONS[key].alwaysShow then
        Tips.Click(tooltip, "ctrlRight", string.format(Text.ACT_REMINDER_DISMISS, Core.REMINDER_DISMISS_SECONDS / 60))
    end
    if key == "weaponOil" then
        if not button.oilItem then Tips.Note(tooltip, Text.NO_WIZARD_OIL) end
        Tips.Note(tooltip, Controls.ConsumableNote())
    end
    local use = Core.CONTROL_BUTTONS[key].use
    if use then
        if not button.useItem then
            local wanted = ItemName(button.wantedItem, button)
            local food = use == "food" and string.format(Text.NO_FOOD, Core.CONTROL_BUTTONS[key].minPoints) or nil
            local general = { food = food, flask = Text.NO_FLASK, elixir = Text.NO_ELIXIR }
            Tips.Note(tooltip, wanted and string.format(Text.NO_ITEM, wanted) or general[use])
        end
        Tips.Note(tooltip, Controls.ConsumableNote())
    end
end

local function DemonPicture(item, demonKey)
    local id = demonKey and Core.SPELLS[demonKey] and (Core.PickSpell({ demonKey }, Buttons.IsKnown) or Core.SPELLS[demonKey][1])
    local icon = id and Plain(C_Spell.GetSpellTexture, id)
    if icon then
        item.face.icon:SetTexture(icon)
        item.face.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        Bars.SetRing(item, demonKey)
    else
        item.face.icon:SetTexture(Core.UiTexture((demonKey or "PetMenuButton") .. "-01"))
        Bars.SetRing(item, demonKey or "PetMenuButton")
    end
end

local BADGE_SIZE, BADGE_INSET = 18, 4

local function SacrificeBadge(face)
    local badge = CreateFrame("Frame", nil, face)
    badge:SetSize(BADGE_SIZE, BADGE_SIZE)
    badge:SetPoint("CENTER", face, "TOPLEFT", BADGE_INSET, -BADGE_INSET)
    badge:SetFrameLevel(face:GetFrameLevel() + 4)
    badge.icon = badge:CreateTexture(nil, "ARTWORK")
    Buttons.DressRing(badge, Core.MENU_ICON_INSET * BADGE_SIZE / Core.MENU_ITEM_SIZE, "Ring")
    badge:Hide()
    return badge
end

local function Create(key, header)
    local def = Core.CONTROL_BUTTONS[key]
    local button = Buttons.NewSecureButton(NAMES[key], bar.frame, Core.BUTTON_SIZE)
    button.key = key
    button:SetAttribute("ctrl-type2", "")
    button:SetScript("PreClick", function(self, mouse)
        if not DismissClick(mouse) then Buttons.PreClick(self, mouse) end
    end)
    button:SetScript("PostClick", function(self, mouse)
        if DismissClick(mouse) then
            if not def.alwaysShow then Dismiss(key, self) end
        else
            if test and def.use and self.useItem and IsShiftKeyDown() then TestDrink(self.useItem) end
            Buttons.PostClick(self, mouse)
            ns.Used("controlButtons." .. key .. ".on")
        end
    end)
    ns.Sounds.Button(button)
    button:SetFrameStrata("MEDIUM")
    local item = Bars.AddItem(bar, key, button)
    button.item = item
    if def.gameIcon then
        Buttons.DressRing(item.face, Core.MENU_ICON_INSET * Core.BUTTON_SIZE / Core.MENU_ITEM_SIZE, def.art)
    else
        item.face.icon:SetTexture(Core.UiTexture(def.art .. def.picture))
    end
    Bars.SetRing(item, def.ring or (def.gameIcon and def.spells[1]) or def.art)
    button.tooltip = function(tooltip) Tooltip(tooltip, key, button) end
    local over = item.face.ringFx.frame
    if def.warn then
        local text = ns.Durations.NewTimeText(item.face, over, ns.Durations.TimeFont(Core.ALERT_TIME_SIZE))
        button.warnTime = { text = text, span = ns.Durations.New(), binding = ns.Durations.Text(text, "warn", "") }
        ns.Durations.ColourText(button.warnTime.binding, Core.TimeFlashPoints(Core.UsualWarnWindow(key)))
    elseif def.missing == "shards" then
        button.countText = ns.Durations.NewTimeText(item.face, over, ns.Durations.TimeFont(Core.ALERT_TIME_SIZE))
        button.countText:SetTextColor(Core.TitleColourAt(0))
    end
    if def.missing == "soulstoneReady" then
        local function Uses(self, mouse)
            if mouse == "LeftButton" then
                return not (ns.SoulstoneShortcut and ns.SoulstoneShortcut.Opens(self))
            end
            return mouse == "RightButton"
                and not (ns.SoulstoneShortcut and ns.SoulstoneShortcut.Listing(self:GetAttribute("ssShortcut")))
        end
        button.onPreClick = function(self, mouse)
            if Uses(self, mouse) and self:GetAttribute("type1") == "macro" and not InCombat() then
                local macro = ns.Stones.UseOrCreateMacro(self.spellID, ns.Stones.TargetIsNotPlayer())
                self:SetAttribute("macrotext1", macro)
                if self:GetAttribute("type2") == "macro" then self:SetAttribute("macrotext2", macro) end
                if ns.SoulstoneShortcut then
                    ns.SoulstoneShortcut.HoldFarUse(self, "target", "macrotext1", "macrotext2")
                end
            end
        end
        button.speechSubject = function(mouse)
            if Uses(button, mouse) and button.useKind
                and not (ns.SoulstoneShortcut and ns.SoulstoneShortcut.WouldHold("target")) then
                return "soulstone", "friend"
            end
        end
        if ns.SoulstoneShortcut then ns.SoulstoneShortcut.Attach(button, header) end
        if ns.RangeCover then ns.RangeCover.AddSoulstone(button, item.face) end
    elseif def.missing == "enchant" then
        button.onPreClick = function(self, mouse)
            if mouse ~= "LeftButton" and mouse ~= "RightButton" then return end
            local use = self.useKind
            if StoneShiftDown() and self.shiftKind then use = self.shiftUse end
            if use then ns.Stones.NoteApplied(use) end
        end
    elseif def.missing == "demon" then
        button.badge = SacrificeBadge(item.face)
        ns.Menus.AttachDemonPicker(button, header)
        button:HookScript("OnAttributeChanged", function(_, name, value)
            if name == "againart" and type(value) == "string" then
                DemonPicture(item, value)
                button.demonKey = (Core.SPELLS[value] and value) or Core.DemonKeyOfArt(value) or button.demonKey
            end
        end)
        button.summonKey = function(mouse)
            if mouse == "RightButton" and button.spellID then return button.demonKey end
        end
        button.speechSubject = button.summonKey
    end
    buttons[key] = button
end

local inCombat = false
local castInFight = {}

local auraIdsCache = {}

local function AuraIds(def)
    if auraIdsCache[def] then return auraIdsCache[def] end
    local ids = {}
    if def.auras then
        for _, id in ipairs(def.auras) do ids[#ids + 1] = id end
    else
        for _, spell in ipairs(def.spells) do
            for _, id in ipairs(Core.SPELLS[spell]) do ids[#ids + 1] = id end
        end
    end
    auraIdsCache[def] = ids
    return ids
end

local function AuraRestricted(id)
    if type(C_Secrets) ~= "table" then return false end
    if type(C_Secrets.ShouldSpellAuraBeSecret) == "function" then
        return Plain(C_Secrets.ShouldSpellAuraBeSecret, id) ~= false
    end
    if type(C_Secrets.ShouldAurasBeSecret) == "function" then
        return Plain(C_Secrets.ShouldAurasBeSecret) ~= false
    end
    return false
end

local function FindFoodAura()
    if not (Core.FEATURES.foodFallbackByName and C_UnitAuras and type(C_UnitAuras.GetBuffDataByIndex) == "function") then
        return nil
    end
    if type(C_Secrets) == "table" and type(C_Secrets.ShouldAurasBeSecret) == "function"
        and Plain(C_Secrets.ShouldAurasBeSecret) ~= false then
        return nil, true
    end
    local names = {}
    for _, id in ipairs(Core.WELL_FED_NAME_SPELLS or {}) do
        local name = SpellName(id)
        if name then names[name] = true end
    end
    if not next(names) then return nil end
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
        if not ok or IsSecret(aura) then return nil, true end
        if type(aura) ~= "table" then break end
        local name = Plain(function() return aura.name end)
        if name and names[name] then return aura end
    end
    return nil
end

local function PlayerAura(id, fake)
    if fake then
        local ending = fake[id]
        if ending and ending > GetTime() then return { expirationTime = ending } end
        return false
    end
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) or AuraRestricted(id) then return nil end
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
    if not ok or IsSecret(aura) then return nil end
    return type(aura) == "table" and aura or false
end

local function CountedAura(def, id, fake)
    local aura = PlayerAura(id, fake)
    if not (aura and def.minPoints and not fake) then return aura end
    local ok, points = pcall(function()
        local list = {}
        for _, value in ipairs(aura.points or {}) do list[#list + 1] = Plain(function() return value end) end
        list[#list + 1] = Plain(function() return aura.applications end)
        return list
    end)
    if ok and not Core.StrongEnough(points, def.minPoints) then return false end
    return aura
end

local function FakeFor(def) return def.use and test and test.buffs or nil end

function ReadTracked(def)
    local fake = FakeFor(def)
    return Core.ReadTracked(Core.TRACKED[def.use], Saved(def.use).track, function(id)
        local aura = PlayerAura(id, fake)
        if not aura then return aura end
        local ending = Plain(function() return aura.expirationTime end)
        return type(ending) == "number" and ending or 0
    end)
end

local function BuffOn(def)
    local fake = FakeFor(def)
    if not fake and not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    local hidden = false
    for _, id in ipairs(AuraIds(def)) do
        local aura = CountedAura(def, id, fake)
        if aura then return true, id end
        if aura == nil then hidden = true end
    end
    if hidden then return nil end
    if def == Core.CONTROL_BUTTONS.food and not fake then
        local found, secret = FindFoodAura()
        if secret then return nil end
        if found then return true, Plain(function() return found.spellId end) or AuraIds(def)[1] end
    end
    return false
end

local function Eating(def)
    for _, id in ipairs(def.eating or {}) do
        if PlayerAura(id) then return true end
    end
    return false
end

local IS_RETAIL_SACRIFICE = #(Core.SPELLS.grimoireOfSacrifice or {}) > 0

local function SacrificeOn() return BuffOn(Core.CONTROL_BUTTONS.sacrifice) end

local function PactLearned()
    if IS_RETAIL_SACRIFICE or #(Core.SPELLS.demonicPact or {}) == 0 then return false end
    return Buttons.IsKnown(Core.SPELLS.demonicPact[1])
end

local function SacrificeBuild()
    if IS_RETAIL_SACRIFICE or #(Core.SPELLS.demonicSacrifice or {}) == 0 or PactLearned() then return false end
    return Buttons.IsKnown(Core.SPELLS.demonicSacrifice[1])
        and Core.HighestKnown(Core.SPELLS.soulLink or {}, Buttons.IsKnown) == nil
end

function Controls.SacrificeInfo(key)
    if IS_RETAIL_SACRIFICE or Saved("sacrifice").keep == "off" then return nil, false end
    local _, aura = SacrificeOn()
    if not aura then return end
    return SpellName(aura) or SpellName(Core.SPELLS.demonicSacrifice[1]), Core.SacrificeRisk(key, aura, PactLearned())
end

local function SacrificeChoice(key)
    if IS_RETAIL_SACRIFICE or #(Core.SPELLS.demonicSacrifice or {}) == 0 or not Buttons.IsKnown(Core.SPELLS.demonicSacrifice[1]) then
        return
    end
    for _, demon in ipairs(Core.DEMON_SUMMON_KEYS) do
        if demon == key and Buttons.IsKnown(Core.SPELLS[demon][1]) then return demon end
    end
end

local function Preferred(which) return SacrificeChoice(Saved("sacrifice")[which]) end

local function ToSacrifice()
    if not IS_RETAIL_SACRIFICE and not PactLearned() then
        if Saved("sacrifice").on == false then return end
        return SacrificeChoice(Core.RemindChoice(Saved("sacrifice").remind, ns.db.buttons.lastSacrificed,
            Core.HighestKnown(Core.SPELLS.soulLink or {}, Buttons.IsKnown) ~= nil))
    end
    local preferred = Preferred("preferred")
    if preferred then return preferred end
    if Saved("sacrifice").on == false or not PactLearned() then return end
    return SacrificeChoice(ns.db.buttons.lastSacrificed)
end

local function PetHistory()
    local saved = ns.db.buttons
    local now, before = saved.petNow, saved.petBefore
    return now ~= "" and now or nil, before ~= "" and before or nil
end

local function RememberSacrifice(aura)
    if IS_RETAIL_SACRIFICE then return end
    local demon = Core.SacrificeToRemember(aura, ns.db.buttons.lastDemon,
        function(key) return Buttons.IsKnown(Core.SPELLS[key][1]) end)
    if not demon then return end
    ns.db.buttons.sacrificeOwed = true
    ns.db.buttons.lastSacrificed = demon
    local petNow, petBefore = PetHistory()
    if petNow and petBefore and Core.SameDemon(petNow, demon) and not Core.SameDemon(petBefore, demon) then
        ns.db.buttons.lastKept = petBefore
    end
end

local PET_FAMILY = { [23] = "imp", [16] = "voidwalker", [17] = "succubus", [15] = "felhunter", [29] = "felguard" }

local function PetFamily()
    local ok, _, family = pcall(UnitCreatureFamily, "pet")
    if not ok or IsSecret(family) then return end
    if PET_FAMILY[family] then return PET_FAMILY[family] end
    if Core.HighestKnown(Core.SPELLS.seduction, ns.PetKnows) then return "succubus" end
end

local function PetKey()
    local family = PetFamily()
    if family == "succubus" and ns.db.buttons.lastDemon == "incubus" then return "incubus" end
    return family
end

local function NotePet()
    local key = PetKey()
    local saved = ns.db.buttons
    if key and key ~= saved.petNow then saved.petBefore, saved.petNow = saved.petNow, key end
end

local function KeptDemon()
    local key = ns.db.buttons.lastKept
    if type(key) ~= "string" or not Core.SPELLS[key] then return nil end
    return Buttons.IsKnown(Core.SPELLS[key][1]) and key or nil
end

local function PreferredPetOut(key)
    return PetFamily() == (key == "incubus" and "succubus" or key)
end

local function PetOut()
    local pet = Plain(UnitExists, "pet")
    if pet ~= true then return pet end
    local dead = Plain(UnitIsDead, "pet")
    if dead == nil then return nil end
    return not dead
end

function Controls.SacrificeReplaceInfo()
    if IS_RETAIL_SACRIFICE or Saved("sacrifice").preferred == "off" then return nil, false end
    local _, aura = SacrificeOn()
    if not aura or PetOut() == false then return end
    return SpellName(aura) or SpellName(Core.SPELLS.demonicSacrifice[1]),
        Core.SacrificeReplaceRisk(aura, PetFamily())
end

local petWasOut

local function DemonMissing()
    local pet = PetOut()
    if buttons.demon then buttons.demon.state = { petOut = pet } end
    if pet == nil then return nil end
    if pet then
        local preferred = PactLearned() and ToSacrifice() or nil
        return preferred ~= nil and not InCombat() and Plain(UnitIsDeadOrGhost, "player") == false
            and SacrificeOn() == false and not PreferredPetOut(preferred)
    end
    local pact = PactLearned()
    local sacrificed = SacrificeOn()
    if sacrificed == nil and not pact then return nil end
    local state = { petOut = false, dead = Plain(UnitIsDeadOrGhost, "player") == true,
        mounted = Plain(IsMounted) == true, onTaxi = Plain(UnitOnTaxi, "player") == true,
        sacrificed = sacrificed == true, pact = pact }
    if buttons.demon then buttons.demon.state = state end
    return Core.NoDemonAlert(state)
end

local sacrificeDue = false

local function SacrificeDue()
    if IS_RETAIL_SACRIFICE then
        sacrificeDue = false
        return false
    end
    if castInFight.sacrifice then
        sacrificeDue = false
        return false
    end
    local on = SacrificeOn()
    if on == nil then return sacrificeDue end
    if on == false and PetOut() == true then ns.db.buttons.sacrificeOwed = false end
    sacrificeDue = on == false and Buttons.IsKnown(Core.SPELLS.demonicSacrifice[1])
        and (ToSacrifice() ~= nil or ns.db.buttons.sacrificeOwed == true)
    return sacrificeDue
end

local SeenMissing

local soulstoneCheckFor

local function CheckSoulstoneAt(left)
    local due = GetTime() + left
    if soulstoneCheckFor and math.abs(soulstoneCheckFor - due) < 2 then return end
    soulstoneCheckFor = due
    C_Timer.After(left + 1, function() UpdateShown() end)
end

local function SoulstoneLeft()
    local start, duration, hidden = ns.Stones.Cooldown("soulstone")
    if hidden then return nil end
    return start ~= nil and Core.CooldownLeft(start, duration, GetTime()) or 0
end

local SOULSTONE_SOUND = "SoulstoneEnd"
local soulstoneAnnouncementPending = false

local function SoulstoneReadySound()
    if ns.db.alerts.sounds.soulstone == false or ns.db.reminderBar.on == false then return end
    if ns.SoundsOn() and type(PlaySoundFile) == "function" then
        pcall(PlaySoundFile, Core.SoundPath(SOULSTONE_SOUND), "Master")
    end
    ns.Banner(Text.SOULSTONE_READY, 1.0, 0.82, 0.0)
end

Controls.SoulstoneReadySound = SoulstoneReadySound

local function WatchSoulstone()
    local dead = Plain(UnitIsDeadOrGhost, "player") == true
    local left = SoulstoneLeft()
    if left and left > 0 then
        soulstoneAnnouncementPending = true
        CheckSoulstoneAt(left)
        return false
    end
    if dead then return false end
    local buff = BuffOn(Core.CONTROL_BUTTONS.soulstone)
    if buff then return false end
    if left == nil or buff == nil then return nil end
    if soulstoneAnnouncementPending then
        soulstoneAnnouncementPending = false
        SoulstoneReadySound()
    end
    return true
end

Controls.WatchSoulstone = WatchSoulstone

local BREATH_CHECK = 0.5

local breath = { on = false, scale = nil, paused = false, progress = nil, still = false }
local breathTicker
local breathSounded = false

local function HasBreathBuff()
    if InCombat() or type(C_UnitAuras) ~= "table" then return false end
    for _, id in ipairs(Core.SPELLS.unendingBreath) do
        if Plain(C_UnitAuras.GetPlayerAuraBySpellID, id) ~= nil then return true end
    end
    return false
end

local function BreathFalling()
    return breath.on and not breath.paused and not breath.still
        and (type(breath.scale) ~= "number" or breath.scale < 0) and not HasBreathBuff()
end

local ReadBreathBar

local function UpdateBreath()
    if breath.on and not breathTicker and C_Timer and C_Timer.NewTicker then
        breathTicker = C_Timer.NewTicker(BREATH_CHECK, ReadBreathBar)
    elseif not breath.on and breathTicker then
        breathTicker:Cancel()
        breathTicker = nil
    end
    UpdateShown()
end

function ReadBreathBar()
    local progress = Plain(GetMirrorTimerProgress, Core.BREATH_TIMER)
    if type(progress) ~= "number" then
        breath.progress, breath.still = nil, false
    else
        breath.still = type(breath.progress) == "number" and progress >= breath.progress
        breath.progress = progress
    end
    UpdateBreath()
end

local function ResetBreathReads() breath.progress, breath.still = nil, false end

local function IsPaused(paused)
    if IsSecret(paused) then return false end
    return paused == true or (type(paused) == "number" and paused ~= 0)
end

local function OnMirrorTimer(event, name, ...)
    if IsSecret(name) or name ~= Core.BREATH_TIMER then return end
    if event == "MIRROR_TIMER_START" then
        local _, _, scale, paused = ...
        breath.on, breath.paused = true, IsPaused(paused)
        breath.scale = (not IsSecret(scale) and type(scale) == "number") and scale or nil
    elseif event == "MIRROR_TIMER_PAUSE" then
        breath.paused = IsPaused((...))
    else
        breath.on = false
    end
    ResetBreathReads()
    UpdateBreath()
end

local function CheckBreathNow()
    if type(GetMirrorTimerInfo) ~= "function" then return end
    for index = 1, Core.MIRROR_TIMER_SLOTS do
        local ok, name, value, maxValue, scale, paused = pcall(GetMirrorTimerInfo, index)
        if ok and not IsSecret(name) and name == Core.BREATH_TIMER then
            OnMirrorTimer("MIRROR_TIMER_START", name, value, maxValue, scale, paused)
        end
    end
end

local breathSoundAt

local function BreathSound()
    if ns.db.alerts.sounds.unendingBreath == false or ns.db.reminderBar.on == false or ns.Silent() or type(PlaySound) ~= "function" then return end
    local now = GetTime()
    if breathSoundAt and now - breathSoundAt < Core.BREATH_SOUND_GAP then return end
    breathSoundAt = now
    pcall(PlaySound, type(SOUNDKIT) == "table" and SOUNDKIT.RAID_WARNING or SOUND)
end

local warnEnds = {}
local warnSources = {}
local seen = {}

local function AuraEnd(def)
    if Core.TRACKED[def.use] then
        local state = ReadTracked(def)
        if state.hidden then return nil end
        if state.ending then return true, state.ending, "aura" end
        return false
    end
    local fake = FakeFor(def)
    if not fake and not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    local hidden = false
    local earliest
    for _, id in ipairs(AuraIds(def)) do
        local aura = CountedAura(def, id, fake)
        if aura == nil then
            hidden = true
        elseif aura then
            local ending = Plain(function() return aura.expirationTime end)
            if type(ending) ~= "number" or ending <= 0 then return false end
            if not earliest or ending < earliest then earliest = ending end
        end
    end
    if hidden then return nil end
    if earliest then return true, earliest, "aura" end
    if def == Core.CONTROL_BUTTONS.food and not fake then
        local found, secret = FindFoodAura()
        if secret then return nil end
        if found then
            local ending = Plain(function() return found.expirationTime end)
            if type(ending) == "number" and ending > 0 then return true, ending, "aura" end
            return false
        end
    end
    return false
end

local function ReadEnd(key, def)
    if def.missing == "enchant" then
        local ending
        for _, kind in ipairs({ "firestone", "spellstone" }) do
            local start, length = ns.Stones.EnchantSpan(kind)
            if start and length then ending = start + length end
        end
        return ending ~= nil, ending, "enchant"
    elseif def.missing == "oil" then
        local ending = ns.Stones.OilEnding()
        return ending ~= nil, ending, "enchant"
    end
    local on, ending, source = AuraEnd(def)
    if def.missing ~= "soulstoneReady" or on ~= false then return on, ending, source end
    local start, duration, hidden = ns.Stones.Cooldown("soulstone")
    if hidden then return nil end
    ending = Core.SoulstoneEnd(nil, start, duration, GetTime())
    return ending ~= nil, ending, "cooldown"
end

function SeenMissing(key, on)
    local state = seen[key]
    if not state then
        state = {}
        seen[key] = state
    end
    local now = GetTime()
    if on then
        state.had, state.endedAt = true, nil
        return false
    end
    if not state.had then return false end
    if not state.endedAt then
        local kept = warnEnds[key]
        state.endedAt = (type(kept) == "number" and kept <= now) and kept or now
    end
    if Core.SeenReminderOn(now, state.endedAt, Core.DETECT_INVIS_TIMEOUT) then return true end
    state.had, state.endedAt = false, nil
    return false
end

local function InstanceType()
    if test then return "raid" end
    if ns.debugGroup then return ns.debugGroup.raid and "raid" or "party" end
    local ok, _, kind = pcall(IsInInstance)
    if not ok or IsSecret(kind) then return nil end
    local read, instance = pcall(function() return (select(8, GetInstanceInfo())) end)
    if not read or IsSecret(instance) then instance = nil end
    return Core.InstanceKind(kind, instance)
end

function Controls.ConsumablesInDungeons()
    return ns.db.reminderBar.consumablesInDungeons == true
end

function Controls.ConsumableNote()
    return Controls.ConsumablesInDungeons() and Text.REMINDER_CONSUMABLE_NOTE_DUNGEONS or Text.REMINDER_CONSUMABLE_NOTE
end

local function ShowWarnTime(button, ending)
    local time = button.warnTime
    if not time then return end
    if not ending then
        if time.ending then ns.Durations.HideText(time.binding, time.text) end
        time.ending = nil
        return
    end
    if time.ending == ending then return end
    time.ending = ending
    local now = GetTime()
    ns.Durations.Set(time.span, now, ending - now)
    ns.Durations.ShowText(time.binding, time.span)
end

local warnCheckFor

local function CheckWarnAt(at)
    if not at then return end
    local now = GetTime()
    if warnCheckFor and warnCheckFor > now and warnCheckFor <= at + 0.1 then return end
    warnCheckFor = at
    C_Timer.After(at - now + 0.1, function()
        if warnCheckFor == at and GetTime() >= at then warnCheckFor = nil end
        UpdateShown()
    end)
end

local readyCheckUntil

local consumablesOn = false

function Controls.ConsumablesOn() return consumablesOn end

local function SetConsumables(on)
    if consumablesOn == on then return end
    consumablesOn = on
    if ns.Menus then ns.Menus.ShowConsumableSwitch() end
end

-- show or hide consumable reminder
function Controls.ToggleConsumables()
    if inCombat or InCombat() then return end
    SetConsumables(not consumablesOn)
    if consumablesOn then
        local dismissed = false
        for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do
            if Core.CONTROL_BUTTONS[key].beforeBoss and dismissedUntil[key] then
                dismissedUntil[key], dismissed = nil, true
            end
        end
        if dismissed then Buttons.Refresh() end
    end
    UpdateShown()
end

local function LongWindow(key, checking)
    return checking or (consumablesOn and Core.CONTROL_BUTTONS[key].beforeBoss == true)
end

function Controls.ReadyChecking()
    return readyCheckUntil ~= nil and GetTime() < readyCheckUntil and not (inCombat or InCombat())
end

local function StartReadyCheck(seconds)
    if inCombat or InCombat() then return false end
    if IsSecret(seconds) or type(seconds) ~= "number" or seconds <= 0 then seconds = Core.READY_CHECK_FALLBACK_SECONDS end
    local ending = GetTime() + seconds
    readyCheckUntil = ending
    SetConsumables(true)
    C_Timer.After(seconds + 0.1, function()
        if readyCheckUntil == ending and GetTime() >= ending then
            readyCheckUntil = nil
            UpdateShown()
        end
    end)
    return true
end

function Controls.PreviewReadyCheck()
    if not StartReadyCheck(Core.READY_CHECK_PREVIEW_SECONDS) then return false end
    UpdateShown()
    return true
end

local function ShardCount()
    if not Core.SOUL_SHARD_ITEM then return nil end
    return Plain(C_Item and C_Item.GetItemCount, Core.SOUL_SHARD_ITEM)
end

local function Missing(key, soulstoneReady)
    local def = Core.CONTROL_BUTTONS[key]
    if def.missing == "soulstoneReady" then
        return soulstoneReady
    elseif def.missing == "stone" then
        local held = ns.Stones.State()
        return held[def.stone] == nil
    elseif def.missing == "enchant" then
        if not ns.Stones.HasMainHandWeapon() then return false end
        return not ns.Stones.StoneOnWeapon()
    elseif def.missing == "oil" then
        if not ns.Stones.HasMainHandWeapon() then return false end
        return not ns.Stones.OilOnWeapon()
    elseif def.missing == "demon" then
        return DemonMissing()
    end
    if Plain(UnitIsDeadOrGhost, "player") == true then return false end
    if def.missing == "shards" then
        local count = ShardCount()
        if count == nil then return nil end
        return count < Core.ClampThreshold(ns.db.sphere.lowShards)
    end
    if def.missing == "breath" then return BreathFalling() == true end
    if def.needsPet then
        local pet = PetOut()
        if pet == nil then return nil end
        if not pet then return false end
    end
    if key == "sacrifice" and not IS_RETAIL_SACRIFICE then
        local preferred = ToSacrifice()
        if preferred then
            if not PreferredPetOut(preferred) then return false end
        elseif not PactLearned() then
            return false
        end
    end
    if Core.TRACKED[def.use] then
        local state = ReadTracked(def)
        if #state.missing > 0 then return true end
        if state.hidden then return nil end
        return false
    end
    local on = BuffOn(def)
    if on == nil then return nil end
    if def.seenOnly then return SeenMissing(key, on) end
    return not on
end

local lastCombatEnd
local graceCheckFor

local function SafeState(combat)
    return { resting = Plain(IsResting) == true,
        zoneType = (C_PvP and C_PvP.GetZonePVPInfo) and Plain(C_PvP.GetZonePVPInfo) or nil,
        instance = Plain(IsInInstance) ~= false,
        inCombat = combat,
        secondsSinceCombat = lastCombatEnd and (GetTime() - lastCombatEnd) or nil }
end

local function CheckGraceEnd(state)
    local left = Core.SafeAreaGraceLeft(state.secondsSinceCombat)
    if left <= 0 then return end
    local due = GetTime() + left
    if graceCheckFor and math.abs(graceCheckFor - due) < 2 then return end
    graceCheckFor = due
    C_Timer.After(left + 0.5, function() UpdateShown() end)
end

local RECHECK_TRIES = 5

local recheckLeft, recheckDue = RECHECK_TRIES, false

local function Recheck()
    if recheckDue or recheckLeft <= 0 then return end
    recheckLeft = recheckLeft - 1
    recheckDue = true
    C_Timer.After(1, function()
        recheckDue = false
        UpdateShown()
    end)
end

local SHOWN_IN_COMBAT = { demon = true, unendingBreath = true }

local menuPulse = false

local function UpdateSacrificePulse(now, combat)
    local key = "sacrifice"
    local def = Core.CONTROL_BUTTONS[key]
    if not (def and def.pulseMenu and ns.Menus and ns.Menus.SetPulse) then return end
    if not combat then
        local on = false
        if buttons[key].ready == true then
            local state, ending, source = ReadEnd(key, def)
            if state ~= nil then warnEnds[key], warnSources[key] = state and ending or nil, source end
            on = Missing(key) == false and Core.ExpiryWarnOn(now, warnEnds[key], Core.UsualWarnWindow(key))
        else
            warnEnds[key] = nil
        end
        menuPulse = on
    elseif castInFight[key] then
        menuPulse = false
    else
        local ending = warnEnds[key]
        menuPulse = buttons[key].ready == true and Core.ExpiryWarnOn(now, ending, Core.UsualWarnWindow(key))
    end
    ns.Menus.SetPulse(def.pulseMenu, menuPulse)
end

local sacrificeSeen = false

local function DemonQuietInCombat()
    if IS_RETAIL_SACRIFICE or PactLearned() then return false end
    return SacrificeBuild() or sacrificeSeen or castInFight.sacrifice == true
end

local TRAVEL = {}

local demoStep = 0
local previewReminders = false
local READY = {}

function UpdateShown()
    if not bar then return end
    local soulstoneReady = WatchSoulstone()
    local combat = inCombat or InCombat()
    petWasOut = PetOut()
    if not combat then
        local on = SacrificeOn()
        if on ~= nil then sacrificeSeen = on end
        local quiet = DemonQuietInCombat()
        if buttons.demon:GetAttribute("quiet") ~= quiet then buttons.demon:SetAttribute("quiet", quiet) end
    end
    local hidden = false
    local wanted = {}
    local safe = not combat and SafeState(false) or nil
    if safe then CheckGraceEnd(safe) end
    local travel
    if not (ns.placing == true or Buttons.DemoMode() or previewReminders) then
        travel = TRAVEL
        travel.mounted, travel.flying = Plain(IsMounted) == true, Plain(IsFlying) == true
        travel.onTaxi = Plain(UnitOnTaxi, "player") == true
    end
    local demoOn, demoWarn
    if Buttons.DemoMode() or previewReminders then
        for i = #READY, 1, -1 do READY[i] = nil end
        for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do
            local button = buttons[key]
            if (Buttons.DemoMode() and button.ready == true) or (previewReminders and button.readyInPlay == true) then
                READY[#READY + 1] = key
            end
        end
        demoOn = Core.DemoRemindersOn(demoStep, READY, Core.DEMO.reminderSizes)
        for _, key in ipairs(READY) do
            if demoOn[key] and Core.CONTROL_BUTTONS[key].warn then demoWarn = key break end
        end
    end
    local now = GetTime()
    local checking = not combat and Controls.ReadyChecking()
    local instanceType = InstanceType()
    local placingOn
    if ns.placing == true and not demoOn then
        local ready, needed = {}, {}
        for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do
            local button = buttons[key]
            ready[key] = button.ready == true
            needed[key] = ready[key] and button.readyInPlay == true
                and (consumablesOn or not Core.CONTROL_BUTTONS[key].beforeBoss)
                and Core.RaidOnlyShows(Core.CONTROL_BUTTONS[key], instanceType, Controls.ConsumablesInDungeons()) and Missing(key, soulstoneReady) == true
        end
        placingOn = Core.PlacingReminders(Core.CONTROL_BUTTON_KEYS, ready, needed)
    end
    for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do
        local button = buttons[key]
        local def = Core.CONTROL_BUTTONS[key]
        local want
        if not combat then button.warning, button.checkOnly = false, false end
        if button.ready ~= true then
            want = false
            button.why = "not ready (switched off or not learned)"
        elseif demoOn then
            want = demoOn[key] == true
            button.why = "demo"
        elseif placingOn then
            want = placingOn[key] == true
            button.why = want and "unlocked" or "unlocked (not needed, past the placing count)"
        elseif combat and Saved(key).on == false then
            want = false
            button.why = "switched off"
        elseif (dismissedUntil[key] or 0) > now then
            want = false
            button.why = "dismissed"
        elseif Core.TravelHides(key, travel) then
            want = false
            button.why = "mounted or flying"
        elseif not Core.RaidOnlyShows(def, instanceType, Controls.ConsumablesInDungeons()) then
            want = false
            button.why = "outside a raid"
        elseif def.beforeBoss and not consumablesOn then
            want = false
            button.why = "consumable reminders off"
        elseif not combat and Eating(def) then
            want = false
            button.why = "eating"
        elseif safe and not def.alwaysShow and not def.raidOnly
            and Core.SafeAreaHides(ns.db.reminderBar.hideInCities, safe) then
            want = false
            button.why = "safe area"
        else
            local missing = Missing(key, soulstoneReady)
            button.why = missing == nil and "hidden by the game" or (missing and "missing" or "not missing")
            local usualWarning = false
            if def.warn and not combat then
                local on, ending, source = ReadEnd(key, def)
                if on ~= nil then warnEnds[key], warnSources[key] = on and ending or nil, source end
                local window = Core.WarnWindow(LongWindow(key, checking), warnSources[key], key)
                button.warning = missing == false and Core.ExpiryWarnOn(now, warnEnds[key], window)
                usualWarning = missing == false and Core.ExpiryWarnOn(now, warnEnds[key], Core.UsualWarnWindow(key))
                if button.warning then button.why = usualWarning and "runs out soon" or "before a fight: runs out soon" end
            elseif combat and castInFight[key] then
                button.warning = false
            end
            if combat and button.checkOnly then
                want = false
            elseif combat and button.warning then
                want = true
            elseif combat and SHOWN_IN_COMBAT[key] then
                want = missing ~= false and not (key == "demon" and DemonQuietInCombat())
            elseif combat and key == "soulLink" and button:GetAttribute("forced") == true then
                want = missing ~= false and not castInFight[key]
            elseif combat then
                want = button.showing == true and missing ~= false and not castInFight[key]
            elseif missing == nil then
                want = button.showing == true
                hidden = true
            else
                want = missing or button.warning == true
            end
            if def.beforeBoss and want and not combat then
                button.checkOnly = true
            elseif checking and want then
                button.checkOnly = missing == false and not usualWarning
            end
        end
        wanted[key] = want
        if demoWarn == key and want then
            if not warnEnds.demo or warnEnds.demo <= now then warnEnds.demo = now + Core.WARN_SECONDS end
            CheckWarnAt(warnEnds.demo)
            ShowWarnTime(button, warnEnds.demo)
        elseif button.warnTime then
            ShowWarnTime(button, button.warning and want and warnEnds[key] or nil)
        elseif button.countText then
            local shownCount = (demoOn or placingOn) and (Core.DEMO.lowShards or 2) or ShardCount()
            button.countText:SetText(want and shownCount ~= nil and tostring(shownCount) or "")
        end
        if not combat then
            button.showing = want
            button.item.wanted = want
            button.item.checkOnly = button.checkOnly
        end
        if def.use and want and not combat then ArmUse(button, def) end
        button.faded = not want
        button:SetAlpha(want and 1 or 0)
    end
    local due = SacrificeDue()
    buttons.demon.badge:SetShown(Buttons.DemoMode() or due)
    UpdateSacrificePulse(now, combat)
    if not combat then Bars.Layout(bar) end
    for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do
        Bars.SetFaded(buttons[key].item, combat and not wanted[key])
    end
    local breathSeen = wanted.unendingBreath and buttons.unendingBreath:IsShown() and not ns.placing and not Buttons.DemoMode() and not previewReminders
    if breathSeen and not breathSounded then BreathSound() end
    breathSounded = breathSeen and true or false
    if hidden then Recheck() end
    if not combat then
        local ends = {}
        for key, ending in pairs(warnEnds) do if key ~= "demo" then ends[key] = ending end end
        for key, state in pairs(seen) do
            if state.endedAt then ends["seen:" .. key] = state.endedAt + Core.DETECT_INVIS_TIMEOUT + Core.WARN_SECONDS end
        end
        local at = Core.NextWarnCheck(now, ends, Core.UsualWarnWindow)
        if checking or consumablesOn then
            local checkAt = Core.NextWarnCheck(now, ends, function(key)
                return Core.WarnWindow(Core.CONTROL_BUTTONS[key] ~= nil and LongWindow(key, checking), warnSources[key], key)
            end)
            if checkAt and (not at or checkAt < at) then at = checkAt end
        end
        CheckWarnAt(at)
    end
end

local function CanUse(item)
    if test then return test.bags end
    local count = Plain(C_Item and C_Item.GetItemCount, item)
    if type(count) ~= "number" or count <= 0 then return false end
    local ok, _, _, _, _, needed = pcall(C_Item.GetItemInfo, item)
    local level = Plain(UnitLevel, "player")
    if not ok or IsSecret(needed) or type(needed) ~= "number" or type(level) ~= "number" then return true end
    return level >= needed
end

function ArmUse(button, def)
    local item, wanted
    if Core.TRACKED[def.use] then
        item, wanted = Core.PickTracked(ReadTracked(def), CanUse)
    else
        item = Core.PickConsumable(Core.CONSUMABLES[def.use], CanUse)
    end
    button.useItem, button.wantedItem = item, wanted
    local shown = item or wanted
    local icon = shown and C_Item and Plain(C_Item.GetItemIconByID, shown) or Plain(C_Spell.GetSpellTexture, def.icon)
    button.item.face.icon:SetTexture(icon)
    button.item.face.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    button.item.face.icon:SetDesaturated(not item and not ns.demo)
    local armed = not test and item or false
    if button.armedItem ~= armed then
        button.armedItem = armed
        local macro = armed and Core.UseMacro({ armed }) or false
        local kind = armed and "macro" or false
        Buttons.SetActions(button, { ["shift-type1"] = kind, ["shift-macrotext1"] = macro, ["shift-type2"] = kind,
            ["shift-macrotext2"] = macro })
    end
    ItemName(shown, button)
    Tips.Redraw(button)
end

local armedHeld = {}
local armedOil

local function ChooseSpell(def)
    if def.missing == "enchant" then
        local kind = ns.Stones.WeaponKind(Buttons.IsKnown)
        if not kind then return nil, nil, nil end
        local create = ns.Stones.Definition(kind).create
        return Core.HighestKnown(Core.SPELLS[create], Buttons.IsKnown), create, kind
    elseif def.lowestRank then
        for _, spell in ipairs(def.spells) do
            local id = Core.LowestKnown(Core.SPELLS[spell] or {}, Buttons.IsKnown)
            if id then return id, spell end
        end
        return nil, nil
    elseif def.missing ~= "demon" then
        return Core.PickSpell(def.spells, Buttons.IsKnown)
    end
    local known = {}
    for _, key in ipairs(def.spells) do known[key] = Core.HighestKnown(Core.SPELLS[key], Buttons.IsKnown) ~= nil end
    local _, aura = SacrificeOn()
    local pact = PactLearned()
    local avoid = Core.SacrificedDemon(aura)
    if pact and aura and not avoid then return nil end
    local preferred
    if not aura then preferred = ToSacrifice()
    elseif pact then preferred = Preferred("keep") or KeptDemon() end
    local key = Core.DemonToSummon(known, preferred or ns.db.buttons.lastDemon, avoid, pact)
    if not key then return nil, nil end
    return Core.HighestKnown(Core.SPELLS[key], Buttons.IsKnown), key
end

local function ActionsFor(button, def, id)
    button.useKind = nil
    if def.missing == "oil" then
        local oil = ns.Stones.BestOil()
        armedOil, button.oilItem = oil, oil
        local macro = oil and (Core.UseMacro({ oil }) .. "\n/use " .. Core.MAIN_HAND_SLOT) or false
        return { type1 = oil and "macro" or false, macrotext1 = macro, spell1 = false, type2 = false,
            macrotext2 = false }
    end
    if def.missing == "soulstoneReady" then
        armedHeld.soulstone = ns.Stones.HasSoulstone()
        if id then
            button.useKind = armedHeld.soulstone and "soulstone" or nil
            return { type1 = "macro", macrotext1 = ns.Stones.UseOrCreateMacro(id, false), spell1 = false, type2 = false,
                macrotext2 = false }
        end
        if armedHeld.soulstone then
            button.useKind = "soulstone"
            return { type1 = "macro", macrotext1 = ns.Stones.UseMacro("soulstone"), spell1 = false, type2 = false,
                macrotext2 = false }
        end
        local actions = Buttons.CastActions(id)
        actions.type2, actions.macrotext2 = false, false
        return actions
    end
    if def.missing == "demon" then
        local domination = Core.HighestKnown(Core.SPELLS.felDomination, Buttons.IsKnown)
        local dominationName = domination and SpellName(domination)
        local demonName = id and SpellName(id)
        return Buttons.SummonActions(button, { type1 = false, spell1 = false, macrotext1 = false },
            Core.DemonAgainMacro(dominationName, demonName), Core.DemonAgainMacro(dominationName, demonName, true))
    end
    if def.noClick or def.use then
        return { type1 = false, spell1 = false, macrotext1 = false, type2 = false, macrotext2 = false }
    end
    local actions = Buttons.CastActions(id)
    actions.type2, actions.macrotext2 = false, false
    if def.missing == "breath" or def.self then
        actions.unit1 = id and "player" or false
    end
    return actions
end

local function MirrorRight(actions)
    for _, name in ipairs({ "type", "spell", "macrotext", "unit" }) do
        local left = actions[name .. "1"]
        if left == nil then left = false end
        actions[name .. "2"] = left
    end
    return actions
end

local function WeaponStoneActions(button, id, kind)
    local held = ns.Stones.State()
    armedHeld.firestone, armedHeld.spellstone = held.firestone ~= nil, held.spellstone ~= nil
    local other = kind and (kind == "firestone" and "spellstone" or "firestone")
    local use = kind and held[kind] and kind
    button.stoneKind, button.useKind = kind, use
    local actions = use and { type1 = "macro", macrotext1 = ns.Stones.UseMacro(use), spell1 = false }
        or Buttons.CastActions(id)
    local create = other and ns.Stones.Definition(other).create
    local alternateID = create and Core.HighestKnown(Core.SPELLS[create], Buttons.IsKnown)
    button.shiftUse = other and held[other] and other
    button.shiftKind = (button.shiftUse or alternateID) and other or nil
    local shifted = button.shiftUse and { type1 = "macro", macrotext1 = ns.Stones.UseMacro(other) }
        or Buttons.CastActions(alternateID)
    for _, attr in ipairs({ "type", "spell", "macrotext" }) do
        actions["shift-" .. attr .. "1"] = shifted[attr .. "1"] or false
        actions["shift-" .. attr .. "2"] = shifted[attr .. "1"] or false
    end
    return actions
end

local function SoulstoneReadyActions(button, id, actions)
    button.ssCreate, button.ssMirrors = id, true
    actions.ssShortcut = ns.SoulstoneShortcut ~= nil and ns.SoulstoneShortcut.Mode()
    if ns.SoulstoneShortcut ~= nil and ns.SoulstoneShortcut.Listing(actions.ssShortcut) then
        if Core.FEATURES.soulstoneDirectCast then
            actions.type2, actions.spell2, actions.macrotext2 = false, false, false
        else
            actions.type2, actions.spell2, actions.macrotext2 = id and "spell" or false, id or false, false
        end
    else
        MirrorRight(actions)
    end
end

function Controls.RefreshSoulstoneReady()
    if InCombat() or not bar then return end
    for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do
        local def = Core.CONTROL_BUTTONS[key]
        if def.missing == "soulstoneReady" and buttons[key] then
            local button = buttons[key]
            local id = ChooseSpell(def)
            local actions = ActionsFor(button, def, id)
            SoulstoneReadyActions(button, id, actions)
            Buttons.SetActions(button, actions)
        end
    end
end

local function ShadeDemonReminder()
    local button = buttons.demon
    local item = button and button.item
    if not (item and item.face and item.face.icon) then return end
    local grey = button.spellID == nil
    if not grey and not ns.demo and Plain(C_Spell.IsSpellUsable, button.spellID) == false then grey = true end
    item.face.icon:SetDesaturated(grey)
end

local armedSacrifice

local function Refresh()
    if not bar then return end
    local sacOn, sacAura = SacrificeOn()
    if sacOn ~= nil then
        armedSacrifice = sacAura
        RememberSacrifice(armedSacrifice)
    end
    local now = GetTime()
    for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do
        local def = Core.CONTROL_BUTTONS[key]
        local button, saved = buttons[key], Saved(key)
        local item = button.item
        local id, spell, kind = ChooseSpell(def)
        button.spellID = id
        if def.missing == "demon" then
            local avoid = PactLearned() and armedSacrifice
                and (Core.SacrificedDemon(armedSacrifice) or "unknown")
            button:SetAttribute("avoidDemon", avoid or nil)
            button.demonKey = spell
            local sacDef = Core.CONTROL_BUTTONS.sacrifice
            local sacSpell = sacDef and sacDef.spells[1] and Core.SPELLS[sacDef.spells[1]][1]
            button.badge.icon:SetTexture(sacSpell and Plain(C_Spell.GetSpellTexture, sacSpell) or nil)
            button.guiding = ToSacrifice() ~= nil or (PactLearned() and Preferred("keep") ~= nil)
        end
        local actions = def.missing == "enchant" and WeaponStoneActions(button, id, kind)
            or ActionsFor(button, def, id)
        if def.missing == "soulstoneReady" then
            SoulstoneReadyActions(button, id, actions)
        elseif def.missing ~= "demon" then
            MirrorRight(actions)
        end
        Buttons.SetActions(button, actions)
        if def.missing == "demon" then
            local demonKey = spell or def.spells[1]
            local icon = Plain(C_Spell.GetSpellTexture, id or Core.SPELLS[demonKey][1])
            item.face.icon:SetTexture(icon or Core.UiTexture(((spell and Core.DemonArt(spell)) or "PetMenuButton") .. "-01"))
            if icon then item.face.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94) else item.face.icon:SetTexCoord(0, 1, 0, 1) end
            Bars.SetRing(item, spell or "PetMenuButton")
        elseif def.missing == "enchant" then
            WeaponStonePicture(button)
            Tips.Redraw(button)
        elseif def.missing == "oil" then
            item.face.icon:SetTexture(C_Item and Plain(C_Item.GetItemIconByID, button.oilItem or def.iconItem))
            item.face.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        elseif def.use then
            ArmUse(button, def)
        elseif def.missing == "shards" then
            item.face.icon:SetTexture(Core.SOUL_SHARD_ICON)
            item.face.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        elseif def.gameIcon then
            local fallbackId = def.spells[1] and Core.SPELLS[def.spells[1]][1]
            item.face.icon:SetTexture(Plain(C_Spell.GetSpellTexture, def.icon or id or fallbackId))
            item.face.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        end
        if not def.use then
            local usable = id ~= nil or def.noClick == true or button.oilItem ~= nil
            item.face.icon:SetDesaturated(not usable and not ns.demo)
        end
        if def.missing == "demon" then ShadeDemonReminder() end
        local required = not def.requires or Core.HighestKnown(Core.SPELLS[def.requires], Buttons.IsKnown) ~= nil
        if key == "sacrifice" and (not IS_RETAIL_SACRIFICE or Preferred("preferred")) then required = true end
        local available = id ~= nil or def.noClick == true or def.use ~= nil or def.missing == "oil"
            or (key == "demon" and Core.PickSpell(def.spells, Buttons.IsKnown) ~= nil)
        button.ready = saved.on ~= false and ns.db.reminderBar.on ~= false
            and (ns.placing == true or (dismissedUntil[key] or 0) <= now)
            and ((available and required) or ns.placing == true or Buttons.DemoMode())
        button.readyInPlay = saved.on ~= false and ns.db.reminderBar.on ~= false
            and (dismissedUntil[key] or 0) <= now and available and required
        item.ready = button.ready
    end
    Bars.Apply(bar)
    UpdateShown()
end

local function KeyOfSpell(spellID)
    if IsSecret(spellID) or type(spellID) ~= "number" then return nil end
    for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do
        for _, spell in ipairs(Core.CONTROL_BUTTONS[key].spells) do
            for _, id in ipairs(Core.SPELLS[spell]) do
                if id == spellID then return key end
            end
        end
    end
    return nil
end

Buttons.OnCreate(function(_, header)
    bar = Bars.New({ name = "NecrosisOGReminderBar", saved = "reminderBar", label = "BAR_REMINDERS", secure = true })
    for _, key in ipairs(Core.CONTROL_BUTTON_KEYS) do Create(key, header) end
    for _, state in ipairs({ "demon", "breath", "soulLink", "fight" }) do
        if Core.BAR_DRIVERS[state] then Bars.AddDriver(bar, state) end
    end
    bar.frame:HookScript("OnAttributeChanged", function(_, name)
        if name == "serial" and (inCombat or InCombat()) then UpdateShown() end
    end)
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("MODIFIER_STATE_CHANGED")
    events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    events:RegisterEvent("READY_CHECK")
    events:RegisterEvent("READY_CHECK_FINISHED")
    events:RegisterEvent("GROUP_LEFT")
    events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    events:RegisterUnitEvent("UNIT_AURA", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:RegisterEvent("SPELL_UPDATE_USABLE")
    events:RegisterUnitEvent("UNIT_PET", "player")
    events:RegisterUnitEvent("UNIT_HEALTH", "pet")
    for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_MOUNT_DISPLAY_CHANGED",
        "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "PLAYER_UPDATE_RESTING", "ZONE_CHANGED",
        "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function(_, event, first, secondsLeft, spellID)
        if event == "ITEM_DATA_LOAD_RESULT" then
            local button = nameAwaited[first]
            if button then
                nameAwaited[first] = nil
                if secondsLeft == true then Tips.Redraw(button) end
            end
            return
        end
        if event == "SPELL_UPDATE_USABLE" then
            ShadeDemonReminder()
            return
        end
        if event == "MODIFIER_STATE_CHANGED" then
            if buttons.weaponStone then WeaponStonePicture(buttons.weaponStone) end
            return
        end
        if event == "PLAYER_ENTERING_WORLD" then NotePet() end
        if event == "READY_CHECK" then
            if not StartReadyCheck(secondsLeft) then return end
        elseif event == "READY_CHECK_FINISHED" or event == "GROUP_LEFT" then
            if not readyCheckUntil then return end
            readyCheckUntil = nil
        elseif event == "PLAYER_REGEN_DISABLED" then
            inCombat = true
            test = nil
            readyCheckUntil = nil
            SetConsumables(false)
            bar.laidOutFor = nil
        elseif event == "PLAYER_REGEN_ENABLED" then
            inCombat = false
            lastCombatEnd = GetTime()
            castInFight = {}
            recheckLeft = RECHECK_TRIES
        elseif event == "UNIT_HEALTH" then
            if PetOut() == petWasOut then return end
        elseif event == "UNIT_PET" then
            NotePet()
            if (inCombat or InCombat()) and PetOut() ~= false then castInFight.soulLink = nil end
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            local key = KeyOfSpell(spellID)
            if not key or key == "shards" then return end
            if inCombat or InCombat() then castInFight[key] = true end
        end
        local auraChanged = event == "UNIT_AURA" or event == "ADDON_RESTRICTION_STATE_CHANGED"
            or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED"
        local sacOn, sacAura
        if auraChanged and not InCombat() then sacOn, sacAura = SacrificeOn() end
        if sacOn ~= nil and sacAura ~= armedSacrifice then
            Refresh()
        else
            UpdateShown()
        end
    end)
    local water = CreateFrame("Frame")
    for _, event in ipairs({ "MIRROR_TIMER_START", "MIRROR_TIMER_STOP", "MIRROR_TIMER_PAUSE" }) do water:RegisterEvent(event) end
    water:SetScript("OnEvent", function(_, event, ...) OnMirrorTimer(event, ...) end)
    CheckBreathNow()
    for _, delay in ipairs({ 2, 5 }) do C_Timer.After(delay, function() UpdateShown() end) end
    table.insert(ns.Stones.changed, function()
        local held = ns.Stones.State()
        for _, kind in ipairs({ "firestone", "spellstone", "soulstone" }) do
            if ns.Stones.Definition(kind) then
                local present = kind == "soulstone" and ns.Stones.HasSoulstone() or (held[kind] ~= nil)
                if armedHeld[kind] ~= present then Buttons.Refresh() break end
            end
        end
        if armedOil ~= ns.Stones.BestOil() then Buttons.Refresh() end
        UpdateShown()
    end)
    table.insert(ns.onPlacing, function() Buttons.Refresh() end)
end)

Buttons.OnRefresh(Refresh)
ns.OnSetting({ "reminderBar.hideInCities", "reminderBar.consumablesInDungeons", "sphere.lowShards" },
    function() UpdateShown() end)

local function StartDemoReminders()
    local step = 0
    ns.DemoEvery(Core.DEMO.reminderStep, function()
        demoStep = step
        step = step + 1
        UpdateShown()
    end)
end

table.insert(ns.onDemoData, function(on)
    if on then StartDemoReminders() end
end)

table.insert(ns.onDemo, function(on)
    if not on then demoStep = 0 end
end)

if ns.onPreview then
    table.insert(ns.onPreview, function(scope, on)
        if scope ~= "reminders" then return end
        previewReminders = on == true
        demoStep = 0
        if on then StartDemoReminders() else UpdateShown() end
        if ns.Bars and ns.Bars.SetHighlight then ns.Bars.SetHighlight("reminderBar", previewReminders) end
    end)
end

Controls.Refresh = function() Refresh() end
Controls.Button = function(key) return buttons[key] end
Controls.Bar = function() return bar end
Controls.Breath = function() return breath end

local testHook = {
    Start = function()
        if InCombat() then return false end
        test = test or { buffs = {}, given = {}, bags = true }
        SetConsumables(true)
        UpdateShown()
        return true
    end,
    Stop = function()
        test = nil
        SetConsumables(false)
        UpdateShown()
    end,
    GiveAll = function()
        if not test then return 0 end
        for _, kind in ipairs({ "elixir", "flask" }) do
            local state = Core.ReadTracked(Core.TRACKED[kind], Saved(kind).track, function() return false end)
            for _, wanted in ipairs(state.missing) do FakeBuff(wanted[1].buff, TEST_SECONDS) end
        end
        FakeBuff(Core.WELL_FED_AURAS[1], TEST_SECONDS)
        UpdateShown()
        return #test.given
    end,
    RunOut = function(seconds)
        local buff = test and test.given[1]
        if not buff then return nil end
        FakeBuff(buff, seconds)
        UpdateShown()
        return buff
    end,
    Take = function()
        local buff = test and test.given[1]
        if not buff then return nil end
        FakeBuff(buff, nil)
        UpdateShown()
        return buff
    end,
    TakeAll = function()
        if not test then return end
        test.buffs, test.given = {}, {}
        UpdateShown()
    end,
    Bags = function()
        if not test then return nil end
        test.bags = not test.bags
        UpdateShown()
        return test.bags
    end,
}

local probe = CreateFrame("Frame")
probe:RegisterEvent("PLAYER_LOGIN")
probe:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if Plain(C_AddOns and C_AddOns.IsAddOnLoaded, "NOGProbe") then _G.NecrosisOG_ReminderTest = testHook end
end)
