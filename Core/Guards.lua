local _, ns = ...

local Guards = {}
ns.Guards = Guards

Guards._lastPicked = nil         -- { bag, slot, itemID, link, at }
Guards._lastDestructiveCast = nil -- { name, at }
Guards._lastSoldAttempts = {}    -- Ring/queue of recent UseContainerItem / cursor sell attempts during vendor visit
Guards._buybackSnapshotCount = 0
Guards._buybackSnapshotLastLink = nil
Guards._buybackSnapshotSig = nil
Guards._buybackInProgress = false
Guards._buybackPendingItemID = nil
Guards._bypassMode = "NONE" -- "NONE" | "ALL" | "QUEST" | "PROTECTED"
Guards._merchantOpen = false
Guards._hooksInstalled = false

local MAX_BUYBACK_SLOTS = 12

local function Now()
    return (GetTime and GetTime()) or (os.clock and os.clock()) or 0
end

local function IsDestructiveSpellName(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    local lower = name:lower()
    if ns.Constants.DESTRUCTIVE_SPELL_NAMES_FALLBACK[lower] then
        return true
    end
    for _, spellID in ipairs(ns.Constants.DESTRUCTIVE_SPELL_IDS) do
        local localized = ns.Api.GetSpellName(spellID)
        if localized and localized:lower() == lower then
            return true
        end
    end
    return false
end

local function IsDestructiveSpellID(spellID)
    if type(spellID) ~= "number" then
        return false
    end
    for _, id in ipairs(ns.Constants.DESTRUCTIVE_SPELL_IDS) do
        if id == spellID then
            return true
        end
    end
    return false
end

-- Returns (isActive: boolean, spellName: string|nil)
function Guards.IsDestructiveSpellTargeting()
    if not ns.Api.IsSpellTargeting() then
        return false, nil
    end

    -- Primary: Blizzard's IsCurrentSpell check for Disenchant / Milling / Prospecting
    for _, spellID in ipairs(ns.Constants.DESTRUCTIVE_SPELL_IDS) do
        if ns.Api.IsCurrentSpell(spellID) then
            return true, ns.Api.GetSpellName(spellID) or "Disenchant"
        end
    end

    -- Secondary: recently invoked destructive spell via CastSpellByName / CastSpellByID
    if Guards._lastDestructiveCast and (Now() - Guards._lastDestructiveCast.at) <= 2.5 then
        return true, Guards._lastDestructiveCast.name
    end

    return false, nil
end

local VALID_BYPASS_MODES = {
    NONE = true,
    ALL = true,
    QUEST = true,
    PROTECTED = true,
}

local function NormalizeBypassMode(mode)
    if mode == true then
        return "ALL"
    end
    if not mode or mode == false then
        return "NONE"
    end
    if type(mode) == "string" then
        local upper = mode:upper()
        if VALID_BYPASS_MODES[upper] then
            return upper
        end
    end
    return "NONE"
end

function Guards.GetBypassMode()
    return Guards._bypassMode or "NONE"
end

function Guards.IsProtectionBypassed()
    return (Guards._bypassMode or "NONE") ~= "NONE"
end

function Guards.IsReasonBypassed(reasonCode)
    local mode = Guards._bypassMode or "NONE"
    if mode == "NONE" then
        return false
    end
    if mode == "ALL" then
        return true
    end
    if mode == "QUEST" then
        return reasonCode == "QUEST_ITEM"
    end
    if mode == "PROTECTED" then
        return reasonCode ~= nil and reasonCode ~= "QUEST_ITEM"
    end
    return false
end

function Guards.SetBypassMode(mode)
    local nextMode = NormalizeBypassMode(mode)
    if (Guards._bypassMode or "NONE") == nextMode then
        return nextMode
    end
    Guards._bypassMode = nextMode
    ns.FireCallback("BLOCK_MODE_CHANGED")
    return nextMode
end

function Guards.SelectBypassMode(mode)
    local nextMode = Guards.SetBypassMode(mode)
    ns.PlayLockSound(nextMode == "NONE")
    if nextMode == "ALL" then
        ns.Print(ns.L.PROTECTION_BYPASS_ENABLED)
    elseif nextMode == "QUEST" then
        ns.Print(ns.L.PROTECTION_BYPASS_ENABLED_QUEST)
    elseif nextMode == "PROTECTED" then
        ns.Print(ns.L.PROTECTION_BYPASS_ENABLED_PROTECTED)
    else
        ns.Print(ns.L.PROTECTION_BYPASS_DISABLED)
    end
    return nextMode
end

function Guards.SetProtectionBypass(enabled)
    local nextMode = Guards.SetBypassMode(enabled and "ALL" or "NONE")
    return nextMode ~= "NONE"
end

function Guards.ToggleProtectionBypass()
    if Guards.IsProtectionBypassed() then
        Guards.SelectBypassMode("NONE")
        return false
    else
        Guards.SelectBypassMode("ALL")
        return true
    end
end

function Guards.OnBagsClosed()
    if Guards.IsProtectionBypassed() then
        Guards.SetBypassMode("NONE")
        ns.Print(ns.L.PROTECTION_BYPASS_DISABLED)
    end
end

-- Backwards-compatible aliases
Guards.IsVendorBypassed = Guards.IsProtectionBypassed
Guards.SetVendorBypass = Guards.SetProtectionBypass
Guards.ToggleVendorBypass = Guards.ToggleProtectionBypass

-- Returns active overlay block mode:
--   "SELL", nil
--   "DISENCHANT", spellName
--   nil, nil
function Guards.GetActiveBlockMode()
    if not ns.db then
        return nil, nil
    end
    if Guards._bypassMode == "ALL" then
        return nil, nil
    end
    local settings = ns.db.settings

    if settings.blockDisenchant then
        local isDestructive, spellName = Guards.IsDestructiveSpellTargeting()
        if isDestructive then
            return "DISENCHANT", spellName
        end
    end

    if settings.blockVendorSell and ns.Api.IsMerchantOpen() then
        return "SELL", nil
    end

    return nil, nil
end

function Guards.OnPickupContainerItem(bag, slot)
    if ns.PositionLock and ns.PositionLock.OnPickupContainerItem then
        if ns.PositionLock.OnPickupContainerItem(bag, slot) then
            return
        end
    end
    local itemID = ns.Api.GetContainerItemID(bag, slot)
    local link = ns.Api.GetContainerItemLink(bag, slot)
    if itemID then
        Guards._lastPicked = {
            bag = bag,
            slot = slot,
            itemID = itemID,
            link = link,
            at = Now(),
        }
    end
end

-- Bag slot of the item on the cursor, or nil when it was not picked up from the last recorded slot
-- (equipped item, split stack). The game keeps the source slot locked while the item is held.
function Guards.GetCursorItemSlot()
    local cursorType, itemID = ns.Api.GetCursorInfo()
    local picked = Guards._lastPicked
    if cursorType ~= "item" or not picked or picked.itemID ~= itemID then
        return nil, nil
    end
    local info = ns.Api.GetContainerItemInfo(picked.bag, picked.slot)
    if info and info.itemID == itemID and info.isLocked then
        return picked.bag, picked.slot
    end
    return nil, nil
end

function Guards.CheckAndBlockDelete(popupName)
    if not ns.db or not ns.db.settings.blockDelete then
        return false
    end
    if Guards._bypassMode == "ALL" then
        return false
    end

    local cursorType, cursorItemID, cursorLink = ns.Api.GetCursorInfo()
    local bag, slot, itemID, link

    if cursorType == "item" then
        itemID = cursorItemID or ns.ExtractItemID(cursorLink)
        link = cursorLink
        if Guards._lastPicked and Guards._lastPicked.itemID == itemID and (Now() - Guards._lastPicked.at) <= 15 then
            bag = Guards._lastPicked.bag
            slot = Guards._lastPicked.slot
            link = link or Guards._lastPicked.link
        end
    elseif Guards._lastPicked and (Now() - Guards._lastPicked.at) <= 5 then
        bag = Guards._lastPicked.bag
        slot = Guards._lastPicked.slot
        itemID = Guards._lastPicked.itemID
        link = Guards._lastPicked.link
    end

    if not itemID then
        return false
    end

    local isProt, reasonCode, reasonText = ns.Protection.Evaluate(bag, slot, itemID, link)
    if not isProt or Guards.IsReasonBypassed(reasonCode) then
        return false
    end

    -- Hide all delete popups and clear cursor safely
    if StaticPopup_Hide then
        if popupName then
            StaticPopup_Hide(popupName)
        end
        for name in pairs(ns.Constants.DELETE_POPUPS) do
            StaticPopup_Hide(name)
        end
    end
    ns.Api.ClearCursor()
    ns.PlayBlockedSound()

    local info = ns.Api.GetItemNameAndLink(itemID, link)
    ns.Warn(ns.L.BLOCKED_DELETE, info.link, reasonText or ns.L.TOOLTIP_PROTECTED)
    return true
end

local function BuildBuybackSignature(count)
    if count <= 0 then
        return "0"
    end
    local parts = { tostring(count) }
    for i = 1, count do
        local link = ns.Api.GetBuybackItemLink(i) or ""
        local _, _, price, qty = ns.Api.GetBuybackItemInfo(i)
        table.insert(parts, link .. ":" .. tostring(qty or "") .. ":" .. tostring(price or ""))
    end
    return table.concat(parts, "|")
end

local function PruneSoldAttempts(now)
    local kept = {}
    for i = 1, #Guards._lastSoldAttempts do
        local entry = Guards._lastSoldAttempts[i]
        if (now - entry.at) <= 5 then
            table.insert(kept, entry)
        end
    end
    Guards._lastSoldAttempts = kept
end

local function ConsumeSoldAttempt(itemID)
    local now = Now()
    PruneSoldAttempts(now)
    for i = #Guards._lastSoldAttempts, 1, -1 do
        local entry = Guards._lastSoldAttempts[i]
        if entry.itemID == itemID then
            table.remove(Guards._lastSoldAttempts, i)
            return entry
        end
    end
    return nil
end

local function HasProtectedSoldAttempt(itemID)
    local now = Now()
    PruneSoldAttempts(now)
    for i = #Guards._lastSoldAttempts, 1, -1 do
        local entry = Guards._lastSoldAttempts[i]
        if entry.itemID == itemID and entry.isProtected then
            return true
        end
    end
    return false
end

function Guards.RecordSellAttempt(bag, slot, itemID, link)
    if not ns.Api.IsMerchantOpen() or Guards._bypassMode == "ALL" then
        return
    end
    if ns.AutoSell and ns.AutoSell.isSelling then
        return
    end
    itemID = itemID or (bag ~= nil and slot ~= nil and ns.Api.GetContainerItemID(bag, slot)) or ns.ExtractItemID(link)
    if not itemID then
        return
    end
    link = link or (bag ~= nil and slot ~= nil and ns.Api.GetContainerItemLink(bag, slot))
    local isProt, reasonCode, reasonText = ns.Protection.Evaluate(bag, slot, itemID, link)
    if isProt and Guards.IsReasonBypassed(reasonCode) then
        isProt = false
    end
    local now = Now()
    PruneSoldAttempts(now)
    table.insert(Guards._lastSoldAttempts, {
        bag = bag,
        slot = slot,
        itemID = itemID,
        link = link,
        isProtected = isProt == true,
        reasonCode = reasonCode,
        reasonText = reasonText,
        at = now,
    })
    while #Guards._lastSoldAttempts > 16 do
        table.remove(Guards._lastSoldAttempts, 1)
    end
end

function Guards.SyncBuybackSnapshot()
    local count = ns.Api.GetNumBuybackItems()
    Guards._buybackSnapshotCount = count
    Guards._buybackSnapshotLastLink = count > 0 and ns.Api.GetBuybackItemLink(count) or nil
    Guards._buybackSnapshotSig = BuildBuybackSignature(count)
end

function Guards.OnMerchantShow()
    Guards._merchantOpen = true
    Guards.SyncBuybackSnapshot()
    Guards._buybackInProgress = false
    Guards._buybackPendingItemID = nil
    Guards._lastSoldAttempts = {}
end

function Guards.OnMerchantClosed()
    Guards._merchantOpen = false
    Guards._buybackSnapshotCount = 0
    Guards._buybackSnapshotLastLink = nil
    Guards._buybackSnapshotSig = nil
    Guards._buybackInProgress = false
    Guards._buybackPendingItemID = nil
    Guards._lastSoldAttempts = {}
    if Guards.IsProtectionBypassed() then
        local bagStillOpen = ns.BagLockButton and ns.BagLockButton.IsAnyBlizzardBagOpen and ns.BagLockButton.IsAnyBlizzardBagOpen()
        if not bagStillOpen then
            Guards.SetBypassMode("NONE")
        end
    end
end

-- Emergency safety net: if a protected item is sold via macro, drag-drop, or another addon,
-- immediately buy it back on MERCHANT_UPDATE.
function Guards.CheckEmergencyBuyback()
    if not ns.db or not ns.db.settings.autoBuyback then
        return false
    end
    if Guards._bypassMode == "ALL" then
        return false
    end
    if Guards._buybackInProgress or not ns.Api.IsMerchantOpen() then
        return false
    end
    if ns.AutoSell and ns.AutoSell.isSelling then
        Guards.SyncBuybackSnapshot()
        return false
    end

    local count = ns.Api.GetNumBuybackItems()
    if count <= 0 then
        Guards._buybackSnapshotCount = 0
        Guards._buybackSnapshotLastLink = nil
        Guards._buybackSnapshotSig = "0"
        return false
    end

    local latestLink = ns.Api.GetBuybackItemLink(count)
    local latestSig = BuildBuybackSignature(count)
    local itemID = ns.ExtractItemID(latestLink)

    local isNewSale = (count > Guards._buybackSnapshotCount) or
                      (latestLink ~= nil and latestLink ~= Guards._buybackSnapshotLastLink) or
                      (latestSig ~= Guards._buybackSnapshotSig) or
                      (count >= MAX_BUYBACK_SLOTS and itemID ~= nil and HasProtectedSoldAttempt(itemID))

    if not isNewSale then
        return false
    end

    -- Update snapshot before acting
    local prevCount = Guards._buybackSnapshotCount
    Guards._buybackSnapshotCount = count
    Guards._buybackSnapshotLastLink = latestLink
    Guards._buybackSnapshotSig = latestSig

    if not itemID then
        return false
    end

    -- Check if we recorded exact bag/slot protection state right before the sale
    local attempt = ConsumeSoldAttempt(itemID)
    local isProt, reasonCode, reasonText
    if attempt ~= nil then
        isProt = attempt.isProtected
        reasonCode = attempt.reasonCode
        reasonText = attempt.reasonText
    else
        isProt, reasonCode, reasonText = ns.Protection.EvaluateForBuyback(itemID, latestLink)
        -- Avoid false-positive buyback when selling an unprotected duplicate of an equipped Equipment Set piece
        if isProt and reasonCode == "EQUIPMENT_SET" and ns.EquipmentSets then
            ns.EquipmentSets.Refresh()
            if ns.EquipmentSets.IsDuplicateSafeForBuyback(itemID) then
                isProt = false
            end
        end
    end

    if not isProt or Guards.IsReasonBypassed(reasonCode) then
        return false
    end

    Guards._buybackInProgress = true
    Guards._buybackPendingItemID = itemID
    ns.Api.BuybackItem(count)
    ns.PlayBlockedSound()
    ns.Warn(ns.L.AUTO_BUYBACK_TRIGGERED, latestLink, reasonText or ns.L.TOOLTIP_PROTECTED)

    -- Refresh snapshot after buyback resolves and check if another protected item was sold right before it
    local expectedMinCount = math.max(0, prevCount)
    ns.Api.After(0.15, function()
        Guards._buybackInProgress = false
        Guards._buybackPendingItemID = nil
        if ns.Api.IsMerchantOpen() then
            local newCount = ns.Api.GetNumBuybackItems()
            if newCount > expectedMinCount then
                -- Keep snapshot at expectedMinCount so a second rapid sale in the same tick is also caught
                Guards._buybackSnapshotCount = expectedMinCount
                Guards._buybackSnapshotLastLink = expectedMinCount > 0 and ns.Api.GetBuybackItemLink(expectedMinCount) or nil
                Guards._buybackSnapshotSig = BuildBuybackSignature(expectedMinCount)
                Guards.CheckEmergencyBuyback()
            else
                Guards._buybackSnapshotCount = newCount
                Guards._buybackSnapshotLastLink = newCount > 0 and ns.Api.GetBuybackItemLink(newCount) or nil
                Guards._buybackSnapshotSig = BuildBuybackSignature(newCount)
            end
        end
    end)
    return true
end

function Guards.HandleBlockedSlotClick(bag, slot, mode, spellName)
    local itemID = ns.Api.GetContainerItemID(bag, slot)
    local link = ns.Api.GetContainerItemLink(bag, slot)
    local isProt, reasonCode, reasonText = ns.Protection.Evaluate(bag, slot, itemID, link)
    if not isProt or Guards.IsReasonBypassed(reasonCode) then
        return false
    end

    local info = ns.Api.GetItemNameAndLink(itemID, link)
    ns.PlayBlockedSound()

    if mode == "DISENCHANT" then
        ns.Api.StopSpellTargeting()
        ns.Warn(ns.L.BLOCKED_DISENCHANT, spellName or "Disenchant", info.link, reasonText or ns.L.TOOLTIP_PROTECTED)
    else
        ns.Warn(ns.L.BLOCKED_SELL, info.link, reasonText or ns.L.TOOLTIP_PROTECTED)
    end
    return true
end

function Guards.InstallHooks()
    if Guards._hooksInstalled then
        return
    end
    Guards._hooksInstalled = true

    if hooksecurefunc then
        -- Track last picked up bag slot for accurate Delete & Drag-Sell protection
        if C_Container and C_Container.PickupContainerItem then
            hooksecurefunc(C_Container, "PickupContainerItem", function(bag, slot)
                Guards.OnPickupContainerItem(bag, slot)
            end)
        elseif PickupContainerItem then
            hooksecurefunc("PickupContainerItem", function(bag, slot)
                Guards.OnPickupContainerItem(bag, slot)
            end)
        end

        -- Track UseContainerItem calls while vendor is open for accurate bag/slot Emergency Buyback
        if C_Container and C_Container.UseContainerItem then
            hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
                Guards.RecordSellAttempt(bag, slot)
            end)
        elseif UseContainerItem then
            hooksecurefunc("UseContainerItem", function(bag, slot)
                Guards.RecordSellAttempt(bag, slot)
            end)
        end

        -- Track cursor sales (e.g. dragging an item onto MerchantFrame)
        if SellCursorItem then
            hooksecurefunc("SellCursorItem", function()
                local cursorType, cursorItemID, cursorLink = ns.Api.GetCursorInfo()
                if cursorType == "item" and cursorItemID then
                    local bag, slot
                    if Guards._lastPicked and Guards._lastPicked.itemID == cursorItemID and (Now() - Guards._lastPicked.at) <= 15 then
                        bag = Guards._lastPicked.bag
                        slot = Guards._lastPicked.slot
                    end
                    Guards.RecordSellAttempt(bag, slot, cursorItemID, cursorLink)
                end
            end)
        end

        -- Intercept Delete confirmation popups
        if StaticPopup_Show then
            hooksecurefunc("StaticPopup_Show", function(which)
                if ns.Constants.DELETE_POPUPS[which] then
                    Guards.CheckAndBlockDelete(which)
                end
            end)
        end

        -- Track destructive spell casts for targeting detection fallback
        if CastSpellByName then
            hooksecurefunc("CastSpellByName", function(spellName)
                if IsDestructiveSpellName(spellName) then
                    Guards._lastDestructiveCast = { name = spellName, at = Now() }
                    ns.FireCallback("BLOCK_MODE_CHANGED")
                end
            end)
        end
        if CastSpellByID then
            hooksecurefunc("CastSpellByID", function(spellID)
                if IsDestructiveSpellID(spellID) then
                    Guards._lastDestructiveCast = {
                        name = ns.Api.GetSpellName(spellID) or "Disenchant",
                        at = Now(),
                    }
                    ns.FireCallback("BLOCK_MODE_CHANGED")
                end
            end)
        end
    end
end
