local _, ns = ...

-- Covers Blizzard's bag clean-up button so a click runs our lock-aware sorter instead.
-- The cover is a child of Blizzard's button: it follows it between the combined and the
-- separate bag windows, and neither SortBags() nor Blizzard's click handler is replaced.
local BagSortBtn = {}
ns.BagSortButton = BagSortBtn

BagSortBtn.cover = nil
BagSortBtn.fallbacks = {}

-- Describes what a click will move right now, including any temporary unlock
local function GetTooltipText()
    local mode = ns.Guards and ns.Guards.GetBypassMode() or "NONE"
    local keepLocked = ns.db and ns.db.settings.sortKeepLocked
    if mode == "ALL" or (mode == "PROTECTED" and not keepLocked) then
        return ns.L.SORT_TOOLTIP_UNLOCKED
    elseif not keepLocked then
        return ns.L.SORT_TOOLTIP_ALL
    elseif mode == "QUEST" then
        return ns.L.SORT_TOOLTIP_UNLOCKED_QUEST
    elseif mode == "PROTECTED" then
        return ns.L.SORT_TOOLTIP_UNLOCKED_PROTECTED
    end
    return ns.L.SORT_TOOLTIP_KEEP
end

local function ShowTooltip(self)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ns.L.SORT_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
    GameTooltip:AddLine(GetTooltipText(), 1, 1, 1, true)
    GameTooltip:Show()
end

local function HideTooltip()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

local function SetupButton(btn)
    -- Right-clicks are swallowed too, so nothing reaches the button underneath
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton ~= "RightButton" then
            ns.BagSort.Sort()
        end
    end)
    btn:SetScript("OnEnter", ShowTooltip)
    btn:SetScript("OnLeave", HideTooltip)

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetColorTexture(1.0, 1.0, 1.0, 0.15)
    hl:SetBlendMode("ADD")
end

local function CreateCover(native)
    local btn = CreateFrame("Button", "LockInventoryBagSortCover", native)
    btn:SetAllPoints(native)
    btn:SetFrameLevel((native:GetFrameLevel() or 1) + 5)
    SetupButton(btn)

    -- Blizzard's icon shows through; the padlock marks it as ours
    local badge = btn:CreateTexture(nil, "OVERLAY")
    badge:SetSize(12, 12)
    badge:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
    badge:SetTexture(ns.Constants.ICONS.LOCK_CLOSED)
    badge:SetVertexColor(1.0, 0.85, 0.25, 1.0)
    return btn
end

-- Used only when this client has no Blizzard clean-up button to cover
local function CreateFallback(lockBtn)
    local btn = CreateFrame("Button", nil, lockBtn, "UIPanelButtonTemplate")
    btn:SetSize(64, 20)
    btn:SetPoint("LEFT", lockBtn, "RIGHT", 4, 0)
    btn:SetText(ns.L.SORT_BTN)
    SetupButton(btn)
    return btn
end

function BagSortBtn.Init()
    local native = _G.BagItemAutoSortButton
    if native then
        if not BagSortBtn.cover then
            BagSortBtn.cover = CreateCover(native)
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

function BagSortBtn.Update()
    for _, btn in pairs(BagSortBtn.fallbacks) do
        btn:SetText(ns.L.SORT_BTN)
    end
end
