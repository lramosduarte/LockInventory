local _, ns = ...

local PositionLock = {}
ns.PositionLock = PositionLock

-- O(1) flat lookup tables keyed by integer SlotKey ((bag + 10) * 1000 + slot) and itemID
PositionLock._pinBySlotKey = {}
PositionLock._resolvedByItem = {}
PositionLock.isFixing = false
PositionLock._moveDelay = 0.08
PositionLock._worn = {}           -- [itemID] = true for items equipped at the last check
PositionLock._returning = {}      -- [itemID] = true for unequipped items still to go back to their pinned slot
PositionLock._returnDelay = 0.2
PositionLock._maxReturnTries = 25 -- ~5s for the bags to settle; Fix Pins still covers what is left
PositionLock._returnScheduled = false
PositionLock._wornBySlot = {}     -- [invSlot] = itemID at the last check
PositionLock._putOn = {}          -- [itemID] = true for pinned items just equipped
PositionLock._cameOff = {}        -- [itemID] = true for items just replaced or removed
PositionLock._handOverTries = 0
PositionLock._handOverScheduled = false

local function SlotKey(bag, slot)
    return (bag + 10) * 1000 + slot
end

local function ResolveFromEndBag(offset)
    offset = math.max(1, math.floor(tonumber(offset) or 1))
    local remaining = offset
    local maxBag = ns.Api.GetMaxBagIndex()
    for bag = maxBag, 0, -1 do
        local numSlots = ns.Api.GetContainerNumSlots(bag)
        if numSlots > 0 then
            if remaining <= numSlots then
                return bag, (numSlots - remaining + 1)
            end
            remaining = remaining - numSlots
        end
    end
    return nil, nil
end

local function ResolveFromEndBank(offset)
    if not ns.Api.IsBankOpen() then
        return nil, nil
    end
    offset = math.max(1, math.floor(tonumber(offset) or 1))
    local remaining = offset
    local containers = ns.Api.GetBankContainers()
    -- Walk backwards from last purchased/equipped bank bag down to main bank
    for i = #containers, 1, -1 do
        local c = containers[i]
        if c.purchased and c.equipped and c.numSlots > 0 then
            if remaining <= c.numSlots then
                return c.bagID, (c.numSlots - remaining + 1)
            end
            remaining = remaining - c.numSlots
        end
    end
    return nil, nil
end

local function ComputeFromEndOffset(container, targetBag, targetSlot)
    local offset = 0
    if container == "BANK" then
        local containers = ns.Api.GetBankContainers()
        for i = #containers, 1, -1 do
            local c = containers[i]
            if c.purchased and c.equipped and c.numSlots > 0 then
                for slot = c.numSlots, 1, -1 do
                    offset = offset + 1
                    if c.bagID == targetBag and slot == targetSlot then
                        return offset
                    end
                end
            end
        end
        return 1
    end

    local maxBag = ns.Api.GetMaxBagIndex()
    for bag = maxBag, 0, -1 do
        local numSlots = ns.Api.GetContainerNumSlots(bag)
        for slot = numSlots, 1, -1 do
            offset = offset + 1
            if bag == targetBag and slot == targetSlot then
                return offset
            end
        end
    end
    return 1
end

function PositionLock.RebuildIndex()
    local bySlot = {}
    local byItem = {}
    local pins = ns.Database and ns.Database.GetAllPinnedSlots() or {}
    local bankOpen = ns.Api.IsBankOpen()

    for itemID, pin in pairs(pins) do
        local container = pin.container == "BANK" and "BANK" or "BAG"
        local bag, slot = pin.bag, pin.slot
        if pin.fromEnd then
            if container == "BANK" then
                if bankOpen then
                    bag, slot = ResolveFromEndBank(pin.offset or 1)
                else
                    bag, slot = nil, nil
                end
            else
                bag, slot = ResolveFromEndBag(pin.offset or 1)
            end
        end

        local validSlot = false
        if bag ~= nil and slot ~= nil then
            if container == "BANK" then
                if bankOpen then
                    local numSlots = ns.Api.GetContainerNumSlots(bag)
                    validSlot = (numSlots > 0 and slot >= 1 and slot <= numSlots)
                end
            else
                local numSlots = ns.Api.GetContainerNumSlots(bag)
                validSlot = (numSlots > 0 and slot >= 1 and slot <= numSlots)
            end
        end

        local resolved = {
            itemID = itemID,
            container = container,
            bag = bag,
            slot = slot,
            slotKey = validSlot and SlotKey(bag, slot) or nil,
            fromEnd = pin.fromEnd == true,
            offset = pin.offset,
            valid = validSlot,
        }
        byItem[itemID] = resolved
        if validSlot and resolved.slotKey then
            bySlot[resolved.slotKey] = itemID
        end
    end

    PositionLock._pinBySlotKey = bySlot
    PositionLock._resolvedByItem = byItem
end

-- O(1) lookup: returns (itemID, resolvedPin) pinned to (bag, slot), or (nil, nil)
function PositionLock.GetPinAtSlot(bag, slot)
    if bag == nil or slot == nil then
        return nil, nil
    end
    local itemID = PositionLock._pinBySlotKey[SlotKey(bag, slot)]
    if not itemID then
        return nil, nil
    end
    return itemID, PositionLock._resolvedByItem[itemID]
end

-- O(1) lookup: returns resolvedPin for itemID, or nil
function PositionLock.GetPinForItem(itemID)
    if not itemID then
        return nil
    end
    return PositionLock._resolvedByItem[itemID]
end

-- O(1) reservation check: true when (bag, slot) is reserved by a different item's pin
function PositionLock.IsSlotReservedForOther(bag, slot, movingItemID)
    local pinnedItemID = PositionLock._pinBySlotKey[SlotKey(bag, slot)]
    return pinnedItemID ~= nil and pinnedItemID ~= movingItemID
end

function PositionLock.FormatPinShort(pin)
    if not pin then
        return "--"
    end
    if pin.fromEnd then
        local prefix = pin.container == "BANK" and (ns.L.PIN_BANK_END_SHORT or "BkE#") or (ns.L.PIN_END_SHORT or "End#")
        return prefix .. tostring(pin.offset or 1)
    end
    if pin.container == "BANK" then
        local bankIdx = ns.Api.GetBankBagIndexFromBagID(pin.bag)
        if bankIdx then
            return string.format("BB%d:#%d", bankIdx, pin.slot or 0)
        end
        return string.format("Bk:#%d", pin.slot or 0)
    end
    return string.format("B%d:#%d", pin.bag or 0, pin.slot or 0)
end

function PositionLock.FormatPinLong(pin)
    if not pin then
        return ""
    end
    if pin.fromEnd then
        if pin.container == "BANK" then
            return string.format(ns.L.PIN_LOC_BANK_END, pin.offset or 1)
        end
        return string.format(ns.L.PIN_LOC_BAG_END, pin.offset or 1)
    end
    if pin.container == "BANK" then
        local bankIdx = ns.Api.GetBankBagIndexFromBagID(pin.bag)
        if bankIdx then
            return string.format(ns.L.PIN_LOC_BANK_BAG, bankIdx, pin.slot or 0)
        end
        return string.format(ns.L.PIN_LOC_BANK_MAIN, pin.slot or 0)
    end
    return string.format(ns.L.PIN_LOC_BAG, pin.bag or 0, pin.slot or 0)
end

function PositionLock.PinSlot(bag, slot, fromEnd)
    if bag == nil or slot == nil then
        return false, "INVALID_SLOT"
    end
    if not ns.Api.IsPlayerBagID(bag) and not ns.Api.IsBankBagID(bag) then
        return false, "INVALID_SLOT" -- e.g. the Keyring
    end
    local itemID = ns.Api.GetContainerItemID(bag, slot)
    if not itemID then
        return false, "EMPTY_SLOT"
    end
    local container = ns.Api.IsBankBagID(bag) and "BANK" or "BAG"
    local offset = fromEnd and ComputeFromEndOffset(container, bag, slot) or nil
    local ok, pin = ns.Database.SetPinnedSlot(itemID, container, bag, slot, fromEnd, offset)
    return ok, pin, itemID
end

function PositionLock.UnpinItem(itemID)
    return ns.Database.ClearPinnedSlot(itemID)
end

function PositionLock.TogglePinAtSlot(bag, slot, fromEnd)
    if bag == nil or slot == nil then
        return nil
    end
    local existingPinItemID = PositionLock.GetPinAtSlot(bag, slot)
    local slotItemID = ns.Api.GetContainerItemID(bag, slot)

    -- Clicking an empty Ghost Pin slot or an already-pinned matching item unpins it
    if existingPinItemID and (not slotItemID or slotItemID == existingPinItemID) then
        ns.Database.ClearPinnedSlot(existingPinItemID)
        return false, existingPinItemID
    end

    if not slotItemID then
        return nil
    end

    local ok, pin = PositionLock.PinSlot(bag, slot, fromEnd)
    if ok then
        return true, slotItemID, pin
    end
    return nil
end

-- Find first occurrence of itemID in bags (or bank if open) and pin it
function PositionLock.PinItemFromCurrentLocation(itemID, fromEnd)
    itemID = ns.ExtractItemID(itemID)
    if not itemID then
        return false, "INVALID"
    end
    local maxBag = ns.Api.GetMaxBagIndex()
    for bag = 0, maxBag do
        local numSlots = ns.Api.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            if ns.Api.GetContainerItemID(bag, slot) == itemID then
                return PositionLock.PinSlot(bag, slot, fromEnd)
            end
        end
    end
    if ns.Api.IsBankOpen() then
        local containers = ns.Api.GetBankContainers()
        for _, c in ipairs(containers) do
            if c.purchased and c.equipped then
                for slot = 1, c.numSlots do
                    if ns.Api.GetContainerItemID(c.bagID, slot) == itemID then
                        return PositionLock.PinSlot(c.bagID, slot, fromEnd)
                    end
                end
            end
        end
    end
    return false, "NOT_FOUND"
end

local function BuildContainerItemIndex(container)
    local index = {} -- [itemID] = { { bag, slot, stackCount }, ... }
    if container == "BANK" then
        if not ns.Api.IsBankOpen() then
            return index
        end
        local containers = ns.Api.GetBankContainers()
        for _, c in ipairs(containers) do
            if c.purchased and c.equipped then
                for slot = 1, c.numSlots do
                    local info = ns.Api.GetContainerItemInfo(c.bagID, slot)
                    if info and info.itemID and not info.isLocked then
                        local list = index[info.itemID]
                        if not list then
                            list = {}
                            index[info.itemID] = list
                        end
                        table.insert(list, { bag = c.bagID, slot = slot, stackCount = info.stackCount or 1 })
                    end
                end
            end
        end
        return index
    end

    local maxBag = ns.Api.GetMaxBagIndex()
    for bag = 0, maxBag do
        local numSlots = ns.Api.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local info = ns.Api.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not info.isLocked then
                local list = index[info.itemID]
                if not list then
                    list = {}
                    index[info.itemID] = list
                end
                table.insert(list, { bag = bag, slot = slot, stackCount = info.stackCount or 1 })
            end
        end
    end
    return index
end

-- Fast O(K) check over pinned items only; builds container lookup lazily only if something is misplaced.
-- scope: "BAG" | "BANK" | "ALL"
function PositionLock.ScanMisplaced(scope)
    scope = scope and scope:upper() or "ALL"
    local bankOpen = ns.Api.IsBankOpen()
    local misplaced = {}
    local lazyIndex = {}

    for itemID, pin in pairs(PositionLock._resolvedByItem) do
        local matchScope = (scope == "ALL") or (pin.container == scope)
        if matchScope and pin.valid and pin.bag ~= nil and pin.slot ~= nil then
            if pin.container ~= "BANK" or bankOpen then
                local currentAtPin = ns.Api.GetContainerItemID(pin.bag, pin.slot)
                if currentAtPin ~= itemID then
                    local cIdx = lazyIndex[pin.container]
                    if not cIdx then
                        cIdx = BuildContainerItemIndex(pin.container)
                        lazyIndex[pin.container] = cIdx
                    end
                    local candidates = cIdx[itemID]
                    if candidates and #candidates > 0 then
                        -- Pick largest stack that isn't already at pin
                        local best = candidates[1]
                        for i = 2, #candidates do
                            if candidates[i].stackCount > best.stackCount then
                                best = candidates[i]
                            end
                        end
                        if best and (best.bag ~= pin.bag or best.slot ~= pin.slot) then
                            local meta = ns.Api.GetItemNameAndLink(itemID)
                            table.insert(misplaced, {
                                itemID = itemID,
                                name = meta.name,
                                link = meta.link,
                                container = pin.container,
                                fromBag = best.bag,
                                fromSlot = best.slot,
                                toBag = pin.bag,
                                toSlot = pin.slot,
                                occupantItemID = currentAtPin,
                            })
                        end
                    end
                end
            end
        end
    end

    table.sort(misplaced, function(a, b)
        if a.container ~= b.container then
            return a.container < b.container
        end
        if a.toBag ~= b.toBag then
            return a.toBag < b.toBag
        end
        return a.toSlot < b.toSlot
    end)

    return misplaced
end

function PositionLock.FixPins(scope)
    scope = scope and scope:upper() or "ALL"
    if ns.Api.IsInCombat() then
        ns.Warn(ns.L.PIN_FIX_COMBAT)
        return false, 0
    end
    if ns.BagSort and ns.BagSort.isSorting then
        ns.Warn(ns.L.SORT_BUSY)
        return false, 0
    end
    if PositionLock.isFixing then
        return false, 0
    end

    PositionLock.RebuildIndex()
    local moves = PositionLock.ScanMisplaced(scope)
    if #moves == 0 then
        ns.Print(ns.L.PIN_FIX_NONE)
        return true, 0
    end

    PositionLock.isFixing = true
    local index = 1
    local movedCount = 0

    local function Finish(interrupted)
        PositionLock.isFixing = false
        if interrupted then
            ns.Warn(ns.L.PIN_FIX_COMBAT)
        elseif movedCount > 0 then
            ns.Print(ns.L.PIN_FIX_DONE, movedCount)
        else
            ns.Print(ns.L.PIN_FIX_NONE)
        end
        ns.FireCallback("PINS_FIXED", movedCount)
        if ns.BagOverlays then
            ns.BagOverlays.ScheduleRefresh()
        end
        if ns.BankButton and ns.Api.IsBankOpen() then
            ns.BankButton.ScheduleUpdate(0.05)
        end
    end

    local function FindCurrentSlotForItem(container, itemID, skipBag, skipSlot)
        if container == "BANK" then
            if not ns.Api.IsBankOpen() then
                return nil, nil
            end
            local containers = ns.Api.GetBankContainers()
            for _, c in ipairs(containers) do
                if c.purchased and c.equipped then
                    for slot = 1, c.numSlots do
                        if c.bagID ~= skipBag or slot ~= skipSlot then
                            local info = ns.Api.GetContainerItemInfo(c.bagID, slot)
                            if info and info.itemID == itemID and not info.isLocked then
                                return c.bagID, slot
                            end
                        end
                    end
                end
            end
            return nil, nil
        end

        local maxBag = ns.Api.GetMaxBagIndex()
        for bag = 0, maxBag do
            local numSlots = ns.Api.GetContainerNumSlots(bag)
            for slot = 1, numSlots do
                if bag ~= skipBag or slot ~= skipSlot then
                    local info = ns.Api.GetContainerItemInfo(bag, slot)
                    if info and info.itemID == itemID and not info.isLocked then
                        return bag, slot
                    end
                end
            end
        end
        return nil, nil
    end

    local function ProcessNext()
        if ns.Api.IsInCombat() then
            Finish(true)
            return
        end
        local move = moves[index]
        if not move then
            Finish(false)
            return
        end
        index = index + 1

        if move.container == "BANK" and not ns.Api.IsBankOpen() then
            if moves[index] then
                ns.Api.After(PositionLock._moveDelay, ProcessNext)
            else
                Finish(false)
            end
            return
        end

        -- Skip if already placed at target slot (e.g., settled by a previous swap)
        local targetInfo = ns.Api.GetContainerItemInfo(move.toBag, move.toSlot)
        if not (targetInfo and targetInfo.itemID == move.itemID) and not (targetInfo and targetInfo.isLocked) then
            local srcBag, srcSlot = move.fromBag, move.fromSlot
            local srcInfo = ns.Api.GetContainerItemInfo(srcBag, srcSlot)
            if not (srcInfo and srcInfo.itemID == move.itemID and not srcInfo.isLocked) then
                srcBag, srcSlot = FindCurrentSlotForItem(move.container, move.itemID, move.toBag, move.toSlot)
            end
            if srcBag ~= nil and srcSlot ~= nil and ns.Api.GetCursorInfo() == nil then
                ns.Api.PickupContainerItem(srcBag, srcSlot)
                ns.Api.PickupContainerItem(move.toBag, move.toSlot)
                if ns.Api.GetCursorInfo() ~= nil then
                    ns.Api.ClearCursor()
                end
                movedCount = movedCount + 1
            end
        end

        if moves[index] then
            ns.Api.After(PositionLock._moveDelay, ProcessNext)
        else
            Finish(false)
        end
    end

    ProcessNext()
    return true, movedCount
end

-- True while a move could fail, or could disturb something the player or another mover is doing
local function IsReturnBlocked()
    return (ns.AutoSell and ns.AutoSell.isSelling)
        or (ns.BankMove and ns.BankMove.isMoving)
        or (ns.BagSort and ns.BagSort.isSorting)
        or PositionLock.isFixing
        or ns.Api.GetCursorInfo() ~= nil
        or ns.Api.IsSpellTargeting() -- a pickup would cast the spell on the item
end

local function ReturnUnequipped()
    PositionLock.RebuildIndex()
    for itemID in pairs(PositionLock._returning) do
        local pin = PositionLock._resolvedByItem[itemID]
        if PositionLock._worn[itemID] or not pin or not pin.valid or pin.container == "BANK"
            or ns.Api.GetContainerItemID(pin.bag, pin.slot) == itemID then
            PositionLock._returning[itemID] = nil
        end
    end
    if next(PositionLock._returning) == nil then
        return
    end

    for _, move in ipairs(PositionLock.ScanMisplaced("BAG")) do
        if PositionLock._returning[move.itemID] then
            local source = ns.Api.GetContainerItemInfo(move.fromBag, move.fromSlot)
            local target = ns.Api.GetContainerItemInfo(move.toBag, move.toSlot)
            -- An earlier move in this loop may have changed or locked either slot; the next try handles it
            if source and source.itemID == move.itemID and not source.isLocked and not (target and target.isLocked) then
                PositionLock.isFixing = true
                ns.Api.PickupContainerItem(move.fromBag, move.fromSlot)
                ns.Api.PickupContainerItem(move.toBag, move.toSlot)
                if ns.Api.GetCursorInfo() ~= nil then
                    ns.Api.ClearCursor()
                end
                PositionLock.isFixing = false
            end
        end
    end
end

local function ScheduleReturn(tries)
    if PositionLock._returnScheduled or next(PositionLock._returning) == nil then
        return
    end
    PositionLock._returnScheduled = true
    ns.Api.After(PositionLock._returnDelay, function()
        PositionLock._returnScheduled = false
        if ns.Api.IsInCombat() then
            return -- resumes on PLAYER_REGEN_ENABLED
        end
        if tries > PositionLock._maxReturnTries then
            PositionLock._returning = {}
            return
        end
        if not IsReturnBlocked() then
            ReturnUnequipped()
        end
        ScheduleReturn(tries + 1) -- confirms the result, and stops once nothing is left
    end)
end

-- The slot belongs to whatever the player swaps there: when a pinned item is equipped and the item it
-- replaces lands in the pinned slot, the pin passes to that item. No item moves, so it is safe in combat.
local function HandOverPins()
    PositionLock.RebuildIndex()
    for itemID in pairs(PositionLock._putOn) do
        local pin = PositionLock._resolvedByItem[itemID]
        if not pin or pin.container == "BANK" or not PositionLock._worn[itemID] then
            PositionLock._putOn[itemID] = nil
        elseif pin.valid then
            local occupant = ns.Api.GetContainerItemID(pin.bag, pin.slot)
            -- An item with a pin of its own keeps it, and goes back to its own slot
            if occupant and PositionLock._cameOff[occupant] and not ns.Database.GetPinnedSlot(occupant) then
                PositionLock._putOn[itemID] = nil
                PositionLock._cameOff[occupant] = nil
                -- Also clears the equipped item's pin, since a slot has only one
                ns.Database.SetPinnedSlot(occupant, pin.container, pin.bag, pin.slot, pin.fromEnd, pin.offset)
            end
        end
    end
end

local function ScheduleHandOver()
    if PositionLock._handOverScheduled then
        return
    end
    if PositionLock._handOverTries >= PositionLock._maxReturnTries
        or (next(PositionLock._putOn) == nil and next(PositionLock._cameOff) == nil) then
        PositionLock._putOn, PositionLock._cameOff = {}, {}
        return
    end
    PositionLock._handOverScheduled = true
    ns.Api.After(PositionLock._returnDelay, function()
        PositionLock._handOverScheduled = false
        PositionLock._handOverTries = PositionLock._handOverTries + 1
        HandOverPins()
        ScheduleHandOver()
    end)
end

local function ScanWorn()
    local worn, bySlot = {}, {}
    for invSlot = 1, 19 do
        local itemID = ns.Api.GetInventoryItemID(invSlot)
        if itemID then
            worn[itemID] = true
            bySlot[invSlot] = itemID
        end
    end
    return worn, bySlot
end

function PositionLock.InitWorn()
    PositionLock._worn, PositionLock._wornBySlot = ScanWorn()
end

-- The game puts an unequipped item in the first free slot, or in the slot of the item that
-- replaces it, so a pinned one is sent back to its pinned slot
function PositionLock.OnEquipmentChanged()
    local before, beforeBySlot = PositionLock._worn, PositionLock._wornBySlot
    PositionLock._worn, PositionLock._wornBySlot = ScanWorn()
    for itemID in pairs(before) do
        if not PositionLock._worn[itemID] and ns.Database.GetPinnedSlot(itemID) then
            PositionLock._returning[itemID] = true
        end
    end

    for invSlot = 1, 19 do
        local old, new = beforeBySlot[invSlot], PositionLock._wornBySlot[invSlot]
        if old ~= new then
            if new and ns.Database.GetPinnedSlot(new) then
                PositionLock._putOn[new] = true
            end
            if old then
                PositionLock._cameOff[old] = true
            end
        end
    end
    PositionLock._handOverTries = 0
    HandOverPins()
    ScheduleHandOver()
    ScheduleReturn(1)
end

function PositionLock.OnCombatEnded()
    ScheduleReturn(1)
end

-- Soft drag guard: blocks accidental manual dragging of pinned slots. Unpin the item to move it;
-- the temporary unlock only covers selling and destroying.
function PositionLock.OnPickupContainerItem(bag, slot)
    if PositionLock.isFixing or (ns.BankMove and ns.BankMove.isMoving) or (ns.BagSort and ns.BagSort.isSorting) then
        return false
    end
    if not ns.db or not ns.db.settings.positionLockBlockDrag then
        return false
    end
    if ns.Api.IsInCombat() then
        return false
    end

    local pinItemID = PositionLock.GetPinAtSlot(bag, slot)
    if not pinItemID then
        return false
    end
    local cursorType, cursorItemID, cursorLink = ns.Api.GetCursorInfo()
    if cursorType == "item" and cursorItemID == pinItemID then
        ns.Api.ClearCursor()
        ns.PlayBlockedSound()
        local meta = ns.Api.GetItemNameAndLink(pinItemID, cursorLink)
        ns.Warn(ns.L.BLOCKED_MOVE_PINNED, meta.link)
        return true
    end
    return false
end
