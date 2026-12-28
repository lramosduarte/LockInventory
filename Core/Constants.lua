local _, ns = ...

local C = {}
ns.Constants = C

-- Destructive spells that consume/destroy targeted bag items
C.DESTRUCTIVE_SPELL_IDS = {
    13262, -- Disenchant
    51005, -- Milling
    31252, -- Prospecting
}

-- Fallback English spell names if C_Spell.GetSpellName isn't cached yet
-- (C_Spell.GetSpellName resolves localized spell names automatically for all WoW client languages)
C.DESTRUCTIVE_SPELL_NAMES_FALLBACK = {
    ["disenchant"] = true,
    ["milling"] = true,
    ["prospecting"] = true,
}

-- StaticPopup dialogs triggered when destroying/deleting items
C.DELETE_POPUPS = {
    DELETE_ITEM = true,
    DELETE_GOOD_ITEM = true,
    DELETE_QUEST_ITEM = true,
    DELETE_GOOD_QUEST_ITEM = true,
}

-- Built-in categories (ordered)
C.BUILTIN_CATEGORIES = {
    { key = "essentials", localeKey = "CAT_ESSENTIALS", color = "ffd54f" },
    { key = "equipment",  localeKey = "CAT_EQUIPMENT",  color = "64b5f6" },
    { key = "consumable", localeKey = "CAT_CONSUMABLE", color = "81c784" },
    { key = "reagent",    localeKey = "CAT_REAGENT",    color = "ba68c8" },
    { key = "recipe",     localeKey = "CAT_RECIPE",     color = "ffb74d" },
    { key = "quest",      localeKey = "CAT_QUEST",      color = "fff176" },
    { key = "container",  localeKey = "CAT_CONTAINER",  color = "a1887f" },
    { key = "misc",       localeKey = "CAT_MISC",       color = "cfd8dc" },
}

-- Item classID -> built-in category key mapping (Enum.ItemClass values)
-- 0: Consumable, 1: Container, 2: Weapon, 3: Gem, 4: Armor, 5: Reagent,
-- 6: Projectile, 7: Tradegoods, 8: ItemEnhancement, 9: Recipe,
-- 11: Quiver, 12: Questitem, 13: Key, 15: Miscellaneous, 16: Glyph
C.CLASS_ID_TO_CATEGORY = {
    [0]  = "consumable",
    [1]  = "container",
    [2]  = "equipment",
    [3]  = "reagent",
    [4]  = "equipment",
    [5]  = "reagent",
    [6]  = "misc",
    [7]  = "reagent",
    [8]  = "reagent",
    [9]  = "recipe",
    [11] = "container",
    [12] = "quest",
    [13] = "misc",
    [15] = "misc",
    [16] = "reagent",
}

-- Pre-seeded default essentials for WoW Forever / Classic+
C.DEFAULT_ESSENTIAL_ITEM_IDS = {
    6948,  -- Hearthstone
    2901,  -- Mining Pick
    7005,  -- Skinning Knife
    5956,  -- Blacksmith Hammer
    6219,  -- Arclight Spanner
    10498, -- Gyromatic Micro-Adjustor
    6218,  -- Runed Copper Rod
    6339,  -- Runed Silver Rod
    11130, -- Runed Golden Rod
    11145, -- Runed Truesilver Rod
    16207, -- Runed Arcanite Rod
    6256,  -- Fishing Pole
    6365,  -- Strong Fishing Pole
    6367,  -- Big Iron Fishing Pole
    19022, -- Nat Pagle's Extreme Angler FC-5000
    19970, -- Arcanite Fishing Pole
    9240,  -- Mallet of Zul'Farrak
    17191, -- Scepter of Celebras
    16309, -- Drakefire Amulet
    12344, -- Seal of Ascension
    15138, -- Onyxia Scale Cloak
    17333, -- Aqual Quintessence
    22754, -- Eternal Quintessence
    12846, -- Argent Dawn Commission
    11122, -- Carrot on a Stick
}

C.LOCK_KEYBINDS = {
    { key = "ALT_LEFT",      localeKey = "KEY_ALT_LEFT",      button = "LeftButton",  alt = true, ctrl = false, shift = false },
    { key = "ALT_RIGHT",     localeKey = "KEY_ALT_RIGHT",     button = "RightButton", alt = true, ctrl = false, shift = false },
}

C.AUTOSELL_KEYBINDS = {
    { key = "SHIFT_ALT_LEFT",  localeKey = "KEY_SHIFT_ALT_LEFT",  button = "LeftButton",  alt = true,  ctrl = false, shift = true  },
    { key = "SHIFT_ALT_RIGHT", localeKey = "KEY_SHIFT_ALT_RIGHT", button = "RightButton", alt = true,  ctrl = false, shift = true  },
    { key = "DISABLED",        localeKey = "KEY_DISABLED",        button = nil,           alt = false, ctrl = false, shift = false },
}

C.PIN_KEYBINDS = {
    { key = "CTRL_ALT_LEFT",    localeKey = "KEY_CTRL_ALT_LEFT",    button = "LeftButton",  alt = true,  ctrl = true,  shift = false },
    { key = "CTRL_SHIFT_LEFT",  localeKey = "KEY_CTRL_SHIFT_LEFT",  button = "LeftButton",  alt = false, ctrl = true,  shift = true  },
    { key = "CTRL_ALT_RIGHT",   localeKey = "KEY_CTRL_ALT_RIGHT",   button = "RightButton", alt = true,  ctrl = true,  shift = false },
    { key = "DISABLED",         localeKey = "KEY_DISABLED",         button = nil,           alt = false, ctrl = false, shift = false },
}

-- Bank destination targets (logical keys independent of bag slot count)
C.BANK_TARGETS = {
    "NONE",
    "ANY",
    "MAIN",
    "BANK_BAG_1",
    "BANK_BAG_2",
    "BANK_BAG_3",
    "BANK_BAG_4",
    "BANK_BAG_5",
    "BANK_BAG_6",
    "BANK_BAG_7",
}

C.VALID_BANK_TARGETS = {
    ANY = true,
    MAIN = true,
    BANK_BAG_1 = true,
    BANK_BAG_2 = true,
    BANK_BAG_3 = true,
    BANK_BAG_4 = true,
    BANK_BAG_5 = true,
    BANK_BAG_6 = true,
    BANK_BAG_7 = true,
}

-- Textures used for bag badges and lock toggle (standard WoW UI + custom TGA icons)
C.ICONS = {
    ADDON       = "Interface\\AddOns\\LockInventory\\Media\\Icon",
    LOCK        = "Interface\\PetBattles\\PetBattle-LockIcon",
    LOCK_CLOSED = "Interface\\AddOns\\LockInventory\\Media\\LockClosed",
    LOCK_OPEN   = "Interface\\AddOns\\LockInventory\\Media\\LockOpen",
    REPOSITION  = "Interface\\AddOns\\LockInventory\\Media\\Reposition",
    BANK_TO     = "Interface\\AddOns\\LockInventory\\Media\\BankTo",
    BANK_FROM   = "Interface\\AddOns\\LockInventory\\Media\\BankFrom",
    BANK_MODE   = "Interface\\AddOns\\LockInventory\\Media\\BankMode",
    SET         = "Interface\\Icons\\INV_Chest_Chain_04",
    AUTOSELL    = "Interface\\MoneyFrame\\UI-GoldIcon",
    BLOCKED     = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
    PIN         = "Interface\\AddOns\\LockInventory\\Media\\Pin",
    BANK        = "Interface\\Minimap\\Tracking\\Banker",
}
