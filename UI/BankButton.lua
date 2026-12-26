local _, ns = ...

local BankBtn = {}
ns.BankButton = BankBtn

BankBtn.bar = nil
BankBtn.moveToBtn = nil
BankBtn.moveFromBtn = nil
BankBtn.modeBtn = nil
BankBtn.fixPinsBtn = nil
BankBtn.menu = nil
BankBtn.menuCatcher = nil
BankBtn._updateScheduled = false
BankBtn._bankHooksInstalled = false

local BUTTON_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 8,
    edgeSize = 10,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function GetSelectedTarget()
    return ns.BankMove and ns.BankMove.GetSelectedTarget() or "ALL"
end

local function GetSelectedPlayerBag()
    return ns.BankMove and ns.BankMove.GetSelectedPlayerBag() or "ALL"
end

local function GetTransferMode()
    return ns.BankMove and ns.BankMove.GetTransferMode() or "MATCH"
end

local function GetModeShortLabel(mode)
    if mode == "ALL_ITEMS" then
        return ns.L.BANK_MODE_ALL_SHORT
    elseif mode == "RULES" then
        return ns.L.BANK_MODE_RULES_SHORT
    end
    return ns.L.BANK_MODE_MATCH_SHORT
end

local function GetModeLongLabel(mode)
    if mode == "ALL_ITEMS" then
        return ns.L.BANK_MODE_ALL
    elseif mode == "RULES" then
        return ns.L.BANK_MODE_RULES
    end
    return ns.L.BANK_MODE_MATCH
end

local function FormatFallbackReason(reason)
    if reason == "NOT_PURCHASED" then
        return ns.L.BANK_REASON_NOT_PURCHASED
    elseif reason == "NO_BAG_EQUIPPED" then
        return ns.L.BANK_REASON_NO_BAG
    elseif reason == "INCOMPATIBLE" then
        return ns.L.BANK_REASON_INCOMPATIBLE
    end
    return ns.L.BANK_REASON_FULL
end

local function CountUsedSlots(bagID, numSlots)
    local used = 0
    for slot = 1, (numSlots or 0) do
        if ns.Api.GetContainerItemID(bagID, slot) then
            used = used + 1
        end
    end
    return used
end

local function ShowMoveToTooltip(anchor)
    if not GameTooltip or (BankBtn.menu and BankBtn.menu:IsShown()) then
        return
    end
    local target = GetSelectedTarget()
    local playerBag = GetSelectedPlayerBag()
    local mode = GetTransferMode()
    local queue, stats = ns.BankMove.ScanMoveTo(target, mode, playerBag)

    GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(
        string.format(ns.L.BANK_BTN_MOVE_TO_TITLE, ns.Database.GetBankTargetDisplayName(target)),
        0.31, 0.76, 0.97
    )
    GameTooltip:AddLine(
        string.format(
            ns.L.BANK_BTN_ACTIVE_FILTER,
            GetModeLongLabel(mode),
            ns.Database.GetPlayerBagDisplayName(playerBag),
            ns.Database.GetBankTargetDisplayName(target)
        ),
        0.75, 0.85, 0.95, true
    )
    GameTooltip:AddLine(" ")

    if stats.count == 0 then
        GameTooltip:AddLine(ns.L.BANK_BTN_MOVE_TO_EMPTY, 0.75, 0.75, 0.75, true)
    else
        GameTooltip:AddLine(string.format(ns.L.BANK_BTN_SUMMARY, stats.count, stats.totalUnits), 0.9, 0.9, 0.9)
        local limit = math.min(#queue, 14)
        for i = 1, limit do
            local entry = queue[i]
            local label = entry.link or entry.name
            if entry.amount and entry.amount > 1 then
                label = label .. " x" .. tostring(entry.amount)
            end
            if entry.minKeep and entry.minKeep > 0 then
                label = label .. " |cff80cbc4(" .. string.format(ns.L.SELL_BTN_KEEP_SUFFIX, entry.minKeep) .. ")|r"
            end
            local dstLabel = ns.Database.GetBankTargetDisplayName(entry.dstKey, true)
            if entry.usedFallback then
                dstLabel = "|cffffb74d" .. dstLabel .. " (" .. FormatFallbackReason(entry.fallbackReason) .. ")|r"
            end
            GameTooltip:AddDoubleLine(label, "-> " .. dstLabel, 1, 1, 1, 0.65, 0.88, 1.0)
        end
        if #queue > limit then
            GameTooltip:AddLine(string.format(ns.L.SELL_BTN_TOOLTIP_MORE, #queue - limit), 0.7, 0.7, 0.7)
        end
    end

    if stats.skippedCount > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(ns.L.BANK_BTN_SKIPPED_COUNT, stats.skippedCount), 1.0, 0.6, 0.35)
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.L.BANK_BTN_HINT, 0.65, 0.85, 1.0, true)
    GameTooltip:Show()
end

local function ShowMoveFromTooltip(anchor)
    if not GameTooltip or (BankBtn.menu and BankBtn.menu:IsShown()) then
        return
    end
    local target = GetSelectedTarget()
    local playerBag = GetSelectedPlayerBag()
    local mode = GetTransferMode()
    local queue, stats = ns.BankMove.ScanMoveFrom(target, mode, playerBag)

    GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(
        string.format(ns.L.BANK_BTN_MOVE_FROM_TITLE, ns.Database.GetBankTargetDisplayName(target)),
        0.31, 0.76, 0.97
    )
    GameTooltip:AddLine(
        string.format(
            ns.L.BANK_BTN_ACTIVE_FILTER,
            GetModeLongLabel(mode),
            ns.Database.GetPlayerBagDisplayName(playerBag),
            ns.Database.GetBankTargetDisplayName(target)
        ),
        0.75, 0.85, 0.95, true
    )
    GameTooltip:AddLine(" ")

    if stats.count == 0 then
        GameTooltip:AddLine(ns.L.BANK_BTN_MOVE_FROM_EMPTY, 0.75, 0.75, 0.75, true)
    else
        GameTooltip:AddLine(string.format(ns.L.BANK_BTN_SUMMARY, stats.count, stats.totalUnits), 0.9, 0.9, 0.9)
        local limit = math.min(#queue, 14)
        for i = 1, limit do
            local entry = queue[i]
            local label = entry.link or entry.name
            if entry.amount and entry.amount > 1 then
                label = label .. " x" .. tostring(entry.amount)
            end
            local srcLabel = ns.Database.GetBankTargetDisplayName(entry.srcKey, true)
            GameTooltip:AddDoubleLine(label, "<- " .. srcLabel, 1, 1, 1, 0.55, 0.95, 0.65)
        end
        if #queue > limit then
            GameTooltip:AddLine(string.format(ns.L.SELL_BTN_TOOLTIP_MORE, #queue - limit), 0.7, 0.7, 0.7)
        end
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.L.BANK_BTN_HINT, 0.65, 0.85, 1.0, true)
    GameTooltip:Show()
end

local function ShowModeTooltip(anchor)
    if not GameTooltip or (BankBtn.menu and BankBtn.menu:IsShown()) then
        return
    end
    local target = GetSelectedTarget()
    local playerBag = GetSelectedPlayerBag()
    local mode = GetTransferMode()

    GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ns.L.BANK_MODE_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
    GameTooltip:AddLine(
        string.format(
            ns.L.BANK_BTN_ACTIVE_FILTER,
            GetModeLongLabel(mode),
            ns.Database.GetPlayerBagDisplayName(playerBag),
            ns.Database.GetBankTargetDisplayName(target)
        ),
        0.75, 0.85, 0.95, true
    )
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.L.BANK_MODE_DESC_MATCH, 0.9, 0.9, 0.9, true)
    GameTooltip:AddLine(ns.L.BANK_MODE_DESC_ALL, 0.9, 0.9, 0.9, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.L.BANK_MODE_HINT, 0.65, 0.85, 1.0, true)
    GameTooltip:Show()
end

local function ShowFixPinsTooltip(anchor)
    if not GameTooltip or (BankBtn.menu and BankBtn.menu:IsShown()) then
        return
    end
    local misplaced = ns.PositionLock and ns.PositionLock.ScanMisplaced("ALL") or {}
    GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ns.L.PIN_FIX_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
    GameTooltip:AddLine(" ")
    if #misplaced == 0 then
        GameTooltip:AddLine(ns.L.PIN_FIX_TOOLTIP_ALL_OK, 0.55, 0.95, 0.60)
    else
        GameTooltip:AddLine(string.format(ns.L.PIN_FIX_TOOLTIP_COUNT, #misplaced), 1.0, 0.85, 0.35)
        local limit = math.min(#misplaced, 10)
        for i = 1, limit do
            local m = misplaced[i]
            local dest = ns.PositionLock.FormatPinShort({ container = m.container, bag = m.toBag, slot = m.toSlot })
            GameTooltip:AddDoubleLine(m.link or m.name, "-> " .. dest, 1, 1, 1, 0.75, 0.88, 1.0)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.L.PIN_FIX_TOOLTIP_HINT, 0.65, 0.85, 1.0, true)
    GameTooltip:Show()
end

function BankBtn.HideMenu()
    if BankBtn.menu then
        BankBtn.menu:Hide()
    end
    if BankBtn.menuCatcher then
        BankBtn.menuCatcher:Hide()
    end
end

local function BuildTargetMenuRows(menu)
    menu.rows = menu.rows or {}
    for i = 1, #menu.rows do
        menu.rows[i]:Hide()
    end

    local activeMode = GetTransferMode()
    local selectedBag = GetSelectedPlayerBag()
    local selectedBank = GetSelectedTarget()
    local yOffset = -24
    local maxWidth = 235
    local rowIdx = 0

    local function AcquireMenuRow(idx)
        local row = menu.rows[idx]
        if not row then
            row = CreateFrame("Button", nil, menu)
            row:SetHeight(19)
            row:RegisterForClicks("LeftButtonUp")

            local selBg = row:CreateTexture(nil, "BACKGROUND")
            selBg:SetAllPoints(row)
            selBg:SetColorTexture(0.25, 0.55, 0.85, 0.22)
            selBg:Hide()
            row.selBg = selBg

            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(row)
            hl:SetColorTexture(1.0, 1.0, 1.0, 0.14)
            hl:SetBlendMode("ADD")
            row.hl = hl

            local check = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            check:SetPoint("LEFT", row, "LEFT", 4, 0)
            check:SetWidth(16)
            check:SetJustifyH("CENTER")
            row.check = check

            local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("LEFT", check, "RIGHT", 4, 0)
            label:SetJustifyH("LEFT")
            row.label = label

            menu.rows[idx] = row
        end
        return row
    end

    local function AddHeader(text)
        rowIdx = rowIdx + 1
        local row = AcquireMenuRow(rowIdx)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, yOffset)
        row.selBg:Hide()
        row.check:SetText("")
        row.label:SetText(text)
        if row.label.SetTextColor then
            row.label:SetTextColor(0.31, 0.76, 0.97)
        end
        row:SetScript("OnClick", nil)
        row:Show()
        yOffset = yOffset - 18
    end

    local function AddOption(text, isSel, enabled, color, onClick)
        rowIdx = rowIdx + 1
        local row = AcquireMenuRow(rowIdx)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, yOffset)
        row.label:SetText(text)
        row.check:SetText(isSel and "|cff4caf50>|r" or "")
        if isSel then row.selBg:Show() else row.selBg:Hide() end
        if row.label.SetTextColor then
            if isSel then
                row.label:SetTextColor(1.0, 1.0, 1.0)
            elseif not enabled then
                row.label:SetTextColor(0.55, 0.55, 0.55)
            elseif color then
                row.label:SetTextColor(color[1], color[2], color[3])
            else
                row.label:SetTextColor(0.88, 0.93, 0.98)
            end
        end
        row:SetScript("OnClick", onClick)
        row:Show()
        local rw = (row.label.GetStringWidth and row.label:GetStringWidth() or 170) + 40
        if rw > maxWidth then maxWidth = rw end
        yOffset = yOffset - 20
    end

    -- Section 1: Transfer Mode (simplified: Match or All only)
    AddHeader(ns.L.BANK_MENU_SECTION_MODE)
    local modes = {
        { key = "MATCH", label = ns.L.BANK_MODE_MATCH, color = { 0.55, 0.95, 0.65 } },
        { key = "ALL_ITEMS", label = ns.L.BANK_MODE_ALL, color = { 1.0, 0.84, 0.35 } },
    }
    for _, m in ipairs(modes) do
        local mKey = m.key
        AddOption(m.label, activeMode == mKey, true, m.color, function()
            ns.BankMove.SetTransferMode(mKey)
            BuildTargetMenuRows(menu)
            BankBtn.Update()
        end)
    end

    -- Section 2: Player Bag Filter (Inventory)
    yOffset = yOffset - 4
    AddHeader(ns.L.BANK_MENU_SECTION_PLAYER_BAG)
    AddOption(ns.L.BAG_TARGET_ALL, selectedBag == "ALL", true, nil, function()
        ns.BankMove.SetSelectedPlayerBag("ALL")
        BuildTargetMenuRows(menu)
        BankBtn.Update()
    end)
    local playerBags = ns.Api.GetPlayerBagContainers()
    for _, pb in ipairs(playerBags) do
        if pb.equipped then
            local used = CountUsedSlots(pb.bagID, pb.numSlots)
            local bName = (pb.bagIndex > 0 and pb.name and pb.name ~= "") and (" — " .. pb.name) or ""
            local lbl = string.format("%s%s (%d/%d)", ns.Database.GetPlayerBagDisplayName(pb.key), bName, used, pb.numSlots or 0)
            local pKey = pb.key
            AddOption(lbl, selectedBag == pKey, true, nil, function()
                ns.BankMove.SetSelectedPlayerBag(pKey)
                BuildTargetMenuRows(menu)
                BankBtn.Update()
            end)
        end
    end

    -- Section 3: Bank Container Filter
    yOffset = yOffset - 4
    AddHeader(ns.L.BANK_MENU_SECTION_BANK_BAG)
    AddOption(ns.L.BANK_TARGET_ALL, selectedBank == "ALL", true, nil, function()
        ns.BankMove.SetSelectedTarget("ALL")
        BuildTargetMenuRows(menu)
        BankBtn.Update()
    end)
    local bankContainers = ns.Api.GetBankContainers()
    for _, c in ipairs(bankContainers) do
        local label
        if c.key == "MAIN" then
            local used = CountUsedSlots(c.bagID, c.numSlots)
            label = string.format("%s (%d/%d)", ns.L.BANK_TARGET_MAIN, used, c.numSlots or 0)
        elseif c.purchased and c.equipped then
            local used = CountUsedSlots(c.bagID, c.numSlots)
            local bName = c.name and c.name ~= "" and (" — " .. c.name) or ""
            label = string.format("%s%s (%d/%d)", ns.Database.GetBankTargetDisplayName(c.key), bName, used, c.numSlots or 0)
        elseif c.purchased then
            label = string.format("%s (%s)", ns.Database.GetBankTargetDisplayName(c.key), ns.L.BANK_REASON_NO_BAG)
        else
            label = string.format("%s (%s)", ns.Database.GetBankTargetDisplayName(c.key), ns.L.BANK_REASON_NOT_PURCHASED)
        end
        local bKey = c.key
        AddOption(label, selectedBank == bKey, c.purchased and c.equipped, nil, function()
            ns.BankMove.SetSelectedTarget(bKey)
            BuildTargetMenuRows(menu)
            BankBtn.Update()
        end)
    end

    -- Section 4: Fallback toggle
    yOffset = yOffset - 4
    local settings = ns.db and ns.db.settings or {}
    rowIdx = rowIdx + 1
    local fbRow = AcquireMenuRow(rowIdx)
    fbRow:ClearAllPoints()
    fbRow:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, yOffset)
    fbRow.selBg:Hide()
    local isAny = (settings.bankFallbackMode or "ANY") == "ANY"
    fbRow.check:SetText(isAny and "|cff4caf50[x]|r" or "|cff888888[ ]|r")
    fbRow.label:SetText(ns.L.BANK_MENU_FALLBACK_ANY)
    if fbRow.label.SetTextColor then
        fbRow.label:SetTextColor(0.85, 0.90, 0.72)
    end
    fbRow:SetScript("OnClick", function()
        ns.db.settings.bankFallbackMode = isAny and "SKIP" or "ANY"
        ns.FireCallback("SETTINGS_CHANGED", "bankFallbackMode")
        BuildTargetMenuRows(menu)
        BankBtn.Update()
    end)
    fbRow:Show()
    local fw = (fbRow.label.GetStringWidth and fbRow.label:GetStringWidth() or 180) + 40
    if fw > maxWidth then maxWidth = fw end
    yOffset = yOffset - 20

    local finalW = math.max(235, math.min(340, math.ceil(maxWidth)))
    menu:SetWidth(finalW)
    for i = 1, rowIdx do
        menu.rows[i]:SetWidth(finalW - 12)
    end
    menu:SetHeight(math.abs(yOffset) + 10)
end

local function EnsureMenu()
    if BankBtn.menu then
        return BankBtn.menu
    end

    local catcher = CreateFrame("Button", "LockInventoryBankMenuCatcher", UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("DIALOG")
    catcher:SetFrameLevel(90)
    catcher:RegisterForClicks("LeftButtonDown", "RightButtonDown")
    catcher:SetScript("OnClick", function()
        BankBtn.HideMenu()
    end)
    catcher:Hide()
    BankBtn.menuCatcher = catcher

    local menu = CreateFrame("Frame", "LockInventoryBankTargetMenu", UIParent, "BackdropTemplate")
    menu:SetFrameStrata("TOOLTIP")
    menu:SetFrameLevel(100)
    menu:SetWidth(250)
    menu:SetClampedToScreen(true)
    menu:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    menu:SetBackdropColor(0.06, 0.07, 0.09, 0.97)
    menu:SetBackdropBorderColor(0.31, 0.76, 0.97, 0.95)
    menu:EnableMouse(true)

    local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -8)
    title:SetJustifyH("LEFT")
    title:SetText(ns.L.BANK_MENU_TITLE)
    if title.SetTextColor then
        title:SetTextColor(1.0, 0.85, 0.25)
    end
    menu.title = title
    menu.rows = {}

    menu:SetScript("OnHide", function()
        if BankBtn.menuCatcher then
            BankBtn.menuCatcher:Hide()
        end
    end)
    if UISpecialFrames then
        table.insert(UISpecialFrames, "LockInventoryBankTargetMenu")
    end

    menu:Hide()
    BankBtn.menu = menu
    return menu
end

function BankBtn.ToggleMenu(anchor)
    local menu = EnsureMenu()
    if menu:IsShown() then
        BankBtn.HideMenu()
        return
    end
    if GameTooltip then
        GameTooltip:Hide()
    end
    menu.title:SetText(ns.L.BANK_MENU_TITLE)
    BuildTargetMenuRows(menu)
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4)
    if BankBtn.menuCatcher then
        BankBtn.menuCatcher:Show()
    end
    menu:Show()
end

-- Create a sleek icon+label button matching BagLockButton's inventory footer style
local function CreateFooterButton(parent, name, iconTexture)
    local btn = CreateFrame("Button", name, parent, "BackdropTemplate")
    btn:SetHeight(20)
    btn:SetWidth(64)
    btn:SetBackdrop(BUTTON_BACKDROP)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetColorTexture(1.0, 1.0, 1.0, 0.14)
    hl:SetBlendMode("ADD")
    btn.highlight = hl

    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(13, 13)
    icon:SetPoint("LEFT", btn, "LEFT", 4, 0)
    icon:SetTexture(iconTexture)
    btn.icon = icon

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", icon, "RIGHT", 3, 0)
    label:SetJustifyH("LEFT")
    btn.text = label

    -- Keep GetText/SetText compatibility with Blizzard UIPanelButtonTemplate helpers & tests
    btn.SetText = function(self, text)
        self.text:SetText(text)
    end
    btn.GetText = function(self)
        return self.text:GetText()
    end

    return btn
end

local function UpdateFooterAnchor()
    if not BankBtn.bar or not BankFrame then
        return
    end
    local moneyFrame = BankFrame.MoneyFrame or _G.BankFrameMoneyFrame
    local offsetX = 8
    local offsetY = 8

    if moneyFrame and moneyFrame.GetBottom and moneyFrame.GetHeight and BankFrame.GetBottom then
        local mfBottom = moneyFrame:GetBottom()
        local mfHeight = moneyFrame:GetHeight()
        local bankBottom = BankFrame:GetBottom()
        if type(mfBottom) == "number" and type(mfHeight) == "number" and type(bankBottom) == "number" and mfHeight > 0 then
            local centeredY = (mfBottom + mfHeight * 0.5) - bankBottom - 10
            if centeredY >= 2 and centeredY <= 60 then
                offsetY = math.floor(centeredY + 0.5)
            end
        end
    end

    local baseLevel = BankFrame:GetFrameLevel() or 1
    if moneyFrame and moneyFrame.GetFrameLevel then
        baseLevel = math.max(baseLevel, moneyFrame:GetFrameLevel() or 1)
    end

    BankBtn.bar:ClearAllPoints()
    BankBtn.bar:SetPoint("BOTTOMLEFT", BankFrame, "BOTTOMLEFT", offsetX, offsetY)
    BankBtn.bar:SetFrameLevel(baseLevel + 8)
end

local function ResizeIconButton(btn, minW, maxW)
    local tw = (btn.text and btn.text.GetStringWidth and btn.text:GetStringWidth()) or 36
    if tw <= 0 then
        tw = 36
    end
    btn:SetWidth(math.max(minW or 48, math.min(maxW or 120, math.ceil(tw) + 25)))
end

function BankBtn.Init()
    if BankBtn.bar or not BankFrame then
        return
    end

    -- Invisible footer anchor container docked at BOTTOMLEFT of BankFrame (matching BagLockButton)
    local bar = CreateFrame("Frame", "LockInventoryBankBar", BankFrame)
    bar:SetHeight(20)
    bar:SetWidth(260)
    bar:SetClampedToScreen(true)

    -- 1. Fix Pins button (identical icon & behavior to the inventory Fix Pins button)
    local fixPinsBtn = CreateFrame("Button", "LockInventoryBankFixPinsBtn", bar, "BackdropTemplate")
    fixPinsBtn:SetHeight(20)
    fixPinsBtn:SetWidth(22)
    fixPinsBtn:SetPoint("LEFT", bar, "LEFT", 0, 0)
    fixPinsBtn:SetBackdrop(BUTTON_BACKDROP)
    fixPinsBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local fixHl = fixPinsBtn:CreateTexture(nil, "HIGHLIGHT")
    fixHl:SetAllPoints(fixPinsBtn)
    fixHl:SetColorTexture(1.0, 1.0, 1.0, 0.14)
    fixHl:SetBlendMode("ADD")

    local fixIcon = fixPinsBtn:CreateTexture(nil, "OVERLAY")
    fixIcon:SetSize(13, 13)
    fixIcon:SetPoint("CENTER", fixPinsBtn, "CENTER", 0, 0)
    fixIcon:SetTexture(ns.Constants.ICONS.REPOSITION)
    fixPinsBtn.icon = fixIcon

    local fixCount = fixPinsBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fixCount:SetPoint("LEFT", fixIcon, "RIGHT", 3, 0)
    fixCount:SetJustifyH("LEFT")
    fixCount:Hide()
    fixPinsBtn.countText = fixCount

    fixPinsBtn.SetText = function(self, text) self.countText:SetText(text) end
    fixPinsBtn.GetText = function(self) return self.countText:GetText() end

    fixPinsBtn:SetScript("OnClick", function(self, mouseButton)
        BankBtn.HideMenu()
        if ns.PositionLock then
            if mouseButton == "RightButton" then
                ns.PositionLock.FixPins("BANK")
            else
                ns.PositionLock.FixPins("ALL")
            end
        end
        BankBtn.Update()
        ShowFixPinsTooltip(self)
    end)
    fixPinsBtn:SetScript("OnEnter", function(self) ShowFixPinsTooltip(self) end)
    fixPinsBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- 2. Transfer Mode button (Match / All only; Right-Click opens bag/mode menu)
    local modeBtn = CreateFooterButton(bar, "LockInventoryBankModeBtn", ns.Constants.ICONS.BANK_MODE)
    modeBtn:SetPoint("LEFT", fixPinsBtn, "RIGHT", 3, 0)
    modeBtn:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            BankBtn.ToggleMenu(self)
            return
        end
        BankBtn.HideMenu()
        ns.BankMove.CycleTransferMode()
        BankBtn.Update()
        ShowModeTooltip(self)
    end)
    modeBtn:SetScript("OnEnter", function(self) ShowModeTooltip(self) end)
    modeBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- 3. Move To Bank button (with deposit icon)
    local moveToBtn = CreateFooterButton(bar, "LockInventoryBankMoveToBtn", ns.Constants.ICONS.BANK_TO)
    moveToBtn:SetPoint("LEFT", modeBtn, "RIGHT", 3, 0)
    moveToBtn:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            BankBtn.ToggleMenu(self)
            return
        end
        BankBtn.HideMenu()
        ns.BankMove.MoveTo()
    end)
    moveToBtn:SetScript("OnEnter", function(self) ShowMoveToTooltip(self) end)
    moveToBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- 4. Move From Bank button (with withdraw icon)
    local moveFromBtn = CreateFooterButton(bar, "LockInventoryBankMoveFromBtn", ns.Constants.ICONS.BANK_FROM)
    moveFromBtn:SetPoint("LEFT", moveToBtn, "RIGHT", 3, 0)
    moveFromBtn:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            BankBtn.ToggleMenu(self)
            return
        end
        BankBtn.HideMenu()
        ns.BankMove.MoveFrom()
    end)
    moveFromBtn:SetScript("OnEnter", function(self) ShowMoveFromTooltip(self) end)
    moveFromBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    BankBtn.bar = bar
    BankBtn.fixPinsBtn = fixPinsBtn
    BankBtn.modeBtn = modeBtn
    BankBtn.moveToBtn = moveToBtn
    BankBtn.moveFromBtn = moveFromBtn

    UpdateFooterAnchor()

    if not BankBtn._bankHooksInstalled and BankFrame.HookScript then
        BankBtn._bankHooksInstalled = true
        BankFrame:HookScript("OnShow", function()
            BankBtn.ScheduleUpdate(0)
        end)
        BankFrame:HookScript("OnHide", function()
            BankBtn.HideMenu()
        end)
    end
end

function BankBtn.ScheduleUpdate(delay)
    if BankBtn._updateScheduled then
        return
    end
    BankBtn._updateScheduled = true
    ns.Api.After(delay or 0.05, function()
        BankBtn._updateScheduled = false
        BankBtn.Update()
    end)
end

local function UpdateFixPinsButtonVisual(fixBtn, misplacedCount)
    fixBtn.icon:SetTexture(ns.Constants.ICONS.REPOSITION)
    if misplacedCount > 0 then
        fixBtn:SetBackdropColor(0.09, 0.22, 0.17, 0.95)
        fixBtn:SetBackdropBorderColor(0.35, 0.90, 0.68, 0.98)
        fixBtn.icon:SetVertexColor(0.45, 0.98, 0.72, 1.0)
        fixBtn.icon:ClearAllPoints()
        fixBtn.icon:SetPoint("LEFT", fixBtn, "LEFT", 4, 0)
        fixBtn.countText:SetText(tostring(misplacedCount))
        if fixBtn.countText.SetTextColor then
            fixBtn.countText:SetTextColor(0.55, 1.0, 0.78)
        end
        fixBtn.countText:Show()
        local cw = (fixBtn.countText.GetStringWidth and fixBtn.countText:GetStringWidth()) or 10
        fixBtn:SetWidth(math.max(32, math.ceil(cw) + 24))
    else
        fixBtn:SetBackdropColor(0.07, 0.10, 0.12, 0.92)
        fixBtn:SetBackdropBorderColor(0.38, 0.62, 0.72, 0.80)
        fixBtn.icon:SetVertexColor(0.55, 0.88, 0.98, 0.92)
        fixBtn.icon:ClearAllPoints()
        fixBtn.icon:SetPoint("CENTER", fixBtn, "CENTER", 0, 0)
        fixBtn.countText:SetText("")
        fixBtn.countText:Hide()
        fixBtn:SetWidth(22)
    end
end

function BankBtn.Update()
    if not BankBtn.bar then
        BankBtn.Init()
    end
    if not BankBtn.bar or not ns.Api.IsBankOpen() then
        return
    end
    if (ns.BankMove and ns.BankMove.isMoving) or (ns.PositionLock and ns.PositionLock.isFixing) or (ns.BagSort and ns.BagSort.isSorting) then
        return
    end

    UpdateFooterAnchor()

    local target = GetSelectedTarget()
    local playerBag = GetSelectedPlayerBag()
    local mode = GetTransferMode()
    local _, toStats = ns.BankMove.ScanMoveTo(target, mode, playerBag)
    local _, fromStats = ns.BankMove.ScanMoveFrom(target, mode, playerBag)
    local misplaced = ns.PositionLock and ns.PositionLock.ScanMisplaced("ALL") or {}

    -- 1. Fix Pins visual (same as inventory footer)
    UpdateFixPinsButtonVisual(BankBtn.fixPinsBtn, #misplaced)

    -- 2. Mode button visual (Match = mint green, All = warm gold)
    local modeBtn = BankBtn.modeBtn
    if modeBtn then
        local hasFilter = (target ~= "ALL" or playerBag ~= "ALL")
        local modeText = GetModeShortLabel(mode) .. (hasFilter and "*" or "")
        modeBtn:SetText(modeText)
        if mode == "ALL_ITEMS" then
            modeBtn:SetBackdropColor(0.24, 0.18, 0.05, 0.94)
            modeBtn:SetBackdropBorderColor(0.95, 0.78, 0.25, 0.92)
            modeBtn.icon:SetVertexColor(1.0, 0.86, 0.35, 1.0)
            if modeBtn.text.SetTextColor then modeBtn.text:SetTextColor(1.0, 0.90, 0.50) end
        else
            modeBtn:SetBackdropColor(0.07, 0.18, 0.12, 0.94)
            modeBtn:SetBackdropBorderColor(0.35, 0.82, 0.52, 0.92)
            modeBtn.icon:SetVertexColor(0.50, 0.96, 0.64, 1.0)
            if modeBtn.text.SetTextColor then modeBtn.text:SetTextColor(0.68, 0.98, 0.78) end
        end
        ResizeIconButton(modeBtn, 52, 86)
    end

    -- 3. Move To button visual
    local toBtn = BankBtn.moveToBtn
    toBtn:SetText(string.format(ns.L.BANK_BTN_MOVE_TO, toStats.count))
    if toStats.count > 0 then
        toBtn:SetBackdropColor(0.06, 0.15, 0.22, 0.95)
        toBtn:SetBackdropBorderColor(0.31, 0.76, 0.97, 0.95)
        toBtn.icon:SetVertexColor(0.45, 0.86, 1.0, 1.0)
        if toBtn.text.SetTextColor then toBtn.text:SetTextColor(0.75, 0.94, 1.0) end
    else
        toBtn:SetBackdropColor(0.07, 0.09, 0.11, 0.90)
        toBtn:SetBackdropBorderColor(0.32, 0.42, 0.50, 0.75)
        toBtn.icon:SetVertexColor(0.55, 0.65, 0.72, 0.85)
        if toBtn.text.SetTextColor then toBtn.text:SetTextColor(0.68, 0.72, 0.76) end
    end
    ResizeIconButton(toBtn, 58, 98)

    -- 4. Move From button visual
    local fromBtn = BankBtn.moveFromBtn
    fromBtn:SetText(string.format(ns.L.BANK_BTN_MOVE_FROM, fromStats.count))
    if fromStats.count > 0 then
        fromBtn:SetBackdropColor(0.07, 0.19, 0.12, 0.95)
        fromBtn:SetBackdropBorderColor(0.36, 0.85, 0.52, 0.95)
        fromBtn.icon:SetVertexColor(0.50, 0.96, 0.64, 1.0)
        if fromBtn.text.SetTextColor then fromBtn.text:SetTextColor(0.76, 0.98, 0.82) end
    else
        fromBtn:SetBackdropColor(0.07, 0.09, 0.11, 0.90)
        fromBtn:SetBackdropBorderColor(0.32, 0.42, 0.50, 0.75)
        fromBtn.icon:SetVertexColor(0.55, 0.65, 0.72, 0.85)
        if fromBtn.text.SetTextColor then fromBtn.text:SetTextColor(0.68, 0.72, 0.76) end
    end
    ResizeIconButton(fromBtn, 62, 102)

    local totalW = BankBtn.fixPinsBtn:GetWidth()
        + (modeBtn and modeBtn:GetWidth() or 0)
        + toBtn:GetWidth()
        + fromBtn:GetWidth()
        + 9
    BankBtn.bar:SetWidth(totalW)
    BankBtn.bar:Show()
end

function BankBtn.OnBankOpened()
    BankBtn.Init()
    if BankBtn.bar then
        BankBtn.bar:Show()
        BankBtn.Update()
    end
    ns.Api.After(0.15, function()
        if ns.Api.IsBankOpen() then
            BankBtn.Update()
        end
    end)
    ns.Api.After(0.5, function()
        if ns.Api.IsBankOpen() then
            BankBtn.Update()
        end
    end)
end

function BankBtn.OnBankClosed()
    BankBtn.HideMenu()
    if BankBtn.bar then
        BankBtn.bar:Hide()
    end
end
