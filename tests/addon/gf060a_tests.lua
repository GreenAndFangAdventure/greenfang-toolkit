-- GF-060-A: 團本意願 batch 1A (GF-054-A 第三版 §3.2, §4, §5, §6, §7, §8):
-- 團本管理者 (RMS), my own wish (RW), the 團本管理者's settings for others
-- (RWM, two layers shown apart), the counts, the window, and a 團本管理者
-- adding people to other leaders' raid tickets (RMA). Offline only; made-up
-- names, ranks and GUIDs. I am A (測試甲); B is the guild master unless
-- leader = true (then A is).

return function(T)
    local test0, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local E, F = "0000-0000000E", "0000-0000000F"
    local H = 3600

    local LEAK = { "IsGuildLeader", "GetGuildRosterLastOnline", "C_Item", "C_QuestLog" }
    local function test(name, fn)
        test0(name, function()
            local saved = {}
            for _, n in ipairs(LEAK) do saved[n] = rawget(_G, n) end
            local good, err = pcall(fn)
            for _, n in ipairs(LEAK) do _G[n] = saved[n] end
            if not good then error(err, 0) end
        end)
    end

    local function member(name, a, rank, online)
        return { name = wow.serverName(name .. "-測試伺服器", "測試伺服器"), rank = rank or "會員", level = 60, class = "戰士",
            classToken = "WARRIOR", zone = "奧格瑪", online = online ~= false, guid = "Player-" .. a }
    end
    -- B guild master (A with leader = true); C, E 會員; D 新進; F 會員 offline, never ran the toolkit.
    local function roster(leaderMe)
        local r = wow.defaultRoster()
        r[#r + 1] = member("測試戊", E)
        r[#r + 1] = member("測試己", F, "會員", false)
        if leaderMe then r[1].rank, r[2].rank = "會長", "會員" end
        return r
    end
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
        ns.Adventure.resetSession(); ns.Raid.resetSession()
        return ns
    end
    local function T0() return math.floor(wow.state.now) end
    local function offer(ns, a, g, v, t)
        local r = ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a)
        wow.advance(0.3)
        return r
    end
    local function sentWith(g)
        local n = 0
        for _, s in ipairs(wow.state.sent) do if s.prefix == "GFTKS" and s.msg:find("~" .. g .. "~", 1, true) then n = n + 1 end end
        return n
    end
    local function row(a)
        for _, m in ipairs(wow.state.roster) do if m.guid == "Player-" .. a then return m end end
    end
    local function ranks(ns, map)
        for a, x in pairs(map) do
            local m = row(a)
            m.rank, m.rankIndex = x[1], x[2]
        end
        ns.Roster.collect()
        ns.Bank.invalidate()
    end
    local function rms(ns, leader, rank, name, epoch)
        return assert(ns.RaidWish.encodeRank({ epoch = epoch or T0(), leader = leader, rank = rank, name = name }))
    end
    local function marks(ns, list) return assert(ns.RaidWish.encodeMarks(list)) end
    local function L(ns, a) return ns.RaidWish.layers(a) end
    -- B's raid ticket (B leads), slots two hours from now.
    local function bTicket(ns, n)
        local Adv = ns.Adventure
        local id = "a" .. ns.Share.hash(B) .. ".zz" .. (n or 1)
        local v = Adv.encodeList({ { id = id, src = "g", ver = 1, cr = ns.Share.serverNow(),
            ds = "barrow", rt = 2, rh = 3, rd = 5, lr = "t", st = "o", sa = ns.Share.serverNow(), md = "a",
            ts = "1-" .. ns.Share.b36(ns.Share.serverNow() + 2 * H) .. "-" .. ns.Share.b36(3 * H) .. "-" } })
        Adv.ledger:offer(B, "T", ns.Share.serverNow(), ns.Share.hash(v), v)
        Adv.refresh()
        return id, v
    end
    local function bDecisions(ns, id, dc, mr)
        local Adv = ns.Adventure
        local list = Adv.decodeList(Adv.ledger:get(B, "T").v)
        list[1].dc, list[1].mr = dc, mr
        local v = Adv.encodeList(list)
        wow.advance(1)
        Adv.ledger:offer(B, "T", ns.Share.serverNow(), ns.Share.hash(v), v)
        Adv.refresh()
    end
    -- GF-060-A4: the hour squares (a press = down then up; a drag = down, enter, up)
    -- and a row's menu.
    local function square(e, d, hr)
        for _, r in ipairs(e.squares) do for _, s in ipairs(r) do if s.d == d and s.hr == hr then return s end end end
    end
    local function press(sq)
        assert(sq, "the square")
        sq:GetScript("OnMouseDown")(sq, "LeftButton")
        sq:GetScript("OnMouseUp")(sq, "LeftButton")
    end
    local function drag(list)
        list[1]:GetScript("OnMouseDown")(list[1], "LeftButton")
        for i = 2, #list do list[i]:GetScript("OnEnter")(list[i]) end
        list[#list]:GetScript("OnMouseUp")(list[#list], "LeftButton")
    end
    local function menuItem(items, key)
        for _, it in ipairs(items or {}) do if it.key == key then return it end end
    end
    local function rowPick(UI, r, key)
        local it = menuItem(UI.rowMenu(r), key)
        assert(it and it.fn and not it.disabled, "the menu's " .. key)
        it.fn()
    end
    local function names(list)
        local out = {}
        for _, p in ipairs(list) do out[#out + 1] = p.name end
        return table.concat(out, ",")
    end

    test("GF-060-A 1 RW codec: slots in half hours (base 36), across midnight, merging; malformed values refused", function()
        local ns = login()
        local RW = ns.RaidWish
        local slots = { { d = 1, s = 40, l = 6 }, { d = 3, s = 41, l = 9 } }
        eq(RW.encodeSelf({ raids = "bh", slots = slots }), "1;bh;11406,31509", "the design's example (§5.1)")
        local d = RW.decodeSelf("1;bh;11406,31509")
        eq(d.raids, "bh", "raids"); eq(#d.slots, 2, "two slots")
        eq(RW.slotText(d.slots[2]), "三 20:30～01:00（隔天）", "past midnight")
        eq(RW.decodeSelf("1;;").raids, "", "我不去團本 = no raids")
        eq(RW.decodeSelf("1;bz;").raids, "bz", "a raid letter this client does not know is kept")
        for _, bad in ipairs({ "2;b;", "1;hb;", "1;bb;", "1;c;", "1;b;71406", "1;b;11c06", "1;b;11400", "1;b;1141d",
            "1;b;11406,11505", "1;B;" }) do
            eq(RW.decodeSelf(bad), nil, "refused: " .. bad)
        end
        local many = {}
        for i = 0, 14 do many[#many + 1] = RW.encodeSlot({ d = i % 7, s = math.floor(i / 7) * 4, l = 1 }) end
        eq(RW.decodeSelf("1;b;" .. table.concat(many, ",")), nil, "15 slots")
        eq(RW.decodeSelf("1;b;" .. string.rep("x", 130)), nil, "past 128 bytes")
        -- Saturday night into Sunday; overlapping and touching slots merge; 24 h at most per slot.
        local n = RW.normalize({ { d = 6, s = 46, l = 6 }, { d = 2, s = 40, l = 4 }, { d = 2, s = 42, l = 4 }, { d = 2, s = 46, l = 2 } })
        eq(#n, 2, "merged to two")
        eq(RW.slotText(n[1]), "二 20:00～24:00", "Tuesday merged")
        eq(RW.slotText(n[2]), "六 23:00～02:00（隔天）", "Saturday into Sunday")
        local cells = RW.cells(n)
        ok(cells[0] and cells[3] and not cells[4], "Sunday 00:00-02:00 covered (the ring)")
        local week = RW.normalize({ { d = 0, s = 0, l = 48 }, { d = 1, s = 0, l = 48 }, { d = 2, s = 0, l = 48 }, { d = 3, s = 0, l = 48 },
            { d = 4, s = 0, l = 48 }, { d = 5, s = 0, l = 48 }, { d = 6, s = 0, l = 48 } })
        eq(#week, 7, "a whole week: seven days of 24 hours")
        ok(ns.Share.isLocalGroup("RW") and ns.Share.isQuick("RW"), "local (GF Sync leaves it out) and quick")
        for _, g in ipairs({ "RWM1", "RWM8", "RMS", "RMA1", "RMA4" }) do ok(ns.Share.isLocalGroup(g), g .. " local") end
        eq(ns.Share.codecFor("RWM9"), nil, "only 8 pages"); eq(ns.Share.codecFor("RMA5"), nil, "only 4 pages")
        eq(ns.Share.codecFor("RWM01"), nil, "no leading zero")
        -- The raids come from AdventureData (a new raid is one more box).
        local codes = {}
        for _, r in ipairs(RW.raids()) do codes[#codes + 1] = r.code end
        eq(table.concat(codes), "bho", "地深 b, 海加爾 h, 奧妮 o")
    end)

    test("GF-060-A 2 RWM / RMS / RMA codecs round-trip; malformed, future, duplicates refused", function()
        local ns = login()
        local RW = ns.RaidWish
        local t = T0() - 100
        local v = marks(ns, { { a = E, raids = "o", roles = "hd", slots = { { d = 6, s = 40, l = 8 } }, t = t },
            { a = F, raids = "c", roles = "", slots = {}, t = t } })
        local d = RW.decodeMarks(v)
        eq(#d, 2, "two"); eq(d[1].roles, "hd", "roles"); eq(d[2].raids, "c", "清除"); eq(d[1].t, t, "time")
        eq(#RW.decodeMarks("1;"), 0, "an empty page")
        local ep = ns.Share.b36(t - ns.Share.EPOCH)
        eq(RW.decodeMarks("1;" .. E .. ".o.h.." .. ep .. "," .. E .. ".b.h.." .. ep), nil, "a target twice")
        eq(RW.decodeMarks("1;" .. E .. ".o.x.." .. ep), nil, "a bad role")
        eq(RW.decodeMarks("1;" .. E .. ".c.h.61408." .. ep), nil, "清除 with slots")
        eq(RW.decodeMarks("1;" .. E .. ".o.h.." .. ns.Share.b36(T0() + 1000 - ns.Share.EPOCH)), nil, "from the future")
        local r = RW.decodeRank(rms(ns, B, "="))
        eq(r.rank, "=", "跟龍火護符一樣")
        eq(RW.decodeRank(rms(ns, B, "-")).rank, "-", "只有會長")
        r = RW.decodeRank(rms(ns, B, 1, "幹部"))
        eq(r.rank .. r.name, "1幹部", "a rank")
        eq(RW.encodeRank({ epoch = T0(), leader = B, rank = 21, name = "x" }), nil, "past 20")
        eq(RW.decodeRank("1;" .. ns.Share.b36(T0()) .. ";" .. B .. ";=;x"), nil, "a name on =")
        local adds = assert(RW.encodeAdds({ { id = "abc.zz1", a = E, k = "m", r = "h", b = true, t = t }, { id = "abc.zz1", a = F, k = "x", r = "d", t = t } }))
        local ad = RW.decodeAdds(adds)
        eq(#ad, 2, "two adds"); ok(ad[1].b, "候補"); eq(ad[2].k, "x", "移出")
        eq(RW.decodeAdds("1;abc.zz1:" .. E .. ":m:h:" .. ep .. ",abc.zz1:" .. E .. ":x:h:" .. ep), nil, "a person twice on one ticket")
        eq(RW.decodeAdds("1;abc.zz1:" .. E .. ":q:h:" .. ep), nil, "a bad kind")
        ok(RW.markPage(E) >= 1 and RW.markPage(E) <= 8 and RW.addPage("abc.zz1") >= 1 and RW.addPage("abc.zz1") <= 4, "pages")
    end)

    test("GF-060-A 3 團本管理者: default 跟龍火護符一樣 (follows it), 只有會長, a rank; moved / missing; only the guild master picks", function()
        local ns = login({ leader = true })
        local Rk = ns.RaidWish.Rank
        eq(Rk.rule().state, "none", "nothing picked"); eq(Rk.rule().mode, "attune", "= 跟龍火護符一樣")
        ok(Rk.allows(A), "the guild master always")
        ok(not Rk.allows(C), "a member: not (龍火護符's default)")
        -- 龍火護符's 誰可以標記別人 set to 會員以上: follows it.
        eq(ns.AttuneRank.choose(2), "ok", "ATS 會員以上")
        ok(Rk.allows(C), "follows 龍火護符")
        ok(not Rk.allows(D), "新進 still not")
        -- Only the guild master: separate from 龍火護符 now.
        eq(Rk.choose("-"), "ok", "只有會長")
        ok(not Rk.allows(C), "no longer follows")
        ok(sentWith("RMS") == 0, "not out yet (quick: within a second)")
        wow.advance(2)
        ok(sentWith("RMS") >= 1, "sent")
        eq(Rk.choose("-"), "same", "same")
        eq(Rk.count(), 1, "the guild master alone")
        -- A rank: 新進以上 (index 3).
        local opts = Rk.options()
        eq(opts[1].text .. "/" .. opts[2].text, "跟龍火護符一樣/只有會長", "the first two picks")
        eq(Rk.choose(3), "ok", "新進以上")
        ok(Rk.allows(D) and Rk.allows(C), "everyone at 新進 and above")
        -- Renamed: only the guild master (the narrow side), and the guild master is told.
        ranks(ns, { [D] = { "見習", 3 } })
        eq(Rk.rule().state, "missing", "the rank's name is gone")
        ok(not Rk.allows(C), "only the guild master now")
        -- Back to 跟龍火護符一樣.
        eq(Rk.choose("="), "ok", "back to the default")
        ok(Rk.allows(C), "follows 龍火護符 again")
        eq(ns.AttuneRank.choose(nil), "ok", "龍火護符 back to its default")
        ok(not Rk.allows(C), "and so does 團本管理者")
    end)

    test("GF-060-A 4 RMS from others: only the current guild master's counts; a member cannot pick", function()
        local ns = login()
        local Rk = ns.RaidWish.Rank
        eq(Rk.choose("-"), "no-authority", "I am not the guild master")
        offer(ns, C, "RMS", rms(ns, C, 2, "會員"))
        eq(Rk.rule().state, "none", "C's record is not the guild master's")
        offer(ns, B, "RMS", rms(ns, B, 2, "會員"))
        eq(Rk.rule().state, "ok", "B's (the guild master) counts")
        ok(Rk.isManager(), "I (會員) am 團本管理者 now")
        eq(Rk.count(), 5, "B, A, C, E, F")
        ok(not Rk.allows(D), "新進 not")
        ok(Rk.allows(F), "offline members on the roster count too")
        ok(not Rk.allows("0000-00000099"), "not on the roster: no")
        -- A stale copy coming back later does not replace it.
        offer(ns, B, "RMS", rms(ns, B, "-", nil, T0() - 500), T0() - 500)
        eq(Rk.rule().mode, "rank", "the newer one stays")
    end)

    test("GF-060-A 5 my own wish: saved, sent, 我不去團本, 分享 off withdraws, 清除", function()
        local ns = login()
        local RW = ns.RaidWish
        eq(RW.ownSelfValue(), nil, "nothing yet")
        eq(L(ns, A).selfState, "none", "沒填")
        eq(RW.setMine({ raids = "hb", slots = { { d = 3, s = 41, l = 9 }, { d = 1, s = 40, l = 6 } } }), "ok", "saved")
        eq(RW.ownSelfValue(), "1;bh;11406,31509", "sorted on the wire")
        eq(RW.setMine({ raids = "bh", slots = { { d = 1, s = 40, l = 6 }, { d = 3, s = 41, l = 9 } } }), "same", "same")
        wow.advance(2)
        ok(sentWith("RW") >= 1, "out within seconds")
        eq(L(ns, A).selfState, "set", "set")
        eq(RW.setMine({ raids = "bh", slots = RW.mine().slots, noGo = true }), "ok", "我不去團本")
        eq(RW.ownSelfValue(), "1;;11406,31509", "no raids on the wire")
        eq(L(ns, A).selfState, "nogo", "不去")
        eq(RW.mine().raids, "bh", "the raids stay here (unticking 不去 brings them back)")
        -- 15 slots after merging: refused.
        local many = {}
        for i = 0, 14 do many[#many + 1] = { d = i % 7, s = math.floor(i / 7) * 4, l = 1 } end
        eq(RW.setMine({ raids = "b", slots = many }), "many", "more than 14")
        -- 分享 off: withdrawn (a tombstone), back on: sent again.
        eq(RW.setShare(false), "ok", "off")
        eq(RW.ownSelfValue(), nil, "nothing to send")
        wow.advance(2)
        local s = ns.Share.store()
        ok(s.tomb[A] and s.tomb[A].RW, "a tombstone")
        eq(L(ns, A).selfState, "noshare", "沒分享")
        eq(RW.setShare(true), "ok", "on")
        wow.advance(2)
        ok(ns.Share.get(A, "RW") ~= nil, "back")
        eq(RW.clearMine(), "ok", "清除")
        eq(RW.ownSelfValue(), nil, "nothing")
        eq(RW.clearMine(), "same", "nothing to clear")
    end)

    test("GF-060-A 6 two layers: the member's own and the 團本管理者's apart, ！ when they differ, counts use the member's", function()
        local ns = login({ leader = true })
        local RW = ns.RaidWish
        -- C has the toolkit and says 不去; E sets 奧妮 週六; F never ran the toolkit.
        offer(ns, C, "RW", "1;;")
        offer(ns, E, "RW", "1;o;61408")
        eq(L(ns, C).selfState, "nogo", "C 不去")
        eq(L(ns, F).selfState, "notool", "F 沒裝工具箱")
        eq(RW.mark(C, { raids = "o", roles = "t", slots = { { d = 3, s = 40, l = 6 } } }), "ok", "I (guild master) set C")
        eq(RW.mark(F, { raids = "ob", roles = "h", slots = { { d = 6, s = 40, l = 8 } } }), "ok", "and F")
        local c = L(ns, C)
        eq(c.self.raids, "", "C's own 不去 is kept"); eq(c.mgr.raids, "o", "my setting is kept too")
        eq(c.mgr.by, A, "the source"); ok(c.mismatch, "！ 不一致"); eq(c.src, "self", "counts use C's own")
        eq(RW.selfText(c), "不去", "本人：不去"); ok(RW.mgrText(c):find("：奧妮｜三 20-23", 1, true), "管理者某某：奧妮｜三 20-23: " .. RW.mgrText(c))
        local f = L(ns, F)
        eq(f.src, "mgr", "F: no own wish, the setting counts"); ok(not f.mismatch, "nothing to differ from")
        local d = RW.data()
        local o = d.byCode.o
        eq(o.n, 2, "奧妮: E (own) and F (setting); C counts as 不去")
        eq(o.mismatch, 1, "！ 1 (C)")
        eq(d.byCode.b.n, 1, "地深: F")
        local k = 6 * 48 + 40
        eq(o.cells[k], 2, "Saturday 20:00: E and F")
        eq(o.roleCells[k].h, 1, "F as healer (the setting's role)")
        eq(o.best[1].n, 2, "the most people"); eq(RW.runText(o.best[1]), "六 20:00～24:00（2 人）", "the best hours")
        -- 清除 my setting: C's own stays, the ！ goes; 復原 brings it back.
        eq(RW.mark(C, "c"), "ok", "清除")
        c = L(ns, C)
        eq(c.mgr, nil, "管理者 layer empty"); eq(c.self.raids, "", "own unchanged"); ok(not c.mismatch, "no ！")
        eq(RW.undo(), "ok", "復原")
        ok(L(ns, C).mgr and L(ns, C).mgr.raids == "o", "back")
        -- Same values: no ！.
        offer(ns, F, "RW", "1;bo;61408", T0() + 1)
        ok(not L(ns, F).mismatch, "the same: no ！")
        eq(L(ns, F).src, "self", "F's own now counts")
    end)

    test("GF-060-A 7 whose settings count: a 團本管理者 now; a member's for others not; demoted stops, back counts again", function()
        local ns = login()
        local RW = ns.RaidWish
        eq(RW.mark(E, { raids = "o", roles = "", slots = {} }), "no-authority", "I am not 團本管理者")
        eq(RW.mark(A, { raids = "o", roles = "", slots = {} }), "ok", "myself (in the 管理者 column too: marking oneself)")
        local t = T0() - 50
        offer(ns, C, "RWM" .. RW.markPage(E), marks(ns, { { a = E, raids = "b", roles = "", slots = {}, t = t } }))
        eq(L(ns, E).mgr, nil, "C (a member) setting E: not used")
        ok(RW.stats.ignored >= 1, "counted as 不採用")
        -- The guild master makes 會員以上 團本管理者: C's setting counts at once.
        offer(ns, B, "RMS", rms(ns, B, 2, "會員"))
        eq(L(ns, E).mgr and L(ns, E).mgr.by, C, "counts now")
        -- C demoted to 新進: stops counting; promoted back: counts again (nothing deleted).
        ranks(ns, { [C] = { "新進", 3 } })
        eq(L(ns, E).mgr, nil, "demoted")
        ranks(ns, { [C] = { "會員", 2 } })
        ok(L(ns, E).mgr ~= nil, "back")
        -- Two managers: the newer wins.
        offer(ns, B, "RWM" .. RW.markPage(E), marks(ns, { { a = E, raids = "h", roles = "", slots = {}, t = t + 10 } }))
        eq(L(ns, E).mgr.by, B, "the newer")
    end)

    test("GF-060-A 8 the counts: one person once (主分身), 30 days offline not counted, filters", function()
        local ns = login({ leader = true })
        local RW = ns.RaidWish
        offer(ns, C, "RW", "1;b;31406")
        offer(ns, E, "RW", "1;b;31406")
        RW.mark(F, { raids = "b", roles = "d", slots = { { d = 3, s = 40, l = 6 } } })
        eq(RW.data().byCode.b.n, 3, "three")
        -- F offline 40 days: grey, not counted.
        GetGuildRosterLastOnline = function(i)
            local m = wow.state.roster[i]
            if m and m.guid == "Player-" .. F then return 0, 1, 10, 0 end
            return 0, 0, 0, 0
        end
        RW.resetCache(); ns.Roster.collect()
        local d = RW.data()
        eq(d.byCode.b.n, 2, "F (40 days) not counted")
        local fr
        for _, r in ipairs(d.rows) do if r.a == F then fr = r end end
        ok(fr.stale, "marked")
        GetGuildRosterLastOnline = nil
        RW.resetCache(); ns.Roster.collect()
        -- C and E one person (主分身, confirmed both ways): counted once.
        local Alts = ns.Alts
        local real = Alts.mainOf
        Alts.mainOf = function(guid) if guid == "Player-" .. E then return { a = C } end return real(guid) end
        RW.resetCache()
        eq(RW.data().byCode.b.n, 2, "C and E once")
        Alts.mainOf = real
        RW.resetCache()
        -- Filters.
        eq(#RW.view({}).rows, 3, "everyone with a wish")
        local nt = RW.view({ notool = true }).rows
        eq(#nt, 3, "只看沒裝工具箱: B, D (no records here) and F")
        local hasF = false
        for _, r in ipairs(nt) do if r.a == F then hasF = true end end
        ok(hasF, "F among them")
        eq(#RW.view({ online = true }).rows, 1, "只看在線: E (C and F are offline)")
        eq(#RW.view({ query = "戊" }).rows, 1, "搜尋")
        eq(#RW.view({ raid = "o" }).rows, 0, "only 奧妮")
        offer(ns, F, "RW", "1;o;")
        eq(#RW.view({ mismatch = true }).rows, 1, "只看不一致: F")
    end)

    test("GF-060-A 9 the window: roster button, my settings by clicks, a 團本管理者's 設定 / 清除 / 復原, 複製名單", function()
        local ns = login({ leader = true })
        local RW, UI = ns.RaidWish, ns.RaidWishUI
        ns.Framework.open("roster"); ns.UI.refresh(true)
        ok(ns.UI.raidWishButton, "the roster page's button")
        wow.click(ns.UI.raidWishButton)
        local f = UI.window()
        ok(f and f:IsShown(), "open")
        local c = UI.c
        -- Click 地深's icon, then Wednesday 20:00 - 隔天 01:00 (five squares, a drag).
        wow.click(c.editor.boxes[1])
        eq(RW.mine().raids, "b", "saved at once")
        local e9 = c.editor
        drag({ square(e9, 3, 20), square(e9, 3, 21), square(e9, 3, 22), square(e9, 3, 23), square(e9, 3, 24) })
        eq(RW.ownSelfValue(), "1;b;3140a", "the slot: Wednesday 20:00 for 5 hours")
        eq(UI.squareTip(e9, square(e9, 3, 24))[2], "可以（點一下拿掉）", "隔天 00 is on")
        -- 我不去團本.
        wow.click(c.editor.noGo)
        eq(RW.ownSelfValue(), "1;;3140a", "不去")
        wow.click(c.editor.boxes[2])
        eq(RW.mine().noGo, nil, "ticking a raid undoes 不去")
        -- The list: me; F without the toolkit after a 設定.
        UI.showPage("list")
        UI.opts.notool = true; UI.draw()
        local fr
        for _, r in ipairs(c.rows) do if r.entry and r.entry.a == F then fr = r end end
        ok(fr, "F listed (只看沒裝工具箱)")
        rowPick(UI, fr, "set")
        local e = UI.edit
        ok(e.win:IsShown(), "the 設定 popup")
        wow.click(e.editor.boxes[3])
        e.editor.role.choose("h")
        drag({ square(e.editor, 6, 20), square(e.editor, 6, 21), square(e.editor, 6, 22), square(e.editor, 6, 23) })
        eq(UI.saveEdit(), "ok", "儲存")
        local l = L(ns, F)
        eq(l.mgr.raids .. "/" .. l.mgr.roles, "o/h", "F's setting")
        ok(fr.mgr:GetText():find("奧妮", 1, true), "shown in the 管理者設定 column: " .. fr.mgr:GetText())
        ok(c.undo._enabled ~= false, "復原 on")
        rowPick(UI, fr, "remove")
        eq(L(ns, F).mgr, nil, "清除")
        wow.click(c.undo)
        ok(L(ns, F).mgr ~= nil, "復原")
        -- 複製名單: the shown names, selected.
        local txt = UI.openCopy()
        ok(txt:find("測試己", 1, true), "F's name in the box")
        -- The counts on the raid buttons and a cell's tooltip.
        UI.opts.notool = false; UI.draw()
        ok(c.raidButtons[3]:GetText():find("奧妮克希亞的巢穴 1", 1, true), "奧妮 1: " .. c.raidButtons[3]:GetText())
        UI.pickRaid("o")
        local lines = UI.cellTip(c.cells[6 * 48 + 40])
        ok(lines[1]:find("1 人（坦 0 補 1 輸出 0", 1, true), "the tooltip: " .. lines[1])
        ok(lines[2]:find("測試己", 1, true), "who")
        -- A member who is not 團本管理者 sees no 設定.
        IsGuildLeader = function() return false end
    end)

    test("GF-060-A2 1 the window drags; ＋ 加人 from the whole roster; 移出; grey with a line for a member", function()
        local ns = login({ leader = true })
        local RW, UI = ns.RaidWish, ns.RaidWishUI
        ns.Framework.open("roster"); ns.UI.refresh(true)
        wow.click(ns.UI.raidWishButton)
        local f = UI.window()
        local c = UI.c
        UI.showPage("list")
        ok(f:GetScript("OnDragStart") and f:GetScript("OnDragStop"), "the window drags")
        -- ＋ 加人: on for a 團本管理者; F (no toolkit, nothing set) is in the list without 只看沒裝工具箱.
        ok(c.add._enabled ~= false, "＋ 加人 on")
        eq(c.addNote:GetText(), UI.ADD_NOTE, "the line for a 團本管理者")
        eq(UI.opts.notool, false, "no filter on")
        local p = UI.openPick()
        ok(p and p:IsShown(), "the picker")
        ok(p:GetScript("OnDragStart"), "the picker drags")
        local seen = {}
        for _, r in ipairs(UI.pick.list) do seen[r.a] = UI.pickState(r) end
        eq(seen[F], "沒裝工具箱", "F, no toolkit")
        eq(seen[A], nil, "not me")
        ok(seen[B] and seen[C], "members with the toolkit too")
        UI.pick.search:SetText("己"); UI.pick.search:GetScript("OnTextChanged")(UI.pick.search)
        eq(#UI.pick.list, 1, "typing narrows")
        eq(UI.pick.list[1].a, F, "測試己")
        wow.click(UI.pick.rows[1])
        ok(not p:IsShown(), "the picker closes")
        local e = UI.edit
        ok(e.win:IsShown() and e.a == F, "the 設定 popup for F")
        ok(e.win:GetScript("OnDragStart"), "the 設定 popup drags")
        wow.click(e.editor.boxes[1])
        eq(UI.saveEdit(), "ok", "儲存")
        eq(L(ns, F).mgr.raids, "b", "F set")
        eq(L(ns, F).self, nil, "nothing of F's own")
        -- F is on the list now (a wish); 移出 clears only the manager's side, 復原 brings it back.
        local fr
        for _, r in ipairs(c.rows) do if r.entry and r.entry.a == F then fr = r end end
        ok(fr, "F listed")
        rowPick(UI, fr, "remove")
        eq(L(ns, F).mgr, nil, "移出")
        ok(c.result:GetText():find("已移出", 1, true), "said: " .. c.result:GetText())
        wow.click(c.undo)
        eq(L(ns, F).mgr.raids, "b", "復原")
        -- 移出 is grey on a row with only the member's own wish.
        offer(ns, C, "RW", "1;h;")
        UI.draw()
        local cr
        for _, r in ipairs(c.rows) do if r.entry and r.entry.a == C then cr = r end end
        local cm = UI.rowMenu(cr)
        ok(menuItem(cm, "set").fn and not menuItem(cm, "set").disabled, "C: 設定 on")
        ok(menuItem(cm, "remove").disabled, "移出 grey (nothing of the manager's)")
        -- My own row: no 設定 / 移出, a line to 我的設定.
        UI.showPage("mine")
        wow.click(c.editor.boxes[1])
        UI.showPage("list")
        local mine
        for _, r in ipairs(c.rows) do if r.entry and r.entry.a == A then mine = r end end
        local mm = UI.rowMenu(mine)
        ok(not menuItem(mm, "set") and not menuItem(mm, "remove"), "not on my row")
        menuItem(mm, "mine").fn()
        eq(UI.page, "mine", "my row's menu goes to 我的設定")
        UI.showPage("list")
        -- The copy popup drags too.
        UI.openCopy()
        ok(UI.copyState.win:GetScript("OnDragStart"), "複製名單 drags")
    end)

    test("GF-060-A2 2 a member who is not 團本管理者: ＋ 加人 and the rows' buttons grey, a line says why", function()
        local ns = login()
        local RW, UI = ns.RaidWish, ns.RaidWishUI
        ok(not RW.Rank.isManager(), "A (會員) is not 團本管理者")
        offer(ns, C, "RW", "1;h;")
        ns.Framework.open("roster"); ns.UI.refresh(true)
        wow.click(ns.UI.raidWishButton)
        local c = UI.c
        UI.showPage("list")
        eq(c.add._enabled, false, "＋ 加人 grey")
        eq(c.addNote:GetText(), UI.ADD_NOTE_NO, "the line why")
        eq(UI.openPick(), nil, "no picker")
        eq(c.result:GetText(), UI.RESULT["no-authority"], "said why")
        local cr
        for _, r in ipairs(c.rows) do if r.entry and r.entry.a == C then cr = r end end
        local items = UI.rowMenu(cr)
        ok(menuItem(items, "set").disabled and menuItem(items, "remove").disabled, "設定 / 移出 shown grey")
        ok(menuItem(items, "set").text:find("只有團本管理者", 1, true), "saying why: " .. menuItem(items, "set").text)
        ok(menuItem(items, "why").text:find("右上角", 1, true), "and who picks")
        local menu = _G[ns.Framework.MENU_NAME]
        ok(menu and menu:IsShown(), "the menu shows")
        local greyOff = true
        for _, b in ipairs(menu.items) do if b:IsShown() and b:GetText():find("設定（", 1, true) and b._enabled ~= false then greyOff = false end end
        ok(greyOff, "a grey 設定 cannot be pressed")
        menu:Hide()
    end)

    test("GF-060-A2 3 the layout: the hour ruler 0-24 clear of the raid buttons, the grid fills the width, 全部, nothing overlaps; a small screen scales", function()
        local ns = login({ leader = true })
        local UI = ns.RaidWishUI
        UI.open()
        local c, Y, BH = UI.c, UI.Y, ns.BUTTON_H
        eq(#c.hours, 9, "0, 3, ... 24")
        eq(c.hours[1]:GetText(), "0", "0")
        eq(c.hours[9]:GetText(), "24", "24")
        ok(Y.hours <= Y.raids - BH, "the ruler under the raid buttons")
        ok(UI.GRID_Y <= Y.hours - 14, "the grid under the ruler")
        local gridRight = 20 + UI.GRID_X + 48 * UI.CELL_W
        ok(gridRight <= UI.W - 20 and gridRight >= UI.W - 100, "the grid fills the width: " .. gridRight)
        ok(gridRight + 20 <= UI.W - 4, "24 inside the window")
        -- The header on every page; each page below it (GF-060-A3).
        ok(Y.rankNote <= Y.rank - BH, "目前包含 under the rank choice")
        ok(Y.list <= Y.rankNote - 30 and Y.stat <= Y.rankNote - 30 and Y.mine <= Y.rankNote - 30, "the pages under the header")
        ok(Y.intro <= Y.mine - 26 and Y.editor <= Y.intro - 30, "我的設定: head, intro (one line), editor")
        -- GF-060-A4: the squares left, the icons / quick fills / 分享 right, all above the bottom buttons.
        local e, G = c.editor, UI.GRID
        local gridBottom = Y.editor - 54 - 24 * G.rowHFull
        ok(gridBottom >= -(UI.H - 12 - BH - 50), "the whole day fits: " .. gridBottom)
        ok(Y.editor - 54 - (UI.EVENING.to - UI.EVENING.from) * G.rowH >= -(UI.H - 12 - BH - 50), "下午到半夜 fits")
        ok(e.rightX >= 20 + G.labelW + 7 * G.colW + 10 and e.rightX + 350 <= UI.W - 20, "the right column beside the squares")
        ok(e.bottomY - 40 - BH >= -(UI.H - 12 - BH - 4), "清除我的設定 above the bottom buttons")
        ok(Y.best <= UI.GRID_Y - 7 * UI.CELL_H - 4 and Y.goList <= Y.best - 36, "統計: the grid, the best hours, 到名單看")
        ok(Y.note <= Y.list - BH and UI.LIST_Y + 26 <= Y.note - 20, "名單: one line of filters, the note, the heads")
        ok(20 + 500 + 150 <= UI.W - 20 - 100 - 8, "搜尋, 團本, 更多篩選 clear of ＋ 加人")
        ok(UI.ROWS >= 15, "15 rows or more: " .. UI.ROWS)
        ok(UI.LIST_Y - UI.ROWS * UI.ROW_H - 20 >= -(UI.H - 12 - BH), "the rows above the bottom buttons")
        ok(UI.H <= 720, "not taller than before")
        local right = 20 + 70 + 8
        for _, b in ipairs(c.raidButtons) do right = right + b.gfWidth + 8 end
        ok(right - 8 <= UI.W - 20, "the raid buttons fit in one row: " .. right)
        -- 全部 and a raid: a filter, the chosen one lit.
        UI.pickRaid("o")
        eq(UI.opts.raid, "o", "奧妮")
        ok(c.raidFilter:GetText():find("名單也只看", 1, true), "the line says so")
        UI.showPage("stats")
        wow.click(c.allRaids)
        eq(UI.opts.raid, nil, "全部")
        ok(c.raidButtons[1]:GetText():find(" 人", 1, true), "N 人: " .. c.raidButtons[1]:GetText())
        -- A small screen: the window is one of Theme's fitted windows (scaled down
        -- evenly when it opens on a screen too small for 960 x 800).
        local f, T = UI.window(), ns.Theme
        local fitted = false
        for _, x in ipairs(T.fitFrames) do if x == f then fitted = true end end
        ok(fitted, "fitted like every window")
        UIParent.GetWidth, UIParent.GetHeight = function() return 1280 end, function() return 640 end
        local s = T.fitScale(UI.W, UI.H)
        UIParent.GetWidth, UIParent.GetHeight = nil, nil
        ok(s < 1 and math.abs(s - (640 - 2 * T.FIT_MARGIN) / UI.H) < 0.01, "scaled on a 640-high screen: " .. tostring(s))
    end)

    test("GF-060-A3 1 three pages: which one opens, remembered this login, 我的團本意願 opens 我的設定, 到名單看 and the 團本 choice", function()
        local ns = login({ leader = true })
        local RW, UI = ns.RaidWish, ns.RaidWishUI
        eq(UI.page, nil, "nothing remembered at login")
        ns.Framework.open("roster"); ns.UI.refresh(true)
        wow.click(ns.UI.raidWishButton)
        local c = UI.c
        eq(#c.tabs.buttons, 3, "名單 / 統計 / 我的設定")
        eq(c.tabs.buttons[1]:GetText() .. c.tabs.buttons[2]:GetText() .. c.tabs.buttons[3]:GetText(), "名單統計我的設定", "the tabs")
        -- Never filled: 我的設定 first.
        eq(UI.page, "mine", "我的設定 for someone who never filled")
        ok(c.pages.mine:IsShown() and not c.pages.list:IsShown() and not c.pages.stats:IsShown(), "one page at a time")
        ok(c.editor.boxes[1]:IsVisible() and not c.rows[1]:IsVisible(), "the editor shows, the list does not")
        ok(c.rankLabel:IsVisible(), "團本管理者 in the header")
        wow.click(c.editor.boxes[1]) -- now filled
        -- The tabs; the page is remembered while this login lasts.
        wow.click(c.tabs.buttons[2])
        eq(UI.page, "stats", "統計")
        eq(c.tabs.key, "stats", "the tab chosen")
        ok(c.rankLabel:IsVisible(), "團本管理者 on 統計 too")
        UI.window():Hide()
        UI.toggle()
        eq(UI.page, "stats", "reopens where I was")
        -- No page remembered: filled -> 名單; 我不去團本 counts as filled.
        UI.window():Hide(); UI.page = nil
        UI.open()
        eq(UI.page, "list", "名單 once filled")
        RW.setMine({ raids = "", slots = {}, noGo = true })
        UI.window():Hide(); UI.page = nil
        UI.open()
        eq(UI.page, "list", "不去 is filled")
        RW.clearMine()
        UI.window():Hide(); UI.page = nil
        UI.open()
        eq(UI.page, "mine", "cleared: 我的設定 again")
        -- 我的團本意願 (and UI.open("mine")) opens 我的設定 whatever was remembered.
        UI.showPage("stats")
        UI.window():Hide()
        UI.openMine()
        eq(UI.page, "mine", "openMine")
        UI.window():Hide()
        UI.open("list")
        eq(UI.page, "list", "open(page)")
        UI.window():Hide()
        UI.open("nonsense")
        eq(UI.page, "list", "an unknown page: the usual rule")
        -- 名單: 15 rows.
        eq(#c.rows, 15, "15 rows")
        -- 統計: a raid, then 到名單看 goes to 名單 with the same raid chosen.
        offer(ns, C, "RW", "1;h;")
        offer(ns, E, "RW", "1;o;")
        UI.showPage("stats")
        local hName = RW.raidByCode("h").name
        UI.pickRaid("h")
        ok(c.goList:GetText():find(hName, 1, true) and c.goList:GetText():find("1 人", 1, true), "到名單看: " .. c.goList:GetText())
        wow.click(c.goList)
        eq(UI.page, "list", "到名單看 opens 名單")
        eq(UI.opts.raid, "h", "the raid kept")
        eq(c.listRaid:GetText(), hName, "the 團本 choice shows it")
        eq(#c.list, 1, "only C")
        eq(c.list[1].a, C, "C")
        -- The 團本 choice on 名單: picking the same one keeps it; 全部團本 clears it.
        c.listRaid.choose("h")
        eq(UI.opts.raid, "h", "no toggling")
        c.listRaid.choose(nil)
        eq(UI.opts.raid, nil, "全部團本")
        eq(c.listRaid:GetText(), UI.ALL_RAIDS, "shown")
        c.listRaid.choose("o")
        UI.showPage("stats")
        ok(c.raidButtons[3].gfSelected, "統計 shows the same raid chosen")
        UI.pickRaid(nil)
        ok(c.goList:GetText():find("全部", 1, true), "到名單看全部")
        -- The help page knows the tabs.
        ok(ns.Help.TEXT.rw_tabs, "rw_tabs")
    end)

    ---------------------------------------------------------------------------
    -- GF-060-A4 (owner, 0.16.74: 「時間好複雜，好難用／介面上太多按鈕」)
    ---------------------------------------------------------------------------

    test("GF-060-A4 1 the hour squares: a click, a drag, 下午到半夜 / 顯示全天, past midnight, the quick fills, 全部清除", function()
        local ns = login({ leader = true })
        local RW, UI = ns.RaidWish, ns.RaidWishUI
        UI.open("mine")
        local c = UI.c
        local e = c.editor
        eq(e.add, nil, "no 加一段"); eq(e.remove, nil, "no 移除一段"); eq(UI.slotMenu, nil, "no four menus")
        -- 下午到半夜 by default: 12:00 to 隔天 02:00, 14 rows of 7 days.
        ok(not e.full, "下午到半夜")
        local shown = 0
        for _, r in ipairs(e.squares) do if r[1]:IsShown() then shown = shown + 1 end end
        eq(shown, UI.EVENING.to - UI.EVENING.from, "14 rows")
        eq(e.hourLabels[1]:GetText(), "12:00", "from 12:00")
        eq(e.hourLabels[13]:GetText(), "隔天00", "the night under its evening")
        eq(e.dayHeads[1]:GetText() .. e.dayHeads[7]:GetText(), "星期一星期日", "Monday first")
        -- A click on, a click off.
        press(square(e, 1, 20))
        eq(#RW.mine().slots, 1, "saved at once")
        local s = RW.mine().slots[1]
        eq(s.d .. "/" .. s.s .. "/" .. s.l, "1/40/2", "Monday 20:00 for an hour")
        press(square(e, 1, 20))
        eq(#RW.mine().slots, 0, "off again")
        -- A drag paints; started on an empty square it paints on, on a full one off.
        drag({ square(e, 1, 20), square(e, 1, 21), square(e, 1, 22) })
        s = RW.mine().slots[1]
        eq(#RW.mine().slots .. ":" .. s.s .. "/" .. s.l, "1:40/6", "one run of three hours")
        drag({ square(e, 1, 21), square(e, 1, 22) })
        s = RW.mine().slots[1]
        eq(#RW.mine().slots .. ":" .. s.s .. "/" .. s.l, "1:40/2", "dragging from a full square takes off")
        -- Past midnight: Saturday 23:00 and 隔天 00:00 are one run on the week's ring.
        press(square(e, 6, 23)); press(square(e, 6, 24))
        local sat
        for _, x in ipairs(RW.mine().slots) do if x.d == 6 then sat = x end end
        ok(sat and sat.s == 46 and sat.l == 4, "Saturday 23:00 for two hours, one slot")
        -- 顯示全天: the same half hours under Sunday 00:00.
        wow.click(e.fullButton)
        ok(e.full, "全天")
        eq(e.fullButton:GetText(), "只看下午到半夜", "the button says how back")
        eq(e.hourLabels[1]:GetText(), "00:00", "from 00:00")
        ok(square(e, 0, 0).top:IsShown() and square(e, 0, 0).bottom:IsShown(), "Sunday 00:00 on (the same run)")
        -- Something in the morning: 下午到半夜 says so; opening again shows the whole day.
        press(square(e, 1, 9))
        wow.click(e.fullButton)
        ok(e.note:GetText():find("另外有 1 小時在早上", 1, true), "the hidden hour: " .. e.note:GetText())
        e.set(RW.mine())
        ok(e.full, "opens on the whole day with morning hours")
        press(square(e, 1, 9))
        -- Quick fills: on, and a second press takes them off.
        local before = #RW.mine().slots
        wow.click(e.quick[1])
        local nights = 0
        for _, x in ipairs(RW.mine().slots) do if x.d >= 1 and x.d <= 5 and x.s <= 40 and x.s + x.l >= 48 then nights = nights + 1 end end
        eq(nights, 5, "平日晚上: Monday to Friday 20:00 - 24:00")
        wow.click(e.quick[1])
        local left = 0
        for _, x in ipairs(RW.mine().slots) do if x.d >= 1 and x.d <= 5 and x.s >= 40 and x.s < 48 then left = left + 1 end end
        eq(left, 0, "pressed again: taken off")
        eq(e.quick[2]:GetText() .. e.quick[3]:GetText(), "週末下午週末晚上", "the other two")
        ok(before >= 1, "Saturday night kept")
        -- Held down with no OnEnter from the client: the square under the cursor
        -- each frame, the end (and the save) when the button is let go.
        local target = square(e, 2, 20)
        IsMouseButtonDown = function() return true end
        MouseIsOver = function(f) return f == target end
        local first = square(e, 2, 21)
        first:GetScript("OnMouseDown")(first, "LeftButton")
        e.paintTick()
        IsMouseButtonDown = function() return false end
        e.paintTick()
        IsMouseButtonDown, MouseIsOver = nil, nil
        eq(e.paint, nil, "let go: the drag ends")
        local tue
        for _, x in ipairs(RW.mine().slots) do if x.d == 2 then tue = x end end
        ok(tue and tue.s == 40 and tue.l == 4, "Tuesday 20:00 - 22:00 saved")
        -- 全部清除 asks first; 取消 keeps everything.
        wow.click(e.clear)
        local cf = ns.Widgets.confirmFrame()
        ok(cf and cf:IsShown(), "asks first")
        wow.click(cf.no)
        ok(#RW.mine().slots > 0, "取消: kept")
        wow.click(e.clear)
        wow.click(ns.Widgets.confirmFrame().yes)
        eq(#RW.mine().slots, 0, "確定: cleared")
        eq(e.clear._enabled, false, "nothing to clear")
    end)

    test("GF-060-A4 2 old half-hour data shown as half squares, kept until touched; more than 14 runs refused before saving", function()
        local ns = login({ leader = true })
        local RW, UI = ns.RaidWish, ns.RaidWishUI
        -- Tuesday 19:30 - 21:00 (saved before the squares).
        eq(RW.setMine({ raids = "b", slots = { { d = 2, s = 39, l = 3 } } }), "ok", "old data")
        UI.open("mine")
        local e = UI.c.editor
        local sq = square(e, 2, 19)
        ok(not sq.top:IsShown() and sq.bottom:IsShown(), "19:00 - 20:00: only its second half")
        ok(square(e, 2, 20).top:IsShown() and square(e, 2, 20).bottom:IsShown(), "20:00 - 21:00 whole")
        ok(e.note:GetText():find("有 1 格只有半小時", 1, true), "the line says so: " .. e.note:GetText())
        eq(UI.squareTip(e, sq)[2], "只有 19:30～20:00（點一下補滿這一小時）", "the tooltip")
        -- Another square: the half hour stays as it is.
        press(square(e, 4, 20))
        local tue
        for _, x in ipairs(RW.mine().slots) do if x.d == 2 then tue = x end end
        eq(tue.s .. "/" .. tue.l, "39/3", "19:30 kept")
        -- A click on the half square fills the hour (never drops the half hour).
        press(sq)
        for _, x in ipairs(RW.mine().slots) do if x.d == 2 then tue = x end end
        eq(tue.s .. "/" .. tue.l, "38/4", "19:00 - 21:00")
        -- 14 runs (two a day, 13:00 and 16:00): a 15th is refused, nothing saved.
        local list = {}
        for d = 0, 6 do list[#list + 1] = { d = d, s = 26, l = 2 }; list[#list + 1] = { d = d, s = 32, l = 2 } end
        eq(RW.setMine({ raids = "b", slots = list }), "ok", "14 runs")
        e.set(RW.mine())
        local want = RW.ownSelfValue()
        press(square(e, 1, 20))
        eq(RW.ownSelfValue(), want, "a 15th run: not saved")
        eq(#e.state.slots, RW.MAX_SLOTS, "the editor too")
        ok(e.note:GetText():find("最多 14 段", 1, true), "the line says why: " .. e.note:GetText())
        ok(not square(e, 1, 20).top:IsShown(), "the square stays off")
        -- A drag that would go past 14 goes back as a whole (nothing half saved).
        drag({ square(e, 1, 17), square(e, 1, 18), square(e, 1, 20) })
        eq(RW.ownSelfValue(), want, "the drag: nothing saved")
        ok(not square(e, 1, 17).top:IsShown(), "17:00 back off")
        -- Touching runs merge: no new run, allowed.
        press(square(e, 1, 17))
        ok(RW.ownSelfValue() ~= want, "Monday 16:00 - 18:00 is still one run")
        eq(#RW.mine().slots, 14, "14")
        -- A quick fill past 14 is refused as a whole.
        local now = RW.ownSelfValue()
        wow.click(e.quick[1])
        eq(RW.ownSelfValue(), now, "平日晚上 refused, nothing saved")
        ok(e.note:GetText():find("最多 14 段", 1, true), "said why")
    end)

    test("GF-060-A4 3 the raids as the game's icons (lit = want), words when none; the manager's form has the same squares", function()
        local ns = login({ leader = true })
        local RW, UI = ns.RaidWish, ns.RaidWishUI
        -- 地深 with none of its files: its name stands in.
        local miss = {}
        for _, f in ipairs(UI.RAID_ICON.b) do miss[f] = true end
        wow.state.missingFiles = miss
        ns.GameIcons.reset()
        UI.open("mine")
        wow.state.missingFiles = nil
        local e = UI.c.editor
        local byCode = {}
        for _, b in ipairs(e.boxes) do byCode[b.code] = b end
        ok(byCode.o.hasIcon and byCode.o.icon:IsShown() and not byCode.o.word:IsShown(), "奧妮: the icon")
        ok(byCode.h.hasIcon, "海加爾: the icon")
        ok(not byCode.b.hasIcon and byCode.b.word:IsShown() and byCode.b.word:GetText() == "地深", "地深: the words")
        -- Lit = want; a click turns it over; the tooltip gives the name.
        ok(not byCode.o.checked, "off")
        wow.click(byCode.o)
        ok(byCode.o.checked and RW.mine().raids == "o", "on, saved")
        local lines = {}
        local GT = GameTooltip
        local old = GT.AddLine
        GT.AddLine = function(_, l) lines[#lines + 1] = l end
        byCode.o:GetScript("OnEnter")(byCode.o)
        GT.AddLine = old
        eq(lines[1], "奧妮克希亞的巢穴", "the raid's name")
        ok(lines[2]:find("想去", 1, true), lines[2] or "")
        -- 我不去團本 darkens them all.
        wow.click(e.noGo)
        ok(not byCode.o.checked, "不去: none lit")
        wow.click(byCode.h)
        eq(RW.mine().noGo, nil, "a raid undoes 不去")
        -- A raid with no icon in the list (a new raid): its words.
        eq(UI.RAID_ICON.zz, nil, "nothing for an unknown raid")
        -- The manager's form: the same squares, nothing saved before 儲存.
        UI.showPage("list")
        UI.opts.notool = true; UI.draw()
        local fr
        for _, r in ipairs(UI.c.rows) do if r.entry and r.entry.a == F then fr = r end end
        rowPick(UI, fr, "set")
        local ed = UI.edit.editor
        ok(#ed.squares == 24 and #ed.quick == 3 and #ed.boxes == #e.boxes, "the same squares, quick fills, icons")
        wow.click(ed.boxes[1])
        press(square(ed, 5, 21))
        eq(L(ns, F).mgr, nil, "not saved before 儲存")
        eq(UI.saveEdit(), "ok", "儲存")
        eq(L(ns, F).mgr.slots[1].d .. "/" .. L(ns, F).mgr.slots[1].s, "5/42", "Friday 21:00")
    end)

    test("GF-060-A4 4 名單: one line of filters (更多篩選), a row's menu; the look is Theme's", function()
        local ns = login({ leader = true })
        local RW, UI = ns.RaidWish, ns.RaidWishUI
        offer(ns, C, "RW", "1;h;")
        UI.open("list")
        local c = UI.c
        eq(c.online, nil, "no 只看 boxes on the page")
        eq(c.moreFilters:GetText(), "更多篩選", "更多篩選")
        local items = UI.filterMenu(c.moreFilters)
        eq(#items, 4, "the head and three")
        eq(menuItem(items, "online").text, "只看在線：關", "says 關")
        eq(menuItem(items, "off"), nil, "nothing to turn off")
        menuItem(items, "online").fn()
        eq(UI.opts.online, true, "只看在線 on")
        eq(c.moreFilters:GetText(), "更多篩選（1）", "the button counts")
        ok(c.moreFilters.gfSelected, "lit")
        items = UI.filterMenu(c.moreFilters)
        eq(menuItem(items, "online").text, "只看在線：開", "says 開")
        menuItem(items, "mismatch").fn()
        eq(c.moreFilters:GetText(), "更多篩選（2）", "two")
        menuItem(UI.filterMenu(c.moreFilters), "off").fn()
        ok(not UI.opts.online and not UI.opts.mismatch, "全部關掉")
        eq(c.moreFilters:GetText(), "更多篩選", "back")
        -- A row: its menu by a click (left or right); the tooltip says so.
        local cr
        for _, r in ipairs(c.rows) do if r.entry and r.entry.a == C then cr = r end end
        ok(cr._clicks and #cr._clicks == 2, "left and right clicks")
        wow.click(cr, "RightButton")
        local menu = _G[ns.Framework.MENU_NAME]
        ok(menu and menu:IsShown(), "the menu")
        menu:Hide()
        local lines = UI.rowTip(cr)
        eq(lines[#lines], UI.ROW_HINT, "the tooltip says a click opens it")
        -- Theme: the heads on a header bar, section headers on 我的設定, the brass squares.
        ok(c.headBar.gfHeadFill and c.headBar:IsShown(), "the header bar")
        ok(c.editor.timeLabel.line and c.editor.raidLabel.line and c.editor.quickLabel.line, "section headers")
    end)

    test("GF-060-A 10 manager adds on someone else's raid ticket: counted, （某某加的）, the leader's 移出 wins, lapsed when demoted", function()
        local ns = login({ leader = true }) -- A guild master = 團本管理者; B leads the ticket
        local Adv, R, RW = ns.Adventure, ns.Raid, ns.RaidWish
        local id = bTicket(ns)
        local v = Adv.get(id)
        ok(Adv.canMgrAdd(v), "I may add as 團本管理者")
        ok(Adv.mgrAdd(id, F, "h"), "F (no toolkit) as healer")
        wow.advance(2)
        ok(sentWith("RMA" .. RW.addPage(id)) >= 1, "in my own RMA record")
        v = Adv.get(id)
        local r = R.roster(v)
        eq(names(r.cols.h), "測試己", "seated"); eq(r.cols.h[1].mgr, A, "（測試甲加的）")
        ok(ns.RaidUI.personText(r.cols.h[1]):find("（測試甲加的）", 1, true), "the mark")
        eq(v.left, 8, "counted (9 seats to fill, the leader on tank)")
        eq(select(2, Adv.mgrAdd(id, F, "h")), "already", "already")
        eq(select(2, Adv.mgrAdd(id, B, "d")), "already", "the leader")
        -- Change, bench, back, remove, 復原.
        ok(Adv.mgrChange(id, F, { role = "t" }), "to tank")
        eq(Adv.get(id).managed[F].role, "t", "tank")
        ok(Adv.mgrChange(id, F, { bench = true }), "bench")
        ok(Adv.get(id).waitlist[1].held, "held on the bench")
        ok(Adv.mgrRemove(id, F), "移出")
        eq(#Adv.get(id).members + #Adv.get(id).waitlist, 0, "gone")
        ok(Adv.mgrUndoLast(id), "復原 移出")
        ok(Adv.get(id).waitlist[1] and Adv.get(id).waitlist[1].a == F, "back on the bench")
        -- The leader (B) takes F out: I cannot add F back; B's 復原 (kick gone) lets it count again.
        local kick = F .. ":k:" .. ns.Share.b36(T0() + 1)
        bDecisions(ns, id, kick)
        v = Adv.get(id)
        eq(#v.members + #v.waitlist, 0, "the leader's 移出")
        eq(select(2, Adv.mgrAdd(id, F, "h")), "kicked", "團長已移出，請跟團長確認")
        eq(Adv.ADD_WHY.kicked, "團長已移出，請跟團長確認", "the words")
        bDecisions(ns, id, nil)
        ok(Adv.get(id).waitlist[1] and Adv.get(id).waitlist[1].a == F, "the leader took the 移出 back: mine counts again")
        -- The leader's own add of the same person wins (團長加的).
        bDecisions(ns, id, F .. ":m:" .. ns.Share.b36(T0() + 2), F .. ":d")
        v = Adv.get(id)
        eq(v.managed[F], nil, "not mine any more")
        eq(v.members[#v.members].a, F, "seated by the leader"); ok(v.members[#v.members].added, "團長加的")
        bDecisions(ns, id, nil, nil)
        -- Demoted (the guild master picks 只有會長 and I stop being guild master): my adds lapse.
        ok(Adv.mgrAdd(id, E, "d"), "E too")
        offer(ns, B, "RMS", rms(ns, B, "-"))
        IsGuildLeader = function() return false end
        ranks(ns, { [A] = { "會員", 2 }, [B] = { "會長", 0 } })
        ns.Adventure.refresh()
        v = Adv.get(id)
        eq(#v.members + #v.waitlist, 0, "no longer counted")
        ok(v.lapsed[E] and v.lapsed[F], "lapsed (the leader is told)")
        local by = Adv.lapsedBy(v)
        eq(#by[A], 2, "two by me")
        eq(select(2, Adv.mgrAdd(id, C, "d")), "manager", "I may not add any more")
    end)

    test("GF-060-A 11 the leader's side: （某某加的） in 名單, 改成我加的, 移出 with 復原; told when a manager adds; the added person told", function()
        local ns = login()
        local Adv, RW, RUI = ns.Adventure, ns.RaidWish, ns.RaidUI
        offer(ns, B, "RMS", rms(ns, B, 2, "會員")) -- 會員以上: C is 團本管理者
        local id = ns.Adventure.open({ dungeon = "barrow", roles = { t = 2, h = 3, d = 5 }, leaderRole = "t",
            slots = { { s = ns.Share.serverNow() + 2 * H, d = 3 * H } } })
        local ep = ns.Share.b36(T0() - ns.Share.EPOCH)
        offer(ns, C, "RMA" .. RW.addPage(id), "1;" .. id .. ":" .. F .. ":m:h:" .. ep .. "," .. id .. ":" .. E .. ":m:d:" .. ep)
        offer(ns, D, "RMA" .. RW.addPage(id), "1;" .. id .. ":" .. B .. ":m:d:" .. ep) -- D (新進) is not 團本管理者
        Adv.refresh()
        local v = Adv.get(id)
        eq(#v.members, 2, "C's two count, D's not")
        eq(v.managed[F].by, C, "by C")
        ok(v.lapsed[B], "D's is listed as lapsed")
        RUI.open(v); wow.advance(1)
        local w = RUI.window()
        ok(w.cols.h:GetText():find("（測試丙加的）", 1, true), "the mark in the column")
        ok(w.lower:GetText():find("測試丁加的 1 人已失效", 1, true), "lapsed: " .. w.lower:GetText())
        -- The notification: a manager added someone to my ticket.
        local evs = Adv.notifyEvents(v, A, nil, ns.Share.serverNow())
        local told
        for _, x in ipairs(evs) do if x.key:find("mgradd|" .. F, 1, true) then told = x end end
        ok(told and told.module == "adv_signup" and told.text:find("測試丙 把 測試己 加進了你的冒險單", 1, true), "the leader is told")
        -- 改成我加的 (from the column's menu).
        local menu = RUI.columnMenu("h")
        local adopt
        for _, it in ipairs(menu) do if it.text == "改成我加的" then adopt = it end end
        adopt.fn()
        v = Adv.get(id)
        local fRow
        for _, m in ipairs(v.members) do if m.a == F then fRow = m end end
        ok(v.added[F] and fRow and fRow.added, "團長加的 now")
        eq(v.managed[F], nil, "the manager's add steps aside")
        ok(Adv.addUndoLast(id), "復原")
        eq(Adv.get(id).managed[F].by, C, "C's again")
        -- 移出 by the leader: then C cannot add back.
        ok(Adv.leaderRemoveManaged(id, E), "移出")
        v = Adv.get(id)
        ok(v.kicked[E] and v.mgrBlocked[E], "blocked for managers")
        ok(Adv.addUndoLast(id), "復原 the 移出")
        ok(not Adv.get(id).kicked[E], "counts again")
        -- 改成我加的 for the lapsed one (bench line).
        local bm = RUI.columnMenu("bench")
        ok(bm, "the bench line's menu (lapsed)")
        -- The added person (F) is told when they have the toolkit: as F, the manager's name.
        local fv = Adv.get(id)
        local ev2 = Adv.notifyEvents(fv, F, nil, ns.Share.serverNow())
        local got
        for _, x in ipairs(ev2) do if x.key:find("added|", 1, true) then got = x end end
        ok(got and got.text:find("測試丙 把你加進了冒險單", 1, true), "the person: " .. tostring(got and got.text))
    end)

    test("GF-060-A 12 replay: their own 退出 wins; old clients see nothing; ended tickets not sent; RaidUI as manager", function()
        local ns = login({ leader = true })
        local Adv, RW, RUI = ns.Adventure, ns.RaidWish, ns.RaidUI
        local id = bTicket(ns)
        ok(Adv.mgrAdd(id, C, "d"), "C added")
        -- C withdraws by themself after the add: off the ticket, and noted.
        wow.advance(2)
        local t = ns.Share.serverNow()
        local v = Adv.encodeList({ { id = id, ac = "wd", at = t, ro = "d", rb = "" } })
        Adv.ledger:offer(C, "A", t, ns.Share.hash(v), v)
        Adv.refresh()
        local view = Adv.get(id)
        eq(#view.members, 0, "their own 退出 wins")
        ok(view.selfLeft[C] and view.selfLeftBy[C] == A, "自己退出（測試甲加的）")
        -- A 0.16.69 replay (no opts.managed): nobody added.
        local e = Adv.decodeList(Adv.ledger:get(B, "T").v)[1]
        local old = Adv.view(e, B, {}, {})
        eq(#old.members + #old.waitlist, 0, "an old client sees no manager adds")
        -- RaidUI as manager: 名單 from the right-click on B's ticket; 加人 on, 邀請 off.
        local items = ns.AdventureUI.otherMenu(Adv.get(id))
        eq(items[1].text, "名單（團本管理者）", "the menu")
        items[1].fn(); wow.advance(1)
        local w = RUI.window()
        ok(w.addButton._enabled ~= false, "加人 on")
        ok(RUI.asManager(Adv.get(id)), "as manager")
        ok(Adv.mgrAdd(id, E, "h"), "E")
        ok(RUI.columnMenu("h"), "my add's right-click")
        -- The ticket ends (cancelled) more than a day ago: not sent any more, forgotten here.
        local list = Adv.decodeList(Adv.ledger:get(B, "T").v)
        list[1].st, list[1].sa = "x", T0() - 2 * 86400
        local vv = Adv.encodeList(list)
        wow.advance(1)
        Adv.ledger:offer(B, "T", ns.Share.serverNow(), ns.Share.hash(vv), vv)
        Adv.refresh()
        eq(RW.ownAddValue(RW.addPage(id)), "1;", "nothing on the page")
        eq(RW.myAdds(false)[id], nil, "forgotten")
        -- Not on a dungeon ticket; a member who is not 團本管理者 has no menu.
        IsGuildLeader = function() return false end
        ranks(ns, { [A] = { "會員", 2 }, [B] = { "會長", 0 } })
        local id2 = bTicket(ns, 2)
        eq(#ns.AdventureUI.otherMenu(Adv.get(id2)), 0, "no 名單 for a member")
    end)

    test("GF-060-A 13 同步與診斷 (no names), 說明, the 團本 view's button, the zone function", function()
        local ns = login({ leader = true })
        local RW = ns.RaidWish
        offer(ns, C, "RW", "1;b;31406")
        RW.mark(F, { raids = "o", roles = "", slots = {} })
        local s = RW.diagText()
        ok(s:find("地深 1", 1, true) and s:find("本人設定 1", 1, true) and s:find("管理者設定 1", 1, true), s)
        ok(s:find("時區待探測", 1, true), "the time source is marked")
        for _, n in ipairs({ "測試丙", "測試己", "測試甲", "會員" }) do ok(not s:find(n, 1, true), "no names: " .. n) end
        local H = ns.Help
        for _, k in ipairs({ "roster_raidwish", "adv_raidwish", "rw_rank", "rw_mine", "rw_stats", "rw_list" }) do ok(H.TEXT[k], "help " .. k) end
        eq(H.POPUP[ns.RaidWishUI.WINDOW_NAME], "raidwish", "the window's help page")
        -- 我的團本意願 on the 團本 view only.
        local AUI = ns.AdventureUI
        if AUI.wishButton then
            AUI.setKind("raid")
            ok(AUI.wishButton:IsShown(), "shown on 團本")
            AUI.setKind("dungeon")
            ok(not AUI.wishButton:IsShown(), "hidden on 地城")
        end
        -- The wall clock: GetServerTime and this computer's zone (時間來源待探測確認).
        local wd, minute, cell = RW.wallOf(0)
        eq(wd, 4, "1970-01-01 was a Thursday (the test clock is UTC+8: 08:00)")
        eq(minute, 8 * 60, "08:00")
        eq(cell, 4 * 48 + 16, "the cell")
        eq(RW.zoneOffset(0), 8 * 3600, "the offset")
    end)
end
