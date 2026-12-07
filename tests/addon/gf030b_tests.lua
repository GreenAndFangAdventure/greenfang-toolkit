-- GF-030-B (GF-REVIEW-13 batch 2, D-029): 委託付款與交貨.
--   R13-1  the crafter keeps a short J stub of a paid 成交 while the customer's
--          W still has the order (the customer was away when it was paid)
--   R13-13 a closed guild order keeps its locked crafter (no re-lock to another)
--   R13-15 money in a trade pays the orders handed over in that trade first
--   R13-16 COD: the crafter's COD money is not another order's payment; the
--          customer's COD marks an order whose price it covers
--   R13-17 a returned mail takes back the mailed order, not the oldest of the item
--   R13-18 after 退回 the next hand-over is counted again
--   R13-19 a guild order is locked only after the same crafter is seen twice
--   R13-27 the test clock shift does nothing in a release build (and is cleared)
--   R13-28 the legacy guild's local order data belongs to one realm
-- Offline only; not checked in the Forever client. Made-up names and GUIDs.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local RECIPE, ITEM, ITEM2, SKILL, DAY = 2660, 2862, 2863, 164, 86400

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        if ns.Adventure then ns.Adventure.resetSession() end
        return ns
    end
    local function peer(ns, a, g, v)
        wow.state.now = wow.state.now + 1
        return ns.Orders.ledger:offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    local W, J = {}, {}
    local function fresh() W, J = {}, {} end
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
    local function setList(ns, a, g, list)
        local store = g == "W" and W or J
        store[a] = list
        if a == A then return ns.Orders.ledger:put(g, ns.Orders.encodeList(list)) end
        return peer(ns, a, g, ns.Orders.encodeList(list))
    end
    local function now(ns) return ns.Orders.now() end
    local function order(ns, id, cf, price, extra)
        local t = now(ns)
        local e = { id = id, src = "g", ver = 1, cr = t - 3600, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, cf = cf,
            pr = price, fe = price, st = "o", sa = t - 3600 }
        for k, v in pairs(extra or {}) do e[k] = v end
        return e
    end
    local function myJ(ns, id)
        for _, x in ipairs(ns.Orders.listOf(A, "J")) do if x.id == id then return x end end
    end
    local function myW(ns, id)
        for _, x in ipairs(ns.Orders.listOf(A, "W")) do if x.id == id then return x end end
    end
    local function inHistory(ns, id)
        for _, list in pairs(ns.Orders.local_().history) do
            for _, x in ipairs(list) do if x.id == id then return true end end
        end
        return false
    end

    ---------------------------------------------------------------------------
    -- R13-1 J stub
    ---------------------------------------------------------------------------

    test("gf030b R13-1 the crafter keeps a short J stub of a paid 成交 while the customer's W has it", function()
        fresh()
        local ns = login()
        local O = ns.Orders
        local t = now(ns)
        -- B ordered from me, 成交 10 days ago, I recorded the money (J.pd); B has not been back since.
        w(ns, B, order(ns, "gb.paid", A, 5000, { cr = t - 12 * DAY, st = "d", sa = t - 10 * DAY, ch = "trade", gt = 1 }))
        j(ns, A, { id = "gb.paid", cu = B, st = "d", ac = t - 11 * DAY, sa = t - 10 * DAY, dt = t - 10 * DAY,
            ch = "trade", gv = 1, pd = "1" })
        -- A cancelled one, closed as long ago: pruned as before.
        w(ns, B, order(ns, "gb.gone", A, 5000, { cr = t - 12 * DAY, st = "x", sa = t - 10 * DAY }))
        j(ns, A, { id = "gb.gone", cu = B, st = "a", ac = t - 11 * DAY, sa = t - 11 * DAY })
        O.maintain()
        local e = myJ(ns, "gb.paid")
        ok(e ~= nil, "the paid 成交 stays in my J")
        eq(e and e.pd, "1", "with pd")
        eq(e and e.st, "d", "and its state")
        eq(e and e.gv, nil, "short: no hand-over count")
        eq(e and e.ch, nil, "short: no hand-over way")
        ok(inHistory(ns, "gb.paid"), "in my history already")
        eq(myJ(ns, "gb.gone"), nil, "a cancelled order is pruned as before")
        eq(O.get("gb.paid").paid, true, "still paid for everyone who looks")
        -- The customer comes back, sees it paid, moves it to history (W without it): the stub goes.
        setList(ns, B, "W", {})
        O.maintain()
        eq(myJ(ns, "gb.paid"), nil, "the customer's W has no such order: the stub is gone")
    end)

    test("gf030b R13-1 a stub lasts at most STUB_KEEP; an unpaid 成交 is never a stub", function()
        fresh()
        local ns = login()
        local O = ns.Orders
        local t = now(ns)
        ok(O.STUB_KEEP and O.STUB_KEEP >= 30 * DAY, "STUB_KEEP set")
        local old = O.STUB_KEEP + DAY
        w(ns, B, order(ns, "gb.old", A, 5000, { cr = t - old - DAY, st = "d", sa = t - old }))
        j(ns, A, { id = "gb.old", cu = B, st = "d", ac = t - old - 100, sa = t - old, dt = t - old, pd = "1" })
        w(ns, B, order(ns, "gb.due", A, 5000, { cr = t - 12 * DAY, st = "d", sa = t - 10 * DAY }))
        j(ns, A, { id = "gb.due", cu = B, st = "d", ac = t - 11 * DAY, sa = t - 10 * DAY, dt = t - 10 * DAY, gv = 1 })
        O.maintain()
        eq(myJ(ns, "gb.old"), nil, "older than STUB_KEEP: dropped")
        local due = myJ(ns, "gb.due")
        ok(due ~= nil and due.gv == 1, "待付款 is kept whole, as before")
    end)

    test("gf030b R13-1 customer side: with the crafter's stub the paid 成交 leaves 待付款 (an old crafter without it: as before)", function()
        fresh()
        local ns = login()
        local O = ns.Orders
        local t = now(ns)
        w(ns, A, order(ns, "ga.o1", B, 5000, { cr = t - 7200, st = "d", sa = t - 60 }))
        j(ns, B, { id = "ga.o1", cu = A, st = "d", ac = t - 3000, sa = t - 3600, dt = t - 3600, ch = "manual" })
        O.notifyScan(); O.maintain()
        eq(O.payState(O.get("ga.o1")), "unpaid", "seen unpaid")
        -- The crafter (new version) marked it paid and later cut it to a stub.
        setList(ns, B, "J", { { id = "ga.o1", cu = A, st = "d", ac = t - 3000, sa = t - 3600, dt = t - 3600, pd = "1" } })
        O.maintain()
        local v = O.get("ga.o1")
        eq(v.paid, true, "paid by the stub")
        ok(O.keepUntil(v) < math.huge, "not 待付款 forever")
    end)

    ---------------------------------------------------------------------------
    -- R13-13 closed guild order keeps its lock
    ---------------------------------------------------------------------------

    test("gf030b R13-13 a closed guild order keeps the locked crafter when his J is gone", function()
        local ns = login()
        local O = ns.Orders
        local w0 = { id = "g1", cr = 1763000000, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, cf = "*", fe = 0,
            st = "d", sa = 1763000900, lk = C, lt = 1763000300 }
        local jobs = { [D] = { id = "g1", cu = A, st = "a", ac = 1763000100, sa = 1763000100 } }
        local v = O.view(w0, jobs, A)
        eq(v.crafter, C, "成交 with C: still C (not D's old accept)")
        eq(v.state, "deal", "deal")
        -- An open guild order whose locked crafter's J is gone: as before (falls back).
        local w1 = { id = "g2", cr = 1763000000, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, cf = "*", fe = 0,
            st = "o", sa = 1763000000, lk = C, lt = 1763000300 }
        eq(O.view(w1, { [D] = { id = "g2", cu = A, st = "a", ac = 1763000100, sa = 1763000100 } }, A).crafter, D, "open: as before")
    end)

    test("gf030b R13-13 maintain never re-locks a closed guild order", function()
        fresh()
        local ns = login()
        local O = ns.Orders
        ns.ordersStarted = true
        local t = now(ns)
        w(ns, A, order(ns, "ga.g", "*", 5000, { st = "x", sa = t - 60, lk = C, lt = t - 1000 }))
        j(ns, D, { id = "ga.g", cu = A, st = "a", ac = t - 2000, sa = t - 2000 })
        O.maintain(); O.maintain()
        eq(myW(ns, "ga.g").lk, C, "still locked to C")
    end)

    ---------------------------------------------------------------------------
    -- R13-15 trade money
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
    -- I give `mine` ({ { id, n } }) and they give `money`.
    local function trade(st, mine, money)
        st.mine, st.money = mine, money
        for _, s in ipairs(mine) do st.bags[s.id] = s.n end
        wow.fire("TRADE_SHOW")
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        for _, s in ipairs(mine) do st.bags[s.id] = 0 end
        wow.fire("UI_INFO_MESSAGE", 0, ERR_TRADE_COMPLETE)
        wow.fire("TRADE_CLOSED")
        wow.advance(4)
        st.mine, st.money = {}, 0
    end
    local function owed(ns, id, item, price, created)
        local t = now(ns)
        w(ns, B, order(ns, id, A, price, { it = item, cr = created }))
        j(ns, A, { id = id, cu = B, st = "a", ac = created + 10, sa = created + 10 })
    end

    test("gf030b R13-15 trade money pays the order handed over in that trade, not the oldest owed", function()
        fresh()
        local ns = login()
        local st = tradeClient()
        local O = ns.Orders
        local t = now(ns)
        owed(ns, "gb.old", ITEM, 3000, t - 7200)
        owed(ns, "gb.new", ITEM2, 5000, t - 3600)
        st.partner = "測試乙"
        trade(st, { { id = ITEM2, n = 1 } }, 5000)
        eq(O.get("gb.new").state, "checking", "handed over")
        eq(O.get("gb.new").paid, true, "the order of this trade is paid")
        eq(O.get("gb.old").paid, false, "the older one is not")
        st.restore()
    end)

    test("gf030b R13-15 trade money covering two handed-over orders pays both; money alone that fits none: nothing, told", function()
        fresh()
        local ns = login()
        local st = tradeClient()
        local O = ns.Orders
        local t = now(ns)
        owed(ns, "gb.a", ITEM, 3000, t - 7200)
        owed(ns, "gb.b", ITEM2, 5000, t - 3600)
        -- (all set up first: the helper rewrites my whole J from its own copy)
        owed(ns, "gb.c", ITEM, 3000, t - 1800)
        owed(ns, "gb.d", ITEM2, 5000, t - 900)
        st.partner = "測試乙"
        trade(st, { { id = ITEM, n = 1 }, { id = ITEM2, n = 1 } }, 8000)
        eq(O.get("gb.a").paid, true, "first paid")
        eq(O.get("gb.b").paid, true, "second paid too")
        eq(O.get("gb.c").paid, false, "a newer one of the same item is not")
        local pushed = 0
        local oldPush = ns.Notify.push
        ns.Notify.push = function(x) if tostring(x.key):find("^tradepay|") then pushed = pushed + 1 end return oldPush(x) end
        trade(st, {}, 4000)
        eq(O.get("gb.c").paid, false, "4000 fits neither: not the oldest")
        eq(O.get("gb.d").paid, false, "nor the other")
        eq(pushed, 1, "the crafter is told to press 已收款")
        trade(st, {}, 5000)
        local codes = {}
        for _, x in ipairs(O.local_().trades) do codes[#codes + 1] = tostring(x.kind) .. ":" .. tostring(x.code) end
        eq(O.get("gb.d").paid, true, "exactly one price: that one (" .. table.concat(codes, ",") .. ")")
        eq(O.get("gb.c").paid, false, "the other stays")
        ns.Notify.push = oldPush
        st.restore()
    end)

    ---------------------------------------------------------------------------
    -- R13-16 COD (未實機驗證: the COD money mail's sender and amount)
    ---------------------------------------------------------------------------

    local function sendClient(items, money, cod)
        GetSendMailItem = function(i) local s = items[i]; if s then return "x", s.id, nil, s.n end end
        GetSendMailMoney = function() return money end
        GetSendMailCOD = function() return cod end
        return function() GetSendMailItem, GetSendMailMoney, GetSendMailCOD = nil, nil, nil end
    end

    test("gf030b R13-16 crafter: the COD money of my mail is not another owed order's payment", function()
        fresh()
        local ns = login()
        local O, Dl = ns.Orders, ns.Delivery
        local t = now(ns)
        owed(ns, "gb.cod", ITEM, 5000, t - 7200)
        owed(ns, "gb.other", ITEM2, 5000, t - 3600)
        local restore = sendClient({ { id = ITEM, n = 1 } }, 0, 5000)
        Dl.onSendMail("測試乙")
        Dl.onMailSent()
        restore()
        eq(O.get("gb.cod").state, "checking", "mailed")
        -- B took it and paid the COD: B's W says paid.
        local we = W[B][1]
        we.pd = "1"
        setList(ns, B, "W", W[B])
        eq(O.get("gb.cod").paid, true, "paid by the customer's COD")
        -- The COD money arrives in my mailbox from B.
        local r = Dl.payFromMail(B, 5000)
        eq(r, "cod", "recognised as my COD")
        eq(O.get("gb.other").paid, false, "the other order is not paid by it")
        -- A second mail of 5000 is a real payment again.
        eq(Dl.payFromMail(B, 5000), "paid", "the next gold pays the other one")
        eq(O.get("gb.other").paid, true, "paid")
    end)

    test("gf030b R13-16 crafter: COD money before the customer's record came marks the COD order", function()
        fresh()
        local ns = login()
        local O, Dl = ns.Orders, ns.Delivery
        local t = now(ns)
        owed(ns, "gb.cod", ITEM, 4000, t - 7200)
        owed(ns, "gb.other", ITEM2, 4000, t - 3600)
        local restore = sendClient({ { id = ITEM2, n = 1 } }, 0, 4000)
        Dl.onSendMail("測試乙"); Dl.onMailSent()
        restore()
        eq(Dl.payFromMail(B, 4000), "cod", "my COD")
        eq(O.get("gb.other").paid, true, "the mailed order (ITEM2) is paid")
        eq(O.get("gb.cod").paid, false, "the other is not")
    end)

    test("gf030b R13-16 customer: COD marks the order whose price it covers, never a guess", function()
        fresh()
        local ns = login()
        local O, Dl = ns.Orders, ns.Delivery
        local t = now(ns)
        local function mine(id, price, created)
            w(ns, A, order(ns, id, B, price, { cr = created }))
            j(ns, B, { id = id, cu = A, st = "m", ac = created + 10, sa = t - 60, dt = t - 60, ch = "mail", gv = 1 })
        end
        mine("ga.big", 5000, t - 7200)
        mine("ga.small", 3000, t - 3600)
        Dl.settleOne({ sender = B, returned = false, items = { { id = ITEM, n = 1 } }, cod = 3000 }, { [ITEM] = true })
        eq(O.get("ga.big").paid, false, "the oldest of the item is not paid by a COD under its price")
        eq(O.get("ga.small").paid, true, "the one whose price is the COD")
        fresh()
        ns = login()
        O, Dl = ns.Orders, ns.Delivery
        t = now(ns)
        mine("ga.one", 5000, t - 7200)
        Dl.settleOne({ sender = B, returned = false, items = { { id = ITEM, n = 1 } }, cod = 100 }, { [ITEM] = true })
        eq(O.get("ga.one").paid, false, "a COD far under the price is not 已付款")
    end)

    ---------------------------------------------------------------------------
    -- R13-17 returned mail
    ---------------------------------------------------------------------------

    test("gf030b R13-17 a returned mail takes back the mailed order, not the oldest of the item", function()
        fresh()
        local ns = login()
        local O, Dl = ns.Orders, ns.Delivery
        local t = now(ns)
        w(ns, B, order(ns, "gb.trade", A, 0, { cr = t - 7200 }))
        j(ns, A, { id = "gb.trade", cu = B, st = "d", ac = t - 7000, sa = t - 600, dt = t - 600, ch = "trade", gv = 1 })
        w(ns, B, order(ns, "gb.mail", A, 0, { cr = t - 3600 }))
        j(ns, A, { id = "gb.mail", cu = B, st = "m", ac = t - 3500, sa = t - 300, dt = t - 300, ch = "mail", gv = 1 })
        Dl.settleOne({ sender = B, returned = true, items = { { id = ITEM, n = 1 } }, cod = 0 }, {})
        eq(O.get("gb.trade").state, "checking", "the traded one stays handed over")
        eq(O.get("gb.trade").gave, 1, "its count stays")
        eq(O.get("gb.mail").state, "making", "the mailed one is taken back")
        eq(O.get("gb.mail").gave, 0, "its count too")
    end)

    test("gf030b R13-17 a returned mail of two takes back both mailed orders", function()
        fresh()
        local ns = login()
        local O, Dl = ns.Orders, ns.Delivery
        local t = now(ns)
        for i, id in ipairs({ "gb.m1", "gb.m2" }) do
            w(ns, B, order(ns, id, A, 0, { cr = t - 7200 + i }))
            j(ns, A, { id = id, cu = B, st = "m", ac = t - 7000, sa = t - 300, dt = t - 300, ch = "mail", gv = 1 })
        end
        Dl.settleOne({ sender = B, returned = true, items = { { id = ITEM, n = 2 } }, cod = 0 }, {})
        eq(O.get("gb.m1").state, "making", "first taken back")
        eq(O.get("gb.m2").state, "making", "second taken back")
    end)

    ---------------------------------------------------------------------------
    -- R13-18 hand-over after 退回
    ---------------------------------------------------------------------------

    test("gf030b R13-18 after 退回 the next hand-over is counted (crafter and customer)", function()
        fresh()
        local ns = login()
        local O, Dl = ns.Orders, ns.Delivery
        local t = now(ns)
        -- Crafter side: B returned my hand-over.
        w(ns, B, order(ns, "gb.r", A, 0, { cr = t - 7200, st = "r", sa = t - 60, rt = t - 60, gt = 1 }))
        j(ns, A, { id = "gb.r", cu = B, st = "d", ac = t - 7000, sa = t - 600, dt = t - 600, ch = "trade", gv = 1 })
        local v = O.get("gb.r")
        eq(v.state, "making", "returned: 製作中 again")
        eq(v.gave, 0, "nothing counted as handed over since the return")
        eq(Dl.apply(B, nil, { [ITEM] = 1 }, "trade", true), 1, "the new hand-over is counted")
        eq(O.get("gb.r").state, "checking", "handed over again")
        eq(O.get("gb.r").gave, 1, "one")
        -- Customer side: I return, then receive it again.
        w(ns, A, order(ns, "ga.r", B, 0, { cr = t - 7200, gt = 1 }))
        j(ns, B, { id = "ga.r", cu = A, st = "d", ac = t - 7000, sa = t - 600, dt = t - 600, ch = "trade", gv = 1 })
        ok(O.customer("ga.r", "return"), "returned")
        eq(myW(ns, "ga.r").gt, nil, "my received count starts again")
        eq(Dl.apply(B, { [ITEM] = 1 }, nil, "trade", true), 1, "the new hand-over is counted")
        eq(O.get("ga.r").state, "deal", "成交")
    end)

    ---------------------------------------------------------------------------
    -- R13-19 lock after two sightings
    ---------------------------------------------------------------------------

    test("gf030b R13-19 a guild order is locked only after the catch-up and the same crafter seen twice", function()
        fresh()
        local ns = login()
        local O = ns.Orders
        local t = now(ns)
        w(ns, A, order(ns, "ga.lock", "*", 0))
        j(ns, C, { id = "ga.lock", cu = A, st = "a", ac = t - 100, sa = t - 100 })
        ns.ordersStarted = nil
        O.maintain(); O.maintain()
        eq(myW(ns, "ga.lock").lk, nil, "before the catch-up started: not locked")
        ns.ordersStarted = true
        O.maintain()
        eq(myW(ns, "ga.lock").lk, nil, "first sighting: not yet")
        -- D's earlier accept arrives late (the catch-up): D is the crafter now.
        j(ns, D, { id = "ga.lock", cu = A, st = "a", ac = t - 200, sa = t - 200 })
        O.maintain()
        eq(myW(ns, "ga.lock").lk, nil, "another crafter than last time: not yet")
        O.maintain()
        eq(myW(ns, "ga.lock").lk, D, "the same crafter twice: locked")
    end)

    ---------------------------------------------------------------------------
    -- R13-27 test clock shift
    ---------------------------------------------------------------------------

    test("gf030b R13-27 a saved clock shift does nothing in a release build and is cleared", function()
        local ns = login()
        local O = ns.Orders
        O.local_().debugShift = 30 * DAY
        eq(O.now(), ns.Share.serverNow(), "release: the real time")
        eq(O.local_().debugShift, nil, "release: the leftover shift is cleared")
        ns.isTestBuild = function() return true end
        O.local_().debugShift = 30 * DAY
        eq(O.now(), ns.Share.serverNow() + 30 * DAY, "test build: shifted")
    end)

    ---------------------------------------------------------------------------
    -- R13-28 legacy guild per realm
    ---------------------------------------------------------------------------

    test("gf030b R13-28 the legacy guild's top-level order data belongs to one realm", function()
        local ns = login()
        local O = ns.Orders
        local top = O.local_()
        eq(O.part(), top, "legacy guild on its realm: the top level")
        top.pay["gx.1"] = { wait = true }
        local saved = wow.logout()
        local p = wow.defaultPlayer()
        p.realm = "別的伺服器"
        ns = login({ player = p }, saved)
        O = ns.Orders
        ok(O.part() ~= O.local_(), "the same guild name on another realm: its own part")
        eq(O.part().pay["gx.1"], nil, "it does not see the first realm's records")
    end)
end
