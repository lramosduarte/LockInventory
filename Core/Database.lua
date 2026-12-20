local _, ns = ...

local DB = {}
ns.Database = DB

local DEFAULT_SETTINGS = {
    autoSellOnOpen = false,          -- Manual button by default; toggleable to auto-sell on vendor open
    sellGreyItems = true,            -- Include poor (grey) items when selling
    logSoldItems = true,             -- Log each sold item in chat when selling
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
    defaultScope = "ACCOUNT",           -- "ACCOUNT" or "CHARACTER" for new lock / auto-sell items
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

    local charDb = LockInventoryCharDB
    charDb.version = charDb.version or 1
    charDb.lockedItems = charDb.lockedItems or {}
    charDb.autoSellItems = charDb.autoSellItems or {}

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
    ns.charDb = charDb

    -- Apply saved language preference WITHOUT overwriting it if an external locale pack loads later
    if ns.SetLanguage then
        ns.SetLanguage(db.settings.language or "AUTO", false)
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
    -- Move any items in this category to misc so nothing is lost (both Account and Character scopes)
    for _, entry in pairs(ns.db.lockedItems) do
        if entry.category == catKey then
            entry.category = "misc"
        end
    end
    if ns.charDb and ns.charDb.lockedItems then
        for _, entry in pairs(ns.charDb.lockedItems) do
            if entry.category == catKey then
                entry.category = "misc"
            end
        end
    end
    ns.db.categories[catKey] = nil
    if ns.db.settings.targetCategory == catKey then
        ns.db.settings.targetCategory = "AUTO"
    end
    ns.FireCallback("DB_CHANGED", "category_deleted", catKey)
    return true, deletedName
end

-- Scope helpers ("ACCOUNT" | "CHARACTER")
function DB.NormalizeMinKeep(val)
    local n = tonumber(val)
    if not n or n <= 0 then
        return 0
    end
    return math.floor(n)
end

function DB.NormalizeScope(scope)
    if type(scope) == "string" then
        local up = scope:upper()
        if up == "CHARACTER" or up == "CHAR" or up == "PERSONAGEM" then
            return "CHARACTER"
        elseif up == "ACCOUNT" or up == "ACC" or up == "CONTA" then
            return "ACCOUNT"
        end
    end
    local def = ns.db and ns.db.settings and ns.db.settings.defaultScope
    if def == "CHARACTER" then
        return "CHARACTER"
    end
    return "ACCOUNT"
end

function DB.GetDefaultScope()
    return DB.NormalizeScope(ns.db and ns.db.settings and ns.db.settings.defaultScope)
end

function DB.SetDefaultScope(scope)
    local norm = DB.NormalizeScope(scope)
    if ns.db and ns.db.settings then
        ns.db.settings.defaultScope = norm
        ns.FireCallback("SETTINGS_CHANGED", "defaultScope")
    end
    return norm
end

function DB.GetScopeDisplayName(scope)
    if scope == "CHARACTER" then
        return ns.L.SCOPE_CHARACTER
    elseif scope == "ACCOUNT" then
        return ns.L.SCOPE_ACCOUNT
    end
    return ns.L.SCOPE_ALL
end

local function GetStore(scope)
    if scope == "CHARACTER" then
        if not ns.charDb then
            ns.charDb = { version = 1, lockedItems = {}, autoSellItems = {} }
        end
        ns.charDb.lockedItems = ns.charDb.lockedItems or {}
        ns.charDb.autoSellItems = ns.charDb.autoSellItems or {}
        return ns.charDb
    end
    return ns.db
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

-- Locked Items API (supports Account + Character scopes)
function DB.GetLockedItem(itemID, scope)
    if not ns.db or not itemID then
        return nil, nil
    end
    if scope == "CHARACTER" then
        local entry = ns.charDb and ns.charDb.lockedItems and ns.charDb.lockedItems[itemID]
        return entry, entry and "CHARACTER" or nil
    elseif scope == "ACCOUNT" then
        local entry = ns.db.lockedItems[itemID]
        return entry, entry and "ACCOUNT" or nil
    end
    -- Default lookup: Character first, then Account
    if ns.charDb and ns.charDb.lockedItems and ns.charDb.lockedItems[itemID] then
        return ns.charDb.lockedItems[itemID], "CHARACTER"
    end
    if ns.db.lockedItems[itemID] then
        return ns.db.lockedItems[itemID], "ACCOUNT"
    end
    return nil, nil
end

function DB.LockItem(itemID, categoryKey, itemLink, scope, minKeep)
    itemID = ns.ExtractItemID(itemID or itemLink)
    if not itemID or not ns.db then
        return false
    end

    local targetScope = DB.NormalizeScope(scope)
    local store = GetStore(targetScope)
    local resolvedCat = DB.ResolveCategoryForItem(itemID, categoryKey)

    -- Remove from Auto-Sell within the same scope (character lock preserves account auto-sell for alts)
    local removedFromAutoSell = false
    if store.autoSellItems[itemID] then
        store.autoSellItems[itemID] = nil
        removedFromAutoSell = true
    end

    local existing = store.lockedItems[itemID]
    local resolvedMinKeep
    if minKeep ~= nil then
        resolvedMinKeep = DB.NormalizeMinKeep(minKeep)
    elseif existing and existing.minKeep then
        resolvedMinKeep = DB.NormalizeMinKeep(existing.minKeep)
    else
        resolvedMinKeep = 0
    end

    local info = ns.Api.GetItemNameAndLink(itemID, itemLink)
    store.lockedItems[itemID] = {
        itemID = itemID,
        category = resolvedCat,
        name = info.name,
        link = info.link,
        scope = targetScope,
        minKeep = resolvedMinKeep > 0 and resolvedMinKeep or nil,
        addedAt = time and time() or 0,
    }

    ns.FireCallback("DB_CHANGED", "item_locked", itemID, targetScope)
    return true, resolvedCat, removedFromAutoSell, targetScope
end

function DB.UnlockItem(itemID, scope)
    itemID = ns.ExtractItemID(itemID)
    if not itemID or not ns.db then
        return false, nil
    end
    if scope == "CHARACTER" or scope == "ACCOUNT" then
        local store = GetStore(scope)
        if not store or not store.lockedItems[itemID] then
            return false, nil
        end
        store.lockedItems[itemID] = nil
        ns.FireCallback("DB_CHANGED", "item_unlocked", itemID, scope)
        return true, scope
    end
    -- No explicit scope: unlock Character first if present, otherwise Account
    if ns.charDb and ns.charDb.lockedItems and ns.charDb.lockedItems[itemID] then
        ns.charDb.lockedItems[itemID] = nil
        ns.FireCallback("DB_CHANGED", "item_unlocked", itemID, "CHARACTER")
        return true, "CHARACTER"
    end
    if ns.db.lockedItems[itemID] then
        ns.db.lockedItems[itemID] = nil
        ns.FireCallback("DB_CHANGED", "item_unlocked", itemID, "ACCOUNT")
        return true, "ACCOUNT"
    end
    return false, nil
end

function DB.ToggleLockItem(itemID, categoryKey, itemLink, scope)
    itemID = ns.ExtractItemID(itemID or itemLink)
    if not itemID or not ns.db then
        return nil
    end
    if scope == "CHARACTER" or scope == "ACCOUNT" then
        local existing = DB.GetLockedItem(itemID, scope)
        if existing then
            DB.UnlockItem(itemID, scope)
            return false, nil, false, scope
        end
        local _, catKey, removedAutoSell, usedScope = DB.LockItem(itemID, categoryKey, itemLink, scope)
        return true, catKey, removedAutoSell, usedScope
    end
    local existing, foundScope = DB.GetLockedItem(itemID)
    if existing then
        DB.UnlockItem(itemID, foundScope)
        return false, nil, false, foundScope
    else
        local _, catKey, removedAutoSell, usedScope = DB.LockItem(itemID, categoryKey, itemLink, nil)
        return true, catKey, removedAutoSell, usedScope
    end
end

function DB.SetLockedItemScope(itemID, fromScope, toScope)
    itemID = ns.ExtractItemID(itemID)
    toScope = DB.NormalizeScope(toScope)
    fromScope = DB.NormalizeScope(fromScope)
    if not itemID or not ns.db or fromScope == toScope then
        return false
    end
    local srcStore = GetStore(fromScope)
    local dstStore = GetStore(toScope)
    local entry = srcStore and srcStore.lockedItems and srcStore.lockedItems[itemID]
    if not entry then
        return false
    end
    if dstStore.autoSellItems[itemID] then
        dstStore.autoSellItems[itemID] = nil
    end
    srcStore.lockedItems[itemID] = nil
    dstStore.lockedItems[itemID] = {
        itemID = itemID,
        category = entry.category or "misc",
        name = entry.name,
        link = entry.link,
        isDefault = (toScope == "ACCOUNT") and entry.isDefault or nil,
        scope = toScope,
        minKeep = entry.minKeep and entry.minKeep > 0 and entry.minKeep or nil,
        addedAt = entry.addedAt or (time and time() or 0),
    }
    ns.FireCallback("DB_CHANGED", "item_scope_changed", itemID, toScope)
    return true, toScope
end

function DB.SetLockedItemMinKeep(itemID, minKeep, scope)
    itemID = ns.ExtractItemID(itemID)
    if not itemID or not ns.db then
        return false, 0
    end
    local entry, foundScope = DB.GetLockedItem(itemID, scope)
    if not entry then
        return false, 0
    end
    local norm = DB.NormalizeMinKeep(minKeep)
    entry.minKeep = norm > 0 and norm or nil
    ns.FireCallback("DB_CHANGED", "item_minkeep_changed", itemID, foundScope)
    return true, norm, foundScope
end

function DB.MoveItemToCategory(itemID, newCategoryKey, scope)
    itemID = ns.ExtractItemID(itemID)
    if not itemID or not ns.db then
        return false
    end
    if not DB.GetCategory(newCategoryKey) then
        return false
    end
    local entry = DB.GetLockedItem(itemID, scope)
    if not entry then
        return false
    end
    entry.category = newCategoryKey
    ns.FireCallback("DB_CHANGED", "item_moved", itemID)
    return true
end

function DB.GetLockedItems(categoryFilter, scopeFilter)
    local list = {}
    if not ns.db then
        return list
    end

    local function Collect(tbl, scope)
        if not tbl then
            return
        end
        for itemID, entry in pairs(tbl) do
            if (not categoryFilter) or categoryFilter == "ALL" or entry.category == categoryFilter then
                local info = ns.Api.GetItemNameAndLink(itemID, entry.link)
                table.insert(list, {
                    itemID = itemID,
                    category = entry.category or "misc",
                    scope = scope,
                    name = info.name,
                    link = info.link,
                    icon = info.icon,
                    quality = info.quality,
                    isDefault = entry.isDefault == true,
                    minKeep = DB.NormalizeMinKeep(entry.minKeep),
                })
            end
        end
    end

    if not scopeFilter or scopeFilter == "ALL" or scopeFilter == "CHARACTER" then
        Collect(ns.charDb and ns.charDb.lockedItems, "CHARACTER")
    end
    if not scopeFilter or scopeFilter == "ALL" or scopeFilter == "ACCOUNT" then
        Collect(ns.db.lockedItems, "ACCOUNT")
    end

    table.sort(list, function(a, b)
        if a.category ~= b.category then
            return tostring(a.category) < tostring(b.category)
        end
        local na, nb = tostring(a.name):lower(), tostring(b.name):lower()
        if na ~= nb then
            return na < nb
        end
        return tostring(a.scope) < tostring(b.scope)
    end)
    return list
end

-- Auto-Sell List API (supports Account + Character scopes)
function DB.GetAutoSellEntry(itemID, scope)
    if not ns.db or not itemID then
        return nil, nil
    end
    if scope == "CHARACTER" then
        local entry = ns.charDb and ns.charDb.autoSellItems and ns.charDb.autoSellItems[itemID]
        return entry, entry and "CHARACTER" or nil
    elseif scope == "ACCOUNT" then
        local entry = ns.db.autoSellItems[itemID]
        return entry, entry and "ACCOUNT" or nil
    end
    if ns.charDb and ns.charDb.autoSellItems and ns.charDb.autoSellItems[itemID] then
        return ns.charDb.autoSellItems[itemID], "CHARACTER"
    end
    if ns.db.autoSellItems[itemID] then
        return ns.db.autoSellItems[itemID], "ACCOUNT"
    end
    return nil, nil
end

function DB.IsInAutoSellList(itemID, scope)
    local entry, foundScope = DB.GetAutoSellEntry(itemID, scope)
    return entry ~= nil, foundScope
end

function DB.AddAutoSellItem(itemID, itemLink, scope, minKeep)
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

    local targetScope = DB.NormalizeScope(scope)
    local store = GetStore(targetScope)

    local removedFromLock = false
    if store.lockedItems[itemID] then
        store.lockedItems[itemID] = nil
        removedFromLock = true
    end

    local existing = store.autoSellItems[itemID]
    local resolvedMinKeep
    if minKeep ~= nil then
        resolvedMinKeep = DB.NormalizeMinKeep(minKeep)
    elseif existing and existing.minKeep then
        resolvedMinKeep = DB.NormalizeMinKeep(existing.minKeep)
    else
        resolvedMinKeep = 0
    end

    local info = ns.Api.GetItemNameAndLink(itemID, itemLink)
    store.autoSellItems[itemID] = {
        itemID = itemID,
        name = info.name,
        link = info.link,
        scope = targetScope,
        minKeep = resolvedMinKeep > 0 and resolvedMinKeep or nil,
        addedAt = time and time() or 0,
    }
    ns.FireCallback("DB_CHANGED", "autosell_added", itemID, targetScope)
    return true, nil, removedFromLock, targetScope
end

function DB.RemoveAutoSellItem(itemID, scope)
    itemID = ns.ExtractItemID(itemID)
    if not itemID or not ns.db then
        return false, nil
    end
    if scope == "CHARACTER" or scope == "ACCOUNT" then
        local store = GetStore(scope)
        if not store or not store.autoSellItems[itemID] then
            return false, nil
        end
        store.autoSellItems[itemID] = nil
        ns.FireCallback("DB_CHANGED", "autosell_removed", itemID, scope)
        return true, scope
    end
    if ns.charDb and ns.charDb.autoSellItems and ns.charDb.autoSellItems[itemID] then
        ns.charDb.autoSellItems[itemID] = nil
        ns.FireCallback("DB_CHANGED", "autosell_removed", itemID, "CHARACTER")
        return true, "CHARACTER"
    end
    if ns.db.autoSellItems[itemID] then
        ns.db.autoSellItems[itemID] = nil
        ns.FireCallback("DB_CHANGED", "autosell_removed", itemID, "ACCOUNT")
        return true, "ACCOUNT"
    end
    return false, nil
end

function DB.ToggleAutoSellItem(itemID, itemLink, scope)
    itemID = ns.ExtractItemID(itemID or itemLink)
    if not itemID or not ns.db then
        return nil, "INVALID"
    end
    if scope == "CHARACTER" or scope == "ACCOUNT" then
        local existing = DB.GetAutoSellEntry(itemID, scope)
        if existing then
            DB.RemoveAutoSellItem(itemID, scope)
            return false, nil, false, scope
        end
        local ok, reason, extra, usedScope = DB.AddAutoSellItem(itemID, itemLink, scope)
        if not ok then
            return nil, reason, extra
        end
        return true, nil, extra, usedScope
    end
    local existing, foundScope = DB.GetAutoSellEntry(itemID)
    if existing then
        DB.RemoveAutoSellItem(itemID, foundScope)
        return false, nil, false, foundScope
    else
        local ok, reason, extra, usedScope = DB.AddAutoSellItem(itemID, itemLink, nil)
        if not ok then
            return nil, reason, extra
        end
        return true, nil, extra, usedScope
    end
end

function DB.SetAutoSellItemScope(itemID, fromScope, toScope)
    itemID = ns.ExtractItemID(itemID)
    toScope = DB.NormalizeScope(toScope)
    fromScope = DB.NormalizeScope(fromScope)
    if not itemID or not ns.db or fromScope == toScope then
        return false
    end
    local srcStore = GetStore(fromScope)
    local dstStore = GetStore(toScope)
    local entry = srcStore and srcStore.autoSellItems and srcStore.autoSellItems[itemID]
    if not entry then
        return false
    end
    if dstStore.lockedItems[itemID] then
        dstStore.lockedItems[itemID] = nil
    end
    srcStore.autoSellItems[itemID] = nil
    dstStore.autoSellItems[itemID] = {
        itemID = itemID,
        name = entry.name,
        link = entry.link,
        scope = toScope,
        minKeep = entry.minKeep and entry.minKeep > 0 and entry.minKeep or nil,
        addedAt = entry.addedAt or (time and time() or 0),
    }
    ns.FireCallback("DB_CHANGED", "autosell_scope_changed", itemID, toScope)
    return true, toScope
end

function DB.SetAutoSellItemMinKeep(itemID, minKeep, scope)
    itemID = ns.ExtractItemID(itemID)
    if not itemID or not ns.db then
        return false, 0
    end
    local entry, foundScope = DB.GetAutoSellEntry(itemID, scope)
    if not entry then
        return false, 0
    end
    local norm = DB.NormalizeMinKeep(minKeep)
    entry.minKeep = norm > 0 and norm or nil
    ns.FireCallback("DB_CHANGED", "autosell_minkeep_changed", itemID, foundScope)
    return true, norm, foundScope
end

function DB.GetAutoSellItems(scopeFilter)
    local list = {}
    if not ns.db then
        return list
    end

    local function Collect(tbl, scope)
        if not tbl then
            return
        end
        for itemID, entry in pairs(tbl) do
            local info = ns.Api.GetItemNameAndLink(itemID, entry.link)
            table.insert(list, {
                itemID = itemID,
                scope = scope,
                name = info.name,
                link = info.link,
                icon = info.icon,
                quality = info.quality,
                sellPrice = info.sellPrice,
                minKeep = DB.NormalizeMinKeep(entry.minKeep),
            })
        end
    end

    if not scopeFilter or scopeFilter == "ALL" or scopeFilter == "CHARACTER" then
        Collect(ns.charDb and ns.charDb.autoSellItems, "CHARACTER")
    end
    if not scopeFilter or scopeFilter == "ALL" or scopeFilter == "ACCOUNT" then
        Collect(ns.db.autoSellItems, "ACCOUNT")
    end

    table.sort(list, function(a, b)
        local na, nb = tostring(a.name):lower(), tostring(b.name):lower()
        if na ~= nb then
            return na < nb
        end
        return tostring(a.scope) < tostring(b.scope)
    end)
    return list
end
