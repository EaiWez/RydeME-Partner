-- Language picker on first open, persistence and live switching.
-- Run with: node tests/run.mjs --language-test
local function check(v, what)
    assert(v, what)
end

local original = vise.native.call
local spriteCount = 0
vise.gameui.picture_load = function(path, name)
    check(type(path) == "string" and type(name) == "string", "picture path/name")
    return name
end
vise.native.call = function(n, sig, ...)
    if n == "GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV" then
        spriteCount += 1
        return
    end
    return original(n, sig, ...)
end
loaded["rydeme/ui/phone"] = nil
loaded["rydeme/notifications/card"] = nil
local phoneDraw = require("rydeme/ui/phone")
phoneDraw.frame = function(_, paint) paint() return true end
local Screen = require("rydeme/ui/screen")
local I18n = require("rydeme/core/i18n")
local U = require("rydeme/core/util")

local words = {}
local drawLine = phoneDraw.line
phoneDraw.line = function(x, y, s, ...)
    words[s] = true
    words[I18n.t(s)] = true
    return drawLine(x, y, s, ...)
end
local function clear() table.clear(words) end
local function has(s) return words[s] == true end

-- Unit API: validation, fallback and templates.
check(I18n.is_set() == false, "fresh storage has no language")
check(#I18n.ORDER == 8, "eight picker languages")
check(I18n.current() == "en", "English starts active")
check(I18n.t("Settings") == "Settings", "English source stays unchanged")
check(I18n.f("{1} rides", 3) == "3 rides", "English template unchanged")
check(I18n.index("pt-BR") == 2, "picker order")

Screen.show(true, false)
local function tick(dt)
    U.clock += dt or 0.5
    Screen.tick()
end
local function key(k)
    keys[k] = true
    tick()
    keys[k] = nil
end
local function select()
    tick()
    Screen.select(function() end)
    tick()
end

-- Splash, then the picker appears because nothing is saved yet.
tick(2.6)
clear()
tick(0.2)
check(has("Choose your language"), "first open shows the language picker")
for code, name in I18n.NAMES do
    check(has(name), "picker lists " .. name)
end
check(I18n.is_set() == false and vise.storage.get("rdyeme_language_v1") == nil, "picker does not store before Select")
check(spriteCount > 20, "picker draws")

-- Moving previews the highlighted language without saving it.
key(40)
local ptTitle = I18n.t("Choose your language")
check(ptTitle ~= "Choose your language", "Portuguese preview translates the title")
clear()
tick(0.2)
check(has(ptTitle), "previewed language is drawn in Portuguese")
check(I18n.current() == "en" and I18n.active() == "pt-BR", "preview differs from saved")
check(vise.storage.get("rdyeme_language_v1") == nil, "preview does not persist")

-- Back on the first-open picker leaves the app to the phone menu without saving.
check(Screen.back() == false, "Back lets the app close")
check(I18n.active() == "en" and I18n.current() == "en", "Back restores the saved preview")
check(vise.storage.get("rdyeme_language_v1") == nil, "Back does not pick a language")
Screen.show(false, false)
tick(0.3)
Screen.show(true, false)
clear()
tick(0.3)
check(has("Choose your language") and not has(ptTitle), "picker returns next open in the saved language")

-- Moving again previews Portuguese; Select stores it and continues to the driver chooser.
key(40)
check(has(ptTitle) or I18n.active() == "pt-BR", "preview follows the cursor again")
clear()
tick(0.2)
select()
check(vise.storage.get("rdyeme_language_v1") == "pt-BR", "selection persists")
check(I18n.current() == "pt-BR" and I18n.active() == "pt-BR", "selection applies")
check(I18n.is_set() == true, "language now set")
clear()
tick(0.2)
check(not has(ptTitle) and not has("Choose your language"), "picker closed after choosing")
check(has(I18n.t("Select Driver")), "driver chooser follows in the chosen language")

-- Opening the phone again skips the picker.
Screen.show(false, false)
tick(0.3)
Screen.show(true, false)
clear()
tick(0.3)
check(not has("Choose your language") and not has(ptTitle), "saved language skips picker")

-- Every catalogue loads and shares one complete key set.
local mods = {
    ["pt-BR"] = require("rydeme/lang/pt_br"),
    es = require("rydeme/lang/es"),
    fr = require("rydeme/lang/fr"),
    de = require("rydeme/lang/de"),
    it = require("rydeme/lang/it"),
    ru = require("rydeme/lang/ru"),
    pl = require("rydeme/lang/pl"),
}
local reference = mods["pt-BR"]
local minimum = 900
local count = 0
for k, v in reference do
    count += 1
    check(type(k) == "string" and type(v) == "string" and v ~= "", "valid entry " .. tostring(k))
end
check(count >= minimum, "catalogue size " .. count)
for code, dict in mods do
    local n = 0
    for k, v in dict do
        n += 1
        check(type(v) == "string" and v ~= "", "non-empty " .. code .. " " .. tostring(k))
        check(reference[k] ~= nil, "shared key " .. code .. " " .. tostring(k))
        local _, a = string.gsub(k, "{%d+}", "")
        local _, b = string.gsub(v, "{%d+}", "")
        -- Placeholder count may be zero; token preservation is checked by the JS validator.
        check(a == b, "placeholder count " .. code .. " " .. tostring(k))
    end
    check(n == count, "catalogue parity " .. code)
end

-- Live switching through the API updates storage and text.
local saved = I18n.set("es")
check(saved == true and vise.storage.get("rdyeme_language_v1") == "es", "Spanish saved")
check(I18n.t("Language") ~= "Language" and I18n.t("Choose your language") ~= "Choose your language", "Spanish translates")
I18n.set("en")
check(I18n.current() == "en" and I18n.t("Language") == "Language", "return to English")
check(Screen.back() == true or Screen.back() == false, "back is callable")
print("language passed")
