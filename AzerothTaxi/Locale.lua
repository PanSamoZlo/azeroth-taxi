-- Azeroth Taxi - texts for translation
-- Every text the player reads goes through AT.L: AT.L["English text"] gives the translation of the
-- language in use, or the English text itself. The translations live in Locales\Locale_<code>.lua.
-- The language follows the game client; a player can pick another one in Options > General
-- (Polish has no WoW client of its own, so Polish players pick it there).

local ADDON, AT = ...

AT.LOCALES = AT.LOCALES or {}

-- the languages offered, in the order of the picker
AT.LANGUAGES = {
    { code = "auto", name = "Game language" },
    { code = "enUS", name = "English" },
    { code = "deDE", name = "Deutsch" },
    { code = "frFR", name = "Français" },
    { code = "esES", name = "Español" },
    { code = "itIT", name = "Italiano" },
    { code = "ptBR", name = "Português" },
    { code = "ruRU", name = "Русский" },
    { code = "plPL", name = "Polski" },
}

local CLIENT_MAP = { esMX = "esES", enGB = "enUS", ptPT = "ptBR" }
local function clientLanguage()
    local loc = GetLocale and GetLocale() or "enUS"
    return CLIENT_MAP[loc] or loc
end

-- The game's own fonts on English, German, French... clients have no Polish letters (ł, ą, ę...) and no
-- Cyrillic: on such a client these languages would show gaps. Polish then drops its accents (still easy to
-- read); Russian is only offered on a Russian client.
local FOLD_PL = { ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ł"] = "l", ["ń"] = "n", ["ó"] = "o", ["ś"] = "s", ["ź"] = "z", ["ż"] = "z",
                  ["Ą"] = "A", ["Ć"] = "C", ["Ę"] = "E", ["Ł"] = "L", ["Ń"] = "N", ["Ó"] = "O", ["Ś"] = "S", ["Ź"] = "Z", ["Ż"] = "Z" }
AT.PL_NO_ACCENTS = true   -- the game fonts of non-Polish clients have no ą ę ł ś ż: fold them to a e l s z
local function foldPolish(s)
    return (s:gsub("[\196\197\195][\128-\191]", function(c) return FOLD_PL[c] or c end))
end

AT.LANG = clientLanguage()
local cache = {}

-- Pick the language in use: a code from AT.LANGUAGES, or "auto" / nil for the game's language.
-- Texts already on screen change after a /reload.
function AT.SetLanguage(code)
    if not code or code == "auto" then code = clientLanguage() end
    AT.LANG = code
    cache = {}
end

local L = setmetatable({}, { __index = function(_, key)
    if type(key) ~= "string" then return key end
    local v = cache[key]
    if v then return v end
    local t = AT.LOCALES[AT.LANG]
    v = t and t[key] or key
    if AT.LANG == "plPL" and AT.PL_NO_ACCENTS and v ~= key then v = foldPolish(v) end
    cache[key] = v
    return v
end })
AT.L = L

-- a text with values in it: AT.LF("%s summons helped", n). The translation keeps the %s in its own order.
function AT.LF(fmt, ...)
    local t = L[fmt]
    local ok, out = pcall(string.format, t, ...)
    if ok then return out end
    return (pcall(string.format, fmt, ...)) and string.format(fmt, ...) or fmt
end
