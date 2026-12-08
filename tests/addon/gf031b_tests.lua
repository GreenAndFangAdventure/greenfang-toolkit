-- GF-031-B (GF-REVIEW-13 第 5 批 防冒名＋零星, DECISIONS D-029 「只擋明顯的」):
--   R13-10 a crafting order's id cannot be taken by another author's W
--   R13-11 the custodian reserves a 會長／審核 approval only when it came
--          straight from the one who approved; the approver sends it again
--          while the custodian is online; nobody approves their own request
--   R13-12 a crafter's J with times that cannot be true is not used (an
--          accept at 0, a 14-day close dated before the order or ahead)
--   R13-7  (委託) Orders.mergeSelf: field by field; an order I moved to
--          history does not come back from an older copy
--   GF-030-A's gap: a newer copy of my own W from before this login is
--          merged into mine, not taken whole
--   R13-29 the 推薦 log goes out only with the current guild's deals
-- Offline only (made-up names, GUIDs and item IDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D, E, F = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E", "0000-0000000F"
    local NAME_B = "測試乙-測試伺服器"
    local NAME_E = "測試戊-測試伺服器"
    local RECIPE, ITEM, SKILL, DAY = 2660, 2862, 164, 86400

    ---------------------------------------------------------------------------
    -- Orders helpers (as gf030b)
    ---------------------------------------------------------------------------

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        if ns.Adventure then ns.Adventure.resetSession() end
        return ns
    end
    local function peer(ns, a, g, list, t)
        wow.state.now = wow.state.now + 1
        local v = ns.Orders.encodeList(list)
        return ns.Orders.ledger:offer(a, g, t or ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    local function vMsg(ns, a, g, t, v)
        return "L1~V~" .. a .. "~" .. g .. "~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
    end
    local function myW(ns, id)
        for _, x in ipairs(ns.Orders.listOf(A, "W")) do if x.id == id then return x end end
    end
    local function place(ns, cf)
        return assert(ns.Orders.place({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1, crafter = cf or B, price = 5000 }))
    end

    ---------------------------------------------------------------------------
    -- R13-10: order ids
    ---------------------------------------------------------------------------

    test("gf031b R13-10 another author's W with my order's id does not take the order over", function()
        local ns = login()
        local O = ns.Orders
        local id = place(ns, B)
        ok(id:find("^g" .. ns.Share.hash(A) .. "%."), "my id names me (" .. id .. ")")
        wow.advance(2)
        -- D (a changed toolkit) sends its own W with my id, cancelled, to another crafter.
        local fake = ns.copy(myW(ns, id))
        fake.st, fake.sa, fake.cf = "x", O.now(), C
        eq(peer(ns, D, "W", { fake }), "new", "stored and relayed as before (the record itself is fine)")
        local v = O.get(id)
        eq(v.customer, A, "still my order")
        eq(v.crafter, B, "still to B")
        ok(v.state ~= "cancel", "not cancelled by D (" .. tostring(v.state) .. ")")
        -- Not uploaded under D either.
        local up = O.craftingFor(D)
        ok(not (up and up.orders and up.orders[id]), "D's copy not uploaded")
        ok(O.craftingFor(A).orders[id], "mine uploaded")
    end)

    test("gf031b R13-10 ids of the first 0.11.0 build and ids naming nobody known are used as before", function()
        local ns = login()
        local O = ns.Orders
        place(ns, B) -- A has records here
        local t = O.now()
        local function e(id) return { id = id, src = "g", ver = 1, cr = t - 60, rc = RECIPE, it = ITEM, sk = SKILL, q = 1,
            cf = "*", pr = 10, fe = 10, st = "o", sa = t - 60 } end
        eq(peer(ns, D, "W", { e("g" .. D .. ".abc1"), e("gzz.x1") }), "new", "D's W")
        eq(O.get("g" .. D .. ".abc1").customer, D, "author id in the id (0.11.0 first build)")
        eq(O.get("gzz.x1").customer, D, "a prefix naming nobody here")
        ok(O.ownsId(D, "g" .. ns.Share.hash(D) .. ".k1"), "the usual id")
        ok(O.ownsId(D, "w123.4"), "web ids are not checked here")
        ok(not O.ownsId(D, "g" .. ns.Share.hash(A) .. ".k1"), "an id naming A (who has records here) is not D's")
    end)

    ---------------------------------------------------------------------------
    -- R13-12: J times
    ---------------------------------------------------------------------------

    test("gf031b R13-12 an accept at 0 does not take a guild order from the crafter who accepted first", function()
        local ns = login()
        local O = ns.Orders
        local id = place(ns, "*")
        wow.advance(30)
        local t = O.now()
        eq(peer(ns, C, "J", { { id = id, cu = A, st = "a", ac = t, sa = t } }), "new", "C accepts")
        eq(O.get(id).crafter, C, "C has it")
        eq(peer(ns, D, "J", { { id = id, cu = A, st = "a", ac = 0, sa = 0 } }), "new", "D: accepted at 0")
        eq(O.get(id).crafter, C, "still C")
        -- An accept dated far after the record it came in: not used either.
        eq(peer(ns, D, "J", { { id = id, cu = A, st = "a", ac = t + 20 * DAY, sa = t + 20 * DAY } }), "new", "D: dated ahead")
        eq(O.get(id).crafter, C, "still C")
        -- An honest later accept is still a later accept (loses to C, as before).
        eq(peer(ns, D, "J", { { id = id, cu = A, st = "a", ac = O.now(), sa = O.now() } }), "new", "D: a real accept")
        eq(O.get(id).crafter, C, "C was first")
        ok(O.get(id).declined[D] == nil, "D's real entry is used (not declined)")
    end)

    test("gf031b R13-12 a forged 14-day close does not turn the customer's cancel into a deal", function()
        local ns = login()
        local O = ns.Orders
        local id = place(ns, B)
        wow.advance(30)
        local cr = myW(ns, id).cr
        eq(peer(ns, B, "J", { { id = id, cu = A, st = "a", ac = cr + 5, sa = cr + 5 } }), "new", "B accepts")
        wow.advance(60)
        ok(O.customer(id, "cancel"), "I cancel")
        eq(O.get(id).state, "cancel", "cancelled")
        -- B: delivered at 1, closed (crafter's 14 days) before my cancel.
        eq(peer(ns, B, "J", { { id = id, cu = A, st = "c", ac = cr + 5, dt = 1, sa = cr + 10 } }), "new", "B's forged close")
        eq(O.get(id).state, "cancel", "still cancelled (delivered before the order was made)")
        -- Dated at the order's time but closed 15 days ahead of the record.
        eq(peer(ns, B, "J", { { id = id, cu = A, st = "c", ac = cr + 5, dt = cr + 6, sa = cr + 15 * DAY } }), "new", "ahead")
        eq(O.get(id).state, "cancel", "still cancelled (closed after its record)")
        -- An honest 14-day close still works on an open order (real times).
        local id2 = place(ns, B)
        local cr2 = myW(ns, id2).cr
        peer(ns, B, "J", { { id = id2, cu = A, st = "d", ac = cr2 + 1, dt = cr2 + 2, sa = cr2 + 2 } })
        wow.state.now = wow.state.now + 15 * DAY
        peer(ns, B, "J", { { id = id2, cu = A, st = "c", ac = cr2 + 1, dt = cr2 + 2, sa = O.now() } })
        eq(O.get(id2).state, "deal", "the real timeout close")
        eq(O.get(id2).closeHow, "timeout", "by the crafter's 14 days")
    end)

    ---------------------------------------------------------------------------
    -- R13-7 (委託) mergeSelf
    ---------------------------------------------------------------------------

    test("gf031b R13-7 an order I moved to history does not come back from an older copy of my W", function()
        local ns = login()
        local O = ns.Orders
        local id = place(ns, B)
        wow.advance(5)
        local old = O.ledger:get(A, "W")
        ok(O.customer(id, "cancel"), "cancelled")
        wow.state.now = wow.state.now + 8 * DAY
        ns.ordersStarted = true
        O.maintain()
        ok(not myW(ns, id), "moved to history")
        -- My other computer's older copy (still open there) comes back on GUILD.
        local r = O.ledger:onMessage("GFTKO", vMsg(ns, A, "W", old.t, old.v), "GUILD", NAME_B)
        eq(r, "older", "older")
        wow.advance(1)
        ok(not myW(ns, id), "not added back")
        ok(not O.get(id), "not shown")
    end)

    test("gf031b R13-7 merging an older copy keeps fields changed without a new state time", function()
        local ns = login()
        local O = ns.Orders
        local id = place(ns, "*")
        wow.advance(5)
        local base = ns.copy(myW(ns, id))
        -- Here: locked to C later (lk / lt, no new sa).
        local mine = ns.copy(base)
        mine.lk, mine.lt = C, base.sa + 100
        O.ledger:put("W", O.encodeList({ mine }))
        local cur = O.ledger:get(A, "W")
        -- The other computer: 不確定 (a later sa) but without the lock, written before ours.
        local theirs = ns.copy(base)
        theirs.st, theirs.sa = "p", base.sa + 50
        local v = O.encodeList({ theirs })
        eq(O.ledger:onMessage("GFTKO", vMsg(ns, A, "W", cur.t - 1, v), "GUILD", NAME_B), "older", "older copy")
        wow.advance(1)
        local w = myW(ns, id)
        eq(w.st, "p", "the later state came in")
        eq(w.lk, C, "the lock stays")
        eq(w.lt, base.sa + 100, "with its time")
        -- Field rules, directly.
        local m = O.mergeEntry("J", { id = "x", sa = 10, gv = 2, gs = 5, xt = 7, xp = 100 }, { id = "x", sa = 20, gv = 1, gs = 5, pd = "1" })
        eq(m.sa, 20, "later state")
        eq(m.gv, 2, "the larger count of the same start")
        eq(m.xt, 7, "the proposal kept")
        eq(m.pd, "1", "paid kept")
    end)

    ---------------------------------------------------------------------------
    -- GF-030-A's gap: newer copies of mine from before this login
    ---------------------------------------------------------------------------

    test("gf031b GF-030-A gap: an empty W under my author dated before this login does not remove my orders", function()
        local ns = login()
        local O = ns.Orders
        local led = O.ledger
        local now = ns.Share.serverNow()
        local e = { id = "g" .. ns.Share.hash(A) .. ".old1", src = "g", ver = 1, cr = now - 7200, rc = RECIPE, it = ITEM,
            sk = SKILL, q = 1, cf = B, pr = 5000, fe = 5000, st = "o", sa = now - 7200 }
        local mine = O.encodeList({ e })
        eq(led:offer(A, "W", now - 3600, ns.Share.hash(mine), mine), "new", "my copy from the save")
        local empty = O.encodeList({})
        local t = now - 600 -- while I was away
        local before = #wow.state.sent
        eq(led:onMessage("GFTKO", vMsg(ns, A, "W", t, empty), "GUILD", NAME_B), "merged", "not taken whole")
        wow.advance(5)
        ok(myW(ns, e.id), "my order is still here")
        local rec = led:get(A, "W")
        ok(rec.t > t, "mine is newer than theirs")
        local sent = false
        for i = before + 1, #wow.state.sent do
            local m = wow.state.sent[i]
            if m.prefix == "GFTKO" and m.msg:find("^L1~[VB]~" .. A:gsub("%-", "%%-") .. "~W~") then sent = true end
        end
        ok(sent, "mine went out again")
        eq(led.stats.merged, 1, "counted")
    end)

    test("gf031b GF-030-A gap: my other computer's newer copy is merged (its orders and changes kept)", function()
        local ns = login()
        local O = ns.Orders
        local led = O.ledger
        local now = ns.Share.serverNow()
        local h = ns.Share.hash(A)
        local x = { id = "g" .. h .. ".x1", src = "g", ver = 1, cr = now - 7200, rc = RECIPE, it = ITEM, sk = SKILL, q = 1,
            cf = B, pr = 5000, fe = 5000, st = "o", sa = now - 7200 }
        local mine = O.encodeList({ x })
        led:offer(A, "W", now - 3600, ns.Share.hash(mine), mine)
        local x2 = ns.copy(x); x2.st, x2.sa = "x", now - 1000 -- cancelled there
        local y = ns.copy(x); y.id, y.cr, y.sa = "g" .. h .. ".y1", now - 900, now - 900 -- placed there
        eq(led:onMessage("GFTKO", vMsg(ns, A, "W", now - 800, O.encodeList({ x2, y })), "GUILD", NAME_B), "merged", "merged")
        wow.advance(1)
        eq(myW(ns, x.id).st, "x", "the cancel from there")
        ok(myW(ns, y.id), "the order from there")
        ok(led:get(A, "W").t > now - 800, "written again as mine")
        -- A group that does not merge (O, the services) is taken as before.
        local sv = O.encodeServices({ active = { [SKILL] = true }, fees = {}, recipeFees = {}, recipeSkill = {}, feeMats = {}, recipeMats = {} })
        led:offer(A, "O", now - 3600, ns.Share.hash("x"), "x")
        eq(led:onMessage("GFTKO", vMsg(ns, A, "O", now - 700, sv), "GUILD", NAME_B), "new", "O taken whole")
    end)

    ---------------------------------------------------------------------------
    -- R13-29: 推薦 log by guild
    ---------------------------------------------------------------------------

    test("gf031b R13-29 another guild's deals do not go out with my 推薦 record", function()
        local ns = login()
        local R = ns.Recommend
        local e = R.own()
        local key = ns.Sync.guildKey()
        ok(key, "in a guild")
        local t = ns.Share.serverNow()
        e.log = {
            { id = "gaa.1", other = B, role = "c", dealt = t - 10, gk = key },
            { id = "gaa.2", other = F, role = "b", dealt = t - 20, gk = "別的伺服器|別的公會" },
            { id = "gaa.3", other = C, role = "c", dealt = t - 30 },      -- from before, C is on this roster
            { id = "gaa.4", other = "0000-00000099", role = "b", dealt = t - 40 }, -- from before, not on this roster
        }
        local d = R.decode(R.ownValue())
        local ids = {}
        for _, x in ipairs(d.entries) do ids[x.id] = true end
        ok(ids["gaa.1"], "this guild's")
        ok(not ids["gaa.2"], "not the other guild's")
        ok(ids["gaa.3"], "an old one with someone of this guild")
        ok(not ids["gaa.4"], "not an old one with someone not here")
        eq(e.log[3].gk, key, "the old one is marked this guild's")
        eq(#e.log, 4, "nothing deleted (kept for the other guild)")
        eq(#R.entries(), 2, "the window shows this guild's")
    end)

    test("gf031b R13-29 a new deal is marked with the guild it was made in", function()
        local ns = login()
        local O, R = ns.Orders, ns.Recommend
        local id = place(ns, B)
        local cr = myW(ns, id).cr
        peer(ns, B, "J", { { id = id, cu = A, st = "d", ac = cr + 1, dt = cr + 2, sa = cr + 2 } })
        ok(O.customer(id, "deal"), "成交")
        R.observe(O.all())
        local x
        for _, y in ipairs(R.own().log) do if y.id == id then x = y end end
        ok(x, "written")
        eq(x.gk, ns.Sync.guildKey(), "this guild")
    end)

    ---------------------------------------------------------------------------
    -- R13-11: 黑箱 approvals (helpers as gf030c)
    ---------------------------------------------------------------------------

    local function roster(ranks)
        local r = wow.defaultRoster()
        r[#r + 1] = { name = NAME_E, rank = "會員", level = 30, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-" .. E }
        r[#r + 1] = { name = "測試己-測試伺服器", rank = "會員", level = 30, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-" .. F }
        local key = { A = 1, B = 2, C = 3, D = 4 }
        for who, rank in pairs(ranks or {}) do r[key[who]].rank = rank end
        return r
    end
    local G
    local function installGame()
        G = { bags = {}, slots = { [0] = 20, [1] = 12, [2] = 10, [3] = 10, [4] = 5, [5] = 8 }, bankOpen = false }
        for tab = 6, 14 do G.slots[tab] = 98 end
        C_Container = {
            GetContainerNumSlots = function(bag)
                if bag >= 6 and not G.bankOpen then return 0 end
                return G.slots[bag] or 0
            end,
            GetContainerItemInfo = function(bag, slot)
                local it = G.bags[bag] and G.bags[bag][slot]
                if not it then return nil end
                return { itemID = it[1], stackCount = it[2], isBound = false, isLocked = false, iconFileID = 134939,
                    hyperlink = "|cffffffff|Hitem:" .. it[1] .. "::::::::|h[物品]|h|r" }
            end,
        }
        G.enum = Enum
        Enum = {}
        for k, v in pairs(G.enum or {}) do Enum[k] = v end
        Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, AccountBankTab_1 = 15 }
        for i = 1, 9 do Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i end
        C_Item = {
            GetItemIconByID = function() return 134939 end,
            GetItemNameByID = function(id) return "物品" .. id end,
            RequestLoadItemDataByID = function() end,
            GetItemInfoInstant = function(id) return id, "類別", "子類別", "", 134939, 5, 0 end,
        }
        ChatFrame_SendTellWithMessage = function() end
    end
    local function removeGame()
        C_Container, C_Item, ChatFrame_SendTellWithMessage, IsGuildLeader = nil, nil, nil, nil
        if G then Enum = G.enum end
    end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end
    local function T0() return math.floor(wow.state.now) end
    local function sVMsg(ns, a, g, t, v)
        return "S1~V~" .. a .. "~" .. g .. "~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
    end
    local function from(ns, sender, text) local r = ns.Share.onMessage("GFTKS", text, "GUILD", sender); wow.advance(0.01); return r end
    local function bankLogin(opts)
        opts = opts or {}
        wow.reset({ roster = roster(opts.ranks), now = opts.now, player = opts.player })
        installGame()
        if opts.leader then IsGuildLeader = function() return true end end
        local ns = wow.loadAddon(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        ns.Supply.resetSession()
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(30)
        wow.advance(40)
        wow.state.sent = {}
        ns.Bank.invalidate()
        return ns
    end
    local function key(ns, a, id) return a .. ":" .. ns.Share.b36(id) end
    -- I (A) am a custodian; B (會長 on the default roster) wrote the list.
    local function custodian(qty)
        local ns = bankLogin()
        local t = T0()
        local d = { epoch = t, leader = B, entries = { { a = A, kinds = "bk", enabled = true, epoch = t } } }
        from(ns, NAME_B, sVMsg(ns, B, "K", t, assert(ns.Bank.encode(d))))
        G.bags[0] = { { ITEM, qty or 10 } }
        ns.Bank.setScope("bags", 0, true)
        ns.BankStock.setConsent(true)
        wow.advance(0.01)
        return ns
    end
    local function request(ns, who, name, id, qty)
        local R = ns.BankRequests
        local t = T0()
        local kr = R.encode("KR", { [id] = { keeper = A, itemID = ITEM, qty = qty, purpose = "q", created = t, state = "o", st = t, note = "" } })
        from(ns, name, sVMsg(ns, who, "KR", t, kr))
        wow.state.now = wow.state.now + 5
    end

    test("gf031b R13-11 a 會長 approval only relayed is not reserved until it comes from the 會長", done(function()
        local ns = custodian(10)
        local R = ns.BankRequests
        request(ns, E, NAME_E, 1, 8)
        local kd = R.encode("KD", { [key(ns, E, 1)] = { req = E, id = 1, d = "a", t = T0(), reason = "" } })
        -- E relays a KD under B's (the 會長's) name: could be anyone's forgery.
        from(ns, NAME_E, sVMsg(ns, B, "KD", T0(), kd))
        wow.advance(1)
        local v = R.get(key(ns, E, 1))
        eq(v.state, "approved", "shown 已核准 to everyone (as before)")
        ok(v.provisional, "waiting for my reservation")
        ok(not v.alloc, "REPRO before the fix: reserved at once; now: not reserved")
        eq(#(ns.Share.decoded(A, "KA") or {}), 0, "no KA")
        eq(R.stats.relayed, 1, "counted as waiting")
        -- The same record straight from B: reserved.
        from(ns, NAME_B, sVMsg(ns, B, "KD", T0(), kd))
        wow.advance(1)
        v = R.get(key(ns, E, 1))
        ok(v.alloc and v.alloc.state == "r", "reserved now")
        eq(R.available(A, ITEM), 2, "8 taken off")
    end))

    test("gf031b R13-11 an approval of one's own request does not count", done(function()
        local ns = custodian(10)
        local R = ns.BankRequests
        request(ns, B, NAME_B, 1, 3)
        local kd = R.encode("KD", { [key(ns, B, 1)] = { req = B, id = 1, d = "a", t = T0(), reason = "" } })
        from(ns, NAME_B, sVMsg(ns, B, "KD", T0(), kd))
        wow.advance(1)
        eq(R.get(key(ns, B, 1)).state, "pending", "still waiting")
        eq(#(ns.Share.decoded(A, "KD") or {}), 0, "nothing of mine")
        eq(#(ns.Share.decoded(A, "KA") or {}), 0, "not reserved")
    end))

    test("gf031b R13-11 the 會長's toolkit sends its approval to the custodian again while online", done(function()
        local p = wow.defaultPlayer()
        local ns = bankLogin({ ranks = { A = "會長", B = "會員" }, leader = true })
        local R = ns.BankRequests
        eq(ns.Bank.appoint({ guid = "Player-" .. E }, "bk"), "ok", "E is a custodian")
        wow.advance(1)
        -- E shares 10 of the item.
        local function offer(a, g, v) return ns.Share.offer(a, g, T0(), ns.Share.hash(v), v, true, a) end
        offer(E, "KSB", (ns.BankStock.encodePart({ [ITEM] = 10 })))
        offer(E, "KS", ns.BankStock.encodeHead({ bags = "1", tabs = {} }))
        wow.advance(0.01)
        local t = T0()
        local kr = R.encode("KR", { [1] = { keeper = E, itemID = ITEM, qty = 2, purpose = "q", created = t, state = "o", st = t, note = "" } })
        offer(F, "KR", kr)
        wow.state.now = wow.state.now + 5
        wow.advance(0.01)
        eq(R.approve(key(ns, F, 1)), "approved", "I approve")
        local function kdOut(from_)
            local n = 0
            for i = from_ + 1, #wow.state.sent do
                local m = wow.state.sent[i]
                if m.prefix == "GFTKS" and m.msg:find("~" .. A:gsub("%-", "%%-") .. "~KD~") then n = n + 1 end
            end
            return n
        end
        wow.advance(5)
        local mark = #wow.state.sent
        wow.advance(R.RESEND_GAP - 30)
        eq(kdOut(mark), 0, "not again within the gap (it just went out)")
        wow.advance(R.RESEND_CHECK + 40)
        ok(kdOut(mark) >= 1, "sent again to E (online)")
        -- E reserves: nothing more goes.
        local ka = R.encode("KA", { [key(ns, F, 1)] = { req = F, id = 1, state = "r", itemID = ITEM, qty = 2, t = T0(), rt = T0(), by = A, snapT = 0 } })
        offer(E, "KA", ka)
        wow.advance(1)
        mark = #wow.state.sent
        wow.advance(R.RESEND_GAP * 2)
        eq(kdOut(mark), 0, "no more once reserved")
    end))
end
