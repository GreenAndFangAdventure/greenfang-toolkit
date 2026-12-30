-- GF-053-C: 龍火護符, who may mark others by guild rank (owner 2026-12-27
-- 「由會長選哪個公會階級以上可以標記」). The guild master picks a rank from
-- the roster (ATS); members at that rank or above, on the roster now, may
-- mark others. Default: only the guild master and the 審核幹部 (0.16.65).
-- Offline only (made-up names, ranks and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D, E, F = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E", "0000-0000000F"

    local function member(name, a, level, rank, online)
        return { name = wow.serverName(name .. "-測試伺服器", "測試伺服器"), rank = rank or "會員", level = level, class = "戰士",
            classToken = "WARRIOR", zone = "奧格瑪", online = online ~= false, guid = "Player-" .. a }
    end
    -- B guild master (index 0); A (me), C, E, F 會員 (2); D 新進 (3). leaderMe: A and B swap.
    local function roster(leaderMe)
        local r = wow.defaultRoster()
        r[#r + 1] = member("測試戊", E, 60)
        r[#r + 1] = member("測試己", F, 60, "會員", false)
        if leaderMe then r[1].rank, r[2].rank = "會長", "會員" end
        return r
    end
    local function removeGame() C_Item, C_QuestLog, IsGuildLeader = nil, nil, nil end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end
    local function login(opts)
        opts = opts or {}
        wow.reset({ roster = opts.roster or roster(opts.leader) })
        C_Item = { GetItemCount = function() return nil end, RequestLoadItemDataByID = function() end }
        C_QuestLog = { IsQuestFlaggedCompleted = function() return nil end }
        local leader = opts.leader == true
        IsGuildLeader = function() return leader end
        local ns = wow.login(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
        wow.advance(25)
        ns.Bank.invalidate()
        return ns, function(on) leader = on end
    end
    local function T0() return math.floor(wow.state.now) end
    local function offer(ns, a, g, v, t)
        local r = ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a)
        wow.advance(0.3)
        return r
    end
    local function marks(ns, list) return assert(ns.Attune.encodeMarks(list)) end
    local function st(ns, a) return ns.Attune.stateOf(a) end
    local function ats(ns, leader, rank, name, epoch)
        return assert(ns.AttuneRank.encode({ epoch = epoch or T0(), leader = leader, rank = rank, name = name }))
    end
    local function sentWith(g)
        local n = 0
        for _, s in ipairs(wow.state.sent) do if s.prefix == "GFTKS" and s.msg:find("~" .. g .. "~", 1, true) then n = n + 1 end end
        return n
    end
    local function row(a)
        for _, m in ipairs(wow.state.roster) do if m.guid == "Player-" .. a then return m end end
    end
    -- Set rank names / indexes ({ [a] = { name, index } }) and read the roster again.
    local function ranks(ns, map)
        for a, x in pairs(map) do
            local m = row(a)
            m.rank, m.rankIndex = x[1], x[2]
        end
        ns.Roster.collect()
        ns.Bank.invalidate()
    end
    local function setOfficers(ns, entries, t)
        t = t or T0()
        local d = { epoch = t, leader = B, entries = {} }
        for _, e in ipairs(entries) do d.entries[#d.entries + 1] = { a = e[1], enabled = e[2] ~= false, epoch = e[3] or t } end
        return offer(ns, B, "KO", assert(ns.Bank.encodeOfficers(d)), t)
    end
    -- E (會員) marks C 有, D (新進) marks F 沒有.
    local function someMarks(ns, t)
        t = t or T0() - 100
        offer(ns, E, "ATM", marks(ns, { { a = C, g = "o", s = "y", t = t } }))
        offer(ns, D, "ATM", marks(ns, { { a = F, g = "o", s = "n", t = t } }))
    end

    test("GF-053-C 1 ATS codec: default and a rank round-trip; malformed, future, too long are refused; rank names cleaned", done(function()
        local ns = login()
        local R = ns.AttuneRank
        local d = R.decode(ats(ns, B, nil))
        eq(d.rank, nil, "the default")
        eq(d.leader, B, "the leader field")
        d = R.decode(ats(ns, B, 2, "精英　團員"))
        eq(d.rank .. "/" .. d.name, "2/精英　團員", "a rank with a full-width space")
        eq(R.encode({ epoch = T0(), leader = B, rank = 0, name = "x" }), nil, "rank 0 is the guild master alone: not a pick")
        eq(R.encode({ epoch = T0(), leader = B, rank = 21, name = "x" }), nil, "past 20")
        eq(R.encode({ epoch = T0(), leader = B, rank = 2, name = "" }), nil, "a rank needs its name")
        local ep = ns.Share.b36(T0())
        eq(R.decode("1;" .. ep .. ";" .. B .. ";-;名字"), nil, "a name on the default")
        eq(R.decode("1;" .. ep .. ";" .. B .. ";2;a;b"), nil, "a separator in the name")
        eq(R.decode("1;" .. ep .. ";" .. B .. ";02;團員"), nil, "a leading zero")
        eq(R.decode("2;" .. ep .. ";" .. B .. ";-;"), nil, "another format")
        eq(R.decode("1;" .. ns.Share.b36(T0() + 1000) .. ";" .. B .. ";-;"), nil, "from the future")
        eq(R.decode("1;" .. ep .. ";" .. B .. ";2;" .. string.rep("名", 40)), nil, "a name longer than the wire takes")
        eq(R.cleanName("  團員;一,二~三|四\\五\1  "), "團員一二三四五", "separators, control characters and end spaces go")
        eq(R.cleanName("精英　團員\127"), "精英　團員", "UTF-8 bytes stay (the full-width space too)")
        local long = R.cleanName(string.rep("名", 20) .. "x")
        eq(#long, 48, "cut at 48 bytes")
        eq(long, string.rep("名", 16), "on a character boundary")
        eq(#R.cleanName("x" .. string.rep("名", 20)), 46, "a cut never splits a character")
        ok(ns.Share.isLocalGroup("ATS"), "local: GF Sync leaves it out")
        ok(ns.Share.isQuick("ATS"), "quick")
    end))

    test("GF-053-C 2 the default: only the guild master and 審核幹部 mark others; a member may mark themselves", done(function()
        local ns = login()
        someMarks(ns)
        eq(st(ns, C).state, "unknown", "E (a member) marking C: not used")
        eq(st(ns, F).state, "unknown", "D marking F: not used")
        eq(ns.AttuneRank.rule().state, "none", "the guild master has not picked")
        ok(not ns.Attune.isManager(), "I may not mark others")
        eq(ns.Attune.mark(C, "y"), "no-authority", "refused")
        eq(ns.Attune.mark(A, "y"), "ok", "myself")
        eq(ns.AttuneRank.count(), 1, "the guild master alone")
        offer(ns, B, "ATM", marks(ns, { { a = D, g = "o", s = "y", t = T0() } }))
        eq(st(ns, D).state, "have", "the guild master's mark")
    end))

    test("GF-053-C 3 the guild master picks a rank: it counts at once, goes out, back to the default and wide again; marks are kept", done(function()
        local ns = login({ leader = true }) -- A guild master; B, C, E, F 會員; D 新進
        local R, At = ns.AttuneRank, ns.Attune
        someMarks(ns)
        local opts = R.options()
        eq(#opts, 3, "the default, 會員以上, 新進以上 (ranks with nobody are not listed)")
        eq(opts[1].text .. "|" .. opts[2].text .. "|" .. opts[3].text, "只有會長和審核幹部|會員以上|新進以上", "from the roster, in order")
        wow.state.sent = {}
        eq(R.choose(2), "ok", "會員以上")
        eq(st(ns, C).state, "have", "E's mark counts now")
        eq(st(ns, F).state, "unknown", "D (新進) still not")
        eq(R.count(), 5, "the guild master and four 會員")
        wow.advance(2)
        ok(sentWith("ATS") >= 1, "went out within seconds (quick)")
        eq(R.choose(2), "same", "the same pick")
        eq(R.choose(3), "ok", "新進以上")
        eq(st(ns, F).state, "none", "D's mark counts")
        eq(R.choose(nil), "ok", "back to the default")
        eq(st(ns, C).state .. st(ns, F).state, "unknownunknown", "narrow: they stop at once")
        ok(ns.Share.get(E, "ATM") and ns.Share.get(D, "ATM"), "the marks are still stored")
        eq(R.choose(2), "ok", "wide again")
        eq(st(ns, C).state, "have", "E's mark is back")
        eq(R.choose(9), "bad", "a rank nobody has")
        local d = R.decode(ns.Share.get(A, "ATS").v)
        eq(d.rank .. "/" .. d.name .. "/" .. d.leader, "2/會員/" .. A, "the record: index, name, my id")
    end))

    test("GF-053-C 4 the receiving end: only the current guild master's ATS; forged, a member's and stale copies are not used", done(function()
        local ns = login()
        local R = ns.AttuneRank
        someMarks(ns)
        offer(ns, C, "ATS", ats(ns, C, 3, "新進"))
        eq(st(ns, F).state, "unknown", "a member's ATS: not used")
        eq(offer(ns, B, "ATS", ats(ns, C, 3, "新進")), "new", "stored (relayed) under B")
        eq(st(ns, F).state, "unknown", "the leader field is not its author: not used")
        eq(R.rule().state, "none", "still the default")
        eq(offer(ns, B, "ATS", ats(ns, B, 3, "新進"), T0() + 1), "new", "the guild master's")
        eq(st(ns, F).state .. st(ns, C).state, "nonehave", "D and E may mark")
        eq(R.rule().state, "ok", "in force")
        local newer = ns.Share.get(B, "ATS")
        eq(offer(ns, B, "ATS", ats(ns, B, nil, nil, T0() - 50), T0() - 50), "older", "Share refuses an older copy")
        -- Lost from the store (evicted), then the stale copy comes back: the one kept here wins.
        ns.Share.store().rec[B].ATS = nil
        offer(ns, B, "ATS", ats(ns, B, nil, nil, T0() - 50), T0() - 50)
        eq(R.rule().floor, 3, "the setting last in force stays")
        ok(newer ~= nil, "had one")
        -- A newer copy (by t) replaces it.
        offer(ns, B, "ATS", ats(ns, B, nil, nil, T0() + 5), T0() + 5)
        eq(R.rule().floor, nil, "the guild master's newer default")
        eq(st(ns, C).state, "unknown", "E stops")
    end))

    test("GF-053-C 5 a new guild master: the default until they pick; the former master's setting stops", done(function()
        local ns = login()
        local R = ns.AttuneRank
        someMarks(ns)
        offer(ns, B, "ATS", ats(ns, B, 3, "新進"))
        eq(st(ns, F).state, "none", "B's pick")
        row(B).rank, row(C).rank = "會員", "會長"
        ns.Roster.collect(); ns.Bank.invalidate()
        eq(R.rule().state, "none", "C is guild master, has not picked")
        eq(st(ns, F).state .. st(ns, C).state, "unknownunknown", "the default: D and E stop")
        offer(ns, C, "ATS", ats(ns, C, 2, "會員"), T0() + 1)
        eq(st(ns, C).state .. st(ns, F).state, "haveunknown", "C's own pick: 會員以上")
        row(B).rank, row(C).rank = "會長", "會員"
        ns.Roster.collect(); ns.Bank.invalidate()
        eq(R.rule().floor, 3, "B guild master again: B's own last pick is in force")
    end))

    test("GF-053-C 6 demoted, left, back, promoted back; a rank the roster does not tell; the roster not loaded", done(function()
        local ns = login()
        local R = ns.AttuneRank
        someMarks(ns)
        offer(ns, B, "ATS", ats(ns, B, 2, "會員"))
        eq(st(ns, C).state, "have", "E (會員) counts")
        ranks(ns, { [E] = { "新進", 3 } })
        eq(st(ns, C).state, "unknown", "demoted: their marks stop")
        ranks(ns, { [E] = { "會員", 2 } })
        eq(st(ns, C).state, "have", "promoted back: they count again (from the roster as it is now)")
        local r = wow.state.roster
        local keep
        for i = #r, 1, -1 do if r[i].guid == "Player-" .. E then keep = table.remove(r, i) end end
        ns.Roster.collect(); ns.Bank.invalidate()
        eq(st(ns, C).state, "unknown", "left: not counted")
        r[#r + 1] = keep
        ns.Roster.collect(); ns.Bank.invalidate()
        eq(st(ns, C).state, "have", "back in the guild at 會員")
        ranks(ns, { [E] = { "會員", "?" } })
        eq(st(ns, C).state, "unknown", "no rank index read: not used")
        ranks(ns, { [E] = { "會員", 2 } })
        local cur = ns.Roster.current
        ns.Roster.current = function() return nil end
        R.resetCache(); ns.Attune.resetCache()
        eq(R.rule().state, "roster", "the roster not loaded")
        ok(not R.allows(E), "nobody by rank")
        ns.Roster.current = cur
        R.resetCache(); ns.Attune.resetCache()
        eq(st(ns, C).state, "have", "loaded again")
    end))

    test("GF-053-C 7 ranks renamed, reordered, deleted, sharing a name, full-width: the stricter reading, and a prompt to pick again", done(function()
        local ns, setLeader = login({ leader = true }) -- A guild master
        local R = ns.AttuneRank
        -- 0 A; 1 E 「精英　團員」; 2 B, C, F 「團員」; 3 D 「見習」
        ranks(ns, { [E] = { "精英　團員", 1 }, [B] = { "團員", 2 }, [C] = { "團員", 2 }, [F] = { "團員", 2 }, [D] = { "見習", 3 } })
        offer(ns, C, "ATM", marks(ns, { { a = D, g = "o", s = "y", t = T0() - 100 } }))
        offer(ns, E, "ATM", marks(ns, { { a = F, g = "o", s = "n", t = T0() - 100 } }))
        eq(R.options()[2].text, "精英　團員以上", "a full-width name as it is")
        eq(R.choose(2), "ok", "團員以上")
        eq(st(ns, D).state .. st(ns, F).state, "havenone", "C (團員) and E (精英) count")
        local items = R.menuItems()
        ok(items[1].header and items[1].text:find("團員以上", 1, true), "the menu's gold line: " .. items[1].text)
        -- Renamed: the name is nowhere: the default.
        ranks(ns, { [B] = { "老團員", 2 }, [C] = { "老團員", 2 }, [F] = { "老團員", 2 } })
        eq(R.rule().state, "missing", "the name is gone")
        eq(st(ns, D).state .. st(ns, F).state, "unknownunknown", "the default until picked again")
        items = R.menuItems()
        eq(items[2].text, R.CHANGED, "the guild master is asked to pick again (GF-061-A: in the right-click menu)")
        ok(items[2].header, "a line, not a choice")
        for i = 3, #items do ok(not items[i].text:find(R.CURRENT, 1, true), "nothing says （目前） while the rank is gone") end
        eq(R.choose(2), "ok", "picked again: 老團員以上")
        eq(R.rule().state, "ok", "in force")
        -- Reordered: 老團員 goes up to 1, 精英　團員 down to 2.
        ranks(ns, { [E] = { "精英　團員", 2 }, [B] = { "老團員", 1 }, [C] = { "老團員", 1 }, [F] = { "老團員", 1 } })
        local r = R.rule()
        eq(r.state .. "/" .. tostring(r.floor), "moved/1", "the name moved up: the smaller index")
        eq(st(ns, D).state .. st(ns, F).state, "haveunknown", "C (老團員, 1) counts, E (now 2) does not")
        -- Moved down instead: the picked index (smaller) stays.
        ranks(ns, { [E] = { "精英　團員", 1 }, [B] = { "老團員", 3 }, [C] = { "老團員", 3 }, [F] = { "老團員", 3 }, [D] = { "見習", 2 } })
        r = R.rule()
        eq(r.state .. "/" .. tostring(r.floor), "moved/2", "both readings take in index 2 and above")
        eq(st(ns, D).state, "unknown", "C (now 3) does not count")
        -- Deleted: the rank is gone, the ones below move up.
        ranks(ns, { [B] = { "見習", 2 }, [C] = { "見習", 2 }, [F] = { "見習", 2 } })
        eq(R.rule().state, "missing", "the picked rank deleted: the default")
        -- Two ranks with one name: the index decides, the menu shows the place.
        ranks(ns, { [E] = { "團員", 1 }, [B] = { "團員", 2 }, [C] = { "團員", 2 }, [F] = { "團員", 2 }, [D] = { "見習", 3 } })
        local opts = R.options()
        eq(opts[2].text .. "|" .. opts[3].text, "團員以上（第 2 階）|團員以上（第 3 階）", "the same name twice: its place")
        eq(R.choose(2), "ok", "the second 團員")
        eq(R.rule().state .. "/" .. R.rule().floor, "ok/2", "exact at index 2")
        -- A member sees one line, with what changed.
        setLeader(false)
        ranks(ns, { [B] = { "團員二", 2 }, [C] = { "團員二", 2 }, [F] = { "團員二", 2 } })
        eq(R.rule().state .. "/" .. R.rule().floor, "moved/1", "the name is still at 1")
    end))

    test("GF-053-C 8 審核幹部 alongside a rank; marking oneself below the rank", done(function()
        local ns = login()
        local t = T0()
        setOfficers(ns, { { D, true, t - 500 } }, t - 500)
        offer(ns, D, "ATM", marks(ns, { { a = C, g = "o", s = "y", t = t - 100 }, { a = F, g = "o", s = "n", t = t - 900 }, { a = D, g = "o", s = "y", t = t - 900 } }))
        eq(st(ns, C).state .. st(ns, F).state, "haveunknown", "the reviewer rule as before (entry epoch)")
        eq(st(ns, D).state, "have", "a member marking themselves")
        offer(ns, B, "ATS", ats(ns, B, 2, "會員"))
        eq(st(ns, C).state .. st(ns, F).state, "haveunknown", "D (新進) is below the rank: still only by the reviewer rule")
        eq(ns.AttuneRank.count(), 6, "guild master, four 會員, one reviewer")
        offer(ns, B, "ATS", ats(ns, B, 3, "新進"), T0() + 1)
        eq(st(ns, F).state, "none", "at the rank: all of D's marks count, older ones too")
        eq(ns.AttuneRank.count(), 6, "nobody twice")
    end))

    test("GF-053-C 9 damaged saves, an old toolkit's ATM unaffected, the window for a member and for the guild master", done(function()
        local ns = login({ saved = { GreenFangToolkitDB = { attune = { v = 1, rank = "broken" } } } })
        eq(ns.AttuneRank.rule().state, "none", "a damaged table: the default")
        ns.db.attune.rank = { [ns.Sync.guildKey()] = { leader = 5 } }
        ns.AttuneRank.resetCache()
        eq(ns.AttuneRank.rule().state, "none", "a damaged entry: the default")
        offer(ns, B, "ATS", ats(ns, B, 2, "會員"))
        eq(ns.AttuneRank.rule().floor, 2, "a good one is taken")
        eq(type(ns.db.attune.rank[ns.Sync.guildKey()]), "table", "saved again")
        -- ATM is decoded the same way whatever ATS says (0.16.65 sees ATM only).
        offer(ns, E, "ATM", marks(ns, { { a = C, g = "o", s = "y", t = T0() } }))
        eq(#ns.Share.decoded(E, "ATM"), 1, "ATM as before")
        -- GF-061-A: no window. A member: no choices, the setting in words.
        eq(ns.AttuneUI, nil, "no window")
        eq(#ns.AttuneRank.menuItems(), 0, "a member: no choices")
        eq(ns.AttuneRank.summary(), "會員以上", "the setting in force")
        eq(ns.AttuneRank.count(), 5, "how many")
        ok(ns.AttuneRank.diagText():find("包含 5 個角色", 1, true), "the diag line says it too")
        eq(ns.UI.AMULET_RESULT["no-authority"], "只有會長、審核幹部和會長選的階級以上可以標記別人", "the refusal")
        local mi = ns.UI.amuletMenuItems(ns.Roster.current().members[2])
        for _, it in ipairs(mi) do ok(it.key ~= "amuletrank", "a member has no 誰可以標記別人") end
        -- The guild master: 誰可以標記別人 in the right-click menu, a pick from its second menu.
        local ns2, setLeader = login({ leader = true })
        local R2 = ns2.AttuneRank
        local U2 = ns2.UI
        local has = false
        for _, it in ipairs(U2.amuletMenuItems(ns2.Roster.current().members[2])) do if it.key == "amuletrank" then has = true end end
        ok(has, "the guild master's menu has 誰可以標記別人")
        ok(U2.openAmuletRank(), "its second menu opens")
        local items = R2.menuItems(function(res) U2.amuletSay(R2.RESULT[res]) end)
        ok(items[1].header and items[1].text:find("只有會長和審核幹部", 1, true), "the gold line: " .. items[1].text)
        eq(items[2].text, R2.DEFAULT_TEXT .. R2.CURRENT, "the default is in force")
        local pick
        for _, it in ipairs(items) do if it.key == "atrank-3" then pick = it end end
        ok(pick and pick.text == "新進以上", "新進以上 is a choice")
        pick.fn()
        eq(R2.rule().floor, 3, "picked")
        eq(R2.lastResult, "ok", "taken")
        eq(U2.amuletSaid, R2.RESULT.ok, "said so")
        local again = R2.menuItems()
        local cur
        for _, it in ipairs(again) do if it.key == "atrank-3" then cur = it end end
        eq(cur.text, "新進以上" .. R2.CURRENT, "shown as in force")
        setLeader(false); ns2.Bank.invalidate()
        eq(#R2.menuItems(), 0, "no longer guild master: no choices")
        eq(U2.openAmuletRank(), nil, "nor the menu")
        eq(R2.choose(nil), "no-authority", "and no pick")
    end))

    test("GF-053-C 10 250 members and 20 markers with a rank pick: one merge per change, quick; the diag line has no names", done(function()
        local r = roster(false)
        for i = 1, 244 do r[#r + 1] = member("會員" .. i, string.format("0000-%08X", 0x3000 + i), 60, i % 3 == 0 and "新進" or "會員") end
        local ns = login({ roster = r })
        local ids = {}
        for _, m in ipairs(r) do ids[#ids + 1] = m.guid:sub(8) end
        for k = 1, 20 do
            local list = {}
            for i = 1, 250 do list[i] = { a = ids[i], g = "o", s = (i + k) % 3 == 0 and "n" or "y", t = T0() - 1000 + k } end
            offer(ns, ids[k + 5], "ATM", marks(ns, list))
        end
        offer(ns, B, "ATS", ats(ns, B, 2, "會員"))
        local At = ns.Attune
        At.resetCache(); ns.AttuneRank.resetCache()
        local t0 = os.clock()
        local v = At.view({ allLevels = true })
        local first = os.clock() - t0
        local builds = At.stats.builds
        t0 = os.clock()
        for _ = 1, 10 do At.view({ allLevels = true }) end
        local again = os.clock() - t0
        eq(At.stats.builds, builds, "no rebuild without a change")
        eq(v.counts.total, 250, "everyone")
        ok(first < 2, "the first view in " .. string.format("%.3f", first) .. " s")
        ok(again < 2, "ten more in " .. string.format("%.3f", again) .. " s")
        ok(v.counts.have + v.counts.none > 200, "the marks of 會員 count")
        local d = ns.AttuneRank.diagText()
        ok(d:find("包含", 1, true) and d:find("不採用的標記", 1, true), d)
        ok(not d:find("會員", 1, true) and not d:find("測試", 1, true), "no rank or member names: " .. d)
    end))

    test("GF-053-C 11 in combat: the pick, a received setting and marks work (data only, no protected calls)", done(function()
        local ns = login({ leader = true })
        someMarks(ns)
        wow.enterCombat()
        eq(ns.AttuneRank.choose(2), "ok", "picked in combat")
        eq(st(ns, C).state, "have", "in force")
        wow.leaveCombat(); wow.advance(2)
        local ns2 = login()
        someMarks(ns2)
        wow.enterCombat()
        offer(ns2, B, "ATS", ats(ns2, B, 3, "新進"))
        eq(st(ns2, F).state, "none", "received in combat")
        eq(ns2.Attune.mark(A, "y"), "ok", "marking myself")
        wow.leaveCombat()
    end))

    test("GF-053-C 12 help words: two sentences at most; the window's words are gone (GF-061-A)", done(function()
        local ns = login()
        for _, k in ipairs({ "roster_list", "roster_more" }) do
            local x = ns.Help.TEXT[k]
            ok(x and x[1] ~= "" and x[2] ~= "", k)
            local _, n = x[2]:gsub("。", "")
            ok(n <= 2, k .. ": " .. n .. " sentences")
        end
        ok(ns.Help.TEXT.roster_list[2]:find("誰可以標記別人", 1, true), "the list's help says where 誰可以標記別人 is")
        for _, k in ipairs({ "at_rank", "at_mark", "roster_attune" }) do eq(ns.Help.TEXT[k], nil, k .. " gone") end
        eq(ns.Help.pages.attune, nil, "no 龍火護符 window help")
    end))
end
