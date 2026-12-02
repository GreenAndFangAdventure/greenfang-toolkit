-- GF-019-B (owner 2026-12-02, D-022: 「每個流程，都應該要有評估可以退回的設計」;
-- research docs/research/GF-019-A_returnable-flows.md items 1 and 2):
--   1. the payment words on a 委託 row take the crafter's click: 未付款 =
--      已收款 (製作中 too; 5 s, 復原), 已付款 = asks, then 改回未付款 (pd off
--      the crafter's J; the customer is told once). A trade or mail already
--      counted never marks it paid again.
--   2. 已交付 and 成交 wait 5 s (復原); 冒險單 移除, 黑箱 已收到, 撤銷保管人 /
--      審核幹部 and 公會 升階 ask first.
-- No new key on the wire. Offline only; not checked in the Forever client.
-- Made-up names and GUIDs.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local RECIPE, ITEM, SKILL, DAY = 2660, 2862, 164, 86400

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        if ns.Adventure then ns.Adventure.resetSession() end
        return ns
    end
    local function has(s, sub) return tostring(s):find(sub, 1, true) ~= nil end
    local function plain(t) return (tostring(t or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function peer(ns, a, g, v)
        wow.state.now = wow.state.now + 1
        return ns.Orders.ledger:offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    local W, J = {}, {}
    local function put(store, g, ns, a, e)
        store[a] = store[a] or {}
        local list = store[a]
        local found
        for i, x in ipairs(list) do if x.id == e.id then list[i] = e; found = true end end
        if not found then list[#list + 1] = e end
        if a == A then return ns.Orders.ledger:put(g, ns.Orders.encodeList(list)) end
        return peer(ns, a, g, ns.Orders.encodeList(list))
    end
    local function w(ns, a, e) return put(W, "W", ns, a, e) end
    local function j(ns, a, e) return put(J, "J", ns, a, e) end
    local function dropJ(ns, a, id)
        local keep = {}
        for _, x in ipairs(J[a] or {}) do if x.id ~= id then keep[#keep + 1] = x end end
        J[a] = keep
        return peer(ns, a, "J", ns.Orders.encodeList(keep))
    end
    local function now(ns) return ns.Orders.now() end
    local function order(ns, id, cf, price, extra)
        local t = now(ns)
        local e = { id = id, src = "g", ver = 1, cr = t - 3600, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, cf = cf,
            pr = price, fe = price, st = "o", sa = t - 3600 }
        for k, v in pairs(extra or {}) do e[k] = v end
        return e
    end
    -- B ordered from me (A), I took it; handed over `ago` seconds ago when given.
    local function owedToMe(ns, id, price, ago, extra, jextra)
        local t = now(ns)
        w(ns, B, order(ns, id, A, price, extra))
        local e = { id = id, cu = B, st = "a", ac = t - 3000, sa = t - 3000 }
        if ago then e.st, e.dt, e.sa, e.ch = "d", t - ago, t - ago, "manual" end
        for k, v in pairs(jextra or {}) do e[k] = v end
        j(ns, A, e)
        return ns.Orders.get(id)
    end
    -- I (A) ordered from B, B took it; handed over `ago` seconds ago when given.
    local function mineFromB(ns, id, price, ago, extra, jextra)
        local t = now(ns)
        w(ns, A, order(ns, id, B, price, extra))
        local e = { id = id, cu = A, st = "a", ac = t - 3000, sa = t - 3000 }
        if ago then e.st, e.dt, e.sa, e.ch = "d", t - ago, t - ago, "manual" end
        for k, v in pairs(jextra or {}) do e[k] = v end
        j(ns, B, e)
        return ns.Orders.get(id)
    end
    local function fresh() W, J = {}, {} end
    local function rowsOf(ns)
        local UI = ns.OrdersUI
        return setmetatable({}, { __index = function(_, id)
            for i, d in ipairs(UI.shownRows()) do
                if d.view and d.view.id == id then
                    UI.scrollToRow(i)
                    for _, r in ipairs(UI.rowFrames()) do if r:IsShown() and r.view and r.view.id == id then return r end end
                end
            end
        end })
    end
    local function rowButton(row, action)
        for _, b in ipairs(row.buttons) do if b.action == action and b:IsShown() then return b end end
    end
    local function myJ(ns, id)
        for _, x in ipairs(ns.Orders.decodeList(ns.Orders.ledger:get(A, "J").v)) do if x.id == id then return x end end
    end
    local function clickPay(ns, id)
        local row = rowsOf(ns)[id]
        return row.payBtn._scripts.OnClick(row.payBtn)
    end
    local function confirmBox(ns) return ns.Widgets.confirmFrame() end

    ---------------------------------------------------------------------------
    -- 1. Who may click the words, and what the click is
    ---------------------------------------------------------------------------

    test("gf019b GF-019-B payAction: the crafter's 未付款 (製作中, 待交付, 待付款) and his own 已付款; never the customer, the customer's pd, free, cancelled", function()
        fresh()
        local ns = login()
        local O = ns.Orders
        local making = owedToMe(ns, "gb.making", 5000)
        local checking = owedToMe(ns, "gb.check", 5000, 3600)
        w(ns, B, order(ns, "gb.deal", A, 5000, { st = "d", sa = now(ns) - 60 }))
        j(ns, A, { id = "gb.deal", cu = B, st = "d", ac = now(ns) - 999, dt = now(ns) - 100, sa = now(ns) - 100 })
        local paidByMe = owedToMe(ns, "gb.paid", 5000, 3600, nil, { pd = "1" })
        local cod = owedToMe(ns, "gb.cod", 5000, 3600, { pd = "1" })
        local free = owedToMe(ns, "gb.free", 0, 3600)
        w(ns, B, order(ns, "gb.cancel", A, 5000, { st = "x", sa = now(ns) - 60 }))
        local mine = mineFromB(ns, "ga.mine", 5000, 3600)
        local minePaid = mineFromB(ns, "ga.paid", 5000, 3600, nil, { pd = "1" })
        eq(O.payAction(making, A), "paid", "製作中: 未付款 = 已收款")
        eq(O.payAction(checking, A), "paid", "待交付")
        eq(O.payAction(O.get("gb.deal"), A), "paid", "待付款")
        eq(O.payAction(paidByMe, A), "unpaid", "my own 已付款 = 改回未付款")
        eq(O.payAction(cod, A), nil, "the customer's pd: not mine to take back")
        eq(O.payAction(free, A), nil, "free: words only")
        eq(O.payAction(O.get("gb.cancel"), A), nil, "cancelled: nothing")
        eq(O.payAction(mine, A), nil, "the customer: words only")
        eq(O.payAction(minePaid, A), nil, "the customer: 已付款 words only")
        -- The 已收款 button stays where it was (no room on 製作中).
        ok(not has(table.concat(O.buttons(making, A), ","), "paid"), "製作中: no 已收款 button (the words take it)")
        -- 改回未付款 needs my pd; the customer's pd stays.
        local okU, why = O.crafter(cod, "unpaid")
        ok(not okU and why == "none", "the customer's pd: refused (" .. tostring(why) .. ")")
        eq(O.get("gb.cod").paid, true, "still paid")
        ok(not O.crafter(O.get("gb.cancel"), "unpaid"), "a cancelled order takes nothing")
    end)

    ---------------------------------------------------------------------------
    -- 2. 製作中: the words = 已收款, 5 s, 復原
    ---------------------------------------------------------------------------

    test("gf019b GF-019-B 製作中 已收款 by the words: waits 5 s (復原 on the words), a second click undoes it; then pd = 1 on my J", function()
        fresh()
        local ns = login()
        local O, UI = ns.Orders, ns.OrdersUI
        owedToMe(ns, "gb.making", 5000)
        ns.Framework.open("orders")
        UI.refresh()
        local row = rowsOf(ns)["gb.making"]
        eq(row.pay:GetText(), "未付款", "未付款 under the amount")
        eq(row.payBtn._mouse, true, "the words take the mouse")
        ok(row.payBtn.line:IsShown(), "a line under the words (a link)")
        eq(row.payBtn.hintLines, UI.HINT.payPaid, "the tooltip says 記成已收款")
        eq(clickPay(ns, "gb.making"), "delayed", "5 s first")
        eq(O.get("gb.making").paid, false, "not yet")
        eq(rowsOf(ns)["gb.making"].pay:GetText(), "復原", "復原 on the words while it waits")
        eq(rowsOf(ns)["gb.making"].payBtn.hintLines, UI.HINT.payUndo, "and its tooltip")
        eq(clickPay(ns, "gb.making"), "undone", "a second click: undone")
        wow.advance(6)
        eq(O.get("gb.making").paid, false, "undone: never written")
        eq(rowsOf(ns)["gb.making"].pay:GetText(), "未付款", "未付款 again")
        clickPay(ns, "gb.making")
        wow.advance(6)
        eq(O.get("gb.making").paid, true, "after 5 s: paid")
        eq(O.get("gb.making").state, "making", "still 製作中")
        eq(myJ(ns, "gb.making").pd, "1", "on the wire: pd = 1 on my J (as 已收款)")
        eq(rowsOf(ns)["gb.making"].pay:GetText(), "已付款", "已付款")
    end)

    ---------------------------------------------------------------------------
    -- 3. 已付款 → asks → 改回未付款
    ---------------------------------------------------------------------------

    test("gf019b GF-019-B 改回未付款: the words ask first (取消 keeps it), 確定 takes pd off my J; 成交 becomes 待付款 again; old clients read no pd", function()
        fresh()
        local ns = login()
        local O, UI = ns.Orders, ns.OrdersUI
        w(ns, B, order(ns, "gb.deal", A, 5000, { st = "d", sa = now(ns) - 60 }))
        j(ns, A, { id = "gb.deal", cu = B, st = "d", ac = now(ns) - 999, dt = now(ns) - 100, sa = now(ns) - 100, pd = "1" })
        ns.Framework.open("orders")
        UI.refresh()
        local row = rowsOf(ns)["gb.deal"]
        eq(row.pay:GetText(), "已付款", "已付款")
        eq(row.payBtn.hintLines, UI.HINT.payBack, "its tooltip: 改回未付款")
        eq(clickPay(ns, "gb.deal"), "confirm", "asks first")
        local f = confirmBox(ns)
        ok(f:IsShown() and has(plain(f.text._text), "改回未付款") and has(plain(f.text._text), "委託"), "the question: " .. plain(f.text._text))
        eq(O.get("gb.deal").paid, true, "nothing yet")
        wow.click(f.no)
        eq(O.get("gb.deal").paid, true, "取消: still paid")
        clickPay(ns, "gb.deal")
        wow.click(confirmBox(ns).yes)
        local v = O.get("gb.deal")
        eq(v.paid, false, "確定: 未付款")
        eq(v.state, "deal", "still 成交")
        ok(O.awaitingPay(v), "待付款 again (kept on the list)")
        eq(O.keepUntil(v), math.huge, "not to history while unpaid")
        local e = myJ(ns, "gb.deal")
        eq(e.pd, nil, "no pd on my J")
        ok(not has(O.encodeEntry(e), "pd="), "nothing about pd on the wire (an old client reads 未付款)")
        row = rowsOf(ns)["gb.deal"]
        eq(row.pay:GetText(), "未付款", "the words: 未付款")
        eq(row.state.label:GetText(), "待付款", "the state: 待付款")
        eq(row.payBtn.hintLines, UI.HINT.payPaid, "and a click records it again")
        -- A test order (to myself) can be taken back as well.
        O.setTestMode(true)
        local tid = O.placeTest and O.placeTest({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1, price = 300 })
        if tid then
            O.testCrafter(O.get(tid), "accept")
            O.testCrafter(O.get(tid), "paid")
            eq(O.payAction(O.get(tid), A), "unpaid", "test order: 改回未付款")
            ok(O.testCrafter(O.get(tid), "unpaid"), "taken back")
            eq(O.get(tid).paid, false, "test order: 未付款")
        end
        O.setTestMode(false)
    end)

    ---------------------------------------------------------------------------
    -- 4. The customer is told once; a J that is gone is not a 改回
    ---------------------------------------------------------------------------

    test("gf019b GF-019-B the customer: 「工匠把委託…改回未付款」 once each time; the crafter's J gone after his 7 days: no notice, not 待付款 forever", function()
        fresh()
        local ns = login()
        local O = ns.Orders
        mineFromB(ns, "ga.back", 5000, 3600)
        O.notifyScan()
        local function events(id)
            local out = {}
            for _, ev in ipairs(O.notifyEvents(O.get(id), A, "Player-" .. A, now(ns), O.staleDays())) do
                if ev.code == "unpaid-back" or ev.code == "paid" then out[#out + 1] = ev end
            end
            return out
        end
        -- B records the money.
        J[B][1].pd = "1"; j(ns, B, J[B][1])
        O.notifyScan()
        eq(#events("ga.back"), 1, "「確認收到」 once")
        -- B takes it back.
        J[B][1].pd = nil; j(ns, B, J[B][1])
        local p0 = O.notifyStats.pushed
        O.notifyScan()
        local ev = events("ga.back")
        eq(#ev, 1, "one event"); eq(ev[1].code, "unpaid-back", "改回未付款")
        local text = O.notifyText(O.get("ga.back"), ev[1])
        ok(has(text, "測試乙") and has(text, "改回未付款"), "the words: " .. text)
        eq(ev[1].module, "order_status", "under 委託狀態 (its switch, no new one)")
        eq(O.notifyStats.pushed, p0 + 1, "pushed once")
        O.notifyScan()
        O.notifyScan()
        eq(O.notifyStats.pushed, p0 + 1, "not again")
        -- Paid again, then taken back again: each time once more.
        J[B][1].pd = "1"; j(ns, B, J[B][1])
        O.notifyScan()
        local p1 = O.notifyStats.pushed
        ok(p1 > p0 + 1, "paid again: 「確認收到」 again")
        J[B][1].pd = nil; j(ns, B, J[B][1])
        O.notifyScan()
        eq(O.notifyStats.pushed, p1 + 1, "taken back again: once more")
        -- 成交, paid; the crafter's J goes (his 7 days after the close): no notice, kept 7 days only.
        mineFromB(ns, "ga.gone", 5000, 3600, { st = "d", sa = now(ns) - 60 }, { pd = "1" })
        O.notifyScan()
        eq(O.get("ga.gone").paid, true, "paid")
        dropJ(ns, B, "ga.gone")
        O.notifyScan()
        local gone = O.get("ga.gone")
        eq(#events("ga.gone") == 0 and "none" or events("ga.gone")[1].code, "none", "no 改回 notice")
        ok(O.keepUntil(gone) < math.huge, "not 待付款 forever (goes to history as a paid order)")
        local p = O.local_().pay["ga.gone"]
        ok(p and p.backAt == nil, "nothing recorded as 改回")
    end)

    ---------------------------------------------------------------------------
    -- 5. A trade or mail already counted never marks it paid again
    ---------------------------------------------------------------------------

    local function tradeClient()
        local st = { partner = nil, mine = {}, theirs = {}, bags = {}, money = 0 }
        local oldName = UnitName
        UnitName = function(u) if u == "NPC" then return st.partner end return oldName(u) end
        local function slots(list)
            return function(i) local s = list()[i]; return s and ("|Hitem:" .. s.id .. ":0|h[x]|h") or nil end,
                function(i) local s = list()[i]; if s then return "x", 1, s.n end end
        end
        GetTradePlayerItemLink, GetTradePlayerItemInfo = slots(function() return st.mine end)
        GetTradeTargetItemLink, GetTradeTargetItemInfo = slots(function() return st.theirs end)
        GetTargetTradeMoney = function() return st.money end
        ERR_TRADE_COMPLETE = "交易完成。"
        C_Item = { GetItemCount = function(id) return st.bags[id] or 0 end }
        st.restore = function()
            UnitName = oldName
            GetTradePlayerItemLink, GetTradePlayerItemInfo, GetTradeTargetItemLink, GetTradeTargetItemInfo = nil, nil, nil, nil
            GetTargetTradeMoney, ERR_TRADE_COMPLETE, C_Item = nil, nil, nil
        end
        return st
    end
    local function moneyTrade(st, money)
        wow.fire("TRADE_SHOW")
        st.money = money
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        wow.fire("UI_INFO_MESSAGE", 0, ERR_TRADE_COMPLETE)
        wow.fire("TRADE_CLOSED")
        wow.advance(4)
    end

    test("gf019b GF-019-B 改回未付款 after a trade: the same trade's late events, a login check: still 未付款; a new trade pays as before", function()
        fresh()
        local ns = login()
        local st = tradeClient()
        local okRun, err = pcall(function()
            local O, Dl = ns.Orders, ns.Delivery
            owedToMe(ns, "gb.t", 5000, 3600)
            st.partner = "測試乙"
            moneyTrade(st, 5000)
            eq(O.get("gb.t").paid, true, "the trade paid it")
            ok(O.press(O.get("gb.t"), "unpaid"), "改回未付款")
            eq(O.get("gb.t").paid, false, "未付款")
            -- The same trade's events again (a late or doubled message): nothing.
            wow.fire("UI_INFO_MESSAGE", 0, ERR_TRADE_COMPLETE)
            wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
            wow.fire("TRADE_CLOSED")
            wow.fire("BAG_UPDATE_DELAYED")
            wow.advance(6)
            eq(O.get("gb.t").paid, false, "late events of the old trade: still 未付款")
            eq(Dl.checkPending(), "none", "the login check: nothing left of that trade")
            O.maintain(); O.notifyScan()
            eq(O.get("gb.t").paid, false, "maintain / notices: still 未付款")
            -- A new trade with the money: paid (as before).
            moneyTrade(st, 5000)
            eq(O.get("gb.t").paid, true, "a new trade: paid")
        end)
        st.restore()
        if not okRun then error(err, 0) end
    end)

    local ns_after
    local function mailClient()
        local st = { inbox = {}, money = 100000, gives = true }
        hooksecurefunc = function(name, fn)
            local orig = _G[name]
            _G[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
        end
        GetInboxHeaderInfo = function(i)
            local m = st.inbox[i]
            if not m then return end
            return nil, nil, m.sender, "s", m.money or 0, 0, 30, 0, false, m.returned or false
        end
        GetInboxNumItems = function() return #st.inbox end
        GetInboxItem = function() end
        TakeInboxItem = function() end
        AutoLootMailItem = function(i)
            local m = st.inbox[i]
            if m and st.gives then local n = m.money; ns_after(0.5, function() st.money = st.money + n; m.money = 0 end) end
        end
        TakeInboxMoney = function(i)
            local m = st.inbox[i]
            if m and st.gives then local n = m.money; ns_after(0.5, function() st.money = st.money + n; m.money = 0 end) end
        end
        GetMoney = function() return st.money end
        C_Item = { GetItemCount = function() return 0 end }
        st.restore = function()
            hooksecurefunc, GetInboxHeaderInfo, GetInboxNumItems, GetInboxItem, TakeInboxItem = nil, nil, nil, nil, nil
            AutoLootMailItem, TakeInboxMoney, GetMoney, C_Item = nil, nil, nil, nil
        end
        return st
    end

    test("gf019b GF-019-B 改回未付款 after mailed gold: the same mail opened, taken, shift-clicked again: still 未付款; new gold pays as before", function()
        fresh()
        local st = mailClient()
        local ns = login()
        local okRun, err = pcall(function()
            ns_after = ns.after
            local O, Dl = ns.Orders, ns.Delivery
            Dl.installed = false; Dl.install()
            owedToMe(ns, "gb.m", 5000, 3600)
            st.inbox = { { sender = "測試乙", money = 5000 } }
            wow.fire("MAIL_INBOX_UPDATE")
            TakeInboxMoney(1)
            wow.advance(4)
            eq(O.get("gb.m").paid, true, "the gold paid it")
            ok(O.press(O.get("gb.m"), "unpaid"), "改回未付款")
            -- The same mail again: the inbox updates, the money button, shift-click.
            wow.fire("MAIL_INBOX_UPDATE")
            TakeInboxMoney(1)
            AutoLootMailItem(1)
            wow.advance(4)
            wow.fire("MAIL_INBOX_UPDATE")
            wow.advance(60)
            eq(O.get("gb.m").paid, false, "the same mail: still 未付款")
            O.maintain(); O.notifyScan()
            eq(O.get("gb.m").paid, false, "maintain / notices: still 未付款")
            -- New gold from the customer: paid (as before).
            st.inbox = { { sender = "測試乙", money = 5000 } }
            wow.fire("MAIL_INBOX_UPDATE")
            TakeInboxMoney(1)
            wow.advance(4)
            eq(O.get("gb.m").paid, true, "new gold: paid")
        end)
        st.restore()
        if not okRun then error(err, 0) end
    end)

    ---------------------------------------------------------------------------
    -- 6. 已交付 and 成交 wait 5 s (復原)
    ---------------------------------------------------------------------------

    test("gf019b GF-019-B 已交付 and 成交: 5 s with 復原 (as 取消 / 退單 / 已收款); undone = never written", function()
        fresh()
        local ns = login()
        local O, UI = ns.Orders, ns.OrdersUI
        ok(UI.DELAYED.deliver and UI.DELAYED.deal, "both delayed")
        owedToMe(ns, "gb.make", 5000)
        mineFromB(ns, "ga.check", 5000, 3600)
        ns.Framework.open("orders")
        UI.refresh()
        local function step(id, action, before, after)
            local b = rowButton(rowsOf(ns)[id], action)
            ok(b, id .. ": " .. action .. " shown")
            ok(b.tipLines and has(table.concat(b.tipLines, ""), "5 秒"), action .. ": the tooltip says 5 s")
            b._scripts.OnClick(b)
            eq(O.get(id).state, before, action .. ": not yet")
            b = rowButton(rowsOf(ns)[id], action)
            eq(b.tip, "復原", action .. ": 復原 while it waits")
            b._scripts.OnClick(b)
            wow.advance(6)
            eq(O.get(id).state, before, action .. ": undone, never written")
            b = rowButton(rowsOf(ns)[id], action)
            b._scripts.OnClick(b)
            wow.advance(2)
            eq(O.get(id).state, before, action .. ": 2 s, still waiting")
            wow.advance(4)
            eq(O.get(id).state, after, action .. ": after 5 s")
        end
        step("gb.make", "deliver", "making", "checking")
        step("ga.check", "deal", "checking", "deal")
    end)

    ---------------------------------------------------------------------------
    -- 7. Ask first: 冒險單 移除, 黑箱 已收到, 撤銷保管人 / 審核幹部
    ---------------------------------------------------------------------------

    test("gf019b GF-019-B 冒險單 移除 asks first: 取消 / ESC keep the ticket, 確定 cancels it", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        local id = Adv.open({ dungeon = "smg", leaderRole = "d" })
        eq(U.press(Adv.get(id), "remove"), "confirm", "移除: a question first")
        local f = confirmBox(ns)
        ok(f:IsShown() and has(plain(f.text._text), "移除冒險單") and has(plain(f.text._text), "重開"), "the question: " .. plain(f.text._text))
        eq(Adv.get(id).state, "open", "nothing yet")
        wow.click(f.no)
        eq(Adv.get(id).state, "open", "取消: still open")
        U.press(Adv.get(id), "remove"); ns.escape()
        eq(Adv.get(id).state, "open", "ESC: still open")
        U.press(Adv.get(id), "remove"); wow.click(confirmBox(ns).yes)
        eq(Adv.get(id).state, "cancel", "確定: cancelled (as before)")
    end)

    test("gf019b GF-019-B 黑箱 已收到 asks first (確定 = 已收到 as before, 取消 = nothing)", function()
        local ns = login()
        local R, UI = ns.BankRequests, ns.BankUI
        local calls, keep = {}, R.received
        R.received = function(key) calls[#calls + 1] = key; return "received" end
        local okRun, err = pcall(function()
            local v = { key = "k1", itemID = ITEM, qty = 3, keeper = B, req = A }
            eq(UI.reqAction(v, "received"), "confirm", "a question first")
            local f = confirmBox(ns)
            ok(f:IsShown() and has(plain(f.text._text), "已經收到") and has(plain(f.text._text), "3 個"), "the question: " .. plain(f.text._text))
            eq(#calls, 0, "nothing yet")
            wow.click(f.no)
            eq(#calls, 0, "取消: nothing")
            UI.reqAction(v, "received"); wow.click(confirmBox(ns).yes)
            eq(table.concat(calls, ","), "k1", "確定: 已收到")
        end)
        R.received = keep
        if not okRun then error(err, 0) end
    end)

    test("gf019b GF-019-B 撤銷保管人 / 審核幹部 ask first and say what ends (保管人: 申領會全部失效)", function()
        local roster = wow.defaultRoster()
        roster[1].rank = "會長"; roster[2].rank = "會員"
        wow.reset({ roster = roster })
        IsGuildLeader = function() return true end
        local okRun, err = pcall(function()
            local ns = wow.loadAddon(ADDON_DIR)
            ns.Share.rand = function(a) return a end
            wow.fire("PLAYER_LOGIN"); wow.fire("PLAYER_ENTERING_WORLD")
            wow.advance(30); wow.advance(40)
            ns.Bank.invalidate()
            ns.Framework.open("bank")
            ns.BankUI.setView("setup")
            local c = ns.BankUI.controls
            c.name:SetText("測試丙")
            wow.click(c.appoint)
            eq(c.rows[1].state:GetText(), "有效", "appointed")
            wow.click(c.rows[1].revoke)
            local f = confirmBox(ns)
            local q = plain(f.text._text)
            ok(f:IsShown() and has(q, "撤銷保管人") and has(q, "測試丙") and has(q, "申領會全部失效"), "the question: " .. q)
            wow.click(f.no)
            eq(c.rows[1].state:GetText(), "有效", "取消: still a custodian")
            wow.click(c.rows[1].revoke); wow.click(confirmBox(ns).yes)
            eq(c.rows[1].state:GetText(), "已撤銷", "確定: revoked")
            -- 審核幹部
            eq(ns.Bank.appointOfficer("測試丁"), "ok", "an officer")
            ns.BankUI.refresh()
            local r
            for _, x in ipairs(c.officerRows) do if x.entry and x:IsShown() then r = x; break end end
            ok(r, "the officer's row")
            wow.click(r.revoke)
            q = plain(confirmBox(ns).text._text)
            ok(has(q, "撤銷審核幹部") and has(q, "測試丁"), "the officer question: " .. q)
            wow.click(confirmBox(ns).no)
            eq((ns.Bank.isOfficer(D)), true, "取消: still an officer")
            wow.click(r.revoke); wow.click(confirmBox(ns).yes)
            eq((ns.Bank.isOfficer(D)), false, "確定: revoked")
        end)
        IsGuildLeader = nil
        if not okRun then error(err, 0) end
    end)

    ---------------------------------------------------------------------------
    -- 8. Layout: the words as a button on every kind of row
    ---------------------------------------------------------------------------

    test("gf019b GF-019-B layout: the words' button on each row (mine, the customer's, waiting 復原): no overlap, nothing cut, the crafter's words take the click, the customer's do not", function()
        fresh()
        local roster = wow.defaultRoster()
        roster[2].name = "綠皮獠牙隊長-測試伺服器" -- B: a 6-character name
        local ns = login({ roster = roster })
        local O, UI, K = ns.Orders, ns.OrdersUI, GFTESTL_KIT
        local big = 999999999
        owedToMe(ns, "gb.making", big)
        owedToMe(ns, "gb.paid", big, 3600, nil, { pd = "1" })
        w(ns, B, order(ns, "gb.deal", A, big, { st = "d", sa = now(ns) - 60 }))
        j(ns, A, { id = "gb.deal", cu = B, st = "d", ac = now(ns) - 999, dt = now(ns) - 100, sa = now(ns) - 100 })
        mineFromB(ns, "ga.unpaid", big, 3600)
        mineFromB(ns, "ga.paid", 12345, 3600, nil, { pd = "1" })
        ns.Framework.open("orders")
        local p = ns.Framework.panel("orders")
        p._gfTheme = ns.Theme.FONT.button
        UI.refresh()
        clickPay(ns, "gb.deal") -- 復原 on the words (5 s)
        local function designed(s) return (s:find("」 × Button", 1, true) or s:find("Button × 「", 1, true)) and s:find("綠皮獠牙隊長", 1, true) end
        local want = { ["gb.making"] = true, ["gb.paid"] = true, ["gb.deal"] = true, ["ga.unpaid"] = false, ["ga.paid"] = false }
        for _, id in ipairs({ "gb.making", "gb.paid", "gb.deal", "ga.unpaid", "ga.paid" }) do
            local row = rowsOf(ns)[id]
            ok(row and row.payBtn:IsShown(), id .. ": the words shown")
            local lay = {}
            for _, s in ipairs(K.layoutProblems(p)) do if not designed(s) then lay[#lay + 1] = s end end
            eq(table.concat(lay, " | "), "", id .. ": layout")
            eq(table.concat(K.fitProblems(p), " | "), "", id .. ": fit")
            eq(table.concat((K.hitProblems(p)), " | "), "", id .. ": mouse")
            local r = K.rectOf(row.payBtn)
            local a, s = K.rectOf(row.fee), K.rectOf(row.state)
            ok(r.t <= a.b + 1, id .. ": under the amount")
            ok(r.r <= s.l, id .. ": left of the state")
            local t = K.rectOf(row.pay)
            ok(t.l >= r.l - 1 and t.r <= r.r + 1 and t.t <= r.t + 1 and t.b >= r.b - 1, id .. ": the words inside their button")
            local got = K.hitAt((r.l + r.r) / 2, (r.t + r.b) / 2)
            if want[id] then
                eq(got, row.payBtn, id .. ": the words take the click")
            else
                ok(got ~= row.payBtn, id .. ": the customer's words are only words")
            end
        end
        eq(rowsOf(ns)["gb.deal"].pay:GetText(), "復原", "復原 on the words")
        wow.advance(6)
    end)

    ---------------------------------------------------------------------------
    -- 9. The flow card says it
    ---------------------------------------------------------------------------

    test("gf019b GF-019-B flow card: 未付款 / 已付款 words and the 5 s 復原 lines, each 【手動】", function()
        local ns = login()
        local text = {}
        for _, l in ipairs(ns.FlowText.lines("orders")) do
            if l.text then text[#text + 1] = l.text end
            if l.text and (has(l.text, "改回") or has(l.text, "復原")) then eq(l.tag, "manual", "manual: " .. l.text) end
        end
        local all = table.concat(text, "\n")
        ok(has(all, "「未付款」") and has(all, "改回未付款"), "the words")
        ok(has(all, "「已交付」") and has(all, "「成交」") and has(all, "5 秒"), "5 s 復原")
    end)
end
