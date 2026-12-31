local _, ns = ...

-- Compatibility layer targeting WoW: Forever (1.60.x / Mainline UI framework)
-- with graceful fallbacks where legacy globals or test mocks are used.
local Api = {}
ns.Api = Api

-- Zero-allocation integer slot key supporting negative bag IDs (e.g., BANK_CONTAINER = -1)
function Api.SlotKey(bag, slot)
    return (bag + 10) * 1000 + slot
end

-- The main bank container, or nil when the client has none. On WoW: Forever the bank is made only of
-- tabs, and -1, the main bank of older clients, is the Keyring.
function Api.GetBankContainerID()
    if Enum and Enum.BagIndex and Enum.BagIndex.Bank ~= nil then
        return Enum.BagIndex.Bank
    end
    local id = BANK_CONTAINER or -1
    if Enum and Enum.BagIndex and Enum.BagIndex.Keyring == id then
        return nil
    end
    return id
end

function Api.GetNumBagSlots()
    if NUM_BAG_SLOTS then
        return NUM_BAG_SLOTS
    end
    return 4
end

function Api.GetMaxBagIndex()
    if NUM_TOTAL_EQUIPPED_BAG_SLOTS then
        return NUM_TOTAL_EQUIPPED_BAG_SLOTS
    end
    if NUM_BAG_SLOTS then
        return NUM_BAG_SLOTS
    end
    return 4
end

function Api.GetMaxBankBagSlots()
    if NUM_BANKBAGSLOTS then
        return NUM_BANKBAGSLOTS
    end
    if Enum and Enum.BagIndex then
        local highest = 0
        for i = 1, 7 do
            if Enum.BagIndex["BankBag_" .. i] ~= nil then
                highest = i
            end
        end
        if highest > 0 then
            return highest
        end
    end
    return 7
end

function Api.GetNumBankSlots()
    if GetNumBankSlots then
        local numSlots, isFull = GetNumBankSlots()
        return numSlots or 0, isFull and true or false
    end
    return 0, false
end

local function FetchModernCharacterBankTabs()
    if C_Bank and C_Bank.FetchPurchasedBankTabData and Enum and Enum.BankType and Enum.BankType.Character ~= nil then
        local ok, tabs = pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType.Character)
        if ok and type(tabs) == "table" and #tabs > 0 then
            return tabs
        end
    end
    return nil
end

function Api.GetBankBagIDFromIndex(bankBagIndex)
    if type(bankBagIndex) ~= "number" or bankBagIndex < 1 then
        return nil
    end
    local maxPlayerBag = Api.GetMaxBagIndex()
    -- Modern Character Bank Tabs (11.2+ / TWW bank UI) when classic Main Bank has 0 slots
    local mainSlots = Api.GetContainerNumSlots(Api.GetBankContainerID())
    if mainSlots == 0 then
        local tabs = FetchModernCharacterBankTabs()
        if tabs and tabs[bankBagIndex] and tabs[bankBagIndex].ID ~= nil then
            return tabs[bankBagIndex].ID
        end
    end
    -- Prefer Enum.BagIndex.BankBag_N when available and strictly after player bags (incl. Reagent Bag!)
    if Enum and Enum.BagIndex and Enum.BagIndex["BankBag_" .. bankBagIndex] ~= nil then
        local id = Enum.BagIndex["BankBag_" .. bankBagIndex]
        if id > maxPlayerBag then
            return id
        end
    end
    -- Fallback to Enum.BagIndex.CharacterBankTab_N when BankBag_N is nil (e.g., WoW: Forever 1.60.x)
    if Enum and Enum.BagIndex and Enum.BagIndex["CharacterBankTab_" .. bankBagIndex] ~= nil then
        local id = Enum.BagIndex["CharacterBankTab_" .. bankBagIndex]
        if id > maxPlayerBag then
            return id
        end
    end
    if bankBagIndex > Api.GetMaxBankBagSlots() then
        return nil
    end
    return maxPlayerBag + bankBagIndex
end

function Api.GetBankBagIndexFromBagID(bagID)
    if type(bagID) ~= "number" then
        return nil
    end
    local maxPlayerBag = Api.GetMaxBagIndex()
    -- Player bags (0..maxPlayerBag, including Reagent Bag at 5) are NEVER bank bags
    if bagID >= 0 and bagID <= maxPlayerBag then
        return nil
    end
    local mainSlots = Api.GetContainerNumSlots(Api.GetBankContainerID())
    if mainSlots == 0 then
        local tabs = FetchModernCharacterBankTabs()
        if tabs then
            for i = 1, #tabs do
                if tabs[i] and tabs[i].ID == bagID then
                    return i
                end
            end
        end
    end
    if Enum and Enum.BagIndex then
        for i = 1, 7 do
            if Enum.BagIndex["BankBag_" .. i] == bagID then
                return i
            end
        end
        for i = 1, 6 do
            if Enum.BagIndex["CharacterBankTab_" .. i] == bagID then
                return i
            end
        end
    end
    local idx = bagID - maxPlayerBag
    if idx >= 1 and idx <= Api.GetMaxBankBagSlots() then
        return idx
    end
    return nil
end

function Api.IsPlayerBagID(bag)
    return type(bag) == "number" and bag >= 0 and bag <= Api.GetMaxBagIndex()
end

function Api.IsReagentBag(bagID)
    if type(bagID) ~= "number" then
        return false
    end
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag ~= nil then
        return bagID == Enum.BagIndex.ReagentBag
    end
    -- Fallback when NUM_TOTAL_EQUIPPED_BAG_SLOTS includes Reagent Bag beyond NUM_BAG_SLOTS (e.g., 5 > 4)
    if NUM_BAG_SLOTS and NUM_TOTAL_EQUIPPED_BAG_SLOTS and NUM_TOTAL_EQUIPPED_BAG_SLOTS > NUM_BAG_SLOTS then
        return bagID > NUM_BAG_SLOTS and bagID <= NUM_TOTAL_EQUIPPED_BAG_SLOTS
    end
    return false
end

function Api.IsCraftingReagent(item)
    if not item then
        return false
    end
    local name, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, isCraftingReagent = Api.GetItemInfo(item)
    if name == nil then
        local id = ns.ExtractItemID(item)
        if id then
            Api.RequestLoadItemDataByID(id)
        end
        return false
    end
    return isCraftingReagent == true
end

function Api.CanItemFitInReagentBag(item, bagType)
    if not item then
        return false
    end
    if Api.IsCraftingReagent(item) then
        return true
    end
    if bagType and bagType ~= 0 then
        local itemID = ns.ExtractItemID(item) or item
        return Api.CanItemFitInBag(itemID, bagType)
    end
    return false
end

function Api.GetExpansionLevel()
    if GetExpansionLevel then
        return GetExpansionLevel() or 0
    end
    return 0
end

-- Bank tabs keep their filters in the tab data (Tab Settings), not in the bag slot flags
local function GetBankTabDepositFlags(bagID)
    if bagID <= Api.GetMaxBagIndex() then
        return nil
    end
    for _, tab in ipairs(FetchModernCharacterBankTabs() or {}) do
        if tab.ID == bagID then
            return tab.depositFlags
        end
    end
    return nil
end

local function HasAnyBagSlotFlag(bagID, enumKeys, legacyGlobal)
    local depositFlags = GetBankTabDepositFlags(bagID)
    if depositFlags then
        local flags, band = Enum.BagSlotFlags, (bit and bit.band) or (bit32 and bit32.band)
        for _, key in ipairs(flags and band and enumKeys or {}) do
            if flags[key] and band(depositFlags, flags[key]) ~= 0 then
                return true
            end
        end
        return false
    end
    local getter = (C_Container and C_Container.GetBagSlotFlag) or GetBagSlotFlag
    if not getter then
        return false
    end
    local E = Enum and Enum.BagSlotFlags
    local checked = {}
    if E and enumKeys then
        for i = 1, #enumKeys do
            local flag = E[enumKeys[i]]
            if flag ~= nil and not checked[flag] then
                checked[flag] = true
                local ok, val = pcall(getter, bagID, flag)
                if ok and val == true then
                    return true
                end
            end
        end
    end
    if legacyGlobal ~= nil and not checked[legacyGlobal] then
        local ok, val = pcall(getter, bagID, legacyGlobal)
        if ok and val == true then
            return true
        end
    end
    return false
end

function Api.IsBagAutoSortDisabled(bagID)
    if type(bagID) ~= "number" or bagID < 0 then
        return false
    end
    if bagID == 0 then
        if C_Container and C_Container.GetBackpackAutosortDisabled and C_Container.GetBackpackAutosortDisabled() then
            return true
        end
        if GetBackpackAutosortDisabled and GetBackpackAutosortDisabled() then
            return true
        end
    end
    return HasAnyBagSlotFlag(bagID, { "DisableAutoSort", "ExcludeCleanup" }, LE_BAG_FILTER_FLAG_IGNORE_CLEANUP)
end

function Api.IsBagJunkSellExcluded(bagID)
    if type(bagID) ~= "number" or bagID < 0 then
        return false
    end
    return HasAnyBagSlotFlag(bagID, { "ExcludeJunkSell" }, nil)
end

function Api.GetBagPriorityFlags(bagID)
    if type(bagID) ~= "number" or bagID < 0 then
        return nil
    end
    local eq = HasAnyBagSlotFlag(bagID, { "ClassEquipment", "PriorityEquipment" }, LE_BAG_FILTER_FLAG_EQUIPMENT)
    local co = HasAnyBagSlotFlag(bagID, { "ClassConsumables", "PriorityConsumables" }, LE_BAG_FILTER_FLAG_CONSUMABLES)
    local tg = HasAnyBagSlotFlag(bagID, { "ClassProfessionGoods", "PriorityTradeGoods" }, LE_BAG_FILTER_FLAG_TRADE_GOODS)
    local rg = HasAnyBagSlotFlag(bagID, { "ClassReagents", "PriorityReagents" }, nil)
    local jk = HasAnyBagSlotFlag(bagID, { "ClassJunk", "PriorityJunk" }, LE_BAG_FILTER_FLAG_JUNK)
    local qs = HasAnyBagSlotFlag(bagID, { "ClassQuestItems", "PriorityQuestItems" }, nil)
    local expCur = HasAnyBagSlotFlag(bagID, { "ExpansionCurrent" }, nil)
    local expLeg = HasAnyBagSlotFlag(bagID, { "ExpansionLegacy" }, nil)
    local hasClass = eq or co or tg or rg or jk or qs
    local hasExp = expCur or expLeg
    if hasClass or hasExp then
        return {
            equipment = eq,
            consumables = co,
            tradeGoods = tg,
            reagents = rg,
            junk = jk,
            quest = qs,
            expansionCurrent = expCur,
            expansionLegacy = expLeg,
            hasClassFilter = hasClass,
            hasExpansionFilter = hasExp,
        }
    end
    return nil
end

function Api.IsBankBagID(bag)
    if type(bag) ~= "number" then
        return false
    end
    if bag == Api.GetBankContainerID() then
        return true
    end
    if Api.GetBankBagIndexFromBagID(bag) ~= nil then
        return true
    end
    return false
end

function Api.GetContainerNumFreeSlots(bag)
    if C_Container and C_Container.GetContainerNumFreeSlots then
        local free, bagType = C_Container.GetContainerNumFreeSlots(bag)
        return free or 0, bagType or 0
    end
    if GetContainerNumFreeSlots then
        local free, bagType = GetContainerNumFreeSlots(bag)
        return free or 0, bagType or 0
    end
    -- Fallback count for test mocks without GetContainerNumFreeSlots
    local total = Api.GetContainerNumSlots(bag)
    local free = 0
    for slot = 1, total do
        if not Api.GetContainerItemID(bag, slot) then
            free = free + 1
        end
    end
    return free, 0
end

function Api.GetBagName(bag)
    if bag == Api.GetBankContainerID() then
        return ns.L and ns.L.BANK_TARGET_MAIN or "Main Bank"
    end
    if C_Container and C_Container.GetBagName then
        return C_Container.GetBagName(bag)
    end
    if GetBagName then
        return GetBagName(bag)
    end
    return nil
end

function Api.GetItemFamily(item)
    if not item then
        return 0
    end
    if C_Item and C_Item.GetItemFamily then
        return C_Item.GetItemFamily(item) or 0
    end
    if GetItemFamily then
        return GetItemFamily(item) or 0
    end
    return 0
end

function Api.CanItemFitInBag(itemID, bagType)
    if not bagType or bagType == 0 then
        return true
    end
    local itemFamily = Api.GetItemFamily(itemID)
    if not itemFamily or itemFamily == 0 then
        return false
    end
    -- For a bag or quiver, the family is what it holds, not where it goes: it only fits in general bags
    local _, _, _, _, _, classID = Api.GetItemInfoInstant(itemID)
    if classID == 1 or classID == 11 then
        return false
    end
    if bit and bit.band then
        return bit.band(itemFamily, bagType) ~= 0
    end
    if bit32 and bit32.band then
        return bit32.band(itemFamily, bagType) ~= 0
    end
    return itemFamily == bagType
end

function Api.GetItemMaxStack(item, fallbackMin)
    if not item then
        return math.max(1, fallbackMin or 1)
    end
    local name, _, _, _, _, _, _, maxStack = Api.GetItemInfo(item)
    if name == nil then
        local id = ns.ExtractItemID(item)
        if id then
            Api.RequestLoadItemDataByID(id)
        end
    end
    if type(maxStack) == "number" and maxStack > 0 then
        return maxStack
    end
    return math.max(1, fallbackMin or 1)
end

function Api.PickupContainerItem(bag, slot)
    if C_Container and C_Container.PickupContainerItem then
        return C_Container.PickupContainerItem(bag, slot)
    end
    if PickupContainerItem then
        return PickupContainerItem(bag, slot)
    end
end

function Api.GetPlayerBagContainers()
    local list = {}
    local maxBag = Api.GetMaxBagIndex()
    for bag = 0, maxBag do
        local numSlots = Api.GetContainerNumSlots(bag)
        local freeSlots, bagType = 0, 0
        if numSlots > 0 then
            freeSlots, bagType = Api.GetContainerNumFreeSlots(bag)
        end
        local name
        if bag == 0 then
            name = (ns.L and ns.L.BAG_TARGET_BACKPACK) or "Backpack"
        elseif numSlots > 0 then
            name = Api.GetBagName(bag)
        end
        table.insert(list, {
            key = "BAG_" .. tostring(bag),
            bagID = bag,
            bagIndex = bag,
            equipped = numSlots > 0,
            numSlots = numSlots,
            freeSlots = freeSlots or 0,
            bagType = bagType or 0,
            name = name,
        })
    end
    return list
end

-- On WoW: Forever each bank tab after the first is a bag placed in a bank slot. Returns that bag's item ID.
local function GetBankTabBagItemID(tabIndex)
    local container = Enum and Enum.BagIndex and Enum.BagIndex.Characterbanktab
    if container == nil then
        return nil
    end
    return Api.GetContainerItemID(container, tabIndex)
end

function Api.GetBankContainers()
    local list = {}
    local mainID = Api.GetBankContainerID()
    local mainSlots = Api.GetContainerNumSlots(mainID)

    -- Modern Character Bank Tabs (11.2+ / Warband-era Bank UI) when Main Bank (-1) has 0 slots
    if mainSlots == 0 then
        local tabs = FetchModernCharacterBankTabs()
        if tabs then
            for i, tab in ipairs(tabs) do
                local bagID = tab and tab.ID
                if bagID ~= nil then
                    local numSlots = Api.GetContainerNumSlots(bagID)
                    local freeSlots, bagType = 0, 0
                    if numSlots > 0 then
                        freeSlots, bagType = Api.GetContainerNumFreeSlots(bagID)
                    end
                    local bagItemID = GetBankTabBagItemID(i)
                    local isReagentBag = false
                    if bagItemID then
                        -- For a bag, the family is what it accepts. Covers a client that reports no type.
                        if (bagType or 0) == 0 then
                            bagType = Api.GetItemFamily(bagItemID)
                        end
                        local _, _, _, _, _, classID, subClassID = Api.GetItemInfoInstant(bagItemID)
                        isReagentBag = classID == 1 and subClassID == 11
                    end
                    table.insert(list, {
                        isReagentBag = isReagentBag,
                        key = "BANK_BAG_" .. tostring(i),
                        bagID = bagID,
                        bankIndex = i,
                        purchased = true,
                        equipped = numSlots > 0,
                        numSlots = numSlots,
                        freeSlots = freeSlots or 0,
                        bagType = bagType or 0,
                        name = (tab.name and tab.name ~= "") and tab.name or Api.GetBagName(bagID),
                        isBankTab = true,
                    })
                end
            end
            if #list > 0 then
                return list
            end
        end
    end

    if mainID ~= nil then
        local mainFree, mainType = Api.GetContainerNumFreeSlots(mainID)
        table.insert(list, {
            key = "MAIN",
            bagID = mainID,
            bankIndex = 0,
            purchased = true,
            equipped = mainSlots > 0,
            numSlots = mainSlots,
            freeSlots = mainFree,
            bagType = mainType or 0,
            name = Api.GetBagName(mainID),
        })
    end

    local numPurchased = Api.GetNumBankSlots()
    local maxBankBags = Api.GetMaxBankBagSlots()
    for i = 1, maxBankBags do
        local bagID = Api.GetBankBagIDFromIndex(i)
        if bagID ~= nil then
            local rawSlots = Api.GetContainerNumSlots(bagID)
            local purchased = (i <= numPurchased) or (rawSlots > 0)
            local numSlots = purchased and rawSlots or 0
            local freeSlots, bagType = 0, 0
            if purchased and numSlots > 0 then
                freeSlots, bagType = Api.GetContainerNumFreeSlots(bagID)
            end
            table.insert(list, {
                key = "BANK_BAG_" .. tostring(i),
                bagID = bagID,
                bankIndex = i,
                purchased = purchased,
                equipped = purchased and numSlots > 0,
                numSlots = numSlots,
                freeSlots = freeSlots or 0,
                bagType = bagType or 0,
                name = (purchased and numSlots > 0) and Api.GetBagName(bagID) or nil,
            })
        end
    end
    return list
end

function Api.GetContainerNumSlots(bag)
    if bag == nil then
        return 0
    end
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bag) or 0
    end
    if GetContainerNumSlots then
        return GetContainerNumSlots(bag) or 0
    end
    return 0
end

function Api.GetContainerItemInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        return C_Container.GetContainerItemInfo(bag, slot)
    end
    if GetContainerItemInfo then
        local icon, count, locked, quality, readable, lootable, link, isFiltered, noValue, itemID, isBound =
            GetContainerItemInfo(bag, slot)
        if not itemID and not link then
            return nil
        end
        return {
            iconFileID = icon,
            stackCount = count or 1,
            isLocked = locked or false,
            quality = quality,
            isReadable = readable,
            hasLoot = lootable,
            hyperlink = link,
            isFiltered = isFiltered,
            hasNoValue = noValue,
            itemID = itemID or ns.ExtractItemID(link),
            isBound = isBound,
        }
    end
    return nil
end

function Api.GetContainerItemID(bag, slot)
    if C_Container and C_Container.GetContainerItemID then
        return C_Container.GetContainerItemID(bag, slot)
    end
    local info = Api.GetContainerItemInfo(bag, slot)
    return info and info.itemID or nil
end

-- itemID worn in an equipment slot (INVSLOT_*), or nil
function Api.GetInventoryItemID(invSlot)
    return GetInventoryItemID and GetInventoryItemID("player", invSlot) or nil
end

function Api.GetContainerItemLink(bag, slot)
    if C_Container and C_Container.GetContainerItemLink then
        return C_Container.GetContainerItemLink(bag, slot)
    end
    local info = Api.GetContainerItemInfo(bag, slot)
    return info and info.hyperlink or nil
end

function Api.IsContainerQuestItem(bag, slot)
    if C_Container and C_Container.GetContainerItemQuestInfo then
        local qInfo = C_Container.GetContainerItemQuestInfo(bag, slot)
        if type(qInfo) == "table" then
            return (qInfo.isQuestItem == true) or (qInfo.questID ~= nil)
        end
    end
    if GetContainerItemQuestInfo then
        local isQuestItem, questId = GetContainerItemQuestInfo(bag, slot)
        return (isQuestItem == true) or (questId ~= nil)
    end
    return false
end

function Api.UseContainerItem(bag, slot)
    if C_Container and C_Container.UseContainerItem then
        return C_Container.UseContainerItem(bag, slot)
    end
    if UseContainerItem then
        return UseContainerItem(bag, slot)
    end
end

function Api.SplitContainerItem(bag, slot, amount)
    if C_Container and C_Container.SplitContainerItem then
        return C_Container.SplitContainerItem(bag, slot, amount)
    end
    if SplitContainerItem then
        return SplitContainerItem(bag, slot, amount)
    end
end

function Api.SellCursorItem()
    if SellCursorItem then
        return SellCursorItem()
    end
    if PickupMerchantItem then
        return PickupMerchantItem()
    end
end

function Api.GetItemInfo(item)
    if not item then
        return nil
    end
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(item)
    end
    if GetItemInfo then
        return GetItemInfo(item)
    end
    return nil
end

function Api.GetItemInfoInstant(item)
    if not item then
        return nil
    end
    if C_Item and C_Item.GetItemInfoInstant then
        return C_Item.GetItemInfoInstant(item)
    end
    if GetItemInfoInstant then
        return GetItemInfoInstant(item)
    end
    return nil
end

function Api.GetItemNameAndLink(itemID, fallbackLink)
    local name, link, quality, _, _, _, _, _, _, icon, sellPrice, classID, subClassID = Api.GetItemInfo(fallbackLink or itemID)
    if not icon or not classID then
        local _, _, _, _, instIcon, instClassID, instSubClassID = Api.GetItemInfoInstant(fallbackLink or itemID)
        icon = icon or instIcon
        classID = classID or instClassID
        subClassID = subClassID or instSubClassID
    end
    return {
        itemID = itemID or ns.ExtractItemID(link or fallbackLink),
        name = name or (fallbackLink and fallbackLink:match("%[(.-)%]")) or ("Item #" .. tostring(itemID)),
        link = link or fallbackLink or ("item:" .. tostring(itemID)),
        quality = quality,
        icon = icon or 134400, -- INV_Misc_QuestionMark
        sellPrice = sellPrice or 0,
        classID = classID,
        subClassID = subClassID,
    }
end

function Api.GetItemSortDetails(itemID, fallbackLink)
    local query = fallbackLink or itemID
    local name, link, quality, iLevel, _, _, _, maxStack, equipLoc, _, sellPrice, classID, subClassID, _, expacID, _, isCraftingReagent = Api.GetItemInfo(query)
    if name == nil and itemID then
        Api.RequestLoadItemDataByID(itemID)
    end
    if not classID or not equipLoc then
        local _, _, _, instEquipLoc, _, instClassID, instSubClassID = Api.GetItemInfoInstant(query)
        equipLoc = equipLoc or instEquipLoc
        classID = classID or instClassID
        subClassID = subClassID or instSubClassID
    end
    return {
        itemID = itemID or ns.ExtractItemID(link or fallbackLink),
        name = name or (fallbackLink and fallbackLink:match("%[(.-)%]")) or ("Item #" .. tostring(itemID)),
        quality = quality,
        iLevel = iLevel or 0,
        maxStack = (type(maxStack) == "number" and maxStack > 0) and maxStack or nil,
        equipLoc = equipLoc or "",
        sellPrice = sellPrice,
        classID = classID,
        subClassID = subClassID,
        expacID = expacID or 0,
        isCraftingReagent = isCraftingReagent == true,
    }
end

function Api.GetItemGUIDFromBagSlot(bag, slot)
    if ItemLocation and C_Item and C_Item.GetItemGUID and C_Item.DoesItemExist then
        local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
        if loc and C_Item.DoesItemExist(loc) then
            return C_Item.GetItemGUID(loc)
        end
    end
    return nil
end

function Api.GetSpellName(spellID)
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(spellID)
    end
    if GetSpellInfo then
        return (GetSpellInfo(spellID))
    end
    return nil
end

function Api.IsCurrentSpell(spellID)
    if C_Spell and C_Spell.IsCurrentSpell then
        return C_Spell.IsCurrentSpell(spellID) and true or false
    end
    if IsCurrentSpell then
        return IsCurrentSpell(spellID) and true or false
    end
    return false
end

function Api.GetEquipmentSetIDs()
    if C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs then
        return C_EquipmentSet.GetEquipmentSetIDs() or {}
    end
    return {}
end

function Api.GetEquipmentSetInfo(setID)
    if C_EquipmentSet and C_EquipmentSet.GetEquipmentSetInfo then
        return C_EquipmentSet.GetEquipmentSetInfo(setID)
    end
    return nil
end

function Api.GetEquipmentSetItemLocations(setID)
    if C_EquipmentSet and C_EquipmentSet.GetItemLocations then
        return C_EquipmentSet.GetItemLocations(setID)
    end
    return nil
end

function Api.GetEquipmentSetItemIDs(setID)
    if C_EquipmentSet and C_EquipmentSet.GetItemIDs then
        return C_EquipmentSet.GetItemIDs(setID)
    end
    return nil
end

function Api.UnpackEquipmentLocation(location)
    if not location or location == -1 or location == 0 then
        return nil
    end
    if EquipmentManager_GetLocationData then
        local data = EquipmentManager_GetLocationData(location)
        if data then
            return {
                player = data.isPlayer or data.player,
                bank = data.isBank or data.bank,
                bags = data.isBags or data.bags,
                voidStorage = data.isVoidStorage or data.voidStorage,
                slot = data.slot,
                bag = data.bag,
            }
        end
    end
    if EquipmentManager_UnpackLocation then
        local player, bank, bags, voidStorage, slot, bag = EquipmentManager_UnpackLocation(location)
        return {
            player = player,
            bank = bank,
            bags = bags,
            voidStorage = voidStorage,
            slot = slot,
            bag = bag,
        }
    end
    return nil
end

function Api.GetMouseFocus()
    if GetMouseFoci then
        local foci = GetMouseFoci()
        if type(foci) == "table" and foci[1] then
            return foci[1]
        end
    end
    if GetMouseFocus then
        return GetMouseFocus()
    end
    return nil
end

function Api.IsInCombat()
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

function Api.IsMerchantOpen()
    if ns.Guards and ns.Guards._merchantOpen ~= nil then
        if ns.Guards._merchantOpen then
            return true
        end
    end
    return (MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown()) and true or false
end

function Api.IsBankOpen()
    if ns.BankMove and ns.BankMove._bankOpen then
        return true
    end
    return (BankFrame and BankFrame.IsShown and BankFrame:IsShown()) and true or false
end

-- True while the bank window shows the Warband bank instead of the character's own
function Api.IsWarbandBankShown()
    local account = Enum and Enum.BankType and Enum.BankType.Account
    local panel = _G.BankPanel
    return account ~= nil and panel ~= nil and panel.GetActiveBankType ~= nil and panel:GetActiveBankType() == account
end

function Api.RequestLoadItemDataByID(itemID)
    if not itemID then
        return
    end
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
end

function Api.RegisterAddonMessagePrefix(prefix)
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        return C_ChatInfo.RegisterAddonMessagePrefix(prefix)
    end
    if RegisterAddonMessagePrefix then
        return RegisterAddonMessagePrefix(prefix)
    end
    return false
end

function Api.SendAddonMessage(prefix, message, chatType, target)
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        return C_ChatInfo.SendAddonMessage(prefix, message, chatType, target)
    end
    if SendAddonMessage then
        return SendAddonMessage(prefix, message, chatType, target)
    end
    return false
end

function Api.GetUnitName(unit)
    if UnitName then
        local name, realm = UnitName(unit or "player")
        if name and realm and realm ~= "" then
            return name .. "-" .. realm
        end
        return name
    end
    return "Player"
end

function Api.GetRealmName()
    if GetRealmName then
        return GetRealmName() or ""
    end
    return ""
end

function Api.IsInGroup()
    if IsInGroup then
        return IsInGroup() and true or false
    end
    return false
end

function Api.IsInRaid()
    if IsInRaid then
        return IsInRaid() and true or false
    end
    return false
end

function Api.IsInGuild()
    if IsInGuild then
        return IsInGuild() and true or false
    end
    return false
end

function Api.IsSpellTargeting()
    return (SpellIsTargeting and SpellIsTargeting()) and true or false
end

function Api.StopSpellTargeting()
    if SpellStopTargeting and Api.IsSpellTargeting() then
        pcall(SpellStopTargeting)
    end
end

function Api.GetCursorInfo()
    if GetCursorInfo then
        return GetCursorInfo()
    end
    return nil
end

function Api.ClearCursor()
    if ClearCursor then
        pcall(ClearCursor)
    end
end

function Api.GetNumBuybackItems()
    if GetNumBuybackItems then
        return GetNumBuybackItems() or 0
    end
    return 0
end

function Api.GetBuybackItemLink(index)
    if GetBuybackItemLink then
        return GetBuybackItemLink(index)
    end
    return nil
end

function Api.GetBuybackItemInfo(index)
    if GetBuybackItemInfo then
        return GetBuybackItemInfo(index)
    end
    return nil
end

function Api.BuybackItem(index)
    if BuybackItem then
        return BuybackItem(index)
    end
end

function Api.After(delay, fn)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, fn)
    else
        fn()
    end
end
