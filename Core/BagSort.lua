local _, ns = ...

-- Bag sorter that never touches locked or pinned slots.
-- Blizzard's C_Container.SortBags() takes no slot filter, so locked items can only be
-- kept in place by planning and performing the moves ourselves.
local BagSort = {}
ns.BagSort = BagSort

BagSort.isSorting = false
BagSort._moveDelay = 0.05
BagSort._maxRetriesPerOp = 60 -- ~3s waiting for the server to settle a slot
BagSort._maxReplans = 5

local CATEGORY_ORDER = {}
for i, cat in ipairs(ns.Constants.BUILTIN_CATEGORIES) do
    CATEGORY_ORDER[cat.key] = i
end

local ESSENTIAL_ITEMS = {}
for _, id in ipairs(ns.Constants.DEFAULT_ESSENTIAL_ITEM_IDS) do
    ESSENTIAL_ITEMS[id] = true
end

local function IsBypassed(reasonCode)
    return ns.Guards ~= nil and ns.Guards.IsReasonBypassed(reasonCode)
end

-- Pinned slots stay reserved even when empty (Ghost Pins)
local function IsPinHeld(bag, slot)
    return ns.PositionLock ~= nil and ns.PositionLock.GetPinAtSlot(bag, slot) ~= nil and not IsBypassed("MANUAL_LOCK")
end

-- True when the sorter must leave (bag, slot) exactly as it is
local function IsSlotHeld(bag, slot, info, planCache)
    if IsPinHeld(bag, slot) then
        return true
    end
    if not info or not info.itemID then
        return false
    end
    if info.isLocked then -- server-locked (in a trade, mail, etc.)
        return true
    end
    if ns.db.settings.sortKeepLocked then
        local isProt, reasonCode = ns.Protection.Evaluate(bag, slot, info.itemID, info.hyperlink, planCache)
        if isProt and not IsBypassed(reasonCode) then
            return true
        end
    end
    return false
end

-- 0: normal item, 1: grey item, 2: Auto-Sell list item. Ranks above 0 go to the last slots
-- only when sortSellLast is enabled. Judged per item, not per slot, so rank stays stable.
-- Follows the same rules as Protection.GetAutoSellAmount.
local function GetSellRank(bag, slot, info, quality, sellPrice)
    if not ns.db.settings.sortSellLast then
        return 0
    end
    local listed = ns.Database.IsInAutoSellList(info.itemID)
    if not listed and not (ns.db.settings.sellGreyItems and quality == 0) then
        return 0
    end
    if info.hasNoValue then
        return 0
    end
    -- nil until the client has cached the item
    if sellPrice ~= nil and sellPrice <= 0 then
        return 0
    end
    if ns.Protection.GetItemPolicy(nil, nil, info.itemID, info.hyperlink).mode == "FULL" then
        return 0 -- protection always wins over selling
    end
    -- Without a slot, the policy finds quest items by class only; this flag also belongs to the item
    if ns.db.settings.protectQuestItems and ns.Api.IsContainerQuestItem(bag, slot) then
        return 0
    end
    return listed and 2 or 1
end

local function BuildStack(bag, slot, info)
    local count = info.stackCount or 1
    local meta = ns.Api.GetItemSortDetails(info.itemID, info.hyperlink)
    local isQuest = (meta.classID == 12) or ns.Api.IsContainerQuestItem(bag, slot)
    local category
    if info.itemID == 6948 then
        category = 0 -- Hearthstone first, matching Blizzard
    elseif ESSENTIAL_ITEMS[info.itemID] then
        category = CATEGORY_ORDER["essentials"] or 1
    elseif isQuest then
        category = CATEGORY_ORDER["quest"] or 6
    else
        local catKey = ns.Constants.CLASS_ID_TO_CATEGORY[meta.classID or -1] or "misc"
        category = CATEGORY_ORDER[catKey] or 99
    end
    local quality = info.quality
    if quality == nil then
        quality = meta.quality
    end
    -- Stacks only merge when item, link and binding all match
    local mergeKey = tostring(info.itemID) .. "|" .. tostring(info.hyperlink) .. "|" .. tostring(info.isBound == true)
    return {
        itemID = info.itemID,
        hyperlink = info.hyperlink,
        count = count,
        maxStack = math.max(count, meta.maxStack or 1),
        mergeKey = mergeKey,
        category = category,
        classID = meta.classID or 99,
        subClassID = meta.subClassID or 0,
        equipLoc = meta.equipLoc or "",
        iLevel = meta.iLevel or 0,
        quality = quality or 0,
        isJunk = (quality == 0),
        isQuest = isQuest,
        isCraftingReagent = meta.isCraftingReagent == true,
        sellRank = GetSellRank(bag, slot, info, quality, meta.sellPrice),
        name = meta.name or "",
    }
end

local function StackBefore(a, b)
    if a.sellRank ~= b.sellRank then return a.sellRank < b.sellRank end
    if a.isJunk ~= b.isJunk then return not a.isJunk end
    if a.category ~= b.category then return a.category < b.category end
    if a.classID ~= b.classID then return a.classID < b.classID end
    if a.subClassID ~= b.subClassID then return a.subClassID < b.subClassID end
    if a.equipLoc ~= b.equipLoc then return a.equipLoc < b.equipLoc end
    if a.quality ~= b.quality then return a.quality > b.quality end
    if a.iLevel ~= b.iLevel then return a.iLevel > b.iLevel end
    if a.name ~= b.name then return a.name < b.name end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    if a.mergeKey ~= b.mergeKey then return a.mergeKey < b.mergeKey end
    return a.count > b.count
end

local function SameStack(a, b)
    if a == nil or b == nil then
        return a == b
    end
    return a.mergeKey == b.mergeKey and a.count == b.count
end

-- Bags that accept the same items form one group; items are only swapped within a group,
-- so an item can never be sent to a bag that rejects it.
local function GetGroupKeyAndKind(container)
    if ns.Api.IsReagentBag(container.bagID) then
        return "REAGENT", "REAGENT"
    end
    local bagType = container.bagType or 0
    if bagType ~= 0 then
        return bagType, "SPECIALTY"
    end
    return 0, "GENERAL"
end

local function StackMatchesBagFlags(stack, flags)
    if not flags then
        return false
    end
    if stack.sellRank > 0 then
        return flags.junk == true
    end
    if stack.isJunk then
        return flags.junk == true
    end
    if flags.quest and (stack.isQuest or stack.classID == 12) then
        return true
    end
    if flags.equipment and (stack.classID == 2 or stack.classID == 4) then
        return true
    end
    if flags.consumables and stack.classID == 0 then
        return true
    end
    if flags.tradeGoods and (stack.classID == 7 or stack.classID == 5 or stack.isCraftingReagent) then
        return true
    end
    return false
end

local function AssignTargets(cells, want, hasBagFlags)
    local target = {}
    if not hasBagFlags then
        for i, stack in ipairs(want) do
            target[stack.sellRank > 0 and (#cells - #want + i) or i] = stack
        end
        return target
    end

    local assigned = {}
    local priorityCells, normalCells = {}, {}
    for i, cell in ipairs(cells) do
        if cell.bagFlags then
            table.insert(priorityCells, i)
        else
            table.insert(normalCells, i)
        end
    end

    -- Fill Blizzard priority-flagged bags first with matching items
    local freePriority = {}
    for _, cellIdx in ipairs(priorityCells) do
        local flags = cells[cellIdx].bagFlags
        local matchedIdx
        for wIdx, stack in ipairs(want) do
            if not assigned[wIdx] and StackMatchesBagFlags(stack, flags) then
                matchedIdx = wIdx
                break
            end
        end
        if matchedIdx then
            target[cellIdx] = want[matchedIdx]
            assigned[matchedIdx] = true
        else
            table.insert(freePriority, cellIdx)
        end
    end

    local remNormal, remSell = {}, {}
    for wIdx, stack in ipairs(want) do
        if not assigned[wIdx] then
            if stack.sellRank > 0 then
                table.insert(remSell, stack)
            else
                table.insert(remNormal, stack)
            end
        end
    end

    -- Remaining items fill unfiltered bags first, overflowing into unused priority slots
    local pool = {}
    for _, cellIdx in ipairs(normalCells) do
        table.insert(pool, cellIdx)
    end
    for _, cellIdx in ipairs(freePriority) do
        table.insert(pool, cellIdx)
    end

    for i, stack in ipairs(remNormal) do
        target[pool[i]] = stack
    end
    local sellBase = #pool - #remSell
    for i, stack in ipairs(remSell) do
        target[pool[sellBase + i]] = stack
    end

    return target
end

-- Build the ordered list of moves that sorts all free-to-move slots.
-- held: optional [slotKey] = true table; slots in it stay held, and newly held slots are added,
-- so a slot that was locked when the sort began stays put across replans.
function BagSort.BuildPlan(held)
    held = held or {}
    local ops = {}
    local planCache = {}
    local groups, groupByKey = {}, {}
    local containers = ns.Api.GetPlayerBagContainers()
    local rightToLeft = ns.Api.GetSortBagsRightToLeft()

    local cStart = rightToLeft and #containers or 1
    local cEnd = rightToLeft and 1 or #containers
    local cStep = rightToLeft and -1 or 1

    for ci = cStart, cEnd, cStep do
        local c = containers[ci]
        if c and c.numSlots > 0 and not ns.Api.IsBagAutoSortDisabled(c.bagID) then
            local key, kind = GetGroupKeyAndKind(c)
            local bagFlags = (kind == "GENERAL") and ns.Api.GetBagPriorityFlags(c.bagID) or nil
            local sStart = rightToLeft and c.numSlots or 1
            local sEnd = rightToLeft and 1 or c.numSlots
            local sStep = rightToLeft and -1 or 1

            for slot = sStart, sEnd, sStep do
                local slotKey = ns.Api.SlotKey(c.bagID, slot)
                local info = ns.Api.GetContainerItemInfo(c.bagID, slot)
                if not held[slotKey] and IsSlotHeld(c.bagID, slot, info, planCache) then
                    held[slotKey] = true
                end
                if not held[slotKey] then
                    local group = groupByKey[key]
                    if not group then
                        group = {
                            key = key,
                            kind = kind,
                            bagType = c.bagType or 0,
                            hasBagFlags = false,
                            cells = {},
                        }
                        groupByKey[key] = group
                        table.insert(groups, group)
                    end
                    if bagFlags then
                        group.hasBagFlags = true
                    end
                    table.insert(group.cells, {
                        bag = c.bagID,
                        slot = slot,
                        bagFlags = bagFlags,
                        stack = info and info.itemID and BuildStack(c.bagID, slot, info) or nil,
                    })
                end
            end
        end
    end

    local function AddOp(src, dst)
        table.insert(ops, {
            srcBag = src.bag, srcSlot = src.slot,
            srcItemID = src.stack.itemID, srcCount = src.stack.count,
            dstBag = dst.bag, dstSlot = dst.slot,
            dstItemID = dst.stack and dst.stack.itemID or nil,
            dstCount = dst.stack and dst.stack.count or nil,
        })
    end

    -- 1. Merge partial stacks, filling specific specialty bags first, then Reagent Bag, then general bags.
    -- Items to sell fill general bags first, so they leave specialty/reagent bags.
    local partials, partialOrder = {}, {}
    local function CollectPartials(targetKind, wantSell)
        for _, group in ipairs(groups) do
            if group.kind == targetKind then
                for _, cell in ipairs(group.cells) do
                    local st = cell.stack
                    if st and st.count < st.maxStack and (st.sellRank > 0) == wantSell then
                        if not partials[st.mergeKey] then
                            partials[st.mergeKey] = {}
                            table.insert(partialOrder, st.mergeKey)
                        end
                        table.insert(partials[st.mergeKey], cell)
                    end
                end
            end
        end
    end
    CollectPartials("SPECIALTY", false)
    CollectPartials("REAGENT", false)
    CollectPartials("GENERAL", false)
    CollectPartials("GENERAL", true)
    CollectPartials("REAGENT", true)
    CollectPartials("SPECIALTY", true)
    for _, mergeKey in ipairs(partialOrder) do
        local cells = partials[mergeKey]
        local first, last = 1, #cells
        while first < last do
            local dst, src = cells[first], cells[last]
            AddOp(src, dst)
            local moved = math.min(src.stack.count, dst.stack.maxStack - dst.stack.count)
            dst.stack.count = dst.stack.count + moved
            src.stack.count = src.stack.count - moved
            if src.stack.count == 0 then
                src.stack = nil
                last = last - 1
            end
            if dst.stack.count >= dst.stack.maxStack then
                first = first + 1
            end
        end
    end

    -- 2. Move matching items into free specialty slots (profession bags first, then Reagent Bag).
    -- Items to sell (when sortSellLast is enabled) stay out so they end up in the last general slots.
    local function FillSpecialGroup(dstGroup, sourceGroups, canFitFn)
        local emptyDst = {}
        for _, dst in ipairs(dstGroup.cells) do
            if not dst.stack then
                table.insert(emptyDst, dst)
            end
        end
        if #emptyDst == 0 then
            return
        end
        local candidates = {}
        for _, srcGroup in ipairs(sourceGroups) do
            if srcGroup then
                for _, src in ipairs(srcGroup.cells) do
                    if src.stack and src.stack.sellRank == 0 and canFitFn(src.stack, dstGroup) then
                        table.insert(candidates, src)
                    end
                end
            end
        end
        if #candidates == 0 then
            return
        end
        table.sort(candidates, function(a, b)
            return StackBefore(a.stack, b.stack)
        end)
        local limit = math.min(#emptyDst, #candidates)
        for i = 1, limit do
            local src, dst = candidates[i], emptyDst[i]
            AddOp(src, dst)
            dst.stack, src.stack = src.stack, nil
        end
    end

    local general = groupByKey[0]
    local reagentGroup = groupByKey["REAGENT"]

    -- 2a. Specific profession bags (Herb, Enchanting, Mining, etc.) take priority over Reagent Bag
    for _, group in ipairs(groups) do
        if group.kind == "SPECIALTY" then
            FillSpecialGroup(group, { general, reagentGroup }, function(stack, dstGroup)
                return ns.Api.CanItemFitInBag(stack.itemID, dstGroup.key)
            end)
        end
    end

    -- 2b. Reagent Bag accepts crafting reagents (and any matching bagType bitmask) from general bags
    if reagentGroup and general then
        FillSpecialGroup(reagentGroup, { general }, function(stack, dstGroup)
            if stack.isCraftingReagent then
                return true
            end
            if dstGroup.bagType and dstGroup.bagType ~= 0 then
                return ns.Api.CanItemFitInBag(stack.itemID, dstGroup.bagType)
            end
            return false
        end)
    end

    -- 3. Sort each group: normal items fill its first free-to-move slots, sell items (if enabled) its last
    for _, group in ipairs(groups) do
        local cells = group.cells
        local want = {}
        for _, cell in ipairs(cells) do
            if cell.stack then
                table.insert(want, cell.stack)
            end
        end
        table.sort(want, StackBefore)
        local target = AssignTargets(cells, want, group.hasBagFlags)
        for i = 1, #cells do
            local dst = cells[i]
            if target[i] and not SameStack(dst.stack, target[i]) then
                local pick
                for j = 1, #cells do
                    if SameStack(cells[j].stack, target[i]) and not SameStack(cells[j].stack, target[j]) then
                        pick = pick or j
                        -- Prefer a swap that also puts the displaced stack where it belongs
                        if SameStack(dst.stack, target[j]) then
                            pick = j
                            break
                        end
                    end
                end
                local src = cells[pick]
                AddOp(src, dst)
                dst.stack, src.stack = src.stack, dst.stack
            end
        end
    end

    return ops, held
end

local function IsOtherMoveRunning()
    return (ns.AutoSell and ns.AutoSell.isSelling)
        or (ns.BankMove and ns.BankMove.isMoving)
        or (ns.PositionLock and ns.PositionLock.isFixing)
end

local function SlotMatches(info, itemID, count)
    if not itemID then
        return info == nil or info.itemID == nil
    end
    return info ~= nil and info.itemID == itemID and (info.stackCount or 1) == count
end

-- True while the server is still settling a slot the sorter may move
local function HasPendingSlots(held)
    for _, c in ipairs(ns.Api.GetPlayerBagContainers()) do
        for slot = 1, c.numSlots do
            if not held[ns.Api.SlotKey(c.bagID, slot)] then
                local info = ns.Api.GetContainerItemInfo(c.bagID, slot)
                if info and info.isLocked then
                    return true
                end
            end
        end
    end
    return false
end

-- Returns (started: boolean, moves: number)
function BagSort.Sort()
    if not ns.db then
        return false, 0
    end
    if ns.Api.IsInCombat() then
        ns.Warn(ns.L.SORT_COMBAT)
        return false, 0
    end
    -- Picking up an item while a spell awaits a target would cast it on that item (Disenchant!)
    if BagSort.isSorting or IsOtherMoveRunning() or ns.Api.GetCursorInfo() ~= nil or ns.Api.IsSpellTargeting() then
        ns.Warn(ns.L.SORT_BUSY)
        return false, 0
    end

    if ns.EquipmentSets then
        ns.EquipmentSets.Refresh()
    end
    if ns.PositionLock then
        ns.PositionLock.RebuildIndex()
    end

    local ops, held = BagSort.BuildPlan()
    if #ops == 0 then
        ns.Print(ns.L.SORT_NONE)
        return true, 0
    end

    BagSort.isSorting = true
    local index, retries, replans, moves = 1, 0, 0, 0

    local function Finish(warning)
        BagSort.isSorting = false
        if warning then
            ns.Warn(warning)
        else
            ns.Print(ns.L.SORT_DONE, moves)
        end
        ns.Api.After(0.15, function()
            ns.FireCallback("BAGS_SORTED", moves)
        end)
    end

    local ProcessNext

    -- Plan again from the live bags; finishes when nothing is left to move
    local function Replan()
        if HasPendingSlots(held) then
            retries = retries + 1
            if retries > BagSort._maxRetriesPerOp then
                return Finish(ns.L.SORT_STOPPED)
            end
        else
            ops = BagSort.BuildPlan(held)
            index, retries = 1, 0
            if #ops == 0 then
                return Finish()
            end
            replans = replans + 1
            if replans > BagSort._maxReplans then
                return Finish(ns.L.SORT_STOPPED)
            end
        end
        ns.Api.After(BagSort._moveDelay, ProcessNext)
    end

    ProcessNext = function()
        if ns.Api.IsInCombat() then
            return Finish(ns.L.SORT_COMBAT)
        end
        if ns.Api.IsSpellTargeting() then
            return Finish(ns.L.SORT_STOPPED)
        end
        local op = ops[index]
        if not op then
            return Replan() -- confirms the real result matches the plan
        end

        -- A slot was pinned after the plan was made
        if IsPinHeld(op.srcBag, op.srcSlot) or IsPinHeld(op.dstBag, op.dstSlot) then
            return Replan()
        end

        local srcInfo = ns.Api.GetContainerItemInfo(op.srcBag, op.srcSlot)
        local dstInfo = ns.Api.GetContainerItemInfo(op.dstBag, op.dstSlot)
        local waiting = ns.Api.GetCursorInfo() ~= nil
            or (srcInfo and srcInfo.isLocked)
            or (dstInfo and dstInfo.isLocked)
        local matches = SlotMatches(srcInfo, op.srcItemID, op.srcCount)
            and SlotMatches(dstInfo, op.dstItemID, op.dstCount)

        if waiting or not matches then
            retries = retries + 1
            if waiting and retries > BagSort._maxRetriesPerOp then
                return Finish(ns.L.SORT_STOPPED)
            end
            -- Slots are settled but differ from the plan (looted, moved by hand...)
            if not waiting and retries > 10 then
                return Replan()
            end
            ns.Api.After(BagSort._moveDelay, ProcessNext)
            return
        end

        ns.Api.PickupContainerItem(op.srcBag, op.srcSlot)
        if ns.Api.GetCursorInfo() ~= nil then
            ns.Api.PickupContainerItem(op.dstBag, op.dstSlot)
            if ns.Api.GetCursorInfo() ~= nil then
                ns.Api.ClearCursor()
            end
            moves = moves + 1
            index = index + 1
            retries = 0
        else
            retries = retries + 1
            if retries > BagSort._maxRetriesPerOp then
                return Finish(ns.L.SORT_STOPPED)
            end
        end
        ns.Api.After(BagSort._moveDelay, ProcessNext)
    end

    ProcessNext()
    return true, moves
end
