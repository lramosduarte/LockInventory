local _, ns = ...

local DB = {}
ns.Database = DB

local DEFAULT_SETTINGS = {
    autoSellOnOpen = false,          -- Manual button by default; toggleable to auto-sell on vendor open
    sellGreyItems = true,            -- Include poor (grey) items when selling
    protectEquipmentSets = true,     -- Protect Blizzard + ItemRack sets
    protectDefaultList = true,       -- Protect built-in essentials category
    protectQuestItems = true,        -- Protect quest items automatically
    blockVendorSell = true,          -- Slot click-blocker overlay while vendor is open
    autoBuyback = true,              -- Emergency auto-buyback if a protected item slips through
    blockDelete = true,              -- Block DELETE_ITEM / DELETE_GOOD_ITEM popups
    blockDisenchant = true,          -- Block Disenchant / Milling / Prospecting on protected items
    showBagIcons = true,             -- Padlock / Set / Coin badges on bag slots
    showTooltipInfo = true,          -- Status lines in item tooltips
    lockKeybind = "ALT_LEFT",           -- Alt + Left Click
    autoSellKeybind = "SHIFT_ALT_LEFT", -- Shift + Alt + Left Click
    targetCategory = "AUTO",            -- "AUTO" or specific category key for mouse-lock
    language = "AUTO",                  -- "AUTO" (client locale) or registered locale code ("enUS", "ptBR", etc.)
    debug = false,
}

local function CopyDefaults(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            if type(v) == "table" then
                dst[k] = {}
                CopyDefaults(dst[k], v)
            else
                dst[k] = v
            end
        end
    end
end

local function NormalizeCatKey(name)
    if type(name) ~= "string" then
        return nil
    end
    local trimmed = name:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return nil
    end
    local slug = trimmed:lower():gsub("[^%w]+", "_"):gsub("^_+", ""):gsub("_+$", "")
    if slug == "" then
        slug = "cat_" .. tostring(math.floor((time and time() or 0) % 100000))
    end
    return "custom_" .. slug
end

function DB.Init()
    if type(LockInventoryDB) ~= "table" then
        LockInventoryDB = {}
    end
    if type(LockInventoryCharDB) ~= "table" then
        LockInventoryCharDB = {}
    end

    local db = LockInventoryDB
    db.version = db.version or 1
    db.settings = db.settings or {}
    db.categories = db.categories or {}
    db.lockedItems = db.lockedItems or {}
    db.autoSellItems = db.autoSellItems or {}

    CopyDefaults(db.settings, DEFAULT_SETTINGS)

    -- Ensure built-in categories exist
    for idx, catDef in ipairs(ns.Constants.BUILTIN_CATEGORIES) do
        if not db.categories[catDef.key] then
            db.categories[catDef.key] = {
                key = catDef.key,
                name = ns.L[catDef.localeKey],
                localeKey = catDef.localeKey,
                color = catDef.color,
                builtin = true,
                enabled = true,
                order = idx,
            }
        else
            -- Refresh localized display name for built-in categories
            db.categories[catDef.key].name = ns.L[catDef.localeKey]
            db.categories[catDef.key].builtin = true
            db.categories[catDef.key].order = idx
            if db.categories[catDef.key].enabled == nil then
                db.categories[catDef.key].enabled = true
            end
        end
    end

    -- Seed default protected essentials once on first install
    if not db.defaultsSeeded then
        DB.SeedDefaultItems(db)
        db.defaultsSeeded = true
    end

    ns.db = db
    ns.charDb = LockInventoryCharDB

    -- Apply saved language preference (triggers category name refresh if overridden)
    if ns.SetLanguage then
        ns.SetLanguage(db.settings.language or "AUTO")
    end

    return db
end

function DB.RefreshCategoryNames()
    if not ns.db or not ns.db.categories then
        return
    end
    for _, catDef in ipairs(ns.Constants.BUILTIN_CATEGORIES) do
        local cat = ns.db.categories[catDef.key]
        if cat then
            cat.name = ns.L[catDef.localeKey]
        end
    end
end

function DB.SeedDefaultItems(targetDb)
    local db = targetDb or ns.db
    if not db then
        return
    end
    local now = time and time() or 0
    for _, itemID in ipairs(ns.Constants.DEFAULT_ESSENTIAL_ITEM_IDS) do
        if not db.lockedItems[itemID] then
            db.lockedItems[itemID] = {
                itemID = itemID,
                category = "essentials",
                isDefault = true,
                addedAt = now,
            }
        end
    end
end

function DB.RestoreDefaultItems()
    DB.SeedDefaultItems(ns.db)
    if ns.db and ns.db.categories and ns.db.categories.essentials then
        ns.db.categories.essentials.enabled = true
    end
    ns.FireCallback("DB_CHANGED", "defaults")
end

-- Categories API
function DB.GetCategory(catKey)
    if not ns.db or not catKey then
        return nil
    end
    return ns.db.categories[catKey]
end

function DB.GetCategoryDisplayName(catKey)
    if catKey == "AUTO" then
        return ns.L.CAT_AUTO
    end
    local cat = DB.GetCategory(catKey)
    if cat then
        return cat.name
    end
    return tostring(catKey or ns.L.CAT_MISC)
end

function DB.GetOrderedCategories()
    local result = {}
    if not ns.db then
        return result
    end
    for _, cat in pairs(ns.db.categories) do
        table.insert(result, cat)
    end
    table.sort(result, function(a, b)
        if a.builtin ~= b.builtin then
            return a.builtin == true
        end
        if a.builtin and b.builtin then
            return (a.order or 99) < (b.order or 99)
        end
        return tostring(a.name):lower() < tostring(b.name):lower()
    end)
    return result
end

function DB.CreateCategory(displayName, color)
    if not ns.db then
        return false, "NO_DB"
    end
    local trimmed = type(displayName) == "string" and displayName:match("^%s*(.-)%s*$") or ""
    if trimmed == "" then
        return false, "EMPTY_NAME"
    end

    -- Check duplicate by name (case-insensitive)
    for _, cat in pairs(ns.db.categories) do
        if cat.name and cat.name:lower() == trimmed:lower() then
            return false, "EXISTS", cat.key
        end
    end

    local key = NormalizeCatKey(trimmed)
    local baseKey = key
    local suffix = 2
    while ns.db.categories[key] do
        key = baseKey .. "_" .. tostring(suffix)
        suffix = suffix + 1
    end

    ns.db.categories[key] = {
        key = key,
        name = trimmed,
        color = color or "4fc3f7",
        builtin = false,
        enabled = true,
        order = 100,
    }
    ns.FireCallback("DB_CHANGED", "category_created", key)
    return true, key
end

function DB.DeleteCategory(catKey)
    if not ns.db or not catKey then
        return false
    end
    local cat = ns.db.categories[catKey]
    if not cat or cat.builtin then
        return false
    end
    local deletedName = cat.name
    -- Move any items in this category to misc so nothing is lost
    for _, entry in pairs(ns.db.lockedItems) do
        if entry.category == catKey then
            entry.category = "misc"
        end
    end
    ns.db.categories[catKey] = nil
    if ns.db.settings.targetCategory == catKey then
        ns.db.settings.targetCategory = "AUTO"
    end
    ns.FireCallback("DB_CHANGED", "category_deleted", catKey)
    return true, deletedName
end

function DB.SetCategoryEnabled(catKey, enabled)
    local cat = DB.GetCategory(catKey)
    if not cat then
        return false
    end
    cat.enabled = enabled and true or false
    ns.FireCallback("DB_CHANGED", "category_toggled", catKey)
    return true
end

function DB.ResolveCategoryForItem(itemID, explicitCategoryKey)
    if explicitCategoryKey and explicitCategoryKey ~= "AUTO" and DB.GetCategory(explicitCategoryKey) then
        return explicitCategoryKey
    end
    local target = ns.db and ns.db.settings and ns.db.settings.targetCategory
    if target and target ~= "AUTO" and DB.GetCategory(target) then
        return target
    end
    -- Auto-categorize from WoW item classID
    local _, _, _, _, _, classID = ns.Api.GetItemInfoInstant(itemID)
    if classID ~= nil then
        local mapped = ns.Constants.CLASS_ID_TO_CATEGORY[classID]
        if mapped and DB.GetCategory(mapped) then
            return mapped
        end
    end
    return "misc"
end

-- Locked Items API
function DB.GetLockedItem(itemID)
    if not ns.db or not itemID then
        return nil
    end
    return ns.db.lockedItems[itemID]
end

function DB.LockItem(itemID, categoryKey, itemLink)
    itemID = ns.ExtractItemID(itemID or itemLink)
    if not itemID or not ns.db then
        return false
    end

    local resolvedCat = DB.ResolveCategoryForItem(itemID, categoryKey)
    local removedFromAutoSell = false
    if ns.db.autoSellItems[itemID] then
        ns.db.autoSellItems[itemID] = nil
        removedFromAutoSell = true
    end

    local info = ns.Api.GetItemNameAndLink(itemID, itemLink)
    ns.db.lockedItems[itemID] = {
        itemID = itemID,
        category = resolvedCat,
        name = info.name,
        link = info.link,
        addedAt = time and time() or 0,
    }

    ns.FireCallback("DB_CHANGED", "item_locked", itemID)
    return true, resolvedCat, removedFromAutoSell
end

function DB.UnlockItem(itemID)
    itemID = ns.ExtractItemID(itemID)
    if not itemID or not ns.db or not ns.db.lockedItems[itemID] then
        return false
    end
    ns.db.lockedItems[itemID] = nil
    ns.FireCallback("DB_CHANGED", "item_unlocked", itemID)
    return true
end

function DB.ToggleLockItem(itemID, categoryKey, itemLink)
    itemID = ns.ExtractItemID(itemID or itemLink)
    if not itemID or not ns.db then
        return nil
    end
    if ns.db.lockedItems[itemID] then
        DB.UnlockItem(itemID)
        return false
    else
        local _, catKey, removedAutoSell = DB.LockItem(itemID, categoryKey, itemLink)
        return true, catKey, removedAutoSell
    end
end

function DB.MoveItemToCategory(itemID, newCategoryKey)
    itemID = ns.ExtractItemID(itemID)
    if not itemID or not ns.db or not ns.db.lockedItems[itemID] then
        return false
    end
    if not DB.GetCategory(newCategoryKey) then
        return false
    end
    ns.db.lockedItems[itemID].category = newCategoryKey
    ns.FireCallback("DB_CHANGED", "item_moved", itemID)
    return true
end

function DB.GetLockedItems(categoryFilter)
    local list = {}
    if not ns.db then
        return list
    end
    for itemID, entry in pairs(ns.db.lockedItems) do
        if (not categoryFilter) or categoryFilter == "ALL" or entry.category == categoryFilter then
            local info = ns.Api.GetItemNameAndLink(itemID, entry.link)
            table.insert(list, {
                itemID = itemID,
                category = entry.category or "misc",
                name = info.name,
                link = info.link,
                icon = info.icon,
                quality = info.quality,
                isDefault = entry.isDefault == true,
            })
        end
    end
    table.sort(list, function(a, b)
        if a.category ~= b.category then
            return tostring(a.category) < tostring(b.category)
        end
        return tostring(a.name):lower() < tostring(b.name):lower()
    end)
    return list
end

-- Auto-Sell List API
function DB.IsInAutoSellList(itemID)
    if not ns.db or not itemID then
        return false
    end
    return ns.db.autoSellItems[itemID] ~= nil
end

function DB.AddAutoSellItem(itemID, itemLink)
    itemID = ns.ExtractItemID(itemID or itemLink)
    if not itemID or not ns.db then
        return false, "INVALID"
    end

    -- Never allow adding Equipment Set items to Auto-Sell
    if ns.db.settings.protectEquipmentSets and ns.EquipmentSets then
        local inSet, setNames = ns.EquipmentSets.IsItemIDInSet(itemID)
        if inSet then
            return false, "IN_SET", table.concat(setNames, ", ")
        end
    end

    local removedFromLock = false
    if ns.db.lockedItems[itemID] then
        ns.db.lockedItems[itemID] = nil
        removedFromLock = true
    end

    local info = ns.Api.GetItemNameAndLink(itemID, itemLink)
    ns.db.autoSellItems[itemID] = {
        itemID = itemID,
        name = info.name,
        link = info.link,
        addedAt = time and time() or 0,
    }
    ns.FireCallback("DB_CHANGED", "autosell_added", itemID)
    return true, nil, removedFromLock
end

function DB.RemoveAutoSellItem(itemID)
    itemID = ns.ExtractItemID(itemID)
    if not itemID or not ns.db or not ns.db.autoSellItems[itemID] then
        return false
    end
    ns.db.autoSellItems[itemID] = nil
    ns.FireCallback("DB_CHANGED", "autosell_removed", itemID)
    return true
end

function DB.ToggleAutoSellItem(itemID, itemLink)
    itemID = ns.ExtractItemID(itemID or itemLink)
    if not itemID or not ns.db then
        return nil, "INVALID"
    end
    if ns.db.autoSellItems[itemID] then
        DB.RemoveAutoSellItem(itemID)
        return false
    else
        local ok, reason, extra = DB.AddAutoSellItem(itemID, itemLink)
        if not ok then
            return nil, reason, extra
        end
        return true, nil, extra
    end
end

function DB.GetAutoSellItems()
    local list = {}
    if not ns.db then
        return list
    end
    for itemID, entry in pairs(ns.db.autoSellItems) do
        local info = ns.Api.GetItemNameAndLink(itemID, entry.link)
        table.insert(list, {
            itemID = itemID,
            name = info.name,
            link = info.link,
            icon = info.icon,
            quality = info.quality,
            sellPrice = info.sellPrice,
        })
    end
    table.sort(list, function(a, b)
        return tostring(a.name):lower() < tostring(b.name):lower()
    end)
    return list
end
