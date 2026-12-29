local _, ns = ...

local UI = {}
ns.ConfigFrame = UI

UI.frame = nil
UI.activeTab = 1
UI.selectedCategoryFilter = "ALL"
UI.selectedProtectedScopeFilter = "ALL"
UI.selectedAutoSellScopeFilter = "ALL"
UI.shareSource = "ALL_PROTECTED"
UI.shareScopeFilter = "ALL"
UI.shareChannel = "WHISPER"
UI.importScope = "ACCOUNT"
UI.importMode = "MERGE"

local FRAME_W = 700
local FRAME_H = 576

local function CycleBankTarget(current)
    local maxBags = ns.Api and ns.Api.GetMaxBankBagSlots() or 6
    local ordered = { "NONE", "ANY", "MAIN" }
    for i = 1, maxBags do
        table.insert(ordered, "BANK_BAG_" .. tostring(i))
    end
    local curKey = current or "NONE"
    for i, key in ipairs(ordered) do
        if key == curKey then
            local nextKey = ordered[(i % #ordered) + 1]
            return nextKey == "NONE" and nil or nextKey
        end
    end
    return "ANY"
end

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

local function CycleScopeFilter(current)
    local ordered = { "ALL", "ACCOUNT", "CHARACTER" }
    for i, sc in ipairs(ordered) do
        if sc == current then
            return ordered[(i % #ordered) + 1]
        end
    end
    return "ALL"
end

local function ToggleScope(current)
    return current == "CHARACTER" and "ACCOUNT" or "CHARACTER"
end

local function ScopeShortLabel(scope)
    if scope == "CHARACTER" then
        return "|cff80deea" .. ns.L.SCOPE_CHARACTER_SHORT .. "|r"
    end
    return "|cffffd54f" .. ns.L.SCOPE_ACCOUNT_SHORT .. "|r"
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

local function CycleShareSource(current)
    local ordered = { "ALL_PROTECTED", "AUTOSELL", "FULL" }
    for _, cat in ipairs(ns.Database.GetOrderedCategories()) do
        table.insert(ordered, "CAT:" .. cat.key)
    end
    for i, val in ipairs(ordered) do
        if val == current then
            return ordered[(i % #ordered) + 1]
        end
    end
    return "ALL_PROTECTED"
end

local function GetShareSourceLabel(source)
    if source == "ALL_PROTECTED" then
        return ns.L.SHARE_SOURCE_ALL_PROTECTED
    elseif source == "AUTOSELL" then
        return ns.L.SHARE_SOURCE_AUTOSELL
    elseif source == "FULL" then
        return ns.L.SHARE_SOURCE_FULL
    elseif type(source) == "string" and source:sub(1, 4) == "CAT:" then
        return ns.Database.GetCategoryDisplayName(source:sub(5))
    end
    return ns.L.SHARE_SOURCE_ALL_PROTECTED
end

local function CycleShareChannel(current)
    local ordered = { "WHISPER", "PARTY", "RAID", "GUILD" }
    for i, ch in ipairs(ordered) do
        if ch == current then
            return ordered[(i % #ordered) + 1]
        end
    end
    return "WHISPER"
end

local function GetShareChannelLabel(channel)
    if channel == "PARTY" then return ns.L.SHARE_CHANNEL_PARTY end
    if channel == "RAID" then return ns.L.SHARE_CHANNEL_RAID end
    if channel == "GUILD" then return ns.L.SHARE_CHANNEL_GUILD end
    return ns.L.SHARE_CHANNEL_WHISPER
end

local function FormatShareError(errCode)
    if errCode == "MISSING_TARGET" then return ns.L.SHARE_ERR_MISSING_TARGET end
    if errCode == "NOT_IN_GROUP" then return ns.L.SHARE_ERR_NOT_IN_GROUP end
    if errCode == "NOT_IN_RAID" then return ns.L.SHARE_ERR_NOT_IN_RAID end
    if errCode == "NOT_IN_GUILD" then return ns.L.SHARE_ERR_NOT_IN_GUILD end
    return tostring(errCode or "ERROR")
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
        textBtn:SetPoint("RIGHT", row, "RIGHT", -298, 0)
        textBtn:SetHeight(20)
        local fs = textBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetAllPoints(textBtn)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        row.textBtn = textBtn
        row.text = fs

        local scopeBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        scopeBtn:SetSize(48, 18)
        scopeBtn:SetPoint("RIGHT", row, "RIGHT", -246, 0)
        row.scopeBtn = scopeBtn

        local minKeepEdit = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
        minKeepEdit:SetSize(42, 18)
        minKeepEdit:SetPoint("RIGHT", row, "RIGHT", -168, 0)
        minKeepEdit:SetAutoFocus(false)
        if minKeepEdit.SetNumeric then
            minKeepEdit:SetNumeric(true)
        end
        if minKeepEdit.SetMaxLetters then
            minKeepEdit:SetMaxLetters(4)
        end
        if minKeepEdit.SetJustifyH then
            minKeepEdit:SetJustifyH("CENTER")
        end
        local minKeepPh = minKeepEdit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        minKeepPh:SetPoint("CENTER", minKeepEdit, "CENTER", -1, 0)
        minKeepEdit.placeholder = minKeepPh
        minKeepEdit:Hide()
        row.minKeepEdit = minKeepEdit

        local minKeepLbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        minKeepLbl:SetPoint("RIGHT", minKeepEdit, "LEFT", -6, 0)
        minKeepLbl:SetText(ns.L.UI_MIN_KEEP_LABEL)
        minKeepLbl:Hide()
        row.minKeepLbl = minKeepLbl

        local catBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        catBtn:SetSize(84, 18)
        catBtn:SetPoint("RIGHT", row, "RIGHT", -66, 0)
        row.catBtn = catBtn

        local bankBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        bankBtn:SetSize(56, 18)
        bankBtn:SetPoint("RIGHT", catBtn, "LEFT", -4, 0)
        bankBtn:Hide()
        row.bankBtn = bankBtn

        local pinBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        pinBtn:SetSize(56, 18)
        pinBtn:SetPoint("RIGHT", bankBtn, "LEFT", -4, 0)
        pinBtn:Hide()
        row.pinBtn = pinBtn

        local delBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        delBtn:SetSize(58, 18)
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

local function BindMinKeepControl(row, item, isAutoSell)
    local edit = row.minKeepEdit
    local lbl = row.minKeepLbl
    local currentVal = ns.Database.NormalizeMinKeep(item.minKeep)

    lbl:SetText(ns.L.UI_MIN_KEEP_LABEL)
    lbl:Show()

    edit:ClearAllPoints()
    if isAutoSell then
        edit:SetPoint("RIGHT", row, "RIGHT", -144, 0)
    else
        edit:SetPoint("RIGHT", row.pinBtn, "LEFT", -6, 0)
    end
    lbl:ClearAllPoints()
    lbl:SetPoint("RIGHT", edit, "LEFT", -6, 0)

    row.scopeBtn:ClearAllPoints()
    row.scopeBtn:SetPoint("RIGHT", lbl, "LEFT", -6, 0)

    row.textBtn:ClearAllPoints()
    row.textBtn:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.textBtn:SetPoint("RIGHT", row.scopeBtn, "LEFT", -6, 0)

    local phText = isAutoSell and "0" or ns.L.UI_MIN_KEEP_ALL
    edit.placeholder:SetText(phText)

    local function UpdatePh(self)
        local focused = self.HasFocus and self:HasFocus()
        self.placeholder:SetShown((self:GetText() == "") and not focused)
    end

    edit:SetScript("OnTextChanged", nil)
    edit:SetScript("OnEditFocusGained", nil)
    edit:SetScript("OnEditFocusLost", nil)
    edit:SetScript("OnEnterPressed", nil)
    edit:SetScript("OnEscapePressed", nil)

    edit:SetText(currentVal > 0 and tostring(currentVal) or "")
    edit.placeholder:SetShown(currentVal <= 0)
    edit:Show()

    local function Commit(self)
        local raw = self:GetText()
        local newVal = ns.Database.NormalizeMinKeep(raw)
        if newVal ~= currentVal then
            currentVal = newVal
            if isAutoSell then
                ns.Database.SetAutoSellItemMinKeep(item.itemID, newVal, item.scope)
            else
                ns.Database.SetLockedItemMinKeep(item.itemID, newVal, item.scope)
            end
        else
            self:SetText(currentVal > 0 and tostring(currentVal) or "")
            UpdatePh(self)
        end
    end

    edit:SetScript("OnTextChanged", UpdatePh)
    edit:SetScript("OnEditFocusGained", function(self)
        self.placeholder:Hide()
        if self.HighlightText then
            self:HighlightText()
        end
    end)
    edit:SetScript("OnEditFocusLost", function(self)
        Commit(self)
        UpdatePh(self)
    end)
    edit:SetScript("OnEnterPressed", function(self)
        Commit(self)
        self:ClearFocus()
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText(currentVal > 0 and tostring(currentVal) or "")
        self:ClearFocus()
        UpdatePh(self)
    end)
    edit:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(ns.L.UI_MIN_KEEP_LABEL, 0.31, 0.76, 0.97)
        GameTooltip:AddLine(isAutoSell and ns.L.UI_MIN_KEEP_TIP_AUTOSELL or ns.L.UI_MIN_KEEP_TIP_LOCKED, 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    edit:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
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

local function CreateDropInputBar(parent, yOffset, placeholderLocaleKey, onAddItem)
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
    placeholder:SetText(ns.L[placeholderLocaleKey])
    bar.placeholder = placeholder
    bar.placeholderLocaleKey = placeholderLocaleKey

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
            local bag, slot = ns.Guards.GetCursorItemSlot()
            ns.Api.ClearCursor()
            onAddItem(itemID, itemLink, bag, slot)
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
    bar.addBtn = addBtn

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
    -- Row 1: Mouse-Lock Target Category + Add Scope + New Category creation
    local targetLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    targetLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -12)
    targetLabel:SetText(ns.L.UI_TARGET_CATEGORY)
    panel.targetLabel = targetLabel

    local targetBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    targetBtn:SetSize(128, 22)
    targetBtn:SetPoint("LEFT", targetLabel, "RIGHT", 4, 0)
    targetBtn:SetScript("OnClick", function()
        ns.db.settings.targetCategory = CycleTargetCategory(ns.db.settings.targetCategory)
        UI.Refresh()
    end)
    panel.targetBtn = targetBtn

    local addScopeLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    addScopeLbl:SetPoint("LEFT", targetBtn, "RIGHT", 8, 0)
    addScopeLbl:SetText(ns.L.UI_ADD_SCOPE)
    panel.addScopeLbl = addScopeLbl

    local addScopeBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    addScopeBtn:SetSize(82, 22)
    addScopeBtn:SetPoint("LEFT", addScopeLbl, "RIGHT", 4, 0)
    addScopeBtn:SetScript("OnClick", function()
        ns.Database.SetDefaultScope(ToggleScope(ns.Database.GetDefaultScope()))
        UI.Refresh()
    end)
    panel.addScopeBtn = addScopeBtn

    local createCatBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    createCatBtn:SetSize(56, 22)
    createCatBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -8)
    createCatBtn:SetText(ns.L.UI_CREATE)
    panel.createCatBtn = createCatBtn

    local newCatEdit = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    newCatEdit:SetSize(102, 20)
    newCatEdit:SetPoint("RIGHT", createCatBtn, "LEFT", -6, 0)
    newCatEdit:SetAutoFocus(false)

    local newCatPh = newCatEdit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    newCatPh:SetPoint("LEFT", newCatEdit, "LEFT", 4, 0)
    newCatPh:SetText(ns.L.UI_NEW_CATEGORY)
    panel.newCatPh = newCatPh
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
    createCatBtn:SetScript("OnClick", CreateCatFromInput)

    -- Row 2: Filter Category + Scope Filter + Enable toggle + Delete custom cat
    local filterLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    filterLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -42)
    filterLabel:SetText(ns.L.UI_FILTER_CATEGORY)
    panel.filterLabel = filterLabel

    local filterBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    filterBtn:SetSize(130, 22)
    filterBtn:SetPoint("LEFT", filterLabel, "RIGHT", 4, 0)
    filterBtn:SetScript("OnClick", function()
        UI.selectedCategoryFilter = CycleFilterCategory(UI.selectedCategoryFilter)
        UI.Refresh()
    end)
    panel.filterBtn = filterBtn

    local scopeFilterLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scopeFilterLbl:SetPoint("LEFT", filterBtn, "RIGHT", 8, 0)
    scopeFilterLbl:SetText(ns.L.UI_FILTER_SCOPE)
    panel.scopeFilterLbl = scopeFilterLbl

    local scopeFilterBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    scopeFilterBtn:SetSize(92, 22)
    scopeFilterBtn:SetPoint("LEFT", scopeFilterLbl, "RIGHT", 4, 0)
    scopeFilterBtn:SetScript("OnClick", function()
        UI.selectedProtectedScopeFilter = CycleScopeFilter(UI.selectedProtectedScopeFilter)
        UI.Refresh()
    end)
    panel.scopeFilterBtn = scopeFilterBtn

    local catEnableChk = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    catEnableChk:SetSize(22, 22)
    catEnableChk:SetPoint("LEFT", scopeFilterBtn, "RIGHT", 6, 0)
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

    local catBankBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    catBankBtn:SetSize(92, 20)
    catBankBtn:SetPoint("LEFT", catEnableLbl, "RIGHT", 8, 0)
    catBankBtn:SetScript("OnClick", function()
        if UI.selectedCategoryFilter ~= "ALL" then
            local cur = ns.Database.GetCategoryBankTarget(UI.selectedCategoryFilter)
            ns.Database.SetCategoryBankTarget(UI.selectedCategoryFilter, CycleBankTarget(cur))
            UI.Refresh()
        end
    end)
    catBankBtn:Hide()
    panel.catBankBtn = catBankBtn

    local delCatBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    delCatBtn:SetSize(78, 20)
    delCatBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -39)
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
    local dropBar = CreateDropInputBar(panel, -70, "UI_DROP_PROTECTED", function(itemID, itemLink)
        local targetCat = UI.selectedCategoryFilter ~= "ALL" and UI.selectedCategoryFilter or nil
        local targetScope = (UI.selectedProtectedScopeFilter ~= "ALL") and UI.selectedProtectedScopeFilter or ns.Database.GetDefaultScope()
        local ok, resolvedCat, removedAutoSell, usedScope = ns.Database.LockItem(itemID, targetCat, itemLink, targetScope)
        if ok then
            local meta = ns.Api.GetItemNameAndLink(itemID, itemLink)
            if removedAutoSell then
                ns.Print(ns.L.ITEM_AUTOSELL_REMOVED_FOR_LOCK, meta.link)
            end
            ns.Print(ns.L.ITEM_LOCKED_SCOPE, meta.link, ns.Database.GetCategoryDisplayName(resolvedCat), ns.Database.GetScopeDisplayName(usedScope))
            ns.PlayLockSound(true)
            UI.Refresh()
        end
    end)
    panel.dropBar = dropBar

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
    panel.restoreBtn = restoreBtn
end

local function RefreshProtectedTab(panel)
    if not ns.db then
        return
    end
    panel.targetBtn:SetText(ns.Database.GetCategoryDisplayName(ns.db.settings.targetCategory))
    panel.addScopeBtn:SetText(ns.Database.GetScopeDisplayName(ns.Database.GetDefaultScope()))
    panel.scopeFilterBtn:SetText(ns.Database.GetScopeDisplayName(UI.selectedProtectedScopeFilter))

    if UI.selectedCategoryFilter == "ALL" then
        panel.filterBtn:SetText(ns.L.UI_ALL_CATEGORIES)
        panel.catEnableChk:Hide()
        panel.catEnableLbl:Hide()
        panel.catBankBtn:Hide()
        panel.delCatBtn:Hide()
    else
        local cat = ns.Database.GetCategory(UI.selectedCategoryFilter)
        if not cat then
            UI.selectedCategoryFilter = "ALL"
            panel.filterBtn:SetText(ns.L.UI_ALL_CATEGORIES)
            panel.catEnableChk:Hide()
            panel.catEnableLbl:Hide()
            panel.catBankBtn:Hide()
            panel.delCatBtn:Hide()
        else
            panel.filterBtn:SetText(cat.name)
            panel.catEnableChk:SetChecked(cat.enabled)
            panel.catEnableChk:Show()
            panel.catEnableLbl:Show()
            local bankShort = ns.Database.GetBankTargetDisplayName(cat.bankTarget, true)
            panel.catBankBtn:SetText(string.format(ns.L.UI_CAT_BANK_BTN, bankShort))
            panel.catBankBtn:Show()
            panel.delCatBtn:SetShown(not cat.builtin)
        end
    end

    local lockKey = GetKeybindLabel(ns.Constants.LOCK_KEYBINDS, ns.db.settings.lockKeybind)
    local autoKey = GetKeybindLabel(ns.Constants.AUTOSELL_KEYBINDS, ns.db.settings.autoSellKeybind)
    local scopeName = ns.Database.GetScopeDisplayName(ns.Database.GetDefaultScope())
    panel.tipText:SetText(string.format(ns.L.UI_OPEN_BAGS_TIP, lockKey, scopeName, autoKey))

    local content = panel.scrollContent
    ClearRowChildren(content)

    local lockedItems = ns.Database.GetLockedItems(UI.selectedCategoryFilter, UI.selectedProtectedScopeFilter)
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
    hdr1.textBtn:ClearAllPoints()
    hdr1.textBtn:SetPoint("LEFT", hdr1.icon, "RIGHT", 6, 0)
    hdr1.textBtn:SetPoint("RIGHT", hdr1, "RIGHT", -8, 0)
    hdr1.scopeBtn:Hide()
    hdr1.minKeepLbl:Hide()
    hdr1.minKeepEdit:Hide()
    hdr1.pinBtn:Hide()
    hdr1.bankBtn:Hide()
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

        row.scopeBtn:SetText(ScopeShortLabel(item.scope))
        row.scopeBtn:Show()
        row.scopeBtn:SetScript("OnClick", function()
            local nextScope = ToggleScope(item.scope)
            ns.Database.SetLockedItemScope(item.itemID, item.scope, nextScope)
            UI.Refresh()
        end)

        -- Position Pin button (pins are independent of the lock; the Pinned tab lists them all)
        local pinText = item.pin and ("|cff4dd0e1" .. ns.PositionLock.FormatPinShort(item.pin) .. "|r") or ns.L.UI_PIN_NONE
        row.pinBtn:SetText(pinText)
        row.pinBtn:Show()
        row.pinBtn:SetScript("OnClick", function()
            if item.pin then
                ns.PositionLock.UnpinItem(item.itemID)
                ns.Print(ns.L.PIN_CLEARED_CHAT, item.link or item.name)
            else
                local fromEnd = IsShiftKeyDown and IsShiftKeyDown() or false
                local ok, res = ns.PositionLock.PinItemFromCurrentLocation(item.itemID, fromEnd)
                if ok then
                    ns.Print(ns.L.PIN_SET_CHAT, item.link or item.name, ns.PositionLock.FormatPinLong(res))
                else
                    ns.Warn(ns.L.PIN_NOT_IN_BAGS, item.link or item.name)
                end
            end
            UI.Refresh()
        end)
        row.pinBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(ns.L.UI_PIN_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
            if item.pin then
                GameTooltip:AddLine(ns.PositionLock.FormatPinLong(item.pin), 0.35, 0.90, 1.0)
                GameTooltip:AddLine(ns.L.UI_PIN_TOOLTIP_CLEAR, 0.85, 0.85, 0.85, true)
            else
                GameTooltip:AddLine(ns.L.UI_PIN_TOOLTIP_SET, 0.85, 0.85, 0.85, true)
            end
            GameTooltip:Show()
        end)
        row.pinBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        -- Bank destination button (item override or inherited category target)
        local bankShort
        if item.bankTarget then
            bankShort = "|cff81d4fa" .. ns.Database.GetBankTargetDisplayName(item.bankTarget, true) .. "|r"
        elseif item.effectiveBankTarget then
            bankShort = "|cff9e9e9e(" .. ns.Database.GetBankTargetDisplayName(item.effectiveBankTarget, true) .. ")|r"
        else
            bankShort = "--"
        end
        row.bankBtn:SetText(bankShort)
        row.bankBtn:Show()
        row.bankBtn:SetScript("OnClick", function()
            local nextTarget = CycleBankTarget(item.bankTarget)
            ns.Database.SetLockedItemBankTarget(item.itemID, nextTarget, item.scope)
            UI.Refresh()
        end)
        row.bankBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(ns.L.UI_BANK_TOOLTIP_TITLE, 0.31, 0.76, 0.97)
            if item.bankTarget then
                GameTooltip:AddLine(ns.Database.GetBankTargetDisplayName(item.bankTarget), 0.55, 0.85, 1.0)
            elseif item.effectiveBankTarget then
                GameTooltip:AddLine(string.format(ns.L.UI_BANK_TOOLTIP_INHERITED, ns.Database.GetBankTargetDisplayName(item.effectiveBankTarget)), 0.8, 0.8, 0.8)
            else
                GameTooltip:AddLine(ns.L.BANK_TARGET_NONE, 0.75, 0.75, 0.75)
            end
            GameTooltip:AddLine(ns.L.UI_BANK_TOOLTIP_HINT, 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        end)
        row.bankBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        BindMinKeepControl(row, item, false)

        local cat = ns.Database.GetCategory(item.category)
        local catLabel = cat and cat.name or item.category
        row.catBtn:SetText(catLabel)
        row.catBtn:Show()
        row.catBtn:SetScript("OnClick", function()
            local nextCat = NextItemCategory(item.category)
            ns.Database.MoveItemToCategory(item.itemID, nextCat, item.scope)
            UI.Refresh()
        end)

        row.rightText:Hide()
        row.delBtn:SetText(ns.L.UI_REMOVE)
        row.delBtn:Show()
        row.delBtn:SetScript("OnClick", function()
            ns.Database.UnlockItem(item.itemID, item.scope)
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
    hdr2.textBtn:ClearAllPoints()
    hdr2.textBtn:SetPoint("LEFT", hdr2.icon, "RIGHT", 6, 0)
    hdr2.textBtn:SetPoint("RIGHT", hdr2, "RIGHT", -8, 0)
    hdr2.scopeBtn:Hide()
    hdr2.minKeepLbl:Hide()
    hdr2.minKeepEdit:Hide()
    hdr2.pinBtn:Hide()
    hdr2.bankBtn:Hide()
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
        row.textBtn:ClearAllPoints()
        row.textBtn:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.textBtn:SetPoint("RIGHT", row, "RIGHT", -130, 0)

        row.scopeBtn:Hide()
        row.minKeepLbl:Hide()
        row.minKeepEdit:Hide()
        row.pinBtn:Hide()
        row.bankBtn:Hide()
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
-- TAB 2: PINNED ITEMS (POSITION ONLY; INDEPENDENT OF LOCKS)
-- =========================================================================
local function BuildPinnedTab(panel)
    panel.dropBar = CreateDropInputBar(panel, -12, "UI_DROP_PINNED", function(itemID, itemLink, bag, slot)
        local meta = ns.Api.GetItemNameAndLink(itemID, itemLink)
        local fromEnd = IsShiftKeyDown and IsShiftKeyDown() or false
        local ok, res
        if bag ~= nil and slot ~= nil then
            ok, res = ns.PositionLock.PinSlot(bag, slot, fromEnd)
        else
            ok, res = ns.PositionLock.PinItemFromCurrentLocation(itemID, fromEnd)
        end
        if not ok then
            ns.Warn(ns.L.PIN_NOT_IN_BAGS, meta.link)
            return
        end
        ns.Print(ns.L.PIN_SET_CHAT, meta.link, ns.PositionLock.FormatPinLong(res))
        ns.PlayLockSound(true)
        UI.Refresh()
    end)

    local _, _, content = CreateScrollArea(panel, -54, 40)
    panel.scrollContent = content

    local tipText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tipText:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 14)
    tipText:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
    tipText:SetJustifyH("LEFT")
    panel.tipText = tipText
end

local function RefreshPinnedTab(panel)
    if not ns.db then
        return
    end
    panel.tipText:SetText(string.format(ns.L.UI_PINNED_TIP, GetKeybindLabel(ns.Constants.PIN_KEYBINDS, ns.db.settings.pinKeybind)))

    local content = panel.scrollContent
    ClearRowChildren(content)

    local items = ns.Database.GetPinnedItems()
    local y = -4

    local function NextRow(index, height)
        local row = AcquireRow(content, index, height)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
        row.scopeBtn:Hide()
        row.minKeepLbl:Hide()
        row.minKeepEdit:Hide()
        row.pinBtn:Hide()
        row.bankBtn:Hide()
        row.catBtn:Hide()
        y = y - 26
        return row
    end

    local hdr = NextRow(1, 22)
    hdr:SetBackdropColor(0.08, 0.20, 0.24, 0.9)
    hdr.icon:SetTexture(ns.Constants.ICONS.PIN)
    hdr.icon:SetVertexColor(0.35, 0.90, 1.0, 1.0)
    hdr.text:SetText("|cff4dd0e1" .. string.format(ns.L.UI_PINNED_ITEMS_HEADER, #items) .. "|r")
    hdr.textBtn:ClearAllPoints()
    hdr.textBtn:SetPoint("LEFT", hdr.icon, "RIGHT", 6, 0)
    hdr.textBtn:SetPoint("RIGHT", hdr, "RIGHT", -8, 0)
    hdr.delBtn:Hide()
    hdr.rightText:Hide()

    for i, item in ipairs(items) do
        local row = NextRow(i + 1, 24)
        row:SetBackdropColor(0.06, 0.11, 0.13, 0.8)
        row.icon:SetTexture(item.icon)
        row.text:SetText(item.link or item.name)
        BindItemHover(row.textBtn, item.link, item.itemID)

        row.rightText:SetText("|cff4dd0e1" .. ns.PositionLock.FormatPinLong(item.pin) .. "|r")
        row.rightText:Show()

        row.delBtn:SetText(ns.L.UI_REMOVE)
        row.delBtn:Show()
        row.delBtn:SetScript("OnClick", function()
            ns.PositionLock.UnpinItem(item.itemID)
            ns.Print(ns.L.PIN_CLEARED_CHAT, item.link or item.name)
            ns.PlayLockSound(false)
            UI.Refresh()
        end)
    end

    content:SetHeight(math.max(1, -y + 10))
end

-- =========================================================================
-- TAB 3: AUTO-SELL LIST
-- =========================================================================
local function BuildAutoSellTab(panel)
    -- Row 1: Scope Filter + Add Scope toggle
    local filterLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    filterLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -14)
    filterLbl:SetText(ns.L.UI_FILTER_SCOPE)
    panel.scopeFilterLbl = filterLbl

    local filterBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    filterBtn:SetSize(112, 22)
    filterBtn:SetPoint("LEFT", filterLbl, "RIGHT", 6, 0)
    filterBtn:SetScript("OnClick", function()
        UI.selectedAutoSellScopeFilter = CycleScopeFilter(UI.selectedAutoSellScopeFilter)
        UI.Refresh()
    end)
    panel.scopeFilterBtn = filterBtn

    local addScopeLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    addScopeLbl:SetPoint("LEFT", filterBtn, "RIGHT", 16, 0)
    addScopeLbl:SetText(ns.L.UI_ADD_SCOPE)
    panel.addScopeLbl = addScopeLbl

    local addScopeBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    addScopeBtn:SetSize(102, 22)
    addScopeBtn:SetPoint("LEFT", addScopeLbl, "RIGHT", 6, 0)
    addScopeBtn:SetScript("OnClick", function()
        ns.Database.SetDefaultScope(ToggleScope(ns.Database.GetDefaultScope()))
        UI.Refresh()
    end)
    panel.addScopeBtn = addScopeBtn

    local dropBar = CreateDropInputBar(panel, -42, "UI_DROP_AUTOSELL", function(itemID, itemLink)
        local targetScope = (UI.selectedAutoSellScopeFilter ~= "ALL") and UI.selectedAutoSellScopeFilter or ns.Database.GetDefaultScope()
        local ok, errCode, extra, usedScope = ns.Database.AddAutoSellItem(itemID, itemLink, targetScope)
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
            ns.Print(ns.L.ITEM_AUTOSELL_ADDED_SCOPE, meta.link, ns.Database.GetScopeDisplayName(usedScope))
        end
        ns.PlayLockSound(true)
        UI.Refresh()
    end)
    panel.dropBar = dropBar

    local _, _, content = CreateScrollArea(panel, -84, 16)
    panel.scrollContent = content
end

local function RefreshAutoSellTab(panel)
    if not ns.db then
        return
    end
    panel.scopeFilterBtn:SetText(ns.Database.GetScopeDisplayName(UI.selectedAutoSellScopeFilter))
    panel.addScopeBtn:SetText(ns.Database.GetScopeDisplayName(ns.Database.GetDefaultScope()))

    local content = panel.scrollContent
    ClearRowChildren(content)

    local items = ns.Database.GetAutoSellItems(UI.selectedAutoSellScopeFilter)
    local y = -4
    local rowIdx = 1

    local hdr = AcquireRow(content, rowIdx, 22)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
    hdr:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
    hdr:SetBackdropColor(0.24, 0.14, 0.10, 0.9)
    hdr.icon:SetTexture(ns.Constants.ICONS.AUTOSELL)
    hdr.text:SetText("|cffffab91" .. string.format(ns.L.UI_AUTOSELL_ITEMS_HEADER, #items) .. "|r")
    hdr.textBtn:ClearAllPoints()
    hdr.textBtn:SetPoint("LEFT", hdr.icon, "RIGHT", 6, 0)
    hdr.textBtn:SetPoint("RIGHT", hdr, "RIGHT", -8, 0)
    hdr.scopeBtn:Hide()
    hdr.minKeepLbl:Hide()
    hdr.minKeepEdit:Hide()
    hdr.pinBtn:Hide()
    hdr.bankBtn:Hide()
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

        row.scopeBtn:SetText(ScopeShortLabel(item.scope))
        row.scopeBtn:Show()
        row.scopeBtn:SetScript("OnClick", function()
            local nextScope = ToggleScope(item.scope)
            ns.Database.SetAutoSellItemScope(item.itemID, item.scope, nextScope)
            UI.Refresh()
        end)

        row.pinBtn:Hide()
        row.bankBtn:Hide()
        BindMinKeepControl(row, item, true)

        row.catBtn:Hide()
        row.rightText:ClearAllPoints()
        row.rightText:SetPoint("RIGHT", row, "RIGHT", -66, 0)
        row.rightText:SetText(ns.FormatMoney(item.sellPrice or 0))
        row.rightText:Show()

        row.delBtn:SetText(ns.L.UI_REMOVE)
        row.delBtn:Show()
        row.delBtn:SetScript("OnClick", function()
            ns.Database.RemoveAutoSellItem(item.itemID, item.scope)
            ns.PlayLockSound(false)
            UI.Refresh()
        end)

        y = y - 26
    end

    content:SetHeight(math.max(1, -y + 10))
end

-- =========================================================================
-- TAB 4: SHARE / EXPORT / IMPORT (STRING + IN-GAME FRIENDS)
-- =========================================================================
local function GenerateCurrentExport()
    if UI.shareSource == "ALL_PROTECTED" then
        return ns.Share.ExportCategory("ALL", UI.shareScopeFilter)
    elseif UI.shareSource == "AUTOSELL" then
        return ns.Share.ExportAutoSell(UI.shareScopeFilter)
    elseif UI.shareSource == "FULL" then
        return ns.Share.ExportAll(UI.shareScopeFilter)
    elseif type(UI.shareSource) == "string" and UI.shareSource:sub(1, 4) == "CAT:" then
        return ns.Share.ExportCategory(UI.shareSource:sub(5), UI.shareScopeFilter)
    end
    return ns.Share.ExportCategory("ALL", UI.shareScopeFilter)
end

local function BuildShareTab(panel)
    -- Incoming In-Game Share Offer Banner (shown only when a friend sends a list)
    local offerBar = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    offerBar:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -10)
    offerBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -10)
    offerBar:SetHeight(34)
    offerBar:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 8,
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    offerBar:SetBackdropColor(0.08, 0.22, 0.14, 0.94)
    offerBar:SetBackdropBorderColor(0.4, 0.9, 0.55, 0.9)
    offerBar:Hide()
    panel.offerBar = offerBar

    local offerText = offerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    offerText:SetPoint("LEFT", offerBar, "LEFT", 8, 0)
    offerText:SetPoint("RIGHT", offerBar, "RIGHT", -178, 0)
    offerText:SetJustifyH("LEFT")
    offerText:SetWordWrap(false)
    panel.offerText = offerText

    local offerDismissBtn = CreateFrame("Button", nil, offerBar, "UIPanelButtonTemplate")
    offerDismissBtn:SetSize(72, 22)
    offerDismissBtn:SetPoint("RIGHT", offerBar, "RIGHT", -6, 0)
    offerDismissBtn:SetText(ns.L.SHARE_OFFER_DISMISS)
    offerDismissBtn:SetScript("OnClick", function()
        ns.Share.ClearPendingOffer()
        UI.Refresh()
    end)
    panel.offerDismissBtn = offerDismissBtn

    local offerImportBtn = CreateFrame("Button", nil, offerBar, "UIPanelButtonTemplate")
    offerImportBtn:SetSize(94, 22)
    offerImportBtn:SetPoint("RIGHT", offerDismissBtn, "LEFT", -4, 0)
    offerImportBtn:SetText(ns.L.SHARE_OFFER_IMPORT)
    offerImportBtn:SetScript("OnClick", function()
        local offer = ns.Share.GetPendingOffer()
        if not offer then
            return
        end
        local ok, report = ns.Share.Import(offer.decoded, {
            scope = UI.importScope,
            mode = UI.importMode,
        })
        if ok and report then
            local skipped = (report.skippedProtected or 0) + (report.skippedAutoSell or 0)
            ns.Print(ns.L.SHARE_IMPORT_OK,
                ns.Database.GetScopeDisplayName(report.scope),
                report.addedProtected, report.addedAutoSell, skipped)
            ns.PlayLockSound(true)
            ns.Share.ClearPendingOffer()
            UI.Refresh()
        end
    end)
    panel.offerImportBtn = offerImportBtn

    -- Row 1: Export Source + Scope Filter + Generate Button
    local srcLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    srcLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -52)
    srcLbl:SetText(ns.L.SHARE_SOURCE_LABEL)
    panel.srcLbl = srcLbl

    local srcBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    srcBtn:SetSize(166, 22)
    srcBtn:SetPoint("LEFT", srcLbl, "RIGHT", 6, 0)
    srcBtn:SetScript("OnClick", function()
        UI.shareSource = CycleShareSource(UI.shareSource)
        UI.Refresh()
    end)
    panel.srcBtn = srcBtn

    local scopeLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scopeLbl:SetPoint("LEFT", srcBtn, "RIGHT", 8, 0)
    scopeLbl:SetText(ns.L.UI_FILTER_SCOPE)
    panel.shareScopeLbl = scopeLbl

    local scopeBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    scopeBtn:SetSize(94, 22)
    scopeBtn:SetPoint("LEFT", scopeLbl, "RIGHT", 4, 0)
    scopeBtn:SetScript("OnClick", function()
        UI.shareScopeFilter = CycleScopeFilter(UI.shareScopeFilter)
        UI.Refresh()
    end)
    panel.shareScopeBtn = scopeBtn

    local exportBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    exportBtn:SetSize(112, 22)
    exportBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -48)
    exportBtn:SetText(ns.L.SHARE_EXPORT_BTN)
    panel.exportBtn = exportBtn

    -- Row 2: In-Game Share Channel + Whisper Target + Send In-Game Button
    local chLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    chLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -84)
    chLbl:SetText(ns.L.SHARE_CHANNEL_LABEL)
    panel.chLbl = chLbl

    local chBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    chBtn:SetSize(84, 22)
    chBtn:SetPoint("LEFT", chLbl, "RIGHT", 6, 0)
    chBtn:SetScript("OnClick", function()
        UI.shareChannel = CycleShareChannel(UI.shareChannel)
        UI.Refresh()
    end)
    panel.chBtn = chBtn

    local targetEdit = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    targetEdit:SetSize(150, 20)
    targetEdit:SetPoint("LEFT", chBtn, "RIGHT", 10, 0)
    targetEdit:SetAutoFocus(false)
    panel.targetEdit = targetEdit

    local targetPh = targetEdit:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    targetPh:SetPoint("LEFT", targetEdit, "LEFT", 4, 0)
    targetPh:SetText(ns.L.SHARE_TARGET_PLACEHOLDER)
    panel.targetPh = targetPh
    targetEdit:SetScript("OnTextChanged", function(self)
        targetPh:SetShown(self:GetText() == "" and not self:HasFocus())
    end)
    targetEdit:SetScript("OnEditFocusGained", function() targetPh:Hide() end)
    targetEdit:SetScript("OnEditFocusLost", function(self) targetPh:SetShown(self:GetText() == "") end)
    targetEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local useTargetBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    useTargetBtn:SetSize(58, 22)
    useTargetBtn:SetPoint("LEFT", targetEdit, "RIGHT", 6, 0)
    useTargetBtn:SetText(ns.L.SHARE_USE_TARGET_BTN)
    useTargetBtn:SetScript("OnClick", function()
        if UnitExists and UnitIsPlayer and UnitExists("target") and UnitIsPlayer("target") then
            local name = ns.Api.GetUnitName("target")
            if name then
                targetEdit:SetText(name)
                targetPh:Hide()
            end
        end
    end)
    panel.useTargetBtn = useTargetBtn

    local sendBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    sendBtn:SetSize(112, 22)
    sendBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -80)
    sendBtn:SetText(ns.L.SHARE_SEND_BTN)
    panel.sendBtn = sendBtn

    -- Center: Multi-line Scrollable Export / Import String Box
    local holder = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    holder:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -114)
    holder:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 54)
    holder:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 12,
        edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    holder:SetBackdropColor(0.04, 0.05, 0.07, 0.90)
    holder:SetBackdropBorderColor(0.31, 0.76, 0.97, 0.70)

    local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", holder, "TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -28, 8)

    local textBox = CreateFrame("EditBox", nil, scroll)
    textBox:SetMultiLine(true)
    textBox:SetAutoFocus(false)
    textBox:SetFontObject("ChatFontNormal")
    textBox:SetWidth(FRAME_W - 76)
    textBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(textBox)
    panel.textBox = textBox

    local boxPh = holder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    boxPh:SetPoint("TOPLEFT", holder, "TOPLEFT", 12, -12)
    boxPh:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -32, -12)
    boxPh:SetJustifyH("LEFT")
    boxPh:SetText(ns.L.SHARE_TEXT_PLACEHOLDER)
    panel.boxPh = boxPh

    textBox:SetScript("OnTextChanged", function(self)
        boxPh:SetShown(self:GetText() == "")
    end)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function()
        textBox:SetFocus()
    end)

    -- Wire Export & Send buttons
    exportBtn:SetScript("OnClick", function()
        local encoded, summary = GenerateCurrentExport()
        if not encoded then
            ns.Warn(ns.L.SHARE_EXPORT_EMPTY)
            return
        end
        textBox:SetText(encoded)
        boxPh:Hide()
        textBox:SetFocus()
        if textBox.HighlightText then
            textBox:HighlightText()
        end
        ns.Print(ns.L.SHARE_EXPORT_OK, summary.protectedCount or 0, summary.autoSellCount or 0)
    end)

    sendBtn:SetScript("OnClick", function()
        local payload = textBox:GetText()
        if not payload or payload:match("^%s*$") then
            local encoded = GenerateCurrentExport()
            if not encoded then
                ns.Warn(ns.L.SHARE_EXPORT_EMPTY)
                return
            end
            payload = encoded
            textBox:SetText(encoded)
            boxPh:Hide()
        end
        local ok, res, decoded = ns.Share.SendInGame(payload, UI.shareChannel, targetEdit:GetText())
        if not ok then
            ns.Warn(ns.L.SHARE_SEND_FAILED, FormatShareError(res))
            return
        end
        local summaryText = ns.Share.FormatSummary(decoded)
        local dest = (UI.shareChannel == "WHISPER") and targetEdit:GetText() or GetShareChannelLabel(UI.shareChannel)
        ns.Print(ns.L.SHARE_SENT_OK, summaryText, dest, res)
    end)

    -- Bottom Row: Import Scope + Import Mode + Import Button + Clear Button
    local impScopeLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    impScopeLbl:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 18)
    impScopeLbl:SetText(ns.L.SHARE_IMPORT_SCOPE_LABEL)
    panel.impScopeLbl = impScopeLbl

    local impScopeBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    impScopeBtn:SetSize(92, 22)
    impScopeBtn:SetPoint("LEFT", impScopeLbl, "RIGHT", 4, 0)
    impScopeBtn:SetScript("OnClick", function()
        UI.importScope = ToggleScope(UI.importScope)
        UI.Refresh()
    end)
    panel.impScopeBtn = impScopeBtn

    local impModeLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    impModeLbl:SetPoint("LEFT", impScopeBtn, "RIGHT", 10, 0)
    impModeLbl:SetText(ns.L.SHARE_IMPORT_MODE_LABEL)
    panel.impModeLbl = impModeLbl

    local impModeBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    impModeBtn:SetSize(104, 22)
    impModeBtn:SetPoint("LEFT", impModeLbl, "RIGHT", 4, 0)
    impModeBtn:SetScript("OnClick", function()
        UI.importMode = (UI.importMode == "MERGE") and "REPLACE" or "MERGE"
        UI.Refresh()
    end)
    panel.impModeBtn = impModeBtn

    local clearBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    clearBtn:SetSize(58, 22)
    clearBtn:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 14)
    clearBtn:SetText(ns.L.SHARE_CLEAR_BTN)
    clearBtn:SetScript("OnClick", function()
        textBox:SetText("")
        textBox:ClearFocus()
        boxPh:Show()
    end)
    panel.clearBtn = clearBtn

    local importBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    importBtn:SetSize(104, 22)
    importBtn:SetPoint("RIGHT", clearBtn, "LEFT", -6, 0)
    importBtn:SetText(ns.L.SHARE_IMPORT_BTN)
    importBtn:SetScript("OnClick", function()
        local raw = textBox:GetText()
        local ok, res = ns.Share.Import(raw, {
            scope = UI.importScope,
            mode = UI.importMode,
        })
        if not ok then
            ns.Warn(ns.L.SHARE_IMPORT_INVALID, tostring(res))
            return
        end
        local skipped = (res.skippedProtected or 0) + (res.skippedAutoSell or 0)
        ns.Print(ns.L.SHARE_IMPORT_OK,
            ns.Database.GetScopeDisplayName(res.scope),
            res.addedProtected, res.addedAutoSell, skipped)
        ns.PlayLockSound(true)
        UI.Refresh()
    end)
    panel.importBtn = importBtn
end

local function RefreshShareTab(panel)
    if not ns.db or not panel then
        return
    end
    panel.srcBtn:SetText(GetShareSourceLabel(UI.shareSource))
    panel.shareScopeBtn:SetText(ns.Database.GetScopeDisplayName(UI.shareScopeFilter))
    panel.chBtn:SetText(GetShareChannelLabel(UI.shareChannel))
    panel.impScopeBtn:SetText(ns.Database.GetScopeDisplayName(UI.importScope))
    panel.impModeBtn:SetText(UI.importMode == "REPLACE" and ns.L.SHARE_MODE_REPLACE or ns.L.SHARE_MODE_MERGE)

    local isWhisper = (UI.shareChannel == "WHISPER")
    panel.targetEdit:SetShown(isWhisper)
    panel.useTargetBtn:SetShown(isWhisper)

    local offer = ns.Share and ns.Share.GetPendingOffer()
    if offer and offer.decoded then
        local summary = ns.Share.FormatSummary(offer.decoded)
        panel.offerText:SetText(string.format(ns.L.SHARE_OFFER_BANNER, offer.sender, summary))
        panel.offerBar:Show()
    else
        panel.offerBar:Hide()
    end
end

-- =========================================================================
-- TAB 5: SETTINGS
-- =========================================================================
local SETTINGS_CHECKBOXES = {
    { key = "autoSellOnOpen",       localeKey = "SET_AUTOSELL_ON_OPEN" },
    { key = "sellGreyItems",        localeKey = "SET_SELL_GREY" },
    { key = "logSoldItems",         localeKey = "SET_LOG_SOLD_ITEMS" },
    { key = "protectEquipmentSets", localeKey = "SET_PROTECT_SETS" },
    { key = "protectDefaultList",   localeKey = "SET_PROTECT_DEFAULT" },
    { key = "protectQuestItems",    localeKey = "SET_PROTECT_QUEST" },
    { key = "blockVendorSell",      localeKey = "SET_BLOCK_SELL" },
    { key = "autoBuyback",          localeKey = "SET_AUTO_BUYBACK" },
    { key = "blockDelete",          localeKey = "SET_BLOCK_DELETE" },
    { key = "blockDisenchant",      localeKey = "SET_BLOCK_DISENCHANT" },
    { key = "positionLockBlockDrag", localeKey = "SET_PIN_BLOCK_DRAG" },
    { key = "sortSellLast",         localeKey = "SET_SORT_SELL_LAST" },
    { key = "bankMatchExisting",    localeKey = "SET_BANK_MATCH_EXISTING" },
    { key = "bankMoveFromAllInBag", localeKey = "SET_BANK_PULL_ALL_BAG" },
    { key = "showBagIcons",         localeKey = "SET_SHOW_BAG_ICONS" },
    { key = "showPinIcons",         localeKey = "SET_SHOW_PIN_ICONS" },
    { key = "showBankIcons",        localeKey = "SET_SHOW_BANK_ICONS" },
    { key = "showTooltipInfo",      localeKey = "SET_SHOW_TOOLTIP" },
    { key = "debug",                localeKey = "SET_DEBUG" },
}

local function BuildSettingsControls(panel, startY, targetContainer)
    local host = targetContainer or panel
    panel.checkboxes = {}
    panel.checkboxLabels = {}
    local y = startY or -10
    for _, def in ipairs(SETTINGS_CHECKBOXES) do
        local chk = CreateFrame("CheckButton", nil, host, "UICheckButtonTemplate")
        chk:SetSize(22, 22)
        chk:SetPoint("TOPLEFT", host, "TOPLEFT", 14, y)

        local lbl = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", chk, "RIGHT", 6, 0)
        lbl:SetText(ns.L[def.localeKey])

        chk:SetScript("OnClick", function(self)
            ns.db.settings[def.key] = self:GetChecked() and true or false
            ns.FireCallback("SETTINGS_CHANGED", def.key)
            UI.Refresh()
        end)

        panel.checkboxes[def.key] = chk
        panel.checkboxLabels[def.key] = { fs = lbl, localeKey = def.localeKey }
        y = y - 24
    end

    -- Default scope selector (Account vs Character)
    y = y - 6
    local scopeLbl = host:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scopeLbl:SetPoint("TOPLEFT", host, "TOPLEFT", 16, y)
    scopeLbl:SetText(ns.L.SET_DEFAULT_SCOPE)
    panel.defaultScopeLbl = scopeLbl

    local scopeBtn = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    scopeBtn:SetSize(165, 22)
    scopeBtn:SetPoint("LEFT", scopeLbl, "RIGHT", 10, 0)
    scopeBtn:SetScript("OnClick", function()
        ns.Database.SetDefaultScope(ToggleScope(ns.Database.GetDefaultScope()))
        UI.Refresh()
    end)
    panel.defaultScopeBtn = scopeBtn

    -- Keybind selectors
    y = y - 28
    local lockLbl = host:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lockLbl:SetPoint("TOPLEFT", host, "TOPLEFT", 16, y)
    lockLbl:SetText(ns.L.SET_LOCK_KEYBIND)
    panel.lockKeyLbl = lockLbl

    local lockBtn = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    lockBtn:SetSize(185, 22)
    lockBtn:SetPoint("LEFT", lockLbl, "RIGHT", 10, 0)
    lockBtn:SetScript("OnClick", function()
        ns.db.settings.lockKeybind = CycleKeybind(ns.Constants.LOCK_KEYBINDS, ns.db.settings.lockKeybind)
        ns.FireCallback("SETTINGS_CHANGED", "lockKeybind")
        UI.Refresh()
    end)
    panel.lockKeyBtn = lockBtn

    y = y - 28
    local autoLbl = host:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    autoLbl:SetPoint("TOPLEFT", host, "TOPLEFT", 16, y)
    autoLbl:SetText(ns.L.SET_AUTOSELL_KEYBIND)
    panel.autoKeyLbl = autoLbl

    local autoBtn = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    autoBtn:SetSize(185, 22)
    autoBtn:SetPoint("LEFT", autoLbl, "RIGHT", 10, 0)
    autoBtn:SetScript("OnClick", function()
        ns.db.settings.autoSellKeybind = CycleKeybind(ns.Constants.AUTOSELL_KEYBINDS, ns.db.settings.autoSellKeybind)
        ns.FireCallback("SETTINGS_CHANGED", "autoSellKeybind")
        UI.Refresh()
    end)
    panel.autoKeyBtn = autoBtn

    y = y - 28
    local pinLbl = host:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pinLbl:SetPoint("TOPLEFT", host, "TOPLEFT", 16, y)
    pinLbl:SetText(ns.L.SET_PIN_KEYBIND)
    panel.pinKeyLbl = pinLbl

    local pinBtn = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    pinBtn:SetSize(185, 22)
    pinBtn:SetPoint("LEFT", pinLbl, "RIGHT", 10, 0)
    pinBtn:SetScript("OnClick", function()
        ns.db.settings.pinKeybind = CycleKeybind(ns.Constants.PIN_KEYBINDS, ns.db.settings.pinKeybind)
        ns.FireCallback("SETTINGS_CHANGED", "pinKeybind")
        UI.Refresh()
    end)
    panel.pinKeyBtn = pinBtn

    y = y - 28
    local fbLbl = host:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fbLbl:SetPoint("TOPLEFT", host, "TOPLEFT", 16, y)
    fbLbl:SetText(ns.L.SET_BANK_FALLBACK)
    panel.bankFallbackLbl = fbLbl

    local fbBtn = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    fbBtn:SetSize(185, 22)
    fbBtn:SetPoint("LEFT", fbLbl, "RIGHT", 10, 0)
    fbBtn:SetScript("OnClick", function()
        ns.db.settings.bankFallbackMode = ((ns.db.settings.bankFallbackMode or "ANY") == "ANY") and "SKIP" or "ANY"
        ns.FireCallback("SETTINGS_CHANGED", "bankFallbackMode")
        UI.Refresh()
    end)
    panel.bankFallbackBtn = fbBtn

    -- Language selector (enUS built-in + any installed LockInventory_Locale_* extension)
    y = y - 28
    local langLbl = host:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    langLbl:SetPoint("TOPLEFT", host, "TOPLEFT", 16, y)
    langLbl:SetText(ns.L.SET_LANGUAGE)
    panel.langLbl = langLbl

    local langBtn = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    langBtn:SetSize(185, 22)
    langBtn:SetPoint("LEFT", langLbl, "RIGHT", 10, 0)
    langBtn:SetScript("OnClick", function()
        local nextLang = CycleLanguage(ns.GetLanguageSetting())
        ns.SetLanguage(nextLang)
    end)
    panel.langBtn = langBtn

    y = y - 32
    local debugLogBtn = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    debugLogBtn:SetSize(185, 22)
    debugLogBtn:SetPoint("TOPLEFT", host, "TOPLEFT", 16, y)
    debugLogBtn:SetText(ns.L.SET_OPEN_DEBUG_LOG)
    debugLogBtn:SetScript("OnClick", function()
        if ns.DebugLogFrame and ns.DebugLogFrame.Show then
            ns.DebugLogFrame.Show()
        end
    end)
    panel.debugLogBtn = debugLogBtn

    if targetContainer and targetContainer.SetHeight then
        targetContainer:SetHeight(math.max(1, -y + 40))
    end
end

local function BuildSettingsTab(panel)
    local _, _, content = CreateScrollArea(panel, -10, 12)
    BuildSettingsControls(panel, -8, content)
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
    if panel.defaultScopeLbl then panel.defaultScopeLbl:SetText(ns.L.SET_DEFAULT_SCOPE) end
    if panel.defaultScopeBtn then
        panel.defaultScopeBtn:SetText(ns.Database.GetScopeDisplayName(ns.Database.GetDefaultScope()))
    end
    if panel.lockKeyLbl then panel.lockKeyLbl:SetText(ns.L.SET_LOCK_KEYBIND) end
    if panel.autoKeyLbl then panel.autoKeyLbl:SetText(ns.L.SET_AUTOSELL_KEYBIND) end
    if panel.pinKeyLbl then panel.pinKeyLbl:SetText(ns.L.SET_PIN_KEYBIND) end
    if panel.bankFallbackLbl then panel.bankFallbackLbl:SetText(ns.L.SET_BANK_FALLBACK) end
    if panel.langLbl then panel.langLbl:SetText(ns.L.SET_LANGUAGE) end
    panel.lockKeyBtn:SetText(GetKeybindLabel(ns.Constants.LOCK_KEYBINDS, ns.db.settings.lockKeybind))
    panel.autoKeyBtn:SetText(GetKeybindLabel(ns.Constants.AUTOSELL_KEYBINDS, ns.db.settings.autoSellKeybind))
    if panel.pinKeyBtn then
        panel.pinKeyBtn:SetText(GetKeybindLabel(ns.Constants.PIN_KEYBINDS, ns.db.settings.pinKeybind))
    end
    if panel.bankFallbackBtn then
        local fb = ns.db.settings.bankFallbackMode or "ANY"
        panel.bankFallbackBtn:SetText(fb == "SKIP" and ns.L.BANK_FALLBACK_SKIP or ns.L.BANK_FALLBACK_ANY)
    end
    if panel.langBtn then
        panel.langBtn:SetText(ns.GetLocaleDisplayName(ns.GetLanguageSetting()))
    end
    if panel.debugLogBtn then
        panel.debugLogBtn:SetText(ns.L.SET_OPEN_DEBUG_LOG)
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

function UI.OpenTab(index)
    local f = UI.Create()
    f:Show()
    UI.SelectTab(index)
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
        RefreshPinnedTab(UI.frame.panels[2])
    elseif UI.activeTab == 3 then
        RefreshAutoSellTab(UI.frame.panels[3])
    elseif UI.activeTab == 4 then
        RefreshShareTab(UI.frame.panels[4])
    elseif UI.activeTab == 5 then
        RefreshSettingsTab(UI.frame.panels[5])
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
    openProtBtn:SetSize(140, 24)
    openProtBtn:SetPoint("TOPLEFT", iconTex, "BOTTOMLEFT", 0, -14)
    openProtBtn:SetText(ns.L.UI_OPEN_PROTECTED_BTN)
    panel.openProtBtn = openProtBtn
    openProtBtn:SetScript("OnClick", function()
        if HideUIPanel and SettingsPanel and SettingsPanel:IsShown() then
            HideUIPanel(SettingsPanel)
        end
        UI.OpenTab(1)
    end)

    local openAutoBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openAutoBtn:SetSize(140, 24)
    openAutoBtn:SetPoint("LEFT", openProtBtn, "RIGHT", 8, 0)
    openAutoBtn:SetText(ns.L.UI_OPEN_AUTOSELL_BTN)
    panel.openAutoBtn = openAutoBtn
    openAutoBtn:SetScript("OnClick", function()
        if HideUIPanel and SettingsPanel and SettingsPanel:IsShown() then
            HideUIPanel(SettingsPanel)
        end
        UI.OpenTab(3)
    end)

    local openShareBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openShareBtn:SetSize(140, 24)
    openShareBtn:SetPoint("LEFT", openAutoBtn, "RIGHT", 8, 0)
    openShareBtn:SetText(ns.L.UI_OPEN_SHARE_BTN)
    panel.openShareBtn = openShareBtn
    openShareBtn:SetScript("OnClick", function()
        if HideUIPanel and SettingsPanel and SettingsPanel:IsShown() then
            HideUIPanel(SettingsPanel)
        end
        UI.OpenTab(4)
    end)

    local _, _, scrollContent = CreateScrollArea(panel, -98, 12)
    BuildSettingsControls(panel, -8, scrollContent)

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
    if titleFs and type(titleFs) == "table" and titleFs.SetText then
        titleFs:SetText(ns.title .. "  |cff9e9e9ev" .. ns.version .. "|r")
    end

    if UISpecialFrames then
        table.insert(UISpecialFrames, "LockInventoryConfigFrame")
    end

    -- Top tab buttons
    local tabLabels = { ns.L.TAB_PROTECTED, ns.L.TAB_PINNED, ns.L.TAB_AUTOSELL, ns.L.TAB_SHARE, ns.L.TAB_SETTINGS }
    f.tabButtons = {}
    f.panels = {}

    for i, label in ipairs(tabLabels) do
        local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        btn:SetSize(128, 24)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + (i - 1) * 136, -30)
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
    BuildPinnedTab(f.panels[2])
    BuildAutoSellTab(f.panels[3])
    BuildShareTab(f.panels[4])
    BuildSettingsTab(f.panels[5])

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
        if UI.blizzPanel.openShareBtn then UI.blizzPanel.openShareBtn:SetText(ns.L.UI_OPEN_SHARE_BTN) end
        RefreshSettingsTab(UI.blizzPanel)
    end
    if UI.frame then
        local tabKeys = { "TAB_PROTECTED", "TAB_PINNED", "TAB_AUTOSELL", "TAB_SHARE", "TAB_SETTINGS" }
        for i, btn in ipairs(UI.frame.tabButtons or {}) do
            btn:SetText(ns.L[tabKeys[i]])
        end
        local p1 = UI.frame.panels and UI.frame.panels[1]
        if p1 then
            if p1.targetLabel then p1.targetLabel:SetText(ns.L.UI_TARGET_CATEGORY) end
            if p1.addScopeLbl then p1.addScopeLbl:SetText(ns.L.UI_ADD_SCOPE) end
            if p1.createCatBtn then p1.createCatBtn:SetText(ns.L.UI_CREATE) end
            if p1.newCatPh then p1.newCatPh:SetText(ns.L.UI_NEW_CATEGORY) end
            if p1.filterLabel then p1.filterLabel:SetText(ns.L.UI_FILTER_CATEGORY) end
            if p1.scopeFilterLbl then p1.scopeFilterLbl:SetText(ns.L.UI_FILTER_SCOPE) end
            if p1.catEnableLbl then p1.catEnableLbl:SetText(ns.L.UI_CATEGORY_ENABLED) end
            if p1.delCatBtn then p1.delCatBtn:SetText(ns.L.UI_DELETE_CATEGORY) end
            if p1.restoreBtn then p1.restoreBtn:SetText(ns.L.UI_RESTORE_DEFAULTS) end
            if p1.dropBar then
                if p1.dropBar.placeholder then p1.dropBar.placeholder:SetText(ns.L[p1.dropBar.placeholderLocaleKey]) end
                if p1.dropBar.addBtn then p1.dropBar.addBtn:SetText(ns.L.UI_ADD) end
            end
        end
        local p2 = UI.frame.panels and UI.frame.panels[2]
        if p2 and p2.dropBar then
            if p2.dropBar.placeholder then p2.dropBar.placeholder:SetText(ns.L[p2.dropBar.placeholderLocaleKey]) end
            if p2.dropBar.addBtn then p2.dropBar.addBtn:SetText(ns.L.UI_ADD) end
        end
        local p3 = UI.frame.panels and UI.frame.panels[3]
        if p3 then
            if p3.scopeFilterLbl then p3.scopeFilterLbl:SetText(ns.L.UI_FILTER_SCOPE) end
            if p3.addScopeLbl then p3.addScopeLbl:SetText(ns.L.UI_ADD_SCOPE) end
            if p3.dropBar then
                if p3.dropBar.placeholder then p3.dropBar.placeholder:SetText(ns.L[p3.dropBar.placeholderLocaleKey]) end
                if p3.dropBar.addBtn then p3.dropBar.addBtn:SetText(ns.L.UI_ADD) end
            end
        end
        local p4 = UI.frame.panels and UI.frame.panels[4]
        if p4 then
            if p4.offerImportBtn then p4.offerImportBtn:SetText(ns.L.SHARE_OFFER_IMPORT) end
            if p4.offerDismissBtn then p4.offerDismissBtn:SetText(ns.L.SHARE_OFFER_DISMISS) end
            if p4.srcLbl then p4.srcLbl:SetText(ns.L.SHARE_SOURCE_LABEL) end
            if p4.shareScopeLbl then p4.shareScopeLbl:SetText(ns.L.UI_FILTER_SCOPE) end
            if p4.exportBtn then p4.exportBtn:SetText(ns.L.SHARE_EXPORT_BTN) end
            if p4.chLbl then p4.chLbl:SetText(ns.L.SHARE_CHANNEL_LABEL) end
            if p4.targetPh then p4.targetPh:SetText(ns.L.SHARE_TARGET_PLACEHOLDER) end
            if p4.useTargetBtn then p4.useTargetBtn:SetText(ns.L.SHARE_USE_TARGET_BTN) end
            if p4.sendBtn then p4.sendBtn:SetText(ns.L.SHARE_SEND_BTN) end
            if p4.boxPh then p4.boxPh:SetText(ns.L.SHARE_TEXT_PLACEHOLDER) end
            if p4.impScopeLbl then p4.impScopeLbl:SetText(ns.L.SHARE_IMPORT_SCOPE_LABEL) end
            if p4.impModeLbl then p4.impModeLbl:SetText(ns.L.SHARE_IMPORT_MODE_LABEL) end
            if p4.importBtn then p4.importBtn:SetText(ns.L.SHARE_IMPORT_BTN) end
            if p4.clearBtn then p4.clearBtn:SetText(ns.L.SHARE_CLEAR_BTN) end
        end
        local p5 = UI.frame.panels and UI.frame.panels[5]
        if p5 then
            RefreshSettingsTab(p5)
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
