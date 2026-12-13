local _, ns = ...

local UI = {}
ns.ConfigFrame = UI

UI.frame = nil
UI.activeTab = 1
UI.selectedCategoryFilter = "ALL"

local FRAME_W = 540
local FRAME_H = 552

local function CycleLanguage(currentCode)
    local ordered = { "AUTO" }
    for _, loc in ipairs(ns.GetRegisteredLocales()) do
        table.insert(ordered, loc.code)
    end
    for i, code in ipairs(ordered) do
        if code == currentCode then
            return ordered[(i % #ordered) + 1]
        end
    end
    return "AUTO"
end

local function GetKeybindLabel(list, activeKey)
    for _, def in ipairs(list) do
        if def.key == activeKey then
            return ns.L[def.localeKey]
        end
    end
    return tostring(activeKey)
end

local function CycleKeybind(list, currentKey)
    for i, def in ipairs(list) do
        if def.key == currentKey then
            local nextDef = list[(i % #list) + 1]
            return nextDef.key
        end
    end
    return list[1].key
end

local function CycleTargetCategory(currentKey)
    local ordered = { "AUTO" }
    for _, cat in ipairs(ns.Database.GetOrderedCategories()) do
        table.insert(ordered, cat.key)
    end
    for i, key in ipairs(ordered) do
        if key == currentKey then
            return ordered[(i % #ordered) + 1]
        end
    end
    return "AUTO"
end

local function CycleFilterCategory(currentKey)
    local ordered = { "ALL" }
    for _, cat in ipairs(ns.Database.GetOrderedCategories()) do
        table.insert(ordered, cat.key)
    end
    for i, key in ipairs(ordered) do
        if key == currentKey then
            return ordered[(i % #ordered) + 1]
        end
    end
    return "ALL"
end

local function NextItemCategory(currentKey)
    local cats = ns.Database.GetOrderedCategories()
    if #cats == 0 then
        return "misc"
    end
    for i, cat in ipairs(cats) do
        if cat.key == currentKey then
            return cats[(i % #cats) + 1].key
        end
    end
    return cats[1].key
end

local function ClearRowChildren(container)
    if not container._rows then
        container._rows = {}
        return
    end
    for i = 1, #container._rows do
        container._rows[i]:Hide()
    end
end

local function AcquireRow(container, index, height)
    container._rows = container._rows or {}
    local row = container._rows[index]
    if not row then
        row = CreateFrame("Frame", nil, container, "BackdropTemplate")
        row:SetHeight(height or 24)
        row:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 8,
            edgeSize = 8,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        row:SetBackdropColor(0.08, 0.09, 0.12, 0.78)
        row:SetBackdropBorderColor(0.25, 0.28, 0.35, 0.65)

        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetPoint("LEFT", row, "LEFT", 5, 0)
        row.icon = icon

        local textBtn = CreateFrame("Button", nil, row)
        textBtn:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        textBtn:SetPoint("RIGHT", row, "RIGHT", -186, 0)
        textBtn:SetHeight(20)
        local fs = textBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetAllPoints(textBtn)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        row.textBtn = textBtn
        row.text = fs

        local catBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        catBtn:SetSize(110, 18)
        catBtn:SetPoint("RIGHT", row, "RIGHT", -68, 0)
        row.catBtn = catBtn

        local delBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        delBtn:SetSize(60, 18)
        delBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        delBtn:SetText(ns.L.UI_REMOVE)
        row.delBtn = delBtn

        local rightText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        rightText:SetPoint("RIGHT", row, "RIGHT", -66, 0)
        rightText:SetJustifyH("RIGHT")
        row.rightText = rightText

        container._rows[index] = row
    end

    row:SetHeight(height or 24)
    row:Show()
    return row
end

local function BindItemHover(btn, itemLink, itemID)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if itemLink and itemLink:find("|H") then
            GameTooltip:SetHyperlink(itemLink)
        elseif itemID then
            GameTooltip:SetItemByID(itemID)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

local function CreateScrollArea(parent, topOffset, bottomOffset)
    local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, topOffset)
    holder:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, bottomOffset)
    holder:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 12,
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    holder:SetBackdropColor(0.04, 0.05, 0.07, 0.85)
    holder:SetBackdropBorderColor(0.3, 0.34, 0.42, 0.8)

    local scrollFrame = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -26, 6)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(FRAME_W - 64, 1)
    scrollFrame:SetScrollChild(content)

    return holder, scrollFrame, content
end

local function CreateDropInputBar(parent, yOffset, placeholderText, onAddItem)
    local bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, yOffset)
    bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, yOffset)
    bar:SetHeight(34)
    bar:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 12,
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    bar:SetBackdropColor(0.08, 0.12, 0.18, 0.9)
    bar:SetBackdropBorderColor(0.31, 0.76, 0.97, 0.75)

    local edit = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
    edit:SetPoint("LEFT", bar, "LEFT", 10, 0)
    edit:SetPoint("RIGHT", bar, "RIGHT", -84, 0)
    edit:SetHeight(22)
    edit:SetAutoFocus(false)

    local placeholder = edit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholder:SetPoint("LEFT", edit, "LEFT", 4, 0)
    placeholder:SetText(placeholderText)

    local function UpdatePlaceholder()
        if edit:GetText() == "" and not edit:HasFocus() then
            placeholder:Show()
        else
            placeholder:Hide()
        end
    end

    local function SubmitCursorOrText()
        local cursorType, itemID, itemLink = ns.Api.GetCursorInfo()
        if cursorType == "item" and itemID then
            ns.Api.ClearCursor()
            onAddItem(itemID, itemLink)
            edit:SetText("")
            edit:ClearFocus()
            UpdatePlaceholder()
            return
        end
        local text = edit:GetText()
        local parsed = ns.ExtractItemID(text)
        if parsed then
            onAddItem(parsed, text:find("|H") and text or nil)
            edit:SetText("")
            edit:ClearFocus()
            UpdatePlaceholder()
        else
            ns.Warn(ns.L.UI_INVALID_ITEM)
        end
    end

    edit:SetScript("OnReceiveDrag", SubmitCursorOrText)
    edit:SetScript("OnMouseDown", function(self)
        local cursorType = ns.Api.GetCursorInfo()
        if cursorType == "item" then
            SubmitCursorOrText()
        else
            self:SetFocus()
        end
    end)
    edit:SetScript("OnEditFocusGained", UpdatePlaceholder)
    edit:SetScript("OnEditFocusLost", UpdatePlaceholder)
    edit:SetScript("OnTextChanged", UpdatePlaceholder)
    edit:SetScript("OnEnterPressed", SubmitCursorOrText)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local addBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    addBtn:SetSize(70, 22)
    addBtn:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    addBtn:SetText(ns.L.UI_ADD)
    addBtn:SetScript("OnClick", SubmitCursorOrText)
    addBtn:SetScript("OnReceiveDrag", SubmitCursorOrText)

    bar:EnableMouse(true)
    bar:SetScript("OnReceiveDrag", SubmitCursorOrText)
    bar:SetScript("OnMouseUp", function()
        if ns.Api.GetCursorInfo() == "item" then
            SubmitCursorOrText()
        end
    end)

    return bar, edit
end

-- =========================================================================
-- TAB 1: PROTECTED ITEMS & CATEGORIES + EQUIPMENT SETS
-- =========================================================================
local function BuildProtectedTab(panel)
    -- Row 1: Mouse-Lock Target Category & New Category creation
    local targetLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    targetLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -12)
    targetLabel:SetText(ns.L.UI_TARGET_CATEGORY)

    local targetBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    targetBtn:SetSize(165, 22)
    targetBtn:SetPoint("LEFT", targetLabel, "RIGHT", 6, 0)
    targetBtn:SetScript("OnClick", function()
        ns.db.settings.targetCategory = CycleTargetCategory(ns.db.settings.targetCategory)
        UI.Refresh()
    end)
    panel.targetBtn = targetBtn

    local newCatEdit = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    newCatEdit:SetSize(112, 20)
    newCatEdit:SetPoint("RIGHT", panel, "RIGHT", -78, 0)
    newCatEdit:SetPoint("TOP", panel, "TOP", 0, -10)
    newCatEdit:SetAutoFocus(false)

    local newCatPh = newCatEdit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    newCatPh:SetPoint("LEFT", newCatEdit, "LEFT", 4, 0)
    newCatPh:SetText(ns.L.UI_NEW_CATEGORY)
    newCatEdit:SetScript("OnTextChanged", function(self)
        newCatPh:SetShown(self:GetText() == "" and not self:HasFocus())
    end)
    newCatEdit:SetScript("OnEditFocusGained", function() newCatPh:Hide() end)
    newCatEdit:SetScript("OnEditFocusLost", function(self) newCatPh:SetShown(self:GetText() == "") end)

    local function CreateCatFromInput()
        local name = newCatEdit:GetText()
        local ok, res = ns.Database.CreateCategory(name)
        if ok then
            ns.Print(ns.L.UI_CAT_CREATED, name)
            newCatEdit:SetText("")
            newCatEdit:ClearFocus()
            UI.selectedCategoryFilter = res
            UI.Refresh()
        elseif res == "EXISTS" then
            ns.Warn(ns.L.UI_CAT_EXISTS, name)
        else
            ns.Warn(ns.L.UI_CAT_EMPTY_NAME)
        end
    end
    newCatEdit:SetScript("OnEnterPressed", CreateCatFromInput)

    local createCatBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    createCatBtn:SetSize(62, 22)
    createCatBtn:SetPoint("LEFT", newCatEdit, "RIGHT", 4, 0)
    createCatBtn:SetText(ns.L.UI_CREATE)
    createCatBtn:SetScript("OnClick", CreateCatFromInput)

    -- Row 2: Filter Category + Enable toggle + Delete custom cat + Restore Defaults
    local filterLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    filterLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -42)
    filterLabel:SetText(ns.L.UI_FILTER_CATEGORY)

    local filterBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    filterBtn:SetSize(150, 22)
    filterBtn:SetPoint("LEFT", filterLabel, "RIGHT", 6, 0)
    filterBtn:SetScript("OnClick", function()
        UI.selectedCategoryFilter = CycleFilterCategory(UI.selectedCategoryFilter)
        UI.Refresh()
    end)
    panel.filterBtn = filterBtn

    local catEnableChk = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    catEnableChk:SetSize(22, 22)
    catEnableChk:SetPoint("LEFT", filterBtn, "RIGHT", 8, 0)
    local catEnableLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    catEnableLbl:SetPoint("LEFT", catEnableChk, "RIGHT", 2, 0)
    catEnableLbl:SetText(ns.L.UI_CATEGORY_ENABLED)
    catEnableChk:SetScript("OnClick", function(self)
        if UI.selectedCategoryFilter ~= "ALL" then
            ns.Database.SetCategoryEnabled(UI.selectedCategoryFilter, self:GetChecked())
            UI.Refresh()
        end
    end)
    panel.catEnableChk = catEnableChk
    panel.catEnableLbl = catEnableLbl

    local delCatBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    delCatBtn:SetSize(84, 20)
    delCatBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, -40)
    delCatBtn:SetText(ns.L.UI_DELETE_CATEGORY)
    delCatBtn:SetScript("OnClick", function()
        local ok, deletedName = ns.Database.DeleteCategory(UI.selectedCategoryFilter)
        if ok then
            ns.Print(ns.L.UI_CAT_DELETED, deletedName)
            UI.selectedCategoryFilter = "ALL"
            UI.Refresh()
        end
    end)
    panel.delCatBtn = delCatBtn

    -- Row 3: Drag & Drop / ItemID input bar
    CreateDropInputBar(panel, -70, ns.L.UI_DROP_PROTECTED, function(itemID, itemLink)
        local targetCat = UI.selectedCategoryFilter ~= "ALL" and UI.selectedCategoryFilter or nil
        local ok, resolvedCat, removedAutoSell = ns.Database.LockItem(itemID, targetCat, itemLink)
        if ok then
            local meta = ns.Api.GetItemNameAndLink(itemID, itemLink)
            if removedAutoSell then
                ns.Print(ns.L.ITEM_AUTOSELL_REMOVED_FOR_LOCK, meta.link)
            end
            ns.Print(ns.L.ITEM_LOCKED, meta.link, ns.Database.GetCategoryDisplayName(resolvedCat))
            ns.PlayLockSound(true)
            UI.Refresh()
        end
    end)

    -- Scroll list for Protected Items + Equipment Sets
    local _, _, content = CreateScrollArea(panel, -112, 40)
    panel.scrollContent = content

    -- Bottom bar: Tip + Restore defaults button
    local tipText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tipText:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 14)
    tipText:SetPoint("RIGHT", panel, "RIGHT", -160, 0)
    tipText:SetJustifyH("LEFT")
    panel.tipText = tipText

    local restoreBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    restoreBtn:SetSize(142, 22)
    restoreBtn:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 10)
    restoreBtn:SetText(ns.L.UI_RESTORE_DEFAULTS)
    restoreBtn:SetScript("OnClick", function()
        ns.Database.RestoreDefaultItems()
        ns.Print(ns.L.UI_DEFAULTS_RESTORED)
        UI.Refresh()
    end)
end

local function RefreshProtectedTab(panel)
    if not ns.db then
        return
    end
    panel.targetBtn:SetText(ns.Database.GetCategoryDisplayName(ns.db.settings.targetCategory))

    if UI.selectedCategoryFilter == "ALL" then
        panel.filterBtn:SetText(ns.L.UI_ALL_CATEGORIES)
        panel.catEnableChk:Hide()
        panel.catEnableLbl:Hide()
        panel.delCatBtn:Hide()
    else
        local cat = ns.Database.GetCategory(UI.selectedCategoryFilter)
        if not cat then
            UI.selectedCategoryFilter = "ALL"
            panel.filterBtn:SetText(ns.L.UI_ALL_CATEGORIES)
            panel.catEnableChk:Hide()
            panel.catEnableLbl:Hide()
            panel.delCatBtn:Hide()
        else
            panel.filterBtn:SetText(cat.name)
            panel.catEnableChk:SetChecked(cat.enabled)
            panel.catEnableChk:Show()
            panel.catEnableLbl:Show()
            panel.delCatBtn:SetShown(not cat.builtin)
        end
    end

    local lockKey = GetKeybindLabel(ns.Constants.LOCK_KEYBINDS, ns.db.settings.lockKeybind)
    local autoKey = GetKeybindLabel(ns.Constants.AUTOSELL_KEYBINDS, ns.db.settings.autoSellKeybind)
    panel.tipText:SetText(string.format(ns.L.UI_OPEN_BAGS_TIP, lockKey, autoKey))

    local content = panel.scrollContent
    ClearRowChildren(content)

    local lockedItems = ns.Database.GetLockedItems(UI.selectedCategoryFilter)
    local setItems = (ns.EquipmentSets and ns.EquipmentSets.GetSummaryList()) or {}

    local y = -4
    local rowIdx = 0

    -- Section 1: Locked Items header
    rowIdx = rowIdx + 1
    local hdr1 = AcquireRow(content, rowIdx, 22)
    hdr1:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
    hdr1:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
    hdr1:SetBackdropColor(0.12, 0.18, 0.28, 0.9)
    hdr1.icon:SetTexture(ns.Constants.ICONS.LOCK)
    hdr1.text:SetText("|cff4fc3f7" .. string.format(ns.L.UI_PROTECTED_ITEMS_HEADER, #lockedItems) .. "|r")
    hdr1.catBtn:Hide()
    hdr1.delBtn:Hide()
    hdr1.rightText:Hide()
    hdr1.textBtn:SetScript("OnEnter", nil)
    hdr1.textBtn:SetScript("OnLeave", nil)
    y = y - 26

    for _, item in ipairs(lockedItems) do
        rowIdx = rowIdx + 1
        local row = AcquireRow(content, rowIdx, 24)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
        row:SetBackdropColor(0.08, 0.09, 0.12, 0.8)

        row.icon:SetTexture(item.icon)
        row.text:SetText(item.link or item.name)
        BindItemHover(row.textBtn, item.link, item.itemID)

        local cat = ns.Database.GetCategory(item.category)
        local catLabel = cat and cat.name or item.category
        row.catBtn:SetText(catLabel)
        row.catBtn:Show()
        row.catBtn:SetScript("OnClick", function()
            local nextCat = NextItemCategory(item.category)
            ns.Database.MoveItemToCategory(item.itemID, nextCat)
            UI.Refresh()
        end)

        row.rightText:Hide()
        row.delBtn:SetText(ns.L.UI_REMOVE)
        row.delBtn:Show()
        row.delBtn:SetScript("OnClick", function()
            ns.Database.UnlockItem(item.itemID)
            ns.PlayLockSound(false)
            UI.Refresh()
        end)

        y = y - 26
    end

    -- Section 2: Equipment Sets (live read-only list)
    y = y - 8
    rowIdx = rowIdx + 1
    local hdr2 = AcquireRow(content, rowIdx, 22)
    hdr2:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
    hdr2:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
    hdr2:SetBackdropColor(0.10, 0.22, 0.24, 0.9)
    hdr2.icon:SetTexture(ns.Constants.ICONS.SET)
    hdr2.text:SetText("|cff80deea" .. string.format(ns.L.UI_EQUIP_SETS_HEADER, #setItems) .. "|r")
    hdr2.catBtn:Hide()
    hdr2.delBtn:Hide()
    hdr2.rightText:Hide()
    hdr2.textBtn:SetScript("OnEnter", nil)
    hdr2.textBtn:SetScript("OnLeave", nil)
    y = y - 26

    for _, item in ipairs(setItems) do
        rowIdx = rowIdx + 1
        local row = AcquireRow(content, rowIdx, 24)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
        row:SetBackdropColor(0.06, 0.11, 0.13, 0.8)

        row.icon:SetTexture(item.icon)
        row.text:SetText(item.link or item.name)
        BindItemHover(row.textBtn, item.link, item.itemID)

        row.catBtn:Hide()
        row.delBtn:Hide()
        row.rightText:SetText("|cff80deea" .. item.setsText .. "|r")
        row.rightText:ClearAllPoints()
        row.rightText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.rightText:Show()

        y = y - 26
    end

    content:SetHeight(math.max(1, -y + 10))
end

-- =========================================================================
-- TAB 2: AUTO-SELL LIST
-- =========================================================================
local function BuildAutoSellTab(panel)
    CreateDropInputBar(panel, -12, ns.L.UI_DROP_AUTOSELL, function(itemID, itemLink)
        local ok, errCode, extra = ns.Database.AddAutoSellItem(itemID, itemLink)
        local meta = ns.Api.GetItemNameAndLink(itemID, itemLink)
        if not ok then
            if errCode == "IN_SET" then
                ns.PlayBlockedSound()
                ns.Warn(ns.L.ITEM_IN_SET_CANNOT_AUTOSELL, meta.link, tostring(extra))
            else
                ns.Warn(ns.L.UI_INVALID_ITEM)
            end
            return
        end
        if extra then
            ns.Print(ns.L.ITEM_LOCKED_REMOVED_FOR_AUTOSELL, meta.link)
        else
            ns.Print(ns.L.ITEM_AUTOSELL_ADDED, meta.link)
        end
        ns.PlayLockSound(true)
        UI.Refresh()
    end)

    local _, _, content = CreateScrollArea(panel, -54, 16)
    panel.scrollContent = content
end

local function RefreshAutoSellTab(panel)
    if not ns.db then
        return
    end
    local content = panel.scrollContent
    ClearRowChildren(content)

    local items = ns.Database.GetAutoSellItems()
    local y = -4
    local rowIdx = 1

    local hdr = AcquireRow(content, rowIdx, 22)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
    hdr:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
    hdr:SetBackdropColor(0.24, 0.14, 0.10, 0.9)
    hdr.icon:SetTexture(ns.Constants.ICONS.AUTOSELL)
    hdr.text:SetText("|cffffab91" .. string.format(ns.L.UI_AUTOSELL_ITEMS_HEADER, #items) .. "|r")
    hdr.catBtn:Hide()
    hdr.delBtn:Hide()
    hdr.rightText:Hide()
    hdr.textBtn:SetScript("OnEnter", nil)
    hdr.textBtn:SetScript("OnLeave", nil)
    y = y - 26

    for _, item in ipairs(items) do
        rowIdx = rowIdx + 1
        local row = AcquireRow(content, rowIdx, 24)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
        row:SetBackdropColor(0.11, 0.08, 0.08, 0.82)

        row.icon:SetTexture(item.icon)
        row.text:SetText(item.link or item.name)
        BindItemHover(row.textBtn, item.link, item.itemID)

        row.catBtn:Hide()
        row.rightText:ClearAllPoints()
        row.rightText:SetPoint("RIGHT", row, "RIGHT", -68, 0)
        row.rightText:SetText(ns.FormatMoney(item.sellPrice or 0))
        row.rightText:Show()

        row.delBtn:SetText(ns.L.UI_REMOVE)
        row.delBtn:Show()
        row.delBtn:SetScript("OnClick", function()
            ns.Database.RemoveAutoSellItem(item.itemID)
            ns.PlayLockSound(false)
            UI.Refresh()
        end)

        y = y - 26
    end

    content:SetHeight(math.max(1, -y + 10))
end

-- =========================================================================
-- TAB 3: SETTINGS
-- =========================================================================
local SETTINGS_CHECKBOXES = {
    { key = "autoSellOnOpen",       localeKey = "SET_AUTOSELL_ON_OPEN" },
    { key = "sellGreyItems",        localeKey = "SET_SELL_GREY" },
    { key = "protectEquipmentSets", localeKey = "SET_PROTECT_SETS" },
    { key = "protectDefaultList",   localeKey = "SET_PROTECT_DEFAULT" },
    { key = "protectQuestItems",    localeKey = "SET_PROTECT_QUEST" },
    { key = "blockVendorSell",      localeKey = "SET_BLOCK_SELL" },
    { key = "autoBuyback",          localeKey = "SET_AUTO_BUYBACK" },
    { key = "blockDelete",          localeKey = "SET_BLOCK_DELETE" },
    { key = "blockDisenchant",      localeKey = "SET_BLOCK_DISENCHANT" },
    { key = "showBagIcons",         localeKey = "SET_SHOW_BAG_ICONS" },
    { key = "showTooltipInfo",      localeKey = "SET_SHOW_TOOLTIP" },
    { key = "debug",                localeKey = "SET_DEBUG" },
}

local function BuildSettingsControls(panel, startY)
    panel.checkboxes = {}
    panel.checkboxLabels = {}
    local y = startY or -12
    for _, def in ipairs(SETTINGS_CHECKBOXES) do
        local chk = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        chk:SetSize(24, 24)
        chk:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, y)

        local lbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", chk, "RIGHT", 6, 0)
        lbl:SetText(ns.L[def.localeKey])

        chk:SetScript("OnClick", function(self)
            ns.db.settings[def.key] = self:GetChecked() and true or false
            ns.FireCallback("SETTINGS_CHANGED", def.key)
            UI.Refresh()
        end)

        panel.checkboxes[def.key] = chk
        panel.checkboxLabels[def.key] = { fs = lbl, localeKey = def.localeKey }
        y = y - 26
    end

    -- Keybind selectors
    y = y - 8
    local lockLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lockLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, y)
    lockLbl:SetText(ns.L.SET_LOCK_KEYBIND)
    panel.lockKeyLbl = lockLbl

    local lockBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    lockBtn:SetSize(185, 22)
    lockBtn:SetPoint("LEFT", lockLbl, "RIGHT", 10, 0)
    lockBtn:SetScript("OnClick", function()
        ns.db.settings.lockKeybind = CycleKeybind(ns.Constants.LOCK_KEYBINDS, ns.db.settings.lockKeybind)
        ns.FireCallback("SETTINGS_CHANGED", "lockKeybind")
        UI.Refresh()
    end)
    panel.lockKeyBtn = lockBtn

    y = y - 30
    local autoLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    autoLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, y)
    autoLbl:SetText(ns.L.SET_AUTOSELL_KEYBIND)
    panel.autoKeyLbl = autoLbl

    local autoBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    autoBtn:SetSize(185, 22)
    autoBtn:SetPoint("LEFT", autoLbl, "RIGHT", 10, 0)
    autoBtn:SetScript("OnClick", function()
        ns.db.settings.autoSellKeybind = CycleKeybind(ns.Constants.AUTOSELL_KEYBINDS, ns.db.settings.autoSellKeybind)
        ns.FireCallback("SETTINGS_CHANGED", "autoSellKeybind")
        UI.Refresh()
    end)
    panel.autoKeyBtn = autoBtn

    -- Language selector (enUS built-in + any installed LockInventory_Locale_* extension)
    y = y - 30
    local langLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    langLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, y)
    langLbl:SetText(ns.L.SET_LANGUAGE)
    panel.langLbl = langLbl

    local langBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    langBtn:SetSize(185, 22)
    langBtn:SetPoint("LEFT", langLbl, "RIGHT", 10, 0)
    langBtn:SetScript("OnClick", function()
        local nextLang = CycleLanguage(ns.GetLanguageSetting())
        ns.SetLanguage(nextLang)
    end)
    panel.langBtn = langBtn
end

local function BuildSettingsTab(panel)
    BuildSettingsControls(panel, -12)
end

local function RefreshSettingsTab(panel)
    if not ns.db or not panel or not panel.checkboxes then
        return
    end
    for key, chk in pairs(panel.checkboxes) do
        chk:SetChecked(ns.db.settings[key] == true)
    end
    if panel.checkboxLabels then
        for _, meta in pairs(panel.checkboxLabels) do
            meta.fs:SetText(ns.L[meta.localeKey])
        end
    end
    if panel.lockKeyLbl then panel.lockKeyLbl:SetText(ns.L.SET_LOCK_KEYBIND) end
    if panel.autoKeyLbl then panel.autoKeyLbl:SetText(ns.L.SET_AUTOSELL_KEYBIND) end
    if panel.langLbl then panel.langLbl:SetText(ns.L.SET_LANGUAGE) end
    panel.lockKeyBtn:SetText(GetKeybindLabel(ns.Constants.LOCK_KEYBINDS, ns.db.settings.lockKeybind))
    panel.autoKeyBtn:SetText(GetKeybindLabel(ns.Constants.AUTOSELL_KEYBINDS, ns.db.settings.autoSellKeybind))
    if panel.langBtn then
        panel.langBtn:SetText(ns.GetLocaleDisplayName(ns.GetLanguageSetting()))
    end
end

-- =========================================================================
-- MAIN WINDOW
-- =========================================================================
function UI.SelectTab(index)
    UI.activeTab = index
    if not UI.frame then
        return
    end
    for i, tabPanel in ipairs(UI.frame.panels) do
        tabPanel:SetShown(i == index)
    end
    for i, tabBtn in ipairs(UI.frame.tabButtons) do
        if i == index then
            tabBtn:Disable()
        else
            tabBtn:Enable()
        end
    end
    UI.Refresh()
end

function UI.Refresh()
    if UI.blizzPanel and UI.blizzPanel:IsShown() then
        RefreshSettingsTab(UI.blizzPanel)
    end
    if not UI.frame or not UI.frame:IsShown() then
        return
    end
    if UI.activeTab == 1 then
        RefreshProtectedTab(UI.frame.panels[1])
    elseif UI.activeTab == 2 then
        RefreshAutoSellTab(UI.frame.panels[2])
    elseif UI.activeTab == 3 then
        RefreshSettingsTab(UI.frame.panels[3])
    end
end

-- =========================================================================
-- BLIZZARD OPTIONS > ADDONS PANEL (Settings API — WoW: Forever 16001)
-- =========================================================================
function UI.RegisterBlizzardSettings()
    if UI.blizzPanel then
        return
    end

    local panel = CreateFrame("Frame", "LockInventoryOptionsPanel", UIParent)
    panel.name = ns.title

    local iconTex = panel:CreateTexture(nil, "ARTWORK")
    iconTex:SetSize(32, 32)
    iconTex:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -14)
    iconTex:SetTexture(ns.Constants.ICONS.ADDON)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", iconTex, "TOPRIGHT", 10, -2)
    title:SetText(ns.title .. "  |cff9e9e9ev" .. ns.version .. "|r")

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    desc:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText(ns.L.UI_BLIZZ_DESC)
    panel.desc = desc

    local openProtBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openProtBtn:SetSize(150, 24)
    openProtBtn:SetPoint("TOPLEFT", iconTex, "BOTTOMLEFT", 0, -14)
    openProtBtn:SetText(ns.L.UI_OPEN_PROTECTED_BTN)
    panel.openProtBtn = openProtBtn
    openProtBtn:SetScript("OnClick", function()
        if HideUIPanel and SettingsPanel and SettingsPanel:IsShown() then
            HideUIPanel(SettingsPanel)
        end
        local f = UI.Create()
        f:Show()
        UI.SelectTab(1)
    end)

    local openAutoBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openAutoBtn:SetSize(150, 24)
    openAutoBtn:SetPoint("LEFT", openProtBtn, "RIGHT", 10, 0)
    openAutoBtn:SetText(ns.L.UI_OPEN_AUTOSELL_BTN)
    panel.openAutoBtn = openAutoBtn
    openAutoBtn:SetScript("OnClick", function()
        if HideUIPanel and SettingsPanel and SettingsPanel:IsShown() then
            HideUIPanel(SettingsPanel)
        end
        local f = UI.Create()
        f:Show()
        UI.SelectTab(2)
    end)

    BuildSettingsControls(panel, -104)

    panel:SetScript("OnShow", function()
        RefreshSettingsTab(panel)
    end)

    UI.blizzPanel = panel

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, ns.title)
        if category then
            Settings.RegisterAddOnCategory(category)
            UI.settingsCategory = category
        end
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function UI.Create()
    if UI.frame then
        return UI.frame
    end

    local f = CreateFrame("Frame", "LockInventoryConfigFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(FRAME_W, FRAME_H)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetFrameStrata("HIGH")
    f:Hide()

    local titleIcon = f:CreateTexture(nil, "OVERLAY")
    titleIcon:SetSize(18, 18)
    titleIcon:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -3)
    titleIcon:SetTexture(ns.Constants.ICONS.ADDON)

    local titleFs = f.TitleText or (f.TitleContainer and f.TitleContainer.TitleText)
    if titleFs then
        titleFs:SetText(ns.title .. "  |cff9e9e9ev" .. ns.version .. "|r")
    end

    if UISpecialFrames then
        table.insert(UISpecialFrames, "LockInventoryConfigFrame")
    end

    -- Top tab buttons
    local tabLabels = { ns.L.TAB_PROTECTED, ns.L.TAB_AUTOSELL, ns.L.TAB_SETTINGS }
    f.tabButtons = {}
    f.panels = {}

    for i, label in ipairs(tabLabels) do
        local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        btn:SetSize(118, 24)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + (i - 1) * 124, -30)
        btn:SetText(label)
        btn:SetScript("OnClick", function()
            UI.SelectTab(i)
        end)
        f.tabButtons[i] = btn

        local panel = CreateFrame("Frame", nil, f)
        panel:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -58)
        panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 6)
        panel:Hide()
        f.panels[i] = panel
    end

    BuildProtectedTab(f.panels[1])
    BuildAutoSellTab(f.panels[2])
    BuildSettingsTab(f.panels[3])

    f:SetScript("OnShow", function()
        if ns.EquipmentSets then
            ns.EquipmentSets.Refresh()
        end
        UI.Refresh()
    end)

    UI.frame = f
    UI.SelectTab(1)
    return f
end

function UI.RefreshLocale()
    if UI.blizzPanel then
        if UI.blizzPanel.desc then UI.blizzPanel.desc:SetText(ns.L.UI_BLIZZ_DESC) end
        if UI.blizzPanel.openProtBtn then UI.blizzPanel.openProtBtn:SetText(ns.L.UI_OPEN_PROTECTED_BTN) end
        if UI.blizzPanel.openAutoBtn then UI.blizzPanel.openAutoBtn:SetText(ns.L.UI_OPEN_AUTOSELL_BTN) end
        RefreshSettingsTab(UI.blizzPanel)
    end
    if UI.frame then
        local tabKeys = { "TAB_PROTECTED", "TAB_AUTOSELL", "TAB_SETTINGS" }
        for i, btn in ipairs(UI.frame.tabButtons or {}) do
            btn:SetText(ns.L[tabKeys[i]])
        end
        if UI.frame.panels and UI.frame.panels[3] then
            RefreshSettingsTab(UI.frame.panels[3])
        end
    end
    UI.Refresh()
end

function UI.Toggle()
    local f = UI.Create()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end
