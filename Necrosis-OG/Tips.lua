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

-- tooltips of addon
local _, ns = ...
local Text = ns.Text

local Tips = {}
ns.Tips = Tips

local LABEL = { 1, 0.82, 0 }
local BODY = { 1, 1, 1 }
local NOTE = { 0.6, 0.6, 0.6 }
local GOOD = { 0.5, 1, 0.5 }
local FEL = { 0.45, 1, 0.1 }

local function Hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5))
end

local CLICKS = {
    any = "CLICK_ANY", left = "CLICK_LEFT", right = "CLICK_RIGHT", middle = "CLICK_MIDDLE",
    shift = "CLICK_SHIFT", ctrl = "CLICK_CTRL", ctrlRight = "CLICK_CTRL_RIGHT", wheel = "CLICK_WHEEL",
    shiftRight = "CLICK_SHIFT_RIGHT",
    drag = "CLICK_DRAG",
}
Tips.CLICKS = CLICKS

local function Mark(text, rest)
    if type(text) ~= "string" then return text end
    rest = rest or Hex(BODY)
    if text:find("[", 1, true) then
        text = text:gsub("%[tab%](.-)%[/tab%]", "|cffffff00%1|r" .. rest)
        text = text:gsub("%[head%](.-)%[/head%]", function(name)
            return ns.Core.TipHeading(name) .. rest
        end)
    end
    return ns.Core.ColourTags(text)
end

Tips.Mark = Mark

function Tips.Title(tooltip, text, r, g, b)
    tooltip:SetText(Mark(text, r and Hex({ r, g, b }) or nil) or "", r, g, b)
end

function Tips.Line(tooltip, text)
    if text and text ~= "" then tooltip:AddLine(Mark(text, Hex(BODY)), BODY[1], BODY[2], BODY[3], true) end
end

function Tips.Note(tooltip, text)
    if text and text ~= "" then tooltip:AddLine(Mark(text, Hex(NOTE)), NOTE[1], NOTE[2], NOTE[3], true) end
end

function Tips.Good(tooltip, text)
    if text and text ~= "" then tooltip:AddLine(Mark(text, Hex(GOOD)), GOOD[1], GOOD[2], GOOD[3], true) end
end

function Tips.Fel(tooltip, text)
    if text and text ~= "" then tooltip:AddLine(Mark(text, Hex(FEL)), FEL[1], FEL[2], FEL[3], true) end
end

function Tips.Pair(tooltip, label, value)
    tooltip:AddDoubleLine(Mark(label, Hex(LABEL)), Mark(value), LABEL[1], LABEL[2], LABEL[3], BODY[1], BODY[2], BODY[3])
end

-- one line of a click and what it do
function Tips.Click(tooltip, click, action)
    if action then Tips.Pair(tooltip, Text[CLICKS[click] or click], action) end
end

-- show tooltip unless the switch is off or frame faded
function Tips.Show(frame)
    local build = frame and frame.tooltip
    if not build or frame.faded or type(GameTooltip) ~= "table" then return end
    if not frame.tooltipAlways and not ns.TooltipsOn() then return end
    GameTooltip:SetOwner(frame, frame.tooltipAnchor or "ANCHOR_LEFT")
    if build(GameTooltip, frame) == false then
        GameTooltip:Hide()
        return
    end
    GameTooltip:Show()
end

function Tips.Hide()
    if type(GameTooltip) == "table" then GameTooltip:Hide() end
end

function Tips.Redraw(frame)
    if frame and type(GameTooltip) == "table" and GameTooltip.IsOwned and GameTooltip:IsOwned(frame) then Tips.Show(frame) end
end

-- set tooltip on frame, build() write the lines
function Tips.Attach(frame, build, anchor, always)
    frame.tooltip, frame.tooltipAnchor, frame.tooltipAlways = build, anchor, always
    frame:SetScript("OnEnter", Tips.Show)
    frame:SetScript("OnLeave", Tips.Hide)
end

local function TooltipLine(tooltip, side, index)
    local name = tooltip.GetName and tooltip:GetName()
    if name then return _G[name .. "Text" .. side .. index] end
    return tooltip["Text" .. side .. index]
end

local createdByPattern

-- check if line is the made-by text
local function IsCreatedByLine(text)
    if type(text) ~= "string" then return false end
    if not createdByPattern then
        local fmt = _G.ITEM_CREATED_BY or "<Made by %s>"
        local escaped = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", ".+")
        createdByPattern = "^" .. escaped .. "$"
    end
    return text:match(createdByPattern) ~= nil
end

local function ResolveItemGuid(tooltip, data)
    if data and type(data.guid) == "string" and data.guid ~= "" then return data.guid end
    if tooltip.GetOwner then
        local owner = tooltip:GetOwner()
        if owner and type(owner.GetBagID) == "function" and type(owner.GetID) == "function" then
            local _, _, guid = ns.Souls.GetByBagSlot(owner:GetBagID(), owner:GetID())
            if guid then return guid end
        end
    end
    return nil
end

local function AddOrReuseLine(tooltip, index, text, r, g, b)
    local num = tooltip.NumLines and tooltip:NumLines() or 0
    if index <= num then
        local left = TooltipLine(tooltip, "Left", index)
        local right = TooltipLine(tooltip, "Right", index)
        if left then
            left:SetText(text)
            if r then left:SetTextColor(r, g, b) end
            left:Show()
            if right then right:SetText(""); right:Hide() end
            return
        end
    end
    tooltip:AddLine(text, r, g, b, true)
end

local function AddOrReuseDoubleLine(tooltip, index, leftText, rightText, lr, lg, lb, rr, rg, rb)
    local num = tooltip.NumLines and tooltip:NumLines() or 0
    if index <= num then
        local left = TooltipLine(tooltip, "Left", index)
        local right = TooltipLine(tooltip, "Right", index)
        if left and right then
            left:SetText(leftText)
            if lr then left:SetTextColor(lr, lg, lb) end
            left:Show()
            right:SetText(rightText)
            if rr then right:SetTextColor(rr, rg, rb) end
            right:Show()
            return
        end
    end
    tooltip:AddDoubleLine(leftText, rightText, lr, lg, lb, rr, rg, rb)
end

-- add soul origin line to tooltip
local function AddSoulLine(tooltip, rec, hidden)
    local tr, tg, tb = ns.Core.SoulTierColour(rec.tier)
    tooltip:AddDoubleLine(ns.Core.Gradient(Text.SOUL_LABEL, ns.Core.GRADIENT_HEADING),
        hidden or ns.Core.SoulDisplayName(rec, Text), LABEL[1], LABEL[2], LABEL[3], tr, tg, tb)
    if tooltip.Show then tooltip:Show() end
end

local function OnSpellTooltip(tooltip, data)
    if not ns.Souls or (ns.Souls.DisplayOn and not ns.Souls.DisplayOn()) or not tooltip or not data or not ns.Souls.IsSoulstoneAura(data.id) then return end
    local rec, hidden = ns.Souls.GetSelfStoneSoul()
    if rec then AddSoulLine(tooltip, rec, hidden) end
end

local stoneItems

-- item is stone or not
local function IsStoneItem(itemId)
    if not stoneItems then
        stoneItems = {}
        for _, key in ipairs({ "HEALTHSTONES", "SOULSTONES", "FIRESTONES", "SPELLSTONES" }) do
            for _, id in ipairs(ns.Core[key] or {}) do stoneItems[id] = true end
        end
    end
    return stoneItems[itemId] == true
end

-- remove our made by line, so no double
local function DropOwnMadeByLine(tooltip)
    local playerName = ns.Game.Plain(UnitName, "player")
    if type(playerName) ~= "string" or playerName == "" then return nil end
    local own = (_G.ITEM_CREATED_BY or "<Made by %s>"):format(playerName)
    local num = tooltip.NumLines and tooltip:NumLines() or 0
    local found
    for i = 2, num do
        local left = TooltipLine(tooltip, "Left", i)
        local txt = left and left.GetText and left:GetText()
        if type(txt) == "string" and not ns.Game.IsSecret(txt) and txt == own then found = i; break end
    end
    if not found then return nil end
    for i = found, num - 1 do
        for _, side in ipairs({ "Left", "Right" }) do
            local dest, src = TooltipLine(tooltip, side, i), TooltipLine(tooltip, side, i + 1)
            if dest and src then
                local txt = src.GetText and src:GetText()
                dest:SetText(txt or "")
                if src.GetTextColor then dest:SetTextColor(src:GetTextColor()) end
                if txt and txt ~= "" and (not src.IsShown or src:IsShown()) then dest:Show() else dest:Hide() end
            elseif dest then
                dest:SetText(""); dest:Hide()
            end
        end
    end
    for _, side in ipairs({ "Left", "Right" }) do
        local last = TooltipLine(tooltip, side, num)
        if last then last:SetText(""); last:Hide() end
    end
    return num
end

local sealed = {}

local function AnchoredTo(region, marked)
    if not region.GetNumPoints or not region.GetPoint then return false end
    for i = 1, region:GetNumPoints() do
        local _, relativeTo = region:GetPoint(i)
        if type(relativeTo) == "table" and (marked[relativeTo]
            or (relativeTo.GetObjectType and relativeTo:GetObjectType() == "FontString")) then
            return true
        end
    end
    return false
end

-- hide texture from other addon on soul tooltip
local function HideForeignTextures(tooltip)
    if not tooltip.nogSeal or not tooltip.GetRegions then return end
    local textures = {}
    for _, region in ipairs({ tooltip:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then textures[#textures + 1] = region end
    end
    local marked, changed = {}, true
    while changed do
        changed = false
        for _, region in ipairs(textures) do
            if not marked[region] and AnchoredTo(region, marked) then marked[region] = true; changed = true end
        end
    end
    for region in pairs(marked) do
        if region.IsShown and region:IsShown() then region:Hide() end
    end
end

local function BlankLate(tooltip)
    local last = tooltip.nogSeal
    local total = tooltip.NumLines and tooltip:NumLines() or 0
    if not last or total <= last then return end
    for i = last + 1, total do
        local left = TooltipLine(tooltip, "Left", i)
        local right = TooltipLine(tooltip, "Right", i)
        if left and (left:GetText() or "") ~= "" then left:SetText(""); left:Hide() end
        if right and (right:GetText() or "") ~= "" then right:SetText(""); right:Hide() end
    end
    if tooltip.Show then tooltip:Show() end
end

-- tooltip keep only line up to last, other addon line blank
function Tips.SealTooltip(tooltip, last)
    tooltip.nogSeal = last
    if sealed[tooltip] or type(hooksecurefunc) ~= "function" then return end
    sealed[tooltip] = true
    hooksecurefunc(tooltip, "AddLine", BlankLate)
    hooksecurefunc(tooltip, "AddDoubleLine", BlankLate)
    hooksecurefunc(tooltip, "Show", HideForeignTextures)
    if tooltip.HookScript and (not tooltip.HasScript or tooltip:HasScript("OnTooltipCleared")) then
        tooltip:HookScript("OnTooltipCleared", function(t) t.nogSeal = nil end)
    end
end

local function OnItemTooltip(tooltip, data)
    if not ns.Souls or not tooltip or not data then return end
    local itemId = data.id
    if not itemId and tooltip.GetItem then
        local _, link = tooltip:GetItem()
        if type(link) == "string" then itemId = tonumber(link:match("item:(%d+)")) end
    end
    if not itemId then return end

    local Core = ns.Core
    if itemId == Core.SOUL_SHARD_ITEM then
        tooltip.nogSeal = nil
        if ns.Souls.DisplayOn and not ns.Souls.DisplayOn() then return end
        local guid = ResolveItemGuid(tooltip, data)
        local rec, hidden
        local shared = data.shared
        if not shared then
            local link = data.hyperlink
            if not link and tooltip.GetItem then
                local _, itemLink = tooltip:GetItem()
                link = itemLink
            end
            shared = ns.Souls.GetShared(link)
        end
        if shared and shared.record then
            data = { record = shared.record, hidden = shared.hidden }
            shared, guid = nil, nil
        end
        if shared then
            rec = { tier = shared.tier, kind = "shared" }
        elseif data.record then
            rec, hidden = data.record, data.hidden
        else
            rec, hidden = ns.Souls.GetByGuid(guid)
        end
        if not rec and not guid then return end
        if not rec then rec = Core.UnknownSoulRecord(0) end

        local shardLabel = Core.Gradient(Text.SOUL_SHARD_NAME, Core.GRADIENT_HEADING)
        local kept = {}
        local num = tooltip.NumLines and tooltip:NumLines() or 0
        local gameLines
        if type(data.lines) == "table" then
            gameLines = {}
            for _, line in ipairs(data.lines) do
                if type(line) == "table" and type(line.leftText) == "string" and not ns.Game.IsSecret(line.leftText) then
                    gameLines[line.leftText] = true
                end
            end
        end
        for i = 2, num do
            local left = TooltipLine(tooltip, "Left", i)
            local txt = left and left.GetText and left:GetText()
            if type(txt) == "string" and txt ~= "" and not ns.Game.IsSecret(txt)
                and (not gameLines or gameLines[txt])
                and not IsCreatedByLine(txt) and txt ~= shardLabel then
                local lr, lg, lb = 1, 1, 1
                if left.GetTextColor then lr, lg, lb = left:GetTextColor() end
                kept[#kept + 1] = { txt, lr, lg, lb }
            end
        end

        local tier = rec.tier or "unknown"
        local tr, tg, tb = Core.SoulTierColour(tier)
        local line1 = TooltipLine(tooltip, "Left", 1)
        if line1 then
            if shared then
                line1:SetText(shared.title)
            elseif hidden then
                line1:SetText(hidden)
            else
                line1:SetText(Core.SoulTooltipTitle(rec, Text))
            end
            line1:SetTextColor(tr, tg, tb)
        end

        local nextIdx = 2
        AddOrReuseLine(tooltip, nextIdx, shardLabel, 1, 1, 1)
        nextIdx = nextIdx + 1

        local detail
        if shared then
            detail = shared.detail
        else
            detail = Core.SoulDetailLine(rec, Text, rec.kind == "player" and ns.Souls.ClassInfo(rec.rank) or nil)
        end
        local place = type(rec.place) == "string" and rec.place ~= "" and rec.place or nil
        if detail and place then
            AddOrReuseDoubleLine(tooltip, nextIdx, detail, place, 0.78, 0.78, 0.78, 0.65, 0.65, 0.65)
            nextIdx = nextIdx + 1
        elseif detail then
            AddOrReuseLine(tooltip, nextIdx, detail, 0.78, 0.78, 0.78)
            nextIdx = nextIdx + 1
        elseif place then
            AddOrReuseLine(tooltip, nextIdx, place, 0.65, 0.65, 0.65)
            nextIdx = nextIdx + 1
        end
        local isRef = (tooltip == ItemRefTooltip)
        if rec.locked then
            if guid and not isRef then
                AddOrReuseDoubleLine(tooltip, nextIdx, Text.SOUL_UNLOCK_HINT, Text.SOUL_LOCKED,
                    NOTE[1], NOTE[2], NOTE[3], LABEL[1], LABEL[2], LABEL[3])
            else
                AddOrReuseLine(tooltip, nextIdx, Text.SOUL_LOCKED, LABEL[1], LABEL[2], LABEL[3])
            end
            nextIdx = nextIdx + 1
        elseif guid and not isRef then
            AddOrReuseLine(tooltip, nextIdx, Text.SOUL_LOCK_HINT, NOTE[1], NOTE[2], NOTE[3])
            nextIdx = nextIdx + 1
        end
        for _, extra in ipairs(kept) do
            AddOrReuseLine(tooltip, nextIdx, extra[1], extra[2], extra[3], extra[4])
            nextIdx = nextIdx + 1
        end
        for i = nextIdx, num do
            local left = TooltipLine(tooltip, "Left", i)
            local right = TooltipLine(tooltip, "Right", i)
            if left then left:SetText(""); left:Hide() end
            if right then right:SetText(""); right:Hide() end
        end
        if tooltip.Show then tooltip:Show() end
        if gameLines then Tips.SealTooltip(tooltip, nextIdx - 1) end
        return
    end

    local freeLine = IsStoneItem(itemId) and DropOwnMadeByLine(tooltip) or nil
    if ns.Souls.DisplayOn and not ns.Souls.DisplayOn() then
        if freeLine and tooltip.Show then tooltip:Show() end
        return
    end
    local guid = ResolveItemGuid(tooltip, data)
    local weaponRec, weaponHidden = ns.Souls.GetWeaponSoul(itemId, data.guid)
    if weaponRec then
        AddSoulLine(tooltip, weaponRec, weaponHidden)
        return
    end
    local stoneRec, stoneHidden = ns.Souls.GetStoneByGuid(guid)
    if stoneRec then
        local tr, tg, tb = Core.SoulTierColour(stoneRec.tier)
        local soulLabel = Core.Gradient(Text.SOUL_LABEL, Core.GRADIENT_HEADING)
        local soulName = stoneHidden or Core.SoulDisplayName(stoneRec, Text)
        local left = freeLine and TooltipLine(tooltip, "Left", freeLine)
        local right = freeLine and TooltipLine(tooltip, "Right", freeLine)
        if left and right then
            left:SetText(soulLabel); left:SetTextColor(LABEL[1], LABEL[2], LABEL[3]); left:Show()
            right:SetText(soulName); right:SetTextColor(tr, tg, tb); right:Show()
        else
            tooltip:AddDoubleLine(soulLabel, soulName, LABEL[1], LABEL[2], LABEL[3], tr, tg, tb)
        end
        if stoneRec.kind == "player" then
            local detail = Core.SoulDetailLine(stoneRec, Text, ns.Souls.ClassInfo(stoneRec.rank))
            if detail then tooltip:AddLine(detail, 0.78, 0.78, 0.78, true) end
        end
    end
    if (stoneRec or freeLine) and tooltip.Show then tooltip:Show() end
end

local function OnUnitTooltip(tooltip, data)
    if not ns.Souls or (ns.Souls.DisplayOn and not ns.Souls.DisplayOn()) or not tooltip then return end
    local guid = data and data.guid
    if not guid and tooltip.GetUnit then
        local _, unit = tooltip:GetUnit()
        if unit then guid = ns.Game.Plain(UnitGUID, unit) end
    end
    if not guid or ns.Game.IsSecret(guid) then return end
    local rec, hidden = ns.Souls.GetDemonSoul(guid)
    if not rec then return end

    local tr, tg, tb = ns.Core.SoulTierColour(rec.tier)
    local value = hidden or ns.Core.SoulDisplayName(rec, Text)
    local soulLabel = ns.Core.Gradient(Text.SOUL_LABEL, ns.Core.GRADIENT_HEADING)
    local num = tooltip.NumLines and tooltip:NumLines() or 0
    local playerName = ns.Game.Plain(UnitName, "player")
    local replaced = false
    for i = 2, num do
        local left = TooltipLine(tooltip, "Left", i)
        local right = TooltipLine(tooltip, "Right", i)
        local txt = left and left.GetText and left:GetText()
        if right and type(txt) == "string" and not ns.Game.IsSecret(txt) and (i == 2 or (playerName and txt:find(playerName, 1, true))) then
            left:SetText(soulLabel)
            left:SetTextColor(LABEL[1], LABEL[2], LABEL[3])
            right:SetText(value)
            right:SetTextColor(tr, tg, tb)
            right:Show()
            replaced = true
            break
        end
    end
    if not replaced then
        tooltip:AddDoubleLine(soulLabel, value, LABEL[1], LABEL[2], LABEL[3], tr, tg, tb)
    end
    if tooltip.Show then tooltip:Show() end
end

local function OnSetItemRef(link, text)
    if not ns.Souls or type(link) ~= "string" or type(ItemRefTooltip) ~= "table" then return end
    if ItemRefTooltip.IsShown and not ItemRefTooltip:IsShown() then return end
    local itemId = tonumber(link:match("^item:(%d+)"))
    if itemId ~= ns.Core.SOUL_SHARD_ITEM then return end
    local shared = ns.Souls.GetShared(link)
    if shared then
        OnItemTooltip(ItemRefTooltip, { id = itemId, shared = shared })
        return
    end
    local title = type(text) == "string" and text:match("%[(.-)%]")
    if not title or title == "" then return end
    local rec, hidden, guid = ns.Souls.GetByTitle(title)
    if rec then
        OnItemTooltip(ItemRefTooltip, { id = itemId, guid = guid, record = rec, hidden = hidden })
    end
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)
    if Enum.TooltipDataType.Spell then TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, OnSpellTooltip) end
end

if type(hooksecurefunc) == "function" and type(SetItemRef) == "function" then
    hooksecurefunc("SetItemRef", OnSetItemRef)
end

Tips._OnItemTooltip = OnItemTooltip
Tips._OnUnitTooltip = OnUnitTooltip
Tips._OnSpellTooltip = OnSpellTooltip
Tips._OnSetItemRef = OnSetItemRef
