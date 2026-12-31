-- Themes (GF-026-A A2, D-026; plan docs/research/GF-026-A_multi-guild-plan.md §5).
-- Three looks of one toolkit; every name, prefix, colour and report link that
-- differs between them is in this one table. The owner (and later the 爐石
-- officers) change a theme here only.
--
--   name       : the toolkit's name (window titles, chat prefix, tooltips)
--   label      : the theme's own button in 事務設定「外觀」
--   prefixColor: the chat prefix colour (hex)
--   supplyName : the name of the 調貨所 tab and its whispers
--   slash      : the command alias named in the help (all are registered, Init.lua)
--   report     : where problems are reported (Diag「問題回報」); nil = no button
--   guilds     : guilds that get this theme automatically (exact in-game
--                names; kept in Config.lua themeGuilds with the other guild names)
--   corner     : show the family name 「爐邊的綠皮箱」 next to the version
--                (top right of the main window); the neutral theme's name
--                already is that name
--   colors     : Theme.C fields to override (hex, alpha); nil = the base look
--   terms      : GF-026-A3 (owner 2026-12-05): feature names that differ
--                (directory = 職工名冊, bank = 臨時黑箱, bankShort = 黑箱);
--                every visible string goes through Themes.tr (below)
--   nameEN, labelEN, supplyNameEN, termsEN: GF-070-A (D-040 補充 第 3 題): the
--                same in English. This first English version has one neutral
--                set for all three themes (the colours still follow the
--                theme); a theme's own English names go here later.
--
-- Choice (plan §5.2): 自動 by the character's guild, else what the player
-- picked in 事務設定「外觀」; kept per character (settings.modules.theme.
-- characters[GUID]), with the last guild seen so a login still loading the
-- guild does not flash the neutral look first.
-- Text is read live every time (titles, prefix, names). Colours are put into
-- Theme.C before the first themed window is built; after that a change asks
-- for a UI reload (a line and a button in 同步與診斷), plan §5.3.

local _, ns = ...

local Th = {}
ns.Themes = Th

Th.FAMILY = "爐邊的綠皮箱" -- owner 2026-12-05 (D-026): the toolkit's overall name
Th.FAMILY_EN = "Hearthside GreenBox" -- owner 2026-12-05 (GF-069-A D-2)
-- GF-070-A: the English words for the three feature names (Themes.tr in English).
Th.BASE_TERMS_EN = { directory = "Guild Roster", bank = "Shared Stash", bankShort = "Stash" }
local NEUTRAL_EN = { directory = "Guild Roster", bank = "Shared Stash", bankShort = "Stash" }
Th.ORDER = { "greenfang", "hearth", "neutral" }
Th.AUTO = "auto"
Th.AUTO_LABEL = ns.N_("自動")

Th.list = {
    greenfang = {
        name = "綠皮冒險工具箱", label = "綠皮", prefixColor = "54c89a",
        supplyName = "綠皮調貨所", slash = "/綠皮",
        report = ns.Config.report, -- the same table (Config.lua keeps the link)
        guilds = ns.Config.themeGuilds.greenfang,
        corner = true,
        terms = { directory = "職工名冊", bank = "臨時黑箱", bankShort = "黑箱" },
        nameEN = Th.FAMILY_EN, labelEN = "GreenFang", supplyNameEN = "Exchange Board", termsEN = NEUTRAL_EN,
    },
    -- Provisional: the owner and the 爐石 officers set the name, colours and link.
    hearth = {
        name = "爐石度假服務台", label = "爐石", prefixColor = "e2b85a",
        supplyName = "旅店交換櫃台", slash = "/爐石",
        report = nil,
        guilds = ns.Config.themeGuilds.hearth,
        corner = true,
        terms = { directory = "旅團名冊", bank = "臨時庫房", bankShort = "庫房" },
        nameEN = Th.FAMILY_EN, labelEN = "Hearthstone", supplyNameEN = "Exchange Board", termsEN = NEUTRAL_EN,
        -- From the 爐石 web page; selFill / goldFill and line are guessed from it.
        colors = {
            bg = { "100d0a" }, main = { "100d0a" },
            side = { "211912" }, rowA = { "211912" }, panel = { "211912" },
            rowB = { "2b2117" }, form = { "2b2117" }, input = { "2b2117" },
            head = { "365B76" },
            text = { "f2e4c8" }, hover = { "f2e4c8" },
            sub = { "b9ab91" }, muted = { "b9ab91" }, lineHover = { "b9ab91" }, disabled = { "b9ab91" },
            title = { "e2b85a" }, gold = { "e2b85a" },
            selLine = { "c28b2c" }, goldLine = { "c28b2c" },
            selFill = { "3a2c1c" }, goldFill = { "3a2c1c" },
            line = { "4a3a2a" },
        },
    },
    neutral = {
        name = Th.FAMILY, label = "中性", prefixColor = "cfb77e",
        supplyName = "調貨所", slash = nil,
        report = nil,
        guilds = {},
        corner = false,
        terms = { directory = "公會名冊", bank = "臨時倉庫", bankShort = "倉庫" },
        nameEN = Th.FAMILY_EN, labelEN = "Neutral", supplyNameEN = "Exchange Board", termsEN = NEUTRAL_EN,
    },
}

Th.RELOAD_NOTE = ns.N_("配色要重新載入介面才會全部換好")
Th.RELOAD_LABEL = ns.N_("重新載入介面")

-- GF-070-A: English (Locale.lua decides once, at ADDON_LOADED).
local function english() return ns.Locale ~= nil and ns.Locale.isEnglish() end
Th.english = english

---------------------------------------------------------------------------
-- Choice
---------------------------------------------------------------------------

local function state()
    local F = ns.Framework
    if not (ns.db and F and F.charState) then return {} end
    local ok, st = pcall(F.charState, "theme")
    return ok and type(st) == "table" and st or {}
end
Th.state = state

-- "auto" or a theme id.
function Th.choice()
    local c = state().choice
    if type(c) == "string" and Th.list[c] then return c end
    return Th.AUTO
end

-- The theme a guild name gets automatically.
function Th.forGuild(guild)
    if type(guild) == "string" and guild ~= "" then
        for _, id in ipairs(Th.ORDER) do
            for _, g in ipairs(Th.list[id].guilds or {}) do
                if g == guild then return id end
            end
        end
    end
    return "neutral"
end

-- The guild 自動 goes by: the current one, the last one seen while the guild
-- is still loading, none without a guild.
function Th.autoGuild()
    local gs = ns.guildState and ns.guildState() or "loading"
    if gs == "guild" then return ns.currentGuildName() end
    if gs == "loading" then
        local last = state().lastGuild
        return type(last) == "string" and last ~= "" and last or nil
    end
    return nil
end

function Th.currentId()
    local c = Th.choice()
    if c ~= Th.AUTO then return c end
    return Th.forGuild(Th.autoGuild())
end
function Th.current() return Th.list[Th.currentId()] end

-- Live text.
function Th.name()
    local t = Th.current()
    if english() then return t.nameEN or Th.FAMILY_EN end
    return t.name
end
function Th.supplyName()
    local t = Th.current()
    if english() then return t.supplyNameEN or t.supplyName end
    return t.supplyName
end
-- A theme's button word in 個人設定「外觀」.
function Th.label(id)
    local t = Th.list[id]
    if not t then return id == Th.AUTO and ns.L(Th.AUTO_LABEL) or tostring(id) end
    if english() then return t.labelEN or t.label end
    return t.label
end
function Th.prefix()
    local t = Th.current()
    return "|cff" .. t.prefixColor .. "[" .. Th.name() .. "]|r "
end
function Th.report()
    local r = Th.current().report
    return type(r) == "table" and r or nil
end
-- The version corner: 「爐邊的綠皮箱 v0.16.47」 for the guild themes; the neutral
-- theme's title already says 爐邊的綠皮箱, so only the version there.
function Th.cornerText(version)
    -- (English: every theme's title already says Hearthside GreenBox)
    if Th.current().corner and not english() then return Th.FAMILY .. " " .. version end
    return version
end
-- The command help: /gftk and the current theme's alias.
function Th.slashHelp()
    local s = Th.current().slash
    return s and ("/gftk 或 " .. s) or "/gftk"
end

---------------------------------------------------------------------------
-- Colours
---------------------------------------------------------------------------

local function rgb(hex, a)
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a }
end

local base -- Theme.C as Theme.lua made it (the 綠皮 / neutral look)
Th.colorsApplied = nil
Th.reloadNeeded = false

-- The colour a theme gives a Theme.C field (r, g, b, a); the base alpha unless the theme says one.
function Th.colorOf(id, key)
    local T = ns.Theme
    if not base and T then
        base = {}
        for k, v in pairs(T.C) do
            if type(v) == "table" then base[k] = { v[1], v[2], v[3], v[4] } end
        end
    end
    local b = base and base[key]
    if not b then return nil end
    local over = (Th.list[id] and Th.list[id].colors or {})[key]
    if not over then return { b[1], b[2], b[3], b[4] } end
    local c = rgb(over[1], over[2] or b[4])
    return c
end

-- Put a theme's colours into Theme.C (the same tables, so every later read
-- has them) and recolour the toolkit's own fonts.
function Th.applyColors(id)
    local T = ns.Theme
    if not (T and T.C and Th.list[id]) then return false end
    Th.colorOf(id, "text") -- takes the base copy first
    for k, dst in pairs(T.C) do
        if type(dst) == "table" and base[k] then
            local c = Th.colorOf(id, k)
            dst[1], dst[2], dst[3], dst[4] = c[1], c[2], c[3], c[4]
        end
    end
    if T.recolorFonts then T.recolorFonts() end
    Th.colorsApplied = id
    return true
end

---------------------------------------------------------------------------
-- Refresh: remember the guild, put the names where the pages read them,
-- colours while nothing themed is built yet.
---------------------------------------------------------------------------

local function remember()
    if not ns.db then return end
    local gs = ns.guildState and ns.guildState()
    local st = state()
    if gs == "guild" then
        local g = ns.currentGuildName()
        if g and st.lastGuild ~= g then st.lastGuild = g end
    elseif gs == "none" and st.lastGuild ~= nil then
        st.lastGuild = nil
    end
end

---------------------------------------------------------------------------
-- GF-026-A3: feature names per theme. The 綠皮 words are what the code is
-- written with; tr() puts the current theme's words in their place (the
-- long words first: 臨時黑箱 before 黑箱). Static text tables register once
-- (Themes.register) and are rewritten from their 綠皮 originals on every
-- refresh; text built at run time calls tr() itself. Comments, save keys
-- and message formats keep the 綠皮 words.
---------------------------------------------------------------------------
Th.TERM_ORDER = { "bank", "directory", "bankShort" }
Th.BASE_TERMS = { directory = "職工名冊", bank = "臨時黑箱", bankShort = "黑箱" }

function Th.term(key)
    if english() then
        local t = Th.current().termsEN or Th.BASE_TERMS_EN
        return t[key] or Th.BASE_TERMS_EN[key]
    end
    local t = Th.current().terms or Th.BASE_TERMS
    return t[key] or Th.BASE_TERMS[key]
end

-- Put the theme's words into a text written with the 綠皮 words.
-- GF-070-A: in English the text is translated first (L), then this puts the
-- theme's English words (termsEN) in place of the base English ones; with
-- one neutral English set today that changes nothing. Chinese: as before.
function Th.tr(text, id)
    if type(text) ~= "string" then return text end
    local t = Th.list[id or Th.currentId()] or {}
    local base, terms = Th.BASE_TERMS, t.terms or Th.BASE_TERMS
    if english() then base, terms = Th.BASE_TERMS_EN, t.termsEN or Th.BASE_TERMS_EN end
    for _, key in ipairs(Th.TERM_ORDER) do
        local from, to = base[key], terms[key] or base[key]
        if from ~= to and text:find(from, 1, true) then
            local out, i = {}, 1
            while true do
                local a, b = text:find(from, i, true)
                if not a then break end
                out[#out + 1] = text:sub(i, a - 1); out[#out + 1] = to
                i = b + 1
            end
            out[#out + 1] = text:sub(i)
            text = table.concat(out)
        end
    end
    return text
end

local function hasTerm(s)
    for _, key in ipairs(Th.TERM_ORDER) do
        if s:find(Th.BASE_TERMS[key], 1, true) then return true end
    end
    return false
end

-- Registered strings: { t, k, orig } (the 綠皮 original, kept to rewrite from).
Th.registered = {}
local seenTables = {}
local function collect(t, keys, depth)
    if seenTables[t] or depth > 4 then return end
    seenTables[t] = true
    local function one(k, v)
        if type(v) == "string" then
            if hasTerm(v) then Th.registered[#Th.registered + 1] = { t = t, k = k, orig = v } end
        elseif type(v) == "table" and not keys then
            collect(v, nil, depth + 1)
        end
    end
    if keys then for _, k in ipairs(keys) do one(k, t[k]) end
    else for k, v in pairs(t) do one(k, v) end end
end
-- A text table (and its nested tables), or only keys of it, to follow the
-- theme. Only recorded here (the 綠皮 words stay until Themes.refresh, so a
-- table copied from it at load copies the originals and can register too).
function Th.register(t, keys)
    if type(t) ~= "table" then return end
    if keys then
        -- the same table may give more keys later
        for _, k in ipairs(keys) do
            local v = t[k]
            if type(v) == "string" and hasTerm(v) then Th.registered[#Th.registered + 1] = { t = t, k = k, orig = v } end
        end
    else
        collect(t, nil, 0)
    end
end
-- GF-070-A: translate first, then the theme's words (L is the text itself in Chinese).
local function L(s) return ns.L and ns.L(s) or s end
local function applyTerms(id)
    for _, r in ipairs(Th.registered) do r.t[r.k] = Th.tr(L(r.orig), id) end
    local F = ns.Framework
    if F and F.NAMES then F.NAMES.entry.directory = Th.tr(L(Th.BASE_TERMS.directory), id) end
    local def = F and F.get and F.get("bank")
    if def then
        def.title, def.subTitle, def.short = Th.tr(L("臨時黑箱"), id), Th.tr(L("臨時黑箱"), id), Th.tr(L("黑箱"), id)
    end
end

local function applyText(t, id)
    applyTerms(id)
    local name = english() and (t.supplyNameEN or t.supplyName) or t.supplyName
    local F = ns.Framework
    if F and F.NAMES then F.NAMES.page.supply = name end
    local def = F and F.get and F.get("supply")
    if def then def.title = name end
    local RL = ns.RecipeLink
    if RL and RL.TEXT and ns.Lf then
        -- GF-070-A: one sentence with %s each (was put together around the name)
        RL.TEXT.tip = ns.Lf("到%s徵求這張圖紙（不會自動送出）", name)
        RL.TEXT.off = ns.Lf("手動刊登已關閉（在%s打開「手動刊登」）", name)
    end
end

function Th.refresh()
    remember()
    local id = Th.currentId()
    applyText(Th.list[id], id)
    if Th.colorsApplied ~= id then
        local T = ns.Theme
        if T and T.built then
            -- A themed window exists: its colours stay until a reload.
            -- (nothing applied yet = Theme.lua's own colours, the neutral look)
            Th.reloadNeeded = Th.colorOfDiffers(Th.colorsApplied or "neutral", id)
        else
            Th.applyColors(id)
            Th.reloadNeeded = false
        end
    else
        Th.reloadNeeded = false
    end
    local F = ns.Framework
    if F and F.refreshTitle then pcall(F.refreshTitle) end
    if F and F.placeInfo then pcall(F.placeInfo) end -- (never reads the GF Sync signal)
    if F and F.refreshNav then pcall(F.refreshNav) end
    return id
end

-- Do two themes look different (only the colours count)?
function Th.colorOfDiffers(a, b)
    local T = ns.Theme
    for k in pairs(T and T.C or {}) do
        local x, y = Th.colorOf(a, k), Th.colorOf(b, k)
        if x and y then
            for i = 1, 4 do if x[i] ~= y[i] then return true end end
        end
    end
    return false
end

-- 事務設定「外觀」: "auto" or a theme id, kept for this character only.
function Th.choose(choice)
    if choice ~= Th.AUTO and not Th.list[choice] then return nil end
    if not ns.db then return nil end
    local st = state()
    st.choice = choice ~= Th.AUTO and choice or nil
    return Th.refresh()
end

-- The 外觀 buttons, in order: 自動, 綠皮, 爐石, 中性.
function Th.choices()
    local out = { { id = Th.AUTO, label = Th.label(Th.AUTO) } }
    for _, id in ipairs(Th.ORDER) do out[#out + 1] = { id = id, label = Th.label(id) } end
    return out
end

-- One line for 同步與診斷 and the probe.
function Th.diagText()
    local c = Th.choice()
    local id = Th.currentId()
    local s = "外觀：" .. Th.list[id].label .. "（" .. Th.list[id].name .. "）｜選擇："
        .. (c == Th.AUTO and (Th.AUTO_LABEL .. "，依公會") or Th.list[c].label)
    if Th.reloadNeeded then s = s .. "｜" .. Th.RELOAD_NOTE end
    return s
end

-- GF-026-A3: the no-guild sentences (Core.lua) carry the feature names too.
Th.register(ns.NO_GUILD_TEXT)
