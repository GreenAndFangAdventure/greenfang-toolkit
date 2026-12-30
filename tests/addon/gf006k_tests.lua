-- GF-006-K (owner 2026-12-02 D-021, design GF-006-J §2): 推薦 after a crafting
-- order closes as 成交. Several simulated clients (as gf010d_tests.lua): the
-- 成交紀錄 written by itself; a deal counts only when both records list it;
-- one member cannot make deals or 推薦 alone, nor under someone else's id
-- (Share guard); one entry per order; 30 days to give; 5 s 復原; 不參加評價;
-- 主分身 together and never between themselves; members who left; at most 60
-- entries / 365 days; a member logging in later catches up; an old client
-- without the group. Then the screens (order row, 職工檔案 line and window,
-- the crafter tooltip, the roster card) by GFTESTL_KIT, and the cost at 300
-- members with 60 entries each (work counted, as GF-TEST-M). Made-up names and
-- GUIDs; offline only, not checked in the Forever client.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local say = T.realPrint or print

    local NOW = 1763370000
    local DAY = 86400
    local GUID = { A = "Player-0000-0000000A", B = "Player-0000-0000000B", C = "Player-0000-0000000C", D = "Player-0000-0000000D" }
    local AID = { A = "0000-0000000A", B = "0000-0000000B", C = "0000-0000000C", D = "0000-0000000D" }
    local SHORT = { A = "測試甲", B = "測試乙", C = "測試丙", D = "測試丁" }
    local SUFFIX = wow.BARE and "" or "-測試伺服器"
    local function has(s, sub) return tostring(s):find(sub, 1, true) ~= nil end

    local function rosterName(k) return SHORT[k] .. SUFFIX end
    local function roster()
        local rows = {}
        local info = { A = { 32, "德魯伊", "DRUID" }, B = { 60, "戰士", "WARRIOR" }, C = { 25, "法師", "MAGE" }, D = { 12, "獵人", "HUNTER" } }
        for _, k in ipairs({ "A", "B", "C", "D" }) do
            rows[#rows + 1] = { name = rosterName(k), rank = k == "B" and "會長" or "會員", level = info[k][1],
                class = info[k][2], classToken = info[k][3], zone = "雷霆崖", online = true, guid = GUID[k] }
        end
        return rows
    end

    ---------------------------------------------------------------------------
    -- A small world of clients (as gf010d_tests.lua)
    ---------------------------------------------------------------------------

    local pending = {}
    local function use(c) wow.useClient(c.client); return c.ns end
    local function collect(c)
        local sent = c.client.state.sent
        for i = c.seen + 1, #sent do pending[#pending + 1] = { from = c, m = sent[i] } end
        c.seen = #sent
    end
    local function newWorld() return { clients = {}, order = {} } end
    local function addClient(w, k, opts)
        opts = opts or {}
        local p = wow.defaultPlayer()
        p.name, p.guid = SHORT[k], GUID[k]
        wow.reset({ player = p, roster = roster(), now = opts.now or NOW, myRankIndex = k == "B" and 0 or 2 })
        local c = { key = k, seen = 0, old = opts.old }
        c.ns = wow.login(ADDON_DIR)
        c.ns.Share.rand = function(a, b) return (a + b) / 2 end
        if opts.old then
            -- 0.16.38 and older: no CR group, no Recommend module.
            for i = #c.ns.Share.codecs, 1, -1 do
                if c.ns.Share.codecs[i].name == "RECOMMEND" then table.remove(c.ns.Share.codecs, i) end
            end
            c.ns.Recommend = nil
        end
        c.client = wow.captureClient()
        w.clients[k] = c
        w.order[#w.order + 1] = k
        return c
    end
    local function deliver(w)
        local rounds = 0
        while #pending > 0 and rounds < 50 do
            rounds = rounds + 1
            local batch = pending
            pending = {}
            for _, p in ipairs(batch) do
                local m, from = p.m, rosterName(p.from.key)
                if m.chatType == "GUILD" then
                    for _, k in ipairs(w.order) do
                        local d = w.clients[k]
                        use(d)
                        wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "GUILD", from)
                        collect(d)
                    end
                elseif m.chatType == "WHISPER" then
                    for _, k in ipairs(w.order) do
                        if m.target == rosterName(k) or m.target == SHORT[k] then
                            local d = w.clients[k]
                            use(d)
                            wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "WHISPER", from)
                            collect(d)
                            break
                        end
                    end
                end
            end
        end
    end
    local function run(w, seconds, untilFn)
        local t = 0
        while t < seconds do
            for _, k in ipairs(w.order) do
                local c = w.clients[k]
                use(c)
                wow.advance(0.5)
                collect(c)
            end
            deliver(w)
            t = t + 0.5
            if untilFn and untilFn() then return t end
        end
        return nil
    end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            pending = {}
            wow.current = nil
            if not okRun then error(err, 0) end
        end
    end
    local function world(keys, opts)
        opts = opts or {}
        local w = newWorld()
        for _, k in ipairs(keys or { "A", "B", "C" }) do addClient(w, k, { old = opts.old and opts.old[k] }) end
        run(w, 60)
        return w
    end
    local function maintainAll(w)
        for _, k in ipairs(w.order) do
            local ns = use(w.clients[k])
            ns.Orders.maintain()
            collect(w.clients[k])
        end
        deliver(w)
    end
    -- cust orders from crafter; the crafter takes it and hands it over; the customer closes it as 成交.
    local function deal(w, cust, crafter, opts)
        opts = opts or {}
        local ns = use(w.clients[cust])
        local id = assert(ns.Orders.place({ recipe = 2660, item = 2862, skill = 164, qty = 1, crafter = AID[crafter], price = 5000 }))
        ok(run(w, 30, function() local n = use(w.clients[crafter]); return n.Orders.get(id) ~= nil end), "the crafter has " .. id)
        local n = use(w.clients[crafter])
        eq(n.Orders.crafter(n.Orders.get(id), "accept"), true, "accept")
        eq(n.Orders.crafter(n.Orders.get(id), "delivered", "manual"), true, "delivered")
        ok(run(w, 30, function() local c = use(w.clients[cust]); local v = c.Orders.get(id); return v and v.state == "checking" end), "handed over")
        ns = use(w.clients[cust])
        if opts.cancel then eq(ns.Orders.customer(id, "cancel"), true, "cancel")
        else eq(ns.Orders.customer(id, "deal", "manual"), true, "成交") end
        run(w, 10)
        maintainAll(w)
        run(w, 10)
        return id
    end
    local function stat(w, viewer, k)
        local ns = use(w.clients[viewer])
        return ns.Recommend.statText(GUID[k])
    end
    local function stats(w, viewer, k)
        local ns = use(w.clients[viewer])
        return ns.Recommend.stats(GUID[k])
    end
    local function logOf(w, k)
        local ns = use(w.clients[k])
        return ns.Recommend.own().log
    end
    local function give(w, k, id, on)
        local ns = use(w.clients[k])
        local r, why = ns.Recommend.set(id, on ~= false)
        collect(w.clients[k])
        deliver(w)
        run(w, 10)
        return r, why
    end
    -- A forged message as 丙 sends it: S1~V~<author>~CR~<t>~<h>~<value>.
    local function forge(w, author, value, t, from)
        from = from or "C"
        local c = use(w.clients[from])
        local msg = "S1~V~" .. author .. "~CR~" .. c.Share.b36(t) .. "~" .. c.Share.hash(value) .. "~" .. value
        for _, k in ipairs(w.order) do
            if k ~= from then
                use(w.clients[k])
                wow.fireRaw("CHAT_MSG_ADDON", "GFTKS", msg, "GUILD", rosterName(from))
                collect(w.clients[k])
            end
        end
        deliver(w)
    end

    ---------------------------------------------------------------------------
    -- 1. The 成交紀錄 writes itself; both sides; the counts
    ---------------------------------------------------------------------------

    test("gf006k GF-006-K 1 成交 writes both sides' 成交紀錄 by itself; counted for both; 推薦 shows for everyone", done(function()
        local w = world()
        local id = deal(w, "A", "B")
        local la, lb = logOf(w, "A"), logOf(w, "B")
        eq(#la, 1, "甲 has one entry"); eq(la[1].id, id, "the order"); eq(la[1].other, AID.B, "with 乙"); eq(la[1].role, "b", "甲 ordered")
        eq(#lb, 1, "乙 has one entry"); eq(lb[1].other, AID.A, "with 甲"); eq(lb[1].role, "c", "乙 made it")
        eq(la[1].item, 2862, "the item is kept")
        eq(stat(w, "C", "B"), "成交 1 單（1 人）｜推薦 0", "丙 sees 乙's line")
        eq(stat(w, "C", "A"), "成交 1 單（1 人）｜推薦 0", "丙 sees 甲's line")
        eq(stat(w, "C", "D"), nil, "丁 (no toolkit): nothing")
        eq(give(w, "A", id), true, "甲 推薦 乙")
        eq(stat(w, "C", "B"), "成交 1 單（1 人）｜推薦 1", "丙: 乙 has one 推薦")
        eq(stat(w, "C", "A"), "成交 1 單（1 人）｜推薦 0", "甲 got none")
        eq(give(w, "B", id), true, "乙 推薦 甲 back")
        eq(stat(w, "A", "A"), "成交 1 單（1 人）｜推薦 1", "甲 sees its own 推薦")
        local ns = use(w.clients.A)
        eq(ns.Recommend.mineText(), "成交 1 單（1 人）｜推薦 1", "甲's own line")
        -- A cancelled order and a test order write nothing.
        deal(w, "A", "B", { cancel = true })
        eq(#logOf(w, "A"), 1, "a cancelled order: no entry")
        ns = use(w.clients.A)
        ns.Orders.setTestMode(true)
        local tid = ns.Orders.placeTest({ recipe = 2660, item = 2862, skill = 164, qty = 1, crafter = AID.A, price = 1 })
        if tid then
            ns.Orders.testCustomer(tid, "deal", "manual")
            ns.Orders.maintain()
        end
        eq(#logOf(w, "A"), 1, "a test order: no entry")
        ok(has(use(w.clients.A).Recommend.diagText(), "我的成交紀錄 1 筆"), "同步與診斷 line")
    end))

    ---------------------------------------------------------------------------
    -- 2. Nobody makes a deal or a 推薦 alone
    ---------------------------------------------------------------------------

    test("gf006k GF-006-K 2 only when both records list the order: 丙's own claims count for nobody", done(function()
        local w = world()
        local id = deal(w, "A", "B")
        -- 丙 edits its own list (as one could in the saved file): deals with 甲 and 乙,
        -- one of them the real order of 甲 and 乙, all with 推薦 and stars.
        local c = use(w.clients.C)
        local e = c.Recommend.own()
        local t = c.Share.serverNow()
        e.log = {
            { id = "gfake.1", other = AID.A, role = "c", dealt = t - 60, rec = true, recAt = t - 30 },
            { id = "gfake.2", other = AID.B, role = "b", dealt = t - 60, rec = true, recAt = t - 30 },
            { id = id, other = AID.B, role = "b", dealt = t - 60, rec = true, recAt = t - 30 },
        }
        c.Recommend.version = c.Recommend.version + 1
        c.Recommend.publish(); collect(w.clients.C); deliver(w); run(w, 20)
        eq(stat(w, "A", "B"), "成交 1 單（1 人）｜推薦 0", "甲: 乙 has only the real deal, no 推薦")
        eq(stat(w, "B", "A"), "成交 1 單（1 人）｜推薦 0", "乙: 甲 has only the real deal")
        eq(stat(w, "A", "C"), nil, "丙 has no counted deal")
        local st = stats(w, "B", "C")
        eq(st.deals, 0, "丙: no deal counted on 乙's computer")
        -- 乙 sees 丙 takes part (its record is there), so a 推薦 to 丙 could be given; there is no deal to give it on.
        local b = use(w.clients.B)
        eq(b.Recommend.set("gfake.2", true), false, "乙 has no such order")
    end))

    test("gf006k GF-006-K 3 records forged under 甲's / 乙's id are not taken and healed; a forged withdrawal too", done(function()
        local w = world()
        local id = deal(w, "A", "B")
        local c = use(w.clients.C)
        local t = math.floor(c.Share.serverNow()) + 300 -- later than their own records, within the 10 minutes taken
        -- Under 甲: 甲 推薦 乙 on the real order, and a made-up second deal with 推薦.
        local fakeA = "1;" .. id .. "," .. AID.B .. ",b," .. c.Share.b36(t - 100) .. ",,1," .. c.Share.b36(t - 50) .. ",,/gfake.9,"
            .. AID.B .. ",b," .. c.Share.b36(t - 100) .. ",,1," .. c.Share.b36(t - 50) .. ",,"
        local fakeB = "1;" .. id .. "," .. AID.A .. ",c," .. c.Share.b36(t - 100) .. ",,,,,/gfake.9," .. AID.A .. ",c," .. c.Share.b36(t - 100) .. ",,,,,"
        forge(w, AID.A, fakeA, t)
        forge(w, AID.B, fakeB, t)
        run(w, 30)
        eq(stat(w, "A", "B"), "成交 1 單（1 人）｜推薦 0", "甲: 乙 has one deal, no 推薦")
        eq(stat(w, "B", "B"), "成交 1 單（1 人）｜推薦 0", "乙: the same")
        eq(stat(w, "C", "B"), "成交 1 單（1 人）｜推薦 0", "even 丙 holds the healed records")
        local a = use(w.clients.A)
        ok(a.Share.stats.healed >= 1, "甲 noticed the forgery")
        eq(#a.Recommend.own().log, 1, "甲's own list did not change")
        -- A forged withdrawal of 甲's record (不參加評價) is undone by 甲.
        c = use(w.clients.C)
        local tomb = "S1~X~" .. AID.A .. "~CR~" .. c.Share.b36(math.floor(c.Share.serverNow()) + 400)
        for _, k in ipairs({ "A", "B" }) do
            use(w.clients[k]); wow.fireRaw("CHAT_MSG_ADDON", "GFTKS", tomb, "GUILD", rosterName("C")); collect(w.clients[k])
        end
        deliver(w); run(w, 30)
        eq(stat(w, "B", "A"), "成交 1 單（1 人）｜推薦 0", "乙 still counts 甲's deal")
    end))

    ---------------------------------------------------------------------------
    -- 4. One per order; the 30 days; 5 s 復原
    ---------------------------------------------------------------------------

    test("gf006k GF-006-K 4 one entry per order: a record listing an order twice is refused; 推薦 twice counts once", done(function()
        local w = world({ "A", "B" })
        local id = deal(w, "A", "B")
        local id2 = deal(w, "A", "B")
        local ns = use(w.clients.A)
        local R = ns.Recommend
        local one = "g1.x," .. AID.B .. ",b,abc,,,,,"
        eq(R.decode("1;" .. one .. "/" .. one), nil, "the same order twice: refused")
        ok(R.decode("1;" .. one), "once: taken")
        ok(R.decode("2;" .. one .. ",extra,more"), "a newer format with more fields: read")
        eq(R.decode("1;g1.x," .. AID.B .. ",b,abc,,1,,,"), nil, "推薦 without its time: refused")
        eq(R.decode("1;g1.x," .. AID.B .. ",b,abc,,,,9,"), nil, "stars out of 1-5: refused")
        eq(R.decode("x;"), nil, "no format number: refused")
        ok(R.decode("1;"), "taking part, no deal yet: taken")
        eq(give(w, "A", id), true, "推薦")
        eq(give(w, "A", id), true, "推薦 again")
        eq(stat(w, "B", "B"), "成交 2 單（1 人）｜推薦 1", "two deals, one 推薦 (one per order)")
        eq(give(w, "A", id2), true, "推薦 the second")
        eq(stat(w, "B", "B"), "成交 2 單（1 人）｜推薦 2", "two 推薦, one person")
    end))

    test("gf006k GF-006-K 5 30 days to give; taking back any time; a 推薦 written later than the window counts for nobody", done(function()
        local w = world({ "A", "B", "C" })
        local id = deal(w, "A", "B")
        local id2 = deal(w, "A", "B")
        eq(give(w, "A", id), true, "推薦 the first now")
        eq(stats(w, "C", "B").recs, 1, "丙: one 推薦")
        -- The second deal 31 days ago (甲's entry; the clocks of the clients stay together).
        local a = use(w.clients.A)
        for _, x in ipairs(a.Recommend.own().log) do if x.id == id2 then x.dealt = x.dealt - 31 * DAY end end
        a.Recommend.version = a.Recommend.version + 1
        local okS, why = a.Recommend.set(id2, true)
        eq(okS, false, "too late"); eq(why, "late", "why")
        eq(a.Recommend.rowButton(a.Orders.get(id2)), nil, "no 推薦 button after 30 days")
        -- The first one 31 days ago too: taking back still works.
        for _, x in ipairs(a.Recommend.own().log) do if x.id == id then x.dealt = x.dealt - 31 * DAY end end
        eq(a.Recommend.rowButton(a.Orders.get(id)).name, "recommended", "已推薦 still shown (to take back)")
        eq(a.Recommend.set(id, false), true, "taking back still works")
        collect(w.clients.A); deliver(w); run(w, 10)
        eq(stats(w, "C", "B").recs, 0, "丙: taken back")
        -- 甲 writes a 推薦 time 40 days after the deal into its own list: nobody counts it.
        a = use(w.clients.A)
        for _, x in ipairs(a.Recommend.own().log) do
            if x.id == id2 then x.rec, x.recAt = true, x.dealt + 31 * DAY + 40 * DAY end
        end
        a.Recommend.version = a.Recommend.version + 1
        a.Recommend.publish(); collect(w.clients.A); deliver(w); run(w, 10)
        eq(stats(w, "C", "B").recs, 0, "丙: a 推薦 dated after the window does not count")
    end))

    test("gf006k GF-006-K 6 5 s 復原: pressed again within 5 s nothing changes; else given / taken back", done(function()
        local w = world({ "A", "B" })
        local id = deal(w, "A", "B")
        local a = use(w.clients.A)
        local R = a.Recommend
        eq(R.toggle(id), "delayed", "pressed")
        ok(R.pending[id], "waiting")
        eq(R.rowButton(a.Orders.get(id)).pendingAt ~= nil, true, "the row shows 復原")
        wow.advance(2)
        eq(R.toggle(id), "undone", "復原")
        wow.advance(6)
        eq(R.own().log[1].rec, nil, "nothing given")
        eq(R.toggle(id), "delayed", "pressed again")
        wow.advance(5.5)
        eq(R.own().log[1].rec, true, "given after 5 s")
        eq(R.rowButton(a.Orders.get(id)).name, "recommended", "已推薦")
        eq(R.toggle(id), "delayed", "take back")
        wow.advance(5.5)
        eq(R.own().log[1].rec, nil, "taken back")
    end))

    ---------------------------------------------------------------------------
    -- 7. 不參加評價
    ---------------------------------------------------------------------------

    test("gf006k GF-006-K 7 不參加評價: no 成交紀錄, cannot give or be given; others see 不參加評價; back on again", done(function()
        local w = world()
        local id = deal(w, "A", "B")
        eq(give(w, "A", id), true, "甲 推薦 乙")
        local b = use(w.clients.B)
        eq(b.Recommend.setOptOut(true), true, "乙 不參加評價")
        collect(w.clients.B); deliver(w); run(w, 20)
        eq(stat(w, "C", "B"), "不參加評價", "丙 sees 不參加評價")
        eq(stats(w, "C", "A").deals, 0, "甲's deal with 乙 no longer counts")
        b = use(w.clients.B)
        eq(b.Recommend.mineText(), "不參加評價", "乙's own line")
        local okS, why = b.Recommend.set(id, true)
        eq(okS, false, "乙 cannot give"); eq(why, "optout", "why")
        eq(b.Recommend.rowButton(b.Orders.get(id)), nil, "no button for 乙")
        local id2 = deal(w, "A", "B")
        b = use(w.clients.B)
        eq(#b.Recommend.own().log, 1, "乙 wrote nothing new")
        local a = use(w.clients.A)
        local rb = a.Recommend.rowButton(a.Orders.get(id2))
        eq(rb and rb.name, "recommend", "甲's row: 推薦 shown"); eq(rb and rb.enabled, false, "greyed")
        eq(rb and rb.why, "other", "對方沒有參加評價")
        -- 乙 takes part again: the open 成交 is written, the old list comes back.
        b = use(w.clients.B)
        eq(b.Recommend.setOptOut(false), true, "乙 back")
        collect(w.clients.B); deliver(w); run(w, 20)
        eq(stat(w, "C", "B"), "成交 2 單（1 人）｜推薦 1", "both deals and 甲's 推薦 count again")
    end))

    ---------------------------------------------------------------------------
    -- 8. 主分身 together; never between themselves
    ---------------------------------------------------------------------------

    test("gf006k GF-006-K 8 主分身: counted together for the player; deals between them do not count and cannot be given", done(function()
        local w = world()
        local a = use(w.clients.A)
        eq(a.Alts.setMain(GUID.B), true, "甲 names 乙")
        run(w, 10)
        local b = use(w.clients.B)
        eq(b.Alts.confirm(GUID.A), true, "乙 confirms")
        ok(run(w, 30, function() local c = use(w.clients.C); return c.Alts.mainOf(GUID.A) ~= nil end), "丙 sees the link")
        local own = deal(w, "A", "B")
        local okS, why = use(w.clients.A).Recommend.set(own, true)
        eq(okS, false, "not between 主分身"); eq(why, "alt", "why")
        eq(stats(w, "C", "A").deals, 0, "their deal does not count")
        local x1 = deal(w, "C", "A")
        local x2 = deal(w, "C", "B")
        eq(give(w, "C", x1), true, "丙 推薦 甲")
        eq(give(w, "C", x2), true, "丙 推薦 乙")
        eq(stat(w, "C", "B"), "成交 2 單（1 人）｜推薦 2", "乙 (main) shows both, one person")
        eq(stat(w, "C", "A"), "成交 2 單（1 人）｜推薦 2", "甲 (alt) shows the player's total")
    end))

    ---------------------------------------------------------------------------
    -- 9. Members who left; 10. at most 60 / 365 days; 11. catching up
    ---------------------------------------------------------------------------

    test("gf006k GF-006-K 9 a member who left: their deals and 推薦 count for nobody; back again, they count", done(function()
        local w = world()
        local x1 = deal(w, "C", "B")
        local x2 = deal(w, "A", "B")
        give(w, "C", x1); give(w, "A", x2)
        eq(stat(w, "A", "B"), "成交 2 單（2 人）｜推薦 2", "before")
        local a = use(w.clients.A)
        local keep
        for i = #wow.state.roster, 1, -1 do if wow.state.roster[i].guid == GUID.C then keep = table.remove(wow.state.roster, i) end end
        wow.fire("GUILD_ROSTER_UPDATE"); wow.advance(5)
        eq(stat(w, "A", "B"), "成交 1 單（1 人）｜推薦 1", "丙 left: only 甲's deal")
        eq(stat(w, "A", "C"), nil, "nothing about 丙")
        a = use(w.clients.A)
        local entries = a.Recommend.entries()
        eq(#entries, 1, "甲's window lists its own deal")
        a = use(w.clients.A)
        table.insert(wow.state.roster, keep)
        wow.fire("GUILD_ROSTER_UPDATE"); wow.advance(5)
        eq(stat(w, "A", "B"), "成交 2 單（2 人）｜推薦 2", "丙 back: counted again")
    end))

    test("gf006k GF-006-K 10 at most 60 entries, none older than 365 days; the list sent stays small", function()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        local R = ns.Recommend
        local e = R.own()
        local t = ns.Share.serverNow()
        for i = 1, 70 do
            e.log[#e.log + 1] = { id = "g" .. i .. ".x", other = "0000-0000000B", role = "c", dealt = t - i * 3 * DAY, item = 2862 }
        end
        e.log[#e.log + 1] = { id = "gold.x", other = "0000-0000000B", role = "c", dealt = t - 400 * DAY }
        R.trim(e)
        eq(#e.log, R.MAX_ENTRIES, "60 kept")
        eq(e.log[1].id, "g1.x", "newest first")
        for _, x in ipairs(e.log) do ok(t - x.dealt <= 365 * DAY, "none older than 365 days: " .. x.id) end
        local v = R.ownValue()
        ok(#v < 3600, "60 entries on the wire: " .. #v .. " bytes")
        say(string.format("     GF-006-K record: 60 entries = %d bytes (%d messages of 250)", #v, math.ceil(#v / 220)))
        -- 400 days ago is gone even with room.
        e.log = { { id = "gold.x", other = "0000-0000000B", role = "c", dealt = t - 400 * DAY } }
        R.trim(e)
        eq(#e.log, 0, "older than 365 days: dropped")
        -- A damaged entry in the saved file is dropped, the rest stays.
        e.log = { "broken", { id = "g1.x", other = "0000-0000000B", role = "c", dealt = t } }
        eq(#R.own().log, 1, "damaged entry dropped")
    end)

    test("gf006k GF-006-K 11 a member who was offline catches up on login (from whoever is online)", done(function()
        local w = world({ "A", "B" })
        local id = deal(w, "A", "B")
        give(w, "A", id)
        -- 丙 logs in later; 乙 then logs out (only 甲 can answer).
        addClient(w, "C")
        w.order = { "A", "C" }
        ok(run(w, 180, function() local c = use(w.clients.C); return c.Recommend.statText(GUID.B) == "成交 1 單（1 人）｜推薦 1" end),
            "丙 caught up: " .. tostring(stat(w, "C", "B")))
    end))

    ---------------------------------------------------------------------------
    -- 12. An old client
    ---------------------------------------------------------------------------

    test("gf006k GF-006-K 12 an old client (no CR group) takes no harm; the new ones cannot give it a 推薦", done(function()
        local w = world({ "A", "B", "C" }, { old = { C = true } })
        local id = deal(w, "A", "C")
        local okRun = pcall(function() maintainAll(w); run(w, 60) end)
        ok(okRun, "no error anywhere")
        local c = use(w.clients.C)
        local s = c.Share.store()
        ok(not (s.rec[AID.A] and s.rec[AID.A].CR), "the old client did not store 甲's CR")
        eq(c.Share.codecFor("CR"), nil, "it does not know the group")
        local a = use(w.clients.A)
        local rb = a.Recommend.rowButton(a.Orders.get(id))
        eq(rb and rb.enabled, false, "甲's 推薦 is greyed")
        eq(rb and rb.why, "other", "對方沒有參加評價，或工具箱還沒更新")
        eq(a.Recommend.set(id, true), false, "cannot be given")
        eq(stats(w, "A", "A").deals, 0, "a deal with an old client does not count")
        -- The old client's pages still open.
        c = use(w.clients.C)
        c.Framework.open("orders"); c.OrdersUI.refresh()
        c.Framework.open("character")
        ok(true, "old pages open")
    end))

    ---------------------------------------------------------------------------
    -- 13. Local only; nothing sorts by it
    ---------------------------------------------------------------------------

    test("gf006k GF-006-K 13 local: CR never reaches GF Sync's outbox; crafters are not sorted by it; no new OnUpdate", done(function()
        local w = world({ "A", "B" })
        local a = use(w.clients.A)
        ok(a.Share.isLocalGroup("CR"), "CR is local")
        local before = 0
        for _, f in ipairs(wow.state.frames) do if f._scripts.OnUpdate then before = before + 1 end end
        local id = deal(w, "A", "B")
        give(w, "A", id)
        a = use(w.clients.A)
        local after = 0
        for _, f in ipairs(wow.state.frames) do if f._scripts.OnUpdate then after = after + 1 end end
        eq(after, before, "no OnUpdate added")
        -- Sorting crafters: the same with or without 推薦.
        local list = { { guid = GUID.A, online = true }, { guid = GUID.B, online = true }, { guid = GUID.C, online = true } }
        local function order() local l = a.Orders.sortCrafters({ list[3], list[2], list[1] }, 164); local o = {}; for i, m in ipairs(l) do o[i] = m.guid end; return table.concat(o, ",") end
        local o1 = order()
        a.Recommend.set(id, false)
        eq(order(), o1, "the order of crafters does not follow 推薦")
        local saved = wow.logout()
        local db = saved.GreenFangToolkitDB or GreenFangToolkitDB
        local function walk(t, path)
            for k, v in pairs(t) do
                ok(k ~= "CR" and k ~= "recommend", "outbox key " .. path .. "." .. tostring(k))
                if type(v) == "string" then ok(not v:find("1;", 1, true) or not v:find(AID.B .. ",", 1, true), "CR value in outbox at " .. path) end
                if type(v) == "table" then walk(v, path .. "." .. tostring(k)) end
            end
        end
        walk(db.sync and db.sync.outbox or {}, "outbox")
        w.order = { "B" }
    end))

    ---------------------------------------------------------------------------
    -- 14. Screens (one client; the other side's record offered directly)
    ---------------------------------------------------------------------------

    local A, B = "0000-0000000A", "0000-0000000B"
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
    -- I (甲) ordered from 乙 and closed it; 乙's ledger halves and 乙's CR record.
    local function closedWithB(ns, id, extra)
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
            entries[#entries + 1] = { id = x.id, other = A, role = "c", dealt = x.dealt, rec = extra and extra.got or nil,
                recAt = extra and extra.got and x.dealt + 10 or nil }
        end
        peer(ns, B, "CR", ns.Recommend.encode({ entries = entries }))
        return O.get(id)
    end
    local function rowFor(ns, id)
        local UI = ns.OrdersUI
        for i, d in ipairs(UI.shownRows()) do
            if d.view and d.view.id == id then
                UI.scrollToRow(i)
                for _, r in ipairs(UI.rowFrames()) do if r:IsShown() and r.view and r.view.id == id then return r end end
            end
        end
    end
    local function recButton(row)
        for _, b in ipairs(row.buttons) do if b:IsShown() and b.action == "recommend" then return b end end
    end

    test("gf006k GF-006-K 14 order row: 推薦 on my 成交 row; press = 復原 for 5 s; then 已推薦; layout, words, click", function()
        local roster = wow.defaultRoster()
        roster[2].name = "綠皮獠牙隊長-測試伺服器" -- 乙: a 6-character name
        local ns = login({ roster = roster })
        local UI, K = ns.OrdersUI, GFTESTL_KIT
        closedWithB(ns, "gk.one")
        ns.Framework.open("orders")
        local p = ns.Framework.panel("orders")
        p._gfTheme = ns.Theme.FONT.button
        UI.refresh()
        local row = rowFor(ns, "gk.one")
        ok(row, "listed")
        local b = recButton(row)
        ok(b, "推薦 shown on the 成交 row")
        eq(b.label:GetText(), "推薦", "named 推薦")
        local function designed(s) return (s:find("」 × Button", 1, true) or s:find("Button × 「", 1, true)) and s:find("綠皮獠牙隊長", 1, true) end
        local lay = {}
        for _, s in ipairs(K.layoutProblems(p)) do if not designed(s) then lay[#lay + 1] = s end end
        eq(table.concat(lay, " | "), "", "layout")
        eq(table.concat(K.fitProblems(p), " | "), "", "fit")
        eq(table.concat((K.hitProblems(p)), " | "), "", "mouse")
        local r = K.rectOf(b)
        eq(K.hitAt((r.l + r.r) / 2, (r.t + r.b) / 2), b, "推薦 takes its click")
        ok(r.r <= K.rectOf(row).r, "inside the row")
        wow.click(b)
        row = rowFor(ns, "gk.one"); b = recButton(row)
        eq(b.label:GetText(), "復原", "復原 for 5 s")
        ok(b.cd:IsShown(), "the swirl runs")
        wow.advance(5.5)
        UI.refresh()
        row = rowFor(ns, "gk.one"); b = recButton(row)
        eq(b.label:GetText(), "已推薦", "已推薦")
        eq(ns.Recommend.own().log[1].rec, true, "given")
        lay = {}
        for _, s in ipairs(K.layoutProblems(p)) do if not designed(s) then lay[#lay + 1] = s end end
        eq(table.concat(lay, " | "), "", "layout with 已推薦")
        eq(table.concat(K.fitProblems(p), " | "), "", "fit with 已推薦")
        -- Someone else's order and an open order: no 推薦.
        ns.Orders.setShowOthers(true)
        UI.refresh()
        for _, d in ipairs(UI.shownRows()) do
            if d.view and d.view.id ~= "gk.one" then ok(not ns.Recommend.rowButton(d.view) or d.view.state == "deal", "only 成交 rows") end
        end
    end)

    test("gf006k GF-006-K 15 order row greyed when the other side has no CR record: the reason in the tooltip", function()
        local ns = login()
        local UI = ns.OrdersUI
        local v = closedWithB(ns, "gk.two")
        -- 乙's CR record withdrawn (不參加評價).
        local s = ns.Share.store()
        s.rec[B].CR = nil
        s.tomb[B] = s.tomb[B] or {}; s.tomb[B].CR = ns.Share.serverNow()
        ns.Share.version = ns.Share.version + 1
        ns.Framework.open("orders")
        UI.refresh()
        local b = recButton(rowFor(ns, "gk.two"))
        ok(b, "shown")
        eq(b._enabled, false, "greyed")
        ok(has(table.concat(b.tipLines or {}, " "), "對方沒有參加評價"), "why: " .. table.concat(b.tipLines or {}, " "))
        eq(ns.Recommend.statText("Player-" .. B), "不參加評價", "乙's line says 不參加評價")
        ok(v, "order")
    end)

    test("gf006k GF-006-K 16 職工檔案: the 推薦 line, 明細 window (list, 推薦 / 已推薦, 不參加評價), layout", function()
        local ns = login()
        local K = GFTESTL_KIT
        closedWithB(ns, "gk.three", { got = true })
        ns.Framework.open("character")
        local c = ns.ProfileUI.controls
        eq(c.recText:GetText(), "成交 1 單（1 人）｜推薦 1", "own line")
        local p = ns.Framework.panel("character")
        eq(table.concat(K.fitProblems(p), " | "), "", "page fit")
        local lay = {}
        for _, s in ipairs(K.layoutProblems(p)) do lay[#lay + 1] = s end
        local mine = {}
        for _, s in ipairs(lay) do if has(s, "推薦") or has(s, "明細") or has(s, "我的業務") then mine[#mine + 1] = s end end
        eq(table.concat(mine, " | "), "", "the 推薦 line meets nothing")
        wow.click(c.recOpen)
        local f = ns.Recommend.window
        ok(f and f:IsShown(), "明細 opens the window")
        eq(f.rows[1].name:GetText(), "測試乙", "the other side")
        eq(f.rows[1].role:GetText(), "我下的", "my role")
        eq(f.rows[1].got:GetText(), "對方推薦你", "乙 gave me one")
        eq(f.rows[1].b:GetText(), "推薦", "my button")
        eq(table.concat(K.layoutProblems(f), " | "), "", "window layout")
        eq(table.concat(K.fitProblems(f), " | "), "", "window fit")
        eq(table.concat((K.hitProblems(f)), " | "), "", "window mouse")
        wow.click(f.rows[1].b)
        eq(f.rows[1].b:GetText(), "復原", "復原")
        wow.advance(5.5)
        ns.Recommend.refreshWindow()
        eq(f.rows[1].b:GetText(), "已推薦", "已推薦")
        -- 不參加評價. GF-064-A: the switch is 個人設定's 「參加評價」 (the same
        -- setOptOut, drawn the other way round); the window keeps its state and 「個人設定」.
        eq(f.optOut.text:GetText(), "參加評價", "the window says I take part")
        wow.click(f.optOut.button)
        ok(not f:IsShown(), "個人設定 closes the window")
        local box = ns.SettingsUI.controls.share.rec.box
        ok(box.checked, "參加評價 ticked")
        wow.click(box)
        eq(ns.Recommend.participating(), false, "not taking part")
        ns.Recommend.openWindow()
        eq(f.rows[1].b.gfEnabled, false, "buttons greyed")
        eq(f.optOut.text:GetText(), "不參加評價", "the window follows")
        ns.ProfileUI.refresh() -- the 角色資料 page redraws when shown
        eq(c.recText:GetText(), "不參加評價", "own line follows")
        eq(ns.Share.get(A, "CR"), nil, "my record withdrawn")
        eq(ns.db.recommend.chars[wow.state.player.guid].optOut, true, "saved as before (optOut)")
        ns.SettingsUI.open("share")
        wow.click(box)
        eq(ns.Recommend.participating(), true, "taking part again")
        ok(ns.Share.get(A, "CR"), "my record is back")
    end)

    test("gf006k GF-006-K 17 the crafter tooltip in 工匠配方 and the roster card carry the line", function()
        local ns = login()
        closedWithB(ns, "gk.four", { got = true })
        -- 乙's crafter row in the recipe pane (the tooltip reads row.member and row.fee).
        local row = CreateFrame("Button", nil, UIParent)
        row.fee = row:CreateFontString(nil, "ARTWORK")
        row.fee:SetText("5 金")
        row.member = { name = "測試乙-測試伺服器", guid = "Player-" .. B, online = true }
        GameTooltip._lines = {}
        ns.Recipes.crafterTip(row)
        local lines = {}
        for _, l in ipairs(GameTooltip._lines or {}) do lines[#lines + 1] = tostring(l.text) end
        ok(has(table.concat(lines, "\n"), "成交 1 單（1 人）｜推薦 0"), "crafter tooltip: " .. table.concat(lines, " / "))
        -- The roster card of 乙 (I gave none; 乙 gave me one: mine shows 推薦 1).
        ns.Framework.open("roster")
        local found
        for _, r in ipairs(ns.UI.rows()) do if r.memberGuid == "Player-" .. B then found = r end end
        if found then
            ns.UI.showRosterCard(found)
            ok(has(ns.UI.rosterCardText(), "推薦　成交 1 單（1 人）｜推薦 0"), "roster card: " .. ns.UI.rosterCardText())
        else
            local f = ns.UI.fillRosterCard({ member = { guid = "Player-" .. B, name = "測試乙-測試伺服器" }, memberName = "測試乙", memberGuid = "Player-" .. B })
            f:Show()
            ok(has(ns.UI.rosterCardText(), "推薦　成交 1 單（1 人）｜推薦 0"), "roster card: " .. ns.UI.rosterCardText())
        end
    end)

    ---------------------------------------------------------------------------
    -- 18. Cost: 300 members, 60 entries each (work counted, as GF-TEST-M)
    ---------------------------------------------------------------------------

    test("gf006k GF-006-K 18 cost at 300 members x 60 entries: counted once per change; receiving a record; printed", function()
        local N, E = 300, 60
        local roster = {}
        for i = 1, N do
            roster[i] = { name = string.format("會友%03d-測試伺服器", i), rank = "會員", level = 60, class = "戰士",
                classToken = "WARRIOR", zone = "奧格瑪", online = i % 3 == 0, guid = string.format("Player-0000-%08X", 0x100 + i) }
        end
        roster[1].guid = "Player-0000-0000000A"
        local ns = login({ roster = roster })
        local R, Sh = ns.Recommend, ns.Share
        local t = Sh.serverNow()
        local ids = {}
        for i = 1, N do ids[i] = string.format("0000-%08X", 0x100 + i) end
        ids[1] = A
        -- Member i dealt with member i+k (k = 1..E/2 both ways): every deal is in both records.
        local logs = {}
        for i = 1, N do logs[i] = {} end
        local n = 0
        for i = 1, N do
            for k = 1, E / 2 do
                local j = (i + k - 1) % N + 1
                if #logs[i] < E and #logs[j] < E and i ~= j then
                    n = n + 1
                    local id = "g" .. n .. ".x"
                    logs[i][#logs[i] + 1] = { id = id, other = ids[j], role = "b", dealt = t - n, rec = n % 2 == 0, recAt = n % 2 == 0 and t - n + 5 or nil }
                    logs[j][#logs[j] + 1] = { id = id, other = ids[i], role = "c", dealt = t - n, rec = n % 3 == 0, recAt = n % 3 == 0 and t - n + 5 or nil }
                end
            end
        end
        R.own().log = logs[1]
        local bytes = 0
        for i = 2, N do
            local v = R.encode({ entries = logs[i] })
            bytes = bytes + #v
            Sh.offer(ids[i], "CR", t - 10, Sh.hash(v), v)
        end
        R.version = R.version + 1
        -- One full count, VM instructions measured (the same on every machine).
        local HOOK = 100
        local ticks = 0
        local before = R.computed
        debug.sethook(function() ticks = ticks + 1 end, "", HOOK)
        local st = R.stats("Player-" .. ids[2])
        debug.sethook()
        eq(R.computed, before + 1, "worked out once")
        ok(st.deals > 0, "counted deals: " .. st.deals)
        local buildInstr = ticks * HOOK
        -- Every member's line (a roster full of tooltips) reuses that count.
        ticks = 0
        debug.sethook(function() ticks = ticks + 1 end, "", HOOK)
        for i = 1, N do R.statText("Player-" .. ids[i]) end
        debug.sethook()
        eq(R.computed, before + 1, "300 lines: no second count")
        local perLine = ticks * HOOK / N
        -- Receiving one changed record (60 entries): decode cost.
        local v = R.encode({ entries = logs[2] })
        ticks = 0
        debug.sethook(function() ticks = ticks + 1 end, "", HOOK)
        for _ = 1, 10 do R.decode(v) end
        debug.sethook()
        local decodeInstr = ticks * HOOK / 10
        -- Opening the 職工檔案 page and the window.
        ticks = 0
        debug.sethook(function() ticks = ticks + 1 end, "", HOOK)
        ns.Framework.open("character")
        R.openWindow()
        debug.sethook()
        local openInstr = ticks * HOOK
        say(string.format("     GF-006-K cost (%d members, %d entries each, %d KB of records): one count %d instr (%.0f per entry), "
            .. "a line after it %d instr, decoding one record %d instr, opening 職工檔案 + 推薦 %d instr",
            N, E, math.floor(bytes / 1024), buildInstr, buildInstr / (N * E), math.floor(perLine), math.floor(decodeInstr), openInstr))
        -- Loose budgets (several times the measured numbers): a pass over all records per record would go far over.
        -- Measured at GF-006-K: about 250 per entry, about 24,000 a line (the key is one
        -- pass over the 300 authors, no decoding). A pass over all records per entry goes far over.
        ok(buildInstr / (N * E) < 1500, "one count grows with the entries, not faster")
        ok(perLine < 100000, "a line after the count: the key check, no count")
        ok(decodeInstr < 200000, "decoding one 60-entry record")
    end)
end
