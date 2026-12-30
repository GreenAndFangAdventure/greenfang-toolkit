-- GF-052-B: 龍火護符 (owner 2026-12-26 「公會統計護符需要可以自動加手動」).
-- My own toolkit reads the amulet (bags and bank) and the last quest (AT);
-- the guild master and 審核幹部 mark others by hand, everyone may mark
-- themselves (ATM). The member's own answer wins; else the newest valid
-- mark; marks from anybody else are kept and relayed but never used.
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D, E, F = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E", "0000-0000000F"
    local AMULET, HORDE_Q = 16309, 6602

    local game
    local function installGame()
        C_Item = {
            GetItemCount = function(id, bank)
                if game.noCount then return nil end
                if game.countError then error("no") end
                if id ~= AMULET then return 0 end
                return (game.bags or 0) + (bank and (game.bank or 0) or 0)
            end,
            RequestLoadItemDataByID = function() end,
        }
        C_QuestLog = {
            IsQuestFlaggedCompleted = function(id)
                if game.noQuest then return nil end
                return game.quests[id] == true
            end,
        }
    end
    local function removeGame() C_Item, C_QuestLog, IsGuildLeader = nil, nil, nil end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end

    local function member(name, a, level, rank, online)
        return { name = wow.serverName(name .. "-測試伺服器", "測試伺服器"), rank = rank or "會員", level = level, class = "戰士",
            classToken = "WARRIOR", zone = "奧格瑪", online = online ~= false, guid = "Player-" .. a }
    end
    local function roster(leaderMe)
        local r = wow.defaultRoster()
        r[2].level = 60
        r[#r + 1] = member("測試戊", E, 60)
        r[#r + 1] = member("測試己", F, 60, "會員", false)
        if leaderMe then r[1].rank, r[2].rank = "會長", "會員" end
        return r
    end
    -- opts: leader (I am the guild master), bags, bank, quests, roster, noCount, noQuest
    local function login(opts)
        opts = opts or {}
        game = { bags = opts.bags, bank = opts.bank, quests = opts.quests or {}, noCount = opts.noCount, noQuest = opts.noQuest }
        wow.reset({ roster = opts.roster or roster(opts.leader) })
        installGame()
        local leader = opts.leader == true
        IsGuildLeader = function() return leader end
        local ns = wow.login(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
        wow.advance(25) -- past the share login: the first read
        ns.Bank.invalidate()
        return ns
    end
    local function T0() return math.floor(wow.state.now) end
    local function offer(ns, a, g, v, t)
        local r = ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a)
        wow.advance(0.3)
        return r
    end
    local function marks(ns, list) return assert(ns.Attune.encodeMarks(list)) end
    local function st(ns, a) return ns.Attune.stateOf(a) end
    local function sentWith(g)
        local n = 0
        for _, s in ipairs(wow.state.sent) do if s.prefix == "GFTKS" and s.msg:find("~" .. g .. "~", 1, true) then n = n + 1 end end
        return n
    end
    local function setOfficers(ns, entries, t)
        t = t or T0()
        local d = { epoch = t, leader = B, entries = {} }
        for _, e in ipairs(entries) do d.entries[#d.entries + 1] = { a = e[1], enabled = e[2] ~= false, epoch = e[3] or t } end
        return offer(ns, B, "KO", assert(ns.Bank.encodeOfficers(d)), t)
    end
    local function press(b) eq(wow.click(b), "onclick", "the button can be pressed") end

    test("GF-052-B 1 codecs: AT and ATM round-trip; malformed, duplicated, too many and future values are refused", done(function()
        local ns = login()
        local At = ns.Attune
        eq(At.encodeAuto({ o = "h" }), "1;o=h", "AT")
        eq(At.decodeAuto("1;o=q").o, "q", "AT back")
        eq(At.decodeAuto("1;o=h,z=h").z, "h", "a gate a newer client knows is kept (not shown)")
        eq(At.decodeAuto("2;o=h"), nil, "another format")
        eq(At.decodeAuto("1;o=h,o=n"), nil, "a gate twice")
        eq(At.decodeAuto("1;"), nil, "empty")
        eq(At.decodeAuto(string.rep("x", 100)), nil, "too long")
        local v = marks(ns, { { a = C, g = "o", s = "y", t = T0() }, { a = D, g = "o", s = "c", t = T0() - 50 } })
        local d = At.decodeMarks(v)
        eq(#d .. d[1].a .. d[1].s .. (d[1].t == T0() and "t" or "?"), "2" .. C .. "yt", "ATM back")
        eq(#At.decodeMarks("1;"), 0, "no marks")
        eq(At.decodeMarks("1;" .. C .. ".oy." .. ns.Share.b36(T0() + 1000 - ns.Share.EPOCH)), nil, "from the future")
        eq(At.decodeMarks("1;" .. C .. ".oy.1," .. C .. ".on.2"), nil, "a target twice")
        eq(At.decodeMarks("1;" .. C .. ".ox.1"), nil, "an unknown mark")
        local many = {}
        for i = 1, 301 do many[i] = string.format("0000-%08X.oy.1", i) end
        eq(At.decodeMarks("1;" .. table.concat(many, ",")), nil, "301 entries")
        ok(ns.Share.isLocalGroup("AT") and ns.Share.isLocalGroup("ATM"), "both local: GF Sync leaves them out")
        eq(offer(ns, C, "AT", "9;o=h"), "invalid", "Share refuses a value the codec refuses")
        eq(ns.Share.get(C, "AT"), nil, "not stored")
    end))

    test("GF-052-B 2 my own read: amulet in the bank, quest done without it, none; cannot read is not none", done(function()
        local ns = login({ bank = 1 })
        local At = ns.Attune
        eq(st(ns, A).state, "have", "in the bank counts (GetItemCount with the bank)")
        eq(st(ns, A).src, "auto", "my toolkit's answer")
        wow.advance(35)
        eq(ns.Share.decoded(A, "AT").o, "h", "my record (in my index for the guild)")
        wow.state.sent = {}
        game.bank = 0; game.quests[HORDE_Q] = true
        wow.fire("BAG_UPDATE_DELAYED"); wow.advance(4)
        eq(st(ns, A).state, "quest", "the quest (Horde 6602) done, no amulet")
        wow.advance(35)
        ok(sentWith("AT") >= 1, "the change went out")
        game.quests[HORDE_Q] = false
        wow.fire("BAG_UPDATE_DELAYED"); wow.advance(4)
        eq(st(ns, A).state, "none", "neither")
        game.noCount, game.noQuest = true, true
        wow.fire("BAG_UPDATE_DELAYED"); wow.advance(4)
        eq(st(ns, A).state, "none", "the game says nothing now: the last answer stays")
        ok(At.stats.unread >= 1, "counted as not read")
        -- Never read at all: 還不知道, nothing sent.
        local ns2 = login({ noCount = true, noQuest = true })
        eq(st(ns2, A).state, "unknown", "no API: unknown, not none")
        wow.advance(35)
        eq(ns2.Share.get(A, "AT"), nil, "nothing to share")
        eq(sentWith("AT"), 0, "nothing sent")
        local ns3 = login({ noCount = true, quests = { [HORDE_Q] = true } })
        eq(st(ns3, A).state, "quest", "the quest alone still tells")
        game.countError = true; game.noCount = false
        ns3.Attune.readSelf()
        eq(st(ns3, A).state, "quest", "an erroring API changes nothing")
    end))

    test("GF-052-B 3 reads are merged, wait for the end of combat, and send nothing when nothing changed", done(function()
        local ns = login({ bags = 1 })
        local At = ns.Attune
        wow.advance(35)
        local reads = At.stats.reads
        wow.state.sent = {}
        for _ = 1, 10 do wow.fire("BAG_UPDATE_DELAYED"); wow.advance(0.2) end
        wow.advance(4)
        eq(At.stats.reads - reads, 1, "ten bag events: one read")
        wow.advance(35)
        eq(sentWith("AT"), 0, "the same answer: nothing goes out")
        wow.enterCombat()
        game.bags = 0
        wow.fire("BAG_UPDATE_DELAYED"); wow.advance(4)
        eq(st(ns, A).state, "have", "not read in combat")
        ok(At.pending, "waiting for the end of combat")
        wow.leaveCombat(); wow.advance(1)
        eq(st(ns, A).state, "none", "read after combat")
        wow.advance(35)
        ok(sentWith("AT") >= 1, "the change went out")
    end))

    test("GF-052-B 4 marks count from the guild master, from a member on themselves; anybody else's are kept but not used", done(function()
        local ns = login({ noCount = true, noQuest = true }) -- no answer of my own: my mark shows
        local At = ns.Attune
        eq(offer(ns, B, "ATM", marks(ns, { { a = C, g = "o", s = "y", t = T0() - 100 } })), "new", "the guild master's marks")
        local s = st(ns, C)
        eq(s.state .. "/" .. s.src .. "/" .. s.by, "have/mark/" .. B, "C has it, by B")
        eq(offer(ns, D, "ATM", marks(ns, { { a = C, g = "o", s = "n", t = T0() - 10 }, { a = D, g = "o", s = "y", t = T0() - 10 } })), "new",
            "a member's record is stored (Share must relay it)")
        eq(st(ns, C).state, "have", "D may not mark C: not used")
        local sd = st(ns, D)
        eq(sd.state .. "/" .. tostring(sd.self), "have/true", "D marked themselves")
        wow.advance(1)
        ok(At.diagText():find("不採用的標記 1", 1, true), "counted: " .. At.diagText())
        eq(At.mark(C, "y"), "no-authority", "I am a member: not others")
        eq(At.mark(A, "y"), "ok", "but myself")
        eq(st(ns, A).state .. "/" .. tostring(st(ns, A).self), "have/true", "my mark on myself")
    end))

    test("GF-052-B 5 審核幹部: marks count from their entry on; revoked, they stop; a former guild master's stop", done(function()
        local ns = login()
        local t = T0()
        setOfficers(ns, { { E, true, t - 500 } }, t - 500)
        offer(ns, E, "ATM", marks(ns, { { a = C, g = "o", s = "y", t = t - 100 }, { a = D, g = "o", s = "n", t = t - 900 } }))
        eq(st(ns, C).state, "have", "an enabled reviewer")
        eq(st(ns, D).state, "unknown", "a mark older than the reviewer's entry")
        wow.advance(5)
        setOfficers(ns, { { E, false, T0() } }, T0())
        eq(st(ns, C).state, "unknown", "revoked: their marks stop counting")
        -- The guild master marked D; then the guild changes hands (B is a member now).
        offer(ns, B, "ATM", marks(ns, { { a = D, g = "o", s = "y", t = T0() } }))
        eq(st(ns, D).state, "have", "by the guild master")
        for _, m in ipairs(wow.state.roster) do
            if m.guid == "Player-" .. B then m.rank = "會員" elseif m.guid == "Player-" .. C then m.rank = "會長" end
        end
        ns.Bank.invalidate()
        eq(st(ns, D).state, "unknown", "a former guild master's marks no longer count")
    end))

    test("GF-052-B 6 the member's own toolkit wins over any mark; the newest valid mark, and 清除, otherwise", done(function()
        local ns = login()
        offer(ns, B, "ATM", marks(ns, { { a = C, g = "o", s = "n", t = T0() - 10 } }))
        eq(st(ns, C).state, "none", "marked none")
        offer(ns, C, "AT", "1;o=h")
        local s = st(ns, C)
        eq(s.state .. "/" .. s.src, "have/auto", "C's own toolkit says it has it")
        -- The newest of two valid marks; a newer 清除 makes it unknown again (as others will see it).
        setOfficers(ns, { { E, true, T0() - 500 } }, T0() - 500)
        offer(ns, B, "ATM", marks(ns, { { a = D, g = "o", s = "y", t = T0() - 50 } }))
        offer(ns, E, "ATM", marks(ns, { { a = D, g = "o", s = "n", t = T0() - 20 } }))
        eq(st(ns, D).state, "none", "the newer mark")
        offer(ns, B, "ATM", marks(ns, { { a = D, g = "o", s = "c", t = T0() - 5 } }), T0() + 1)
        local sd = st(ns, D)
        eq(sd.state .. "/" .. sd.src, "unknown/cleared", "cleared: passed on like any mark")
        ok(ns.UI.amuletSourceText(sd):find("清除了標記", 1, true), "said so")
        eq(ns.UI.amuletWord(sd), "還沒標", "on the roster: 還沒標 (GF-061-A)")
    end))

    test("GF-052-B 7 the guild master marks, clears and takes back; the record goes out; a member who left keeps the mark for later", done(function()
        local ns = login({ leader = true })
        local At = ns.Attune
        ok(At.isManager(), "I am the guild master")
        wow.state.sent = {}
        eq(At.mark(C, "y"), "ok", "mark C")
        eq(At.mark(C, "y"), "same", "again: nothing new")
        eq(st(ns, C).state, "have", "shown at once")
        wow.advance(35)
        ok(sentWith("ATM") >= 1, "ATM went out")
        eq(At.mark(C, "n"), "ok", "changed my mind")
        eq(At.mark(C, "c"), "ok", "cleared")
        eq(st(ns, C).state, "unknown", "unknown again")
        eq(At.undo(), "ok", "復原")
        eq(st(ns, C).state, "none", "the one before")
        At.undo(); At.undo()
        eq(st(ns, C).state, "unknown", "all taken back")
        eq(At.undo(), "none", "nothing left")
        eq(At.mark(D, "y"), "ok", "D")
        ok(At.ownMarkValue():find(D, 1, true), "sent with D")
        local r = wow.state.roster
        local keep
        for i = #r, 1, -1 do if r[i].guid == "Player-" .. D then keep = table.remove(r, i) end end
        ns.Roster.collect()
        ok(not At.ownMarkValue():find(D, 1, true), "D left: not sent")
        local listed = false
        for _, row in ipairs(At.view({ allLevels = true }).rows) do if row.a == D then listed = true end end
        ok(not listed, "and not listed")
        r[#r + 1] = keep
        ns.Roster.collect()
        eq(st(ns, D).state, "have", "back: the mark is there again")
        eq(At.mark("0000-00000099", "y"), "not-found", "not in the roster")
        eq(At.mark(C, "x"), "bad", "only y / n / c")
    end))

    test("GF-052-B 8 (GF-061-A) on the roster: 有／沒有／還沒標 by the filter, every level, name and online with it; the menu marks, no confirmation", done(function()
        local ns = login({ leader = true, bags = 1 })
        ns.Framework.open("roster")
        ns.UI.refresh(true)
        local UI = ns.UI
        eq(ns.AttuneUI, nil, "no 龍火護符 window")
        local function tick(k) UI.amuletChecks[k]._scripts.OnClick(UI.amuletChecks[k]) end
        local function count() return UI.countText:GetText() end
        local function memberOf(a) for _, m in ipairs(ns.Roster.current().members) do if m.guid == "Player-" .. a then return m end end end
        -- The diag line still counts the 60s (乙, 戊, 己), 沒有 with 任務做完 in it.
        local v = ns.Attune.view({})
        eq(v.counts.total, 3, "60s only: 乙, 戊, 己")
        ok(ns.Attune.diagText():find("（60 級）", 1, true), "said so")
        -- The roster: every level, no 60 limit of its own.
        tick("have")
        eq(count(), "1/6", "有: me (my bags)")
        local found = false
        for _, it in ipairs(UI.memberMenuItems(memberOf(C))) do if it.key == "amulet" then found = true end end
        ok(found, "丙 can be marked")
        local mine = UI.amuletSubItems(memberOf(A))
        eq(mine[2].text, UI.AMULET_AUTO, "no 有／沒有 where the member's own toolkit answers")
        for _, it in ipairs(UI.amuletSubItems(memberOf(C))) do if it.key == "amulet-y" then it.fn() end end
        eq(wow.popup(), nil, "no confirmation")
        wow.advance(0.5) -- Attune.onChange is coalesced (0.2 s), then the list follows
        eq(count(), "2/6", "counted at once")
        ok(UI.amuletSaid:find("標成「有」", 1, true), "said")
        tick("have"); tick("unknown")
        eq(count(), "4/6", "還沒標: the rest")
        tick("unknown")
        -- With the name search and 在線.
        tick("have")
        UI.searchBox:SetText("丙"); UI.searchBox._scripts.OnTextChanged(UI.searchBox); wow.advance(1)
        eq(count(), "1/6", "a name")
        UI.searchBox:SetText(""); UI.searchBox._scripts.OnTextChanged(UI.searchBox); wow.advance(1)
        UI.onlineCheck._scripts.OnClick(UI.onlineCheck)
        eq(count(), "1/6", "online only: me (丙 is offline)")
        UI.onlineCheck._scripts.OnClick(UI.onlineCheck)
        UI.amuletUndo()
        wow.advance(0.5)
        eq(count(), "1/6", "復原")
    end))

    test("GF-052-B 9 not sharing: my answer is withdrawn, still shown to me; on again: back", done(function()
        local ns = login({ bags = 1 })
        wow.advance(35)
        ok(ns.Share.get(A, "AT"), "shared")
        eq(ns.Attune.setShare(false), "ok", "off")
        wow.advance(6)
        eq(ns.Share.get(A, "AT"), nil, "withdrawn")
        ok(ns.Share.store().tomb[A] and ns.Share.store().tomb[A].AT, "a tombstone goes out")
        eq(st(ns, A).state, "have", "I still see mine")
        ok(ns.Attune.diagText():find("不分享", 1, true), "diag")
        eq(GreenFangToolkitDB.attune.chars["Player-" .. A].noShare, true, "kept")
        eq(ns.Attune.setShare(true), "ok", "on")
        wow.advance(6)
        eq(ns.Share.decoded(A, "AT").o, "h", "shared again")
        ns.Attune.mark(A, "y")
        wow.advance(35)
        local sv = wow.serializeSV("S", GreenFangToolkitDB.sync or {})
        ok(not sv:find("1;o=h", 1, true) and not sv:find(".oy.", 1, true), "not in GF Sync's outbox")
    end))

    test("GF-052-B 10 old saves and an old toolkit: no attune table, a damaged one; another client's guard", done(function()
        local ns = login({ saved = { GreenFangToolkitDB = { attune = "broken" } }, bags = 1 })
        eq(st(ns, A).state, "have", "a damaged table is replaced")
        eq(type(GreenFangToolkitDB.attune.chars), "table", "rebuilt")
        -- Somebody sends a value under my id while I am online: mine goes out again.
        wow.advance(35)
        local mine = ns.Share.get(A, "AT")
        ns.Share.onMessage("GFTKS", "S1~V~" .. A .. "~AT~" .. ns.Share.b36(T0() + 5) .. "~" .. ns.Share.hash("1;o=n") .. "~1;o=n",
            "GUILD", "測試丁-測試伺服器")
        wow.advance(3)
        eq(ns.Share.decoded(A, "AT").o, "h", "not taken: my own answer stays")
        ok(mine ~= nil, "had one")
    end))

    test("GF-052-B 11 250 members and 20 markers: one merge per change, quick", done(function()
        local r = roster(false)
        for i = 1, 244 do r[#r + 1] = member("會員" .. i, string.format("0000-%08X", 0x3000 + i), (i % 2 == 0) and 60 or 40) end
        local ns = login({ roster = r })
        local ids = {}
        for _, m in ipairs(r) do ids[#ids + 1] = m.guid:sub(8) end
        setOfficers(ns, (function() local e = {} for i = 1, 10 do e[i] = { ids[10 + i], true, T0() - 9999 } end return e end)(), T0() - 9999)
        for k = 1, 20 do
            local list = {}
            for i = 1, 250 do list[i] = { a = ids[i], g = "o", s = (i + k) % 3 == 0 and "n" or "y", t = T0() - 1000 + k } end
            offer(ns, ids[k + 5], "ATM", marks(ns, list))
        end
        local At = ns.Attune
        At.resetCache()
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
        ok(v.counts.have + v.counts.none > 200, "the marks of reviewers count")
        local big = {}
        for i = 1, 250 do big[i] = { a = ids[i], g = "o", s = "y", t = T0() } end
        local val = marks(ns, big)
        ok(#val <= At.MAX_MARK_VALUE, "250 marks fit in one value: " .. #val .. " bytes")
        ok(not At.diagText():find("會員", 1, true), "the diag line has no names")
    end))

    test("GF-052-B 12 help words: two sentences at most", done(function()
        local ns = login()
        for _, k in ipairs({ "roster_list", "roster_more", "prof_amulet" }) do
            local x = ns.Help.TEXT[k]
            ok(x and x[1] ~= "" and x[2] ~= "", k)
            local _, n = x[2]:gsub("。", "")
            ok(n <= 2, k .. ": " .. n .. " sentences")
        end
        eq(ns.Attune.GATES[1].item, AMULET, "the item")
        eq(#ns.Attune.GATES, 1, "only this one now")
    end))
end
