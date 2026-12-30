local addonName, ns = ...

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
eventFrame:RegisterEvent("ITEM_LOCK_CHANGED")
eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
eventFrame:RegisterEvent("MERCHANT_SHOW")
eventFrame:RegisterEvent("MERCHANT_CLOSED")
eventFrame:RegisterEvent("MERCHANT_UPDATE")
eventFrame:RegisterEvent("BANKFRAME_OPENED")
eventFrame:RegisterEvent("BANKFRAME_CLOSED")
eventFrame:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "BANK_TABS_CHANGED")
eventFrame:RegisterEvent("CURRENT_SPELL_CAST_CHANGED")
eventFrame:RegisterEvent("DELETE_ITEM_CONFIRM")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("CHAT_MSG_ADDON")

local function RefreshAllViews()
    if ns.BagOverlays then
        ns.BagOverlays.ScheduleRefresh(true)
    end
    if ns.BagLockButton then
        ns.BagLockButton.Update()
    end
    if ns.MerchantButton and ns.Api.IsMerchantOpen() then
        ns.MerchantButton.ScheduleUpdate(0.05)
    end
    if ns.BankButton and ns.Api.IsBankOpen() then
        ns.BankButton.ScheduleUpdate(0.05)
    end
    if ns.ConfigFrame then
        ns.ConfigFrame.Refresh()
    end
end

ns.RegisterCallback("DB_CHANGED", RefreshAllViews)
ns.RegisterCallback("SETTINGS_CHANGED", RefreshAllViews)
ns.RegisterCallback("LOCALE_CHANGED", function()
    if ns.BagSortButton then
        ns.BagSortButton.Update()
    end
    if ns.ConfigFrame and ns.ConfigFrame.RefreshLocale then
        ns.ConfigFrame.RefreshLocale()
    end
    if ns.DebugLogFrame and ns.DebugLogFrame.Refresh then
        ns.DebugLogFrame.Refresh()
    end
    RefreshAllViews()
end)
ns.RegisterCallback("BLOCK_MODE_CHANGED", function()
    if ns.BagOverlays then
        ns.BagOverlays.ScheduleRefresh()
    end
    if ns.BagLockButton then
        ns.BagLockButton.Update()
    end
    if ns.MerchantButton and ns.Api.IsMerchantOpen() then
        ns.MerchantButton.Update()
    end
end)
ns.RegisterCallback("PINS_FIXED", function()
    if ns.BagLockButton then
        ns.BagLockButton.Update()
    end
end)
ns.RegisterCallback("AUTOSELL_FINISHED", function()
    if ns.BagOverlays then
        ns.BagOverlays.ScheduleRefresh()
    end
    if ns.MerchantButton and ns.Api.IsMerchantOpen() then
        ns.MerchantButton.Update()
    end
    if ns.ConfigFrame then
        ns.ConfigFrame.Refresh()
    end
end)
ns.RegisterCallback("BAGS_SORTED", function()
    -- Most overlays and the pin index are not refreshed while sorting, so everything is brought up to date here
    ns.EquipmentSets.Refresh()
    ns.PositionLock.RebuildIndex()
    RefreshAllViews()
end)
ns.RegisterCallback("SHARE_RECEIVED", function(offer)
    if not offer or not offer.decoded then
        return
    end
    local summary = ns.Share and ns.Share.FormatSummary(offer.decoded) or ""
    ns.Print(ns.L.SHARE_RECEIVED_CHAT, offer.sender, summary)
    ns.PlayLockSound(true)
    if ns.ConfigFrame then
        ns.ConfigFrame.Refresh()
    end
end)

-- Optional public API extensions for WeakAuras / third-party addons
LockInventoryAPI = LockInventoryAPI or {}
function LockInventoryAPI.IsProtected(bag, slot, itemID, itemLink)
    return ns.Protection and ns.Protection.Evaluate(bag, slot, itemID, itemLink) or false
end
function LockInventoryAPI.IsAutoSell(itemID)
    return ns.Database and ns.Database.IsInAutoSellList(itemID) or false
end
function LockInventoryAPI.LockItem(itemID, categoryKey, itemLink, scope, minKeep)
    return ns.Database and ns.Database.LockItem(itemID, categoryKey, itemLink, scope, minKeep) or false
end
function LockInventoryAPI.UnlockItem(itemID, scope)
    return ns.Database and ns.Database.UnlockItem(itemID, scope) or false
end
function LockInventoryAPI.SetMinKeep(itemID, minKeep, listType, scope)
    if not ns.Database then
        return false
    end
    if type(listType) == "string" and listType:upper() == "AUTOSELL" then
        return ns.Database.SetAutoSellItemMinKeep(itemID, minKeep, scope)
    end
    return ns.Database.SetLockedItemMinKeep(itemID, minKeep, scope)
end
function LockInventoryAPI.ExportCategory(catKey, scopeFilter)
    return ns.Share and ns.Share.ExportCategory(catKey, scopeFilter) or nil
end
function LockInventoryAPI.ImportString(str, opts)
    return ns.Share and ns.Share.Import(str, opts) or false
end
function LockInventoryAPI.PinSlot(bag, slot, fromEnd)
    return ns.PositionLock and ns.PositionLock.PinSlot(bag, slot, fromEnd) or false
end
function LockInventoryAPI.UnpinItem(itemID)
    return ns.PositionLock and ns.PositionLock.UnpinItem(itemID) or false
end
function LockInventoryAPI.FixPins(scope)
    return ns.PositionLock and ns.PositionLock.FixPins(scope) or false
end
function LockInventoryAPI.SortBags()
    return ns.BagSort and ns.BagSort.Sort() or false
end
function LockInventoryAPI.SetBankTarget(itemID, targetKey, scope)
    return ns.Database and ns.Database.SetLockedItemBankTarget(itemID, targetKey, scope) or false
end
function LockInventoryAPI.MoveToBank(targetFilter)
    return ns.BankMove and ns.BankMove.MoveTo(targetFilter) or false
end
function LockInventoryAPI.MoveFromBank(targetFilter)
    return ns.BankMove and ns.BankMove.MoveFrom(targetFilter) or false
end

-- Blizzard Addon Compartment entry point (minimap drawer)
function LockInventory_OnAddonCompartmentClick()
    if ns.ConfigFrame then
        ns.ConfigFrame.Toggle()
    end
end

eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "ADDON_LOADED" and arg1 == addonName then
        ns.Database.Init()
        ns.Share.Init()
        if ns.PositionLock then
            ns.PositionLock.RebuildIndex()
        end
        ns.Guards.InstallHooks()
        ns.BagOverlays.InstallHooks()
        ns.Tooltip.InstallHooks()
        ns.BagLockButton.Init()
        if ns.BagSortButton then
            ns.BagSortButton.Init()
        end
        ns.MerchantButton.Init()
        if ns.BankButton then
            ns.BankButton.Init()
        end
        ns.ConfigFrame.RegisterBlizzardSettings()
        ns.Print(ns.L.ADDON_LOADED, ns.version)

    elseif event == "PLAYER_ENTERING_WORLD" then
        if ns.BagOverlays and ns.BagOverlays.RegisterThirdPartyBagHooks then
            ns.BagOverlays.RegisterThirdPartyBagHooks()
        end
        if ns.BagLockButton then
            ns.BagLockButton.Init()
        end
        if ns.BagSortButton then
            ns.BagSortButton.Init()
        end
        if ns.BankButton then
            ns.BankButton.Init()
        end
        if ns.PositionLock then
            ns.PositionLock.RebuildIndex()
            ns.PositionLock.InitWorn()
        end
        ns.EquipmentSets.Refresh()
        RefreshAllViews()

    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if ns.PositionLock then
            ns.PositionLock.OnEquipmentChanged()
        end

    elseif event == "EQUIPMENT_SETS_CHANGED" then
        ns.EquipmentSets.Refresh()
        RefreshAllViews()

    elseif event == "BAG_UPDATE_DELAYED" then
        if (ns.AutoSell and ns.AutoSell.isSelling)
            or (ns.BankMove and ns.BankMove.isMoving)
            or (ns.PositionLock and ns.PositionLock.isFixing) then
            return
        end
        if ns.BagSort and ns.BagSort.isSorting then
            -- Defer EquipmentSets refresh until Replan/Finish instead of rebuilding on every move
            ns.EquipmentSets.MarkDirty()
            -- Skipped by RefreshAll unless the overlays are blocking clicks (vendor open or destructive spell)
            ns.BagOverlays.ScheduleRefresh()
            if ns.BagSort.OnBagUpdate then
                ns.BagSort.OnBagUpdate()
            end
            return
        end
        -- Performance optimization: avoid scanning equipment sets & bag UI while in combat or when all containers are closed
        local anyVisible = (ns.BagOverlays and ns.BagOverlays.IsAnyContainerVisible())
            or ns.Api.IsMerchantOpen()
            or ns.Api.IsBankOpen()
            or (ns.ConfigFrame and ns.ConfigFrame.frame and ns.ConfigFrame.frame:IsShown())
        if ns.Api.IsInCombat() or not anyVisible then
            ns.EquipmentSets.MarkDirty()
            if ns.BagOverlays then
                ns.BagOverlays._dirty = true
            end
            return
        end
        ns.EquipmentSets.Refresh()
        if ns.PositionLock then
            ns.PositionLock.RebuildIndex()
        end
        RefreshAllViews()

    elseif event == "BANKFRAME_OPENED" then
        ns.EquipmentSets.RefreshIfDirty()
        if ns.BankMove then
            ns.BankMove.OnBankOpened()
        end
        if ns.BankButton then
            ns.BankButton.OnBankOpened()
        end
        if ns.BagOverlays then
            ns.BagOverlays.ScheduleRefresh()
        end

    elseif event == "BANKFRAME_CLOSED" then
        if ns.BankMove then
            ns.BankMove.OnBankClosed()
        end
        if ns.BankButton then
            ns.BankButton.OnBankClosed()
        end
        if ns.BagOverlays then
            ns.BagOverlays.ScheduleRefresh()
        end

    elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "BANK_TABS_CHANGED" then
        if (ns.BankMove and ns.BankMove.isMoving) or (ns.PositionLock and ns.PositionLock.isFixing) or (ns.BagSort and ns.BagSort.isSorting) then
            return
        end
        if ns.BankButton and ns.Api.IsBankOpen() then
            ns.BankButton.ScheduleUpdate(0.05)
        end
        if ns.BagOverlays and ns.Api.IsBankOpen() then
            ns.BagOverlays.ScheduleRefresh()
        end

    elseif event == "ITEM_LOCK_CHANGED" then
        if ns.BagSort and ns.BagSort.isSorting and ns.BagSort.OnItemLockChanged then
            ns.BagSort.OnItemLockChanged(arg1, arg2)
        end
        if ns.BankMove and ns.BankMove.isMoving then
            ns.BankMove.OnItemLockChanged()
        end
        if ns.Api.IsMerchantOpen() and not (ns.AutoSell and ns.AutoSell.isSelling) then
            ns.MerchantButton.ScheduleUpdate(0.05)
        end

    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if ns.Api.IsMerchantOpen() and not (ns.AutoSell and ns.AutoSell.isSelling) then
            ns.MerchantButton.ScheduleUpdate(0.1)
        end
        if ns.ConfigFrame and ns.ConfigFrame.frame and ns.ConfigFrame.frame:IsShown() then
            ns.ConfigFrame.Refresh()
        end

    elseif event == "MERCHANT_SHOW" then
        ns.EquipmentSets.Refresh()
        ns.Guards.OnMerchantShow()
        ns.BagOverlays.ScheduleRefresh()
        ns.MerchantButton.OnMerchantShow()
        ns.AutoSell.OnMerchantShow()

    elseif event == "MERCHANT_CLOSED" then
        ns.Guards.OnMerchantClosed()
        ns.BagOverlays.ScheduleRefresh()
        ns.MerchantButton.OnMerchantClosed()

    elseif event == "MERCHANT_UPDATE" then
        ns.Guards.CheckEmergencyBuyback()
        if not (ns.AutoSell and ns.AutoSell.isSelling) then
            ns.MerchantButton.ScheduleUpdate(0.05)
        end

    elseif event == "CURRENT_SPELL_CAST_CHANGED" then
        ns.BagOverlays.ScheduleRefresh()

    elseif event == "DELETE_ITEM_CONFIRM" then
        ns.Guards.CheckAndBlockDelete("DELETE_ITEM")

    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Hide blocker frames before combat lock to guarantee zero UI taint
        ns.BagOverlays.HideAllBlockers()

    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.EquipmentSets and ns.EquipmentSets.RefreshIfDirty then
            ns.EquipmentSets.RefreshIfDirty()
        end
        if ns.PositionLock then
            ns.PositionLock.OnCombatEnded()
        end
        ns.BagOverlays.ScheduleRefresh()

    elseif event == "CHAT_MSG_ADDON" then
        if ns.Share then
            ns.Share.OnAddonMessage(arg1, arg2, arg3, arg4)
        end
    end
end)

local function ParseOptionalScope(rest)
    if type(rest) ~= "string" then
        return nil, ""
    end
    local first, remainder = rest:match("^(%S+)%s+(.*)$")
    if first then
        local low = first:lower()
        if low == "char" or low == "character" or low == "personagem" then
            return "CHARACTER", remainder
        elseif low == "acc" or low == "account" or low == "conta" then
            return "ACCOUNT", remainder
        end
    end
    return nil, rest
end

local function ParseItemAndOptionalMinKeep(text)
    if type(text) ~= "string" then
        return nil, nil, nil
    end
    local trimmed = text:match("^%s*(.-)%s*$")
    if trimmed == "" then
        return nil, nil, nil
    end
    -- Case 1: WoW item link followed by optional trailing number: "|c...|Hitem:...|h[Name]|h|r 20"
    local linkPart, trailingNum = trimmed:match("^(.-|r)%s+(%d+)$")
    if linkPart and linkPart:find("|H") then
        return ns.ExtractItemID(linkPart), linkPart, tonumber(trailingNum)
    end
    if trimmed:find("|H") then
        return ns.ExtractItemID(trimmed), trimmed, nil
    end
    -- Case 2: Numeric ItemID followed by optional minKeep: "4001 20"
    local idStr, keepStr = trimmed:match("^(%d+)%s+(%d+)$")
    if idStr then
        return tonumber(idStr), nil, tonumber(keepStr)
    end
    return ns.ExtractItemID(trimmed), nil, nil
end

-- Slash commands: /li, /lockinv, /lockinventory
SLASH_LOCKINVENTORY1 = "/li"
SLASH_LOCKINVENTORY2 = "/lockinv"
SLASH_LOCKINVENTORY3 = "/lockinventory"

SlashCmdList["LOCKINVENTORY"] = function(msg)
    local input = (msg or ""):match("^%s*(.-)%s*$")
    if input == "" then
        ns.ConfigFrame.Toggle()
        return
    end

    local cmd, rest = input:match("^(%S+)%s*(.*)$")
    cmd = (cmd or ""):lower()

    if cmd == "sell" then
        ns.AutoSell.SellAll(false)

    elseif cmd == "sort" then
        local where = ((rest or ""):match("^%s*(%S+)") or ""):lower()
        ns.BagSort.Sort((where == "bank" or where == "banco") and "BANK" or "BAG")

    elseif cmd == "bankdebug" then
        if ns.BankMove and ns.BankMove.DumpDebug then
            ns.BankMove.DumpDebug()
        end

    elseif cmd == "log" or cmd == "logs" or cmd == "debuglog" then
        local sub = (rest or ""):match("^%s*(%S+)")
        if sub and sub:lower() == "clear" then
            ns.ClearDebugLog()
            ns.Print(ns.L.DEBUG_LOG_CLEARED)
            if ns.DebugLogFrame and ns.DebugLogFrame.Refresh then
                ns.DebugLogFrame.Refresh()
            end
        elseif ns.DebugLogFrame and ns.DebugLogFrame.Show then
            ns.DebugLogFrame.Show()
        end

    elseif cmd == "moveto" or cmd == "tobank" then
        local a1, a2 = (rest or ""):match("^%s*(%S+)%s*(%S*)")
        local modeOverride, targetArg = nil, a1
        if a1 then
            local low = a1:lower()
            if low == "match" or low == "iguais" or low == "common" then
                modeOverride = "MATCH"
                targetArg = (a2 ~= "" and a2) or nil
            elseif low == "allitems" or low == "todos" then
                modeOverride = "ALL_ITEMS"
                targetArg = (a2 ~= "" and a2) or nil
            elseif low == "rules" or low == "regras" then
                modeOverride = "RULES"
                targetArg = (a2 ~= "" and a2) or nil
            end
        end
        local target = targetArg and (targetArg:lower() == "all" and "ALL" or ns.Database.NormalizeBankTarget(targetArg)) or nil
        ns.BankMove.MoveTo(target, modeOverride)

    elseif cmd == "movefrom" or cmd == "frombank" then
        local a1, a2 = (rest or ""):match("^%s*(%S+)%s*(%S*)")
        local modeOverride, targetArg = nil, a1
        if a1 then
            local low = a1:lower()
            if low == "match" or low == "iguais" or low == "common" then
                modeOverride = "MATCH"
                targetArg = (a2 ~= "" and a2) or nil
            elseif low == "allitems" or low == "todos" then
                modeOverride = "ALL_ITEMS"
                targetArg = (a2 ~= "" and a2) or nil
            elseif low == "rules" or low == "regras" then
                modeOverride = "RULES"
                targetArg = (a2 ~= "" and a2) or nil
            end
        end
        local target = targetArg and (targetArg:lower() == "all" and "ALL" or ns.Database.NormalizeBankTarget(targetArg)) or nil
        ns.BankMove.MoveFrom(target, modeOverride)

    elseif cmd == "fixpins" or cmd == "pins" then
        local scopeArg = (rest or ""):match("^%s*(%S+)")
        local scope = "ALL"
        if scopeArg then
            local low = scopeArg:lower()
            if low == "bag" or low == "bags" or low == "bolsa" or low == "bolsas" then
                scope = "BAG"
            elseif low == "bank" or low == "banco" then
                scope = "BANK"
            end
        end
        ns.PositionLock.FixPins(scope)

    elseif cmd == "pin" then
        local itemText = (rest or ""):match("^%s*(.-)%s*$")
        local fromEnd = false
        local clean = itemText:gsub("%s+end$", function()
            fromEnd = true
            return ""
        end)
        local itemID = ns.ExtractItemID(clean)
        if not itemID then
            ns.Warn(ns.L.UI_INVALID_ITEM)
            return
        end
        local existing = ns.Database.GetPinnedSlot(itemID)
        local meta = ns.Api.GetItemNameAndLink(itemID)
        if existing then
            ns.PositionLock.UnpinItem(itemID)
            ns.Print(ns.L.PIN_CLEARED_CHAT, meta.link)
        else
            local ok, res = ns.PositionLock.PinItemFromCurrentLocation(itemID, fromEnd)
            if ok then
                ns.Print(ns.L.PIN_SET_CHAT, meta.link, ns.PositionLock.FormatPinLong(res))
            else
                ns.Warn(ns.L.PIN_NOT_IN_BAGS, meta.link)
            end
        end

    elseif cmd == "bank" then
        local itemArg, targetArg = (rest or ""):match("^(%S+)%s*(.*)$")
        local itemID = ns.ExtractItemID(itemArg)
        if not itemID then
            ns.Warn(ns.L.UI_INVALID_ITEM)
            return
        end
        if not ns.Database.GetLockedItem(itemID) then
            ns.Database.LockItem(itemID)
        end
        local ok, norm = ns.Database.SetLockedItemBankTarget(itemID, targetArg)
        if ok then
            local meta = ns.Api.GetItemNameAndLink(itemID)
            ns.Print("%s -> %s", meta.link, ns.Database.GetBankTargetDisplayName(norm))
        end

    elseif cmd == "bypass" then
        local arg = (rest or ""):match("^%s*(%S+)")
        if not arg or arg == "" then
            ns.Guards.ToggleProtectionBypass()
        else
            local low = arg:lower()
            if low == "all" or low == "geral" or low == "tudo" or low == "on" then
                ns.Guards.SelectBypassMode("ALL")
            elseif low == "quest" or low == "quests" or low == "missao" or low == "missoes" then
                ns.Guards.SelectBypassMode("QUEST")
            elseif low == "protected" or low == "prot" or low == "protegidos" or low == "protegido" then
                ns.Guards.SelectBypassMode("PROTECTED")
            elseif low == "off" or low == "none" or low == "lock" or low == "bloquear" then
                ns.Guards.SelectBypassMode("NONE")
            else
                ns.Guards.ToggleProtectionBypass()
            end
        end

    elseif cmd == "sets" then
        ns.EquipmentSets.Refresh()
        ns.Print(ns.L.SETS_REFRESHED, ns.EquipmentSets.totalSetItems)

    elseif cmd == "share" or cmd == "export" or cmd == "import" then
        if rest == "" or cmd == "import" then
            ns.ConfigFrame.OpenTab(4)
            return
        end
        local groupArg, destArg = rest:match("^(%S+)%s*(.*)$")
        if not groupArg or destArg == "" then
            ns.ConfigFrame.OpenTab(4)
            return
        end
        local encoded
        local lowGroup = groupArg:lower()
        if lowGroup == "all" then
            encoded = ns.Share.ExportAll("ALL")
        elseif lowGroup == "autosell" then
            encoded = ns.Share.ExportAutoSell("ALL")
        elseif lowGroup == "protected" then
            encoded = ns.Share.ExportCategory("ALL", "ALL")
        else
            local foundKey = groupArg
            for _, cat in ipairs(ns.Database.GetOrderedCategories()) do
                if cat.key:lower() == lowGroup or cat.name:lower() == lowGroup then
                    foundKey = cat.key
                    break
                end
            end
            encoded = ns.Share.ExportCategory(foundKey, "ALL")
        end
        if not encoded then
            ns.Warn(ns.L.SHARE_EXPORT_EMPTY)
            return
        end
        local lowDest = destArg:lower()
        local channel, target = "WHISPER", destArg
        if lowDest == "party" or lowDest == "raid" or lowDest == "guild" then
            channel = lowDest:upper()
            target = nil
        end
        local ok, res, decoded = ns.Share.SendInGame(encoded, channel, target)
        if ok then
            ns.Print(ns.L.SHARE_SENT_OK, ns.Share.FormatSummary(decoded), target or channel, res)
        else
            ns.Warn(ns.L.SHARE_SEND_FAILED, tostring(res))
        end

    elseif cmd == "lock" then
        local scope, itemText = ParseOptionalScope(rest)
        local itemID, link, minKeep = ParseItemAndOptionalMinKeep(itemText)
        if not itemID then
            ns.Warn(ns.L.UI_INVALID_ITEM)
            return
        end
        local ok, catKey, _, usedScope = ns.Database.LockItem(itemID, nil, link, scope, minKeep)
        if ok then
            local meta = ns.Api.GetItemNameAndLink(itemID, link)
            ns.Print(ns.L.ITEM_LOCKED_SCOPE, meta.link, ns.Database.GetCategoryDisplayName(catKey), ns.Database.GetScopeDisplayName(usedScope))
            if minKeep ~= nil then
                local norm = ns.Database.NormalizeMinKeep(minKeep)
                if norm > 0 then
                    ns.Print(ns.L.ITEM_MIN_KEEP_UPDATED, meta.link, norm)
                else
                    ns.Print(ns.L.ITEM_MIN_KEEP_CLEARED_LOCKED, meta.link)
                end
            end
        end

    elseif cmd == "unlock" then
        local scope, itemText = ParseOptionalScope(rest)
        local itemID = ns.ExtractItemID(itemText)
        if itemID and ns.Database.UnlockItem(itemID, scope) then
            local meta = ns.Api.GetItemNameAndLink(itemID)
            ns.Print(ns.L.ITEM_UNLOCKED, meta.link)
        else
            ns.Warn(ns.L.UI_INVALID_ITEM)
        end

    elseif cmd == "autosell" then
        local scope, itemText = ParseOptionalScope(rest)
        local itemID, link, minKeep = ParseItemAndOptionalMinKeep(itemText)
        if not itemID then
            ns.Warn(ns.L.UI_INVALID_ITEM)
            return
        end
        local meta = ns.Api.GetItemNameAndLink(itemID, link)
        if minKeep ~= nil then
            local ok, errCode, extra, usedScope = ns.Database.AddAutoSellItem(itemID, link, scope, minKeep)
            if not ok and errCode == "IN_SET" then
                ns.Warn(ns.L.ITEM_IN_SET_CANNOT_AUTOSELL, meta.link, tostring(extra))
            elseif ok then
                ns.Print(ns.L.ITEM_AUTOSELL_ADDED_SCOPE, meta.link, ns.Database.GetScopeDisplayName(usedScope))
                local norm = ns.Database.NormalizeMinKeep(minKeep)
                if norm > 0 then
                    ns.Print(ns.L.ITEM_MIN_KEEP_UPDATED, meta.link, norm)
                else
                    ns.Print(ns.L.ITEM_MIN_KEEP_CLEARED_AUTOSELL, meta.link)
                end
            end
        else
            local added, errCode, extra, usedScope = ns.Database.ToggleAutoSellItem(itemID, link, scope)
            if added == nil and errCode == "IN_SET" then
                ns.Warn(ns.L.ITEM_IN_SET_CANNOT_AUTOSELL, meta.link, tostring(extra))
            elseif added then
                ns.Print(ns.L.ITEM_AUTOSELL_ADDED_SCOPE, meta.link, ns.Database.GetScopeDisplayName(usedScope))
            else
                ns.Print(ns.L.ITEM_AUTOSELL_REMOVED, meta.link)
            end
        end

    elseif cmd == "cat" then
        local sub, catName = rest:match("^(%S+)%s*(.*)$")
        if sub == "add" then
            local ok, res = ns.Database.CreateCategory(catName)
            if ok then
                ns.Print(ns.L.UI_CAT_CREATED, catName)
            elseif res == "EXISTS" then
                ns.Warn(ns.L.UI_CAT_EXISTS, catName)
            else
                ns.Warn(ns.L.UI_CAT_EMPTY_NAME)
            end
        else
            ns.Print(ns.L.SLASH_HELP)
        end

    else
        ns.Print(ns.L.SLASH_HELP)
    end
end
