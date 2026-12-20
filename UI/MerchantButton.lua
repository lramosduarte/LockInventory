local _, ns = ...

local MerchantBtn = {}
ns.MerchantButton = MerchantBtn

MerchantBtn.button = nil
MerchantBtn.preview = nil
MerchantBtn.bypassBtn = nil
MerchantBtn._updateScheduled = false
MerchantBtn._merchantHooksInstalled = false

local function ShowButtonTooltip(anchor)
    if not GameTooltip then
        return
    end
    local queue, stats = ns.AutoSell.ScanSellableItems()

    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ns.L.SELL_BTN_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
    GameTooltip:AddLine(" ")

    if stats.count == 0 then
        GameTooltip:AddLine(ns.L.SELL_BTN_TOOLTIP_EMPTY, 0.75, 0.75, 0.75, true)
    else
        GameTooltip:AddDoubleLine(
            ns.L.SELL_PREVIEW_TOTAL,
            ns.FormatMoney(stats.totalCopper),
            0.45, 0.95, 0.55,
            1.0, 0.9, 0.35
        )
        if stats.greyCount > 0 then
            GameTooltip:AddDoubleLine(
                string.format(ns.L.SELL_PREVIEW_GREY, stats.greyCount),
                ns.FormatMoney(stats.greyCopper),
                0.75, 0.75, 0.75,
                0.9, 0.85, 0.5
            )
        end
        if stats.listCount > 0 then
            GameTooltip:AddDoubleLine(
                string.format(ns.L.SELL_PREVIEW_LIST, stats.listCount),
                ns.FormatMoney(stats.listCopper),
                1.0, 0.65, 0.45,
                1.0, 0.85, 0.35
            )
        end

        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(ns.L.SELL_BTN_TOOLTIP_SUMMARY, stats.count), 0.9, 0.9, 0.9)

        local limit = math.min(#queue, 15)
        for i = 1, limit do
            local entry = queue[i]
            local label = entry.link or entry.name
            if entry.stackCount and entry.stackCount > 1 then
                label = label .. " x" .. tostring(entry.stackCount)
            end
            if entry.minKeep and entry.minKeep > 0 then
                label = label .. " |cff80cbc4(" .. string.format(ns.L.SELL_BTN_KEEP_SUFFIX, entry.minKeep) .. ")|r"
            end
            local tag = entry.source == "AUTOSELL_LIST" and ns.L.SELL_BTN_TAG_LIST or ns.L.SELL_BTN_TAG_JUNK
            GameTooltip:AddDoubleLine(tag .. label, ns.FormatMoney(entry.totalPrice), 1, 1, 1, 1, 0.85, 0.25)
        end
        if #queue > limit then
            GameTooltip:AddLine(string.format(ns.L.SELL_BTN_TOOLTIP_MORE, #queue - limit), 0.7, 0.7, 0.7)
        end
    end

    GameTooltip:AddLine(" ")
    if ns.db and ns.db.settings.autoSellOnOpen then
        GameTooltip:AddLine(ns.L.SELL_BTN_TOOLTIP_AUTO_ON)
    else
        GameTooltip:AddLine(ns.L.SELL_BTN_TOOLTIP_AUTO_OFF)
    end
    GameTooltip:AddLine(ns.L.SELL_BTN_TOOLTIP_HINT, 0.65, 0.85, 1.0)
    GameTooltip:Show()
end

local function ShowBypassTooltip(anchor)
    if not GameTooltip then
        return
    end
    local bypassed = ns.Guards and ns.Guards.IsVendorBypassed()
    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
    GameTooltip:AddLine(" ")
    if bypassed then
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_PAUSED)
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_HINT_RESUME, 0.85, 0.85, 0.85, true)
    else
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_ACTIVE)
        GameTooltip:AddLine(ns.L.BYPASS_TOOLTIP_HINT_PAUSE, 0.85, 0.85, 0.85, true)
    end
    GameTooltip:Show()
end

function MerchantBtn.Init()
    if MerchantBtn.button or not MerchantFrame then
        return
    end

    -- 1. Temporary vendor-lock bypass toggle button (far right at TOPRIGHT)
    local bypassBtn = CreateFrame("Button", "LockInventoryMerchantBypassBtn", MerchantFrame, "BackdropTemplate")
    bypassBtn:SetSize(24, 22)
    bypassBtn:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -26, -26)
    bypassBtn:SetFrameLevel((MerchantFrame:GetFrameLevel() or 1) + 5)
    bypassBtn:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    bypassBtn:RegisterForClicks("LeftButtonUp")

    local bypassIcon = bypassBtn:CreateTexture(nil, "OVERLAY")
    bypassIcon:SetSize(14, 14)
    bypassIcon:SetPoint("CENTER", bypassBtn, "CENTER", 0, 0)
    bypassIcon:SetTexture(ns.Constants.ICONS.LOCK)
    bypassBtn.icon = bypassIcon

    bypassBtn:SetScript("OnClick", function(self)
        if ns.Guards then
            ns.Guards.ToggleVendorBypass()
        end
        MerchantBtn.Update()
        ShowBypassTooltip(self)
    end)

    bypassBtn:SetScript("OnEnter", function(self)
        ShowBypassTooltip(self)
    end)

    bypassBtn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    -- 2. Main Sell button docked directly to the left of the bypass padlock toggle
    local btn = CreateFrame("Button", "LockInventoryMerchantSellBtn", MerchantFrame, "UIPanelButtonTemplate")
    btn:SetSize(86, 22)
    btn:SetPoint("RIGHT", bypassBtn, "LEFT", -4, 0)
    btn:SetFrameLevel((MerchantFrame:GetFrameLevel() or 1) + 5)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetText(ns.L.SELL_BTN_EMPTY)

    btn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            if ns.ConfigFrame then
                ns.ConfigFrame.Toggle()
            end
            return
        end
        ns.AutoSell.SellAll(false)
    end)

    btn:SetScript("OnEnter", function(self)
        ShowButtonTooltip(self)
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    -- 3. Live gold preview pill docked directly to the left of the Sell button
    local preview = CreateFrame("Frame", "LockInventoryMerchantPreview", MerchantFrame, "BackdropTemplate")
    preview:SetHeight(22)
    preview:SetWidth(90)
    preview:SetPoint("RIGHT", btn, "LEFT", -4, 0)
    preview:SetFrameLevel((MerchantFrame:GetFrameLevel() or 1) + 5)
    preview:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    preview:SetBackdropColor(0.05, 0.08, 0.06, 0.90)
    preview:SetBackdropBorderColor(0.85, 0.70, 0.25, 0.85)
    preview:EnableMouse(true)

    local previewText = preview:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewText:SetPoint("CENTER", preview, "CENTER", 0, 0)
    previewText:SetJustifyH("CENTER")
    preview.text = previewText

    preview:SetScript("OnEnter", function(self)
        ShowButtonTooltip(self)
    end)
    preview:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    preview:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "RightButton" then
            if ns.ConfigFrame then
                ns.ConfigFrame.Toggle()
            end
        elseif mouseButton == "LeftButton" then
            ns.AutoSell.SellAll(false)
        end
    end)

    preview:Hide()

    MerchantBtn.bypassBtn = bypassBtn
    MerchantBtn.button = btn
    MerchantBtn.preview = preview

    if not MerchantBtn._merchantHooksInstalled and MerchantFrame.HookScript then
        MerchantBtn._merchantHooksInstalled = true
        MerchantFrame:HookScript("OnShow", function()
            MerchantBtn.ScheduleUpdate(0)
        end)
        MerchantFrame:HookScript("OnHide", function()
            MerchantBtn.OnMerchantClosed()
        end)
    end
end

local function UpdateBypassVisual()
    local bypassBtn = MerchantBtn.bypassBtn
    if not bypassBtn then
        return
    end
    local bypassed = ns.Guards and ns.Guards.IsVendorBypassed()
    if bypassed then
        bypassBtn:SetBackdropColor(0.35, 0.08, 0.08, 0.95)
        bypassBtn:SetBackdropBorderColor(1.0, 0.35, 0.30, 0.95)
        bypassBtn.icon:SetTexture(ns.Constants.ICONS.BLOCKED)
        bypassBtn.icon:SetVertexColor(1.0, 0.45, 0.35, 1.0)
    else
        bypassBtn:SetBackdropColor(0.08, 0.12, 0.10, 0.92)
        bypassBtn:SetBackdropBorderColor(0.85, 0.72, 0.25, 0.90)
        bypassBtn.icon:SetTexture(ns.Constants.ICONS.LOCK)
        bypassBtn.icon:SetVertexColor(1.0, 0.85, 0.25, 1.0)
    end
end

function MerchantBtn.ScheduleUpdate(delay)
    if MerchantBtn._updateScheduled then
        return
    end
    MerchantBtn._updateScheduled = true
    ns.Api.After(delay or 0.05, function()
        MerchantBtn._updateScheduled = false
        MerchantBtn.Update()
    end)
end

function MerchantBtn.Update()
    if not MerchantBtn.button then
        MerchantBtn.Init()
    end
    local btn = MerchantBtn.button
    local preview = MerchantBtn.preview
    local bypassBtn = MerchantBtn.bypassBtn
    if not btn then
        return
    end
    if not ns.Api.IsMerchantOpen() then
        return
    end
    -- Avoid thrashing scans per-slot while AutoSell batch is running
    if ns.AutoSell and ns.AutoSell.isSelling then
        return
    end

    UpdateBypassVisual()

    local _, stats = ns.AutoSell.ScanSellableItems()
    if stats.count > 0 then
        btn:SetText(string.format(ns.L.SELL_BTN_LABEL, stats.count))
        btn:Enable()

        if preview and preview.text then
            preview.text:SetText("|cff66bb6a+|r" .. ns.FormatMoney(stats.totalCopper))
            local textWidth = preview.text.GetStringWidth and preview.text:GetStringWidth() or 70
            preview:SetWidth(math.max(64, math.min(126, math.ceil(textWidth) + 14)))
            preview:Show()
        end
    else
        btn:SetText(ns.L.SELL_BTN_EMPTY)
        btn:Enable() -- Keep enabled so right-click opens config & tooltip shows status
        if preview then
            preview:Hide()
        end
    end

    -- Refresh tooltip live if the mouse is currently hovering any merchant control
    if btn.IsMouseOver and btn:IsMouseOver() then
        ShowButtonTooltip(btn)
    elseif preview and preview.IsShown and preview:IsShown() and preview.IsMouseOver and preview:IsMouseOver() then
        ShowButtonTooltip(preview)
    elseif bypassBtn and bypassBtn.IsMouseOver and bypassBtn:IsMouseOver() then
        ShowBypassTooltip(bypassBtn)
    end
end

function MerchantBtn.OnMerchantShow()
    MerchantBtn.Init()
    if MerchantBtn.bypassBtn then
        MerchantBtn.bypassBtn:Show()
    end
    if MerchantBtn.button then
        MerchantBtn.button:Show()
        MerchantBtn.Update()
    end
    -- Deferred safety sync in case MerchantFrame / bag locks / item cache settle 1-2 frames after MERCHANT_SHOW
    ns.Api.After(0.15, function()
        if ns.Api.IsMerchantOpen() then
            MerchantBtn.Update()
        end
    end)
end

function MerchantBtn.OnMerchantClosed()
    if MerchantBtn.bypassBtn then
        MerchantBtn.bypassBtn:Hide()
    end
    if MerchantBtn.button then
        MerchantBtn.button:Hide()
    end
    if MerchantBtn.preview then
        MerchantBtn.preview:Hide()
    end
end
