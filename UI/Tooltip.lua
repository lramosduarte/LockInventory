local _, ns = ...

local Tooltip = {}
ns.Tooltip = Tooltip
Tooltip._hooksInstalled = false

local function GetOwnerBagSlot(tooltip)
    if not tooltip or not tooltip.GetOwner then
        return nil, nil
    end
    local owner = tooltip:GetOwner()
    if not owner then
        return nil, nil
    end
    -- If hovering our own blocker overlay, inspect its parent bag button
    if owner.GetParent and owner:GetParent() and owner:GetParent()._lockInvBlocker == owner then
        owner = owner:GetParent()
    end

    local bag, slot
    if owner.GetBagID then
        bag = owner:GetBagID()
    elseif owner.bagID ~= nil then
        bag = owner.bagID
    elseif owner.GetParent then
        local p = owner:GetParent()
        if p == BankSlotsFrame or p == BankFrame then
            bag = ns.Api.GetBankContainerID()
        elseif p and p.GetBagID then
            bag = p:GetBagID()
        elseif p and p.GetID and owner.GetID and p ~= UIParent then
            bag = p:GetID()
        end
    end

    if owner.GetSlotIndex then
        slot = owner:GetSlotIndex()
    elseif owner.slotID ~= nil then
        slot = owner.slotID
    elseif owner.GetID then
        slot = owner:GetID()
    end

    if type(bag) == "number" and type(slot) == "number" and (ns.Api.IsPlayerBagID(bag) or ns.Api.IsBankBagID(bag)) and slot > 0 then
        return bag, slot
    end
    return nil, nil
end

local function AppendTooltipInfo(tooltip, itemID, itemLink)
    if not ns.db or not ns.db.settings.showTooltipInfo then
        return
    end
    if not tooltip or (tooltip.IsForbidden and tooltip:IsForbidden()) then
        return
    end

    local bag, slot = GetOwnerBagSlot(tooltip)
    itemID = itemID or ns.ExtractItemID(itemLink)
    if not itemID then
        return
    end

    -- Verify owner bag/slot actually matches this itemID before using slot-level lookup
    if bag ~= nil and slot ~= nil then
        local slotItemID = ns.Api.GetContainerItemID(bag, slot)
        if slotItemID ~= itemID then
            bag, slot = nil, nil
        end
    end

    local function AppendExtraLines(addedHeader)
        local pin = ns.PositionLock and ns.PositionLock.GetPinForItem(itemID)
        local bankRule = ns.Database.GetEffectiveBankRule(itemID)
        if not pin and not bankRule then
            return
        end
        if not addedHeader then
            tooltip:AddLine(" ")
        end
        if pin then
            -- Only the copy in the pinned slot is held; other copies just show where the pin is
            local isHere = bag ~= nil and ns.PositionLock.GetPinAtSlot(bag, slot) == itemID
            tooltip:AddDoubleLine(
                addedHeader and " " or "|cff4fc3f7[Lock Inventory]|r",
                string.format(isHere and ns.L.TOOLTIP_PINNED or ns.L.TOOLTIP_PIN_POSITION, ns.PositionLock.FormatPinLong(pin)),
                1, 1, 1, 0.35, 0.90, 1.0
            )
            addedHeader = true
        end
        if bankRule then
            local targetLabel = ns.Database.GetBankTargetDisplayName(bankRule.target)
            tooltip:AddDoubleLine(
                addedHeader and " " or "|cff4fc3f7[Lock Inventory]|r",
                string.format(ns.L.TOOLTIP_BANK_TARGET, targetLabel),
                1, 1, 1, 0.55, 0.85, 1.0
            )
        end
    end

    local policy = ns.Protection.GetItemPolicy(bag, slot, itemID, itemLink)
    local isProt, reasonCode, reasonText = ns.Protection.Evaluate(bag, slot, itemID, itemLink)

    if isProt then
        local r, g, b = 1.0, 0.82, 0.25
        if reasonCode == "EQUIPMENT_SET" then
            r, g, b = 0.35, 0.82, 1.0
        end
        local lineText = string.format(ns.L.TOOLTIP_PROTECTED_REASON, reasonText or ns.L.TOOLTIP_PROTECTED)
        if bag ~= nil and slot ~= nil and policy and policy.mode == "MIN_KEEP" and policy.minKeep > 0 then
            local sellCount = ns.Protection.GetAutoSellAmount(bag, slot)
            if sellCount and sellCount > 0 then
                lineText = string.format(ns.L.TOOLTIP_PROTECTED_PARTIAL_SELL, policy.minKeep, sellCount)
            end
        end
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine("|cff4fc3f7[Lock Inventory]|r", lineText, 1, 1, 1, r, g, b)
        AppendExtraLines(true)
        return
    end

    -- Check Auto-Sell (including excess stacks of items with minKeep)
    local autoEntry, sellScope = ns.Database.GetAutoSellEntry(itemID)
    if autoEntry then
        local scopeLabel = ns.Database.GetScopeDisplayName(sellScope or "ACCOUNT")
        local effectiveMinKeep = (policy and policy.mode == "MIN_KEEP" and policy.minKeep) or ns.Database.NormalizeMinKeep(autoEntry.minKeep)
        local text
        if effectiveMinKeep > 0 then
            if bag ~= nil and slot ~= nil then
                text = string.format(ns.L.TOOLTIP_AUTOSELL_EXCESS_SCOPE, scopeLabel, effectiveMinKeep)
            else
                text = string.format(ns.L.TOOLTIP_AUTOSELL_KEEP_SCOPE, scopeLabel, effectiveMinKeep)
            end
        else
            text = string.format(ns.L.TOOLTIP_AUTOSELL_SCOPE, scopeLabel)
        end
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine("|cff4fc3f7[Lock Inventory]|r", text, 1, 1, 1, 1.0, 0.45, 0.3)
        AppendExtraLines(true)
        return
    end

    -- Excess copy of a Locked item with minKeep (not in Auto-Sell list)
    if policy and policy.mode == "MIN_KEEP" and policy.minKeep > 0 then
        local totalInBags = ns.Protection.GetItemTotalBagCount(itemID)
        local text
        if bag ~= nil and slot ~= nil and totalInBags > policy.minKeep then
            text = string.format(ns.L.TOOLTIP_EXCESS_UNLOCKED, policy.minKeep, totalInBags)
            tooltip:AddLine(" ")
            tooltip:AddDoubleLine("|cff4fc3f7[Lock Inventory]|r", text, 1, 1, 1, 0.55, 0.88, 0.60)
        else
            tooltip:AddLine(" ")
            tooltip:AddDoubleLine("|cff4fc3f7[Lock Inventory]|r", policy.reasonText or ns.L.TOOLTIP_PROTECTED, 1, 1, 1, 1.0, 0.82, 0.25)
        end
        AppendExtraLines(true)
        return
    end

    AppendExtraLines(false)
end

function Tooltip.InstallHooks()
    if Tooltip._hooksInstalled then
        return
    end
    Tooltip._hooksInstalled = true

    -- Modern Mainline / WoW Forever (1.60.x) TooltipDataProcessor API
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if not data then
                return
            end
            local itemID = data.id
            local itemLink
            if data.guid and C_Item and C_Item.GetItemLinkByGUID then
                itemLink = C_Item.GetItemLinkByGUID(data.guid)
            end
            if not itemID and tooltip and tooltip.GetItem then
                local _, link = tooltip:GetItem()
                itemLink = itemLink or link
                itemID = ns.ExtractItemID(link)
            end
            AppendTooltipInfo(tooltip, itemID, itemLink)
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        -- Fallback for legacy tooltip script
        GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
            if tooltip.GetItem then
                local _, link = tooltip:GetItem()
                if link then
                    AppendTooltipInfo(tooltip, ns.ExtractItemID(link), link)
                end
            end
        end)
    end
end
