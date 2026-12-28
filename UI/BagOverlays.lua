local _, ns = ...

local Overlays = {}
ns.BagOverlays = Overlays

Overlays._hookedButtons = setmetatable({}, { __mode = "k" })
Overlays._managedButtons = setmetatable({}, { __mode = "v" })    -- All discovered buttons (for HideAllBlockers)
Overlays._thirdPartyButtons = setmetatable({}, { __mode = "v" }) -- Third-party bag/bank buttons only (avoids double-updating Blizzard buttons)
Overlays._lastClickStamp = { bag = nil, slot = nil, at = 0 }
Overlays._hooksInstalled = false
Overlays._refreshScheduled = false
Overlays._dirty = false
Overlays._dataChanged = false
Overlays._refreshGen = 0
Overlays._baganatorRegistered = false

local function Now()
    return (GetTime and GetTime()) or (os.clock and os.clock()) or 0
end

local function MatchesKeybind(keybindList, activeKey, mouseButton)
    if not activeKey or activeKey == "DISABLED" or not keybindList then
        return false
    end
    for _, def in ipairs(keybindList) do
        if def.key == activeKey then
            if not def.button then
                return false
            end
            if mouseButton and mouseButton ~= def.button then
                return false
            end
            local alt = IsAltKeyDown and IsAltKeyDown() or false
            local ctrl = IsControlKeyDown and IsControlKeyDown() or false
            local shift = IsShiftKeyDown and IsShiftKeyDown() or false
            return (alt == def.alt) and (ctrl == def.ctrl) and (shift == def.shift)
        end
    end
    return false
end

local function GetBagAndSlotFromButton(btn)
    if not btn then
        return nil, nil
    end
    local bag, slot
    if btn.GetBagID then
        bag = btn:GetBagID()
    elseif btn.bagID ~= nil then
        bag = btn.bagID
    elseif type(btn.bag) == "number" then
        bag = btn.bag
    elseif btn.isBag == nil and btn.GetParent then
        local parent = btn:GetParent()
        if parent then
            if parent == BankSlotsFrame or parent == BankFrame then
                bag = ns.Api.GetBankContainerID()
            elseif parent.GetBagID then
                bag = parent:GetBagID()
            elseif parent.bagID ~= nil then
                bag = parent.bagID
            elseif parent.GetID then
                bag = parent:GetID()
            end
        end
    end

    if btn.GetSlotIndex then
        slot = btn:GetSlotIndex()
    elseif btn.slotID ~= nil then
        slot = btn.slotID
    elseif type(btn.slot) == "number" then
        slot = btn.slot
    elseif btn.GetID then
        slot = btn:GetID()
    end

    if type(bag) == "number" and type(slot) == "number" and slot > 0 then
        return bag, slot
    end
    return nil, nil
end

function Overlays.IsAnyContainerVisible()
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags.IsShown and ContainerFrameCombinedBags:IsShown() then
        return true
    end
    local numFrames = NUM_CONTAINER_FRAMES or 13
    for i = 1, numFrames do
        local frame = _G["ContainerFrame" .. i]
        if frame and (not frame.IsShown or frame:IsShown()) then
            return true
        end
    end
    if ns.Api.IsBankOpen() then
        return true
    end
    if _G.ElvUI_ContainerFrame and _G.ElvUI_ContainerFrame.IsShown and _G.ElvUI_ContainerFrame:IsShown() then
        return true
    end
    for _, btn in pairs(Overlays._thirdPartyButtons) do
        if btn and btn.IsShown and btn:IsShown() then
            return true
        end
    end
    return false
end

function Overlays.TryHandleModifiedClick(bag, slot, mouseButton)
    if not ns.db or bag == nil or slot == nil then
        return false
    end

    -- Deduplicate in case multiple Blizzard hooks fire for the exact same click
    local now = Now()
    local last = Overlays._lastClickStamp
    if last.bag == bag and last.slot == slot and (now - last.at) < 0.06 then
        return true
    end

    local isPinClick = MatchesKeybind(ns.Constants.PIN_KEYBINDS, ns.db.settings.pinKeybind, mouseButton)
    local isLockClick = MatchesKeybind(ns.Constants.LOCK_KEYBINDS, ns.db.settings.lockKeybind, mouseButton)
    local isAutoSellClick = MatchesKeybind(ns.Constants.AUTOSELL_KEYBINDS, ns.db.settings.autoSellKeybind, mouseButton)

    if not isPinClick and not isLockClick and not isAutoSellClick then
        return false
    end

    -- Position Pin toggle (works on occupied bag/bank slots AND empty Ghost Pin slots!)
    if isPinClick and ns.PositionLock then
        local existingPinItemID = ns.PositionLock.GetPinAtSlot(bag, slot)
        local slotItemID = ns.Api.GetContainerItemID(bag, slot)
        if not existingPinItemID and not slotItemID then
            return false
        end
        if StackSplitFrame and StackSplitFrame.IsShown and StackSplitFrame:IsShown() then
            StackSplitFrame:Hide()
        end
        last.bag = bag
        last.slot = slot
        last.at = now

        local nowPinned, affectedID, pinData = ns.PositionLock.TogglePinAtSlot(bag, slot, false)
        if nowPinned ~= nil then
            ns.PlayLockSound(nowPinned)
            local meta = ns.Api.GetItemNameAndLink(affectedID)
            if nowPinned then
                ns.Print(ns.L.PIN_SET_CHAT, meta.link, ns.PositionLock.FormatPinLong(pinData))
            else
                ns.Print(ns.L.PIN_CLEARED_CHAT, meta.link)
            end
            Overlays.ScheduleRefresh()
            if ns.BankButton and ns.Api.IsBankOpen() then
                ns.BankButton.ScheduleUpdate(0.05)
            end
            return true
        end
        return false
    end

    local itemID = ns.Api.GetContainerItemID(bag, slot)
    if not itemID then
        return false
    end
    local link = ns.Api.GetContainerItemLink(bag, slot)
    local meta = ns.Api.GetItemNameAndLink(itemID, link)

    last.bag = bag
    last.slot = slot
    last.at = now

    if isLockClick then
        local nowLocked, catKey, removedAutoSell, usedScope = ns.Database.ToggleLockItem(itemID, nil, meta.link)
        ns.PlayLockSound(nowLocked)
        if nowLocked then
            local catName = ns.Database.GetCategoryDisplayName(catKey)
            local scopeName = ns.Database.GetScopeDisplayName(usedScope)
            if removedAutoSell then
                ns.Print(ns.L.ITEM_AUTOSELL_REMOVED_FOR_LOCK, meta.link)
            end
            ns.Print(ns.L.ITEM_LOCKED_SCOPE, meta.link, catName, scopeName)
        else
            ns.Print(ns.L.ITEM_UNLOCKED, meta.link)
            if ns.db.settings.protectEquipmentSets and ns.EquipmentSets then
                local inSet, setNames = ns.EquipmentSets.IsBagSlotInSet(bag, slot, itemID)
                if inSet and setNames then
                    ns.Print(ns.L.ITEM_LOCKED_BY_SET_NOTICE, meta.link, table.concat(setNames, ", "))
                end
            end
        end
        Overlays.ScheduleRefresh()
        if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() and GameTooltip.SetBagItem then
            pcall(GameTooltip.SetBagItem, GameTooltip, bag, slot)
        end
        return true
    end

    if isAutoSellClick then
        if StackSplitFrame and StackSplitFrame.IsShown and StackSplitFrame:IsShown() then
            StackSplitFrame:Hide()
        end
        local added, errCode, extra, usedScope = ns.Database.ToggleAutoSellItem(itemID, meta.link)
        if added == nil and errCode == "IN_SET" then
            ns.PlayBlockedSound()
            ns.Warn(ns.L.ITEM_IN_SET_CANNOT_AUTOSELL, meta.link, tostring(extra))
            return true
        end
        ns.PlayLockSound(added == true)
        if added then
            local scopeName = ns.Database.GetScopeDisplayName(usedScope)
            if extra then
                ns.Print(ns.L.ITEM_LOCKED_REMOVED_FOR_AUTOSELL, meta.link)
            else
                ns.Print(ns.L.ITEM_AUTOSELL_ADDED_SCOPE, meta.link, scopeName)
            end
        else
            ns.Print(ns.L.ITEM_AUTOSELL_REMOVED, meta.link)
        end
        Overlays.ScheduleRefresh()
        if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() and GameTooltip.SetBagItem then
            pcall(GameTooltip.SetBagItem, GameTooltip, bag, slot)
        end
        return true
    end

    return false
end

local function EnsureOverlayFrames(btn, isThirdParty)
    if btn._lockInvBadge then
        return btn._lockInvBadge, btn._lockInvBlocker
    end

    -- 1. Visual badge frame (never intercepts clicks, safe in combat)
    local badge = CreateFrame("Frame", nil, btn)
    badge:SetAllPoints(btn)
    badge:SetFrameLevel((btn:GetFrameLevel() or 1) + 4)

    -- TOPLEFT: Lock / Equipment Set / Auto-Sell icon
    local icon = badge:CreateTexture(nil, "OVERLAY")
    icon:SetSize(14, 14)
    icon:SetPoint("TOPLEFT", badge, "TOPLEFT", 1, -1)
    badge.icon = icon

    -- BOTTOMLEFT: Position Lock Pin badge
    local pinIcon = badge:CreateTexture(nil, "OVERLAY")
    pinIcon:SetSize(14, 14)
    pinIcon:SetPoint("BOTTOMLEFT", badge, "BOTTOMLEFT", 1, 1)
    pinIcon:SetTexture(ns.Constants.ICONS.PIN)
    pinIcon:SetVertexColor(0.35, 0.90, 1.0, 0.95)
    pinIcon:Hide()
    badge.pinIcon = pinIcon

    -- BOTTOMRIGHT: Bank Transfer rule badge
    local bankIcon = badge:CreateTexture(nil, "OVERLAY")
    bankIcon:SetSize(11, 11)
    bankIcon:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", -1, 1)
    bankIcon:SetTexture(ns.Constants.ICONS.BANK)
    bankIcon:SetVertexColor(0.45, 0.80, 1.0, 0.95)
    bankIcon:Hide()
    badge.bankIcon = bankIcon

    -- Translucent ghost item texture for empty reserved pinned slots
    local ghost = badge:CreateTexture(nil, "ARTWORK")
    ghost:SetAllPoints(badge)
    ghost:SetAlpha(0.32)
    ghost:Hide()
    badge.ghost = ghost

    local border = badge:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints(badge)
    border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    border:SetBlendMode("ADD")
    border:Hide()
    badge.border = border

    badge:Hide()
    btn._lockInvBadge = badge

    -- 2. Click-blocker overlay button (ONLY shown outside combat when Merchant is open
    --    or a destructive spell is targeting a protected slot)
    local blocker = CreateFrame("Button", nil, btn)
    blocker:SetAllPoints(btn)
    blocker:SetFrameLevel((btn:GetFrameLevel() or 1) + 12)
    blocker:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local dim = blocker:CreateTexture(nil, "ARTWORK")
    dim:SetAllPoints(blocker)
    dim:SetColorTexture(0.05, 0.05, 0.08, 0.48)
    blocker.dim = dim

    local lockTex = blocker:CreateTexture(nil, "OVERLAY")
    -- Same spot as the badge icon it replaces; the center would cover cooldown and count text
    lockTex:SetSize(14, 14)
    lockTex:SetPoint("TOPLEFT", blocker, "TOPLEFT", 1, -1)
    lockTex:SetTexture(ns.Constants.ICONS.LOCK)
    blocker.lockTex = lockTex

    -- The badge is hidden while the blocker is up, so a pinned item shows its pin here too
    local pinTex = blocker:CreateTexture(nil, "OVERLAY")
    pinTex:SetSize(14, 14)
    pinTex:SetPoint("BOTTOMLEFT", blocker, "BOTTOMLEFT", 1, 1)
    pinTex:SetTexture(ns.Constants.ICONS.PIN)
    pinTex:SetVertexColor(0.35, 0.90, 1.0, 0.95)
    pinTex:Hide()
    blocker.pinTex = pinTex

    blocker:SetScript("OnEnter", function(self)
        local bag, slot = GetBagAndSlotFromButton(self:GetParent())
        if bag ~= nil and slot ~= nil and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetBagItem(bag, slot)
            GameTooltip:Show()
        end
    end)

    blocker:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    blocker:SetScript("OnClick", function(self, mouseButton)
        local bag, slot = GetBagAndSlotFromButton(self:GetParent())
        if bag == nil or slot == nil then
            return
        end
        if Overlays.TryHandleModifiedClick(bag, slot, mouseButton) then
            return
        end
        local mode, spellName = ns.Guards.GetActiveBlockMode()
        ns.Guards.HandleBlockedSlotClick(bag, slot, mode or "SELL", spellName)
    end)

    blocker:Hide()
    btn._lockInvBlocker = blocker

    if not Overlays._hookedButtons[btn] then
        Overlays._hookedButtons[btn] = true
        table.insert(Overlays._managedButtons, btn)
        if isThirdParty then
            table.insert(Overlays._thirdPartyButtons, btn)
        end
    end

    return badge, blocker
end

function Overlays.UpdateButton(btn, planCache, isThirdParty, refreshGen)
    if not btn or not ns.db then
        return
    end
    if refreshGen and btn._liLastGen == refreshGen then
        return
    end
    if refreshGen then
        btn._liLastGen = refreshGen
    end

    local bag, slot = GetBagAndSlotFromButton(btn)
    local badge, blocker = EnsureOverlayFrames(btn, isThirdParty)
    local inCombat = ns.Api.IsInCombat()
    local settings = ns.db.settings

    if bag == nil or slot == nil then
        if btn._liVisSig ~= 0 then
            btn._liVisSig = 0
            badge:Hide()
            if not inCombat then
                blocker:Hide()
            end
        end
        return
    end

    local info = ns.Api.GetContainerItemInfo(bag, slot)
    local pinItemID = ns.PositionLock and ns.PositionLock.GetPinAtSlot(bag, slot) or nil

    -- Empty slot: check for Ghost Pin reservation
    if not info or not info.itemID then
        local showGhost = (pinItemID ~= nil) and (settings.showPinIcons ~= false)
        local sig = showGhost and (-pinItemID) or 0
        if btn._liVisSig ~= sig or (not inCombat and blocker:IsShown()) then
            btn._liVisSig = sig
            if showGhost then
                local meta = ns.Api.GetItemNameAndLink(pinItemID)
                badge.icon:Hide()
                badge.bankIcon:Hide()
                badge.ghost:SetTexture(meta.icon)
                badge.ghost:Show()
                badge.pinIcon:Show()
                badge.border:SetVertexColor(0.35, 0.85, 1.0, 0.55)
                badge.border:Show()
                badge:Show()
            else
                badge.ghost:Hide()
                badge.pinIcon:Hide()
                badge.bankIcon:Hide()
                badge.border:Hide()
                badge:Hide()
            end
            if not inCombat then
                blocker:Hide()
            end
        end
        return
    end

    local isBankSlot = ns.Api.IsBankBagID(bag)
    local isProt, reasonCode = ns.Protection.Evaluate(bag, slot, info.itemID, info.hyperlink, planCache)
    local isAutoSell = (not isProt) and ns.Database.IsInAutoSellList(info.itemID)
    local isPinnedHere = (pinItemID == info.itemID)
    local hasBankRule = (settings.showBankIcons ~= false) and (ns.Database.GetEffectiveBankRule(info.itemID) ~= nil)

    local mode = (not inCombat and not isBankSlot) and ns.Guards.GetActiveBlockMode() or nil
    local isBypassed = isProt and ns.Guards.IsReasonBypassed and ns.Guards.IsReasonBypassed(reasonCode)
    local activeBlock = (isProt and mode and not isBypassed) and mode or nil

    -- Compute compact integer/string state signature to skip redundant WoW C-API texture updates
    local topState = 0
    if settings.showBagIcons then
        if isProt then
            topState = (reasonCode == "EQUIPMENT_SET") and 2 or 1
        elseif isAutoSell then
            topState = 3
        end
    end
    local pinState = (isPinnedHere and settings.showPinIcons ~= false) and 1 or 0
    local bankState = hasBankRule and 1 or 0
    local blockState = activeBlock == "DISENCHANT" and 2 or (activeBlock == "SELL" and 1 or 0)
    local sig = info.itemID * 1000 + topState * 100 + pinState * 10 + bankState * 2 + blockState

    if btn._liVisSig == sig then
        return
    end
    btn._liVisSig = sig

    badge.ghost:Hide()

    local anyBadge = false
    if topState == 2 then
        badge.icon:SetTexture(ns.Constants.ICONS.SET)
        badge.icon:SetVertexColor(0.4, 0.85, 1.0, 1.0)
        badge.icon:Show()
        badge.border:SetVertexColor(0.3, 0.75, 1.0, 0.75)
        badge.border:Show()
        anyBadge = true
    elseif topState == 1 then
        badge.icon:SetTexture(ns.Constants.ICONS.LOCK)
        badge.icon:SetVertexColor(1.0, 0.84, 0.25, 1.0)
        badge.icon:Show()
        badge.border:SetVertexColor(1.0, 0.8, 0.2, 0.7)
        badge.border:Show()
        anyBadge = true
    elseif topState == 3 then
        badge.icon:SetTexture(ns.Constants.ICONS.AUTOSELL)
        badge.icon:SetVertexColor(1.0, 0.85, 0.2, 1.0)
        badge.icon:Show()
        badge.border:SetVertexColor(1.0, 0.35, 0.25, 0.65)
        badge.border:Show()
        anyBadge = true
    else
        badge.icon:Hide()
        badge.border:Hide()
    end

    if pinState == 1 then
        badge.pinIcon:Show()
        if not anyBadge then
            badge.border:SetVertexColor(0.35, 0.85, 1.0, 0.6)
            badge.border:Show()
        end
        anyBadge = true
    else
        badge.pinIcon:Hide()
    end

    if bankState == 1 then
        badge.bankIcon:Show()
        anyBadge = true
    else
        badge.bankIcon:Hide()
    end

    if anyBadge then
        badge:Show()
    else
        badge:Hide()
    end

    -- Click-blocker overlay (never modified during combat lockdown; player bags only)
    if not inCombat then
        if blockState > 0 then
            if blockState == 2 then
                blocker.dim:SetColorTexture(0.28, 0.05, 0.35, 0.55)
                blocker.lockTex:SetVertexColor(1.0, 0.35, 0.35, 1.0)
                if blocker.SetPassThroughButtons then
                    blocker:SetPassThroughButtons()
                end
                blocker:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            else
                blocker.dim:SetColorTexture(0.06, 0.06, 0.09, 0.50)
                blocker.lockTex:SetVertexColor(1.0, 0.84, 0.25, 1.0)
                if blocker.SetPassThroughButtons then
                    blocker:SetPassThroughButtons("LeftButton")
                    blocker:RegisterForClicks("RightButtonUp")
                else
                    blocker:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                end
            end
            blocker.pinTex:SetShown(pinState == 1)
            badge:Hide()
            blocker:Show()
        else
            blocker:Hide()
        end
    end
end

function Overlays.HideAllBlockers()
    if ns.Api.IsInCombat() then
        return
    end
    for _, btn in pairs(Overlays._managedButtons) do
        if btn and btn._lockInvBlocker then
            btn._lockInvBlocker:Hide()
            btn._liVisSig = nil
        end
    end
end

-- Bulk moves pause the refresh. A sort does not pause it while overlays block clicks (vendor open or
-- destructive spell): the blockers have to follow the protected items to their new slots.
local function IsRefreshPaused()
    return (ns.AutoSell and ns.AutoSell.isSelling)
        or (ns.BankMove and ns.BankMove.isMoving)
        or (ns.PositionLock and ns.PositionLock.isFixing)
        or (ns.BagSort and ns.BagSort.isSorting and ns.Guards.GetActiveBlockMode() == nil)
end

function Overlays.RefreshContainerFrame(frame, planCache, refreshGen)
    if not frame or not ns.db then
        return
    end
    if IsRefreshPaused() then
        return
    end
    planCache = planCache or {}
    if frame.EnumerateValidItems then
        for _, itemButton in frame:EnumerateValidItems() do
            Overlays.UpdateButton(itemButton, planCache, false, refreshGen)
        end
    elseif frame.size and frame.GetName then
        local baseName = frame:GetName()
        if baseName then
            for j = 1, frame.size do
                local btn = _G[baseName .. "Item" .. j]
                if btn then
                    Overlays.UpdateButton(btn, planCache, false, refreshGen)
                end
            end
        end
    end
end

local function RefreshBankMainSlots(planCache, refreshGen)
    if not ns.Api.IsBankOpen() then
        return
    end
    local numSlots = ns.Api.GetContainerNumSlots(ns.Api.GetBankContainerID())
    if numSlots <= 0 then
        numSlots = NUM_BANKGENERIC_SLOTS or 28
    end
    for i = 1, numSlots do
        local btn = _G["BankFrameItem" .. i]
        if btn then
            Overlays.UpdateButton(btn, planCache, false, refreshGen)
        end
    end
end

local function RequestBaganatorRefresh()
    if ns.BagSort and ns.BagSort.isSorting then
        return -- redrawn once when the sort ends
    end
    if _G.Baganator and _G.Baganator.API and _G.Baganator.API.RequestItemButtonsRefresh then
        pcall(_G.Baganator.API.RequestItemButtonsRefresh)
    end
end

local function RefreshThirdPartyBagAddons(planCache, refreshGen)
    -- 1. ElvUI Container & Bank Slots
    if _G.ElvUI_ContainerFrame and type(_G.ElvUI_ContainerFrame.Bags) == "table" then
        for _, bagTable in pairs(_G.ElvUI_ContainerFrame.Bags) do
            if type(bagTable) == "table" then
                for _, slotBtn in pairs(bagTable) do
                    if type(slotBtn) == "table" and slotBtn.GetObjectType then
                        Overlays.UpdateButton(slotBtn, planCache, true, refreshGen)
                    end
                end
            end
        end
    end
    if _G.ElvUI_BankContainerFrame and _G.ElvUI_BankContainerFrame.IsShown and _G.ElvUI_BankContainerFrame:IsShown()
        and type(_G.ElvUI_BankContainerFrame.Bags) == "table" then
        for _, bagTable in pairs(_G.ElvUI_BankContainerFrame.Bags) do
            if type(bagTable) == "table" then
                for _, slotBtn in pairs(bagTable) do
                    if type(slotBtn) == "table" and slotBtn.GetObjectType then
                        Overlays.UpdateButton(slotBtn, planCache, true, refreshGen)
                    end
                end
            end
        end
    end

    -- 2. Baganator native corner widget refresh
    RequestBaganatorRefresh()

    -- 3. Already-discovered Bagnon / BetterBags third-party buttons (never Blizzard buttons)
    for _, btn in pairs(Overlays._thirdPartyButtons) do
        if btn and btn.IsShown and btn:IsShown() then
            Overlays.UpdateButton(btn, planCache, true, refreshGen)
        end
    end
end

function Overlays.RefreshAll(force)
    if not ns.db then
        return
    end
    if IsRefreshPaused() then
        return
    end

    local dataChanged = Overlays._dataChanged
    Overlays._dataChanged = false

    -- Performance guard: skip full UI pass when all bags & bank are closed
    if not force and not Overlays.IsAnyContainerVisible() then
        Overlays._dirty = true
        -- Baganator's window is not detected above. Only ask when its icons may have changed, because
        -- each request redraws all its items and this function also runs on every spell cast
        if dataChanged then
            RequestBaganatorRefresh()
        end
        return
    end

    Overlays._dirty = false
    Overlays._refreshGen = Overlays._refreshGen + 1
    local gen = Overlays._refreshGen
    local planCache = {}

    -- 1. Combined Bags (Mainline / WoW Forever default)
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags.EnumerateValidItems
        and (not ContainerFrameCombinedBags.IsShown or ContainerFrameCombinedBags:IsShown()) then
        for _, itemButton in ContainerFrameCombinedBags:EnumerateValidItems() do
            Overlays.UpdateButton(itemButton, planCache, false, gen)
        end
    end

    -- 2. Individual Blizzard Bag & Bank Bag Frames (ContainerFrame1 .. NUM_CONTAINER_FRAMES)
    local numFrames = NUM_CONTAINER_FRAMES or 13
    for i = 1, numFrames do
        local frame = _G["ContainerFrame" .. i]
        if frame and (not frame.IsShown or frame:IsShown()) then
            Overlays.RefreshContainerFrame(frame, planCache, gen)
        end
    end

    -- 3. Blizzard Main Bank slots (BankFrameItem1..28)
    RefreshBankMainSlots(planCache, gen)

    -- 4. Third-party bag addons (ElvUI, Baganator, Bagnon, BetterBags)
    RefreshThirdPartyBagAddons(planCache, gen)
end

function Overlays.FlushIfDirty()
    if Overlays._dirty then
        Overlays.RefreshAll()
    end
end

-- Coalesced 1-frame debounced refresh to prevent refresh storms on BAG_UPDATE_DELAYED / UpdateItems
-- dataChanged: pins, locks, sets or settings may have changed, not only the vendor or spell state
function Overlays.ScheduleRefresh(dataChanged)
    if dataChanged then
        Overlays._dataChanged = true
    end
    if Overlays._refreshScheduled then
        return
    end
    Overlays._refreshScheduled = true
    ns.Api.After(0, function()
        Overlays._refreshScheduled = false
        Overlays.RefreshAll()
    end)
end

local function RegisterThirdPartyBagHooks()
    -- Baganator native Corner Widget API
    if not Overlays._baganatorRegistered and _G.Baganator and _G.Baganator.API and _G.Baganator.API.RegisterCornerWidget then
        Overlays._baganatorRegistered = true
        pcall(function()
            _G.Baganator.API.RegisterCornerWidget(
                "Lock Inventory",
                "lockinventory_status",
                function(widget, details)
                    if not ns.db or not ns.db.settings.showBagIcons or not details or not details.itemID then
                        widget:Hide()
                        return false
                    end
                    local bag = details.bagID
                    local slot = details.slotID
                    local isProt, reasonCode = ns.Protection.Evaluate(bag, slot, details.itemID, details.itemLink)
                    if isProt then
                        if reasonCode == "EQUIPMENT_SET" then
                            widget:SetTexture(ns.Constants.ICONS.SET)
                            widget:SetVertexColor(0.4, 0.85, 1.0, 1.0)
                        else
                            widget:SetTexture(ns.Constants.ICONS.LOCK)
                            widget:SetVertexColor(1.0, 0.84, 0.25, 1.0)
                        end
                        widget:Show()
                        return true
                    elseif ns.Database.IsInAutoSellList(details.itemID) then
                        widget:SetTexture(ns.Constants.ICONS.AUTOSELL)
                        widget:SetVertexColor(1.0, 0.85, 0.2, 1.0)
                        widget:Show()
                        return true
                    end
                    widget:Hide()
                    return false
                end,
                function(itemButton)
                    local tex = itemButton:CreateTexture(nil, "OVERLAY")
                    tex:SetSize(14, 14)
                    return tex
                end,
                { corner = "top_left", priority = 2 }
            )
        end)
        -- Baganator shows one widget per corner, so the pin has its own
        pcall(function()
            _G.Baganator.API.RegisterCornerWidget(
                ns.L.BAGANATOR_PIN_LABEL,
                "lockinventory_pin",
                function(widget, details)
                    -- itemLocation is only set for items the player has now, not for cached characters
                    local loc = details and details.itemLocation
                    if ns.db and ns.db.settings.showPinIcons ~= false and loc and details.itemID
                        and ns.PositionLock.GetPinAtSlot(loc.bagID, loc.slotIndex) == details.itemID then
                        widget:Show()
                        return true
                    end
                    widget:Hide()
                    return false
                end,
                function(itemButton)
                    local tex = itemButton:CreateTexture(nil, "OVERLAY")
                    tex:SetSize(14, 14)
                    tex:SetTexture(ns.Constants.ICONS.PIN)
                    tex:SetVertexColor(0.35, 0.90, 1.0, 0.95)
                    return tex
                end,
                { corner = "bottom_left", priority = 1 }
            )
        end)
    end

    -- Bagnon / Combuctor ItemSlot update hook
    if hooksecurefunc and _G.Bagnon and _G.Bagnon.Item and _G.Bagnon.Item.Update then
        hooksecurefunc(_G.Bagnon.Item, "Update", function(self)
            if ns.BagSort and ns.BagSort.isSorting then
                return
            end
            Overlays.UpdateButton(self, nil, true)
        end)
    end

    -- BetterBags item button update hook (if global AceAddon registered)
    if hooksecurefunc and _G.LibStub then
        local ok, ace = pcall(_G.LibStub, "AceAddon-3.0", true)
        if ok and ace and ace.GetAddon then
            local bbOk, betterBags = pcall(ace.GetAddon, ace, "BetterBags", true)
            if bbOk and betterBags and betterBags.GetModule then
                local modOk, itemsMod = pcall(betterBags.GetModule, betterBags, "ItemFrame", true)
                if modOk and itemsMod and itemsMod.itemProto and itemsMod.itemProto.SetItem then
                    hooksecurefunc(itemsMod.itemProto, "SetItem", function(self)
                        if ns.BagSort and ns.BagSort.isSorting then
                            return
                        end
                        if self.button then
                            Overlays.UpdateButton(self.button, nil, true)
                        end
                    end)
                end
            end
        end
    end
end

Overlays.RegisterThirdPartyBagHooks = RegisterThirdPartyBagHooks

function Overlays.InstallHooks()
    if Overlays._hooksInstalled then
        return
    end
    Overlays._hooksInstalled = true

    RegisterThirdPartyBagHooks()

    if not hooksecurefunc then
        return
    end

    -- Modern Mainline / WoW Forever (1.60.x) ContainerFrameItemButtonMixin click hook
    if ContainerFrameItemButtonMixin and ContainerFrameItemButtonMixin.OnModifiedClick then
        hooksecurefunc(ContainerFrameItemButtonMixin, "OnModifiedClick", function(self, button)
            local bag, slot = GetBagAndSlotFromButton(self)
            if bag ~= nil and slot ~= nil then
                Overlays.TryHandleModifiedClick(bag, slot, button)
            end
        end)
    elseif ContainerFrameItemButton_OnModifiedClick then
        hooksecurefunc("ContainerFrameItemButton_OnModifiedClick", function(self, button)
            local bag, slot = GetBagAndSlotFromButton(self)
            if bag ~= nil and slot ~= nil then
                Overlays.TryHandleModifiedClick(bag, slot, button)
            end
        end)
    end

    -- Classic/Forever BankFrame main item click hook
    if BankFrameItemButtonGeneric_OnModifiedClick then
        hooksecurefunc("BankFrameItemButtonGeneric_OnModifiedClick", function(self, button)
            local bag, slot = GetBagAndSlotFromButton(self)
            if bag ~= nil and slot ~= nil then
                Overlays.TryHandleModifiedClick(bag, slot, button)
            end
        end)
    end

    -- Fallback for custom bag addons (Baganator, Bagnon, BetterBags, ElvUI) using HandleModifiedItemClick
    if HandleModifiedItemClick then
        hooksecurefunc("HandleModifiedItemClick", function()
            local focus = ns.Api.GetMouseFocus()
            if focus then
                local bag, slot = GetBagAndSlotFromButton(focus)
                if bag ~= nil and slot ~= nil then
                    local clickedBtn = (GetMouseButtonClicked and GetMouseButtonClicked()) or "LeftButton"
                    Overlays.TryHandleModifiedClick(bag, slot, clickedBtn)
                end
            end
        end)
    end

    -- Hook container updates (debounced via RefreshContainerFrame with shared planCache)
    if ContainerFrameMixin and ContainerFrameMixin.UpdateItems then
        hooksecurefunc(ContainerFrameMixin, "UpdateItems", function(frame)
            Overlays.RefreshContainerFrame(frame)
        end)
    elseif ContainerFrameCombinedBags and ContainerFrameCombinedBags.UpdateItems then
        hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", function(frame)
            Overlays.RefreshContainerFrame(frame)
        end)
    end
    if ContainerFrame_Update then
        hooksecurefunc("ContainerFrame_Update", function(frame)
            if frame then
                Overlays.RefreshContainerFrame(frame)
            else
                Overlays.ScheduleRefresh()
            end
        end)
    end
    if BankFrameItemButton_Update then
        hooksecurefunc("BankFrameItemButton_Update", function(button)
            if button and not button.isBag then
                Overlays.UpdateButton(button)
            end
        end)
    end
end
