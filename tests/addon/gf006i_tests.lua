-- GF-006-I (owner 2026-12-02: 「工匠交付了 但沒有收到款怎辦? 因為目前COD有問題沒開放，
-- 會需要對方另外郵寄或當面交費用」): the payment of an order. 未付款 / 已付款
-- under the amount (a price > 0); the crafter's 已收款 (handed over, also
-- after 成交); paid by itself on a trade with the money or gold taken from
-- the customer's mail; 成交 and not paid = 待付款, kept on the list until paid;
-- a reminder both sides after UNPAID_DAYS; 「已確認收款」 to the customer.
-- No new key on the wire (pd as before). Offline only; not checked in the
-- Forever client. Made-up names and GUIDs.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local say = T.realPrint or print

    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local RECIPE, ITEM, SKILL, DAY = 2660, 2862, 164, 86400

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        return ns
    end
    local function has(s, sub) return tostring(s):find(sub, 1, true) ~= nil end
    -- A record is taken only when newer: each one a second after the last.
    local function peer(ns, a, g, v)
        wow.state.now = wow.state.now + 1
        return ns.Orders.ledger:offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    -- Every W / J of an author, kept here and sent whole (a record is the whole list).
    local W, J = {}, {}
    local function w(ns, a, e)
        W[a] = W[a] or {}
        local list = W[a]
        local found
        for i, x in ipairs(list) do if x.id == e.id then list[i] = e; found = true end end
        if not found then list[#list + 1] = e end
        if a == A then return ns.Orders.ledger:put("W", ns.Orders.encodeList(list)) end
        return peer(ns, a, "W", ns.Orders.encodeList(list))
    end
    local function j(ns, a, e)
        J[a] = J[a] or {}
        local list = J[a]
        local found
        for i, x in ipairs(list) do if x.id == e.id then list[i] = e; found = true end end
        if not found then list[#list + 1] = e end
        if a == A then return ns.Orders.ledger:put("J", ns.Orders.encodeList(list)) end
        return peer(ns, a, "J", ns.Orders.encodeList(list))
    end
    local function now(ns) return ns.Orders.now() end
    local function order(ns, id, cf, price, extra)
        local t = now(ns)
        local e = { id = id, src = "g", ver = 1, cr = t - 3600, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, cf = cf,
            pr = price, fe = price, st = "o", sa = t - 3600 }
        for k, v in pairs(extra or {}) do e[k] = v end
        return e
    end
    -- B ordered from me (A), I took it; handed over `ago` seconds ago when ago is given.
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
    local function shift(ns, days)
        local o = ns.Orders.local_() -- makes ns.db.orders
        ns.isTestBuild = function() return true end -- GF-030-B (R13-27): only a test build shifts
        o.debugShift = (o.debugShift or 0) + days * DAY
    end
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
    local function buttons(ns, v, me) return table.concat(ns.Orders.buttons(v, me), ",") end
    local function fresh() W, J = {}, {} end

    ---------------------------------------------------------------------------
    -- 1. What the list says
    ---------------------------------------------------------------------------

    test("gf006i GF-006-I status: 未付款 / 已付款 under the amount, 待付款 after 成交; free and cancelled say nothing; others only when public", function()
        fresh()
        local ns = login()
        local O, UI = ns.Orders, ns.OrdersUI
        mineFromB(ns, "ga.free", 0)
        mineFromB(ns, "ga.unpaid", 5000, 3600)
        mineFromB(ns, "ga.paid", 5000, 3600, nil, { pd = "1" })
        mineFromB(ns, "ga.deal", 5000, 3600, { st = "d", sa = now(ns) - 60 })
        mineFromB(ns, "ga.cancel", 5000, nil, { st = "x", sa = now(ns) - 60 })
        -- Someone else's (C to D), public and not.
        w(ns, C, order(ns, "gc.pub", D, 7000, { pp = "1" }))
        w(ns, C, order(ns, "gc.priv", D, 7000))
        j(ns, D, { id = "gc.pub", cu = C, st = "d", ac = now(ns) - 99, dt = now(ns) - 50, sa = now(ns) - 50 })
        j(ns, D, { id = "gc.priv", cu = C, st = "d", ac = now(ns) - 99, dt = now(ns) - 50, sa = now(ns) - 50 })
        eq(O.payState(O.get("ga.free")), nil, "free: no payment")
        eq(O.payState(O.get("ga.unpaid")), "unpaid", "unpaid")
        eq(O.payState(O.get("ga.paid")), "paid", "paid")
        eq(O.payState(O.get("ga.cancel")), nil, "cancelled: no payment")
        ok(O.awaitingPay(O.get("ga.deal")), "成交 not paid: 待付款")
        O.setShowOthers(true)
        ns.Framework.open("orders")
        UI.refresh()
        local rows = rowsOf(ns)
        ok(not rows["ga.free"].pay:IsShown(), "free: nothing under the amount")
        eq(rows["ga.unpaid"].pay:GetText(), "未付款", "未付款")
        ok(rows["ga.unpaid"].pay:IsShown(), "shown")
        eq(rows["ga.paid"].pay:GetText(), "已付款", "已付款")
        eq(rows["ga.deal"].pay:GetText(), "未付款", "成交 not paid: 未付款")
        eq(rows["ga.deal"].state.label:GetText(), "待付款", "and the state says 待付款")
        ok(not rows["ga.cancel"].pay:IsShown(), "cancelled: nothing")
        eq(rows["gc.pub"].pay:GetText(), "未付款", "someone else's, public: shown")
        ok(not rows["gc.priv"].pay:IsShown(), "someone else's, not public: nothing")
        ok(rows["gc.priv"].state.label:GetText() ~= "待付款", "nor 待付款")
        -- No tick after the amount any more (the words say it).
        ok(not has(rows["ga.paid"].fee:GetText(), "ReadyCheck"), "no tick")
    end)

    ---------------------------------------------------------------------------
    -- 2. 已收款: who, when; the 5-second undo
    ---------------------------------------------------------------------------

    test("gf006i GF-006-I 已收款: the crafter after the hand-over (待交付, 待付款), never the customer, a free or cancelled order; 5 s undo", function()
        fresh()
        local ns = login()
        local O, UI = ns.Orders, ns.OrdersUI
        local making = owedToMe(ns, "gb.making", 5000)
        local checking = owedToMe(ns, "gb.check", 5000, 3600)
        local free = owedToMe(ns, "gb.free", 0, 3600)
        w(ns, B, order(ns, "gb.deal", A, 5000, { st = "d", sa = now(ns) - 60 }))
        j(ns, A, { id = "gb.deal", cu = B, st = "d", ac = now(ns) - 999, dt = now(ns) - 100, sa = now(ns) - 100 })
        w(ns, B, order(ns, "gb.cancel", A, 5000, { st = "x", sa = now(ns) - 60 }))
        ok(not has(buttons(ns, making, A), "paid"), "製作中: no 已收款 on the row (no room; a trade or mail still records it)")
        ok(has(buttons(ns, checking, A), "paid"), "待交付: 已收款")
        ok(not has(buttons(ns, checking, B), "paid"), "the customer: never")
        ok(not has(buttons(ns, free, A), "paid"), "free: never")
        eq(buttons(ns, O.get("gb.deal"), A), "paid", "待付款: 已收款 alone")
        eq(buttons(ns, O.get("gb.cancel"), A), "", "cancelled: nothing")
        -- After 成交 the crafter's half still takes pd (and nothing else).
        ok(O.press(O.get("gb.deal"), "paid"), "pressed on a 成交")
        eq(O.get("gb.deal").paid, true, "paid")
        eq(O.get("gb.deal").state, "deal", "still 成交")
        eq(buttons(ns, O.get("gb.deal"), A), "", "nothing left to press")
        ok(not O.crafter(O.get("gb.cancel"), "paid"), "a cancelled order takes nothing")
        -- The row's button waits 5 s and can be undone (as 取消 / 退單).
        ns.Framework.open("orders")
        UI.refresh()
        local row = rowsOf(ns)["gb.check"]
        local btn
        for _, b in ipairs(row.buttons) do if b.action == "paid" then btn = b end end
        ok(btn and btn.label:GetText() == "已收款", "the button: 已收款")
        btn._scripts.OnClick(btn)
        eq(O.get("gb.check").paid, false, "not yet (5 s)")
        btn = nil
        row = rowsOf(ns)["gb.check"]
        for _, b in ipairs(row.buttons) do if b.action == "paid" then btn = b end end
        eq(btn.tip, "復原", "復原 while it waits")
        btn._scripts.OnClick(btn)
        wow.advance(6)
        eq(O.get("gb.check").paid, false, "undone: never written")
        row = rowsOf(ns)["gb.check"]
        for _, b in ipairs(row.buttons) do if b.action == "paid" then btn = b end end
        btn._scripts.OnClick(btn)
        wow.advance(6)
        eq(O.get("gb.check").paid, true, "after 5 s: paid")
        local je
        for _, x in ipairs(O.decodeList(O.ledger:get(A, "J").v)) do if x.id == "gb.check" then je = x end end
        eq(je.pd, "1", "on the wire: pd = 1 on my J, as before")
    end)

    ---------------------------------------------------------------------------
    -- 3. A trade with the money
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
    local function moneyTrade(st, money, complete)
        wow.fire("TRADE_SHOW")
        st.money = money
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        if complete then wow.fire("UI_INFO_MESSAGE", 0, ERR_TRADE_COMPLETE) end
        wow.fire("TRADE_CLOSED")
        wow.advance(4)
    end

    test("gf006i GF-006-I trade: money alone after the hand-over pays the order (also 待付款); not enough or cancelled: nothing", function()
        fresh()
        local ns = login()
        local st = tradeClient() -- after the login (it resets the client's globals)
        local O = ns.Orders
        owedToMe(ns, "gb.check", 5000, 3600)
        st.partner = "測試乙"
        moneyTrade(st, 4999, true)
        eq(O.get("gb.check").paid, false, "not enough: nothing")
        moneyTrade(st, 5000, false)
        eq(O.get("gb.check").paid, false, "cancelled: nothing")
        moneyTrade(st, 5000, true)
        local codes = {}
        for _, x in ipairs(O.local_().trades) do codes[#codes + 1] = tostring(x.code) end
        eq(O.get("gb.check").paid, true, "the money in a completed trade: paid (log: " .. table.concat(codes, ",") .. ")")
        -- 待付款 (成交 by the customer, not paid): a trade still pays it.
        w(ns, B, order(ns, "gb.deal", A, 3000, { st = "d", sa = now(ns) - 60 }))
        j(ns, A, { id = "gb.deal", cu = B, st = "d", ac = now(ns) - 999, dt = now(ns) - 100, sa = now(ns) - 100 })
        moneyTrade(st, 3000, true)
        eq(O.get("gb.deal").paid, true, "待付款 paid by a trade")
        st.restore()
    end)

    ---------------------------------------------------------------------------
    -- 4. Gold taken from the customer's mail
    ---------------------------------------------------------------------------

    local ns_after -- the addon's timer (the mock's money arrives a moment after a take)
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
        -- Shift-click / 全部打開: the money of the mail comes too.
        AutoLootMailItem = function(i)
            local m = st.inbox[i]
            if m and st.gives then local n = m.money; ns_after(0.5, function() st.money = st.money + n; m.money = 0 end) end
        end
        TakeInboxMoney = function(i)
            local m = st.inbox[i]
            -- The server answers later: the money arrives within MONEY_WAIT.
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

    test("gf006i GF-006-I mail: gold from the customer pays the one order it covers; other sender, too little, no money: nothing", function()
        fresh()
        local st = mailClient()
        local ns = login()
        ns_after = ns.after
        local O, Dl = ns.Delivery and ns.Orders, ns.Delivery
        Dl.installed = false; Dl.install()
        owedToMe(ns, "gb.one", 5000, 3600)
        -- Another member's gold: not the customer.
        st.inbox = { { sender = "測試丙", money = 5000 } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        wow.advance(4)
        eq(O.get("gb.one").paid, false, "another sender: nothing")
        -- Too little.
        st.inbox = { { sender = "測試乙", money = 4000 } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        wow.advance(4)
        eq(O.get("gb.one").paid, false, "too little: nothing")
        eq(O.local_().trades[1].code, "short", "logged: short")
        -- The money never came (the take failed): nothing.
        st.gives = false
        st.inbox = { { sender = "測試乙", money = 5000 } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        wow.advance(4)
        eq(O.get("gb.one").paid, false, "my money did not go up: nothing")
        eq(O.local_().trades[1].code, "no-money", "logged: no-money")
        -- The customer's gold, enough: paid.
        st.gives = true
        st.inbox = { { sender = "測試乙", money = 6000 } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        wow.advance(4)
        eq(O.get("gb.one").paid, true, "the customer's gold, enough: paid")
        -- AutoLootMailItem (shift-click, 全部打開) takes the gold too.
        owedToMe(ns, "gb.two", 700, 3600)
        st.inbox = { { sender = "測試乙", money = 700 } }
        wow.fire("MAIL_INBOX_UPDATE")
        AutoLootMailItem(1)
        wow.advance(4)
        eq(O.get("gb.two").paid, true, "AutoLootMailItem: paid")
        st.restore()
    end)

    test("gf006i GF-006-I mail: several orders of one customer: exactly one of that price is paid; else none and a notice", function()
        fresh()
        local st = mailClient()
        local ns = login()
        ns_after = ns.after
        local O, Dl = ns.Orders, ns.Delivery
        Dl.installed = false; Dl.install()
        owedToMe(ns, "gb.a", 3000, 3600)
        owedToMe(ns, "gb.b", 5000, 3600)
        owedToMe(ns, "gb.c", 5000, 7200)
        st.inbox = { { sender = "測試乙", money = 3000 } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        wow.advance(4)
        eq(O.get("gb.a").paid, true, "the one order of exactly 3000: paid")
        eq(O.get("gb.b").paid or O.get("gb.c").paid, false, "the others not")
        -- 5000: two orders of that price: never a guess; a notice instead.
        local before = ns.Notify.stats and ns.Notify.stats.pushed or 0
        st.inbox = { { sender = "測試乙", money = 5000 } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        wow.advance(4)
        eq(O.get("gb.b").paid or O.get("gb.c").paid, false, "two of that price: none paid")
        eq(O.local_().trades[1].code, "ambiguous", "logged: ambiguous")
        ok((ns.Notify.stats and ns.Notify.stats.pushed or 0) > before, "a notice to press 已收款")
        local text = O.notifyText(O.get("gb.b"), { code = "mail-pay", who = B })
        ok(has(text, "測試乙") and has(text, "已收款"), "it says who and what to do: " .. text)
        -- 6000: matches none of the two: none paid.
        st.inbox = { { sender = "測試乙", money = 6000 } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        wow.advance(4)
        eq(O.get("gb.b").paid or O.get("gb.c").paid, false, "no exact price: none paid")
        -- In combat: waits, then pays after it.
        O.crafter(O.get("gb.b"), "paid")
        st.inbox = { { sender = "測試乙", money = 5000 } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        wow.enterCombat()
        wow.advance(4)
        eq(O.get("gb.c").paid, false, "in combat: not yet")
        wow.leaveCombat()
        wow.advance(6)
        eq(O.get("gb.c").paid, true, "after combat: the one left of 5000 paid")
        st.restore()
    end)

    ---------------------------------------------------------------------------
    -- 5. 待付款 stays; history after it is paid; cancelled and free never stay
    ---------------------------------------------------------------------------

    test("gf006i GF-006-I 待付款: not to history while unpaid; 7 days after it is paid; cancelled and free as before", function()
        fresh()
        local ns = login()
        local O = ns.Orders
        local t = now(ns)
        mineFromB(ns, "ga.owed", 5000, 3600, { st = "d", sa = t - 60 })
        mineFromB(ns, "ga.free", 0, 3600, { st = "d", sa = t - 60 })
        mineFromB(ns, "ga.cancel", 5000, nil, { st = "x", sa = t - 60 })
        O.maintain()
        shift(ns, 8)
        O.maintain()
        local ids = {}
        for _, e in ipairs(O.decodeList(O.ledger:get(A, "W").v)) do ids[e.id] = true end
        ok(ids["ga.owed"], "待付款 after 8 days: still on the list")
        ok(not ids["ga.free"], "free: to history after 7 days")
        ok(not ids["ga.cancel"], "cancelled: to history after 7 days (never 待付款)")
        local _, placed = O.rowsFor(A, "Player-" .. A)
        local listed = false
        for _, r in ipairs(placed) do if r.view.id == "ga.owed" then listed = true end end
        ok(listed, "and shown")
        -- B (the crafter) presses 已收款.
        J[B][1].pd = "1"
        j(ns, B, J[B][1])
        O.maintain()
        eq(O.get("ga.owed").paid, true, "paid")
        ok(O.local_().pay["ga.owed"].paidAt, "this client saw it paid")
        shift(ns, 6)
        O.maintain()
        ok(O.get("ga.owed"), "6 days after the payment: still there")
        shift(ns, 2)
        O.maintain()
        eq(O.get("ga.owed"), nil, "7 days after the payment: history")
        local h = O.local_().history[ns.Data.player().guid]
        ok(h and h[1] and h[1].id == "ga.owed", "in history")
        -- The crafter's half (my J) stays too while unpaid.
        fresh()
        local ns2 = login()
        local O2 = ns2.Orders
        w(ns2, B, order(ns2, "gb.deal", A, 5000, { st = "d", sa = now(ns2) - 60 }))
        j(ns2, A, { id = "gb.deal", cu = B, st = "d", ac = now(ns2) - 999, dt = now(ns2) - 100, sa = now(ns2) - 100 })
        shift(ns2, 8)
        O2.maintain()
        local mine = O2.decodeList(O2.ledger:get(A, "J").v)
        eq(#mine, 1, "my J of a 待付款 stays")
        ok(has(buttons(ns2, O2.get("gb.deal"), A), "paid"), "and 已收款 can still be pressed")
    end)

    ---------------------------------------------------------------------------
    -- 6. Reminders: both sides, each period once, none after the payment
    ---------------------------------------------------------------------------

    test("gf006i GF-006-I reminders: after UNPAID_DAYS both sides, once per period; paid: none, and 「已確認收款」 once", function()
        fresh()
        local ns = login()
        local O, N = ns.Orders, ns.Notify
        eq(O.UNPAID_DAYS, 2, "2 days by default")
        eq(O.staleDays().unpaid, O.UNPAID_DAYS, "in the reminder days")
        owedToMe(ns, "gb.owed", 5000, 3600)        -- I am the crafter
        mineFromB(ns, "ga.owed", 5000, 3600)       -- I am the customer
        O.notifyScan()
        local function events(id)
            local v, out = O.get(id), {}
            for _, ev in ipairs(O.notifyEvents(v, A, "Player-" .. A, now(ns), O.staleDays())) do
                if ev.key:find("unpaid", 1, true) or ev.code == "paid" then out[#out + 1] = ev end
            end
            return out
        end
        eq(#events("gb.owed"), 0, "1 hour: nothing")
        shift(ns, 2)
        local e1, e2 = events("gb.owed"), events("ga.owed")
        eq(#e1, 1, "crafter: one"); eq(e1[1].code, "unpaid-crafter", "crafter's words")
        eq(#e2, 1, "customer: one"); eq(e2[1].code, "unpaid-customer", "customer's words")
        ok(has(O.notifyText(O.get("gb.owed"), e1[1]), "測試乙 還沒付款"), "crafter: 〈下單人〉還沒付款")
        ok(has(O.notifyText(O.get("ga.owed"), e2[1]), "你還沒付款給 測試乙"), "customer: 還沒付款給〈工匠〉")
        local att = O.attention(O.get("gb.owed"), A, "Player-" .. A, now(ns), O.staleDays())
        eq(att and att.code, "unpaid", "the crafter's ! says unpaid")
        -- Notify.once: the same period once.
        local p0 = O.notifyStats.pushed
        O.notifyScan()
        local p1 = O.notifyStats.pushed
        ok(p1 > p0, "announced")
        O.notifyScan()
        eq(O.notifyStats.pushed, p1, "not again in the same period")
        shift(ns, 2)
        O.notifyScan()
        ok(O.notifyStats.pushed > p1, "the next period: again")
        -- Paid: no more; the customer hears 已確認收款 once.
        O.crafter(O.get("gb.owed"), "paid")
        J[B][1].pd = "1"
        j(ns, B, J[B][1])
        O.notifyScan()
        eq(#events("gb.owed"), 0, "crafter: none after the payment")
        local ev = events("ga.owed")
        eq(#ev, 1, "customer: 已確認收款"); eq(ev[1].code, "paid", "paid")
        ok(has(O.notifyText(O.get("ga.owed"), ev[1]), "確認收到"), "words")
        local p2 = O.notifyStats.pushed
        O.notifyScan()
        eq(O.notifyStats.pushed, p2, "once")
        -- An order already paid before (never seen unpaid): no 已確認收款.
        mineFromB(ns, "ga.old", 5000, 3600, nil, { pd = "1" })
        O.notifyScan()
        eq(#events("ga.old"), 0, "already paid when first seen: no notice")
    end)

    ---------------------------------------------------------------------------
    -- 7. Old clients (0.16.37): the same pd; they do not know 待付款
    ---------------------------------------------------------------------------

    test("gf006i GF-006-I old clients: 0.16.37's decoder and lists take what this writes; their orders show right here", function()
        fresh()
        local ns = login()
        local O, S = ns.Orders, ns.Share
        -- 0.16.37 Orders.lua NUM / decodeEntry (unchanged on this branch).
        local OLD_NUM = { ver = true, cr = true, rc = true, it = true, q = true, fe = true, fq = true, qt = true,
            pr = true, fm = true, xp = true, xt = true, xa = true, xd = true, xs = true,
            sk = true, sa = true, gt = true, gv = true, ac = true, dt = true, lt = true, rt = true }
        local function oldDecode(s)
            local e = {}
            for field in tostring(s):gmatch("[^,]+") do
                local k, v = field:match("^(%w+)=(.*)$")
                if not k then return nil end
                if OLD_NUM[k] then local n = S.unb36(v); if not n then return nil end; e[k] = n
                else e[k] = ns.Ledger.unesc(v) end
            end
            return e
        end
        -- What this version writes after 成交: pd on my J.
        w(ns, B, order(ns, "gb.deal", A, 5000, { st = "d", sa = now(ns) - 60 }))
        j(ns, A, { id = "gb.deal", cu = B, st = "d", ac = now(ns) - 999, dt = now(ns) - 100, sa = now(ns) - 100 })
        ok(O.crafter(O.get("gb.deal"), "paid"), "已收款 after 成交")
        local v = O.ledger:get(A, "J").v
        for part in v:gmatch("[^/]+") do
            local e = oldDecode(part)
            ok(e and e.id, "0.16.37 decodes it: " .. part)
            eq(O.encodeEntry(e), part, "and writes it back the same")
        end
        for k in pairs(OLD_NUM) do ok(has(O.encodeEntry({ id = "x", [k] = 1 }), k .. "=1"), k .. ": still a number") end
        -- 0.16.37's view of paid (w.pd or the job's pd), the same here.
        eq(O.get("gb.deal").paid, true, "paid as 0.16.37 reads it")
        -- 0.16.37's rule for someone else's closed order: 7 days after closing, gone.
        local function oldKeeps(view, t) return t - (view.closedAt or 0) < O.KEEP_CLOSED end
        w(ns, C, order(ns, "gc.owed", D, 5000, { pp = "1", st = "d", sa = now(ns) - 8 * DAY }))
        j(ns, D, { id = "gc.owed", cu = C, st = "d", ac = now(ns) - 9 * DAY, dt = now(ns) - 8 * DAY, sa = now(ns) - 8 * DAY })
        local ov = O.get("gc.owed")
        ok(not oldKeeps(ov, now(ns)), "0.16.37 drops a 8-day-old 成交 (no 待付款 there)")
        local _, _, others = O.rowsFor(A, "Player-" .. A, true)
        local here = false
        for _, r in ipairs(others) do if r.view.id == "gc.owed" then here = true end end
        ok(here, "this version keeps it: 待付款")
        -- An order from 0.16.37 (no pd): 未付款 here; COD-paid (W pd): 已付款.
        w(ns, C, order(ns, "gc.cod", D, 5000, { pp = "1", pd = "1" }))
        eq(O.payState(O.get("gc.cod")), "paid", "the customer's pd (COD): 已付款")
    end)

    ---------------------------------------------------------------------------
    -- 8. Layout: the list full (longest names, the largest amount, the words)
    ---------------------------------------------------------------------------

    test("gf006i GF-006-I layout: the list full: no overlap, nothing cut (未付款, 99999 gold), every button takes its click", function()
        fresh()
        local roster = wow.defaultRoster()
        roster[2].name = "綠皮獠牙隊長-測試伺服器" -- B: a 6-character name
        local ns = login({ roster = roster })
        local O, UI, K = ns.Orders, ns.OrdersUI, GFTESTL_KIT
        local big = 999999999 -- 99999 gold 99 silver 99 copper
        owedToMe(ns, "gb.check", big, 3600)
        w(ns, B, order(ns, "gb.deal", A, big, { st = "d", sa = now(ns) - 60 }))
        j(ns, A, { id = "gb.deal", cu = B, st = "d", ac = now(ns) - 999, dt = now(ns) - 100, sa = now(ns) - 100 })
        owedToMe(ns, "gb.making", big)
        mineFromB(ns, "ga.unpaid", big, 3600)
        mineFromB(ns, "ga.paid", 12345, 3600, nil, { pd = "1" })
        mineFromB(ns, "ga.free", 0, 3600)
        ns.Framework.open("orders")
        local p = ns.Framework.panel("orders")
        p._gfTheme = ns.Theme.FONT.button
        UI.refresh()
        local rows = rowsOf(ns)
        local function designed(s) return (s:find("」 × Button", 1, true) or s:find("Button × 「", 1, true)) and s:find("綠皮獠牙隊長", 1, true) end
        for _, id in ipairs({ "gb.check", "gb.deal", "gb.making", "ga.unpaid", "ga.paid", "ga.free" }) do
            local row = rows[id]
            ok(row, id .. " listed")
            ok(not row.fee:IsTruncated(), id .. ": the amount fits " .. wow.textWidth(row.fee:GetText(), row.fee._font) .. " <= " .. row.fee._fixedWidth)
            ok(not row.who:IsTruncated(), id .. ": the 6-character name fits")
            local lay = {}
            for _, s in ipairs(K.layoutProblems(p)) do if not designed(s) then lay[#lay + 1] = s end end
            eq(table.concat(lay, " | "), "", id .. ": layout")
            eq(table.concat(K.fitProblems(p), " | "), "", id .. ": fit")
            eq(table.concat((K.hitProblems(p)), " | "), "", id .. ": mouse")
            -- The words under the amount sit under it, not on the coin or the state.
            if row.pay:IsShown() then
                local a, b, s = K.rectOf(row.fee), K.rectOf(row.pay), K.rectOf(row.state)
                ok(b.t <= a.b + 1, id .. ": 未付款 under the amount")
                ok(b.r <= s.l, id .. ": left of the state")
            end
        end
        local btn
        for _, b in ipairs(rows["gb.check"].buttons) do if b.action == "paid" and b:IsShown() then btn = b end end
        ok(btn, "已收款 shown on 待交付")
        local r = K.rectOf(btn)
        eq(K.hitAt((r.l + r.r) / 2, (r.t + r.b) / 2), btn, "已收款 takes its click")
        ok(r.r <= K.rectOf(rows["gb.check"]).r, "inside the row")
    end)

    ---------------------------------------------------------------------------
    -- 9. The flow card: payment lines, each tagged, days from the constant
    ---------------------------------------------------------------------------

    test("gf006i GF-006-I flow card: the payment lines, each 【手動】 or 【自動】, days from UNPAID_DAYS", function()
        local ns = login()
        local FT = ns.FlowText
        local lines, pay = FT.lines("orders"), 0
        for _, l in ipairs(lines) do
            if not l.head then
                ok(l.tag == "manual" or l.tag == "auto", "tagged: " .. tostring(l.text))
                if has(l.text, "付款") or has(l.text, "已收款") then pay = pay + 1 end
            end
        end
        ok(pay >= 5, "payment lines: " .. pay)
        local function text() local out = {}; for _, l in ipairs(FT.lines("orders")) do out[#out + 1] = l.text or l.head end; return table.concat(out, "\n") end
        ok(has(text(), "交付後 2 天還沒付款"), "2 days")
        local keep = ns.Orders.STALE_DAYS
        ns.Orders.STALE_DAYS = { waiting = 2, making = 3, checking = 1, unpaid = 4 }
        ok(has(text(), "交付後 4 天還沒付款"), "follows the constant")
        ns.Orders.STALE_DAYS = keep
    end)
end
