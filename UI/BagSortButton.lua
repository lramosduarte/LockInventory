local _, ns = ...

-- Covers Blizzard's bag and bank clean-up buttons so a click runs our pin-aware sorter instead.
-- Each cover is a child of Blizzard's button: the bag one follows it between the combined and the
-- separate bag windows, and neither the game's sort functions nor its click handlers are replaced.
local BagSortBtn = {}
ns.BagSortButton = BagSortBtn

BagSortBtn.cover = nil
BagSortBtn.bankCover = nil
BagSortBtn.fallbacks = {}

local function ShowTooltip(self)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(self._sortScope == "BANK" and ns.L.BANK_SORT_TOOLTIP_TITLE or ns.L.SORT_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
    GameTooltip:AddLine(self._sortScope == "BANK" and ns.L.BANK_SORT_TOOLTIP_DESC or ns.L.SORT_TOOLTIP_DESC, 1, 1, 1, true)
    GameTooltip:Show()
end

local function HideTooltip()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

local function SetupButton(btn, scope)
    btn._sortScope = scope
    -- Right-clicks are swallowed too, so nothing reaches the button underneath
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton ~= "RightButton" then
            ns.BagSort.Sort(scope)
        end
    end)
    btn:SetScript("OnEnter", ShowTooltip)
    btn:SetScript("OnLeave", HideTooltip)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetColorTexture(1.0, 1.0, 1.0, 0.15)
    hl:SetBlendMode("ADD")
end

local function CreateCover(native, name, scope)
    local btn = CreateFrame("Button", name, native)
    btn:SetAllPoints(native)
    btn:SetFrameLevel((native:GetFrameLevel() or 1) + 5)
    SetupButton(btn, scope)

    -- Blizzard's icon shows through; the pin marks it as ours
    local badge = btn:CreateTexture(nil, "OVERLAY")
    badge:SetSize(12, 12)
    badge:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
    badge:SetTexture(ns.Constants.ICONS.PIN)
    badge:SetVertexColor(0.35, 0.90, 1.0, 1.0)
    return btn
end

-- Used only when this client has no Blizzard clean-up button to cover
local function CreateFallback(lockBtn)
    local btn = CreateFrame("Button", nil, lockBtn, "UIPanelButtonTemplate")
    btn:SetSize(64, 20)
    btn:SetPoint("LEFT", lockBtn, "RIGHT", 4, 0)
    btn:SetText(ns.L.SORT_BTN)
    SetupButton(btn, "BAG")
    return btn
end

function BagSortBtn.Init()
    local native = _G.BagItemAutoSortButton
    if native then
        if not BagSortBtn.cover then
            BagSortBtn.cover = CreateCover(native, "LockInventoryBagSortCover", "BAG")
        end
        for _, btn in pairs(BagSortBtn.fallbacks) do
            btn:Hide()
        end
        return
    end
    for _, lockBtn in ipairs(ns.BagLockButton.buttons) do
        if not BagSortBtn.fallbacks[lockBtn] then
            BagSortBtn.fallbacks[lockBtn] = CreateFallback(lockBtn)
        end
    end
end

-- The same button sorts the Warband bank while that tab is open. Pins do not cover that bank, so the
-- cover steps aside and the click reaches Blizzard's button.
function BagSortBtn.UpdateBankCover()
    local cover, panel = BagSortBtn.bankCover, _G.BankPanel
    if not cover or not panel then
        return
    end
    local account = Enum and Enum.BankType and Enum.BankType.Account
    local isAccountBank = account ~= nil and panel.GetActiveBankType ~= nil and panel:GetActiveBankType() == account
    cover:SetShown(not isAccountBank)
end

function BagSortBtn.InitBank()
    local panel = _G.BankPanel
    local native = panel and panel.AutoSortButton
    if native and not BagSortBtn.bankCover then
        BagSortBtn.bankCover = CreateCover(native, "LockInventoryBankSortCover", "BANK")
        if hooksecurefunc and panel.SetBankType then
            hooksecurefunc(panel, "SetBankType", BagSortBtn.UpdateBankCover)
        end
    end
    BagSortBtn.UpdateBankCover()
end

function BagSortBtn.Update()
    for _, btn in pairs(BagSortBtn.fallbacks) do
        btn:SetText(ns.L.SORT_BTN)
    end
end
