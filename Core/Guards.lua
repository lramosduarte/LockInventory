local _, ns = ...

local Guards = {}
ns.Guards = Guards

Guards._lastPicked = nil         -- { bag, slot, itemID, link, at }
Guards._lastDestructiveCast = nil -- { name, at }
Guards._buybackSnapshotCount = 0
Guards._buybackSnapshotLastLink = nil
Guards._buybackInProgress = false
Guards._tempVendorBypass = false
Guards._hooksInstalled = false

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

function Guards.IsVendorBypassed()
    return Guards._tempVendorBypass == true
end

function Guards.SetVendorBypass(enabled)
    local nextVal = enabled and true or false
    if Guards._tempVendorBypass == nextVal then
        return nextVal
    end
    Guards._tempVendorBypass = nextVal
    ns.FireCallback("BLOCK_MODE_CHANGED")
    return nextVal
end

function Guards.ToggleVendorBypass()
    local bypassed = Guards.SetVendorBypass(not Guards._tempVendorBypass)
    ns.PlayLockSound(not bypassed)
    if bypassed then
        ns.Print(ns.L.VENDOR_BYPASS_ENABLED)
    else
        ns.Print(ns.L.VENDOR_BYPASS_DISABLED)
    end
    return bypassed
end

-- Returns active overlay block mode:
--   "SELL", nil
--   "DISENCHANT", spellName
--   nil, nil
function Guards.GetActiveBlockMode()
    if not ns.db then
        return nil, nil
    end
    local settings = ns.db.settings

    if settings.blockDisenchant then
        local isDestructive, spellName = Guards.IsDestructiveSpellTargeting()
        if isDestructive then
            return "DISENCHANT", spellName
        end
    end

    if settings.blockVendorSell and ns.Api.IsMerchantOpen() and not Guards._tempVendorBypass then
        return "SELL", nil
    end

    return nil, nil
end

function Guards.OnPickupContainerItem(bag, slot)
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

function Guards.CheckAndBlockDelete(popupName)
    if not ns.db or not ns.db.settings.blockDelete then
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

    local isProt, _, reasonText = ns.Protection.Evaluate(bag, slot, itemID, link)
    if not isProt then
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

function Guards.OnMerchantShow()
    local count = ns.Api.GetNumBuybackItems()
    Guards._buybackSnapshotCount = count
    Guards._buybackSnapshotLastLink = count > 0 and ns.Api.GetBuybackItemLink(count) or nil
    Guards._buybackInProgress = false
    Guards._tempVendorBypass = false
end

function Guards.OnMerchantClosed()
    Guards._buybackSnapshotCount = 0
    Guards._buybackSnapshotLastLink = nil
    Guards._buybackInProgress = false
    if Guards._tempVendorBypass then
        Guards._tempVendorBypass = false
        ns.FireCallback("BLOCK_MODE_CHANGED")
    end
end

-- Emergency safety net: if a protected item is sold via macro or another addon,
-- immediately buy it back on MERCHANT_UPDATE.
function Guards.CheckEmergencyBuyback()
    if not ns.db or not ns.db.settings.autoBuyback then
        return false
    end
    if Guards._tempVendorBypass then
        return false
    end
    if Guards._buybackInProgress or not ns.Api.IsMerchantOpen() then
        return false
    end

    local count = ns.Api.GetNumBuybackItems()
    if count <= 0 then
        Guards._buybackSnapshotCount = 0
        Guards._buybackSnapshotLastLink = nil
        return false
    end

    local latestLink = ns.Api.GetBuybackItemLink(count)
    local isNewSale = (count > Guards._buybackSnapshotCount) or
                      (latestLink ~= nil and latestLink ~= Guards._buybackSnapshotLastLink)

    if not isNewSale then
        return false
    end

    -- Update snapshot before acting
    Guards._buybackSnapshotCount = count
    Guards._buybackSnapshotLastLink = latestLink

    local itemID = ns.ExtractItemID(latestLink)
    if not itemID then
        return false
    end

    local isProt, _, reasonText = ns.Protection.Evaluate(nil, nil, itemID, latestLink)
    if not isProt then
        return false
    end

    Guards._buybackInProgress = true
    ns.Api.BuybackItem(count)
    ns.PlayBlockedSound()
    ns.Warn(ns.L.AUTO_BUYBACK_TRIGGERED, latestLink, reasonText or ns.L.TOOLTIP_PROTECTED)

    -- Refresh snapshot after buyback resolves
    ns.Api.After(0.15, function()
        Guards._buybackInProgress = false
        if ns.Api.IsMerchantOpen() then
            local newCount = ns.Api.GetNumBuybackItems()
            Guards._buybackSnapshotCount = newCount
            Guards._buybackSnapshotLastLink = newCount > 0 and ns.Api.GetBuybackItemLink(newCount) or nil
        end
    end)
    return true
end

function Guards.HandleBlockedSlotClick(bag, slot, mode, spellName)
    local itemID = ns.Api.GetContainerItemID(bag, slot)
    local link = ns.Api.GetContainerItemLink(bag, slot)
    local isProt, _, reasonText = ns.Protection.Evaluate(bag, slot, itemID, link)
    if not isProt then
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
        -- Track last picked up bag slot for accurate Delete protection
        if C_Container and C_Container.PickupContainerItem then
            hooksecurefunc(C_Container, "PickupContainerItem", function(bag, slot)
                Guards.OnPickupContainerItem(bag, slot)
            end)
        elseif PickupContainerItem then
            hooksecurefunc("PickupContainerItem", function(bag, slot)
                Guards.OnPickupContainerItem(bag, slot)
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
