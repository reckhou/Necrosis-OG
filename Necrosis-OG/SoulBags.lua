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
local Core = ns.Core

local SoulBags = {}
ns.SoulBags = SoulBags

local Plain, InCombat = ns.Game.Plain, ns.Game.InCombat

local overlays = setmetatable({}, { __mode = "k" })
local trackedButtons = setmetatable({}, { __mode = "k" })
local clickHooked = setmetatable({}, { __mode = "k" })
local pendingRefresh = false
local pendingBetterBagsRefresh = false
local installedAdapters = {}
local baganatorRegistered = false
local betterBagsEvents = nil

local BORDER_SIZE = 2
local LOCK_MIN = 22
local LOCK_SHARE = 0.65
local LOCK_TEXTURE = "Interface\\Buttons\\LockButton-Locked-Up"

local function PopulateOverlay(frame, host)
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local tex = frame:CreateTexture(nil, "OVERLAY")
        tex:SetColorTexture(1, 1, 1, 1)
        if side == "TOP" then
            tex:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            tex:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
            tex:SetHeight(BORDER_SIZE)
        elseif side == "BOTTOM" then
            tex:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
            tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
            tex:SetHeight(BORDER_SIZE)
        elseif side == "LEFT" then
            tex:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -BORDER_SIZE)
            tex:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, BORDER_SIZE)
            tex:SetWidth(BORDER_SIZE)
        else
            tex:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -BORDER_SIZE)
            tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, BORDER_SIZE)
            tex:SetWidth(BORDER_SIZE)
        end
        edges[side] = tex
    end
    frame.edges = edges

    local lock = frame:CreateTexture(nil, "OVERLAY")
    lock:SetTexture(LOCK_TEXTURE)
    lock:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 3, 3)
    lock:Hide()
    frame.lock = lock
    local function ResizeLock(w)
        local size = math.max(LOCK_MIN, math.floor((tonumber(w) or 0) * LOCK_SHARE + 0.5))
        lock:SetSize(size, size)
    end
    ResizeLock(host and host.GetWidth and host:GetWidth())
    if frame.SetScript then
        frame:SetScript("OnSizeChanged", function(_, w) ResizeLock(w) end)
    end
end

local function CreateOverlay(button, parent)
    local host = parent or button
    local frame = CreateFrame("Frame", nil, host)
    frame:SetAllPoints(host)
    if frame.SetFrameLevel and host.GetFrameLevel then
        frame:SetFrameLevel(host:GetFrameLevel() + (parent and 1 or 5))
    end
    if frame.EnableMouse then frame:EnableMouse(false) end
    PopulateOverlay(frame, host)
    overlays[button] = frame
    return frame
end

local function ClearOverlay(button)
    local ov = overlays[button]
    if ov then ov:Hide() end
end

local function ApplySoulToOverlay(ov, rec)
    local tier = rec and rec.tier or "unknown"
    local showBorder = tier ~= "unknown"
    local r, g, b = Core.SoulTierColour(tier)
    for _, tex in pairs(ov.edges) do
        if showBorder then
            tex:SetColorTexture(r, g, b, 0.95)
            tex:Show()
        else
            tex:Hide()
        end
    end
    if ov.lock then
        ov.lock:SetShown(rec and rec.locked == true or false)
    end
    ov:Show()
end

local function OnButtonClick(button, mouseButton)
    local pos = trackedButtons[button]
    if ns.Souls and ns.Souls.OnBagButtonClick then
        ns.Souls.OnBagButtonClick(button, mouseButton, pos and pos.bag, pos and pos.slot)
    end
end

local function HookClick(button)
    if clickHooked[button] or type(button.HookScript) ~= "function" then return end
    clickHooked[button] = true
    button:HookScript("OnClick", OnButtonClick)
end

function SoulBags.UpdateButton(button, bag, slot, parent)
    if not button or not ns.Souls then return end
    if type(bag) ~= "number" or type(slot) ~= "number" then
        ClearOverlay(button)
        return
    end
    local id = Plain(C_Container and C_Container.GetContainerItemID, bag, slot)
    if id ~= Core.SOUL_SHARD_ITEM then
        trackedButtons[button] = nil
        ClearOverlay(button)
        return
    end
    trackedButtons[button] = { bag = bag, slot = slot }
    HookClick(button)
    if ns.Souls.DisplayOn and not ns.Souls.DisplayOn() then
        ClearOverlay(button)
        return
    end
    local ov = overlays[button]
    if not ov then
        if InCombat() then
            pendingRefresh = true
            return
        end
        ov = CreateOverlay(button, parent)
    end
    local rec = ns.Souls.GetByBagSlot(bag, slot)
    ApplySoulToOverlay(ov, rec)
end

function SoulBags.GetOverlay(button)
    return overlays[button]
end

local function ButtonBagSlot(btn)
    if not btn then return nil, nil end
    local bag = btn.GetBagID and btn:GetBagID()
    local slot = btn.GetID and btn:GetID()
    if type(bag) ~= "number" and btn.GetParent then
        local parent = btn:GetParent()
        if parent and parent.GetID then bag = parent:GetID() end
    end
    return bag, slot
end

local function UpdateContainerFrame(frame)
    if not frame then return end
    if type(frame.EnumerateValidItems) == "function" then
        for _, btn in frame:EnumerateValidItems() do
            local bag, slot = ButtonBagSlot(btn)
            SoulBags.UpdateButton(btn, bag, slot)
        end
    elseif type(frame.Items) == "table" then
        for _, btn in ipairs(frame.Items) do
            local bag, slot = ButtonBagSlot(btn)
            SoulBags.UpdateButton(btn, bag, slot)
        end
    end
end

local function InstallBlizzard()
    if installedAdapters.blizzard or type(hooksecurefunc) ~= "function" then return end
    local any = false
    if ContainerFrameMixin and type(ContainerFrameMixin.UpdateItems) == "function" then
        hooksecurefunc(ContainerFrameMixin, "UpdateItems", UpdateContainerFrame)
        any = true
    end
    if ContainerFrameCombinedBags and type(ContainerFrameCombinedBags.UpdateItems) == "function" then
        hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", UpdateContainerFrame)
        any = true
    end
    local frames = ContainerFrameContainer and ContainerFrameContainer.ContainerFrames
    local hooked = {}
    local function HookFrame(frame)
        if type(frame) == "table" and not hooked[frame] and frame ~= ContainerFrameCombinedBags
            and type(frame.UpdateItems) == "function" then
            hooked[frame] = true
            hooksecurefunc(frame, "UpdateItems", UpdateContainerFrame)
            any = true
        end
    end
    if type(frames) == "table" then
        for _, frame in ipairs(frames) do HookFrame(frame) end
    end
    for i = 1, (type(NUM_CONTAINER_FRAMES) == "number" and NUM_CONTAINER_FRAMES or 13) do
        HookFrame(_G["ContainerFrame" .. i])
    end
    if BankPanelItemButtonMixin and type(BankPanelItemButtonMixin.Refresh) == "function" then
        hooksecurefunc(BankPanelItemButtonMixin, "Refresh", function(btn)
            local bag = btn.GetBankTabID and btn:GetBankTabID()
            local slot = btn.GetContainerSlotID and btn:GetContainerSlotID()
            SoulBags.UpdateButton(btn, bag, slot)
        end)
        any = true
    end
    if type(BankFrameItemButton_Update) == "function" then
        hooksecurefunc("BankFrameItemButton_Update", function(btn)
            if not btn then return end
            local bag = btn.isBag and nil or (btn.GetBagID and btn:GetBagID() or -1)
            local slot = btn.GetID and btn:GetID()
            SoulBags.UpdateButton(btn, bag, slot)
        end)
        any = true
    end
    if any then installedAdapters.blizzard = true end
end

local function InstallEllesmere()
    if installedAdapters.ellesmere or not EUI_Bags or type(EUI_Bags.RegisterItemOverlayIcon) ~= "function" then return end
    installedAdapters.ellesmere = true
    EUI_Bags.RegisterItemOverlayIcon("NecrosisOG_Souls", function(btn, data)
        if not btn or type(data) ~= "table" then return end
        local bag, slot = data.bag, data.slot
        if bag == 0 and slot == 0 then bag, slot = nil, nil end
        SoulBags.UpdateButton(btn, bag, slot, btn._textOverlay)
    end)
    if type(EUI_Bags.RefreshInventory) == "function" and EUI_Bags.IsShown and EUI_Bags:IsShown() and not InCombat() then
        pcall(EUI_Bags.RefreshInventory, EUI_Bags)
    end
end

local function InstallElvUI()
    if installedAdapters.elvui or type(hooksecurefunc) ~= "function" or not ElvUI or not ElvUI[1] then return end
    local ok, bags = pcall(ElvUI[1].GetModule, ElvUI[1], "Bags", true)
    if ok and bags and type(bags.UpdateSlot) == "function" then
        hooksecurefunc(bags, "UpdateSlot", function(_, frame, bagID, slotID)
            local btn = frame and frame.Bags and frame.Bags[bagID] and frame.Bags[bagID][slotID]
            if btn then SoulBags.UpdateButton(btn, bagID, slotID) end
        end)
        installedAdapters.elvui = true
    end
end

local function InstallBaganator()
    if baganatorRegistered or not (Baganator and Baganator.API and type(Baganator.API.RegisterCornerWidget) == "function") then
        return
    end
    baganatorRegistered = true
    installedAdapters.baganator = true
    Baganator.API.RegisterCornerWidget("Necrosis-OG Soul", "necrosis_og_soul", function(widget, details)
        if not details or not details.itemLocation or not ns.Souls or (ns.Souls.DisplayOn and not ns.Souls.DisplayOn()) then
            if widget.button then trackedButtons[widget.button] = nil end
            return false
        end
        local loc = details.itemLocation
        local bag = loc.bagID or (loc.GetBagAndSlot and (loc:GetBagAndSlot()))
        local slot = loc.slotIndex or (loc.GetBagAndSlot and select(2, loc:GetBagAndSlot()))
        local id = details.itemID or Plain(C_Container and C_Container.GetContainerItemID, bag, slot)
        if id ~= Core.SOUL_SHARD_ITEM then
            if widget.button then trackedButtons[widget.button] = nil end
            return false
        end
        if widget.button and type(bag) == "number" and type(slot) == "number" then
            trackedButtons[widget.button] = { bag = bag, slot = slot }
        end
        local rec = ns.Souls.GetByBagSlot(bag, slot)
        local tier = rec and rec.tier or "unknown"
        if tier == "unknown" and not (rec and rec.locked) then return false end
        ApplySoulToOverlay(widget.overlay or widget, rec)
        return true
    end, function(itemButton)
        HookClick(itemButton)
        local frame = CreateFrame("Frame", nil, itemButton)
        frame:SetSize(1, 1)
        if frame.EnableMouse then frame:EnableMouse(false) end
        frame.button = itemButton
        local ov = CreateFrame("Frame", nil, frame)
        ov:SetAllPoints(itemButton)
        if ov.EnableMouse then ov:EnableMouse(false) end
        PopulateOverlay(ov, itemButton)
        frame.overlay = ov
        frame.edges = ov.edges
        frame.lock = ov.lock
        return frame
    end, { corner = "top_left", priority = 1 })
end

local BAGNON_GLOBALS = { "Bagnon", "Bagnonium", "BagBrother" }

local function InstallBagnon()
    if type(hooksecurefunc) ~= "function" then return end
    for _, name in ipairs(BAGNON_GLOBALS) do
        local key = "bagnon:" .. name
        local addon = not installedAdapters[key] and _G[name]
        local ci = type(addon) == "table" and addon.ContainerItem
        if ci and type(ci.Update) == "function" then
            local function OnUpdate(self)
                local cached = self and type(self.IsCached) == "function" and Plain(self.IsCached, self)
                if not self or cached or (self.info and self.info.cached) or self.offline then
                    ClearOverlay(self)
                    return
                end
                local bag = self.GetBag and self:GetBag() or self.bag
                local slot = self.GetID and self:GetID()
                SoulBags.UpdateButton(self, bag, slot)
            end
            hooksecurefunc(ci, "Update", OnUpdate)
            if type(rawget) == "function" and rawget(ci, "__bindList") then rawset(ci, "__bindList", nil) end
            if type(ci.__frames) == "table" then
                local seen = {}
                local function HookExisting(btn)
                    if type(btn) == "table" and not seen[btn] and type(btn.Update) == "function" then
                        seen[btn] = true
                        hooksecurefunc(btn, "Update", OnUpdate)
                        if btn.IsShown and btn:IsShown() then OnUpdate(btn) end
                    end
                end
                for k, v in pairs(ci.__frames) do
                    HookExisting(k)
                    HookExisting(v)
                end
            end
            installedAdapters[key] = true
        end
    end
end

local function BetterBagsQualitySoul(data)
    if type(data) ~= "table" or not ns.Souls or (ns.Souls.DisplayOn and not ns.Souls.DisplayOn()) then
        return false
    end
    local itemID = (data.itemInfo and data.itemInfo.itemID) or (data.itemLinkInfo and data.itemLinkInfo.itemID)
    if itemID ~= Core.SOUL_SHARD_ITEM then return false end
    local rec
    local guid = data.itemInfo and data.itemInfo.itemGUID
    if guid and ns.Souls.GetByGuid then
        rec = ns.Souls.GetByGuid(guid)
    end
    if not rec and type(data.bagid) == "number" and type(data.slotid) == "number" and ns.Souls.GetByBagSlot then
        rec = ns.Souls.GetByBagSlot(data.bagid, data.slotid)
    end
    return rec ~= nil and (Core.SOUL_TIER_RANK[rec.tier or "unknown"] or 0) >= 2
end

function SoulBags.RefreshBetterBags()
    if not (betterBagsEvents and type(betterBagsEvents.SendMessage) == "function") then return end
    if InCombat() then
        pendingBetterBagsRefresh = true
        return
    end
    pendingBetterBagsRefresh = false
    pcall(betterBagsEvents.SendMessage, betterBagsEvents, "bags/FullRefreshAll")
end

local function InstallBetterBags()
    if installedAdapters.betterbags then return end
    local bb = BetterBags
    if not bb and (type(LibStub) == "table" or type(LibStub) == "function") then
        local ok, ace = pcall(LibStub, "AceAddon-3.0", true)
        if ok and ace then
            local ok2, addon = pcall(ace.GetAddon, ace, "BetterBags", true)
            if ok2 then bb = addon end
        end
    end
    if not bb then return end
    local ok, eventsMod = pcall(function() return bb.GetModule and bb:GetModule("Events", true) end)
    if ok and eventsMod and type(eventsMod.RegisterMessage) == "function" then
        betterBagsEvents = eventsMod
        eventsMod:RegisterMessage("item/Updated", function(_, item)
            if not item or not item.button then return end
            local data = item.currentData or item.data
            local bag = data and data.bagid
            local slot = data and data.slotid
            SoulBags.UpdateButton(item.button, bag, slot)
        end)
        eventsMod:RegisterMessage("item/Clearing", function(_, item)
            if item and item.button then ClearOverlay(item.button) end
        end)
        local okItems, itemsMod = pcall(function() return bb.GetModule and bb:GetModule("Items", true) end)
        if okItems and itemsMod and type(itemsMod.GenerateItemHash) == "function" then
            local origHash = itemsMod.GenerateItemHash
            itemsMod.GenerateItemHash = function(self, data, ...)
                local hash = origHash(self, data, ...)
                if type(hash) == "string" and BetterBagsQualitySoul(data) then
                    local unique = (data.itemInfo and data.itemInfo.itemGUID) or data.slotkey
                        or (type(data.bagid) == "number" and type(data.slotid) == "number" and (data.bagid .. ":" .. data.slotid))
                    if unique then return hash .. ":" .. tostring(unique) end
                end
                return hash
            end
        end
        local okCats, catsMod = pcall(function() return bb.GetModule and bb:GetModule("Categories", true) end)
        if okCats and catsMod and type(catsMod.GetCustomCategory) == "function" then
            local function EnsureQualityCategory(cats)
                local catName = (ns.Text and ns.Text.SOUL_CATEGORY_QUALITY) or "Quality Souls"
                if type(cats.CreateCategory) == "function"
                    and not (type(cats.DoesCategoryExist) == "function" and cats:DoesCategoryExist(catName)) then
                    pcall(cats.CreateCategory, cats, { name = catName, itemList = {}, dynamic = true })
                end
                return catName
            end
            EnsureQualityCategory(catsMod)
            local origCustom = catsMod.GetCustomCategory
            catsMod.GetCustomCategory = function(self, ctx, kind, data, withoutAdded, ...)
                local name, priority, filter, added = origCustom(self, ctx, kind, data, withoutAdded, ...)
                local realKind, realData = kind, data
                if type(ctx) == "number" then realKind, realData = ctx, kind end
                if not added and BetterBagsQualitySoul(realData) then
                    local catName = EnsureQualityCategory(self)
                    local enabled = type(self.IsCategoryEnabled) ~= "function" or self:IsCategoryEnabled(realKind, catName)
                    if enabled then
                        local catFilter = (self.ephemeralCategories and self.ephemeralCategories[catName])
                            or (type(self.GetCategoryByName) == "function" and self:GetCategoryByName(catName))
                        local catPriority = (catFilter and catFilter.priority) or 10
                        return catName, catPriority, catFilter
                    end
                end
                return name, priority, filter, added
            end
        end
        SoulBags.RefreshBetterBags()
        installedAdapters.betterbags = true
    end
end

function SoulBags.InstallAdapters()
    InstallBlizzard()
    InstallEllesmere()
    InstallElvUI()
    InstallBaganator()
    InstallBagnon()
    InstallBetterBags()
end

function SoulBags.Refresh()
    SoulBags.InstallAdapters()
    if InCombat() then
        pendingRefresh = true
        return
    end
    pendingRefresh = false
    for btn, pos in pairs(trackedButtons) do
        SoulBags.UpdateButton(btn, pos.bag, pos.slot)
    end
    if Baganator and Baganator.API and type(Baganator.API.RequestItemButtonsRefresh) == "function" then
        Baganator.API.RequestItemButtonsRefresh()
    end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pendingRefresh then SoulBags.Refresh() end
        if pendingBetterBagsRefresh then SoulBags.RefreshBetterBags() end
    elseif event == "ADDON_LOADED" then
        SoulBags.InstallAdapters()
    end
end)

table.insert(ns.onSphere, function()
    SoulBags.InstallAdapters()
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("ADDON_LOADED")
end)

if ns.OnSetting then
    ns.OnSetting("sphere.showSoulOrigin", function()
        SoulBags.Refresh()
        SoulBags.RefreshBetterBags()
    end)
end
