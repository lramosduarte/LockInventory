local _, ns = ...

local Overlays = {}
ns.BagOverlays = Overlays

Overlays._hookedButtons = setmetatable({}, { __mode = "k" })
Overlays._managedButtons = setmetatable({}, { __mode = "v" }) -- Weak-referenced list of discovered container buttons
Overlays._lastClickStamp = { bag = nil, slot = nil, at = 0 }
Overlays._hooksInstalled = false
Overlays._refreshScheduled = false
Overlays._baganatorRegistered = false

local function Now()
    return (GetTime and GetTime()) or (os.clock and os.clock()) or 0
end

local function MatchesKeybind(keybindList, activeKey, mouseButton)
    if not activeKey or activeKey == "DISABLED" then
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
    elseif btn.GetParent then
        local parent = btn:GetParent()
        if parent then
            if parent.GetBagID then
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

    local isLockClick = MatchesKeybind(ns.Constants.LOCK_KEYBINDS, ns.db.settings.lockKeybind, mouseButton)
    local isAutoSellClick = MatchesKeybind(ns.Constants.AUTOSELL_KEYBINDS, ns.db.settings.autoSellKeybind, mouseButton)

    if not isLockClick and not isAutoSellClick then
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
        -- Close StackSplitFrame if Blizzard opened it due to Shift modifier on a stack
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

local function EnsureOverlayFrames(btn)
    if btn._lockInvBadge then
        return btn._lockInvBadge, btn._lockInvBlocker
    end

    -- 1. Visual badge frame (never intercepts clicks, safe in combat)
    local badge = CreateFrame("Frame", nil, btn)
    badge:SetAllPoints(btn)
    badge:SetFrameLevel((btn:GetFrameLevel() or 1) + 4)

    local icon = badge:CreateTexture(nil, "OVERLAY")
    icon:SetSize(14, 14)
    icon:SetPoint("TOPLEFT", badge, "TOPLEFT", 1, -1)
    badge.icon = icon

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
    lockTex:SetSize(18, 18)
    lockTex:SetPoint("CENTER", blocker, "CENTER", 0, 0)
    lockTex:SetTexture(ns.Constants.ICONS.LOCK)
    blocker.lockTex = lockTex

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
        -- Allow explicit Alt+Click unlock/autosell directly on the overlay!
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
    end

    return badge, blocker
end

function Overlays.UpdateButton(btn)
    if not btn or not ns.db then
        return
    end
    local bag, slot = GetBagAndSlotFromButton(btn)
    local badge, blocker = EnsureOverlayFrames(btn)

    if bag == nil or slot == nil then
        badge:Hide()
        if not ns.Api.IsInCombat() then
            blocker:Hide()
        end
        return
    end

    local info = ns.Api.GetContainerItemInfo(bag, slot)
    if not info or not info.itemID then
        badge:Hide()
        if not ns.Api.IsInCombat() then
            blocker:Hide()
        end
        return
    end

    local isProt, reasonCode = ns.Protection.Evaluate(bag, slot, info.itemID, info.hyperlink)
    local isAutoSell = (not isProt) and ns.Database.IsInAutoSellList(info.itemID)

    -- Visual badge
    if ns.db.settings.showBagIcons then
        if isProt then
            if reasonCode == "EQUIPMENT_SET" then
                badge.icon:SetTexture(ns.Constants.ICONS.SET)
                badge.icon:SetVertexColor(0.4, 0.85, 1.0, 1.0)
                badge.border:SetVertexColor(0.3, 0.75, 1.0, 0.75)
            else
                badge.icon:SetTexture(ns.Constants.ICONS.LOCK)
                badge.icon:SetVertexColor(1.0, 0.84, 0.25, 1.0)
                badge.border:SetVertexColor(1.0, 0.8, 0.2, 0.7)
            end
            badge.border:Show()
            badge:Show()
        elseif isAutoSell then
            badge.icon:SetTexture(ns.Constants.ICONS.AUTOSELL)
            badge.icon:SetVertexColor(1.0, 0.85, 0.2, 1.0)
            badge.border:SetVertexColor(1.0, 0.35, 0.25, 0.65)
            badge.border:Show()
            badge:Show()
        else
            badge.border:Hide()
            badge:Hide()
        end
    else
        badge.border:Hide()
        badge:Hide()
    end

    -- Click-blocker overlay (never modified during combat lockdown)
    if not ns.Api.IsInCombat() then
        local mode = ns.Guards.GetActiveBlockMode()
        local isBypassed = isProt and ns.Guards.IsReasonBypassed and ns.Guards.IsReasonBypassed(reasonCode)
        if isProt and mode and not isBypassed then
            if mode == "DISENCHANT" then
                blocker.dim:SetColorTexture(0.28, 0.05, 0.35, 0.55)
                blocker.lockTex:SetVertexColor(1.0, 0.35, 0.35, 1.0)
                if blocker.SetPassThroughButtons then
                    blocker:SetPassThroughButtons()
                end
                blocker:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            else
                blocker.dim:SetColorTexture(0.06, 0.06, 0.09, 0.50)
                blocker.lockTex:SetVertexColor(1.0, 0.84, 0.25, 1.0)
                -- In SELL mode, pass LeftButton through so players can still drag, Shift+Link,
                -- Ctrl+DressUp, and Alt+Unlock without toggling bypass; only RightButton sells.
                if blocker.SetPassThroughButtons then
                    blocker:SetPassThroughButtons("LeftButton")
                    blocker:RegisterForClicks("RightButtonUp")
                else
                    blocker:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                end
            end
            -- Hide corner badge while centered blocker padlock is visible to avoid double padlock overlap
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
        end
    end
end

function Overlays.RefreshContainerFrame(frame)
    if not frame or not ns.db then
        return
    end
    if ns.AutoSell and ns.AutoSell.isSelling then
        return
    end
    if frame.EnumerateValidItems then
        for _, itemButton in frame:EnumerateValidItems() do
            Overlays.UpdateButton(itemButton)
        end
    elseif frame.size and frame.GetName then
        local baseName = frame:GetName()
        if baseName then
            for j = 1, frame.size do
                local btn = _G[baseName .. "Item" .. j]
                if btn then
                    Overlays.UpdateButton(btn)
                end
            end
        end
    end
end

local function RefreshThirdPartyBagAddons()
    -- 1. ElvUI Container Slots
    if _G.ElvUI_ContainerFrame and type(_G.ElvUI_ContainerFrame.Bags) == "table" then
        for _, bagTable in pairs(_G.ElvUI_ContainerFrame.Bags) do
            if type(bagTable) == "table" then
                for _, slotBtn in pairs(bagTable) do
                    if type(slotBtn) == "table" and slotBtn.GetObjectType then
                        Overlays.UpdateButton(slotBtn)
                    end
                end
            end
        end
    end

    -- 2. Baganator (refresh registered corner widgets + any discovered managed buttons)
    if _G.Baganator and _G.Baganator.API and _G.Baganator.API.RequestItemButtonsRefresh then
        pcall(_G.Baganator.API.RequestItemButtonsRefresh)
    end

    -- 3. Any already-discovered Bagnon / BetterBags / custom buttons
    for _, btn in pairs(Overlays._managedButtons) do
        if btn and btn.IsShown and btn:IsShown() then
            local bag, slot = GetBagAndSlotFromButton(btn)
            if bag ~= nil and slot ~= nil then
                Overlays.UpdateButton(btn)
            end
        end
    end
end

function Overlays.RefreshAll()
    if not ns.db then
        return
    end
    if ns.AutoSell and ns.AutoSell.isSelling then
        return
    end

    -- 1. Combined Bags (Mainline / WoW Forever default)
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags.EnumerateValidItems then
        for _, itemButton in ContainerFrameCombinedBags:EnumerateValidItems() do
            Overlays.UpdateButton(itemButton)
        end
    end

    -- 2. Individual Blizzard Bag Frames (ContainerFrame1 .. NUM_CONTAINER_FRAMES)
    local numFrames = NUM_CONTAINER_FRAMES or 13
    for i = 1, numFrames do
        local frame = _G["ContainerFrame" .. i]
        if frame and (not frame.IsShown or frame:IsShown()) then
            Overlays.RefreshContainerFrame(frame)
        end
    end

    -- 3. Third-party bag addons (ElvUI, Baganator, Bagnon, BetterBags)
    RefreshThirdPartyBagAddons()
end

-- Coalesced 1-frame debounced refresh to prevent refresh storms on BAG_UPDATE_DELAYED / UpdateItems
function Overlays.ScheduleRefresh()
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
    end

    -- Bagnon / Combuctor ItemSlot update hook
    if hooksecurefunc and _G.Bagnon and _G.Bagnon.Item and _G.Bagnon.Item.Update then
        hooksecurefunc(_G.Bagnon.Item, "Update", function(self)
            Overlays.UpdateButton(self)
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
                        if self.button then
                            Overlays.UpdateButton(self.button)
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

    -- Fallback for custom bag addons (Baganator, Bagnon, BetterBags, ElvUI) using HandleModifiedItemClick
    if HandleModifiedItemClick then
        hooksecurefunc("HandleModifiedItemClick", function()
            local focus = ns.Api.GetMouseFocus()
            if focus then
                local bag, slot = GetBagAndSlotFromButton(focus)
                if bag ~= nil and slot ~= nil then
                    -- HandleModifiedItemClick only fires on LeftButton modified clicks in WoW;
                    -- pass actual clicked button so RightButton keybinds don't false-trigger.
                    local clickedBtn = (GetMouseButtonClicked and GetMouseButtonClicked()) or "LeftButton"
                    Overlays.TryHandleModifiedClick(bag, slot, clickedBtn)
                end
            end
        end)
    end

    -- Hook container updates (avoid double-hooking ContainerFrameCombinedBags when ContainerFrameMixin exists)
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
end
