-- Locale (GF-070-A, D-040; design docs/research/GF-069-A_english-localization.md
-- B-1 to B-4): the English UI. The Chinese text in the code is the key
-- ("中文原文當鍵"): L("公會名冊") gives the text itself in Chinese, and the
-- English line when the toolkit runs in English and a Locale_enUS_*.lua file
-- has one; a line nobody translated yet stays Chinese. So in Chinese nothing
-- changes at all, and the tests (written in Chinese) read the same text.
--
--   ns.L("中文") / ns.L["中文"]   the text in the toolkit's language
--   ns.Lf("到%s徵求", name)        the same, then formatted; an English line
--                                  may put its values in another order with
--                                  %1$s, %2$d ... (Locale.format)
--   ns.Ln("%d 人", n, ...)         an English line may be { one =, other = }
--                                  (1 member / 2 members); n is the first value
--   ns.N_("中文")                  only marks a text for scripts/i18n_check.py:
--                                  it gives the text back as it is. For text
--                                  in tables built while the files load (the
--                                  language is not known yet then): the table
--                                  is put in English by Locale.register, or
--                                  the place that shows it calls L().
--
-- The language is decided once, at ADDON_LOADED (Locale.init, called from
-- Init.lua right after the save is read): settings.locale "zhTW" / "enUS",
-- else 自動 = the client's GetLocale() (zhTW, zhCN: Chinese; any other:
-- English). A change in 個人設定 takes effect after a UI reload (the text is
-- written into the windows when they are built), as the theme colours do.
--
-- English text is ASCII only (the English client's fonts have no Chinese
-- glyphs and no full-width punctuation). The English lines are in one file
-- per area (Locale_enUS_core.lua, _roster, _orders, _supply, _adventure,
-- _help): each adds its own lines with Locale.add, so the sessions that
-- translate different areas never edit the same file.

local _, ns = ...

local Lo = {}
ns.Locale = Lo

Lo.AUTO, Lo.ZH, Lo.EN = "auto", "zhTW", "enUS"
Lo.CHOICES = { Lo.AUTO, Lo.ZH, Lo.EN }
-- Clients that get Chinese under 自動 (the toolkit has no Simplified text;
-- zhCN players read Traditional, GF-069-A B-2).
Lo.ZH_CLIENTS = { zhTW = true, zhCN = true }
Lo.en = {}          -- the English lines: Chinese text -> English text (or { one, other })
Lo.areaOf = {}      -- Chinese text -> the area file that added it (scripts, tests)
Lo.areas = {}       -- area -> number of lines
Lo.current = nil    -- the language in use, once Locale.init ran
Lo.missing = {}     -- English: Chinese texts shown without an English line (tests, diag)
Lo.missingCount = 0

---------------------------------------------------------------------------
-- The English lines
---------------------------------------------------------------------------

-- Locale.add("roster", { ["公會名冊"] = "Guild Roster", ... }). A text two
-- areas both add keeps the first one (the core file loads first).
function Lo.add(area, lines)
    if type(lines) ~= "table" then return 0 end
    local n = 0
    for zh, en in pairs(lines) do
        if type(zh) == "string" and (type(en) == "string" or type(en) == "table") and Lo.en[zh] == nil then
            Lo.en[zh] = en
            Lo.areaOf[zh] = area
            n = n + 1
        end
    end
    Lo.areas[area] = (Lo.areas[area] or 0) + n
    return n
end

---------------------------------------------------------------------------
-- The language
---------------------------------------------------------------------------

function Lo.gameLocale()
    local ok, v = pcall(function() return GetLocale() end)
    if ok and type(v) == "string" and v ~= "" then return v end
    return "zhTW"
end

-- The language a choice gives on a client: "zhTW" or "enUS".
function Lo.resolve(choice, game)
    if choice == Lo.ZH or choice == Lo.EN then return choice end
    return Lo.ZH_CLIENTS[game or Lo.gameLocale()] and Lo.ZH or Lo.EN
end

-- The saved choice (settings.locale, every character on this computer):
-- "auto", "zhTW" or "enUS". Anything else (an old save has none) is 自動.
function Lo.setting()
    local s = ns.db and ns.db.settings
    local v = type(s) == "table" and s.locale or nil
    if v == Lo.ZH or v == Lo.EN then return v end
    return Lo.AUTO
end

-- The language in use: decided at Locale.init; before that (the files are
-- still loading) what 自動 gives.
function Lo.lang() return Lo.current or Lo.resolve(Lo.AUTO) end
function Lo.isEnglish() return Lo.lang() == Lo.EN end

-- 個人設定「語言」: saves the choice; the language changes after a reload.
-- nil for an unknown choice.
function Lo.choose(choice)
    if choice ~= Lo.AUTO and choice ~= Lo.ZH and choice ~= Lo.EN then return nil end
    if not (ns.db and type(ns.db.settings) == "table") then return nil end
    ns.db.settings.locale = choice ~= Lo.AUTO and choice or nil
    return choice
end

-- The saved choice gives another language than the one in use.
function Lo.reloadNeeded()
    return Lo.current ~= nil and Lo.resolve(Lo.setting()) ~= Lo.current
end

---------------------------------------------------------------------------
-- Looking up and formatting
---------------------------------------------------------------------------

local function plain(v, n)
    if type(v) ~= "table" then return v end
    if n == 1 and v.one then return v.one end
    return v.other or v.one
end

-- The text for key in the language in use (key itself in Chinese, and when
-- there is no English line).
local function lookup(key)
    if type(key) ~= "string" or Lo.lang() ~= Lo.EN then return key end
    local v = Lo.en[key]
    if v == nil then
        -- (English text passed through again, e.g. by a shared button, is not missing)
        if key:find("[\128-\255]") and not Lo.missing[key] then
            Lo.missing[key] = true
            Lo.missingCount = Lo.missingCount + 1
        end
        return key
    end
    return v
end
Lo.lookup = lookup

-- string.format, and %1$s / %2$d ... to take the values in another order
-- (Lua's string.format has no positions). %% stays a percent sign.
function Lo.format(fmt, ...)
    if type(fmt) ~= "string" then return fmt end
    if not fmt:find("%%%d+%$") then return string.format(fmt, ...) end
    local args = { ... }
    local out = fmt:gsub("%%%%", "\0")
    out = out:gsub("%%(%d+)%$([%-%+ #0]*%d*%.?%d*[%a])", function(i, spec)
        return (string.format("%" .. spec, args[tonumber(i)]))
    end)
    out = out:gsub("%z", "%%")
    return out
end

local L = setmetatable({}, {
    __index = function(_, key) return plain(lookup(key)) end,
    __call = function(_, key) return plain(lookup(key)) end,
})
ns.L = L

function ns.Lf(key, ...)
    local v = lookup(key)
    if type(v) == "table" then v = plain(v, (...)) end
    return Lo.format(v, ...)
end

function ns.Ln(key, n, ...)
    return Lo.format(plain(lookup(key), n), n, ...)
end

-- ns.N_(s) (gives s back; only marks it) is in Core.lua, for the files before this one.

---------------------------------------------------------------------------
-- Text tables built while the files load: put into English at init.
--   Locale.register(t)            every string field (not nested tables)
--   Locale.register(t, keys)      only these fields
--   Locale.register(list, field)  the field of every table in the list
-- In Chinese nothing is touched. Themes.register keeps the Chinese original
-- and rewrites from L(original), so the two agree (Themes.lua applyTerms).
---------------------------------------------------------------------------
Lo.registered = {}
local function rewrite(r)
    local v = r.t[r.k]
    if type(v) == "string" and v == r.orig then r.t[r.k] = L(v) end
end
local function keep(t, k)
    local v = t[k]
    if type(v) ~= "string" then return end
    local r = { t = t, k = k, orig = v }
    Lo.registered[#Lo.registered + 1] = r
    if Lo.current == Lo.EN then rewrite(r) end
end
function Lo.register(t, keys)
    if type(t) ~= "table" then return t end
    if type(keys) == "string" then
        for _, row in pairs(t) do if type(row) == "table" then keep(row, keys) end end
    elseif type(keys) == "table" then
        for _, k in ipairs(keys) do keep(t, k) end
    else
        for k in pairs(t) do keep(t, k) end
    end
    return t
end

-- Core.lua's sentences for the pages a character in no guild cannot open.
Lo.register(ns.NO_GUILD_TEXT)

-- At ADDON_LOADED, once: the language for this session.
function Lo.init()
    if Lo.current then return Lo.current end
    Lo.current = Lo.resolve(Lo.setting())
    if Lo.current == Lo.EN then
        for _, r in ipairs(Lo.registered) do rewrite(r) end
    end
    return Lo.current
end

---------------------------------------------------------------------------
-- Shared words: the weekday, money, a count with its noun
---------------------------------------------------------------------------

-- 1 = Sunday (date("*t").wday, the calendar). One table for the toolkit
-- (AdventureUI, RaidWish and Probe had a copy each; they point here now).
Lo.WEEKDAY_ZH = { "日", "一", "二", "三", "四", "五", "六" }
Lo.WEEKDAY_EN = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
function Lo.weekday(wday)
    local t = Lo.isEnglish() and Lo.WEEKDAY_EN or Lo.WEEKDAY_ZH
    return t[wday] or ""
end

-- 「1金 20銀 5銅」 / "1g 20s 5c" (zero parts left out; 0 = 「0銅」 / "0c").
Lo.COIN_ZH = { "金", "銀", "銅" }
Lo.COIN_EN = { "g", "s", "c" }
function Lo.money(copper)
    copper = math.floor(tonumber(copper) or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local w = Lo.isEnglish() and Lo.COIN_EN or Lo.COIN_ZH
    local out = {}
    if g > 0 then out[#out + 1] = g .. w[1] end
    if s > 0 then out[#out + 1] = s .. w[2] end
    if c > 0 or #out == 0 then out[#out + 1] = c .. w[3] end
    return table.concat(out, " ")
end

-- English singular or plural by n: Locale.plural(2, "member", "members").
function Lo.plural(n, one, many)
    return (tonumber(n) == 1) and one or (many or (one .. "s"))
end

---------------------------------------------------------------------------
-- Fitting English into the places sized for Chinese (GF-069-A B-4)
---------------------------------------------------------------------------

-- English: a smaller font, step by step (15, 14, 13, 12 px), until the
-- text fits maxW; nothing in Chinese. Returns the width it takes.
Lo.FIT_SIZES = { 15, 14, 13, 12 }
local fitFonts
local function fitFontList()
    if fitFonts then return fitFonts end
    fitFonts = {}
    for _, size in ipairs(Lo.FIT_SIZES) do
        local name = ns.makeFont and ns.makeFont("GreenFangToolkitFit" .. size, "GameFontHighlight", size)
        if name then fitFonts[#fitFonts + 1] = name end
    end
    return fitFonts
end
-- Too wide: a FontString with a fixed width reports at most that width,
-- so it says so by IsTruncated; else its width against maxW.
local function tooWide(fs, maxW)
    if fs.IsTruncated then
        local ok, cut = pcall(fs.IsTruncated, fs)
        if ok and cut then return true end
    end
    local w
    if fs.GetUnboundedStringWidth then
        local ok, v = pcall(fs.GetUnboundedStringWidth, fs)
        w = ok and ns.num(v) or nil
    end
    return (w or ns.measure(fs)) > maxW
end
function Lo.fit(fs, maxW)
    if not (fs and maxW) or not Lo.isEnglish() then return fs and ns.measure(fs) or 0 end
    if not tooWide(fs, maxW) then return ns.measure(fs) end
    for _, font in ipairs(fitFontList()) do
        if fs.SetFontObject then fs:SetFontObject(font) end
        if not tooWide(fs, maxW) then break end
    end
    return ns.measure(fs)
end

---------------------------------------------------------------------------
-- 個人設定「語言」 and 同步與診斷
---------------------------------------------------------------------------

-- The button words. 中文 is written in English as "Chinese": an English
-- client has no Chinese glyphs.
function Lo.choiceLabel(choice)
    if choice == Lo.EN then return "English" end
    if choice == Lo.ZH then return Lo.isEnglish() and "Chinese" or "中文" end
    return ns.L("自動")
end
function Lo.languageName(lang)
    return lang == Lo.EN and "English" or (Lo.isEnglish() and "Chinese" or "中文")
end
Lo.RELOAD_NOTE = ns.N_("語言要重新載入介面才會換")

-- One line for 同步與診斷 (its text stays Chinese in this version).
function Lo.diagText()
    local s = Lo.setting()
    return string.format("遊戲語言 %s｜工具箱語言 %s（%s）｜英文條目 %d｜這次沒有英文的字串 %d%s",
        Lo.gameLocale(), Lo.lang(), s == Lo.AUTO and "自動" or "手動選的", Lo.count(), Lo.missingCount,
        Lo.reloadNeeded() and "｜語言已改，重新載入介面後才會換" or "")
end
function Lo.count()
    local n = 0
    for _ in pairs(Lo.en) do n = n + 1 end
    return n
end
