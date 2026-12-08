-- GF-031-A (GF-REVIEW-13 batch 4, D-029): 冒險單與團隊規劃.
--   R13-7  an older copy of my tickets does not bring back what I deleted or cleared
--   R13-8  kicked then invited: they answer the invitation, at a new time
--   R13-10 two leaders with one ticket id: the one the id names leads it
--   R13-21 invited and signed up by themselves: on the ticket, not 受邀請
--   R13-23 published plans belong to the character that published them
--   R13-24 each character keeps its own logout time
--   R13-33 a leader already offline counts from the roster's 上次上線
--   R13-34 ended tickets do not take the room of a new one
--   R13-35 「名字-姓氏」 in a system line finds 「名字 姓氏」
--   R13-36 the raid plan ledger makes room; people who left the ticket leave the plan
-- Offline only; not checked in the Forever client. Made-up names and GUIDs.

return function(T)
    local test0, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local H = 3600

    local LEAK = { "GetGuildRosterLastOnline", "ERR_INVITE_PLAYER_S", "ERR_DECLINE_GROUP_S" }
    local function test(name, fn)
        test0(name, function()
            local saved = {}
            for _, n in ipairs(LEAK) do saved[n] = rawget(_G, n) end
            local good, err = pcall(fn)
            for _, n in ipairs(LEAK) do _G[n] = saved[n] end
            if not good then error(err, 0) end
        end)
    end

    local EXTRA = { { "小綠 長牙", "PRIEST", "E" }, { "大綠 短牙", "MAGE", "F" }, { "老綠 斷牙", "ROGUE", "G" } }
    local function roster()
        local r = wow.defaultRoster()
        for _, x in ipairs(EXTRA) do
            r[#r + 1] = { name = x[1] .. "-測試伺服器", rank = "會員", level = 60, class = "?", classToken = x[2],
                zone = "奧格瑪", online = true, guid = "Player-0000-0000000" .. x[3] }
        end
        return r
    end
    local function player(x)
        local p = wow.defaultPlayer()
        if x == "C" then p.guid, p.name = "Player-0000-0000000C", "測試丙" end
        return p
    end
    local function login(opts, saved)
        opts = opts or {}
        opts.roster = opts.roster or roster()
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession(); ns.Adventure.resetSession(); ns.Raid.resetSession()
        return ns
    end
    local function offer(ns, a, g, list, t)
        local Adv = ns.Adventure
        local v = Adv.encodeList(list)
        local r = Adv.ledger:offer(a, g, t or ns.Share.serverNow(), ns.Share.hash(v), v)
        Adv.refresh()
        return r
    end
    local function act(ns, a, id, ac, at, role)
        return offer(ns, a, "A", { { id = id, ac = ac, at = at, ap = (ac == "ap" or ac == "ia") and at or nil,
            ak = (ac == "ap" or ac == "ia") and ac or nil, ro = role or "d", rb = "" } }, at)
    end
    local function has(list, a) for _, x in ipairs(list or {}) do if x.a == a then return x end end end
    local function mine(ns, id) for _, e in ipairs(ns.Adventure.listOf(A, "T")) do if e.id == id then return e end end end
    local function now(ns) return ns.Share.serverNow() end
    local function step(n) wow.state.now = wow.state.now + (n or 1) end
    local function open(ns, extra)
        local o = { dungeon = "sfk", roles = { t = 1, h = 1, d = 3 }, leaderRole = "d", timeMode = "n" }
        for k, v in pairs(extra or {}) do o[k] = v end
        return ns.Adventure.open(o)
    end

    ---------------------------------------------------------------------------
    -- R13-8, R13-21
    ---------------------------------------------------------------------------

    test("gf031a R13-8 kicked then invited: not back in the seat until they accept, then at the new time", function()
        local ns = login()
        local Adv = ns.Adventure
        local id = open(ns)
        local t0 = now(ns)
        act(ns, B, id, "ap", t0, "t")
        ok(has(Adv.get(id).members, B), "B signed up and seated")
        step(10); ok(Adv.leader(id, "kick", B), "kicked")
        ok(not has(Adv.get(id).members, B), "kicked: gone")
        step(10); ok(Adv.leader(id, "invite", B), "invited again")
        local v = Adv.get(id)
        ok(not has(v.members, B), "not seated by the old sign-up")
        ok(has(v.invited, B), "shown invited: has to answer")
        eq(Adv.myStatus(v, B), "i", "B sees 受邀請")
        step(10)
        local t3 = now(ns)
        act(ns, B, id, "ia", t3, "t")
        local m = has(Adv.get(id).members, B)
        ok(m, "accepted: seated"); eq(m.at, t3, "signed up at the time of 接受")
    end)

    test("gf031a R13-8 kicked, invited, invitation taken back: they stay out", function()
        local ns = login()
        local Adv = ns.Adventure
        local id = open(ns)
        act(ns, B, id, "ap", now(ns), "t")
        step(5); Adv.leader(id, "kick", B)
        step(5); Adv.leader(id, "invite", B)
        step(5); ok(Adv.leader(id, "uninvite", B), "taken back")
        local v = Adv.get(id)
        ok(not has(v.members, B) and not has(v.invited, B), "not back on the ticket")
        ok(v.kicked[B], "still kicked")
    end)

    test("gf031a R13-21 invited, then signed up by themselves: seated, no longer 受邀請", function()
        local ns = login()
        local Adv = ns.Adventure
        local id = open(ns)
        step(5); ok(Adv.leader(id, "invite", B), "invited")
        step(5)
        local t1 = now(ns)
        act(ns, B, id, "ap", t1, "t")
        local v = Adv.get(id)
        local m = has(v.members, B)
        ok(m, "seated by the sign-up"); eq(m.at, t1, "at the sign-up time")
        ok(not has(v.invited, B), "not also invited")
        eq(Adv.myStatus(v, B), "m", "B sees 已錄取")
    end)

    ---------------------------------------------------------------------------
    -- R13-7
    ---------------------------------------------------------------------------

    test("gf031a R13-7 an older copy of mine does not bring back deleted or cleared tickets; a new one still comes in", function()
        local ns = login()
        local Adv = ns.Adventure
        local del = open(ns)
        local clr = open(ns)
        local old = Adv.ledger:get(A, "T").v -- the copy my other computer still has
        step(5)
        ok(Adv.deleteTicket(del), "deleted (nobody on it)")
        step(5); Adv.leader(clr, "cancel")
        step(5); Adv.clearEnded()
        ok(not mine(ns, del) and not mine(ns, clr), "both gone here")
        -- The other computer also opened one this computer never saw.
        local list = Adv.decodeList(old)
        local t = now(ns)
        local other = "a" .. ns.Share.hash(A) .. ".zz1"
        list[#list + 1] = { id = other, src = "g", ver = 1, cr = t, ds = "rfc", qs = "", tm = "n", rt = 1, rh = 1, rd = 3,
            lr = "d", tg = 0, md = "a", st = "o", sa = t, rv = 1 }
        Adv.mergeSelf("T", Adv.encodeList(list))
        ok(not mine(ns, del), "deleted ticket not back")
        ok(not mine(ns, clr), "cleared ticket not back")
        ok(mine(ns, other), "the other computer's new ticket is merged")
    end)

    test("gf031a R13-7 a ticket pruned after a day and my sign-up on an ended ticket stay gone", function()
        local ns = login()
        local Adv = ns.Adventure
        local id = open(ns)
        offer(ns, B, "T", { { id = "a" .. ns.Share.hash(B) .. ".b1", src = "g", ver = 1, cr = now(ns), ds = "rfc", qs = "",
            tm = "n", rt = 1, rh = 1, rd = 3, lr = "d", tg = 0, md = "a", st = "o", sa = now(ns) } })
        local bid = "a" .. ns.Share.hash(B) .. ".b1"
        ok(Adv.worker(bid, "apply"), "signed up on B's ticket")
        local oldT, oldA = Adv.ledger:get(A, "T").v, Adv.ledger:get(A, "A").v
        step(5); Adv.leader(id, "cancel")
        step(Adv.KEEP_CLOSED + 10); Adv.maintain()
        ok(not mine(ns, id), "pruned after a day")
        -- B's ticket ended (B cancelled); I cleared my ended sign-ups.
        offer(ns, B, "T", { { id = bid, src = "g", ver = 1, cr = now(ns) - 100, ds = "rfc", qs = "", tm = "n", rt = 1, rh = 1,
            rd = 3, lr = "d", tg = 0, md = "a", st = "x", sa = now(ns) } })
        Adv.clearEnded()
        eq(#Adv.listOf(A, "A"), 0, "sign-up cleared")
        Adv.mergeSelf("T", oldT); Adv.mergeSelf("A", oldA)
        ok(not mine(ns, id), "the open copy of the pruned ticket is not taken")
        eq(#Adv.listOf(A, "A"), 0, "the sign-up on the ended ticket is not taken")
    end)

    test("gf031a R13-7 through the ledger: an older copy heard later changes nothing that left on purpose", function()
        local ns = login()
        local Adv = ns.Adventure
        local id = open(ns)
        local rec = Adv.ledger:get(A, "T")
        local oldV, oldT = rec.v, rec.t
        step(5); Adv.deleteTicket(id)
        local before = Adv.ledger:get(A, "T").v
        eq(Adv.ledger:offer(A, "T", oldT, ns.Share.hash(oldV), oldV), "older", "older copy")
        wow.advance(1)
        eq(Adv.ledger:get(A, "T").v, before, "my record unchanged")
    end)

    ---------------------------------------------------------------------------
    -- R13-10
    ---------------------------------------------------------------------------

    test("gf031a R13-10 a ticket id taken by another author: the leader the id names keeps it", function()
        local ns = login()
        local Adv = ns.Adventure
        local id = open(ns)
        ok(Adv.idOwner(id, A), "my id names me"); ok(not Adv.idOwner(id, C), "not C")
        ok(Adv.idOwner("g" .. ns.Share.hash(B) .. ".x1", B), "0.12.0 g ids too")
        local fake = { id = id, src = "g", ver = 1, cr = now(ns), ds = "sfk", qs = "", tm = "n", rt = 1, rh = 1, rd = 3,
            lr = "d", tg = 0, md = "a", st = "x", sa = now(ns), rs = "manual" }
        offer(ns, C, "T", { fake }, now(ns) + 5) -- C sorts after A: before, C's copy won
        local v = Adv.get(id)
        eq(v.leader, A, "still mine"); ok(not v.closed, "not cancelled by C")
        ok(Adv.leader(id, "cancel"), "I can still manage it")
        -- C's own ticket under C's id is taken as before; an id nobody owns too.
        local cid = "a" .. ns.Share.hash(C) .. ".c1"
        offer(ns, C, "T", { fake, { id = cid, src = "g", ver = 1, cr = now(ns), ds = "rfc", qs = "", tm = "n", rt = 1, rh = 1,
            rd = 3, lr = "d", tg = 0, md = "a", st = "o", sa = now(ns) } }, now(ns) + 10)
        eq(Adv.get(cid).leader, C, "C leads C's ticket")
        offer(ns, D, "T", { { id = "t1", src = "g", ver = 1, cr = now(ns), ds = "rfc", qs = "", tm = "n", rt = 1, rh = 1, rd = 3,
            lr = "d", tg = 0, md = "a", st = "o", sa = now(ns) } })
        eq(Adv.get("t1").leader, D, "an id without a hash: as before")
        eq(Adv.get(id).leader, A, "mine stays mine")
    end)

    ---------------------------------------------------------------------------
    -- R13-24
    ---------------------------------------------------------------------------

    test("gf031a R13-24 another character's logout does not hide how long I was away", function()
        local ns = login({ player = player("A") })
        local id = open(ns)
        local t0 = now(ns)
        local saved = wow.logout()
        -- Another character of the account plays for two hours.
        ns = login({ player = player("C"), now = t0 + 60 }, saved)
        ns.Adventure.onLogin()
        step(2 * H) -- C logs out two hours later
        saved = wow.logout()
        ns = login({ player = player("A"), now = t0 + 2 * H + 120 }, saved)
        eq(ns.Adventure.onLogin(), 1, "closed one")
        local e = mine(ns, id)
        ok(e, "still in my record")
        eq(e.st, "x", "cancelled: I was away two hours"); eq(e.rs, "offline", "for being offline")
        ok(type(ns.db.adventure.logoutBy) ~= "table" or ns.db.adventure.logoutBy[A] == nil, "my time used up")
    end)

    test("gf031a R13-24 a short time away still keeps my ticket open", function()
        local ns = login({ player = player("A") })
        local id = open(ns)
        local t0 = now(ns)
        local saved = wow.logout()
        ns = login({ player = player("A"), now = t0 + 5 * 60 }, saved)
        eq(ns.Adventure.onLogin(), 0, "nothing closed")
        eq(mine(ns, id).st, "o", "5 minutes: still open")
    end)

    ---------------------------------------------------------------------------
    -- R13-33
    ---------------------------------------------------------------------------

    test("gf031a R13-33 a leader offline before I came counts from the roster's last online", function()
        local ns = login()
        local Adv = ns.Adventure
        local cid = "a" .. ns.Share.hash(C) .. ".c1" -- C is offline in the roster
        offer(ns, C, "T", { { id = cid, src = "g", ver = 1, cr = now(ns) - 3 * H, ds = "rfc", qs = "", tm = "n", rt = 1, rh = 1,
            rd = 3, lr = "d", tg = 0, md = "a", st = "o", sa = now(ns) - 3 * H } })
        local v = Adv.get(cid)
        ok(v.leaderOffline, "offline"); ok(not v.closed, "no roster time: counted from now, still open")
        Adv.resetSession()
        GetGuildRosterLastOnline = function(i)
            local _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
            if guid == "Player-0000-0000000C" then return 0, 0, 0, 2 end
            return 0, 0, 0, 0
        end
        Adv.refresh()
        v = Adv.get(cid)
        eq(v.state, "cancel", "offline two hours by the roster: cancelled"); eq(v.closeReason, "offline", "why")
    end)

    ---------------------------------------------------------------------------
    -- R13-34
    ---------------------------------------------------------------------------

    test("gf031a R13-34 15 open and 5 ended tickets: a new one still opens (the oldest ended one makes room)", function()
        local ns = login()
        local Adv = ns.Adventure
        local t = now(ns)
        local list = {}
        for i = 1, 20 do
            list[#list + 1] = { id = "a" .. ns.Share.hash(A) .. ".p" .. i, src = "g", ver = 1, cr = t - 1000 + i, ds = "rfc", qs = "",
                tm = "n", rt = 1, rh = 1, rd = 3, lr = "d", tg = 0, md = "a", st = i <= 5 and "x" or "o",
                sa = t - 1000 + i, rs = i <= 5 and "manual" or nil }
        end
        Adv.ledger:put("T", Adv.encodeList(list)); Adv.refresh()
        local id, why = open(ns)
        ok(id, "opened: " .. tostring(why))
        local l = Adv.listOf(A, "T")
        eq(#l, 20, "still 20 in the record")
        ok(not mine(ns, "a" .. ns.Share.hash(A) .. ".p1"), "the oldest ended one left")
        ok(mine(ns, "a" .. ns.Share.hash(A) .. ".p2"), "the next one stays")
    end)

    ---------------------------------------------------------------------------
    -- R13-35
    ---------------------------------------------------------------------------

    test("gf031a R13-35 「名字-姓氏」 in a system line finds the invitation to 「名字 姓氏」, not another 「名字」", function()
        local ns = login()
        local R = ns.Raid
        local keys = R.nameKeys("小牙-石拳")
        eq(keys[1], R.nameKey("小牙 石拳"), "surname form first"); eq(keys[2], R.nameKey("小牙"), "then the old key")
        eq(#R.nameKeys("小牙 石拳-測試伺服器"), 1, "a name with a space: one key")
        ERR_INVITE_PLAYER_S = "你邀請了%s加入隊伍。"
        R.resetPatterns()
        local sent = R.sent()
        local k1, k2 = R.nameKey("小牙 石拳"), R.nameKey("小牙 鐵顎")
        sent[k1] = { name = "小牙-石拳", at = ns.now() }
        sent[k2] = { name = "小牙-鐵顎", at = ns.now() }
        eq(R.onSystem("你邀請了小牙-石拳加入隊伍。"), "confirmed", "matched")
        ok(sent[k1].confirmed, "石拳 confirmed"); ok(not sent[k2].confirmed, "鐵顎 not")
    end)

    ---------------------------------------------------------------------------
    -- R13-23
    ---------------------------------------------------------------------------

    local function plan(ns, name, who)
        local P = ns.RaidPlan
        local p = P.new({ size = 10, name = name })
        p.seats[1] = { a = who or B, name = "人", class = "WARRIOR", role = "t" }
        return p
    end
    local function recIds(ns, a)
        local rec = ns.RaidPlan.ledger:get(a, "P")
        local out = {}
        for _, p in ipairs(rec and ns.RaidPlan.decode(rec.v) or {}) do out[#out + 1] = p.id end
        return table.concat(out, ",")
    end

    test("gf031a R13-23 a plan published by one character is not published again by another", function()
        local ns = login({ player = player("A") })
        local P = ns.RaidPlan
        local pa = plan(ns, "甲的")
        ok(P.publish(pa), "A publishes"); eq(pa.pubBy, A, "by A")
        local saved = wow.logout()
        ns = login({ player = player("C") }, saved)
        P = ns.RaidPlan
        pa = P.get(pa.id)
        ok(P.pubOther(pa), "C sees it published by another character")
        local pc = plan(ns, "丙的", D)
        ok(P.publish(pc), "C publishes its own")
        eq(recIds(ns, C), pc.id, "C's record has only C's plan")
        eq(select(2, P.withdraw(pa)), "other", "C cannot withdraw A's"); ok(pa.pub, "still published")
        eq(select(2, P.publish(pa)), "other", "nor publish it as C")
        saved = wow.logout()
        ns = login({ player = player("A") }, saved)
        P = ns.RaidPlan
        ok(P.pubMine(P.get(pa.id)), "A's again"); eq(recIds(ns, A), pa.id, "A's record unchanged")
        ok(P.withdraw(P.get(pa.id)), "A withdraws"); eq(recIds(ns, A), "", "gone from A's record")
    end)

    test("gf031a R13-23 a plan published by an older version: the character whose record has it takes it", function()
        local ns = login({ player = player("A") })
        local P = ns.RaidPlan
        local pa = plan(ns, "舊的")
        ok(P.publish(pa), "published"); pa.pubBy = nil -- as an older version saved it
        local saved = wow.logout()
        ns = login({ player = player("C") }, saved)
        P = ns.RaidPlan
        local pc = plan(ns, "丙的", D)
        ok(P.publish(pc), "C publishes")
        eq(recIds(ns, C), pc.id, "A's old plan not sent as C's")
        eq(P.get(pa.id).pubBy, "?", "unknown here")
        saved = wow.logout()
        ns = login({ player = player("A") }, saved)
        P = ns.RaidPlan
        P.reconcile()
        eq(P.get(pa.id).pubBy, A, "A's record has it: A's")
    end)

    test("gf031a R13-23 more than 10 plans: published ones stay; a plan only in my record comes back", function()
        local ns = login()
        local P = ns.RaidPlan
        local pub = plan(ns, "發布的")
        ok(P.publish(pub), "published")
        for i = 1, 10 do plan(ns, "新" .. i) end
        eq(#P.list(), 10, "10 kept"); ok(P.get(pub.id), "the published one stayed")
        -- Pushed out by an older version: my record still has it.
        local s = P.store()
        s.plans[pub.id] = nil
        for i = #s.order, 1, -1 do if s.order[i] == pub.id then table.remove(s.order, i) end end
        eq(P.reconcile(true), 1, "rebuilt from my record")
        local back = P.get(pub.id)
        ok(back and P.pubMine(back), "back, mine"); eq(back.name, "發布的", "its name")
        eq(back.seats[1] and back.seats[1].a, B, "its people")
        ok(P.withdraw(back), "and can be withdrawn"); eq(recIds(ns, A), "", "withdrawn")
    end)

    ---------------------------------------------------------------------------
    -- R13-36
    ---------------------------------------------------------------------------

    test("gf031a R13-36 a full plan ledger makes room (the oldest of someone else), never refusing a new author", function()
        local ns = login()
        local P = ns.RaidPlan
        local max = P.ledger.cfg.maxRecords
        P.ledger.cfg.maxRecords = 2
        local good, err = pcall(function()
            local function rec(a, t)
                local v = "id=p1,n=x,sz=10,t=" .. ns.Share.b36(t) .. ",r="
                return P.ledger:offer(a, "P", t, ns.Share.hash(v), v)
            end
            local t = now(ns)
            eq(rec(B, t - 20), "new", "B"); eq(rec(C, t - 10), "new", "C")
            eq(rec(D, t), "new", "D taken (was refused)")
            eq(P.ledger:count(), 2, "still 2"); ok(not P.ledger:get(B, "P"), "the oldest (B) went")
        end)
        P.ledger.cfg.maxRecords = max
        if not good then error(err, 0) end
    end)

    test("gf031a R13-36 帶入報名者 again: people who left the ticket leave the plan; hand-added stay; the plan follows the ticket", function()
        local ns = login()
        local Adv, P = ns.Adventure, ns.RaidPlan
        local function raid()
            return Adv.open({ dungeon = "barrow", roles = { t = 1, h = 1, d = 2 }, leaderRole = "d",
                slots = { { s = now(ns) + 2 * H, d = 3 * H } } })
        end
        local id = raid()
        local t = now(ns)
        act(ns, B, id, "ap", t + 1, "t")
        act(ns, C, id, "ap", t + 2, "h")
        local p = P.new({ size = 10, name = "團" })
        local n = P.importTicket(p, Adv.get(id))
        ok(n >= 3, "came in: " .. n)
        P.add(p, { a = D, name = "測試丁", class = "HUNTER", role = "d" })
        act(ns, C, id, "wd", t + 5, "h")
        local n2, gone = P.importTicket(p, Adv.get(id))
        eq(n2, 0, "nobody new"); eq(gone, 1, "C left")
        ok(not P.find(p, "a:" .. C), "C out of the plan"); ok(P.find(p, "a:" .. B), "B stays"); ok(P.find(p, "a:" .. D), "hand-added stays")
        ok(P.undoLast(p) and P.find(p, "a:" .. C), "復原 brings C back")
        local id2 = raid()
        P.importTicket(p, Adv.get(id2))
        eq(p.ticket, id2, "follows the ticket imported last")
    end)
end
