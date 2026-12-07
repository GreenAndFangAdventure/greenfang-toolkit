-- GF-019-C (owner 2026-12-05: the customer mailed the gold, the row still
-- said 未付款): gold I (the customer) mail to the crafter of my unpaid orders
-- shows 已寄款 here until his 已付款 comes back. Kept only in this client
-- (Orders.part().pay[id].sent); nothing on the wire. COD and item-only
-- mails do not count; a returned mail, my own clear (after asking) and 30
-- days take it away. Offline only; not checked in the Forever client.
-- Made-up names and GUIDs.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C = "0000-0000000A", "0000-0000000B", "0000-0000000C"
    local RECIPE, ITEM, SKILL, DAY = 2660, 2862, 164, 86400

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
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
    local function now(ns) return ns.Orders.now() end
    -- I (A) ordered from `cf` (B by default); taken; handed over `ago` seconds ago when given.
    -- `age`: how long ago it was placed (older = placed earlier).
    local function mine(ns, id, price, opts)
        opts = opts or {}
        local t, cf = now(ns), opts.cf or B
        w(ns, A, { id = id, src = "g", ver = 1, cr = t - (opts.age or 3600), rc = RECIPE, it = ITEM, sk = SKILL, q = 1,
            cf = cf, pr = price, fe = price, st = opts.st or "o", sa = t - 3600 })
        local e = { id = id, cu = A, st = "a", ac = t - 3000, sa = t - 3000 }
        if opts.ago then e.st, e.dt, e.sa, e.ch = "d", t - opts.ago, t - opts.ago, "manual" end
        j(ns, cf, e)
        return ns.Orders.get(id)
    end
    local function paidBy(ns, cf, id)
        for _, x in ipairs(J[cf]) do if x.id == id then x.pd = "1"; return j(ns, cf, x) end end
    end
    local function fresh() W, J = {}, {} end

    local ns_after
    local function mailClient()
        local st = { send = {}, money = 0, cod = 0, inbox = {}, gold = 100000 }
        hooksecurefunc = function(name, fn)
            local orig = _G[name]
            _G[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
        end
        SendMail = function() end
        GetSendMailItem = function(i) local s = st.send[i]; if s then return "x", s.id, 1, s.n end end
        GetSendMailMoney = function() return st.money end
        GetSendMailCOD = function() return st.cod end
        GetInboxHeaderInfo = function(i)
            local m = st.inbox[i]
            if not m then return end
            return nil, nil, m.sender, "s", m.money or 0, 0, 30, 0, false, m.returned or false
        end
        GetInboxNumItems = function() return #st.inbox end
        GetInboxItem = function() end
        TakeInboxItem = function() end
        TakeInboxMoney = function(i)
            local m = st.inbox[i]
            if m then local n = m.money; ns_after(0.5, function() st.gold = st.gold + n; m.money = 0 end) end
        end
        GetMoney = function() return st.gold end
        C_Item = { GetItemCount = function() return 0 end }
        st.restore = function()
            hooksecurefunc, SendMail, GetSendMailItem, GetSendMailMoney, GetSendMailCOD = nil, nil, nil, nil, nil
            GetInboxHeaderInfo, GetInboxNumItems, GetInboxItem, TakeInboxItem, TakeInboxMoney = nil, nil, nil, nil, nil
            GetMoney, C_Item = nil, nil
        end
        return st
    end
    local function start()
        fresh()
        local st = mailClient()
        local ns = login()
        ns_after = ns.after
        ns.Delivery.installed = false; ns.Delivery.install()
        return ns, st
    end
    -- Mail `money` (copper) to `to`; ok = MAIL_SEND_SUCCESS, else MAIL_FAILED.
    local function send(st, to, money, failed)
        st.money = money
        SendMail(to, "s", "b")
        wow.fire(failed and "MAIL_FAILED" or "MAIL_SEND_SUCCESS")
        st.money, st.cod, st.send = 0, 0, {}
    end
    local function sentMoney(ns, id)
        local s = ns.Delivery.sentFor(ns.Orders.get(id))
        return s and s.money or nil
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

    test("gf019c GF-019-C gold mailed to the crafter: 已寄款 (words, tooltip, click); his 已付款 comes back: 已付款 and the mark is gone", function()
        local ns, st = start()
        local O, UI = ns.Orders, ns.OrdersUI
        mine(ns, "gc.one", 835)
        O.maintain()
        ns.Framework.open("orders")
        UI.refresh()
        eq(rowsOf(ns)["gc.one"].pay:GetText(), "未付款", "未付款 before")
        send(st, "測試乙", 1000)
        eq(sentMoney(ns, "gc.one"), 1000, "sent: 1000 copper on the order (more than its price)")
        eq(O.get("gc.one").paid, false, "nothing on the wire: still unpaid for everyone")
        UI.refresh()
        local row = rowsOf(ns)["gc.one"]
        eq(row.pay:GetText(), "已寄款", "the words: 已寄款")
        eq(row.payBtn._mouse, true, "the words take the mouse")
        local tip = plain(table.concat(row.payBtn.hintLines, "\n"))
        ok(has(tip, "等 測試乙 收信") and has(tip, "自動變成已付款"), "tooltip: " .. tip)
        ok(not has(tip, "比價格少"), "enough: no 「比價格少」")
        eq(row.state.label:GetText(), UI.STATE_NAME.making, "the state is unchanged (making)")
        -- B takes the gold and records it: 已付款, the mark goes.
        paidBy(ns, B, "gc.one")
        O.maintain()
        UI.refresh()
        eq(rowsOf(ns)["gc.one"].pay:GetText(), "已付款", "已付款 after his record")
        eq(ns.Delivery.sentFor(O.get("gc.one")), nil, "no mark")
        eq(O.part().pay["gc.one"].sent, nil, "the stored mark is cleared")
        ok(O.part().pay["gc.one"].paidAt ~= nil, "seen paid (the 「確認收到」 notice still comes)")
        st.restore()
    end)

    test("gf019c GF-019-C what does not count: COD, item-only mail, someone else, failed send, a crafter's mail to the customer", function()
        local ns, st = start()
        local O = ns.Orders
        mine(ns, "gc.x", 5000)
        -- COD: money asked of them, not sent.
        st.cod = 5000
        send(st, "測試乙", 5000)
        eq(sentMoney(ns, "gc.x"), nil, "COD: nothing")
        -- Items only.
        st.send = { { id = ITEM, n = 1 } }
        send(st, "測試乙", 0)
        eq(sentMoney(ns, "gc.x"), nil, "items only: nothing")
        -- Gold to someone else (not this order's crafter).
        send(st, "測試丙", 5000)
        eq(sentMoney(ns, "gc.x"), nil, "another member: nothing")
        -- The send failed.
        send(st, "測試乙", 5000, true)
        eq(sentMoney(ns, "gc.x"), nil, "MAIL_FAILED: nothing")
        -- An order I make for B (I am the crafter): my gold to B is not a payment of mine.
        w(ns, B, { id = "gc.forB", src = "g", ver = 1, cr = now(ns) - 3600, rc = RECIPE, it = ITEM, sk = SKILL, q = 1,
            cf = A, pr = 5000, fe = 5000, st = "o", sa = now(ns) - 3600 })
        j(ns, A, { id = "gc.forB", cu = B, st = "a", ac = now(ns) - 3000, sa = now(ns) - 3000 })
        -- Not taken yet (待接單): nothing either.
        w(ns, A, { id = "gc.open", src = "g", ver = 1, cr = now(ns) - 7200, rc = RECIPE, it = ITEM, sk = SKILL, q = 1,
            cf = C, pr = 5000, fe = 5000, st = "o", sa = now(ns) - 3600 })
        send(st, "測試丙", 5000)
        eq(sentMoney(ns, "gc.open"), nil, "not taken yet: nothing")
        -- Items and gold together to B: the gold counts, the items go the usual way.
        st.send = { { id = ITEM, n = 1 } }
        send(st, "測試乙", 5000)
        eq(sentMoney(ns, "gc.x"), 5000, "items + gold: the gold counts")
        eq(sentMoney(ns, "gc.forB"), nil, "never on B's order to me")
        eq(O.get("gc.forB").state, "checking", "the items: delivered to B as before (R-7.3)")
        st.restore()
    end)

    test("gf019c GF-019-C several orders to one crafter: the exactly-priced one; else oldest first, the money counted once", function()
        local ns, st = start()
        local O = ns.Orders
        mine(ns, "gc.a", 1000, { age = 9000 })
        mine(ns, "gc.b", 3000, { age = 8000 })
        mine(ns, "gc.c", 2000, { age = 7000 })
        -- Exactly one order of 3000: that one.
        send(st, "測試乙", 3000)
        eq(sentMoney(ns, "gc.a"), nil, "exact: not the oldest")
        eq(sentMoney(ns, "gc.b"), 3000, "exact: the 3000 one")
        -- 2500: no exact one left; oldest first: a gets 1000, c 1500 (b already covered).
        send(st, "測試乙", 2500)
        eq(sentMoney(ns, "gc.a"), 1000, "oldest filled")
        eq(sentMoney(ns, "gc.b"), 3000, "covered: unchanged")
        eq(sentMoney(ns, "gc.c"), 1500, "the rest on the next (short)")
        local tip = plain(table.concat(ns.OrdersUI.sentHint(O.get("gc.c"), ns.Delivery.sentFor(O.get("gc.c"))), "\n"))
        ok(has(tip, "比價格少"), "short: the tooltip says so: " .. tip)
        -- 700 more: c needs 500, the 200 over stays on c (counted once).
        send(st, "測試乙", 700)
        eq(sentMoney(ns, "gc.c"), 1200 + 1000, "c: 2200 (500 needed + 200 over)")
        local total = (sentMoney(ns, "gc.a") or 0) + (sentMoney(ns, "gc.b") or 0) + (sentMoney(ns, "gc.c") or 0)
        eq(total, 3000 + 2500 + 700, "every copper counted exactly once")
        -- Two orders of the same price: never a guess on the exact rule; oldest first.
        fresh()
        ns = login(); ns_after = ns.after
        ns.Delivery.installed = false; ns.Delivery.install()
        mine(ns, "gc.p1", 1000, { age = 9000 })
        mine(ns, "gc.p2", 1000, { age = 8000 })
        send(st, "測試乙", 1000)
        eq(sentMoney(ns, "gc.p1"), 1000, "same price twice: the oldest")
        eq(sentMoney(ns, "gc.p2"), nil, "not both")
        st.restore()
    end)

    test("gf019c GF-019-C taking it back: my click asks first; a returned mail; 30 days", function()
        local ns, st = start()
        local O, UI = ns.Orders, ns.OrdersUI
        mine(ns, "gc.m", 5000)
        send(st, "測試乙", 5000)
        ns.Framework.open("orders")
        UI.refresh()
        local row = rowsOf(ns)["gc.m"]
        eq(row.payBtn._scripts.OnClick(row.payBtn), "confirm", "asks first")
        local f = ns.Widgets.confirmFrame()
        ok(f:IsShown() and has(plain(f.text._text), "清除") and has(plain(f.text._text), "已寄款"), "the question: " .. plain(f.text._text))
        wow.click(f.no)
        eq(sentMoney(ns, "gc.m"), 5000, "取消: still 已寄款")
        row = rowsOf(ns)["gc.m"]
        row.payBtn._scripts.OnClick(row.payBtn)
        wow.click(ns.Widgets.confirmFrame().yes)
        eq(sentMoney(ns, "gc.m"), nil, "確定: cleared")
        eq(rowsOf(ns)["gc.m"].pay:GetText(), "未付款", "未付款 again")
        eq(O.get("gc.m").paid, false, "nothing else changed")
        -- A returned mail of mine: taking its gold back clears the mark.
        send(st, "測試乙", 5000)
        eq(sentMoney(ns, "gc.m"), 5000, "sent again")
        st.inbox = { { sender = "測試乙", money = 5000, returned = true } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        eq(sentMoney(ns, "gc.m"), nil, "returned mail taken: cleared")
        -- Returned money from someone else does not touch it.
        send(st, "測試乙", 5000)
        st.inbox = { { sender = "測試丙", money = 5000, returned = true } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        eq(sentMoney(ns, "gc.m"), 5000, "someone else's returned mail: unchanged")
        -- B's ordinary gold to me (not returned) is not my money back.
        st.inbox = { { sender = "測試乙", money = 5000 } }
        wow.fire("MAIL_INBOX_UPDATE")
        TakeInboxMoney(1)
        wow.advance(4)
        eq(sentMoney(ns, "gc.m"), 5000, "not returned: unchanged")
        -- 30 days: back to 未付款.
        local o = O.local_()
        ns.isTestBuild = function() return true end -- GF-030-B (R13-27): only a test build shifts
        o.debugShift = (o.debugShift or 0) + 29 * DAY
        eq(sentMoney(ns, "gc.m"), 5000, "29 days: still 已寄款")
        o.debugShift = o.debugShift + 2 * DAY
        eq(sentMoney(ns, "gc.m"), nil, "31 days: 未付款 again")
        eq(O.part().pay["gc.m"].sent, nil, "the stored mark is gone")
        st.restore()
    end)

    test("gf019c GF-019-C 待付款 (成交, unpaid): the state says 已寄款 too; a cancelled or free order is never 已寄款; saved across a reload", function()
        local ns, st = start()
        local O, UI = ns.Orders, ns.OrdersUI
        mine(ns, "gc.deal", 5000, { ago = 3600, st = "d" })
        ok(O.awaitingPay(O.get("gc.deal")), "待付款")
        mine(ns, "gc.free", 0, { age = 100 })
        send(st, "測試乙", 5000)
        eq(sentMoney(ns, "gc.deal"), 5000, "the 待付款 order")
        eq(sentMoney(ns, "gc.free"), nil, "free: never")
        ns.Framework.open("orders")
        UI.refresh()
        local row = rowsOf(ns)["gc.deal"]
        eq(row.pay:GetText(), "已寄款", "the words")
        eq(row.state.label:GetText(), "已寄款", "the state: 已寄款 instead of 待付款")
        eq(O.keepUntil(O.get("gc.deal")), math.huge, "still kept on the list (not paid)")
        -- Kept in the save: a reload still shows it.
        ns = login(nil, wow.logout())
        eq(ns.Delivery.sentFor(ns.Orders.get("gc.deal")) and ns.Delivery.sentFor(ns.Orders.get("gc.deal")).money, 5000,
            "after a reload: still 已寄款")
        -- Cancelled: gone.
        W[A][1].st = "x"; w(ns, A, W[A][1])
        eq(ns.Delivery.sentFor(ns.Orders.get("gc.deal")), nil, "cancelled: no mark")
        -- Nothing about it on the wire.
        ok(not has(ns.Orders.ledger:get(A, "W").v, "sent"), "my W says nothing about it")
        st.restore()
    end)
end
