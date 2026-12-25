local _, ns = ...

-- Compatibility layer targeting WoW: Forever (1.60.x / Mainline UI framework)
-- with graceful fallbacks where legacy globals or test mocks are used.
local Api = {}
ns.Api = Api

-- Zero-allocation integer slot key supporting negative bag IDs (e.g., BANK_CONTAINER = -1)
function Api.SlotKey(bag, slot)
    return (bag + 10) * 1000 + slot
end

function Api.GetBankContainerID()
    return BANK_CONTAINER or -1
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
    return 6
end

function Api.GetNumBankSlots()
    if GetNumBankSlots then
        local numSlots, isFull = GetNumBankSlots()
        return numSlots or 0, isFull and true or false
    end
    return 0, false
end

function Api.GetBankBagIDFromIndex(bankBagIndex)
    if type(bankBagIndex) ~= "number" or bankBagIndex < 1 or bankBagIndex > Api.GetMaxBankBagSlots() then
        return nil
    end
    return Api.GetNumBagSlots() + bankBagIndex
end

function Api.GetBankBagIndexFromBagID(bagID)
    if type(bagID) ~= "number" then
        return nil
    end
    local base = Api.GetNumBagSlots()
    local idx = bagID - base
    if idx >= 1 and idx <= Api.GetMaxBankBagSlots() then
        return idx
    end
    return nil
end

function Api.IsPlayerBagID(bag)
    return type(bag) == "number" and bag >= 0 and bag <= Api.GetMaxBagIndex()
end

function Api.IsBankBagID(bag)
    if type(bag) ~= "number" then
        return false
    end
    if bag == Api.GetBankContainerID() then
        return true
    end
    local base = Api.GetNumBagSlots()
    return bag > base and bag <= (base + Api.GetMaxBankBagSlots())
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
    if bit and bit.band then
        return bit.band(itemFamily, bagType) ~= 0
    end
    if bit32 and bit32.band then
        return bit32.band(itemFamily, bagType) ~= 0
    end
    return itemFamily == bagType
end

function Api.GetItemMaxStack(item)
    if not item then
        return 1
    end
    local _, _, _, _, _, _, _, maxStack = Api.GetItemInfo(item)
    if type(maxStack) == "number" and maxStack > 0 then
        return maxStack
    end
    return 1
end

function Api.PickupContainerItem(bag, slot)
    if C_Container and C_Container.PickupContainerItem then
        return C_Container.PickupContainerItem(bag, slot)
    end
    if PickupContainerItem then
        return PickupContainerItem(bag, slot)
    end
end

function Api.GetBankContainers()
    local list = {}
    local mainID = Api.GetBankContainerID()
    local mainSlots = Api.GetContainerNumSlots(mainID)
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

    local numPurchased = Api.GetNumBankSlots()
    local maxBankBags = Api.GetMaxBankBagSlots()
    for i = 1, maxBankBags do
        local bagID = Api.GetBankBagIDFromIndex(i)
        local purchased = i <= numPurchased
        local numSlots = purchased and Api.GetContainerNumSlots(bagID) or 0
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
    return list
end

function Api.GetContainerNumSlots(bag)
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
