local _, ns = ...

local BankBtn = {}
ns.BankButton = BankBtn

BankBtn.bar = nil
BankBtn.moveToBtn = nil
BankBtn.moveFromBtn = nil
BankBtn.modeBtn = nil
BankBtn.targetBtn = nil
BankBtn.fixPinsBtn = nil
BankBtn.menu = nil
BankBtn.menuCatcher = nil
BankBtn._updateScheduled = false
BankBtn._bankHooksInstalled = false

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

local function FormatFilterSummary(bagKey, bankKey)
    if bagKey == "ALL" and bankKey == "ALL" then
        return ns.L.BANK_TARGET_ALL_SHORT
    end
    local bShort = ns.Database.GetPlayerBagDisplayName(bagKey, true)
    local kShort = (bankKey == "ALL") and ns.L.BANK_TARGET_ALL_SHORT or ns.Database.GetBankTargetDisplayName(bankKey, true)
    if bagKey == "ALL" then
        return kShort
    elseif bankKey == "ALL" then
        return bShort
    end
    return bShort .. ":" .. kShort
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
    GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ns.L.BANK_MODE_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.L.BANK_MODE_DESC_MATCH, 0.9, 0.9, 0.9, true)
    GameTooltip:AddLine(ns.L.BANK_MODE_DESC_ALL, 0.9, 0.9, 0.9, true)
    GameTooltip:AddLine(ns.L.BANK_MODE_DESC_RULES, 0.9, 0.9, 0.9, true)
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

    -- Section 1: Transfer Mode
    AddHeader(ns.L.BANK_MENU_SECTION_MODE)
    local modes = {
        { key = "MATCH", label = ns.L.BANK_MODE_MATCH, color = { 0.55, 0.95, 0.65 } },
        { key = "ALL_ITEMS", label = ns.L.BANK_MODE_ALL, color = { 1.0, 0.84, 0.35 } },
        { key = "RULES", label = ns.L.BANK_MODE_RULES, color = { 0.65, 0.85, 1.0 } },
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
            local bName = (pb.bagIndex > 0 and pb.name and pb.name ~= "") and (" — " .. pb.name) or ""
            local lbl = string.format("%s%s (%d)", ns.Database.GetPlayerBagDisplayName(pb.key), bName, pb.numSlots or 0)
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
            label = string.format("%s (%d)", ns.L.BANK_TARGET_MAIN, c.numSlots or 0)
        elseif c.purchased and c.equipped then
            local bName = c.name and c.name ~= "" and (" — " .. c.name) or ""
            label = string.format("%s%s (%d)", ns.Database.GetBankTargetDisplayName(c.key), bName, c.numSlots or 0)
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

    local finalW = math.max(235, math.min(320, math.ceil(maxWidth)))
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

function BankBtn.Init()
    if BankBtn.bar or not BankFrame then
        return
    end

    local bar = CreateFrame("Frame", "LockInventoryBankBar", BankFrame, "BackdropTemplate")
    bar:SetSize(408, 28)
    bar:SetPoint("BOTTOMLEFT", BankFrame, "TOPLEFT", 4, 2)
    bar:SetClampedToScreen(true)
    bar:SetFrameLevel((BankFrame:GetFrameLevel() or 1) + 6)
    bar:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    bar:SetBackdropColor(0.05, 0.06, 0.08, 0.94)
    bar:SetBackdropBorderColor(0.31, 0.76, 0.97, 0.88)

    local moveToBtn = CreateFrame("Button", "LockInventoryBankMoveToBtn", bar, "UIPanelButtonTemplate")
    moveToBtn:SetSize(96, 20)
    moveToBtn:SetPoint("LEFT", bar, "LEFT", 6, 0)
    moveToBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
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

    local moveFromBtn = CreateFrame("Button", "LockInventoryBankMoveFromBtn", bar, "UIPanelButtonTemplate")
    moveFromBtn:SetSize(96, 20)
    moveFromBtn:SetPoint("LEFT", moveToBtn, "RIGHT", 4, 0)
    moveFromBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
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

    local modeBtn = CreateFrame("Button", "LockInventoryBankModeBtn", bar, "UIPanelButtonTemplate")
    modeBtn:SetSize(64, 20)
    modeBtn:SetPoint("LEFT", moveFromBtn, "RIGHT", 4, 0)
    modeBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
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

    local targetBtn = CreateFrame("Button", "LockInventoryBankTargetBtn", bar, "UIPanelButtonTemplate")
    targetBtn:SetSize(74, 20)
    targetBtn:SetPoint("LEFT", modeBtn, "RIGHT", 4, 0)
    targetBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    targetBtn:SetScript("OnClick", function(self)
        BankBtn.ToggleMenu(self)
    end)

    local fixPinsBtn = CreateFrame("Button", "LockInventoryBankFixPinsBtn", bar, "UIPanelButtonTemplate")
    fixPinsBtn:SetSize(56, 20)
    fixPinsBtn:SetPoint("LEFT", targetBtn, "RIGHT", 4, 0)
    fixPinsBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    fixPinsBtn:SetScript("OnClick", function(_, mouseButton)
        BankBtn.HideMenu()
        if mouseButton == "RightButton" then
            ns.PositionLock.FixPins("BANK")
        else
            ns.PositionLock.FixPins("ALL")
        end
    end)
    fixPinsBtn:SetScript("OnEnter", function(self) ShowFixPinsTooltip(self) end)
    fixPinsBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    BankBtn.bar = bar
    BankBtn.moveToBtn = moveToBtn
    BankBtn.moveFromBtn = moveFromBtn
    BankBtn.modeBtn = modeBtn
    BankBtn.targetBtn = targetBtn
    BankBtn.fixPinsBtn = fixPinsBtn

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

    local target = GetSelectedTarget()
    local playerBag = GetSelectedPlayerBag()
    local mode = GetTransferMode()
    local _, toStats = ns.BankMove.ScanMoveTo(target, mode, playerBag)
    local _, fromStats = ns.BankMove.ScanMoveFrom(target, mode, playerBag)
    local misplaced = ns.PositionLock and ns.PositionLock.ScanMisplaced("ALL") or {}

    BankBtn.moveToBtn:SetText(string.format(ns.L.BANK_BTN_MOVE_TO, toStats.count))
    BankBtn.moveFromBtn:SetText(string.format(ns.L.BANK_BTN_MOVE_FROM, fromStats.count))
    if BankBtn.modeBtn then
        BankBtn.modeBtn:SetText(GetModeShortLabel(mode))
    end
    BankBtn.targetBtn:SetText(FormatFilterSummary(playerBag, target))
    if #misplaced > 0 then
        BankBtn.fixPinsBtn:SetText(string.format(ns.L.PIN_FIX_BTN_COUNT, #misplaced))
    else
        BankBtn.fixPinsBtn:SetText(ns.L.PIN_FIX_BTN)
    end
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
