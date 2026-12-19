local _, ns = ...

local locales = {}
local localeNames = {}
local clientLocale = (GetLocale and GetLocale()) or "enUS"
local activeOverride = "AUTO"

local function ResolveActiveLocale()
    if activeOverride and activeOverride ~= "AUTO" and locales[activeOverride] then
        return activeOverride
    end
    if locales[clientLocale] then
        return clientLocale
    end
    return "enUS"
end

function ns.RegisterLocale(code, displayNameOrTable, maybeTable)
    local displayName = code
    local tbl = displayNameOrTable
    if type(displayNameOrTable) == "string" then
        displayName = displayNameOrTable
        tbl = maybeTable
    end
    if type(code) ~= "string" or type(tbl) ~= "table" then
        return false
    end

    locales[code] = tbl
    localeNames[code] = displayName or code

    if ns.Database and ns.Database.RefreshCategoryNames then
        ns.Database.RefreshCategoryNames()
    end
    if ns.FireCallback then
        ns.FireCallback("LOCALE_CHANGED", ResolveActiveLocale())
    end
    return true
end

function ns.GetActiveLocale()
    return ResolveActiveLocale()
end

function ns.GetLanguageSetting()
    return activeOverride or "AUTO"
end

function ns.SetLanguage(code, persist)
    if persist == nil then
        persist = true
    end
    if not code or code == "AUTO" then
        activeOverride = "AUTO"
    elseif type(code) == "string" and code ~= "" then
        -- Keep requested locale even if an external language pack hasn't loaded yet;
        -- ResolveActiveLocale() falls back to client/enUS until RegisterLocale() runs.
        activeOverride = code
    else
        activeOverride = "AUTO"
    end

    if persist and ns.db and ns.db.settings then
        ns.db.settings.language = activeOverride
    end
    if ns.Database and ns.Database.RefreshCategoryNames then
        ns.Database.RefreshCategoryNames()
    end
    if ns.FireCallback then
        ns.FireCallback("LOCALE_CHANGED", ResolveActiveLocale())
    end
    return ResolveActiveLocale()
end

function ns.GetRegisteredLocales()
    local list = {}
    for code in pairs(locales) do
        table.insert(list, {
            code = code,
            name = localeNames[code] or code,
        })
    end
    table.sort(list, function(a, b)
        if a.code == "enUS" then return true end
        if b.code == "enUS" then return false end
        return a.code < b.code
    end)
    return list
end

function ns.GetLocaleDisplayName(code)
    if not code or code == "AUTO" then
        return ns.L.LANG_AUTO
    end
    return localeNames[code] or code
end

ns.L = setmetatable({}, {
    __index = function(_, key)
        local active = locales[ResolveActiveLocale()]
        if active and active[key] ~= nil then
            return active[key]
        end
        local fallback = locales["enUS"]
        if fallback and fallback[key] ~= nil then
            return fallback[key]
        end
        return key
    end,
})

-- Public extension API for external language-pack addons (e.g. LockInventory_Locale_ptBR)
LockInventoryAPI = LockInventoryAPI or {}

function LockInventoryAPI.RegisterLocale(code, displayName, stringsTable)
    return ns.RegisterLocale(code, displayName, stringsTable)
end

function LockInventoryAPI.GetRegisteredLocales()
    return ns.GetRegisteredLocales()
end

function LockInventoryAPI.GetActiveLocale()
    return ns.GetActiveLocale()
end

function LockInventoryAPI.SetLanguage(code)
    return ns.SetLanguage(code)
end
