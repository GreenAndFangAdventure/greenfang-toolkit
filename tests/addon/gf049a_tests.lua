-- GF-049-A: 感謝名單 (owner 2026-12-21, D-035). Deposits of one character add
-- up over the recent log, the archive and the monthly totals; a threshold
-- reached is shared (GT1 .. GT8), listed and told once. 不要列出我 (GTN), the
-- guild master's 隱藏 (GTH).
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local say = T.realPrint or print

    local A, B, C, D, X = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-000000FF"
    local HOUR, DAY, G = 3600, 86400, 10000

    local savedLeader
    local function done(fn)
        return function()
            savedLeader = IsGuildLeader
            local okRun, err = pcall(fn)
            IsGuildLeader = savedLeader
            if not okRun then error(err, 0) end
        end
    end
    local function T0() return math.floor(wow.state.now) end
    local function member(i, online)
        return { name = "會員" .. i .. "-測試伺服器", rank = "會員", level = 20, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = online ~= false, guid = string.format("Player-0000-%08X", 0x1000 + i) }
    end

    -- opts: log = lines for the recent log, arch = lines for the archive (as
    -- the trim would put them), saved, leader = I am the guild master,
    -- wait = seconds after the login (260: settled, no slot has come yet).
    local function login(opts)
        opts = opts or {}
        local r = opts.roster or wow.defaultRoster()
        if opts.leader then r[1].rank, r[2].rank = "會長", "會員" end
        wow.reset({ roster = r, now = opts.now, inGuild = opts.inGuild })
        local leader = opts.leader == true
        IsGuildLeader = function() return leader end
        local ns = wow.loadAddon(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        if opts.before then opts.before(ns) end
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(1)
        local g = ns.GuildBank.guildData()
        if opts.arch then ns.GuildBank.archiveLines(g, opts.arch, T0()) end
        if opts.log then ns.GuildBank.merge(g.log, opts.log, T0(), g) end
        wow.advance(opts.wait or 260)
        wow.state.sent = {}
        ns.Bank.invalidate()
        return ns
    end
    local function line(k, n, gold, t, p) return { k = k, n = n, a = math.floor(gold * G + 0.5), t = math.floor(t), p = p or HOUR / 2 } end
    local function offer(ns, a, g, v, t) return ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a) end
    -- A member's thresholds: { { name, gold, hour, m }, ... } put in their parts.
    local function claim(ns, a, list, since, t)
        local TH, parts = ns.GuildThanks, {}
        for _, e in ipairs(list) do
            local p = TH.partOf(TH.keyOf(e[1]))
            parts[p] = parts[p] or {}
            table.insert(parts[p], { n = e[1], k = e[2], h = e[3], m = e[4] })
        end
        for p, l in pairs(parts) do
            eq(offer(ns, a, "GT" .. p, (TH.encode(since or math.floor(T0() / HOUR) - 9000, l)), t), "new", "the record is taken")
        end
    end
    local function rows(ns)
        local out = {}
        for _, e in ipairs(ns.GuildThanks.view().rows) do out[#out + 1] = ns.shortName(e.n) .. "=" .. e.k .. (e.hidden and "x" or "") end
        return table.concat(out, " ")
    end
    local function got(ns, name)
        local e = ns.GuildThanks.data().got[ns.GuildThanks.keyOf(name)]
        return e and e.k, e
    end
    -- A new line of the bank's log, as a read or a member's record brings it.
    local function deposit(ns, l)
        local g = ns.GuildBank.guildData()
        ns.GuildBank.merge(g.log, { l }, T0(), g)
        ns.GuildThanks.dirty()
        wow.advance(10)
    end
    local function notes(ns)
        local out = {}
        for _, e in ipairs(ns.Notify.list()) do if e.module == "bank_thanks" then out[#out + 1] = e.text end end
        return out
    end
    -- What my own records say.
    local function mine(ns)
        local out = {}
        for p = 1, 8 do
            local rec = ns.Share.get(ns.Share.selfAuthor(), "GT" .. p)
            for _, e in pairs(rec and ns.GuildThanks.decode(rec.v).e or {}) do out[#out + 1] = e.n .. "=" .. e.k end
        end
        table.sort(out)
        return table.concat(out, " ")
    end
    local function press(b) eq(wow.click(b), "onclick", "the button can be pressed") end
    local function again(ns) ns.GuildThanks.resetCache(); ns.GuildThanks.run(); wow.advance(5) end

    ---------------------------------------------------------------------------
    -- 1. Adding up
    ---------------------------------------------------------------------------

    test("GF-049-A 1 deposits only, by name, over the recent log and the archive; the day the threshold was crossed", done(function()
        wow.reset()
        local t = T0()
        local ns = login({
            arch = { line("d", "測試乙", 20, t - 200 * DAY), line("d", "測試乙", 25, t - 160 * DAY), line("w", "測試乙", 40, t - 150 * DAY) },
            log = { line("d", "測試乙", 10, t - 20 * DAY), line("d", "測試乙", 3, t - 5 * DAY), line("d", "測試丙", 9.99, t - 3 * DAY),
                line("r", "測試丙", 50, t - 2 * DAY), line("s", "", 900, t - DAY), line("d", "", 900, t - DAY), line("w", "測試丁", 500, t - DAY) },
        })
        local k, e = got(ns, "測試乙")
        eq(k, 50, "20 + 25 + 10 + 3 = 58, the withdrawal is not taken off")
        eq(e.h, math.floor((t - 20 * DAY) / HOUR), "the hour of the deposit that made it 50")
        eq((got(ns, "測試丙")), nil, "9.99 is not 10")
        eq((got(ns, "測試丁")), nil, "taking out is not giving")
        eq(ns.GuildThanks.data().got[""], nil, "lines without a name are nobody's")
        eq(rows(ns), "測試乙=50", "one row")
        eq(ns.GuildThanks.view().since, math.floor((t - 200 * DAY) / HOUR), "counted from the oldest record")
    end))

    test("GF-049-A 2 the thresholds are the owner's", done(function()
        local TH = login().GuildThanks
        eq(table.concat(TH.TIERS, " "), "10 30 50 100 150 200 300 500 1000", "D-035")
        eq(TH.tierOf(9.9999), nil, "below"); eq(TH.tierOf(10), 10, "exactly")
        eq(TH.tierOf(149), 100, "between"); eq(TH.tierOf(99999), 1000, "above")
    end))

    test("GF-049-A 3 clearing the detail (freeze) neither loses nor doubles: archive, totals and recent lines of one month", done(function()
        wow.reset()
        local t = T0()
        local ns = login({ log = { line("d", "測試乙", 40, t - 3 * DAY) },
            arch = { line("d", "測試乙", 30, t - 200 * DAY), line("d", "測試乙", 25, t - 3 * DAY - 60), line("d", "測試丙", 12, t - 200 * DAY) } })
        local GB, TH = ns.GuildBank, ns.GuildThanks
        local g = GB.guildData()
        eq((got(ns, "測試乙")), 50, "95 in all")
        GB.freeze(g, GB.monthOf(t - 200 * DAY))
        GB.freeze(g, GB.monthOf(t - 3 * DAY)) -- its recent line is in the totals too
        g.thanks = nil
        again(ns)
        eq((got(ns, "測試乙")), 50, "still 95: not 135, not 55")
        local _, e = got(ns, "測試丙")
        eq(e.k, 10, "from the totals alone"); eq(e.m, 1, "only the month is known")
        eq(TH.dateText(e), GB.monthText(GB.monthOf(t - 200 * DAY)) .. "左右", "said so")
        deposit(ns, line("d", "測試乙", 6, t - 60))
        -- (a line of a month that has only totals is dropped by the bank itself)
        if GB.monthOf(t - 60) ~= GB.monthOf(t - 3 * DAY) then eq((got(ns, "測試乙")), 100, "101 with a new one") end
        local before = got(ns, "測試乙")
        g.hist, g.log = nil, {}
        again(ns)
        eq((got(ns, "測試乙")), before, "what was reached stays, whatever happens to the detail")
    end))

    test("GF-049-A 4 a full archive purged: monthly totals and the detail left join up exactly", done(function()
        wow.reset()
        local t = T0()
        local arch = {}
        for i = 1, 300 do arch[i] = line("d", i % 2 == 0 and "測試乙" or "測試丙", 1, t - 300 * DAY + i * DAY / 2) end
        local ns = login({ arch = arch })
        local GB = ns.GuildBank
        local k, before = got(ns, "測試乙")
        eq(k, 150, "150 each"); eq((got(ns, "測試丙")), 150, "150 each")
        GB.ARCHIVE_MAX = 100
        GB.purge()
        local h = GB.guildData().hist
        ok(next(h.mon) ~= nil and next(h.arch) ~= nil, "some months are totals now, some detail")
        GB.guildData().thanks = nil
        again(ns)
        local k2, e = got(ns, "測試乙")
        eq(k2, 150, "the same sum"); eq(e.h, before.h, "the same day (the crossing is in the detail that is left)")
    end))

    test("GF-049-A 5 only what was appended to a month is read again; a broken item is skipped", done(function()
        wow.reset()
        local t = T0() - 200 * DAY
        local arch = {}
        for i = 1, 500 do arch[i] = line("d", "測試乙", 0.01, t + i) end
        local ns = login({ arch = arch })
        local GB, TH = ns.GuildBank, ns.GuildThanks
        local g, n = GB.guildData(), TH.stats.lines
        ok(n >= 500, "all read once: " .. n)
        TH.run(); wow.advance(2)
        eq(TH.stats.lines, n, "nothing new: nothing read")
        GB.archiveLines(g, { line("d", "測試乙", 1, t + 900), line("w", "測試乙", 2, t + 901) }, T0())
        TH.run(); wow.advance(2)
        eq(TH.stats.lines, n + 2, "the two new lines")
        GB.archiveLines(g, { line("d", "測試乙", 4, t + 902) }, T0())
        TH.run(); wow.advance(2)
        eq((got(ns, "測試乙")), 10, "5 + 1 + 4: the first sums were kept")
        local M = GB.monthOf(t)
        g.thanks = nil
        g.hist.arch[M] = "zz//d,1,2/" .. g.hist.arch[M] .. "/d,x"
        again(ns)
        eq((got(ns, "測試乙")), 10, "the good ones still count")
    end))

    test("GF-049-A 6 a full archive (40,000 lines, 1,000 names): a few lines a frame, nothing at once at login or page open", done(function()
        local roster = wow.defaultRoster()
        for i = 1, 1000 do roster[#roster + 1] = member(i, i % 10 == 0) end
        wow.reset()
        local t, arch = T0(), {}
        for i = 1, 40000 do
            arch[i] = line(i % 4 == 0 and "w" or "d", "會員" .. (i % 1000 + 1), 0.5 + (i % 7) / 5, t - 400 * DAY + i * 800)
        end
        local ns = login({ roster = roster, arch = arch, wait = 45 })
        local GB, TH, UI = ns.GuildBank, ns.GuildThanks, ns.GuildBankUI -- GF-063-A: the page 公會銀行
        eq((GB.archiveCount(GB.guildData())), 40000, "a full archive")
        while TH.running() do wow.advance(0.02) end
        TH.resetCache()
        GB.guildData().thanks = nil
        local lines0, frames0 = TH.stats.lines, TH.stats.frames
        local after, worst, total, n = C_Timer.After, 0, 0, 0
        C_Timer.After = function(d, fn)
            return after(d, function()
                local a, c0 = TH.stats.frames, os.clock()
                fn()
                local dt = os.clock() - c0
                if TH.stats.frames > a then worst, total, n = math.max(worst, dt), total + dt, n + 1 end
            end)
        end
        local c0 = os.clock()
        TH.run()
        local begin = os.clock() - c0
        eq(TH.stats.lines, lines0, "run() itself reads nothing")
        for _ = 1, 5000 do
            if not TH.running() then break end
            wow.advance(0.02)
        end
        C_Timer.After = after
        eq(TH.running(), false, "finished")
        local frames, lines = TH.stats.frames - frames0, TH.stats.lines - lines0
        ok(lines >= 40000 and lines <= TH.LINES * frames, "at most LINES a frame")
        local reached = 0
        for _ in pairs(TH.data().got) do reached = reached + 1 end
        ok(reached >= 700, "depositors: " .. reached)
        say(string.format("GF-049-A 6: %d 行分 %d 格，每格最久 %.1f ms、平均 %.2f ms，開始 %.2f ms",
            lines, frames, worst * 1000, total / math.max(1, n) * 1000, begin * 1000))
        ok(begin < 0.05, "starting is instant: " .. begin)
        ok(worst < 0.25, "no long frame: " .. worst)
        -- Opening the page only draws.
        local lines1 = TH.stats.lines
        ns.Framework.open("guildbank")
        c0 = os.clock()
        UI.setView("guildthanks")
        local open = os.clock() - c0
        eq(TH.stats.lines, lines1, "opening reads no line")
        ok(not UI.viewError, tostring(UI.viewError))
        eq(#TH.view().rows, reached, "listed")
        say(string.format("GF-049-A 6: 打開感謝名單（%d 位）%.1f ms", reached, open * 1000))
        ok(open < 0.5, "opens at once: " .. open)
        -- The most one member sends for all of them.
        local bytes, names, parts = 0, 0, 0
        for p = 1, 8 do
            local v = TH.plan(p)
            if v then
                bytes, parts, names = bytes + #v, parts + 1, names + TH.decode(v).n
                ok(#v <= TH.MAX_VALUE, "a part fits")
            end
        end
        say(string.format("GF-049-A 6: 一個人最多一次分享 %d 份、%d 位、%d bytes", parts, names, bytes))
        eq(parts, 8, "eight parts"); ok(names >= 300, "names in them: " .. names)
    end))

    test("GF-049-A 7 nothing in combat; it is done after", done(function()
        local ns = login()
        wow.state.combat = true
        deposit(ns, line("d", "測試乙", 12, T0() - 60))
        eq((got(ns, "測試乙")), nil, "not in combat"); eq(#notes(ns), 0, "no notice")
        wow.state.combat = false
        wow.fire("PLAYER_REGEN_ENABLED")
        wow.advance(15)
        eq((got(ns, "測試乙")), 10, "after combat"); eq(#notes(ns), 1, "and the notice")
    end))

    ---------------------------------------------------------------------------
    -- 2. The records
    ---------------------------------------------------------------------------

    test("GF-049-A 8 the value: there and back; anything malformed or too long is refused; never uploaded", done(function()
        local ns = login()
        local TH, S = ns.GuildThanks, ns.Share
        local h = math.floor(T0() / HOUR)
        local v = TH.encode(h - 500, { { n = "測試丙 甲", k = 30, h = h - 700, m = 1 }, { n = "測試乙", k = 100, h = h - 3 } })
        local d = TH.decode(v)
        eq(d.since, h - 500, "since"); eq(d.n, 2, "two")
        eq(d.e[TH.keyOf("測試乙")].k, 100, "gold"); eq(d.e[TH.keyOf("測試丙 甲")].m, 1, "month only")
        ok(v:find("^1;[0-9a-z]+;2s,[0-9a-z]+,d,測試乙/"), "the latest first: " .. v)
        local b = S.b36
        local pre, item = "1;" .. b(h) .. ";", b(10) .. "," .. b(h) .. ",d,"
        ok(TH.decode(pre) ~= nil, "empty is fine")
        eq(TH.decode(pre .. b(2000) .. "," .. b(h) .. ",d,甲").e["甲"].k, 1000, "a later version's threshold: the one below")
        for _, bad in ipairs({ "", "2;" .. b(h) .. ";", "1;;", "1;" .. b(h + 5) .. ";", "1;1;", pre .. "a,b", pre .. "/", pre .. b(5) .. "," .. b(h) .. ",d,甲",
            pre .. b(10) .. "," .. b(h + 5) .. ",d,甲", pre .. b(10) .. "," .. b(h) .. ",x,甲", pre .. item,
            pre .. item .. "|cffff0000甲", pre .. item .. "甲/" .. item .. "甲", pre .. item .. ("甲"):rep(20), pre .. ("a"):rep(TH.MAX_VALUE) }) do
            eq(TH.decode(bad), nil, "refused: " .. bad:sub(1, 60))
        end
        local many = {}
        for i = 1, 61 do many[i] = item .. "n" .. i end
        eq(TH.decode(pre .. table.concat(many, "/")), nil, "more than 60")
        local big = {}
        for i = 1, 300 do big[i] = { n = "會友很長的名字 姓氏" .. i, k = 10, h = h - i } end
        local bv, n = TH.encode(h - 500, big)
        ok(#bv <= TH.MAX_VALUE and n < 60 and TH.decode(bv).n == n, n .. " fit in " .. #bv)
        eq(TH.decodeHidden("1;甲/甲"), nil, "twice the same"); eq(#TH.decodeHidden("1;甲/乙").names, 2, "two hidden")
        eq(offer(ns, B, "GTN", "1;2"), "invalid", "only 0 or 1")
        for _, g in ipairs({ "GT1", "GT8", "GTN", "GTH" }) do eq(S.isLocalGroup(g), true, g .. " stays in the guild") end
        eq(S.codecFor("GT9"), nil, "eight parts"); eq(S.codecFor("GT"), nil, "no bare GT")
    end))

    test("GF-049-A 9 a record counts while its author is in the roster, a name while it is in the roster", done(function()
        local ns = login()
        local h = math.floor(T0() / HOUR)
        claim(ns, X, { { "測試丙", 1000, h - 5 } })
        eq(rows(ns), "", "a stranger's does not count")
        claim(ns, B, { { "測試丙", 30, h - 5 }, { "不在名冊", 500, h - 4 } })
        eq(rows(ns), "測試丙=30", "a made-up name is not listed")
        eq(ns.GuildThanks.view().rows[1].by, "測試乙", "whose toolkit says so")
        wow.state.roster[2].guid, wow.state.roster[2].name = "Player-0000-000000EE", "別人-測試伺服器"
        wow.fire("GUILD_ROSTER_UPDATE"); wow.advance(5)
        eq(rows(ns), "", "B left: what only B said goes")
    end))

    -- Computers with different histories, one after another, each with the
    -- records the ones before left in the guild.
    test("GF-049-A 10 three computers with different histories end with the same list; the highest wins; each thing is said once", done(function()
        wow.reset()
        local start = T0()
        local t = start
        local all = { line("d", "測試乙", 60, t - 300 * DAY), line("d", "測試乙", 45, t - 100 * DAY), line("d", "測試丙", 31, t - 90 * DAY),
            line("d", "測試乙", 10, t - 9 * DAY), line("d", "測試丁", 11, t - 2 * DAY) }
        -- Everything; the last half year; only what the shared 20 lines brought.
        local hist = { { all[4], all[5] }, { all[2], all[3], all[4], all[5] }, all }
        local who = { D, C, A }
        local recs, sent, final = {}, 0, {}
        for round = 1, 3 do
            for pc = 1, 3 do
                local a = who[pc]
                local ns = login({ log = hist[pc], now = start + (round * 3 + pc) * 7200, before = function(n)
                    local real = n.Share.selfAuthor
                    n.Share.selfAuthor = function() return real() and a end
                end })
                for _, r in ipairs(recs) do offer(ns, r.a, r.g, r.v, r.t) end
                wow.advance(1700) -- every slot has passed
                for p = 1, 8 do
                    local rec, old = ns.Share.get(a, "GT" .. p), nil
                    for _, r in ipairs(recs) do if r.a == a and r.g == "GT" .. p then old = r end end
                    if rec and (not old or old.v ~= rec.v) then
                        sent = sent + 1
                        if old then old.v, old.t = rec.v, rec.t else recs[#recs + 1] = { a = a, g = "GT" .. p, v = rec.v, t = rec.t } end
                    end
                end
                local list = {}
                for _, e in ipairs(ns.GuildThanks.view().rows) do list[#list + 1] = e.key .. "|" .. e.k .. "|" .. e.h .. "|" .. e.by end
                final[pc] = table.concat(list, " ")
                if round > 1 then eq(ns.GuildThanks.stats.published, 0, "round " .. round .. ": computer " .. pc .. " has nothing to add") end
            end
        end
        eq(final[1], final[2], "1 and 2"); eq(final[2], final[3], "2 and 3")
        ok(final[1]:find("測試乙|100|", 1, true) and final[1]:find("測試丙|30|", 1, true) and final[1]:find("測試丁|10|", 1, true), final[1])
        ok(sent <= 5, "records sent by the whole guild: " .. sent)
    end))

    test("GF-049-A 11 only what nobody has said goes out; the highest of both is shown", done(function()
        wow.reset()
        local t = T0()
        local h = math.floor(t / HOUR)
        local ns = login({ log = { line("d", "測試丙", 120, t - 5 * DAY), line("d", "測試丁", 12, t - 5 * DAY) } })
        claim(ns, B, { { "測試丙", 30, h - 60 }, { "測試丁", 10, h - 121 } })
        wow.advance(1700)
        eq(mine(ns), "測試丙=100", "測試丁 is said already")
        eq(rows(ns), "測試丙=100 測試丁=10", "the highest of both")
        claim(ns, C, { { "測試丙", 150, h - 1 } })
        eq(rows(ns), "測試丙=150 測試丁=10", "then theirs, when it is higher")
        local TH = ns.GuildThanks
        eq(select(2, TH.plan(TH.partOf(TH.keyOf("測試丙")))), false, "nothing sent just to tidy up")
    end))

    test("GF-049-A 12 who read the bank says it at once; the others wait in slots of their own and stay silent when it is there", done(function()
        local ns = login()
        local TH = ns.GuildThanks
        ok(TH.waitFor(1) >= TH.WAIT, "not at the bank: wait")
        deposit(ns, line("d", "測試丙", 12, T0() - 60))
        wow.advance(TH.WAIT - 60)
        eq(mine(ns), "", "not yet")
        claim(ns, B, { { "測試丙", 10, math.floor(T0() / HOUR) } })
        wow.advance(1700)
        eq(mine(ns), "", "B said it"); eq(TH.stats.published, 0, "nothing sent")
        ns.GuildBank.guildData().logAt = T0()
        eq(TH.waitFor(1), TH.READER_WAIT, "I just read the bank")
        deposit(ns, line("d", "測試丁", 12, T0() - 60))
        wow.advance(20)
        eq(mine(ns), "測試丁=10", "said at once")
        local r = wow.defaultRoster()
        for i = 1, 60 do r[#r + 1] = member(i) end
        local ns2 = login({ roster = r })
        local seen, n, real = {}, 0, ns2.Share.selfAuthor
        for i = 1, 60 do
            ns2.Share.selfAuthor = function() return string.format("0000-%08X", 0x1000 + i) end
            local w = ns2.GuildThanks.waitFor(3)
            ok(w >= 300 and w < 300 + 60 * 20, "within 25 minutes: " .. w)
            if not seen[w] then seen[w] = true; n = n + 1 end
        end
        ns2.Share.selfAuthor = real
        ok(n >= 56, "slots of their own: " .. n)
    end))

    test("GF-049-A 13 two said the same: at the next writing one keeps it, never both dropping it; a shorter history takes nothing back", done(function()
        local ns = login()
        local TH, real = ns.GuildThanks, ns.Share.selfAuthor
        local h = math.floor(T0() / HOUR)
        -- A second name in the same part, so there is a reason to write.
        local p, other = TH.partOf(TH.keyOf("測試丙")), nil
        for i = 1, 200 do if TH.partOf("會員" .. i) == p then other = "會員" .. i; break end end
        wow.state.roster[#wow.state.roster + 1] = member(tonumber(other:match("%d+$")))
        wow.fire("GUILD_ROSTER_UPDATE"); wow.advance(5)
        local function plan(me, list, others)
            ns.Share.selfAuthor = function() return me end
            ns.Share.store().rec = {}
            TH.data().got, TH.data().from = {}, h - 900
            for a, e in pairs(others) do claim(ns, a, e) end
            for _, e in ipairs(list) do TH.data().got[TH.keyOf(e[1])] = { n = e[1], k = e[2], h = e[3] } end
            TH.version = TH.version + 1
            return TH.plan(p)
        end
        local both = { [B] = { { "測試丙", 30, h - 5 } }, [C] = { { "測試丙", 30, h - 5 } } }
        eq(select(2, plan(B, { { "測試丙", 30, h - 5 } }, both)), false, "nothing new: nothing sent")
        local vb = plan(B, { { "測試丙", 30, h - 5 }, { other, 10, h } }, both)
        local vc = plan(C, { { "測試丙", 30, h - 5 }, { other, 10, h } }, both)
        eq(TH.decode(vb).n, 2, "B keeps it"); eq(TH.decode(vc).n, 1, "C leaves it to B")
        local v, need = plan(B, { { "測試丙", 10, h - 9 } }, { [B] = { { "測試丙", 200, h - 5 } } })
        eq(need, false, "my record from another computer is higher: kept"); eq(v, nil, "nothing sent")
        v = plan(B, { { "測試丙", 10, h - 9 }, { other, 10, h } }, { [B] = { { "測試丙", 200, h - 5 } } })
        eq(TH.decode(v).e[TH.keyOf("測試丙")].k, 200, "and still in the next one")
        ns.Share.selfAuthor = real
    end))

    test("GF-049-A 14 0.16.63 and older: the records are ignored without an error, the save opens", done(function()
        wow.reset()
        local ns = login({ log = { line("d", "測試乙", 40, T0() - DAY) }, wait = 2200 })
        eq(mine(ns), "測試乙=30", "sent")
        local part, value
        for p = 1, 8 do
            local rec = ns.Share.get(A, "GT" .. p)
            if rec then part, value = "GT" .. p, rec.v end
        end
        local at = wow.state.now
        local db = wow.logout().GreenFangToolkitDB
        local files, keep = wow.TOC_FILES, {}
        for i, f in ipairs(files) do keep[i] = f end
        for i = #files, 1, -1 do if files[i]:find("^GuildThanks") then table.remove(files, i) end end
        local okRun, err = pcall(function()
            local old = login({ saved = { GreenFangToolkitDB = db }, now = at })
            eq(old.GuildThanks, nil, "without the new files")
            eq(offer(old, B, part, value), "invalid", "not stored"); eq(offer(old, B, "GTN", "1;1"), "invalid", "nor this")
            eq(old.Share.get(B, part), nil, "nothing kept")
            ok(old.Share.totalDigest() ~= nil, "its index still works over the record in the save")
            eq(#old.GuildBank.guildData().log, 1, "the gold log is as it was")
        end)
        for i = #files, 1, -1 do files[i] = nil end
        for i, f in ipairs(keep) do files[i] = f end
        if not okRun then error(err, 0) end
    end))

    ---------------------------------------------------------------------------
    -- 3. Notices
    ---------------------------------------------------------------------------

    test("GF-049-A 15 the first time nothing is announced; then each threshold once, several at once are the highest", done(function()
        wow.reset()
        local t = T0()
        local ns = login({ log = { line("d", "測試乙", 60, t - 2 * HOUR), line("d", "測試丙", 11, t - 50 * DAY) } })
        eq(rows(ns), "測試乙=50 測試丙=10", "in the list"); eq(#notes(ns), 0, "but not announced")
        deposit(ns, line("d", "測試乙", 250, T0() - 60)) -- over 100, 150, 200 and 300
        eq(table.concat(notes(ns), "|"), "感謝 測試乙！公會捐款累積達到 300 金", "the highest only")
        wow.advance(120)
        claim(ns, B, { { "測試乙", 300, math.floor(T0() / HOUR) } }); wow.advance(5)
        ns.GuildThanks.check(); wow.advance(5)
        eq(#notes(ns), 1, "once")
        claim(ns, C, { { "測試丁", 100, math.floor(t / HOUR) - 30 * 24 } }); wow.advance(5)
        eq(#notes(ns), 1, "from before this toolkit began: only in the list")
        ok(rows(ns):find("測試丁=100", 1, true), "it is in the list")
        deposit(ns, line("d", "測試甲", 10, T0() - 60))
        eq(#notes(ns), 2, "one more")
        ok(table.concat(notes(ns), "|"):find("感謝你！你的公會捐款累積達到 10 金", 1, true), "mine is said to me")
        eq(ns.Notify.go(ns.Notify.list()[1].target), "focused", "a click")
        eq(ns.Framework.current(), "guildbank", "opens the page 公會銀行 (GF-063-A)")
        eq(ns.GuildBankUI.currentView(), "guildthanks", "on 感謝名單")
        local at = wow.state.now
        local db = wow.logout().GreenFangToolkitDB
        local ns2 = login({ saved = { GreenFangToolkitDB = db }, now = at })
        eq(#notes(ns2), 2, "the next login: the two from before, no more")
        db = wow.logout().GreenFangToolkitDB
        for _, g in pairs(db.guildBank.guilds) do g.thanks = nil end
        db.notify = nil
        local ns3 = login({ saved = { GreenFangToolkitDB = db }, now = at + 600 })
        ok(#ns3.GuildThanks.view().rows >= 3, "all in the list"); eq(#notes(ns3), 0, "after a reinstall: silent")
    end))

    test("GF-049-A 16 more than three at once are one notice; while the switch is off none, and none later; never a chat message", done(function()
        local ns = login()
        local h = math.floor(T0() / HOUR)
        claim(ns, C, { { "測試甲", 10, h }, { "測試乙", 10, h }, { "測試丙", 30, h }, { "測試丁", 50, h } })
        wow.advance(5)
        eq(#notes(ns), 1, "one"); ok(notes(ns)[1]:find("有 4 位會友", 1, true), notes(ns)[1])
        ns.Notify.setEnabled("bank_thanks", false)
        claim(ns, B, { { "測試丙", 100, h } }); wow.advance(5)
        ns.Notify.setEnabled("bank_thanks", true)
        ns.GuildThanks.check(); wow.advance(5)
        eq(#notes(ns), 1, "what came while it was off stays unsaid")
        local TX = ns.GuildThanks.TEXT
        for _, s in ipairs({ TX.one:format(("甲"):rep(16), 1000), TX.me:format(1000), TX.many:format(999) }) do
            ok(#s <= ns.Notify.TEXT_MAX, "fits a notice: " .. #s)
        end
        for _, m in ipairs(wow.state.sent) do
            for _, x in pairs(m) do ok(type(x) ~= "string" or not x:find("公會捐款累積", 1, true), "never a chat message") end
        end
    end))

    ---------------------------------------------------------------------------
    -- 4. 不要列出我, 隱藏
    ---------------------------------------------------------------------------

    test("GF-049-A 17 a member who does not want to be listed is not, here and in what I send; back when they say so", done(function()
        wow.reset()
        local t = T0()
        local ns = login({ log = { line("d", "測試丙", 40, t - DAY), line("d", "測試乙", 12, t - DAY) }, wait = 2200 })
        eq(mine(ns), "測試丙=30 測試乙=10", "both said")
        eq(offer(ns, C, "GTN", "1;1"), "new", "丙 says no")
        eq(rows(ns), "測試乙=10", "gone at once")
        wow.advance(1700)
        eq(mine(ns), "測試乙=10", "and out of my record")
        deposit(ns, line("d", "測試丙", 90, T0() - 60))
        eq(#notes(ns), 0, "no notice about them either")
        eq(offer(ns, C, "GTN", "1;0", T0()), "new", "丙 says yes again")
        ok(rows(ns):find("測試丙=100", 1, true), "back"); eq(#notes(ns), 0, "without a late notice")
        wow.advance(1700)
        ok(mine(ns):find("測試丙=100", 1, true), "and said again")
    end))

    test("GF-049-A 18 the page and 不要列出我: asks before taking me off, puts me back at once", done(function()
        wow.reset()
        local t = T0()
        local ns = login({ log = { line("d", "測試甲", 40, t - DAY) } })
        -- GF-063-A: 感謝名單 is the second tab of the page 公會銀行 (was a button on its view).
        ns.Framework.open("guildbank"); ns.GuildBankUI.setView("guildbank")
        local G = ns.GuildBankUI
        press(G.pg.buttons.guildthanks)
        eq(G.currentView(), "guildthanks", "opened from 公會銀行's tab")
        eq(G.c.thanks, nil, "no button on 存款與紀錄 any more")
        ns.Framework.open("bank")
        for _, b in ipairs(ns.BankUI.controls.views.buttons) do ok(b.key ~= "guildthanks" and b.key ~= "guildbank", "not on 臨時黑箱") end
        ns.Framework.open("guildbank")
        local c = ns.GuildThanksUI.c
        eq(c.rows[1].name:GetText(), "測試甲", "me"); eq(c.rows[1].gold:GetText(), "30 金", "the threshold, not 40")
        eq(c.rows[1].when:GetText(), "約 " .. date("%Y/%m/%d", t - DAY), "about when"); eq(c.rows[1].by:GetText(), "我的", "from")
        ok(c.since:GetText():find(date("%Y/%m/%d", t - DAY), 1, true), "counted from: " .. c.since:GetText())
        ok(not c.hides[1]:IsShown(), "no 隱藏 for a member")
        -- GF-067-A: 不要列出我 is the 感謝名單 switch on 個人設定 (the same setOut,
        -- the same question first); here one line and 「個人設定」.
        eq(c.meHint.text:GetText(), "感謝名單：有列出我", "the line")
        press(c.meHint.button)
        eq(ns.Framework.current(), "mysettings", "個人設定 opens")
        local box = ns.SettingsUI.controls.share.thanks.box
        eq(box.checked, true, "listed: ticked")
        press(box)
        eq(ns.GuildThanks.optedOut(), false, "asks first")
        press(ns.Widgets.confirmFrame().yes)
        eq(ns.GuildThanks.optedOut(), true, "off"); eq(ns.Share.get(A, "GTN").v, "1;1", "sent to the guild")
        eq(box.checked, false, "unticked")
        ns.Framework.open("guildbank")
        ns.GuildBankUI.openView("guildthanks")
        eq(c.meHint.text:GetText(), "感謝名單：不列出我", "the way back"); ok(not c.rows[1]:IsShown() and c.none:IsShown(), "not in the list")
        wow.advance(10)
        ns.SettingsUI.open("share")
        press(box)
        eq(ns.GuildThanks.optedOut(), false, "back at once")
        ns.Framework.open("guildbank")
        ns.GuildBankUI.openView("guildthanks")
        eq(c.rows[1].name:GetText(), "測試甲", "listed")
        press(G.pg.buttons.guildbank)
        eq(G.currentView(), "guildbank", "back (the first tab; no 「回公會銀行」 button)")
        eq(c.back, nil, "no back button")
    end))

    test("GF-049-A 19 the guild master hides a wrong one for everybody and brings it back; nobody else can", done(function()
        local ns = login({ leader = true, wait = 60 })
        local h = math.floor(T0() / HOUR)
        claim(ns, B, { { "測試丙", 1000, h }, { "測試丁", 10, h - 1 } })
        ns.Framework.open("guildbank"); ns.GuildBankUI.setView("guildthanks")
        local c, TH = ns.GuildThanksUI.c, ns.GuildThanks
        eq(TH.setHidden("測試丙", true), "wait", "right after login: my own list may still come")
        wow.advance(200)
        ns.GuildBankUI.refreshView("guildthanks")
        press(c.hides[1]); press(ns.Widgets.confirmFrame().yes)
        eq(ns.Share.get(A, "GTH").v, "1;測試丙", "sent to the guild")
        eq(rows(ns), "測試丙=1000x 測試丁=10", "the master still sees it, marked")
        eq(c.rows[1].name:GetText(), "測試丙（已隱藏）", "in words"); eq(c.hides[1]:GetText(), "恢復", "the way back")
        press(c.hides[1])
        eq(rows(ns), "測試丙=1000 測試丁=10", "back")
        -- A member: the master's (B's) counts, another member's does not.
        local ns2 = login()
        claim(ns2, D, { { "測試丙", 1000, h }, { "測試丁", 10, h - 1 } })
        offer(ns2, C, "GTH", "1;測試丁")
        eq(rows(ns2), "測試丙=1000 測試丁=10", "C is not the master")
        offer(ns2, B, "GTH", "1;測試丙")
        eq(rows(ns2), "測試丁=10", "B is")
        eq(ns2.GuildThanks.setHidden("測試丁", true), "no-authority", "I am not")
        -- A new master who has said nothing yet: it stays hidden.
        ns2.Share.dropRecord(C, "GTH")
        wow.state.roster[2].rank, wow.state.roster[3].rank = "會員", "會長"
        wow.fire("GUILD_ROSTER_UPDATE"); wow.advance(40)
        ns2.Bank.invalidate()
        eq(rows(ns2), "測試丁=10", "still")
    end))

    ---------------------------------------------------------------------------
    -- 5. The page and the source
    ---------------------------------------------------------------------------

    test("GF-049-A 20 the page: the latest first, the wheel, no guild; nothing overlaps or is cut", done(function()
        local r = wow.defaultRoster()
        r[#r + 1] = wow.longMember()
        for i = 1, 40 do r[#r + 1] = member(i) end
        -- (one small line: the empty 公會銀行 page has its scroll arrow on the words
        -- 還沒有收支紀錄, as before this page)
        wow.reset()
        local ns = login({ roster = r, leader = true, log = { line("d", "測試丁", 1, T0() - DAY) } })
        local h = math.floor(T0() / HOUR)
        local list = { { ns.shortName(wow.longMember().name), 1000, h, 1 } }
        for i = 1, 40 do list[#list + 1] = { "會員" .. i, 10, h - i * 24 } end
        claim(ns, "0000-0000000E", list)
        ns.Framework.open("guildbank"); ns.GuildBankUI.setView("guildthanks")
        local c, K = ns.GuildThanksUI.c, GFTESTL_KIT
        eq(c.rows[1].gold:GetText(), "1000 金", "the latest"); eq(c.rows[2].name:GetText(), "會員1", "then by day")
        ok(c.rows[1].when:GetText():find("月左右", 1, true), "month only: " .. c.rows[1].when:GetText())
        ok(c.more:GetText():find("還有 " .. (41 - c.n) .. " 位", 1, true), c.more:GetText())
        c.rows[1]._scripts.OnMouseWheel(c.rows[1], -5)
        eq(c.rows[1].name:GetText(), "會員5", "the wheel")
        c.rows[1]._scripts.OnMouseWheel(c.rows[1], 99)
        eq(c.offset, 0, "to the top")
        if K then
            -- GF-063-A: the page 公會銀行 (its tab row, then each view) has no problem at all.
            local G = ns.GuildBankUI
            local whole = ns.Framework.panel("guildbank")
            whole._gfTheme = ns.Theme.FONT.button
            for _, key in ipairs({ "guildthanks", "guildbank" }) do
                G.setView(key)
                eq(table.concat((K.layoutProblems(whole)), " | "), "", key .. ": the whole page")
            end
            local p
            for _, key in ipairs({ "guildthanks", "guildbank" }) do
                G.setView(key)
                p = G.pg.frames[key]
                p._gfTheme = ns.Theme.FONT.button
                eq(table.concat((K.layoutProblems(p)), " | "), "", key .. ": layout")
                eq(table.concat((K.fitProblems(p)), " | "), "", key .. ": fit")
                eq(table.concat((K.hitProblems(p)), " | "), "", key .. ": clicks")
            end
            G.setView("guildthanks")
            p = G.pg.frames.guildthanks
            local U = ns.GuildThanksUI
            -- GF-067-A: 不要列出我's results are said on 個人設定 now; the results' line here
            -- is shorter (the 感謝名單 line and 個人設定 sit at its right).
            local lines = {}
            for _, s in ipairs({ U.OUT_TEXT .. U.SINCE:format("2026/12/21"), U.OUT_TEXT .. U.NO_SINCE }) do lines[#lines + 1] = { c.since, s } end
            for _, s in ipairs({ U.DONE.hide, U.DONE.show, ns.GuildThanks.RESULT.wait, ns.GuildThanks.RESULT["no-authority"] }) do lines[#lines + 1] = { c.result, s } end
            for _, l in ipairs(lines) do
                local s = l[2]
                for _, x in ipairs({ l[1] }) do
                    x:SetText(s)
                    eq(table.concat((K.fitProblems(p)), " | "), "", "fits: " .. s)
                end
            end
        end
        local ns2 = login({ inGuild = false })
        ns2.GuildThanks.run(); ns2.GuildThanks.check()
        eq(#ns2.GuildThanks.view().rows, 0, "no guild"); eq(ns2.GuildThanks.setOut(true), "none", "nothing to say")
        ok(ns2.GuildThanks.diagText() ~= nil, "diag")
    end))

    test("GF-049-A 21 no amount in a record; no chat, no polling, no guild's name in the code; nothing in GF Sync's outbox; diag without names", done(function()
        for _, file in ipairs({ "GuildThanks.lua", "GuildThanksUI.lua" }) do
            local f = assert(io.open(ADDON_DIR .. "/" .. file, "r"))
            local src = f:read("*a")
            f:close()
            for _, name in ipairs({ "SendChatMessage", "OnUpdate", "NewTicker", "outbox", "DepositGuildBankMoney", "WithdrawGuildBankMoney", "綠皮" }) do
                ok(not src:find(name, 1, true), file .. " does not name " .. name)
            end
        end
        wow.reset()
        local ns = login({ log = { line("d", "測試乙", 43.21, T0() - DAY) }, wait = 2200 })
        eq(mine(ns), "測試乙=30", "shared: the threshold")
        for p = 1, 8 do
            local rec = ns.Share.get(A, "GT" .. p)
            ok(not rec or not rec.v:find(ns.Share.b36(432100), 1, true), "not the amount")
        end
        local d = ns.GuildThanks.diagText()
        ok(d:find("感謝名單 1 位", 1, true) and not d:find("測試乙", 1, true), d)
        local function has(x, seen)
            if type(x) == "string" then return x:find("GT%d") ~= nil end
            if type(x) ~= "table" or seen[x] then return false end
            seen[x] = true
            for k, y in pairs(x) do if (type(k) == "string" and k:find("^GT[%dNH]")) or has(y, seen) then return true end end
            return false
        end
        local db = wow.logout().GreenFangToolkitDB
        ok(has(db.share, {}), "the check finds it in the share store")
        ok(not has(db.sync and db.sync.outbox or {}, {}), "not uploaded")
    end))

    test("GF-049-A 22 the help words: two sentences at most, all there; the notice switch and tag", done(function()
        local ns = login()
        for _, k in ipairs({ "gt_open", "gt_list", "gt_me", "gt_hide" }) do
            local x = ns.Help.TEXT[k]
            ok(x and x[1] ~= "" and x[2] ~= "", k)
            local _, n = x[2]:gsub("。", "")
            ok(n <= 2, k .. ": " .. n .. " sentences")
        end
        eq(ns.NotifyUI.MODULE_SHORT.bank_thanks, "感謝", "the tag")
        eq(ns.Notify.MODULE_TEXT.bank_thanks, "捐款感謝", "the switch")
        eq(ns.Notify.enabled("bank_thanks"), true, "on by default")
    end))
end
