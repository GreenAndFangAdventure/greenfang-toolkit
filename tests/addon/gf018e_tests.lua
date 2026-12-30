-- GF-018-E (owner 2026-12-02, D-020 1a): the guild bank's gold log kept
-- longer on every computer, without the site or GF Sync: the recent log as
-- before, archived detail (one string per month, the GB wire encoding), the
-- monthly totals (kept for good), coverage of my own reads and the gaps,
-- the once-a-month notice when the archive is nearly full (no age limit), the 月份 drop-down, and 匯出
-- (TSV / JSON in parts, built over several frames, never in combat).
-- Also: the roster's export unchanged, no upload, an old save upgraded, a
-- save read back by 0.16.37's GuildBank.lua / GuildBankUI.lua
-- (tests/addon/old_0.16.37/), sizes and times for a 1,000-member guild over a
-- year, and the layout (GFTESTL_KIT). Offline only, made-up names; nothing
-- checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local say = T.realPrint or print
    local bigRoster, luaValues = T.bigRoster, T.luaValues

    local B = "0000-0000000B"
    local H, D = 3600, 86400

    ---------------------------------------------------------------------------
    -- Helpers: a fake guild bank (as gf017_tests.lua), a login, lines
    ---------------------------------------------------------------------------
    local G
    local NAMES = { "GetGuildBankMoney", "GetNumGuildBankMoneyTransactions", "GetGuildBankMoneyTransaction",
        "QueryGuildBankLog", "MAX_GUILDBANK_TABS" }
    local saved
    local function installBank(opts)
        opts = opts or {}
        saved = {}
        for _, n in ipairs(NAMES) do saved[n] = _G[n] end
        G = { money = opts.money or 1234567, lines = opts.lines or {} }
        GetGuildBankMoney = function() return G.money end
        GetNumGuildBankMoneyTransactions = function() return #G.lines end
        GetGuildBankMoneyTransaction = function(i)
            local l = G.lines[i]
            if not l then return nil end
            return l[1], l[2], l[3], l[4], l[5], l[6], l[7]
        end
        QueryGuildBankLog = function() end
        MAX_GUILDBANK_TABS = 8
    end
    local function removeBank()
        if saved then for _, n in ipairs(NAMES) do _G[n] = saved[n] end end
        saved = nil
    end
    local function done(fn)
        return function()
            local GB0 = { max = nil }
            local okRun, err = pcall(fn, GB0)
            removeBank()
            if not okRun then error(err, 0) end
        end
    end

    local function now(ns) return math.floor(ns.Share.serverNow()) end
    local function login(opts)
        opts = opts or {}
        wow.reset({ roster = opts.roster })
        installBank(opts)
        local ns = wow.loadAddon(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(30)
        wow.advance(40)
        wow.state.sent = {}
        return ns
    end
    local function open() wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10); wow.advance(1.5) end
    local function close() wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10) end
    local function visit() open(); wow.fire("GUILDBANK_UPDATE_MONEY"); wow.advance(0.5); wow.fire("GUILDBANKLOG_UPDATE"); wow.advance(0.5); close() end
    local function offer(ns, a, v, t)
        return ns.Share.offer(a, "GB", t or now(ns), ns.Share.hash(v), v, true, a)
    end
    local function line(k, n, a, t, p) return { k = k, n = n, a = a, t = t, p = p or H / 2 } end
    local function copy(v)
        if type(v) ~= "table" then return v end
        local o = {}
        for k, x in pairs(v) do o[k] = copy(x) end
        return o
    end
    local function sumBy(rows, pick)
        local s = 0
        for _, e in ipairs(rows) do if pick(e) then s = s + e.a end end
        return s
    end
    -- Run an export job to the end (every scheduled step, frame by frame).
    local function runJob(ns, opts)
        local res = {}
        ns.Export.startBank(opts, function(parts, info) res.parts, res.info = parts, info; res.done = true end)
        local frames = 0
        while not res.done and frames < 5000 do wow.advance(0.02); frames = frames + 1 end
        res.frames = frames
        return res
    end

    -- A small strict JSON reader: the decoded value, or nil and why.
    local function jsonDecode(s)
        local i = 1
        local function ws() i = s:find("[^ \t\r\n]", i) or (#s + 1) end
        local value
        local function str()
            local out = {}
            i = i + 1
            while true do
                local ch = s:sub(i, i)
                if ch == "" then error("unterminated string") end
                if ch == '"' then i = i + 1; return table.concat(out) end
                if ch == "\\" then
                    local e = s:sub(i + 1, i + 1)
                    local map = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
                    if map[e] then out[#out + 1] = map[e]; i = i + 2
                    elseif e == "u" and s:sub(i + 2, i + 5):match("^%x%x%x%x$") then out[#out + 1] = "?"; i = i + 6
                    else error("bad escape at " .. i) end
                elseif ch:byte() < 32 then error("control character in string at " .. i)
                else out[#out + 1] = ch; i = i + 1 end
            end
        end
        function value()
            ws()
            local ch = s:sub(i, i)
            if ch == "{" then
                local o = {}
                i = i + 1; ws()
                if s:sub(i, i) == "}" then i = i + 1; return o end
                while true do
                    ws()
                    if s:sub(i, i) ~= '"' then error("key expected at " .. i) end
                    local k = str()
                    ws()
                    if s:sub(i, i) ~= ":" then error(": expected at " .. i) end
                    i = i + 1
                    o[k] = value()
                    ws()
                    local c = s:sub(i, i)
                    i = i + 1
                    if c == "}" then return o end
                    if c ~= "," then error(", or } expected at " .. (i - 1)) end
                end
            elseif ch == "[" then
                local a = {}
                i = i + 1; ws()
                if s:sub(i, i) == "]" then i = i + 1; return a end
                while true do
                    a[#a + 1] = value()
                    ws()
                    local c = s:sub(i, i)
                    i = i + 1
                    if c == "]" then return a end
                    if c ~= "," then error(", or ] expected at " .. (i - 1)) end
                end
            elseif ch == '"' then return str()
            elseif s:sub(i, i + 3) == "true" then i = i + 4; return true
            elseif s:sub(i, i + 4) == "false" then i = i + 5; return false
            elseif s:sub(i, i + 3) == "null" then i = i + 4; return nil
            else
                local n = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
                if not n or n == "" then error("unexpected " .. ch .. " at " .. i) end
                i = i + #n
                return tonumber(n)
            end
        end
        local okP, v = pcall(function()
            local x = value()
            ws()
            if i <= #s then error("trailing text at " .. i) end
            return x
        end)
        if okP then return v end
        return nil, v
    end

    -- Lines spread over days back from t0: n lines, one per step seconds.
    local KINDS = { "d", "w", "r", "d", "s", "w", "t", "o" }
    local function spread(t0, n, step, names)
        local out = {}
        for i = 1, n do
            local k = KINDS[(i % #KINDS) + 1]
            local nm = k == "s" and "" or ("會友" .. ((i % (names or 7)) + 1))
            out[#out + 1] = line(k, nm, 1000 + i * 7, t0 - i * step)
        end
        return out
    end

    ---------------------------------------------------------------------------
    -- 1. Archive: what the trim used to drop goes into a month string
    ---------------------------------------------------------------------------

    test("gf018e GF-018-E 1 archive: past 90 days into the month's string; recent still 200 / 1,000; nothing lost", done(function()
        local ns = login()
        local GB = ns.GuildBank
        local g = GB.guildData()
        eq(g.hist, nil, "nothing archived yet: no new table at all")
        local t0 = now(ns)
        local lines = spread(t0, 300, 16 * H)
        GB.merge(g.log, lines, t0, g)
        eq(#g.log, 200, "recent: the newest 200 (90 days hold only 135)")
        local n, months = GB.archiveCount(g)
        eq(n, 100, "the other 100 archived")
        ok(months >= 2, "in their months: " .. months)
        -- Every archived line is in the string of its own month.
        for M in pairs(g.hist.arch) do
            local ms, me = GB.monthStart(M), GB.monthStart(GB.nextMonth(M))
            for _, e in ipairs((GB.monthLines(g, M))) do ok(e.t >= ms and e.t < me, M .. " holds its own lines") end
        end
        -- 1,500 lines within 63 days: the recent log keeps 1,000, the rest goes to the archive (was dropped before).
        local ns2 = login()
        local g2 = ns2.GuildBank.guildData()
        ns2.GuildBank.merge(g2.log, spread(t0, 1500, H), t0, g2)
        eq(#g2.log, 1000, "KEEP_MAX")
        eq((ns2.GuildBank.archiveCount(g2)), 500, "the 500 over KEEP_MAX archived, not lost")
        -- Without g (the old call): as before, nothing kept outside the log.
        local plain = {}
        GB.merge(plain, spread(t0, 300, 16 * H), t0)
        eq(#plain, 200, "plain merge as before")
    end))

    test("gf018e GF-018-E 2 encoding: the archive item is the GB wire item; names cleaned the same; a broken month is skipped and said", done(function()
        local ns = login()
        local GB = ns.GuildBank
        local t = now(ns) - 100 * D
        local e = line("w", "測試,名字/甲;乙", 123456789, t, 2 * D + 1800)
        local wire = GB.encode({ money = 1, logRead = "1", log = { e } })
        eq(wire, "1;1;1;" .. GB.encodeLine(e), "the same item as the GB value")
        ok(not GB.encodeLine(e):find("[;/]", 1) and select(2, GB.encodeLine(e):gsub(",", "")) == 4, "separators cleaned from the name")
        local back = GB.parseLines(GB.encodeLine(e) .. "/" .. GB.encodeLine(line("s", "", 5, t)))
        eq(#back, 2, "two lines back")
        eq(back[1].k, "w"); eq(back[1].a, 123456789); eq(back[1].t, t); eq(back[1].p, 2 * D + 1800)
        eq(back[1].n, "測試名字甲乙", "cleaned name")
        eq(back[2].n, "", "an empty name")
        -- The GB decoder reads the same items (one shared encoding).
        local d = GB.decode("GB", wire)
        eq(d.log[1].n, back[1].n, "GB.decode agrees")
        -- A broken month string.
        local g = GB.guildData()
        GB.merge(g.log, spread(now(ns), 300, 16 * H), now(ns), g)
        local months = {}
        for M in pairs(g.hist.arch) do months[#months + 1] = M end
        table.sort(months)
        local bad, good = months[1], months[#months]
        g.hist.arch[bad] = "d,1,1,1,甲/zz"
        GB.resetCache()
        local rows, isBad = GB.monthRows(g, bad)
        eq(isBad, true, "broken")
        eq(#rows, 0, "its lines skipped")
        ok(#(GB.monthRows(g, good)) > 0, "another month still read")
        ok(GB.diagText():find("壞掉的月份 1 個", 1, true), "said in 同步與診斷: " .. GB.diagText())
        ok(GB.parseLines("q,1,1,1,甲") == nil and GB.parseLines("d,1,1,甲") == nil, "bad kind / missing field refused")
    end))

    ---------------------------------------------------------------------------
    -- 3. Purge: totals first, then the detail goes; the totals add up
    ---------------------------------------------------------------------------

    local function expectTotals(rows)
        local guild, names = {}, {}
        for _, e in ipairs(rows) do
            guild[e.k] = guild[e.k] or { c = 0, s = 0 }
            guild[e.k].c, guild[e.k].s = guild[e.k].c + 1, guild[e.k].s + e.a
            if e.n ~= "" and e.k ~= "s" then
                names[e.n] = names[e.n] or {}
                local x = names[e.n][e.k] or { c = 0, s = 0 }
                x.c, x.s = x.c + 1, x.s + e.a
                names[e.n][e.k] = x
            end
        end
        return guild, names
    end
    local function sameKinds(a, b, what)
        for k, x in pairs(a) do
            ok(b[k] and b[k].c == x.c and b[k].s == x.s, what .. " " .. k .. ": " .. x.c .. "/" .. x.s .. " vs "
                .. (b[k] and (b[k].c .. "/" .. b[k].s) or "none"))
        end
        for k in pairs(b) do ok(a[k], what .. " no extra " .. k) end
    end

    test("gf018e GF-018-E 3 purge: no age limit (3 years old stays); past 40,000 lines the oldest months go, totals first and matching", done(function()
        local ns = login()
        local GB = ns.GuildBank
        local g = GB.guildData()
        local t0 = now(ns)
        eq(GB.ARCHIVE_DAYS, nil, "no age limit any more (owner 2026-12-02)")
        -- 600 days of lines, one per 20 hours, and one line 3 years old: recent 200, the rest archived.
        GB.merge(g.log, spread(t0, 720, 20 * H, 11), t0, g)
        local oldT = t0 - 3 * 365 * D
        local OLD = GB.monthOf(oldT)
        GB.merge(g.log, { line("d", "三年前", 3333, oldT) }, t0, g)
        local before = {}
        local months = {}
        for M in pairs(g.hist.arch) do months[#months + 1] = M end
        table.sort(months)
        eq(months[1], OLD, "the 3-year-old month archived")
        for _, M in ipairs(months) do before[M] = GB.monthRows(g, M) end
        eq(GB.purge(g), 0, "under ARCHIVE_MAX: nothing goes, however old")
        wow.state.now = wow.state.now + 400 * D
        eq(GB.monthlyCheck(), "nothing", "400 days later: still nothing goes, nothing said")
        wow.state.now = wow.state.now - 400 * D
        for _, M in ipairs(months) do
            ok(g.hist.arch[M] ~= nil and not GB.frozen(g, M), M .. " detail kept")
            local guild = expectTotals(before[M])
            sameKinds(guild, GB.monthTotals(g, M).guild, M .. " live totals")
        end
        -- The old month: on the drop-down, its line on the page, in the export.
        local listed = false
        for _, M in ipairs(GB.months(g)) do if M == OLD then listed = true end end
        ok(listed, "the 3-year-old month is on the drop-down")
        local rows = GB.rows("all", "", OLD)
        local found = false
        for _, r in ipairs(rows) do if r.n == "三年前" and r.a == 3333 then found = true end end
        ok(found, "its line shows on the page")
        local ex = runJob(ns, { format = "tsv", range = "all" })
        local inExport = false
        for _, part in ipairs(ex.parts or {}) do if part:find("三年前", 1, true) then inExport = true end end
        ok(inExport, "its line is exported (全部明細)")
        -- Over ARCHIVE_MAX lines: the oldest whole months go (totals first).
        local ns2 = login()
        local GB2 = ns2.GuildBank
        local g2 = GB2.guildData()
        local keepMax = GB2.ARCHIVE_MAX
        GB2.ARCHIVE_MAX = 300
        GB2.merge(g2.log, spread(t0, 900, 6 * H), t0, g2) -- 225 days: 90 days recent (360), 540 archived
        local total = GB2.archiveCount(g2)
        eq(total, 900 - #g2.log, "the rest archived: " .. total)
        ok(total > 300, "over the (test) limit")
        local oldMonths = {}
        for M in pairs(g2.hist.arch) do oldMonths[#oldMonths + 1] = M end
        table.sort(oldMonths)
        local firstRows = GB2.monthRows(g2, oldMonths[1])
        wow.advance(6) -- the purge waits a little (never inside a read / a member's record)
        ok((GB2.archiveCount(g2)) <= 300, "at most ARCHIVE_MAX after: " .. GB2.archiveCount(g2))
        ok(GB2.frozen(g2, oldMonths[1]), "the oldest month went first")
        ok(not GB2.frozen(g2, oldMonths[#oldMonths]), "the newest archived month stays")
        sameKinds((expectTotals(firstRows)), GB2.monthTotals(g2, oldMonths[1]).guild, "capped month totals")
        local tot = GB2.monthTotals(g2, oldMonths[1])
        local back = {}
        for _, r in ipairs(GB2.totalRows(tot, oldMonths[1])) do
            back[r.k] = back[r.k] or { c = 0, s = 0 }
            back[r.k].c, back[r.k].s = back[r.k].c + r.c, back[r.k].s + r.a
        end
        sameKinds((expectTotals(firstRows)), back, "capped month: the shown rows add up")
        -- A late line of a month with only totals left is not kept again.
        local dropped = GB2.stats.lateDropped
        GB2.merge(g2.log, { line("d", "晚到", 777, GB2.monthStart(oldMonths[1]) + 5 * D) }, t0, g2)
        eq(GB2.stats.lateDropped, dropped + 1, "a line of a month that has only totals: dropped")
        GB2.ARCHIVE_MAX = keepMax
    end))

    test("gf018e GF-018-E 4 monthly totals: 公會獎勵 only for the guild, a repair is not also a withdrawal, 其他 not in or out", done(function()
        local ns = login()
        local GB = ns.GuildBank
        local t = now(ns) - 150 * D
        local rows = { line("d", "甲", 1000, t), line("s", "", 300, t), line("w", "甲", 200, t), line("r", "甲", 50, t),
            line("o", "乙", 9999, t), line("t", "乙", 70, t), line("d", "乙", 5, t), line("w", "", 1, t) }
        local tot = GB.totalsOf(rows)
        eq(tot.guild.s.s, 300, "公會獎勵 in the guild's")
        for _, kinds in pairs(tot.names) do eq(kinds.s, nil, "no person gets 公會獎勵") end
        eq(tot.names["甲"].r.s, 50, "repair as repair")
        eq(tot.names["甲"].w.s, 200, "withdrawal without the repair")
        eq(tot.names[""], nil, "a line without a name only for the guild")
        local inc, out = GB.flows(tot.guild)
        eq(inc, 1000 + 300 + 5, "in: deposits and 公會獎勵 (GB.INCOME)")
        eq(out, 200 + 50 + 70 + 1, "out: withdrawals, repairs, tab withdrawals (GB.SPEND)")
        local i2 = GB.flows(tot.names["乙"])
        eq(i2, 5, "其他 (9999) neither in nor out")
        local s = GB.encodeTotals(tot, 12)
        local back = GB.decodeTotals(s)
        eq(back.days, 12, "covered days")
        sameKinds(tot.guild, back.guild, "round trip guild")
        sameKinds(tot.names["甲"], back.names["甲"], "round trip 甲")
        eq(GB.decodeTotals("1;!;;"), nil, "broken refused")
        eq(GB.decodeTotals("1;1;d1:1;,d1:1"), nil, "an entry without a name refused")
    end))

    ---------------------------------------------------------------------------
    -- 5. The notice before detail goes: once a month, none without a reason
    ---------------------------------------------------------------------------

    test("gf018e GF-018-E 5 notice: once a month when the archive is 90% full, naming the month that goes first; nothing near the cap, nothing said; the page says it too", done(function()
        local ns = login()
        local GB, N = ns.GuildBank, ns.Notify
        local g = GB.guildData()
        local t0 = now(ns)
        -- Recent lines and a 3-year-old month, far under the cap: nothing said (age alone never warns).
        GB.merge(g.log, spread(t0, 400, 12 * H), t0, g)
        local M = GB.monthOf(t0 - 3 * 365 * D)
        local mt = GB.monthStart(M) + 2 * D
        g.hist.arch[M] = GB.encodeLine(line("d", "甲", 100, mt)) .. "/" .. GB.encodeLine(line("w", "乙", 50, mt + H))
        g.hist.cnt[M] = 2
        eq(GB.warnInfo(g), nil, "far under the cap: nothing goes")
        eq(GB.monthlyCheck(), "nothing", "nothing said")
        eq(N.find(GB.NOTIFY, "purge|" .. GB.monthOf(t0)), nil, "no notice")
        -- The archive near a (test) cap: 98 more lines in a newer month, the cap set around the total.
        local keepMax = GB.ARCHIVE_MAX
        local M2 = GB.monthOf(t0 - 2 * 365 * D)
        local parts = {}
        for i = 1, 98 do parts[#parts + 1] = GB.encodeLine(line("d", "丙", i, GB.monthStart(M2) + i * H)) end
        g.hist.arch[M2] = table.concat(parts, "/")
        g.hist.cnt[M2] = 98
        local full = GB.archiveCount(g)
        GB.ARCHIVE_MAX = math.floor(full / 0.85) -- 85% full: nothing
        eq(GB.warnInfo(g), nil, "under 90%: nothing")
        GB.ARCHIVE_MAX = full -- full: the oldest month goes first
        local info = GB.warnInfo(g)
        ok(info and info.months[1] == M, "the oldest month goes first: " .. tostring(info and info.months[1]))
        eq(GB.monthlyCheck(), "warned", "said")
        local e = N.find(GB.NOTIFY, "purge|" .. GB.monthOf(t0))
        ok(e, "one notice")
        ok(e.text:find("快滿 " .. GB.countText(GB.ARCHIVE_MAX), 1, true) and e.text:find(GB.monthText(M), 1, true)
            and e.text:find("會先變成每月合計", 1, true), "plain words: " .. e.text)
        ok(not e.text:find("下個月", 1, true) and not e.text:find("天", 1, true), "no days, no 下個月: " .. e.text)
        eq(e.target.page, "guildbank"); eq(e.target.tab, "guildbank") -- GF-063-A: the page 公會銀行 (was page "bank")
        eq(GB.monthlyCheck(), "already", "the same month: not again")
        local count = 0
        for _, x in ipairs(N.list()) do if x.module == GB.NOTIFY then count = count + 1 end end
        eq(count, 1, "one notice only")
        eq(GB.warning(), GB.warnText(info), "the page's sentence is the notice's")
        -- A click opens the page 公會銀行 on 存款與紀錄 (GF-063-A: was 臨時黑箱's tab).
        ns.GuildBankUI.setView("guildthanks")
        eq(N.open(e), "focused", "opened")
        eq(ns.Framework.current(), "guildbank", "the 公會銀行 page")
        eq(ns.GuildBankUI.currentView(), "guildbank", "on 存款與紀錄")
        -- The switch off: nothing shown, still only once a month.
        g.hist.warned = nil
        N.setEnabled(GB.NOTIFY, false)
        eq(GB.monthlyCheck(), "warned", "checked")
        N.setEnabled(GB.NOTIFY, true)
        -- After login the check runs by itself (CHECK_DELAY).
        local w0 = GB.stats.warned
        g.hist.warned = nil
        wow.fire("PLAYER_LOGIN"); wow.advance(GB.CHECK_DELAY + 1)
        eq(GB.stats.warned, w0 + 1, "the login check said it")
        -- Past the cap (one more line): the oldest month's totals stay, its detail goes.
        g.hist.arch[M2] = g.hist.arch[M2] .. "/" .. GB.encodeLine(line("d", "丙", 99, GB.monthStart(M2) + 99 * H))
        g.hist.cnt[M2] = 99
        g.hist.warned = nil
        eq(GB.monthlyCheck(), "warned", "purged past the cap, still near it: said")
        ok(GB.frozen(g, M), "the oldest month: totals only")
        eq(GB.monthTotals(g, M).income, 100, "the totals of the gone month")
        ok(not GB.frozen(g, M2), "the newer month keeps its detail")
        GB.ARCHIVE_MAX = keepMax
        eq(GB.warnInfo(g), nil, "the real cap: far from full")
    end))

    ---------------------------------------------------------------------------
    -- 6. Late lines from members
    ---------------------------------------------------------------------------

    test("gf018e GF-018-E 6 late lines: one already archived is not added again; an unknown old one is added (then archived)", done(function()
        local ns = login()
        local GB = ns.GuildBank
        local g = GB.guildData()
        local t0 = now(ns)
        GB.merge(g.log, spread(t0, 250, 6 * H), t0, g) -- 62 days, 250 lines: all recent
        local old = { line("d", "舊甲", 4321, t0 - 120 * D), line("w", "舊乙", 99, t0 - 130 * D) }
        GB.merge(g.log, old, t0, g)
        eq((GB.archiveCount(g)), 2, "the two old lines archived (older than 90 days, past KEEP_MIN)")
        local parsed = GB.stats.parsed
        GB.resetCache()
        -- A member shares the same line, seen at another time (shifted, wider window).
        local b36 = ns.Share.b36
        local v = "1;" .. b36(5000) .. ";1;d," .. b36(t0 - 120 * D + 2 * H) .. "," .. b36(4 * D) .. "," .. b36(4321) .. ",舊甲"
            .. "/w," .. b36(t0 - 100 * D) .. "," .. b36(1800) .. "," .. b36(55) .. ",舊丙"
        offer(ns, B, v)
        wow.advance(1)
        eq((GB.archiveCount(g)), 3, "舊甲 matched in the archive (not twice); 舊丙 new and archived")
        eq(GB.stats.archMatched >= 1, true, "matched there")
        ok(GB.stats.parsed > parsed, "the month was read for it")
        -- Two equal lines from one member, one archived: the second is new (one to one).
        local t2 = t0 - 115 * D
        GB.merge(g.log, { line("r", "同", 10, t2) }, t0, g)
        local n0 = GB.archiveCount(g)
        GB.merge(g.log, { line("r", "同", 10, t2), line("r", "同", 10, t2) }, t0, g)
        eq((GB.archiveCount(g)), n0 + 1, "two equal lines need two kept ones")
        -- A new line (newer than the archive) never reads the archive.
        GB.resetCache()
        local p2 = GB.stats.parsed
        GB.merge(g.log, { line("d", "新", 1, t0 - H) }, t0, g)
        eq(GB.stats.parsed, p2, "no archive read for a new line")
    end))

    ---------------------------------------------------------------------------
    -- 7. Coverage and the 「可能有漏」 row
    ---------------------------------------------------------------------------

    local function fakeView(ns) -- GF-063-A: the first view of the page 公會銀行
        local view = ns.GuildBankUI.pageView("guildbank")
        local parent = CreateFrame("Frame", nil, UIParent)
        view.build(parent)
        return view, parent
    end

    test("gf018e GF-018-E 7 coverage: my reads, joined; a gap row between them; 部分紀錄 when lines are known inside; at most 50", done(function()
        local ns = login({ lines = { { "deposit", "測試甲", 100, 0, 0, 2, 0 }, { "withdraw", "測試乙", 50, 0, 0, 1, 0 } } })
        local GB = ns.GuildBank
        local g = GB.guildData()
        visit()
        local cov = GB.coverage(g)
        eq(#cov, 1, "one segment")
        ok(cov[1].t - cov[1].f > D and cov[1].t - cov[1].f < 2 * D + H, "from the oldest line to now")
        -- An hour later, overlapping: still one.
        wow.advance(H)
        G.lines = { { "deposit", "測試丙", 7, 0, 0, 0, 0 }, { "deposit", "測試甲", 100, 0, 0, 2, 1 } }
        visit()
        eq(#GB.coverage(g), 1, "joined")
        eq(GB.coverage(g)[1].r, 2, "two reads")
        -- Ten days later, only the last day: a gap.
        wow.advance(10 * D)
        G.lines = { { "repair", "測試丁", 30, 0, 0, 1, 0 } }
        visit()
        eq(#GB.coverage(g), 2, "two segments")
        local v = fakeView(ns)
        v.draw()
        local rows = GB.rows("all", "", nil)
        local gap
        for _, r in ipairs(rows) do if r.gap then gap = r end end
        ok(gap, "a gap row")
        ok(GB.gapText(gap):find("這段期間沒人打開公會銀行，可能有漏", 1, true), GB.gapText(gap))
        local onPage = false
        for _, r in ipairs(ns.GuildBankUI.shown()) do if r.gap and r.gap:find("可能有漏", 1, true) then onPage = true end end
        ok(onPage, "shown on the page")
        local _, real = GB.rows("all", "", nil)
        eq(real, #g.log, "共 N 筆 counts lines, not the gap row")
        -- A member's line inside the gap.
        local b36 = ns.Share.b36
        offer(ns, B, "1;" .. b36(5000) .. ";1;d," .. b36(now(ns) - 5 * D) .. "," .. b36(1800) .. "," .. b36(4444) .. ",測試乙")
        wow.advance(1)
        rows = GB.rows("all", "", nil)
        for _, r in ipairs(rows) do if r.gap then gap = r end end
        ok(GB.gapText(gap):find("只讀到部分紀錄", 1, true), "some lines known inside: " .. GB.gapText(gap))
        -- 60 separate reads: 50 segments kept, the oldest joined and marked.
        local ns2 = login()
        local g2 = ns2.GuildBank.guildData()
        local t = now(ns2)
        for i = 60, 1, -1 do ns2.GuildBank.addCoverage(g2, t - i * 3 * D, t - i * 3 * D + D) end
        local c2 = ns2.GuildBank.coverage(g2)
        eq(#c2, 50, "50 kept")
        ok(c2[1].m, "the oldest joined (lossy, marked)")
        ok(not c2[2].m, "the others not")
        ok(#g2.hist.cov < 1200, "one short string: " .. #g2.hist.cov)
    end))

    ---------------------------------------------------------------------------
    -- 8. Export
    ---------------------------------------------------------------------------

    -- Four months of detail (recent and archived) and one with only totals.
    local function exportData(ns)
        local GB = ns.GuildBank
        local g = GB.guildData()
        local t0 = now(ns)
        GB.merge(g.log, spread(t0, 1400, 2 * H, 9), t0, g) -- ~117 days: 1,000 recent, 400 archived
        local M = GB.monthOf(t0 - 430 * D)
        g.hist.mon[M] = GB.encodeTotals(GB.totalsOf({ line("d", "古", 9, GB.monthStart(M) + D) }), 3)
        GB.addCoverage(g, t0 - 10 * D, t0)
        return GB, g, t0
    end

    test("gf018e GF-018-E 8a export TSV / JSON: the columns, every JSON part valid, the ranges", done(function()
        local ns = login()
        local GB, g, t0 = exportData(ns)
        local E = ns.Export
        local cur = GB.monthOf(t0)
        -- 本月 (TSV).
        local r = runJob(ns, { format = "tsv", range = "month" })
        ok(r.parts and #r.parts >= 1, "parts")
        local expect = GB.monthRows(g, cur)
        eq(r.info.rows, #expect, "本月: this month's lines only")
        local head = r.parts[1]:match("^[^\n]*")
        eq(head, E.BANK_TSV_HEAD, "header")
        eq(select(2, head:gsub("\t", "")) + 1, 9, "9 columns")
        local seen = 0
        for _, part in ipairs(r.parts) do
            ok(#part <= E.BANK_PART_LIMIT, "part within the limit: " .. #part)
            local first = true
            for l in (part .. "\n"):gmatch("([^\n]*)\n") do
                if first then first = false else
                    seen = seen + 1
                    local f = {}
                    for x in (l .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = x end
                    eq(#f, 9, "9 fields")
                    ok(f[1]:match("^%d%d%d%d%-%d%d%-%d%d %d%d:%d%d$"), "time " .. f[1])
                    ok(f[2]:find("^前後 %d+ "), "error " .. f[2])
                    ok(GB.KIND_NAME.d == f[5] or f[5] ~= "", "kind")
                    ok(f[7]:match("^%d+$"), "copper " .. f[7])
                    ok(f[8]:find("銅", 1, true) or f[8]:find("銀", 1, true) or f[8]:find("金", 1, true), "coins " .. f[8])
                    ok(E.SOURCE_TEXT.read == f[9] or E.SOURCE_TEXT.shared == f[9] or E.SOURCE_TEXT.archive == f[9], "source " .. f[9])
                end
            end
        end
        eq(seen, #expect, "every line once")
        -- 全部明細 (JSON), small parts: every part a whole JSON document.
        local all = runJob(ns, { format = "json", range = "all", limit = 6000 })
        ok(#all.parts >= 5, "several parts: " .. #all.parts)
        local rows, lastAt = 0, 0
        for i, part in ipairs(all.parts) do
            ok(#part <= 6000, "part " .. i .. " within the limit: " .. #part)
            local j, why = jsonDecode(part)
            ok(j, "part " .. i .. " is valid JSON: " .. tostring(why))
            eq(j.schema, "gf.toolkit.export"); eq(j.v, 1); eq(j.kind, "guild.bankMoney"); eq(j.range, "all")
            eq(j.part, i, "part number"); eq(j.parts, #all.parts, "parts")
            ok(type(j.guild) == "string" and j.guild ~= "", "guild from the game")
            ok(type(j.coverage) == "table" and j.coverage[1] and j.coverage[1].from and j.coverage[1].to, "coverage in every part")
            for _, x in ipairs(j.rows) do
                rows = rows + 1
                ok(x.at >= lastAt, "oldest first")
                lastAt = x.at
                ok(x.kind and x.amount and x.atError and x.actorName and x.source, "keys")
                if x.kind == "depositSummary" then eq(x.actorName, "", "no name for 公會獎勵") end
            end
        end
        eq(rows, #g.log + GB.archiveCount(g), "全部明細: recent + archived (not the month with only totals)")
        -- 近三個月.
        local three = runJob(ns, { format = "tsv", range = "3m" })
        local ms = GB.monthStart(GB.prevMonth(GB.prevMonth(cur)))
        local n3 = 0
        for _, e in ipairs(g.log) do if e.t >= ms then n3 = n3 + 1 end end
        for M in pairs(g.hist.arch) do if GB.monthStart(M) >= ms then n3 = n3 + (g.hist.cnt[M] or 0) end end
        eq(three.info.rows, n3, "近三個月")
        -- 每月合計 (JSON): one row per month and name, a guild row per month; the gone month too.
        local mon = runJob(ns, { format = "json", range = "monthly" })
        local guildRows, gone = 0, false
        for _, part in ipairs(mon.parts) do
            local j = jsonDecode(part)
            eq(j.kind, "guild.bankMoney.monthly", "kind")
            for _, x in ipairs(j.rows) do
                if x.scope == "guild" then guildRows = guildRows + 1 end
                if x.detailKept == false then gone = true end
                ok(x.month and x.kinds and x.income and x.spend and x.net and x.coveredDays, "keys")
            end
        end
        local withLines = 0
        for _, M in ipairs(GB.months(g)) do if GB.monthTotals(g, M).n > 0 then withLines = withLines + 1 end end
        eq(guildRows, withLines, "one guild row per month that has lines")
        ok(gone, "the month with only totals is in it")
        local tsvMon = runJob(ns, { format = "tsv", range = "monthly" })
        eq(tsvMon.parts[1]:match("^[^\n]*"), E.MONTHLY_TSV_HEAD, "monthly header")
        ok(tsvMon.parts[1]:find("（公會整體）", 1, true), "the guild row")
    end))

    test("gf018e GF-018-E 8b export: built over frames (300 lines a step), never in combat, a newer one stops the older", done(function()
        local ns = login()
        local GB, g = exportData(ns)
        local E = ns.Export
        local res = {}
        local steps0 = E.stats.steps
        local job = E.startBank({ format = "tsv", range = "all" }, function(parts, info) res.parts, res.info = parts, info end)
        eq(res.parts, nil, "nothing done at once")
        eq(E.stats.steps, steps0, "no step before the next frame")
        local n = 0
        while job.step() do n = n + 1 end
        local months = #E.bankMonths("all", g, now(ns))
        eq(res.info.rows, 1400, "1,400 lines")
        eq(n + 1, months + math.ceil(1400 / E.BATCH), "one month a step, then 300 lines a step: " .. (n + 1))
        -- Combat while building: stopped, said.
        local r2 = {}
        local j2 = E.startBank({ format = "json", range = "all" }, function(parts, why) r2.parts, r2.why = parts, why end)
        j2.step()
        wow.enterCombat()
        eq(j2.step(), false, "stops")
        eq(r2.parts, nil); eq(r2.why, "combat", "why")
        -- Started in combat: refused at once.
        local r3 = {}
        E.startBank({ format = "json", range = "month" }, function(parts, why) r3.why = why end)
        eq(r3.why, "combat", "not in combat")
        wow.leaveCombat()
        -- A newer export stops an older one.
        local r4, r5 = {}, {}
        local j4 = E.startBank({ range = "all" }, function(p) r4.p = p end)
        E.startBank({ range = "month" }, function(p) r5.p = p end)
        eq(j4.step(), false, "the older one stops")
        wow.advance(1)
        eq(r4.p, nil, "never finishes"); ok(r5.p, "the newer one does")
    end))

    test("gf018e GF-018-E 8c part edges: rows never split, each part at the limit or under, parts in order, the same rows as one part", done(function()
        local ns = login()
        local GB = exportData(ns)
        local E = ns.Export
        local one = runJob(ns, { format = "tsv", range = "all", limit = 10000000 })
        eq(#one.parts, 1, "one big part")
        local allRows = {}
        for l in one.parts[1]:gmatch("\n([^\n]*)") do allRows[#allRows + 1] = l end
        for _, limit in ipairs({ 400, 1000, 14500 }) do
            local r = runJob(ns, { format = "tsv", range = "all", limit = limit })
            local back = {}
            for _, part in ipairs(r.parts) do
                ok(#part <= limit, limit .. ": part " .. #part)
                for l in part:gmatch("\n([^\n]*)") do back[#back + 1] = l end
            end
            eq(#back, #allRows, limit .. ": the same lines")
            for i = 1, #back, 97 do eq(back[i], allRows[i], limit .. ": line " .. i .. " in order") end
            local rj = runJob(ns, { format = "json", range = "all", limit = limit < 1000 and 1000 or limit })
            local n = 0
            for _, part in ipairs(rj.parts) do local j = jsonDecode(part); ok(j, "valid"); n = n + #j.rows end
            eq(n, #allRows, "JSON: the same count")
        end
        -- Nothing in range: one part with the header only, and the page says so.
        local ns2 = login()
        local r = runJob(ns2, { format = "json", range = "month" })
        eq(r.info.rows, 0, "no lines")
        ok(jsonDecode(r.parts[1]), "still valid JSON")
        eq(E.BANK_PART_LIMIT, 14500, "the part size stays 14,500 until tried in game")
    end))

    test("gf018e GF-018-E 9 the roster's export unchanged (words, title, parts) after a guild bank export used the window", done(function()
        local ns = login()
        exportData(ns)
        local U = ns.UI
        local s = ns.Roster.current()
        ok(s, "a roster")
        U.startExport("tsv")
        local w = _G.GreenFangToolkit_ExportWindow
        eq(w.TitleText:GetText(), "綠皮冒險工具箱｜報告匯出", "title")
        local st = U.exportState()
        local expect = ns.Export.tsvParts(s)
        eq(#st.parts, #expect); eq(st.parts[1], expect[1], "the roster's TSV")
        local texts = {}
        for _, o in ipairs(wow.allObjects()) do if o._parent == w and o._kind == "FontString" and o._text then texts[#texts + 1] = o._text end end
        local all = table.concat(texts, "\n")
        ok(all:find("點「全選內容」，按 Ctrl+C 複製；JSON 每段都是有效 JSON，網站匯入時按 part 合併。", 1, true), "instruction")
        ok(all:find("TSV（供試算表使用）｜公會：", 1, true) and all:find("（本機）", 1, true), "info line")
        -- The guild bank export in the same window, then the roster again: its words back.
        local B2 = ns.GuildBankUI
        B2.openExport()
        B2.c.format, B2.c.range = "json", "all"
        B2.runExport()
        wow.advance(2)
        eq(w.TitleText:GetText(), "綠皮冒險工具箱｜公會銀行收支匯出", "the bank's title")
        ok(jsonDecode(U.exportState().parts[1]), "the bank's JSON")
        U.startExport("json")
        eq(w.TitleText:GetText(), "綠皮冒險工具箱｜報告匯出", "the roster's title again")
        eq(U.exportState().parts[1], ns.Export.jsonParts(s)[1], "the roster's JSON")
        texts = {}
        for _, o in ipairs(wow.allObjects()) do if o._parent == w and o._kind == "FontString" and o._text then texts[#texts + 1] = o._text end end
        all = table.concat(texts, "\n")
        ok(all:find("網站匯入時按 part 合併", 1, true) and all:find("JSON（供網站匯入）｜公會：", 1, true), "the roster's words again")
    end))

    test("gf018e GF-018-E 10 no GF Sync: one plain line in 同步與診斷; nothing queued for upload, no new share group", done(function()
        local ns = login()
        local GB = ns.GuildBank
        exportData(ns)
        eq(GB.storageText(), GB.STORE_TEXT.none, "no GF Sync: kept here, 匯出 to keep")
        ok(GB.STORE_TEXT.none:find("沒有 GF Sync", 1, true) and GB.STORE_TEXT.none:find("匯出", 1, true), "the words")
        ns.Diag.open()
        local found = false
        for _, o in ipairs(wow.allObjects()) do if o._text and tostring(o._text):find(GB.STORE_TEXT.none, 1, true) then found = true end end
        ok(found, "on the 同步與診斷 page")
        GreenFangToolkit_Inbox = "x"
        eq(GB.storageText(), GB.STORE_TEXT.sync, "with GF Sync: not uploaded yet")
        GreenFangToolkit_Inbox = nil
        local db = wow.logout().GreenFangToolkitDB
        for _, e in ipairs(db.sync and db.sync.outbox or {}) do
            ok(not tostring(e.kind):find("bank", 1, true), "no bank entry in the outbox: " .. tostring(e.kind))
        end
        eq(db.guildBank.upload, nil, "no upload queue")
        for _, file in ipairs({ "GuildBank.lua", "GuildBankUI.lua", "Export.lua" }) do
            local f = assert(io.open(ADDON_DIR .. "/" .. file, "r"))
            local src = f:read("*a")
            f:close()
            ok(not src:find("outbox", 1, true) and not src:find("eventID", 1, true), file .. ": no upload, no event IDs")
            local _, groups = src:gsub("registerGroup", "")
            ok(groups <= 1, file .. ": no new share group")
        end
        ok(ns.Share.isLocalGroup("GB"), "GB as before")
    end))

    ---------------------------------------------------------------------------
    -- 11. Sizes and times: a 1,000-member guild, a year at 150 lines a day
    ---------------------------------------------------------------------------

    test("gf018e GF-018-E 11 performance: 1,000 members, a year of 150 lines a day: save values, bytes, login and logout", done(function()
        local roster = bigRoster(1000)
        local ns = login({ roster = roster })
        local GB = ns.GuildBank
        local g = GB.guildData()
        local t0 = now(ns)
        local start = t0 - 365 * D
        local names = {}
        for i = 1, 300 do names[i] = "會友名字" .. i end
        local c0 = os.clock()
        local total = 0
        for day = 0, 364 do
            local dayEnd = start + (day + 1) * D
            local lines = {}
            for j = 1, 150 do
                local k = KINDS[(j % #KINDS) + 1]
                lines[#lines + 1] = line(k, k == "s" and "" or names[((day * 150 + j) % 300) + 1], 100 + (j * 37) % 90000,
                    dayEnd - j * 500, H / 2)
            end
            total = total + #lines
            GB.merge(g.log, lines, dayEnd, g)
            if day % 30 == 29 then GB.purge(g) end
        end
        GB.purge(g)
        local buildMs = (os.clock() - c0) * 1000
        local archived, months = GB.archiveCount(g)
        ok(archived <= GB.ARCHIVE_MAX, "archive within its limit: " .. archived)
        eq(#g.log, 1000, "recent 1,000")
        local frozen = 0
        for _ in pairs(g.hist.mon) do frozen = frozen + 1 end
        -- What the save holds with and without the history.
        local db = wow.logout().GreenFangToolkitDB
        local function measure(d)
            local sv = wow.serializeSV("GreenFangToolkitDB", d)
            local c1 = os.clock()
            local chunk = assert(loadstring(sv))
            chunk()
            local parseMs = (os.clock() - c1) * 1000
            return #sv, luaValues(d), parseMs, sv
        end
        local without = copy(db)
        for _, gg in pairs(without.guildBank.guilds) do gg.hist = nil end
        local bytesA, valuesA, parseA = measure(without)
        local bytesB, valuesB, parseB, sv = measure(db)
        local gbValues = luaValues(db.guildBank)
        local histValues = valuesB - valuesA
        ok(histValues < 200, "the history adds few values: " .. histValues)
        -- Login with each save (load + PLAYER_LOGIN + the startup timers), then logout.
        local function cycle(d)
            wow.reset({ roster = roster })
            installBank()
            local data = copy(d)
            collectgarbage("collect")
            local c1 = os.clock()
            local ns2 = wow.loadAddon(ADDON_DIR, { GreenFangToolkitDB = data })
            wow.fire("PLAYER_LOGIN")
            wow.fire("PLAYER_ENTERING_WORLD")
            local loginMs = (os.clock() - c1) * 1000
            local parsed = ns2.GuildBank.stats.parsed
            c1 = os.clock()
            local out = wow.logout()
            wow.serializeSV("GreenFangToolkitDB", out.GreenFangToolkitDB)
            local logoutMs = (os.clock() - c1) * 1000
            return loginMs, logoutMs, parsed
        end
        local loginA, logoutA = cycle(without)
        local loginB, logoutB, parsedAtLogin = cycle(db)
        eq(parsedAtLogin, 0, "no archive string parsed at login")
        -- Opening one archived month on the page, and an export of every line.
        local ns3 = login({ roster = roster, saved = { GreenFangToolkitDB = copy(db) } })
        local g3 = ns3.GuildBank.guildData()
        local Ms = {}
        for M in pairs(g3.hist.arch) do Ms[#Ms + 1] = M end
        table.sort(Ms)
        local c2 = os.clock()
        local rows = ns3.GuildBank.rows("all", "", Ms[1])
        local monthMs = (os.clock() - c2) * 1000
        ok(#rows > 0, "a month's lines")
        local steps0 = ns3.Export.stats.steps
        c2 = os.clock()
        local ex = runJob(ns3, { format = "json", range = "all" })
        local exportMs = (os.clock() - c2) * 1000
        local steps = ns3.Export.stats.steps - steps0
        ok(ex.parts and #ex.parts > 0, "exported")
        say(string.format("     GF-018-E 1,000 members, 365 days x 150 = %d lines: recent %d, archived %d (%d months), totals only %d months; built in %.0f ms",
            total, #g.log, archived, months, frozen, buildMs))
        say(string.format("     GF-018-E save: without history %d bytes / %d values; with %d bytes / %d values (+%d bytes, +%d values); guildBank %d values",
            bytesA, valuesA, bytesB, valuesB, bytesB - bytesA, histValues, gbValues))
        say(string.format("     GF-018-E parse of the saved file (loadstring): %.1f ms without, %.1f ms with", parseA, parseB))
        say(string.format("     GF-018-E login (load + PLAYER_LOGIN): %.1f ms without, %.1f ms with; logout + write: %.1f ms without, %.1f ms with",
            loginA, loginB, logoutA, logoutB))
        say(string.format("     GF-018-E one archived month on the page: %.1f ms (%d rows); export of every line (JSON): %.0f ms in %d steps (one a frame, %.1f ms a step), %d parts",
            monthMs, #rows, exportMs, steps, exportMs / math.max(1, steps), #ex.parts))
        T.GF018E_PERF = { lines = total, archived = archived, bytesA = bytesA, bytesB = bytesB, valuesA = valuesA, valuesB = valuesB,
            parseA = parseA, parseB = parseB, loginA = loginA, loginB = loginB, logoutA = logoutA, logoutB = logoutB }
        ok(#sv < 8 * 1024 * 1024, "the save under 8 MB")
    end))

    ---------------------------------------------------------------------------
    -- 12. Old saves: upgrade from 0.16.37, read back by 0.16.37
    ---------------------------------------------------------------------------

    local OLD_DIR = T.ROOT .. "/tests/addon/old_0.16.37"
    local function loadOld(savedDB)
        local real = loadfile
        -- GF-026-A: this version's Core says "guild" where 0.16.37's said
        -- "target" (the test character is in 綠皮, where both mean the same);
        -- the old file is read with that one word changed, nothing else.
        local function oldBank(path)
            local fh = assert(io.open(path, "rb")); local src = fh:read("*a"); fh:close()
            src = src:gsub('guildState%(%)%s*([=~]=)%s*"target"', 'guildState() %1 "guild"')
            src = src:gsub('st ([=~]=) "target"', 'st %1 "guild"')
            return loadstring(src, "@" .. path)
        end
        loadfile = function(path, ...)
            if type(path) == "string" and path:find("/GreenFangToolkit/GuildBank.lua", 1, true) then return oldBank(OLD_DIR .. "/GuildBank.lua") end
            if type(path) == "string" and path:find("/GreenFangToolkit/GuildBankUI.lua", 1, true) then return real(OLD_DIR .. "/GuildBankUI.lua") end
            -- GF-049-A: 0.16.37 has no 感謝名單 (it is built on this version's GuildBank.lua).
            if type(path) == "string" and path:find("/GreenFangToolkit/GuildThanks", 1, true) then return function() end end
            return real(path, ...)
        end
        local okLoad, ns = pcall(function()
            wow.reset({})
            installBank({ lines = { { "deposit", "測試甲", 50000, 0, 0, 0, 2 } } })
            local n = wow.loadAddon(ADDON_DIR, { GreenFangToolkitDB = savedDB })
            wow.fire("PLAYER_LOGIN"); wow.fire("PLAYER_ENTERING_WORLD"); wow.advance(70)
            return n
        end)
        loadfile = real
        if not okLoad then error(ns, 0) end
        return ns
    end

    test("gf018e GF-018-E 12 old saves: 0.16.37's log works on upgrade (nothing moved at login); 0.16.37 reads this version's save", done(function()
        -- An old save: 0.16.37 wrote it (the log only).
        local old = loadOld(nil)
        ok(old.GuildBank.KEEP_MAX and not old.GuildBank.ARCHIVE_MAX, "the old GuildBank.lua is loaded")
        local og = old.GuildBank.guildData()
        old.GuildBank.merge(og.log, spread(now(old), 900, 3 * H), now(old))
        visit()
        local oldDB = wow.logout().GreenFangToolkitDB
        local n0 = #oldDB.guildBank.guilds[next(oldDB.guildBank.guilds)].log
        -- This version reads it: same lines, nothing archived or parsed at login.
        removeBank()
        local ns = login({ saved = { GreenFangToolkitDB = copy(oldDB) } })
        local g = ns.GuildBank.guildData()
        eq(#g.log, n0, "every old line there")
        eq(g.hist, nil, "nothing moved at login")
        eq(ns.GuildBank.stats.parsed, 0, "nothing parsed")
        ok(#ns.GuildBank.rows("all", "") > 0, "the page's rows")
        -- Now it grows a history.
        ns.GuildBank.merge(g.log, spread(now(ns) - 80 * D, 600, 6 * H), now(ns), g)
        ok(ns.GuildBank.archiveCount(g) > 0, "archived")
        ns.GuildBank.addCoverage(g, now(ns) - D, now(ns))
        g.hist.mon["2024-01"] = ns.GuildBank.encodeTotals(ns.GuildBank.totalsOf({ line("d", "甲", 1, 1704100000) }), 1)
        g.hist.warned = "2026-01"
        local newDB = wow.logout().GreenFangToolkitDB
        local histCopy = copy(newDB.guildBank.guilds[next(newDB.guildBank.guilds)].hist)
        -- 0.16.37 again on this save: no error, its page and merge work, the history left as it was.
        removeBank()
        local back = loadOld(copy(newDB))
        local bg = back.GuildBank.guildData()
        ok(#bg.log > 0, "the old version reads the log")
        eq(back.GuildBank.status().state, "ok", "its status")
        ok(#back.GuildBank.rows("all", "") > 0, "its rows")
        local views = {}
        back.BankUI.addView = function(v) views[#views + 1] = v end
        back.GuildBankUI.register()
        local parent = CreateFrame("Frame", nil, UIParent)
        views[1].build(parent); views[1].draw()
        ok(#back.GuildBankUI.shown() > 0, "its page draws")
        visit()
        ok(back.GuildBank.diagText():find("本機收支", 1, true), "its diag")
        local afterOld = wow.logout().GreenFangToolkitDB
        local h2 = afterOld.guildBank.guilds[next(afterOld.guildBank.guilds)].hist
        ok(h2 and h2.cov == histCopy.cov and h2.mon["2024-01"] == histCopy.mon["2024-01"], "0.16.37 leaves the history alone")
        -- And this version once more: the history still there.
        removeBank()
        local again = login({ saved = { GreenFangToolkitDB = afterOld } })
        local ga = again.GuildBank.guildData()
        ok(again.GuildBank.archiveCount(ga) > 0 and again.GuildBank.frozen(ga, "2024-01"), "kept through the downgrade")
    end))

    ---------------------------------------------------------------------------
    -- 13. The page: 月份, archived months, totals rows, filters, layout
    ---------------------------------------------------------------------------

    local LONG_NAME = "長長長長長長長長長長長長" -- 12 characters, a game name's longest
    local function fullPage(ns, opts)
        opts = opts or {}
        local GB = ns.GuildBank
        local g = GB.guildData()
        local t0 = now(ns)
        local lines = {}
        for i = 1, 400 do
            local k = KINDS[(i % #KINDS) + 1]
            lines[#lines + 1] = line(k, k == "s" and "" or (i % 3 == 0 and LONG_NAME or "會友" .. (i % 9)),
                i == 1 and 99999999999 or 100 + i * 991, t0 - i * 9 * H, i % 5 == 0 and 3 * D or H / 2)
        end
        GB.merge(g.log, lines, t0, g)
        g.hist.mon[GB.monthOf(t0 - 430 * D)] = GB.encodeTotals(GB.totalsOf({ line("d", LONG_NAME, 99999999999, t0 - 430 * D),
            line("r", "會友1", 50, t0 - 430 * D), line("s", "", 7, t0 - 430 * D) }), 0)
        local M = GB.monthOf(t0 - 3 * 365 * D)
        if not g.hist.arch[M] then g.hist.arch[M] = GB.encodeLine(line("d", "甲", 1, GB.monthStart(M) + D)); g.hist.cnt[M] = 1 end
        -- The archive about 95% of a (test) cap, so the warning line shows.
        GB.ARCHIVE_MAX = math.ceil(GB.archiveCount(g) / 0.95)
        GB.addCoverage(g, t0 - 3 * D, t0); GB.addCoverage(g, t0 - 20 * D, t0 - 10 * D)
        G.money = 99999999999
        visit()
        ns.Framework.open("guildbank") -- GF-063-A: its own page
        ns.GuildBankUI.setView("guildbank")
        local p = ns.Framework.panel("guildbank")
        p._gfTheme = ns.Theme.FONT.button
        return p, GB, g
    end

    test("gf018e GF-018-E 13a page: 月份 lists every month; a month shows its lines and totals; filters and search work on it; only-totals rows", done(function()
        local ns = login()
        local p, GB, g = fullPage(ns)
        local U = ns.GuildBankUI
        local c = U.c
        U.draw()
        local items = c.monthDrop.items
        eq(items[1].value, "recent", "近期紀錄 first"); eq(items[1].text, "近期紀錄")
        eq(#items - 1, #GB.months(g), "every month")
        ok(items[2].value > items[#items].value, "newest first")
        -- An archived month.
        local M
        for x in pairs(g.hist.arch) do if not M or x > M then M = x end end
        ok(c.monthDrop.choose(M), "picked by the drop-down")
        eq(c.month, M, "the month")
        local tot = GB.monthTotals(g, M)
        ok(c.sum7:GetText():find(GB.monthText(M), 1, true), "its total line: " .. c.sum7:GetText())
        ok(c.sum30:GetText():find(string.format("這個月共 %d 筆", tot.n), 1, true), c.sum30:GetText())
        local all = select(2, GB.rows("all", "", M))
        eq(all, tot.n, "its lines")
        ok(c.count:GetText():find(tostring(all), 1, true), "共 N 筆")
        ok(U.shown()[1].ago:find("^%d%d/%d%d %d%d:%d%d"), "a date, not 「約 N 天前」: " .. U.shown()[1].ago)
        U.setKind("out")
        for _, r in ipairs(U.shown()) do if not r.gap then ok(r.kind:find("支出", 1, true), "支出 only") end end
        U.setKind("all")
        U.setSearch(LONG_NAME)
        for _, r in ipairs(U.shown()) do if not r.gap then eq(r.name, LONG_NAME, "by name") end end
        U.setSearch("")
        -- A month with only totals.
        local F
        for x in pairs(g.hist.mon) do F = x end
        U.setMonth(F)
        ok(c.sum30:GetText():find("只剩每月合計", 1, true), c.sum30:GetText())
        local shownRows = U.shown()
        eq(#shownRows, 3, "one row per name and kind, and the guild's own")
        for _, r in ipairs(shownRows) do ok(r.ago:find("每月合計 %d+ 次"), "每月合計 N 次: " .. r.ago) end
        U.setKind("in")
        eq(#U.shown(), 2, "存入 on totals rows")
        U.setSearch("會友1"); U.setKind("all")
        eq(#U.shown(), 1, "search on totals rows")
        U.setSearch("")
        -- Back to 近期紀錄.
        c.monthDrop.choose("recent")
        eq(c.month, nil, "recent")
        ok(c.sum7:GetText():find("最近 7 天", 1, true), "the 7-day line again")
        -- The warning line.
        ok(c.warn:GetText():find("會先變成每月合計", 1, true) and c.warn:GetText():find("右上角「匯出」", 1, true), "warn: " .. c.warn:GetText())
        -- The notice's sentence fits a notice (120 bytes), also for a range of months across a year.
        for _, info in ipairs({ { months = { "2025-11" }, n = 39999 }, { months = { "2025-10", "2025-11" }, n = 39999 },
            { months = { "2024-12", "2025-01" }, n = 39999 } }) do
            local s = GB.warnText(info)
            ok(#s <= ns.Notify.TEXT_MAX and s:find("的明細會先變成每月合計，要留請先匯出。", 1, true), #s .. " bytes: " .. s)
        end
        local keepMax = GB.ARCHIVE_MAX
        GB.ARCHIVE_MAX = 40000
        eq(GB.warnText({ months = { "2025-11" }, n = 12 }), "公會銀行收支快滿 4 萬筆：2025 年 11 月的明細會先變成每月合計，要留請先匯出。", "the words")
        eq(GB.warnText({ months = { "2025-10", "2025-11" }, n = 12 }), "公會銀行收支快滿 4 萬筆：2025 年 10～11 月的明細會先變成每月合計，要留請先匯出。", "a range")
        GB.ARCHIVE_MAX = 12345
        ok(GB.warnText({ months = { "2025-11" }, n = 1 }):find("快滿 12,345 筆：", 1, true), "the number comes from ARCHIVE_MAX")
        GB.ARCHIVE_MAX = keepMax
        -- No guild: the new parts hide too.
        local frames = #wow.state.frames
        for _ = 1, 3 do U.setMonth(M); U.setMonth(nil) end
        eq(#wow.state.frames, frames, "switching months makes no frame")
    end))

    test("gf018e GF-018-E 13b layout: the page full (longest amount, longest names, 月份 open, a gap row), 匯出 and its window: no overlap, nothing cut, every button takes its click", done(function()
        local K = GFTESTL_KIT
        ok(K, "GF-TEST-L checks loaded")
        local ns = login()
        local p, GB, g = fullPage(ns)
        local U = ns.GuildBankUI
        local c = U.c
        U.draw()
        -- (GF-017's 收支 column was 92 px and cut 「支出：買分頁領出」; 132 px now.)
        local function knownFit(list) return list end
        -- On 臨時黑箱 before this change too (BankUI, not this page): the step
        -- line's right-aligned box reaches the 公會銀行 tab (as gf012e_tests.lua lists).
        local function knownLay(list)
            local out = {}
            for _, x in ipairs(list) do
                if x:find("Button「公會銀行」", 1, true) and (x:find("第 1 步", 1, true) or x:find("你正在分享", 1, true)) then
                    say("     KNOWN " .. x)
                else
                    out[#out + 1] = x
                end
            end
            return out
        end
        local function check(root, what, min)
            local lay, n = K.layoutProblems(root)
            eq(table.concat(knownLay(lay), " | "), "", what .. ": layout")
            ok(n >= (min or 5), what .. ": parts measured " .. n)
            eq(table.concat(knownFit(K.fitProblems(root)), " | "), "", what .. ": fit")
            local hits, m = K.hitProblems(root)
            eq(table.concat(hits, " | "), "", what .. ": mouse")
            return m
        end
        -- The full recent list with a gap row on screen.
        local hasGap = false
        for _, r in ipairs(U.shown()) do if r.gap then hasGap = true end end
        if not hasGap then U.scroll(-3) end
        check(p, "近期紀錄", 20)
        -- An archived month, and one with only totals.
        local M
        for x in pairs(g.hist.arch) do if not M or x > M then M = x end end
        U.setMonth(M); check(p, "month " .. M, 20)
        local F
        for x in pairs(g.hist.mon) do F = x end
        U.setMonth(F); check(p, "totals month", 10)
        U.setMonth(nil)
        -- New controls: clicked where they are; 2-4 characters; inside the page.
        local function center(o) local r = K.rectOf(o); return (r.l + r.r) / 2, (r.t + r.b) / 2 end
        eq(K.hitAt(center(c.export)), c.export, "匯出 takes its click")
        eq(K.hitAt(center(c.monthDrop)), c.monthDrop, "月份 takes its click")
        eq(c.export:GetText(), "匯出", "匯出: 2 characters")
        local pr, er = K.rectOf(c.root), K.rectOf(c.export)
        ok(er.r <= pr.r and er.t <= pr.t, "匯出 inside the page")
        -- The drop-down open: its rows take their clicks; the longest month text fits.
        c.monthDrop.open()
        for _, r in ipairs(c.monthDrop.list.rows) do
            if r:IsShown() then eq(K.hitAt(center(r)), r, "month row " .. tostring(r.item and r.item.text)) end
        end
        eq(table.concat(K.fitProblems(c.monthDrop.list), " | "), "", "month list: nothing cut")
        c.monthDrop.close()
        -- The 匯出 window.
        local f = U.openExport()
        local m = check(f, "匯出 window", 8)
        ok(m >= 7, "its buttons pressed: " .. m)
        for _, b in ipairs(U.ex.formats) do ok(ns.Widgets.chars(b:GetText()) <= 4, "format " .. b:GetText()) end
        for _, b in ipairs(U.ex.ranges) do
            local n = ns.Widgets.chars(b:GetText())
            ok(n >= 2 and n <= 4, "range 2-4 characters: " .. b:GetText())
            eq(K.hitAt(center(b)) == b or b._enabled == false, true, "range takes its click " .. b:GetText())
        end
        ok(ns.Widgets.chars(U.ex.start:GetText()) <= 4, "開始匯出: 4 characters")
        -- While it works: the status line with the largest numbers, still nothing cut.
        U.ex.status:SetText(string.format(U.EXPORT_TEXT.working, 40000, 40000))
        eq(table.concat(K.fitProblems(f), " | "), "", "status at its longest")
        U.ex.status:SetText(U.EXPORT_TEXT.stopped)
        eq(table.concat(K.fitProblems(f), " | "), "", "the longest status sentence")
        f:Hide()
    end))

    test("gf018e GF-018-E 13c page flow: 匯出 → 開始匯出 → the parts in the export window; combat said; closing stops a running one", done(function()
        local ns = login()
        fullPage(ns)
        local U = ns.GuildBankUI
        local f = U.openExport()
        wow.click(U.ex.formats[2])
        eq(U.c.format, "json", "JSON picked")
        wow.click(U.ex.ranges[3])
        eq(U.c.range, "all", "全部明細 picked")
        eq(U.ex.ranges[3]._enabled, false, "the picked one marked")
        wow.enterCombat()
        wow.click(U.ex.start)
        eq(U.ex.status:GetText(), U.EXPORT_TEXT.combat, "not in combat")
        wow.leaveCombat()
        wow.click(U.ex.start)
        eq(U.ex.start._enabled, false, "busy")
        ok(U.ex.status:GetText():find("整理中", 1, true), "status: " .. U.ex.status:GetText())
        wow.advance(3)
        ok(not f:IsShown(), "the small window closes")
        local w = _G.GreenFangToolkit_ExportWindow
        ok(w and w:IsShown(), "the export window")
        local st = ns.UI.exportState()
        ok(#st.parts >= 1 and jsonDecode(st.parts[1]), "valid JSON parts")
        -- Closing while it works stops it.
        U.openExport()
        wow.click(U.ex.start)
        U.ex.frame:Hide()
        local before = ns.Export.stats.jobs
        wow.advance(3)
        ok(U.ex.start._enabled ~= false, "ready again")
        eq(ns.Export.stats.jobs, before, "no new job")
        -- Help words for the new parts.
        ok(ns.Help.TEXT.gb_export and ns.Help.TEXT.gb_month and ns.Help.TEXT.gb_warn, "說明")
    end))
end
