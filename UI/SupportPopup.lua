local _, ns = ...

local SupportPopup = {}
ns.SupportPopup = SupportPopup

SupportPopup.RECIPIENT_NAME = "Golddigger Tips"
SupportPopup.MAIL_SUBJECT = "Lock Inventory Tip / Thanks"
SupportPopup.MIN_USES = 5
SupportPopup.SNOOZE_SECONDS = 14 * 86400

local frame = nil
local shownThisSession = false

local function GetNow(nowTs)
    if nowTs then return nowTs end
    return time and time() or 0
end

local function GetState()
    if not ns.db then return nil end
    if type(ns.db.supportPrompt) ~= "table" then
        ns.db.supportPrompt = {
            uses = 0,
            dismissed = false,
            snoozeUntil = 0,
        }
    end
    return ns.db.supportPrompt
end

function SupportPopup.GetState()
    return GetState()
end

function SupportPopup.ResetSessionForTests()
    shownThisSession = false
end

function SupportPopup.FillInGameMail(editBoxFallback)
    local mailOpen = _G.MailFrame and _G.MailFrame.IsShown and _G.MailFrame:IsShown()
    if mailOpen then
        if _G.MailFrameTab_OnClick then
            pcall(_G.MailFrameTab_OnClick, nil, 2)
        elseif _G.MailFrameTab2 and _G.MailFrameTab2.Click then
            pcall(_G.MailFrameTab2.Click, _G.MailFrameTab2)
        end
        if _G.SendMailNameEditBox and _G.SendMailNameEditBox.SetText then
            _G.SendMailNameEditBox:SetText(SupportPopup.RECIPIENT_NAME)
            if _G.SendMailSubjectEditBox and _G.SendMailSubjectEditBox.GetText and _G.SendMailSubjectEditBox.SetText then
                local curSub = _G.SendMailSubjectEditBox:GetText()
                if not curSub or curSub == "" then
                    _G.SendMailSubjectEditBox:SetText(SupportPopup.MAIL_SUBJECT)
                end
            end
            ns.Print(ns.L.UI_SUPPORT_MAIL_FILLED, SupportPopup.RECIPIENT_NAME)
            return true, "FILLED"
        end
    end
    if editBoxFallback and editBoxFallback.SetText then
        editBoxFallback:SetText(SupportPopup.RECIPIENT_NAME)
        if editBoxFallback.SetFocus then editBoxFallback:SetFocus() end
        if editBoxFallback.HighlightText then editBoxFallback:HighlightText() end
    end
    ns.Print(ns.L.UI_SUPPORT_MAIL_OPEN_HINT, SupportPopup.RECIPIENT_NAME)
    return false, "MAIL_CLOSED"
end

local function EnsureFrame()
    if frame then return frame end
    if not CreateFrame or not UIParent then return nil end

    local ok, f = pcall(CreateFrame, "Frame", "LockInventorySupportPopup", UIParent, "BackdropTemplate")
    if not ok or not f then
        f = CreateFrame("Frame", "LockInventorySupportPopup", UIParent)
    end
    if not f or not f.SetSize then return nil end

    f:SetSize(410, 188)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 110)
    f:SetFrameStrata("DIALOG")
    if f.SetMovable then
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
    end
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = false, edgeSize = 14,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        if f.SetBackdropColor then
            f:SetBackdropColor(0.05, 0.06, 0.09, 0.96)
        end
        if f.SetBackdropBorderColor then
            f:SetBackdropBorderColor(0.85, 0.72, 0.35, 0.95)
        end
    end

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function()
        SupportPopup.Snooze()
    end)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -14)
    if icon.SetTexture then
        icon:SetTexture(ns.Constants.ICONS.ADDON)
    end

    f.titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.titleText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    f.titleText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -32, -16)
    f.titleText:SetJustifyH("LEFT")

    f.bodyText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.bodyText:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -10)
    f.bodyText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -56)
    f.bodyText:SetJustifyH("LEFT")

    local mailBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    mailBox:SetSize(210, 22)
    mailBox:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 48)
    mailBox:SetAutoFocus(false)
    if mailBox.SetFontObject then mailBox:SetFontObject("ChatFontNormal") end
    if mailBox.SetTextColor then mailBox:SetTextColor(1, 0.88, 0.35, 1) end
    mailBox:SetText(SupportPopup.RECIPIENT_NAME)
    mailBox:SetScript("OnEditFocusGained", function(self)
        self:SetText(SupportPopup.RECIPIENT_NAME)
        if self.HighlightText then self:HighlightText() end
    end)
    mailBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(SupportPopup.RECIPIENT_NAME)
            if self.HighlightText then self:HighlightText() end
        end
    end)
    mailBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.mailBox = mailBox

    local fillBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    fillBtn:SetSize(156, 22)
    fillBtn:SetPoint("LEFT", mailBox, "RIGHT", 10, 0)
    fillBtn:SetScript("OnClick", function()
        SupportPopup.FillInGameMail(mailBox)
    end)
    f.fillBtn = fillBtn

    local laterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    laterBtn:SetSize(182, 24)
    laterBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
    laterBtn:SetScript("OnClick", function()
        SupportPopup.Snooze()
    end)
    f.laterBtn = laterBtn

    local dismissBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    dismissBtn:SetSize(188, 24)
    dismissBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
    dismissBtn:SetScript("OnClick", function()
        SupportPopup.DismissForever()
    end)
    f.dismissBtn = dismissBtn

    f:Hide()
    frame = f
    SupportPopup.RefreshLocale()
    return frame
end

function SupportPopup.RefreshLocale()
    if not frame then return end
    local L = ns.L
    frame.titleText:SetText(L.UI_SUPPORT_POPUP_TITLE)
    frame.bodyText:SetText(L.UI_SUPPORT_POPUP_BODY)
    frame.fillBtn:SetText(L.UI_SUPPORT_BTN_FILL_MAIL)
    frame.laterBtn:SetText(L.UI_SUPPORT_POPUP_LATER)
    frame.dismissBtn:SetText(L.UI_SUPPORT_POPUP_DISMISS)
end

function SupportPopup.IsShown()
    return frame ~= nil and frame.IsShown and frame:IsShown() or false
end

function SupportPopup.Hide()
    if frame and frame.Hide then
        frame:Hide()
    end
end

function SupportPopup.Snooze(nowTs)
    local st = GetState()
    if st then
        st.snoozeUntil = GetNow(nowTs) + SupportPopup.SNOOZE_SECONDS
    end
    SupportPopup.Hide()
    return true
end

function SupportPopup.DismissForever()
    local st = GetState()
    if st then
        st.dismissed = true
    end
    SupportPopup.Hide()
    return true
end

function SupportPopup.CanTrigger(nowTs)
    local st = GetState()
    if not st then return false, "NO_DB" end
    if st.dismissed then return false, "DISMISSED" end
    if shownThisSession then return false, "ALREADY_SHOWN" end
    if InCombatLockdown and InCombatLockdown() then
        return false, "IN_COMBAT"
    end
    local now = GetNow(nowTs)
    if (st.snoozeUntil or 0) > now then
        return false, "SNOOZED"
    end
    if (st.uses or 0) < SupportPopup.MIN_USES then
        return false, "BELOW_THRESHOLD"
    end
    return true
end

function SupportPopup.Show(force)
    if not force then
        local ok, reason = SupportPopup.CanTrigger()
        if not ok then return false, reason end
    end
    shownThisSession = true
    local f = EnsureFrame()
    if f then
        SupportPopup.RefreshLocale()
        f.mailBox:SetText(SupportPopup.RECIPIENT_NAME)
        if f.mailBox.SetCursorPosition then f.mailBox:SetCursorPosition(0) end
        f:Show()
    end
    return true
end

function SupportPopup.RecordUse(nowTs)
    local st = GetState()
    if not st then return false, "NO_DB" end
    if st.dismissed then return false, "DISMISSED" end
    st.uses = (st.uses or 0) + 1
    local ok, reason = SupportPopup.CanTrigger(nowTs)
    if ok then
        return SupportPopup.Show(true)
    end
    return false, reason
end
