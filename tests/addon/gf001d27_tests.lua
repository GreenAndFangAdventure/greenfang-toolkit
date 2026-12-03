-- GF-001-D27 (owner 2026-12-03, 0.16.41: 治療藥水 showed 「拍賣場價 80 銅（3
-- 分鐘前掃描）」 while the auction house had one at 2 銀; the 7-day median
-- could not follow today's rise; owner: 「提供今日價格與近七日最低價格給參考」):
-- the 行情 shows 「今日 X（…）｜近 7 日最低 Y」; Prices.marketSummary is the pure
-- read behind it; the estimate keeps the median (Prices.priceOf); the line
-- never runs past the form (the brackets go, the tooltip keeps them).
-- Offline only; not checked in the Forever client. Made-up item IDs and data.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local RECIPE, PRODUCT, ORE, STONE = 2660, 2862, 2770, 2835

    local function login()
        wow.reset({})
        local ns = wow.login(ADDON_DIR)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        C_Item = { GetItemCount = function() return 0 end, GetItemNameByID = function(id) return "物品" .. id end }
        ns.Prices.storeReagents(RECIPE, { output = PRODUCT, yield = 1, list = { { id = ORE, n = 3 }, { id = STONE, n = 2 } } })
        return ns
    end
    local function form(ns)
        local U = ns.OrdersUI
        U.openOrder({ recipe = RECIPE, skill = 164, crafters = {} })
        return U, _G[U.POPUP_NAME]
    end
    local function tipText()
        local out = {}
        for _, l in ipairs(GameTooltip._lines or {}) do out[#out + 1] = tostring(l.text) end
        return table.concat(out, "\n")
    end
    local function has(s, sub) return tostring(s):find(sub, 1, true) ~= nil end
    -- Shared prices (other reporters): { [id] = { [day] = { [token] = copper } } }.
    local function shared(ns, map) ns.Prices.shared = function() return map end end
    -- My own full scan, `ago` seconds ago, on this realm.
    local function scannedAgo(ns, ago)
        ns.Prices.db().scan.last = { at = ns.Share.serverNow() - ago, rk = ns.Prices.homeKey() }
    end

    test("GF-001-D27 1 the owner's case: today 2 銀 and 7-day low 69 銅; the median stays for the estimate", function()
        local ns = login()
        local P = ns.Prices
        local rk, today = P.homeKey(), P.today()
        for i, v in ipairs({ 75, 100, 80, 69 }) do P.record(rk, PRODUCT, v, 1, today - 5 + i) end
        P.record(rk, PRODUCT, 200, 1, today)
        scannedAgo(ns, 180)
        local s = P.marketSummary(rk, PRODUCT)
        eq(s.today, 200, "today")
        eq(s.low7, 69, "the lowest of 7 days")
        eq(s.low7Day, today - 1, "yesterday's")
        ok(s.todayAge and s.todayAge.at, "today's is my full scan (minutes)")
        ok(not s.grey, "not old")
        eq(P.reference(rk, PRODUCT).price, 80, "the reference (median) is unchanged")
        eq(P.priceOf(PRODUCT, rk).price, 80, "the estimate still uses the median")
        local U, f = form(ns)
        eq(f.market._text, "今日 " .. U.money(200) .. "（3 分鐘前掃描）｜近 7 日最低 " .. U.money(69), "the line")
        eq(f.marketSource, "scan", "scan")
        local c = f.market._color
        eq(c[1] .. "," .. c[2] .. "," .. c[3], "1,1,1", "white")
        f.marketIcon._scripts.OnEnter(f.marketIcon)
        local tip = tipText()
        ok(has(tip, "今日：" .. U.money(200) .. "（3 分鐘前掃描）"), tip)
        ok(has(tip, "近 7 日最低：" .. U.money(69) .. "（1 天前掃描）"), tip)
        ok(has(tip, "近 7 日最低"), "the hint explains the two numbers")
        C_Item = nil
    end)

    test("GF-001-D27 2 nothing today: 「今日 無」, never empty; the low and its age are still there", function()
        local ns = login()
        local P = ns.Prices
        local rk, today = P.homeKey(), P.today()
        P.record(rk, PRODUCT, 90, 1, today - 2)
        P.record(rk, PRODUCT, 70, 1, today - 1)
        local s = P.marketSummary(rk, PRODUCT)
        eq(s.today, nil, "no today")
        eq(s.low7, 70, "low")
        local U, f = form(ns)
        eq(f.market._text, "今日 無｜近 7 日最低 " .. U.money(70), "the line")
        f.marketIcon._scripts.OnEnter(f.marketIcon)
        local tip = tipText()
        ok(has(tip, U.TEXT.marketNoTodayTip), tip)
        ok(has(tip, "近 7 日最低：" .. U.money(70) .. "（1 天前掃描）"), tip)
        C_Item = nil
    end)

    test("GF-001-D27 3 only shared prices: today from two guild members, 「會友分享」; the low is the lowest day", function()
        local ns = login()
        local P = ns.Prices
        local rk, today = P.homeKey(), P.today()
        shared(ns, { [PRODUCT] = {
            [today] = { tA = 210, tB = 190 },
            [today - 3] = { tA = 60, tB = 64 },
            [today - 8] = { tA = 10, tB = 10 }, -- outside the 7 days
        } })
        local s = P.marketSummary(rk, PRODUCT)
        eq(s.today, 200, "today: the two reporters' median")
        eq(s.low7, 62, "low: 3 days ago (the 8-day-old one is out)")
        ok(s.todayAge and not s.todayAge.own and not s.todayAge.at, "shared, no minutes")
        local U, f = form(ns)
        eq(f.market._text, "今日 " .. U.money(200) .. "（會友分享）｜近 7 日最低 " .. U.money(62), "the line")
        f.marketIcon._scripts.OnEnter(f.marketIcon)
        ok(has(tipText(), "近 7 日最低：" .. U.money(62) .. "（3 天前，會友分享）"), tipText())
        -- My own scan today, no full-scan time (a quiet lookup): 「今天掃描」.
        P.record(rk, PRODUCT, 180, 1, today)
        U.drawPopup()
        ok(has(f.market._text, "（今天掃描）"), f.market._text)
        C_Item = nil
    end)

    test("GF-001-D27 4 one reporter only: marked as before, never in the two numbers", function()
        local ns = login()
        local P = ns.Prices
        local rk, today = P.homeKey(), P.today()
        shared(ns, { [PRODUCT] = { [today - 1] = { tA = 500 } } })
        local s = P.marketSummary(rk, PRODUCT)
        ok(s and s.single and s.single.price == 500, "single")
        eq(s.low7, nil, "no low from one reporter")
        eq(s.today, nil, "no today")
        local U, f = form(ns)
        eq(f.marketSource, "single", "single")
        ok(has(f.market._text, U.TEXT.marketSingle), f.market._text)
        ok(not has(f.market._text, "近 7 日最低"), "no two numbers")
        -- One reporter today next to a 2-reporter day: today stays 「無」.
        shared(ns, { [PRODUCT] = { [today] = { tA = 500 }, [today - 2] = { tA = 80, tB = 84 } } })
        s = P.marketSummary(rk, PRODUCT)
        eq(s.today, nil, "a single report is not today's price")
        eq(s.low7, 82, "low")
        U.drawPopup()
        eq(f.market._text, "今日 無｜近 7 日最低 " .. U.money(82), "the line")
        -- Nothing at all: the old words.
        shared(ns, {})
        eq(P.marketSummary(rk, PRODUCT), nil, "nothing known")
        U.drawPopup()
        eq(f.market._text, U.TEXT.noMarket, "no market")
        C_Item = nil
    end)

    test("GF-001-D27 5 old: nothing today and the newest 3+ days ago warns; a price today never does", function()
        local ns = login()
        local P = ns.Prices
        local rk, today = P.homeKey(), P.today()
        P.record(rk, PRODUCT, 70, 1, today - 4)
        local s = P.marketSummary(rk, PRODUCT)
        ok(s.grey, "old")
        local U, f = form(ns)
        local c, w = f.market._color, ns.COLOR.warn
        eq(c[1] .. "," .. c[2] .. "," .. c[3], w[1] .. "," .. w[2] .. "," .. w[3], "warning colour")
        f.marketIcon._scripts.OnEnter(f.marketIcon)
        ok(has(tipText(), U.TEXT.marketOldTip), tipText())
        -- Two days old: not yet.
        P.record(rk, PRODUCT, 75, 1, today - 2)
        ok(not P.marketSummary(rk, PRODUCT).grey, "two days: not old")
        -- Today's price: never old, even when the low is 6 days old.
        P.record(rk, PRODUCT, 10, 1, today - 6)
        P.record(rk, PRODUCT, 99, 1, today)
        s = P.marketSummary(rk, PRODUCT)
        ok(not s.grey, "today: not old")
        eq(s.low7, 10, "low 6 days ago")
        ok(s.low7Age and s.low7Age.old, "the low itself is old (said in the tooltip's age)")
        U.drawPopup()
        c = f.market._color
        eq(c[1] .. "," .. c[2] .. "," .. c[3], "1,1,1", "white")
        C_Item = nil
    end)

    test("GF-001-D27 6 layout: the longest line fits the form; too long drops the brackets, the tooltip keeps them", function()
        local ns = login()
        local P = ns.Prices
        local rk, today = P.homeKey(), P.today()
        local BIG = 99999999 -- 9999 金 99 銀 99 銅
        P.record(rk, PRODUCT, BIG - 1, 1, today - 1)
        P.record(rk, PRODUCT, BIG, 1, today)
        scannedAgo(ns, 59 * 60)
        local U, f = form(ns)
        local room = U.marketRoom()
        ok(room > 200, "room " .. room)
        local x = f.controlX + ns.labelWidth(U.TEXT.marketLabel .. "：") + 2 + 4
        ok(x + ns.labelWidth(f.market._text) <= U.POPUP_W - 20, "inside the form: " .. (x + ns.labelWidth(f.market._text)))
        ok(f.market._points[1][2] == f.marketIcon, "still after 「拍賣場價：」")
        ok(not f.scanLink:IsShown(), "no scan link beside it")
        -- Whatever fits: full; else short. The tooltip has the full words either way.
        local parts = U.marketParts(PRODUCT)
        if ns.labelWidth(parts.line) <= room then eq(f.market._text, parts.line, "full")
        else eq(f.market._text, parts.short, "short") end
        f.marketIcon._scripts.OnEnter(f.marketIcon)
        ok(has(tipText(), "（59 分鐘前掃描）"), tipText())
        -- A narrow room (unit): the brackets go, nothing is cut inside a word.
        local text = U.marketText(PRODUCT, ns.labelWidth(parts.short))
        eq(text, parts.short, "short when narrow")
        eq(select(1, U.marketText(PRODUCT, 2000)), parts.line, "full when wide")
        -- 「今日 無」 with the biggest low fits as well.
        P.items(rk)[PRODUCT] = nil
        P.record(rk, PRODUCT, BIG, 1, today - 2)
        U.drawPopup()
        ok(x + ns.labelWidth(f.market._text) <= U.POPUP_W - 20, "no today: inside the form")
        C_Item = nil
    end)

    test("GF-001-D27 7 a price addon still comes first; our two numbers go to the tooltip", function()
        local ns = login()
        local P = ns.Prices
        local rk, today = P.homeKey(), P.today()
        P.record(rk, PRODUCT, 70, 1, today - 1)
        P.record(rk, PRODUCT, 200, 1, today)
        P.pluginPrice = function(id) if id == PRODUCT then return 12345, "TSM" end end
        local U, f = form(ns)
        eq(f.market._text, U.money(12345) .. "（" .. U.TEXT.marketAddon .. "）", "the addon's price")
        eq(f.marketSource, "addon", "addon")
        f.marketIcon._scripts.OnEnter(f.marketIcon)
        ok(has(tipText(), "今日：" .. U.money(200)), tipText())
        ok(has(tipText(), "近 7 日最低：" .. U.money(70)), tipText())
        C_Item = nil
    end)

    test("GF-001-D27 8 材料: the material's tooltip shows the same two numbers; its 價格 line is unchanged", function()
        local ns = login()
        local P = ns.Prices
        local rk, today = P.homeKey(), P.today()
        P.record(rk, ORE, 90, 1, today - 3)
        P.record(rk, ORE, 120, 1, today)
        local U, f = form(ns)
        local oreRow
        for _, r in ipairs(f.matRows) do if r.id == ORE then oreRow = r end end
        ok(oreRow, "the row")
        oreRow.icon._scripts.OnEnter(oreRow.icon)
        local tip = tipText()
        ok(has(tip, "價格：拍賣場，今天掃描"), tip)
        ok(has(tip, "行情：今日 " .. U.money(120) .. "｜近 7 日最低 " .. U.money(90)), tip)
        C_Item = nil
    end)
end
