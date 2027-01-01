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
    bankOpen = false,
    purchasedBankSlots = 2,
    bagSizes = {},  -- optional override per bagID (default 16 for bags, 28 for main bank)
    bagTypes = {},  -- optional bagType bitmask per bagID (e.g., 32 = Herb Bag)
    bagNames = {},  -- optional bag name per bagID
    bagSlotFlags = {}, -- optional Blizzard bag slot flags [bag][flag] = true
    sortRightToLeft = false,
    backpackAutosortDisabled = false,
    spellTargeting = false,
    currentSpells = {},
    altDown = false,
    ctrlDown = false,
    shiftDown = false,
    inGroup = true,
    inRaid = false,
    inGuild = true,
    cursor = nil, -- { "item", itemID, link, amount, srcBag, srcSlot, isSplit }
    bags = {},    -- [bag][slot] = { itemID, hyperlink, quality, stackCount, isLocked, hasNoValue, isQuest }
    items = {
        -- [itemID] = { name, link, quality, sellPrice, classID, family, maxStack, isCraftingReagent, subClassID, equipLoc, iLevel }
        [6948]  = { name = "Hearthstone", link = "|cffffffff|Hitem:6948::::::::60:::::|h[Hearthstone]|h|r", quality = 1, sellPrice = 0, classID = 15, maxStack = 1 },
        [2901]  = { name = "Mining Pick", link = "|cffffffff|Hitem:2901::::::::60:::::|h[Mining Pick]|h|r", quality = 1, sellPrice = 10, classID = 2, maxStack = 1 },
        [1001]  = { name = "Worn Fur", link = "|cff9d9d9d|Hitem:1001::::::::60:::::|h[Worn Fur]|h|r", quality = 0, sellPrice = 250, classID = 15 },
        [1002]  = { name = "Lucky Grey Rock", link = "|cff9d9d9d|Hitem:1002::::::::60:::::|h[Lucky Grey Rock]|h|r", quality = 0, sellPrice = 100, classID = 15 },
        [2001]  = { name = "Linen Cloth", link = "|cffffffff|Hitem:2001::::::::60:::::|h[Linen Cloth]|h|r", quality = 1, sellPrice = 50, classID = 7, subClassID = 5, isCraftingReagent = true },
        [2002]  = { name = "Black Lotus", link = "|cff0070dd|Hitem:2002::::::::60:::::|h[Black Lotus]|h|r", quality = 3, sellPrice = 500, classID = 7, subClassID = 9, family = 32, maxStack = 20, isCraftingReagent = true },
        [2003]  = { name = "Unprotected Herb", link = "|cffffffff|Hitem:2003::::::::60:::::|h[Unprotected Herb]|h|r", quality = 1, sellPrice = 80, classID = 7, subClassID = 9, family = 32, maxStack = 20, isCraftingReagent = true },
        [2004]  = { name = "Arcanite Bar", link = "|cff1eff00|Hitem:2004::::::::60:::::|h[Arcanite Bar]|h|r", quality = 2, sellPrice = 400, classID = 7, subClassID = 7, maxStack = 20, isCraftingReagent = true },
        [3001]  = { name = "Sword of Forever", link = "|cff1eff00|Hitem:3001::::::::60:::::|h[Sword of Forever]|h|r", quality = 2, sellPrice = 5000, classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON", iLevel = 60, maxStack = 1 },
        [3002]  = { name = "Tank Shield", link = "|cff0070dd|Hitem:3002::::::::60:::::|h[Tank Shield]|h|r", quality = 3, sellPrice = 12000, classID = 4, subClassID = 6, equipLoc = "INVTYPE_SHIELD", iLevel = 65, maxStack = 1 },
        [3003]  = { name = "Ring of Power", link = "|cff0070dd|Hitem:3003::::::::60:::::|h[Ring of Power]|h|r", quality = 3, sellPrice = 9000, classID = 4, subClassID = 0, equipLoc = "INVTYPE_FINGER", iLevel = 63, maxStack = 1 },
        [3004]  = { name = "ItemRack Trinket", link = "|cffa335ee|Hitem:3004::::::::60:::::|h[ItemRack Trinket]|h|r", quality = 4, sellPrice = 15000, classID = 4, subClassID = 0, equipLoc = "INVTYPE_TRINKET", iLevel = 70, maxStack = 1 },
        [4001]  = { name = "Major Healing Potion", link = "|cffffffff|Hitem:4001::::::::60:::::|h[Major Healing Potion]|h|r", quality = 1, sellPrice = 300, classID = 0, subClassID = 1, maxStack = 20 },
        [4002]  = { name = "Roasted Quail", link = "|cffffffff|Hitem:4002::::::::60:::::|h[Roasted Quail]|h|r", quality = 1, sellPrice = 100, classID = 0, subClassID = 5, maxStack = 20 },
        [5001]  = { name = "Mysterious Quest Scroll", link = "|cffffffff|Hitem:5001::::::::60:::::|h[Mysterious Quest Scroll]|h|r", quality = 1, sellPrice = 50, classID = 12, maxStack = 1 },
        [6001]  = { name = "BoE Trash Bracers", link = "|cff1eff00|Hitem:6001::::::::60:::::|h[BoE Trash Bracers]|h|r", quality = 2, sellPrice = 3500, classID = 4, subClassID = 1, equipLoc = "INVTYPE_WRIST", iLevel = 55, maxStack = 1 },
    },
    equipmentSets = {},
    buyback = {},
    soldSlots = {},
    splitSells = {},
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
NUM_BANKBAGSLOTS = 6
BANK_CONTAINER = -1
GetNumBankSlots = function() return state.purchasedBankSlots, state.purchasedBankSlots >= (NUM_BANKBAGSLOTS or 7) end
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
BankFrame = {
    IsShown = function() return state.bankOpen end,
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
    local w = { _scripts = {}, _shown = true, _checked = false, _text = "", _texture = nil, _width = 0, _passThrough = nil, _clicks = nil }
    local mt = {
        __index = function(self, k)
            if k == "SetScript" then return function(_, ev, fn) self._scripts[ev] = fn end
            elseif k == "HookScript" then return function(_, ev, fn) self._scripts[ev] = fn end
            elseif k == "Show" then return function()
                self._shown = true
                if self._scripts["OnShow"] then self._scripts["OnShow"](self) end
            end
            elseif k == "Hide" then return function()
                self._shown = false
                if self._scripts["OnHide"] then self._scripts["OnHide"](self) end
            end
            elseif k == "SetShown" then return function(_, v) self._shown = v and true or false end
            elseif k == "IsShown" then return function() return self._shown end
            elseif k == "SetText" then return function(_, t) self._text = t end
            elseif k == "GetText" then return function() return self._text end
            elseif k == "GetStringWidth" then return function() return #tostring(self._text or "") * 6 end
            elseif k == "SetTexture" then return function(_, tex) self._texture = tex end
            elseif k == "GetTexture" then return function() return self._texture end
            elseif k == "SetWidth" then return function(_, width) self._width = width end
            elseif k == "GetWidth" then return function() return self._width end
            elseif k == "SetChecked" then return function(_, v) self._checked = v and true or false end
            elseif k == "GetChecked" then return function() return self._checked end
            elseif k == "GetFrameLevel" then return function() return 10 end
            elseif k == "SetPassThroughButtons" then return function(_, ...) self._passThrough = { ... } end
            elseif k == "RegisterForClicks" then return function(_, ...) self._clicks = { ... } end
            elseif k == "CreateTexture" or k == "CreateFontString" then return function() return NewWidget() end
            elseif k == "HasFocus" then return function() return false end
            elseif k == "IsMouseOver" then return function() return false end
            elseif k == "TitleText" or k == "TitleContainer"
                or k == "_lockInvBadge" or k == "_lockInvBlocker" or k == "_rows"
                or k == "GetBagID" or k == "GetSlotIndex" or k == "GetParent" or k == "GetID"
                or k == "EnumerateValidItems" then
                return nil
            else return function() end end
        end
    }
    return setmetatable(w, mt)
end
CreateFrame = function()
    state.lastFrame = NewWidget()
    return state.lastFrame
end
hooksecurefunc = function() end

ContainerFrameCombinedBags = NewWidget()
ContainerFrameCombinedBags.MoneyFrame = NewWidget()
ContainerFrameCombinedBags._shown = false
ContainerFrame1 = NewWidget()
ContainerFrame1.MoneyFrame = NewWidget()
ContainerFrame1._shown = false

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
        if state.bagSizes[bag] ~= nil then
            return state.bagSizes[bag]
        end
        if not state.bags[bag] then
            return 0
        end
        return (bag == BANK_CONTAINER) and 28 or 16
    end,
    GetContainerNumFreeSlots = function(bag)
        local total = C_Container.GetContainerNumSlots(bag)
        local free = 0
        for s = 1, total do
            if not (state.bags[bag] and state.bags[bag][s]) then
                free = free + 1
            end
        end
        return free, state.bagTypes[bag] or 0
    end,
    GetBagName = function(bag)
        return state.bagNames[bag]
    end,
    GetSortBagsRightToLeft = function()
        return state.sortRightToLeft == true
    end,
    GetBackpackAutosortDisabled = function()
        return state.backpackAutosortDisabled == true
    end,
    GetBagSlotFlag = function(bag, flag)
        return state.bagSlotFlags[bag] and state.bagSlotFlags[bag][flag] == true or false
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
            table.insert(state.soldSlots, { bag = bag, slot = slot, itemID = item.itemID, count = item.stackCount or 1 })
            state.bags[bag][slot] = nil
        end
    end,
    SplitContainerItem = function(bag, slot, amount)
        local item = state.bags[bag] and state.bags[bag][slot]
        if item and amount and amount > 0 and amount < (item.stackCount or 1) then
            local meta = state.items[item.itemID]
            state.cursor = { "item", item.itemID, item.hyperlink or (meta and meta.link), amount, bag, slot, true }
        end
    end,
    PickupContainerItem = function(bag, slot)
        state.bags[bag] = state.bags[bag] or {}
        if not state.cursor then
            local item = state.bags[bag][slot]
            if item then
                local meta = state.items[item.itemID]
                state.cursor = { "item", item.itemID, item.hyperlink or (meta and meta.link), item.stackCount or 1, bag, slot, false }
            end
            return
        end
        if state.cursor[1] == "item" then
            local cItemID, cLink, cAmt, srcBag, srcSlot, isSplit =
                state.cursor[2], state.cursor[3], state.cursor[4] or 1, state.cursor[5], state.cursor[6], state.cursor[7]
            if srcBag == bag and srcSlot == slot then
                state.cursor = nil
                return
            end
            local dst = state.bags[bag][slot]
            local src = srcBag ~= nil and srcSlot ~= nil and state.bags[srcBag] and state.bags[srcBag][srcSlot]
            local maxStack = (state.items[cItemID] and state.items[cItemID].maxStack) or 20
            if not dst then
                state.bags[bag][slot] = { itemID = cItemID, hyperlink = cLink, stackCount = cAmt }
                if src then
                    if isSplit then
                        src.stackCount = (src.stackCount or 1) - cAmt
                        if src.stackCount <= 0 then state.bags[srcBag][srcSlot] = nil end
                    else
                        state.bags[srcBag][srcSlot] = nil
                    end
                end
            elseif dst.itemID == cItemID and (dst.stackCount or 1) < maxStack then
                local space = maxStack - (dst.stackCount or 1)
                local moved = math.min(cAmt, space)
                dst.stackCount = (dst.stackCount or 1) + moved
                if src then
                    src.stackCount = (src.stackCount or 1) - moved
                    if src.stackCount <= 0 then state.bags[srcBag][srcSlot] = nil end
                end
            else
                -- Swap whole stacks
                if src and not isSplit then
                    state.bags[bag][slot] = src
                    state.bags[srcBag][srcSlot] = dst
                end
            end
            state.cursor = nil
        end
    end,
}

SellCursorItem = function()
    if state.cursor and state.cursor[1] == "item" then
        local itemID, amount, bag, slot = state.cursor[2], state.cursor[4] or 1, state.cursor[5], state.cursor[6]
        if bag ~= nil and slot ~= nil and state.bags[bag] and state.bags[bag][slot] then
            local cur = state.bags[bag][slot]
            cur.stackCount = (cur.stackCount or 1) - amount
            if cur.stackCount <= 0 then
                state.bags[bag][slot] = nil
            end
        end
        table.insert(state.splitSells, { bag = bag, slot = slot, itemID = itemID, count = amount })
        state.cursor = nil
    end
end

C_Item = {
    GetItemInfo = function(item)
        local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
        local m = id and state.items[id]
        if not m then return nil end
        return m.name, m.link, m.quality, m.iLevel or 60, 60, "", "", m.maxStack or 20, m.equipLoc or "", 134400, m.sellPrice, m.classID, m.subClassID or 0, 0, m.expacID or 0, nil, m.isCraftingReagent == true
    end,
    GetItemInfoInstant = function(item)
        local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
        local m = id and state.items[id]
        if not m then return nil end
        return id, "", "", m.equipLoc or "", 134400, m.classID, m.subClassID or 0
    end,
    GetItemFamily = function(item)
        local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
        local m = id and state.items[id]
        return (m and m.family) or 0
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
local eventFrame = state.lastFrame -- Bootstrap.lua loads last and creates only this frame
local function FireEvent(event, ...)
    eventFrame._scripts.OnEvent(eventFrame, event, ...)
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
    MerchantSellAllJunkButton = NewWidget()
    MerchantSellAllJunkButton.Icon = NewWidget()
    ns.MerchantButton.OnMerchantShow()
    assertTrue(ns.MerchantButton.button ~= nil, "Sell junk button covered")
    assertEq(ns.MerchantButton.button.countText:GetText(), "2", "Count shown even if MERCHANT_SHOW fires before MerchantFrame:Show()")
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
    assertEq(cfgFrame.panels[4].importBtn:GetText(), "Importar Texto", "RefreshLocale must update Tab 3 static buttons live")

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

-- Test K: Temporary Protection Lock / Unlock Button on Bag Window (Delete, Disenchant, Vendor, Locale, Auto-Reset)
do
    -- Ensure MerchantFrame no longer owns the bypass button
    assertEq(ns.MerchantButton.bypassBtn, nil, "MerchantButton must not own bypassBtn anymore")

    -- Initialize BagLockButton on Blizzard bag frames
    ns.BagLockButton.Init()
    assertTrue(ns.BagLockButton.combinedBtn ~= nil, "BagLockButton attached to ContainerFrameCombinedBags")
    assertTrue(ns.BagLockButton.backpackBtn ~= nil, "BagLockButton attached to ContainerFrame1")

    local bagBtn = ns.BagLockButton.combinedBtn
    ContainerFrameCombinedBags:Show()
    ContainerFrame1._shown = false

    -- Initial locked state (closed padlock + localized "Locked")
    assertFalse(ns.Guards.IsProtectionBypassed(), "Protection bypass starts OFF")
    assertEq(bagBtn.icon:GetTexture(), ns.Constants.ICONS.LOCK_CLOSED, "Closed padlock icon when locked")
    assertEq(bagBtn.text:GetText(), "Locked", "enUS label is Locked")

    -- Prepare locked Sword 3001 for Delete / Disenchant tests WITHOUT any merchant open
    state.merchantOpen = false
    ns.Guards.OnMerchantClosed()
    ns.Database.LockItem(3001)
    state.bags[0][4] = { itemID = 3001 }

    -- Click Bag Lock button (LeftButton) while NO merchant is open -> Unlocked!
    bagBtn._scripts["OnClick"](bagBtn, "LeftButton")
    assertTrue(ns.Guards.IsProtectionBypassed(), "Clicking Bag Lock button toggles bypass ON without merchant")
    assertEq(bagBtn.icon:GetTexture(), ns.Constants.ICONS.LOCK_OPEN, "Open padlock icon when unlocked")
    assertEq(bagBtn.text:GetText(), "Unlocked", "enUS label is Unlocked")

    -- Live locale switch updates bag button label to ptBR ("Desbloqueado" / "Bloqueado")
    LockInventoryAPI.SetLanguage("ptBR")
    assertEq(bagBtn.text:GetText(), "Desbloqueado", "ptBR label updates live to Desbloqueado when unlocked")

    -- Delete / Destroy of protected item MUST be allowed while unlocked!
    state.hiddenPopups = {}
    state.cursor = { "item", 3001, state.items[3001].link }
    ns.Guards.OnPickupContainerItem(0, 4)
    local blockedDeleteWhileUnlocked = ns.Guards.CheckAndBlockDelete("DELETE_GOOD_ITEM")
    assertFalse(blockedDeleteWhileUnlocked, "Protected item deletion MUST be allowed while temporarily unlocked")
    assertTrue(state.cursor ~= nil, "Cursor stays intact when deletion is allowed")
    state.cursor = nil

    -- Disenchant targeting MUST also be bypassed while unlocked
    state.spellTargeting = true
    state.currentSpells = { [13262] = true }
    assertEq(ns.Guards.GetActiveBlockMode(), nil, "DISENCHANT block mode paused while unlocked")
    state.spellTargeting = false
    state.currentSpells = {}

    -- Opening a merchant while bags are already unlocked keeps bypass active (does not silently re-lock)
    state.merchantOpen = true
    state.boughtBackIndices = {}
    state.buyback = {}
    ns.Guards.OnMerchantShow()
    assertTrue(ns.Guards.IsProtectionBypassed(), "Opening merchant keeps bag unlock active")
    assertEq(ns.Guards.GetActiveBlockMode(), nil, "SELL block mode paused while unlocked")

    -- Emergency buyback pauses while unlocked
    table.insert(state.buyback, state.items[3002].link)
    local boughtBack = ns.Guards.CheckEmergencyBuyback()
    assertFalse(boughtBack, "Emergency buyback pauses during temporary bypass")
    assertEq(#state.boughtBackIndices, 0, "BuybackItem must not fire while unlocked")

    -- Auto-Sell MUST STILL skip protected items even while unlocked!
    state.bags[0][2] = { itemID = 1002, stackCount = 1 } -- Locked grey rock
    local shouldSellLocked = ns.Protection.ShouldAutoSell(0, 2)
    assertFalse(shouldSellLocked, "Auto-Sell must STILL skip protected items while unlocked")

    -- Closing the bag window automatically re-locks protection!
    ContainerFrameCombinedBags:Hide()
    assertFalse(ns.Guards.IsProtectionBypassed(), "Closing all Blizzard bag frames auto-re-enables protection")
    assertEq(bagBtn.icon:GetTexture(), ns.Constants.ICONS.LOCK_CLOSED, "Icon resets to closed padlock on bag close")
    assertEq(bagBtn.text:GetText(), "Bloqueado", "ptBR label resets to Bloqueado on bag close")
    assertEq(ns.Guards.GetActiveBlockMode(), "SELL", "SELL block mode active again immediately after bag close")

    -- Delete of protected item is blocked again once re-locked
    state.hiddenPopups = {}
    state.cursor = { "item", 3001, state.items[3001].link }
    ns.Guards.OnPickupContainerItem(0, 4)
    assertTrue(ns.Guards.CheckAndBlockDelete("DELETE_GOOD_ITEM"), "Protected deletion blocked again once re-locked")
    state.cursor = nil

    -- Switch back to enUS and verify Right-Click menu scoped unlock modes (QUEST vs PROTECTED vs ALL)
    LockInventoryAPI.SetLanguage("enUS")
    assertEq(bagBtn.text:GetText(), "Locked", "enUS label restored to Locked")

    -- Prepare both a locked Sword (3001) and a Quest item (5001)
    ContainerFrameCombinedBags:Show()
    state.bags[0][4] = { itemID = 3001 }
    state.bags[0][6] = { itemID = 5001, isQuest = true }
    local swordSlotBtn = NewWidget()
    swordSlotBtn.bagID = 0
    swordSlotBtn.slotID = 4
    local questSlotBtn = NewWidget()
    questSlotBtn.bagID = 0
    questSlotBtn.slotID = 6

    -- Right-Click opens the Unlock Mode menu
    bagBtn._scripts["OnClick"](bagBtn, "RightButton")
    assertTrue(ns.BagLockButton.menu ~= nil and ns.BagLockButton.menu:IsShown(), "Right-Click opens Unlock Mode menu")
    assertEq(ns.BagLockButton.menu.rows[3].label:GetText(), "Unlock: Quests", "Menu row 3 label in enUS")

    -- Select row 3: Unlock: Quests (mode = QUEST)
    ns.BagLockButton.menu.rows[3]._scripts["OnClick"](ns.BagLockButton.menu.rows[3])
    assertFalse(ns.BagLockButton.menu:IsShown(), "Menu closes after selecting an option")
    assertEq(ns.Guards.GetBypassMode(), "QUEST", "Bypass mode set to QUEST")
    assertEq(bagBtn.icon:GetTexture(), ns.Constants.ICONS.LOCK_OPEN, "Open padlock shown for QUEST unlock")
    assertEq(bagBtn.text:GetText(), "Unlocked: Quests", "Button shows Unlocked: Quests in enUS")

    -- In QUEST mode: deleting Quest item 5001 is ALLOWED, deleting Locked sword 3001 is STILL BLOCKED!
    state.cursor = { "item", 5001, state.items[5001].link }
    ns.Guards.OnPickupContainerItem(0, 6)
    assertFalse(ns.Guards.CheckAndBlockDelete("DELETE_QUEST_ITEM"), "QUEST mode allows deleting quest item")
    state.cursor = { "item", 3001, state.items[3001].link }
    ns.Guards.OnPickupContainerItem(0, 4)
    assertTrue(ns.Guards.CheckAndBlockDelete("DELETE_GOOD_ITEM"), "QUEST mode STILL blocks deleting locked item")
    state.cursor = nil

    -- In QUEST mode at a merchant: quest slot blocker hides, locked sword slot blocker stays shown!
    state.merchantOpen = true
    ns.Guards.OnMerchantShow()
    ns.BagOverlays.UpdateButton(questSlotBtn)
    ns.BagOverlays.UpdateButton(swordSlotBtn)
    assertFalse(questSlotBtn._lockInvBlocker:IsShown(), "QUEST mode removes vendor overlay from quest item")
    assertTrue(swordSlotBtn._lockInvBlocker:IsShown(), "QUEST mode keeps vendor overlay on locked sword")

    -- Emergency buyback in QUEST mode: ignores quest item, STILL buys back locked sword!
    state.buyback = {}
    state.boughtBackIndices = {}
    ns.Guards.SyncBuybackSnapshot()
    table.insert(state.buyback, state.items[5001].link)
    assertFalse(ns.Guards.CheckEmergencyBuyback(), "QUEST mode does not buy back quest item")
    table.insert(state.buyback, state.items[3001].link)
    assertTrue(ns.Guards.CheckEmergencyBuyback(), "QUEST mode STILL buys back locked sword")
    assertEq(#state.boughtBackIndices, 1, "Buyback triggered once for locked sword")

    -- Select row 4: Unlock: Protected (mode = PROTECTED)
    bagBtn._scripts["OnClick"](bagBtn, "RightButton")
    ns.BagLockButton.menu.rows[4]._scripts["OnClick"](ns.BagLockButton.menu.rows[4])
    assertEq(ns.Guards.GetBypassMode(), "PROTECTED", "Bypass mode set to PROTECTED")
    assertEq(bagBtn.text:GetText(), "Unlocked: Prot.", "Button shows Unlocked: Prot. in enUS")

    -- Verify ptBR translation of partial mode label & menu
    LockInventoryAPI.SetLanguage("ptBR")
    assertEq(bagBtn.text:GetText(), "Desbl.: Prot.", "ptBR label updates live to Desbl.: Prot.")
    assertEq(ns.BagLockButton.menu.rows[4].label:GetText(), "Desbloquear: Protegidos", "ptBR menu row 4 translated")
    LockInventoryAPI.SetLanguage("enUS")

    -- In PROTECTED mode: deleting Locked sword 3001 is ALLOWED, deleting Quest item 5001 is STILL BLOCKED!
    state.cursor = { "item", 3001, state.items[3001].link }
    ns.Guards.OnPickupContainerItem(0, 4)
    assertFalse(ns.Guards.CheckAndBlockDelete("DELETE_GOOD_ITEM"), "PROTECTED mode allows deleting locked sword")
    state.cursor = { "item", 5001, state.items[5001].link }
    ns.Guards.OnPickupContainerItem(0, 6)
    assertTrue(ns.Guards.CheckAndBlockDelete("DELETE_QUEST_ITEM"), "PROTECTED mode STILL blocks deleting quest item")
    state.cursor = nil

    -- In PROTECTED mode at merchant: locked sword overlay hides, quest item overlay stays shown!
    ns.BagOverlays.UpdateButton(questSlotBtn)
    ns.BagOverlays.UpdateButton(swordSlotBtn)
    assertTrue(questSlotBtn._lockInvBlocker:IsShown(), "PROTECTED mode keeps vendor overlay on quest item")
    assertFalse(swordSlotBtn._lockInvBlocker:IsShown(), "PROTECTED mode removes vendor overlay from locked sword")

    -- Left-Click while in partial mode (PROTECTED) re-locks everything immediately!
    bagBtn._scripts["OnClick"](bagBtn, "LeftButton")
    assertEq(ns.Guards.GetBypassMode(), "NONE", "Left-Click from partial unlock immediately re-locks all")
    assertFalse(ns.Guards.IsProtectionBypassed(), "Protection active again")

    -- Verify /li bypass slash command with optional mode + resets on MERCHANT_CLOSED when no Blizzard bag is open
    ContainerFrameCombinedBags:Hide()
    state.merchantOpen = false
    SlashCmdList["LOCKINVENTORY"]("bypass quest")
    assertEq(ns.Guards.GetBypassMode(), "QUEST", "/li bypass quest activates QUEST mode anywhere")
    SlashCmdList["LOCKINVENTORY"]("bypass off")
    assertEq(ns.Guards.GetBypassMode(), "NONE", "/li bypass off re-locks")
    SlashCmdList["LOCKINVENTORY"]("bypass")
    assertEq(ns.Guards.GetBypassMode(), "ALL", "/li bypass toggles ALL mode even when merchant is closed")
    state.merchantOpen = true
    ns.Guards.OnMerchantShow()
    ns.Guards.OnMerchantClosed()
    assertFalse(ns.Guards.IsProtectionBypassed(), "MERCHANT_CLOSED resets bypass when no Blizzard bag is open")

    print("[PASS] Test K: Bag Lock/Unlock button & Right-Click menu (All/Quests/Protected, icons, enUS/ptBR, guards, auto-reset)")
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

-- Test O: Minimum Keep (minKeep) on Protected Items (manual excess selling + grey excess + scope switch)
do
    state.bags = { [0] = {} }
    ns.Database.UnlockItem(4001, "ACCOUNT")
    ns.Database.UnlockItem(4001, "CHARACTER")
    ns.Database.RemoveAutoSellItem(4001, "ACCOUNT")
    ns.Database.RemoveAutoSellItem(4001, "CHARACTER")

    -- Lock Major Healing Potion (4001) keeping at least 20
    ns.Database.LockItem(4001, "consumable", nil, "ACCOUNT", 20)
    assertEq(ns.Database.GetLockedItem(4001, "ACCOUNT").minKeep, 20, "Locked item stores minKeep=20")

    -- Bags have 20 + 5 = 25 potions -> stack of 20 protected, stack of 5 unlocked (excess)
    state.bags[0][1] = { itemID = 4001, stackCount = 20 }
    state.bags[0][2] = { itemID = 4001, stackCount = 5 }

    local protFull, rCode, rText = ns.Protection.Evaluate(0, 1, 4001)
    assertTrue(protFull, "Stack of 20 must be protected to keep min 20")
    assertEq(rCode, "MANUAL_LOCK", "Reason code stays MANUAL_LOCK")
    assertTrue(tostring(rText):find("20") ~= nil, "Reason text mentions minKeep 20")

    local protExcess = ns.Protection.Evaluate(0, 2, 4001)
    assertFalse(protExcess, "Excess stack of 5 must be unlocked for manual selling")

    -- Locked item NOT in Auto-Sell and NOT grey -> Auto-Sell must NOT sell the excess stack
    local sellCountLockedOnly = ns.Protection.GetAutoSellAmount(0, 2)
    assertEq(sellCountLockedOnly, 0, "Locked-only item excess must not be auto-sold unless in Auto-Sell or grey")

    -- Single stack of 20 with minKeep=15 -> slot must remain protected against right-click selling whole stack
    state.bags[0] = { [1] = { itemID = 4001, stackCount = 20 } }
    ns.Database.SetLockedItemMinKeep(4001, 15, "ACCOUNT")
    assertTrue(ns.Protection.Evaluate(0, 1, 4001), "Partial stack 20 with minKeep=15 must stay manually protected")

    -- Moving scope preserves minKeep
    local moved = ns.Database.SetLockedItemScope(4001, "ACCOUNT", "CHARACTER")
    assertTrue(moved, "Scope switch succeeded")
    assertEq(ns.Database.GetLockedItem(4001, "CHARACTER").minKeep, 15, "minKeep preserved across scope switch")

    -- Locked Grey Junk with minKeep=10 and 15 in bags -> protects 10, Auto-Sell sells 5 excess
    ns.Database.LockItem(1001, "misc", nil, "ACCOUNT", 10)
    state.bags[0] = {
        [1] = { itemID = 1001, stackCount = 10 },
        [2] = { itemID = 1001, stackCount = 5 },
    }
    ns.db.settings.sellGreyItems = true
    assertTrue(ns.Protection.Evaluate(0, 1, 1001), "Grey stack of 10 protected by minKeep=10")
    assertFalse(ns.Protection.Evaluate(0, 2, 1001), "Grey excess stack of 5 unlocked")
    local greySellAmt, greySource = ns.Protection.GetAutoSellAmount(0, 2)
    assertEq(greySellAmt, 5, "Auto-Sell queues 5 excess grey units")
    assertEq(greySource, "GREY_JUNK", "Source is GREY_JUNK")

    ns.Database.UnlockItem(4001, "CHARACTER")
    ns.Database.UnlockItem(1001, "ACCOUNT")
    print("[PASS] Test O: Protected items minKeep (reserve lock, excess unlock, grey excess, scope persistence)")
end

-- Test P: Auto-Sell with minKeep (partial stack auto-split, multi-stack excess, reserve guard & buyback)
do
    state.merchantOpen = true
    state.soldSlots = {}
    state.splitSells = {}
    state.buyback = {}
    state.boughtBackIndices = {}
    state.cursor = nil
    ns.Guards.OnMerchantShow()

    -- Add Linen Cloth (2001, 50c each) to Auto-Sell with minKeep = 15
    ns.Database.AddAutoSellItem(2001, nil, "ACCOUNT", 15)
    assertEq(ns.Database.GetAutoSellEntry(2001, "ACCOUNT").minKeep, 15, "Auto-Sell stores minKeep=15")

    -- Case 1: Single stack of 20 -> manually protected, Auto-Sell splits & sells 5, leaving exactly 15!
    state.bags = { [0] = { [1] = { itemID = 2001, stackCount = 20 } } }
    local isProtManual, rCode = ns.Protection.Evaluate(0, 1, 2001)
    assertTrue(isProtManual, "Single stack of 20 with Auto-Sell minKeep=15 must be protected against manual right-click")
    assertEq(rCode, "AUTOSELL_MIN_KEEP", "Reason code is AUTOSELL_MIN_KEEP")

    local queue, stats = ns.AutoSell.ScanSellableItems()
    assertEq(stats.count, 1, "1 partial entry queued")
    assertEq(queue[1].stackCount, 5, "Queued sell count must be exactly 5 excess units")
    assertTrue(queue[1].isPartial, "Queued entry flagged as partial split")
    assertEq(stats.totalCopper, 5 * 50, "Gold preview reflects only the 5 excess units (250c)")

    local ok, soldStacks, earned = ns.AutoSell.SellAll(false)
    assertTrue(ok, "SellAll partial split succeeded")
    assertEq(soldStacks, 1, "Sold 1 partial stack")
    assertEq(earned, 250, "Earned exactly 250c for 5 units")
    assertEq(#state.splitSells, 1, "Used SplitContainerItem + SellCursorItem once")
    assertEq(state.splitSells[1].count, 5, "Split sold exactly 5 units")
    assertEq(state.bags[0][1].stackCount, 15, "Exactly 15 units remain in bag!")

    -- Running Auto-Sell again with exactly 15 in bag sells nothing
    local _, statsAfter = ns.AutoSell.ScanSellableItems()
    assertEq(statsAfter.count, 0, "Nothing queued when bag count == minKeep")

    -- Case 2: Multi-stack (12 + 8 + 5 = 25) with minKeep = 15 -> sells full stack of 5 first, then splits 5 from 8 -> leaves 12 + 3 = 15!
    state.soldSlots = {}
    state.splitSells = {}
    state.bags = {
        [0] = {
            [1] = { itemID = 2001, stackCount = 12 },
            [2] = { itemID = 2001, stackCount = 8 },
            [3] = { itemID = 2001, stackCount = 5 },
        },
    }
    assertTrue(ns.Protection.Evaluate(0, 1, 2001), "Stack 12 protected")
    assertTrue(ns.Protection.Evaluate(0, 2, 2001), "Stack 8 protected manually (needed to reach 15)")
    assertFalse(ns.Protection.Evaluate(0, 3, 2001), "Stack 5 unlocked (pure excess)")

    local qMulti, sMulti = ns.AutoSell.ScanSellableItems()
    assertEq(sMulti.count, 2, "2 slots queued (whole stack of 5 + partial split of 5)")
    assertEq(qMulti[1].slot, 3, "Whole excess stack (slot 3) ordered before partial split")
    assertFalse(qMulti[1].isPartial, "First entry is whole stack")
    assertEq(qMulti[2].slot, 2, "Partial split (slot 2) ordered second")
    assertTrue(qMulti[2].isPartial, "Second entry is partial split")
    assertEq(sMulti.totalCopper, 10 * 50, "Total preview equals 10 excess units (500c)")

    local ok2, sold2, earned2 = ns.AutoSell.SellAll(false)
    assertTrue(ok2, "Multi-stack SellAll succeeded")
    assertEq(sold2, 2, "Sold 2 entries (1 whole + 1 split)")
    assertEq(earned2, 500, "Earned 500c for 10 units")
    assertEq(state.bags[0][3], nil, "Whole excess stack of 5 completely sold")
    assertEq(state.bags[0][1].stackCount, 12, "Protected stack of 12 untouched")
    assertEq(state.bags[0][2].stackCount, 3, "Partial stack reduced from 8 to 3 (12 + 3 = 15)")
    assertEq(ns.Protection.GetItemTotalBagCount(2001), 15, "Total remaining in bags is exactly 15")

    -- Case 3: Emergency buyback respects minKeep (ignores excess sales, recovers drops below minKeep)
    state.buyback = {}
    state.boughtBackIndices = {}
    ns.Guards.OnMerchantShow()

    -- Another addon sold excess leaving 15 in bags (>= minKeep 15) -> NO false buyback
    table.insert(state.buyback, state.items[2001].link)
    assertFalse(ns.Guards.CheckEmergencyBuyback(), "Must NOT buyback when remaining >= minKeep")

    -- Another addon sold stack dropping bags to 10 (< minKeep 15) -> MUST trigger buyback!
    state.bags[0][1].stackCount = 10
    state.bags[0][2] = nil
    table.insert(state.buyback, state.items[2001].link)
    assertTrue(ns.Guards.CheckEmergencyBuyback(), "MUST buyback when external sale drops count below minKeep")
    assertEq(#state.boughtBackIndices, 1, "BuybackItem called once")

    -- Case 4: Account Auto-Sell (minKeep=0) + Character Lock (minKeep=10) -> keeps 10 and auto-sells excess!
    ns.Database.SetAutoSellItemMinKeep(2001, 0, "ACCOUNT")
    ns.Database.LockItem(2001, "reagent", nil, "CHARACTER", 10)
    state.bags = { [0] = { [1] = { itemID = 2001, stackCount = 14 } } }
    local crossSell, crossSrc, _, _, crossPartial, crossMin = ns.Protection.GetAutoSellAmount(0, 1)
    assertEq(crossSell, 4, "Cross-scope Character minKeep=10 + Account Auto-Sell sells 4 excess")
    assertEq(crossSrc, "AUTOSELL_LIST", "Cross-scope source is AUTOSELL_LIST")
    assertTrue(crossPartial, "Cross-scope sell is partial")
    assertEq(crossMin, 10, "Effective minKeep is 10")

    ns.Database.UnlockItem(2001, "CHARACTER")
    ns.Database.RemoveAutoSellItem(2001, "ACCOUNT")
    print("[PASS] Test P: Auto-Sell minKeep (partial split, multi-stack excess, emergency buyback, cross-scope)")
end

-- Test Q: Share Export/Import with minKeep + Slash Commands + ConfigFrame minKeep UI
do
    local okCat, keepCatKey = ns.Database.CreateCategory("Consumables Keep")
    assertTrue(okCat, "Create category for minKeep share test")
    ns.Database.LockItem(4001, keepCatKey, nil, "ACCOUNT", 20)
    ns.Database.AddAutoSellItem(2001, nil, "ACCOUNT", 15)

    local encoded = ns.Share.ExportBundle({ categories = { keepCatKey }, includeAutoSell = true, scopeFilter = "ALL" })
    assertTrue(encoded ~= nil, "Export with minKeep succeeds")
    assertTrue(encoded:find("4001=20") ~= nil, "Export encodes protected minKeep as id=20")
    assertTrue(encoded:find("2001=15") ~= nil, "Export encodes Auto-Sell minKeep as id=15")

    ns.Database.UnlockItem(4001, "ACCOUNT")
    ns.Database.RemoveAutoSellItem(2001, "ACCOUNT")

    local impOk = ns.Share.Import(encoded, { scope = "CHARACTER", mode = "MERGE" })
    assertTrue(impOk, "Import with minKeep succeeds")
    assertEq(ns.Database.GetLockedItem(4001, "CHARACTER").minKeep, 20, "Imported protected item restores minKeep=20")
    assertEq(ns.Database.GetAutoSellEntry(2001, "CHARACTER").minKeep, 15, "Imported Auto-Sell item restores minKeep=15")

    -- Slash commands with optional minKeep
    SlashCmdList["LOCKINVENTORY"]("lock acc 3001 3")
    assertEq(ns.Database.GetLockedItem(3001, "ACCOUNT").minKeep, 3, "Slash /li lock acc 3001 3 sets minKeep=3")
    SlashCmdList["LOCKINVENTORY"]("autosell char 6001 2")
    assertEq(ns.Database.GetAutoSellEntry(6001, "CHARACTER").minKeep, 2, "Slash /li autosell char 6001 2 sets minKeep=2")

    -- Verify ConfigFrame refreshes both tabs cleanly with minKeep controls & interactive edit commit
    ns.ConfigFrame.OpenTab(1)
    local p1Rows = ns.ConfigFrame.frame.panels[1].scrollContent._rows
    assertTrue(type(p1Rows) == "table" and #p1Rows >= 2, "Tab 1 populated rows")
    ns.ConfigFrame.OpenTab(3)
    local p2Rows = ns.ConfigFrame.frame.panels[3].scrollContent._rows
    assertTrue(type(p2Rows) == "table" and #p2Rows >= 2, "Auto-Sell tab populated rows")
    -- Find row for item 2001 in the Auto-Sell tab and simulate typing "25" + pressing Enter
    local edited2001 = false
    for i = 2, #p2Rows do
        local r = p2Rows[i]
        if r and r:IsShown() and r.minKeepEdit and r.minKeepEdit:IsShown() and r.minKeepEdit:GetText() == "15" then
            r.minKeepEdit:SetText("25")
            r.minKeepEdit._scripts["OnEnterPressed"](r.minKeepEdit)
            edited2001 = true
            break
        end
    end
    assertTrue(edited2001, "Simulated editing minKeepEdit in Auto-Sell tab")
    assertEq(ns.Database.GetAutoSellEntry(2001, "CHARACTER").minKeep, 25, "UI edit updated minKeep in DB to 25")

    ns.Database.DeleteCategory(keepCatKey)
    ns.Database.UnlockItem(4001, "CHARACTER")
    ns.Database.RemoveAutoSellItem(2001, "CHARACTER")
    ns.Database.UnlockItem(3001, "ACCOUNT")
    ns.Database.RemoveAutoSellItem(6001, "CHARACTER")
    print("[PASS] Test Q: Share Export/Import with minKeep, slash commands, and ConfigFrame refresh")
end

-- Test R: Performance optimizations (closed-bag skip, button dirty-sig cache, refreshGen dedup, planCache reuse)
do
    ContainerFrameCombinedBags._shown = false
    ContainerFrame1._shown = false
    state.bankOpen = false
    state.merchantOpen = false
    ns.Guards.OnMerchantClosed()
    ns.BagOverlays._dirty = false
    local prevGen = ns.BagOverlays._refreshGen

    -- When all bags & bank are closed, RefreshAll must skip work and mark dirty
    ns.BagOverlays.RefreshAll()
    assertTrue(ns.BagOverlays._dirty, "RefreshAll marks _dirty when no containers are visible")
    assertEq(ns.BagOverlays._refreshGen, prevGen, "RefreshAll did not increment refreshGen while closed")

    -- Button dirty-signature prevents redundant SetTexture calls on identical refreshes
    state.bags = { [0] = { [1] = { itemID = 6948, stackCount = 1 } } }
    local slotBtn = NewWidget()
    slotBtn.GetBagID = function() return 0 end
    slotBtn.GetSlotIndex = function() return 1 end
    ns.BagOverlays.UpdateButton(slotBtn, {}, false, 101)
    assertTrue(slotBtn._lockInvBadge:IsShown(), "Badge shown on first UpdateButton")

    local textureCalls = 0
    local origSetTex = slotBtn._lockInvBadge.icon.SetTexture
    slotBtn._lockInvBadge.icon.SetTexture = function(self, tex)
        textureCalls = textureCalls + 1
        return origSetTex(self, tex)
    end
    -- Same state with new refreshGen -> dirty-sig match skips C-API SetTexture!
    ns.BagOverlays.UpdateButton(slotBtn, {}, false, 102)
    assertEq(textureCalls, 0, "Identical state refresh must NOT call SetTexture again")

    -- Same refreshGen -> deduplicated immediately
    slotBtn._liVisSig = nil
    ns.BagOverlays.UpdateButton(slotBtn, {}, false, 102)
    assertEq(textureCalls, 0, "Same refreshGen must skip double-update of the same button")

    -- planCache reuse avoids redundant bag scans
    ns.Database.LockItem(4001, "consumable", nil, "ACCOUNT", 10)
    state.bags = { [0] = { [1] = { itemID = 4001, stackCount = 15 }, [2] = { itemID = 4001, stackCount = 5 } } }
    local sharedPlanCache = {}
    local p1 = ns.Protection.GetItemBagPlan(4001, 10, sharedPlanCache)
    local p2 = ns.Protection.GetItemBagPlan(4001, 10, sharedPlanCache)
    assertTrue(p1 == p2, "GetItemBagPlan returns cached plan table on second call")
    ns.Database.UnlockItem(4001, "ACCOUNT")

    print("[PASS] Test R: Performance optimizations (closed-bag skip, dirty-sig cache, refreshGen dedup, planCache)")
end

-- Test S: Position Lock (unified in Protected, Bag & Bank pins, fromEnd, Ghost Pin, drag guard, manual Fix Pins)
do
    state.inCombat = false
    state.merchantOpen = false
    state.bankOpen = true
    state.purchasedBankSlots = 2
    state.bagSizes = { [0] = 16, [1] = 10, [-1] = 28, [5] = 16, [6] = 16 }
    state.bags = {
        [0] = {
            [1] = { itemID = 4001, stackCount = 10 },
            [2] = { itemID = 1001, stackCount = 1 },
        },
        [1] = {
            [10] = { itemID = 6948, stackCount = 1 },
        },
        [-1] = {
            [4] = { itemID = 3001, stackCount = 1 },
        },
        [5] = {},
        [6] = {},
    }
    ns.BankMove.OnBankOpened()

    -- Pinning an unlocked item (4001) ONLY pins its position without auto-locking it
    assertTrue(ns.Database.GetLockedItem(4001) == nil, "4001 not yet locked")
    local okPin, pinData = ns.PositionLock.PinSlot(0, 1, false)
    assertTrue(okPin, "Pinned 4001 at Bag 0 Slot 1")
    assertTrue(ns.Database.GetLockedItem(4001) == nil, "Pinning does NOT auto-lock 4001")
    assertEq(ns.PositionLock.GetPinAtSlot(0, 1), 4001, "O(1) GetPinAtSlot returns 4001")
    assertTrue(ns.PositionLock.IsSlotReservedForOther(0, 1, 2001), "Slot 0:1 is reserved for 4001 against other items")
    assertFalse(ns.PositionLock.IsSlotReservedForOther(0, 1, 4001), "Slot 0:1 is NOT reserved against 4001 itself")

    -- Relative fromEnd pin on Hearthstone (6948) at last slot of bag 1 (slot 10 -> offset 1)
    local okEnd, endPin = ns.PositionLock.PinSlot(1, 10, true)
    assertTrue(okEnd and endPin.fromEnd and endPin.offset == 1, "Pinned 6948 with fromEnd offset=1")
    -- Resize bag 1 from 10 slots to 14 slots -> End#1 dynamically resolves to Bag 1, Slot 14!
    state.bagSizes[1] = 14
    ns.PositionLock.RebuildIndex()
    local resolvedEnd = ns.PositionLock.GetPinForItem(6948)
    assertEq(resolvedEnd.bag, 1, "fromEnd bag stays 1")
    assertEq(resolvedEnd.slot, 14, "fromEnd dynamically resolves to new last slot 14")
    state.bagSizes[1] = 10
    ns.PositionLock.RebuildIndex()

    -- Bank pin on 3001 at Main Bank Slot 4
    local okBankPin = ns.PositionLock.PinSlot(-1, 4, false)
    assertTrue(okBankPin, "Pinned 3001 at Main Bank slot 4")
    assertEq(ns.PositionLock.GetPinAtSlot(-1, 4), 3001, "O(1) GetPinAtSlot works for negative BANK_CONTAINER")

    -- Soft drag guard blocks dragging a pinned slot, with or without the temporary unlock
    ns.Guards.SetBypassMode("NONE")
    state.cursorCleared = 0
    C_Container.PickupContainerItem(0, 1)
    assertTrue(ns.PositionLock.OnPickupContainerItem(0, 1), "Soft drag guard blocks dragging pinned 4001")
    assertEq(state.cursor, nil, "Cursor cleared by soft drag guard")

    ns.Guards.SetBypassMode("ALL")
    C_Container.PickupContainerItem(0, 1)
    assertTrue(ns.PositionLock.OnPickupContainerItem(0, 1), "Temporary unlock does not release pinned items")
    state.cursor = nil
    ns.Guards.SetBypassMode("NONE")

    -- Ghost Pin visual on empty reserved slot
    state.bags[0][1] = nil -- 4001 temporarily moved away / consumed
    local ghostBtn = NewWidget()
    ghostBtn.GetBagID = function() return 0 end
    ghostBtn.GetSlotIndex = function() return 1 end
    ns.BagOverlays.UpdateButton(ghostBtn, {}, false, 201)
    assertTrue(ghostBtn._lockInvBadge:IsShown(), "Ghost pin badge shown on empty reserved slot")
    assertTrue(ghostBtn._lockInvBadge.ghost:IsShown(), "Translucent ghost texture shown")
    assertTrue(ghostBtn._lockInvBadge.pinIcon:IsShown(), "Pin icon shown on Ghost Pin slot")

    -- Simulate Blizzard Sort displacing 4001 to (0, 5) with intruder 1001 in (0, 1), and displacing bank 3001 to (-1, 10)
    state.bags[0][1] = { itemID = 1001, stackCount = 1 }
    state.bags[0][5] = { itemID = 4001, stackCount = 10 }
    state.bags[-1][4] = nil
    state.bags[-1][10] = { itemID = 3001, stackCount = 1 }

    local misplaced = ns.PositionLock.ScanMisplaced("ALL")
    assertEq(#misplaced, 2, "ScanMisplaced detects both bag and bank displaced pins")

    local fixOk, fixCount = ns.PositionLock.FixPins("ALL")
    assertTrue(fixOk, "FixPins succeeded")
    assertEq(fixCount, 2, "FixPins restored both items")
    assertEq(state.bags[0][1].itemID, 4001, "4001 restored to pinned Bag 0 Slot 1")
    assertEq(state.bags[0][5].itemID, 1001, "Intruder 1001 cleanly swapped out to slot 5")
    assertEq(state.bags[-1][4].itemID, 3001, "3001 restored to pinned Main Bank Slot 4")

    -- The sort returns pinned items, so the bag window has no Fix Pins of its own
    ns.BagLockButton.Init()
    ns.BagLockButton.ToggleMenu(ns.BagLockButton.combinedBtn)
    assertEq(rawget(ns.BagLockButton.menu, "fixPinsRow"), nil, "Bag padlock menu has no Fix Pins row")
    assertEq(ns.BagLockButton.combinedFixBtn, nil, "Bag window has no Fix Pins button")
    ns.BagLockButton.HideMenu()

    -- Locking and then unlocking 4001 preserves its independent position pin
    ns.Database.LockItem(4001)
    assertTrue(ns.Database.GetLockedItem(4001) ~= nil, "4001 locked explicitly")
    ns.Database.UnlockItem(4001)
    assertTrue(ns.Database.GetLockedItem(4001) == nil, "4001 unlocked")
    assertTrue(ns.Database.GetPinnedSlot(4001) ~= nil, "Unlocking item does NOT remove its position pin")
    ns.PositionLock.UnpinItem(4001)
    assertTrue(ns.Database.GetPinnedSlot(4001) == nil, "UnpinItem clears pin explicitly")
    ns.PositionLock.UnpinItem(6948)
    ns.PositionLock.UnpinItem(3001)

    print("[PASS] Test S: Position Lock (independent of Lock, Bag/Bank pins, fromEnd, Ghost Pin, drag guard, Fix Pins)")
end

-- Test T: Bank Move — Move To (purchased bank bags, fallback ANY vs SKIP, minKeep split, specialty bag, unprotected match, Ghost Pin)
do
    state.inCombat = false
    state.bankOpen = true
    state.purchasedBankSlots = 2 -- Bank Bag #1 (5) and Bank Bag #2 (6) purchased; #3-#6 NOT purchased!
    state.bagSizes = { [0] = 16, [-1] = 28, [5] = 16, [6] = 16, [7] = 0, [8] = 0 }
    state.bagTypes = { [0] = 0, [-1] = 0, [5] = 0, [6] = 32 } -- Bank Bag #2 (6) is a Herb Bag (family 32)!
    state.bagNames = { [5] = "Traveler's Backpack", [6] = "Cenarion Herb Bag" }
    state.bags = {
        [0] = {
            [1] = { itemID = 4001, stackCount = 20 }, -- Protected: Keep 12, target BANK_BAG_1 -> split & move 8!
            [2] = { itemID = 2002, stackCount = 5 },  -- Black Lotus (Herb, family 32): category reagent -> BANK_BAG_2 (Herb Bag!)
            [3] = { itemID = 2004, stackCount = 6 },  -- Arcanite Bar: target BANK_BAG_4 (NOT purchased!) -> fallback Main Bank
            [4] = { itemID = 2001, stackCount = 10 }, -- Unprotected Linen Cloth: matches existing Linen Cloth in BANK_BAG_1!
            [5] = { itemID = 6948, stackCount = 1 },  -- Hearthstone pinned to Bag 0 Slot 5 -> MUST NOT move!
        },
        [-1] = {},
        [5] = {
            [1] = { itemID = 2001, stackCount = 5 },  -- Existing Linen Cloth stack in Bank Bag #1
        },
        [6] = {},
    }
    ns.BankMove.OnBankOpened()

    -- Configure rules on Protected items & category
    ns.Database.LockItem(4001, "consumable", nil, "ACCOUNT", 12)
    ns.Database.SetLockedItemBankTarget(4001, "BANK_BAG_1", "ACCOUNT")

    ns.Database.LockItem(2002, "reagent", nil, "ACCOUNT")
    ns.Database.SetCategoryBankTarget("reagent", "BANK_BAG_2")

    ns.Database.LockItem(2004, "misc", nil, "ACCOUNT")
    ns.Database.SetLockedItemBankTarget(2004, "BANK_BAG_4", "ACCOUNT") -- unpurchased!

    ns.PositionLock.PinSlot(0, 5, false) -- Pin Hearthstone in bag

    -- Reserve Main Bank Slot 1 as a Ghost Pin for 3002 (Tank Shield) -> Arcanite Bar fallback MUST skip Main Bank Slot 1!
    ns.Database.LockItem(3002, "equipment", nil, "ACCOUNT")
    ns.Database.SetPinnedSlot(3002, "BANK", -1, 1, false)

    ns.db.settings.bankFallbackMode = "ANY"
    ns.db.settings.bankMatchExisting = true
    ns.BankMove.SetTransferMode("RULES")
    ns.BankMove.SetSelectedPlayerBag("ALL")

    -- Scan Move To (ALL)
    local qTo, sTo = ns.BankMove.ScanMoveTo("ALL")
    assertEq(sTo.count, 4, "Move To queues 4 moves (4001 excess 8, 2002x5, 2004x6 fallback, 2001x10 match)")
    assertEq(sTo.fallbackCount, 1, "1 move used fallback (Arcanite Bar for unpurchased Bank Bag #4)")

    -- Execute Move To (ALL)
    local okTo, opsTo, unitsTo = ns.BankMove.MoveTo("ALL")
    assertTrue(okTo, "MoveTo ALL succeeded")
    assertEq(opsTo, 4, "Executed 4 bank moves")
    assertEq(unitsTo, 8 + 5 + 6 + 10, "Moved exact total units (29)")

    -- Verify results!
    assertEq(state.bags[0][1].stackCount, 12, "4001 kept exact minKeep=12 in player bag")
    assertEq(state.bags[5][2].itemID, 4001, "4001 excess moved to purchased Bank Bag #1")
    assertEq(state.bags[5][2].stackCount, 8, "4001 excess count is 8")
    assertEq(state.bags[5][1].stackCount, 15, "Unprotected Linen Cloth stacked onto existing stack in Bank Bag #1 (5+10=15)")
    assertEq(state.bags[6][1].itemID, 2002, "Black Lotus routed via category rule to purchased Herb Bag #2")
    assertEq(state.bags[-1][1], nil, "Main Bank Slot 1 stayed untouched (reserved by Tank Shield Ghost Pin!)")
    assertEq(state.bags[-1][2].itemID, 2004, "Arcanite Bar fell back cleanly to Main Bank Slot 2")
    assertEq(state.bags[0][5].itemID, 6948, "Pinned Hearthstone stayed in Bag 0 Slot 5")

    -- Test SKIP fallback when target bag is unpurchased
    state.bags[0][3] = { itemID = 2004, stackCount = 4 }
    ns.db.settings.bankFallbackMode = "SKIP"
    local qSkip, sSkip = ns.BankMove.ScanMoveTo("ALL")
    assertEq(sSkip.count, 0, "SKIP fallback queues 0 moves for unpurchased Bank Bag #4")
    assertEq(sSkip.skippedCount, 1, "1 item reported as skipped")
    ns.db.settings.bankFallbackMode = "ANY"

    -- Test specialty bag incompatibility: normal item targeting Herb Bag #2 falls back to Main Bank
    state.bags[0][6] = { itemID = 2004, stackCount = 2 }
    ns.Database.SetLockedItemBankTarget(2004, "BANK_BAG_2", "ACCOUNT") -- Herb bag cannot hold bars!
    local qIncompat, sIncompat = ns.BankMove.ScanMoveTo("ALL")
    local barOp
    for _, op in ipairs(qIncompat) do
        if op.itemID == 2004 then barOp = op break end
    end
    assertTrue(barOp ~= nil and barOp.usedFallback and barOp.fallbackReason == "INCOMPATIBLE", "Normal item targeting Herb Bag falls back with INCOMPATIBLE")
    assertEq(barOp.dstKey, "MAIN", "Incompatible item routes to Main Bank instead of jamming Herb Bag")

    -- Cleanup test T rules
    ns.Database.SetCategoryBankTarget("reagent", nil)
    ns.Database.UnlockItem(4001, "ACCOUNT")
    ns.Database.UnlockItem(2002, "ACCOUNT")
    ns.Database.UnlockItem(2004, "ACCOUNT")
    ns.Database.UnlockItem(3002, "ACCOUNT")
    ns.PositionLock.UnpinItem(6948)

    print("[PASS] Test T: Bank Move — Move To (purchased bags, fallback ANY/SKIP, minKeep, specialty bag, match existing, Ghost Pin)")
end

-- Test U: Bank Move — Move From (ALL restock + unprotected match, Single Bank Bag pull-all, Bag Pin routing)
do
    state.bankOpen = true
    state.purchasedBankSlots = 2
    state.bagSizes = { [0] = 16, [-1] = 28, [5] = 16, [6] = 16 }
    state.bagTypes = { [0] = 0, [-1] = 0, [5] = 0, [6] = 0 }
    state.bags = {
        [0] = {
            [1] = { itemID = 4001, stackCount = 8 },  -- Protected Keep 20 -> needs 12 from bank!
            [2] = { itemID = 2001, stackCount = 4 },  -- Unprotected Linen Cloth -> matches bank Linen Cloth!
        },
        [-1] = {
            [1] = { itemID = 4001, stackCount = 20 }, -- Bank has 20 potions -> split & pull 12!
            [2] = { itemID = 2001, stackCount = 6 },  -- Unprotected Linen Cloth in Main Bank
            [3] = { itemID = 1001, stackCount = 3 },  -- Unprotected Worn Fur (NOT in player bags -> ignored in ALL)
        },
        [5] = {
            [1] = { itemID = 2004, stackCount = 5 },  -- Unprotected item in Bank Bag #1
            [2] = { itemID = 3001, stackCount = 1 },  -- Sword pinned to Bag 0 Slot 9!
        },
        [6] = {},
    }
    ns.BankMove.OnBankOpened()

    ns.Database.LockItem(4001, "consumable", nil, "ACCOUNT", 20)
    ns.Database.LockItem(3001, "equipment", nil, "ACCOUNT")
    ns.Database.SetPinnedSlot(3001, "BAG", 0, 9, false) -- Bag Pin for Sword at Bag 0 Slot 9!
    ns.db.settings.bankMatchExisting = true
    ns.db.settings.bankMoveFromAllInBag = true
    ns.BankMove.SetTransferMode("RULES")
    ns.BankMove.SetSelectedPlayerBag("ALL")

    -- Case 1: Move From (ALL) -> restocks 4001 (+12) AND pulls unprotected matching 2001 (+6), ignores 1001 & 2004
    local okFromAll, opsAll = ns.BankMove.MoveFrom("ALL")
    assertTrue(okFromAll, "MoveFrom ALL succeeded")
    assertEq(opsAll, 2, "MoveFrom ALL executed 2 moves (restock 4001 + match 2001)")
    assertEq(state.bags[0][1].stackCount, 20, "4001 restocked to exact minKeep=20 (8+12)")
    assertEq(state.bags[-1][1].stackCount, 8, "8 potions remain in Main Bank (20-12)")
    assertEq(state.bags[0][2].stackCount, 10, "Unprotected Linen Cloth topped up from bank (4+6=10)")
    assertEq(state.bags[-1][3].itemID, 1001, "Unmatched Worn Fur stayed in Main Bank")

    -- Case 2: Move From (BANK_BAG_1) -> pulls ALL items in Bank Bag #1 (including unprotected 2004!),
    -- and routes pinned Sword (3001) straight to its Bag Pin slot (Bag 0 Slot 9)!
    local okFromBag1, opsBag1 = ns.BankMove.MoveFrom("BANK_BAG_1")
    assertTrue(okFromBag1, "MoveFrom BANK_BAG_1 succeeded")
    assertEq(opsBag1, 2, "Pulled both items from Bank Bag #1")
    assertEq(state.bags[5][1], nil, "Bank Bag #1 slot 1 emptied")
    assertEq(state.bags[5][2], nil, "Bank Bag #1 slot 2 emptied")
    assertEq(state.bags[0][9].itemID, 3001, "Sword routed straight into its Bag Pin slot (0, 9)!")

    ns.Database.UnlockItem(4001, "ACCOUNT")
    ns.Database.UnlockItem(3001, "ACCOUNT")
    print("[PASS] Test U: Bank Move — Move From (ALL restock + match existing, single bag pull-all, Bag Pin routing)")
end

-- Test V: BankButton UI, Slash Commands (/li pin, /li bank, /li moveto, /li movefrom, /li fixpins), ConfigFrame Pin/Bank
do
    state.bankOpen = true
    state.purchasedBankSlots = 2
    state.bagSizes = { [0] = 16, [-1] = 28, [5] = 16, [6] = 16 }
    state.bagTypes = { [0] = 0, [-1] = 0, [5] = 0, [6] = 0 }
    state.bags = {
        [0] = { [1] = { itemID = 4001, stackCount = 5 } },
        [-1] = {},
        [5] = {},
        [6] = {},
    }
    ns.BankMove.SetTransferMode("RULES")
    ns.BankMove.SetSelectedPlayerBag("ALL")
    ns.BankMove.OnBankOpened()
    ns.BankButton.OnBankOpened()

    assertTrue(ns.BankButton.bar ~= nil and ns.BankButton.bar:IsShown(), "BankButton bar initialized and shown")
    assertTrue(ns.BankButton.moveToBtn ~= nil, "Move To button created")
    assertTrue(ns.BankButton.moveFromBtn ~= nil, "Move From button created")
    assertTrue(ns.BankButton.modeBtn ~= nil, "Mode button created")
    assertEq(ns.BankButton.fixPinsBtn, nil, "Bank bar has no Fix Pins button")
    assertEq(ns.BankButton.targetBtn, nil, "Redundant target/main button removed from bank footer")
    assertEq(ns.BankButton.modeBtn.icon:GetTexture(), ns.Constants.ICONS.BANK_MODE, "Bank Mode uses BankMode icon")
    assertEq(ns.BankButton.moveToBtn.icon:GetTexture(), ns.Constants.ICONS.BANK_TO, "Bank To uses BankTo icon")
    assertEq(ns.BankButton.moveFromBtn.icon:GetTexture(), ns.Constants.ICONS.BANK_FROM, "Bank From uses BankFrom icon")

    -- Slash commands
    SlashCmdList["LOCKINVENTORY"]("bank 4001 1")
    assertEq(ns.Database.GetEffectiveBankRule(4001).target, "BANK_BAG_1", "/li bank 4001 1 sets BANK_BAG_1")

    ns.BankButton.Update()
    assertTrue(ns.BankButton.moveToBtn:GetText():find("1") ~= nil, "BankButton Move To shows (1) item queued")

    -- Target menu opens & switches target (anchored from modeBtn)
    ns.BankButton.ToggleMenu(ns.BankButton.modeBtn)
    assertTrue(ns.BankButton.menu:IsShown(), "Bank target popup menu opens")
    ns.BankButton.HideMenu()

    -- CycleTransferMode cycles ONLY between MATCH and ALL_ITEMS (simplified UI)
    ns.BankMove.SetTransferMode("MATCH")
    assertEq(ns.BankMove.CycleTransferMode(), "ALL_ITEMS", "CycleTransferMode MATCH -> ALL_ITEMS")
    assertEq(ns.BankMove.CycleTransferMode(), "MATCH", "CycleTransferMode ALL_ITEMS -> MATCH")
    ns.BankMove.SetTransferMode("RULES")

    -- /li bankdebug persists to LockInventoryDB.debugLog & /li log opens copyable window
    ns.ClearDebugLog()
    SlashCmdList["LOCKINVENTORY"]("bankdebug")
    assertTrue(ns.db.debugLog and #ns.db.debugLog >= 4, "bankdebug persists entries into LockInventoryDB.debugLog")
    local logText = ns.GetDebugLogText()
    assertTrue(logText:find("BankDebug:") ~= nil and logText:find("RawBagProbe:") ~= nil, "GetDebugLogText includes BankDebug and RawBagProbe")
    SlashCmdList["LOCKINVENTORY"]("log")
    assertTrue(ns.DebugLogFrame.frame ~= nil and ns.DebugLogFrame.frame:IsShown(), "/li log opens copyable DebugLogFrame")
    assertTrue(tostring(ns.DebugLogFrame.frame.editBox:GetText()):find("BankDebug:") ~= nil, "DebugLogFrame editBox displays persisted log")
    ns.DebugLogFrame.frame:Hide()
    SlashCmdList["LOCKINVENTORY"]("log clear")
    assertEq(#ns.db.debugLog, 0, "/li log clear empties LockInventoryDB.debugLog")

    SlashCmdList["LOCKINVENTORY"]("pin 4001")
    assertEq(ns.PositionLock.GetPinAtSlot(0, 1), 4001, "/li pin 4001 pinned item at Bag 0 Slot 1")
    SlashCmdList["LOCKINVENTORY"]("pin 4001")
    assertTrue(ns.Database.GetPinnedSlot(4001) == nil, "Second /li pin 4001 unpinned item")

    SlashCmdList["LOCKINVENTORY"]("moveto all")
    assertEq(state.bags[5][1].itemID, 4001, "/li moveto all moved 4001 to Bank Bag #1")
    SlashCmdList["LOCKINVENTORY"]("movefrom 1")
    assertEq(state.bags[0][1].itemID, 4001, "/li movefrom 1 pulled 4001 back from Bank Bag #1")

    -- Verify ConfigFrame Tab 1 displays Pin & Bank controls cleanly
    ns.ConfigFrame.OpenTab(1)
    local p1Rows = ns.ConfigFrame.frame.panels[1].scrollContent._rows
    local foundPinAndBank = false
    for i = 2, #p1Rows do
        local r = p1Rows[i]
        if r and r:IsShown() and r.pinBtn and r.pinBtn:IsShown() and r.bankBtn and r.bankBtn:IsShown() then
            foundPinAndBank = true
            break
        end
    end
    assertTrue(foundPinAndBank, "ConfigFrame Protected tab renders Pin and Bank controls on item rows")

    ns.Database.UnlockItem(4001)
    ns.BankButton.OnBankClosed()
    ns.BankMove.OnBankClosed()
    state.bankOpen = false
    print("[PASS] Test V: BankButton UI, Slash Commands (/li pin/bank/moveto/movefrom/fixpins), and ConfigFrame Pin/Bank")
end

-- Test W: Matching Mode (Both Directions, All Item Types), Single/All Bag Move, Enum.BagIndex & C_Bank Tabs, Retry on Locked Slots, Uncached maxStack
do
    state.inCombat = false
    state.bankOpen = true
    state.purchasedBankSlots = 2
    state.bagSizes = { [0] = 16, [1] = 16, [-1] = 28, [5] = 16, [6] = 16 }
    state.bagTypes = { [0] = 0, [1] = 0, [-1] = 0, [5] = 0, [6] = 0 }

    -- 1. MATCH mode (default): moves ANY item in common (including Auto-Sell, Quest, Locked, Uncached) in BOTH directions!
    ns.BankMove.SetTransferMode("MATCH")
    ns.BankMove.SetSelectedPlayerBag("ALL")
    ns.BankMove.SetSelectedTarget("ALL")

    -- Add an uncached item (9999 not in state.items -> GetItemInfo returns nil!)
    ns.Database.AddAutoSellItem(6001, nil, "ACCOUNT")
    ns.Database.LockItem(4001, "consumable", nil, "ACCOUNT", 15) -- Even with minKeep, MATCH moves common items!
    state.bags = {
        [0] = {
            [1] = { itemID = 2001, stackCount = 7 },  -- Common item A (regular)
            [2] = { itemID = 6001, stackCount = 1 },  -- Common item B (Auto-Sell!)
            [3] = { itemID = 4001, stackCount = 5 },  -- Common item C (Protected!)
            [4] = { itemID = 9999, stackCount = 12 }, -- Common item D (Uncached GetItemInfo == nil!)
            [5] = { itemID = 1001, stackCount = 4 },  -- NOT in bank -> must NOT move!
        },
        [1] = {
            [1] = { itemID = 2001, stackCount = 3 },  -- Second stack of Common item A in Bag 1!
        },
        [-1] = {
            [1] = { itemID = 2001, stackCount = 5 },  -- Bank has Item A (5)
            [2] = { itemID = 6001, stackCount = 1 },  -- Bank has Item B
            [3] = { itemID = 4001, stackCount = 10 }, -- Bank has Item C
            [4] = { itemID = 9999, stackCount = 8 },  -- Bank has Item D (uncached)
            [5] = { itemID = 1002, stackCount = 2 },  -- Bank-only item -> must stay in bank!
        },
        [5] = {},
        [6] = {},
    }
    ns.BankMove.OnBankOpened()

    -- Direction 1: Inventory -> Bank (MATCH)
    local okMTo, opsMTo = ns.BankMove.MoveTo()
    assertTrue(okMTo, "MATCH MoveTo succeeded")
    assertEq(opsMTo, 5, "MATCH MoveTo moved all 5 common stacks (incl. Auto-Sell, Protected, Uncached)")
    assertEq(state.bags[0][1], nil, "Common Linen Cloth from Bag 0 moved to Bank")
    assertEq(state.bags[1][1], nil, "Common Linen Cloth from Bag 1 moved to Bank")
    assertEq(state.bags[-1][1].stackCount, 15, "Linen Cloth stacked cleanly in Bank (5+7+3=15)")
    assertEq(state.bags[0][2], nil, "Common Auto-Sell item moved to Bank in MATCH mode")
    assertEq(state.bags[0][3], nil, "Common Protected item moved to Bank in MATCH mode")
    assertEq(state.bags[0][4], nil, "Common uncached item moved cleanly as 1 stack (not split into 12!)")
    assertEq(state.bags[0][5].itemID, 1001, "Non-common Worn Fur stayed untouched in Bag 0")

    -- Direction 2: Bank -> Inventory (MATCH)
    state.bags[0][1] = { itemID = 2001, stackCount = 2 } -- Put Item A in Bag 0
    local okMFrom, opsMFrom = ns.BankMove.MoveFrom()
    assertTrue(okMFrom, "MATCH MoveFrom succeeded")
    assertEq(opsMFrom, 1, "MATCH MoveFrom pulled only Item A (in common)")
    assertEq(state.bags[0][1].stackCount, 17, "Item A pulled from Bank and stacked (2+15=17)")
    assertEq(state.bags[-1][1], nil, "Bank slot for Item A emptied")
    assertEq(state.bags[-1][5].itemID, 1002, "Non-common Bank item stayed in Bank")

    -- 2. ALL_ITEMS mode: Move ALL items from ONE specific Player Bag (BAG_1) -> Bank
    ns.BankMove.SetTransferMode("ALL_ITEMS")
    ns.BankMove.SetSelectedPlayerBag("BAG_1")
    ns.BankMove.SetSelectedTarget("BANK_BAG_1")
    state.bags = {
        [0] = { [1] = { itemID = 1001, stackCount = 2 } }, -- Bag 0 -> must stay untouched!
        [1] = {
            [1] = { itemID = 2001, stackCount = 6 },
            [2] = { itemID = 1002, stackCount = 3 },
        },
        [-1] = {},
        [5] = {},
        [6] = {},
    }
    local okBag1To, opsBag1To = ns.BankMove.MoveTo()
    assertTrue(okBag1To, "ALL_ITEMS MoveTo from BAG_1 -> BANK_BAG_1 succeeded")
    assertEq(opsBag1To, 2, "Moved both items from Player Bag 1")
    assertEq(state.bags[1][1], nil, "Player Bag 1 slot 1 emptied")
    assertEq(state.bags[1][2], nil, "Player Bag 1 slot 2 emptied")
    assertEq(state.bags[0][1].itemID, 1001, "Player Bag 0 stayed completely untouched")
    assertEq(state.bags[5][1].itemID, 2001, "Item 1 placed into Bank Bag 1")
    assertEq(state.bags[5][2].itemID, 1002, "Item 2 placed into Bank Bag 1")

    -- Move ALL items from ALL Player Bags -> Bank, and ALL Bank Bags -> Inventory
    ns.BankMove.SetSelectedPlayerBag("ALL")
    ns.BankMove.SetSelectedTarget("ALL")
    local okAllTo, opsAllTo = ns.BankMove.MoveTo()
    assertTrue(okAllTo and opsAllTo == 1, "ALL_ITEMS MoveTo from ALL Player Bags moved remaining Bag 0 item")
    assertEq(state.bags[0][1], nil, "All player bags emptied into Bank")

    local okAllFrom, opsAllFrom = ns.BankMove.MoveFrom()
    assertTrue(okAllFrom and opsAllFrom == 3, "ALL_ITEMS MoveFrom pulled ALL 3 items from all Bank containers")

    -- 3. Async Retry on Server-Locked Slot (does NOT drop op when slot is locked for 2 ticks!)
    state.asyncMode = true
    state.timers = {}
    ns.BankMove.SetTransferMode("ALL_ITEMS")
    ns.BankMove.SetSelectedPlayerBag("BAG_0")
    ns.BankMove.SetSelectedTarget("MAIN")
    state.bags = {
        [0] = { [1] = { itemID = 2001, stackCount = 4, isLocked = true } },
        [1] = {},
        [-1] = {},
        [5] = {},
        [6] = {},
    }
    -- Note: ScanMoveTo skips already-locked slots; simulate slot locking AFTER scan (during async execution!)
    state.bags[0][1].isLocked = false
    state.bags[0][2] = { itemID = 1001, stackCount = 2 }
    ns.BankMove.MoveTo()
    -- Op 1 executed immediately; Op 2 is queued in timer -> lock Op 2's source slot for 2 ticks!
    state.bags[0][2].isLocked = true
    FlushTimers(1) -- Retry #1 (still locked)
    assertTrue(state.bags[0][2] ~= nil, "Op 2 waits while slot is server-locked")
    assertTrue(ns.BankMove.isMoving, "BankMove stays active while waiting on lock")
    state.bags[0][2].isLocked = false
    FlushTimers(5) -- Unlocks and completes!
    assertFalse(ns.BankMove.isMoving, "BankMove finishes after slot unlocks")
    assertEq(state.bags[0][2], nil, "Op 2 succeeded after server unlock instead of being dropped!")
    state.asyncMode = false
    state.timers = {}

    -- 4. Enum.BagIndex ReagentBag offset (BankBag_1 = 6 instead of 5!) + Modern C_Bank Tabs discovery!
    local origEnum = Enum
    Enum = {
        BagIndex = {
            Bank = -1,
            BankBag_1 = 6,
            BankBag_2 = 7,
        },
    }
    assertEq(ns.Api.GetBankBagIDFromIndex(1), 6, "Enum.BagIndex.BankBag_1 overrides NUM_BAG_SLOTS+1 when ReagentBag shifts indices")
    assertEq(ns.Api.GetBankBagIndexFromBagID(6), 1, "Reverse lookup resolves bagID 6 -> Bank Bag #1")

    -- Modern Character Bank Tabs (C_Bank.FetchPurchasedBankTabData when Main Bank -1 has 0 slots!)
    Enum.BankType = { Character = 1 }
    local origCBank = C_Bank
    C_Bank = {
        FetchPurchasedBankTabData = function(bankType)
            if bankType == 1 then
                return {
                    { ID = 6, name = "Tab One" },
                    { ID = 7, name = "Tab Two" },
                }
            end
            return {}
        end,
    }
    state.bagSizes = { [0] = 16, [-1] = 0, [6] = 98, [7] = 98 }
    local modernContainers = ns.Api.GetBankContainers()
    assertEq(#modernContainers, 2, "Discovered 2 modern Character Bank Tabs via C_Bank when Main Bank has 0 slots")
    assertEq(modernContainers[1].bagID, 6, "Tab 1 uses container ID 6")
    assertEq(modernContainers[1].name, "Tab One", "Tab 1 preserves tab name")
    assertEq(modernContainers[2].bagID, 7, "Tab 2 uses container ID 7")

    -- 4b. Regression test for WoW: Forever 1.60.1: NUM_BAG_SLOTS=4, NUM_TOTAL_EQUIPPED_BAG_SLOTS=5 (Reagent Bag at id=5),
    -- Enum.BagIndex.BankBag_1=nil, CharacterBankTab_1=6, Main Bank (-1) has 32 slots!
    -- Bag 5 MUST NEVER collide with BANK_BAG_1 (no self-matching items inside Reagent Bag!)
    local origTotalEquipped = NUM_TOTAL_EQUIPPED_BAG_SLOTS
    local origNumBankBagSlots = NUM_BANKBAGSLOTS
    NUM_BAG_SLOTS = 4
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    NUM_BANKBAGSLOTS = nil
    Enum = {
        BagIndex = {
            CharacterBankTab_1 = 6,
            CharacterBankTab_2 = 7,
        },
        BankType = { Character = 1, Account = 2 },
    }
    C_Bank = { FetchPurchasedBankTabData = function() return {} end }
    state.purchasedBankSlots = 0
    state.bagSizes = { [0] = 20, [1] = 14, [2] = 14, [3] = 14, [4] = 14, [5] = 14, [-1] = 32, [6] = 14 }
    state.bags = {
        [0] = {},
        [1] = {},
        [2] = {},
        [3] = {},
        [4] = {},
        [5] = {
            [1] = { itemID = 2001, stackCount = 4 }, -- Reagent Bag item NOT in bank
            [2] = { itemID = 2002, stackCount = 2 }, -- Reagent Bag item ALSO in Main Bank (-1)
        },
        [-1] = {
            [1] = { itemID = 2002, stackCount = 5 }, -- Common item in Main Bank
        },
        [6] = {},
    }
    assertFalse(ns.Api.IsBankBagID(5), "Reagent Bag (id=5) must NEVER be classified as a Bank bag")
    assertEq(ns.Api.GetBankBagIDFromIndex(1), 6, "BANK_BAG_1 must start at id=6 after Reagent Bag (id=5)")
    assertEq(ns.Api.GetBankBagIndexFromBagID(5), nil, "Reverse lookup for Reagent Bag (id=5) must return nil")
    assertEq(ns.Api.GetBankBagIndexFromBagID(6), 1, "Reverse lookup for id=6 must return BANK_BAG_1 (1)")
    ns.BankMove.SetTransferMode("MATCH")
    ns.BankMove.SetSelectedPlayerBag("ALL")
    ns.BankMove.SetSelectedTarget("ALL")
    local qForeverTo, sForeverTo = ns.BankMove.ScanMoveTo("ALL", "MATCH", "ALL")
    assertEq(sForeverTo.count, 1, "Only real common item (2002) matches — Reagent Bag item 2001 does NOT self-match!")
    assertEq(qForeverTo[1].itemID, 2002, "Queued item is 2002")
    assertEq(qForeverTo[1].srcBag, 5, "Source is Reagent Bag (5)")
    assertEq(qForeverTo[1].dstBag, -1, "Destination is Main Bank (-1)")
    local okFTo, opsFTo = ns.BankMove.MoveTo("ALL", "MATCH", "ALL")
    assertTrue(okFTo and opsFTo == 1, "MoveTo from Reagent Bag -> Main Bank succeeded")
    assertEq(state.bags[5][1].itemID, 2001, "Non-common Reagent Bag item stayed untouched")
    assertEq(state.bags[5][2], nil, "Common Reagent Bag item moved out cleanly")
    assertEq(state.bags[-1][1].stackCount, 7, "Common item stacked onto Main Bank (5+2=7)")
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = origTotalEquipped
    NUM_BANKBAGSLOTS = origNumBankBagSlots

    -- Restore globals & cleanup
    C_Bank = origCBank
    Enum = origEnum
    ns.Database.RemoveAutoSellItem(6001, "ACCOUNT")
    ns.Database.UnlockItem(4001, "ACCOUNT")
    ns.BankMove.SetTransferMode("MATCH")
    ns.BankMove.SetSelectedPlayerBag("ALL")
    ns.BankMove.SetSelectedTarget("ALL")
    ns.BankMove.OnBankClosed()
    state.bankOpen = false
    print("[PASS] Test W: Bank MATCH (both directions, all types), ALL_ITEMS (1 bag / all bags), lock retry, Enum.BagIndex & C_Bank tabs")
end

-- Test X: Pin-aware bag sort
do
    local S = ns.db.settings
    state.inCombat, state.merchantOpen, state.bankOpen = false, false, false
    state.cursor, state.spellTargeting, state.currentSpells = nil, false, {}
    state.equipmentSets = {}
    ItemRackUser = nil
    for itemID in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(itemID) end
    for id in pairs(state.items) do
        if id ~= 6948 then
            while ns.Database.UnlockItem(id) do end
            ns.Database.RemoveAutoSellItem(id, "ACCOUNT")
            ns.Database.RemoveAutoSellItem(id, "CHARACTER")
        end
    end
    ns.Guards.SetBypassMode("NONE")
    assertFalse(S.sortSellLast, "Default sortSellLast is false (packs contiguously like Blizzard)")
    S.protectQuestItems, S.sortSellLast = true, true

    local function Reset(sizes, types, bags)
        state.bagSizes = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
        for k, v in pairs(sizes) do state.bagSizes[k] = v end
        state.bagTypes = types or {}
        state.bags = bags
    end
    local function Layout(bag)
        local out = {}
        for s = 1, state.bagSizes[bag] do
            local it = state.bags[bag][s]
            out[s] = it and (it.itemID .. "x" .. (it.stackCount or 1)) or "-"
        end
        return table.concat(out, " ")
    end

    -- A locked sword and a quest item among normal items
    ns.Database.LockItem(3001)
    local function Mixed()
        return { [0] = {
            [1] = { itemID = 2001, stackCount = 5 },
            [2] = { itemID = 3001 },
            [4] = { itemID = 4001, stackCount = 3 },
            [5] = { itemID = 5001, isQuest = true },
            [6] = { itemID = 2001, stackCount = 18 },
            [7] = { itemID = 3002 },
        } }
    end
    -- Locks alone do not hold a slot: locked and quest items are sorted like the rest
    Reset({ [0] = 8 }, nil, Mixed())
    assertTrue(ns.BagSort.Sort(), "Sort runs")
    assertEq(Layout(0), "3001x1 3002x1 4001x3 2001x20 2001x3 5001x1 - -", "Locked and quest items are sorted")
    assertTrue(ns.Protection.IsProtected(0, 1, 3001), "The moved sword is still protected from sale")
    assertFalse(ns.BagSort.isSorting, "Sort finished")
    assertEq(#ns.BagSort.BuildPlan(), 0, "A sorted bag needs no further moves")

    -- Pins hold their slots in every temporary unlock mode
    for _, mode in ipairs({ "NONE", "ALL", "QUEST", "PROTECTED" }) do
        Reset({ [0] = 8 }, nil, Mixed())
        assertTrue(ns.PositionLock.PinSlot(0, 2) and ns.PositionLock.PinSlot(0, 5), "Pins set")
        ns.Guards.SetBypassMode(mode)
        ns.BagSort.Sort()
        assertEq(Layout(0), "3002x1 3001x1 4001x3 2001x20 5001x1 2001x3 - -", "Sorted around pinned items, unlock mode " .. mode)
    end
    ns.Guards.SetBypassMode("NONE")
    ns.Database.ClearPinnedSlot(3001)
    ns.Database.ClearPinnedSlot(5001)

    -- Ghost Pin: an empty pinned slot stays empty
    Reset({ [0] = 5 }, nil, { [0] = { [1] = { itemID = 6001 } } })
    assertTrue(ns.PositionLock.PinSlot(0, 1), "Pin set")
    state.bags[0] = { [4] = { itemID = 2001 }, [5] = { itemID = 4001 } }
    ns.BagSort.Sort()
    assertEq(Layout(0), "- 4001x1 2001x1 - -", "Ghost Pin slot stays reserved")
    ns.Database.ClearPinnedSlot(6001)

    -- Specialty bag: herbs go in, nothing else does
    Reset({ [0] = 4, [1] = 2 }, { [1] = 32 }, {
        [0] = { [1] = { itemID = 2001 }, [2] = { itemID = 2003 }, [4] = { itemID = 4001 } },
        [1] = { [2] = { itemID = 2002 } },
    })
    ns.BagSort.Sort()
    assertEq(Layout(0), "4001x1 2001x1 - -", "General bag sorted")
    assertEq(Layout(1), "2002x1 2003x1", "Herb bag holds only herbs")

    -- Grey and Auto-Sell items go to the last slots, across bags and around held slots
    ns.Database.AddAutoSellItem(6001, nil, "ACCOUNT")
    ns.Database.AddAutoSellItem(2003, nil, "CHARACTER")
    Reset({ [0] = 4, [1] = 6 }, nil, {
        [0] = { [1] = { itemID = 1001 }, [2] = { itemID = 6001 }, [3] = { itemID = 2001 } },
        [1] = { [1] = { itemID = 2003, stackCount = 5 }, [3] = { itemID = 4001 }, [5] = { itemID = 3001 } },
    })
    assertTrue(ns.PositionLock.PinSlot(1, 5), "Sword pinned")
    ns.BagSort.Sort()
    assertEq(Layout(0), "4001x1 2001x1 - -", "Normal items first")
    assertEq(Layout(1), "- - 1001x1 6001x1 3001x1 2003x5", "Greys, then Auto-Sell items, in the last slots")
    assertEq(#ns.BagSort.BuildPlan(), 0, "Stable with items to sell")
    ns.Database.ClearPinnedSlot(3001)

    -- Items to sell stay out of specialty bags
    Reset({ [0] = 4, [1] = 2 }, { [1] = 32 }, {
        [0] = { [1] = { itemID = 2003 }, [2] = { itemID = 2002 } }, [1] = {},
    })
    ns.BagSort.Sort()
    assertEq(Layout(0) .. " / " .. Layout(1), "- - - 2003x1 / 2002x1 -", "Herb to sell stays in the general bag")

    -- Partial stacks to sell merge into the general bag, not the specialty bag
    Reset({ [0] = 4, [1] = 2 }, { [1] = 32 }, {
        [0] = { [1] = { itemID = 2003, stackCount = 5 }, [2] = { itemID = 2002, stackCount = 5 } },
        [1] = { [1] = { itemID = 2003, stackCount = 4 }, [2] = { itemID = 2002, stackCount = 4 } },
    })
    ns.BagSort.Sort()
    assertEq(Layout(0) .. " / " .. Layout(1), "- - - 2003x9 / 2002x9 -", "Stacks to sell leave the herb bag when merging")
    assertEq(#ns.BagSort.BuildPlan(), 0, "Stable after merging stacks to sell")

    -- Greys follow the sellGreyItems setting; the Auto-Sell list does not depend on it
    local function Junk(noValue)
        return { [0] = { [1] = { itemID = 1001, hasNoValue = noValue }, [2] = { itemID = 6001, hasNoValue = noValue } } }
    end
    S.sellGreyItems = false
    Reset({ [0] = 5 }, nil, Junk())
    ns.BagSort.Sort()
    assertEq(Layout(0), "1001x1 - - - 6001x1", "Greys sort as normal items when greys are not sold")
    S.sellGreyItems = true

    -- Items a vendor will not buy are not items to sell
    Reset({ [0] = 5 }, nil, Junk(true))
    ns.BagSort.Sort()
    assertEq(Layout(0), "6001x1 1001x1 - - -", "hasNoValue items sort as normal items")
    local greyPrice = state.items[1001].sellPrice
    state.items[1001].sellPrice = 0
    Reset({ [0] = 5 }, nil, Junk())
    ns.BagSort.Sort()
    assertEq(Layout(0), "1001x1 - - - 6001x1", "Zero-price items sort as normal items")
    state.items[1001].sellPrice = greyPrice
    Reset({ [0] = 5 }, nil, { [0] = { [1] = { itemID = 9998, quality = 0 } } })
    assertEq(ns.BagSort.BuildPlan()[1].dstSlot, 5, "An uncached grey still counts as an item to sell")

    -- A quest-flagged item on the Auto-Sell list is not an item to sell
    Reset({ [0] = 5 }, nil, { [0] = { [3] = { itemID = 6001, isQuest = true } } })
    assertEq(ns.BagSort.BuildPlan()[1].dstSlot, 1, "Quest-flagged item sorts as a normal item")

    -- A full bag still sorts
    Reset({ [0] = 3 }, nil, { [0] = { [1] = { itemID = 6001 }, [2] = { itemID = 1001 }, [3] = { itemID = 2001 } } })
    ns.BagSort.Sort()
    assertEq(Layout(0), "2001x1 1001x1 6001x1", "Full bag")

    -- A locked item is never treated as one to sell
    ns.Database.LockItem(6001, nil, nil, "CHARACTER")
    ns.Database.LockItem(1001)
    assertTrue(ns.Database.IsInAutoSellList(6001), "Still on the account Auto-Sell list")
    Reset({ [0] = 5 }, nil, { [0] = { [4] = { itemID = 1001 }, [5] = { itemID = 6001 } } })
    ns.BagSort.Sort()
    assertEq(Layout(0), "6001x1 1001x1 - - -", "Locked items sort as normal items")
    ns.Database.UnlockItem(6001, "CHARACTER")
    ns.Database.UnlockItem(1001)

    -- minKeep: the stacks merge and the reserve stays protected, whatever slot it is in
    ns.Database.AddAutoSellItem(4001, nil, "ACCOUNT", 10)
    Reset({ [0] = 5 }, nil, { [0] = { [1] = { itemID = 4001, stackCount = 3 }, [2] = { itemID = 4001, stackCount = 10 } } })
    ns.BagSort.Sort()
    assertEq(Layout(0), "- - - - 4001x13", "Stacks merge at the end")
    assertEq((ns.Protection.GetAutoSellAmount(0, 5)), 3, "Only the excess over minKeep can be sold")
    for _, id in ipairs({ 6001, 2003, 4001 }) do
        ns.Database.RemoveAutoSellItem(id, "ACCOUNT")
        ns.Database.RemoveAutoSellItem(id, "CHARACTER")
    end

    -- Refuses in combat and while a spell or the cursor is active
    local function AssertRefused(msg)
        local before = Layout(0)
        assertFalse(ns.BagSort.Sort(), msg)
        assertEq(Layout(0), before, msg)
    end
    Reset({ [0] = 4 }, nil, { [0] = { [3] = { itemID = 2001 } } })
    state.inCombat = true; AssertRefused("Combat"); state.inCombat = false
    state.spellTargeting = true; AssertRefused("Spell targeting"); state.spellTargeting = false
    state.cursor = { "item", 2001 }; AssertRefused("Cursor busy"); state.cursor = nil

    -- Async: waits on server locks, replans after outside changes, stops for combat and spells
    state.asyncMode, state.timers = true, {}
    local origBatchSize = ns.BagSort._batchSize
    ns.BagSort._batchSize = 1
    local function Three()
        return { [0] = { [3] = { itemID = 2001 }, [4] = { itemID = 4001 }, [5] = { itemID = 3002 } } }
    end
    Reset({ [0] = 6 }, nil, Three())
    ns.BagSort.Sort()
    assertEq(state.bags[0][1].itemID, 3002, "First move done")
    state.bags[0][4].isLocked = true
    FlushTimers(3)
    assertEq(state.bags[0][4].itemID, 4001, "Waits for a server-locked slot")
    assertFalse(ns.PositionLock.FixPins("BAG"), "Fix Pins refuses while sorting")
    state.bags[0][4].isLocked = false
    state.bags[0][2] = { itemID = 6001 } -- looted mid-sort into the destination
    FlushTimers(500)
    assertFalse(ns.BagSort.isSorting, "Finished after replanning")
    assertEq(Layout(0), "6001x1 3002x1 4001x1 2001x1 - -", "New item included after replanning")

    for _, flag in ipairs({ "inCombat", "spellTargeting" }) do
        Reset({ [0] = 6 }, nil, Three())
        ns.BagSort.Sort()
        state[flag] = true
        FlushTimers(500)
        assertFalse(ns.BagSort.isSorting, flag .. " stops the sort")
        assertEq(Layout(0), "3002x1 - 2001x1 4001x1 - -", flag .. " allows no more moves")
        state[flag] = false
    end

    -- A slot pinned while sorting is left alone from then on
    Reset({ [0] = 6 }, nil, Three())
    ns.BagSort.Sort()
    assertTrue(ns.PositionLock.PinSlot(0, 4), "Pin set while sorting")
    FlushTimers(500)
    assertFalse(ns.BagSort.isSorting, "Finished after the new pin")
    assertEq(Layout(0), "3002x1 2001x1 - 4001x1 - -", "Item pinned while sorting stays in its slot")
    assertTrue(ns.Database.GetLockedItem(4001) == nil, "Pinning mid-sort does not lock the item")
    ns.Database.ClearPinnedSlot(4001)

    -- Same when the new pin is on the destination of a pending swap
    Reset({ [0] = 4 }, nil, { [0] = {
        [1] = { itemID = 3002 }, [2] = { itemID = 6001 }, [3] = { itemID = 2001 }, [4] = { itemID = 4001 },
    } })
    ns.BagSort.Sort()
    assertTrue(ns.PositionLock.PinSlot(0, 3), "Destination pinned while sorting")
    FlushTimers(500)
    assertFalse(ns.BagSort.isSorting, "Finished after the destination was pinned")
    assertEq(Layout(0), "6001x1 3002x1 2001x1 4001x1", "Newly pinned destination is not swapped out")
    assertTrue(ns.Database.GetLockedItem(2001) == nil, "Pinning destination mid-sort does not lock the item")
    ns.Database.ClearPinnedSlot(2001)

    -- Bank moves are refused with the sort message
    local oldWarn, warned = ns.Warn, nil
    ns.Warn = function(msg) warned = msg end
    state.bankOpen, ns.BagSort.isSorting = true, true
    assertFalse(ns.BankMove.MoveTo("ALL"), "Bank move refuses while sorting")
    assertEq(warned, ns.L.SORT_BUSY, "Bank move names the right reason")
    state.bankOpen, ns.BagSort.isSorting = false, false
    ns.Warn = oldWarn
    ns.BagSort._batchSize = origBatchSize
    state.asyncMode, state.timers = false, {}

    -- Randomized: pinned slots untouched, item totals preserved, result stable
    ns.Database.AddAutoSellItem(6001, nil, "ACCOUNT")
    ns.Database.AddAutoSellItem(2004, nil, "ACCOUNT")
    math.randomseed(42)
    local ids = { 1001, 2001, 2002, 2003, 2004, 3001, 3002, 4001, 5001, 6001, 9999 }
    for _ = 1, 300 do
        Reset({ [0] = 16, [1] = 8, [2] = 6 }, { [2] = 32 }, { [0] = {}, [1] = {}, [2] = {} })
        local fixed, before = {}, {}
        for bag = 0, 2 do
            for s = 1, state.bagSizes[bag] do
                if math.random() < 0.7 then
                    local id = ids[math.random(#ids)]
                    if bag == 2 then id = math.random() < 0.5 and 2002 or 2003 end
                    local max = (state.items[id] and state.items[id].maxStack) or 20
                    local n = math.random(max)
                    state.bags[bag][s] = { itemID = id, stackCount = n }
                    before[id] = (before[id] or 0) + n
                    if id == 3001 or id == 5001 then fixed[id] = { bag, s } end -- the last copy gets the pin
                end
            end
        end
        for _, id in ipairs({ 3001, 5001 }) do
            ns.Database.ClearPinnedSlot(id)
            if fixed[id] then ns.PositionLock.PinSlot(fixed[id][1], fixed[id][2]) end
        end
        ns.BagSort.Sort()
        for id, pos in pairs(fixed) do
            local it = state.bags[pos[1]][pos[2]]
            assertEq(it and it.itemID, id, "Pinned slot unchanged")
        end
        for bag = 0, 2 do
            for _, it in pairs(state.bags[bag]) do
                before[it.itemID] = before[it.itemID] - (it.stackCount or 1)
                if bag == 2 then assertEq(state.items[it.itemID].family, 32, "Only herbs in herb bag") end
            end
        end
        for id, left in pairs(before) do assertEq(left, 0, "No units lost: " .. id) end
        assertEq(#ns.BagSort.BuildPlan(), 0, "Stable after one sort")
        -- General bags read: normal items, empty slots, greys, Auto-Sell items
        local last = 0
        for bag = 0, 1 do
            for s = 1, state.bagSizes[bag] do
                local it = state.bags[bag][s]
                local id = it and it.itemID
                if not ns.PositionLock.GetPinAtSlot(bag, s) then
                    local zone = not id and 1 or id == 1001 and 2 or (id == 6001 or id == 2004) and 3 or 0
                    assertTrue(zone >= last, "Items to sell are in the last slots")
                    last = zone
                end
            end
        end
    end
    ns.Database.ClearPinnedSlot(3001)
    ns.Database.ClearPinnedSlot(5001)
    ns.Database.RemoveAutoSellItem(6001, "ACCOUNT")
    ns.Database.RemoveAutoSellItem(2004, "ACCOUNT")

    -- UI: fallback without Blizzard's button, cover with it, plus slash command
    ns.BagSortButton.Init()
    assertTrue(next(ns.BagSortButton.fallbacks) ~= nil, "Fallback created without Blizzard's button")
    BagItemAutoSortButton = NewWidget()
    ns.BagSortButton.Init()
    for _, btn in pairs(ns.BagSortButton.fallbacks) do
        assertFalse(btn:IsShown(), "Fallback hidden once Blizzard's button is covered")
    end
    local cover = ns.BagSortButton.cover
    Reset({ [0] = 4 }, nil, { [0] = { [3] = { itemID = 2001 } } })
    cover._scripts.OnClick(cover, "RightButton")
    assertEq(Layout(0), "- - 2001x1 -", "Right-click does nothing")
    cover._scripts.OnClick(cover, "LeftButton")
    assertEq(Layout(0), "2001x1 - - -", "Cover click sorts")
    state.bags[0] = { [4] = { itemID = 2001 } }
    SlashCmdList["LOCKINVENTORY"]("sort")
    assertEq(Layout(0), "2001x1 - - -", "/li sort sorts")

    -- Tooltip separates pins (position) from locks (sale)
    local oldTooltip, line = GameTooltip, nil
    GameTooltip = setmetatable({ AddLine = function(_, text) line = text end }, {
        __index = function() return function() end end,
    })
    cover._scripts.OnEnter(cover)
    assertEq(line, ns.L.SORT_TOOLTIP_DESC, "Sort tooltip")
    GameTooltip = oldTooltip

    ns.Database.UnlockItem(3001)
    S.sortSellLast = false
    print("[PASS] Test X: Pin-aware bag sort (only pins held, merge, items to sell last, specialty bags, safety stops, cover button)")
end

-- Test Y: Reagent Bag left alone, Blizzard-aligned sort, bag flags, sort direction & v4 migration
do
    local S = ns.db.settings
    local origEnum = Enum
    local origTotalBags = NUM_TOTAL_EQUIPPED_BAG_SLOTS
    state.inCombat, state.merchantOpen, state.bankOpen = false, false, false
    state.cursor, state.spellTargeting, state.currentSpells = nil, false, {}
    state.sortRightToLeft, state.backpackAutosortDisabled, state.bagSlotFlags = false, false, {}
    ns.Guards.SetBypassMode("NONE")
    S.protectQuestItems, S.sortSellLast = true, false

    local function Reset(sizes, types, bags, flags)
        state.bagSizes = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 }
        for k, v in pairs(sizes) do state.bagSizes[k] = v end
        state.bagTypes = types or {}
        state.bagSlotFlags = flags or {}
        state.bags = bags
    end
    local function Layout(bag)
        local out = {}
        for s = 1, state.bagSizes[bag] do
            local it = state.bags[bag][s]
            out[s] = it and (it.itemID .. "x" .. (it.stackCount or 1)) or "-"
        end
        return table.concat(out, " ")
    end

    -- 1. Empty Reagent Bag: nothing goes in, and reagents are sorted in the general bag
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    Enum = {
        BagIndex = { ReagentBag = 5 },
        BagSlotFlags = {
            DisableAutoSort = 1,
            PriorityEquipment = 2,
            PriorityConsumables = 4,
            PriorityTradeGoods = 8,
            PriorityJunk = 16,
            PriorityQuestItems = 32,
        },
    }
    Reset({ [0] = 6, [5] = 4 }, { [5] = 0 }, {
        [0] = {
            [1] = { itemID = 1001 },            -- Grey junk (not a reagent)
            [2] = { itemID = 2001, stackCount = 5 }, -- Linen Cloth (isCraftingReagent)
            [3] = { itemID = 3001 },            -- Sword (not a reagent)
            [4] = { itemID = 2004, stackCount = 3 }, -- Arcanite Bar (isCraftingReagent)
            [5] = { itemID = 6948 },            -- Hearthstone (first in general bag!)
            [6] = { itemID = 4001, stackCount = 2 }, -- Potion (not a reagent)
        },
        [5] = {}, -- Completely empty Reagent Bag!
    })
    assertTrue(ns.BagSort.Sort(), "Reagent Bag sort runs")
    assertEq(Layout(5), "- - - -", "Reagent Bag stays empty")
    assertEq(Layout(0), "6948x1 3001x1 4001x2 2001x5 2004x3 1001x1", "General bag: Hearthstone first, Equipment, Consumable, Reagents, Grey last")
    assertEq(#ns.BagSort.BuildPlan(), 0, "Stable after Reagent Bag sort")

    -- 2. Reagent Bag detected even when Enum.BagIndex.ReagentBag is nil (WoW: Forever fallback via NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5 > 4)
    Enum = { BagIndex = {}, BagSlotFlags = Enum.BagSlotFlags }
    Reset({ [0] = 4, [5] = 2 }, { [5] = 0 }, {
        [0] = { [1] = { itemID = 2001 }, [2] = { itemID = 3001 }, [3] = { itemID = 2004 } },
        [5] = {},
    })
    ns.BagSort.Sort()
    assertEq(Layout(5), "- -", "Reagent Bag detected via NUM_TOTAL_EQUIPPED_BAG_SLOTS fallback")
    assertEq(Layout(0), "3001x1 2001x1 2004x1 -", "Reagents stay in the general bag")
    assertEq(#ns.BagSort.BuildPlan(), 0, "Stable with Reagent Bag fallback")

    -- 3. Herb Bag (bagType=32) + Reagent Bag (Bag 5): herbs from general bags fill the Herb Bag, the Reagent Bag keeps its layout
    Enum.BagIndex.ReagentBag = 5
    Reset({ [0] = 4, [1] = 1, [5] = 3 }, { [1] = 32, [5] = 0 }, {
        [0] = { [1] = { itemID = 2003 }, [2] = { itemID = 2001 }, [3] = { itemID = 4001 } },
        [1] = {}, -- Empty Herb Bag (1 slot)
        [5] = { [2] = { itemID = 2002, stackCount = 2 }, [3] = { itemID = 2001, isLocked = true } },
    })
    local realWarn, sortWarning = ns.Warn, nil
    ns.Warn = function(msg) sortWarning = msg end
    ns.BagSort.Sort()
    ns.Warn = realWarn
    assertEq(sortWarning, nil, "A locked slot in the Reagent Bag does not hold up the sort")
    assertEq(Layout(1), "2003x1", "Herb from the general bag fills the Herb Bag")
    assertEq(Layout(5), "- 2002x2 2001x1", "Nothing enters, leaves, merges or moves in the Reagent Bag")
    assertEq(Layout(0), "4001x1 2001x1 - -", "Potion and cloth stay in the general bag")
    assertEq(#ns.BagSort.BuildPlan(), 0, "Stable with Herb Bag + Reagent Bag")

    -- 4. Locked items compact, while Pinned slots stay fixed
    ns.Database.LockItem(3001)
    Reset({ [0] = 6 }, nil, {
        [0] = { [2] = { itemID = 4001 }, [4] = { itemID = 3001 }, [6] = { itemID = 6948 } },
    })
    assertTrue(ns.PositionLock.PinSlot(0, 2), "Pin potion at slot 2")
    ns.BagSort.Sort()
    assertEq(Layout(0), "6948x1 4001x1 3001x1 - - -", "Locked sword compacts into slot 3 while pinned potion stays at slot 2")
    ns.Database.ClearPinnedSlot(4001)
    ns.Database.UnlockItem(4001)
    ns.Database.UnlockItem(3001)

    -- 5. Blizzard ordering: Hearthstone -> Essentials -> Equipment (class/subClass/equipLoc/quality/iLevel) -> Consumables (subClass) -> Junk
    Reset({ [0] = 8 }, nil, {
        [0] = {
            [1] = { itemID = 1001 }, -- Grey junk
            [2] = { itemID = 4002 }, -- Food (consumable subClass 5)
            [3] = { itemID = 4001 }, -- Potion (consumable subClass 1)
            [4] = { itemID = 2901 }, -- Mining Pick (default essential)
            [5] = { itemID = 6948 }, -- Hearthstone
            [6] = { itemID = 3003 }, -- Ring (armor subClass 0, quality 3)
            [7] = { itemID = 3004 }, -- Trinket (armor subClass 0, quality 4)
            [8] = { itemID = 3001 }, -- Sword (weapon class 2)
        },
    })
    ns.BagSort.Sort()
    assertEq(Layout(0), "6948x1 2901x1 3001x1 3003x1 3004x1 4001x1 4002x1 1001x1", "Blizzard-aligned sort order (Hearthstone, Essentials, Weapon, Armor by equipLoc, Potion before Food, Junk last)")

    -- 6. Blizzard Bag Slot Flags: DisableAutoSort ignores bag; PriorityEquipment / PriorityJunk route items + overflow
    Reset({ [0] = 4, [1] = 2, [2] = 2, [3] = 2 }, nil, {
        [0] = { [1] = { itemID = 1001 }, [2] = { itemID = 3001 }, [3] = { itemID = 4001 }, [4] = { itemID = 3002 } },
        [1] = {}, -- PriorityEquipment
        [2] = {}, -- PriorityJunk
        [3] = { [2] = { itemID = 6001 } }, -- DisableAutoSort (must NOT be touched!)
    }, {
        [1] = { [Enum.BagSlotFlags.PriorityEquipment] = true },
        [2] = { [Enum.BagSlotFlags.PriorityJunk] = true },
        [3] = { [Enum.BagSlotFlags.DisableAutoSort] = true },
    })
    ns.BagSort.Sort()
    assertEq(Layout(1), "3001x1 3002x1", "PriorityEquipment bag receives equipment")
    assertEq(Layout(2), "1001x1 -", "PriorityJunk bag receives grey junk")
    assertEq(Layout(0), "4001x1 - - -", "Unfiltered bag receives remaining normal items")
    assertEq(Layout(3), "- 6001x1", "DisableAutoSort bag is completely untouched")
    assertEq(#ns.BagSort.BuildPlan(), 0, "Stable with Blizzard bag priority & ignore flags")

    -- Backpack DisableAutoSort
    state.backpackAutosortDisabled = true
    Reset({ [0] = 3, [1] = 3 }, nil, {
        [0] = { [3] = { itemID = 3001 } },
        [1] = { [3] = { itemID = 4001 } },
    })
    ns.BagSort.Sort()
    assertEq(Layout(0), "- - 3001x1", "Backpack untouched when GetBackpackAutosortDisabled is true")
    assertEq(Layout(1), "4001x1 - -", "Other bags still sort normally")
    state.backpackAutosortDisabled = false

    -- 7. Reading order whatever the client's sort direction: normal items, empty slots, greys, Auto-Sell items
    ns.Database.AddAutoSellItem(6001, nil, "ACCOUNT")
    S.sortSellLast = true
    for _, reversed in ipairs({ false, true }) do
        state.sortRightToLeft = reversed
        Reset({ [0] = 3, [1] = 3 }, nil, {
            [0] = { [1] = { itemID = 6001 }, [2] = { itemID = 1001 } },
            [1] = { [2] = { itemID = 4001 }, [3] = { itemID = 6948 } },
        })
        ns.BagSort.Sort()
        assertEq(Layout(0) .. " / " .. Layout(1), "6948x1 4001x1 - / - 1001x1 6001x1", "Items to sell come last, reversed=" .. tostring(reversed))
        assertEq(#ns.BagSort.BuildPlan(), 0, "Stable")
    end
    ns.Database.RemoveAutoSellItem(6001, "ACCOUNT")
    S.sortSellLast = false
    state.sortRightToLeft = false

    -- 8. Randomized stress test with Reagent Bag + Herb Bag + Priority Flag + Pinned slot
    math.randomseed(99)
    local stressIds = { 1001, 2001, 2002, 2003, 2004, 3001, 3002, 4001, 4002, 5001, 6001, 6948 }
    for _ = 1, 200 do
        Reset({ [0] = 8, [1] = 6, [2] = 4, [5] = 6 }, { [2] = 32, [5] = 0 }, { [0] = {}, [1] = {}, [2] = {}, [5] = {} }, {
            [1] = { [Enum.BagSlotFlags.PriorityEquipment] = true },
        })
        local before = {}
        for _, bag in ipairs({ 0, 1, 2, 5 }) do
            for s = 1, state.bagSizes[bag] do
                if math.random() < 0.65 then
                    local id
                    if bag == 2 then
                        id = math.random() < 0.5 and 2002 or 2003
                    elseif bag == 5 then
                        local rids = { 2001, 2002, 2003, 2004 }
                        id = rids[math.random(#rids)]
                    else
                        id = stressIds[math.random(#stressIds)]
                    end
                    local max = (state.items[id] and state.items[id].maxStack) or 20
                    local n = math.random(max)
                    state.bags[bag][s] = { itemID = id, stackCount = n }
                    before[id] = (before[id] or 0) + n
                end
            end
        end
        local reagentLayout = Layout(5)
        ns.BagSort.Sort()
        assertEq(Layout(5), reagentLayout, "Reagent Bag untouched")
        for _, bag in ipairs({ 0, 1, 2, 5 }) do
            for _, it in pairs(state.bags[bag]) do
                before[it.itemID] = before[it.itemID] - (it.stackCount or 1)
                if bag == 2 then assertEq(state.items[it.itemID].family, 32, "Only herbs in herb bag") end
            end
        end
        for id, left in pairs(before) do assertEq(left, 0, "No units lost in stress test: " .. id) end
        assertEq(#ns.BagSort.BuildPlan(), 0, "Stable after one sort with Reagent Bag + Herb Bag + Priority bag")
    end

    -- 9. One-time DB migration to v4: drops sortKeepLocked and leaves the shortcuts alone
    LockInventoryDB.version = 3
    S.sortKeepLocked, S.pinKeybind, S.lockKeybind = true, "CTRL_SHIFT_LEFT", "CTRL_ALT_LEFT"
    ns.Database.Init()
    assertEq(LockInventoryDB.version, 4, "DB migrated to version 4")
    assertEq(S.sortKeepLocked, nil, "Removed setting is cleared")
    assertEq(S.pinKeybind, "CTRL_SHIFT_LEFT", "Migration keeps the pin shortcut")
    assertEq(S.lockKeybind, "CTRL_ALT_LEFT", "Migration keeps the lock shortcut")
    S.pinKeybind, S.lockKeybind = nil, "ALT_LEFT"
    ns.Database.Init()
    assertEq(S.pinKeybind, "CTRL_SHIFT_LEFT", "Default pin shortcut is Ctrl+Shift+Left")

    -- Cleanup globals
    Enum = origEnum
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = origTotalBags
    state.bagSlotFlags = {}
    state.sortRightToLeft = false
    state.backpackAutosortDisabled = false
    print("[PASS] Test Y: Reagent Bag left alone, Herb Bag routing, Blizzard sort order, bag flags, sort direction, stress test & v4 migration")
end

-- Test Z: Modern Enum.BagSlotFlags (Class*/Expansion*/ExcludeJunkSell/Backpack), 2-wave cycle sort, batching & event wakeup
do
    local S = ns.db.settings
    local origEnum = Enum
    local origTotalBags = NUM_TOTAL_EQUIPPED_BAG_SLOTS
    local origGetExpac = GetExpansionLevel
    state.inCombat, state.merchantOpen, state.bankOpen = false, false, false
    state.cursor, state.spellTargeting, state.currentSpells = nil, false, {}
    state.sortRightToLeft, state.backpackAutosortDisabled, state.bagSlotFlags = false, false, {}
    ns.Guards.SetBypassMode("NONE")
    S.protectQuestItems, S.sortSellLast, S.sellGreyItems = true, false, true

    local function Reset(sizes, types, bags, flags)
        state.bagSizes = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 }
        for k, v in pairs(sizes) do state.bagSizes[k] = v end
        state.bagTypes = types or {}
        state.bagSlotFlags = flags or {}
        state.bags = bags
    end
    local function Layout(bag)
        local out = {}
        for s = 1, state.bagSizes[bag] do
            local it = state.bags[bag][s]
            out[s] = it and (it.itemID .. "x" .. (it.stackCount or 1)) or "-"
        end
        return table.concat(out, " ")
    end

    -- 1. Exact client Enum.BagSlotFlags (ClassEquipment, ClassConsumables, ClassProfessionGoods, ClassJunk, ClassQuestItems, ClassReagents, ExpansionCurrent/Legacy, ExcludeJunkSell)
    Enum = {
        BagIndex = { ReagentBag = 5 },
        BagSlotFlags = {
            DisableAutoSort = 1,
            ClassEquipment = 2,
            ClassConsumables = 4,
            ClassProfessionGoods = 8,
            ClassJunk = 16,
            ClassQuestItems = 32,
            ExcludeJunkSell = 64,
            ClassReagents = 128,
            ExpansionCurrent = 256,
            ExpansionLegacy = 512,
        },
    }
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
    GetExpansionLevel = function() return 10 end

    -- Add expansion-tagged test items
    state.items[7001] = { name = "Current Ore", link = "|cffffffff|Hitem:7001::::::::80:::::|h[Current Ore]|h|r", quality = 1, sellPrice = 100, classID = 7, subClassID = 7, maxStack = 20, isCraftingReagent = true, expacID = 10 }
    state.items[7002] = { name = "Legacy Ore", link = "|cffffffff|Hitem:7002::::::::60:::::|h[Legacy Ore]|h|r", quality = 1, sellPrice = 50, classID = 7, subClassID = 7, maxStack = 20, isCraftingReagent = true, expacID = 0 }

    -- Bags with Class* flags (including Backpack bag 0 with ClassConsumables, Bag 1 ClassEquipment, Bag 2 ClassReagents+ExpansionCurrent, Bag 3 ClassJunk, Bag 4 unfiltered)
    Reset({ [0] = 2, [1] = 2, [2] = 2, [3] = 2, [4] = 4 }, nil, {
        [0] = { [1] = { itemID = 3001 }, [2] = { itemID = 7001 } },
        [1] = { [1] = { itemID = 4001 }, [2] = { itemID = 1001 } },
        [2] = { [1] = { itemID = 3002 }, [2] = { itemID = 7002 } },
        [3] = { [1] = { itemID = 4002 }, [2] = { itemID = 6948 } },
        [4] = {},
    }, {
        [0] = { [Enum.BagSlotFlags.ClassConsumables] = true },
        [1] = { [Enum.BagSlotFlags.ClassEquipment] = true },
        [2] = { [Enum.BagSlotFlags.ClassReagents] = true, [Enum.BagSlotFlags.ExpansionCurrent] = true },
        [3] = { [Enum.BagSlotFlags.ClassJunk] = true },
    })
    ns.BagSort.Sort()
    assertEq(Layout(0), "4001x1 4002x1", "Backpack (bag 0) respects ClassConsumables")
    assertEq(Layout(1), "3001x1 3002x1", "Bag 1 respects ClassEquipment")
    assertEq(Layout(2), "7001x1 -", "Bag 2 respects ClassReagents + ExpansionCurrent (excludes Legacy Ore)")
    assertEq(Layout(3), "1001x1 -", "Bag 3 respects ClassJunk")
    assertEq(Layout(4), "6948x1 7002x1 - -", "Unfiltered Bag 4 holds Hearthstone + Legacy Ore")
    assertEq(#ns.BagSort.BuildPlan(), 0, "Stable with Class* and ExpansionCurrent flags")

    -- 2. sortSellLast keeps sell items in unfiltered bags (not overflowing into ClassEquipment bag when normal bag fits)
    S.sortSellLast = true
    Reset({ [0] = 4, [1] = 4 }, nil, {
        [0] = { [1] = { itemID = 3001 }, [2] = { itemID = 1001 }, [3] = { itemID = 4001 } },
        [1] = {},
    }, {
        [1] = { [Enum.BagSlotFlags.ClassEquipment] = true },
    })
    ns.BagSort.Sort()
    assertEq(Layout(1), "3001x1 - - -", "ClassEquipment bag holds only equipment")
    assertEq(Layout(0), "4001x1 - - 1001x1", "Sellable grey stays at end of normal bag, not dumped into Equipment bag")
    assertEq(#ns.BagSort.BuildPlan(), 0, "Stable with sortSellLast + ClassEquipment")
    S.sortSellLast = false

    -- 3. ExcludeJunkSell protects grey junk in that bag from AutoSell, while explicit Auto-Sell list still sells
    ns.Database.AddAutoSellItem(6001, nil, "ACCOUNT")
    Reset({ [0] = 2, [1] = 2 }, nil, {
        [0] = { [1] = { itemID = 1001 } },
        [1] = { [1] = { itemID = 1002 }, [2] = { itemID = 6001 } },
    }, {
        [1] = { [Enum.BagSlotFlags.ExcludeJunkSell] = true },
    })
    local q = ns.AutoSell.ScanSellableItems()
    assertEq(#q, 2, "ExcludeJunkSell skips grey in Bag 1 but sells grey in Bag 0 and explicit Auto-Sell item")
    for _, entry in ipairs(q) do
        assertTrue(entry.itemID ~= 1002, "Grey item 1002 in ExcludeJunkSell bag is skipped")
    end
    ns.Database.RemoveAutoSellItem(6001, "ACCOUNT")

    -- 4. 2-involution cycle decomposition + wave batching: shifting 8 items left by 1 slot completes in 2 waves (8 moves total)
    state.asyncMode, state.timers = true, {}
    local origBatch = ns.BagSort._batchSize
    ns.BagSort._batchSize = 10
    Reset({ [0] = 9 }, nil, {
        [0] = {
            [2] = { itemID = 6948 },
            [3] = { itemID = 2901 },
            [4] = { itemID = 3001 },
            [5] = { itemID = 3003 },
            [6] = { itemID = 3004 },
            [7] = { itemID = 3002 },
            [8] = { itemID = 4001 },
            [9] = { itemID = 4002 },
        },
    })
    local planOps = ns.BagSort.BuildPlan()
    assertEq(#planOps, 8, "9-slot shift takes exact minimum 8 moves")
    local started, firstTickMoves = ns.BagSort.Sort()
    assertTrue(started, "Wave sort starts")
    assertEq(firstTickMoves, 4, "Wave 1 dispatches 4 disjoint swaps in a single tick")
    FlushTimers(1) -- Wave 2 dispatches the remaining 4 disjoint swaps
    assertEq(Layout(0), "6948x1 2901x1 3001x1 3003x1 3004x1 3002x1 4001x1 4002x1 -", "All 8 items sorted after just 2 waves!")
    FlushTimers(10)
    assertFalse(ns.BagSort.isSorting, "Sort finishes cleanly")
    ns.BagSort._batchSize = origBatch

    -- 5. Phase 2 direct placement into a profession bag avoids double-moving incoming items
    state.asyncMode, state.timers = false, {}
    Reset({ [0] = 4, [1] = 4 }, { [1] = 32 }, {
        [0] = { [1] = { itemID = 2002, stackCount = 5 } },
        [1] = { [1] = { itemID = 2003, stackCount = 2 } }, -- 2002 (higher quality) sorts before 2003
    })
    local directOps = ns.BagSort.BuildPlan()
    -- Optimal: move 2003 from (1,1)->(1,2), then 2002->(1,1) = 2 moves (vs 3 naive moves!)
    assertEq(#directOps, 2, "Direct Phase 2 placement moves existing 2003 once and the incoming herb directly to its final slot")
    ns.BagSort.Sort()
    assertEq(Layout(1), "2002x5 2003x2 - -", "Herb Bag sorted directly without double-moving")

    -- 6. Event-driven wakeup via ITEM_LOCK_CHANGED
    state.asyncMode, state.timers = true, {}
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
    Reset({ [0] = 4 }, nil, { [0] = { [3] = { itemID = 2001 }, [4] = { itemID = 3001 } } })
    ns.BagSort.Sort()
    -- Lock slot (0,1) before Replan; simulate ITEM_LOCK_CHANGED unlock waking immediately on delay 0
    state.bags[0][1].isLocked = true
    FlushTimers(1) -- hits Replan -> sees pending lock, watches inFlight
    assertTrue(ns.BagSort.isSorting, "Still waiting while locked")
    -- Still locked -> OnItemLockChanged must NOT schedule a 0-delay wake
    local timersBefore = #state.timers
    ns.BagSort.OnItemLockChanged(0, 1)
    assertEq(#state.timers, timersBefore, "Lock-acquire event does not wake early")
    -- Unlock -> OnItemLockChanged schedules an immediate 0-delay wake
    state.bags[0][1].isLocked = false
    ns.BagSort.OnItemLockChanged(0, 1)
    assertEq(state.timers[#state.timers].delay, 0, "Unlock event schedules immediate 0-delay wakeup")
    FlushTimers(20)
    assertFalse(ns.BagSort.isSorting, "Sort finishes via event-driven wakeup")

    -- Cleanup
    state.asyncMode, state.timers = false, {}
    state.items[7001] = nil
    state.items[7002] = nil
    Enum = origEnum
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = origTotalBags
    GetExpansionLevel = origGetExpac
    state.bagSlotFlags = {}
    state.sortRightToLeft = false
    state.backpackAutosortDisabled = false
    print("[PASS] Test Z: Modern Enum.BagSlotFlags (Class*/Expansion*/ExcludeJunkSell/Backpack), 2-wave cycle sort, batching, direct Phase 2 & event wakeup")
end

-- Test AA: Pin (position) and Lock (sale) are independent in clicks, icons, tooltip, bank and UI
do
    local PIN, LOCK = 4001, 3001
    state.inCombat, state.bankOpen, state.merchantOpen = false, false, false
    state.cursor, state.spellTargeting, state.currentSpells = nil, false, {}
    state.bagSizes, state.bagTypes, state.equipmentSets = { [0] = 4, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }, {}, {}
    ns.Guards.SetBypassMode("NONE")
    for itemID in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(itemID) end
    for _, id in ipairs({ PIN, LOCK, 3002, 2001 }) do
        while ns.Database.UnlockItem(id) do end
        ns.Database.RemoveAutoSellItem(id, "ACCOUNT")
        ns.Database.RemoveAutoSellItem(id, "CHARACTER")
    end
    -- Slot 1: pin only, 2: lock only, 3: both, 4: neither
    state.bags = { [0] = { { itemID = PIN }, { itemID = LOCK }, { itemID = 3002 }, { itemID = 2001 } } }

    -- Ctrl+Shift+Left pins and Alt+Left locks, each without touching the other
    local function Click(slot, isPin)
        state.altDown, state.ctrlDown, state.shiftDown, state.time = not isPin, isPin, isPin, state.time + 1
        assertTrue(ns.BagOverlays.TryHandleModifiedClick(0, slot, "LeftButton"), "Click handled")
        state.altDown, state.ctrlDown, state.shiftDown = false, false, false
    end
    Click(1, true)
    Click(2, false)
    Click(3, true)
    Click(3, false)
    local expected = { { true, false }, { false, true }, { true, true }, { false, false } }
    for slot, want in ipairs(expected) do
        local id = state.bags[0][slot].itemID
        assertEq(ns.PositionLock.GetPinAtSlot(0, slot) == id, want[1], "Pin state of slot " .. slot)
        assertEq((ns.Protection.IsProtected(0, slot, id)), want[2], "Protection of slot " .. slot)
    end
    for _, def in ipairs(ns.Constants.LOCK_KEYBINDS) do
        for _, pinDef in ipairs(ns.Constants.PIN_KEYBINDS) do
            assertTrue(def.key ~= pinDef.key, "Lock and pin never offer the same shortcut")
        end
    end

    -- Both icons show, in the bags and with the vendor or Disenchant overlay up
    local btns = {}
    for slot = 1, 4 do
        local btn = NewWidget()
        btn.GetBagID = function() return 0 end
        btn.GetSlotIndex = function() return slot end
        btns[slot] = btn
    end
    for _, mode in ipairs({ "BAGS", "SELL", "DISENCHANT" }) do
        state.merchantOpen = mode == "SELL"
        state.spellTargeting = mode == "DISENCHANT"
        state.currentSpells = mode == "DISENCHANT" and { [13262] = true } or {}
        for slot, want in ipairs(expected) do
            local btn = btns[slot]
            ns.BagOverlays.UpdateButton(btn, {}, false)
            local badge, blocker = btn._lockInvBadge, btn._lockInvBlocker
            local blocked = mode ~= "BAGS" and want[2]
            local where = mode .. " slot " .. slot
            assertEq(blocker:IsShown(), blocked, "Only locked items are blocked: " .. where)
            if blocked then
                assertEq(blocker.pinTex:IsShown(), want[1], "Pin icon on the overlay: " .. where)
            else
                assertEq(badge:IsShown() and badge.pinIcon:IsShown(), want[1], "Pin icon: " .. where)
                assertEq(badge:IsShown() and badge.icon:IsShown(), want[2], "Padlock icon: " .. where)
            end
        end
    end
    state.merchantOpen, state.spellTargeting, state.currentSpells = false, false, {}

    -- Baganator shows one widget per corner, so the pin and the padlock each have their own
    local oldBaganator, widgets = Baganator, {}
    Baganator = { API = { RegisterCornerWidget = function(_, id, onUpdate, onInit, position)
        widgets[id] = { onUpdate = onUpdate, icon = onInit(NewWidget()), corner = position.corner }
    end } }
    ns.BagOverlays._baganatorRegistered = false
    ns.BagOverlays.RegisterThirdPartyBagHooks()
    Baganator = oldBaganator
    local status, pinWidget = widgets.lockinventory_status, widgets.lockinventory_pin
    assertTrue(status.corner ~= pinWidget.corner, "Baganator widgets use different corners")
    assertEq(pinWidget.icon:GetTexture(), ns.Constants.ICONS.PIN, "Baganator pin icon")
    local function WidgetShown(widget, itemID, location)
        local result = widget.onUpdate(widget.icon, { itemID = itemID, itemLink = state.items[itemID].link, itemLocation = location })
        assertEq(result, widget.icon:IsShown(), "Baganator widget result matches its icon")
        return result
    end
    for slot, want in ipairs(expected) do
        local id, location = state.bags[0][slot].itemID, { bagID = 0, slotIndex = slot }
        assertEq(WidgetShown(pinWidget, id, location), want[1], "Baganator pin of slot " .. slot)
        assertEq(WidgetShown(status, id, location), want[2], "Baganator padlock of slot " .. slot)
    end
    assertFalse(WidgetShown(pinWidget, PIN, { bagID = 0, slotIndex = 4 }), "No Baganator pin on a copy outside the pinned slot")
    assertFalse(WidgetShown(pinWidget, PIN, nil), "No Baganator pin on an item without a location (other characters)")
    ns.db.settings.showPinIcons = false
    assertFalse(WidgetShown(pinWidget, PIN, { bagID = 0, slotIndex = 1 }), "Baganator pin respects showPinIcons")
    ns.db.settings.showPinIcons = true

    -- Baganator redraws when a pin or lock changes, even if its window is the only one open
    local requests = 0
    ns.BagOverlays._refreshScheduled = false -- earlier async tests drop pending timers
    Baganator = { API = { RequestItemButtonsRefresh = function() requests = requests + 1 end } }
    assertFalse(ns.BagOverlays.IsAnyContainerVisible(), "No other bag window is open")
    ns.Database.ClearPinnedSlot(PIN)
    assertTrue(requests > 0, "Unpinning refreshes Baganator")
    requests = 0
    assertTrue(ns.PositionLock.PinSlot(0, 1), "Pin again")
    assertTrue(requests > 0, "Pinning refreshes Baganator")
    requests = 0
    ns.ConfigFrame.frame:Hide()
    FireEvent("CURRENT_SPELL_CAST_CHANGED")
    FireEvent("BAG_UPDATE_DELAYED")
    assertEq(requests, 0, "Spell casts and looting do not redraw Baganator while the other windows are closed")
    ns.BagSort.isSorting = true
    ns.FireCallback("SETTINGS_CHANGED")
    assertEq(requests, 0, "No Baganator refresh during a sort")
    ns.BagSort.isSorting = false
    ns.FireCallback("BAGS_SORTED", 0)
    assertEq(requests, 1, "One Baganator refresh after the sort")
    Baganator = oldBaganator

    -- Tooltip: one line for the sale protection, one for the pin
    ns.Tooltip._hooksInstalled = false
    local oldProcessor, oldEnum, append = TooltipDataProcessor, Enum, nil
    Enum = setmetatable({ TooltipDataType = { Item = 0 } }, { __index = oldEnum })
    TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) append = fn end }
    ns.Tooltip.InstallHooks()
    TooltipDataProcessor, Enum = oldProcessor, oldEnum
    local function TooltipText(owner, itemID)
        local lines = {}
        append({
            GetOwner = function() return owner end,
            AddLine = function() end,
            AddDoubleLine = function(_, _, text) table.insert(lines, text) end,
        }, { id = itemID })
        return table.concat(lines, "\n")
    end
    for slot, want in ipairs(expected) do
        local text = TooltipText(btns[slot], state.bags[0][slot].itemID)
        assertEq(text:find("won't be moved", 1, true) ~= nil, want[1], "Pin line of slot " .. slot)
        assertEq(text:find("Protected from sale", 1, true) ~= nil, want[2], "Protection line of slot " .. slot)
    end
    state.bags[0][4] = { itemID = PIN }
    local copy = TooltipText(btns[4], PIN)
    assertTrue(copy:find("Pinned position", 1, true) and not copy:find("won't be moved", 1, true), "A copy outside the pinned slot is not described as held")
    state.bags[0][4] = { itemID = 2001 }

    -- The Pinned tab lists pinned items, locked or not, and Remove clears only the pin
    ns.ConfigFrame.OpenTab(2)
    local rows = ns.ConfigFrame.frame.panels[2].scrollContent._rows
    local shown = 0
    for _, row in ipairs(rows) do shown = shown + (row:IsShown() and 1 or 0) end
    assertEq(shown, 3, "Header plus the two pinned items")
    assertEq(ns.Database.GetPinnedItems()[2].itemID, 3002, "Sorted by name")
    rows[3].delBtn._scripts.OnClick(rows[3].delBtn)
    assertTrue(ns.Database.GetPinnedSlot(3002) == nil, "Remove clears the pin")
    assertTrue(ns.Database.GetLockedItem(3002) ~= nil, "Remove keeps the lock")

    -- A pin-only item cannot be dragged in any unlock mode, but it can be sold with a right-click or disenchanted
    local unlockModes = { "NONE", "ALL", "QUEST", "PROTECTED" }
    for _, mode in ipairs(unlockModes) do
        ns.Guards.SetBypassMode(mode)
        C_Container.PickupContainerItem(0, 1)
        ns.Guards.OnPickupContainerItem(0, 1)
        assertEq(state.cursor, nil, "Pinned item is not dragged out: " .. mode)
        state.spellTargeting, state.currentSpells = true, { [13262] = true }
        ns.Guards.OnPickupContainerItem(0, 1) -- Clicking a slot with a targeting spell leaves the cursor empty
        assertFalse(ns.Guards.HandleBlockedSlotClick(0, 1, "DISENCHANT", "Disenchant"), "Pin-only item can be disenchanted: " .. mode)
        assertTrue(state.spellTargeting, "Disenchant is not cancelled: " .. mode)
        state.spellTargeting, state.currentSpells = false, {}
        assertFalse(ns.Guards.HandleBlockedSlotClick(0, 1, "SELL"), "Pin-only item can be sold with a right-click: " .. mode)
    end

    -- While unlocked, the bag button tooltip says that pinned items must be unpinned before dragging them out
    local oldTooltip, tipLines = GameTooltip, nil
    GameTooltip = setmetatable({ AddLine = function(_, text) table.insert(tipLines, text) end }, {
        __index = function() return function() end end,
    })
    for lang, hint in pairs({ enUS = "unpin them before dragging", ptBR = "remova o pin antes de arrastá-los" }) do
        LockInventoryAPI.SetLanguage(lang)
        for _, mode in ipairs(unlockModes) do
            ns.Guards.SetBypassMode(mode)
            tipLines = {}
            ns.BagLockButton.combinedBtn._scripts.OnEnter(ns.BagLockButton.combinedBtn)
            local found = table.concat(tipLines, "\n"):find(hint, 1, true) ~= nil
            assertEq(found, mode ~= "NONE", "Unpin hint in the unlock tooltip: " .. lang .. " " .. mode)
        end
    end
    GameTooltip = oldTooltip
    LockInventoryAPI.SetLanguage("enUS")
    ns.Guards.SetBypassMode("NONE")

    -- Bank deposits leave a pinned item in place even while unlocked
    state.bankOpen, state.bags[-1] = true, {}
    ns.BankMove.OnBankOpened()
    ns.Guards.SetBypassMode("ALL")
    local queue = ns.BankMove.ScanMoveTo("ALL", "ALL_ITEMS", "ALL")
    assertTrue(#queue > 0, "Other items are deposited")
    for _, op in ipairs(queue) do
        assertFalse(op.srcBag == 0 and op.srcSlot == 1, "Pinned item is not deposited")
    end
    ns.Guards.SetBypassMode("NONE")
    ns.BankMove.OnBankClosed()
    state.bankOpen = false

    -- Dropping on the Pinned tab pins the dragged stack; typed IDs and unknown sources pin the first copy
    state.bags = { [0] = { { itemID = PIN }, { itemID = 4002 }, { itemID = 4002 } } }
    local addBtn = ns.ConfigFrame.frame.panels[2].dropBar.addBtn
    local edit
    for i = 1, 20 do
        local name, value = debug.getupvalue(addBtn._scripts.OnClick, i)
        if name == "edit" then edit = value end
    end
    local function PickUp(slot)
        C_Container.PickupContainerItem(0, slot)
        ns.Guards.OnPickupContainerItem(0, slot)
        state.bags[0][slot].isLocked = true
    end
    local function Submit()
        addBtn._scripts.OnClick(addBtn)
        for _, item in pairs(state.bags[0]) do item.isLocked = nil end
        local pin = ns.Database.GetPinnedSlot(4002)
        ns.Database.ClearPinnedSlot(4002)
        return pin
    end
    PickUp(3)
    assertEq(Submit().slot, 3, "The dragged stack is pinned, not the first copy")
    assertEq(state.cursor, nil, "The drop returns the item to its slot")
    state.shiftDown = true
    PickUp(3)
    local endPin = Submit()
    state.shiftDown = false
    assertTrue(endPin.fromEnd and endPin.slot == 3 and endPin.offset == 2, "Shift pins the dragged stack from the end")
    edit:SetText("4002")
    assertEq(Submit().slot, 2, "A typed ID ignores the last dragged slot")
    state.cursor = { "item", 4002, state.items[4002].link }
    assertEq(Submit().slot, 2, "An item held from elsewhere ignores the last dragged slot")
    PickUp(3)
    state.bags[0][3] = { itemID = 2001, isLocked = true }
    assertEq(Submit().slot, 2, "A slot that no longer holds the item is ignored")

    ns.Database.ClearPinnedSlot(PIN)
    while ns.Database.UnlockItem(LOCK) do end
    while ns.Database.UnlockItem(3002) do end

    -- A set piece moved by a sort stays protected at a vendor until its new slot is known, however the sort ends
    ns.Database.LockItem(LOCK)
    ContainerFrameCombinedBags.EnumerateValidItems = function() return ipairs(btns) end
    ContainerFrameCombinedBags._shown = true
    local batchSize = ns.BagSort._batchSize
    for _, ending in ipairs({ "DONE", "COMBAT", "SPELL" }) do
        local setSlot = { isBags = true, bag = 0, slot = 4 }
        state.equipmentSets = { { name = "Tank", itemIDs = { [17] = 3002 }, locations = { [17] = setSlot } } }
        ns.EquipmentSets.Refresh()
        state.merchantOpen = true
        ns.Guards.OnMerchantShow()
        -- The set piece is in slot 4 and slot 2 has a duplicate
        state.bags = { [0] = { { itemID = 2001 }, { itemID = 3002 }, { itemID = LOCK }, { itemID = 3002 } } }
        assertFalse(ns.Protection.IsProtected(0, 2, 3002), "A duplicate is not protected before the sort")
        state.asyncMode, state.timers, ns.BagSort._batchSize = true, {}, 1
        requests = 0
        Baganator = { API = { RequestItemButtonsRefresh = function() requests = requests + 1 end } }
        ns.BagSort.Sort()
        while state.bags[0][1].itemID ~= LOCK do FlushTimers(1) end
        assertTrue(ns.BagSort.isSorting, "Still sorting after the last move")
        assertEq(state.bags[0][3].itemID, 3002, "Set piece moved to slot 3")
        state.bags[0][3].isLocked = ending ~= "DONE" -- an early stop can leave the last move waiting for the server

        -- The vendor overlay follows the moved items
        local nextTimer = #state.timers + 1
        FireEvent("BAG_UPDATE_DELAYED")
        table.remove(state.timers, nextTimer).fn()
        assertTrue(ns.BagSort.isSorting, "Only the overlay refresh ran")
        assertTrue(btns[1]._lockInvBlocker:IsShown(), "Locked item is blocked in its new slot")
        assertTrue(btns[3]._lockInvBlocker:IsShown(), "Set piece is blocked in its new slot")
        assertEq(requests, 0, "The overlay refresh does not redraw Baganator during a sort")

        -- If it is sold anyway, it is bought back
        ns.Guards.RecordSellAttempt(0, 3)
        table.insert(state.buyback, state.items[3002].link)
        assertTrue(ns.Guards.CheckEmergencyBuyback(), "Set piece sold during a sort is bought back")

        if ending ~= "DONE" then
            state.inCombat = ending == "COMBAT"
            state.spellTargeting = ending == "SPELL"
            FlushTimers(500)
            assertFalse(ns.BagSort.isSorting, "Sort stopped: " .. ending)
            state.bags[0][3].isLocked = nil
            state.spellTargeting = false
            assertTrue(ns.Protection.IsProtected(0, 3, 3002), "Still protected until the sets are read again: " .. ending)
        end
        setSlot.slot = 3
        FireEvent("BAG_UPDATE_DELAYED")
        FlushTimers(500)
        if ending == "COMBAT" then
            assertTrue(ns.Protection.IsProtected(0, 3, 3002), "Still protected in combat")
            state.inCombat = false
            FireEvent("PLAYER_REGEN_ENABLED")
            FlushTimers(500)
        end
        assertFalse(ns.BagSort.isSorting, "Sort finished: " .. ending)
        assertTrue(ns.Protection.IsProtected(0, 3, 3002), "Set piece protected in its new slot: " .. ending)
        assertFalse(ns.Protection.IsProtected(0, 2, 3002), "Duplicate is sellable again: " .. ending)
        assertFalse(btns[2]._lockInvBlocker:IsShown(), "Duplicate is not blocked after the sort: " .. ending)
        assertTrue(btns[3]._lockInvBlocker:IsShown(), "Set piece is blocked after the sort: " .. ending)
    end
    Baganator = oldBaganator
    ns.BagSort._batchSize = batchSize
    state.asyncMode, state.timers, state.merchantOpen, state.equipmentSets = false, {}, false, {}
    ns.Guards.OnMerchantClosed()
    ns.EquipmentSets.Refresh()
    ContainerFrameCombinedBags._shown, ContainerFrameCombinedBags.EnumerateValidItems = false, nil
    while ns.Database.UnlockItem(LOCK) do end
    state.bagSizes = {}
    print("[PASS] Test AA: Pin and Lock are independent (shortcuts, icons, vendor/Disenchant overlay, tooltip, Pinned tab, bank)")
end

-- Test AB: a pinned item goes back to its pinned slot when it is unequipped
do
    local SWORD, SHIELD, RING = 3001, 3002, 3003
    local worn = {}
    local oldInventory = GetInventoryItemID
    GetInventoryItemID = function(_, invSlot) return worn[invSlot] end
    state.inCombat, state.bankOpen, state.merchantOpen = false, false, false
    state.cursor, state.spellTargeting, state.currentSpells = nil, false, {}
    state.bagSizes, state.bagTypes, state.equipmentSets = { [0] = 6, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }, {}, {}
    state.asyncMode, state.timers = true, {}
    ns.Guards.SetBypassMode("NONE")

    local function Layout()
        local out = {}
        for s = 1, 6 do out[s] = state.bags[0][s] and state.bags[0][s].itemID or "-" end
        return table.concat(out, " ")
    end
    -- Sword pinned at slot 4, then equipped into an empty weapon slot
    local function Equipped()
        for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
        worn = {}
        state.bags = { [0] = { [2] = { itemID = 2001 }, [4] = { itemID = SWORD } } }
        FireEvent("PLAYER_ENTERING_WORLD")
        assertTrue(ns.PositionLock.PinSlot(0, 4), "Sword pinned")
        state.bags[0][4], worn[16] = nil, SWORD
        FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, false)
        FlushTimers()
        assertEq(Layout(), "- 2001 - - - -", "Equipping moves nothing else")
    end
    -- The client drops an unequipped item in the first free slot
    local function Unequip()
        worn[16], state.bags[0][1] = nil, { itemID = SWORD }
        FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    end
    local HOME, AWAY = "- 2001 - 3001 - -", "3001 2001 - - - -"

    Equipped()
    Unequip()
    FlushTimers()
    assertEq(Layout(), HOME, "Unequipped sword is back in its pinned slot")
    local btn = NewWidget()
    btn.GetBagID = function() return 0 end
    btn.GetSlotIndex = function() return 4 end
    ns.BagOverlays.UpdateButton(btn, {}, false)
    assertTrue(btn._lockInvBadge:IsShown() and btn._lockInvBadge.pinIcon:IsShown(), "Pin icon shown again")
    assertFalse(btn._lockInvBadge.ghost:IsShown(), "No longer a Ghost Pin")

    -- The event can come before the bags are updated
    Equipped()
    worn[16] = nil
    FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    FlushTimers(2)
    state.bags[0][1] = { itemID = SWORD }
    FlushTimers()
    assertEq(Layout(), HOME, "Waits for the item to reach the bags")

    -- Swapping weapons: the replaced weapon was put in the pinned slot, and moves to where the sword landed
    Equipped()
    state.bags[0][4] = { itemID = SHIELD }
    Unequip()
    FlushTimers()
    assertEq(Layout(), "3002 2001 - 3001 - -", "Swaps with the item in the pinned slot")

    -- Two pinned items that replace each other both end in their own slots
    Equipped()
    ns.Database.SetPinnedSlot(RING, "BAG", 0, 6, false)
    state.bags[0][6], worn[16] = { itemID = SWORD }, RING
    FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, false)
    FlushTimers()
    assertEq(Layout(), HOME, "Sword leaves the ring's slot for its own")
    worn[16], state.bags[0][1] = nil, { itemID = RING }
    FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    FlushTimers()
    assertEq(Layout(), "- 2001 - 3001 - 3003", "Ring returns too")

    -- Combat: nothing moves until it ends
    Equipped()
    state.inCombat = true
    Unequip()
    FlushTimers()
    assertEq(Layout(), AWAY, "No move in combat")
    state.inCombat = false
    FireEvent("PLAYER_REGEN_ENABLED")
    FlushTimers()
    assertEq(Layout(), HOME, "Returns after combat")

    -- Waits for a locked slot, an item on the cursor, a spell looking for a target, or a sort
    local blockers = {
        locked = function(on) state.bags[0][1].isLocked = on end,
        cursor = function(on) state.cursor = on and { "item", 2001 } or nil end,
        spell = function(on) state.spellTargeting = on end,
        sort = function(on) ns.BagSort.isSorting = on end,
    }
    for name, set in pairs(blockers) do
        Equipped()
        Unequip()
        set(true)
        FlushTimers(3)
        assertEq(Layout(), AWAY, "Waits: " .. name)
        set(false)
        FlushTimers()
        assertEq(Layout(), HOME, "Then returns: " .. name)
    end

    -- An item that never reaches the bags is given up on, and is not moved much later
    Equipped()
    worn[16] = nil
    FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    assertTrue(FlushTimers(200) < 200, "Stops trying")
    state.bags[0][1] = { itemID = SWORD }
    FireEvent("PLAYER_REGEN_ENABLED")
    FlushTimers()
    assertEq(Layout(), AWAY, "No late move")

    -- Without a pin the item stays where the game puts it
    Equipped()
    ns.Database.ClearPinnedSlot(SWORD)
    Unequip()
    FlushTimers()
    assertEq(Layout(), AWAY, "Unpinned item is left alone")

    GetInventoryItemID = oldInventory
    ns.PositionLock.InitWorn()
    for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
    state.asyncMode, state.timers, state.bagSizes = false, {}, {}
    print("[PASS] Test AB: Pinned equipment returns to its slot when unequipped (swap, combat, locks, cursor, spell, sort)")
end

-- Test AC: equipping a pinned item passes the pin to the item it replaces
do
    local MACE, SWORD, SHIELD = 3001, 3002, 3003
    local worn = {}
    local oldInventory = GetInventoryItemID
    GetInventoryItemID = function(_, invSlot) return worn[invSlot] end
    state.inCombat, state.bankOpen, state.merchantOpen = false, false, false
    state.cursor, state.spellTargeting, state.currentSpells = nil, false, {}
    state.bagSizes, state.bagTypes, state.equipmentSets = { [0] = 6, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }, {}, {}
    state.asyncMode, state.timers = true, {}
    ns.Guards.SetBypassMode("NONE")

    local function Layout()
        local out = {}
        for s = 1, 6 do out[s] = state.bags[0][s] and state.bags[0][s].itemID or "-" end
        return table.concat(out, " ")
    end
    local function Pins()
        local out = {}
        for id, pin in pairs(ns.Database.GetAllPinnedSlots()) do
            table.insert(out, id .. "@" .. (pin.fromEnd and ("end" .. pin.offset) or pin.slot))
        end
        table.sort(out)
        return table.concat(out, " ")
    end
    -- Sword worn, mace pinned at slot 4
    local function Start(fromEnd)
        FlushTimers()
        for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
        worn = { [16] = SWORD }
        state.bags = { [0] = { [2] = { itemID = 2001 }, [4] = { itemID = MACE } } }
        FireEvent("PLAYER_ENTERING_WORLD")
        assertTrue(ns.PositionLock.PinSlot(0, 4, fromEnd), "Mace pinned")
    end
    -- The client puts the replaced item in the slot the new one came from
    local function Swap(slot)
        slot = slot or 4
        local new = state.bags[0][slot].itemID
        state.bags[0][slot], worn[16] = { itemID = worn[16] }, new
        FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, false)
    end

    Start()
    ns.Database.UnlockItem(SWORD)
    assertEq(ns.Database.GetLockedItem(SWORD), nil, "Sword starts unlocked")
    Swap()
    FlushTimers()
    assertEq(Layout(), "- 2001 - 3002 - -", "Sword stays where the game put it")
    assertEq(Pins(), "3002@4", "The pin passes to the sword")
    assertEq(ns.Database.GetLockedItem(SWORD), nil, "The pin does not lock the sword")
    local btn = NewWidget()
    btn.GetBagID = function() return 0 end
    btn.GetSlotIndex = function() return 4 end
    ns.BagOverlays.UpdateButton(btn, {}, false)
    assertTrue(btn._lockInvBadge:IsShown() and btn._lockInvBadge.pinIcon:IsShown(), "Sword shows the pin icon")
    ns.BagSort.Sort()
    FlushTimers()
    assertEq(state.bags[0][4].itemID, SWORD, "Sort holds the sword in place")
    Swap()
    FlushTimers()
    assertEq(Pins(), "3001@4", "Swapping back passes the pin back to the mace")

    -- Quick swaps, before any timer runs
    Start()
    Swap()
    Swap()
    Swap()
    FlushTimers()
    assertEq(Pins(), "3002@4", "Pin follows quick swaps")

    -- The event can come before the bags are updated
    Start()
    worn[16] = MACE
    FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, false)
    assertEq(Pins(), "3001@4", "Nothing to pass on yet")
    state.bags[0][4] = { itemID = SWORD }
    FlushTimers()
    assertEq(Pins(), "3002@4", "Waits for the sword to reach the bags")

    -- No item moves, so it also works in combat
    Start()
    state.inCombat = true
    Swap()
    FlushTimers()
    assertEq(Pins(), "3002@4", "Passes in combat")
    state.inCombat = false

    Start(true)
    Swap()
    FlushTimers()
    assertEq(Pins(), "3002@end3", "A pin counted from the end stays that way")

    -- A sword with a pin of its own goes back to its own slot
    Start()
    ns.Database.SetPinnedSlot(SWORD, "BAG", 0, 6, false)
    Swap()
    FlushTimers()
    assertEq(Pins(), "3001@4 3002@6", "Both keep their own pins")
    assertEq(Layout(), "- 2001 - - - 3002", "Sword returns to its own slot")

    -- Two-handed swap: a second event brings the other half
    Start()
    worn[16] = nil
    FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    worn[17], state.bags[0][4] = MACE, { itemID = SWORD }
    FireEvent("PLAYER_EQUIPMENT_CHANGED", 17, false)
    FlushTimers()
    assertEq(Pins(), "3002@4", "Works when the item leaves another equipment slot")

    -- Nothing replaced, or an item that was not worn: the mace keeps its pin
    Start()
    worn = {}
    FireEvent("PLAYER_ENTERING_WORLD")
    worn[16], state.bags[0][4] = MACE, { itemID = SHIELD }
    FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, false)
    FlushTimers()
    assertEq(Pins(), "3001@4", "An item from elsewhere does not take the pin")

    -- Equipping an item that is not pinned passes nothing on
    Start()
    state.bags[0][1] = { itemID = SHIELD }
    Swap(1)
    FlushTimers()
    assertEq(Pins(), "3001@4", "Unpinned swap changes no pins")

    -- The wait ends, and a later arrival takes nothing
    Start()
    worn[16], state.bags[0][4] = MACE, nil
    FireEvent("PLAYER_EQUIPMENT_CHANGED", 16, false)
    assertTrue(FlushTimers(200) < 200, "Stops waiting")
    state.bags[0][4] = { itemID = SWORD }
    FireEvent("BAG_UPDATE_DELAYED")
    FlushTimers()
    assertEq(Pins(), "3001@4", "No late change")

    GetInventoryItemID = oldInventory
    ns.PositionLock.InitWorn()
    for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
    state.asyncMode, state.timers, state.bagSizes = false, {}, {}
    print("[PASS] Test AC: Equipping a pinned item passes its pin to the item it replaces")
end

-- Test AD: sorting the bags sends misplaced pinned items back to their slots
do
    state.inCombat, state.bankOpen, state.merchantOpen = false, false, false
    state.cursor, state.spellTargeting, state.currentSpells, state.equipmentSets = nil, false, {}, {}
    state.asyncMode, state.timers = false, {}
    ns.Guards.SetBypassMode("NONE")
    local origTotal, origEnum = NUM_TOTAL_EQUIPPED_BAG_SLOTS, Enum

    local function Unpin()
        for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
    end
    -- pins: [itemID] = { bag, slot, fromEndOffset }
    local function Reset(sizes, types, pins, bags)
        Unpin()
        state.bagSizes = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
        for k, v in pairs(sizes) do state.bagSizes[k] = v end
        state.bagTypes, state.bags = types or {}, bags
        for id, p in pairs(pins) do
            ns.Database.SetPinnedSlot(id, "BAG", p[1], p[2], p[3] ~= nil, p[3])
        end
        ns.PositionLock.RebuildIndex()
    end
    local function Layout(bag)
        local out = {}
        for s = 1, state.bagSizes[bag] do
            local it = state.bags[bag] and state.bags[bag][s]
            out[s] = it and it.itemID or "-"
        end
        return table.concat(out, " ")
    end
    local function Sorted(msg, ...)
        assertTrue(ns.BagSort.Sort(), msg)
        for i = 1, select("#", ...) do assertEq(Layout(i - 1), (select(i, ...)), msg) end
        assertEq(#ns.BagSort.BuildPlan(), 0, msg .. ": nothing left to move")
    end

    Reset({ [0] = 5 }, nil, { [3001] = { 0, 4 } }, { [0] = { [1] = { itemID = 3001 }, [2] = { itemID = 2001 } } })
    Sorted("Back to an empty pinned slot", "2001 - - 3001 -")

    Reset({ [0] = 5 }, nil, { [3001] = { 0, 4 } }, { [0] = { [1] = { itemID = 3001 }, [4] = { itemID = 2001 } } })
    Sorted("The item in the pinned slot makes way", "2001 - - 3001 -")

    Reset({ [0] = 5 }, nil, { [3001] = { 0, nil, 1 } }, { [0] = { [1] = { itemID = 3001 }, [5] = { itemID = 2001 } } })
    Sorted("Pin counted from the end", "2001 - - - 3001")

    -- The largest stack goes to the pinned slot, as Fix Pins does
    Reset({ [0] = 5 }, nil, { [2001] = { 0, 4 } }, { [0] = {
        [1] = { itemID = 2001, stackCount = 5 }, [2] = { itemID = 2001, stackCount = 20 } } })
    Sorted("Largest stack", "2001 - - 2001 -")
    assertEq(state.bags[0][4].stackCount, 20, "Largest stack is in the pinned slot")

    -- Pinned items in each other's slots, in a full bag
    Reset({ [0] = 3 }, nil, { [3001] = { 0, 1 }, [3002] = { 0, 2 }, [4001] = { 0, 3 } }, { [0] = {
        [1] = { itemID = 3002 }, [2] = { itemID = 4001 }, [3] = { itemID = 3001 } } })
    Sorted("Full circle of pins", "3001 3002 4001")

    -- 3001 sits in the slot of 4001, which is not in the bags: 2001 must not take that slot
    Reset({ [0] = 4 }, nil, { [3001] = { 0, 4 }, [4001] = { 0, 3 } }, { [0] = {
        [3] = { itemID = 3001 }, [4] = { itemID = 2001 } } })
    Sorted("Ghost Pin stays empty", "2001 - - 3001")
    Reset({ [0] = 2 }, nil, { [3001] = { 0, 2 }, [4001] = { 0, 1 } }, { [0] = {
        [1] = { itemID = 3001 }, [2] = { itemID = 2001 } } })
    Sorted("No room to respect both pins", "3001 2001")

    -- The occupant does not fit the herb bag the pinned herb comes from
    Reset({ [0] = 3, [1] = 2 }, { [1] = 32 }, { [2002] = { 0, 3 } }, {
        [0] = { [3] = { itemID = 4001 } }, [1] = { [1] = { itemID = 2002 } } })
    Sorted("Occupant goes to a free slot that accepts it", "4001 - 2002", "- -")

    Reset({ [0] = 4, [1] = 2 }, { [1] = 32 }, { [2002] = { 0, 3 }, [3002] = { 0, 1 } }, {
        [0] = { [3] = { itemID = 4001 } }, [1] = { [1] = { itemID = 2002 } } })
    Sorted("The free slot is not one reserved for another item", "- 4001 2002 -", "- -")
    Reset({ [0] = 2, [1] = 2 }, { [1] = 32 }, { [3001] = { 1, 1 } }, { [0] = { [1] = { itemID = 3001 } }, [1] = {} })
    Sorted("Pin in a bag that no longer accepts the item", "3001 -", "- -")

    -- The Reagent Bag and bags excluded from clean-up are left alone, whichever end the pin is on
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    Enum = { BagIndex = { ReagentBag = 5 }, BagSlotFlags = { DisableAutoSort = 1 } }
    local origFlag = C_Container.GetBagSlotFlag
    C_Container.GetBagSlotFlag = function(bag) return bag == 1 end
    for _, bag in ipairs({ 1, 5 }) do
        Reset({ [0] = 2, [bag] = 2 }, nil, { [2001] = { bag, 2 } }, { [0] = { [1] = { itemID = 2001 } }, [bag] = {} })
        Sorted("Pin in ignored bag " .. bag, "2001 -")
        assertEq(Layout(bag), "- -", "Nothing goes in")
        Reset({ [0] = 2, [bag] = 2 }, nil, { [2001] = { 0, 2 } }, { [0] = {}, [bag] = { [1] = { itemID = 2001 } } })
        Sorted("Item in ignored bag " .. bag, "- -")
        assertEq(Layout(bag), "2001 -", "Nothing comes out")
    end
    C_Container.GetBagSlotFlag, NUM_TOTAL_EQUIPPED_BAG_SLOTS, Enum = origFlag, origTotal, origEnum

    -- Slots locked by the server, at either end, are left alone
    Reset({ [0] = 3 }, nil, { [3001] = { 0, 3 } }, { [0] = { [1] = { itemID = 3001, isLocked = true } } })
    assertEq(#ns.BagSort.BuildPlan(), 0, "Locked source")
    Reset({ [0] = 3 }, nil, { [3001] = { 0, 3 } }, { [0] = {
        [1] = { itemID = 3001 }, [3] = { itemID = 2001, isLocked = true } } })
    assertEq(#ns.BagSort.BuildPlan(), 0, "Locked pinned slot")

    -- Unpinned while the sort runs: the slot is no longer a target
    state.asyncMode = true
    local origBatch = ns.BagSort._batchSize
    ns.BagSort._batchSize = 1
    Reset({ [0] = 6 }, nil, { [3001] = { 0, 5 }, [3002] = { 0, 6 } }, { [0] = {
        [3] = { itemID = 3001 }, [4] = { itemID = 3002 } } })
    ns.BagSort.Sort()
    ns.Database.ClearPinnedSlot(3002)
    FlushTimers()
    assertFalse(ns.BagSort.isSorting, "Sort finished")
    assertEq(Layout(0), "3002 - - - 3001 -", "Unpinned item is sorted instead")

    -- Combat stops it
    Reset({ [0] = 6 }, nil, { [3001] = { 0, 5 }, [3002] = { 0, 6 } }, { [0] = {
        [3] = { itemID = 3001 }, [4] = { itemID = 3002 } } })
    ns.BagSort.Sort()
    state.inCombat = true
    FlushTimers()
    assertEq(Layout(0), "- - - 3002 3001 -", "Nothing moves in combat")
    state.inCombat = false
    ns.BagSort._batchSize, state.asyncMode, state.timers = origBatch, false, {}

    -- Randomized: pins win, nothing is lost, foreign items stay out of the herb bag, and it settles
    math.randomseed(7)
    local ids = { 1001, 2001, 2002, 2003, 3001, 3002, 4001, 5001, 6001 }
    for _ = 1, 500 do
        local fill, bags, total = math.random(), { [0] = {}, [1] = {}, [2] = {} }, {}
        local sizes, pins, used = { [0] = 8, [1] = 6, [2] = 4 }, {}, {}
        for bag = 0, 2 do
            for s = 1, sizes[bag] do
                if math.random() < fill then
                    local id = bag == 2 and (math.random() < 0.5 and 2002 or 2003) or ids[math.random(#ids)]
                    local n = math.random((state.items[id] and state.items[id].maxStack) or 20)
                    bags[bag][s] = { itemID = id, stackCount = n }
                    total[id] = (total[id] or 0) + n
                end
            end
        end
        for _, id in ipairs({ 2002, 3001, 3002, 4001, 5001 }) do
            local bag = math.random(0, id == 2002 and 2 or 1)
            local s = math.random(sizes[bag])
            if not used[bag .. ":" .. s] then
                used[bag .. ":" .. s] = true
                pins[id] = { bag, s }
            end
        end
        Reset(sizes, { [2] = 32 }, pins, bags)
        local empty = 0
        for bag = 0, 1 do
            for s = 1, sizes[bag] do
                if not bags[bag][s] and not used[bag .. ":" .. s] then empty = empty + 1 end
            end
        end
        local had = {}
        for id in pairs(total) do had[id] = true end
        ns.BagSort.Sort()
        if empty >= 5 then
            for id, p in pairs(pins) do
                local it = state.bags[p[1]][p[2]]
                if had[id] then assertEq(it and it.itemID, id, "Pinned item is in its slot") end
            end
        end
        for bag = 0, 2 do
            for _, it in pairs(state.bags[bag]) do
                total[it.itemID] = total[it.itemID] - (it.stackCount or 1)
                if bag == 2 then assertEq(state.items[it.itemID].family, 32, "Only herbs in herb bag") end
            end
        end
        for id, left in pairs(total) do assertEq(left, 0, "No units lost: " .. id) end
        assertEq(#ns.BagSort.BuildPlan(), 0, "Stable after one sort")
    end

    Unpin()
    state.bags, state.bagSizes, state.bagTypes = {}, {}, {}
    print("[PASS] Test AD: Sorting sends misplaced pinned items back to their slots")
end

-- Test AE: our button covers the bank clean-up button and sorts the bank around its pins
do
    state.inCombat, state.merchantOpen, state.cursor, state.spellTargeting = false, false, nil, false
    state.currentSpells, state.equipmentSets, state.asyncMode, state.timers = {}, {}, false, {}
    ns.Guards.SetBypassMode("NONE")
    local origEnum, origHook, origTooltip, origBank, origSlots = Enum, hooksecurefunc, GameTooltip, C_Bank, state.purchasedBankSlots
    state.purchasedBankSlots = 1

    local function Unpin()
        for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
    end
    local function Reset(pins, bags, types)
        Unpin()
        state.bagSizes = { [0] = 3, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [-1] = 4, [5] = 3 }
        state.bagTypes = types or {}
        state.bags = { [0] = bags[0] or {}, [-1] = bags[-1] or {}, [5] = bags[5] or {} }
        state.bankOpen = true
        ns.BankMove.OnBankOpened()
        for id, p in pairs(pins) do
            ns.Database.SetPinnedSlot(id, p[1] >= 0 and p[1] < 5 and "BAG" or "BANK", p[1], p[2], false)
        end
        ns.PositionLock.RebuildIndex()
    end
    local function Layout(bag)
        local out = {}
        for s = 1, state.bagSizes[bag] do
            local it = state.bags[bag][s]
            out[s] = it and it.itemID or "-"
        end
        return table.concat(out, " ")
    end
    local function Bank() return Layout(-1) .. " / " .. Layout(5) end

    -- Pins go back, a Ghost Pin stays empty, the bags do not change
    Reset({ [3001] = { 5, 2 }, [5001] = { -1, 1 }, [6001] = { 0, 1 } }, {
        [0] = { [3] = { itemID = 6001 } },
        [-1] = { [3] = { itemID = 3001 }, [4] = { itemID = 2001 } },
        [5] = { [2] = { itemID = 1001 }, [3] = { itemID = 4001 } },
    })
    assertTrue(ns.BagSort.Sort("BANK"), "Bank sort runs")
    assertEq(Bank(), "- 4001 2001 1001 / - 3001 -", "Bank sorted around its pins, across bank bags")
    assertEq(Layout(0), "- - 6001", "Bags are not changed, not even misplaced pins")
    assertEq(#ns.BagSort.BuildPlan(nil, "BANK"), 0, "A sorted bank needs no moves")
    local before = Bank()
    ns.BagSort.Sort()
    assertEq(Layout(0), "6001 - -", "Bag sort still returns the bag pin")
    assertEq(Bank(), before, "Bag sort does not change the bank")

    -- Items to sell last is a setting for the bags
    local S = ns.db.settings
    S.sortSellLast = true
    Reset({}, { [-1] = { [3] = { itemID = 1001 }, [4] = { itemID = 2001 } } })
    ns.BagSort.Sort("BANK")
    assertEq(Bank(), "2001 1001 - - / - - -", "Greys are not sent to the last bank slots")
    S.sortSellLast = false

    -- Profession bank bag
    Reset({}, { [-1] = { [1] = { itemID = 2002 }, [2] = { itemID = 4001 } } }, { [5] = 32 })
    ns.BagSort.Sort("BANK")
    assertEq(Bank(), "4001 - - - / 2002 - -", "Herbs go to the herb bank bag")

    -- Refusals, and the bank closing halfway
    Reset({}, { [-1] = { [3] = { itemID = 2001 } } })
    state.inCombat = true
    assertFalse(ns.BagSort.Sort("BANK"), "Refuses in combat")
    state.inCombat = false
    state.bankOpen = false
    ns.BankMove.OnBankClosed()
    assertFalse(ns.BagSort.Sort("BANK"), "Refuses with the bank closed")
    assertEq(Bank(), "- - 2001 - / - - -", "Nothing moved")
    local origBatch = ns.BagSort._batchSize
    ns.BagSort._batchSize, state.asyncMode = 1, true
    Reset({}, { [-1] = { [3] = { itemID = 2001 }, [4] = { itemID = 4001 } } })
    ns.BagSort.Sort("BANK")
    before = Bank()
    state.bankOpen = false
    ns.BankMove.OnBankClosed()
    FlushTimers()
    assertFalse(ns.BagSort.isSorting, "Stops when the bank closes")
    assertEq(Bank(), before, "No moves after the bank closes")
    -- Waits for a locked bank slot
    Reset({}, { [-1] = { [3] = { itemID = 2001 }, [4] = { itemID = 4001 } } })
    ns.BagSort.Sort("BANK")
    for s = 1, 4 do if state.bags[-1][s] then state.bags[-1][s].isLocked = true end end
    before = Bank()
    FlushTimers(5)
    assertTrue(ns.BagSort.isSorting, "Still waiting")
    assertEq(Bank(), before, "Locked bank slots are not touched")
    for s = 1, 4 do if state.bags[-1][s] then state.bags[-1][s].isLocked = nil end end
    FlushTimers()
    assertEq(Bank(), "4001 2001 - - / - - -", "Finishes once they unlock")
    ns.BagSort._batchSize, state.asyncMode, state.timers = origBatch, false, {}

    -- The cover: sorts the bank, and steps aside for the Warband bank
    Enum = { BankType = { Character = 0, Account = 2 } }
    local hooks, bankType = {}, 0
    hooksecurefunc = function(tbl, name, fn) if tbl == BankPanel then hooks[name] = fn end end
    BankPanel = NewWidget()
    BankPanel.AutoSortButton = NewWidget()
    BankPanel.GetActiveBankType = function() return bankType end
    BankPanel.SetBankType = function() end
    Reset({ [3001] = { 5, 2 } }, { [-1] = { [3] = { itemID = 3001 }, [4] = { itemID = 2001 } } })
    ns.BankButton.OnBankOpened()
    local cover = ns.BagSortButton.bankCover
    assertTrue(cover ~= nil and cover:IsShown(), "Cover shown on the character bank")
    cover._scripts.OnClick(cover, "RightButton")
    assertEq(Bank(), "- - 3001 2001 / - - -", "Right-click does nothing")
    cover._scripts.OnClick(cover, "LeftButton")
    assertEq(Bank(), "2001 - - - / - 3001 -", "Click sorts the bank and returns the pin")
    local line
    GameTooltip = setmetatable({ AddLine = function(_, text) line = text end }, {
        __index = function() return function() end end,
    })
    cover._scripts.OnEnter(cover)
    assertEq(line, ns.L.BANK_SORT_TOOLTIP_DESC, "Bank tooltip")
    GameTooltip = origTooltip
    bankType = 2
    hooks.SetBankType()
    assertFalse(cover:IsShown(), "Cover hidden on the Warband bank")
    bankType = 0
    hooks.SetBankType()
    assertTrue(cover:IsShown(), "Cover back on the character bank")
    ns.BankButton.OnBankOpened()
    assertTrue(ns.BagSortButton.bankCover == cover, "Only one cover")

    state.bags[-1] = { [4] = { itemID = 2001 } }
    SlashCmdList["LOCKINVENTORY"]("sort bank")
    assertEq(Layout(-1), "2001 - - -", "/li sort bank")

    -- Bank tabs: their filters come from the tab data
    Enum = { BankType = { Character = 0, Account = 2 }, BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_2 = 7 },
        BagSlotFlags = { DisableAutoSort = 1, ClassEquipment = 2, ClassConsumables = 4 } }
    local flags = { 0, 2 }
    C_Bank = { FetchPurchasedBankTabData = function()
        return { { ID = 6, name = "A", depositFlags = flags[1] }, { ID = 7, name = "B", depositFlags = flags[2] } }
    end }
    local function Tabs()
        Reset({}, {})
        state.bagSizes[-1], state.bagSizes[5], state.bagSizes[6], state.bagSizes[7] = 0, 0, 3, 3
        state.bags[6] = { [2] = { itemID = 3001 }, [3] = { itemID = 2001 } }
        state.bags[7] = {}
        ns.BagSort.Sort("BANK")
        return Layout(6) .. " / " .. Layout(7)
    end
    assertEq(Tabs(), "2001 - - / 3001 - -", "Equipment goes to the equipment tab")
    flags = { 1, 2 }
    assertEq(Tabs(), "- 3001 2001 / - - -", "A tab excluded from clean-up is left alone")

    Unpin()
    Enum, hooksecurefunc, C_Bank, BankPanel, state.purchasedBankSlots = origEnum, origHook, origBank, nil, origSlots
    ns.BankButton.OnBankClosed()
    ns.BankMove.OnBankClosed()
    state.bankOpen, state.bags, state.bagSizes, state.bagTypes = false, {}, {}, {}
    print("[PASS] Test AE: Bank clean-up button sorts the bank around its pins (cover, Warband bank, tabs, safety stops)")
end

-- Test AF: with the bank open, a sort first brings the items found in both places to its side
do
    state.inCombat, state.merchantOpen, state.cursor, state.spellTargeting = false, false, nil, false
    state.currentSpells, state.equipmentSets, state.asyncMode, state.timers = {}, {}, false, {}
    ns.Guards.SetBypassMode("NONE")
    local origEnum, origTotal, origSlots, origFlag = Enum, NUM_TOTAL_EQUIPPED_BAG_SLOTS, state.purchasedBankSlots, C_Container.GetBagSlotFlag
    state.purchasedBankSlots = 1

    local function Unpin()
        for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
    end
    local function Reset(pins, bags)
        Unpin()
        state.bagSizes = { [0] = 4, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [-1] = 5 }
        state.bagTypes, state.bags = {}, { [0] = bags[0] or {}, [-1] = bags[-1] or {} }
        state.bankOpen = true
        ns.BankMove.OnBankOpened()
        for id, p in pairs(pins) do
            ns.Database.SetPinnedSlot(id, p[1] == -1 and "BANK" or "BAG", p[1], p[2], false)
        end
        ns.PositionLock.RebuildIndex()
    end
    local function Layout(bag)
        local out = {}
        for s = 1, state.bagSizes[bag] do
            local it = state.bags[bag] and state.bags[bag][s]
            out[s] = it and (it.itemID .. "x" .. (it.stackCount or 1)) or "-"
        end
        return table.concat(out, " ")
    end
    local function Both() return Layout(0) .. " / " .. Layout(-1) end
    local function Shared()
        return {
            [0] = { [1] = { itemID = 6001 }, [3] = { itemID = 2001, stackCount = 5 } },
            [-1] = { [2] = { itemID = 4001 }, [5] = { itemID = 2001, stackCount = 10 } },
        }
    end

    -- The filter and mode chosen on the bank bar do not matter
    ns.BankMove.SetTransferMode("ALL_ITEMS")
    ns.BankMove.SetSelectedPlayerBag("BAG_1")
    Reset({}, Shared())
    ns.BagSort.Sort("BANK")
    assertEq(Both(), "6001x1 - - - / 4001x1 2001x15 - - -", "Bank sort takes the matching item from the bags")
    Reset({}, Shared())
    ns.BagSort.Sort()
    assertEq(Both(), "6001x1 2001x15 - - / - 4001x1 - - -", "Bag sort takes the matching item from the bank")
    ns.BankMove.SetTransferMode("MATCH")
    ns.BankMove.SetSelectedPlayerBag("ALL")

    Reset({}, Shared())
    state.bankOpen = false
    ns.BankMove.OnBankClosed()
    ns.BagSort.Sort()
    assertEq(Both(), "6001x1 2001x5 - - / - 4001x1 - - 2001x10", "Bank closed: only the bags are sorted")

    -- Pinned stacks stay on their side, in place or not
    Reset({ [2001] = { 0, 3 } }, Shared())
    ns.BagSort.Sort("BANK")
    assertEq(Both(), "6001x1 - 2001x5 - / 4001x1 2001x10 - - -", "Item in its bag slot is not deposited")
    Reset({ [2001] = { 0, 4 } }, Shared())
    ns.BagSort.Sort("BANK")
    assertEq(Both(), "6001x1 - 2001x5 - / 4001x1 2001x10 - - -", "Bag pin out of place is not deposited")
    Reset({ [2001] = { -1, 5 } }, Shared())
    ns.BagSort.Sort()
    assertEq(Both(), "6001x1 2001x5 - - / - 4001x1 - - 2001x10", "Item in its bank slot is not taken")
    Reset({ [2001] = { -1, 1 } }, Shared())
    ns.BagSort.Sort()
    assertEq(Both(), "6001x1 2001x5 - - / - 4001x1 - - 2001x10", "Bank pin out of place is not taken")

    -- No room: what does not fit stays, and the sort still runs
    Reset({}, { [0] = { [2] = { itemID = 3001 } }, [-1] = { [1] = { itemID = 4001 }, [2] = { itemID = 3001 } } })
    state.bagSizes[-1] = 2
    ns.BagSort.Sort("BANK")
    assertEq(Both(), "- 3001x1 - - / 3001x1 4001x1", "Full bank")

    -- Ignored bags take no part, on either side
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    Enum = { BagIndex = { ReagentBag = 5, BankBag_1 = 6 }, BagSlotFlags = { DisableAutoSort = 1 } }
    C_Container.GetBagSlotFlag = function(bag) return bag == 1 end
    for _, bag in ipairs({ 5, 1 }) do
        Reset({}, { [-1] = { [2] = { itemID = 2001, stackCount = 10 } } })
        state.bagSizes[bag], state.bags[bag] = 2, { [2] = { itemID = 2001, stackCount = 5 } }
        ns.BagSort.Sort("BANK")
        assertEq(Layout(bag) .. " / " .. Layout(-1), "- 2001x5 / 2001x10 - - - -", "Nothing leaves ignored bag " .. bag)
        ns.BagSort.Sort()
        assertEq(Layout(bag) .. " / " .. Layout(-1), "- 2001x5 / 2001x10 - - - -", "An item only in ignored bag " .. bag .. " does not match")
        state.bags[0] = { [1] = { itemID = 2001, stackCount = 1 } }
        ns.BagSort.Sort()
        assertEq(Layout(bag) .. " / " .. Layout(0), "- 2001x5 / 2001x11 - - -", "Nothing goes into ignored bag " .. bag)
    end
    C_Container.GetBagSlotFlag, NUM_TOTAL_EQUIPPED_BAG_SLOTS, Enum = origFlag, origTotal, origEnum

    -- Warband bank on screen: the bag sort leaves the bank alone
    Enum = { BankType = { Character = 0, Account = 2 } }
    BankPanel = { GetActiveBankType = function() return 2 end }
    Reset({}, Shared())
    ns.BagSort.Sort()
    assertEq(Both(), "6001x1 2001x5 - - / - 4001x1 - - 2001x10", "No transfer while the Warband bank is shown")
    BankPanel, Enum = nil, origEnum

    -- Async: waits for the transfer to settle, refuses a second sort, and stops for combat and spells
    state.asyncMode = true
    local function Begin()
        FlushTimers()
        Reset({}, Shared())
        state.bags[0][4] = { itemID = 4001, stackCount = 2 }
        assertTrue(ns.BagSort.Sort("BANK"), "Started")
        assertTrue(ns.BankMove.isMoving, "Transfer runs first")
    end
    Begin()
    assertFalse(ns.BagSort.Sort("BANK"), "Second sort refused during the transfer")
    assertFalse(ns.BagSort.Sort(), "Bag sort refused too")
    state.bags[-1][5].isLocked = true -- the server has not confirmed the first move yet
    FlushTimers(1)
    local before = Layout(-1)
    FlushTimers(8)
    assertEq(Layout(-1), before, "Sort waits while the server settles")
    state.bags[-1][5].isLocked = nil
    FlushTimers()
    assertEq(Both(), "6001x1 - - - / 4001x3 2001x15 - - -", "Then sorts")
    assertFalse(ns.BankMove.isMoving or ns.BagSort.isSorting, "Finished")

    for _, stop in ipairs({ "inCombat", "spellTargeting" }) do
        Begin()
        before = Both()
        state[stop] = true
        FlushTimers()
        assertEq(Both(), before, "Stops for " .. stop)
        state[stop] = false
        FlushTimers()
        assertEq(Both(), before, "And does not resume after " .. stop)
        assertFalse(ns.BankMove.isMoving or ns.BagSort.isSorting, "Idle after " .. stop)
    end

    Begin()
    state.bankOpen = false
    ns.BankMove.OnBankClosed()
    before = Both()
    FlushTimers()
    assertEq(Both(), before, "Stops when the bank closes")
    assertFalse(ns.BankMove.isMoving or ns.BagSort.isSorting, "Idle after the bank closes")

    -- The bags could still be sorted without the bank, but the sort was interrupted (BSORT-10)
    for _, settling in ipairs({ false, true }) do
        FlushTimers()
        Reset({}, { [0] = { [2] = { itemID = 6001 }, [4] = { itemID = 2001, stackCount = 5 } },
            [-1] = { [1] = { itemID = 2001, stackCount = 10 }, [2] = { itemID = 6001 } } })
        assertTrue(ns.BagSort.Sort(), "Bag sort started")
        if settling then
            state.bags[0][4].isLocked = true -- both moves are sent, and the first is not confirmed yet
            FlushTimers(1)
            assertEq(state.bags[-1][2], nil, "Last move sent")
        end
        assertTrue(ns.BankMove.isMoving, "Transfer running, settling=" .. tostring(settling))
        state.bankOpen = false
        ns.BankMove.OnBankClosed()
        before = Layout(0)
        state.bags[0][4].isLocked = nil
        FlushTimers()
        assertEq(Layout(0), before, "Bag sort does not run after the bank closes, settling=" .. tostring(settling))
        assertFalse(ns.BankMove.isMoving or ns.BagSort.isSorting, "Bag sort idle after the bank closes")
    end
    state.asyncMode, state.timers = false, {}

    -- Randomized, both directions: nothing lost, pinned slots kept, nothing left to sort
    math.randomseed(11)
    local ids = { 1001, 2001, 2002, 3001, 4001, 6001 }
    for round = 1, 400 do
        local bags, total, pins = { [0] = {}, [-1] = {} }, {}, {}
        for _, bag in ipairs({ 0, -1 }) do
            for s = 1, bag == 0 and 12 or 14 do
                if math.random() < 0.6 then
                    local id = ids[math.random(#ids)]
                    local n = math.random((state.items[id] and state.items[id].maxStack) or 20)
                    bags[bag][s] = { itemID = id, stackCount = n }
                    total[id] = (total[id] or 0) + n
                    if math.random() < 0.15 then pins[id] = { bag, s } end
                end
            end
        end
        Reset(pins, bags)
        state.bagSizes[0], state.bagSizes[-1] = 12, 14
        local scope = round % 2 == 0 and "BANK" or "BAG"
        ns.BagSort.Sort(scope)
        for id, p in pairs(pins) do
            local it = state.bags[p[1]][p[2]]
            assertEq(it and it.itemID, id, "Pinned item still in its slot")
        end
        for _, bag in ipairs({ 0, -1 }) do
            for _, it in pairs(state.bags[bag]) do total[it.itemID] = total[it.itemID] - (it.stackCount or 1) end
        end
        for id, left in pairs(total) do assertEq(left, 0, "No units lost: " .. id) end
        assertEq(#ns.BagSort.BuildPlan(nil, scope), 0, "Stable after one sort")
    end

    Unpin()
    state.purchasedBankSlots = origSlots
    ns.BankMove.OnBankClosed()
    state.bankOpen, state.bags, state.bagSizes, state.bagTypes = false, {}, {}, {}
    print("[PASS] Test AF: Sorting with the bank open brings matching items to the sorted side")
end

-- Test AG: slots show only their icons, with no colored frame over the item
do
    state.inCombat, state.merchantOpen, state.bankOpen, state.spellTargeting = false, false, false, false
    state.equipmentSets, state.bagTypes = {}, {}
    ns.Guards.SetBypassMode("NONE")
    for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
    for _, id in ipairs({ 2001, 3001, 4001, 6001 }) do
        while ns.Database.UnlockItem(id) do end
        while ns.Database.RemoveAutoSellItem(id) do end
    end
    state.bagSizes = { [0] = 6, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
    state.bags = { [0] = { { itemID = 2001 }, { itemID = 3001 }, { itemID = 4001 }, { itemID = 6001 }, { itemID = 3002 } } }
    ns.Database.LockItem(2001)
    ns.PositionLock.PinSlot(0, 2)
    ns.Database.LockItem(4001)
    ns.PositionLock.PinSlot(0, 3)
    ns.Database.AddAutoSellItem(6001)
    ns.PositionLock.PinSlot(0, 5)
    state.bags[0][5] = nil

    -- Records every texture of the badge, the first frame created on a slot
    local origCreateFrame = CreateFrame
    local function ShownTextures(slot)
        local frames = {}
        CreateFrame = function()
            local frame, textures = NewWidget(), {}
            frame.CreateTexture = function()
                local tex = NewWidget()
                table.insert(textures, tex)
                return tex
            end
            table.insert(frames, textures)
            return frame
        end
        local btn = NewWidget()
        btn.GetBagID = function() return 0 end
        btn.GetSlotIndex = function() return slot end
        ns.BagOverlays.UpdateButton(btn, {}, false)
        CreateFrame = origCreateFrame
        local out = {}
        for _, tex in ipairs(frames[1]) do
            if tex:IsShown() then table.insert(out, tostring(tex:GetTexture())) end
        end
        table.sort(out)
        return table.concat(out, " + ")
    end
    local ICONS = ns.Constants.ICONS
    local function Icons(...)
        local out = { ... }
        for i = 1, #out do out[i] = tostring(out[i]) end
        table.sort(out)
        return table.concat(out, " + ")
    end
    assertEq(ShownTextures(1), Icons(ICONS.LOCK), "Lock only")
    assertEq(ShownTextures(2), Icons(ICONS.PIN), "Pin only")
    assertEq(ShownTextures(3), Icons(ICONS.LOCK, ICONS.PIN), "Lock and pin")
    assertEq(ShownTextures(4), Icons(ICONS.AUTOSELL), "Auto-Sell")
    assertEq(ShownTextures(5), Icons(ns.Api.GetItemNameAndLink(3002).icon, ICONS.PIN), "Ghost Pin")

    for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
    ns.Database.UnlockItem(2001)
    ns.Database.UnlockItem(4001)
    ns.Database.RemoveAutoSellItem(6001)
    state.bags, state.bagSizes = {}, {}
    print("[PASS] Test AG: Slots show only their icons, without colored frames")
end

-- Test AH: WoW: Forever bank (tabs only, -1 is the Keyring, tabs hold bags) and moves the game refuses
do
    state.inCombat, state.merchantOpen, state.cursor, state.spellTargeting = false, false, nil, false
    state.currentSpells, state.equipmentSets, state.asyncMode, state.timers = {}, {}, false, {}
    ns.Guards.SetBypassMode("NONE")
    for id in pairs(ns.Database.GetAllPinnedSlots()) do ns.Database.ClearPinnedSlot(id) end
    local origEnum, origBank, origTotal, origWarn = Enum, C_Bank, NUM_TOTAL_EQUIPPED_BAG_SLOTS, ns.Warn
    local origPickup, origFree = C_Container.PickupContainerItem, C_Container.GetContainerNumFreeSlots
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    Enum = {
        BagIndex = { Characterbanktab = -2, Keyring = -1, ReagentBag = 5, CharacterBankTab_1 = 6, CharacterBankTab_2 = 7, CharacterBankTab_3 = 8 },
        BankType = { Character = 0, Account = 2 },
    }
    C_Bank = { FetchPurchasedBankTabData = function()
        return { { ID = 6, name = "", depositFlags = 0 }, { ID = 7, name = "", depositFlags = 0 }, { ID = 8, name = "", depositFlags = 0 } }
    end }
    state.items[7001] = { name = "Herb Pouch", link = "|Hitem:7001|h[Herb Pouch]|h", quality = 1, classID = 1, subClassID = 2, family = 32, maxStack = 1, sellPrice = 1 }
    state.items[7002] = { name = "Reagent Pouch", link = "|Hitem:7002|h[Reagent Pouch]|h", quality = 1, classID = 1, subClassID = 11, family = 0, maxStack = 1, sellPrice = 1 }

    -- What the game does: the Keyring takes nothing here, and tab 2 takes what `accepts` allows
    local errors, serverSide, accepts = 0, false, nil
    C_Container.PickupContainerItem = function(bag, slot)
        local cur = state.cursor
        if cur and (bag == -1 or (bag == 7 and accepts and not accepts(cur[2]))) and not (cur[5] == bag and cur[6] == slot) then
            errors = errors + 1
            if serverSide then state.cursor = nil end
            return
        end
        return origPickup(bag, slot)
    end
    local function Reset(bags, bagItem)
        state.bagSizes = { [0] = 4, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0, [-1] = 4, [-2] = 3, [6] = 4, [7] = 2, [8] = 2 }
        state.bagTypes = {}
        state.bags = { [0] = bags[0] or {}, [-1] = {}, [-2] = { [2] = bagItem and { itemID = bagItem } or nil },
            [6] = bags[6] or {}, [7] = bags[7] or {}, [8] = bags[8] or {} }
        state.bankOpen, errors = true, 0
        ns.BankMove.OnBankOpened()
    end
    local function Layout(...)
        local out = {}
        for _, bag in ipairs({ ... }) do
            local row = {}
            for s = 1, state.bagSizes[bag] do
                row[s] = state.bags[bag][s] and state.bags[bag][s].itemID or "-"
            end
            table.insert(out, table.concat(row, " "))
        end
        return table.concat(out, " / ")
    end

    -- The Keyring is not part of the bank
    Reset({ [6] = { [3] = { itemID = 2001 }, [4] = { itemID = 4001 } } })
    assertEq(ns.Api.GetBankContainerID(), nil, "No main bank on this client")
    assertFalse(ns.Api.IsBankBagID(-1), "The Keyring is not a bank bag")
    assertTrue(ns.Api.IsBankBagID(6), "Tabs are bank bags")
    assertEq(#ns.Api.GetBankContainers(), 3, "Only the tabs are listed")
    ns.BagSort.Sort("BANK")
    assertEq(Layout(6, 7, 8), "4001 2001 - - / - - / - -", "Bank sorted inside the tabs")
    assertEq(errors, 0, "Nothing is sent to the Keyring")
    state.bags[-1][1] = { itemID = 2001 }
    assertFalse((ns.PositionLock.PinSlot(-1, 1)), "Keyring slots cannot be pinned")
    ns.db.settings.bankSelectedTarget = "MAIN"
    assertEq(ns.BankMove.GetSelectedTarget(), "ALL", "Saved Main Bank filter falls back to all")
    ns.db.settings.bankSelectedTarget = "ALL"

    -- Herb bag in tab 2, with no type reported by the client: only herbs go in, not even another herb bag
    accepts = function(id) return id == 2002 or id == 2003 end
    Reset({ [6] = { [1] = { itemID = 2002 }, [2] = { itemID = 7001 }, [3] = { itemID = 4001 } }, [7] = {} }, 7001)
    ns.BagSort.Sort("BANK")
    assertEq(errors, 0, "No refused moves with a herb bag in the bank")
    assertEq(Layout(7), "2002 -", "Herb goes to the herb bag")
    assertTrue(Layout(6):find("7001") ~= nil, "The spare herb bag stays in a general tab")

    -- Reagent bag in tab 2: left alone, as in the bags
    accepts = function() return false end
    Reset({ [6] = { [1] = { itemID = 1001 }, [2] = { itemID = 3001 }, [3] = { itemID = 4001 }, [4] = { itemID = 5001 } },
        [7] = { [2] = { itemID = 2001 } }, [8] = { [1] = { itemID = 6001 } } }, 7002)
    ns.BagSort.Sort("BANK")
    assertEq(errors, 0, "No refused moves with a reagent bag in the bank")
    assertEq(Layout(7), "- 2001", "Reagent bag in the bank is not touched")

    -- A bag the addon knows nothing about: one refusal, then it is left out and the rest is sorted
    local warned
    ns.Warn = function(fmt, ...) warned = fmt end
    for _, server in ipairs({ false, true }) do
        serverSide, warned = server, nil
        Reset({ [6] = { [1] = { itemID = 1001 }, [2] = { itemID = 2001 }, [3] = { itemID = 3001 }, [4] = { itemID = 4001 } },
            [7] = {}, [8] = { [1] = { itemID = 5001 }, [2] = { itemID = 3002 } } })
        ns.BagSort.Sort("BANK")
        -- Refused by the server, moves of the same batch may already be on their way
        assertTrue(errors >= 1 and errors <= (server and 3 or 1), "Refused moves are not repeated, server=" .. tostring(server) .. ", errors=" .. errors)
        assertEq(Layout(6, 7, 8), "3001 3002 4001 2001 / - - / 5001 1001", "The other tabs are sorted")
        assertEq(warned, ns.L.SORT_REFUSED, "The player is told")
        assertFalse(ns.BagSort.isSorting, "Sort finished")
    end
    -- And in the transfer before the sort
    serverSide = false
    Reset({ [0] = { [1] = { itemID = 2001, stackCount = 20 }, [2] = { itemID = 2001, stackCount = 20 }, [3] = { itemID = 2001, stackCount = 20 } },
        [7] = { [1] = { itemID = 2001, stackCount = 20 } }, [6] = {} })
    state.bagSizes[7] = 6
    ns.BagSort.Sort("BANK")
    assertTrue(errors <= 2, "The transfer stops sending items to a bag that refuses them")

    C_Container.PickupContainerItem, C_Container.GetContainerNumFreeSlots, ns.Warn = origPickup, origFree, origWarn
    Enum, C_Bank, NUM_TOTAL_EQUIPPED_BAG_SLOTS = origEnum, origBank, origTotal
    state.items[7001], state.items[7002] = nil, nil
    ns.BankMove.OnBankClosed()
    state.bankOpen, state.bags, state.bagSizes, state.bagTypes = false, {}, {}, {}
    print("[PASS] Test AH: Forever bank tabs, Keyring, bags in the bank, and moves the game refuses")
end

-- Test AI: our button covers Blizzard's sell junk button, and nothing is left at the top of the window
do
    local origHook, origUpdate, origTooltip, origToggle = hooksecurefunc, MerchantFrame_Update, GameTooltip, ns.ConfigFrame.Toggle
    state.inCombat, state.merchantOpen, state.cursor, state.asyncMode, state.timers = false, true, nil, false, {}
    state.equipmentSets, state.bagSizes, state.bagTypes = {}, {}, {}
    ns.Guards.SetBypassMode("NONE")
    ns.EquipmentSets.Refresh()

    -- As in MerchantFrame_Update: Blizzard only looks at grey items
    local greys, desaturated, updateHook = 0, nil, nil
    MerchantFrame_Update = function() end
    hooksecurefunc = function(name, fn) if name == "MerchantFrame_Update" then updateHook = fn end end
    MerchantSellAllJunkButton = NewWidget()
    MerchantSellAllJunkButton.Icon = { SetDesaturated = function(_, value) desaturated = value end }
    local function GameUpdate()
        desaturated = greys == 0
        updateHook()
    end
    ns.MerchantButton.button = nil
    ns.MerchantButton.Init()
    local cover = ns.MerchantButton.button
    assertTrue(cover ~= nil and updateHook ~= nil, "Cover created over Blizzard's button")
    assertEq(rawget(ns.MerchantButton, "preview"), nil, "No gold preview at the top")

    -- Only an Auto-Sell item: Blizzard's button would be off
    ns.Database.AddAutoSellItem(6001)
    state.bags = { [0] = { [1] = { itemID = 6001 }, [2] = { itemID = 2001, stackCount = 5 } } }
    ns.MerchantButton.OnMerchantShow()
    GameUpdate()
    assertEq(cover.countText:GetText(), "1", "Count of what would be sold")
    assertFalse(desaturated, "Icon stays lit for Auto-Sell items")

    local total
    GameTooltip = setmetatable({ AddDoubleLine = function(_, left, right) if left == ns.L.SELL_PREVIEW_TOTAL then total = right end end }, {
        __index = function() return function() end end,
    })
    cover._scripts.OnEnter(cover)
    assertEq(total, ns.FormatMoney(3500), "Tooltip shows the sale total")
    GameTooltip = origTooltip

    local toggled = 0
    ns.ConfigFrame.Toggle = function() toggled = toggled + 1 end
    cover._scripts.OnClick(cover, "RightButton")
    assertEq(toggled, 1, "Right-click opens the addon window")
    assertTrue(state.bags[0][1] ~= nil, "Right-click sells nothing")

    -- Greys and Auto-Sell items go in one click; locked greys and the rest stay
    ns.Database.LockItem(1002)
    greys = 2
    state.bags[0][3], state.bags[0][4] = { itemID = 1001, stackCount = 3 }, { itemID = 1002 }
    cover._scripts.OnClick(cover, "LeftButton")
    assertTrue(state.bags[0][1] == nil and state.bags[0][3] == nil, "Click sells the list and the greys")
    assertTrue(state.bags[0][2] ~= nil and state.bags[0][4] ~= nil, "Unlisted and locked items stay")
    ns.MerchantButton.Update()
    GameUpdate()
    assertEq(cover.countText:GetText(), "", "No count when nothing is left to sell")
    assertTrue(desaturated, "Icon off with only a locked grey left")
    ns.MerchantButton.OnMerchantShow()
    assertTrue(ns.MerchantButton.button == cover, "Only one cover")

    ns.Database.RemoveAutoSellItem(6001)
    ns.Database.UnlockItem(1002)
    hooksecurefunc, MerchantFrame_Update, ns.ConfigFrame.Toggle = origHook, origUpdate, origToggle
    state.merchantOpen, state.bags = false, {}
    print("[PASS] Test AI: one sell button, over Blizzard's sell junk button")
end

print("\nALL TESTS PASSED SUCCESSFULLY!")
