-- GF-UI-AC (owner 2026-12-02, small polish after 0.16.39): the words follow
-- the code. 說明 for 付款 says GF-019-B's click on 未付款 (製作中 too) and
-- 已付款 to put it back; 推薦 (GF-006-K) gets a line on the 委託 流程 card,
-- 說明 entries for the 推薦 button on a 成交 row and the 職工檔案 推薦 line;
-- 同步與診斷 shows Recommend.diagText(). Layout, fit and mouse by GF-TEST-L's
-- checks (GFTESTL_KIT), so this file loads after gftestl_tests.lua. Made-up
-- names and GUIDs; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B = "0000-0000000A", "0000-0000000B"
    local function has(s, sub) return tostring(s or ""):find(sub, 1, true) ~= nil end
    local function plain(t)
        return (tostring(t or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end

    local function login(opts)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR)
        ns.Orders.resetSession()
        return ns
    end
    local function peer(ns, a, g, v, led)
        wow.state.now = wow.state.now + 1
        if led then return ns.Orders.ledger:offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v) end
        return ns.Share.offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    -- I (甲) ordered from 乙 and closed it; 乙's ledger halves and 乙's CR record (as gf006k).
    local function closedWithB(ns, id)
        local O = ns.Orders
        local t = O.now()
        local list = O.listOf(A, "W")
        list[#list + 1] = { id = id, src = "g", ver = 1, cr = t - 7200, rc = 2660, it = 2862, sk = 164, q = 1, cf = B,
            pr = 5000, fe = 5000, st = "d", sa = t - 60, pd = "1" }
        O.ledger:put("W", O.encodeList(list))
        local jl = O.listOf(B, "J")
        jl[#jl + 1] = { id = id, cu = A, st = "d", ac = t - 3600, dt = t - 600, sa = t - 600, pd = "1" }
        peer(ns, B, "J", O.encodeList(jl), true)
        O.maintain()
        local entries = {}
        for _, x in ipairs(ns.Recommend.own().log) do
            entries[#entries + 1] = { id = x.id, other = A, role = "c", dealt = x.dealt }
        end
        peer(ns, B, "CR", ns.Recommend.encode({ entries = entries }))
        return O.get(id)
    end
    local function window(ns) return _G[ns.Framework.WINDOW_NAME] end
    local function overlaps(a, b) return a.l < b.r and b.l < a.r and a.b < b.t and b.b < a.t end

    -- 說明 on the main window: the boxes shown, by key (rects by GFTESTL_KIT).
    local function helpBoxes(ns)
        local H = ns.Help
        local rectOf = H.rectOf
        H.rectOf = function(o) return GFTESTL_KIT.rectOf(o) end
        local out, list = {}, {}
        local okRun, err = pcall(function()
            ok(H.start(window(ns)), "說明 starts")
            for _, b in ipairs(H.active.overlay.boxes) do
                if b:IsShown() then out[b.gfKey] = b.gfRect; list[#list + 1] = b end
            end
            for i, b in ipairs(list) do
                for j = i + 1, #list do
                    ok(not overlaps(b.gfRect, list[j].gfRect), b.gfKey .. " / " .. list[j].gfKey .. " overlap")
                end
            end
            H.stop()
        end)
        H.rectOf = rectOf
        if not okRun then error(err, 0) end
        return out
    end

    test("gfuiac GF-UI-AC 1 說明 付款 says GF-019-B: click 未付款 (製作中 too) to mark paid, 已付款 to put it back; one or two sentences", function()
        local ns = login()
        local H, U = ns.Help, ns.OrdersUI
        local t = H.TEXT.orders_pay
        ok(t and t[1] == "付款", "the name")
        ok(has(t[2], "「" .. U.PAY_TEXT.unpaid .. "」") and has(t[2], "製作中"), "click 未付款, 製作中 too: " .. t[2])
        ok(has(t[2], "「" .. U.PAY_TEXT.paid .. "」") and has(t[2], "改回"), "已付款 puts it back")
        ok(has(t[2], U.PAY_TEXT.waiting), "待付款 still said")
        local _, stops = t[2]:gsub("。", "")
        ok(stops >= 1 and stops <= 2, "one or two sentences")
        -- The code agrees: the crafter's 製作中 unpaid order takes the click; a paid one the crafter wrote goes back.
        local O = ns.Orders
        local me = "me"
        eq(O.payAction({ state = "making", crafter = me, customer = "x", fee = 5000, price = 5000 }, me), "paid", "製作中 未付款 = 記成已收款")
        eq(O.payAction({ state = "deal", crafter = me, customer = "x", fee = 5000, price = 5000, paid = true, paidBy = "crafter" }, me), "unpaid", "已付款 = 改回")
    end)

    test("gfuiac GF-UI-AC 2 推薦 on the 委託 流程 card: one 【手動】 line, the days from Recommend.GIVE_DAYS, fits the card", function()
        local ns = login()
        local R, W = ns.Recommend, ns.Widgets
        local found
        for _, e in ipairs(ns.FlowText.lines("orders")) do
            if e.text and has(e.text, "「" .. R.BUTTON.recommend .. "」") then found = e end
        end
        ok(found, "a 推薦 line")
        eq(found and found.tag, "manual", "【手動】")
        ok(found and has(found.text, R.GIVE_DAYS .. " 天內") and has(found.text, "撤回"), "30 days, can be taken back")
        local textW = W.stepTextWidth() - 16 - W.STEP_TAG_W
        ok(found and ns.labelWidth(found.text) <= textW, "fits (" .. (found and ns.labelWidth(found.text) or -1) .. " <= " .. textW .. ")")
        local was = R.GIVE_DAYS
        R.GIVE_DAYS = 21
        local again
        for _, e in ipairs(ns.FlowText.lines("orders")) do if e.text and has(e.text, "「" .. R.BUTTON.recommend .. "」") then again = e.text end end
        R.GIVE_DAYS = was
        ok(has(again, "21 天內"), "the constant moves the card: " .. tostring(again))
        -- The card as drawn: no overlap, nothing cut, the X takes its click.
        local K = GFTESTL_KIT
        ns.Framework.open("orders")
        wow.click(ns.Framework.flowButton())
        local f = ns.FlowText.card("orders")
        f._gfTheme = ns.Theme.FONT.button
        local maxOff = W.stepMaxOffset(f.list)
        for _, off in ipairs({ 0, maxOff }) do
            f.bar.scrollTo(off)
            eq(table.concat(K.layoutProblems(f), " | "), "", "no overlap at " .. off)
            eq(table.concat(K.fitProblems(f), " | "), "", "nothing cut at " .. off)
            eq(table.concat((K.hitProblems(f)), " | "), "", "mouse at " .. off)
        end
        -- The guide's 流程 table has the same row.
        local h = assert(io.open(ADDON_DIR .. "/../../docs/guide/guide.md", "rb")); local g = h:read("*a"); h:close()
        -- 2026-12-02: the guide was shortened (owner: too heavy); the 流程 tables are gone, the days sentence stays.
        ok(g:find("成交後 " .. R.GIVE_DAYS .. " 天內", 1, true) and g:find("推薦", 1, true), "guide.md says the 推薦 days")
    end)

    test("gfuiac GF-UI-AC 3 說明 on 製作委託 frames the 推薦 button of a 成交 row; on 職工檔案 the 推薦 line; nothing overlaps", function()
        local ns = login()
        local H = ns.Help
        for _, k in ipairs({ "orders_rec", "prof_rec" }) do
            local t = H.TEXT[k]
            ok(t and t[1] == "推薦" and t[2] ~= "", k .. ": words")
            local _, stops = tostring(t and t[2] or ""):gsub("。", "")
            ok(stops >= 1 and stops <= 2, k .. ": one or two sentences")
        end
        ok(has(H.TEXT.orders_rec[2], "30 天內") and has(H.TEXT.orders_rec[2], "已推薦"), "orders_rec: 30 days, 已推薦 takes it back")
        ok(has(H.TEXT.prof_rec[2], "明細") and has(H.TEXT.prof_rec[2], "不參加評價"), "prof_rec: 明細, 不參加評價")
        closedWithB(ns, "ac.one")
        ns.Framework.open("orders")
        ns.OrdersUI.refresh()
        local boxes = helpBoxes(ns)
        ok(boxes.orders_rec, "製作委託: 推薦 framed")
        -- Before GF-UI-AC the list's frame covered the 付款 words, so they had no frame.
        ok(boxes.orders_pay, "製作委託: 付款 framed")
        ok(boxes.orders_list, "製作委託: the list still framed")
        ok(boxes.orders_list and boxes.orders_pay and boxes.orders_list.r <= boxes.orders_pay.l, "the list's frame stops left of 付款")
        ns.Framework.open("character")
        boxes = helpBoxes(ns)
        ok(boxes.prof_rec, "職工檔案: 推薦 framed")
        ok(boxes.prof_biz and boxes.prof_alts, "職工檔案: 我的業務 and 主分身 still framed")
        -- No 成交 row: nothing for 推薦 (no empty frame).
        local ns2 = login()
        ns2.Framework.open("orders")
        ns2.OrdersUI.refresh()
        ok(not helpBoxes(ns2).orders_rec, "no 成交 row, no 推薦 frame")
    end)

    test("gfuiac GF-UI-AC 4 同步與診斷 has the 推薦 section (Recommend.diagText); sections stacked, nothing cut", function()
        local ns = login()
        closedWithB(ns, "ac.two")
        ns.Diag.open()
        local w = ns.Diag.window()
        ok(w and w:IsShown(), "open")
        local want = ns.Recommend.diagText()
        ok(has(want, "推薦：我的成交紀錄 1 筆"), "the line: " .. want)
        local head, body
        for _, o in ipairs(wow.allObjects()) do
            if o._kind == "FontString" then
                local s = plain(o._text)
                if s == "推薦（GF-006-K）" then head = o elseif s == want then body = o end
            end
        end
        ok(head and body, "the section and its line are shown")
        local K = GFTESTL_KIT
        local hr, br = K.rectOf(head), K.rectOf(body)
        ok(br.t <= hr.b, "the line under its title")
        eq(table.concat(K.fitProblems(w), " | "), "", "nothing cut")
        eq(table.concat(K.layoutProblems(w), " | "), "", "no overlap")
        -- Every section under the one before (no two text blocks on each other).
        local texts = {}
        for _, o in ipairs(wow.allObjects()) do
            local q, inside = o._parent, false
            while q do if q == w.content then inside = true; break end; q = q._parent end
            if inside and o._kind == "FontString" and plain(o._text) ~= "" then texts[#texts + 1] = o end
        end
        for i, a in ipairs(texts) do
            for j = i + 1, #texts do
                local ra, rb = K.rectOf(a), K.rectOf(texts[j])
                ok(not overlaps(ra, rb), "sections overlap: " .. plain(a._text):sub(1, 30) .. " / " .. plain(texts[j]._text):sub(1, 30))
            end
        end
        -- Not taking part: the line says so.
        ns.Recommend.setOptOut(true)
        ns.Diag.refresh()
        ok(has(plain(body._text), "不參加評價"), "不參加評價 shown")
    end)
end
