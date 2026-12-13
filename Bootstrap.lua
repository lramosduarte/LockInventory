local addonName, ns = ...

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterEvent("MERCHANT_SHOW")
eventFrame:RegisterEvent("MERCHANT_CLOSED")
eventFrame:RegisterEvent("MERCHANT_UPDATE")
eventFrame:RegisterEvent("CURRENT_SPELL_CAST_CHANGED")
eventFrame:RegisterEvent("DELETE_ITEM_CONFIRM")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

local function RefreshAllViews()
    if ns.BagOverlays then
        ns.BagOverlays.RefreshAll()
    end
    if ns.MerchantButton then
        ns.MerchantButton.Update()
    end
    if ns.ConfigFrame then
        ns.ConfigFrame.Refresh()
    end
end

ns.RegisterCallback("DB_CHANGED", RefreshAllViews)
ns.RegisterCallback("SETTINGS_CHANGED", RefreshAllViews)
ns.RegisterCallback("LOCALE_CHANGED", function()
    if ns.ConfigFrame and ns.ConfigFrame.RefreshLocale then
        ns.ConfigFrame.RefreshLocale()
    end
    RefreshAllViews()
end)
ns.RegisterCallback("BLOCK_MODE_CHANGED", function()
    if ns.BagOverlays then
        ns.BagOverlays.RefreshAll()
    end
    if ns.MerchantButton then
        ns.MerchantButton.Update()
    end
end)
ns.RegisterCallback("AUTOSELL_FINISHED", RefreshAllViews)

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        ns.Database.Init()
        ns.Guards.InstallHooks()
        ns.BagOverlays.InstallHooks()
        ns.Tooltip.InstallHooks()
        ns.MerchantButton.Init()
        ns.ConfigFrame.RegisterBlizzardSettings()
        ns.Print(ns.L.ADDON_LOADED, ns.version)

    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.EquipmentSets.Refresh()
        RefreshAllViews()

    elseif event == "EQUIPMENT_SETS_CHANGED" then
        ns.EquipmentSets.Refresh()
        RefreshAllViews()

    elseif event == "BAG_UPDATE_DELAYED" then
        ns.EquipmentSets.Refresh()
        RefreshAllViews()

    elseif event == "MERCHANT_SHOW" then
        ns.EquipmentSets.Refresh()
        ns.Guards.OnMerchantShow()
        ns.BagOverlays.RefreshAll()
        ns.MerchantButton.OnMerchantShow()
        ns.AutoSell.OnMerchantShow()

    elseif event == "MERCHANT_CLOSED" then
        ns.Guards.OnMerchantClosed()
        ns.BagOverlays.RefreshAll()
        ns.MerchantButton.OnMerchantClosed()

    elseif event == "MERCHANT_UPDATE" then
        ns.Guards.CheckEmergencyBuyback()
        ns.MerchantButton.Update()

    elseif event == "CURRENT_SPELL_CAST_CHANGED" then
        ns.BagOverlays.RefreshAll()

    elseif event == "DELETE_ITEM_CONFIRM" then
        ns.Guards.CheckAndBlockDelete("DELETE_ITEM")

    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Hide blocker frames before combat lock to guarantee zero UI taint
        ns.BagOverlays.HideAllBlockers()

    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.BagOverlays.RefreshAll()
    end
end)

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

    elseif cmd == "bypass" then
        if ns.Api.IsMerchantOpen() then
            ns.Guards.ToggleVendorBypass()
        else
            ns.Print(ns.L.SLASH_HELP)
        end

    elseif cmd == "sets" then
        ns.EquipmentSets.Refresh()
        ns.Print(ns.L.SETS_REFRESHED, ns.EquipmentSets.totalSetItems)

    elseif cmd == "lock" then
        local itemID = ns.ExtractItemID(rest)
        if not itemID then
            ns.Warn(ns.L.UI_INVALID_ITEM)
            return
        end
        local ok, catKey = ns.Database.LockItem(itemID, nil, rest:find("|H") and rest or nil)
        if ok then
            local meta = ns.Api.GetItemNameAndLink(itemID, rest:find("|H") and rest or nil)
            ns.Print(ns.L.ITEM_LOCKED, meta.link, ns.Database.GetCategoryDisplayName(catKey))
        end

    elseif cmd == "unlock" then
        local itemID = ns.ExtractItemID(rest)
        if itemID and ns.Database.UnlockItem(itemID) then
            local meta = ns.Api.GetItemNameAndLink(itemID)
            ns.Print(ns.L.ITEM_UNLOCKED, meta.link)
        else
            ns.Warn(ns.L.UI_INVALID_ITEM)
        end

    elseif cmd == "autosell" then
        local itemID = ns.ExtractItemID(rest)
        if not itemID then
            ns.Warn(ns.L.UI_INVALID_ITEM)
            return
        end
        local added, errCode, extra = ns.Database.ToggleAutoSellItem(itemID, rest:find("|H") and rest or nil)
        local meta = ns.Api.GetItemNameAndLink(itemID, rest:find("|H") and rest or nil)
        if added == nil and errCode == "IN_SET" then
            ns.Warn(ns.L.ITEM_IN_SET_CANNOT_AUTOSELL, meta.link, tostring(extra))
        elseif added then
            ns.Print(ns.L.ITEM_AUTOSELL_ADDED, meta.link)
        else
            ns.Print(ns.L.ITEM_AUTOSELL_REMOVED, meta.link)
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
