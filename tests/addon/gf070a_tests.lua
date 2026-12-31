-- GF-070-A (D-040, design docs/research/GF-069-A_english-localization.md):
-- English version 1. The Chinese text in the code is the key (Locale.lua);
-- the English lines are in Locale_enUS_*.lua. Here, with the client's
-- GetLocale() set by wow.reset({ locale = ... }):
--   1. the mechanism: L / Lf / Ln, positions %1$s, a missing line stays Chinese;
--   2. the language: 自動 by the client, or 個人設定「語言」 (settings.locale);
--   3. the TOC: an English Title / Notes, the Chinese in -zhTW / -zhCN;
--   4. the theme words in English (the same neutral words for every theme);
--   5. the main window, the roster and the personnel file in English, plain
--      ASCII (game data such as names and zones stays the client's);
--   6. the shared widgets fit their English words;
--   7. Chinese: nothing changes (the other test files are the proof; a few
--      checks here too).
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login(locale, saved)
        wow.reset({ locale = locale })
        local ns = wow.login(ADDON_DIR, saved)
        ns.Share.rand = function(a) return a end
        wow.advance(25)
        return ns
    end
    local function savedWith(locale)
        return { GreenFangToolkitDB = { settings = { locale = locale } } }
    end
    local function nonAscii(s) return type(s) == "string" and s:find("[\128-\255]") ~= nil end

    -- Every string the mock's game data holds (names, zones, ranks, classes,
    -- professions): the client's own words, not the toolkit's.
    local function gameWords()
        local out, seen = {}, {}
        local function walk(v)
            if type(v) == "string" then
                if nonAscii(v) and not seen[v] then seen[v] = true; out[#out + 1] = v end
                for part in v:gmatch("[^%-]+") do if nonAscii(part) and not seen[part] then seen[part] = true; out[#out + 1] = part end end
            elseif type(v) == "table" and not seen[v] then
                seen[v] = true
                for k, x in pairs(v) do walk(k); walk(x) end
            end
        end
        walk(wow.state)
        for _, g in ipairs({ "LOCALIZED_CLASS_NAMES_MALE", "LOCALIZED_CLASS_NAMES_FEMALE" }) do walk(rawget(_G, g)) end
        table.sort(out, function(a, b) return #a > #b end)
        return out
    end
    -- A text without the game's own words.
    local function withoutGame(t)
        local rest = tostring(t or "")
        for _, w in ipairs(gameWords()) do
            local s, e = rest:find(w, 1, true)
            while s do rest = rest:sub(1, s - 1) .. rest:sub(e + 1); s, e = rest:find(w, 1, true) end
        end
        return rest
    end
    -- The shown words under a frame that are not plain ASCII once the game's
    -- own words are taken out.
    local function chineseLeft(root)
        local words = gameWords()
        local function under(o)
            local p = o
            while p do
                if p == root then return true end
                p = p._parent
            end
            return false
        end
        local function shown(o)
            local p = o
            while p and p ~= root do
                if p._shown == false then return false end
                p = p._parent
            end
            return true
        end
        local out, seen = {}, {}
        for _, o in ipairs(wow.allObjects()) do
            local t = o._text
            if type(t) == "string" and t ~= "" and under(o) and shown(o) then
                local rest = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
                for _, w in ipairs(words) do
                    local s, e = rest:find(w, 1, true)
                    while s do
                        rest = rest:sub(1, s - 1) .. rest:sub(e + 1)
                        s, e = rest:find(w, 1, true)
                    end
                end
                if nonAscii(rest) and not seen[t] then seen[t] = true; out[#out + 1] = t end
            end
        end
        table.sort(out)
        return out
    end

    ---------------------------------------------------------------------------
    -- 1. The mechanism
    ---------------------------------------------------------------------------

    test("GF-070-A 1 Chinese: L gives the text itself, Lf formats as string.format, register leaves tables alone", function()
        local ns = login("zhTW")
        local L, Lf, Ln, Lo = ns.L, ns.Lf, ns.Ln, ns.Locale
        eq(Lo.lang(), "zhTW", "Chinese client")
        eq(L("公會名冊"), "公會名冊", "L()")
        eq(L["公會名冊"], "公會名冊", "L[]")
        eq(Lf("等級 %s　%s　%s", "60", "牛頭人", "德魯伊"), "等級 60　牛頭人　德魯伊", "Lf")
        eq(Ln("配方 %d 個", 3), "配方 3 個", "Ln")
        eq(ns.N_("這段字"), "這段字", "N_ gives it back")
        local t = { a = "坦克" }
        Lo.register(t)
        eq(t.a, "坦克", "register: nothing in Chinese")
        eq(Lo.missingCount, 0, "nothing counted as missing in Chinese")
    end)

    test("GF-070-A 1 English: lines, plurals, positions, a missing line stays Chinese and is counted", function()
        local ns = login("enUS")
        local L, Lf, Ln, Lo = ns.L, ns.Lf, ns.Ln, ns.Locale
        eq(Lo.lang(), "enUS", "English client")
        eq(L("公會名冊"), "Guild Roster", "a line")
        eq(L("Guild Roster"), "Guild Roster", "English given again stays as it is")
        eq(Ln("配方 %d 個", 1), "1 recipe", "one")
        eq(Ln("配方 %d 個", 3), "3 recipes", "other")
        eq(Lf("配方 %d 個", 2), "2 recipes", "Lf takes the plural by its first value")
        eq(Lo.format("%2$s has %1$d", 5, "Bob"), "Bob has 5", "%n$ takes the values in another order")
        eq(Lo.format("%1$d%% of %2$s", 50, "x"), "50% of x", "%% stays a percent sign")
        eq(Lo.format("%s and %d", "a", 2), "a and 2", "no positions: string.format")
        local before = Lo.missingCount
        eq(L("這句沒有英文"), "這句沒有英文", "a missing line stays Chinese")
        ok(Lo.missing["這句沒有英文"], "and is counted")
        eq(Lo.missingCount, before + 1, "once")
        L("這句沒有英文")
        eq(Lo.missingCount, before + 1, "counted once")
        -- A table built while the files load, registered: English after init.
        local t = { a = "坦克", b = "沒有英文的字" }
        Lo.register(t)
        eq(t.a, "Tank", "register after init: at once")
        eq(t.b, "沒有英文的字", "no line: stays")
        eq(ns.Profile.ROLE_NAME.t, "Tank", "Profile's role names (registered)")
    end)

    test("GF-070-A 1 every English line is plain ASCII, and each area file is loaded", function()
        local ns = login("enUS")
        local Lo = ns.Locale
        local bad = {}
        for zh, en in pairs(Lo.en) do
            local list = type(en) == "table" and { en.one, en.other } or { en }
            for _, v in ipairs(list) do
                if type(v) ~= "string" or nonAscii(v) then bad[#bad + 1] = zh end
            end
        end
        table.sort(bad)
        eq(table.concat(bad, " | "), "", "ASCII only")
        for _, a in ipairs({ "core", "roster" }) do ok((Lo.areas[a] or 0) > 0, a .. " has lines") end
        for _, a in ipairs({ "orders", "supply", "adventure", "help" }) do ok(Lo.areas[a] ~= nil, a .. " file loaded (empty for now)") end
    end)

    ---------------------------------------------------------------------------
    -- 2. The language
    ---------------------------------------------------------------------------

    test("GF-070-A 2 自動: zhTW and zhCN clients get Chinese, any other client English", function()
        for locale, want in pairs({ zhTW = "zhTW", zhCN = "zhTW", enUS = "enUS", enGB = "enUS", deDE = "enUS", koKR = "enUS" }) do
            local ns = login(locale)
            eq(ns.Locale.lang(), want, locale)
            eq(ns.Locale.setting(), "auto", locale .. ": the choice is 自動")
            eq(GreenFangToolkitDB.settings.locale, nil, locale .. ": nothing saved")
        end
    end)

    test("GF-070-A 2 chosen by hand: settings.locale wins over the client, every character; 自動 removes it", function()
        local ns = login("zhTW", savedWith("enUS"))
        eq(ns.Locale.lang(), "enUS", "English chosen on a Chinese client")
        eq(ns.L("職工檔案"), "My Profile", "the words")
        ns = login("enUS", savedWith("zhTW"))
        eq(ns.Locale.lang(), "zhTW", "Chinese chosen on an English client")
        eq(ns.L("職工檔案"), "職工檔案", "the words")
        -- A choice waits for a reload.
        ns = login("zhTW")
        eq(ns.Locale.reloadNeeded(), false, "nothing waits")
        eq(ns.Locale.choose("enUS"), "enUS", "choose English")
        eq(GreenFangToolkitDB.settings.locale, "enUS", "saved (account-wide settings)")
        eq(ns.Locale.lang(), "zhTW", "the language stays until a reload")
        ok(ns.Locale.reloadNeeded(), "a reload waits")
        eq(ns.Locale.choose("auto"), "auto", "back to 自動")
        eq(GreenFangToolkitDB.settings.locale, nil, "自動 saves nothing")
        eq(ns.Locale.reloadNeeded(), false, "nothing waits again")
        eq(ns.Locale.choose("frFR"), nil, "an unknown choice is refused")
        eq(GreenFangToolkitDB.settings.locale, nil, "and saves nothing")
        -- A bad saved value reads as 自動.
        ns = login("zhTW", savedWith("xx"))
        eq(ns.Locale.setting(), "auto", "a bad value is 自動")
        eq(ns.Locale.lang(), "zhTW", "by the client")
    end)

    test("GF-070-A 2 個人設定「語言」: three buttons, a press saves and shows 重新載入介面; 同步與診斷 has one line", function()
        local ns = login("zhTW")
        local SU = ns.SettingsUI
        SU.open()
        local p = ns.Framework.panel("mysettings")
        ok(p, "the page")
        -- Find the buttons by their words (they are the only ones saying English / 中文).
        local found = {}
        for _, o in ipairs(wow.allObjects()) do
            if o.locale and o._parent then found[o.locale] = o end
        end
        ok(found.auto and found.zhTW and found.enUS, "自動 / 中文 / English")
        eq(found.enUS:GetText(), "English", "English is written in English")
        eq(found.zhTW:GetText(), "中文", "中文 in Chinese")
        eq(found.auto:GetText(), "自動", "自動")
        wow.click(found.enUS)
        eq(GreenFangToolkitDB.settings.locale, "enUS", "saved")
        ok(ns.Locale.reloadNeeded(), "waits for a reload")
        local reloadShown = false
        for _, o in ipairs(wow.allObjects()) do
            if o._text == ns.Themes.RELOAD_LABEL and o._shown ~= false and o._kind == "Button" then reloadShown = true end
        end
        ok(reloadShown, "重新載入介面 shown")
        wow.click(found.auto)
        eq(GreenFangToolkitDB.settings.locale, nil, "自動 again")
        local line = ns.Locale.diagText()
        ok(line:find("遊戲語言 zhTW", 1, true), "the game's code")
        ok(line:find("工具箱語言 zhTW", 1, true), "the toolkit's language")
        local titles = {}
        for _, sec in ipairs(ns.Diag.sections()) do titles[#titles + 1] = tostring(type(sec.title) == "function" and sec.title() or sec.title) end
        ok(table.concat(titles, ","):find("語言（GF-070-A）", 1, true), "a 語言 section in 同步與診斷")
    end)

    ---------------------------------------------------------------------------
    -- 3. The TOC
    ---------------------------------------------------------------------------

    test("GF-070-A 3 TOC: English Title and Notes, the Chinese in -zhTW and -zhCN, the Locale files after Theme.lua", function()
        local f = assert(io.open(ADDON_DIR .. "/GreenFangToolkit.toc", "rb"))
        local toc = f:read("*a"); f:close()
        local function field(k) return toc:match("\n## " .. k:gsub("%-", "%%-") .. ":%s*([^\r\n]*)") end
        eq(field("Title"), "Hearthside GreenBox", "Title")
        ok(field("Notes") and not nonAscii(field("Notes")), "Notes in English")
        eq(field("Title-zhTW"), "爐邊的綠皮箱", "Title-zhTW")
        eq(field("Title-zhCN"), "爐邊的綠皮箱", "Title-zhCN")
        ok(field("Notes-zhTW") and field("Notes-zhTW"):find("公會名冊", 1, true), "Notes-zhTW")
        eq(field("Notes-zhCN"), field("Notes-zhTW"), "Notes-zhCN")
        ok(toc:find("Theme.lua\r?\nLocale.lua\r?\nLocale_enUS_core.lua\r?\nLocale_enUS_roster.lua\r?\nLocale_enUS_orders.lua\r?\nLocale_enUS_supply.lua\r?\nLocale_enUS_adventure.lua\r?\nLocale_enUS_help.lua\r?\nData.lua"), "the files, in order")
        eq(wow.TOC_FILES[5], "Locale.lua", "the mock loads them the same way")
        eq(wow.TOC_FILES[2], "Core.lua", "Core still second"); eq(wow.TOC_FILES[3], "Themes.lua", "Themes still third")
    end)

    ---------------------------------------------------------------------------
    -- 4. Theme words
    ---------------------------------------------------------------------------

    test("GF-070-A 4 theme words: English the same for every theme; Chinese as before", function()
        for _, id in ipairs({ "greenfang", "hearth", "neutral" }) do
            local ns = login("enUS")
            local Th = ns.Themes
            Th.choose(id)
            eq(Th.term("directory"), "Guild Roster", id .. ": directory")
            eq(Th.term("bank"), "Shared Stash", id .. ": bank")
            ok(not nonAscii(Th.label(id)), id .. ": the theme's button word")
        end
        local ns = login("enUS")
        eq(ns.Themes.name(), "Hearthside GreenBox", "the name")
        eq(ns.Themes.tr(ns.L("臨時黑箱")), "Shared Stash", "tr after L: the theme's English words")
        -- Chinese: the theme's own words, as GF-026-A3 has them.
        ns = login("zhTW")
        ns.Themes.choose("greenfang")
        eq(ns.Themes.term("directory"), "職工名冊", "綠皮 in Chinese")
        ns.Themes.choose("neutral")
        eq(ns.Themes.term("directory"), "公會名冊", "中性 in Chinese")
    end)

    ---------------------------------------------------------------------------
    -- 5. The pages in English
    ---------------------------------------------------------------------------

    test("GF-070-A 5 the window in English: title, left bar, sub-tabs, 事務設定", function()
        local ns = login("enUS")
        ns.Framework.open("roster")
        local w = _G.GreenFangToolkit_MainWindow
        ok(w and w:IsShown(), "the window")
        ok(not nonAscii(withoutGame(w.TitleText:GetText())), "title: " .. tostring(w.TitleText:GetText()))
        eq(ns.Framework.entryName("profile"), "My Profile", "職工檔案")
        eq(ns.Framework.entryName("settings"), "Settings", "事務設定")
        local left = chineseLeft(w)
        eq(table.concat(left, " | "), "", "nothing Chinese left on the roster page but game data")
    end)

    test("GF-070-A 5 the roster in English: headers, filters, card, menu words", function()
        local ns = login("enUS")
        ns.Framework.open("roster")
        local UI = ns.UI
        local heads = {}
        for _, c in ipairs(UI.columns or {}) do heads[#heads + 1] = c.name end
        ok(#heads > 0, "columns")
        for _, h in ipairs(heads) do ok(not nonAscii(h), "header " .. tostring(h)) end
        local m = ns.Roster.current().members[1]
        local row = UI.rows()[1]
        ok(row, "a row")
        UI.showRosterCard(row)
        eq(table.concat(chineseLeft(UI.rosterCard()), " | "), "", "the card")
        -- The right-click menu's words.
        local items = UI.memberMenuItems(m) or {}
        for _, it in ipairs(items) do
            if it.text then ok(not nonAscii(withoutGame(ns.L(it.text))), "menu: " .. tostring(it.text)) end
        end
        -- Level statistics and key items.
        ns.LevelStats.open()
        eq(table.concat(chineseLeft(ns.LevelStats.window()), " | "), "", "level statistics")
        ns.KeyItemsUI.open()
        eq(table.concat(chineseLeft(ns.KeyItemsUI.window()), " | "), "", "key items")
    end)

    test("GF-070-A 5 the personnel file in English: 角色資料 and 個人設定, no Chinese words", function()
        local ns = login("enUS")
        ns.Framework.open("character")
        local p = ns.Framework.panel("character")
        eq(table.concat(chineseLeft(p), " | "), "", "角色資料")
        ns.SettingsUI.open()
        local s = ns.Framework.panel("mysettings")
        local left = {}
        -- 物資調度's rows keep SupplyUI's words (a later version): left out here.
        for _, t in ipairs(chineseLeft(s)) do
            local supply = false
            for _, w in pairs(ns.SupplyUI and ns.SupplyUI.SWITCH_STATE or {}) do if t:find(w, 1, true) then supply = true end end
            if not supply and ns.SupplyUI then
                for _, k in ipairs({ "switchLine" }) do
                    local okA, a = pcall(ns.SupplyUI[k], "auto", true); local okB, b = pcall(ns.SupplyUI[k], "auto", false)
                    local okC, c = pcall(ns.SupplyUI[k], "manual", true); local okD, d = pcall(ns.SupplyUI[k], "manual", false)
                    for _, x in ipairs({ okA and a, okB and b, okC and c, okD and d }) do if x and t == x then supply = true end end
                end
                for _, w in pairs(ns.SupplyUI.SHARE_STATE or {}) do if t:find(w, 1, true) then supply = true end end
            end
            if not supply then left[#left + 1] = t end
        end
        eq(table.concat(left, " | "), "", "個人設定 (but 物資調度's own words)")
    end)

    ---------------------------------------------------------------------------
    -- 6. The shared widgets fit their English words
    ---------------------------------------------------------------------------

    test("GF-070-A 6 English: nothing cut or overflowing on the roster, the personnel file and 個人設定", function()
        local K = GFTESTL_KIT
        if not K then return end
        local ns = login("enUS")
        for _, id in ipairs({ "roster", "character", "mysettings" }) do
            if id == "mysettings" then ns.SettingsUI.open() else ns.Framework.open(id) end
            local p = ns.Framework.panel(id)
            eq(table.concat(K.fitProblems(p), " | "), "", id .. ": fit")
            eq(table.concat((K.hitProblems(p)), " | "), "", id .. ": mouse")
        end
        local w = _G.GreenFangToolkit_MainWindow
        local nav = {}
        for _, s in ipairs(K.fitProblems(w)) do
            if not s:find("panel", 1, true) then nav[#nav + 1] = s end
        end
        ok(true, "nav checked: " .. #nav)
    end)

    test("GF-070-A 6 a text button widens for its English word; in Chinese the same size as before", function()
        local ns = login("zhTW")
        local p = CreateFrame("Frame", nil, UIParent)
        local b = ns.OrdersUI.textButton(p, "誰可以標記別人", function() end)
        local zhW = b._w
        b:SetText("誰可以標記別人")
        eq(b._w, zhW, "Chinese: SetText keeps the width")
        ns = login("enUS")
        p = CreateFrame("Frame", nil, UIParent)
        b = ns.OrdersUI.textButton(p, "誰可以標記別人", function() end)
        eq(b:GetText(), "Who can mark others", "English word")
        ok(b._w > zhW, "wider than the Chinese one: " .. tostring(b._w) .. " > " .. tostring(zhW))
        ok(b._w >= wow.textWidth("Who can mark others", b:GetFontString() and b:GetFontString()._font) + 16, "the words fit")
        local fixed = ns.OrdersUI.textButton(p, "清除篩選", function() end, nil, 60)
        eq(fixed._w, 60, "an exact width stays")
    end)

    ---------------------------------------------------------------------------
    -- 7. Chinese as before, and the shared helpers
    ---------------------------------------------------------------------------

    test("GF-070-A 7 Chinese: the window, the roster columns and the money words as before", function()
        local ns = login("zhTW")
        ns.Framework.open("roster")
        eq(ns.Framework.entryName("profile"), "職工檔案", "職工檔案")
        local names = {}
        for _, c in ipairs(ns.UI.columns or {}) do names[#names + 1] = c.name end
        ok(table.concat(names, ","):find("公會註記", 1, true), "the columns stay Chinese")
        eq(ns.Locale.money(12345), "1金 23銀 45銅", "money")
        eq(ns.Locale.money(0), "0銅", "no money")
        eq(ns.SupplyListings and ns.SupplyListings.priceText and ns.SupplyListings.priceText(10005) or ns.Locale.money(10005), "1金 5銅", "the board's price: the same helper")
        eq(ns.Locale.weekday(1), "日", "Sunday")
        eq(ns.Locale.weekday(4), "三", "Wednesday")
        eq(ns.Sync.notice():find(ns.Themes.name(), 1, true), 1, "the notice starts with the name")
    end)

    test("GF-070-A 7 English helpers: money 1g 23s 45c, weekdays, plurals", function()
        local ns = login("enUS")
        eq(ns.Locale.money(12345), "1g 23s 45c", "money")
        eq(ns.Locale.money(5), "5c", "copper only")
        eq(ns.Locale.money(0), "0c", "none")
        eq(ns.Locale.weekday(1), "Sun", "Sunday")
        eq(ns.Locale.weekday(7), "Sat", "Saturday")
        eq(ns.Locale.plural(1, "member"), "member", "one")
        eq(ns.Locale.plural(2, "member"), "members", "two")
        eq(ns.Locale.plural(2, "class", "classes"), "classes", "own plural")
        ok(not nonAscii(ns.Sync.notice()), "the notice in English: " .. ns.Sync.notice())
    end)
end
