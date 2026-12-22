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

-- what's new window after update
local _, ns = ...
local Core, Window, Text, release = ns.Core, ns.SettingsWindow, ns.Text, ns.ReleaseNotes
local News = {}
ns.WhatsNew = News

local card, invite, scroll
local pending, fromSettings, viewingInvite, restoreLayout = false, false, false, false
local draft = release.version == "unreleased"

local function Account()
    if type(NecrosisOGNewsDB) ~= "table" then NecrosisOGNewsDB = {} end
    return NecrosisOGNewsDB
end

local function MarkSeen()
    local account = Account()
    if draft then
        account.draftSeen = true
    elseif Core.NewerRelease(release.version, account.seen) then
        account.seen = release.version
    end
end

function News.Available()
    if Core.IsRetail() then return false end
    return (draft or release.version == ns.Version() or Core.NewerRelease(ns.Version(), release.version)) and #release.highlights > 0
end

local function General()
    Window.Open()
    Window.ShowPage(1)
end

local function Closed()
    if viewingInvite or not UIParent:IsShown() then return end
    if fromSettings then
        fromSettings = false
        General()
    elseif restoreLayout and ns.placing then
        ns.UnlockPanel.Show()
    end
    restoreLayout = false
end

-- small box with discord link for copy
local function ShowInvite()
    if not invite then
        invite = ns.Dialog.New({ name = "NecrosisOGDiscordInvite", title = Text.NEWS_DISCORD })
        invite.yes:Hide()
        invite.no:ClearAllPoints()
        invite.no:SetPoint("BOTTOM", invite.frame, "BOTTOM", 0, 14)
        invite.no:SetText(Text.NEWS_CLOSE)
        invite.no:SetScript("OnClick", function() invite.frame:Hide() end)
        invite.text:SetText(IsMacClient and IsMacClient() and Text.NEWS_COPY_MAC or Text.NEWS_COPY)
        invite.Fit()
        invite.frame:SetHeight(invite.frame:GetHeight() + 34)
        local box = CreateFrame("EditBox", nil, invite.frame, "InputBoxTemplate")
        box:SetAutoFocus(false)
        box:SetSize(310, 24)
        box:SetPoint("TOP", invite.text, "BOTTOM", 0, -5)
        box:SetScript("OnEscapePressed", function() invite.frame:Hide() end)
        box:SetScript("OnTextChanged", function(self, userInput)
            if userInput then self:SetText(release.discord); self:HighlightText() end
        end)
        invite.box = box
        invite.frame:HookScript("OnHide", function()
            if not UIParent:IsShown() then return end
            box:ClearFocus()
            viewingInvite = false
            card:Show()
        end)
    end
    viewingInvite = true
    invite.frame:ClearAllPoints()
    local x, y = card:GetCenter()
    local scale = card:GetEffectiveScale() / invite.frame:GetEffectiveScale()
    invite.frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * scale, y * scale)
    card:Hide()
    invite.frame:Show()
    invite.box:SetText(release.discord)
    invite.box:SetFocus()
    invite.box:HighlightText()
end

local function IconOf(key)
    local id = ({ wrack = Core.SPELLS.wrack, shadowVulnerability = Core.SHADOW_VULNERABILITY.debuff,
        shadowAndFlame = Core.SHADOW_AND_FLAME.talent, corruption = Core.SPELLS.corruption,
        lifeTap = Core.SPELLS.lifeTap })[key]
    if key == "assign" then return Core.ASSIGN_MENU_ICON end
    if key == "sphere" then return "Interface\\Icons\\INV_Misc_Gem_Amethyst_02" end
    if key == "smartRotation" then
        if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("SmartRotation") then
            return "Interface\\AddOns\\SmartRotation\\Assets\\AddonIcon"
        end
        id = Core.SPELLS.lifeTap[1] and Core.SPELLS.lifeTap or Core.SPELLS.corruption
    end
    return id and ns.Game.Plain(C_Spell.GetSpellTexture, id[1])
end

local function Format(words, rest)
    words = words:gsub("%[gold%](.-)%[/gold%]", function(inner) return "|cffffd100" .. inner .. "|r" .. rest end)
    words = words:gsub("%[epic%](.-)%[/epic%]", function(inner) return (Core.SOUL_TIER_HEX.epic or "|cffa335ee") .. inner .. "|r" .. rest end)
    words = words:gsub("%[legendary%](.-)%[/legendary%]", function(inner) return (Core.SOUL_TIER_HEX.legendary or "|cffff8000") .. inner .. "|r" .. rest end)
    words = words:gsub("%[grad%](.-)%[/grad%]", function(inner)
        return Core.Gradient(inner, Core.GRADIENT_HEADING) .. rest
    end)
    words = words:gsub("%[icon:(%w+)%](.-)%[/icon%]", function(key, inner)
        local picture = IconOf(key)
        local own = type(picture) == "string" and picture:find("AddOns", 1, true)
        local trim = own and "" or ":64:64:5:59:5:59"
        local mark = picture and ("|T" .. picture .. ":14:14:0:-1" .. trim .. "|t ") or ""
        return mark .. "|cffffd100" .. inner .. "|r" .. rest
    end)
    return words
end

local function Create()
    card = CreateFrame("Frame", "NecrosisOGWhatsNew", UIParent)
    local title, heading = Window.ClassicFrame(card, Text.SETTINGS_TITLE)
    if ns.WindowStack then ns.WindowStack.RegisterLoginCard(card) end
    heading:SetText(Text.NEWS_TITLE)
    local version = card:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    version:SetPoint("LEFT", title, "RIGHT", 4, 0)
    version:SetTextColor(99 / 255, 227 / 255, 20 / 255)
    version:SetText(Text.SETTINGS_VERSION:format(draft and ns.Version() or release.version))
    card:SetScript("OnDragStop", card.StopMovingOrSizing)
    local page = Window.NewPage(card)
    local leftInset, rightInset = 2, 4
    local width = Window.PAGE_WIDTH - leftInset - rightInset
    scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true
    scroll:SetPoint("TOPLEFT", page, "TOPLEFT", leftInset, 0)
    scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -rightInset, 48)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(width, 1)
    scroll:SetScrollChild(body)
    local y = 0
    local function Line(words, font, gap)
        local line = body:CreateFontString(nil, "ARTWORK", font)
        line:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
        line:SetWidth(width)
        line:SetJustifyH("LEFT")
        line:SetText(words)
        y = y + line:GetStringHeight() + gap
    end
    if release.intro and Text[release.intro]:find("%S") then
        local intro = body:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        intro:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
        intro:SetWidth(width)
        intro:SetJustifyH("LEFT")
        intro:SetSpacing(1.5)
        intro:SetTextColor(0x87 / 255, 0xff / 255, 0xb5 / 255)
        intro:SetText(Format(Text[release.intro], "|cff87ffb5"))
        y = y + intro:GetStringHeight() + 14
    end
    local function Rows(rows)
        for _, row in ipairs(rows) do
            Line(Core.Gradient(Text[row[1]], Core.GRADIENT_HEADING), "GameFontNormal", 2)
            Line(Format(Text[row[2]], "|cffffffff"), "GameFontHighlightSmall", 9)
        end
    end
    -- one bullet row in list
    local function Bullet(row, last)
        local text = "- [gold]" .. Text[row[1]] .. ":[/gold] " .. Text[row[2]]:gsub("\n+", " ")
        local line = body:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        line:SetPoint("TOPLEFT", body, "TOPLEFT", 6, -y)
        line:SetWidth(width - 6)
        line:SetJustifyH("LEFT")
        line:SetSpacing(1.5)
        line:SetText(Format(text, "|cffffffff"))
        y = y + line:GetStringHeight() + (last and 10 or 5)
    end
    if release.releases and #release.releases > 0 then
        for _, group in ipairs(release.releases) do
            Line(Core.Gradient(group.version, Core.GRADIENT_HEADING), "GameFontNormalLarge", 4)
            for index, row in ipairs(group.items) do
                Bullet(row, index == #group.items)
            end
        end
    else
        if #release.fixes > 0 then
            Line(Core.Gradient(string.format(Text.NEWS_HIGHLIGHTS, release.featureVersion), Core.GRADIENT_HEADING), "GameFontNormalLarge", 6)
        end
        Rows(release.highlights)
        for _, group in ipairs(release.fixes) do
            Line(Core.Gradient(string.format(Text.NEWS_FIXES, group.version), Core.GRADIENT_HEADING), "GameFontNormalLarge", 6)
            Rows(group.rows)
        end
    end
    body:SetHeight(math.max(1, y))
    local function Button(words, x, w, click)
        local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
        button:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", x, 14)
        button:SetSize(w, 24)
        button:SetText(words)
        if Window.FitButton then Window.FitButton(button) end
        button:SetScript("OnClick", click)
        ns.Sounds.Button(button)
        return button
    end
    Button(Text.SET_OPEN, 0, 100, function() fromSettings = true; card:Hide() end)
    local colour = RAID_CLASS_COLORS and RAID_CLASS_COLORS.WARLOCK or { r = 0.58, g = 0.51, b = 0.79 }
    local logo = string.format("|T%s:16:16:0:0:64:64:0:64:0:64:%d:%d:%d|t ", Core.UiTexture("Discord"),
        math.floor(colour.r * 255 + 0.5), math.floor(colour.g * 255 + 0.5), math.floor(colour.b * 255 + 0.5))
    Button(logo .. Text.NEWS_DISCORD, 104, 115, ShowInvite)
    Button(Text.NEWS_CLOSE, 223, 67, function() card:Hide() end)
    table.insert(UISpecialFrames, card:GetName())
    card:Hide()
    card:SetScript("OnHide", Closed)
    ns.Sounds.Window(card)
end

function News.IsActive()
    return viewingInvite or (card and card:IsShown())
end

function News.Hide()
    fromSettings = false
    if card and card:IsShown() then card:Hide() end
end

-- open the card and mark it seen
function News.Show(manual)
    if not News.Available() then return end
    if not card then Create() end
    pending = false
    fromSettings = manual == true
    Window.Close()
    local layout = ns.UnlockPanel.Frame()
    restoreLayout = layout and layout:IsShown()
    ns.UnlockPanel.HideForWelcome()
    local place = ns.db.settingsWindow
    card:ClearAllPoints()
    card:SetPoint(place.point, UIParent, place.relativePoint, place.x, place.y)
    card:Show()
    card:Raise()
    scroll:SetVerticalScroll(0)
    MarkSeen()
end

local function Busy(module)
    local frame = module and module.Frame and module.Frame()
    return frame and frame:IsShown()
end

local function DialogOpen()
    for _, name in ipairs(UISpecialFrames) do
        if name:match("^NecrosisOG") and name ~= "NecrosisOGUnlockFrame" then
            local frame = _G[name]
            if frame and frame:IsShown() then return true end
        end
    end
    return false
end

-- wait when player is busy, then show
local function TryShow()
    if not pending then return end
    if ns.Game.InCombat() or not UIParent:IsShown() or ns.Welcome.IsActive()
        or ns.editMode or Busy(Window) or Busy(ns.FramePopout) or Busy(ns.SoulstoneShortcut)
        or Busy(ns.SummonQueue) or DialogOpen()
        or (ns.WindowStack and ns.WindowStack.AnyLoginCardShown(card)) then
        C_Timer.After(1, TryShow)
    else
        News.Show()
    end
end

table.insert(ns.onSphere, function()
    if not News.Available() then return end
    local account = Account()
    if ns.newCharacter then
        if not Core.NewerRelease(account.seen, nil) then MarkSeen() end
        return
    end
    pending = (draft and not account.draftSeen) or (not draft and Core.NewerRelease(release.featureVersion, account.seen))
    if pending then C_Timer.After(1, TryShow) end
end)
