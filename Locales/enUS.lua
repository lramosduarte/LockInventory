local _, ns = ...

ns.RegisterLocale("enUS", "English (US)", {
    ADDON_LOADED = "Loaded v%s. Type /li or /lockinv to open settings.",

    -- Categories
    CAT_AUTO = "Auto (Item Type)",
    CAT_EQUIPMENT = "Equipment",
    CAT_CONSUMABLE = "Consumables",
    CAT_REAGENT = "Reagents",
    CAT_RECIPE = "Recipes",
    CAT_QUEST = "Quest",
    CAT_CONTAINER = "Containers",
    CAT_ESSENTIALS = "Essentials",
    CAT_MISC = "Misc",

    -- Lock & Protection Messages
    ITEM_LOCKED = "Locked %s |cff9e9e9e(Category: %s)|r",
    ITEM_UNLOCKED = "Unlocked %s",
    ITEM_LOCKED_BY_SET_NOTICE = "%s is also protected by Equipment Set (%s).",
    ITEM_IN_SET_CANNOT_AUTOSELL = "Cannot add %s to Auto-Sell: item belongs to Equipment Set (%s).",
    ITEM_LOCKED_REMOVED_FOR_AUTOSELL = "Removed %s from Lock list and added to Auto-Sell.",
    ITEM_AUTOSELL_REMOVED_FOR_LOCK = "Removed %s from Auto-Sell and added to Lock list.",
    ITEM_AUTOSELL_ADDED = "Added %s to Auto-Sell list.",
    ITEM_AUTOSELL_REMOVED = "Removed %s from Auto-Sell list.",
    SETS_REFRESHED = "Equipment sets refreshed (%d items).",

    -- Guard Warnings
    BLOCKED_SELL = "Blocked sale of %s (%s).",
    BLOCKED_DELETE = "Blocked deletion of %s (%s).",
    BLOCKED_DISENCHANT = "Blocked %s on %s (%s).",
    AUTO_BUYBACK_TRIGGERED = "Emergency buyback restored protected item %s (%s)!",

    -- Reasons
    REASON_MANUAL_LOCK = "Locked: %s",
    REASON_DEFAULT_LIST = "Default Protected List",
    REASON_EQUIPMENT_SET = "Equipment Set: %s",
    REASON_QUEST_ITEM = "Quest Item",

    -- Tooltip
    TOOLTIP_PROTECTED = "Protected",
    TOOLTIP_AUTOSELL = "Auto-Sell: Marked to sell at vendor",
    TOOLTIP_HINT_LOCK = "Alt+LeftClick to lock/unlock",

    -- Auto-Sell
    SELL_BTN_LABEL = "Sell (%d)",
    SELL_BTN_EMPTY = "Sell (0)",
    SELL_BTN_TAG_LIST = "|cffff8a65[List]|r ",
    SELL_BTN_TAG_JUNK = "|cff9e9e9e[Junk]|r ",
    SELL_BTN_TOOLTIP_TITLE = "Lock Inventory — Sell Items",
    SELL_BTN_TOOLTIP_EMPTY = "No sellable items (grey or Auto-Sell list) found in bags.",
    SELL_BTN_TOOLTIP_SUMMARY = "%d slot(s) queued for sale",
    SELL_PREVIEW_TOTAL = "Estimated Sale Total:",
    SELL_PREVIEW_GREY = "Grey / Junk (%d):",
    SELL_PREVIEW_LIST = "Auto-Sell List (%d):",
    SELL_BTN_TOOLTIP_BREAKDOWN = "Grey/Junk: %d  |  Auto-Sell List: %d",
    SELL_BTN_TOOLTIP_MORE = "... and %d more item(s)",
    SELL_BTN_TOOLTIP_AUTO_ON = "Auto-Sell on vendor open: |cff4caf50ENABLED|r",
    SELL_BTN_TOOLTIP_AUTO_OFF = "Auto-Sell on vendor open: |cffff9800MANUAL (button only)|r",
    SELL_BTN_TOOLTIP_HINT = "Left-Click: Sell queued items  |  Right-Click: Open Lock Inventory",
    SELL_DONE = "Sold %d item stack(s) for %s.",
    SELL_NONE = "No items to sell.",
    SELL_IN_PROGRESS = "Selling is already in progress...",
    SELL_CANCELLED_COMBAT = "Selling stopped due to combat.",

    -- Temporary Vendor Lock Bypass
    VENDOR_BYPASS_ENABLED = "Vendor lock |cffff9800temporarily paused|r for this merchant visit (re-enables when closing the vendor).",
    VENDOR_BYPASS_DISABLED = "Vendor lock protection |cff4caf50re-enabled|r.",
    BYPASS_TOOLTIP_TITLE = "Lock Inventory — Vendor Lock",
    BYPASS_TOOLTIP_ACTIVE = "Status: |cff4caf50ACTIVE|r (protected items are blocked from selling)",
    BYPASS_TOOLTIP_PAUSED = "Status: |cffff5252TEMPORARILY PAUSED|r (this vendor visit only)",
    BYPASS_TOOLTIP_HINT_PAUSE = "Click to temporarily remove the lock overlay so you can freely move or sell items. Automatically re-enables when you close this vendor.",
    BYPASS_TOOLTIP_HINT_RESUME = "Click to re-enable vendor lock protection immediately.",

    -- UI Tabs & Controls
    TAB_PROTECTED = "Protected",
    TAB_AUTOSELL = "Auto-Sell",
    TAB_SETTINGS = "Settings",

    UI_DROP_PROTECTED = "Drag item here or enter ItemID/Link to Lock",
    UI_DROP_AUTOSELL = "Drag item here or enter ItemID/Link for Auto-Sell",
    UI_ADD = "Add",
    UI_REMOVE = "Remove",
    UI_NEW_CATEGORY = "New Category",
    UI_CREATE = "Create",
    UI_DELETE_CATEGORY = "Delete Cat.",
    UI_ALL_CATEGORIES = "All Categories",
    UI_TARGET_CATEGORY = "Mouse-Lock Target:",
    UI_FILTER_CATEGORY = "Category:",
    UI_EQUIP_SETS_HEADER = "Protected Equipment Sets (%d items)",
    UI_PROTECTED_ITEMS_HEADER = "Locked Items (%d)",
    UI_AUTOSELL_ITEMS_HEADER = "Auto-Sell List (%d items)",
    UI_RESTORE_DEFAULTS = "Restore Defaults",
    UI_DEFAULTS_RESTORED = "Default protected essentials list restored.",
    UI_CAT_CREATED = "Category '%s' created.",
    UI_CAT_EXISTS = "Category '%s' already exists.",
    UI_CAT_DELETED = "Category '%s' deleted (items moved to Misc).",
    UI_CAT_EMPTY_NAME = "Enter a category name.",
    UI_INVALID_ITEM = "Invalid item. Drag an item or paste a valid ItemID/Link.",
    UI_CATEGORY_ENABLED = "Category protection active",
    UI_OPEN_BAGS_TIP = "Tip: Use %s on any bag item to Lock/Unlock, or %s to toggle Auto-Sell.",
    UI_BLIZZ_DESC = "Protect items from selling, deleting, and disenchanting using mouse-lock, categories, equipment sets, and configurable Auto-Sell.",
    UI_OPEN_PROTECTED_BTN = "Protected Items",
    UI_OPEN_AUTOSELL_BTN = "Auto-Sell List",

    -- Settings
    SET_AUTOSELL_ON_OPEN = "Auto-Sell automatically when opening a vendor",
    SET_SELL_GREY = "Include Grey (Poor/Junk) items when selling",
    SET_PROTECT_SETS = "Protect all items in Equipment Sets (Blizzard + ItemRack)",
    SET_PROTECT_DEFAULT = "Protect built-in Default Essentials list (Hearthstone, tools, etc.)",
    SET_PROTECT_QUEST = "Protect Quest items automatically",
    SET_BLOCK_SELL = "Block selling protected items at vendors (slot overlay)",
    SET_AUTO_BUYBACK = "Emergency Auto-Buyback if a protected item is sold",
    SET_BLOCK_DELETE = "Block deleting/destroying protected items",
    SET_BLOCK_DISENCHANT = "Block Disenchant / Milling / Prospecting on protected items",
    SET_SHOW_BAG_ICONS = "Show padlock / set / coin icons on bag slots",
    SET_SHOW_TOOLTIP = "Show protection & Auto-Sell status in item tooltips",
    SET_DEBUG = "Enable debug logs in chat",
    SET_LOCK_KEYBIND = "Mouse shortcut to Lock / Unlock:",
    SET_AUTOSELL_KEYBIND = "Mouse shortcut for Auto-Sell list:",
    SET_LANGUAGE = "Language (install Locale packs for more):",
    LANG_AUTO = "Auto (Client)",

    KEY_ALT_LEFT = "Alt + Left Click",
    KEY_ALT_RIGHT = "Alt + Right Click",
    KEY_CTRL_ALT_LEFT = "Ctrl + Alt + Left Click",
    KEY_SHIFT_ALT_LEFT = "Shift + Alt + Left Click",
    KEY_SHIFT_ALT_RIGHT = "Shift + Alt + Right Click",
    KEY_DISABLED = "Disabled",

    -- Slash help
    SLASH_HELP = "Commands: /li (open UI) | /li sell (sell now) | /li sets (rescan sets) | /li lock <itemLink/ID> | /li unlock <itemLink/ID> | /li autosell <itemLink/ID> | /li cat add <name>",
})
