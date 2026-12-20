local _, ns = ...

local Share = {}
ns.Share = Share

Share.ADDON_PREFIX = "LockInv1"
Share.FORMAT_VERSION = "LI1"
Share.CHUNK_SIZE = 210

Share._initialized = false
Share._msgSeq = 0
Share._incoming = {}
Share._pendingOffer = nil

local function Now()
    return (GetTime and GetTime()) or (os.clock and os.clock()) or 0
end

local function Adler32Hex(str)
    local a = 1
    local b = 0
    local mod = 65521
    for i = 1, #str do
        a = (a + str:byte(i)) % mod
        b = (b + a) % mod
    end
    return string.format("%04x%04x", b, a)
end

local function PctEncode(str)
    return (tostring(str or ""):gsub("([^%w%-_%.~])", function(c)
        return string.format("%%%02X", c:byte(1))
    end))
end

local function PctDecode(str)
    return (tostring(str or ""):gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end))
end

local function SortedUniqueIDs(idSet)
    local out = {}
    for id in pairs(idSet) do
        if type(id) == "number" and id > 0 then
            table.insert(out, math.floor(id))
        end
    end
    table.sort(out)
    return out
end

local function CollectLockedByCategory(scopeFilter)
    local byCat = {}
    local items = ns.Database.GetLockedItems("ALL", scopeFilter or "ALL")
    for _, item in ipairs(items) do
        local catKey = item.category or "misc"
        byCat[catKey] = byCat[catKey] or {}
        local prev = byCat[catKey][item.itemID]
        local mk = ns.Database.NormalizeMinKeep(item.minKeep)
        if prev == nil then
            byCat[catKey][item.itemID] = mk
        elseif prev == 0 or mk == 0 then
            -- Full lock (0) takes precedence if both scopes exist
            byCat[catKey][item.itemID] = 0
        else
            byCat[catKey][item.itemID] = math.max(prev, mk)
        end
    end
    return byCat
end

local function CollectAutoSellMap(scopeFilter)
    local idMap = {}
    local items = ns.Database.GetAutoSellItems(scopeFilter or "ALL")
    for _, item in ipairs(items) do
        local prev = idMap[item.itemID]
        local mk = ns.Database.NormalizeMinKeep(item.minKeep)
        if prev == nil then
            idMap[item.itemID] = mk
        else
            idMap[item.itemID] = math.max(prev, mk)
        end
    end
    return idMap, SortedUniqueIDs(idMap)
end

local function FormatIDToken(id, minKeep)
    if minKeep and minKeep > 0 then
        return tostring(id) .. "=" .. tostring(math.floor(minKeep))
    end
    return tostring(id)
end

local function ParseItemTokens(idsPart)
    local items = {}
    local minKeeps = {}
    local seen = {}
    for token in (idsPart .. ","):gmatch("([^,]*),") do
        if token ~= "" then
            local idStr, keepStr = token:match("^(%d+)=(%d+)$")
            local id = tonumber(idStr or token:match("^(%d+)$"))
            local mk = tonumber(keepStr) or 0
            if id and id > 0 and not seen[id] then
                seen[id] = true
                table.insert(items, id)
                if mk > 0 then
                    minKeeps[id] = math.floor(mk)
                end
            end
        end
    end
    return items, minKeeps
end

function Share.Init()
    if Share._initialized then
        return
    end
    Share._initialized = true
    ns.Api.RegisterAddonMessagePrefix(Share.ADDON_PREFIX)
end

-- Export selected categories and/or Auto-Sell list into a compact, chat-safe string:
-- Format: LI1;G:<key>:<pctName>:<color>:<id1,id2>;A:<id1,id2>#<adler32>
function Share.ExportBundle(opts)
    if not ns.db then
        return nil, "NO_DB"
    end
    opts = opts or {}
    local scopeFilter = opts.scopeFilter or "ALL"
    local sections = { Share.FORMAT_VERSION }
    local summary = {
        groupCount = 0,
        protectedCount = 0,
        autoSellCount = 0,
        groupNames = {},
    }

    if opts.categories then
        local byCat = CollectLockedByCategory(scopeFilter)
        local targetKeys = {}
        if opts.categories == "ALL" then
            for _, cat in ipairs(ns.Database.GetOrderedCategories()) do
                if byCat[cat.key] then
                    table.insert(targetKeys, cat.key)
                end
            end
        elseif type(opts.categories) == "table" then
            for _, k in ipairs(opts.categories) do
                table.insert(targetKeys, k)
            end
        elseif type(opts.categories) == "string" then
            table.insert(targetKeys, opts.categories)
        end

        for _, catKey in ipairs(targetKeys) do
            local idMap = byCat[catKey]
            local ids = idMap and SortedUniqueIDs(idMap) or {}
            if #ids > 0 then
                local cat = ns.Database.GetCategory(catKey)
                local catName = cat and cat.name or catKey
                local color = (cat and cat.color and cat.color:match("^%x%x%x%x%x%x$")) or "4fc3f7"
                local idStrs = {}
                for i = 1, #ids do
                    idStrs[i] = FormatIDToken(ids[i], idMap[ids[i]])
                end
                table.insert(sections, string.format("G:%s:%s:%s:%s",
                    PctEncode(catKey),
                    PctEncode(catName),
                    color,
                    table.concat(idStrs, ",")
                ))
                summary.groupCount = summary.groupCount + 1
                summary.protectedCount = summary.protectedCount + #ids
                table.insert(summary.groupNames, catName)
            end
        end
    end

    if opts.includeAutoSell then
        local autoMap, autoIDs = CollectAutoSellMap(scopeFilter)
        if #autoIDs > 0 then
            local idStrs = {}
            for i = 1, #autoIDs do
                idStrs[i] = FormatIDToken(autoIDs[i], autoMap[autoIDs[i]])
            end
            table.insert(sections, "A:" .. table.concat(idStrs, ","))
            summary.autoSellCount = #autoIDs
        end
    end

    if #sections <= 1 then
        return nil, "EMPTY"
    end

    local body = table.concat(sections, ";")
    local checksum = Adler32Hex(body)
    return body .. "#" .. checksum, summary
end

function Share.ExportCategory(catKey, scopeFilter)
    if not catKey or catKey == "ALL" then
        return Share.ExportBundle({ categories = "ALL", includeAutoSell = false, scopeFilter = scopeFilter })
    end
    return Share.ExportBundle({ categories = { catKey }, includeAutoSell = false, scopeFilter = scopeFilter })
end

function Share.ExportAutoSell(scopeFilter)
    return Share.ExportBundle({ categories = nil, includeAutoSell = true, scopeFilter = scopeFilter })
end

function Share.ExportAll(scopeFilter)
    return Share.ExportBundle({ categories = "ALL", includeAutoSell = true, scopeFilter = scopeFilter })
end

function Share.Decode(encoded)
    if type(encoded) ~= "string" then
        return nil, "INVALID_FORMAT"
    end
    local trimmed = encoded:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return nil, "INVALID_FORMAT"
    end

    local body, checksum = trimmed:match("^(.+)#(%x%x%x%x%x%x%x%x)$")
    if not body or not checksum then
        return nil, "INVALID_FORMAT"
    end
    if Adler32Hex(body) ~= checksum:lower() then
        return nil, "CHECKSUM_MISMATCH"
    end

    local parts = {}
    for seg in (body .. ";"):gmatch("([^;]*);") do
        if seg ~= "" then
            table.insert(parts, seg)
        end
    end

    if parts[1] ~= Share.FORMAT_VERSION then
        return nil, "UNSUPPORTED_VERSION"
    end

    local decoded = {
        version = 1,
        groups = {},
        autoSell = {},
        autoSellMinKeeps = {},
        totalProtected = 0,
        totalAutoSell = 0,
        totalItems = 0,
    }

    local autoSeen = {}
    for i = 2, #parts do
        local seg = parts[i]
        local kind = seg:sub(1, 2)
        if kind == "G:" then
            local encKey, encName, color, idsPart = seg:match("^G:([^:]*):([^:]*):([^:]*):(.*)$")
            if encKey and encName and idsPart then
                local key = PctDecode(encKey)
                local name = PctDecode(encName)
                local safeColor = (color and color:match("^%x%x%x%x%x%x$")) or "4fc3f7"
                local items, minKeeps = ParseItemTokens(idsPart)
                if #items > 0 then
                    table.insert(decoded.groups, {
                        key = key,
                        name = (name ~= "" and name) or key,
                        color = safeColor,
                        items = items,
                        minKeeps = minKeeps,
                    })
                    decoded.totalProtected = decoded.totalProtected + #items
                end
            end
        elseif kind == "A:" then
            local idsPart = seg:sub(3)
            local items, minKeeps = ParseItemTokens(idsPart)
            for _, id in ipairs(items) do
                if not autoSeen[id] then
                    autoSeen[id] = true
                    table.insert(decoded.autoSell, id)
                    if minKeeps[id] then
                        decoded.autoSellMinKeeps[id] = minKeeps[id]
                    end
                end
            end
        end
    end

    decoded.totalAutoSell = #decoded.autoSell
    decoded.totalItems = decoded.totalProtected + decoded.totalAutoSell

    if decoded.totalItems == 0 then
        return nil, "EMPTY"
    end

    return decoded, nil
end

local function ResolveOrCreateCategory(group)
    -- 1. Existing category with exact key (built-in or custom)
    local existing = ns.Database.GetCategory(group.key)
    if existing then
        return existing.key, false
    end
    -- 2. Existing category matching display name (case-insensitive)
    if ns.db and ns.db.categories and group.name then
        local targetLower = group.name:lower()
        for _, cat in pairs(ns.db.categories) do
            if cat.name and cat.name:lower() == targetLower then
                return cat.key, false
            end
        end
    end
    -- 3. Create new custom category
    local ok, newKey = ns.Database.CreateCategory(group.name, group.color)
    if ok and newKey then
        return newKey, true
    end
    return "misc", false
end

-- Import decoded or encoded share payload into the chosen scope ("ACCOUNT" | "CHARACTER")
-- opts = { scope = "ACCOUNT"|"CHARACTER", mode = "MERGE"|"REPLACE" }
function Share.Import(input, opts)
    if not ns.db then
        return false, "NO_DB"
    end
    local decoded, err
    if type(input) == "table" and input.groups then
        decoded = input
    else
        decoded, err = Share.Decode(input)
        if not decoded then
            return false, err
        end
    end

    opts = opts or {}
    local targetScope = ns.Database.NormalizeScope(opts.scope)
    local mode = (opts.mode == "REPLACE") and "REPLACE" or "MERGE"

    local report = {
        scope = targetScope,
        mode = mode,
        addedProtected = 0,
        skippedProtected = 0,
        addedAutoSell = 0,
        skippedAutoSell = 0,
        createdCategories = {},
        importedGroups = {},
    }

    for _, group in ipairs(decoded.groups) do
        local catKey, created = ResolveOrCreateCategory(group)
        if created then
            table.insert(report.createdCategories, group.name)
        end
        table.insert(report.importedGroups, ns.Database.GetCategoryDisplayName(catKey))

        if mode == "REPLACE" then
            local existingItems = ns.Database.GetLockedItems(catKey, targetScope)
            for _, item in ipairs(existingItems) do
                ns.Database.UnlockItem(item.itemID, targetScope)
            end
        end

        for _, itemID in ipairs(group.items) do
            local mk = group.minKeeps and group.minKeeps[itemID] or 0
            local existing = ns.Database.GetLockedItem(itemID, targetScope)
            local existingMk = existing and ns.Database.NormalizeMinKeep(existing.minKeep) or 0
            if existing and existing.category == catKey and existingMk == mk then
                report.skippedProtected = report.skippedProtected + 1
            else
                local ok = ns.Database.LockItem(itemID, catKey, nil, targetScope, mk)
                if ok then
                    report.addedProtected = report.addedProtected + 1
                else
                    report.skippedProtected = report.skippedProtected + 1
                end
            end
        end
    end

    if #decoded.autoSell > 0 then
        if mode == "REPLACE" then
            local existingAuto = ns.Database.GetAutoSellItems(targetScope)
            for _, item in ipairs(existingAuto) do
                ns.Database.RemoveAutoSellItem(item.itemID, targetScope)
            end
        end

        for _, itemID in ipairs(decoded.autoSell) do
            local mk = decoded.autoSellMinKeeps and decoded.autoSellMinKeeps[itemID] or 0
            local existingAuto = ns.Database.GetAutoSellEntry(itemID, targetScope)
            local existingMk = existingAuto and ns.Database.NormalizeMinKeep(existingAuto.minKeep) or 0
            if existingAuto and existingMk == mk then
                report.skippedAutoSell = report.skippedAutoSell + 1
            else
                local ok = ns.Database.AddAutoSellItem(itemID, nil, targetScope, mk)
                if ok then
                    report.addedAutoSell = report.addedAutoSell + 1
                else
                    report.skippedAutoSell = report.skippedAutoSell + 1
                end
            end
        end
    end

    return true, report
end

-- =========================================================================
-- IN-GAME SHARING VIA ADDON CHANNEL (WHISPER / PARTY / RAID / GUILD)
-- =========================================================================
local function IsSelfSender(sender)
    if type(sender) ~= "string" or sender == "" then
        return false
    end
    local me = ns.Api.GetUnitName("player") or ""
    local meShort = me:match("^([^%-]+)") or me
    local senderShort = sender:match("^([^%-]+)") or sender
    return sender == me or senderShort:lower() == meShort:lower()
end

function Share.SendInGame(encodedPayload, channel, target)
    Share.Init()
    local decoded, err = Share.Decode(encodedPayload)
    if not decoded then
        return false, err
    end

    channel = (type(channel) == "string" and channel:upper()) or "PARTY"
    if channel == "WHISPER" then
        target = type(target) == "string" and target:match("^%s*(.-)%s*$") or ""
        if target == "" then
            return false, "MISSING_TARGET"
        end
    elseif channel == "PARTY" then
        if not ns.Api.IsInGroup() then
            return false, "NOT_IN_GROUP"
        end
        target = nil
    elseif channel == "RAID" then
        if not ns.Api.IsInRaid() then
            return false, "NOT_IN_RAID"
        end
        target = nil
    elseif channel == "GUILD" then
        if not ns.Api.IsInGuild() then
            return false, "NOT_IN_GUILD"
        end
        target = nil
    else
        return false, "INVALID_CHANNEL"
    end

    Share._msgSeq = Share._msgSeq + 1
    local msgId = string.format("%x%x", math.floor(Now() * 10) % 65535, Share._msgSeq % 255)
    local chunkSize = Share.CHUNK_SIZE
    local total = math.max(1, math.ceil(#encodedPayload / chunkSize))

    for i = 1, total do
        local startPos = (i - 1) * chunkSize + 1
        local piece = encodedPayload:sub(startPos, startPos + chunkSize - 1)
        local packet = string.format("C:%s:%d:%d:%s", msgId, i, total, piece)
        ns.Api.SendAddonMessage(Share.ADDON_PREFIX, packet, channel, target)
    end

    return true, total, decoded
end

local function PruneIncoming(now)
    for k, entry in pairs(Share._incoming) do
        if (now - (entry.startedAt or 0)) > 30 then
            Share._incoming[k] = nil
        end
    end
end

function Share.OnAddonMessage(prefix, text, channel, sender)
    if prefix ~= Share.ADDON_PREFIX or type(text) ~= "string" then
        return false
    end
    if channel ~= "WHISPER" and IsSelfSender(sender) then
        return false
    end

    local msgId, idxStr, totalStr, piece = text:match("^C:([^:]+):(%d+):(%d+):(.*)$")
    if not msgId then
        return false
    end
    local idx = tonumber(idxStr)
    local total = tonumber(totalStr)
    if not idx or not total or idx < 1 or total < 1 or idx > total or total > 64 then
        return false
    end

    local now = Now()
    PruneIncoming(now)

    local key = tostring(sender or "unknown") .. ":" .. msgId
    local buf = Share._incoming[key]
    if not buf or buf.total ~= total then
        buf = {
            sender = sender or "Unknown",
            channel = channel or "WHISPER",
            total = total,
            received = 0,
            chunks = {},
            startedAt = now,
        }
        Share._incoming[key] = buf
    end

    if not buf.chunks[idx] then
        buf.chunks[idx] = piece
        buf.received = buf.received + 1
    end

    if buf.received < buf.total then
        return false
    end

    Share._incoming[key] = nil
    local fullPayload = table.concat(buf.chunks)
    local decoded, err = Share.Decode(fullPayload)
    if not decoded then
        ns.Debug("Share decode failed from %s: %s", tostring(sender), tostring(err))
        return false
    end

    local offer = {
        sender = buf.sender,
        channel = buf.channel,
        payload = fullPayload,
        decoded = decoded,
        receivedAt = now,
    }
    Share._pendingOffer = offer
    ns.FireCallback("SHARE_RECEIVED", offer)
    return true, offer
end

function Share.GetPendingOffer()
    return Share._pendingOffer
end

function Share.ClearPendingOffer()
    Share._pendingOffer = nil
end

function Share.FormatSummary(decoded)
    if not decoded then
        return ""
    end
    local parts = {}
    if decoded.groups and #decoded.groups > 0 then
        local names = {}
        for _, g in ipairs(decoded.groups) do
            table.insert(names, string.format("%s (%d)", g.name, #g.items))
        end
        table.insert(parts, table.concat(names, ", "))
    end
    if decoded.totalAutoSell and decoded.totalAutoSell > 0 then
        table.insert(parts, string.format("%s (%d)", ns.L.TAB_AUTOSELL, decoded.totalAutoSell))
    end
    return table.concat(parts, " + ")
end
