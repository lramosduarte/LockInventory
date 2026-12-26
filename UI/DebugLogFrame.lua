local _, ns = ...

local DebugUI = {}
ns.DebugLogFrame = DebugUI

DebugUI.frame = nil

function DebugUI.Create()
    if DebugUI.frame then
        return DebugUI.frame
    end

    local f = CreateFrame("Frame", "LockInventoryDebugLogFrame", UIParent, "BackdropTemplate")
    f:SetSize(600, 420)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    title:SetText(ns.L.DEBUG_LOG_TITLE)
    f.title = title

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    hint:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, -34)
    hint:SetJustifyH("LEFT")
    if hint.SetTextColor then
        hint:SetTextColor(0.75, 0.85, 0.95)
    end
    hint:SetText(ns.L.DEBUG_LOG_HINT)
    f.hint = hint

    local boxBg = CreateFrame("Frame", nil, f, "BackdropTemplate")
    boxBg:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -56)
    boxBg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 44)
    boxBg:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    boxBg:SetBackdropColor(0.03, 0.04, 0.06, 0.96)
    boxBg:SetBackdropBorderColor(0.31, 0.76, 0.97, 0.75)

    local scroll = CreateFrame("ScrollFrame", "LockInventoryDebugLogScroll", boxBg, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", boxBg, "TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", boxBg, "BOTTOMRIGHT", -28, 8)

    local editBox = CreateFrame("EditBox", "LockInventoryDebugLogEditBox", scroll)
    editBox:SetMultiLine(true)
    editBox:SetFontObject("ChatFontNormal")
    editBox:SetAutoFocus(false)
    editBox:SetWidth(530)
    editBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    editBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(DebugUI._lastText or "")
            self:HighlightText()
        end
    end)
    scroll:SetScrollChild(editBox)
    f.scroll = scroll
    f.editBox = editBox

    local bankDebugBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    bankDebugBtn:SetSize(130, 22)
    bankDebugBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
    bankDebugBtn:SetText(ns.L.DEBUG_LOG_BTN_BANK)
    bankDebugBtn:SetScript("OnClick", function()
        if ns.BankMove and ns.BankMove.DumpDebug then
            ns.BankMove.DumpDebug()
        end
        DebugUI.Refresh()
    end)
    f.bankDebugBtn = bankDebugBtn

    local selectBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    selectBtn:SetSize(130, 22)
    selectBtn:SetPoint("LEFT", bankDebugBtn, "RIGHT", 8, 0)
    selectBtn:SetText(ns.L.DEBUG_LOG_BTN_SELECT)
    selectBtn:SetScript("OnClick", function()
        DebugUI.Refresh()
        if f.editBox.SetFocus then f.editBox:SetFocus() end
        if f.editBox.HighlightText then f.editBox:HighlightText() end
    end)
    f.selectBtn = selectBtn

    local clearBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    clearBtn:SetSize(100, 22)
    clearBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
    clearBtn:SetText(ns.L.DEBUG_LOG_BTN_CLEAR)
    clearBtn:SetScript("OnClick", function()
        if ns.ClearDebugLog then
            ns.ClearDebugLog()
        end
        DebugUI.Refresh()
    end)
    f.clearBtn = clearBtn

    if UISpecialFrames then
        table.insert(UISpecialFrames, "LockInventoryDebugLogFrame")
    end

    f:Hide()
    DebugUI.frame = f
    return f
end

function DebugUI.Refresh()
    if not DebugUI.frame then
        return
    end
    local f = DebugUI.frame
    f.title:SetText(ns.L.DEBUG_LOG_TITLE)
    f.hint:SetText(ns.L.DEBUG_LOG_HINT)
    f.bankDebugBtn:SetText(ns.L.DEBUG_LOG_BTN_BANK)
    f.selectBtn:SetText(ns.L.DEBUG_LOG_BTN_SELECT)
    f.clearBtn:SetText(ns.L.DEBUG_LOG_BTN_CLEAR)

    local text = ns.GetDebugLogText and ns.GetDebugLogText() or ""
    DebugUI._lastText = text
    f.editBox:SetText(text)
    if f.editBox.SetCursorPosition then
        f.editBox:SetCursorPosition(0)
    end
end

function DebugUI.Show()
    local f = DebugUI.Create()
    DebugUI.Refresh()
    f:Show()
    if f.editBox.SetFocus then f.editBox:SetFocus() end
    if f.editBox.HighlightText then f.editBox:HighlightText() end
end

function DebugUI.Toggle()
    local f = DebugUI.Create()
    if f:IsShown() then
        f:Hide()
    else
        DebugUI.Show()
    end
end
