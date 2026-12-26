-- GF-051-A: the guild bank's gold log counted lines twice (0.16.63 in-game
-- test, 2026-12-21, problems 3 and 4).
--   1. A line read first without its name (not loaded yet) and later with it
--      was kept twice (GB.merge matched kind + amount + name). Now a nameless
--      line and a named one of the same kind and amount whose times overlap
--      are one line; the copies already kept go once (GB.cleanup), with a
--      backup; an older member's record with its copies adds nothing.
--   2. Buying a tab is two lines (withdrawForTab t, buyTab b) for one spend.
-- Offline only: made-up names and amounts shaped like the owner's log
-- (23 real lines, 16 nameless copies, one tab bought for 100 g). Nothing
-- checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local H, D, G = 3600, 86400, 10000

    -- The fake guild bank (as in gf017_tests.lua). G.lines: { kind, name, amount, y, m, d, h }.
    local BANK
    local NAMES = { "GetGuildBankMoney", "GetNumGuildBankMoneyTransactions", "GetGuildBankMoneyTransaction",
        "QueryGuildBankLog", "MAX_GUILDBANK_TABS" }
    local saved
    local function installBank(lines)
        if not saved then
            saved = {}
            for _, n in ipairs(NAMES) do saved[n] = _G[n] end
        end
        BANK = { money = 305000, lines = lines or {}, reads = 0, queries = 0 }
        GetGuildBankMoney = function() return BANK.money end
        GetNumGuildBankMoneyTransactions = function() BANK.reads = BANK.reads + 1; return #BANK.lines end
        GetGuildBankMoneyTransaction = function(i)
            local l = BANK.lines[i]
            if not l then return nil end
            return l[1], l[2], l[3], l[4], l[5], l[6], l[7]
        end
        QueryGuildBankLog = function() BANK.queries = BANK.queries + 1 end
        MAX_GUILDBANK_TABS = 8
    end
    local function removeBank()
        if saved then for _, n in ipairs(NAMES) do _G[n] = saved[n] end end
        saved = nil
    end
    local function done(fn) return function() local okRun, err = pcall(fn); removeBank(); if not okRun then error(err, 0) end end end

    local function T0() return math.floor(wow.state.now) end
    local function line(k, n, gold, t, p) return { k = k, n = n, a = math.floor(gold * G + 0.5), t = math.floor(t), p = p or H / 2 } end

    -- opts: log = lines put in the saved log as an older version left them
    -- (copies and all), arch = archived lines, before(ns, g) = more setup,
    -- wait = seconds after the login (the monthly check, and with it the
    -- cleanup, is at 20 s).
    local function login(opts)
        opts = opts or {}
        wow.reset({ now = opts.now })
        installBank(opts.bank)
        local ns = wow.loadAddon(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
        if ns.Supply then ns.Supply.rand = function(a) return a end end
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(1)
        local g = ns.GuildBank.guildData()
        if opts.arch then ns.GuildBank.archiveLines(g, opts.arch, T0()) end
        for _, e in ipairs(opts.log or {}) do g.log[#g.log + 1] = { k = e.k, n = e.n, a = e.a, t = e.t, p = e.p, o = e.o } end
        table.sort(g.log, function(x, y) return x.t > y.t end)
        if opts.before then opts.before(ns, g) end
        wow.advance(opts.wait or 260)
        wow.state.sent = {}
        return ns, g
    end
    local function open() wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10); wow.advance(1.5) end
    local function close() wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10) end
    local function logEvent() wow.fire("GUILDBANKLOG_UPDATE"); wow.advance(0.5) end
    local function count(log, pred)
        local n = 0
        for _, e in ipairs(log) do if pred(e) then n = n + 1 end end
        return n
    end
    local function nameless(log) return count(log, function(e) return e.n == "" and e.k ~= "s" end) end
    -- What 0.16.64 counted as spending: every t and b line.
    local OLD_SPEND = { w = true, r = true, t = true, b = true, n = true }
    local function oldSpend(log, days, now)
        local s = 0
        for _, e in ipairs(log) do if OLD_SPEND[e.k] and e.t >= now - days * D then s = s + e.a end end
        return s
    end

    -- Shaped like the owner's log of 2026-12-25 (made-up names): 23 real
    -- lines (deposits of six people, one 100 g tab bought = a t and a b, one
    -- small withdrawal 40 days ago) and 16 copies without a name, each up to
    -- 29 minutes from its line, with the coarse window of a first read.
    local PEOPLE = { "測試甲", "測試乙", "測試丙", "測試丁", "測試戊", "測試己" }
    local function ownerLike(now)
        local real, copies = {}, {}
        local gold = { 40, 10, 10, 5, 0.5, 20, 3, 1, 12, 2, 7, 0.25, 4, 6, 1.5, 9, 8, 0.75, 2.5, 30 }
        for i, a in ipairs(gold) do
            local t = now - (i * 31 + 7) * H
            local e = line("d", PEOPLE[(i - 1) % #PEOPLE + 1], a, t, 400 + i * 50)
            real[#real + 1] = e
            if i <= 14 then copies[#copies + 1] = line("d", "", a, t + (i % 2 == 0 and 1 or -1) * (i * 2 * 60), 1800) end
        end
        local tt = now - 7 * D - 5 * H
        real[#real + 1] = line("t", "測試甲", 100, tt, 300)
        real[#real + 1] = line("b", "測試甲", 100, tt, 300)
        copies[#copies + 1] = line("t", "", 100, tt + 25 * 60, 1800)
        copies[#copies + 1] = line("b", "", 100, tt + 29 * 60, 1800)
        real[#real + 1] = line("w", "測試乙", 0.2292, now - 40 * D, 1800)
        local all = {}
        for _, e in ipairs(real) do all[#all + 1] = e end
        for _, e in ipairs(copies) do all[#all + 1] = e end
        return all, real, copies
    end

    ---------------------------------------------------------------------------
    -- 1. The copies already kept
    ---------------------------------------------------------------------------

    test("GF-051-A 1 the owner's shape: 39 lines become 23, spending 400 g becomes 100 g; a second run changes nothing", done(function()
        local now0 = 1798300000
        local all, real = ownerLike(now0)
        eq(#all, 39, "39 lines kept by 0.16.64")
        local ns, g = login({ now = now0, log = all, wait = 0 })
        local GB = ns.GuildBank
        local now = T0()
        eq(#g.log, 39, "before the monthly check")
        eq(oldSpend(g.log, 30, now), 400 * G, "0.16.64's spending: 400 g")
        eq(GB.summary(g.log, 30, now).spend, 200 * G, "the tab alone counted once: 200 g with the copies")
        wow.advance(30)
        eq(#g.log, 23, "23 lines after the check at login")
        eq(nameless(g.log), 0, "no nameless line left")
        for _, e in ipairs(real) do
            eq(count(g.log, function(x) return x.k == e.k and x.n == e.n and x.a == e.a and math.abs(x.t - e.t) <= x.p + e.p end), 1,
                "kept once: " .. e.k .. " " .. e.n .. " " .. e.a)
        end
        local s30 = GB.summary(g.log, 30, now)
        eq(s30.spend, 100 * G, "spending 100 g")
        local inc = 0
        for _, e in ipairs(real) do if e.k == "d" and e.t >= now - 30 * D then inc = inc + e.a end end
        eq(s30.income, inc, "deposits: the real ones only")
        eq(g.dedup.v, GB.DEDUP_V, "marked done")
        eq(g.dedup.n, 16, "16 copies counted")
        local before = {}
        for i, e in ipairs(g.log) do before[i] = GB.encodeLine(e) end
        eq(GB.cleanup(g), 0, "done once: not again")
        eq(GB.cleanup(g, true), 0, "forced: nothing more to take")
        local after = {}
        for i, e in ipairs(g.log) do after[i] = GB.encodeLine(e) end
        eq(table.concat(after, "/"), table.concat(before, "/"), "the same lines, the same windows")
        ok(GB.diagText():find("舊紀錄清掉 16 筆", 1, true), "diag says how many went")
    end))

    test("GF-051-A 2 the backup: what went can be put back once, and is then left alone", done(function()
        local now0 = 1798300000
        local all = ownerLike(now0)
        local ns, g = login({ now = now0, log = all })
        local GB = ns.GuildBank
        eq(#g.log, 23, "cleaned")
        local n = select(2, g.dedup.lines:gsub("l:", ""))
        eq(n, 16, "16 recent lines in the backup")
        eq(GB.restoreDedup(g), 16, "16 back")
        eq(#g.log, 39, "as before")
        eq(nameless(g.log), 16, "the copies again")
        eq(GB.cleanup(g, true), 0, "after a restore: never cleaned again here")
        eq(g.dedup.off, true, "off")
    end))

    test("GF-051-A 3 real lines stay: two names, two lines of one read, one person twice; other kinds and 公會獎勵", done(function()
        local now0 = 1798300000
        local t = now0 - 3 * D
        local ns, g = login({ now = now0, log = {
            line("d", "測試甲", 10, t), line("d", "測試乙", 10, t + 60),   -- two names: two lines
            line("d", "", 10, t + 120, 1800),                              -- one copy of one of them
            line("d", "測試丙", 5, t - 2 * D), line("d", "測試丙", 5, t - 2 * D + 600), line("d", "", 5, t - 2 * D + 300, 1800),
            line("w", "", 10, t + 60, 1800),                                -- a withdrawal is not a deposit
            line("d", "", 11, t, 1800),                                     -- another amount
            line("s", "", 3, t, 1800), line("s", "", 3, t - 5 * D, 1800),   -- 公會獎勵 has no name
            line("d", "", 7, t - 10 * D, 1800), line("d", "測試丁", 7, t - 20 * D, 1800), -- too far apart
        } })
        local GB = ns.GuildBank
        eq(#g.log, 12 - 2, "two copies went")
        eq(count(g.log, function(e) return e.k == "d" and e.a == 10 * G end), 2, "甲 and 乙 both stay")
        eq(count(g.log, function(e) return e.n == "測試丙" end), 2, "丙 twice stays")
        eq(count(g.log, function(e) return e.k == "d" and e.a == 5 * G end), 2, "丙's copy went")
        eq(count(g.log, function(e) return e.k == "w" end), 1, "the nameless withdrawal stays")
        eq(count(g.log, function(e) return e.a == 11 * G end), 1, "another amount stays")
        eq(count(g.log, function(e) return e.k == "s" end), 2, "公會獎勵 lines stay")
        eq(count(g.log, function(e) return e.a == 7 * G end), 2, "windows that do not overlap: two lines")
        -- Two copies need two named lines; one copy can take only one of two.
        local list = GB.collapse({ line("d", "測試甲", 1, t), line("d", "", 1, t + 60, 1800), line("d", "", 1, t + 120, 1800) })
        eq(#list, 2, "one named line takes one copy")
    end))

    test("GF-051-A 4 the archive is cleaned too, across the trim; a month with only totals is left as it is", done(function()
        local now0 = 1798300000
        local old = now0 - 200 * D
        local older = now0 - 260 * D
        local ns, g = login({ now = now0,
            arch = { line("d", "測試甲", 20, old), line("d", "", 20, old + 600, 1800), line("d", "測試乙", 3, old - D),
                line("d", "", 8, older, 1800), line("d", "測試丙", 8, older + 300) },
            log = { line("d", "", 3, old - D + 900, 1800), line("d", "測試戊", 1, now0 - D) },
            before = function(ns, g)
                local GB = ns.GuildBank
                -- An older month already only totals, with a copy still in the recent log.
                local M = GB.monthOf(now0 - 400 * D)
                g.hist.mon[M] = GB.encodeTotals(GB.totalsOf({ line("d", "測試丁", 4, now0 - 400 * D), line("d", "", 4, now0 - 400 * D) }), 3)
                g.log[#g.log + 1] = line("d", "", 4, now0 - 400 * D + 60, 1800)
                g.log[#g.log + 1] = line("d", "測試丁", 4, now0 - 400 * D)
            end })
        local GB = ns.GuildBank
        local Mold, Molder = GB.monthOf(old), GB.monthOf(older)
        local function lines(M) return GB.parseLines(g.hist.arch[M]) end
        eq(count(lines(Mold), function(e) return e.n == "" end), 0, "no copy left in the archived month")
        eq(#lines(Mold), 2, "甲 20 and 乙 3 left")
        eq(g.hist.cnt[Mold], 2, "its count follows")
        eq(#lines(Molder), 1, "the other month too")
        eq(g.hist.cnt[Molder], 1, "its count")
        eq(count(g.log, function(e) return e.a == 3 * G end), 0, "the copy in the recent log of a line in the archive went")
        local Mfrozen = GB.monthOf(now0 - 400 * D)
        eq(count(g.log, function(e) return GB.monthOf(e.t) == Mfrozen end), 2, "a totals-only month: its lines left alone")
        local tot = GB.monthTotals(g, Mfrozen)
        eq(tot.guild.d.c, 2, "its totals as they were (the copy cannot be told apart)")
        eq(g.dedup.n, 3, "3 copies went")
        ok(g.dedup.lines:find("a:", 1, true) and g.dedup.lines:find("l:", 1, true), "both layers in the backup")
        eq(GB.restoreDedup(g), 3, "all three back")
        eq(#lines(Mold), 3, "the archived copy back in its month")
        eq(g.hist.cnt[Mold], 3, "count back")
    end))

    ---------------------------------------------------------------------------
    -- 2. New lines: the name comes late
    ---------------------------------------------------------------------------

    test("GF-051-A 5 merge: a nameless kept line gets the name; a nameless read matches the named line; two names never", done(function()
        local now0 = 1798300000
        local t = now0 - 2 * D
        local ns, g = login({ now = now0 })
        local GB = ns.GuildBank
        local log = { line("d", "", 10, t, 1800) }
        local added, matched = GB.merge(log, { line("d", "測試甲", 10, t + 600) }, now0)
        eq(added, 0, "nothing added"); eq(matched, 1, "matched")
        eq(#log, 1, "one line"); eq(log[1].n, "測試甲", "the name filled in")
        added = GB.merge(log, { line("d", "", 10, t + 900, 1800) }, now0)
        eq(added, 0, "a nameless read of it later adds nothing"); eq(log[1].n, "測試甲", "the name stays")
        added = GB.merge(log, { line("d", "測試乙", 10, t + 300) }, now0)
        eq(added, 1, "another name: another line")
        -- Same name first: the named line takes its own, the nameless one is left for another.
        local log2 = { line("d", "測試甲", 5, t), line("d", "", 5, t + 60, 1800) }
        added = GB.merge(log2, { line("d", "測試甲", 5, t + 30), line("d", "測試乙", 5, t + 30) }, now0)
        eq(added, 0, "甲 with 甲, 乙 fills the nameless one")
        eq(count(log2, function(e) return e.n == "測試乙" end), 1, "乙 named")
        eq(nameless(log2), 0, "no nameless left")
        -- One read with two equal lines, one of them nameless (a second person not loaded yet): two lines.
        local log3 = { line("d", "測試甲", 5, t) }
        added = GB.merge(log3, { line("d", "測試甲", 5, t + 10), line("d", "", 5, t + 10) }, now0)
        eq(added, 1, "two lines of one read are two lines")
        eq(#log3, 2, "kept both")
        -- One person twice the same amount in one read.
        local log4 = {}
        added = GB.merge(log4, { line("d", "測試甲", 5, t), line("d", "測試甲", 5, t) }, now0)
        eq(added, 2, "twice")
    end))

    test("GF-051-A 6 an older member's record with its copies adds nothing; ours does not make theirs worse", done(function()
        local now0 = 1798300000
        local all = ownerLike(now0)
        local ns, g = login({ now = now0, log = all })
        local GB = ns.GuildBank
        eq(#g.log, 23, "mine cleaned")
        -- Their merged log as 0.16.64 kept and shares it: newest 20 lines, copies and all.
        table.sort(all, function(x, y) return x.t > y.t end)
        local theirs = {}
        for i = 1, GB.MAX_WIRE do theirs[i] = all[i] end
        ok(nameless(theirs) > 0, "their record has copies")
        local added = GB.merge(g.log, theirs, T0(), g, true)
        eq(added, 0, "nothing added from it")
        eq(#g.log, 23, "still 23")
        -- Only the copy, without its named line in the record.
        local only = {}
        for _, e in ipairs(theirs) do if e.n == "" then only[#only + 1] = e end end
        eq(GB.merge(g.log, only, T0(), g, true), 0, "the copies alone match the named lines")
        -- What I share now has no copy; an old version merging it gets nothing new (0.16.64's rule:
        -- kind + amount + name, windows overlapping).
        local v = GB.encode({ money = 1, logRead = "1", log = g.log })
        local d = GB.decode(nil, v)
        eq(nameless(d.log), 0, "no nameless line goes out")
        local function oldMerge(log, incoming)
            local n = 0
            local used = {}
            for _, x in ipairs(incoming) do
                local hit
                for _, e in ipairs(log) do
                    if not used[e] and e.k == x.k and e.a == x.a and e.n == x.n and math.abs(e.t - x.t) <= e.p + x.p + GB.SLACK then hit = e; break end
                end
                if hit then used[hit] = true else log[#log + 1] = x; used[x] = true; n = n + 1 end
            end
            return n
        end
        local oldLog = {}
        for _, e in ipairs(all) do oldLog[#oldLog + 1] = { k = e.k, n = e.n, a = e.a, t = e.t, p = e.p } end
        eq(oldMerge(oldLog, d.log), 0, "an old version adds nothing from my record")
    end))

    test("GF-051-A 7 a read with a name not loaded yet is read once more, 3 s later; no new request, no more", done(function()
        local ns = login({ bank = { { "deposit", nil, 50000, 0, 0, 0, 2 }, { "deposit", "測試甲", 10000, 0, 0, 1, 0 } } })
        local GB = ns.GuildBank
        local g = GB.guildData()
        open(); logEvent()
        local reads, queries = BANK.reads, BANK.queries
        eq(#g.log, 2, "both lines")
        eq(nameless(g.log), 1, "one without its name")
        BANK.lines[1][2] = "測試乙" -- the name has come
        wow.advance(3.5)
        eq(BANK.reads, reads + 1, "read once more")
        eq(BANK.queries, queries, "no new log request")
        eq(#g.log, 2, "still two lines")
        eq(nameless(g.log), 0, "the name filled in")
        BANK.lines[2][2] = nil
        logEvent(); wow.advance(10)
        eq(BANK.reads, reads + 2, "a later event reads as before, but no second retry this visit")
        close()
        open(); logEvent(); wow.advance(10)
        ok(GB.stats.nameRetries <= 2, "at most one a visit: " .. GB.stats.nameRetries)
        close()
        -- 公會獎勵 has no name: no retry for it.
        local ns2 = login({ bank = { { "depositSummary", "", 1200, 0, 0, 0, 2 } } })
        open(); logEvent(); wow.advance(10)
        eq(ns2.GuildBank.stats.nameRetries, 0, "no retry for 公會獎勵")
        close()
    end))

    ---------------------------------------------------------------------------
    -- 3. A tab bought: two lines, one spend
    ---------------------------------------------------------------------------

    test("GF-051-A 8 a tab bought counts once in totals, months, the 支出 filter and the export; both lines listed", done(function()
        local now0 = 1798300000
        local t = now0 - 3 * D
        local ns, g = login({ now = now0 })
        local GB = ns.GuildBank
        local both = { line("t", "測試甲", 100, t), line("b", "測試甲", 100, t), line("w", "測試乙", 1, t) }
        eq(GB.summary(both, 7, now0).spend, 101 * G, "both lines: 100 g once + 1 g")
        eq(GB.summary({ both[1], both[3] }, 7, now0).spend, 101 * G, "only the withdrawal line left: once")
        eq(GB.summary({ both[2] }, 7, now0).spend, 100 * G, "only the purchase line left: once")
        local two = { line("t", "測試甲", 100, t), line("b", "測試甲", 100, t), line("t", "測試乙", 100, t - 5 * D), line("b", "測試乙", 100, t - 5 * D) }
        eq(GB.summary(two, 30, now0).spend, 200 * G, "two tabs: 200 g")
        local late = { line("t", "測試甲", 100, t), line("b", "", 100, t + 600, 1800) }
        eq(GB.summary(late, 7, now0).spend, 100 * G, "a nameless purchase line pairs too")
        local other = { line("t", "測試甲", 100, t), line("b", "測試乙", 100, t) }
        eq(GB.summary(other, 7, now0).spend, 200 * G, "two names: two purchases")
        local amount = { line("t", "測試甲", 100, t), line("b", "測試甲", 250, t) }
        eq(GB.summary(amount, 7, now0).spend, 350 * G, "different amounts: two")
        -- Totals of a month, live and as only totals: the same.
        local tot = GB.totalsOf(two)
        eq(select(2, GB.flows(tot.guild, GB.pairOf(tot))), 200 * G, "totals with the pairs")
        eq(select(2, GB.flows(tot.names["測試甲"], GB.pairOf(tot, "測試甲"))), 100 * G, "a person's")
        local back = GB.decodeTotals(GB.encodeTotals(tot, 3))
        eq(select(2, GB.flows(back.guild)), 200 * G, "a month with only totals: corrected when shown")
        eq(select(2, GB.flows(back.names["測試甲"])), 100 * G, "a person's too")
        -- On the page: the 支出 filter lists both lines, the month and the export count once.
        for _, e in ipairs(both) do g.log[#g.log + 1] = e end
        GB.version = GB.version + 1
        local M = GB.monthOf(t)
        local mt = GB.monthTotals(g, M)
        eq(mt.spend, 101 * G, "the month: once")
        local outRows = GB.rows("out", "", M)
        eq(#outRows, 3, "支出 lists both tab lines and the withdrawal")
        GB.freeze(g, M)
        local ft = GB.monthTotals(g, M)
        eq(ft.frozen, true, "now only totals")
        eq(ft.spend, 101 * G, "the same once frozen")
        local E = ns.Export
        local res
        local job = E.startBank({ format = "json", range = "monthly" }, function(parts, info) res = { parts = parts, info = info } end)
        while job.step() do end
        ok(res and res.parts[1]:find('"spend":' .. (101 * G), 1, true), "monthly export: spend once")
        local tsv
        job = E.startBank({ format = "tsv", range = "monthly" }, function(parts) tsv = parts end)
        while job.step() do end
        ok(tsv and tsv[1]:find("\t" .. (101 * G) .. "\t", 1, true), "TSV too")
    end))

    test("GF-051-A 9 the export of every line lists both tab lines (the kinds tell them apart)", done(function()
        local now0 = 1798300000
        local t = now0 - 3 * D
        local ns, g = login({ now = now0, log = { line("t", "測試甲", 100, t), line("b", "測試甲", 100, t) } })
        local E = ns.Export
        local res
        local job = E.startBank({ format = "json", range = "all" }, function(parts) res = parts end)
        while job.step() do end
        ok(res[1]:find('"kind":"withdrawForTab"', 1, true) and res[1]:find('"kind":"buyTab"', 1, true), "both kinds")
    end))

    ---------------------------------------------------------------------------
    -- 4. 感謝名單 not worse
    ---------------------------------------------------------------------------

    test("GF-051-A 10 感謝名單: a name filled in or a copy gone never counts a deposit twice", done(function()
        local now0 = 1798300000
        local t = now0 - 4 * D
        -- 測試甲: 6 g read without a name, its named copy, and 3 g. Twice would be 15 (a 10 g threshold).
        local ns, g = login({ now = now0, log = { line("d", "", 6, t, 1800), line("d", "測試甲", 6, t + 900), line("d", "測試甲", 3, t - D) } })
        local TH = ns.GuildThanks
        local function got(name) local e = TH.data().got[TH.keyOf(name)]; return e and e.k end
        eq(#g.log, 2, "the copy went")
        TH.resetCache(); TH.run(); wow.advance(5)
        eq(got("測試甲"), nil, "6 + 3 = 9: below 10")
        -- 測試乙: a line kept without a name, later read with it: counted once.
        local GB = ns.GuildBank
        GB.merge(g.log, { line("d", "", 7, t, 1800) }, T0(), g)
        GB.merge(g.log, { line("d", "測試乙", 4, t - 2 * D) }, T0(), g)
        TH.dirty(); wow.advance(10)
        eq(got("測試乙"), nil, "4 g: nothing yet")
        GB.merge(g.log, { line("d", "測試乙", 7, t + 600) }, T0(), g)
        TH.resetCache(); TH.run(); wow.advance(5)
        eq(got("測試乙"), 10, "4 + 7 = 11: the 10 g threshold, the 7 once")
        GB.merge(g.log, { line("d", "", 7, t + 1200, 1800), line("d", "測試乙", 7, t + 300) }, T0(), g, true)
        TH.resetCache(); TH.run(); wow.advance(5)
        eq(count(g.log, function(e) return e.n == "測試乙" end), 2, "a member's record of it again: still two lines")
        eq(got("測試乙"), 10, "still 10")
    end))
end
