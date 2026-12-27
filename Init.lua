local addonName, ns = ...
ns = ns or {}

ns.name = addonName or "LockInventory"
ns.title = "Lock Inventory"

local function ResolveVersion()
    local ver
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        ver = C_AddOns.GetAddOnMetadata(ns.name, "Version")
    elseif GetAddOnMetadata then
        ver = GetAddOnMetadata(ns.name, "Version")
    end
    if type(ver) == "string" and ver ~= "" and not ver:find("@project%-version@") then
        return (ver:gsub("^[vV]", ""))
    end
    return "0.7.0"
end

ns.version = ResolveVersion()

local PREFIX = "|cff4fc3f7[Lock Inventory]|r "
local WARN_PREFIX = "|cffff5252[Lock Inventory]|r "

function ns.Print(msg, ...)
    local text = msg
    if select("#", ...) > 0 then
        text = string.format(tostring(msg), ...)
    else
        text = tostring(msg)
    end
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. text)
    else
        print("[Lock Inventory] " .. text)
    end
end

function ns.Warn(msg, ...)
    local text = msg
    if select("#", ...) > 0 then
        text = string.format(tostring(msg), ...)
    else
        text = tostring(msg)
    end
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(WARN_PREFIX .. text)
    else
        print("[Lock Inventory WARN] " .. text)
    end
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(text, 1.0, 0.25, 0.25, 1.0)
    end
end

ns.MAX_DEBUG_LOG_LINES = 300
ns._pendingDebugLog = {}

local function StripColorCodes(text)
    if type(text) ~= "string" then
        return tostring(text or "")
    end
    local clean = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    clean = clean:gsub("|H[^|]+|h(.-)|h", "%1")
    return clean
end

local function FormatLogTimestamp()
    if date then
        local ok, stamp = pcall(date, "%Y-%m-%d %H:%M:%S")
        if ok and type(stamp) == "string" then
            return stamp
        end
    end
    return tostring(time and time() or 0)
end

function ns.AppendLog(category, msg, ...)
    local text = msg
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, tostring(msg), ...)
        text = ok and formatted or tostring(msg)
    else
        text = tostring(msg or "")
    end
    local line = string.format("[%s][%s] %s", FormatLogTimestamp(), tostring(category or "LOG"), StripColorCodes(text))
    local target = (ns.db and ns.db.debugLog) or ns._pendingDebugLog
    table.insert(target, line)
    local maxLines = ns.MAX_DEBUG_LOG_LINES or 300
    while #target > maxLines do
        table.remove(target, 1)
    end
    return line
end

function ns.ClearDebugLog()
    ns._pendingDebugLog = {}
    if ns.db then
        ns.db.debugLog = {}
    end
end

function ns.GetDebugLogText()
    local lines = {}
    local buildVer, buildNum, _, tocVer = "?", "?", "?", "?"
    if GetBuildInfo then
        local ok, v, b, _, t = pcall(GetBuildInfo)
        if ok then
            buildVer = tostring(v or "?")
            buildNum = tostring(b or "?")
            tocVer = tostring(t or "?")
        end
    end
    local locale = (ns.GetActiveLocale and ns.GetActiveLocale()) or "enUS"
    table.insert(lines, string.format("=== Lock Inventory Debug Log (v%s) ===", tostring(ns.version)))
    table.insert(lines, string.format("Client: %s (build %s, toc %s) | Locale: %s", buildVer, buildNum, tocVer, tostring(locale)))
    if ns.db and ns.db.settings then
        local s = ns.db.settings
        table.insert(lines, string.format(
            "Settings: mode=%s pBag=%s bTarget=%s fb=%s debug=%s",
            tostring(s.bankTransferMode), tostring(s.bankSelectedBag), tostring(s.bankSelectedTarget),
            tostring(s.bankFallbackMode), tostring(s.debug)
        ))
    end
    table.insert(lines, "SavedVariables file: WTF/Account/<ACCOUNT>/SavedVariables/LockInventory.lua (persists on /reload or logout)")
    table.insert(lines, "----------------------------------------")
    local log = (ns.db and ns.db.debugLog) or ns._pendingDebugLog
    if #log == 0 then
        table.insert(lines, "(no log entries yet — open Bank and run /li bankdebug)")
    else
        for i = 1, #log do
            table.insert(lines, log[i])
        end
    end
    return table.concat(lines, "\n")
end

function ns.Debug(msg, ...)
    if ns.db and ns.db.settings and ns.db.settings.debug then
        local text = msg
        if select("#", ...) > 0 then
            text = string.format(tostring(msg), ...)
        else
            text = tostring(msg)
        end
        ns.AppendLog("DEBUG", text)
        ns.Print("|cff9e9e9e[DEBUG]|r " .. text)
    end
end

function ns.PlayBlockedSound()
    if PlaySound then
        local kit = (SOUNDKIT and (SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)) or 847
        pcall(PlaySound, kit)
    end
end

function ns.PlayLockSound(isLocked)
    if PlaySound then
        local kit
        if isLocked then
            kit = (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) or 856
        else
            kit = (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) or 857
        end
        pcall(PlaySound, kit)
    end
end

function ns.ExtractItemID(input)
    if type(input) == "number" then
        return input > 0 and math.floor(input) or nil
    end
    if type(input) ~= "string" then
        return nil
    end
    local fromLink = input:match("item:(%d+)")
    if fromLink then
        return tonumber(fromLink)
    end
    local trimmed = input:match("^%s*(%d+)%s*$")
    if trimmed then
        return tonumber(trimmed)
    end
    return nil
end

function ns.FormatMoney(copper)
    copper = tonumber(copper) or 0
    if copper <= 0 then
        return "0c"
    end
    if GetCoinTextureString then
        return GetCoinTextureString(copper)
    end
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local cop = copper % 100
    local parts = {}
    if gold > 0 then table.insert(parts, gold .. "g") end
    if silver > 0 then table.insert(parts, silver .. "s") end
    if cop > 0 or #parts == 0 then table.insert(parts, cop .. "c") end
    return table.concat(parts, " ")
end

-- Simple internal event bus for UI/Core synchronization
ns._callbacks = {}

function ns.RegisterCallback(eventName, fn)
    if type(eventName) ~= "string" or type(fn) ~= "function" then
        return
    end
    ns._callbacks[eventName] = ns._callbacks[eventName] or {}
    table.insert(ns._callbacks[eventName], fn)
end

function ns.FireCallback(eventName, ...)
    local list = ns._callbacks[eventName]
    if not list then
        return
    end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok then
            ns.Debug("Callback error (%s): %s", eventName, tostring(err))
        end
    end
end
