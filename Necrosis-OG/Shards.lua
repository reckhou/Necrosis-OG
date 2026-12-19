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

-- shard button, limit and destroy extra shards, move shards to soul bag
local _, ns = ...
local Core, Text = ns.Core, ns.Text
local Buttons = ns.Buttons

local Shards = {}
ns.Shards = Shards

local button

local IsSecret, Plain, InCombat = ns.Game.IsSecret, ns.Game.Plain, ns.Game.InCombat

local lastBag = type(NUM_BAG_SLOTS) == "number" and NUM_BAG_SLOTS or 4

local function BagInfo(bag, shardFamily)
    local ok, _, family = pcall(C_Container.GetContainerNumFreeSlots, bag)
    local soul = ok and not IsSecret(family) and Core.IsSoulBag(family, shardFamily)
    local slots = Plain(C_Container.GetContainerNumSlots, bag)
    return soul, Core.IsNumber(slots) and slots or 0
end

local function SoulBagCapacity()
    local shardFamily = Plain(C_Item.GetItemFamily, Core.SOUL_SHARD_ITEM)
    local capacity = 0
    for bag = 1, lastBag do
        local soul, slots = BagInfo(bag, shardFamily)
        if soul then capacity = capacity + slots end
    end
    return capacity
end

local function Limit(capacity)
    return Core.ShardLimit(ns.db.buttons.shardLimit, capacity or SoulBagCapacity(), ns.debugGroup ~= nil)
end

function Shards.Limit() return (Limit()) end

function Shards.LimitBounds()
    local _, low, high = Limit()
    return low, high
end

local function Count()
    local count = Plain(C_Item.GetItemCount, Core.SOUL_SHARD_ITEM)
    return type(count) == "number" and count or 0
end

function Shards.ShownLimit(limit)
    if button and Buttons.SlotShown("shards") then return limit or Shards.Limit() end
    return nil
end

-- bags with soul bag flag, shards and free slots
local function ReadBags()
    local shardFamily = Plain(C_Item.GetItemFamily, Core.SOUL_SHARD_ITEM)
    local bags, capacity = {}, 0
    for bag = 0, lastBag do
        local soul, slots = BagInfo(bag, shardFamily)
        local entry = { bag = bag, soul = soul, shards = {}, free = {} }
        if soul and bag > 0 then capacity = capacity + slots end
        if slots > 0 then
            for slot = 1, slots do
                local ok2, id = pcall(C_Container.GetContainerItemID, bag, slot)
                if ok2 and not IsSecret(id) then
                    if id == nil then
                        entry.free[#entry.free + 1] = { bag = bag, slot = slot }
                    elseif id == Core.SOUL_SHARD_ITEM then
                        entry.shards[#entry.shards + 1] = { bag = bag, slot = slot }
                    end
                end
            end
        end
        bags[#bags + 1] = entry
    end
    return bags, capacity
end

-- put back anything mouse still hold
local function EmptyCursor()
    if CursorHasItem() then ClearCursor() end
end

local function Extras()
    local loose = {}
    local bags, capacity = ReadBags()
    for _, entry in ipairs(bags) do
        if not entry.soul then
            for _, place in ipairs(entry.shards) do loose[#loose + 1] = place end
        end
    end
    return Core.ShardsToDestroy(loose, Count(), Limit(capacity))
end

local armed = 0
local lastCombatEnd
local countTicker
local swipeEnd
local holdUntil

local function AutoOn() return ns.db and ns.db.buttons.autoDestroy == true end

-- destroy one shard over limit, only work inside a press
function Shards.DestroyOne()
    local chosen = Extras()
    local place
    if ns.Souls and #chosen > 0 then
        if ns.Souls.HasUnlockedShard and not ns.Souls.HasUnlockedShard() then return false end
        if ns.Souls.PickAutoDestroy then
            local loose = {}
            local bags = ReadBags()
            for _, entry in ipairs(bags) do
                if not entry.soul then
                    for _, p in ipairs(entry.shards) do loose[#loose + 1] = p end
                end
            end
            place = ns.Souls.PickAutoDestroy(loose)
        end
        if not place then place = chosen[#chosen] end
    else
        place = chosen[#chosen]
    end
    if not place then return false end
    if Plain(C_Container.GetContainerItemID, place.bag, place.slot) ~= Core.SOUL_SHARD_ITEM then return false end
    if GetCursorInfo() ~= nil then return false end
    if ns.Souls and ns.Souls.MarkPendingDestroy then ns.Souls.MarkPendingDestroy(place.bag, place.slot) end
    if ns.Souls and ns.Souls.SuppressAltLock then ns.Souls.SuppressAltLock(true) end
    C_Container.PickupContainerItem(place.bag, place.slot)
    if ns.Souls and ns.Souls.SuppressAltLock then ns.Souls.SuppressAltLock(false) end
    local kind, held = GetCursorInfo()
    if kind ~= "item" or held ~= Core.SOUL_SHARD_ITEM then
        EmptyCursor()
        return false
    end
    pcall(DeleteCursorItem)
    EmptyCursor()
    return place
end

local function Since(moment) return moment and GetTime() - moment or nil end

-- sec left to count down and full length, or nil
local function CountdownLeft()
    if not AutoOn() or armed == 0 or InCombat() then return nil end
    local left, total = Core.ShardWaitLeft(Since(lastCombatEnd), armed)
    if holdUntil and holdUntil - GetTime() > left then left, total = holdUntil - GetTime(), Core.SHARD_LIMIT_HOLD end
    if left > 0 then return left, total end
end

function Shards.UpdateCountdown()
    if not button then return end
    local left, total = CountdownLeft()
    if left then
        local ending = GetTime() + left
        if not swipeEnd or math.abs(ending - swipeEnd) > 0.05 then
            swipeEnd = ending
            button.cooldown:SetCooldown(ending - total, total)
            local function Again() if swipeEnd == ending then Shards.UpdateCountdown() end end
            C_Timer.After(math.max(0, left - Core.SHARD_READY_LEAD), Again)
            C_Timer.After(left + 0.02, Again)
        end
    elseif swipeEnd then
        swipeEnd = nil
        button.cooldown:SetCooldown(0, 0)
    end
    button.ready:SetShown((left == nil or left <= Core.SHARD_READY_LEAD + 0.01) and AutoOn() and armed > 0 and not InCombat())
    if left then
        button.countText:SetText(tostring(math.ceil(left)))
        button.countText:Show()
        if not countTicker and C_Timer and C_Timer.NewTicker then
            countTicker = C_Timer.NewTicker(Core.SHARD_COUNT_EVERY, Shards.UpdateCountdown)
        end
    else
        button.countText:Hide()
        if countTicker then
            countTicker:Cancel()
            countTicker = nil
        end
    end
end

local function PlayerBusy()
    if GetCursorInfo() ~= nil then return true end
    if Plain(GetCurrentKeyBoardFocus) ~= nil then return true end
    return Plain(SpellIsTargeting) == true
end

local function PressOnButton(source)
    return source == "mouse" and button ~= nil and button:IsVisible() and button:IsMouseOver()
end

-- after a press, destroy one shard if allowed
local function OnPress(source)
    if PressOnButton(source) then return end
    if armed == 0 or not AutoOn() or InCombat() then return end
    if holdUntil and GetTime() < holdUntil then return end
    if not Core.ShardAutoAllowed(false, Since(lastCombatEnd), armed) then return end
    if PlayerBusy() then return end
    if Shards.DestroyOne() then
        Shards.Arm()
        Shards.UpdateCountdown()
    end
end

ns.Presses.OnPress(OnPress)

function Shards.Arm()
    armed = AutoOn() and #Extras() or 0
end

-- set limit from settings page
function Shards.SetLimit(limit)
    local current, low, high = Limit()
    if not Core.IsNumber(limit) then return end
    limit = math.max(low, math.min(high, math.floor(limit)))
    if limit == current then return end
    ns.SetSetting("buttons.shardLimit", limit)
end

-- right click, auto destroy on or off
function Shards.ToggleAuto()
    ns.SetSetting("buttons.autoDestroy", not AutoOn())
    ns.Print(AutoOn() and Text.SHARDS_AUTO_ON or Text.SHARDS_AUTO_OFF)
    if AutoOn() then OnPress() end
end

local function MoveToSoulBag(skip)
    local loose, free = {}, {}
    for _, entry in ipairs(ReadBags()) do
        if entry.soul then
            for _, place in ipairs(entry.free) do free[#free + 1] = place end
        else
            for _, place in ipairs(entry.shards) do
                if not (skip and place.bag == skip.bag and place.slot == skip.slot) then loose[#loose + 1] = place end
            end
        end
    end
    if ns.Souls and ns.Souls.SuppressAltLock then ns.Souls.SuppressAltLock(true) end
    for _, move in ipairs(Core.ShardMoves(loose, free)) do
        C_Container.PickupContainerItem(move.from.bag, move.from.slot)
        C_Container.PickupContainerItem(move.to.bag, move.to.slot)
        EmptyCursor()
    end
    if ns.Souls and ns.Souls.SuppressAltLock then ns.Souls.SuppressAltLock(false) end
end

-- left click, destroy one extra shard, then move shards to soul bag
function Shards.LeftClick()
    if GetCursorInfo() ~= nil or Plain(SpellIsTargeting) == true then return end
    MoveToSoulBag(Shards.DestroyOne() or nil)
    Shards.Arm()
    Shards.Update()
end

function Shards.Update()
    if not button then return end
    local over = Count() > Limit()
    local icon = Plain(C_Item.GetItemIconByID, Core.SOUL_SHARD_ITEM)
    local key = "ShardDestroy"
    if icon then
        button.icon:SetTexture(icon)
        if not button.dressed then
            button.dressed = true
            Buttons.DressRing(button, Core.MENU_ICON_INSET * Core.BUTTON_SIZE / Core.MENU_ITEM_SIZE, "Ring")
        end
        key = "soulShard"
    else
        button.icon:SetTexture(Core.UiTexture(over and "ShardDestroy-02" or "ShardDestroy-01"))
    end
    ns.Rings.SetKey(button, key)
    ns.Rings.SetGlowKey(button.lit, key)
    ns.Rings.SetGlowKey(button.pulse, key)
    button.lit:SetShown(over and button.dressed == true)
    local on = AutoOn()
    button.pulse:SetShown(on)
    if on then
        if not button.pulse.beat:IsPlaying() then button.pulse.beat:Play() end
    else
        button.pulse.beat:Stop()
    end
    Shards.UpdateCountdown()
end

function Shards.FreeSoulSlots()
    local free, hasSoulBag = 0, false
    for _, entry in ipairs(ReadBags()) do
        if entry.soul then
            hasSoulBag = true
            free = free + #entry.free
        end
    end
    return hasSoulBag and free or nil
end

local Tips = ns.Tips

local function Tooltip(tooltip)
    Tips.Title(tooltip, Text.TIP_SHARDS_TITLE)
    Tips.Pair(tooltip, Text.TIP_SHARDS_HELD, string.format(Text.TIP_SHARDS_COUNT, Count(), Limit()))
    if ns.Souls and ns.Souls.NextSoul and (not ns.Souls.DisplayOn or ns.Souls.DisplayOn()) then
        local rec, hidden = ns.Souls.NextSoul()
        local label = Core.Gradient(Text.TIP_SHARDS_NEXT, Core.GRADIENT_HEADING)
        if hidden then
            local r, g, b = Core.SoulTierColour(rec and rec.tier)
            tooltip:AddDoubleLine(label, hidden, 1, 0.82, 0, r, g, b)
        else
            local name = Core.SoulDisplayName(rec, Text)
            local hex = rec and Core.SoulTierHex(rec.tier) or "|cffffffff"
            Tips.Pair(tooltip, label, hex .. name .. "|r")
        end
    end
    local on = AutoOn()
    Tips.Click(tooltip, "left", Text.ACT_DESTROY_SHARD)
    Tips.Click(tooltip, "right", (on and "|cff00ff00" or "|cffff2020") .. (on and Text.ACT_AUTO_ON or Text.ACT_AUTO_OFF) .. "|r")
    Tips.Click(tooltip, "wheel", Text.ACT_CHANGE_LIMIT)
end

local function Changed()
    Shards.Update()
    if ns.Sphere then ns.Sphere.UpdateShards() end
    Tips.Redraw(button)
    if ns.SettingsWindow and ns.SettingsWindow.RefreshShardLimit then ns.SettingsWindow.RefreshShardLimit() end
end

local function Create(sphere)
    button = CreateFrame("Button", "NecrosisOGShardsButton", sphere)
    button:SetSize(Core.BUTTON_SIZE, Core.BUTTON_SIZE)
    button:SetScale(Core.BUTTON_SCALE)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:EnableMouseWheel(true)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.lit = ns.Rings.NewGlow(button, "ShardDestroy")
    button.lit:Hide()
    button.pulse = ns.Rings.NewGlow(button, "ShardDestroy", true)
    button.pulse:SetFrameLevel(button:GetFrameLevel() + 4)
    button.pulse:Hide()
    button.pulse.beat = button.pulse:CreateAnimationGroup()
    button.pulse.beat:SetLooping("BOUNCE")
    local fade = button.pulse.beat:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(Core.SHARD_PULSE_DIM)
    fade:SetDuration(Core.SHARD_PULSE)
    fade:SetSmoothing("IN_OUT")
    local cooldown = ns.Durations.NewSwipe(button, { level = 5, reverse = true })
    button.cooldown = cooldown
    cooldown:SetAlpha(0)
    cooldown:SetCooldown(GetTime(), 0.1)
    C_Timer.After(0.3, function()
        cooldown:SetAlpha(1)
        if not swipeEnd then cooldown:SetCooldown(0, 0) end
    end)
    local overlay = CreateFrame("Frame", nil, button)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(button:GetFrameLevel() + 6)
    button.ready = overlay:CreateTexture(nil, "ARTWORK")
    button.ready:SetTexture(Core.UiTexture("Swipe"))
    button.ready:SetVertexColor(0, 0, 0, 0.7)
    button.ready:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.ready:SetSize(Core.BUTTON_SIZE * Core.SWIPE_WIDTH, Core.BUTTON_SIZE * Core.SWIPE_HEIGHT)
    button.ready:Hide()
    button.countText = overlay:CreateFontString(nil, "OVERLAY", ns.Durations.TimeFont())
    button.countText:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.countText:SetTextColor(1, 1, 1)
    button.countText:Hide()
    Tips.Attach(button, Tooltip)
    button:SetScript("OnClick", function(_, mouse)
        if mouse == "LeftButton" then
            Shards.LeftClick()
        elseif mouse == "RightButton" then
            Shards.ToggleAuto()
        end
    end)
    ns.Sounds.Button(button)
    button:SetScript("OnMouseWheel", function(_, delta)
        Shards.SetLimit(Limit() + (delta > 0 and 1 or -1))
    end)
    ns.Rings.Attach(button, button, "ShardDestroy")
    button.wanted = true
    Buttons.AddSlot("shards", button)
    Shards.Update()
    if ns.Sphere then ns.Sphere.UpdateShards() end
end

Buttons.OnCreate(function(sphere) Create(sphere) end)

local events = CreateFrame("Frame")
local lastCapacity
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then lastCombatEnd = GetTime() end
    Shards.Arm()
    Shards.Update()
    if event == "BAG_UPDATE_DELAYED" then
        local capacity = SoulBagCapacity()
        if capacity ~= lastCapacity then
            lastCapacity = capacity
            if ns.SettingsWindow and ns.SettingsWindow.RefreshShardLimit then ns.SettingsWindow.RefreshShardLimit() end
        end
    end
end)

table.insert(ns.onSphere, function()
    lastCapacity = SoulBagCapacity()
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    Shards.Arm()
end)

ns.OnSetting("buttons.shardLimit", function()
    holdUntil = GetTime() + Core.SHARD_LIMIT_HOLD
    Shards.Arm()
    if button then Changed(); Shards.UpdateCountdown() end
end)

ns.OnSetting("buttons.autoDestroy", function()
    Shards.Arm()
    if button then Changed() end
end)

ns.OnSetting("sphere.showSoulOrigin", function()
    if button then Tips.Redraw(button) end
end)

Shards.Button = function() return button end
