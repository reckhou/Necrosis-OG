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

-- settings window, open from game options, sphere right click or /nog
local _, ns = ...
local Core, Text = ns.Core, ns.Text

local Window = {}
ns.SettingsWindow = Window

local WIDTH, HEIGHT = 384, 512
local SETTINGS_EXTRA_HEIGHT = 68
local WINDOW_ART = "Interface\\PaperDollInfoFrame\\UI-Character-General-"
local PAGE_LEFT, PAGE_TOP = 30, -82
local PAGE_WIDTH, PAGE_HEIGHT = 290, 346
Window.PAGE_WIDTH, Window.PAGE_HEIGHT = PAGE_WIDTH, PAGE_HEIGHT
local TAB_GAP = 8
local TAB_TOP = -36
local TAB_ART = "Interface\\SpellBook\\SpellBook-SkillLineTab"
local ROW_HEIGHT = 18
local MIN_ROW_HEIGHT = 16
local SLIDER_WIDTH = 120
local SLIDER_STEP_BTN = 16
local SLIDER_STEP_GAP = 2
local RIGHT_COLUMN = 150
local SLIDER_RIGHT = 165
local GREY_FONT, RED_FONT = { 0.5, 0.5, 0.5 }, { 1, 0.25, 0.25 }
local DRAG_PURPLE = { 0xFF / 255, 0x50 / 255, 0xFF / 255 }
local DRAG_TEXT = { 0xF4 / 255, 0xE6 / 255, 0xFF / 255 }

local frame, pageTitle, afterCombatNote
local CreateLockButton
local CreateGuideButton
local pages, tabs = {}, {}
local controls = {}
local current = 1

local Plain, InCombat, SpellName = ns.Game.Plain, ns.Game.InCombat, ns.Game.SpellName

-- show note when some change wait combat end
local function UpdateNote()
    if not afterCombatNote then return end
    local waiting = (ns.Buttons and ns.Buttons.IsPending and ns.Buttons.IsPending())
        or (ns.Sphere and ns.Sphere.LayoutPending and ns.Sphere.LayoutPending())
    afterCombatNote:SetShown(waiting == true)
end

local function RefreshAll()
    for _, control in ipairs(controls) do control:Refresh() end
    UpdateNote()
end

local function Changed(apply)
    return function(...)
        apply(...)
        RefreshAll()
    end
end

local FIT_FLOOR = 0.75

-- fit one line inside given width
local function Fit(fontString, width)
    if type(fontString) ~= "table" or type(fontString.GetFont) ~= "function"
        or type(fontString.GetStringWidth) ~= "function" or type(fontString.SetFont) ~= "function" then
        return
    end
    local file, size, flags = fontString:GetFont()
    if type(size) ~= "number" then return end
    fontString.fitSize = fontString.fitSize or size
    if size ~= fontString.fitSize then
        fontString:SetFont(file, fontString.fitSize, flags)
    end
    local needed = fontString:GetStringWidth()
    if type(needed) == "number" and needed > width and width > 0 then
        local scaled = math.floor(fontString.fitSize * math.max(FIT_FLOOR, width / needed))
        fontString:SetFont(file, scaled, flags)
    end
end

Window.FitText = Fit

local function FitButton(button, growTo)
    local text = type(button.GetFontString) == "function" and button:GetFontString()
    if not text then return end
    local base = button:GetWidth()
    local setText = button.SetText
    local function Refit()
        if growTo and type(text.GetStringWidth) == "function" then
            Fit(text, 10000)
            local natural = text:GetStringWidth()
            if type(natural) == "number" then button:SetWidth(math.max(base, math.min(growTo, natural + 16))) end
        end
        Fit(text, button:GetWidth() - 16)
    end
    button.SetText = function(self, value)
        setText(self, value)
        Refit()
    end
    Refit()
end

Window.FitButton = FitButton

local function Label(parent, text, x, y, font, maxWidth)
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    if maxWidth ~= false then Fit(label, maxWidth or (PAGE_WIDTH - x)) end
    return label
end

-- check box, get() return setting and set(on) change it
local function Check(page, x, y, text, get, set, labelWidth, spellID)
    local box = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    box:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    local labelAnchor = box
    local labelGap = 2
    local width = labelWidth or (PAGE_WIDTH - x - 30)
    if spellID then
        local icon = box:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("LEFT", box, "RIGHT", 2, 0)
        icon:SetTexture(Plain(C_Spell.GetSpellTexture, spellID))
        labelAnchor, labelGap = icon, 4
        width = width - 20
    end
    box.label = box:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    box.label:SetPoint("LEFT", labelAnchor, "RIGHT", labelGap, 0)
    box.label:SetJustifyH("LEFT")
    box.label:SetWidth(width)
    box.label:SetText(text)
    box:SetScript("OnClick", function(self) Changed(set)(self:GetChecked() == true) end)
    ns.Sounds.Check(box)
    function box:Refresh() self:SetChecked(get() == true) end
    controls[#controls + 1] = box
    return box
end

-- slider with value in the title, opts.snap is a value drag will stick to, opts.wheel is mouse wheel move one step
local function Slider(page, x, y, text, low, high, step, get, set, kind, opts)
    local slider = CreateFrame("Slider", nil, page, "UISliderTemplateWithLabels")
    local inset = SLIDER_STEP_BTN + SLIDER_STEP_GAP
    local width = opts and opts.width or SLIDER_WIDTH
    slider:SetSize(width - 2 * inset, 16)
    if slider.Text.SetFontObject then slider.Text:SetFontObject("GameFontHighlightSmall") end
    slider:SetPoint("TOPLEFT", page, "TOPLEFT", x + inset, y)
    slider:SetMinMaxValues(low, high)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    local function Show(value)
        if opts and opts.off == value then return Text.SET_MENU_OFF end
        if opts and opts.zero == value then return Text.SET_AUTO_HIDE_INSTANT end
        if kind == "percent" then return string.format(Text.SETTINGS_PERCENT_VALUE, value) end
        if kind == "seconds" then return string.format(Text.SETTINGS_SECONDS_VALUE, value) end
        if kind == "times" then return string.format(Text.SETTINGS_TIMES_VALUE, value) end
        return tostring(value)
    end
    slider.Low:SetText(Show(low))
    slider.High:SetText(Show(high))
    local function Title(value)
        slider.Text:SetText(string.format(Text.SETTINGS_VALUE, text, Show(value)))
        Fit(slider.Text, opts and opts.width or SLIDER_WIDTH + 30)
    end
    slider:SetScript("OnValueChanged", function(self, value)
        if self.refreshing then return end
        value = Core.RoundToStep(value, step)
        if opts and opts.snap and not self.stepping and math.abs(value - opts.snap) < (high - low) / width then
            value = opts.snap
            self.refreshing = true
            self:SetValue(value)
            self.refreshing = false
        end
        Title(value)
        if math.abs(value - get()) > step / 2 then Changed(set)(value) end
    end)
    local function Step(delta)
        if slider.IsEnabled and slider:IsEnabled() == false then return end
        slider.stepping = true
        slider:SetValue(math.max(low, math.min(high, Core.RoundToStep(slider:GetValue() + delta * step, step))))
        slider.stepping = false
    end
    local function StepButton(label, delta, point, relPoint, offset)
        local button = CreateFrame("Button", nil, slider, "UIPanelButtonTemplate")
        button:SetSize(SLIDER_STEP_BTN, SLIDER_STEP_BTN)
        button:SetPoint(point, slider, relPoint, offset, 0)
        button:SetText(label)
        button:SetScript("OnClick", function() Step(delta) end)
        ns.Sounds.Button(button)
        return button
    end
    slider.minus = StepButton("-", -1, "RIGHT", "LEFT", -SLIDER_STEP_GAP)
    slider.plus = StepButton("+", 1, "LEFT", "RIGHT", SLIDER_STEP_GAP)
    if not (opts and opts.wheel == false) then
        slider:EnableMouseWheel(true)
        slider:SetScript("OnMouseWheel", function(_, delta) Step(delta) end)
    end
    function slider:Refresh()
        self.refreshing = true
        if opts and opts.bounds then
            low, high = opts.bounds()
            self:SetMinMaxValues(low, high)
            self.Low:SetText(Show(low))
            self.High:SetText(Show(high))
        end
        self:SetValue(get())
        self.refreshing = false
        Title(get())
    end
    controls[#controls + 1] = slider
    return slider
end

-- grey out control while on() is false
local function GreyedBy(widget, on)
    local refresh = widget.Refresh
    function widget:Refresh()
        refresh(self)
        local enabled = on() == true
        self:SetAlpha(enabled and 1 or 0.5)
        if self.pageLabel then self.pageLabel:SetAlpha(enabled and 1 or 0.5) end
        if type(self.SetEnabled) == "function" then pcall(self.SetEnabled, self, enabled) end
        if self.minus and type(self.minus.SetEnabled) == "function" then self.minus:SetEnabled(enabled) end
        if self.plus and type(self.plus.SetEnabled) == "function" then self.plus:SetEnabled(enabled) end
    end
    return widget
end

Window.GreyedBy = GreyedBy

local function Dropdown(page, x, y, text, options, get, set, width, maxRows, inlineLabelX)
    local label = text and Label(page, text, inlineLabelX or x, inlineLabelX and y - 5 or y,
        nil, inlineLabelX and x - inlineLabelX - 8 or width or 150)
    local dropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(width or 150)
    dropdown.pageLabel = label
    dropdown:SetPoint("TOPLEFT", page, "TOPLEFT", x, text and not inlineLabelX and y - 14 or y)
    dropdown:SetupMenu(function(_, root)
        local choices = type(options) == "function" and options() or options
        if not maxRows or #choices > maxRows then
            root:SetScrollMode(maxRows and 20 * maxRows or 320)
        end
        for _, option in ipairs(choices) do
            root:CreateRadio(option[2], function(value) return value == get() end,
                function(value) Changed(set)(value) end, option[1])
        end
    end)
    function dropdown:Refresh() self:GenerateMenu() end
    controls[#controls + 1] = dropdown
    return dropdown
end

Window.Dropdown = Dropdown

local function PushButton(page, x, y, text, onClick, width, enabled)
    local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    button:SetSize(width or 170, 22)
    button:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    button:SetText(text)
    FitButton(button)
    button:SetScript("OnClick", function() Changed(onClick)() end)
    ns.Sounds.Button(button)
    if enabled then
        function button:Refresh() self:SetEnabled(enabled() == true) end
        controls[#controls + 1] = button
    end
    return button
end

local MENUS = {
    { key = "utility", titleKey = "SET_BUTTON_UTILITY", list = Core.UTILITY_ORDER },
    { key = "curses", titleKey = "SET_BUTTON_CURSES", list = Core.CURSE_MENU },
    { key = "demons", titleKey = "SET_BUTTON_DEMONS", list = Core.DEMON_MENU },
}
local MENU_LISTS = {}
for _, menu in ipairs(MENUS) do MENU_LISTS[menu.key] = menu.list end
local selectedMenu = MENUS[1].key

local function EntrySpell(entry)
    local known = Core.PickSpell(entry.keys, ns.Buttons.IsKnown)
    return known or Core.SPELLS[entry.keys[1]][1], known ~= nil
end

local function EntryLook(entry)
    if Core.UTILITY_WINDOW and entry == Core.UTILITY_WINDOW then return Text.ASSIGN_TITLE, Core.ASSIGN_MENU_ICON, true end
    if Core.UTILITY_SWITCH and entry == Core.UTILITY_SWITCH then
        return Text.CONSUMABLE_SWITCH, Plain(C_Item.GetItemIconByID, entry.iconItem), true
    end
    local id, known = EntrySpell(entry)
    return SpellName(id) or tostring(id), Plain(C_Spell.GetSpellTexture, id), known
end

local function OrderList(page, x, y, width, height, source)
    local rowHeight = ROW_HEIGHT
    if height < source.rows * ROW_HEIGHT and height >= source.rows * MIN_ROW_HEIGHT then
        rowHeight = math.floor(height / source.rows)
    end
    local fits = height >= source.rows * rowHeight
    local scroll = fits and CreateFrame("Frame", nil, page) or CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetSize(width, height)
    scroll:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width, rowHeight)
    if fits then
        child:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
    else
        scroll:SetScrollChild(child)
        scroll.scrollBarHideable = true
    end
    local Step
    local list = { rows = {}, scroll = scroll, child = child, count = source.rows }
    local function PlaceRow(row)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -row.y)
    end
    local function CursorDown()
        if type(GetCursorPosition) ~= "function" then return nil end
        local top, scale = child:GetTop(), child:GetEffectiveScale()
        if not top or not scale or scale == 0 then return nil end
        local _, cursorY = GetCursorPosition()
        return top - cursorY / scale
    end
    local function Follow()
        local from = list.from
        if not from then return end
        local down = CursorDown()
        if not down then return end
        local last = math.max(1, list.count)
        list.target = scroll:IsMouseOver() and Core.DragSlot(down, rowHeight, last) or from
        local dragged = list.rows[from]
        dragged.y = math.max(0, math.min((last - 1) * rowHeight, down - rowHeight / 2))
        PlaceRow(dragged)
    end
    Step = function(_, dt)
        Follow()
        local instant = ns.AnimationsOn and not ns.AnimationsOn()
        local speed = ns.AnimationSpeed and ns.AnimationSpeed() or 1
        local settled = list.from == nil
        for place, row in ipairs(list.rows) do
            if not row:IsShown() then
                if row.y ~= (place - 1) * rowHeight then
                    row.y = (place - 1) * rowHeight
                    PlaceRow(row)
                end
            elseif place ~= list.from then
                local goal = (Core.DragPlace(place, list.from or place, list.target or place) - 1) * rowHeight
                if row.y ~= goal then
                    row.y = instant and goal or Core.EaseToward(row.y, goal, dt, speed)
                    PlaceRow(row)
                    if row.y ~= goal then settled = false end
                end
            end
        end
        if settled then child:SetScript("OnUpdate", nil) end
    end
    for i = 1, source.rows do
        local row = CreateFrame("Button", nil, child)
        row:SetSize(width - 10, rowHeight)
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(i - 1) * rowHeight)
        row:RegisterForDrag("LeftButton")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(rowHeight - 2, rowHeight - 2)
        row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.name:SetJustifyH("LEFT")
        row.tag = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        row.tag:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.tag:SetJustifyH("RIGHT")
        row:RegisterForClicks("RightButtonUp")
        row:SetScript("OnClick", function(self)
            if source.toggle then
                source.toggle(self.index)
                RefreshAll()
            end
        end)
        ns.Sounds.Button(row)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row:GetHighlightTexture():SetBlendMode("ADD")
        row.index = i
        row.dragBand = row:CreateTexture(nil, "BACKGROUND")
        row.dragBand:SetAllPoints(row)
        row.dragBand:SetColorTexture(DRAG_PURPLE[1], DRAG_PURPLE[2], DRAG_PURPLE[3], 0.3)
        row.dragBand:Hide()
        row.y = (i - 1) * rowHeight
        row:SetScript("OnDragStart", function(self)
            if source.canDrag and not source.canDrag() then return end
            list.from, list.target = self.index, self.index
            self.dragBand:Show()
            self.name:SetTextColor(DRAG_TEXT[1], DRAG_TEXT[2], DRAG_TEXT[3])
            self.baseLevel = self:GetFrameLevel()
            self:SetFrameLevel(self.baseLevel + 20)
            child:SetScript("OnUpdate", Step)
        end)
        row:SetScript("OnDragStop", function(self)
            self.dragBand:Hide()
            self.name:SetTextColor(1, 1, 1)
            self:SetFrameLevel(self.baseLevel or self:GetFrameLevel())
            if self.SetFixedFrameLevel then self:SetFixedFrameLevel(false) end
            local from = list.from
            if not from then return end
            Follow()
            local target = list.target
            list.from, list.target = nil, nil
            if target and target ~= from and scroll:IsMouseOver() and (not source.canDrag or source.canDrag()) then
                local heights = {}
                for place, other in ipairs(list.rows) do heights[place] = other.y end
                source.move(from, target)
                RefreshAll()
                for place, other in ipairs(list.rows) do
                    other.y = heights[Core.DragSource(place, from, target)] or other.y
                    PlaceRow(other)
                end
            end
            child:SetScript("OnUpdate", Step)
        end)
        list.rows[i] = row
    end
    function list:Refresh()
        local entries = source.entries()
        child:SetHeight(math.max(1, #entries) * rowHeight)
        self.count = #entries
        for i, row in ipairs(self.rows) do
            local entry = entries[i]
            if entry then
                if entry.atlas then
                    row.icon:SetAtlas(entry.atlas)
                else
                    row.icon:SetTexture(entry.icon)
                    row.icon:SetTexCoord(0, 1, 0, 1)
                end
                row.name:SetText(entry.name)
                row.icon:SetDesaturated(not entry.known)
                row.name:SetAlpha(entry.known and 1 or 0.5)
                row.tag:SetText(entry.tag or "")
                row:Show()
            else
                row:Hide()
            end
        end
    end
    controls[#controls + 1] = list
    return list
end

local function MenuSource()
    local most = 0
    for _, menu in ipairs(MENUS) do most = math.max(most, #menu.list) end
    return {
        rows = most,
        entries = function()
            local entries = {}
            for i, entry in ipairs(Core.OrderMenu(MENU_LISTS[selectedMenu], ns.db.buttons.menuOrder[selectedMenu])) do
                local name, icon, known = EntryLook(entry)
                local off = Core.MenuEntryOff(ns.db.buttons.menuOff[selectedMenu], entry)
                entries[i] = { name = name, icon = icon, known = known and not off,
                    tag = off and Text.SET_MENU_OFF or (not known and Text.SET_MENU_UNLEARNED) or nil }
            end
            return entries
        end,
        move = function(from, to) Window.MoveSpell(selectedMenu, from, to) end,
        toggle = function(place) Window.ToggleSpell(selectedMenu, place) end,
    }
end

local SLOTS = {
    weaponStone = { "SET_BUTTON_WEAPON_STONE", "SpellstoneButton-01", "SpellstoneButton-02" },
    healthstone = { "SET_BUTTON_HEALTHSTONE", "HealthstoneButton-01", "HealthstoneButton-02" },
    soulstone = { "SET_BUTTON_SOULSTONE", "SoulstoneButton-01", "SoulstoneButton-02" },
    utility = { "SET_BUTTON_UTILITY", "BuffMenuButton-01" },
    mount = { "SET_BUTTON_MOUNT", "MountButton-01" },
    demons = { "SET_BUTTON_DEMONS", "PetMenuButton-01" },
    curses = { "SET_BUTTON_CURSES", "CurseMenuButton-01" },
    shards = { "SET_BUTTON_SHARDS" },
}

local function RingSource()
    return {
        rows = #Core.BUTTON_SLOTS,
        canDrag = function() return not ns.db.buttons.free end,
        entries = function()
            local entries = {}
            for i, slot in ipairs(Core.OrderSlots(ns.db.buttons.ringOrder)) do
                local off = ns.db.buttons.show[slot] == false
                local usable = ns.Buttons.SlotUsable(slot)
                local on = usable and not off
                local icon, atlas = SLOTS[slot][2] and Core.UiTexture(SLOTS[slot][2]) or Core.SOUL_SHARD_ICON, nil
                if SLOTS[slot][3] then
                    if on then icon = Core.UiTexture(SLOTS[slot][3]) end
                else
                    local kind, value = ns.Buttons.SlotIcon(slot)
                    if kind == "atlas" then atlas = value elseif kind == "texture" then icon = value end
                end
                entries[i] = { name = Text[SLOTS[slot][1]], icon = icon, atlas = atlas,
                    known = on, tag = off and Text.SET_MENU_OFF or (not usable and Text.SET_BUTTON_UNUSABLE) or nil }
            end
            return entries
        end,
        move = function(from, to)
            ns.SetSetting("buttons.ringOrder", Core.MoveSlot(ns.db.buttons.ringOrder, from, to))
        end,
        toggle = function(place)
            local slot = Core.OrderSlots(ns.db.buttons.ringOrder)[place]
            if slot then ns.Buttons.SetShown(slot, ns.db.buttons.show[slot] == false) end
        end,
    }
end

-- part of page show only when shown() true
local function Section(page, shown)
    local section = CreateFrame("Frame", nil, page)
    section:SetAllPoints(page)
    function section:Refresh() self:SetShown(shown() == true) end
    controls[#controls + 1] = section
    return section
end

Window.Slider, Window.Check, Window.PushButton, Window.Section = Slider, Check, PushButton, Section
Window.RefreshControls = RefreshAll

function Window.Watch(fn)
    controls[#controls + 1] = { Refresh = fn }
end

function Window.MoveSpell(key, from, to)
    ns.SetSetting("buttons.menuOrder." .. key, Core.MoveInOrder(MENU_LISTS[key], ns.db.buttons.menuOrder[key], from, to))
    RefreshAll()
end

-- right click spell to switch it off or on
function Window.ToggleSpell(key, place)
    local entry = Core.OrderMenu(MENU_LISTS[key], ns.db.buttons.menuOrder[key])[place]
    if not entry or not select(3, EntryLook(entry)) then return end
    local switchOff = not Core.MenuEntryOff(ns.db.buttons.menuOff[key], entry)
    ns.SetSetting("buttons.menuOff." .. key .. "." .. Core.MenuEntryId(entry), switchOff or nil)
    RefreshAll()
end

local db = function() return ns.db end

local function DIRECTIONS()
    return { { "up", Text.SET_DIRECTION_UP }, { "down", Text.SET_DIRECTION_DOWN },
        { "left", Text.SET_DIRECTION_LEFT }, { "right", Text.SET_DIRECTION_RIGHT } }
end

-- one lock for all movable things
local function SetLocked(on)
    ns.SetLocked(on)
    if ns.Timers.Refresh then ns.Timers.Refresh() end
    if ns.Alerts.Refresh then ns.Alerts.Refresh() end
end

-- small info icon with tooltip after the label
local function InfoIcon(page, after, title, describe)
    local icon = CreateFrame("Frame", nil, page)
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", after, "RIGHT", 4, 0)
    icon:EnableMouse(true)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints()
    icon.texture:SetTexture("Interface\\FriendsFrame\\InformationIcon")
    ns.Tips.Attach(icon, function(tooltip)
        local text = type(title) == "function" and title() or title
        if text then ns.Tips.Title(tooltip, text) end
        describe(tooltip)
    end, "ANCHOR_RIGHT", true)
    return icon
end

Window.InfoIcon = InfoIcon

local function SlotNote(tooltip)
    local timers = db().timers
    if Core.TrackSlotsSeen(timers) then
        ns.Tips.Note(tooltip, string.format(Text.SET_SLOT_NOTE, timers.slot or 1))
    end
end

local function SlotInfo(page, heading, title)
    local icon = InfoIcon(page, heading, title, SlotNote)
    controls[#controls + 1] = { Refresh = function() icon:SetShown(Core.TrackSlotsSeen(db().timers)) end }
    return icon
end

local MACRO_GAP = 24
local MACRO_SIZE = 22

-- icon to drag on action bar
local function MacroIcon(page, x, y, key)
    local icon = CreateFrame("Button", nil, page)
    icon:SetSize(MACRO_SIZE, MACRO_SIZE)
    icon:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints()
    icon:RegisterForDrag("LeftButton")
    icon:SetScript("OnDragStart", function() ns.Buttons.PickupFocusMacro(key) end)
    icon:SetScript("OnClick", function() ns.Buttons.PickupFocusMacro(key) end)
    ns.Sounds.Button(icon)
    local spells = Core.SPELLS[Core.STONE_MACRO_SPELLS[key] or key]
    ns.Tips.Attach(icon, function(tooltip)
        if key == "mark" then
            ns.Tips.Title(tooltip, Text.MARK_TITLE)
            ns.Tips.Line(tooltip, Text.TIP_MARK_MACRO)
            ns.Tips.Line(tooltip, Text.TIP_MACRO_DRAG)
            ns.Tips.Click(tooltip, "right", Text.ACT_RAID_ASSIGNMENTS)
            return
        end
        ns.Tips.Title(tooltip, (key == "hearthstone" and Text.HEARTHSTONE) or (key == "healthstone" and Text.BIND_HEALTHSTONE)
            or SpellName(spells[1]) or key)
        ns.Tips.Line(tooltip, Text.TIP_MACRO_DRAG)
        if key == "sacrifice" then ns.Tips.Line(tooltip, Text.TIP_SACRIFICE_MACRO) end
        if Core.CURSE_MACROS[key] then
            ns.Tips.Line(tooltip, string.format(Text.ACT_THEN, SpellName(Core.SPELLS.amplifyCurse[1]) or "?", SpellName(spells[1]) or key))
        end
    end, "ANCHOR_RIGHT", true)
    function icon:Refresh()
        if key == "mark" then
            self.texture:SetTexture("Interface\\Icons\\" .. Core.MARK_MACRO_ICON)
            return
        end
        if key == "hearthstone" then
            self.texture:SetTexture(Plain(C_Item.GetItemIconByID, Core.HEARTHSTONE_ITEM))
            return
        end
        self.texture:SetTexture(Plain(C_Spell.GetSpellTexture, spells[1]))
        self.texture:SetDesaturated(Core.HighestKnown(spells, Core.PET_SPELLS[key] and ns.PetKnows or ns.Buttons.IsKnown) == nil)
    end
    controls[#controls + 1] = icon
    return icon
end

local function Heading(page, text, y, maxWidth)
    return Label(page, Core.Gradient(text, Core.GRADIENT_HEADING), 0, y, "GameFontNormal", maxWidth)
end

Window.Heading = Heading

local LIST_HELP_ROW = 16

local function ListHelp(parent, y)
    return Label(parent, Text.SET_ORDER_HELP, 0, y, "GameFontDisableSmall")
end

local function GreyLabel(label, on)
    controls[#controls + 1] = { Refresh = function() label:SetAlpha(on() == true and 1 or 0.5) end }
    return label
end

local CONFIRM_TITLES = { positions = "SET_RESET_POSITIONS", settings = "SET_RESET_ALL", speech = "SET_SPEECH_RESTORE",
    deleteSpeech = "SET_SPEECH_DELETE", language = "SET_LANGUAGE", smartRotation = "SET_USE_SMART",
    smartGlows = "SET_ACTION_BAR_GLOWS" }

local CONFIRM_RELOADS = { settings = true, language = true, smartRotation = true, smartGlows = true }

local confirmed, confirmBoxes = {}, {}

-- ask yes or no before do action
local function Confirm(which, text, yes, onAccept, arg)
    local box = confirmBoxes[which]
    if not box then
        local reloads = CONFIRM_RELOADS[which]
        box = ns.Dialog.New({ name = "NecrosisOGConfirm" .. which, reload = reloads })
        local function Close() box.frame:Hide() end
        local function Accept()
            if confirmed[which] then confirmed[which]() end
        end
        if reloads then
            box.yes:SetScript("PreClick", Accept)
            local function CloseQuietly()
                ns.Sounds.Hush(box.frame)
                Close()
            end
            box.yes:SetScript("PostClick", CloseQuietly)
            box.frame:RegisterEvent("PLAYER_REGEN_DISABLED")
            box.frame:SetScript("OnEvent", CloseQuietly)
        else
            box.yes:SetScript("OnClick", function()
                Close()
                Accept()
            end)
        end
        box.no:SetScript("OnClick", Close)
        confirmBoxes[which] = box
    end
    confirmed[which] = onAccept
    box.SetTitle(Text[CONFIRM_TITLES[which]])
    box.text:SetText(arg and string.format(text, arg) or text)
    box.yes:SetText(yes)
    box.no:SetText(Text.SET_RESET_NO)
    box.Fit()
    box.frame:Raise()
    box.frame:Show()
end

function Window.ConfirmBox(which) return confirmBoxes[which] end

-- reset all setting after yes
function Window.ConfirmReset()
    if InCombat() then return ns.Print(Text.RESET_IN_COMBAT) end
    Confirm("settings", Text.SET_RESET_CONFIRM, Text.SET_RESET_YES, function()
        ns.Sphere.ResetAll()
        if ns.ResetSmartList then ns.ResetSmartList() end
    end)
end

function Window.ConfirmLanguage()
    if InCombat() then return ns.Print(Text.LANGUAGE_IN_COMBAT) end
    Confirm("language", Text.SET_LANGUAGE_RELOAD_CONFIRM, Text.SET_LANGUAGE_RELOAD_YES)
end

-- switch need reload, ask first
function Window.ConfirmSmartRotation(on)
    if InCombat() then return ns.Print(Text.SMART_ROTATION_IN_COMBAT) end
    local glowsToo = on and ns.db.alerts.glows.on == false
    local text = glowsToo and Text.SET_USE_SMART_GLOWS_CONFIRM
        or on and Text.SET_USE_SMART_ON_CONFIRM or Text.SET_USE_SMART_OFF_CONFIRM
    Confirm("smartRotation", text, Text.SET_LANGUAGE_RELOAD_YES, function()
        ns.SetSetting("useSmartRotation", on)
        if glowsToo then ns.SetSetting("alerts.glows.on", true) end
    end)
end

local promptedFor

-- ask reload once when glows change the answer
local function PromptNow()
    local answer = ns.smartRotationAnswer
    if answer == nil then return end
    local runs = Core.SmartRotationRuns(ns.db)
    if runs == answer then
        promptedFor = nil
        return
    end
    if runs == promptedFor or ns.placing or (ns.Welcome and ns.Welcome.IsActive()) then return end
    if UIParent and UIParent.IsShown and not UIParent:IsShown() then return end
    promptedFor = runs
    if InCombat() then return ns.Print(Text.SET_USE_SMART_PENDING) end
    Confirm("smartGlows", runs and Text.SMART_GLOWS_ON_CONFIRM or Text.SMART_GLOWS_OFF_CONFIRM,
        Text.SET_LANGUAGE_RELOAD_YES)
    confirmBoxes.smartGlows.no:SetText(Text.SET_SMART_LATER)
end

function Window.PromptSmartRotation()
    if C_Timer and C_Timer.After then C_Timer.After(0, PromptNow) else PromptNow() end
end

table.insert(ns.onPlacing, function(on)
    if not on then Window.PromptSmartRotation() end
end)

function Window.ConfirmPositions()
    Confirm("positions", Text.SET_RESET_POSITIONS_CONFIRM, Text.SET_RESET_YES, function() ns.Sphere.ResetPositions() end)
end

local shardLimitSlider

function Window.OpenEditFrames()
    ns.Used("use.editFrames", true)
    if ns.db.locked then
        Window.SetLocked(false)
    else
        ns.UnlockPanel.Show()
    end
end

function Window.RefreshShardLimit()
    if shardLimitSlider and frame:IsShown() then shardLimitSlider:Refresh() end
end

local function SpherePage(page)
    local top = 0
    local autoHide = Heading(page, Text.SET_AUTO_HIDE_SPHERE, top)
    InfoIcon(page, autoHide, Text.SET_AUTO_HIDE_SPHERE, function(tooltip)
        local delay = Core.ClampAutoHideDelay(db().sphere.autoHide.delay)
        if delay == 0 then
            ns.Tips.Line(tooltip, Text.TIP_AUTO_HIDE_SPHERE_INSTANT)
        elseif delay == 1 then
            ns.Tips.Line(tooltip, Text.TIP_AUTO_HIDE_SPHERE_ONE)
        else
            ns.Tips.Line(tooltip, string.format(Text.TIP_AUTO_HIDE_SPHERE, delay))
        end
    end)
    local function SphereFadeOn()
        return Core.ClampSphereFadedAlpha(db().sphere.autoHideSphere.fadedAlpha) < 1
    end
    local function AnyFadeOn()
        return SphereFadeOn() or db().sphere.autoHide.hideInCombat == true or db().sphere.autoHide.hideOutOfCombat == true
    end
    Slider(page, 5, top - 28, Text.SET_AUTO_HIDE_FADED,
        Core.SPHERE_FADED_ALPHA_MIN * 100, Core.SPHERE_FADED_ALPHA_MAX * 100, Core.SPHERE_FADED_ALPHA_STEP * 100,
        function()
            return math.floor(Core.ClampSphereFadedAlpha(db().sphere.autoHideSphere.fadedAlpha) * 100 + 0.5)
        end,
        function(value)
            ns.SetSetting("sphere.autoHideSphere.fadedAlpha", Core.ClampSphereFadedAlpha(value / 100))
        end,
        "percent", { off = Core.SPHERE_FADED_ALPHA_MAX * 100 })
    GreyedBy(Slider(page, SLIDER_RIGHT, top - 28, Text.SET_AUTO_HIDE_DELAY,
        Core.AUTO_HIDE_DELAY_MIN, Core.AUTO_HIDE_DELAY_MAX, Core.AUTO_HIDE_DELAY_STEP,
        function() return Core.ClampAutoHideDelay(db().sphere.autoHide.delay) end,
        function(value) ns.SetSetting("sphere.autoHide.delay", Core.ClampAutoHideDelay(value)) end,
        "seconds", { zero = Core.AUTO_HIDE_DELAY_MIN }), AnyFadeOn)
    local sync = GreyedBy(Check(page, 0, top - 62, Text.SET_AUTO_FADE_SYNC,
        function() return db().sphere.autoHideSphere.syncButtons == true end,
        function(on) ns.SetSetting("sphere.autoHideSphere.syncButtons", on) end), SphereFadeOn)
    local syncInfo = InfoIcon(page, sync.label, Text.SET_AUTO_FADE_SYNC, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_AUTO_FADE_SYNC)
    end)
    syncInfo:ClearAllPoints()
    syncInfo:SetPoint("LEFT", sync.label, "LEFT", (sync.label.GetStringWidth and sync.label:GetStringWidth() or 0) + 4, 0)

    local shardsTop = top - 92
    Heading(page, Text.SET_BUTTON_SHARDS, shardsTop)
    local orbsX, clicksTop = 0, shardsTop - 48
    if Core.FEATURES.bagShards then
        local low, high = ns.Shards.LimitBounds()
        Check(page, 0, shardsTop - 16, Text.SET_AUTO_DESTROY_SHARDS, function() return db().buttons.autoDestroy end,
            function(on) ns.SetSetting("buttons.autoDestroy", on) end,
            RIGHT_COLUMN - 34)
        local origin = Check(page, 0, shardsTop - 40, Text.SET_SHOW_SOUL_ORIGIN,
            function() return db().sphere.showSoulOrigin == true end,
            function(on) ns.SetSetting("sphere.showSoulOrigin", on) end)
        local originInfo = InfoIcon(page, origin.label, Text.SET_SHOW_SOUL_ORIGIN, function(tooltip)
            ns.Tips.Line(tooltip, Text.TIP_SHOW_SOUL_ORIGIN)
        end)
        originInfo:ClearAllPoints()
        originInfo:SetPoint("LEFT", origin.label, "LEFT",
            (origin.label.GetStringWidth and origin.label:GetStringWidth() or 0) + 4, 0)
        shardLimitSlider = Slider(page, 5, shardsTop - 78, Text.SET_SHARD_LIMIT, low, high, 1,
            ns.Shards.Limit, ns.Shards.SetLimit, nil, { bounds = ns.Shards.LimitBounds })
        GreyedBy(Slider(page, SLIDER_RIGHT, shardsTop - 78, Text.SET_SHARDS_BELOW, 0, Core.SHARD_COUNT_MAX, 1,
            function() return Core.ClampThreshold(db().sphere.lowShards) end,
            function(value) ns.SetSetting("sphere.lowShards", Core.ClampThreshold(value)) end,
            nil, { off = 0 }),
            function() return db().controlButtons.shards.on ~= false end)
        orbsX, clicksTop = RIGHT_COLUMN, shardsTop - 120
    end
    local orbs = GreyedBy(Check(page, orbsX, shardsTop - 16, Text.SET_SOUL_ORBS_ANIMATION,
        function() return db().sphere.soulOrbsAnimation end,
        function(on) ns.SetSetting("sphere.soulOrbsAnimation", on) end),
        function() return db().animation.on ~= false end)
    local orbsInfo = InfoIcon(page, orbs.label, Text.SET_SOUL_ORBS_ANIMATION, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_ORBS_GAIN)
    end)
    orbsInfo:ClearAllPoints()
    orbsInfo:SetPoint("LEFT", orbs.label, "LEFT", (orbs.label.GetStringWidth and orbs.label:GetStringWidth() or 0) + 2, 0)
    local clicks = Heading(page, Text.SET_SPHERE_CLICKS, clicksTop)
    InfoIcon(page, clicks, Text.SET_SPHERE_CLICKS, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_SPHERE_CLICKS)
        SlotNote(tooltip)
    end)
    local function ClickChoices()
        local choices = { { "none", Text.SET_CLICK_NONE }, { "bags", Text.SET_CLICK_BAGS } }
        for _, entry in ipairs(Core.UTILITY_MENU) do
            local id, known = EntrySpell(entry)
            local name = SpellName(id) or Core.MenuEntryId(entry)
            choices[#choices + 1] = { Core.MenuEntryId(entry), known and name or ("|cff808080" .. name .. "|r") }
        end
        return choices
    end
    for i, click in ipairs(Core.SPHERE_CLICKS) do
        local column, row = (i - 1) % 2, math.floor((i - 1) / 2)
        Dropdown(page, column * RIGHT_COLUMN, clicksTop - 19 - row * 46, Text[click.text], ClickChoices,
            function() return Core.SphereClick(click.key, db().sphere.clicks[click.key]) end, function(value)
                ns.SetSetting("sphere.clicks." .. click.key, value)
            end, 138)
    end
end

local function ButtonsPage(page)
    local top = 0
    local autoHide = Heading(page, Text.SET_AUTO_HIDE, top)
    InfoIcon(page, autoHide, Text.SET_AUTO_HIDE, function(tooltip)
        local delay = Core.ClampAutoHideDelay(db().sphere.autoHide.delay)
        if delay == 0 then
            ns.Tips.Line(tooltip, Text.TIP_AUTO_HIDE_INSTANT)
        elseif delay == 1 then
            ns.Tips.Line(tooltip, Text.TIP_AUTO_HIDE_ONE)
        else
            ns.Tips.Line(tooltip, string.format(Text.TIP_AUTO_HIDE, delay))
        end
    end)
    local function Choices()
        local sync = Core.ClampSphereFadedAlpha(db().sphere.autoHideSphere.fadedAlpha) < 1
            and db().sphere.autoHideSphere.syncButtons == true
        return {
            { false, sync and Text.SET_AUTO_FADE_SYNC_SPHERE or Text.SET_AUTO_HIDE_SHOW },
            { true, Text.SET_AUTO_HIDE_HIDE },
        }
    end
    local function When(x, text, key)
        Dropdown(page, x, top - 16, text, Choices, function() return db().sphere.autoHide[key] == true end,
            function(hide) ns.SetSetting("sphere.autoHide." .. key, hide) end, 138)
    end
    When(0, Text.SET_AUTO_HIDE_IN_COMBAT, "hideInCombat")
    When(RIGHT_COLUMN, Text.SET_AUTO_HIDE_OUT_OF_COMBAT, "hideOutOfCombat")
    local function AnyAutoHide()
        return db().sphere.autoHide.hideInCombat == true or db().sphere.autoHide.hideOutOfCombat == true
    end
    GreyedBy(Slider(page, 5, top - 73, Text.SET_AUTO_HIDE_FADED,
        Core.FADED_ALPHA_MIN * 100, Core.FADED_ALPHA_MAX * 100, Core.FADED_ALPHA_STEP * 100,
        function()
            return math.floor(Core.ClampFadedAlpha(db().sphere.autoHide.fadedAlpha, db().buttons.free) * 100 + 0.5)
        end,
        function(value)
            ns.SetSetting("sphere.autoHide.fadedAlpha", Core.ClampFadedAlpha(value / 100, db().buttons.free))
        end,
        "percent", { bounds = function()
            return Core.FadedAlphaMin(db().buttons.free) * 100, Core.FADED_ALPHA_MAX * 100
        end }), AnyAutoHide)

    OrderList(page, 0, top - 126 - LIST_HELP_ROW, PAGE_WIDTH - 10, #Core.BUTTON_SLOTS * ROW_HEIGHT, RingSource())
    local listHeading = Heading(page, Text.SETTINGS_TAB_BUTTONS, top - 106)
    local freeInfo = InfoIcon(page, listHeading, Text.SETTINGS_TAB_BUTTONS, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_BUTTONS_FREE)
    end)
    local help = ListHelp(page, top - 125)
    controls[#controls + 1] = { Refresh = function()
        local free = db().buttons.free == true
        freeInfo:SetShown(free)
        help:SetText(free and Text.SET_BUTTONS_SWITCH or Text.SET_ORDER_HELP)
        Fit(help, PAGE_WIDTH)
    end }
end

-- colour of the three select buttons, left to right
local SELECTOR_COLOURS = {
    { 0.58, 0.51, 0.79, class = "WARLOCK" },
    { 0.39, 0.89, 0.08 },
    { 1.00, 0.36, 0.82 },
}
local SHINE_IDLE, SHINE_SELECTED = 0.12, 1
local BUTTON_ART = "Interface\\Buttons\\UI-Panel-Button-Up"

function Window.TintSelector(button, place)
    local colour = SELECTOR_COLOURS[place]
    if not colour then return end
    local r, g, b = colour[1], colour[2], colour[3]
    local class = colour.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[colour.class]
    if class then r, g, b = class.r, class.g, class.b end
    local shine = {}
    for _, art in ipairs({ button.Left or false, button.Middle or false, button.Right or false }) do
        if art then
            art:SetDesaturated(true)
            art:SetVertexColor(r, g, b)
            local copy = button:CreateTexture(nil, "BORDER")
            copy:SetAllPoints(art)
            copy:SetTexture(BUTTON_ART)
            if art.GetTexCoord then copy:SetTexCoord(art:GetTexCoord()) end
            copy:SetDesaturated(true)
            copy:SetVertexColor(r, g, b)
            copy:SetBlendMode("ADD")
            copy:SetAlpha(SHINE_IDLE)
            shine[#shine + 1] = copy
        end
    end
    local highlight = button.GetHighlightTexture and button:GetHighlightTexture()
    if highlight then
        highlight:SetDesaturated(true)
        highlight:SetVertexColor(r, g, b)
    end
    -- Selected: the shine in full and the highlight held on.
    function button:SetSelected(on)
        for _, copy in ipairs(shine) do copy:SetAlpha(on and SHINE_SELECTED or SHINE_IDLE) end
        if on then self:LockHighlight() else self:UnlockHighlight() end
    end
    button.shine = shine
end

local function MenusPage(page)
    Check(page, 0, 0, Text.SET_MENU_CLOSES, function() return db().buttons.menuCloses == true end, function(on)
        ns.SetSetting("buttons.menuCloses", on)
    end)
    local selectorWidth = 94
    for i, menu in ipairs(MENUS) do
        local key = menu.key
        local button = PushButton(page, (i - 1) * 98, -29, Text[menu.titleKey], function()
            selectedMenu = key
            if frame and frame:IsShown() and ns.preview == "menus" and ns.Menus and ns.Menus.Preview then
                ns.Menus.Preview(selectedMenu)
                Window.MoveAside()
            end
        end, selectorWidth)
        Window.TintSelector(button, i)
        function button:Refresh() self:SetSelected(selectedMenu == key) end
        controls[#controls + 1] = button
    end
    Dropdown(page, 0, -67, Text.SET_MENU_DIRECTION, DIRECTIONS,
        function() return Core.MenuDirection(selectedMenu, db().buttons.menuDirection[selectedMenu]) end, function(value)
            ns.SetSetting("buttons.menuDirection." .. selectedMenu, value)
        end, 90)
    local function ShiftSlider(x, text, axis)
        Slider(page, x, -82, text, Core.MENU_SHIFT_MIN, Core.MENU_SHIFT_MAX, Core.MENU_SHIFT_STEP, function()
            local shift = db().buttons.menuOffset and db().buttons.menuOffset[selectedMenu]
            return select(axis, Core.MenuShift(shift))
        end, function(value)
            ns.Buttons.SetMenuShift(selectedMenu, axis, value)
        end, nil, { snap = 0, width = 86 })
    end
    ShiftSlider(100, Text.SET_MENU_SHIFT_X, 1)
    ShiftSlider(198, Text.SET_MENU_SHIFT_Y, 2)
    SlotInfo(page, Heading(page, Text.SET_MENU_SPELLS, -129), Text.SET_MENU_SPELLS)
    ListHelp(page, -148)
    OrderList(page, 0, -151 - LIST_HELP_ROW, PAGE_WIDTH - 10,
        PAGE_HEIGHT + SETTINGS_EXTRA_HEIGHT - 151 - LIST_HELP_ROW - 23, MenuSource())
end

local SWITCH_X = 200
local HEAD_TOP = -8
local HEAD_ROW = 28
local SECTION_SPACE = 8
local TRACK_HEIGHT = 24 + #Core.ENEMY_SLOTS * ROW_HEIGHT
local TRACK_NOTE_ROW = 14

local function FamilyKnown(id) return ns.Buttons.IsKnown(id) or Plain(IsPlayerSpell, id) == true end

local function KeyName(key) return SpellName(Core.SPELLS[key][1]) or key end

local function FamilyName(slot)
    if slot.key == "bane" then return Text.SET_ROW_BANE end
    if slot.key == "curse" then return Text.SET_ROW_CURSE end
    return KeyName(slot.keys[1])
end

local function FamilyIcon(slot)
    for _, key in ipairs(slot.key == "curse" and {} or slot.keys) do
        local id = Core.HighestKnown(Core.SPELLS[key], ns.Buttons.IsKnown)
        if id then return Plain(C_Spell.GetSpellTexture, id) end
    end
    return Plain(C_Spell.GetSpellTexture, Core.SPELLS[slot.keys[1]][1])
end

local function FamilySource()
    local timers = function() return db().timers end
    return {
        rows = #Core.ENEMY_SLOTS,
        entries = function()
            local entries = {}
            local offList, order = ns.Game.TrackLists()
            for i, slot in ipairs(Core.OrderEnemySlots(order)) do
                local off = offList[slot.key] == true
                local known = Core.EnemySlotKnown(slot, FamilyKnown)
                entries[i] = { name = FamilyName(slot), icon = FamilyIcon(slot), known = known and not off,
                    tag = off and Text.SET_MENU_OFF or (not known and Text.SET_MENU_UNLEARNED) or nil }
            end
            return entries
        end,
        canDrag = function() return not select(3, ns.Game.TrackLists()) end,
        move = function(from, to)
            if select(3, ns.Game.TrackLists()) then return end
            ns.SetSetting("timers.trackOrder", Core.MoveEnemySlot(timers().trackOrder, from, to))
        end,
        toggle = function(place)
            if select(3, ns.Game.TrackLists()) then return end
            local slot = Core.OrderEnemySlots(timers().trackOrder)[place]
            if not slot or not Core.EnemySlotKnown(slot, FamilyKnown) then return end
            ns.SetSetting("timers.trackOff." .. slot.key, (timers().trackOff[slot.key] ~= true) or nil)
        end,
    }
end

local function NewSection(content, title, on, path, bodyHeight, switchLabel)
    local section = CreateFrame("Frame", nil, content)
    section:SetSize(PAGE_WIDTH, HEAD_ROW + bodyHeight)
    section.heading = Heading(section, title, HEAD_TOP, path and SWITCH_X - 4 or nil)
    if path then
        local set = type(path) == "function" and path or function(value) ns.SetSetting(path, value) end
        Check(section, SWITCH_X, HEAD_TOP + 7, switchLabel or Text.SET_SHOW, on, set, 60)
    end
    local body = CreateFrame("Frame", nil, section)
    body:SetPoint("TOPLEFT", section, "TOPLEFT", 0, -HEAD_ROW)
    body:SetSize(PAGE_WIDTH, bodyHeight)
    section.body, section.on, section.bodyHeight = body, on, bodyHeight
    return section
end

-- off section show only heading, other one move up
local function Collapsing(page, top, sections)
    local layout = {}
    function layout:Refresh()
        local y = top
        for _, section in ipairs(sections) do
            local on = section.on() == true
            section.body:SetShown(on)
            local height = HEAD_ROW + (on and section.bodyHeight or 0)
            section:ClearAllPoints()
            section:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
            section:SetHeight(height)
            y = y + height + SECTION_SPACE
        end
    end
    controls[#controls + 1] = layout
    layout:Refresh()
end

local function RotationShown() return Core.RotationOn(db()) end

local function SetRotation(on)
    if on and db().alerts.glows.on == false then ns.SetSetting("alerts.glows.on", true) end
    ns.SetSetting("timers.barHighlight.on", on)
end

-- wrack switch and help below the glow switch
local function WrackRotationOption(body, glowOn)
    local function KnowsWrack() return Core.HighestKnown(Core.SPELLS.wrack, FamilyKnown) ~= nil end
    local row = CreateFrame("Frame", nil, body)
    row:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    row:SetSize(PAGE_WIDTH, 26)
    local box = GreyedBy(Check(row, 4, 0, Text.SET_SMART_WRACK_ROTATION,
        function() return db().timers.wrackHelper.on ~= false end,
        function(on) ns.SetSetting("timers.wrackHelper.on", on) end, 136), KnowsWrack)
    local spellIcon = box:CreateTexture(nil, "ARTWORK")
    spellIcon:SetSize(16, 16)
    spellIcon:SetPoint("LEFT", box, "RIGHT", 2, 0)
    spellIcon:SetTexture(Plain(C_Spell.GetSpellTexture, Core.SPELLS.wrack[1]))
    box.label:ClearAllPoints()
    box.label:SetPoint("LEFT", spellIcon, "RIGHT", 4, 0)

    local widened = false
    local function ResetWidth(tooltip)
        if not widened then return end
        widened = false
        tooltip:SetMinimumWidth(0, false)
    end
    GameTooltip:HookScript("OnTooltipCleared", ResetWidth)
    GameTooltip:HookScript("OnHide", ResetWidth)
    local info = InfoIcon(row, box.label, Text.SET_SMART_WRACK_ROTATION, function(tooltip)
        ns.Tips.Line(tooltip, Text.HELPER_INTRO)
        ns.Tips.Line(tooltip, " ")
        ns.Tips.Line(tooltip, Text.HELPER_PRESET)
        ns.Tips.Line(tooltip, " ")
        ns.Tips.Line(tooltip, Text.HELPER_SWEATY)
        local known, on = KnowsWrack(), glowOn()
        if not known or not on then
            ns.Tips.Line(tooltip, " ")
            if not known then ns.Tips.Note(tooltip, Text.HELPER_UNKNOWN_NOTE) end
            if not on then ns.Tips.Note(tooltip, Text.HELPER_GLOW_NOTE) end
        end
        tooltip:SetMinimumWidth(340, true)
        widened = true
    end)
    return box, info
end

local function ControlsPage(page)
    local timers = function() return db().timers end
    local control = NewSection(page, Text.SET_CONTROL_TIMERS, function() return timers().controlOn == true end,
        "timers.controlOn", 0)
    InfoIcon(control, control.heading, Text.SET_CONTROL_TIMERS, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_CONTROL_TIMERS)
    end)
    local rows = math.ceil(#Core.FOCUS_SWITCHES / 2)
    local focus = NewSection(page, Text.SET_FOCUS_ON, function() return timers().focusOn == true end,
        "timers.focusOn", rows * 26 + 4)
    InfoIcon(focus, focus.heading, Text.SET_FOCUS_ON, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_CONTROL_FOCUS)
    end)
    for i, key in ipairs(Core.FOCUS_SWITCHES) do
        local name = KeyName(key)
        if key == "fear" then name = string.format(Text.SET_FOCUS_FEAR, name) end
        Check(focus.body, ((i - 1) % 2) * RIGHT_COLUMN, -2 - math.floor((i - 1) / 2) * 26, name,
            function() return timers().focusOff[key] ~= true end,
            function(on) ns.SetSetting("timers.focusOff." .. key, (not on) or nil) end, 118,
            Core.SPELLS[key][1])
    end
    Collapsing(page, 0, { control, focus })
end

local ALERT_TALENTS = {
    shadowTrance = 18094,
    decimation = Core.DECIMATION_TALENT,
    amplifyCurse = Core.SPELLS.amplifyCurse[1],
    demonicCore = 267102,
    backdraft = 196406,
    ruination = 428522,
    fiendishCruelty = 1245633,
    demonicArt = 428514,
    crashingChaos = 417234,
}

local ALERT_SPELLS = {
    decimation = Core.SPELLS.soulFire,
    demonicCore = Core.IsRetail() and Core.SPELLS.demonbolt or nil,
}

local ALERT_TALENT_LISTS = {
    shadowTrance = Core.NIGHTFALL_TALENTS,
    decimation = { Core.DECIMATION_TALENT },
    shadowVulnerability = Core.SHADOW_VULNERABILITY and Core.SHADOW_VULNERABILITY.talent or nil,
    shadowAndFlame = Core.SHADOW_AND_FLAME and Core.SHADOW_AND_FLAME.talent or nil,
}

local ALERT_ICONS = {
    shadowTrance = Core.SHADOW_TRANCE_ID,
    antiFear = Core.SPELLS.fear[1],
    revelation = Core.PROC_BUFFS.revelation and Core.PROC_BUFFS.revelation[1],
    shadowVulnerability = Core.SHADOW_VULNERABILITY and Core.SHADOW_VULNERABILITY.debuff[1],
    shadowAndFlame = Core.SPELLS.conflagrate[1],
    demonicCore = Core.PROC_BUFFS.demonicCore and Core.PROC_BUFFS.demonicCore[1],
    backdraft = Core.PROC_BUFFS.backdraft and Core.PROC_BUFFS.backdraft[1],
    ruination = Core.PROC_BUFFS.ruination and Core.PROC_BUFFS.ruination[1],
    fiendishCruelty = Core.PROC_BUFFS.fiendishCruelty and Core.PROC_BUFFS.fiendishCruelty[1],
    demonicArt = Core.PROC_BUFFS.demonicArt and Core.PROC_BUFFS.demonicArt[1],
    crashingChaos = Core.PROC_BUFFS.crashingChaos and Core.PROC_BUFFS.crashingChaos[1],
}

local function AlertSwitch(page, x, y, key, path, get)
    local talent = ALERT_TALENTS[key]
    local icon = ALERT_ICONS[key] or talent
    local spells = ALERT_SPELLS[key]
    local list = ALERT_TALENT_LISTS[key]
    local function SpellLearned()
        if list and not ns.ProcAlerts.TalentKnown(list) then return false end
        return not spells or Core.HighestKnown(spells, ns.Buttons.IsKnown) ~= nil
    end
    local box = Check(page, x, y, ns.AlertName(key), function() return SpellLearned() and get() end,
        function(on) ns.SetSetting(path, on) end, 118, icon)
    if talent or spells or list then
        GreyedBy(box, function() return SpellLearned() and (not talent or FamilyKnown(talent)) end)
        table.insert(ns.onSpellsChanged, function() box:Refresh() end)
    end
    return box
end

local SOUND_SPELLS = {
    SET_WARN_SOUND = Core.SPELLS.banish[1],
    SET_SOUND_DEMON = Core.SPELLS.enslaveDemon[1],
    SET_SOUND_SOULSTONE = Core.SPELLS.createSoulstone[1],
    SET_SOUND_BREATH = Core.SPELLS.unendingBreath[1],
    SET_SOUND_IMP_SPEECH = Core.SPELLS.imp[1],
}

local function GeneralPage(page)
    local macroHead = Heading(page, Text.SET_FOCUS_MACROS, 0)
    InfoIcon(page, macroHead, Text.SET_FOCUS_MACROS, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_MACROS_BARS)
        ns.Tips.Line(tooltip, " ")
        ns.Tips.Line(tooltip, Text.TIP_MACROS_KEYS)
        ns.Tips.Line(tooltip, " ")
        ns.Tips.Line(tooltip, Text.TIP_MACROS_FOCUS)
    end)
    local petIcons = {}
    for i, key in ipairs(Core.MACRO_ROW) do
        local icon = MacroIcon(page, 2 + MACRO_GAP * (i - 1), -20, key)
        if Core.PET_SPELLS[key] then petIcons[#petIcons + 1] = icon end
    end
    table.insert(ns.onSpellsChanged, function()
        for _, icon in ipairs(petIcons) do icon:Refresh() end
    end)

    Heading(page, Text.SET_HEAD_DISPLAY, -60)
    local off = Core.RoundToStep(Core.ANIM_SPEED_MIN - Core.ANIM_SPEED_STEP, Core.ANIM_SPEED_STEP)
    Slider(page, 5, -88, Text.SET_ANIM_SPEED, off, Core.ANIM_SPEED_MAX, Core.ANIM_SPEED_STEP,
        function()
            if db().animation.on == false then return off end
            return Core.ClampAnimSpeed(db().animation.speed)
        end,
        function(value)
            local on = value >= Core.ANIM_SPEED_MIN
            if on then ns.SetAnimationSpeed(value) end
            ns.SetAnimationsOn(on)
        end, "times", { off = off })
    Check(page, RIGHT_COLUMN, -85, Text.SET_TOOLTIPS, function() return db().tooltips ~= false end,
        function(on) ns.SetSetting("tooltips", on) end)

    Dropdown(page, 4, -121, Text.SET_LANGUAGE, function()
        local auto = string.format(Text.SET_LANGUAGE_AUTO, Core.LanguageName(ns.clientLanguage) or Core.LanguageName("enUS"))
        return Core.LanguageChoices(ns.Locales, auto)
    end, function() return Core.LanguageOrDefault(db().language, ns.Locales) end, function(value)
        if value == db().language then return end
        ns.SetSetting("language", value)
        Window.ConfirmLanguage()
    end, 138)
    local windowSizes = {}
    for i, size in ipairs(Core.WINDOW_SCALES) do
        windowSizes[i] = { size, string.format(Text.SETTINGS_PERCENT_VALUE, size) }
    end
    Dropdown(page, RIGHT_COLUMN, -121, Text.SET_WINDOW_SIZE, windowSizes,
        function() return Core.WindowScaleOrDefault(db().windowScale) end,
        function(value) ns.SetSetting("windowScale", value) end, 138)
    local soundsTop, footerGap, footerHeight, bottomMargin = -168, 10, 62, 25
    local rowHeight, groupGap = 24, 16
    local height = 0
    for _, group in ipairs(Core.SOUND_LIST) do
        height = height + groupGap + math.ceil(#group.entries / 2) * rowHeight
    end
    local available = PAGE_HEIGHT + SETTINGS_EXTRA_HEIGHT + soundsTop - HEAD_ROW - footerGap - footerHeight - bottomMargin
    local sounds = NewSection(page, Text.SET_SOUNDS, ns.SoundsOn, "soundsOn", math.min(height, available), Text.SET_ON)
    sounds:SetPoint("TOPLEFT", page, "TOPLEFT", 0, soundsTop)
    local list = sounds.body
    if height > sounds.bodyHeight then
        local scroll = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 0, 0)
        scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -4, 0)
        list = CreateFrame("Frame", nil, scroll)
        list:SetSize(PAGE_WIDTH - 4, height)
        scroll:SetScrollChild(list)
    end
    local y = 0
    for _, group in ipairs(Core.SOUND_LIST) do
        Label(list, Text[group.title], 4, -y)
        y = y + groupGap
        for i, sound in ipairs(group.entries) do
            local path, label, alert = sound[1], sound[2], sound[3]
            local keys = Core.SplitPath(path)
            local function On()
                local value = db()
                for _, key in ipairs(keys) do value = value[key] end
                return value ~= false
            end
            local x = ((i - 1) % 2) * RIGHT_COLUMN
            local rowY = -y - math.floor((i - 1) / 2) * rowHeight
            local box
            if alert then
                box = AlertSwitch(list, x, rowY, alert, path, On)
            else
                box = Check(list, x, rowY, Text[label], On, function(on) ns.SetSetting(path, on) end, 118,
                    SOUND_SPELLS[label])
            end
            box:SetSize(rowHeight, rowHeight)
        end
        y = y + math.ceil(#group.entries / 2) * rowHeight
    end

    local other = CreateFrame("Frame", nil, page)
    other:SetSize(PAGE_WIDTH, footerHeight)
    other:SetPoint("TOPLEFT", sounds, "BOTTOMLEFT", 0, -footerGap)
    Heading(other, Text.SET_HEAD_OTHER, 0)
    local demo = PushButton(other, 4, -16, Text.SET_DEMO_START, function() ns.SetDemo(not ns.demoData) end,
        138, function() return not InCombat() end)
    local refreshDemo = demo.Refresh
    function demo:Refresh()
        refreshDemo(self)
        self:SetText(ns.demoData and Text.SET_DEMO_STOP or Text.SET_DEMO_START)
    end
    PushButton(other, RIGHT_COLUMN, Core.IsRetail() and -16 or -40, Text.SET_RESET_ALL, function() Window.ConfirmReset() end, 138)
    if not Core.IsRetail() then
        PushButton(other, RIGHT_COLUMN, -16, Text.NEWS_TITLE, function() ns.WhatsNew.Show(true) end, 138,
            function() return ns.WhatsNew and ns.WhatsNew.Available() end)
    end
    PushButton(other, 4, -40, Text.UNLOCK_HEADING, function() Window.OpenEditFrames() end, 138)
    controls[#controls + 1] = { Refresh = function()
        local on = ns.SoundsOn()
        sounds.body:SetShown(on)
        sounds:SetHeight(HEAD_ROW + (on and sounds.bodyHeight or 0))
    end }
end

local function DebuffsPage(page)
    local timers = function() return db().timers end
    local tracker = NewSection(page, Text.SET_DEBUFF_TRACKER, function() return timers().multiOn == true end,
        "timers.multiOn", 0)
    tracker:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    InfoIcon(tracker, tracker.heading, Text.SET_DEBUFF_TRACKER, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_TRACKER_NAMEPLATES)
    end)
    local track = CreateFrame("Frame", nil, page)
    track:SetSize(PAGE_WIDTH, TRACK_HEIGHT + LIST_HELP_ROW + TRACK_NOTE_ROW)
    track:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -(HEAD_ROW + SECTION_SPACE))
    local trackHeading = Heading(track, Text.SET_TRACK, 0)
    InfoIcon(track, trackHeading, Text.SET_TRACK, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_TRACK_DISPLAYS)
    end)
    local help = ListHelp(track, -19)
    local slotNote = Label(track, "", 0, -19 - TRACK_NOTE_ROW, "GameFontDisableSmall")
    controls[#controls + 1] = { Refresh = function()
        local savedTimers = db().timers
        local seen = Core.TrackSlotsSeen(savedTimers)
        local following = select(3, ns.Game.TrackLists())
        if help then help:SetText(following and Text.SET_TRACK_SMART or Text.SET_ORDER_HELP) end
        if following or not seen then
            slotNote:SetText("")
        elseif Core.FEATURES.specTrackList then
            local slot = savedTimers.slot or 1
            local specName = type(C_SpecializationInfo) == "table"
                and select(2, Plain(C_SpecializationInfo.GetSpecializationInfo, slot))
            slotNote:SetText(specName and string.format(Text.SET_TRACK_SPEC, specName)
                or string.format(Text.SET_TRACK_SLOT, slot))
        else
            slotNote:SetText(string.format(Text.SET_TRACK_SLOT, savedTimers.slot or 1))
        end
    end }
    OrderList(track, 0, -22 - LIST_HELP_ROW - TRACK_NOTE_ROW, PAGE_WIDTH - 10, #Core.ENEMY_SLOTS * ROW_HEIGHT, FamilySource())
end

local SMART_ROTATION_URL = "https://www.curseforge.com/wow/addons/smartrotation"
local smartLink

local function ShowSmartLink()
    if not smartLink then
        smartLink = ns.Dialog.New({ name = "NecrosisOGSmartRotationLink", title = Text.SET_SMART_LINK })
        smartLink.yes:Hide()
        smartLink.no:ClearAllPoints()
        smartLink.no:SetPoint("BOTTOM", smartLink.frame, "BOTTOM", 0, 14)
        smartLink.no:SetText(Text.NEWS_CLOSE)
        smartLink.no:SetScript("OnClick", function() smartLink.frame:Hide() end)
        smartLink.text:SetText(IsMacClient and IsMacClient() and Text.NEWS_COPY_MAC or Text.NEWS_COPY)
        smartLink.Fit()
        smartLink.frame:SetHeight(smartLink.frame:GetHeight() + 34)
        local box = CreateFrame("EditBox", nil, smartLink.frame, "InputBoxTemplate")
        box:SetAutoFocus(false)
        box:SetSize(340, 24)
        box:SetPoint("TOP", smartLink.text, "BOTTOM", 0, -5)
        box:SetScript("OnEscapePressed", function() smartLink.frame:Hide() end)
        box:SetScript("OnTextChanged", function(self, userInput)
            if userInput then self:SetText(SMART_ROTATION_URL); self:HighlightText() end
        end)
        smartLink.box = box
        smartLink.frame:HookScript("OnHide", function() box:ClearFocus() end)
    end
    smartLink.frame:Show()
    smartLink.box:SetText(SMART_ROTATION_URL)
    smartLink.box:SetFocus()
    smartLink.box:SetCursorPosition(0)
    smartLink.box:HighlightText()
end

local function SmartRotationInstalled() return ns.SmartRotationInstalled ~= nil and ns.SmartRotationInstalled() end

local function SmartRotationLoaded()
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded
    return type(isLoaded) == "function" and isLoaded("SmartRotation") == true
end

local function UsesSmartRotation() return SmartRotationInstalled() and Core.SmartRotationRuns(db()) end

local function SmartRotationRunning() return SmartRotationLoaded() and ns.smartRotationAnswer ~= false end

local DEBUFFS_PAGE_INDEX = 7
local SWITCH_ROWS = 52

local function RotationPage(page)
    local timers = function() return db().timers end
    local useBox = GreyedBy(Check(page, 0, -2, Text.SET_USE_SMART, UsesSmartRotation,
        function(on) Window.ConfirmSmartRotation(on) end), SmartRotationInstalled)
    local useNote = Label(page, "", 4, -30, "GameFontDisableSmall", false)
    useNote:SetWidth(PAGE_WIDTH - 8)
    local helper = NewSection(page, Text.SET_OWN_ROTATION, RotationShown, SetRotation, 120)
    InfoIcon(helper, helper.heading, Text.SET_OWN_ROTATION, function(tooltip)
        ns.Tips.Line(tooltip, string.format(Text.TIP_ROTATION_ORDER,
            Core.TipHeading(Text.SET_TRACK) .. "|cffffffff",
            "|cffffff00" .. Text.SETTINGS_TAB_DEBUFFS .. "|r|cffffffff"))
        ns.Tips.Line(tooltip, " ")
        ns.Tips.Line(tooltip, Text.TIP_ROTATION_GLOW)
        ns.Tips.Line(tooltip, " ")
        ns.Tips.Fel(tooltip, Text.TIP_ROTATION_CAST)
        ns.Tips.Line(tooltip, " ")
        ns.Tips.Line(tooltip, string.format(Text.TIP_ROTATION_EXAMPLE, SpellName(Core.SPELLS.immolate[1]) or "?"))
        SlotNote(tooltip)
    end)
    local wrackBox, wrackInfo = WrackRotationOption(helper.body, RotationShown)
    local presetOptions = {
        { "relaxed", Text.SET_PRESET_RELAXED },
        { "sweaty", Text.SET_PRESET_SWEATY },
    }
    GreyedBy(Dropdown(helper.body, 80, -36, Text.SET_ROTATION_PRESET, presetOptions,
        function() return Core.PresetKeyOrDefault(timers().preset) end,
        function(value) ns.SetSetting("timers.preset", value) end, 120, nil, 4),
        function()
            return Core.HighestKnown(Core.SPELLS.wrack, FamilyKnown) ~= nil
                and timers().wrackHelper.on ~= false
        end)
    PushButton(helper.body, 4, -70, Text.SET_EDIT_ORDER, function()
        Window.ShowPage(DEBUFFS_PAGE_INDEX)
    end, 138)
    local promo = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    promo:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 4, 66)
    promo:SetWidth(PAGE_WIDTH - 8)
    promo:SetJustifyH("LEFT")
    promo:SetTextColor(0x87 / 255, 0xff / 255, 0xb5 / 255)
    promo:SetText(Text.SET_SMART_RECOMMEND)
    local function OpenSmartRotation()
        Window.Close()
        local open = rawget(_G, "SmartRotation_OpenSettings")
        if type(open) == "function" then
            open()
        elseif type(SlashCmdList) == "table" and type(SlashCmdList.SMARTROTATION) == "function" then
            SlashCmdList.SMARTROTATION("")
        end
    end
    local linkButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    linkButton:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 4, 36)
    linkButton:SetSize(190, 24)
    linkButton:SetText(Text.SET_SMART_LINK)
    if Window.FitButton then Window.FitButton(linkButton) end
    linkButton:SetScript("OnClick", function()
        if SmartRotationRunning() then
            OpenSmartRotation()
        else
            ShowSmartLink()
        end
    end)
    ns.Sounds.Button(linkButton)
    local takeover = CreateFrame("Frame", nil, page)
    takeover:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -SWITCH_ROWS)
    takeover:SetSize(PAGE_WIDTH, 60)
    Label(takeover, Text.SET_ROTATION_TAKEOVER_TITLE, 4, -8, "GameFontNormal")
    local takeoverBody = takeover:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    takeoverBody:SetPoint("TOPLEFT", takeover, "TOPLEFT", 4, -32)
    takeoverBody:SetWidth(PAGE_WIDTH - 8)
    takeoverBody:SetJustifyH("LEFT")
    takeoverBody:SetText(Text.SET_ROTATION_TAKEOVER_BODY)
    controls[#controls + 1] = { Refresh = function()
        local inCharge = ns.SmartRotationInCharge ~= nil and ns.SmartRotationInCharge() == true
        takeover:SetShown(inCharge)
        helper:SetShown(not inCharge)
        if ns.smartRotationAnswer ~= nil and ns.smartRotationAnswer ~= Core.SmartRotationRuns(db()) then
            useNote:SetText(Text.SET_USE_SMART_PENDING)
        elseif SmartRotationInstalled() and db().useSmartRotation ~= false and db().alerts.glows.on == false then
            useNote:SetText(Text.SET_USE_SMART_GLOWS)
        elseif SmartRotationLoaded() and UsesSmartRotation() and not inCharge then
            useNote:SetText(Text.SET_USE_SMART_DISABLED)
        else
            useNote:SetText("")
        end
        promo:SetShown(not inCharge)
        linkButton:SetText(SmartRotationRunning() and Text.SET_SMART_OPEN
            or SmartRotationInstalled() and Text.SET_SMART_PAGE or Text.SET_SMART_LINK)
        if Window.FitButton then Window.FitButton(linkButton) end
    end }
    table.insert(ns.onSpellsChanged, function()
        wrackBox:Refresh()
        ns.Tips.Redraw(wrackInfo)
    end)
    Collapsing(page, SWITCH_ROWS, { helper })
end

local ALERT_ROW = 26

local function AlertsPage(tab)
    local alertBar = NewSection(tab, Text.SET_PROC_BAR, function() return db().procBar.on ~= false end,
        "procBar.on", math.ceil(#Core.ALERT_KEYS / 2) * ALERT_ROW)
    for i, key in ipairs(Core.ALERT_KEYS) do
        local column, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local field = key .. "On"
        AlertSwitch(alertBar.body, column * RIGHT_COLUMN, -row * ALERT_ROW, key, "alerts." .. field,
            function() return db().alerts[field] ~= false end)
    end

    SlotInfo(alertBar, alertBar.heading, Text.SET_PROC_BAR)

    local bodyHeight = Core.FEATURES.smartRotation and 156 or 84
    local glows = NewSection(tab, Text.SET_ACTION_BAR_GLOWS, function() return db().alerts.glows.on ~= false end,
        "alerts.glows.on", bodyHeight)
    SlotInfo(glows, glows.heading, Text.SET_ACTION_BAR_GLOWS)
    local rotationLabel = Core.FEATURES.smartRotation and Text.SETTINGS_TAB_ROTATION or Text.SET_MISSING_DOT_GLOW
    local rotationIcon = Core.SPELLS.lifeTap[1] or Core.SPELLS.corruption[1]
    Check(glows.body, 0, 0, rotationLabel, function() return db().timers.barHighlight.on ~= false end,
        SetRotation, 118, rotationIcon)
    if Core.FEATURES.smartRotation then
        for i, key in ipairs({ "shadowTrance", "decimation" }) do
            AlertSwitch(glows.body, (i - 1) * RIGHT_COLUMN, -26, key, "alerts.glows." .. key,
                function() return db().alerts.glows[key] ~= false end)
        end
    end
    local thresholds = {}
    for i, percent in ipairs(Core.SACRIFICE_THRESHOLDS) do
        thresholds[i] = { percent, string.format(Text.SET_SACRIFICE_AT, percent) }
    end
    local function healthRow(key, label, condition, y)
        local on = function() return db().alerts[key .. "On"] ~= false end
        Check(glows.body, 0, y, label, on, function(value) ns.SetSetting("alerts." .. key .. "On", value) end,
            nil, Core.SPELLS[key][1])
        local conditionLabel = Label(glows.body, condition, 28, y - 28, "GameFontHighlightSmall", false)
        conditionLabel:SetWidth(175)
        GreyLabel(conditionLabel, on)
        local setting = key .. "At"
        GreyedBy(Dropdown(glows.body, 210, y - 21, nil, thresholds,
            function() return Core.SacrificeThresholdOrDefault(db().alerts[setting], Core.DEFAULTS.alerts[setting]) end,
            function(value) ns.SetSetting("alerts." .. setting, value) end, PAGE_WIDTH - 210), on)
    end
    if #(Core.SPELLS.sacrifice or {}) > 0 then
        healthRow("sacrifice", Text.SET_SACRIFICE_GLOW, Text.SET_SACRIFICE_HEALTH, -54)
    end
    healthRow("healthFunnel", SpellName(Core.SPELLS.healthFunnel[1]) or Text.SET_HEALTH_FUNNEL_GLOW,
        Text.SET_HEALTH_FUNNEL_HEALTH, Core.FEATURES.smartRotation and -105 or -30)
    Collapsing(tab, 0, { alertBar, glows })
end

local function FoodInfo(page, after, title)
    local function Name(item)
        local name = Plain(C_Item and C_Item.GetItemNameByID, item)
        if not name and C_Item then C_Item.RequestLoadItemDataByID(item) end
        return name
    end
    local icon = InfoIcon(page, after, title, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_FOOD_LIST)
        for _, food in ipairs(Core.CONSUMABLES.food) do
            ns.Tips.Pair(tooltip, Name(food.item) or "...", string.format(Text.EFFECT_SPELL_DAMAGE, food.damage))
        end
        ns.Tips.Note(tooltip, ns.Controls.ConsumableNote())
    end)
    for _, food in ipairs(Core.CONSUMABLES.food) do Name(food.item) end
    icon:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    icon:SetScript("OnEvent", function(self, _, _, loaded)
        if loaded == true then ns.Tips.Redraw(self) end
    end)
    return icon
end

local function PickerArrow(page, onClick)
    local arrow = CreateFrame("Button", nil, page)
    arrow:SetSize(22, 22)
    arrow:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    arrow:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
    arrow:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    arrow:SetScript("OnClick", onClick)
    ns.Sounds.Button(arrow)
    return arrow
end

local function RemindersPage(tab)
    local isRetailSac = #(Core.SPELLS.grimoireOfSacrifice or {}) > 0
    local keys = isRetailSac
        and { "healthstone", "demon", "soulstone", "unendingBreath", "food", "flask", "sacrifice" }
        or { "armour", "shards", "unendingBreath", "detectInvisibility", "healthstone", "soulstone", "weaponStone",
            "weaponOil", "flask", "elixir", "food", "demon", "sacrifice", "soulLink" }
    local rowsHeight = 36 + math.ceil(#keys / 2) * 26 + (isRetailSac and 0 or 56)
    local section = NewSection(tab, Text.SETTINGS_TAB_REMINDERS, function() return db().reminderBar.on ~= false end,
        "reminderBar.on", rowsHeight)
    InfoIcon(section, section.heading, Text.SETTINGS_TAB_REMINDERS, function(tooltip)
        ns.Tips.Line(tooltip, string.format(Text.TIP_REMINDER_SNOOZE, Core.REMINDER_DISMISS_SECONDS / 60))
        SlotNote(tooltip)
    end)
    local reminders = section.body
    reminders:HookScript("OnHide", function() if ns.ConsumableWindow then ns.ConsumableWindow.Hide() end end)
    Check(reminders, 0, 0, Text.SET_SAFE_NARROW, function() return db().reminderBar.hideInCities end,
        function(on) ns.SetSetting("reminderBar.hideInCities", on) end)
    for i, key in ipairs(keys) do
        if key then
            local def = Core.CONTROL_BUTTONS[key]
            local id = def.icon or (def.spells[1] and Core.SPELLS[def.spells[#def.spells]][1])
            local name = def.label and Text[def.label] or SpellName(id) or key
            local x, y = ((i - 1) % 2) * RIGHT_COLUMN, -26 - math.floor((i - 1) / 2) * 26
            local box = Check(reminders, x, y, name, function() return db().controlButtons[key].on ~= false end,
                function(on) ns.SetSetting("controlButtons." .. key .. ".on", on) end, 98)
            local icon = box:CreateTexture(nil, "ARTWORK")
            icon:SetSize(16, 16)
            icon:SetPoint("LEFT", box, "RIGHT", 2, 0)
            if key == "shards" then
                icon:SetTexture(Core.SOUL_SHARD_ICON)
            elseif def.iconItem then
                icon:SetTexture(C_Item and Plain(C_Item.GetItemIconByID, def.iconItem))
            else
                local demonIconId = key == "demon" and (Core.SPELLS.senseDemons[1] or Core.SPELLS.imp[1]) or id
                icon:SetTexture(Plain(C_Spell.GetSpellTexture, demonIconId))
            end
            box.label:ClearAllPoints()
            box.label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
            if key == "sacrifice" or key == "soulLink" then
                GreyedBy(box, function() return ns.Buttons.IsKnown(id) end)
            end
            local after
            if Core.TRACKED and Core.TRACKED[def.use] and ns.ConsumableWindow then
                after = PickerArrow(reminders, function() ns.ConsumableWindow.Toggle(def.use, tab:GetParent()) end)
            elseif def.use == "food" and Core.CONSUMABLES then
                after = FoodInfo(reminders, box.label, name)
            elseif def.raidOnly then
                after = InfoIcon(reminders, box.label, name, function(tooltip)
                    ns.Tips.Line(tooltip, def.beforeBoss and ns.Controls.ConsumableNote() or Text.REMINDER_RAID_ONLY_NOTE)
                end)
            end
            if after then
                after:ClearAllPoints()
                after:SetPoint("LEFT", box.label, "LEFT", (box.label.GetStringWidth and box.label:GetStringWidth() or 0) + 4, 0)
            end
        end
    end
    if not isRetailSac then
        local function demons(list)
            for _, key in ipairs(Core.DEMON_SUMMON_KEYS) do
                local id = Core.HighestKnown(Core.SPELLS[key], ns.Buttons.IsKnown)
                if id then list[#list + 1] = { key, Text["SET_DEMON_" .. string.upper(key)] } end
            end
            return list
        end
        local function choices()
            return demons({ { "off", Text.SET_DEMON_OFF }, { "", Text.SET_DEMON_AUTOMATIC } })
        end
        local presets = Section(reminders, function() return db().controlButtons.sacrifice.on ~= false end)
        local dropdownY = -30 - math.ceil(#keys / 2) * 26
        local function Pact() return ns.Buttons.IsKnown(Core.SPELLS.demonicPact[1]) end
        local function ShownWith(dropdown, pact)
            local refresh = dropdown.Refresh
            function dropdown:Refresh()
                refresh(self)
                local shown = (Pact() == true) == pact
                self:SetShown(shown)
                self.pageLabel:SetShown(shown)
            end
        end
        for i, field in ipairs({ "preferred", "keep" }) do
            local label = field == "preferred" and Text.SET_SACRIFICE_PREFERRED or Text.SET_SACRIFICE_KEEP
            local dropdown = GreyedBy(Dropdown(presets, (i - 1) * RIGHT_COLUMN, dropdownY, label, choices,
                function() return db().controlButtons.sacrifice[field] end,
                function(key) ns.SetSetting("controlButtons.sacrifice." .. field, key) end, 136),
                function() return ns.Buttons.IsKnown(Core.SPELLS.demonicSacrifice[1]) end)
            ShownWith(dropdown, true)
        end
        local remind = GreyedBy(Dropdown(presets, 0, dropdownY, Text.SET_SACRIFICE_REMIND,
            function() return demons({ { "", Text.SET_DEMON_AUTOMATIC } }) end,
            function()
                local saved = db().controlButtons.sacrifice.remind
                return saved == "default" and "" or saved
            end,
            function(key) ns.SetSetting("controlButtons.sacrifice.remind", key) end, 136),
            function() return ns.Buttons.IsKnown(Core.SPELLS.demonicSacrifice[1]) end)
        ShownWith(remind, false)
    end
    table.insert(ns.onSpellsChanged, function() Window.Refresh() end)
    Collapsing(tab, 0, { section })
end

-- tall box for emote or line text
local function SpeechBox(page, x, y, height, get, set)
    local holder = CreateFrame("Frame", nil, page)
    holder:SetSize(PAGE_WIDTH - 5, height)
    holder:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    local background = holder:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.5)
    local box = CreateFrame("EditBox", nil, holder)
    box:SetMultiLine(true)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetWidth(PAGE_WIDTH - 17)
    box:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -6)
    box:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -6, 6)
    box:SetAutoFocus(false)
    box:SetMaxLetters(Core.SPEECH_LETTERS)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() box:SetFocus() end)
    local function Save(self)
        local text = string.gsub(self:GetText(), "[\r\n]+", " ")
        if text ~= get() then Changed(set)(text) end
    end
    box:SetScript("OnEnterPressed", function(self)
        Save(self)
        self:ClearFocus()
    end)
    local shown = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    shown:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -6)
    shown:SetWidth(PAGE_WIDTH - 17)
    shown:SetJustifyH("LEFT")
    shown:SetJustifyV("TOP")
    -- text count over the box, count live when type
    local count = holder:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    count:SetPoint("BOTTOMRIGHT", holder, "TOPRIGHT", 0, 2)
    count:SetJustifyH("RIGHT")
    local function Count(text)
        local length = Core.TextLength(text)
        count:SetText(string.format(Text.SET_SPEECH_COUNT, length, Core.SPEECH_LETTERS))
        local colour = length >= Core.SPEECH_LETTERS and RED_FONT or GREY_FONT
        count:SetTextColor(colour[1], colour[2], colour[3])
    end
    box:SetScript("OnTextChanged", function(self) Count(self:GetText()) end)
    box:SetTextColor(0, 0, 0, 0)
    box:SetScript("OnEditFocusGained", function(self)
        self:SetTextColor(1, 1, 1, 1)
        shown:Hide()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        Save(self)
        self:SetTextColor(0, 0, 0, 0)
        shown:SetText(Core.ColourTags(get()))
        shown:Show()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(get())
        self:SetCursorPosition(0)
        self:ClearFocus()
    end)
    function holder:Refresh()
        if box:HasFocus() then return end
        box:SetText(get())
        box:SetCursorPosition(0)
        shown:SetText(Core.ColourTags(get()))
        Count(get())
    end
    holder.box, holder.count = box, count
    controls[#controls + 1] = holder
    return holder
end

local selectedSubject = Core.SPEECH_SUBJECTS[1]
local selectedPreset = {}

local function SubjectName(subject)
    if subject == "soulstone" then return Text.SET_BUTTON_SOULSTONE end
    if subject == "hearthstone" then return Text.HEARTHSTONE end
    if subject == "mount" then return Text.SET_BUTTON_MOUNT end
    return SpellName(Core.SPELLS[subject][1]) or subject
end

local function Presets() return Core.SpeechSets(selectedSubject, db().speech.sets, Text) end

-- preset shown now, 0 if subject has none
local function CurrentPreset()
    local count = #Presets()
    return math.min(selectedPreset[selectedSubject] or 1, count)
end

local function SpeechPage(page)
    local speechOn = function() return db().speech.on == true end
    local subjectOn = function() return db().speech.off[selectedSubject] ~= true end
    local speech = NewSection(page, Text.SETTINGS_TAB_SPEECH, speechOn, "speech.on", 362, Text.SET_SPEECH_ON)
    speech:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    speech:SetHeight(HEAD_ROW + speech.bodyHeight)
    InfoIcon(speech, speech.heading, Text.SETTINGS_TAB_SPEECH, function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_SPEECH_PRESETS)
        ns.Tips.Line(tooltip, Text.TIP_SPEECH_NAMES)
    end)
    local rest = speech.body
    local channels = { { "SAY", Text.SET_CHANNEL_SAY }, { "YELL", Text.SET_CHANNEL_YELL }, { "PARTY", Text.SET_CHANNEL_PARTY } }
    local channelList = Dropdown(rest, 0, 0, Text.SET_SPEECH_CHANNEL, channels, function()
        return Core.SPEECH_FIXED_CHANNELS[selectedSubject] or db().speech.channel
    end, function(value) ns.SetSetting("speech.channel", value) end, 138)

    local subjects = {}
    for i, subject in ipairs(Core.SPEECH_SUBJECTS) do subjects[i] = { subject, SubjectName(subject) } end
    local subjectList = Dropdown(rest, 0, -46, Text.SET_SPEECH_SUBJECT, subjects, function() return selectedSubject end,
        function(value) selectedSubject = value end, 138)
    local ritualInfo = InfoIcon(rest, subjectList.pageLabel, SubjectName("ritualOfSummoning"), function(tooltip)
        ns.Tips.Line(tooltip, Text.TIP_SPEECH_RITUAL)
    end)
    local sayInfo = InfoIcon(rest, subjectList.pageLabel, function() return SubjectName(selectedSubject) end,
        function(tooltip) ns.Tips.Line(tooltip, Text.TIP_SPEECH_SAY) end)
    Check(rest, RIGHT_COLUMN, -59, Text.SET_SPEECH_SUBJECT_ON, subjectOn, function(on)
        ns.SetSetting("speech.off." .. selectedSubject, (not on) or nil)
    end)
    controls[#controls + 1] = { Refresh = function()
        local on = speechOn()
        rest:SetShown(on)
        speech:SetHeight(HEAD_ROW + (on and speech.bodyHeight or 0))
        ritualInfo:SetShown(selectedSubject == "ritualOfSummoning")
        sayInfo:SetShown(Core.SPEECH_FIXED_CHANNELS[selectedSubject] == "SAY")
        local locked = Core.SPEECH_FIXED_CHANNELS[selectedSubject] ~= nil
        channelList:SetEnabled(not locked)
        channelList:SetAlpha(locked and 0.5 or 1)
        channelList.pageLabel:SetAlpha(locked and 0.5 or 1)
    end }
    local lines = Section(rest, subjectOn)

    local PRESET_TOP = -94
    Dropdown(lines, 0, PRESET_TOP, Text.SET_SPEECH_PRESET, function()
        local options = {}
        for i, set in ipairs(Presets()) do
            options[i] = { i, string.format(Text.SET_SPEECH_PRESET_NAME, i,
                Core.ColourTags(Core.PresetName(set, 40, Text.SET_SPEECH_EMPTY))) }
        end
        return options
    end, CurrentPreset, function(value) selectedPreset[selectedSubject] = value end, nil, 10)
    PushButton(lines, 158, PRESET_TOP - 14, Text.SET_SPEECH_ADD, function()
        local index = ns.Speech.AddSet(selectedSubject)
        if index then
            selectedPreset[selectedSubject] = index
        end
    end, 62,
        function() return #Presets() < Core.SPEECH_MAX end)
    PushButton(lines, 224, PRESET_TOP - 14, Text.SET_SPEECH_DELETE, function()
        local subject, index = selectedSubject, CurrentPreset()
        local preset = Presets()[index]
        if not preset then return end
        local emote, line = preset.emote, preset.line
        local function Delete()
            local current = Core.SpeechSets(subject, db().speech.sets, Text)[index]
            if not current or current.emote ~= emote or current.line ~= line then return end
            ns.Speech.DeleteSet(subject, index)
        end
        if emote ~= "" or line ~= "" then
            Confirm("deleteSpeech", Text.SET_SPEECH_DELETE_CONFIRM, Text.SET_SPEECH_DELETE, function()
                Delete()
                RefreshAll()
            end, SubjectName(subject))
        else
            Delete()
        end
    end, 62, function() return CurrentPreset() > 0 end)

    local boxes = Section(lines, function() return CurrentPreset() > 0 end)
    Label(boxes, Text.SET_SPEECH_EMOTE, 0, PRESET_TOP - 44)
    SpeechBox(boxes, 0, PRESET_TOP - 58, 78, function()
        local set = Presets()[CurrentPreset()]
        return set and set.emote or ""
    end, function(text) ns.Speech.SetText(selectedSubject, CurrentPreset(), "emote", text) end)
    Label(boxes, Text.SET_SPEECH_LINE, 0, PRESET_TOP - 144)
    SpeechBox(boxes, 0, PRESET_TOP - 158, 78, function()
        local set = Presets()[CurrentPreset()]
        return set and set.line or ""
    end, function(text) ns.Speech.SetText(selectedSubject, CurrentPreset(), "line", text) end)

    PushButton(lines, 4, PRESET_TOP - 244, Text.SET_SPEECH_RESTORE, function()
        local subject = selectedSubject
        Confirm("speech", Text.SET_SPEECH_RESTORE_CONFIRM, Text.SET_SPEECH_RESTORE_YES, function()
            ns.Speech.Restore(subject)
            selectedPreset[subject] = 1
            RefreshAll()
        end, SubjectName(subject))
    end)
end

function Window.NewSummonOptions(page, width)
    local panelWidth = width or PAGE_WIDTH
    local function CheckSetting(x, y, label, path, get, labelWidth)
        Check(page, x, y, label, get, function(value)
            ns.SetSetting("summon." .. path, value)
        end, labelWidth or (panelWidth - x - 30)):Refresh()
    end
    Heading(page, Text.SET_SUMMON_WINDOW, 0)
    CheckSetting(0, -18, Text.SET_SUMMON_AUTO_OPEN, "autoOpen", function() return db().summon.autoOpen end)
    Heading(page, Text.SET_SUMMON_LISTEN, -46)
    local wordsTop
    if panelWidth < 250 then
        CheckSetting(0, -60, Text.SET_SUMMON_LISTEN_GROUP, "listen.group", function() return db().summon.listen.group end)
        CheckSetting(0, -82, Text.SET_SUMMON_LISTEN_WHISPER, "listen.whisper", function() return db().summon.listen.whisper end)
        wordsTop = -112
    else
        CheckSetting(0, -58, Text.SET_SUMMON_LISTEN_GROUP, "listen.group", function() return db().summon.listen.group end, 123)
        CheckSetting(155, -58, Text.SET_SUMMON_LISTEN_WHISPER, "listen.whisper", function() return db().summon.listen.whisper end)
        wordsTop = -88
    end

    Heading(page, Text.SET_SUMMON_WORDS, wordsTop)
    Label(page, Text.SET_SUMMON_WORDS_HELP, 0, wordsTop - 16, "GameFontHighlightSmall", panelWidth)
    local boxWidth = panelWidth - 28
    local scroll = CreateFrame("ScrollFrame", "NecrosisOGSummonWordsScroll", page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 2, wordsTop - 38)
    scroll:SetSize(boxWidth, 52)
    local background = scroll:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.5)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetSize(boxWidth, 52)
    scroll:SetScrollChild(box)
    scroll:SetScript("OnMouseDown", function() box:SetFocus() end)
    ScrollingEdit_OnLoad(box)
    box:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged)
    box:SetScript("OnTextChanged", function(self) ScrollingEdit_OnTextChanged(self, scroll) end)
    box:SetScript("OnUpdate", ScrollingEdit_OnUpdate)
    box:SetText(db().summon.requestWords)
    box:SetCursorPosition(0)
    box:SetScript("OnEditFocusLost", function(self)
        local words = table.concat(Core.SummonWords(self:GetText()), "\n")
        if words ~= db().summon.requestWords then ns.SetSetting("summon.requestWords", words) end
        if self:GetText() ~= words then self:SetText(words) end
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(db().summon.requestWords)
        self:ClearFocus()
    end)
    page:SetScript("OnHide", function() box:ClearFocus() end)
    return -(wordsTop - 38 - 52)
end

local PAGES = {
    { "SETTINGS_TAB_GENERAL", "Ability_Creature_Cursed_03", GeneralPage, "general" },
    { "SETTINGS_TAB_SPHERE", "INV_Misc_Gem_Amethyst_02", SpherePage, "sphere" },
    { "SETTINGS_TAB_BUTTONS", "Trade_Engineering", ButtonsPage, "buttons" },
    { "SETTINGS_TAB_MENUS", "INV_Misc_Book_01", MenusPage, "menus" },
    { "SETTINGS_TAB_ALERTS", "INV_Misc_Bell_01", AlertsPage, "alerts" },
    { "SETTINGS_TAB_REMINDERS", "INV_Misc_PocketWatch_01", RemindersPage, "reminders" },
    { "SETTINGS_TAB_DEBUFFS", Core.SPELLS.baneOfAgony[1] or Core.SPELLS.agony[1], DebuffsPage, "debuffs" },
}
if Core.FEATURES.smartRotation then
    PAGES[#PAGES + 1] = { "SETTINGS_TAB_ROTATION", Core.SPELLS.lifeTap[1], RotationPage, "rotation" }
end

PAGES[#PAGES + 1] = { "SETTINGS_TAB_CONTROLS", "Spell_Shadow_Cripple", ControlsPage, "controls" }
PAGES[#PAGES + 1] = { "SETTINGS_TAB_SPEECH", "ability_warrior_rallyingcry", SpeechPage, "speech" }

local PAGE_BY_KEY = {}
for i, def in ipairs(PAGES) do PAGE_BY_KEY[def[4]] = i end

local PAGE_PREVIEW = {
    sphere = "sphere",
    buttons = "buttons",
    menus = "menus",
    alerts = "alerts",
    reminders = "reminders",
    debuffs = "debuffs",
    controls = "controls",
}

local TAB_POPOUT = {
    sphere = "sphere",
    alerts = "alertBar",
    reminders = "reminderBar",
    debuffs = "targetReminder",
    controls = function()
        local timers = db().timers
        return (timers and timers.controlOn == true) and "multi" or "focus"
    end,
}

local PAGE_FLASH = {
    sphere = {
        prefixes = { "sphere", "skin", "buttons.autoDestroy", "buttons.shardLimit" },
        flash = function() if ns.Sphere and ns.Sphere.EditFlash then ns.Sphere.EditFlash() end end,
    },
    buttons = {
        prefixes = { "buttons.free", "buttons.places", "buttons.ringOrder", "buttons.show",
            "sphere.autoHide", "sphere.buttonSize", "sphere.rotation", "sphere.spacing", "sphere.distance" },
        flash = function() if ns.Buttons and ns.Buttons.EditFlash then ns.Buttons.EditFlash() end end,
    },
    menus = {
        prefixes = { "buttons.menuCloses", "buttons.menuDirection", "buttons.menuOffset",
            "buttons.menuOrder", "buttons.menuOff" },
        flash = function() if ns.Menus and ns.Menus.EditFlash then ns.Menus.EditFlash(selectedMenu) end end,
    },
}

local movedAside = false

local function FrameRect(target)
    if not target then return nil end
    if target.IsVisible and not target:IsVisible() then return nil end
    if target.IsShown and not target:IsShown() then return nil end
    local scale = (target.GetEffectiveScale and target:GetEffectiveScale() or 1)
        / (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1)
    if target.GetRect then
        local left, bottom, width, height = target:GetRect()
        if Core.IsNumber(left) and Core.IsNumber(bottom) and Core.IsNumber(width) and Core.IsNumber(height)
            and width > 0 and height > 0 then
            return { left = left * scale, right = (left + width) * scale,
                bottom = bottom * scale, top = (bottom + height) * scale }
        end
    end
    local left = target.GetLeft and target:GetLeft()
    local right = target.GetRight and target:GetRight()
    local bottom = target.GetBottom and target:GetBottom()
    local top = target.GetTop and target:GetTop()
    if Core.IsNumber(left) and Core.IsNumber(right) and Core.IsNumber(bottom) and Core.IsNumber(top) then
        return { left = left * scale, right = right * scale, bottom = bottom * scale, top = top * scale }
    end
    return nil
end

local function AddAvoid(avoid, target)
    local rect = FrameRect(target)
    if rect then avoid[#avoid + 1] = rect end
end

local function AddAvoidBar(avoid, bar)
    if not bar then return end
    AddAvoid(avoid, bar.outline)
    AddAvoid(avoid, bar.tabHighlight)
    for _, item in ipairs(bar.items or {}) do AddAvoid(avoid, item.face) end
end

local function PreviewAvoidRects()
    local avoid = {}
    local popoutKey = ns.FramePopout and ns.FramePopout.Current and ns.FramePopout.Current()
    local key = (popoutKey and ns.FramePopout.PreviewScope and ns.FramePopout.PreviewScope())
        or (PAGES[current] and PAGES[current][4])
    if key == "sphere" then
        AddAvoid(avoid, ns.Sphere and ns.Sphere.Frame and ns.Sphere.Frame())
    elseif key == "buttons" then
        AddAvoid(avoid, ns.Sphere and ns.Sphere.Frame and ns.Sphere.Frame())
        if ns.Buttons and ns.Buttons.SlotFrame then
            for _, slot in ipairs(Core.BUTTON_SLOTS) do AddAvoid(avoid, ns.Buttons.SlotFrame(slot)) end
        end
    elseif key == "menus" then
        AddAvoid(avoid, ns.Sphere and ns.Sphere.Frame and ns.Sphere.Frame())
        if ns.Buttons and ns.Buttons.SlotFrame then AddAvoid(avoid, ns.Buttons.SlotFrame(selectedMenu)) end
        local state = ns.Menus and ns.Menus.State and ns.Menus.State(selectedMenu)
        if state then
            for _, item in ipairs(state.items or {}) do AddAvoid(avoid, item) end
            AddAvoid(avoid, state.windowItem)
            AddAvoid(avoid, state.switchItem)
        end
    elseif key == "alerts" then
        AddAvoidBar(avoid, ns.ProcAlerts and ns.ProcAlerts.Bar and ns.ProcAlerts.Bar())
    elseif key == "reminders" then
        AddAvoidBar(avoid, ns.Controls and ns.Controls.Bar and ns.Controls.Bar())
    elseif key == "debuffs" then
        AddAvoid(avoid, ns.Debuffs and ns.Debuffs.Frame and ns.Debuffs.Frame())
        local lists = ns.Debuffs and ns.Debuffs.Lists and ns.Debuffs.Lists()
        if lists and lists.multi then
            for _, line in ipairs(lists.multi.demoLines or {}) do AddAvoid(avoid, line) end
        end
        AddAvoid(avoid, ns.TargetDebuffs and ns.TargetDebuffs.Frame and ns.TargetDebuffs.Frame())
        AddAvoid(avoid, ns.MissingDebuffs and ns.MissingDebuffs.TargetFrame and ns.MissingDebuffs.TargetFrame())
    elseif key == "controls" then
        local lists = ns.Debuffs and ns.Debuffs.Lists and ns.Debuffs.Lists()
        if lists and lists.focus then AddAvoid(avoid, lists.focus.frame) end
        AddAvoid(avoid, ns.Debuffs and ns.Debuffs.Frame and ns.Debuffs.Frame())
        for _, row in ipairs(ns.Timers and ns.Timers.Rows and ns.Timers.Rows() or {}) do AddAvoid(avoid, row) end
    end
    AddAvoid(avoid, ns.FramePopout and ns.FramePopout.Frame and ns.FramePopout.Frame())
    AddAvoid(avoid, ns.UnlockPanel and ns.UnlockPanel.Frame and ns.UnlockPanel.Frame())
    return avoid
end

function Window.MoveAside()
    if not (frame and frame:IsShown()) or InCombat() then return end
    local avoid = PreviewAvoidRects()
    if #avoid == 0 then return end
    local winRect = FrameRect(frame)
    local sw = UIParent and UIParent.GetWidth and UIParent:GetWidth()
    local sh = UIParent and UIParent.GetHeight and UIParent:GetHeight()
    if not (winRect and Core.IsNumber(sw) and Core.IsNumber(sh) and sw > 0 and sh > 0) then return end
    local left, top, moved = Core.AsidePlace(winRect, avoid, { width = sw, height = sh })
    if not moved then return end
    local scale = (frame.GetEffectiveScale and frame:GetEffectiveScale() or 1)
        / (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale)
    movedAside = true
end

local function SyncPreview()
    local popoutScope = ns.FramePopout and ns.FramePopout.PreviewScope and ns.FramePopout.PreviewScope()
    local key = PAGES[current] and PAGES[current][4]
    local scope = popoutScope or (frame and frame:IsShown() and PAGE_PREVIEW[key]) or nil
    if ns.SetPreview then ns.SetPreview(scope) end
    if scope == "menus" and ns.preview == "menus" and ns.Menus and ns.Menus.Preview then
        ns.Menus.Preview(selectedMenu)
    end
end

Window.SyncPreview = SyncPreview
Window.CurrentTabKey = function() return PAGES[current] and PAGES[current][4] end

function Window.ShowPage(index)
    current = index
    for i, page in ipairs(pages) do
        page:SetShown(i == index)
        tabs[i]:SetChecked(i == index)
    end
    pageTitle:SetText(Text[PAGES[index][1]])
    if frame and frame:IsShown() then
        ns.Used("use.tab." .. PAGES[index][4], true)
        SyncPreview()
        Window.MoveAside()
    end
end

local function SavePlace()
    local point, _, relativePoint, x, y = frame:GetPoint()
    local saved = ns.db.settingsWindow
    saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
end

local function LockTooltip(tooltip)
    local locked = db().locked
    ns.Tips.Title(tooltip, locked and Text.LOCK_LOCKED or Text.LOCK_UNLOCKED)
    ns.Tips.Line(tooltip, locked and Text.LOCK_TIP_LOCKED or Text.LOCK_TIP_UNLOCKED)
    if ns.editMode then return ns.Tips.Note(tooltip, Text.LOCK_EDIT_MODE_NOTE) end
    ns.Tips.Click(tooltip, "any", locked and Text.ACT_UNLOCK or Text.ACT_LOCK)
end

CreateLockButton = function()
    local button = CreateFrame("Button", "NecrosisOGLockButton", frame, "UIPanelButtonTemplate")
    button:SetSize(60, 18)
    button:SetPoint("BOTTOMRIGHT", frame, "TOPLEFT", 336, -73)
    FitButton(button, 120)
    button:SetScript("OnClick", function(self)
        local unlocking = db().locked == true
        local key = PAGES[current] and PAGES[current][4]
        local entry = unlocking and key and TAB_POPOUT[key]
        local popout = type(entry) == "function" and entry() or entry
        if popout and ns.UnlockPanel and ns.UnlockPanel.KeepSettingsOnOpen then
            ns.UnlockPanel.KeepSettingsOnOpen(true)
        end
        Changed(SetLocked)(not unlocking)
        if unlocking then ns.Used("use.editFrames", true) end
        if ns.UnlockPanel and ns.UnlockPanel.KeepSettingsOnOpen then
            ns.UnlockPanel.KeepSettingsOnOpen(false)
        end
        if popout and not InCombat() and ns.FramePopout and ns.FramePopout.Open then
            ns.FramePopout.Open(popout, nil, key)
        end
        if frame and frame:IsShown() and ns.WindowStack then
            ns.WindowStack.BringToFront(frame)
        end
        ns.Tips.Redraw(self)
    end)
    ns.Sounds.Button(button)
    ns.Tips.Attach(button, LockTooltip, "ANCHOR_RIGHT", true)
    function button:Refresh()
        self:SetText(db().locked and Text.LOCK_BUTTON_UNLOCK or Text.LOCK_BUTTON_LOCK)
        self:SetEnabled(not ns.editMode)
    end
    controls[#controls + 1] = button
    return button
end

local function GuideTooltip(tooltip)
    ns.Tips.Title(tooltip, Text.SET_WELCOME_GUIDE)
end

CreateGuideButton = function()
    local button = CreateFrame("Button", "NecrosisOGGuideButton", frame, "UIPanelButtonTemplate")
    button:SetSize(20, 18)
    button:SetPoint("RIGHT", frame, "TOPRIGHT", -64, -24)
    button:SetText("?")
    button:SetScript("OnClick", function()
        Window.Close()
        ns.Welcome.Show(true)
    end)
    ns.Sounds.Button(button)
    ns.Tips.Attach(button, GuideTooltip, "ANCHOR_RIGHT", true)
    return button
end

-- old stone window look for new frame
function Window.ClassicFrame(window, titleText, secure, extraHeight)
    extraHeight = extraHeight or 0
    Window.TrackScale(window, secure)
    window:SetSize(WIDTH, HEIGHT + extraHeight)
    window:SetFrameStrata("FULLSCREEN_DIALOG")
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    if window.SetHitRectInsets then window:SetHitRectInsets(0, 30, 0, 70) end
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    if ns.WindowStack then ns.WindowStack.Register(window, "window") end

    local corners = { { "TopLeft", "TOPLEFT", 256 }, { "TopRight", "TOPRIGHT", 128 },
        { "BottomLeft", "BOTTOMLEFT", 256 }, { "BottomRight", "BOTTOMRIGHT", 128 } }
    for _, corner in ipairs(corners) do
        local texture = window:CreateTexture(nil, "BORDER")
        local height = corner[2]:find("^BOTTOM") and 256 + extraHeight or 256
        texture:SetSize(corner[3], height)
        texture:SetTexture(WINDOW_ART .. corner[1])
        texture:SetPoint(corner[2])
    end
    local portrait = window:CreateTexture(nil, "BACKGROUND", nil, 1)
    local PORTRAIT_X, PORTRAIT_Y = 37, -36
    local disc = window:CreateTexture(nil, "BACKGROUND", nil, 0)
    disc:SetSize(72, 72)
    disc:SetPoint("CENTER", window, "TOPLEFT", PORTRAIT_X, PORTRAIT_Y)
    disc:SetColorTexture(0, 0, 0, 1)
    local discMask = window:CreateMaskTexture()
    discMask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    discMask:SetAllPoints(disc)
    disc:AddMaskTexture(discMask)
    portrait:SetSize(54, 54)
    portrait:SetPoint("CENTER", window, "TOPLEFT", PORTRAIT_X, PORTRAIT_Y)
    portrait:SetTexture(Core.UiTexture("SettingsLogo"))
    local portraitMask = window:CreateMaskTexture()
    portraitMask:SetTexture(Core.UiTexture("Mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    portraitMask:SetAllPoints(portrait)
    portrait:AddMaskTexture(portraitMask)
    local title = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("CENTER", window, "TOP", -14, -24)
    title:SetText(Core.Gradient(titleText, Core.GRADIENT_TITLE))
    local line = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    line:SetPoint("TOP", window, "TOPLEFT", 184, -50)
    line:SetTextColor(1, 0.8, 0)
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    if close.SetFixedFrameLevel then close:SetFixedFrameLevel(false) end
    close:SetPoint("CENTER", window, "TOPRIGHT", -46, -24)
    ns.Sounds.Button(close)
    return title, line, close
end

-- page inside window dark panel
function Window.NewPage(window)
    local page = CreateFrame("Frame", nil, window)
    page:SetPoint("TOPLEFT", window, "TOPLEFT", PAGE_LEFT, PAGE_TOP)
    page:SetSize(PAGE_WIDTH, PAGE_HEIGHT)
    return page
end

local scaledWindows = {}
local scalePending = false

function Window.TrackScale(window, secure)
    scaledWindows[window] = secure == true
    window:SetScale(Core.WindowScaleOrDefault(db().windowScale) / 100)
end

-- change size of the settings window, keep the corner in place
function Window.ApplyScale()
    local scale = Core.WindowScaleOrDefault(db().windowScale) / 100
    scalePending = false
    for window, secure in pairs(scaledWindows) do
        local old = window:GetScale()
        if old ~= scale then
            if secure and InCombat() then
                scalePending = true
            else
                local point, parent, relativePoint, x, y = window:GetPoint()
                window:SetScale(scale)
                if point and parent == UIParent then
                    window:ClearAllPoints()
                    window:SetPoint(point, parent, relativePoint, x * old / scale, y * old / scale)
                    if window == frame then SavePlace() end
                end
            end
        end
    end
end

ns.OnSetting("windowScale", Window.ApplyScale)
ns.OnSetting("buttons.autoDestroy", function() Window.Refresh() end)

local function Create()
    frame = CreateFrame("Frame", "NecrosisOGSettingsFrame", UIParent)
    local title
    title, pageTitle = Window.ClassicFrame(frame, Text.SETTINGS_TITLE, nil, SETTINGS_EXTRA_HEIGHT)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        movedAside = false
        SavePlace()
    end)
    local saved = ns.db.settingsWindow
    frame:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y)
    local version = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    version:SetPoint("LEFT", title, "RIGHT", 4, 0)
    version:SetTextColor(99 / 255, 227 / 255, 20 / 255)
    version:SetText(Text.SETTINGS_VERSION:format(ns.Version()))
    CreateLockButton()
    CreateGuideButton()
    afterCombatNote = frame:CreateFontString(nil, "ARTWORK", "GameFontRedSmall")
    afterCombatNote:SetPoint("TOP", pageTitle, "BOTTOM", 0, -2)
    afterCombatNote:SetText(Text.SETTINGS_AFTER_COMBAT)
    afterCombatNote:Hide()

    local lastTab
    for i, def in ipairs(PAGES) do
        local page = Window.NewPage(frame)
        if def[3] == GeneralPage or def[3] == ButtonsPage or def[3] == MenusPage or def[3] == AlertsPage or def[3] == RemindersPage or def[3] == DebuffsPage or def[3] == SpeechPage or def[3] == RotationPage then
            page:SetHeight(PAGE_HEIGHT + SETTINGS_EXTRA_HEIGHT)
        end
        def[3](page)
        page:Hide()
        pages[i] = page

        local tab = CreateFrame("CheckButton", nil, frame)
        tab:SetSize(32, 32)
        local art = tab:CreateTexture(nil, "BACKGROUND")
        art:SetSize(64, 64)
        art:SetTexture(TAB_ART)
        if lastTab then
            tab:SetPoint("TOPLEFT", lastTab, "BOTTOMLEFT", 0, -TAB_GAP)
        else
            tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", -32, TAB_TOP)
        end
        art:SetPoint("TOPLEFT", -3, 11)
        lastTab = tab
        if type(def[2]) == "number" then
            tab:SetNormalTexture(Plain(C_Spell.GetSpellTexture, def[2]) or "Interface\\Icons\\INV_Misc_QuestionMark")
        else
            tab:SetNormalTexture("Interface\\Icons\\" .. def[2])
        end
        tab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
        tab:GetHighlightTexture():SetBlendMode("ADD")
        tab:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
        tab:GetCheckedTexture():SetBlendMode("ADD")
        tab:SetScript("OnClick", function()
            if i ~= current then ns.Sounds.Play("tab") end
            Window.ShowPage(i)
        end)
        ns.Tips.Attach(tab, function(tooltip) ns.Tips.Title(tooltip, Text[def[1]]) end, "ANCHOR_RIGHT", true)
        tabs[i] = tab
    end

    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, frame:GetName()) end
    frame:HookScript("OnShow", function()
        ns.Used("use.settings", true)
        ns.Used("use.tab." .. PAGES[current][4], true)
        RefreshAll()
        SyncPreview()
        Window.MoveAside()
    end)
    frame:SetScript("OnHide", function()
        Window.PromptSmartRotation()
        SyncPreview()
        if movedAside then
            movedAside = false
            local savedPlace = ns.db and ns.db.settingsWindow
            if savedPlace then
                frame:ClearAllPoints()
                frame:SetPoint(savedPlace.point, UIParent, savedPlace.relativePoint, savedPlace.x, savedPlace.y)
            end
        end
    end)
    frame:Hide()
    ns.Sounds.Window(frame)
    if ns.AutoHide then ns.AutoHide.AddWindow(frame) end
    Window.ShowPage(1)
end

function Window.Toggle()
    if not frame then Create() end
    frame:SetShown(not frame:IsShown())
end

function Window.Open()
    if not frame then Create() end
    if ns.WhatsNew and ns.WhatsNew.Hide then ns.WhatsNew.Hide() end
    frame:Show()
end

function Window.OpenTab(name)
    if not frame then Create() end
    local index = PAGE_BY_KEY[name]
    if frame:IsShown() then
        if index and index ~= current then
            Window.ShowPage(index)
        else
            SyncPreview()
            Window.MoveAside()
        end
        if ns.WindowStack then
            ns.WindowStack.BringToFront(frame)
        elseif frame.Raise then
            frame:Raise()
        end
        return
    end
    if index and index ~= current then Window.ShowPage(index) end
    Window.Open()
end

function Window.Close()
    if frame then frame:Hide() end
end

function Window.Refresh()
    if frame and frame:IsShown() then RefreshAll() end
end

function Window.SetLocked(on) Changed(SetLocked)(on) end
table.insert(ns.onEditMode, function() Window.Refresh() end)

-- small page in game options with button open the window
local function RegisterGameOptions()
    if type(Settings) ~= "table" or type(Settings.RegisterCanvasLayoutCategory) ~= "function" then return end
    local panel = CreateFrame("Frame")
    Label(panel, Text.SETTINGS_TITLE, 16, -16, "GameFontNormalLarge")
    local text = Label(panel, Text.SET_OPTIONS_TEXT, 16, -44, "GameFontHighlight", false)
    text:SetWidth(500)
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(170, 24)
    open:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -84)
    open:SetText(Text.SET_OPEN)
    open:SetScript("OnClick", function()
        if not frame then Create() end
        frame:Show()
    end)
    ns.Sounds.Button(open)
    pcall(function()
        local category = Settings.RegisterCanvasLayoutCategory(panel, Text.SETTINGS_TITLE)
        Settings.RegisterAddOnCategory(category)
    end)
end

table.insert(ns.onDemoData, function() if frame then RefreshAll() end end)

local forWarlock = false

table.insert(ns.onSphere, function()
    forWarlock = true
    RegisterGameOptions()
end)

function NecrosisOG_OnAddonCompartmentClick()
    if not forWarlock then
        ns.Print(Text.COMPARTMENT_NOT_WARLOCK)
        return
    end
    Window.Toggle()
end

local function PrintHelp()
    for _, command in ipairs(Window.COMMANDS) do
        if not command.hidden then ns.Print(Text[command.help]) end
    end
end

local DEBUG = {
    party = { run = function() Window.DebugGroup("party") end },
    raid = { run = function() Window.DebugGroup("raid") end },
    off = { run = function() Window.DebugGroup("off") end },
    readycheck = { run = function()
        if not (ns.Controls and ns.Controls.PreviewReadyCheck()) then return ns.Print(Text.READY_CHECK_IN_COMBAT) end
        ns.Print(string.format(Text.READY_CHECK_PREVIEW, Core.READY_CHECK_WARN_SECONDS / 60,
            Core.READY_CHECK_PREVIEW_SECONDS))
    end },
    versions = { run = function()
        for _, line in ipairs(ns.UpdateNotice and ns.UpdateNotice.Report() or { "Version notice not loaded." }) do
            ns.Print(line)
        end
    end },
    helper = { run = function()
        for _, line in ipairs(ns.BarHighlight and ns.BarHighlight.Report() or {}) do ns.Print(line) end
    end },
    souls = { run = function()
        for _, line in ipairs(ns.Souls and ns.Souls.DebugReport and ns.Souls.DebugReport() or { "Souls module not loaded." }) do
            ns.Print(line)
        end
    end },
    buffs = { run = function()
        local known = {}
        for _, list in ipairs({ Core.WELL_FED_AURAS, Core.FLASK_AURAS, Core.ELIXIR_AURAS }) do
            for _, id in ipairs(list) do known[id] = true end
        end
        local count = 0
        for index = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
            if not ok or aura == nil or ns.Game.IsSecret(aura) then break end
            local id, name = Plain(function() return aura.spellId end), Plain(function() return aura.name end)
            if id then
                count = count + 1
                ns.Print(string.format("%s (%d)%s", tostring(name), id, known[id] and " - a food, flask or elixir buff" or ""))
            end
        end
        if count == 0 then ns.Print("No readable buffs.") end
    end },
}
Window.DEBUG = DEBUG

function Window.DebugGroup(mode)
    if not ns.Practice then return end
    if InCombat() then return ns.Print(Text.DEBUG_IN_COMBAT) end
    if mode == "off" and not ns.debugGroup then return ns.Print(Text.DEBUG_OFF) end
    ns.Practice.Set(mode ~= "off" and mode or nil)
    Window.RefreshShardLimit()
    ns.Print(mode == "party" and Text.DEBUG_PARTY or mode == "raid" and Text.DEBUG_RAID or Text.DEBUG_OFF)
end

Window.COMMANDS = {
    { name = "", help = "HELP_OPEN", warlock = true, run = function() Window.Open() end },
    { name = "welcome", help = "HELP_WELCOME", warlock = true, run = function() ns.Welcome.Show() end },
    { name = "timer", help = "HELP_TIMER_TIME", warlock = true, run = function(rest)
        local seconds, name = Core.ParseTimerCommand(rest)
        if not (seconds and ns.Timers and ns.Timers.StartCustom(name or Text.CUSTOM_TIMER_NAME, seconds)) then
            ns.Print(Text.TIMER_TIME_USAGE)
        end
    end },
    { name = "summon", help = "HELP_SUMMON", warlock = true, run = function() ns.SummonQueue.Toggle() end },
}
if Core.FEATURES.raidAssign then
    Window.COMMANDS[#Window.COMMANDS + 1] = { name = "group", help = "HELP_GROUP", warlock = true, run = function()
        if ns.AssignWindow then ns.AssignWindow.Toggle() end
    end }
end

Window.COMMANDS[#Window.COMMANDS + 1] = { name = "immune", help = "HELP_IMMUNE", warlock = true, run = function(rest)
    local word = Core.SplitCommand(rest)
    if word == "clear" then
        ns.Shared().immune = {}
        ns.Print(Text.IMMUNE_CLEARED)
        if ns.BarHighlight and ns.BarHighlight.RefreshImmunity then ns.BarHighlight.RefreshImmunity() end
        if ns.TargetDebuffs and ns.TargetDebuffs.RefreshImmunity then ns.TargetDebuffs.RefreshImmunity() end
        return
    end
    local lines = Core.ImmuneLines(ns.Shared())
    if #lines == 0 then return ns.Print(Text.IMMUNE_LIST_EMPTY) end
    ns.Print(Text.IMMUNE_LIST_HEADER)
    for _, line in ipairs(lines) do ns.Print(line) end
end }
Window.COMMANDS[#Window.COMMANDS + 1] = { name = "help", help = "HELP_HELP", run = function() PrintHelp() end }
Window.COMMANDS[#Window.COMMANDS + 1] = { name = "debug", warlock = true, hidden = true, run = function(rest)
    local word = Core.SplitCommand(rest)
    local debug = DEBUG[word]
    if not debug then return ns.Print(Text.DEBUG_HELP) end
    debug.run()
end }

function Window.Command(message)
    local name, rest = Core.SplitCommand(message)
    for _, command in ipairs(Window.COMMANDS) do
        if command.name == name then
            if command.warlock and not forWarlock then return ns.Print(Text.COMPARTMENT_NOT_WARLOCK) end
            return command.run(rest)
        end
    end
    ns.Print(Text.UNKNOWN_COMMAND)
    PrintHelp()
end

if Core.FEATURES.smartRotation then
    function NecrosisOG_OpenRotationSettings() Window.OpenTab("rotation") end
end

if type(SlashCmdList) == "table" then
    SLASH_NECROSISOG1 = "/nog"
    SlashCmdList["NECROSISOG"] = Window.Command
end

function NecrosisOG_OnAddonCompartmentEnter(_, button)
    if not GameTooltip or not button then return end
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    ns.Tips.Title(GameTooltip, Text.SETTINGS_TITLE)
    ns.Tips.Click(GameTooltip, "any", Text.ACT_TOGGLE_SETTINGS)
    GameTooltip:Show()
end

function NecrosisOG_OnAddonCompartmentLeave(_, button)
    if GameTooltip and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local flashPrefixes = {}
for _, entry in pairs(PAGE_FLASH) do
    for _, prefix in ipairs(entry.prefixes) do flashPrefixes[#flashPrefixes + 1] = prefix end
end

ns.OnSetting(flashPrefixes, function(path)
    if not (frame and frame:IsShown()) or InCombat() then return end
    local key = PAGES[current] and PAGES[current][4]
    local entry = key and PAGE_FLASH[key]
    if not entry then return end
    for _, prefix in ipairs(entry.prefixes) do
        if Core.PathUnder(path, prefix) then
            entry.flash()
            return
        end
    end
end)

ns.OnSetting("timers.slot", function() Window.Refresh() end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
if Core.FEATURES.specTrackList then
    events:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
else
    events:RegisterEvent("PLAYER_TALENT_UPDATE")
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        if frame and frame:IsShown() then
            ns.Sounds.Hush(frame)
            frame:Hide()
        end
        return
    end
    if event == "PLAYER_TALENT_UPDATE" or event == "PLAYER_SPECIALIZATION_CHANGED" then
        Window.Refresh()
        return
    end
    if scalePending then Window.ApplyScale() end
    if C_Timer and C_Timer.After then C_Timer.After(0, UpdateNote) else UpdateNote() end
end)

Window.Frame = function() return frame end
Window.Pages = function() return pages, tabs end
Window.Current = function() return current end
