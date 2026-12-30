--!nonstrict
-- RydeME Partner language layer. English is the source language and the key
-- space: screens keep rendering English source words, and the phone text
-- renderer translates each word through this module. Dynamic lines are built
-- with `f(template, ...)`, where `{1}`, `{2}` ... are replaced by arguments.
--
-- The choice is stored globally in VISE storage, so it survives save reloads
-- and profile switches. A missing value means the first-open picker is due.
local M = {}

local KEY = "rdyeme_language_v1"

-- Native names, in picker order.
M.ORDER = { "en", "pt-BR", "es", "fr", "de", "it", "ru", "pl" }
M.NAMES = {
    en = "English",
    ["pt-BR"] = "Português (Brasil)",
    es = "Español",
    fr = "Français",
    de = "Deutsch",
    it = "Italiano",
    ru = "Русский",
    pl = "Polski",
}
M.CODES = {}
for i, code in M.ORDER do
    M.CODES[code] = i
end

-- Static requires keep every catalogue visible to VISE's module loader.
local LOADERS = {
    ["pt-BR"] = function() return require("rydeme/lang/pt_br") end,
    es = function() return require("rydeme/lang/es") end,
    fr = function() return require("rydeme/lang/fr") end,
    de = function() return require("rydeme/lang/de") end,
    it = function() return require("rydeme/lang/it") end,
    ru = function() return require("rydeme/lang/ru") end,
    pl = function() return require("rydeme/lang/pl") end,
}

local loaded: { [string]: any } = {}
local function dictionary(code: string?): any
    if code == nil or code == "en" or M.CODES[code] == nil then
        return nil
    end
    local hit = loaded[code]
    if hit ~= nil then
        return if hit ~= false then hit else nil
    end
    local loader = LOADERS[code]
    if loader == nil then
        loaded[code] = false
        return nil
    end
    local ok, result = pcall(loader)
    if ok and type(result) == "table" then
        loaded[code] = result
        return result
    end
    loaded[code] = false
    return nil
end

local current = "en"
local preview: string? = nil
local stored = false
local ready = false

-- Text built by f() is already in the active language. Tests may set
-- `misses` to collect untranslated words that reach the renderer.
M.misses = nil :: { [string]: boolean }?
local built: { [string]: boolean } = {}
local builtCount = 0

local function ensure()
    if ready then return end
    ready = true
    local ok, value = pcall(function() return vise.storage.get(KEY) end)
    if ok and type(value) == "string" and M.CODES[value] ~= nil then
        current = value
        stored = true
    end
end

function M.valid(code: string?): boolean
    return code ~= nil and M.CODES[code] ~= nil
end

-- True once a language has been chosen on this or an earlier run.
function M.is_set(): boolean
    ensure()
    return stored
end

-- Saved language code ("en" when nothing has been chosen yet).
function M.current(): string
    ensure()
    return current
end

-- Language shown right now (a preview while the picker moves).
function M.active(): string
    ensure()
    return preview or current
end

function M.name(code: string?): string
    return M.NAMES[code or M.active()] or M.NAMES.en
end

function M.index(code: string?): number
    return M.CODES[code or M.active()] or 1
end

-- Translation of an English source word. Missing entries fall back to English.
function M.t(text: any): any
    if type(text) ~= "string" then return text end
    ensure()
    local code = preview or current
    if code == "en" then return text end
    if built[text] then return text end
    local dict = dictionary(code)
    local words = if dict ~= nil then dict[text] else nil
    if type(words) == "string" then return words end
    if M.misses then M.misses[text] = true end
    return text
end

-- Template translation with numbered placeholders: f("{1} rides", n).
-- The English key itself carries the same placeholders, so it also works
-- without a catalogue entry.
function M.f(template: string, ...): string
    local args = { ... }
    local count = select("#", ...)
    local words = M.t(template)
    local auto = 0
    words = string.gsub(words, "{(%d*)}", function(slot: string): string
        local index
        if slot == "" then
            auto += 1
            index = auto
        else
            index = tonumber(slot) or 0
        end
        if index < 1 or index > count then return "" end
        local value = args[index]
        return if value == nil then "" else tostring(value)
    end)
    if words ~= template then
        if builtCount >= 1024 then table.clear(built) builtCount = 0 end
        if not built[words] then
            built[words] = true
            builtCount += 1
        end
    end
    return words
end

-- Temporary language for the picker; nil restores the saved choice.
function M.preview(code: string?)
    ensure()
    preview = if M.valid(code) then code else nil
end

-- Save and apply a language. Returns false when storage refused the write;
-- the language still applies for this session.
function M.set(code: string): boolean
    ensure()
    if not M.valid(code) then return false end
    current, preview = code, nil
    local ok, done = pcall(function() return vise.storage.set(KEY, code) end)
    stored = ok and (done == true or done == nil)
    return ok and done ~= false
end

-- Test/diagnostic helper: whether a catalogue has an entry for an English key.
function M.has(code: string, key: string): boolean
    local dict = dictionary(code)
    return dict ~= nil and dict[key] ~= nil
end

return M
