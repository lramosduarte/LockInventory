local _, ns = ...

local BagLockBtn = {}
ns.BagLockButton = BagLockBtn

BagLockBtn.buttons = {}
BagLockBtn.fixButtons = {}
BagLockBtn.menu = nil
BagLockBtn.menuCatcher = nil
BagLockBtn._menuAnchor = nil
BagLockBtn._attachedFrames = setmetatable({}, { __mode = "k" })
BagLockBtn._closeCheckScheduled = false

local MENU_OPTIONS = {
    {
        mode = "NONE",
        localeKey = "BYPASS_MENU_LOCK_ALL",
        iconKey = "LOCK_CLOSED",
        iconColor = { 1.0, 0.85, 0.25 },
        textColor = { 0.85, 0.96, 0.85 },
    },
    {
        mode = "ALL",
        localeKey = "BYPASS_MENU_UNLOCK_ALL",
        iconKey = "LOCK_OPEN",
        iconColor = { 1.0, 0.45, 0.35 },
        textColor = { 1.0, 0.65, 0.58 },
    },
    {
        mode = "QUEST",
        localeKey = "BYPASS_MENU_UNLOCK_QUEST",
        iconKey = "LOCK_OPEN",
        iconColor = { 1.0, 0.85, 0.25 },
        textColor = { 1.0, 0.92, 0.55 },
    },
    {
        mode = "PROTECTED",
        localeKey = "BYPASS_MENU_UNLOCK_PROTECTED",
        iconKey = "LOCK_OPEN",
        iconColor = { 1.0, 0.60, 0.25 },
        textColor = { 1.0, 0.78, 0.52 },
    },
}

local function GetBypassMode()
    if ns.Guards and ns.Guards.GetBypassMode then
        return ns.Guards.GetBypassMode()
    end
    return "NONE"
end

local function ShowBypassTooltip(anchor)
    if not GameTooltip then
        return
    end
    if BagLockBtn.menu and BagLockBtn.menu:IsShown() then
        GameTooltip:Hide()
        return
    end
    local mode = GetBypassMode()
    GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
    GameTooltip:AddLine(" ")
    if mode == "ALL" then
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_PAUSED, 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_HINT_RESUME, 0.85, 0.85, 0.85, true)
    elseif mode == "QUEST" then
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_PAUSED_QUEST, 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_HINT_RESUME, 0.85, 0.85, 0.85, true)
    elseif mode == "PROTECTED" then
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_PAUSED_PROTECTED, 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_HINT_RESUME, 0.85, 0.85, 0.85, true)
    else
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_ACTIVE, 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_HINT_PAUSE, 0.85, 0.85, 0.85, true)
    end
    GameTooltip:Show()
end

function BagLockBtn.HideMenu()
    if BagLockBtn.menu then
        BagLockBtn.menu:Hide()
    end
    if BagLockBtn.menuCatcher then
        BagLockBtn.menuCatcher:Hide()
    end
    BagLockBtn._menuAnchor = nil
end

local function RefreshMenuVisuals()
    local menu = BagLockBtn.menu
    if not menu then
        return
    end
    local activeMode = GetBypassMode()
    menu.title:SetText(ns.L.BYPASS_MENU_TITLE)

    local maxWidth = (menu.title.GetStringWidth and menu.title:GetStringWidth() or 120) + 24
    for i = 1, #menu.rows do
        local row = menu.rows[i]
        local opt = MENU_OPTIONS[i]
        local isSelected = (activeMode == opt.mode)
        row.label:SetText(ns.L[opt.localeKey])
        row.icon:SetTexture(ns.Constants.ICONS[opt.iconKey])
        row.icon:SetVertexColor(opt.iconColor[1], opt.iconColor[2], opt.iconColor[3], 1.0)
        if row.label.SetTextColor then
            if isSelected then
                row.label:SetTextColor(1.0, 1.0, 1.0)
            else
                row.label:SetTextColor(opt.textColor[1], opt.textColor[2], opt.textColor[3])
            end
        end
        if isSelected then
            row.check:Show()
            row.selectedBg:Show()
        else
            row.check:Hide()
            row.selectedBg:Hide()
        end
        local rw = (row.label.GetStringWidth and row.label:GetStringWidth() or 110) + 48
        if rw > maxWidth then
            maxWidth = rw
        end
    end

    if menu.fixPinsRow then
        local misplaced = ns.PositionLock and ns.PositionLock.ScanMisplaced("BAG") or {}
        if #misplaced > 0 then
            menu.fixPinsRow.label:SetText(string.format(ns.L.BYPASS_MENU_FIX_PINS_COUNT, #misplaced))
        else
            menu.fixPinsRow.label:SetText(ns.L.BYPASS_MENU_FIX_PINS)
        end
        local fw = (menu.fixPinsRow.label.GetStringWidth and menu.fixPinsRow.label:GetStringWidth() or 110) + 28
        if fw > maxWidth then
            maxWidth = fw
        end
    end

    if menu.configRow then
        menu.configRow.label:SetText(ns.L.BYPASS_MENU_OPEN_CONFIG)
        local cw = (menu.configRow.label.GetStringWidth and menu.configRow.label:GetStringWidth() or 110) + 28
        if cw > maxWidth then
            maxWidth = cw
        end
    end

    local finalWidth = math.max(176, math.min(260, math.ceil(maxWidth)))
    menu:SetWidth(finalWidth)
    for i = 1, #menu.rows do
        menu.rows[i]:SetWidth(finalWidth - 12)
    end
    if menu.divider then
        menu.divider:SetWidth(finalWidth - 16)
    end
    if menu.fixPinsRow then
        menu.fixPinsRow:SetWidth(finalWidth - 12)
    end
    if menu.configRow then
        menu.configRow:SetWidth(finalWidth - 12)
    end
end

local function EnsureMenu()
    if BagLockBtn.menu then
        return BagLockBtn.menu
    end

    -- Full-screen transparent backdrop behind the popup menu so any outside click closes it cleanly
    local catcher = CreateFrame("Button", "LockInventoryBagLockMenuCatcher", UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("DIALOG")
    catcher:SetFrameLevel(90)
    catcher:RegisterForClicks("LeftButtonDown", "RightButtonDown")
    catcher:SetScript("OnClick", function()
        BagLockBtn.HideMenu()
    end)
    catcher:Hide()
    BagLockBtn.menuCatcher = catcher

    local menu = CreateFrame("Frame", "LockInventoryBagLockMenu", UIParent, "BackdropTemplate")
    menu:SetFrameStrata("TOOLTIP")
    menu:SetFrameLevel(100)
    menu:SetWidth(196)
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
    menu:SetBackdropBorderColor(0.82, 0.68, 0.24, 0.95)
    menu:EnableMouse(true)

    local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -8)
    title:SetJustifyH("LEFT")
    if title.SetTextColor then
        title:SetTextColor(0.31, 0.76, 0.97)
    end
    menu.title = title

    menu.rows = {}
    local yOffset = -24
    for i, opt in ipairs(MENU_OPTIONS) do
        local row = CreateFrame("Button", nil, menu)
        row:SetHeight(22)
        row:SetWidth(184)
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, yOffset)
        row:RegisterForClicks("LeftButtonUp")

        local selectedBg = row:CreateTexture(nil, "BACKGROUND")
        selectedBg:SetAllPoints(row)
        selectedBg:SetColorTexture(0.25, 0.55, 0.85, 0.22)
        selectedBg:Hide()
        row.selectedBg = selectedBg

        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(row)
        hl:SetColorTexture(1.0, 1.0, 1.0, 0.14)
        hl:SetBlendMode("ADD")

        local check = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        check:SetPoint("LEFT", row, "LEFT", 4, 0)
        check:SetWidth(12)
        check:SetJustifyH("CENTER")
        check:SetText("|cff4caf50>|r")
        check:Hide()
        row.check = check

        local icon = row:CreateTexture(nil, "OVERLAY")
        icon:SetSize(13, 13)
        icon:SetPoint("LEFT", check, "RIGHT", 2, 0)
        row.icon = icon

        local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("LEFT", icon, "RIGHT", 5, 0)
        label:SetJustifyH("LEFT")
        row.label = label

        row:SetScript("OnClick", function()
            if ns.Guards and ns.Guards.SelectBypassMode then
                ns.Guards.SelectBypassMode(opt.mode)
            end
            BagLockBtn.HideMenu()
            BagLockBtn.Update()
        end)

        menu.rows[i] = row
        yOffset = yOffset - 23
    end

    local divider = menu:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetWidth(180)
    divider:SetPoint("TOPLEFT", menu, "TOPLEFT", 8, yOffset - 3)
    divider:SetColorTexture(0.45, 0.45, 0.50, 0.45)
    menu.divider = divider

    local fixPinsRow = CreateFrame("Button", nil, menu)
    fixPinsRow:SetHeight(20)
    fixPinsRow:SetWidth(184)
    fixPinsRow:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, yOffset - 8)
    fixPinsRow:RegisterForClicks("LeftButtonUp")

    local fixHl = fixPinsRow:CreateTexture(nil, "HIGHLIGHT")
    fixHl:SetAllPoints(fixPinsRow)
    fixHl:SetColorTexture(1.0, 1.0, 1.0, 0.12)
    fixHl:SetBlendMode("ADD")

    local fixLabel = fixPinsRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fixLabel:SetPoint("LEFT", fixPinsRow, "LEFT", 10, 0)
    fixLabel:SetJustifyH("LEFT")
    if fixLabel.SetTextColor then
        fixLabel:SetTextColor(0.55, 0.92, 0.72)
    end
    fixPinsRow.label = fixLabel

    fixPinsRow:SetScript("OnClick", function()
        BagLockBtn.HideMenu()
        if ns.PositionLock then
            ns.PositionLock.FixPins("BAG")
        end
    end)
    menu.fixPinsRow = fixPinsRow

    local configRow = CreateFrame("Button", nil, menu)
    configRow:SetHeight(20)
    configRow:SetWidth(184)
    configRow:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, yOffset - 29)
    configRow:RegisterForClicks("LeftButtonUp")

    local cfgHl = configRow:CreateTexture(nil, "HIGHLIGHT")
    cfgHl:SetAllPoints(configRow)
    cfgHl:SetColorTexture(1.0, 1.0, 1.0, 0.12)
    cfgHl:SetBlendMode("ADD")

    local cfgLabel = configRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cfgLabel:SetPoint("LEFT", configRow, "LEFT", 10, 0)
    cfgLabel:SetJustifyH("LEFT")
    if cfgLabel.SetTextColor then
        cfgLabel:SetTextColor(0.65, 0.85, 1.0)
    end
    configRow.label = cfgLabel

    configRow:SetScript("OnClick", function()
        BagLockBtn.HideMenu()
        if ns.ConfigFrame then
            ns.ConfigFrame.Toggle()
        end
    end)
    menu.configRow = configRow

    menu:SetHeight(math.abs(yOffset) + 56)
    menu:SetScript("OnHide", function()
        if BagLockBtn.menuCatcher then
            BagLockBtn.menuCatcher:Hide()
        end
        BagLockBtn._menuAnchor = nil
    end)

    if UISpecialFrames then
        table.insert(UISpecialFrames, "LockInventoryBagLockMenu")
    end

    menu:Hide()
    BagLockBtn.menu = menu
    RefreshMenuVisuals()
    return menu
end

function BagLockBtn.ToggleMenu(anchor)
    local menu = EnsureMenu()
    if menu:IsShown() and BagLockBtn._menuAnchor == anchor then
        BagLockBtn.HideMenu()
        return
    end
    if GameTooltip then
        GameTooltip:Hide()
    end
    RefreshMenuVisuals()
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4)
    if BagLockBtn.menuCatcher then
        BagLockBtn.menuCatcher:Show()
    end
    BagLockBtn._menuAnchor = anchor
    menu:Show()
end

function BagLockBtn.IsAnyBlizzardBagOpen()
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags.IsShown and ContainerFrameCombinedBags:IsShown() then
        return true
    end
    if ContainerFrame1 and ContainerFrame1.IsShown and ContainerFrame1:IsShown() then
        return true
    end
    return false
end

local function ScheduleBagCloseCheck()
    BagLockBtn.HideMenu()
    if BagLockBtn._closeCheckScheduled then
        return
    end
    BagLockBtn._closeCheckScheduled = true
    ns.Api.After(0, function()
        BagLockBtn._closeCheckScheduled = false
        if not BagLockBtn.IsAnyBlizzardBagOpen() and ns.Guards and ns.Guards.OnBagsClosed then
            ns.Guards.OnBagsClosed()
        end
    end)
end

local function ShowFixPinsTooltip(anchor)
    if not GameTooltip then
        return
    end
    if BagLockBtn.menu and BagLockBtn.menu:IsShown() then
        GameTooltip:Hide()
        return
    end
    local scope = (ns.Api and ns.Api.IsBankOpen()) and "ALL" or "BAG"
    local misplaced = ns.PositionLock and ns.PositionLock.ScanMisplaced(scope) or {}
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
    GameTooltip:AddLine(ns.L.BAG_FIX_PINS_TOOLTIP_HINT, 0.65, 0.85, 1.0, true)
    GameTooltip:Show()
end

local function UpdateButtonAnchor(btn)
    if not btn or not btn._bagFrame then
        return
    end
    local bagFrame = btn._bagFrame
    local moneyFrame = bagFrame.MoneyFrame or btn._moneyFrameFallback
    local offsetX = btn._offsetX or 8
    local offsetY = 6

    if moneyFrame and moneyFrame.GetBottom and moneyFrame.GetHeight and bagFrame.GetBottom then
        local mfBottom = moneyFrame:GetBottom()
        local mfHeight = moneyFrame:GetHeight()
        local bagBottom = bagFrame:GetBottom()
        if type(mfBottom) == "number" and type(mfHeight) == "number" and type(bagBottom) == "number" and mfHeight > 0 then
            local centeredY = (mfBottom + mfHeight * 0.5) - bagBottom - (btn:GetHeight() or 20) * 0.5
            if centeredY >= 2 and centeredY <= 60 then
                offsetY = math.floor(centeredY + 0.5)
            end
        end
    end

    local baseLevel = bagFrame:GetFrameLevel() or 1
    if moneyFrame and moneyFrame.GetFrameLevel then
        baseLevel = math.max(baseLevel, moneyFrame:GetFrameLevel() or 1)
    end

    local fixBtn = btn._fixBtn
    if fixBtn then
        fixBtn:ClearAllPoints()
        fixBtn:SetPoint("BOTTOMLEFT", bagFrame, "BOTTOMLEFT", offsetX, offsetY)
        fixBtn:SetFrameLevel(baseLevel + 8)

        btn:ClearAllPoints()
        btn:SetPoint("LEFT", fixBtn, "RIGHT", 4, 0)
        btn:SetFrameLevel(baseLevel + 8)
    else
        btn:ClearAllPoints()
        btn:SetPoint("BOTTOMLEFT", bagFrame, "BOTTOMLEFT", offsetX, offsetY)
        btn:SetFrameLevel(baseLevel + 8)
    end
end

local function UpdateFixButtonVisual(fixBtn)
    if not fixBtn then
        return
    end
    local scope = (ns.Api and ns.Api.IsBankOpen()) and "ALL" or "BAG"
    local misplaced = ns.PositionLock and ns.PositionLock.ScanMisplaced(scope) or {}
    local count = #misplaced

    fixBtn.icon:SetTexture(ns.Constants.ICONS.REPOSITION)
    if count > 0 then
        fixBtn:SetBackdropColor(0.09, 0.22, 0.17, 0.95)
        fixBtn:SetBackdropBorderColor(0.35, 0.90, 0.68, 0.98)
        fixBtn.icon:SetVertexColor(0.45, 0.98, 0.72, 1.0)
        fixBtn.icon:ClearAllPoints()
        fixBtn.icon:SetPoint("LEFT", fixBtn, "LEFT", 4, 0)
        fixBtn.countText:SetText(tostring(count))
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

    if fixBtn.IsMouseOver and fixBtn:IsMouseOver() then
        ShowFixPinsTooltip(fixBtn)
    end
end

local function UpdateButtonVisual(btn)
    if not btn then
        return
    end
    if btn._fixBtn then
        UpdateFixButtonVisual(btn._fixBtn)
    end
    UpdateButtonAnchor(btn)
    local mode = GetBypassMode()
    if mode == "ALL" then
        btn:SetBackdropColor(0.38, 0.08, 0.08, 0.95)
        btn:SetBackdropBorderColor(1.0, 0.35, 0.30, 0.98)
        btn.icon:SetTexture(ns.Constants.ICONS.LOCK_OPEN)
        btn.icon:SetVertexColor(1.0, 0.48, 0.38, 1.0)
        btn.text:SetText(ns.L.BAG_LOCK_BTN_UNLOCKED)
        if btn.text.SetTextColor then
            btn.text:SetTextColor(1.0, 0.58, 0.48)
        end
    elseif mode == "QUEST" then
        btn:SetBackdropColor(0.34, 0.24, 0.05, 0.95)
        btn:SetBackdropBorderColor(1.0, 0.80, 0.20, 0.98)
        btn.icon:SetTexture(ns.Constants.ICONS.LOCK_OPEN)
        btn.icon:SetVertexColor(1.0, 0.88, 0.28, 1.0)
        btn.text:SetText(ns.L.BAG_LOCK_BTN_UNLOCKED_QUEST)
        if btn.text.SetTextColor then
            btn.text:SetTextColor(1.0, 0.92, 0.50)
        end
    elseif mode == "PROTECTED" then
        btn:SetBackdropColor(0.36, 0.16, 0.05, 0.95)
        btn:SetBackdropBorderColor(1.0, 0.56, 0.20, 0.98)
        btn.icon:SetTexture(ns.Constants.ICONS.LOCK_OPEN)
        btn.icon:SetVertexColor(1.0, 0.65, 0.28, 1.0)
        btn.text:SetText(ns.L.BAG_LOCK_BTN_UNLOCKED_PROTECTED)
        if btn.text.SetTextColor then
            btn.text:SetTextColor(1.0, 0.78, 0.48)
        end
    else
        btn:SetBackdropColor(0.07, 0.11, 0.09, 0.92)
        btn:SetBackdropBorderColor(0.82, 0.68, 0.24, 0.90)
        btn.icon:SetTexture(ns.Constants.ICONS.LOCK_CLOSED)
        btn.icon:SetVertexColor(1.0, 0.85, 0.25, 1.0)
        btn.text:SetText(ns.L.BAG_LOCK_BTN_LOCKED)
        if btn.text.SetTextColor then
            btn.text:SetTextColor(0.98, 0.90, 0.55)
        end
    end

    local textWidth = (btn.text.GetStringWidth and btn.text:GetStringWidth()) or 48
    if textWidth <= 0 then
        textWidth = 48
    end
    local targetWidth = math.max(66, math.min(156, math.ceil(textWidth) + 28))
    btn:SetWidth(targetWidth)

    if btn.IsMouseOver and btn:IsMouseOver() then
        ShowBypassTooltip(btn)
    end
end

local function AttachToBagFrame(bagFrame, buttonName, fixButtonName, moneyFrameFallback, offsetX)
    if not bagFrame or BagLockBtn._attachedFrames[bagFrame] then
        return nil
    end

    -- 1. Standalone Fix Pins (Reposition) button docked to the left of Locked/Unlocked
    local fixBtn = CreateFrame("Button", fixButtonName, bagFrame, "BackdropTemplate")
    fixBtn:SetHeight(20)
    fixBtn:SetWidth(22)
    fixBtn:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    fixBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local fixHl = fixBtn:CreateTexture(nil, "HIGHLIGHT")
    fixHl:SetAllPoints(fixBtn)
    fixHl:SetColorTexture(1.0, 1.0, 1.0, 0.14)
    fixHl:SetBlendMode("ADD")

    local fixIcon = fixBtn:CreateTexture(nil, "OVERLAY")
    fixIcon:SetSize(13, 13)
    fixIcon:SetPoint("CENTER", fixBtn, "CENTER", 0, 0)
    fixIcon:SetTexture(ns.Constants.ICONS.REPOSITION)
    fixBtn.icon = fixIcon

    local fixCount = fixBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fixCount:SetPoint("LEFT", fixIcon, "RIGHT", 3, 0)
    fixCount:SetJustifyH("LEFT")
    fixCount:Hide()
    fixBtn.countText = fixCount

    fixBtn:SetScript("OnClick", function(self)
        BagLockBtn.HideMenu()
        if ns.PositionLock then
            local scope = (ns.Api and ns.Api.IsBankOpen()) and "ALL" or "BAG"
            ns.PositionLock.FixPins(scope)
        end
        BagLockBtn.Update()
        ShowFixPinsTooltip(self)
    end)

    fixBtn:SetScript("OnEnter", function(self)
        ShowFixPinsTooltip(self)
    end)

    fixBtn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    -- 2. Main Locked / Unlocked button docked right next to Fix Pins
    local btn = CreateFrame("Button", buttonName, bagFrame, "BackdropTemplate")
    btn:SetHeight(20)
    btn:SetWidth(84)
    btn._bagFrame = bagFrame
    btn._fixBtn = fixBtn
    btn._moneyFrameFallback = moneyFrameFallback
    btn._offsetX = offsetX or 8
    UpdateButtonAnchor(btn)

    btn:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetColorTexture(1.0, 1.0, 1.0, 0.12)
    hl:SetBlendMode("ADD")
    btn.highlight = hl

    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", btn, "LEFT", 5, 0)
    icon:SetTexture(ns.Constants.ICONS.LOCK_CLOSED)
    btn.icon = icon

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    label:SetJustifyH("LEFT")
    btn.text = label

    btn:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            BagLockBtn.ToggleMenu(self)
            return
        end
        BagLockBtn.HideMenu()
        if ns.Guards then
            ns.Guards.ToggleProtectionBypass()
        end
        BagLockBtn.Update()
        ShowBypassTooltip(self)
    end)

    btn:SetScript("OnEnter", function(self)
        ShowBypassTooltip(self)
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    if bagFrame.HookScript then
        bagFrame:HookScript("OnShow", function()
            if ns.EquipmentSets and ns.EquipmentSets.RefreshIfDirty then
                ns.EquipmentSets.RefreshIfDirty()
            end
            if ns.BagOverlays and ns.BagOverlays.FlushIfDirty then
                ns.BagOverlays.FlushIfDirty()
            end
            BagLockBtn.Update()
            ns.Api.After(0, BagLockBtn.Update)
        end)
        bagFrame:HookScript("OnHide", function()
            ScheduleBagCloseCheck()
        end)
    end

    BagLockBtn._attachedFrames[bagFrame] = btn
    table.insert(BagLockBtn.buttons, btn)
    table.insert(BagLockBtn.fixButtons, fixBtn)
    UpdateButtonVisual(btn)
    return btn, fixBtn
end

function BagLockBtn.Init()
    if ContainerFrameCombinedBags then
        local btn, fixBtn = AttachToBagFrame(
            ContainerFrameCombinedBags,
            "LockInventoryCombinedBagLockBtn",
            "LockInventoryCombinedBagFixPinsBtn",
            nil,
            8
        )
        if btn then BagLockBtn.combinedBtn = btn end
        if fixBtn then BagLockBtn.combinedFixBtn = fixBtn end
    end
    if ContainerFrame1 then
        local btn, fixBtn = AttachToBagFrame(
            ContainerFrame1,
            "LockInventoryBackpackLockBtn",
            "LockInventoryBackpackFixPinsBtn",
            _G.ContainerFrame1MoneyFrame,
            7
        )
        if btn then BagLockBtn.backpackBtn = btn end
        if fixBtn then BagLockBtn.backpackFixBtn = fixBtn end
    end
end

function BagLockBtn.Update()
    BagLockBtn.Init()
    for i = 1, #BagLockBtn.buttons do
        UpdateButtonVisual(BagLockBtn.buttons[i])
    end
    if BagLockBtn.menu then
        RefreshMenuVisuals()
    end
end
