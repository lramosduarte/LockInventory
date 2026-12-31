local _, ns = ...

local BankMove = {}
ns.BankMove = BankMove

BankMove._bankOpen = false
BankMove.isMoving = false
BankMove._moveDelay = 0.08
BankMove._maxRetriesPerOp = 25
BankMove._resumeFn = nil
BankMove.lastMovedEntries = {}

local VALID_TRANSFER_MODES = {
    MATCH = true,
    ALL_ITEMS = true,
    RULES = true,
}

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
    BankMove._resumeFn = nil
    if ns.PositionLock then
        ns.PositionLock.RebuildIndex()
    end
end

function BankMove.IsBankOpen()
    return ns.Api.IsBankOpen()
end

function BankMove.OnItemLockChanged()
    if BankMove.isMoving and BankMove._resumeFn then
        local fn = BankMove._resumeFn
        BankMove._resumeFn = nil
        ns.Api.After(0.02, fn)
    end
end

function BankMove.GetTransferMode()
    local val = ns.db and ns.db.settings and ns.db.settings.bankTransferMode
    if type(val) == "string" and VALID_TRANSFER_MODES[val:upper()] then
        return val:upper()
    end
    return "MATCH"
end

function BankMove.SetTransferMode(mode)
    if not ns.db or not ns.db.settings then
        return "MATCH"
    end
    local norm = "MATCH"
    if type(mode) == "string" then
        local up = mode:upper()
        if up == "ALL" or up == "ALL_ITEMS" or up == "TODOS" then
            norm = "ALL_ITEMS"
        elseif up == "RULES" or up == "REGRAS" then
            norm = "RULES"
        elseif up == "MATCH" or up == "IGUAIS" or up == "COMMON" then
            norm = "MATCH"
        end
    end
    ns.db.settings.bankTransferMode = norm
    ns.FireCallback("SETTINGS_CHANGED", "bankTransferMode")
    return norm
end

function BankMove.CycleTransferMode()
    local cur = BankMove.GetTransferMode()
    if cur == "MATCH" then
        return BankMove.SetTransferMode("ALL_ITEMS")
    end
    return BankMove.SetTransferMode("MATCH")
end

function BankMove.GetSelectedTarget()
    local val = ns.db and ns.db.settings and ns.db.settings.bankSelectedTarget
    if val == "MAIN" and ns.Api.GetBankContainerID() == nil then
        return "ALL" -- saved before this client was known to have no main bank
    end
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

function BankMove.GetSelectedPlayerBag()
    local val = ns.db and ns.db.settings and ns.db.settings.bankSelectedBag
    if val == "ALL" or (type(val) == "string" and val:match("^BAG_%d+$")) then
        return val
    end
    return "ALL"
end

function BankMove.SetSelectedPlayerBag(bagKey)
    if not ns.db or not ns.db.settings then
        return "ALL"
    end
    local norm = "ALL"
    if type(bagKey) == "number" then
        local idx = math.floor(bagKey)
        if idx >= 0 and idx <= ns.Api.GetMaxBagIndex() then
            norm = "BAG_" .. tostring(idx)
        end
    elseif type(bagKey) == "string" then
        local up = bagKey:upper()
        if up == "ALL" or up == "TODAS" then
            norm = "ALL"
        elseif up == "BP" or up == "BACKPACK" or up == "MOCHILA" then
            norm = "BAG_0"
        else
            local idx = tonumber(up:match("^BAG_(%d+)$") or up:match("^(%d+)$"))
            if idx ~= nil and idx >= 0 and idx <= ns.Api.GetMaxBagIndex() then
                norm = "BAG_" .. tostring(idx)
            end
        end
    end
    ns.db.settings.bankSelectedBag = norm
    ns.FireCallback("SETTINGS_CHANGED", "bankSelectedBag")
    return norm
end

-- sortOpts limits a transfer made by a sort (see BankMove.MoveMatchesForSort)
local function IsBagAllowed(sortOpts, bagID)
    return sortOpts == nil or sortOpts.bags[bagID] == true
end

local function FilterContainers(containers, sortOpts)
    local list = {}
    for _, c in ipairs(containers) do
        if IsBagAllowed(sortOpts, c.bagID) then
            table.insert(list, c)
        end
    end
    return list
end

-- Build virtual bank slot simulation for accurate multi-item planning without slot collisions
local function BuildBankSimulation(sortOpts)
    local containers = FilterContainers(ns.Api.GetBankContainers(), sortOpts)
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
                    local count = info.stackCount or 1
                    local maxStack = ns.Api.GetItemMaxStack(info.hyperlink or info.itemID, count)
                    sim.slots[slot] = {
                        itemID = info.itemID,
                        stackCount = count,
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

local function BuildPlayerBagSimulation(sortOpts)
    local containers = FilterContainers(ns.Api.GetPlayerBagContainers(), sortOpts)
    local byKey = {}
    local byBagID = {}
    local countsByItem = {}
    local existingByItem = {} -- [itemID] = { { key, bagID }, ... }
    local existingInKey = {}  -- [key] = { [itemID] = true }

    for _, c in ipairs(containers) do
        local sim = {
            key = c.key,
            bagID = c.bagID,
            bagIndex = c.bagIndex,
            equipped = c.equipped,
            numSlots = c.numSlots,
            bagType = c.bagType or 0,
            name = c.name,
            slots = {},
        }
        existingInKey[c.key] = {}
        for slot = 1, c.numSlots do
            local info = ns.Api.GetContainerItemInfo(c.bagID, slot)
            if info and info.itemID then
                local count = info.stackCount or 1
                local maxStack = ns.Api.GetItemMaxStack(info.hyperlink or info.itemID, count)
                sim.slots[slot] = {
                    itemID = info.itemID,
                    stackCount = count,
                    maxStack = maxStack,
                    isLocked = info.isLocked == true,
                }
                countsByItem[info.itemID] = (countsByItem[info.itemID] or 0) + count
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
        byKey[c.key] = sim
        byBagID[c.bagID] = sim
    end

    return {
        containers = containers,
        byKey = byKey,
        byBagID = byBagID,
        countsByItem = countsByItem,
        existingByItem = existingByItem,
        existingInKey = existingInKey,
    }
end

-- Try allocating space for (itemID, amount) inside a single simulated container.
-- Prefers pinned slot, then existing partial stacks, then empty non-reserved slots.
-- Safe with uncached maxStack: a single source stack always fits into 1 empty slot!
local function AllocateInContainer(sim, itemID, amount, maxStack, allowPartialSplit, forcedSlot)
    local allocs = {}
    if not sim or sim.numSlots <= 0 then
        return allocs, amount
    end
    if not ns.Api.CanItemFitInBag(itemID, sim.bagType) then
        return allocs, amount
    end

    local effectiveMax = math.max(maxStack or 1, amount)
    local remaining = amount

    -- 0. Forced / Pinned slot first
    if forcedSlot and forcedSlot >= 1 and forcedSlot <= sim.numSlots then
        local st = sim.slots[forcedSlot]
        if st and not st.isLocked then
            if st.itemID == nil then
                local take = math.min(remaining, effectiveMax)
                st.itemID = itemID
                st.stackCount = take
                st.maxStack = effectiveMax
                table.insert(allocs, { dstBag = sim.bagID, dstSlot = forcedSlot, amount = take, dstKey = sim.key })
                remaining = remaining - take
            elseif st.itemID == itemID and st.maxStack > st.stackCount then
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
    if remaining > 0 and (maxStack or 1) > 1 then
        for slot = 1, sim.numSlots do
            if remaining <= 0 then break end
            local st = sim.slots[slot]
            if st and not st.isLocked and st.itemID == itemID and st.maxStack > st.stackCount then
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
                    local take = math.min(remaining, effectiveMax)
                    st.itemID = itemID
                    st.stackCount = take
                    st.maxStack = effectiveMax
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

    -- 1. Containers that already hold this item (stacking together!)
    local existing = bankSim.existingByItem[itemID]
    if existing then
        for _, ref in ipairs(existing) do
            TrySim(bankSim.byKey[ref.key])
        end
    end

    -- 2. Matching specialty bank bags (e.g. Herb/Mining/Soul bag)
    local itemFamily = ns.Api.GetItemFamily(itemID)
    if itemFamily and itemFamily ~= 0 then
        for _, c in ipairs(bankSim.containers) do
            local sim = bankSim.byKey[c.key]
            if sim and sim.bagType ~= 0 and ns.Api.CanItemFitInBag(itemID, sim.bagType) then
                TrySim(sim)
            end
        end
    end

    -- 3. Main Bank, then remaining purchased/equipped bank bags in order
    for _, c in ipairs(bankSim.containers) do
        TrySim(bankSim.byKey[c.key])
    end

    return allAllocs, remaining
end

local function IsSlotPinned(bag, slot, itemID)
    if not ns.PositionLock or not ns.PositionLock.GetPinAtSlot then
        return false
    end
    return ns.PositionLock.GetPinAtSlot(bag, slot) == itemID
end

-- Plan Player Bags -> Bank transfers
-- targetFilter: "ALL" | "MAIN" | "BANK_BAG_1".."BANK_BAG_7"
-- modeOverride: optional "MATCH" | "ALL_ITEMS" | "RULES"
-- playerBagFilter: optional "ALL" | "BAG_0".."BAG_5"
function BankMove.ScanMoveTo(targetFilter, modeOverride, playerBagFilter, sortOpts)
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
    targetFilter = (type(targetFilter) == "string") and targetFilter:upper() or "ALL"

    local mode = modeOverride or BankMove.GetTransferMode()
    mode = (type(mode) == "string") and mode:upper() or "MATCH"
    if not VALID_TRANSFER_MODES[mode] then
        mode = "MATCH"
    end

    playerBagFilter = playerBagFilter or BankMove.GetSelectedPlayerBag()
    playerBagFilter = (type(playerBagFilter) == "string") and playerBagFilter:upper() or "ALL"

    local settings = ns.db.settings
    local matchExisting = settings.bankMatchExisting ~= false
    local globalFallback = settings.bankFallbackMode or "ANY"
    local bankSim = BuildBankSimulation(sortOpts)
    local planCache = {}
    local maxBag = ns.Api.GetMaxBagIndex()

    for bag = 0, maxBag do
        local bagKey = "BAG_" .. tostring(bag)
        if IsBagAllowed(sortOpts, bag) and (playerBagFilter == "ALL" or playerBagFilter == bagKey) then
            local numSlots = ns.Api.GetContainerNumSlots(bag)
            for slot = 1, numSlots do
                local info = ns.Api.GetContainerItemInfo(bag, slot)
                if info and info.itemID and not info.isLocked then
                    local itemID = info.itemID
                    local stackCount = info.stackCount or 1

                    local desiredTarget = nil
                    local fallbackMode = globalFallback
                    local reason = nil
                    local minKeep = 0

                    if mode == "MATCH" then
                        -- Move ANY item that already exists in the selected Bank container(s)!
                        if targetFilter ~= "ALL" then
                            if bankSim.existingInKey[targetFilter] and bankSim.existingInKey[targetFilter][itemID] then
                                desiredTarget = targetFilter
                                fallbackMode = globalFallback
                                reason = "MATCH_EXISTING"
                            end
                        else
                            local existingList = bankSim.existingByItem[itemID]
                            if existingList and #existingList > 0 then
                                desiredTarget = existingList[1].key
                                fallbackMode = "ANY"
                                reason = "MATCH_EXISTING"
                            end
                        end
                    elseif mode == "ALL_ITEMS" then
                        -- Move ALL items from the selected Player Bag(s) into selected Bank container(s)!
                        if targetFilter ~= "ALL" then
                            desiredTarget = targetFilter
                            fallbackMode = globalFallback
                        else
                            local existingList = bankSim.existingByItem[itemID]
                            if existingList and #existingList > 0 then
                                desiredTarget = existingList[1].key
                            else
                                desiredTarget = "ANY"
                            end
                            fallbackMode = "ANY"
                        end
                        reason = "ALL_ITEMS"
                    else
                        -- RULES mode: configured Bank Target rules + minKeep + optional matchExisting
                        local rule = ns.Database.GetEffectiveBankRule(itemID)
                        if rule then
                            if targetFilter == "ALL" or rule.target == targetFilter or rule.target == "ANY" then
                                desiredTarget = (targetFilter ~= "ALL" and rule.target == "ANY") and targetFilter or rule.target
                                fallbackMode = rule.fallback or globalFallback
                                minKeep = rule.minKeep or 0
                                reason = rule.source == "CATEGORY" and "CATEGORY_RULE" or "ITEM_RULE"
                            end
                        end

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
                                if desiredTarget then
                                    local policy = ns.Protection.GetItemPolicy(bag, slot, itemID, info.hyperlink)
                                    if policy and policy.mode == "MIN_KEEP" and policy.minKeep > 0 then
                                        minKeep = policy.minKeep
                                    end
                                end
                            end
                        end
                    end

                    -- Never deposit a slot explicitly pinned to stay in player bags
                    if desiredTarget and (IsSlotPinned(bag, slot, itemID) or (sortOpts and sortOpts.keep[SlotKey(bag, slot)])) then
                        desiredTarget = nil
                    end

                    if desiredTarget then
                        local moveAmount = stackCount
                        if minKeep > 0 then
                            local plan = ns.Protection.GetItemBagPlan(itemID, minKeep, planCache)
                            local slotPlan = plan.bySlot[SlotKey(bag, slot)]
                            moveAmount = slotPlan and slotPlan.excessAmount or 0
                        end

                        if moveAmount > 0 then
                            local maxStack = ns.Api.GetItemMaxStack(info.hyperlink or itemID, stackCount)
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
                                        local allowFallback = (fallbackMode == "ANY")
                                            and (targetFilter == "ALL" or mode ~= "RULES" or reason ~= "MATCH_EXISTING")
                                        if allowFallback then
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
                                    srcKey = bagKey,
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
    end

    return queue, stats
end

-- Plan Bank -> Player Bags transfers
-- targetFilter: "ALL" | "MAIN" | "BANK_BAG_1".."BANK_BAG_7"
-- modeOverride: optional "MATCH" | "ALL_ITEMS" | "RULES"
-- playerBagFilter: optional "ALL" | "BAG_0".."BAG_5"
function BankMove.ScanMoveFrom(targetFilter, modeOverride, playerBagFilter, sortOpts)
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
    targetFilter = (type(targetFilter) == "string") and targetFilter:upper() or "ALL"

    local mode = modeOverride or BankMove.GetTransferMode()
    mode = (type(mode) == "string") and mode:upper() or "MATCH"
    if not VALID_TRANSFER_MODES[mode] then
        mode = "MATCH"
    end

    playerBagFilter = playerBagFilter or BankMove.GetSelectedPlayerBag()
    playerBagFilter = (type(playerBagFilter) == "string") and playerBagFilter:upper() or "ALL"

    local settings = ns.db.settings
    local matchExisting = settings.bankMatchExisting ~= false
    local pullAllInSingleBag = (mode == "ALL_ITEMS") or ((mode == "RULES") and (targetFilter ~= "ALL") and (settings.bankMoveFromAllInBag ~= false))
    local playerSim = BuildPlayerBagSimulation(sortOpts)
    local bankContainers = FilterContainers(ns.Api.GetBankContainers(), sortOpts)
    local restockDeficit = {} -- [itemID] = remaining deficit needed to reach minKeep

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

    local function HasItemInSelectedPlayerBags(itemID)
        if playerBagFilter ~= "ALL" then
            return playerSim.existingInKey[playerBagFilter] and playerSim.existingInKey[playerBagFilter][itemID] == true
        end
        local list = playerSim.existingByItem[itemID]
        return list ~= nil and #list > 0
    end

    local function AllocateInPlayerBags(itemID, amount, maxStack)
        local allAllocs = {}
        local remaining = amount
        local tried = {}

        local function TryPlayerSim(pSim, forcedSlot)
            if remaining <= 0 or not pSim or not pSim.equipped or pSim.numSlots <= 0 then
                return
            end
            if not forcedSlot and tried[pSim.key] then
                return
            end
            local allocs, rem = AllocateInContainer(pSim, itemID, remaining, maxStack, true, forcedSlot)
            for i = 1, #allocs do
                table.insert(allAllocs, allocs[i])
            end
            remaining = rem
            if not forcedSlot then
                tried[pSim.key] = true
            end
        end

        -- Priority 1: Bag Position Pin for this item (if compatible with selected player bag filter)
        local bagPin = ns.PositionLock and ns.PositionLock.GetPinForItem(itemID)
        if bagPin and bagPin.container == "BAG" and bagPin.valid and bagPin.bag ~= nil then
            local pinSim = playerSim.byBagID[bagPin.bag]
            if pinSim and (playerBagFilter == "ALL" or pinSim.key == playerBagFilter) then
                TryPlayerSim(pinSim, bagPin.slot)
            end
        end

        -- Priority 2: Specific selected player bag first
        if remaining > 0 and playerBagFilter ~= "ALL" then
            TryPlayerSim(playerSim.byKey[playerBagFilter], nil)
        end

        -- Priority 3: Player bags that already hold this item (stacking together!)
        if remaining > 0 and playerBagFilter == "ALL" then
            local existing = playerSim.existingByItem[itemID]
            if existing then
                for _, ref in ipairs(existing) do
                    TryPlayerSim(playerSim.byKey[ref.key], nil)
                end
            end
        end

        -- Priority 4: Matching specialty player bags (Herb/Mining/Soul/Quiver)
        local itemFamily = ns.Api.GetItemFamily(itemID)
        if remaining > 0 and playerBagFilter == "ALL" and itemFamily and itemFamily ~= 0 then
            for _, c in ipairs(playerSim.containers) do
                local pSim = playerSim.byKey[c.key]
                if pSim and pSim.bagType ~= 0 and ns.Api.CanItemFitInBag(itemID, pSim.bagType) then
                    TryPlayerSim(pSim, nil)
                end
            end
        end

        -- Priority 5: Regular player bags in order (or fallback if chosen bag full)
        if remaining > 0 then
            local allowOtherBags = (playerBagFilter == "ALL") or ((settings.bankFallbackMode or "ANY") == "ANY")
            if allowOtherBags then
                for _, c in ipairs(playerSim.containers) do
                    if remaining <= 0 then break end
                    TryPlayerSim(playerSim.byKey[c.key], nil)
                end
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

                    -- Never pull a slot pinned to stay in bank (unless pulling a single explicit bag)
                    local skipForBankPin = (IsSlotPinned(c.bagID, slot, itemID) and (targetFilter == "ALL"))
                        or (sortOpts and sortOpts.keep[SlotKey(c.bagID, slot)])

                    if not skipForBankPin then
                        if mode == "MATCH" then
                            if HasItemInSelectedPlayerBags(itemID) then
                                pullAmount = stackCount
                                reason = "MATCH_EXISTING"
                            end
                        elseif pullAllInSingleBag then
                            pullAmount = stackCount
                            reason = "PULL_BAG"
                        else
                            -- RULES mode ("ALL" bank target)
                            local deficit = ComputeDeficit(itemID)
                            if deficit > 0 then
                                pullAmount = math.min(stackCount, deficit)
                                restockDeficit[itemID] = deficit - pullAmount
                                reason = "RESTOCK_MINKEEP"
                            elseif matchExisting and HasItemInSelectedPlayerBags(itemID) then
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
                        local maxStack = ns.Api.GetItemMaxStack(info.hyperlink or itemID, stackCount)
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
                                    dstKey = al.dstKey,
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

-- onDone(interrupted): set when a sort runs the transfer. It is called once every slot has settled.
local function ExecuteQueue(queue, direction, fallbackCount, onDone)
    if not ns.Api.IsBankOpen() then
        ns.Warn(ns.L.BANK_NOT_OPEN)
        return false, 0, 0
    end
    if ns.Api.IsInCombat() then
        ns.Warn(ns.L.BANK_MOVE_COMBAT)
        return false, 0, 0
    end
    if ns.BagSort and ns.BagSort.isSorting then
        ns.Warn(ns.L.SORT_BUSY)
        return false, 0, 0
    end
    if BankMove.isMoving then
        ns.Print(ns.L.BANK_MOVE_IN_PROGRESS)
        return false, 0, 0
    end
    if #queue == 0 then
        ns.AppendLog("BANK", "ExecuteQueue(%s): empty queue", tostring(direction))
        ns.Print(direction == "TO_BANK" and ns.L.BANK_MOVE_TO_NONE or ns.L.BANK_MOVE_FROM_NONE)
        return true, 0, 0
    end

    ns.AppendLog("BANK", "ExecuteQueue(%s) start: queued=%d", tostring(direction), #queue)

    BankMove.isMoving = true
    BankMove._resumeFn = nil
    BankMove.lastMovedEntries = {}
    local index = 1
    local retries = 0
    local movedOps = 0
    local movedUnits = 0
    local refusedBags = {} -- during a sort, a bag that refused an item gets no more of them

    local settleTries = 0
    local function IsSettling()
        for _, op in ipairs(queue) do
            local src = ns.Api.GetContainerItemInfo(op.srcBag, op.srcSlot)
            local dst = ns.Api.GetContainerItemInfo(op.dstBag, op.dstSlot)
            if (src and src.isLocked) or (dst and dst.isLocked) then
                return true
            end
        end
        return false
    end

    -- interrupted: stopped for another reason than combat
    local Finish
    Finish = function(interruptedByCombat, interrupted)
        -- The sort that follows would leave slots still locked by the server where they are
        if onDone and not interruptedByCombat and not interrupted and settleTries < BankMove._maxRetriesPerOp and IsSettling() then
            settleTries = settleTries + 1
            ns.Api.After(BankMove._moveDelay, function()
                Finish(ns.Api.IsInCombat(), not ns.Api.IsBankOpen())
            end)
            return
        end
        BankMove.isMoving = false
        BankMove._resumeFn = nil
        ns.AppendLog("BANK", "ExecuteQueue(%s) finish: movedOps=%d/%d movedUnits=%d combat=%s", tostring(direction), movedOps, #queue, movedUnits, tostring(interruptedByCombat == true))
        if interruptedByCombat then
            ns.Warn(ns.L.BANK_MOVE_COMBAT)
        elseif interrupted then
            ns.Warn(ns.L[direction == "TO_BANK" and "BANK_SORT_STOPPED" or "SORT_STOPPED"])
        elseif movedOps > 0 then
            if direction == "TO_BANK" then
                ns.Print(ns.L.BANK_MOVE_TO_DONE, movedOps, movedUnits)
                if fallbackCount and fallbackCount > 0 then
                    ns.Print(ns.L.BANK_MOVE_FALLBACK_NOTICE, fallbackCount)
                end
            else
                ns.Print(ns.L.BANK_MOVE_FROM_DONE, movedOps, movedUnits)
            end
        elseif not onDone then
            ns.Print(direction == "TO_BANK" and ns.L.BANK_MOVE_TO_NONE or ns.L.BANK_MOVE_FROM_NONE)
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
        if onDone then
            onDone(interruptedByCombat or interrupted or false)
        end
    end

    local ProcessNext
    ProcessNext = function()
        BankMove._resumeFn = nil
        if not ns.Api.IsBankOpen() then
            Finish(false, onDone ~= nil) -- the sort that asked for the transfer must not run
            return
        end
        if ns.Api.IsInCombat() then
            Finish(true)
            return
        end
        -- A pickup would cast the spell on the item
        if onDone and ns.Api.IsSpellTargeting() then
            Finish(false, true)
            return
        end
        local op = queue[index]
        if not op then
            Finish(false)
            return
        end

        local srcInfo = ns.Api.GetContainerItemInfo(op.srcBag, op.srcSlot)
        local dstInfo = ns.Api.GetContainerItemInfo(op.dstBag, op.dstSlot)
        local cursorBusy = ns.Api.GetCursorInfo() ~= nil
        local lockedWait = cursorBusy or (srcInfo and srcInfo.isLocked) or (dstInfo and dstInfo.isLocked)

        if lockedWait then
            retries = retries + 1
            if retries <= (BankMove._maxRetriesPerOp or 25) then
                BankMove._resumeFn = ProcessNext
                ns.Api.After(BankMove._moveDelay, ProcessNext)
                return
            end
            -- Timed out waiting for server lock; clear cursor if needed and advance
            if cursorBusy then
                ns.Api.ClearCursor()
            end
            ns.AppendLog("BANK", "Skipped locked op: item=%s %d:%d -> %d:%d (cursor=%s srcLock=%s dstLock=%s)",
                tostring(op.itemID), op.srcBag, op.srcSlot, op.dstBag, op.dstSlot,
                tostring(cursorBusy), tostring(srcInfo and srcInfo.isLocked), tostring(dstInfo and dstInfo.isLocked))
            ns.Debug("BankMove skipped locked op (%s %d:%d -> %d:%d)", tostring(op.itemID), op.srcBag, op.srcSlot, op.dstBag, op.dstSlot)
            index = index + 1
            retries = 0
        else
            index = index + 1
            retries = 0
            local srcOk = srcInfo and srcInfo.itemID == op.itemID
            local dstOk = (not dstInfo) or (dstInfo.itemID == op.itemID)
            if op.srcBag == op.dstBag then
                ns.AppendLog("BANK", "Skipped same-container op: item=%s %d:%d -> %d:%d",
                    tostring(op.itemID), op.srcBag, op.srcSlot, op.dstBag, op.dstSlot)
            elseif srcOk and dstOk and not refusedBags[op.dstBag] then
                local srcCount = srcInfo.stackCount or 1
                local amt = math.min(op.amount, srcCount)
                if amt > 0 then
                    if amt < srcCount then
                        ns.Api.SplitContainerItem(op.srcBag, op.srcSlot, amt)
                    else
                        ns.Api.PickupContainerItem(op.srcBag, op.srcSlot)
                    end
                    -- Only drop onto destination if pickup actually grabbed the item (prevents picking up dst on error)
                    if ns.Api.GetCursorInfo() ~= nil then
                        ns.Api.PickupContainerItem(op.dstBag, op.dstSlot)
                        if ns.Api.GetCursorInfo() ~= nil then
                            -- Drop failed or swapped unexpectedly; clear cursor and do NOT count as moved!
                            ns.Api.ClearCursor()
                            refusedBags[op.dstBag] = onDone ~= nil or nil
                            ns.AppendLog("BANK", "Drop failed (cursor still busy): item=%s %d:%d -> %d:%d amt=%d",
                                tostring(op.itemID), op.srcBag, op.srcSlot, op.dstBag, op.dstSlot, amt)
                        else
                            movedOps = movedOps + 1
                            movedUnits = movedUnits + amt
                            table.insert(BankMove.lastMovedEntries, op)
                        end
                    else
                        ns.AppendLog("BANK", "Pickup returned empty cursor: item=%s %d:%d -> %d:%d amt=%d",
                            tostring(op.itemID), op.srcBag, op.srcSlot, op.dstBag, op.dstSlot, amt)
                        ns.Debug("BankMove pickup returned empty cursor (%s %d:%d)", tostring(op.itemID), op.srcBag, op.srcSlot)
                    end
                end
            else
                ns.AppendLog("BANK", "Skipped mismatch op: item=%s %d:%d(actual=%s) -> %d:%d(actual=%s)",
                    tostring(op.itemID), op.srcBag, op.srcSlot, tostring(srcInfo and srcInfo.itemID),
                    op.dstBag, op.dstSlot, tostring(dstInfo and dstInfo.itemID))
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

function BankMove.MoveTo(targetFilter, modeOverride, playerBagFilter)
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
    local queue, stats = BankMove.ScanMoveTo(targetFilter, modeOverride, playerBagFilter)
    ns.AppendLog("BANK", "MoveTo scan: mode=%s pBag=%s bTarget=%s queued=%d units=%d skipped=%d",
        tostring(modeOverride or BankMove.GetTransferMode()),
        tostring(playerBagFilter or BankMove.GetSelectedPlayerBag()),
        tostring(targetFilter or BankMove.GetSelectedTarget()),
        stats.count, stats.totalUnits, stats.skippedCount)
    return ExecuteQueue(queue, "TO_BANK", stats.fallbackCount)
end

function BankMove.MoveFrom(targetFilter, modeOverride, playerBagFilter)
    if not ns.Api.IsBankOpen() then
        ns.Warn(ns.L.BANK_NOT_OPEN)
        return false, 0, 0
    end
    if ns.PositionLock then
        ns.PositionLock.RebuildIndex()
    end
    local queue, stats = BankMove.ScanMoveFrom(targetFilter, modeOverride, playerBagFilter)
    ns.AppendLog("BANK", "MoveFrom scan: mode=%s pBag=%s bTarget=%s queued=%d units=%d skipped=%d",
        tostring(modeOverride or BankMove.GetTransferMode()),
        tostring(playerBagFilter or BankMove.GetSelectedPlayerBag()),
        tostring(targetFilter or BankMove.GetSelectedTarget()),
        stats.count, stats.totalUnits, stats.skippedCount)
    return ExecuteQueue(queue, "FROM_BANK", 0)
end

-- Before a sort with the bank open: brings the items found in both places to the side being sorted.
-- direction: "TO_BANK" | "FROM_BANK"; bags: [bagID] = true for every bag and bank bag that sorts touch.
-- Returns false when there is nothing to move, and then onDone is not called.
function BankMove.MoveMatchesForSort(direction, bags, onDone)
    local sortOpts = { bags = bags, keep = {} }
    -- A pinned item that is out of place is waiting to go back to its slot, so it stays on its side
    if ns.PositionLock then
        for _, m in ipairs(ns.PositionLock.ScanMisplaced(direction == "TO_BANK" and "BAG" or "BANK")) do
            sortOpts.keep[SlotKey(m.fromBag, m.fromSlot)] = true
        end
    end
    local scan = direction == "TO_BANK" and BankMove.ScanMoveTo or BankMove.ScanMoveFrom
    local queue = scan("ALL", "MATCH", "ALL", sortOpts)
    if #queue == 0 then
        return false
    end
    ExecuteQueue(queue, direction, 0, onDone)
    return true
end

function BankMove.DumpDebug()
    local function Emit(fmt, ...)
        local ok, text = pcall(string.format, tostring(fmt), ...)
        local line = ok and text or tostring(fmt)
        ns.AppendLog("BANK", line)
        ns.Print(line)
    end

    local bankOpen = ns.Api.IsBankOpen()
    local mode = BankMove.GetTransferMode()
    local pFilter = BankMove.GetSelectedPlayerBag()
    local bFilter = BankMove.GetSelectedTarget()
    local fb = ns.db and ns.db.settings and ns.db.settings.bankFallbackMode or "ANY"
    local numPurchased = ns.Api.GetNumBankSlots()
    local enumBank = Enum and Enum.BagIndex and Enum.BagIndex.Bank
    local enumReagent = Enum and Enum.BagIndex and Enum.BagIndex.Reagentbank
    local enumBB1 = Enum and Enum.BagIndex and Enum.BagIndex.BankBag_1
    local enumCT1 = Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1
    local enumAT1 = Enum and Enum.BagIndex and Enum.BagIndex.AccountBankTab_1

    local cBankCharTabs = -1
    local cBankAccTabs = -1
    if C_Bank and C_Bank.FetchPurchasedBankTabData and Enum and Enum.BankType then
        if Enum.BankType.Character ~= nil then
            local ok, t = pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType.Character)
            cBankCharTabs = (ok and type(t) == "table") and #t or -2
        end
        if Enum.BankType.Account ~= nil then
            local ok, t = pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType.Account)
            cBankAccTabs = (ok and type(t) == "table") and #t or -2
        end
    end

    Emit(
        "BankDebug: open=%s mode=%s pBag=%s bTarget=%s fb=%s | NUM_BAG=%s TOTAL_BAG=%s NUM_BANKBAG=%s purchased=%s",
        tostring(bankOpen), tostring(mode), tostring(pFilter), tostring(bFilter), tostring(fb),
        tostring(NUM_BAG_SLOTS), tostring(NUM_TOTAL_EQUIPPED_BAG_SLOTS), tostring(NUM_BANKBAGSLOTS), tostring(numPurchased)
    )
    Emit(
        "BankDebug API: Enum.Bank=%s Reagent=%s BB1=%s CT1=%s AT1=%s | C_Bank=%s charTabs=%d accTabs=%d",
        tostring(enumBank), tostring(enumReagent), tostring(enumBB1), tostring(enumCT1), tostring(enumAT1),
        tostring(C_Bank ~= nil), cBankCharTabs, cBankAccTabs
    )

    local pSim = BuildPlayerBagSimulation()
    local pParts = {}
    local pSample = {}
    local pItemCount = 0
    for _, c in ipairs(pSim.containers) do
        local sim = pSim.byKey[c.key]
        local used = 0
        for s = 1, (sim and sim.numSlots or 0) do
            local st = sim.slots[s]
            if st and st.itemID then
                used = used + 1
                pItemCount = pItemCount + 1
                if #pSample < 8 then
                    table.insert(pSample, string.format("%d@%s:%d(x%d/%d%s)",
                        st.itemID, c.key, s, st.stackCount, st.maxStack, st.isLocked and ",L" or ""))
                end
            end
        end
        table.insert(pParts, string.format("%s(id=%d slots=%d used=%d free=%d type=%d)", c.key, c.bagID, c.numSlots, used, c.freeSlots or 0, c.bagType or 0))
    end
    Emit("PlayerBags [%d items]: %s", pItemCount, table.concat(pParts, ", "))
    if #pSample > 0 then
        Emit("PlayerSample: %s", table.concat(pSample, ", "))
    end

    local bSim = BuildBankSimulation()
    local bParts = {}
    local bSample = {}
    local bItemCount = 0
    for _, c in ipairs(bSim.containers) do
        local sim = bSim.byKey[c.key]
        local used = 0
        for s = 1, (sim and sim.numSlots or 0) do
            local st = sim.slots[s]
            if st and st.itemID then
                used = used + 1
                bItemCount = bItemCount + 1
                if #bSample < 8 then
                    table.insert(bSample, string.format("%d@%s:%d(x%d/%d%s)",
                        st.itemID, c.key, s, st.stackCount, st.maxStack, st.isLocked and ",L" or ""))
                end
            end
        end
        table.insert(bParts, string.format("%s(id=%d pur=%s eq=%s slots=%d used=%d free=%d type=%d)",
            c.key, c.bagID, tostring(c.purchased), tostring(c.equipped), c.numSlots, used, c.freeSlots or 0, c.bagType or 0))
    end
    Emit("BankBags [%d items]: %s", bItemCount, table.concat(bParts, ", "))
    if #bSample > 0 then
        Emit("BankSample: %s", table.concat(bSample, ", "))
    end

    -- Also probe raw bagIDs -3..16 in case WoW: Forever exposes extra bank containers not in GetBankContainers()
    local rawProbe = {}
    for _, bid in ipairs({ -3, -2, -1, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 }) do
        local nsSlots = ns.Api.GetContainerNumSlots(bid)
        if nsSlots and nsSlots > 0 then
            local used = 0
            for s = 1, nsSlots do
                if ns.Api.GetContainerItemID(bid, s) then used = used + 1 end
            end
            local _, bType = ns.Api.GetContainerNumFreeSlots(bid)
            table.insert(rawProbe, string.format("id%d=%d/%d(t%d)", bid, used, nsSlots, bType or 0))
        end
    end
    Emit("RawBagProbe: %s", #rawProbe > 0 and table.concat(rawProbe, ", ") or "(none)")

    local common = {}
    for itemID, bList in pairs(bSim.existingByItem) do
        if pSim.existingByItem[itemID] then
            table.insert(common, { itemID = itemID, pKeys = pSim.existingByItem[itemID], bKeys = bList })
        end
    end
    Emit("Common itemIDs: %d", #common)
    for i = 1, math.min(#common, 8) do
        local entry = common[i]
        local pFirst = entry.pKeys[1] and entry.pKeys[1].key or "?"
        local bFirst = entry.bKeys[1] and entry.bKeys[1].key or "?"
        local bFirstSim = bSim.byKey[bFirst]
        local pFirstSim = pSim.byKey[pFirst]
        local fitBank = bFirstSim and ns.Api.CanItemFitInBag(entry.itemID, bFirstSim.bagType) or false
        local fitBag = pFirstSim and ns.Api.CanItemFitInBag(entry.itemID, pFirstSim.bagType) or false
        local pin = ns.PositionLock and ns.PositionLock.GetPinForItem(entry.itemID)
        local meta = ns.Api.GetItemNameAndLink(entry.itemID)
        Emit("  #%d %s (id=%d) p=%s b=%s fitBank=%s fitBag=%s pin=%s",
            i, meta.name, entry.itemID, pFirst, bFirst, tostring(fitBank), tostring(fitBag), tostring(pin and pin.container or "none"))
    end

    if bankOpen then
        local _, toMatch = BankMove.ScanMoveTo("ALL", "MATCH", "ALL")
        local _, fromMatch = BankMove.ScanMoveFrom("ALL", "MATCH", "ALL")
        local _, toAll = BankMove.ScanMoveTo("ALL", "ALL_ITEMS", "ALL")
        local _, fromAll = BankMove.ScanMoveFrom("ALL", "ALL_ITEMS", "ALL")
        local _, toCur = BankMove.ScanMoveTo()
        local _, fromCur = BankMove.ScanMoveFrom()
        Emit(
            "Scans: CUR(to=%d skip=%d from=%d) | ALL+MATCH(to=%d skip=%d from=%d) | ALL+ALL_ITEMS(to=%d skip=%d from=%d)",
            toCur.count, toCur.skippedCount, fromCur.count,
            toMatch.count, toMatch.skippedCount, fromMatch.count,
            toAll.count, toAll.skippedCount, fromAll.count
        )
        if toMatch.skipped and #toMatch.skipped > 0 then
            for i = 1, math.min(#toMatch.skipped, 5) do
                local sk = toMatch.skipped[i]
                Emit("  SkippedMatchTo #%d: id=%s target=%s reason=%s", i, tostring(sk.itemID), tostring(sk.desiredTarget), tostring(sk.reason))
            end
        end
    end

    ns.Print(ns.L.DEBUG_LOG_SAVED_HINT)
end
