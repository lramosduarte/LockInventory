local _, ns = ...

local Sets = {}
ns.EquipmentSets = Sets

-- Caches updated on EQUIPMENT_SETS_CHANGED / BAG_UPDATE_DELAYED (lazy when dirty)
Sets.byBagSlot = {}      -- [integer slotKey] = { setName1, setName2, ... }
Sets.byItemID = {}       -- [itemID] = { setName1, setName2, ... } (all items referenced in any set)
Sets.fuzzyItemIDs = {}   -- [itemID] = { setName1, ... } (for ItemRack / fallback without exact location packing)
Sets.locatedItemIDs = {} -- [itemID] = true (currently found equipped / in bags / in bank via Blizzard locations)
Sets.missingItemIDs = {} -- [itemID] = { setName1, ... } (referenced in Blizzard set but currently missing)
Sets.hasExactBlizzardLocations = false
Sets.totalSetItems = 0
Sets._dirty = true
Sets._slotsMoving = false -- byBagSlot may be out of date: a bag sort is moving items

local function SlotKey(bag, slot)
    return (bag + 10) * 1000 + slot
end

local function AddSetName(tbl, key, setName)
    if not tbl[key] then
        tbl[key] = { setName }
        return
    end
    for i = 1, #tbl[key] do
        if tbl[key][i] == setName then
            return
        end
    end
    table.insert(tbl[key], setName)
end

local function ScanBlizzardSets()
    local setIDs = ns.Api.GetEquipmentSetIDs()
    if not setIDs or #setIDs == 0 then
        return
    end

    for _, setID in ipairs(setIDs) do
        local setName = ns.Api.GetEquipmentSetInfo(setID)
        setName = setName or ("Set #" .. tostring(setID))

        local locations = ns.Api.GetEquipmentSetItemLocations(setID)
        local itemIDs = ns.Api.GetEquipmentSetItemIDs(setID)

        if type(locations) == "table" then
            for invSlot, loc in pairs(locations) do
                local unpacked = ns.Api.UnpackEquipmentLocation(loc)
                local itemID = itemIDs and itemIDs[invSlot]
                if unpacked then
                    Sets.hasExactBlizzardLocations = true
                    if unpacked.bags and unpacked.bag ~= nil and unpacked.slot ~= nil then
                        local slotKey = SlotKey(unpacked.bag, unpacked.slot)
                        AddSetName(Sets.byBagSlot, slotKey, setName)
                        local bagItemID = itemID or ns.Api.GetContainerItemID(unpacked.bag, unpacked.slot)
                        if bagItemID and bagItemID > 0 then
                            AddSetName(Sets.byItemID, bagItemID, setName)
                            Sets.locatedItemIDs[bagItemID] = true
                        end
                    elseif itemID and itemID > 0 then
                        -- Equipped or in bank
                        AddSetName(Sets.byItemID, itemID, setName)
                        Sets.locatedItemIDs[itemID] = true
                    end
                elseif itemID and itemID > 0 then
                    AddSetName(Sets.byItemID, itemID, setName)
                    if loc == -1 or loc == 0 or loc == nil then
                        AddSetName(Sets.missingItemIDs, itemID, setName)
                    else
                        AddSetName(Sets.fuzzyItemIDs, itemID, setName)
                    end
                end
            end
        elseif type(itemIDs) == "table" then
            -- Fallback if GetItemLocations is unavailable
            for _, itemID in pairs(itemIDs) do
                if type(itemID) == "number" and itemID > 0 then
                    AddSetName(Sets.byItemID, itemID, setName)
                    AddSetName(Sets.fuzzyItemIDs, itemID, setName)
                end
            end
        end
    end
end

local function ScanItemRackSets()
    -- Optional compatibility with ItemRack (popular in Classic / Forever)
    if type(ItemRackUser) ~= "table" or type(ItemRackUser.Sets) ~= "table" then
        return
    end
    for setName, setData in pairs(ItemRackUser.Sets) do
        -- Skip internal ItemRack sets prefixed with "~"
        if type(setName) == "string" and setName:sub(1, 1) ~= "~" and type(setData) == "table" and type(setData.equip) == "table" then
            for _, rawID in pairs(setData.equip) do
                local itemID = tonumber(tostring(rawID):match("^(%d+)"))
                if itemID and itemID > 0 then
                    local label = setName .. " (ItemRack)"
                    AddSetName(Sets.byItemID, itemID, label)
                    AddSetName(Sets.fuzzyItemIDs, itemID, label)
                end
            end
        end
    end
end

function Sets.MarkDirty()
    Sets._dirty = true
end

-- Called when a bag sort starts. Until the first refresh after its moves settle, set pieces are matched by itemID too.
function Sets.MarkSlotsMoving()
    Sets._slotsMoving = true
end

function Sets.RefreshIfDirty()
    if Sets._dirty then
        Sets.Refresh()
    end
end

function Sets.Refresh()
    Sets._dirty = false
    if Sets._slotsMoving and ns.BagSort.IsSettled() then
        Sets._slotsMoving = false
    end
    Sets.byBagSlot = {}
    Sets.byItemID = {}
    Sets.fuzzyItemIDs = {}
    Sets.locatedItemIDs = {}
    Sets.missingItemIDs = {}
    Sets.hasExactBlizzardLocations = false

    ScanBlizzardSets()
    ScanItemRackSets()

    local count = 0
    for _ in pairs(Sets.byItemID) do
        count = count + 1
    end
    Sets.totalSetItems = count

    ns.Debug("EquipmentSets refreshed: %d unique itemIDs", count)
    ns.FireCallback("SETS_CHANGED")
end

-- Check exact bag/slot first (prevents false-positive on duplicate looted ring if set piece is already equipped),
-- then fall back to fuzzyItemIDs (ItemRack or clients without exact location packing).
function Sets.IsBagSlotInSet(bag, slot, itemID)
    if bag ~= nil and slot ~= nil then
        local slotKey = SlotKey(bag, slot)
        if Sets.byBagSlot[slotKey] then
            return true, Sets.byBagSlot[slotKey]
        end
    end
    itemID = itemID or (bag ~= nil and slot ~= nil and ns.Api.GetContainerItemID(bag, slot))
    if itemID then
        if Sets.fuzzyItemIDs[itemID] then
            return true, Sets.fuzzyItemIDs[itemID]
        end
        -- While a sort moves items, a duplicate counts as a set piece too: better than exposing the real one
        if (Sets._slotsMoving or not Sets.hasExactBlizzardLocations) and Sets.byItemID[itemID] then
            return true, Sets.byItemID[itemID]
        end
    end
    return false, nil
end

-- General itemID check (for UI display, delete/buyback fallback when slot is unknown)
function Sets.IsItemIDInSet(itemID)
    if not itemID then
        return false, nil
    end
    if Sets.byItemID[itemID] then
        return true, Sets.byItemID[itemID]
    end
    return false, nil
end

-- True when an itemID belongs to a set and is currently located (equipped/bank/bags)
-- without being missing — useful to avoid false-positive buyback on sold duplicates.
function Sets.IsDuplicateSafeForBuyback(itemID)
    if not itemID or not Sets.hasExactBlizzardLocations then
        return false
    end
    if Sets.fuzzyItemIDs[itemID] then
        return false
    end
    if Sets.missingItemIDs[itemID] then
        return false
    end
    return Sets.locatedItemIDs[itemID] == true
end

function Sets.GetSummaryList()
    local list = {}
    for itemID, setNames in pairs(Sets.byItemID) do
        local info = ns.Api.GetItemNameAndLink(itemID)
        table.insert(list, {
            itemID = itemID,
            name = info.name,
            link = info.link,
            icon = info.icon,
            quality = info.quality,
            setsText = table.concat(setNames, ", "),
        })
    end
    table.sort(list, function(a, b)
        return tostring(a.name):lower() < tostring(b.name):lower()
    end)
    return list
end
