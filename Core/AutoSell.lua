local _, ns = ...

local AutoSell = {}
ns.AutoSell = AutoSell

AutoSell.isSelling = false
AutoSell._sellDelay = 0.08
AutoSell.lastSoldEntries = {}

function AutoSell.ScanSellableItems()
    local queue = {}
    local stats = {
        count = 0,
        greyCount = 0,
        listCount = 0,
        greyCopper = 0,
        listCopper = 0,
        totalCopper = 0,
        hasUncached = false,
    }

    if not ns.db then
        return queue, stats
    end

    local maxBag = ns.Api.GetMaxBagIndex()
    for bag = 0, maxBag do
        local numSlots = ns.Api.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local info = ns.Api.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not info.isLocked then
                local shouldSell, source, unitPrice, sellScope = ns.Protection.ShouldAutoSell(bag, slot, info)
                if shouldSell then
                    local stackCount = info.stackCount or 1
                    local itemMeta = ns.Api.GetItemNameAndLink(info.itemID, info.hyperlink)
                    local resolvedUnitPrice = unitPrice or itemMeta.sellPrice or 0
                    if resolvedUnitPrice == 0 then
                        stats.hasUncached = true
                    end
                    local totalPrice = resolvedUnitPrice * stackCount

                    table.insert(queue, {
                        bag = bag,
                        slot = slot,
                        itemID = info.itemID,
                        link = info.hyperlink or itemMeta.link,
                        name = itemMeta.name,
                        stackCount = stackCount,
                        unitPrice = resolvedUnitPrice,
                        totalPrice = totalPrice,
                        source = source,
                        scope = sellScope,
                    })

                    stats.count = stats.count + 1
                    stats.totalCopper = stats.totalCopper + totalPrice
                    if source == "GREY_JUNK" then
                        stats.greyCount = stats.greyCount + 1
                        stats.greyCopper = stats.greyCopper + totalPrice
                    else
                        stats.listCount = stats.listCount + 1
                        stats.listCopper = stats.listCopper + totalPrice
                    end
                end
            end
        end
    end

    return queue, stats
end

local function LogSoldEntry(entry, totalPrice)
    if not ns.db or ns.db.settings.logSoldItems == false then
        return
    end
    local tag = entry.source == "AUTOSELL_LIST" and ns.L.SELL_BTN_TAG_LIST or ns.L.SELL_BTN_TAG_JUNK
    local label = entry.link or entry.name
    if entry.stackCount and entry.stackCount > 1 then
        ns.Print(ns.L.SELL_LOG_ITEM_STACK, tag, label, entry.stackCount, ns.FormatMoney(totalPrice))
    else
        ns.Print(ns.L.SELL_LOG_ITEM, tag, label, ns.FormatMoney(totalPrice))
    end
end

function AutoSell.SellAll(isAutoTrigger)
    if not ns.Api.IsMerchantOpen() then
        return false, 0, 0
    end
    if ns.Api.IsInCombat() then
        if not isAutoTrigger then
            ns.Warn(ns.L.SELL_CANCELLED_COMBAT)
        end
        return false, 0, 0
    end
    if AutoSell.isSelling then
        if not isAutoTrigger then
            ns.Print(ns.L.SELL_IN_PROGRESS)
        end
        return false, 0, 0
    end

    -- Refresh equipment sets before selling to guarantee up-to-date protection
    if ns.EquipmentSets then
        ns.EquipmentSets.Refresh()
    end

    local queue = AutoSell.ScanSellableItems()
    if #queue == 0 then
        if not isAutoTrigger then
            ns.Print(ns.L.SELL_NONE)
        end
        return true, 0, 0
    end

    AutoSell.isSelling = true
    AutoSell.lastSoldEntries = {}
    local index = 1
    local soldStacks = 0
    local earnedCopper = 0

    local function Finish(interruptedByCombat)
        AutoSell.isSelling = false
        if interruptedByCombat then
            ns.Warn(ns.L.SELL_CANCELLED_COMBAT)
        end
        if soldStacks > 0 then
            ns.Print(ns.L.SELL_DONE, soldStacks, ns.FormatMoney(earnedCopper))
        end
        ns.FireCallback("AUTOSELL_FINISHED", soldStacks, earnedCopper, AutoSell.lastSoldEntries)
        -- Follow-up sync after server clears the final sold slots
        ns.Api.After(0.25, function()
            if ns.MerchantButton and ns.Api.IsMerchantOpen() then
                ns.MerchantButton.Update()
            end
            if ns.BagOverlays then
                ns.BagOverlays.ScheduleRefresh()
            end
        end)
    end

    local function ProcessNext()
        if not ns.Api.IsMerchantOpen() then
            Finish(false)
            return
        end
        if ns.Api.IsInCombat() then
            Finish(true)
            return
        end

        local entry = queue[index]
        if not entry then
            Finish(false)
            return
        end
        index = index + 1

        -- Re-validate slot right before calling UseContainerItem
        local currentInfo = ns.Api.GetContainerItemInfo(entry.bag, entry.slot)
        if currentInfo and currentInfo.itemID == entry.itemID and not currentInfo.isLocked then
            local stillSafe, _, freshUnitPrice = ns.Protection.ShouldAutoSell(entry.bag, entry.slot, currentInfo)
            if stillSafe then
                local stackCount = currentInfo.stackCount or entry.stackCount or 1
                local unitPrice = (freshUnitPrice and freshUnitPrice > 0) and freshUnitPrice or (entry.unitPrice or 0)
                local lineTotal = unitPrice * stackCount
                entry.stackCount = stackCount
                entry.totalPrice = lineTotal

                ns.Api.UseContainerItem(entry.bag, entry.slot)
                soldStacks = soldStacks + 1
                earnedCopper = earnedCopper + lineTotal
                table.insert(AutoSell.lastSoldEntries, entry)
                LogSoldEntry(entry, lineTotal)
            end
        end

        if queue[index] then
            ns.Api.After(AutoSell._sellDelay, ProcessNext)
        else
            Finish(false)
        end
    end

    ProcessNext()
    return true, soldStacks, earnedCopper
end

function AutoSell.OnMerchantShow()
    if not ns.db or not ns.db.settings.autoSellOnOpen then
        return
    end
    -- Short delay so vendor frame and equipment set cache are completely ready
    ns.Api.After(0.15, function()
        if ns.Api.IsMerchantOpen() and ns.db and ns.db.settings.autoSellOnOpen then
            AutoSell.SellAll(true)
        end
    end)
end
