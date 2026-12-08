-- GF-030-A: GF-REVIEW-13 batch 1, the shared sync layer (Ledger / Share / Init).
-- R13-5 ledger catch-up pushes authors only I hold, R13-6 GFTKS keeps own data
-- through a boss fight / combat, R13-9 ledger heal of my own records, R13-25
-- queues and login steps follow a guild change. Made-up names. I am A.

return function(T)
    local test, eq, ok, wow, ADDON_DIR, realPrint = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR, T.realPrint
    local A, B = "0000-0000000A", "0000-0000000B"
    local NAME_B = "測試乙-測試伺服器"
    local function pat(x) return (x:gsub("%-", "%%-")) end
    local RECIPE, ITEM, SKILL = 2660, 2862, 164

    local function login()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        ns.Orders.resetSession()
        return ns
    end

    local function count(prefix, from, pred)
        local c = 0
        for i = (from or 0) + 1, #wow.state.sent do
            local m = wow.state.sent[i]
            if m.prefix == prefix and (not pred or pred(m)) then c = c + 1 end
        end
        return c
    end

    ---------------------------------------------------------------------------
    -- R13-6: GFTKS own data held by a boss fight or combat
    ---------------------------------------------------------------------------

    test("GF-030-A R13-6 GFTKS own record queued through a 400 s boss fight still goes out", function()
        local ns = login()
        local Share = ns.Share
        wow.advance(60)
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 10)
        ok(ns.Raid.chatLocked(), "locked")
        local before = count("GFTKS")
        ok(Share.sendRecord(A, "B", true), "own B queued")
        ok(Share.queued() > 0, "queued")
        wow.advance(400)
        eq(count("GFTKS", 0) - before, 0, "nothing sent during the fight")
        wow.fireRaw("ENCOUNTER_END", 3001, "測試首領", 9, 10, 1)
        wow.advance(5)
        ok(count("GFTKS") > before, "own record sent after the fight (was dropped as stale before)")
    end)

    test("GF-030-A R13-6 control: a 100 s boss fight, the record goes out afterwards", function()
        local ns = login()
        wow.advance(60)
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 10)
        local before = count("GFTKS")
        ok(ns.Share.sendRecord(A, "B", true), "own B queued")
        wow.advance(100)
        wow.fireRaw("ENCOUNTER_END", 3001, "測試首領", 9, 10, 1)
        wow.advance(5)
        ok(count("GFTKS") > before, "sent after a short fight")
    end)

    test("GF-030-A R13-6 GFTKS and GFTKO own data kept through a long fight outside an encounter (combat)", function()
        local ns = login()
        wow.advance(60)
        wow.enterCombat()
        local before, beforeO = count("GFTKS"), count("GFTKO")
        ok(ns.Share.sendRecord(A, "B", true), "own B queued")
        local id = ns.Orders.place({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1 })
        ok(id, "order placed in combat")
        wow.advance(700) -- longer than both STALE (300) and the ledger's 600
        eq(count("GFTKS") - before, 0, "nothing during combat")
        wow.leaveCombat()
        wow.advance(10)
        ok(count("GFTKS") > before, "GFTKS own record sent after combat")
        ok(count("GFTKO", 0, function(m) return m.chatType == "GUILD" and m.msg:find("~" .. A .. "~W~", 1, true) end)
            > 0 and count("GFTKO") > beforeO, "own order (W) sent after combat")
    end)

    test("GF-030-A R13-6 a reply for someone else's request still expires during a fight", function()
        local ns = login()
        local Share = ns.Share
        wow.advance(60)
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 10)
        -- A GUILD catalog part answering someone (tagged) is no use after CONTROL_STALE.
        ok(Share.enqueue("GFS1~C~zz~1~1", "catalog", nil, "catalog|x"), "reply queued")
        wow.advance(400)
        wow.fireRaw("ENCOUNTER_END", 3001, "測試首領", 9, 10, 1)
        wow.advance(5)
        eq(count("GFTKS", 0, function(m) return m.msg == "GFS1~C~zz~1~1" end), 0, "stale reply dropped, as before")
    end)

    ---------------------------------------------------------------------------
    -- R13-5: the ledger catch-up pushes what only I hold
    ---------------------------------------------------------------------------

    local function mineOut(from, who)
        return count("GFTKO", from, function(m)
            return m.msg:find("~I~", 1, true) ~= nil and m.msg:find("~" .. who .. "~", 1, true) ~= nil
        end)
    end

    test("GF-030-A R13-5 old answerer (no bucket mask) not listing me: my own index goes to it", function()
        local ns = login()
        local O = ns.Orders
        local id = O.place({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1 })
        ok(id, "placed while nobody was online")
        wow.advance(30)
        local led = O.ledger
        led:resetSession()
        ok(led:announce(), "login Q")
        local qid = led.qid
        local v = O.encodeServices({ active = { [SKILL] = true }, fees = {}, recipeFees = {}, recipeSkill = {}, feeMats = {}, recipeMats = {} })
        led:offer(B, "O", ns.Share.serverNow(), ns.Share.hash(v), v)
        local before = #wow.state.sent
        eq(led:onMessage("GFTKO", "L1~C~" .. qid .. "~1~1~" .. B .. "." .. led:digest(B), "WHISPER", NAME_B), "ok", "catalog in")
        wow.advance(60)
        ok(mineOut(before, A) > 0, "my index (I) offered to B (was never before)")
        -- B lacks my W: it asks for it; my V goes back to B.
        local idx
        for i = before + 1, #wow.state.sent do
            local m = wow.state.sent[i]
            if m.prefix == "GFTKO" and m.msg:find("~I~" .. A .. "~", 1, true) then idx = m end
        end
        ok(idx and idx.chatType == "WHISPER", "whispered to the answerer")
        local w = led:get(A, "W")
        local mark = #wow.state.sent
        eq(led:onMessage("GFTKO", "L1~G~" .. A .. ".W." .. ns.Share.b36(w.t), "WHISPER", NAME_B), "ok", "B asks")
        wow.advance(10)
        ok(count("GFTKO", mark, function(m) return m.msg:find("~" .. A .. "~W~", 1, true) ~= nil end) > 0, "my W goes to B")
        -- Listed with the same digest: nothing pushed again.
        led:resetSession(); led:announce()
        local m2 = #wow.state.sent
        eq(led:onMessage("GFTKO", "L1~C~" .. led.qid .. "~1~1~" .. A .. "." .. led:digest(A), "WHISPER", NAME_B), "ok", "catalog 2")
        wow.advance(60)
        eq(mineOut(m2, A), 0, "B already holds mine: no push")
    end)

    -- A small ledger of its own (no roster rules), to hold many authors.
    local function testLedger(ns)
        local led = ns.Ledger.new({ id = "gf030a", prefix = "GFTKO", burst = 50, refill = 50,
            selfAuthor = function() return ns.Share.selfAuthor() end })
        led:resetSession()
        return led
    end
    local function plant(ns, led, a, g, v)
        v = v or ("v" .. a)
        return led:offer(a, g or "X", ns.Share.serverNow() - 100, ns.Share.hash(v), v)
    end

    test("GF-030-A R13-5 new answerer: authors in the covered buckets go out, others do not, with a cap", function()
        local ns = login()
        -- Take the real ledgers out of the way (same prefix): only the test ledger answers.
        local saved = ns.Ledger.list
        ns.Ledger.list = {}
        local led = testLedger(ns)
        eq(plant(ns, led, A), "new", "mine")
        local mineB = led:bucketOf(A)
        local covered, outside = {}, {}
        for i = 1, 400 do
            local a = string.format("0000-1%07d", i)
            local b = led:bucketOf(a)
            if b ~= mineB then
                if b % 2 == 0 and #covered < 30 then covered[#covered + 1] = a
                elseif b % 2 == 1 and #outside < 5 then outside[#outside + 1] = a end
            end
        end
        for _, a in ipairs(covered) do plant(ns, led, a) end
        for _, a in ipairs(outside) do plant(ns, led, a) end
        local set = { [mineB] = true }
        for _, a in ipairs(covered) do set[led:bucketOf(a)] = true end
        ok(led:announce(), "Q")
        local before = #wow.state.sent
        -- The answerer holds nothing in those buckets: an empty catalog with the mask.
        eq(led:onMessage("GFTKO", "L1~C~" .. led.qid .. "~1~1~k" .. ns.Share.maskOf(set), "WHISPER", NAME_B), "ok", "catalog in")
        wow.advance(30)
        ok(mineOut(before, A) > 0, "own author pushed")
        local pushed = 0
        for _, a in ipairs(covered) do if mineOut(before, a) > 0 then pushed = pushed + 1 end end
        eq(pushed, ns.Ledger.PUSH_MAX, "other covered authors pushed up to the cap")
        for _, a in ipairs(outside) do eq(mineOut(before, a), 0, "uncovered bucket not pushed: " .. a) end
        -- A second catalog for the same Q (part repeated) pushes nothing again.
        local mark = #wow.state.sent
        led:onMessage("GFTKO", "L1~C~" .. led.qid .. "~1~1~k" .. ns.Share.maskOf(set), "WHISPER", NAME_B)
        wow.advance(30)
        eq(mineOut(mark, A), 0, "once per catalog")
        -- A catalog for an old Q (not ours now) pushes nothing.
        ns.Ledger.list = saved
    end)

    test("GF-030-A R13-5 a catalog in parts: the push waits for the last part", function()
        local ns = login()
        local saved = ns.Ledger.list
        ns.Ledger.list = {}
        local led = testLedger(ns)
        plant(ns, led, A)
        ok(led:announce(), "Q")
        local set = { [led:bucketOf(A)] = true }
        local before = #wow.state.sent
        led:onMessage("GFTKO", "L1~C~" .. led.qid .. "~1~2~k" .. ns.Share.maskOf(set), "WHISPER", NAME_B)
        wow.advance(10)
        eq(mineOut(before, A), 0, "not after part 1 of 2")
        led:onMessage("GFTKO", "L1~C~" .. led.qid .. "~2~2~" .. B .. ".abc", "WHISPER", NAME_B)
        wow.advance(10)
        ok(mineOut(before, A) > 0, "after part 2 of 2")
        ns.Ledger.list = saved
    end)

    test("GF-030-A R13-5 answerer side: mask on part 1, an empty catalog still answers (later), old askers ignore the mask", function()
        local ns = login()
        local saved = ns.Ledger.list
        ns.Ledger.list = {}
        local led = testLedger(ns)
        plant(ns, led, A)
        -- The asker (B) holds nothing: every bucket differs, we list A in part 1.
        local zero = string.rep("000", ns.Ledger.BUCKETS)
        local before = #wow.state.sent
        eq(led:onMessage("GFTKO", "L1~Q~q1~0~zz~b" .. zero, "GUILD", NAME_B), "ok", "Q from B")
        wow.advance(20)
        local cat
        for i = before + 1, #wow.state.sent do
            local m = wow.state.sent[i]
            if m.msg:find("^L1~C~q1~") then cat = m.msg end
        end
        ok(cat and cat:find("~k[0-9a-z]+~") ~= nil, "mask in the catalog: " .. tostring(cat))
        ok(cat:find("~" .. A .. ".", 1, true) ~= nil, "A listed")
        -- Old asker: the mask field is not a.d, so it is skipped (the parse 0.16.50 uses).
        local fields = {}
        for f in (cat .. "~"):gmatch("([^~]*)~") do fields[#fields + 1] = f end
        local listed = 0
        for i = 6, #fields do if fields[i]:match("^([^%.]+)%.([0-9a-z]+)$") then listed = listed + 1 end end
        for i = 6, #fields do
            if fields[i]:sub(1, 1) == "k" then ok(not fields[i]:match("^([^%.]+)%.([0-9a-z]+)$"), "mask never parses as an author") end
        end
        eq(listed, 1, "an old asker sees exactly the authors")
        -- B holds something in A's bucket only, we hold nothing there besides... use an author only B has:
        -- our differing buckets then hold nothing of ours -> empty catalog with the mask, sent later.
        local led2 = testLedger(ns)
        ns.Ledger.list = { led2 }
        plant(ns, led2, A)
        local bucketsB = {}
        local mine = led2:totals().buckets
        -- B: same as us everywhere except one bucket where we hold nothing.
        local other
        for i = 1, 400 do
            local a = string.format("0000-2%07d", i)
            if led2:bucketOf(a) ~= led2:bucketOf(A) then other = a; break end
        end
        local ob = led2:bucketOf(other)
        for b = 0, ns.Ledger.BUCKETS - 1 do
            local s = mine:sub(b * 3 + 1, b * 3 + 3)
            bucketsB[#bucketsB + 1] = b == ob and "zzz" or s
        end
        local m2 = #wow.state.sent
        eq(led2:onMessage("GFTKO", "L1~Q~q2~2~zz~b" .. table.concat(bucketsB), "GUILD", NAME_B), "ok", "Q 2")
        wow.advance(7.9)
        eq(count("GFTKO", m2, function(m) return m.msg:find("^L1~C~q2~") ~= nil end), 0, "an empty answer waits longer")
        wow.advance(10)
        local empty
        for i = m2 + 1, #wow.state.sent do
            if wow.state.sent[i].msg:find("^L1~C~q2~") then empty = wow.state.sent[i].msg end
        end
        eq(empty, "L1~C~q2~1~1~k" .. ns.Share.maskOf({ [ob] = true }), "empty catalog: only the mask")
        -- Someone else claimed first: the empty answer is cancelled.
        eq(led2:onMessage("GFTKO", "L1~Q~q3~2~zz~b" .. table.concat(bucketsB), "GUILD", NAME_B), "ok", "Q 3")
        led2:onMessage("GFTKO", "L1~K~" .. B .. "~q3", "GUILD", "測試丙-測試伺服器")
        local m3 = #wow.state.sent
        wow.advance(20)
        eq(count("GFTKO", m3, function(m) return m.msg:find("^L1~C~q3~") ~= nil end), 0, "cancelled by another reply")
        ns.Ledger.list = saved
    end)

    test("GF-030-A R13-5 guild mode: the push goes on GUILD addressed to the answerer", function()
        local ns = login()
        local saved = ns.Ledger.list
        ns.Ledger.list = {}
        local led = testLedger(ns)
        plant(ns, led, A)
        led.guildMode = true
        ok(led:announce(), "Q on GUILD")
        local before = #wow.state.sent
        eq(led:onMessage("GFTKO", "L1~C~@" .. A .. "~" .. led.qid .. "~1~1~" .. B .. ".abc", "GUILD", NAME_B), "ok", "C on GUILD")
        wow.advance(10)
        local got
        for i = before + 1, #wow.state.sent do
            local m = wow.state.sent[i]
            if m.msg:find("L1~I~@" .. B .. "~" .. A .. "~", 1, true) == 1 then got = m end
        end
        ok(got and got.chatType == "GUILD", "I~@B~A on GUILD")
        ns.Ledger.list = saved
    end)

    ---------------------------------------------------------------------------
    -- R13-9: my own ledger records written by someone else
    ---------------------------------------------------------------------------

    test("GF-030-A R13-9 a newer W under my author from someone else: refused, mine goes out after theirs", function()
        local ns = login()
        local O = ns.Orders
        local id = O.place({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1 })
        ok(id, "placed")
        wow.advance(5)
        eq(#O.listOf(A, "W"), 1, "one order of mine")
        local v = O.encodeList({})
        local t = ns.Share.serverNow() + 30
        local msg = "L1~V~" .. A .. "~W~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
        local before = #wow.state.sent
        eq(O.ledger:onMessage("GFTKO", msg, "GUILD", NAME_B), "healed", "not stored")
        eq(#O.listOf(A, "W"), 1, "my order is still there")
        wow.advance(3)
        local heal
        for i = before + 1, #wow.state.sent do
            local m = wow.state.sent[i]
            local tt = m.prefix == "GFTKO" and m.chatType == "GUILD" and (m.msg:match("^L1~V~" .. pat(A) .. "~W~([0-9a-z]+)~")
                or m.msg:match("^L1~B~" .. pat(A) .. "~W~([0-9a-z]+)~"))
            if tt then heal = ns.Share.unb36(tt) end
        end
        ok(heal and heal > t, "mine re-sent on GUILD with a later t (" .. tostring(heal) .. " > " .. t .. ")")
        eq(O.ledger:get(A, "W").t, heal, "stored with that t")
        -- Someone who took the forgery takes mine (newer).
        eq(O.ledger.stats.healed, 1, "counted")
    end)

    test("GF-030-A R13-9 a newer copy from before this login (another computer) is still taken", function()
        local ns = login()
        local O = ns.Orders
        local led = O.ledger
        local now = ns.Share.serverNow()
        local old = O.encodeList({})
        eq(led:offer(A, "W", now - 3600, ns.Share.hash(old), old), "new", "my old copy (from the save)")
        local e = { id = "ga.x1", src = "g", ver = 1, cr = now - 2000, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, cf = B,
            pr = 5000, fe = 5000, st = "o", sa = now - 2000 }
        local v = O.encodeList({ e })
        local t = now - 1800 -- written on my other computer, before this login
        local msg = "L1~V~" .. A .. "~W~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
        -- GF-031-B: merged into mine (not taken whole); its order is kept, mine goes out with a later t.
        eq(led:onMessage("GFTKO", msg, "GUILD", NAME_B), "merged", "taken (merged)")
        wow.advance(1)
        eq(#O.listOf(A, "W"), 1, "the order from the other computer is here")
        ok(led:get(A, "W").t > t, "written again as mine")
        eq(led.stats.healed, 0, "no heal")
    end)

    test("GF-030-A R13-9 nothing of mine here and a record under my author from this session: not stored", function()
        local ns = login()
        local led = ns.Adventure.ledger
        ok(not led:get(A, "T"), "no T of mine")
        local v = ns.Adventure.encodeList({})
        local t = ns.Share.serverNow() + 10
        local msg = "L1~V~" .. A .. "~T~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
        eq(led:onMessage("GFTKA", msg, "GUILD", NAME_B), "healed", "refused")
        ok(not led:get(A, "T"), "still nothing")
        -- Relays of my own record (same t and h) are untouched.
        ns.Adventure.ledger:put("T", v)
        local r = led:get(A, "T")
        local same = "L1~V~" .. A .. "~T~" .. ns.Share.b36(r.t) .. "~" .. r.h .. "~" .. r.v
        eq(led:onMessage("GFTKA", same, "GUILD", NAME_B), "same", "a relay of mine is fine")
        -- Someone else's records are untouched.
        local vb = ns.Adventure.encodeList({})
        local mb = "L1~V~" .. B .. "~T~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(vb) .. "~" .. vb
        eq(led:onMessage("GFTKA", mb, "GUILD", NAME_B), "new", "B's own record")
    end)

    ---------------------------------------------------------------------------
    -- R13-25: a guild change in the same session
    ---------------------------------------------------------------------------

    test("GF-030-A R13-25 queued messages of the old guild never reach the new one; the catch-up runs again", function()
        local ns = login()
        wow.advance(130)
        ok(ns.ordersStarted and ns.shareStarted and ns.adventureStarted, "started in the first guild")
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 10)
        local id = ns.Orders.place({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1 })
        ok(id, "placed during a fight")
        ok(ns.Share.sendRecord(A, "B", true), "own B queued")
        wow.advance(5)
        ok(ns.Orders.ledger:queued() > 0, "W waiting")
        local before = #wow.state.sent
        wow.state.player.guild = "別的公會"
        wow.fire("PLAYER_GUILD_UPDATE")
        wow.advance(3)
        local oldLeft = 0
        for _, it in ipairs(ns.Orders.ledger.queue) do
            if it.msg:find("~" .. A .. "~W~", 1, true) or it.gk ~= ns.Sync.guildKey() then oldLeft = oldLeft + 1 end
        end
        eq(oldLeft, 0, "nothing of the old guild left in the ledger queue (the new guild's Q may wait)")
        wow.fireRaw("ENCOUNTER_END", 3001, "測試首領", 9, 10, 1)
        wow.fire("GUILD_ROSTER_UPDATE")
        wow.advance(60)
        eq(count("GFTKO", before, function(m) return m.msg:find("~" .. A .. "~W~", 1, true) ~= nil end), 0,
            "my W of the old guild never went to the new guild")
        ok(count("GFTKO", before, function(m) return m.msg:find("^L1~Q~") ~= nil end) > 0, "orders catch-up asked in the new guild")
        ok(count("GFTKA", before, function(m) return m.msg:find("^L1~Q~") ~= nil end) > 0, "adventure catch-up asked in the new guild")
        ok(count("GFTKS", before, function(m) return m.msg:find("~Q~", 1, true) ~= nil end) > 0, "GFTKS catch-up asked in the new guild")
    end)

    test("GF-030-A R13-25 a message queued as the guild changes is dropped at send time", function()
        local ns = login()
        wow.advance(60)
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 10)
        local led = ns.Orders.ledger
        ok(led:enqueue("L1~X~test", nil, true), "queued in the first guild")
        ok(ns.Share.enqueue("GFS1~X~test", "data"), "GFTKS queued in the first guild")
        wow.state.player.guild = "別的公會" -- no event yet
        wow.fireRaw("ENCOUNTER_END", 3001, "測試首領", 9, 10, 1)
        local before = #wow.state.sent
        wow.advance(5)
        eq(count("GFTKO", before, function(m) return m.msg == "L1~X~test" end), 0, "ledger item of the old guild dropped")
        eq(count("GFTKS", before, function(m) return m.msg == "GFS1~X~test" end), 0, "GFTKS item of the old guild dropped")
        -- Back in the same guild: queued items go as before.
        wow.state.player.guild = "綠皮與獠牙冒險事務所"
        ok(led:enqueue("L1~X~again", nil, true), "queued")
        wow.advance(5)
        eq(count("GFTKO", before, function(m) return m.msg == "L1~X~again" end), 1, "sent in the same guild")
    end)
end
