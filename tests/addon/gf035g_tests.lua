-- GF-035-G: cross-guild ratings X5 (docs/contracts/cross-guild.md §9, §14.6;
-- D-032 points 8-11). 推薦／不推薦 in the guild's CR records (不推薦 in the
-- reserved fields, safely skipped by 0.16.53), the line 「…｜推薦 K｜不推薦 J」
-- only when there is a 不推薦, the cross-guild halves (kind C, never relayed),
-- the local witness db.xg.seen (365 days; kept when a side takes its half
-- back), guild and cross-guild deals in one set of numbers, a deal once.
-- With the switch off everything reads as in 0.16.53. Made-up names, guilds
-- and items; offline only, nothing was checked in the Forever client.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local function has(s, sub) return tostring(s):find(sub, 1, true) ~= nil end

    local A, B = "0000-0000000A", "0000-0000000B"
    local ME = "測試甲-測試伺服器"
    local MATE = "測試乙-測試伺服器"         -- in my guild's roster (B)
    local OUT = "外人-別的伺服器"             -- another guild
    local LONE = "獨行俠-別的伺服器"          -- no guild
    local RELAYER = "轉述者-別的伺服器"
    local DAY = 86400

    -- 0.16.53's Recommend.decode, word for word (the old client of the tests).
    local function oldDecode(ns, v)
        local function goodId(a) return type(a) == "string" and a ~= "" and #a <= 40 and a:match("^[%w%-]+$") ~= nil end
        local function goodOrder(id) return type(id) == "string" and id ~= "" and #id <= 64 and id:match("^[0-9a-z.]+$") ~= nil end
        local unb36 = ns.Share.unb36
        if type(v) ~= "string" then return nil end
        local ver, body = v:match("^(%d+);(.*)$")
        if not ver or tonumber(ver) < 1 then return nil end
        local entries, byId = {}, {}
        if body ~= "" then
            for item in (body .. "/"):gmatch("([^/]*)/") do
                local f = {}
                for x in (item .. ","):gmatch("([^,]*),") do f[#f + 1] = x end
                if #f < 7 then return nil end
                local e = { id = f[1], other = f[2], role = f[3], dealt = unb36(f[4]) }
                if not (goodOrder(e.id) and goodId(e.other) and (e.role == "c" or e.role == "b") and e.dealt) then return nil end
                if byId[e.id] then return nil end
                if f[5] ~= "" then e.item = unb36(f[5]); if not e.item then return nil end end
                if f[6] == "1" then
                    e.rec = true
                    e.recAt = unb36(f[7])
                    if not e.recAt then return nil end
                elseif f[6] ~= "" then
                    return nil
                end
                local stars = f[8] or ""
                if stars ~= "" then
                    local n = tonumber(stars)
                    if not (n and n >= 1 and n <= 5 and stars:match("^%d$")) then return nil end
                    e.stars = n
                end
                local tags = f[9] or ""
                if tags ~= "" then
                    if not tags:match("^[%w+]+$") then return nil end
                    e.tags = tags
                end
                entries[#entries + 1] = e
                byId[e.id] = e
                if #entries > 120 then return nil end
            end
        end
        return { entries = entries, byId = byId }
    end

    ---------------------------------------------------------------------------
    -- One client (as gf006k §14): the other side's records offered directly
    ---------------------------------------------------------------------------

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession()
        if ns.CrossGuild then ns.CrossGuild.random = function(a) return a end end
        _G.GF_TEST_NS = ns
        return ns
    end
    local function peer(ns, a, g, v, led)
        wow.state.now = wow.state.now + 1
        if led then return ns.Orders.ledger:offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v) end
        return ns.Share.offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    -- I (甲) ordered from 乙 and closed it; 乙's ledger half and 乙's CR record
    -- (extra.got: 乙 推薦 me, extra.neg: 乙 不推薦 me).
    local function closedWithB(ns, id, extra)
        extra = extra or {}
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
            entries[#entries + 1] = { id = x.id, other = A, role = "c", dealt = x.dealt,
                rec = extra.got or nil, neg = extra.neg or nil,
                recAt = (extra.got or extra.neg) and x.dealt + 10 or nil }
        end
        peer(ns, B, "CR", ns.Recommend.encode({ entries = entries }))
        return O.get(id)
    end

    ---------------------------------------------------------------------------
    -- The channel (as gf035a): switch on, connect, messages from outside
    ---------------------------------------------------------------------------

    local api
    local function chanAPI()
        local c = { joins = {}, ids = {}, nextId = 5 }
        JoinTemporaryChannel = function(name)
            c.joins[#c.joins + 1] = name
            c.ids[name:lower()] = c.nextId
            c.nextId = c.nextId + 1
        end
        LeaveChannelByName = function(name) c.ids[tostring(name):lower()] = nil end
        GetChannelName = function(name)
            local id = c.ids[tostring(name):lower()]
            if id then return id, name end
            return 0, nil
        end
        GetChannelList = function()
            local r = {}
            for n, id in pairs(c.ids) do r[#r + 1] = id; r[#r + 1] = n; r[#r + 1] = false end
            return unpack(r)
        end
        api = c
        return c
    end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            JoinTemporaryChannel, LeaveChannelByName, GetChannelName, GetChannelList = nil, nil, nil, nil
            api = nil
            _G.GF_TEST_NS = nil
            if not okRun then error(err, 0) end
        end
    end
    local function xsent()
        local out = {}
        for _, m in ipairs(wow.state.sent) do if m.prefix == "GFTKX" then out[#out + 1] = m end end
        return out
    end
    local function lastSent(kind)
        local list = xsent()
        for i = #list, 1, -1 do
            if list[i].msg:find("^X1~" .. kind .. "~") then return list[i] end
        end
    end
    local function from(sender, text, chatType)
        wow.fire("CHAT_MSG_ADDON", "GFTKX", text, chatType or "CHANNEL", wow.serverName(sender))
    end
    local function connect(ns)
        chanAPI()
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        local h = lastSent("H")
        ok(h, "the self check's H went out")
        from(ME, h.msg)
        wow.advance(3)
        eq(ns.CrossGuild.status().state, "ok", "connected")
    end
    local function key(ns, sender) return ns.CrossGuild.keyOf(wow.serverName(sender)) end
    local function hello(ns, sender, guild)
        from(sender, ns.CrossGuild.encode("H", { "1", "0.16.53", ns.CrossGuild.esc(guild or ""), "", "" }))
    end
    -- A C item as a client sends it: id;other;role;dealt;item;ev;evAt.
    local function half(ns, id, other, role, dealt, ev, evAt, item)
        local X, b36 = ns.CrossGuild, ns.Share.b36
        return table.concat({ X.esc(id), X.esc(other), role, b36(dealt), item and b36(item) or "",
            ev or "", evAt and b36(evAt) or "" }, ";")
    end
    local verOf = {}
    local function snapC(ns, sender, items)
        local v = math.max(ns.Share.serverNow(), (verOf[sender] or 0) + 1)
        verOf[sender] = v
        from(sender, "X1~C~" .. ns.Share.b36(v) .. "~" .. table.concat(items, "^"))
        wow.advance(11) -- the core takes one message of a kind per sender per 10 s
    end
    local function seenCount(ns)
        local n = 0
        for k in pairs(ns.CrossGuild.store(true).seen) do if tostring(k):sub(1, 2) == "C|" then n = n + 1 end end
        return n
    end

    ---------------------------------------------------------------------------
    -- 1. The codec: 不推薦 in the reserved fields; 0.16.53 skips it safely
    ---------------------------------------------------------------------------

    test("GF-035-G codec: 不推薦 rides in recAt + tag n, format stays 1; 0.16.53 reads a deal without 推薦", done(function()
        local ns = login()
        local R = ns.Recommend
        eq(R.FORMAT, "1", "the CR format is not raised")
        local t = 1763370000
        local plain = R.encode({ entries = { { id = "g1.a", other = B, role = "b", dealt = t, item = 2862 } } })
        eq(plain, "1;g1.a," .. B .. ",b," .. ns.Share.b36(t) .. "," .. ns.Share.b36(2862) .. ",,,,", "no evaluation: as 0.16.53")
        local rec = R.encode({ entries = { { id = "g1.a", other = B, role = "b", dealt = t, rec = true, recAt = t + 5 } } })
        eq(rec, "1;g1.a," .. B .. ",b," .. ns.Share.b36(t) .. ",,1," .. ns.Share.b36(t + 5) .. ",,", "推薦: as 0.16.53")
        local neg = R.encode({ entries = { { id = "g1.a", other = B, role = "b", dealt = t, neg = true, recAt = t + 5 } } })
        eq(neg, "1;g1.a," .. B .. ",b," .. ns.Share.b36(t) .. ",,," .. ns.Share.b36(t + 5) .. ",,n", "不推薦: rec empty, its time, tag n")
        local d = R.decode(neg)
        ok(d, "read back")
        eq(d.entries[1].neg, true, "不推薦"); eq(d.entries[1].rec, nil, "no 推薦"); eq(d.entries[1].recAt, t + 5, "its time")
        local o = oldDecode(ns, neg)
        ok(o, "0.16.53 takes the whole record (not refused)")
        eq(o.entries[1].rec, nil, "0.16.53: a deal without 推薦")
        eq(o.entries[1].neg, nil, "0.16.53: no 不推薦")
        eq(o.entries[1].recAt, nil, "0.16.53 skips the time")
        -- A bad time with the tag: the entry stays, no 不推薦.
        local bad = R.decode("1;g1.a," .. B .. ",b," .. ns.Share.b36(t) .. ",,,##,,n")
        ok(bad, "entry kept"); eq(bad.entries[1].neg, nil, "no 不推薦 without a good time")
        -- Both 推薦 and the tag: 推薦 wins (one or the other).
        local both = R.decode("1;g1.a," .. B .. ",b," .. ns.Share.b36(t) .. ",,1," .. ns.Share.b36(t + 5) .. ",,n")
        eq(both.entries[1].rec, true, "推薦"); eq(both.entries[1].neg, nil, "not also 不推薦")
        -- More tags, a newer client: still read.
        eq(R.decode("1;g1.a," .. B .. ",b," .. ns.Share.b36(t) .. ",,," .. ns.Share.b36(t + 5) .. ",,q+n+z").entries[1].neg, true, "n among tags")
    end))

    ---------------------------------------------------------------------------
    -- 2. The line: one more item only when there is a 不推薦
    ---------------------------------------------------------------------------

    test("GF-035-G line: no 不推薦 = 0.16.53's line word for word; one = 「｜不推薦 1」 added", done(function()
        local ns = login()
        closedWithB(ns, "gk.g1", { got = true })
        eq(ns.Recommend.statText("Player-" .. A), "成交 1 單（1 人）｜推薦 1", "as 0.16.53")
        eq(ns.Recommend.mineText(), "成交 1 單（1 人）｜推薦 1", "own line as 0.16.53")
        ns = login()
        closedWithB(ns, "gk.g2", { neg = true })
        eq(ns.Recommend.statText("Player-" .. A), "成交 1 單（1 人）｜推薦 0｜不推薦 1", "乙 不推薦 me")
        local st = ns.Recommend.stats("Player-" .. A)
        eq(st.negs, 1, "negs"); eq(st.recs, 0, "recs"); eq(st.deals, 1, "one deal")
        -- No stars, no words, no threshold: one deal is shown.
        ok(not has(ns.Recommend.statText("Player-" .. A), "★"), "no stars")
    end))

    test("GF-035-G an old client (0.16.53 decoder) counts the deal and ignores the 不推薦", done(function()
        local ns = login()
        local R = ns.Recommend
        local keep = R.decode
        R.decode = function(v) return oldDecode(ns, v) end
        local okRun, err = pcall(function()
            closedWithB(ns, "gk.g3", { neg = true })
            eq(R.statText("Player-" .. A), "成交 1 單（1 人）｜推薦 0", "old: the deal counts, nothing else")
        end)
        R.decode = keep
        if not okRun then error(err, 0) end
    end))

    ---------------------------------------------------------------------------
    -- 3. Giving 不推薦: 5 s 復原, 30 days to give or change, take back any time
    ---------------------------------------------------------------------------

    test("GF-035-G 不推薦: press = 5 s 復原; then given and sent; 推薦 replaces it; taking back any time", done(function()
        local ns = login()
        local R = ns.Recommend
        local v = closedWithB(ns, "gk.g4")
        local rb = R.rowButton(v)
        eq(rb.name, "recommend", "推薦 as before")
        eq(rb.neg.name, "neg", "不推薦 beside it"); eq(rb.neg.enabled, true, "enabled")
        eq(R.toggleNeg("gk.g4"), "delayed", "pressed")
        ok(R.rowButton(v).neg.pendingAt, "不推薦 shows 復原")
        eq(R.rowButton(v).pendingAt, nil, "推薦 does not")
        eq(R.toggleNeg("gk.g4"), "undone", "復原")
        wow.advance(6)
        eq(R.evalOf("gk.g4"), nil, "nothing given")
        R.toggleNeg("gk.g4")
        wow.advance(6)
        eq(R.evalOf("gk.g4"), "-", "不推薦 given")
        eq(R.rowButton(v).neg.name, "negGiven", "已不推薦")
        local val = R.ownValue()
        ok(val and has(val, ",n"), "sent in my CR record: " .. tostring(val))
        ok(oldDecode(ns, val), "0.16.53 reads my record")
        -- 推薦 replaces it.
        R.toggle("gk.g4"); wow.advance(6)
        eq(R.evalOf("gk.g4"), "+", "now 推薦")
        eq(R.own().log[1].neg, nil, "no 不推薦 left")
        -- Back to 不推薦 then take it back.
        eq(R.setEval("gk.g4", "-"), true, "不推薦 again")
        eq(R.set("gk.g4", false), true, "taking back 推薦 leaves 不推薦")
        eq(R.evalOf("gk.g4"), "-", "still 不推薦")
        -- 31 days later: no change to 推薦, taking back allowed.
        R.own().log[1].dealt = R.own().log[1].dealt - 31 * DAY
        R.version = R.version + 1
        local okS, why = R.setEval("gk.g4", "+")
        eq(okS, false, "too late to change"); eq(why, "late", "why")
        rb = R.rowButton(v)
        ok(rb, "a 不推薦 can still be taken back")
        eq(rb.enabled, false, "推薦 greyed"); eq(rb.neg.name, "negGiven", "已不推薦")
        R.toggleNeg("gk.g4"); wow.advance(6)
        eq(R.evalOf("gk.g4"), nil, "taken back")
        eq(R.rowButton(v), nil, "nothing after 30 days (as before)")
    end))

    test("GF-035-G 不參加評價 as before: no 不推薦 either", done(function()
        local ns = login()
        local R = ns.Recommend
        closedWithB(ns, "gk.g5")
        R.setOptOut(true)
        local okS, why = R.setEval("gk.g5", "-")
        eq(okS, false, "refused"); eq(why, "optout", "why")
        eq(R.rowButton(ns.Orders.get("gk.g5")), nil, "no buttons on the row (as 推薦)")
        R.toggleNeg("gk.g5"); wow.advance(6)
        eq(R.evalOf("gk.g5"), nil, "a press does nothing")
        R.setOptOut(false)
        eq(R.setEval("gk.g5", "-"), true, "back in: allowed")
    end))

    test("GF-035-G the 推薦 window: 不推薦 button left of 推薦, 對方不推薦, layout", done(function()
        local ns = login()
        local K = GFTESTL_KIT
        closedWithB(ns, "gk.g6", { neg = true })
        local f = ns.Recommend.openWindow()
        eq(f.rows[1].got:GetText(), "對方不推薦", "乙 不推薦 me")
        eq(f.rows[1].b:GetText(), "推薦", "推薦 as before")
        eq(f.rows[1].nb:GetText(), "不推薦", "不推薦")
        eq(table.concat(K.layoutProblems(f), " | "), "", "window layout")
        eq(table.concat(K.fitProblems(f), " | "), "", "window fit")
        eq(table.concat((K.hitProblems(f)), " | "), "", "window mouse")
        ok(K.rectOf(f.rows[1].nb).r <= K.rectOf(f.rows[1].b).l, "left of 推薦")
        ok(K.rectOf(f.rows[1].got).r <= K.rectOf(f.rows[1].nb).l, "after the 對方 column")
        wow.click(f.rows[1].nb)
        eq(f.rows[1].nb:GetText(), "復原", "復原")
        eq(f.rows[1].b:GetText(), "推薦", "推薦 untouched")
        wow.advance(5.5)
        ns.Recommend.refreshWindow()
        eq(f.rows[1].nb:GetText(), "已不推薦", "已不推薦")
        eq(table.concat(K.layoutProblems(f), " | "), "", "layout with 已不推薦")
    end))

    ---------------------------------------------------------------------------
    -- 4. Switch off: as 0.16.53
    ---------------------------------------------------------------------------

    test("GF-035-G off: no db.xg, nothing sent, lines and 同步與診斷 as 0.16.53, cross calls refused", done(function()
        local ns = login()
        local R = ns.Recommend
        closedWithB(ns, "gk.g7", { got = true })
        eq(ns.CrossGuild.isOn(), false, "off")
        ok(ns.CrossGuild.kinds.C, "kind C known to the core (registering sends nothing)")
        eq(R.crossOn(), false, "cross off")
        eq((R.onCrossDeal({ id = "x1.a", other = key(ns, OUT), role = "b" })), false, "onCrossDeal refused")
        eq((R.onCrossView({ xg = true, state = "deal", id = "x1.a", xgCustomerKey = key(ns, ME), xgCrafterKey = key(ns, OUT) })), false, "view refused")
        eq(R.rowButton({ xg = true, state = "deal", id = "x1.a" }), nil, "no button on an xg view")
        eq(R.statText("Player-" .. A), "成交 1 單（1 人）｜推薦 1", "line as before")
        eq(R.statTextKey(key(ns, OUT)), nil, "nothing for outsiders")
        ok(not has(R.diagText(), "跨公會"), "diag as before: " .. R.diagText())
        eq(#R.entries(), 1, "window: the guild deal only")
        wow.advance(120)
        eq(#xsent(), 0, "nothing sent")
        local saved = wow.logout()
        eq(saved.GreenFangToolkitDB.xg, nil, "no xg table")
    end))

    ---------------------------------------------------------------------------
    -- 5. Cross-guild halves: mine, theirs, counted when both are here
    ---------------------------------------------------------------------------

    test("GF-035-G cross: my half goes out as C (not relayable); theirs comes; both = one counted deal, seen", done(function()
        local ns = login()
        local R, X = ns.Recommend, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        local me, out = X.myKey(), key(ns, OUT)
        local t = ns.Share.serverNow()
        eq(R.onCrossDeal({ id = "x1a.1", other = out, role = "b", dealt = t - 60, item = 2862 }), true, "my half written")
        eq(R.onCrossDeal({ id = "x1a.1", other = out, role = "b", dealt = t - 60 }), true, "once per order")
        wow.advance(2)
        local c = lastSent("C")
        ok(c, "C snapshot sent")
        eq(c.chatType, "CHANNEL", "on the channel")
        ok(has(c.msg, X.esc("x1a.1") .. ";" .. X.esc(out) .. ";b;"), "my half: " .. c.msg)
        eq(R.crossStats(out).deals, 0, "only my half: not counted")
        eq(R.mineText(), "還沒有成交紀錄", "own line: nothing yet")
        -- 外人's half: crafter, naming me.
        snapC(ns, OUT, { half(ns, "x1a.1", me, "c", t - 60) })
        eq(seenCount(ns), 1, "witnessed")
        eq(R.statTextKey(out), "成交 1 單（1 人）｜推薦 0", "外人's line")
        eq(R.mineText(), "成交 1 單（1 人）｜推薦 0", "my line counts it")
        -- 推薦 from me; 不推薦 from them.
        eq(R.setCross("x1a.1", "+"), true, "I 推薦")
        eq(R.statTextKey(out), "成交 1 單（1 人）｜推薦 1", "外人 has one 推薦")
        wow.advance(2)
        ok(has(lastSent("C").msg, ";b;" .. ns.Share.b36(t - 60) .. ";" .. ns.Share.b36(2862) .. ";1;"), "sent with 推薦")
        snapC(ns, OUT, { half(ns, "x1a.1", me, "c", t - 60, "n", t) })
        eq(R.mineText(), "成交 1 單（1 人）｜推薦 0｜不推薦 1", "外人 不推薦 me")
        -- Relaying C: dropped by the core (not a relay kind).
        hello(ns, RELAYER, "")
        local before = X.stats.drop["relay-kind"] or 0
        from(RELAYER, "X1~R~" .. X.esc(key(ns, LONE)) .. "~C~" .. ns.Share.b36(t) .. "~" .. half(ns, "x9.9", me, "c", t - 10))
        eq(X.stats.drop["relay-kind"], before + 1, "a relayed C is dropped")
        eq(seenCount(ns), 1, "nothing new")
    end))

    test("GF-035-G cross: one-sided, forged, same-role and future halves count for nobody", done(function()
        local ns = login()
        local R, X = ns.Recommend, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會"); hello(ns, LONE, "")
        local me, out, lone = X.myKey(), key(ns, OUT), key(ns, LONE)
        local t = ns.Share.serverNow()
        -- 外人 claims deals with 獨行俠 and with me (I have no such half); 獨行俠 says nothing.
        snapC(ns, OUT, { half(ns, "x2.1", lone, "b", t - 60, "n", t), half(ns, "x2.2", me, "b", t - 60, "n", t) })
        eq(seenCount(ns), 0, "nothing witnessed")
        eq(R.crossStats(lone).deals, 0, "獨行俠: no deal")
        eq(R.mineText(), "還沒有成交紀錄", "me: no deal")
        -- 獨行俠 also says buyer (same role): no deal.
        snapC(ns, LONE, { half(ns, "x2.1", out, "b", t - 60) })
        eq(seenCount(ns), 0, "same roles: nothing")
        -- 獨行俠 names someone else: no deal.
        snapC(ns, LONE, { half(ns, "x2.1", key(ns, RELAYER), "c", t - 60) })
        eq(seenCount(ns), 0, "names another: nothing")
        -- Future and very old deals, a deal with oneself: dropped items.
        local p = ns.Recommend.crossParse
        eq(p(half(ns, "x3", me, "c", t + 3600), { author = out }), nil, "an hour ahead: dropped")
        eq(p(half(ns, "x3", me, "c", t - 400 * DAY), { author = out }), nil, "older than 365 days: dropped")
        eq(p(half(ns, "x3", out, "c", t), { author = out }), nil, "with oneself: dropped")
        eq(p(half(ns, "x3", me, "x", t), { author = out }), nil, "unknown role: dropped")
        local id, h = p(half(ns, "x3", me, "c", t, "?", t), { author = out })
        ok(id and h.ev == nil, "an unknown evaluation (newer client): the deal stays, no evaluation")
        ok(p(half(ns, "x3", me, "c", t) .. ";more;fields", { author = out }), "more fields: read")
        -- A half under my key from someone else is not mine: the core keys it by its sender.
        snapC(ns, OUT, { half(ns, "x4.1", out, "c", t - 60) })
        eq(seenCount(ns), 0, "still nothing")
    end))

    test("GF-035-G witness: third parties' deal kept 365 days, after a side takes its half back; evaluations follow their author", done(function()
        local ns = login()
        local R, X = ns.Recommend, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會"); hello(ns, LONE, "")
        local out, lone = key(ns, OUT), key(ns, LONE)
        local t = ns.Share.serverNow()
        -- 外人 ordered from 獨行俠 and gave 不推薦; 獨行俠's half confirms.
        snapC(ns, OUT, { half(ns, "x5.1", lone, "b", t - 60, "n", t - 30) })
        snapC(ns, LONE, { half(ns, "x5.1", out, "c", t - 60) })
        eq(seenCount(ns), 1, "witnessed")
        eq(R.statTextKey(lone), "成交 1 單（1 人）｜推薦 0｜不推薦 1", "獨行俠's line")
        eq(R.statTextKey(out), "成交 1 單（1 人）｜推薦 0", "外人's line")
        -- 獨行俠 takes its half back (empty snapshot): the deal and the 不推薦 stay.
        snapC(ns, LONE, {})
        eq(R.statTextKey(lone), "成交 1 單（1 人）｜推薦 0｜不推薦 1", "kept after the withdrawal")
        -- 外人 changes to 推薦 (its own half): followed.
        snapC(ns, OUT, { half(ns, "x5.1", lone, "b", t - 60, "1", t - 10) })
        eq(R.statTextKey(lone), "成交 1 單（1 人）｜推薦 1", "the evaluator's change is followed")
        -- 外人 takes its evaluation back: followed; takes its whole half back: last word stays.
        snapC(ns, OUT, { half(ns, "x5.1", lone, "b", t - 60) })
        eq(R.statTextKey(lone), "成交 1 單（1 人）｜推薦 0", "taken back")
        -- An evaluation written later than 30 days after the deal counts for nobody.
        snapC(ns, OUT, { half(ns, "x5.1", lone, "b", t - 60, "n", t - 60 + 40 * DAY - 0) })
        eq(R.statTextKey(lone), "成交 1 單（1 人）｜推薦 0", "a late evaluation: not counted (and in the future: dropped)")
        -- Every seen entry carries at (the core prunes by it, 365 days).
        for k, e in pairs(X.store(true).seen) do ok(type(e.at) == "number", "at on " .. k) end
        -- Switched off: others' halves go, the witness stays; lines back to the guild's only.
        X.setOn(false)
        eq(R.statTextKey(lone), nil, "off: nothing shown")
        eq(next(X.store(true).cr or {}), nil, "others' halves gone")
        eq(seenCount(ns), 1, "the witness stays")
        -- 366 days later the core prunes it.
        X.setOn(true)
        X.store(true).seen["C|" .. out .. "|" .. lone .. "|x5.1"].at = ns.now() - 366 * DAY
        X.prune()
        eq(seenCount(ns), 0, "pruned after 365 days")
    end))

    ---------------------------------------------------------------------------
    -- 6. One set of numbers: guild CR and cross-guild C together, a deal once
    ---------------------------------------------------------------------------

    test("GF-035-G merged: 乙's guild deal with me and 乙's cross deal with 外人 in one line; the same order once", done(function()
        local ns = login()
        local R, X = ns.Recommend, ns.CrossGuild
        closedWithB(ns, "gk.g8", { got = true })
        eq(R.statText("Player-" .. B), "成交 1 單（1 人）｜推薦 0", "乙: the guild deal")
        connect(ns)
        hello(ns, OUT, "別的公會")
        local out, mate = key(ns, OUT), key(ns, MATE)
        local t = ns.Share.serverNow()
        -- 乙 (my guild) made something for 外人, who gave 不推薦; both halves on the channel.
        snapC(ns, MATE, { half(ns, "x6.1", out, "c", t - 60) })
        snapC(ns, OUT, { half(ns, "x6.1", mate, "b", t - 60, "n", t - 30) })
        eq(seenCount(ns), 1, "witnessed (a guild member's half is kept)")
        eq(R.statText("Player-" .. B), "成交 2 單（2 人）｜推薦 0｜不推薦 1", "乙: guild + cross in one line")
        eq(R.statTextKey(mate), "成交 2 單（2 人）｜推薦 0｜不推薦 1", "by key: the member's line")
        -- The same order id also in the guild's records: counted once.
        snapC(ns, MATE, { half(ns, "gk.g8", out, "c", t - 60), half(ns, "x6.1", out, "c", t - 60) })
        snapC(ns, OUT, { half(ns, "gk.g8", mate, "b", t - 60), half(ns, "x6.1", mate, "b", t - 60, "n", t - 30) })
        eq(seenCount(ns), 2, "two witnessed")
        eq(R.statText("Player-" .. B), "成交 2 單（2 人）｜推薦 0｜不推薦 1", "gk.g8 not twice")
        -- Off again: 乙's line as 0.16.53.
        X.setOn(false)
        eq(R.statText("Player-" .. B), "成交 1 單（1 人）｜推薦 0", "off: the guild's only")
    end))

    test("GF-035-G 不參加評價: my C goes empty, no new half; X3's view hook; window lists cross deals", done(function()
        local ns = login()
        local R, X = ns.Recommend, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        local me, out = X.myKey(), key(ns, OUT)
        local t = ns.Share.serverNow()
        -- The X3 view (Orders.xgOnDeal gives these).
        eq(R.onCrossView({ xg = true, state = "deal", id = "x7.1", xgCustomerKey = out, xgCrafterKey = me, closedAt = t - 60, item = "2862" }), true, "view: I made it")
        local h = R.crossHalf("x7.1")
        eq(h.role, "c", "crafter"); eq(h.other, out, "for 外人"); eq(h.item, 2862, "item")
        eq((R.onCrossView({ xg = true, state = "open", id = "x7.2", xgCustomerKey = out, xgCrafterKey = me })), false, "not 成交: nothing")
        snapC(ns, OUT, { half(ns, "x7.1", me, "b", t - 60, "1", t - 30) })
        local list = R.entries()
        eq(#list, 1, "the window lists it"); eq(list[1].xg, true, "cross"); eq(list[1].got, true, "外人 推薦 me")
        eq(list[1].name, X.short(out), "外人's short name")
        local rb = R.rowButton({ xg = true, state = "deal", id = "x7.1" })
        eq(rb.name, "recommend", "推薦 on the xg row"); eq(rb.neg.name, "neg", "and 不推薦")
        eq(R.toggleNeg("x7.1"), "delayed", "pressed")
        wow.advance(6)
        eq(R.crossHalf("x7.1").ev, "-", "不推薦 on my half")
        wow.advance(2)
        ok(has(lastSent("C").msg, ";n;"), "sent")
        -- 不參加評價: an empty C goes out; new deals are refused.
        R.setOptOut(true)
        wow.advance(2)
        local c = lastSent("C")
        ok(c.msg:match("^X1~C~[0-9a-z]+~$"), "empty C (withdrawn): " .. c.msg)
        local okD, why = R.onCrossDeal({ id = "x7.3", other = out, role = "b" })
        eq(okD, false, "refused"); eq(why, "optout", "why")
        eq(R.rowButton({ xg = true, state = "deal", id = "x7.1" }), nil, "no button")
        R.setOptOut(false)
        wow.advance(2)
        ok(has(lastSent("C").msg, X.esc("x7.1")), "my half is back")
        ok(has(R.diagText(), "跨公會：我的成交 1 筆、見證 1 筆"), "diag: " .. R.diagText())
    end))

    test("GF-035-G no ranking: the order of crafters does not follow the numbers", function()
        local f = assert(io.open(ADDON_DIR .. "/Recommend.lua", "rb"))
        local src = f:read("*a"):gsub("%-%-[^\n]*", "")
        f:close()
        for _, w in ipairs({ "SendChatMessage", "badge", "rank(" }) do ok(not src:find(w, 1, true), "Recommend.lua has no " .. w) end
    end)
end
