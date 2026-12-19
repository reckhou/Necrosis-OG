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

-- small confirm box of the add on
local _, ns = ...
local Core = ns.Core

local Dialog = {}
ns.Dialog = Dialog

local STACK_VERSION = 2
local STACK_TIERS = {
    window = { base = 50, step = 50 },
    dialog = { base = 2000, step = 50 },
}
local MAX_CHILD_OFFSET = 40

-- set up window stack, which window on top
local function InitWindowStack()
    local stack = _G.NOG_SR_WindowStack
    if type(stack) == "table" and (stack.version or 0) >= STACK_VERSION then
        return stack
    end
    stack = type(stack) == "table" and stack or {}
    stack.version = STACK_VERSION
    stack.tiers = stack.tiers or { window = {}, dialog = {} }
    stack.tierOf = stack.tierOf or {}
    stack.loginCards = stack.loginCards or {}

    local function InCombat()
        return type(InCombatLockdown) == "function" and InCombatLockdown() == true
    end

    local function ProtectedInCombat(frame)
        return frame and frame.IsProtected and frame:IsProtected() and InCombat()
    end

    local function ClampOutOfBand(root)
        if not (root and root.GetChildren and root.GetFrameLevel) then return end
        if ProtectedInCombat(root) then return end
        local rootLevel = root:GetFrameLevel() or 0
        local rootStrata = root.GetFrameStrata and root:GetFrameStrata()
        local function Walk(parent)
            if not parent.GetChildren then return end
            local parentLevel = parent.GetFrameLevel and parent:GetFrameLevel() or rootLevel
            local children = { parent:GetChildren() }
            for i = 1, #children do
                local child = children[i]
                if child and child.GetFrameLevel and not ProtectedInCombat(child) then
                    local childStrata = child.GetFrameStrata and child:GetFrameStrata()
                    local sameStrata = not rootStrata or not childStrata or childStrata == rootStrata
                    if sameStrata then
                        local offset = (child:GetFrameLevel() or rootLevel) - rootLevel
                        if offset >= MAX_CHILD_OFFSET then
                            if child.SetFrameLevel then child:SetFrameLevel(parentLevel + 1) end
                            if child.SetFixedFrameLevel then child:SetFixedFrameLevel(false) end
                        end
                        Walk(child)
                    end
                end
            end
        end
        Walk(root)
    end

    local function ApplyLevel(root, newLevel)
        if not (root and root.SetFrameLevel and root.GetFrameLevel) then return end
        if ProtectedInCombat(root) then return end
        ClampOutOfBand(root)
        local oldLevel = root:GetFrameLevel() or 0
        if oldLevel == newLevel then return end
        local rootStrata = root.GetFrameStrata and root:GetFrameStrata()
        local fixed = {}
        local function CollectFixed(parent)
            if not parent.GetChildren then return end
            local children = { parent:GetChildren() }
            for i = 1, #children do
                local child = children[i]
                if child and child.GetFrameLevel then
                    local childStrata = child.GetFrameStrata and child:GetFrameStrata()
                    local sameStrata = not rootStrata or not childStrata or childStrata == rootStrata
                    if sameStrata then
                        if child.HasFixedFrameLevel and child:HasFixedFrameLevel() then
                            local offset = (child:GetFrameLevel() or oldLevel) - oldLevel
                            if offset < MAX_CHILD_OFFSET then
                                fixed[#fixed + 1] = { frame = child, offset = offset }
                            end
                        end
                        CollectFixed(child)
                    end
                end
            end
        end
        CollectFixed(root)
        root:SetFrameLevel(newLevel)
        for i = 1, #fixed do
            local item = fixed[i]
            if not ProtectedInCombat(item.frame) then
                local target = newLevel + item.offset
                if target < 0 then target = 0 end
                item.frame:SetFrameLevel(target)
            end
        end
    end

    local function LayoutTier(tier)
        local list = stack.tiers[tier]
        local cfg = STACK_TIERS[tier]
        if not (list and cfg) then return end
        for i = 1, #list do
            ApplyLevel(list[i], cfg.base + (i - 1) * cfg.step)
        end
    end

    local function HookSurface(surface, root)
        if not (surface and root and surface.HookScript) then return end
        if surface._nogStackHooked then return end
        if surface.IsProtected and surface:IsProtected() then return end
        if surface.HasScript and not surface:HasScript("OnMouseDown") then return end
        surface._nogStackHooked = true
        surface:HookScript("OnMouseDown", function()
            stack.BringToFront(root)
        end)
    end

    function stack.HookDescendants(root)
        if not (root and root.GetChildren) then return end
        local rootStrata = root.GetFrameStrata and root:GetFrameStrata()
        local function Walk(parent)
            if not parent.GetChildren then return end
            local children = { parent:GetChildren() }
            for i = 1, #children do
                local child = children[i]
                if child then
                    local childStrata = child.GetFrameStrata and child:GetFrameStrata()
                    local sameStrata = not rootStrata or not childStrata or childStrata == rootStrata
                    if sameStrata then
                        if not child.IsMouseEnabled or child:IsMouseEnabled() then
                            HookSurface(child, root)
                        end
                        Walk(child)
                    end
                end
            end
        end
        Walk(root)
    end

    -- put this window in front of others
    function stack.BringToFront(frame)
        local tier = stack.tierOf[frame]
        if not tier then return end
        local list = stack.tiers[tier]
        local cfg = STACK_TIERS[tier]
        if not (list and cfg) then return end
        stack.HookDescendants(frame)
        local count = #list
        if list[count] ~= frame then
            for i = 1, count do
                if list[i] == frame then
                    table.remove(list, i)
                    break
                end
            end
            list[#list + 1] = frame
            LayoutTier(tier)
        else
            ApplyLevel(frame, cfg.base + (count - 1) * cfg.step)
        end
        if frame.Raise and not ProtectedInCombat(frame) then frame:Raise() end
    end

    function stack.Register(frame, tier)
        if not frame then return end
        tier = STACK_TIERS[tier] and tier or "window"
        local existing = stack.tierOf[frame]
        if existing then
            if existing ~= tier then
                local oldList = stack.tiers[existing]
                for i = 1, #oldList do
                    if oldList[i] == frame then table.remove(oldList, i); break end
                end
                LayoutTier(existing)
                stack.tierOf[frame] = tier
                local list = stack.tiers[tier]
                list[#list + 1] = frame
                LayoutTier(tier)
            end
            return
        end
        stack.tierOf[frame] = tier
        local list = stack.tiers[tier]
        list[#list + 1] = frame
        LayoutTier(tier)
        if frame.HookScript then
            if not frame.HasScript or frame:HasScript("OnShow") then
                frame:HookScript("OnShow", function(self) stack.BringToFront(self) end)
            end
            if not frame.HasScript or frame:HasScript("OnDragStart") then
                frame:HookScript("OnDragStart", function(self) stack.BringToFront(self) end)
            end
        end
        HookSurface(frame, frame)
        stack.HookDescendants(frame)
    end

    function stack.RegisterLoginCard(frame)
        if not frame then return end
        for i = 1, #stack.loginCards do
            if stack.loginCards[i] == frame then return end
        end
        stack.loginCards[#stack.loginCards + 1] = frame
    end

    function stack.AnyLoginCardShown(exclude)
        for i = 1, #stack.loginCards do
            local card = stack.loginCards[i]
            if card and card ~= exclude and card.IsShown and card:IsShown() then
                return true
            end
        end
        return false
    end

    _G.NOG_SR_WindowStack = stack
    return stack
end

local WindowStack = InitWindowStack()
ns.WindowStack = WindowStack
Dialog.Stack = WindowStack

local DIALOG_PAD, DIALOG_TITLE, DIALOG_INNER = 14, 24, 360
local DIALOG_BUTTON_WIDTH, DIALOG_FOOTER, DIALOG_GAP = 170, 22, 6
local DIALOG_CHECK_HEIGHT, DIALOG_CHECK_GAP = 22, 6
local DIALOG_BODY_TOP = DIALOG_PAD + DIALOG_TITLE
local DIALOG_TEXT_GAP = 12
local DIALOG_BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
}

-- make new box with yes and no button
function Dialog.New(opts)
    local name, secure, reload = opts.name, opts.secure == true, opts.reload == true
    local frame = CreateFrame("Frame", name, UIParent,
        secure and "SecureHandlerStateTemplate, BackdropTemplate" or "BackdropTemplate")
    frame:SetWidth(DIALOG_INNER + DIALOG_PAD * 2)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    if frame.SetBackdrop then frame:SetBackdrop(DIALOG_BACKDROP) end
    if ns.SettingsWindow and ns.SettingsWindow.TrackScale then
        ns.SettingsWindow.TrackScale(frame, secure or reload)
    end

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOP", frame, "TOP", 0, -DIALOG_PAD)
    title:SetJustifyH("CENTER")
    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", frame, "TOPLEFT", DIALOG_PAD, -(DIALOG_TITLE + DIALOG_PAD - 4))
    divider:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -DIALOG_PAD, -(DIALOG_TITLE + DIALOG_PAD - 4))
    divider:SetSize(1, 1)
    divider:SetColorTexture(0.78, 0.65, 0.35, 0.45)

    local text = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("TOPLEFT", frame, "TOPLEFT", DIALOG_PAD, -DIALOG_BODY_TOP)
    text:SetWidth(DIALOG_INNER)
    text:SetJustifyH("CENTER")

    local ruleY = DIALOG_PAD + DIALOG_FOOTER + DIALOG_GAP
    local rule = frame:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", DIALOG_PAD, ruleY)
    rule:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -DIALOG_PAD, ruleY)
    rule:SetSize(1, 1)
    rule:SetColorTexture(1, 1, 1, 0.16)

    local check, updateCheck
    if opts.checkText then
        check = CreateFrame("CheckButton", opts.checkName, frame, "UICheckButtonTemplate")
        check:SetSize(DIALOG_CHECK_HEIGHT, DIALOG_CHECK_HEIGHT)
        check.label = check:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        check.label:SetPoint("LEFT", check, "RIGHT", 2, 0)
        check.label:SetText(opts.checkText)
        local labelWidth = check.label.GetStringWidth and check.label:GetStringWidth() or 0
        check:SetPoint("BOTTOMLEFT", rule, "TOP", -(DIALOG_CHECK_HEIGHT + 2 + labelWidth) / 2, DIALOG_CHECK_GAP)
        ns.Sounds.Check(check)
        updateCheck = function()
            local on = check:GetChecked() == true
            check:SetAlpha(on and 1 or 0.5)
            if on then
                check.label:SetTextColor(99 / 255, 227 / 255, 20 / 255)
            else
                check.label:SetTextColor(0.5, 0.5, 0.5)
            end
        end
        check:HookScript("OnClick", updateCheck)
        updateCheck()
    end

    local function Button(buttonName, x, action)
        local button = CreateFrame("Button", buttonName, frame,
            action and "SecureActionButtonTemplate, UIPanelButtonTemplate" or "UIPanelButtonTemplate")
        button:SetSize(DIALOG_BUTTON_WIDTH, DIALOG_FOOTER)
        button:SetPoint("BOTTOM", frame, "BOTTOM", x, DIALOG_PAD)
        button:RegisterForClicks("AnyUp")
        if action then
            button:SetAttribute("useOnKeyDown", false)
        end
        if secure then SecureHandlerSetFrameRef(button, "dialog", frame) end
        return button
    end
    local half = DIALOG_BUTTON_WIDTH / 2 + DIALOG_GAP / 2
    local dialog = { frame = frame, title = title, text = text, check = check, UpdateCheck = updateCheck }
    dialog.yes = Button(opts.yesName or name .. "Yes", -half, secure or reload)
    dialog.no = Button(opts.noName or name .. "No", half, secure)
    if reload then
        dialog.yes:SetAttribute("type", "macro")
        dialog.yes:SetAttribute("macrotext", "/reload")
    end

    function dialog.SetTitle(words) title:SetText(Core.Gradient(words, Core.GRADIENT_TITLE)) end
    function dialog.Fit()
        local height = text.GetStringHeight and text:GetStringHeight() or 0
        local checkSpace = check and (DIALOG_CHECK_HEIGHT + DIALOG_CHECK_GAP) or 0
        frame:SetHeight(DIALOG_BODY_TOP + height + DIALOG_TEXT_GAP + checkSpace + 1 + DIALOG_FOOTER + DIALOG_GAP + DIALOG_PAD)
    end
    if opts.title then dialog.SetTitle(opts.title) end
    dialog.Fit()
    frame:Hide()
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, name) end
    ns.Sounds.Dialog(frame)
    ns.Sounds.Button(dialog.yes, "yes")
    ns.Sounds.Button(dialog.no, "cancel")
    WindowStack.Register(frame, "dialog")
    return dialog
end
