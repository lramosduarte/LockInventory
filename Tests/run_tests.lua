-- Standalone unit & syntax test suite for LockInventory (WoW: Forever 1.60.x API mocks)
-- Run with: luajit Tests/run_tests.lua

local function DetectRoot()
    local scriptPath = (arg and arg[0]) or "Tests/run_tests.lua"
    local dir = scriptPath:match("^(.*)[/\\][^/\\]+$")
    if not dir or dir == "" then
        return "."
    end
    local parent = dir:match("^(.*)[/\\][^/\\]+$")
    if parent and parent ~= "" then
        return parent
    end
    if dir == "Tests" then
        return "."
    end
    return dir .. "/.."
end

local root = DetectRoot()

local function assertEq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("ASSERT FAILED (%s): expected %s, got %s",
            tostring(msg or ""), tostring(expected), tostring(actual)), 2)
    end
end

local function assertTrue(val, msg)
    if not val then
        error("ASSERT FAILED (expected truthy): " .. tostring(msg or ""), 2)
    end
end

local function assertFalse(val, msg)
    if val then
        error("ASSERT FAILED (expected falsy): " .. tostring(msg or ""), 2)
    end
end

-- =========================================================================
-- 1. Syntax check ALL Lua files listed in LockInventory.toc
-- =========================================================================
local tocFiles = {}
local tocFh = assert(io.open(root .. "/LockInventory.toc", "r"))
for line in tocFh:lines() do
    local trimmed = line:match("^%s*(.-)%s*$")
    if trimmed ~= "" and not trimmed:match("^#") then
        local unixPath = trimmed:gsub("\\", "/")
        table.insert(tocFiles, unixPath)
    end
end
tocFh:close()

assertTrue(#tocFiles >= 13, "TOC should list all addon files including Share.lua")
for _, rel in ipairs(tocFiles) do
    local fullPath = root .. "/" .. rel
    local chunk, err = loadfile(fullPath)
    if not chunk then
        error("SYNTAX ERROR in " .. rel .. ": " .. tostring(err))
    end
end
print(string.format("[PASS] Syntax check passed for all %d Lua files in LockInventory.toc", #tocFiles))

-- =========================================================================
-- 2. Mock WoW: Forever (1.60.x / Mainline UI) Environment
-- =========================================================================
local state = {
    time = 1000,
    inCombat = false,
    merchantOpen = false,
    spellTargeting = false,
    currentSpells = {},
    altDown = false,
    ctrlDown = false,
    shiftDown = false,
    inGroup = true,
    inRaid = false,
    inGuild = true,
    cursor = nil, -- { "item", itemID, link }
    bags = {},    -- [bag][slot] = { itemID, hyperlink, quality, stackCount, isLocked, hasNoValue, isQuest }
    items = {
        -- [itemID] = { name, link, quality, sellPrice, classID }
        [6948]  = { name = "Hearthstone", link = "|cffffffff|Hitem:6948::::::::60:::::|h[Hearthstone]|h|r", quality = 1, sellPrice = 0, classID = 15 },
        [1001]  = { name = "Worn Fur", link = "|cff9d9d9d|Hitem:1001::::::::60:::::|h[Worn Fur]|h|r", quality = 0, sellPrice = 250, classID = 15 },
        [1002]  = { name = "Lucky Grey Rock", link = "|cff9d9d9d|Hitem:1002::::::::60:::::|h[Lucky Grey Rock]|h|r", quality = 0, sellPrice = 100, classID = 15 },
        [2001]  = { name = "Linen Cloth", link = "|cffffffff|Hitem:2001::::::::60:::::|h[Linen Cloth]|h|r", quality = 1, sellPrice = 50, classID = 7 },
        [3001]  = { name = "Sword of Forever", link = "|cff1eff00|Hitem:3001::::::::60:::::|h[Sword of Forever]|h|r", quality = 2, sellPrice = 5000, classID = 2 },
        [3002]  = { name = "Tank Shield", link = "|cff0070dd|Hitem:3002::::::::60:::::|h[Tank Shield]|h|r", quality = 3, sellPrice = 12000, classID = 4 },
        [3003]  = { name = "Ring of Power", link = "|cff0070dd|Hitem:3003::::::::60:::::|h[Ring of Power]|h|r", quality = 3, sellPrice = 9000, classID = 4 },
        [3004]  = { name = "ItemRack Trinket", link = "|cffa335ee|Hitem:3004::::::::60:::::|h[ItemRack Trinket]|h|r", quality = 4, sellPrice = 15000, classID = 4 },
        [4001]  = { name = "Major Healing Potion", link = "|cffffffff|Hitem:4001::::::::60:::::|h[Major Healing Potion]|h|r", quality = 1, sellPrice = 300, classID = 0 },
        [5001]  = { name = "Mysterious Quest Scroll", link = "|cffffffff|Hitem:5001::::::::60:::::|h[Mysterious Quest Scroll]|h|r", quality = 1, sellPrice = 50, classID = 12 },
        [6001]  = { name = "BoE Trash Bracers", link = "|cff1eff00|Hitem:6001::::::::60:::::|h[BoE Trash Bracers]|h|r", quality = 2, sellPrice = 3500, classID = 4 },
    },
    equipmentSets = {},
    buyback = {},
    soldSlots = {},
    boughtBackIndices = {},
    hiddenPopups = {},
    cursorCleared = 0,
    spellTargetingStopped = 0,
    chatMessages = {},
    addonPrefixes = {},
    sentAddonMessages = {},
    asyncMode = false,
    timers = {},
}

GetLocale = function() return "enUS" end
GetTime = function() return state.time end
time = function() return math.floor(state.time) end
InCombatLockdown = function() return state.inCombat end
IsAltKeyDown = function() return state.altDown end
IsControlKeyDown = function() return state.ctrlDown end
IsShiftKeyDown = function() return state.shiftDown end
IsInGroup = function() return state.inGroup end
IsInRaid = function() return state.inRaid end
IsInGuild = function() return state.inGuild end
UnitName = function(unit)
    if unit == "target" then return "FriendHero", "Forever" end
    return "MyChar", "Forever"
end
PlaySound = function() end
SOUNDKIT = { IG_QUEST_LOG_ABANDON_QUEST = 847, IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 }
NUM_BAG_SLOTS = 4
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
SlashCmdList = {}
UISpecialFrames = {}
UIParent = {}

DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, msg)
        table.insert(state.chatMessages, tostring(msg))
    end,
}
UIErrorsFrame = { AddMessage = function() end }
MerchantFrame = {
    IsShown = function() return state.merchantOpen end,
    GetFrameLevel = function() return 10 end,
    HookScript = function() end,
}

C_Timer = {
    After = function(delay, fn)
        if state.asyncMode then
            table.insert(state.timers, { delay = delay, fn = fn })
        else
            fn()
        end
    end,
}

local function FlushTimers(maxSteps)
    local ran = 0
    while #state.timers > 0 and (not maxSteps or ran < maxSteps) do
        local job = table.remove(state.timers, 1)
        ran = ran + 1
        job.fn()
    end
    return ran
end

C_ChatInfo = {
    RegisterAddonMessagePrefix = function(prefix)
        state.addonPrefixes[prefix] = true
        return true
    end,
    SendAddonMessage = function(prefix, message, channel, target)
        table.insert(state.sentAddonMessages, {
            prefix = prefix,
            message = message,
            channel = channel,
            target = target,
        })
        return true
    end,
}

-- Minimal Frame/Widget factory for UI files
local function NewWidget()
    local w = { _scripts = {}, _shown = true, _checked = false, _text = "", _passThrough = nil, _clicks = nil }
    local mt = {
        __index = function(self, k)
            if k == "SetScript" then return function(_, ev, fn) self._scripts[ev] = fn end
            elseif k == "HookScript" then return function(_, ev, fn) self._scripts[ev] = fn end
            elseif k == "Show" then return function() self._shown = true end
            elseif k == "Hide" then return function() self._shown = false end
            elseif k == "SetShown" then return function(_, v) self._shown = v and true or false end
            elseif k == "IsShown" then return function() return self._shown end
            elseif k == "SetText" then return function(_, t) self._text = t end
            elseif k == "GetText" then return function() return self._text end
            elseif k == "SetChecked" then return function(_, v) self._checked = v and true or false end
            elseif k == "GetChecked" then return function() return self._checked end
            elseif k == "GetFrameLevel" then return function() return 10 end
            elseif k == "SetPassThroughButtons" then return function(_, ...) self._passThrough = { ... } end
            elseif k == "RegisterForClicks" then return function(_, ...) self._clicks = { ... } end
            elseif k == "CreateTexture" or k == "CreateFontString" then return function() return NewWidget() end
            elseif k == "HasFocus" then return function() return false end
            elseif k == "TitleText" or k == "TitleContainer"
                or k == "_lockInvBadge" or k == "_lockInvBlocker"
                or k == "GetBagID" or k == "GetSlotIndex" or k == "GetParent" or k == "GetID" then
                return nil
            else return function() end end
        end
    }
    return setmetatable(w, mt)
end
CreateFrame = function() return NewWidget() end
hooksecurefunc = function() end

SpellIsTargeting = function() return state.spellTargeting end
SpellStopTargeting = function()
    state.spellTargeting = false
    state.spellTargetingStopped = state.spellTargetingStopped + 1
end
GetCursorInfo = function()
    if not state.cursor then return nil end
    return state.cursor[1], state.cursor[2], state.cursor[3]
end
ClearCursor = function()
    state.cursor = nil
    state.cursorCleared = state.cursorCleared + 1
end
StaticPopup_Hide = function(name)
    state.hiddenPopups[name] = true
end
GetNumBuybackItems = function() return #state.buyback end
GetBuybackItemLink = function(idx) return state.buyback[idx] end
GetBuybackItemInfo = function(idx)
    local link = state.buyback[idx]
    if not link then return nil end
    return link, 134400, 100, 1
end
BuybackItem = function(idx)
    table.insert(state.boughtBackIndices, idx)
    table.remove(state.buyback, idx)
end

C_Container = {
    GetContainerNumSlots = function(bag)
        return state.bags[bag] and 16 or 0
    end,
    GetContainerItemInfo = function(bag, slot)
        local item = state.bags[bag] and state.bags[bag][slot]
        if not item then return nil end
        local meta = state.items[item.itemID]
        return {
            itemID = item.itemID,
            hyperlink = item.hyperlink or (meta and meta.link),
            quality = item.quality ~= nil and item.quality or (meta and meta.quality),
            stackCount = item.stackCount or 1,
            isLocked = item.isLocked or false,
            hasNoValue = item.hasNoValue or false,
        }
    end,
    GetContainerItemID = function(bag, slot)
        local item = state.bags[bag] and state.bags[bag][slot]
        return item and item.itemID or nil
    end,
    GetContainerItemLink = function(bag, slot)
        local item = state.bags[bag] and state.bags[bag][slot]
        if not item then return nil end
        return item.hyperlink or (state.items[item.itemID] and state.items[item.itemID].link)
    end,
    GetContainerItemQuestInfo = function(bag, slot)
        local item = state.bags[bag] and state.bags[bag][slot]
        return { isQuestItem = item and item.isQuest == true or false }
    end,
    UseContainerItem = function(bag, slot)
        local item = state.bags[bag] and state.bags[bag][slot]
        if item then
            table.insert(state.soldSlots, { bag = bag, slot = slot, itemID = item.itemID })
            state.bags[bag][slot] = nil
        end
    end,
}

C_Item = {
    GetItemInfo = function(item)
        local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
        local m = id and state.items[id]
        if not m then return nil end
        return m.name, m.link, m.quality, 60, 60, "", "", 20, "", 134400, m.sellPrice, m.classID, 0
    end,
    GetItemInfoInstant = function(item)
        local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
        local m = id and state.items[id]
        if not m then return nil end
        return id, "", "", "", 134400, m.classID, 0
    end,
    RequestLoadItemDataByID = function() end,
}

C_Spell = {
    GetSpellName = function(id)
        local names = { [13262] = "Disenchant", [51005] = "Milling", [31252] = "Prospecting" }
        return names[id]
    end,
    IsCurrentSpell = function(id)
        return state.currentSpells[id] == true
    end,
}

C_EquipmentSet = {
    GetEquipmentSetIDs = function()
        local ids = {}
        for id in pairs(state.equipmentSets) do table.insert(ids, id) end
        return ids
    end,
    GetEquipmentSetInfo = function(setID)
        local s = state.equipmentSets[setID]
        return s and s.name or nil
    end,
    GetItemLocations = function(setID)
        local s = state.equipmentSets[setID]
        return s and s.locations or nil
    end,
    GetItemIDs = function(setID)
        local s = state.equipmentSets[setID]
        return s and s.itemIDs or nil
    end,
}

EquipmentManager_GetLocationData = function(loc)
    if type(loc) ~= "table" then return nil end
    return loc -- In our mock, location table is already unpacked { isBags, isPlayer, bag, slot }
end

-- =========================================================================
-- 3. Load all addon modules in TOC order
-- =========================================================================
local ns = {}
for _, rel in ipairs(tocFiles) do
    local chunk = assert(loadfile(root .. "/" .. rel))
    chunk("LockInventory", ns)
end

ns.Database.Init()
ns.Share.Init()
ns.Guards.InstallHooks()
ns.BagOverlays.InstallHooks()

-- =========================================================================
-- 4. Functional Tests
-- =========================================================================

-- Test A: Default essentials seeded (Hearthstone 6948 protected)
do
    local isProt, reason = ns.Protection.Evaluate(nil, nil, 6948)
    assertTrue(isProt, "Hearthstone should be protected by default")
    assertEq(reason, "DEFAULT_LIST", "Hearthstone reason should be DEFAULT_LIST")
    print("[PASS] Test A: Default essentials list seeded and active")
end

-- Test B: Mouse-lock (Alt + LeftButton) auto-categorizes & toggles cleanly with dedupe
do
    state.bags[0] = {
        [1] = { itemID = 3001 }, -- Sword (classID 2 -> equipment)
        [2] = { itemID = 4001 }, -- Potion (classID 0 -> consumable)
    }
    state.altDown = true
    state.shiftDown = false
    state.ctrlDown = false

    local handled = ns.BagOverlays.TryHandleModifiedClick(0, 1, "LeftButton")
    assertTrue(handled, "Alt+LeftClick should handle lock")
    local entry = ns.Database.GetLockedItem(3001)
    assertTrue(entry ~= nil, "Sword 3001 should be locked")
    assertEq(entry.category, "equipment", "Sword should auto-categorize into equipment")

    -- Immediate duplicate hook call within 60ms must be deduplicated (stays locked)
    local handledDup = ns.BagOverlays.TryHandleModifiedClick(0, 1, "LeftButton")
    assertTrue(handledDup, "Duplicate call handled")
    assertTrue(ns.Database.GetLockedItem(3001) ~= nil, "Dedupe prevented accidental immediate unlock")

    -- Second click later unlocks
    state.time = state.time + 1.0
    ns.BagOverlays.TryHandleModifiedClick(0, 1, "LeftButton")
    assertEq(ns.Database.GetLockedItem(3001), nil, "Second Alt+LeftClick should unlock")

    -- Lock consumable -> goes to consumable category
    ns.BagOverlays.TryHandleModifiedClick(0, 2, "LeftButton")
    assertEq(ns.Database.GetLockedItem(4001).category, "consumable", "Potion should go to consumable")
    state.altDown = false
    print("[PASS] Test B: Mouse-lock (Alt+LeftClick), auto-categorization, and click deduplication")
end

-- Test C: Custom categories (create, lock target, disable/enable, delete fallback to misc)
do
    local ok, catKey = ns.Database.CreateCategory("Raid")
    assertTrue(ok, "Should create custom category Raid")
    ns.db.settings.targetCategory = catKey

    ns.Database.LockItem(3001)
    assertEq(ns.Database.GetLockedItem(3001).category, catKey, "Item locked into custom category Raid")
    assertTrue(ns.Protection.IsProtected(0, 1, 3001), "Protected while Raid category enabled")

    ns.Database.SetCategoryEnabled(catKey, false)
    assertFalse(ns.Protection.IsProtected(0, 1, 3001), "Unprotected when Raid category disabled")

    ns.Database.SetCategoryEnabled(catKey, true)
    assertTrue(ns.Protection.IsProtected(0, 1, 3001), "Protected again when Raid category re-enabled")

    local delOk = ns.Database.DeleteCategory(catKey)
    assertTrue(delOk, "Should delete custom category")
    assertEq(ns.Database.GetLockedItem(3001).category, "misc", "Item moved to misc after category delete")
    assertEq(ns.db.settings.targetCategory, "AUTO", "Target category reset to AUTO")
    ns.Database.UnlockItem(3001)
    print("[PASS] Test C: Custom categories lifecycle (create, toggle, delete)")
end

-- Test D: Equipment Sets (Blizzard exact bag/slot + equipped duplicate + ItemRack)
do
    state.bags[0] = {
        [1] = { itemID = 3002 }, -- Tank Shield in bag 0 slot 1 (in Blizzard Tank set)
        [2] = { itemID = 3003 }, -- Duplicate Ring of Power dropped in bag 0 slot 2 (set copy is EQUIPPED!)
        [3] = { itemID = 3004 }, -- ItemRack Trinket in bag 0 slot 3
    }
    state.equipmentSets[1] = {
        name = "Tank",
        itemIDs = { [17] = 3002, [11] = 3003 },
        locations = {
            [17] = { isBags = true, bag = 0, slot = 1 },
            [11] = { isPlayer = true }, -- Equipped on player!
        },
    }
    ItemRackUser = {
        Sets = {
            ["PvP"] = { equip = { [13] = "3004:0:0" } },
            ["~Unequip"] = { equip = { [1] = "9999" } },
        },
    }

    ns.EquipmentSets.Refresh()

    local protShield, rShield = ns.Protection.Evaluate(0, 1, 3002)
    assertTrue(protShield, "Tank Shield in bag slot 0:1 must be protected")
    assertEq(rShield, "EQUIPMENT_SET", "Reason must be EQUIPMENT_SET")

    local protDupRing = ns.Protection.Evaluate(0, 2, 3003)
    assertFalse(protDupRing, "Duplicate unequipped Ring in bag 0:2 must NOT be falsely locked when set piece is equipped")

    local protRack, rRack = ns.Protection.Evaluate(0, 3, 3004)
    assertTrue(protRack, "ItemRack Trinket must be protected")
    assertEq(rRack, "EQUIPMENT_SET", "ItemRack item reason must be EQUIPMENT_SET")

    -- Cannot add equipment set item to Auto-Sell
    local added, errCode = ns.Database.AddAutoSellItem(3002)
    assertFalse(added, "Must reject adding set item to Auto-Sell")
    assertEq(errCode, "IN_SET", "Error code must be IN_SET")
    print("[PASS] Test D: Equipment Set protection (Blizzard exact slot + duplicate handling + ItemRack)")
end

-- Test E: Delete / Destroy protection
do
    ns.Database.LockItem(3001)
    state.bags[0][4] = { itemID = 3001 }
    state.bags[0][5] = { itemID = 2001 } -- Unprotected Linen Cloth

    -- Attempt to delete locked Sword
    state.cursor = { "item", 3001, state.items[3001].link }
    ns.Guards.OnPickupContainerItem(0, 4)
    local blocked = ns.Guards.CheckAndBlockDelete("DELETE_GOOD_ITEM")
    assertTrue(blocked, "Locked item deletion must be blocked")
    assertTrue(state.hiddenPopups["DELETE_GOOD_ITEM"], "Popup must be hidden")
    assertEq(state.cursor, nil, "Cursor must be cleared")

    -- Attempt to delete unprotected Linen Cloth
    state.hiddenPopups = {}
    state.cursor = { "item", 2001, state.items[2001].link }
    ns.Guards.OnPickupContainerItem(0, 5)
    local blockedUnprot = ns.Guards.CheckAndBlockDelete("DELETE_ITEM")
    assertFalse(blockedUnprot, "Unprotected item deletion must be allowed")
    assertTrue(state.cursor ~= nil, "Cursor stays intact for unprotected item")
    state.cursor = nil
    print("[PASS] Test E: Delete/Destroy protection blocks protected items and allows unprotected ones")
end

-- Test F: Disenchant / Milling / Prospecting protection
do
    state.merchantOpen = false
    ns.Guards.OnMerchantClosed()
    state.spellTargeting = true
    state.currentSpells = { [13262] = true } -- Disenchant

    local mode, spellName = ns.Guards.GetActiveBlockMode()
    assertEq(mode, "DISENCHANT", "Block mode must be DISENCHANT when Disenchant is targeting")
    assertEq(spellName, "Disenchant", "Should resolve spell name")

    local prevStop = state.spellTargetingStopped
    local blockedClick = ns.Guards.HandleBlockedSlotClick(0, 4, mode, spellName)
    assertTrue(blockedClick, "Disenchant click on locked sword must be blocked")
    assertEq(state.spellTargetingStopped, prevStop + 1, "Must call SpellStopTargeting()")

    -- Helpful targeting spell (not in destructive list) must NOT trigger block mode
    state.spellTargeting = true
    state.currentSpells = { [7418] = true } -- Enchant Bracer
    local modeHelpful = ns.Guards.GetActiveBlockMode()
    assertEq(modeHelpful, nil, "Non-destructive spell targeting must not block bag slots")
    state.spellTargeting = false
    state.currentSpells = {}
    print("[PASS] Test F: Disenchant/Milling/Prospecting targeting protection")
end

-- Test G: Vendor mode + Emergency Auto-Buyback (ignores pre-existing buyback, avoids duplicate set false positive, handles rapid sales)
do
    state.merchantOpen = true
    -- Pre-existing buyback item from before opening vendor (even if itemID is now locked)
    state.buyback = { state.items[3001].link }
    state.boughtBackIndices = {}
    ns.Guards.OnMerchantShow()
    assertEq(ns.Guards.GetActiveBlockMode(), "SELL", "SELL block mode active by default")

    local triggeredOld = ns.Guards.CheckEmergencyBuyback()
    assertFalse(triggeredOld, "Must NOT buyback stale items from before MERCHANT_SHOW")

    -- Selling an unprotected duplicate Ring of Power (3003) while set piece is equipped MUST NOT trigger false buyback!
    table.insert(state.buyback, state.items[3003].link)
    local triggeredDup = ns.Guards.CheckEmergencyBuyback()
    assertFalse(triggeredDup, "Must NOT trigger false-positive buyback on unprotected duplicate of equipped set item")
    assertEq(#state.boughtBackIndices, 0, "BuybackItem must not fire for unprotected duplicate ring")

    -- Simulate another addon accidentally selling protected Tank Shield (3002) (now missing from set)
    state.equipmentSets[1].locations[17] = -1
    table.insert(state.buyback, state.items[3002].link)
    local triggeredNew = ns.Guards.CheckEmergencyBuyback()
    assertTrue(triggeredNew, "Must trigger emergency buyback for newly sold protected set shield")
    assertEq(#state.boughtBackIndices, 1, "BuybackItem should have been called once")

    -- Simulate TWO rapid consecutive protected sales (both locked 3001 and 4001)
    state.boughtBackIndices = {}
    table.insert(state.buyback, state.items[3001].link)
    table.insert(state.buyback, state.items[4001].link)
    local triggeredMulti = ns.Guards.CheckEmergencyBuyback()
    assertTrue(triggeredMulti, "Must buy back first of two rapid protected sales")
    assertEq(#state.boughtBackIndices, 2, "Must recursively buy back BOTH rapid protected sales")

    -- Restore shield location for later tests
    state.equipmentSets[1].locations[17] = { isBags = true, bag = 0, slot = 1 }
    ns.EquipmentSets.Refresh()
    print("[PASS] Test G: Vendor SELL block mode, duplicate-safe Emergency Buyback, and rapid multi-sale recovery")
end

-- Test H: Auto-Sell + individual chat logging + MerchantButton sync
do
    state.merchantOpen = true
    state.soldSlots = {}
    state.chatMessages = {}
    state.bags[0] = {
        [1] = { itemID = 1001, stackCount = 3 }, -- Grey junk (250c * 3 = 750c) -> SELL
        [2] = { itemID = 1002, stackCount = 1 }, -- Grey junk BUT locked! -> DO NOT SELL
        [3] = { itemID = 6001, stackCount = 1 }, -- Green BoE in Auto-Sell list (3500c) -> SELL
        [4] = { itemID = 2001, stackCount = 5 }, -- White Linen NOT in Auto-Sell -> DO NOT SELL
        [5] = { itemID = 3002, stackCount = 1 }, -- Equipment Set Shield -> DO NOT SELL
        [6] = { itemID = 5001, stackCount = 1, isQuest = true }, -- Quest item -> DO NOT SELL
        [7] = { itemID = 6948, stackCount = 1 }, -- Hearthstone (Default Essential) -> DO NOT SELL
    }
    state.equipmentSets[1].locations[17] = { isBags = true, bag = 0, slot = 5 }
    ns.EquipmentSets.Refresh()

    ns.Database.LockItem(1002)       -- Lock the grey Lucky Rock!
    ns.Database.AddAutoSellItem(6001) -- Add green BoE Trash Bracers to Auto-Sell list!

    local queue, stats = ns.AutoSell.ScanSellableItems()
    assertEq(stats.count, 2, "Exactly 2 stacks should be queued (1 grey + 1 custom Auto-Sell)")
    assertEq(stats.greyCount, 1, "1 grey item queued")
    assertEq(stats.listCount, 1, "1 custom Auto-Sell item queued")
    assertEq(stats.greyCopper, 750, "Grey subtotal copper should match 750c")
    assertEq(stats.listCopper, 3500, "Auto-Sell list subtotal copper should match 3500c")
    assertEq(stats.totalCopper, 750 + 3500, "Total estimated copper should match 4250c")

    -- Test MerchantButton sync EVEN IF MerchantFrame:IsShown() is momentarily false during MERCHANT_SHOW!
    state.merchantOpen = false
    ns.Guards.OnMerchantShow()
    ns.MerchantButton.OnMerchantShow()
    assertTrue(ns.MerchantButton.preview ~= nil, "Merchant money preview frame created")
    assertTrue(ns.MerchantButton.preview:IsShown(), "Preview pill shown even if MERCHANT_SHOW fires before MerchantFrame:Show()")
    assertTrue(tostring(ns.MerchantButton.preview.text:GetText()):find("42s 50c") ~= nil, "Preview pill shows formatted gold preview")
    state.merchantOpen = true

    state.chatMessages = {}
    local ok, soldStacks, earned = ns.AutoSell.SellAll(false)
    assertTrue(ok, "SellAll should succeed")
    assertEq(soldStacks, 2, "Should sell exactly 2 stacks")
    assertEq(earned, 4250, "Earned copper should match 4250c")
    assertEq(state.bags[0][1], nil, "Grey junk sold")
    assertEq(state.bags[0][3], nil, "Custom Auto-Sell green item sold")
    assertTrue(state.bags[0][2] ~= nil, "Locked grey rock MUST remain in bag")
    assertTrue(state.bags[0][4] ~= nil, "Unlisted white Linen MUST remain in bag")
    assertTrue(state.bags[0][5] ~= nil, "Equipment Set Shield MUST remain in bag")
    assertTrue(state.bags[0][6] ~= nil, "Quest item MUST remain in bag")
    assertTrue(state.bags[0][7] ~= nil, "Hearthstone MUST remain in bag")

    -- Verify individual chat logs for BOTH sold items + summary line!
    local joinedChat = table.concat(state.chatMessages, "\n")
    assertTrue(joinedChat:find("Worn Fur") ~= nil and joinedChat:find("x3") ~= nil, "Chat must log sold grey stack with count")
    assertTrue(joinedChat:find("BoE Trash Bracers") ~= nil, "Chat must log sold Auto-Sell list item")
    assertTrue(joinedChat:find("Sold 2 item stack") ~= nil, "Chat must log final sale summary")

    -- Async timer test: combat mid-batch stops AutoSell cleanly
    state.asyncMode = true
    state.timers = {}
    state.bags[0][1] = { itemID = 1001, stackCount = 1 }
    state.bags[0][3] = { itemID = 6001, stackCount = 1 }
    ns.AutoSell.SellAll(false)
    assertTrue(ns.AutoSell.isSelling, "AutoSell should still be active between async ticks")
    state.inCombat = true
    FlushTimers(1)
    assertFalse(ns.AutoSell.isSelling, "AutoSell must stop cleanly when entering combat")
    assertTrue(state.bags[0][3] ~= nil, "Second item must remain unsold after combat interruption")
    state.inCombat = false
    state.asyncMode = false
    state.timers = {}

    -- Test with sellGreyItems = false: still sells custom Auto-Sell list!
    ns.db.settings.sellGreyItems = false
    state.bags[0][1] = { itemID = 1001, stackCount = 1 } -- Grey
    state.bags[0][3] = { itemID = 6001, stackCount = 1 } -- Custom Auto-Sell
    local _, statsNoGrey = ns.AutoSell.ScanSellableItems()
    assertEq(statsNoGrey.count, 1, "With sellGreyItems=false, only custom Auto-Sell list item is queued")
    assertEq(statsNoGrey.listCount, 1, "listCount must be 1")

    -- Test autoSellOnOpen default is false (manual button only unless toggled on)
    assertFalse(ns.db.settings.autoSellOnOpen, "autoSellOnOpen should default to false")
    ns.AutoSell.OnMerchantShow()
    assertTrue(state.bags[0][3] ~= nil, "Should NOT auto-sell on open when autoSellOnOpen=false")

    ns.db.settings.autoSellOnOpen = true
    ns.AutoSell.OnMerchantShow()
    assertEq(state.bags[0][3], nil, "MUST auto-sell on open when autoSellOnOpen=true")
    ns.db.settings.autoSellOnOpen = false
    ns.db.settings.sellGreyItems = true
    print("[PASS] Test H: Auto-Sell engine, individual chat log, MerchantButton sync, and async combat stop")
end

-- Test I: Blizzard Options > AddOns registration (Settings API)
do
    local registeredName = nil
    local addedCategory = nil
    Settings = {
        RegisterCanvasLayoutCategory = function(panel, name)
            registeredName = name
            return { _panel = panel, _name = name }
        end,
        RegisterAddOnCategory = function(cat)
            addedCategory = cat
        end,
    }
    ns.ConfigFrame.RegisterBlizzardSettings()
    assertEq(registeredName, "Lock Inventory", "Must register under 'Lock Inventory' in Options > AddOns")
    assertTrue(addedCategory ~= nil, "Must call Settings.RegisterAddOnCategory")
    assertTrue(ns.ConfigFrame.blizzPanel ~= nil, "Blizzard options panel created")
    print("[PASS] Test I: Blizzard Options > AddOns panel registered via Settings API")
end

-- Test J: Pluggable Language Pack persistence across reload + live switching + key/format parity
do
    -- Simulate reload where saved language is "ptBR" BEFORE LockInventory_Locale_ptBR has loaded!
    ns.db.settings.language = "ptBR"
    ns.Database.Init()
    assertEq(ns.db.settings.language, "ptBR", "DB.Init() MUST NOT wipe saved 'ptBR' before locale pack loads!")
    assertEq(ns.GetLanguageSetting(), "ptBR", "Language override must preserve 'ptBR' pending pack registration")
    assertEq(LockInventoryAPI.GetActiveLocale(), "enUS", "Falls back cleanly to enUS until ptBR pack registers")

    -- Create ConfigFrame before switching language so we verify RefreshLocale updates ALL tabs
    local cfgFrame = ns.ConfigFrame.Create()
    assertEq(cfgFrame.panels[1].restoreBtn:GetText(), "Restore Defaults", "Tab 1 button starts in English")

    -- Load standalone companion language-pack addon -> should auto-activate saved ptBR immediately!
    local ptChunk = assert(loadfile(root .. "/LockInventory_Locale_ptBR/ptBR.lua"))
    ptChunk("LockInventory_Locale_ptBR", {})

    local registered = LockInventoryAPI.GetRegisteredLocales()
    assertEq(#registered, 2, "Should have 2 registered locales (enUS + ptBR)")
    assertEq(LockInventoryAPI.GetActiveLocale(), "ptBR", "Saved ptBR preference must auto-activate as soon as pack loads")
    assertEq(ns.L.TAB_PROTECTED, "Protegidos", "UI strings switch live to ptBR")
    assertEq(ns.Database.GetCategory("equipment").name, "Equipamento", "Built-in categories update live to ptBR")
    assertEq(cfgFrame.panels[1].restoreBtn:GetText(), "Restaurar Padrão", "RefreshLocale must update Tab 1 static buttons live")
    assertEq(cfgFrame.panels[3].importBtn:GetText(), "Importar Texto", "RefreshLocale must update Tab 3 static buttons live")

    -- Verify key & format placeholder parity between enUS.lua and ptBR.lua
    local origReg = ns.RegisterLocale
    local enTbl, ptTbl
    ns.RegisterLocale = function(code, _, tbl)
        if code == "enUS" then enTbl = tbl end
    end
    assert(loadfile(root .. "/Locales/enUS.lua"))("LockInventory", ns)
    ns.RegisterLocale = origReg

    local origApiReg = LockInventoryAPI.RegisterLocale
    LockInventoryAPI.RegisterLocale = function(code, _, tbl)
        if code == "ptBR" then ptTbl = tbl end
    end
    assert(loadfile(root .. "/LockInventory_Locale_ptBR/ptBR.lua"))("LockInventory_Locale_ptBR", {})
    LockInventoryAPI.RegisterLocale = origApiReg

    local function ExtractSpecs(str)
        local specs = {}
        for spec in tostring(str):gmatch("%%[sd]") do
            table.insert(specs, spec)
        end
        return table.concat(specs, ",")
    end
    for k, enVal in pairs(enTbl) do
        assertTrue(ptTbl[k] ~= nil, "Missing ptBR translation key: " .. tostring(k))
        assertEq(ExtractSpecs(ptTbl[k]), ExtractSpecs(enVal), "Format specifier mismatch for key: " .. tostring(k))
    end
    for k in pairs(ptTbl) do
        assertTrue(enTbl[k] ~= nil, "Extra unused ptBR key not in enUS: " .. tostring(k))
    end

    -- Switch back to enUS
    LockInventoryAPI.SetLanguage("enUS")
    assertEq(LockInventoryAPI.GetActiveLocale(), "enUS", "Active locale switched back to enUS")
    assertEq(cfgFrame.panels[1].restoreBtn:GetText(), "Restore Defaults", "Tab 1 static button restored to English")
    print("[PASS] Test J: Language pack reload persistence, full UI RefreshLocale, and enUS/ptBR parity")
end

-- Test K: Temporary Vendor Lock Bypass
do
    state.merchantOpen = true
    state.spellTargeting = false
    state.boughtBackIndices = {}
    state.buyback = {}
    ns.Guards.OnMerchantShow()
    assertFalse(ns.Guards.IsVendorBypassed(), "Bypass starts OFF when opening merchant")
    assertEq(ns.Guards.GetActiveBlockMode(), "SELL", "SELL block mode active by default")

    ns.Guards.ToggleVendorBypass()
    assertTrue(ns.Guards.IsVendorBypassed(), "Bypass toggled ON")
    assertEq(ns.Guards.GetActiveBlockMode(), nil, "SELL block mode paused while bypassed")

    table.insert(state.buyback, state.items[3002].link)
    local boughtBack = ns.Guards.CheckEmergencyBuyback()
    assertFalse(boughtBack, "Emergency buyback pauses during temporary vendor bypass")
    assertEq(#state.boughtBackIndices, 0, "BuybackItem must not fire while bypassed")

    state.bags[0][2] = { itemID = 1002, stackCount = 1 } -- Locked grey rock
    local shouldSellLocked = ns.Protection.ShouldAutoSell(0, 2)
    assertFalse(shouldSellLocked, "Auto-Sell must STILL skip protected items during temporary bypass")

    ns.Guards.OnMerchantClosed()
    assertFalse(ns.Guards.IsVendorBypassed(), "Bypass must auto-reset on MERCHANT_CLOSED")
    state.merchantOpen = true
    ns.Guards.OnMerchantShow()
    assertEq(ns.Guards.GetActiveBlockMode(), "SELL", "SELL block mode active again on next vendor visit")
    print("[PASS] Test K: Temporary Vendor Lock Bypass (toggle, pause buyback, keep Auto-Sell safe, auto-reset)")
end

-- Test L: Account vs Character Scope (LockInventoryCharDB) & Enchanter Override Scenario
do
    -- Account Auto-Sell has item 6001 (BoE Trash Bracers)
    ns.Database.AddAutoSellItem(6001, nil, "ACCOUNT")
    local inAccSell, sellScope = ns.Database.IsInAutoSellList(6001)
    assertTrue(inAccSell, "6001 should be in Account Auto-Sell")
    assertEq(sellScope, "ACCOUNT", "6001 scope should be ACCOUNT")

    -- On our Enchanter character, we lock 6001 in CHARACTER scope (keeps Account Auto-Sell intact for alts!)
    local okLock, _, _, usedScope = ns.Database.LockItem(6001, "equipment", nil, "CHARACTER")
    assertTrue(okLock, "Should lock 6001 in CHARACTER scope")
    assertEq(usedScope, "CHARACTER", "Lock scope must be CHARACTER")

    -- Protection ALWAYS wins on this character, while Account Auto-Sell remains intact for alts!
    local isProt, rCode, _, _, protScope = ns.Protection.Evaluate(nil, nil, 6001)
    assertTrue(isProt, "Character lock must protect 6001 on this character")
    assertEq(rCode, "MANUAL_LOCK", "Reason must be MANUAL_LOCK")
    assertEq(protScope, "CHARACTER", "Protection scope must be CHARACTER")
    assertTrue(ns.Database.IsInAutoSellList(6001, "ACCOUNT"), "Account Auto-Sell must remain untouched for alts")

    state.bags[0][8] = { itemID = 6001, stackCount = 1 }
    assertFalse(ns.Protection.ShouldAutoSell(0, 8), "ShouldAutoSell MUST respect Character Lock over Account Auto-Sell")

    -- Move locked item from CHARACTER to ACCOUNT with 1 click
    local moved, newScope = ns.Database.SetLockedItemScope(6001, "CHARACTER", "ACCOUNT")
    assertTrue(moved, "Should move lock from CHARACTER to ACCOUNT")
    assertEq(newScope, "ACCOUNT", "New scope must be ACCOUNT")
    assertEq(ns.Database.GetLockedItem(6001, "CHARACTER"), nil, "Removed from CHARACTER lockedItems")
    assertTrue(ns.Database.GetLockedItem(6001, "ACCOUNT") ~= nil, "Present in ACCOUNT lockedItems")
    assertFalse(ns.Database.IsInAutoSellList(6001, "ACCOUNT"), "Moving lock to ACCOUNT clears conflicting ACCOUNT Auto-Sell")

    -- Clean up
    ns.Database.UnlockItem(6001, "ACCOUNT")
    print("[PASS] Test L: Account vs Character scopes (LockInventoryCharDB), Enchanter override, and scope switching")
end

-- Test M: Export / Import by Groups + Checksum Validation + In-Game Multi-Chunk Sharing
do
    local okCat, raidKey = ns.Database.CreateCategory("Raid Night")
    assertTrue(okCat, "Create custom category Raid Night")
    ns.Database.LockItem(3001, raidKey, nil, "CHARACTER")
    ns.Database.LockItem(4001, raidKey, nil, "CHARACTER")
    ns.Database.AddAutoSellItem(6001, nil, "ACCOUNT")

    -- Export just the Raid Night group
    local groupStr, summary = ns.Share.ExportCategory(raidKey, "ALL")
    assertTrue(groupStr ~= nil, "Should export Raid Night group")
    assertEq(summary.protectedCount, 2, "Group export should have 2 items")
    assertFalse(groupStr:find("|") ~= nil, "Export string must not contain WoW pipe characters")

    -- Tampered checksum must be rejected
    local tampered = groupStr:sub(1, -2) .. (groupStr:sub(-1) == "a" and "b" or "a")
    local badDecoded, badErr = ns.Share.Decode(tampered)
    assertEq(badDecoded, nil, "Tampered string must fail decode")
    assertEq(badErr, "CHECKSUM_MISMATCH", "Must report CHECKSUM_MISMATCH")

    -- Export Full bundle (Protected + Auto-Sell)
    local fullStr = ns.Share.ExportAll("ALL")
    assertTrue(fullStr ~= nil, "Full export must succeed")

    -- Delete category & items, then Import into CHARACTER scope
    ns.Database.DeleteCategory(raidKey)
    ns.Database.UnlockItem(3001)
    ns.Database.UnlockItem(4001)
    assertEq(ns.Database.GetCategory(raidKey), nil, "Category deleted before import test")

    local impOk, report = ns.Share.Import(groupStr, { scope = "CHARACTER", mode = "MERGE" })
    assertTrue(impOk, "Import must succeed")
    assertEq(report.addedProtected, 2, "Should import 2 protected items")
    assertEq(report.scope, "CHARACTER", "Imported into CHARACTER scope")
    assertTrue(ns.Database.GetLockedItem(3001, "CHARACTER") ~= nil, "3001 restored into CHARACTER scope")
    assertTrue(ns.Database.GetLockedItem(4001, "CHARACTER") ~= nil, "4001 restored into CHARACTER scope")

    -- In-Game Multi-Chunk Sharing via SendAddonMessage + OnAddonMessage reassembly
    state.sentAddonMessages = {}
    local receivedOffer = nil
    ns.RegisterCallback("SHARE_RECEIVED", function(offer)
        receivedOffer = offer
    end)

    -- Force small chunk size to verify multi-chunk splitting & reassembly!
    local origChunkSize = ns.Share.CHUNK_SIZE
    ns.Share.CHUNK_SIZE = 24
    local sentOk, numChunks = ns.Share.SendInGame(fullStr, "WHISPER", "FriendHero")
    ns.Share.CHUNK_SIZE = origChunkSize

    assertTrue(sentOk, "SendInGame WHISPER must succeed")
    assertTrue(numChunks >= 2, "Small chunk size should split payload into multiple chunks")
    assertEq(#state.sentAddonMessages, numChunks, "Should send exact chunk count over C_ChatInfo")

    -- Feed all sent chunks into OnAddonMessage as if received from FriendHero
    for _, pkt in ipairs(state.sentAddonMessages) do
        ns.Share.OnAddonMessage(pkt.prefix, pkt.message, pkt.channel, "FriendHero-Forever")
    end
    assertTrue(receivedOffer ~= nil, "Receiver must reassemble chunks and fire SHARE_RECEIVED")
    assertEq(receivedOffer.sender, "FriendHero-Forever", "Offer records sender name")
    assertTrue(receivedOffer.decoded.totalProtected >= 2, "Decoded offer contains protected items")
    assertTrue(receivedOffer.decoded.totalAutoSell >= 1, "Decoded offer contains Auto-Sell items")
    print("[PASS] Test M: Export/Import groups, Adler-32 checksum, and multi-chunk in-game sharing")
end

-- Test N: BagOverlays LeftButton Pass-Through in SELL mode vs full block in DISENCHANT + Baganator API
do
    local mockBagBtn = NewWidget()
    mockBagBtn.bagID = 0
    mockBagBtn.slotID = 4
    state.bags[0][4] = { itemID = 3001 }
    ns.Database.LockItem(3001, "equipment", nil, "ACCOUNT")

    -- In SELL mode, blocker passes LeftButton through (only blocks RightButtonUp)
    state.merchantOpen = true
    state.spellTargeting = false
    ns.Guards.OnMerchantShow()
    ns.BagOverlays.UpdateButton(mockBagBtn)
    assertTrue(mockBagBtn._lockInvBlocker:IsShown(), "Blocker shown in SELL mode")
    assertEq(mockBagBtn._lockInvBlocker._passThrough[1], "LeftButton", "SELL blocker passes LeftButton through")
    assertEq(mockBagBtn._lockInvBlocker._clicks[1], "RightButtonUp", "SELL blocker intercepts RightButtonUp")

    -- In DISENCHANT mode, blocker blocks BOTH Left and Right buttons
    state.spellTargeting = true
    state.currentSpells = { [13262] = true }
    ns.BagOverlays.UpdateButton(mockBagBtn)
    assertEq(#mockBagBtn._lockInvBlocker._passThrough, 0, "DISENCHANT blocker does NOT pass LeftButton through")
    assertEq(#mockBagBtn._lockInvBlocker._clicks, 2, "DISENCHANT blocker intercepts both Left and Right clicks")
    state.spellTargeting = false
    state.currentSpells = {}

    -- Verify Baganator corner widget registration
    local baganatorRegistered = false
    Baganator = {
        API = {
            RegisterCornerWidget = function(_, id)
                if id == "lockinventory_status" then
                    baganatorRegistered = true
                end
            end,
            RequestItemButtonsRefresh = function() end,
        },
    }
    ns.BagOverlays._baganatorRegistered = false
    ns.BagOverlays.RegisterThirdPartyBagHooks()
    assertTrue(baganatorRegistered, "Must register Baganator corner widget when Baganator API is present")
    print("[PASS] Test N: BagOverlays LeftButton pass-through in SELL mode, DISENCHANT full block, and Baganator API")
end

print("\nALL TESTS PASSED SUCCESSFULLY!")
