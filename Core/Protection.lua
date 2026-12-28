local _, ns = ...

local Protection = {}
ns.Protection = Protection

local function SlotKey(bag, slot)
    return (bag + 10) * 1000 + slot
end

local NONE_POLICY = { mode = "NONE", minKeep = 0 }

-- Count total units of itemID across all player bags
function Protection.GetItemTotalBagCount(itemID)
    if not itemID then
        return 0
    end
    local total = 0
    local maxBag = ns.Api.GetMaxBagIndex()
    for bag = 0, maxBag do
        local numSlots = ns.Api.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local info = ns.Api.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID then
                total = total + (info.stackCount or 1)
            end
        end
    end
    return total
end

-- Build a deterministic per-slot keep/excess allocation for itemID given minKeep.
-- Prioritizes keeping larger/full stacks (and earlier bag/slot positions) in reserve,
-- leaving smaller/partial stacks and later slots as excess to sell/deposit first.
-- Accepts an optional planCache (table shared across a full scan/refresh) to avoid O(N^2) rescans.
function Protection.GetItemBagPlan(itemID, minKeep, planCache)
    minKeep = ns.Database and ns.Database.NormalizeMinKeep(minKeep) or math.max(0, math.floor(tonumber(minKeep) or 0))
    local cacheKey = itemID * 100000 + minKeep
    if planCache and planCache[cacheKey] then
        return planCache[cacheKey]
    end

    local slots = {}
    local totalCount = 0
    local maxBag = ns.Api.GetMaxBagIndex()
    for bag = 0, maxBag do
        local numSlots = ns.Api.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local info = ns.Api.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID then
                local stackCount = info.stackCount or 1
                totalCount = totalCount + stackCount
                table.insert(slots, {
                    bag = bag,
                    slot = slot,
                    stackCount = stackCount,
                })
            end
        end
    end

    table.sort(slots, function(a, b)
        if a.stackCount ~= b.stackCount then
            return a.stackCount > b.stackCount
        end
        if a.bag ~= b.bag then
            return a.bag < b.bag
        end
        return a.slot < b.slot
    end)

    local bySlot = {}
    local remainingToKeep = minKeep
    for _, s in ipairs(slots) do
        local keepAmt, excessAmt
        if remainingToKeep <= 0 then
            keepAmt = 0
            excessAmt = s.stackCount
        elseif remainingToKeep >= s.stackCount then
            keepAmt = s.stackCount
            excessAmt = 0
            remainingToKeep = remainingToKeep - s.stackCount
        else
            keepAmt = remainingToKeep
            excessAmt = s.stackCount - remainingToKeep
            remainingToKeep = 0
        end

        bySlot[SlotKey(s.bag, s.slot)] = {
            bag = s.bag,
            slot = s.slot,
            stackCount = s.stackCount,
            keepAmount = keepAmt,
            excessAmount = excessAmt,
        }
    end

    local plan = {
        itemID = itemID,
        minKeep = minKeep,
        totalCount = totalCount,
        keepCount = math.min(totalCount, minKeep),
        excessCount = math.max(0, totalCount - minKeep),
        bySlot = bySlot,
    }
    if planCache then
        planCache[cacheKey] = plan
    end
    return plan
end

local function EvaluateLockEntry(db, settings, lockEntry, scope)
    if not lockEntry then
        return false, nil, nil, nil, nil, 0
    end
    local catKey = lockEntry.category or "misc"
    local cat = db.categories[catKey]
    local minKeep = ns.Database.NormalizeMinKeep(lockEntry.minKeep)

    if lockEntry.isDefault and catKey == "essentials" and scope == "ACCOUNT" then
        if settings.protectDefaultList and (not cat or cat.enabled) then
            local reason = minKeep > 0
                and string.format(ns.L.REASON_DEFAULT_LIST_MIN, minKeep)
                or ns.L.REASON_DEFAULT_LIST
            return true, "DEFAULT_LIST", reason, catKey, "ACCOUNT", minKeep
        end
        return false, nil, nil, nil, nil, 0
    end

    if not cat or cat.enabled then
        local catName = ns.Database.GetCategoryDisplayName(catKey)
        local scopeLabel = ns.Database.GetScopeDisplayName(scope)
        local reason
        if minKeep > 0 then
            reason = string.format(ns.L.REASON_MANUAL_LOCK_SCOPE_MIN, catName, scopeLabel, minKeep)
        else
            reason = string.format(ns.L.REASON_MANUAL_LOCK_SCOPE, catName, scopeLabel)
        end
        return true, "MANUAL_LOCK", reason, catKey, scope, minKeep
    end
    return false, nil, nil, nil, nil, 0
end

-- Resolve effective protection policy for an item (independent of current bag quantity):
-- Returns table:
--   mode: "FULL" | "MIN_KEEP" | "NONE"
--   minKeep: number (> 0 when mode == "MIN_KEEP")
--   reasonCode, reasonText, categoryKey, scope
--   isAutoSellReserve: boolean (true when protection originates solely from Auto-Sell minKeep)
function Protection.GetItemPolicy(bag, slot, itemID, itemLink)
    local db = ns.db
    if not db then
        return NONE_POLICY
    end
    local settings = db.settings

    if not itemID then
        if bag ~= nil and slot ~= nil then
            itemID = ns.Api.GetContainerItemID(bag, slot)
        elseif itemLink then
            itemID = ns.ExtractItemID(itemLink)
        end
    end
    if not itemID then
        return NONE_POLICY
    end

    -- 1. Equipment Sets (highest priority, always full slot protection)
    if settings.protectEquipmentSets and ns.EquipmentSets then
        local inSet, setNames
        if bag ~= nil and slot ~= nil then
            inSet, setNames = ns.EquipmentSets.IsBagSlotInSet(bag, slot, itemID)
        else
            inSet, setNames = ns.EquipmentSets.IsItemIDInSet(itemID)
        end
        if inSet and setNames then
            local joined = table.concat(setNames, ", ")
            return {
                mode = "FULL",
                minKeep = 0,
                reasonCode = "EQUIPMENT_SET",
                reasonText = string.format(ns.L.REASON_EQUIPMENT_SET, joined),
                categoryKey = "equipment",
                scope = "CHARACTER",
            }
        end
    end

    -- 2. Locked Items List: check Character scope first, then Account scope
    local lockPolicy = nil
    local charEntry = ns.charDb and ns.charDb.lockedItems and ns.charDb.lockedItems[itemID]
    if charEntry then
        local ok, rCode, rText, catKey, sc, minKeep = EvaluateLockEntry(db, settings, charEntry, "CHARACTER")
        if ok then
            if minKeep <= 0 then
                return {
                    mode = "FULL",
                    minKeep = 0,
                    reasonCode = rCode,
                    reasonText = rText,
                    categoryKey = catKey,
                    scope = sc,
                }
            end
            lockPolicy = {
                mode = "MIN_KEEP",
                minKeep = minKeep,
                reasonCode = rCode,
                reasonText = rText,
                categoryKey = catKey,
                scope = sc,
            }
        end
    end

    if not lockPolicy then
        local accEntry = db.lockedItems[itemID]
        if accEntry then
            local ok, rCode, rText, catKey, sc, minKeep = EvaluateLockEntry(db, settings, accEntry, "ACCOUNT")
            if ok then
                if minKeep <= 0 then
                    return {
                        mode = "FULL",
                        minKeep = 0,
                        reasonCode = rCode,
                        reasonText = rText,
                        categoryKey = catKey,
                        scope = sc,
                    }
                end
                lockPolicy = {
                    mode = "MIN_KEEP",
                    minKeep = minKeep,
                    reasonCode = rCode,
                    reasonText = rText,
                    categoryKey = catKey,
                    scope = sc,
                }
            end
        end
    end

    -- 3. Quest Items (automatic full protection)
    if settings.protectQuestItems then
        local isQuest = false
        if bag ~= nil and slot ~= nil and ns.Api.IsContainerQuestItem(bag, slot) then
            isQuest = true
        else
            local _, _, _, _, _, classID = ns.Api.GetItemInfoInstant(itemID)
            if classID == 12 then -- Enum.ItemClass.Questitem
                isQuest = true
            end
        end
        if isQuest then
            return {
                mode = "FULL",
                minKeep = 0,
                reasonCode = "QUEST_ITEM",
                reasonText = ns.L.REASON_QUEST_ITEM,
                categoryKey = "quest",
                scope = nil,
            }
        end
    end

    -- 4. Auto-Sell minimum keep reserve (protects minimum copies from accidental manual/auto sale)
    local autoEntry, autoScope = ns.Database.GetAutoSellEntry(itemID)
    local autoMinKeep = autoEntry and ns.Database.NormalizeMinKeep(autoEntry.minKeep) or 0
    if autoMinKeep > 0 then
        if lockPolicy then
            if autoMinKeep > lockPolicy.minKeep then
                lockPolicy.minKeep = autoMinKeep
                local catName = ns.Database.GetCategoryDisplayName(lockPolicy.categoryKey)
                local scopeLabel = ns.Database.GetScopeDisplayName(lockPolicy.scope)
                lockPolicy.reasonText = string.format(ns.L.REASON_MANUAL_LOCK_SCOPE_MIN, catName, scopeLabel, autoMinKeep)
            end
            return lockPolicy
        end
        local scopeLabel = ns.Database.GetScopeDisplayName(autoScope or "ACCOUNT")
        return {
            mode = "MIN_KEEP",
            minKeep = autoMinKeep,
            reasonCode = "AUTOSELL_MIN_KEEP",
            reasonText = string.format(ns.L.REASON_AUTOSELL_MIN_KEEP, scopeLabel, autoMinKeep),
            categoryKey = nil,
            scope = autoScope,
            isAutoSellReserve = true,
        }
    end

    if lockPolicy then
        return lockPolicy
    end

    return NONE_POLICY
end

-- Unified evaluation:
-- Returns:
--   isProtected (boolean)
--   reasonCode  ("EQUIPMENT_SET" | "MANUAL_LOCK" | "DEFAULT_LIST" | "QUEST_ITEM" | "AUTOSELL_MIN_KEEP" | nil)
--   reasonText  (localized human string)
--   categoryKey (string | nil)
--   scope       ("CHARACTER" | "ACCOUNT" | nil)
function Protection.Evaluate(bag, slot, itemID, itemLink, planCache)
    if not ns.db then
        return false, nil, nil, nil, nil
    end

    if not itemID then
        if bag ~= nil and slot ~= nil then
            itemID = ns.Api.GetContainerItemID(bag, slot)
        elseif itemLink then
            itemID = ns.ExtractItemID(itemLink)
        end
    end
    if not itemID then
        return false, nil, nil, nil, nil
    end

    local policy = Protection.GetItemPolicy(bag, slot, itemID, itemLink)
    if policy.mode == "FULL" then
        return true, policy.reasonCode, policy.reasonText, policy.categoryKey, policy.scope
    end

    if policy.mode == "MIN_KEEP" and policy.minKeep > 0 then
        if bag ~= nil and slot ~= nil then
            local plan = Protection.GetItemBagPlan(itemID, policy.minKeep, planCache)
            local slotPlan = plan.bySlot[SlotKey(bag, slot)]
            if slotPlan and slotPlan.keepAmount > 0 then
                return true, policy.reasonCode, policy.reasonText, policy.categoryKey, policy.scope
            end
            return false, nil, nil, nil, nil
        else
            local total = Protection.GetItemTotalBagCount(itemID)
            if total <= policy.minKeep then
                return true, policy.reasonCode, policy.reasonText, policy.categoryKey, policy.scope
            end
            return false, nil, nil, nil, nil
        end
    end

    return false, nil, nil, nil, nil
end

-- Emergency buyback evaluation when an item has already left the player's bags
function Protection.EvaluateForBuyback(itemID, itemLink)
    if not ns.db or not itemID then
        return false, nil, nil
    end
    local policy = Protection.GetItemPolicy(nil, nil, itemID, itemLink)
    if policy.mode == "FULL" then
        return true, policy.reasonCode, policy.reasonText
    end
    if policy.mode == "MIN_KEEP" and policy.minKeep > 0 then
        local remaining = Protection.GetItemTotalBagCount(itemID)
        if remaining < policy.minKeep then
            return true, policy.reasonCode, policy.reasonText
        end
    end
    return false, nil, nil
end

function Protection.IsProtected(bag, slot, itemID, itemLink, planCache)
    local isProt = Protection.Evaluate(bag, slot, itemID, itemLink, planCache)
    return isProt
end

-- Compute how many units of a specific bag slot should be auto-sold.
-- Returns:
--   sellCount  (number, 0 if not sellable)
--   source     ("AUTOSELL_LIST" | "GREY_JUNK" | nil)
--   unitPrice  (number)
--   sellScope  ("CHARACTER" | "ACCOUNT" | nil)
--   isPartial  (boolean, true when only part of the stack should be split & sold)
--   minKeep    (number, effective minimum kept in bags)
function Protection.GetAutoSellAmount(bag, slot, info, planCache)
    local db = ns.db
    if not db then
        return 0, nil
    end

    info = info or (bag ~= nil and slot ~= nil and ns.Api.GetContainerItemInfo(bag, slot))
    if not info or not info.itemID then
        return 0, nil
    end

    if info.hasNoValue then
        return 0, nil
    end

    local itemName, _, quality, _, _, _, _, _, _, _, sellPrice = ns.Api.GetItemInfo(info.hyperlink or info.itemID)
    if itemName == nil then
        ns.Api.RequestLoadItemDataByID(info.itemID)
    end
    if sellPrice ~= nil and sellPrice <= 0 then
        return 0, nil
    end

    -- Absolute safety: NEVER auto-sell fully protected items
    local policy = Protection.GetItemPolicy(bag, slot, info.itemID, info.hyperlink)
    if policy.mode == "FULL" then
        return 0, nil
    end

    -- Determine whether item qualifies for Auto-Sell (explicit list or grey junk)
    local source, sellScope
    local inAutoSell, foundScope = ns.Database.IsInAutoSellList(info.itemID)
    if inAutoSell then
        source = "AUTOSELL_LIST"
        sellScope = foundScope
    else
        local itemQuality = info.quality ~= nil and info.quality or quality
        if db.settings.sellGreyItems and itemQuality == 0 then
            if bag ~= nil and ns.Api.IsBagJunkSellExcluded and ns.Api.IsBagJunkSellExcluded(bag) then
                return 0, nil
            end
            source = "GREY_JUNK"
            sellScope = nil
        else
            return 0, nil
        end
    end

    local stackCount = info.stackCount or 1
    if policy.mode == "MIN_KEEP" and policy.minKeep > 0 then
        if bag == nil or slot == nil then
            return 0, nil
        end
        local plan = Protection.GetItemBagPlan(info.itemID, policy.minKeep, planCache)
        local slotPlan = plan.bySlot[SlotKey(bag, slot)]
        if not slotPlan or slotPlan.excessAmount <= 0 then
            return 0, nil
        end
        local sellCount = slotPlan.excessAmount
        return sellCount, source, sellPrice or 0, sellScope, (sellCount < stackCount), policy.minKeep
    end

    return stackCount, source, sellPrice or 0, sellScope, false, 0
end

-- Check if a specific item should be auto-sold (Protection ALWAYS wins over Auto-Sell)
function Protection.ShouldAutoSell(bag, slot, info, planCache)
    local sellCount, source, unitPrice, sellScope, isPartial, minKeep = Protection.GetAutoSellAmount(bag, slot, info, planCache)
    if sellCount > 0 then
        return true, source, unitPrice, sellScope, sellCount, isPartial, minKeep
    end
    return false, nil
end
