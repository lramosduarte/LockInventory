local _, ns = ...

-- Covers Blizzard's sell junk button so a click sells what the addon would sell: greys and the
-- Auto-Sell list. The cover is a child of that button, so it follows it between vendors with and
-- without repair and hides with it on the buyback tab. Blizzard's click handler is not replaced.
local MerchantBtn = {}
ns.MerchantButton = MerchantBtn

MerchantBtn.button = nil
MerchantBtn.count = 0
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

-- Blizzard greys its icon out when there are no grey items, which says nothing about the Auto-Sell list
local function ApplyNativeIcon()
    local native = _G.MerchantSellAllJunkButton
    if native and native.Icon and native.Icon.SetDesaturated then
        native.Icon:SetDesaturated(MerchantBtn.count == 0)
    end
end

function MerchantBtn.Init()
    local native = _G.MerchantSellAllJunkButton
    if MerchantBtn.button or not MerchantFrame or not native then
        return
    end

    -- A frame of its own still gets clicks while Blizzard's button is disabled
    local btn = CreateFrame("Button", "LockInventoryMerchantSellCover", native)
    btn:SetAllPoints(native)
    btn:SetFrameLevel((native:GetFrameLevel() or 1) + 5)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            if ns.ConfigFrame then
                ns.ConfigFrame.Toggle()
            end
            return
        end
        ns.AutoSell.SellAll(false)
    end)
    btn:SetScript("OnEnter", ShowButtonTooltip)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")

    -- Slots queued for sale, where a stack count would be
    local countText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    countText:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    btn.countText = countText

    MerchantBtn.button = btn

    if hooksecurefunc and _G.MerchantFrame_Update then
        hooksecurefunc("MerchantFrame_Update", ApplyNativeIcon)
    end
    if not MerchantBtn._merchantHooksInstalled and MerchantFrame.HookScript then
        MerchantBtn._merchantHooksInstalled = true
        MerchantFrame:HookScript("OnShow", function()
            MerchantBtn.ScheduleUpdate(0)
        end)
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
    MerchantBtn.Init()
    local btn = MerchantBtn.button
    if not btn or not ns.Api.IsMerchantOpen() then
        return
    end
    -- Avoid thrashing scans per-slot while AutoSell batch is running
    if ns.AutoSell and ns.AutoSell.isSelling then
        return
    end

    local _, stats = ns.AutoSell.ScanSellableItems()
    MerchantBtn.count = stats.count
    btn.countText:SetText(stats.count > 0 and tostring(stats.count) or "")
    ApplyNativeIcon()

    -- Refresh the tooltip live if the mouse is over the button
    if btn.IsMouseOver and btn:IsMouseOver() then
        ShowButtonTooltip(btn)
    end
end

function MerchantBtn.OnMerchantShow()
    MerchantBtn.Update()
    -- Deferred safety sync in case MerchantFrame / bag locks / item cache settle 1-2 frames after MERCHANT_SHOW
    ns.Api.After(0.15, function()
        if ns.Api.IsMerchantOpen() then
            MerchantBtn.Update()
        end
    end)
end
