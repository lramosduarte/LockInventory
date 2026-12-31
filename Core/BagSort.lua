local _, ns = ...

-- Bag and bank sorter that returns pinned items to their slots and sorts everything else around them.
-- Locks only protect items from being sold or destroyed, so locked items are sorted like any other.
-- Blizzard's C_Container.SortBags() takes no slot filter, so pinned slots can only be
-- kept in place by planning and performing the moves ourselves.
local BagSort = {}
ns.BagSort = BagSort

BagSort.isSorting = false
BagSort._moveDelay = 0.05
BagSort._batchSize = 6 -- max disjoint moves dispatched per tick (fast & safe under server throttle)
BagSort._maxRetriesPerOp = 60 -- ~3s waiting for the server to settle a slot
BagSort._maxReplans = 5
BagSort._onWake = nil
BagSort._watchedSlots = nil
BagSort._wakeScheduled = false
BagSort._inFlight = {} -- slots touched by the last sort; may still be locked by the server when it stops early

local CATEGORY_ORDER = {}
for i, cat in ipairs(ns.Constants.BUILTIN_CATEGORIES) do
    CATEGORY_ORDER[cat.key] = i
end

local ESSENTIAL_ITEMS = {}
for _, id in ipairs(ns.Constants.DEFAULT_ESSENTIAL_ITEM_IDS) do
    ESSENTIAL_ITEMS[id] = true
end

local MESSAGES = {
    BAG = { done = "SORT_DONE", none = "SORT_NONE", combat = "SORT_COMBAT", stopped = "SORT_STOPPED" },
    BANK = { done = "BANK_SORT_DONE", none = "BANK_SORT_NONE", combat = "BANK_SORT_COMBAT", stopped = "BANK_SORT_STOPPED" },
}

-- The bags a sort works on, in slot order. The bank is the character's own, never the Warband bank.
-- skipBags: optional [bagID] = true for bags that refused an item during this sort
local function GetSortContainers(scope, skipBags)
    local list = {}
    if scope == "BANK" then
        for _, c in ipairs(ns.Api.GetBankContainers()) do
            if c.purchased and c.equipped and c.numSlots > 0 and not c.isReagentBag
                and not ns.Api.IsBagAutoSortDisabled(c.bagID) and not (skipBags and skipBags[c.bagID]) then
                table.insert(list, c)
            end
        end
        return list
    end
    for _, c in ipairs(ns.Api.GetPlayerBagContainers()) do
        -- The Reagent Bag is left alone: the client can refuse items that look like reagents, which
        -- would make the sort retry the same move until it gives up
        if c.numSlots > 0 and not ns.Api.IsReagentBag(c.bagID) and not ns.Api.IsBagAutoSortDisabled(c.bagID)
            and not (skipBags and skipBags[c.bagID]) then
            table.insert(list, c)
        end
    end
    return list
end

-- Pinned slots stay reserved even when empty (Ghost Pins). The temporary unlock does not release them.
local function GetPinID(bag, slot)
    return ns.PositionLock and (ns.PositionLock.GetPinAtSlot(bag, slot)) or nil
end

-- True when the slot takes no part in the ordering. A pinned slot can still get its own item back.
local function IsSlotHeld(bag, slot, info)
    if GetPinID(bag, slot) then
        return true
    end
    if not info or not info.itemID then
        return false
    end
    return info.isLocked == true -- server-locked (in a trade, mail, etc.)
end

-- 0: normal item, 1: grey item, 2: Auto-Sell list item. Ranks above 0 go to the last slots
-- only when sortSellLast is enabled, and never in the bank, where nothing is sold.
-- Judged per item, not per slot, so rank stays stable.
-- Follows the same rules as Protection.GetAutoSellAmount.
local function GetSellRank(info, quality, sellPrice, isQuest, sellRankCache, scope)
    if scope ~= "BAG" or not ns.db.settings.sortSellLast then
        return 0
    end
    if info.hasNoValue then
        return 0
    end
    -- nil until the client has cached the item
    if sellPrice ~= nil and sellPrice <= 0 then
        return 0
    end
    local cacheKey = tostring(info.hyperlink or info.itemID)
        .. "\0" .. tostring(quality)
        .. "\0" .. tostring(isQuest == true)
    local cached = sellRankCache and sellRankCache[cacheKey]
    if cached ~= nil then
        return cached
    end

    local rank = 0
    local listed = ns.Database.IsInAutoSellList(info.itemID)
    if listed or (ns.db.settings.sellGreyItems and quality == 0) then
        if ns.Protection.GetItemPolicy(nil, nil, info.itemID, info.hyperlink).mode ~= "FULL" then
            -- Without a slot, the policy finds quest items by class only; this flag also belongs to the item
            if not (ns.db.settings.protectQuestItems and isQuest) then
                rank = listed and 2 or 1
            end
        end
    end
    if sellRankCache then
        sellRankCache[cacheKey] = rank
    end
    return rank
end

local function BuildStack(bag, slot, info, itemDetailsCache, sellRankCache, scope)
    local count = info.stackCount or 1
    local metaKey = info.hyperlink or info.itemID
    local meta = itemDetailsCache[metaKey]
    if not meta then
        meta = ns.Api.GetItemSortDetails(info.itemID, info.hyperlink)
        itemDetailsCache[metaKey] = meta
    end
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
        expacID = meta.expacID or 0,
        quality = quality or 0,
        isJunk = (quality == 0),
        isQuest = isQuest,
        isCraftingReagent = meta.isCraftingReagent == true,
        sellRank = GetSellRank(info, quality, meta.sellPrice, isQuest, sellRankCache, scope),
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

local function StackSig(stack)
    if not stack then
        return ""
    end
    return stack.mergeKey .. "\0" .. tostring(stack.count)
end

-- Bags that accept the same items form one group; items are only swapped within a group,
-- so an item can never be sent to a bag that rejects it.
local function GetGroupKeyAndKind(container)
    local bagType = container.bagType or 0
    if bagType ~= 0 then
        return bagType, "SPECIALTY"
    end
    return 0, "GENERAL"
end

local function StackMatchesBagFlags(stack, flags, currentExpac)
    if not flags then
        return false
    end
    if flags.hasExpansionFilter then
        local expac = stack.expacID or 0
        local isCurrent = (expac >= (currentExpac or 0))
        local expMatch = (flags.expansionCurrent and isCurrent)
            or (flags.expansionLegacy and not isCurrent)
        if not expMatch then
            return false
        end
        if not flags.hasClassFilter then
            if stack.sellRank > 0 then
                return false
            end
            return true
        end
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
    if flags.reagents and (stack.isCraftingReagent or stack.classID == 5) then
        return true
    end
    if flags.tradeGoods and (stack.classID == 7 or stack.classID == 5 or stack.isCraftingReagent) then
        return true
    end
    return false
end

local function AssignTargets(cells, want, hasBagFlags, currentExpac)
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

    -- Fill Blizzard priority-flagged bags first with matching items (O(N) monotonic cursor per bag flags)
    local freePriority = {}
    local cursorByFlags = {}
    local wantCount = #want
    for _, cellIdx in ipairs(priorityCells) do
        local flags = cells[cellIdx].bagFlags
        local wIdx = cursorByFlags[flags] or 1
        local matchedIdx
        while wIdx <= wantCount do
            if not assigned[wIdx] and StackMatchesBagFlags(want[wIdx], flags, currentExpac) then
                matchedIdx = wIdx
                cursorByFlags[flags] = wIdx + 1
                break
            end
            wIdx = wIdx + 1
        end
        if matchedIdx then
            target[cellIdx] = want[matchedIdx]
            assigned[matchedIdx] = true
        else
            cursorByFlags[flags] = wantCount + 1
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

    -- Remaining items fill unfiltered bags first; keep sell items out of unused category bags when normal bags fit
    if #remNormal + #remSell <= #normalCells then
        for i, stack in ipairs(remNormal) do
            target[normalCells[i]] = stack
        end
        local sellBase = #normalCells - #remSell
        for i, stack in ipairs(remSell) do
            target[normalCells[sellBase + i]] = stack
        end
        return target
    end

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

-- O(N) permutation planner using 2-involution cycle decomposition:
-- every cycle of length L decomposes into at most 2 waves of completely disjoint swaps
-- with the exact minimum L - 1 moves (and duplicate-stack cycle splitting reduces moves further).
local function PlanGroupSwaps(cells, target, addOpFn)
    local curSig, wantSig = {}, {}
    local unsolved = {}
    for i = 1, #cells do
        local cs = StackSig(cells[i].stack)
        local ws = StackSig(target[i])
        curSig[i] = cs
        wantSig[i] = ws
        if cs ~= ws then
            table.insert(unsolved, i)
        end
    end
    if #unsolved == 0 then
        return
    end

    -- 1. Match 2-cycles first (1 swap solves 2 slots in wave 1)
    local pairQueues = {}
    for _, i in ipairs(unsolved) do
        local key = curSig[i] .. "\1" .. wantSig[i]
        local q = pairQueues[key]
        if not q then
            q = {}
            pairQueues[key] = q
        end
        table.insert(q, i)
    end

    local matched = {}
    local srcFor = {}
    for _, i in ipairs(unsolved) do
        if not matched[i] then
            local revKey = wantSig[i] .. "\1" .. curSig[i]
            local q = pairQueues[revKey]
            if q then
                while #q > 0 do
                    local j = table.remove(q)
                    if j ~= i and not matched[j] then
                        matched[i] = true
                        matched[j] = true
                        srcFor[i] = j
                        srcFor[j] = i
                        break
                    end
                end
            end
        end
    end

    -- 2. Match remaining slots into a bijection
    local availByCur = {}
    for _, i in ipairs(unsolved) do
        if not matched[i] then
            local q = availByCur[curSig[i]]
            if not q then
                q = {}
                availByCur[curSig[i]] = q
            end
            table.insert(q, i)
        end
    end
    for _, i in ipairs(unsolved) do
        if not matched[i] then
            local q = availByCur[wantSig[i]]
            srcFor[i] = table.remove(q)
        end
    end

    -- 3. Extract cycles and split any cycle that contains duplicate signatures (incl. empty slots),
    -- guaranteeing every cycle has strictly distinct curSigs (at most one empty slot per cycle).
    local visited = {}
    local wave1, wave2 = {}, {}

    local function EmitCycle(cyc)
        local L = #cyc
        if L < 2 then
            return
        end
        local half1 = math.floor(L / 2)
        for p = 1, half1 do
            table.insert(wave1, { cyc[p], cyc[L + 1 - p] })
        end
        local half2 = math.floor((L - 1) / 2)
        for p = 1, half2 do
            table.insert(wave2, { cyc[p], cyc[L - p] })
        end
    end

    for _, start in ipairs(unsolved) do
        if not visited[start] then
            local raw = {}
            local cur = start
            while cur and not visited[cur] do
                visited[cur] = true
                table.insert(raw, cur)
                cur = srcFor[cur]
            end
            if #raw >= 2 then
                local stk = {}
                local posInStk = {}
                for _, u in ipairs(raw) do
                    local sig = curSig[u]
                    local prevPos = posInStk[sig]
                    if prevPos then
                        local sub = {}
                        for k = prevPos, #stk do
                            local node = stk[k]
                            table.insert(sub, node)
                            posInStk[curSig[node]] = nil
                        end
                        for k = #stk, prevPos, -1 do
                            stk[k] = nil
                        end
                        EmitCycle(sub)
                        table.insert(stk, u)
                        posInStk[sig] = #stk
                    else
                        table.insert(stk, u)
                        posInStk[sig] = #stk
                    end
                end
                EmitCycle(stk)
            end
        end
    end

    -- 4. Emit all wave 1 swaps, then all wave 2 swaps (non-empty slot is always src)
    local function ApplyWave(wave)
        for k = 1, #wave do
            local u, v = wave[k][1], wave[k][2]
            local cellU, cellV = cells[u], cells[v]
            if cellU.stack == nil then
                addOpFn(cellV, cellU)
            else
                addOpFn(cellU, cellV)
            end
            cellU.stack, cellV.stack = cellV.stack, cellU.stack
        end
    end
    ApplyWave(wave1)
    ApplyWave(wave2)
end

-- Plan the moves that send misplaced pinned items back to their slots, before the rest is sorted.
-- cells: every slot of the bags being sorted, held ones included, in bag order
local function PlanPinReturns(cells, addOpFn)
    if not ns.PositionLock then
        return
    end

    local function FindSource(itemID)
        local best
        for _, cell in ipairs(cells) do
            if cell.stack and cell.stack.itemID == itemID and not cell.frozen
                and (not best or cell.stack.count > best.stack.count) then
                best = cell
            end
        end
        return best
    end

    local function FindFreeCell(itemID)
        for _, cell in ipairs(cells) do
            if not cell.stack and not cell.frozen and not cell.pinItemID
                and ns.Api.CanItemFitInBag(itemID, cell.bagType) then
                return cell
            end
        end
        return nil
    end

    local pending = {} -- pinned cells still without their item
    for _, cell in ipairs(cells) do
        if cell.pinItemID and not (cell.stack and cell.stack.itemID == cell.pinItemID) then
            pending[cell.pinItemID] = cell
        end
    end

    for _, dst in ipairs(cells) do
        local itemID = dst.pinItemID
        if itemID and pending[itemID] then
            pending[itemID] = nil
            local src = FindSource(itemID)
            if src and not dst.frozen and ns.Api.CanItemFitInBag(itemID, dst.bagType) then
                local occupant = dst.stack
                local canMove = true
                if occupant then
                    -- Swap, unless that puts the occupant in a bag that rejects it or in a slot that stays
                    -- reserved for another item. A slot whose own item is about to return is fine.
                    local reservedFor = src.pinItemID
                    local canSwap = ns.Api.CanItemFitInBag(occupant.itemID, src.bagType)
                        and (not reservedFor or reservedFor == occupant.itemID
                            or (pending[reservedFor] ~= nil and FindSource(reservedFor) ~= nil))
                    if not canSwap then
                        local free = FindFreeCell(occupant.itemID)
                        canMove = free ~= nil
                        if free then
                            addOpFn(dst, free)
                            free.stack, dst.stack = occupant, nil
                        end
                    end
                end
                if canMove then
                    addOpFn(src, dst)
                    src.stack, dst.stack = dst.stack, src.stack
                end
            end
        end
    end
end

-- Build the ordered list of moves that returns pinned items and sorts all free-to-move slots.
-- held: optional [slotKey] = true table; slots in it stay held, and newly held slots are added,
-- so a slot that was locked when the sort began stays put across replans.
-- scope: "BAG" (default) | "BANK"
function BagSort.BuildPlan(held, scope, skipBags)
    held = held or {}
    scope = scope or "BAG"
    local ops = {}
    local itemDetailsCache = {}
    local sellRankCache = {}
    local groups, groupByKey = {}, {}
    local allCells = {}
    local containers = GetSortContainers(scope, skipBags)
    local currentExpac = ns.Api.GetExpansionLevel()

    -- Always from the first backpack slot to the last bag slot, the order the combined bag window shows.
    -- The client's GetSortBagsRightToLeft option is not followed: it would put items to sell first.
    for _, c in ipairs(containers) do
        local key, kind = GetGroupKeyAndKind(c)
        local bagFlags = (kind == "GENERAL") and ns.Api.GetBagPriorityFlags(c.bagID) or nil

        for slot = 1, c.numSlots do
            local slotKey = ns.Api.SlotKey(c.bagID, slot)
            local info = ns.Api.GetContainerItemInfo(c.bagID, slot)
            if not held[slotKey] and IsSlotHeld(c.bagID, slot, info) then
                held[slotKey] = true
            end
            local pinItemID = GetPinID(c.bagID, slot)
            local cell = {
                bag = c.bagID,
                slot = slot,
                bagType = c.bagType or 0,
                bagFlags = bagFlags,
                pinItemID = pinItemID,
                -- Locked by the server now, or when the sort began
                frozen = (info and info.isLocked == true) or (held[slotKey] and not pinItemID) or false,
                stack = info and info.itemID and BuildStack(c.bagID, slot, info, itemDetailsCache, sellRankCache, scope) or nil,
            }
            table.insert(allCells, cell)
            if not held[slotKey] then
                local group = groupByKey[key]
                if not group then
                    group = {
                        key = key,
                        kind = kind,
                        hasBagFlags = false,
                        cells = {},
                    }
                    groupByKey[key] = group
                    table.insert(groups, group)
                end
                if bagFlags then
                    group.hasBagFlags = true
                end
                table.insert(group.cells, cell)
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
            -- Set only when returning pinned items; no other move touches a pinned slot
            srcPinID = src.pinItemID, dstPinID = dst.pinItemID,
        })
    end

    PlanPinReturns(allCells, AddOp)

    -- 1. Merge partial stacks, filling specialty bags first, then general bags.
    -- Items to sell fill general bags first, so they leave specialty bags.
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
    CollectPartials("GENERAL", false)
    CollectPartials("GENERAL", true)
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

    -- 2. Move matching items into free slots of profession bags (Herb, Enchanting, Mining, etc.).
    -- Positions existing items in dstGroup first so incoming items land directly in their final slots.
    local function FillSpecialGroup(dstGroup, srcGroup)
        local emptyCount = 0
        local existing = {}
        for _, dst in ipairs(dstGroup.cells) do
            if dst.stack then
                table.insert(existing, dst.stack)
            else
                emptyCount = emptyCount + 1
            end
        end
        if emptyCount == 0 then
            return
        end
        local candidates = {}
        for _, src in ipairs(srcGroup.cells) do
            if src.stack and src.stack.sellRank == 0 and ns.Api.CanItemFitInBag(src.stack.itemID, dstGroup.key) then
                table.insert(candidates, src)
            end
        end
        if #candidates == 0 then
            return
        end
        table.sort(candidates, function(a, b)
            return StackBefore(a.stack, b.stack)
        end)
        local limit = math.min(emptyCount, #candidates)

        local want = {}
        for i = 1, #existing do
            want[i] = existing[i]
        end
        for i = 1, limit do
            want[#existing + i] = candidates[i].stack
        end
        table.sort(want, StackBefore)
        local finalTarget = AssignTargets(dstGroup.cells, want, dstGroup.hasBagFlags, currentExpac)

        local existingCountBySig = {}
        for i = 1, #existing do
            local sig = StackSig(existing[i])
            existingCountBySig[sig] = (existingCountBySig[sig] or 0) + 1
        end

        local partialTarget = {}
        local claimed = {}
        for i = 1, #dstGroup.cells do
            local t = finalTarget[i]
            if t and SameStack(dstGroup.cells[i].stack, t) then
                local sig = StackSig(t)
                if (existingCountBySig[sig] or 0) > 0 then
                    existingCountBySig[sig] = existingCountBySig[sig] - 1
                    partialTarget[i] = t
                    claimed[i] = true
                end
            end
        end

        local incomingBySig = {}
        for i = 1, #dstGroup.cells do
            local t = finalTarget[i]
            if t and not claimed[i] then
                local sig = StackSig(t)
                if (existingCountBySig[sig] or 0) > 0 then
                    existingCountBySig[sig] = existingCountBySig[sig] - 1
                    partialTarget[i] = t
                    claimed[i] = true
                else
                    local list = incomingBySig[sig]
                    if not list then
                        list = {}
                        incomingBySig[sig] = list
                    end
                    table.insert(list, i)
                end
            end
        end

        -- Position existing items first, vacating exact target slots for incoming items
        PlanGroupSwaps(dstGroup.cells, partialTarget, AddOp)

        -- Move incoming items straight into their final sorted slots (disjoint, 1 move each)
        for i = 1, limit do
            local src = candidates[i]
            local sig = StackSig(src.stack)
            local list = incomingBySig[sig]
            local dstIdx = list and table.remove(list, 1)
            local dst = dstGroup.cells[dstIdx]
            AddOp(src, dst)
            dst.stack, src.stack = src.stack, nil
        end
    end

    local general = groupByKey[0]
    if general then
        for _, group in ipairs(groups) do
            if group.kind == "SPECIALTY" then
                FillSpecialGroup(group, general)
            end
        end
    end

    -- 3. Sort each group in at most 2 parallel swap waves
    for _, group in ipairs(groups) do
        local cells = group.cells
        local want = {}
        for _, cell in ipairs(cells) do
            if cell.stack then
                table.insert(want, cell.stack)
            end
        end
        table.sort(want, StackBefore)
        local target = AssignTargets(cells, want, group.hasBagFlags, currentExpac)
        PlanGroupSwaps(cells, target, AddOp)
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

local function BuildBagSizesCache(scope)
    local list = {}
    for _, c in ipairs(GetSortContainers(scope)) do
        table.insert(list, { bagID = c.bagID, numSlots = c.numSlots })
    end
    return list
end

-- True while the server is still settling a slot the sorter may move.
-- Checks in-flight slots first in O(batchSize), then falls back to cached bag bounds (no GetBagName/allocs).
local function HasPendingSlots(held, inFlight, bagSizesCache)
    if inFlight then
        for key, pos in pairs(inFlight) do
            local info = ns.Api.GetContainerItemInfo(pos.bag, pos.slot)
            if info and info.isLocked then
                return true
            end
            inFlight[key] = nil
        end
    end
    for i = 1, #bagSizesCache do
        local c = bagSizesCache[i]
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

-- True when no sort is running and the server has finished the moves of the last one
function BagSort.IsSettled()
    if BagSort.isSorting then
        return false
    end
    for _, pos in pairs(BagSort._inFlight) do
        local info = ns.Api.GetContainerItemInfo(pos.bag, pos.slot)
        if info and info.isLocked then
            return false
        end
    end
    return true
end

local function TriggerEventWake()
    if not BagSort.isSorting or not BagSort._onWake or BagSort._wakeScheduled then
        return
    end
    BagSort._wakeScheduled = true
    ns.Api.After(0, function()
        BagSort._wakeScheduled = false
        if BagSort.isSorting and BagSort._onWake then
            BagSort._onWake()
        end
    end)
end

-- Called from Bootstrap on ITEM_LOCK_CHANGED to resume immediately when watched slots unlock
function BagSort.OnItemLockChanged(bag, slot)
    if not BagSort.isSorting or not BagSort._onWake then
        return
    end
    if bag ~= nil and slot ~= nil then
        local info = ns.Api.GetContainerItemInfo(bag, slot)
        if info and info.isLocked then
            return -- lock acquired, wait for unlock
        end
    end
    local watched = BagSort._watchedSlots
    if watched then
        if bag ~= nil and slot ~= nil then
            local key = ns.Api.SlotKey(bag, slot)
            if not watched[key] then
                return
            end
            watched[key] = nil
        end
        for wKey, pos in pairs(watched) do
            local wInfo = ns.Api.GetContainerItemInfo(pos.bag, pos.slot)
            if not (wInfo and wInfo.isLocked) then
                watched[wKey] = nil
            end
        end
        if next(watched) ~= nil then
            return -- still waiting on another locked slot in this wave
        end
    end
    TriggerEventWake()
end

-- Called from Bootstrap on BAG_UPDATE_DELAYED when a mismatch/settle event arrives
function BagSort.OnBagUpdate()
    if not BagSort.isSorting or not BagSort._onWake then
        return
    end
    local watched = BagSort._watchedSlots
    if watched then
        for key, pos in pairs(watched) do
            local info = ns.Api.GetContainerItemInfo(pos.bag, pos.slot)
            if info and info.isLocked then
                return
            end
            watched[key] = nil
        end
    end
    TriggerEventWake()
end

-- scope: "BAG" (default) | "BANK"
-- skipTransfer: set when the transfer from the other side has just run
-- Returns (started: boolean, moves: number)
function BagSort.Sort(scope, skipTransfer)
    if not ns.db then
        return false, 0
    end
    scope = scope or "BAG"
    local msg = MESSAGES[scope]
    if scope == "BANK" and not ns.Api.IsBankOpen() then
        ns.Warn(ns.L.BANK_NOT_OPEN)
        return false, 0
    end
    if ns.Api.IsInCombat() then
        ns.Warn(ns.L[msg.combat])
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

    -- With the bank open, items found in both places first come to the side being sorted
    if not skipTransfer and ns.BankMove and ns.Api.IsBankOpen() and not ns.Api.IsWarbandBankShown() then
        local bags = {}
        for _, side in ipairs({ "BAG", "BANK" }) do
            for _, c in ipairs(GetSortContainers(side)) do
                bags[c.bagID] = true
            end
        end
        local direction = scope == "BANK" and "TO_BANK" or "FROM_BANK"
        local moving = ns.BankMove.MoveMatchesForSort(direction, bags, function(interrupted)
            if not interrupted then
                BagSort.Sort(scope, true)
            end
        end)
        if moving then
            return true, 0
        end
    end

    local ops, held = BagSort.BuildPlan(nil, scope)
    if #ops == 0 then
        ns.Print(ns.L[msg.none])
        return true, 0
    end

    BagSort.isSorting = true
    if ns.EquipmentSets then
        ns.EquipmentSets.MarkSlotsMoving()
    end
    local index, retries, replans, moves = 1, 0, 0, 0
    local stepToken = 0
    local inFlight = {}
    BagSort._inFlight = inFlight
    local bagSizesCache = BuildBagSizesCache(scope)
    local performed = {} -- moves already sent, to notice one the game undid or refused
    local refusedBags, refusedLink = {}, nil

    local function OpKey(op)
        return table.concat({ op.srcBag, op.srcSlot, op.srcItemID, op.srcCount, op.dstBag, op.dstSlot,
            op.dstItemID or 0, op.dstCount or 0 }, ":")
    end

    -- The game does not accept the item in that bag: leave the bag out, instead of trying again
    local function OnRefused(op)
        refusedBags[op.dstBag] = true
        refusedLink = refusedLink or ns.Api.GetItemNameAndLink(op.srcItemID).link
        ns.AppendLog("SORT", "Refused: item=%s %d:%d -> %d:%d", tostring(op.srcItemID), op.srcBag, op.srcSlot, op.dstBag, op.dstSlot)
    end

    local function ClearWatch()
        BagSort._onWake = nil
        BagSort._watchedSlots = nil
        BagSort._wakeScheduled = false
    end

    local function Finish(warning)
        stepToken = stepToken + 1
        ClearWatch()
        BagSort.isSorting = false
        if warning then
            ns.Warn(warning)
        else
            ns.Print(ns.L[msg.done], moves)
        end
        if refusedLink then
            ns.Warn(ns.L.SORT_REFUSED, refusedLink)
        end
        ns.Api.After(0, function()
            ns.FireCallback("BAGS_SORTED", moves)
        end)
    end

    local ProcessNext

    local function ScheduleFallback(delay, watched)
        stepToken = stepToken + 1
        local myToken = stepToken
        BagSort._watchedSlots = watched
        BagSort._onWake = function()
            if myToken ~= stepToken or not BagSort.isSorting then
                return
            end
            stepToken = stepToken + 1
            ClearWatch()
            ProcessNext()
        end
        ns.Api.After(delay, function()
            if myToken ~= stepToken or not BagSort.isSorting then
                return
            end
            stepToken = stepToken + 1
            ClearWatch()
            ProcessNext()
        end)
    end

    -- Plan again from the live bags; finishes when nothing is left to move
    local function Replan()
        if HasPendingSlots(held, inFlight, bagSizesCache) then
            retries = retries + 1
            if retries > BagSort._maxRetriesPerOp then
                return Finish(ns.L[msg.stopped])
            end
            local watched = next(inFlight) ~= nil and inFlight or nil
            ScheduleFallback(BagSort._moveDelay, watched)
            return
        end

        if ns.EquipmentSets and ns.EquipmentSets.RefreshIfDirty then
            ns.EquipmentSets.RefreshIfDirty()
        end
        bagSizesCache = BuildBagSizesCache(scope)
        ops = BagSort.BuildPlan(held, scope, refusedBags)
        index, retries = 1, 0
        if #ops == 0 then
            return Finish()
        end
        replans = replans + 1
        if replans > BagSort._maxReplans then
            return Finish(ns.L[msg.stopped])
        end
        ScheduleFallback(BagSort._moveDelay, nil)
    end

    ProcessNext = function()
        if ns.Api.IsInCombat() then
            return Finish(ns.L[msg.combat])
        end
        if ns.Api.IsSpellTargeting() or (scope == "BANK" and not ns.Api.IsBankOpen()) then
            return Finish(ns.L[msg.stopped])
        end
        if not ops[index] then
            return Replan() -- confirms the real result matches the plan
        end

        local batchCap = math.max(1, BagSort._batchSize or 1)
        local touched = {}
        local dispatched = 0
        local watchForNext = nil

        while dispatched < batchCap and ops[index] do
            local op = ops[index]
            local srcKey = ns.Api.SlotKey(op.srcBag, op.srcSlot)
            local dstKey = ns.Api.SlotKey(op.dstBag, op.dstSlot)

            -- Dependent op touches a slot already mutated in this wave; wait for server settle
            if touched[srcKey] or touched[dstKey] then
                watchForNext = {}
                if touched[srcKey] then
                    watchForNext[srcKey] = { bag = op.srcBag, slot = op.srcSlot }
                end
                if touched[dstKey] then
                    watchForNext[dstKey] = { bag = op.dstBag, slot = op.dstSlot }
                end
                break
            end

            -- A slot was pinned or unpinned after the plan was made
            if GetPinID(op.srcBag, op.srcSlot) ~= op.srcPinID or GetPinID(op.dstBag, op.dstSlot) ~= op.dstPinID then
                if dispatched > 0 then
                    break
                end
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
                if dispatched > 0 then
                    break
                end
                retries = retries + 1
                if waiting and retries > BagSort._maxRetriesPerOp then
                    return Finish(ns.L[msg.stopped])
                end
                -- Slots are settled but differ from the plan (looted, moved by hand...)
                if not waiting and retries > 10 then
                    return Replan()
                end
                local watch = nil
                if waiting then
                    watch = {}
                    if srcInfo and srcInfo.isLocked then
                        watch[srcKey] = { bag = op.srcBag, slot = op.srcSlot }
                    end
                    if dstInfo and dstInfo.isLocked then
                        watch[dstKey] = { bag = op.dstBag, slot = op.dstSlot }
                    end
                    if next(watch) == nil then
                        watch = nil
                    end
                end
                ScheduleFallback(BagSort._moveDelay, watch)
                return
            end

            -- Planned again from the same slots with the same items: it did not work the first time
            local opKey = OpKey(op)
            if performed[opKey] then
                if dispatched > 0 then
                    break
                end
                OnRefused(op)
                return Replan()
            end

            ns.Api.PickupContainerItem(op.srcBag, op.srcSlot)
            if ns.Api.GetCursorInfo() ~= nil then
                ns.Api.PickupContainerItem(op.dstBag, op.dstSlot)
                if ns.Api.GetCursorInfo() ~= nil then
                    ns.Api.ClearCursor()
                    OnRefused(op)
                    return Replan()
                end
                performed[opKey] = true
                touched[srcKey] = true
                touched[dstKey] = true
                inFlight[srcKey] = { bag = op.srcBag, slot = op.srcSlot }
                inFlight[dstKey] = { bag = op.dstBag, slot = op.dstSlot }
                moves = moves + 1
                index = index + 1
                retries = 0
                dispatched = dispatched + 1
            else
                if dispatched > 0 then
                    break
                end
                retries = retries + 1
                if retries > BagSort._maxRetriesPerOp then
                    return Finish(ns.L[msg.stopped])
                end
                ScheduleFallback(BagSort._moveDelay, nil)
                return
            end
        end

        if not watchForNext and next(inFlight) ~= nil then
            watchForNext = inFlight
        end
        ScheduleFallback(BagSort._moveDelay, watchForNext)
    end

    ProcessNext()
    return true, moves
end
