local _, ns = ...

local BankMove = {}
ns.BankMove = BankMove

BankMove._bankOpen = false
BankMove.isMoving = false
BankMove._moveDelay = 0.08
BankMove.lastMovedEntries = {}

local function SlotKey(bag, slot)
    return (bag + 10) * 1000 + slot
end

function BankMove.OnBankOpened()
    BankMove._bankOpen = true
    if ns.PositionLock then
        ns.PositionLock.RebuildIndex()
    end
end

function BankMove.OnBankClosed()
    BankMove._bankOpen = false
    if ns.PositionLock then
        ns.PositionLock.RebuildIndex()
    end
end

function BankMove.IsBankOpen()
    return ns.Api.IsBankOpen()
end

function BankMove.GetSelectedTarget()
    local val = ns.db and ns.db.settings and ns.db.settings.bankSelectedTarget
    if val == "ALL" or val == "MAIN" or (type(val) == "string" and val:match("^BANK_BAG_%d+$")) then
        return val
    end
    return "ALL"
end

function BankMove.SetSelectedTarget(target)
    if not ns.db or not ns.db.settings then
        return "ALL"
    end
    local norm
    if type(target) == "string" and target:upper() == "ALL" then
        norm = "ALL"
    else
        norm = ns.Database.NormalizeBankTarget(target) or "ALL"
        if norm == "ANY" then
            norm = "ALL"
        end
    end
    ns.db.settings.bankSelectedTarget = norm
    ns.FireCallback("SETTINGS_CHANGED", "bankSelectedTarget")
    return norm
end

-- Build virtual bank slot simulation for accurate multi-item planning without slot collisions
local function BuildBankSimulation()
    local containers = ns.Api.GetBankContainers()
    local byKey = {}
    local byBagID = {}
    local existingByItem = {} -- [itemID] = { { key, bagID }, ... }
    local existingInKey = {}  -- [key] = { [itemID] = true }

    for _, c in ipairs(containers) do
        local sim = {
            key = c.key,
            bagID = c.bagID,
            bankIndex = c.bankIndex,
            purchased = c.purchased,
            equipped = c.equipped,
            numSlots = c.numSlots,
            bagType = c.bagType or 0,
            name = c.name,
            slots = {},
        }
        existingInKey[c.key] = {}
        if c.purchased and c.equipped and c.numSlots > 0 then
            for slot = 1, c.numSlots do
                local info = ns.Api.GetContainerItemInfo(c.bagID, slot)
                if info and info.itemID then
                    local maxStack = ns.Api.GetItemMaxStack(info.hyperlink or info.itemID)
                    sim.slots[slot] = {
                        itemID = info.itemID,
                        stackCount = info.stackCount or 1,
                        maxStack = maxStack,
                        isLocked = info.isLocked == true,
                    }
                    existingInKey[c.key][info.itemID] = true
                    local list = existingByItem[info.itemID]
                    if not list then
                        list = {}
                        existingByItem[info.itemID] = list
                    end
                    local seen = false
                    for i = 1, #list do
                        if list[i].key == c.key then
                            seen = true
                            break
                        end
                    end
                    if not seen then
                        table.insert(list, { key = c.key, bagID = c.bagID })
                    end
                else
                    sim.slots[slot] = {
                        itemID = nil,
                        stackCount = 0,
                        maxStack = 1,
                        isLocked = false,
                    }
                end
            end
        end
        byKey[c.key] = sim
        byBagID[c.bagID] = sim
    end

    return {
        containers = containers,
        byKey = byKey,
        byBagID = byBagID,
        existingByItem = existingByItem,
        existingInKey = existingInKey,
    }
end

local function BuildPlayerBagSimulation()
    local maxBag = ns.Api.GetMaxBagIndex()
    local containers = {}
    local byBagID = {}
    local countsByItem = {}
    local existingByItem = {}

    for bag = 0, maxBag do
        local numSlots = ns.Api.GetContainerNumSlots(bag)
        local _, bagType = ns.Api.GetContainerNumFreeSlots(bag)
        local sim = {
            bagID = bag,
            numSlots = numSlots,
            bagType = bagType or 0,
            slots = {},
        }
        for slot = 1, numSlots do
            local info = ns.Api.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local count = info.stackCount or 1
                local maxStack = ns.Api.GetItemMaxStack(info.hyperlink or info.itemID)
                sim.slots[slot] = {
                    itemID = info.itemID,
                    stackCount = count,
                    maxStack = maxStack,
                    isLocked = info.isLocked == true,
                }
                countsByItem[info.itemID] = (countsByItem[info.itemID] or 0) + count
                existingByItem[info.itemID] = true
            else
                sim.slots[slot] = {
                    itemID = nil,
                    stackCount = 0,
                    maxStack = 1,
                    isLocked = false,
                }
            end
        end
        table.insert(containers, sim)
        byBagID[bag] = sim
    end

    return {
        containers = containers,
        byBagID = byBagID,
        countsByItem = countsByItem,
        existingByItem = existingByItem,
    }
end

-- Try allocating space for (itemID, amount) inside a single simulated container.
-- Prefers partial stacks first, then empty non-reserved slots.
-- Returns list of { dstBag, dstSlot, amount, dstKey } and remaining unallocated count.
local function AllocateInContainer(sim, itemID, amount, maxStack, allowPartialSplit, forcedSlot)
    local allocs = {}
    if not sim or sim.numSlots <= 0 then
        return allocs, amount
    end
    if not ns.Api.CanItemFitInBag(itemID, sim.bagType) then
        return allocs, amount
    end

    local remaining = amount

    -- 0. Forced / Pinned slot first
    if forcedSlot and forcedSlot >= 1 and forcedSlot <= sim.numSlots then
        local st = sim.slots[forcedSlot]
        if st and not st.isLocked then
            if st.itemID == nil then
                local take = math.min(remaining, maxStack)
                st.itemID = itemID
                st.stackCount = take
                st.maxStack = maxStack
                table.insert(allocs, { dstBag = sim.bagID, dstSlot = forcedSlot, amount = take, dstKey = sim.key })
                remaining = remaining - take
            elseif st.itemID == itemID and st.stackCount < st.maxStack then
                local space = st.maxStack - st.stackCount
                local take = math.min(remaining, space)
                if take > 0 and (allowPartialSplit or take == remaining) then
                    st.stackCount = st.stackCount + take
                    table.insert(allocs, { dstBag = sim.bagID, dstSlot = forcedSlot, amount = take, dstKey = sim.key })
                    remaining = remaining - take
                end
            end
        end
    end

    -- 1. Merge onto existing partial stacks
    if remaining > 0 and maxStack > 1 then
        for slot = 1, sim.numSlots do
            if remaining <= 0 then break end
            local st = sim.slots[slot]
            if st and not st.isLocked and st.itemID == itemID and st.stackCount < st.maxStack then
                local space = st.maxStack - st.stackCount
                local take = math.min(remaining, space)
                if take > 0 and (allowPartialSplit or take == remaining) then
                    st.stackCount = st.stackCount + take
                    table.insert(allocs, { dstBag = sim.bagID, dstSlot = slot, amount = take, dstKey = sim.key })
                    remaining = remaining - take
                end
            end
        end
    end

    -- 2. Empty slots (skipping slots reserved by another item's Ghost Pin!)
    if remaining > 0 then
        for slot = 1, sim.numSlots do
            if remaining <= 0 then break end
            local st = sim.slots[slot]
            if st and not st.isLocked and st.itemID == nil then
                local reserved = ns.PositionLock and ns.PositionLock.IsSlotReservedForOther(sim.bagID, slot, itemID)
                if not reserved then
                    local take = math.min(remaining, maxStack)
                    st.itemID = itemID
                    st.stackCount = take
                    st.maxStack = maxStack
                    table.insert(allocs, { dstBag = sim.bagID, dstSlot = slot, amount = take, dstKey = sim.key })
                    remaining = remaining - take
                end
            end
        end
    end

    return allocs, remaining
end

local function CheckContainerAvailability(sim, itemID)
    if not sim then
        return false, "NOT_PURCHASED"
    end
    if not sim.purchased then
        return false, "NOT_PURCHASED"
    end
    if not sim.equipped or sim.numSlots <= 0 then
        return false, "NO_BAG_EQUIPPED"
    end
    if not ns.Api.CanItemFitInBag(itemID, sim.bagType) then
        return false, "INCOMPATIBLE"
    end
    return true, nil
end

local function AllocateBankFallback(bankSim, itemID, amount, maxStack, skipKey)
    local allAllocs = {}
    local remaining = amount

    local function TrySim(sim)
        if remaining <= 0 or not sim or sim.key == skipKey then
            return
        end
        if not sim.purchased or not sim.equipped or sim.numSlots <= 0 then
            return
        end
        local allocs, rem = AllocateInContainer(sim, itemID, remaining, maxStack, true, nil)
        for i = 1, #allocs do
            table.insert(allAllocs, allocs[i])
        end
        remaining = rem
    end

    -- 1. Matching specialty bank bags first (e.g. Herb/Mining/Soul bag)
    local itemFamily = ns.Api.GetItemFamily(itemID)
    if itemFamily and itemFamily ~= 0 then
        for _, c in ipairs(bankSim.containers) do
            local sim = bankSim.byKey[c.key]
            if sim and sim.bagType ~= 0 and ns.Api.CanItemFitInBag(itemID, sim.bagType) then
                TrySim(sim)
            end
        end
    end

    -- 2. Containers that already hold this item (stacking together)
    local existing = bankSim.existingByItem[itemID]
    if existing then
        for _, ref in ipairs(existing) do
            TrySim(bankSim.byKey[ref.key])
        end
    end

    -- 3. Main Bank, then remaining purchased/equipped bank bags in order
    for _, c in ipairs(bankSim.containers) do
        TrySim(bankSim.byKey[c.key])
    end

    return allAllocs, remaining
end

-- Plan Player Bags -> Bank transfers
-- targetFilter: "ALL" | "MAIN" | "BANK_BAG_1".."BANK_BAG_7"
function BankMove.ScanMoveTo(targetFilter)
    local queue = {}
    local stats = {
        count = 0,
        totalUnits = 0,
        fallbackCount = 0,
        skippedCount = 0,
        skipped = {},
        byTarget = {},
    }

    if not ns.db or not ns.Api.IsBankOpen() then
        return queue, stats
    end

    targetFilter = targetFilter or BankMove.GetSelectedTarget()
    if type(targetFilter) == "string" then
        targetFilter = targetFilter:upper()
    else
        targetFilter = "ALL"
    end

    local settings = ns.db.settings
    local matchExisting = settings.bankMatchExisting ~= false
    local globalFallback = settings.bankFallbackMode or "ANY"
    local bankSim = BuildBankSimulation()
    local planCache = {}
    local maxBag = ns.Api.GetMaxBagIndex()

    for bag = 0, maxBag do
        local numSlots = ns.Api.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local info = ns.Api.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not info.isLocked then
                local itemID = info.itemID
                local stackCount = info.stackCount or 1
                local rule = ns.Database.GetEffectiveBankRule(itemID)

                -- Determine eligibility & desired bank destination
                local desiredTarget = nil
                local fallbackMode = globalFallback
                local reason = nil
                local minKeep = 0

                if rule then
                    if targetFilter == "ALL" or rule.target == targetFilter or rule.target == "ANY" then
                        desiredTarget = (targetFilter ~= "ALL" and rule.target == "ANY") and targetFilter or rule.target
                        fallbackMode = rule.fallback or globalFallback
                        minKeep = rule.minKeep or 0
                        reason = rule.source == "CATEGORY" and "CATEGORY_RULE" or "ITEM_RULE"
                    end
                end

                -- Also allow moving unprotected (or non-ruled) items that already exist in target bank bag!
                if not desiredTarget and matchExisting then
                    local isAutoSell = ns.Database.IsInAutoSellList(itemID)
                    local isQuest = settings.protectQuestItems and ns.Api.IsContainerQuestItem(bag, slot)
                    local inSet = settings.protectEquipmentSets and ns.EquipmentSets and ns.EquipmentSets.IsBagSlotInSet(bag, slot, itemID)
                    if not isAutoSell and not isQuest and not inSet then
                        if targetFilter ~= "ALL" then
                            if bankSim.existingInKey[targetFilter] and bankSim.existingInKey[targetFilter][itemID] then
                                desiredTarget = targetFilter
                                fallbackMode = "SKIP"
                                reason = "MATCH_EXISTING"
                            end
                        else
                            local existingList = bankSim.existingByItem[itemID]
                            if existingList and #existingList > 0 then
                                desiredTarget = existingList[1].key
                                fallbackMode = globalFallback
                                reason = "MATCH_EXISTING"
                            end
                        end
                        -- Still respect Protected minKeep if the item is Protected without a bank rule
                        if desiredTarget then
                            local policy = ns.Protection.GetItemPolicy(bag, slot, itemID, info.hyperlink)
                            if policy and policy.mode == "MIN_KEEP" and policy.minKeep > 0 then
                                minKeep = policy.minKeep
                            end
                        end
                    end
                end

                if desiredTarget then
                    -- Never deposit a slot explicitly pinned to stay in player bags
                    local pinnedAtThisSlot = ns.PositionLock and ns.PositionLock.GetPinAtSlot(bag, slot)
                    if pinnedAtThisSlot == itemID then
                        desiredTarget = nil
                    end
                end

                if desiredTarget then
                    local moveAmount = stackCount
                    if minKeep > 0 then
                        local plan = ns.Protection.GetItemBagPlan(itemID, minKeep, planCache)
                        local slotPlan = plan.bySlot[SlotKey(bag, slot)]
                        moveAmount = slotPlan and slotPlan.excessAmount or 0
                    end

                    if moveAmount > 0 then
                        local maxStack = ns.Api.GetItemMaxStack(info.hyperlink or itemID)
                        local allocs = {}
                        local remaining = moveAmount
                        local usedFallback = false
                        local fallbackReason = nil

                        -- Priority 1: Bank Position Pin for this item
                        local bankPin = ns.PositionLock and ns.PositionLock.GetPinForItem(itemID)
                        if bankPin and bankPin.container == "BANK" and bankPin.valid and bankPin.bag ~= nil then
                            local pinSim = bankSim.byBagID[bankPin.bag]
                            if pinSim and (targetFilter == "ALL" or pinSim.key == targetFilter) then
                                local pAllocs, pRem = AllocateInContainer(pinSim, itemID, remaining, maxStack, true, bankPin.slot)
                                for i = 1, #pAllocs do
                                    table.insert(allocs, pAllocs[i])
                                end
                                remaining = pRem
                            end
                        end

                        -- Priority 2: Desired target container
                        if remaining > 0 then
                            if desiredTarget == "ANY" then
                                local aAllocs, aRem = AllocateBankFallback(bankSim, itemID, remaining, maxStack, nil)
                                for i = 1, #aAllocs do
                                    table.insert(allocs, aAllocs[i])
                                end
                                remaining = aRem
                            else
                                local targetSim = bankSim.byKey[desiredTarget]
                                local ok, unavailReason = CheckContainerAvailability(targetSim, itemID)
                                if ok then
                                    local tAllocs, tRem = AllocateInContainer(targetSim, itemID, remaining, maxStack, true, nil)
                                    for i = 1, #tAllocs do
                                        table.insert(allocs, tAllocs[i])
                                    end
                                    remaining = tRem
                                    if remaining > 0 then
                                        unavailReason = "FULL"
                                    end
                                end

                                -- Priority 3: Fallback when desired bag is not purchased / unequipped / full / incompatible
                                if remaining > 0 then
                                    if fallbackMode == "ANY" and (targetFilter == "ALL" or reason ~= "MATCH_EXISTING") then
                                        local fAllocs, fRem = AllocateBankFallback(bankSim, itemID, remaining, maxStack, desiredTarget)
                                        if #fAllocs > 0 then
                                            usedFallback = true
                                            fallbackReason = unavailReason or "FULL"
                                            for i = 1, #fAllocs do
                                                table.insert(allocs, fAllocs[i])
                                            end
                                            remaining = fRem
                                        end
                                    end
                                    if remaining > 0 and #allocs == 0 then
                                        local meta = ns.Api.GetItemNameAndLink(itemID, info.hyperlink)
                                        stats.skippedCount = stats.skippedCount + 1
                                        table.insert(stats.skipped, {
                                            itemID = itemID,
                                            name = meta.name,
                                            link = info.hyperlink or meta.link,
                                            desiredTarget = desiredTarget,
                                            reason = unavailReason or "FULL",
                                        })
                                    end
                                end
                            end
                        end

                        -- Enqueue allocated moves
                        local meta = (#allocs > 0) and ns.Api.GetItemNameAndLink(itemID, info.hyperlink) or nil
                        local sourceRemaining = stackCount
                        for _, al in ipairs(allocs) do
                            local isPartial = al.amount < sourceRemaining
                            sourceRemaining = sourceRemaining - al.amount
                            local entry = {
                                direction = "TO_BANK",
                                itemID = itemID,
                                name = meta.name,
                                link = info.hyperlink or meta.link,
                                srcBag = bag,
                                srcSlot = slot,
                                dstBag = al.dstBag,
                                dstSlot = al.dstSlot,
                                dstKey = al.dstKey,
                                desiredTarget = desiredTarget,
                                amount = al.amount,
                                isPartial = isPartial,
                                minKeep = minKeep,
                                reason = reason,
                                usedFallback = usedFallback and (al.dstKey ~= desiredTarget),
                                fallbackReason = fallbackReason,
                            }
                            table.insert(queue, entry)
                            stats.count = stats.count + 1
                            stats.totalUnits = stats.totalUnits + al.amount
                            if entry.usedFallback then
                                stats.fallbackCount = stats.fallbackCount + 1
                            end
                            stats.byTarget[al.dstKey] = (stats.byTarget[al.dstKey] or 0) + 1
                        end
                    end
                end
            end
        end
    end

    return queue, stats
end

-- Plan Bank -> Player Bags transfers
-- targetFilter: "ALL" | "MAIN" | "BANK_BAG_1".."BANK_BAG_7"
--   * Specific bank bag + bankMoveFromAllInBag: pulls ALL items in that bank bag (even unprotected!)
--   * "ALL" (or restock mode): restocks Protected items with minKeep + pulls items matching what is
--     already in player bags (even unprotected!) when bankMatchExisting is enabled.
function BankMove.ScanMoveFrom(targetFilter)
    local queue = {}
    local stats = {
        count = 0,
        totalUnits = 0,
        skippedCount = 0,
        bySource = {},
    }

    if not ns.db or not ns.Api.IsBankOpen() then
        return queue, stats
    end

    targetFilter = targetFilter or BankMove.GetSelectedTarget()
    if type(targetFilter) == "string" then
        targetFilter = targetFilter:upper()
    else
        targetFilter = "ALL"
    end

    local settings = ns.db.settings
    local matchExisting = settings.bankMatchExisting ~= false
    local pullAllInSingleBag = (targetFilter ~= "ALL") and (settings.bankMoveFromAllInBag ~= false)
    local playerSim = BuildPlayerBagSimulation()
    local bankContainers = ns.Api.GetBankContainers()
    local restockDeficit = {} -- [itemID] = remaining deficit needed to reach minKeep

    -- Precompute minKeep deficits for Protected items
    local function ComputeDeficit(itemID)
        if restockDeficit[itemID] ~= nil then
            return restockDeficit[itemID]
        end
        local entry = ns.Database.GetLockedItem(itemID)
        local mk = entry and ns.Database.NormalizeMinKeep(entry.minKeep) or 0
        if mk > 0 then
            local have = playerSim.countsByItem[itemID] or 0
            restockDeficit[itemID] = math.max(0, mk - have)
        else
            restockDeficit[itemID] = 0
        end
        return restockDeficit[itemID]
    end

    local function AllocateInPlayerBags(itemID, amount, maxStack)
        local allAllocs = {}
        local remaining = amount

        -- Priority 1: Bag Position Pin for this item
        local bagPin = ns.PositionLock and ns.PositionLock.GetPinForItem(itemID)
        if bagPin and bagPin.container == "BAG" and bagPin.valid and bagPin.bag ~= nil then
            local pinSim = playerSim.byBagID[bagPin.bag]
            if pinSim then
                local pAllocs, pRem = AllocateInContainer(pinSim, itemID, remaining, maxStack, true, bagPin.slot)
                for i = 1, #pAllocs do
                    table.insert(allAllocs, pAllocs[i])
                end
                remaining = pRem
            end
        end

        -- Priority 2: Matching specialty player bags (Herb/Mining/Soul/Quiver)
        local itemFamily = ns.Api.GetItemFamily(itemID)
        if remaining > 0 and itemFamily and itemFamily ~= 0 then
            for _, pSim in ipairs(playerSim.containers) do
                if remaining <= 0 then break end
                if pSim.bagType ~= 0 and ns.Api.CanItemFitInBag(itemID, pSim.bagType) then
                    local sAllocs, sRem = AllocateInContainer(pSim, itemID, remaining, maxStack, true, nil)
                    for i = 1, #sAllocs do
                        table.insert(allAllocs, sAllocs[i])
                    end
                    remaining = sRem
                end
            end
        end

        -- Priority 3: Regular player bags (stacking first inside each bag, then empty non-reserved slots)
        if remaining > 0 then
            for _, pSim in ipairs(playerSim.containers) do
                if remaining <= 0 then break end
                local rAllocs, rRem = AllocateInContainer(pSim, itemID, remaining, maxStack, true, nil)
                for i = 1, #rAllocs do
                    table.insert(allAllocs, rAllocs[i])
                end
                remaining = rRem
            end
        end

        return allAllocs, remaining
    end

    for _, c in ipairs(bankContainers) do
        local matchContainer = (targetFilter == "ALL") or (c.key == targetFilter)
        if matchContainer and c.purchased and c.equipped and c.numSlots > 0 then
            for slot = 1, c.numSlots do
                local info = ns.Api.GetContainerItemInfo(c.bagID, slot)
                if info and info.itemID and not info.isLocked then
                    local itemID = info.itemID
                    local stackCount = info.stackCount or 1
                    local pullAmount = 0
                    local reason = nil

                    -- Never pull a slot pinned to stay in the bank (unless user explicitly pulls a single bag)
                    local pinnedAtBankSlot = ns.PositionLock and ns.PositionLock.GetPinAtSlot(c.bagID, slot)
                    local skipForBankPin = (pinnedAtBankSlot == itemID) and (not pullAllInSingleBag)

                    if not skipForBankPin then
                        if pullAllInSingleBag then
                            pullAmount = stackCount
                            reason = "PULL_BAG"
                        else
                            local deficit = ComputeDeficit(itemID)
                            if deficit > 0 then
                                pullAmount = math.min(stackCount, deficit)
                                restockDeficit[itemID] = deficit - pullAmount
                                reason = "RESTOCK_MINKEEP"
                            elseif matchExisting and playerSim.existingByItem[itemID] then
                                -- Pull matching items already in player bags (even if not protected!),
                                -- unless item is a Protected item whose minKeep is already satisfied.
                                local lockEntry = ns.Database.GetLockedItem(itemID)
                                local hasMinKeep = lockEntry and ns.Database.NormalizeMinKeep(lockEntry.minKeep) > 0
                                if not hasMinKeep then
                                    pullAmount = stackCount
                                    reason = "MATCH_EXISTING"
                                end
                            end
                        end
                    end

                    if pullAmount > 0 then
                        local maxStack = ns.Api.GetItemMaxStack(info.hyperlink or itemID)
                        local allocs, rem = AllocateInPlayerBags(itemID, pullAmount, maxStack)
                        if #allocs == 0 then
                            stats.skippedCount = stats.skippedCount + 1
                        else
                            local meta = ns.Api.GetItemNameAndLink(itemID, info.hyperlink)
                            local sourceRemaining = stackCount
                            for _, al in ipairs(allocs) do
                                local isPartial = al.amount < sourceRemaining
                                sourceRemaining = sourceRemaining - al.amount
                                table.insert(queue, {
                                    direction = "FROM_BANK",
                                    itemID = itemID,
                                    name = meta.name,
                                    link = info.hyperlink or meta.link,
                                    srcBag = c.bagID,
                                    srcSlot = slot,
                                    srcKey = c.key,
                                    dstBag = al.dstBag,
                                    dstSlot = al.dstSlot,
                                    amount = al.amount,
                                    isPartial = isPartial,
                                    reason = reason,
                                })
                                stats.count = stats.count + 1
                                stats.totalUnits = stats.totalUnits + al.amount
                                stats.bySource[c.key] = (stats.bySource[c.key] or 0) + 1
                            end
                            if rem > 0 then
                                stats.skippedCount = stats.skippedCount + 1
                            end
                        end
                    end
                end
            end
        end
    end

    return queue, stats
end

local function ExecuteQueue(queue, direction, fallbackCount)
    if not ns.Api.IsBankOpen() then
        ns.Warn(ns.L.BANK_NOT_OPEN)
        return false, 0, 0
    end
    if ns.Api.IsInCombat() then
        ns.Warn(ns.L.BANK_MOVE_COMBAT)
        return false, 0, 0
    end
    if BankMove.isMoving then
        ns.Print(ns.L.BANK_MOVE_IN_PROGRESS)
        return false, 0, 0
    end
    if #queue == 0 then
        ns.Print(direction == "TO_BANK" and ns.L.BANK_MOVE_TO_NONE or ns.L.BANK_MOVE_FROM_NONE)
        return true, 0, 0
    end

    BankMove.isMoving = true
    BankMove.lastMovedEntries = {}
    local index = 1
    local movedOps = 0
    local movedUnits = 0

    local function Finish(interruptedByCombat)
        BankMove.isMoving = false
        if interruptedByCombat then
            ns.Warn(ns.L.BANK_MOVE_COMBAT)
        elseif movedOps > 0 then
            if direction == "TO_BANK" then
                ns.Print(ns.L.BANK_MOVE_TO_DONE, movedOps, movedUnits)
                if fallbackCount and fallbackCount > 0 then
                    ns.Print(ns.L.BANK_MOVE_FALLBACK_NOTICE, fallbackCount)
                end
            else
                ns.Print(ns.L.BANK_MOVE_FROM_DONE, movedOps, movedUnits)
            end
        end
        ns.FireCallback("BANK_MOVE_FINISHED", direction, movedOps, movedUnits, BankMove.lastMovedEntries)
        ns.Api.After(0.15, function()
            if ns.BankButton and ns.Api.IsBankOpen() then
                ns.BankButton.Update()
            end
            if ns.BagOverlays then
                ns.BagOverlays.ScheduleRefresh()
            end
        end)
    end

    local function ProcessNext()
        if not ns.Api.IsBankOpen() then
            Finish(false)
            return
        end
        if ns.Api.IsInCombat() then
            Finish(true)
            return
        end
        local op = queue[index]
        if not op then
            Finish(false)
            return
        end
        index = index + 1

        local srcInfo = ns.Api.GetContainerItemInfo(op.srcBag, op.srcSlot)
        local dstInfo = ns.Api.GetContainerItemInfo(op.dstBag, op.dstSlot)
        local srcOk = srcInfo and srcInfo.itemID == op.itemID and not srcInfo.isLocked
        local dstOk = (not dstInfo) or (dstInfo.itemID == op.itemID and not dstInfo.isLocked)

        if srcOk and dstOk and ns.Api.GetCursorInfo() == nil then
            local srcCount = srcInfo.stackCount or 1
            local amt = math.min(op.amount, srcCount)
            if amt > 0 then
                if amt < srcCount then
                    ns.Api.SplitContainerItem(op.srcBag, op.srcSlot, amt)
                else
                    ns.Api.PickupContainerItem(op.srcBag, op.srcSlot)
                end
                ns.Api.PickupContainerItem(op.dstBag, op.dstSlot)
                if ns.Api.GetCursorInfo() ~= nil then
                    ns.Api.ClearCursor()
                end
                movedOps = movedOps + 1
                movedUnits = movedUnits + amt
                table.insert(BankMove.lastMovedEntries, op)
            end
        end

        if queue[index] then
            ns.Api.After(BankMove._moveDelay, ProcessNext)
        else
            Finish(false)
        end
    end

    ProcessNext()
    return true, movedOps, movedUnits
end

function BankMove.MoveTo(targetFilter)
    if not ns.Api.IsBankOpen() then
        ns.Warn(ns.L.BANK_NOT_OPEN)
        return false, 0, 0
    end
    if ns.EquipmentSets then
        ns.EquipmentSets.RefreshIfDirty()
    end
    if ns.PositionLock then
        ns.PositionLock.RebuildIndex()
    end
    local queue, stats = BankMove.ScanMoveTo(targetFilter)
    return ExecuteQueue(queue, "TO_BANK", stats.fallbackCount)
end

function BankMove.MoveFrom(targetFilter)
    if not ns.Api.IsBankOpen() then
        ns.Warn(ns.L.BANK_NOT_OPEN)
        return false, 0, 0
    end
    if ns.PositionLock then
        ns.PositionLock.RebuildIndex()
    end
    local queue = BankMove.ScanMoveFrom(targetFilter)
    return ExecuteQueue(queue, "FROM_BANK", 0)
end
