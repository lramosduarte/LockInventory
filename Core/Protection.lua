local _, ns = ...

local Protection = {}
ns.Protection = Protection

-- Unified evaluation:
-- Returns:
--   isProtected (boolean)
--   reasonCode  ("EQUIPMENT_SET" | "MANUAL_LOCK" | "DEFAULT_LIST" | "QUEST_ITEM" | nil)
--   reasonText  (localized human string)
--   categoryKey (string | nil)
function Protection.Evaluate(bag, slot, itemID, itemLink)
    local db = ns.db
    if not db then
        return false, nil, nil, nil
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
        return false, nil, nil, nil
    end

    -- 1. Equipment Sets (highest priority protection)
    if settings.protectEquipmentSets and ns.EquipmentSets then
        local inSet, setNames
        if bag ~= nil and slot ~= nil then
            inSet, setNames = ns.EquipmentSets.IsBagSlotInSet(bag, slot, itemID)
        else
            inSet, setNames = ns.EquipmentSets.IsItemIDInSet(itemID)
        end
        if inSet and setNames then
            local joined = table.concat(setNames, ", ")
            return true, "EQUIPMENT_SET", string.format(ns.L.REASON_EQUIPMENT_SET, joined), "equipment"
        end
    end

    -- 2. Locked Items List (grouped by category, including Default Essentials)
    local lockEntry = db.lockedItems[itemID]
    if lockEntry then
        local catKey = lockEntry.category or "misc"
        local cat = db.categories[catKey]

        if lockEntry.isDefault and catKey == "essentials" then
            if settings.protectDefaultList and (not cat or cat.enabled) then
                return true, "DEFAULT_LIST", ns.L.REASON_DEFAULT_LIST, catKey
            end
        else
            if not cat or cat.enabled then
                local catName = ns.Database.GetCategoryDisplayName(catKey)
                return true, "MANUAL_LOCK", string.format(ns.L.REASON_MANUAL_LOCK, catName), catKey
            end
        end
    end

    -- 3. Quest Items (automatic rule)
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
            return true, "QUEST_ITEM", ns.L.REASON_QUEST_ITEM, "quest"
        end
    end

    return false, nil, nil, nil
end

function Protection.IsProtected(bag, slot, itemID, itemLink)
    local isProt = Protection.Evaluate(bag, slot, itemID, itemLink)
    return isProt
end

-- Check if a specific item should be auto-sold (Protection ALWAYS wins over Auto-Sell)
function Protection.ShouldAutoSell(bag, slot, info)
    local db = ns.db
    if not db then
        return false, nil
    end

    info = info or (bag ~= nil and slot ~= nil and ns.Api.GetContainerItemInfo(bag, slot))
    if not info or not info.itemID then
        return false, nil
    end

    -- Cannot sell unsellable items
    if info.hasNoValue then
        return false, nil
    end

    -- Check actual vendor sell price via GetItemInfo (if cached and 0, skip)
    local _, _, quality, _, _, _, _, _, _, _, sellPrice = ns.Api.GetItemInfo(info.hyperlink or info.itemID)
    if sellPrice ~= nil and sellPrice <= 0 then
        return false, nil
    end

    -- Absolute safety: NEVER auto-sell protected items (locked, default list, quest, or equipment sets)
    if Protection.IsProtected(bag, slot, info.itemID, info.hyperlink) then
        return false, nil
    end

    -- 1. Explicitly added to the Auto-Sell list (any quality: white, green, blue, grey, etc.)
    if ns.Database.IsInAutoSellList(info.itemID) then
        return true, "AUTOSELL_LIST", sellPrice or 0
    end

    -- 2. Poor / Grey junk items (if enabled in settings)
    local itemQuality = info.quality ~= nil and info.quality or quality
    if db.settings.sellGreyItems and itemQuality == 0 then
        return true, "GREY_JUNK", sellPrice or 0
    end

    return false, nil
end
