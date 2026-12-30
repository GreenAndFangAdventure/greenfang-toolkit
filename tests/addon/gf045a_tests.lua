-- GF-045-A: 公會倉庫 (the item tabs of the game's guild bank) as one more
-- source of 臨時黑箱's stock (owner 2026-12-19). Read only while I have the
-- guild bank open; one record per tab (KG1 .. KG8), the newest reading by a
-- roster member counts; the guild master may turn a tab off (KGS); shown in
-- 庫存, on 調貨看板 and on its own page. A tab not read is never 0.
-- Offline only (made-up names, GUIDs and items); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, X = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-000000FF"
    local CLOTH, ORE, HERB = 2589, 2770, 765

    -- The fake guild bank. V.tabs = what the server has: { { name, view, { { id, qty }, ... } } };
    -- V.client = what has arrived (a tab not asked for reads as empty).
    local V, saved
    local NAMES = { "GetNumGuildBankTabs", "GetGuildBankTabInfo", "GetCurrentGuildBankTab", "QueryGuildBankTab",
        "GetGuildBankItemInfo", "GetGuildBankItemLink", "IsGuildLeader", "C_Item", "GuildBankFrame" }
    local function install(opts)
        if not saved then
            saved = {}
            for _, n in ipairs(NAMES) do saved[n] = _G[n] or false end
        end
        V = { tabs = opts.tabs or {}, client = {}, queries = {}, reads = 0, current = 1, delay = 0.1, noLink = {} }
        GetNumGuildBankTabs = function() return #V.tabs end
        GetGuildBankTabInfo = function(i)
            local t = V.tabs[i]
            if not t then return nil, nil, nil, nil, 0, 0, false end
            return t[1], 134400, t[2], t[2], 10, 10, false
        end
        GetCurrentGuildBankTab = function() return V.current end
        QueryGuildBankTab = function(tab)
            V.queries[#V.queries + 1] = tab
            if V.silent and V.silent[tab] then return end
            C_Timer.After(V.delay, function() V.arrive(tab) end)
        end
        V.arrive = function(tab) V.client[tab] = V.tabs[tab][3]; wow.fire("GUILDBANKBAGSLOTS_CHANGED") end
        GetGuildBankItemInfo = function(tab, slot)
            V.reads = V.reads + 1
            local it = V.client[tab] and V.client[tab][slot]
            if not it then return nil, 0, false, false, nil end
            return 134939, it[2], false, false, 1
        end
        GetGuildBankItemLink = function(tab, slot)
            local it = V.client[tab] and V.client[tab][slot]
            if not it or V.noLink[it[1]] then return nil end
            return "|cffffffff|Hitem:" .. it[1] .. "::::::::|h[物品]|h|r"
        end
        C_Item = {
            GetItemIconByID = function() return 134939 end,
            GetItemNameByID = function(id) return "物品" .. id end,
            RequestLoadItemDataByID = function() end,
            GetItemInfoInstant = function(id) return id, "類別", "子類別", "", 134939, 5, 0 end,
        }
        if opts.noApi then for i = 1, 6 do _G[NAMES[i]] = nil end end
        IsGuildLeader = function() return opts.leader == true end
    end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            if saved then for _, n in ipairs(NAMES) do _G[n] = saved[n] or nil end end
            saved = nil
            if not okRun then error(err, 0) end
        end
    end

    -- leader = true: I am the guild master (else it is B).
    local function login(opts)
        opts = opts or {}
        local r = opts.roster or wow.defaultRoster()
        if opts.leader and not opts.roster then r[1].rank, r[2].rank = "會長", "會員" end
        wow.reset({ roster = r, inGuild = opts.inGuild, now = opts.now })
        install(opts)
        local ns = wow.loadAddon(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(opts.wait or 120)
        wow.state.sent = {}
        ns.Bank.invalidate()
        return ns
    end
    local function open() wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 10) end
    local function close() wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 10) end
    local function visit(s) open(); wow.advance(s or 20); close(); wow.advance(1) end
    local function press(b) eq(wow.click(b), "onclick", "the button can be pressed") end
    local function T0() return math.floor(wow.state.now) end
    local function offer(ns, a, g, v, t) return ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a) end
    local function value(ns, n, t, tabs, more) return ns.GuildStock.encode({ tabs = tabs or 2, t = t or T0(), n = n, more = more or 0 }) end
    local function setting(ns, a, e, epoch) return ns.GuildStock.encodeSet({ epoch = epoch, leader = a, e = e }) end
    local function rowOf(ns, id)
        for _, r in ipairs((ns.BankStock.rows())) do if r.itemID == id then return r end end
        return nil
    end
    local function sentGroups(g)
        local n = 0
        for _, m in ipairs(wow.state.sent) do
            for _, x in pairs(m) do if type(x) == "string" and x:find("~" .. g .. "~", 1, true) then n = n + 1 end end
        end
        return n
    end

    ---------------------------------------------------------------------------
    -- 1. Reading
    ---------------------------------------------------------------------------

    test("GF-045-A 1 a visit reads every tab I may see, adds up stacks, tells the guild items and counts only", done(function()
        local ns = login({ tabs = { { "材料", true, { { CLOTH, 20 }, { CLOTH, 5 }, { ORE, 3 } } }, { "藥草", true, { { HERB, 7 } } } } })
        local GS = ns.GuildStock
        eq(GS.view().count, 0, "nobody has seen the bank")
        visit()
        local v = GS.view()
        eq(v.count, 2, "two tabs")
        eq(v.tabs[1].n[CLOTH], 25, "two stacks")
        eq(v.tabs[1].n[ORE], 3, "ore")
        eq(v.tabs[2].n[HERB], 7, "the second tab")
        eq(v.tabs[1].own, true, "I saw it")
        local rec = ns.Share.get(A, "KG1")
        ok(rec and rec.v:match("^1;2;[0-9a-z]+;0;[0-9a-z.,]+$"), "the value: " .. tostring(rec and rec.v))
        ok(not rec.v:find("材料", 1, true), "no tab name in it")
        eq(GS.tabName(1), "材料", "the name stays on this computer")
        ok(ns.Share.isLocalGroup("KG1") and ns.Share.isLocalGroup("KGS"), "GF Sync does not upload them")
        wow.advance(40)
        ok(sentGroups("KG1") >= 1, "sent to the guild")
    end))

    test("GF-045-A 2 a tab that has not arrived is never 0: no answer = 還沒看過; an empty tab is asked twice", done(function()
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 } } }, { "二", true, {} }, { "三", true, { { ORE, 9 } } } } })
        local GS = ns.GuildStock
        V.silent = { [3] = true }
        visit(30)
        local v = GS.view()
        eq(v.tabs[1].n[CLOTH], 4, "tab 1")
        eq(v.tabs[2].state, "data", "tab 2 was read")
        eq(v.tabs[2].kinds, 0, "and is empty")
        eq(v.tabs[3].state, "unseen", "tab 3 gave no answer")
        eq(GS.stateText(v.tabs[3]), "還沒看過", "in words")
        local asked = { 0, 0, 0 }
        for _, t in ipairs(V.queries) do asked[t] = asked[t] + 1 end
        eq(asked[1], 1, "asked once"); eq(asked[2], 2, "empty: twice"); eq(asked[3], 2, "silent: twice")
        eq(GS.stats.noanswer, 1, "counted")
    end))

    test("GF-045-A 3 an answer for another tab does not make the asked one empty", done(function()
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 } } }, { "二", true, { { ORE, 9 } } } } })
        V.delay = 1.5 -- slow server
        open()
        wow.advance(1.1)
        V.arrive(1) -- the game's own request for the tab in view
        wow.advance(0.5) -- tab 1 read, tab 2 asked
        wow.fire("GUILDBANKBAGSLOTS_CHANGED") -- nothing of tab 2 in it
        wow.advance(20)
        close(); wow.advance(1)
        local v = ns.GuildStock.view()
        eq(v.tabs[1].n[CLOTH], 4, "tab 1")
        eq(v.tabs[2].n and v.tabs[2].n[ORE], 9, "tab 2 as it is")
    end))

    test("GF-045-A 4 a tab my rank may not see is not asked, not shared, not 0; others' reading of it counts", done(function()
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 } } }, { "二", false, { { ORE, 9 } } } } })
        local GS = ns.GuildStock
        visit()
        for _, t in ipairs(V.queries) do ok(t == 1, "only tab 1 asked") end
        eq(GS.view().tabs[2].state, "noperm", "my rank")
        eq(ns.Share.get(A, "KG2"), nil, "nothing sent about it")
        eq(rowOf(ns, ORE), nil, "no row")
        eq(offer(ns, C, "KG2", value(ns, { [ORE] = 9 })), "new", "C saw it")
        eq(GS.view().tabs[2].n[ORE], 9, "counts")
    end))

    test("GF-045-A 5 nothing in combat; it goes on when combat ends; closing keeps what was read", done(function()
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 } } }, { "二", true, { { ORE, 9 } } } } })
        wow.state.combat = true
        open(); wow.advance(5)
        eq(#V.queries, 0, "not asked in combat"); eq(V.reads, 0, "not read in combat")
        wow.state.combat = false
        wow.fire("PLAYER_REGEN_ENABLED")
        wow.advance(0.15)
        wow.state.combat = true -- the answer of tab 1 comes in combat
        wow.advance(3)
        eq(V.reads, 0, "still not read")
        local q = #V.queries
        wow.advance(10)
        eq(#V.queries, q, "nor asked again")
        wow.state.combat = false
        V.silent = { [2] = true }
        wow.fire("PLAYER_REGEN_ENABLED")
        wow.advance(1) -- tab 1 read, tab 2 asked
        close(); wow.advance(1)
        eq(ns.GuildStock.view().tabs[1].n and ns.GuildStock.view().tabs[1].n[CLOTH], 4, "tab 1 counts")
        eq(ns.GuildStock.view().tabs[2].state, "unseen", "tab 2 was not read")
        local reads = V.reads
        wow.fire("GUILDBANKBAGSLOTS_CHANGED"); wow.advance(5)
        eq(V.reads, reads, "nothing read once closed")
    end))

    test("GF-045-A 6 a change while the bank is open is read again; the last stack taken = empty", done(function()
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 } } } } })
        local GS = ns.GuildStock
        open(); wow.advance(10)
        eq(GS.view().tabs[1].n[CLOTH], 4, "before")
        V.tabs[1][3] = { { CLOTH, 1 } }; V.arrive(1); wow.advance(1)
        eq(GS.view().tabs[1].n[CLOTH], 1, "took 3")
        V.tabs[1][3] = {}; V.arrive(1); wow.advance(0.5)
        eq(GS.view().tabs[1].n[CLOTH], 1, "looks empty: not yet believed")
        wow.advance(2)
        eq(GS.view().tabs[1].kinds, 0, "still empty a second later: it is")
        eq(rowOf(ns, CLOTH), nil, "the row is gone")
        close()
    end))

    test("GF-045-A 7 items the client cannot name yet are looked at again, then told as left out", done(function()
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 }, { ORE, 2 } } } } })
        V.noLink[ORE] = true
        visit()
        local e = ns.GuildStock.view().tabs[1]
        eq(e.n[CLOTH], 4, "cloth"); eq(e.more, 1, "one stack left out")
        ok(ns.GuildStock.stateText(e):find("還有 1 格讀不到", 1, true), "said")
    end))

    test("GF-045-A 8 no tabs yet, or a client without the functions: nothing read, nothing shared", done(function()
        local ns = login({ tabs = {} })
        visit()
        eq(ns.GuildStock.lastVisit, "notabs", "no tabs")
        eq(#V.queries, 0, "nothing asked")
        eq(ns.GuildStock.view().count, 0, "still nobody")
        local ns2 = login({ tabs = {}, noApi = true })
        visit()
        eq(ns2.GuildStock.lastVisit, "noapi", "no functions")
    end))

    ---------------------------------------------------------------------------
    -- 2. Sharing
    ---------------------------------------------------------------------------

    test("GF-045-A 9 the newest reading by a roster member wins; older copies go and do not come back; a stranger's never counts", done(function()
        local ns = login({ tabs = {} })
        local GS = ns.GuildStock
        local t = T0()
        local old = value(ns, { [CLOTH] = 10 }, t - 500)
        offer(ns, B, "KG1", old, t - 500)
        offer(ns, C, "KG1", value(ns, { [CLOTH] = 6 }, t - 100), t - 100)
        offer(ns, X, "KG1", value(ns, { [CLOTH] = 999 }, t), t)
        eq(GS.view().tabs[1].n[CLOTH], 6, "C's, the newest in the roster")
        eq(rowOf(ns, CLOTH).total, 6, "not added up over readers")
        wow.advance(1)
        eq(ns.Share.get(B, "KG1"), nil, "B's older copy is forgotten")
        eq(offer(ns, B, "KG1", old, t - 500), "invalid", "and refused")
        eq(GS.view().tabs[1].n[CLOTH], 6, "unchanged")
    end))

    test("GF-045-A 10 what is known already is not sent again within half an hour; a change is", done(function()
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 } } } } })
        local GS = ns.GuildStock
        offer(ns, C, "KG1", value(ns, { [CLOTH] = 4 }, T0(), 1))
        visit()
        eq(ns.Share.get(A, "KG1"), nil, "C said it a moment ago")
        wow.advance(1900)
        visit()
        ok(ns.Share.get(A, "KG1") ~= nil, "half an hour later the time is renewed")
        V.tabs[1][3] = { { CLOTH, 3 } }
        visit()
        eq(GS.view().tabs[1].n[CLOTH], 3, "a change at once")
    end))

    test("GF-045-A 11 right after login a reading waits for the guild's settings", done(function()
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 } } } }, wait = 25 })
        visit(8)
        eq(ns.Share.get(A, "KG1"), nil, "not sent yet")
        local t = T0()
        offer(ns, B, "KGS", setting(ns, B, { [1] = { on = false, epoch = t } }, t), t)
        wow.advance(120)
        eq(ns.Share.get(A, "KG1"), nil, "the tab is off: never sent")
        eq(ns.GuildStock.view().tabs[1].state, "closed", "closed")
        local ns2 = login({ tabs = { { "一", true, { { CLOTH, 4 } } } }, wait = 25 })
        visit(8)
        wow.advance(120)
        ok(ns2.Share.get(A, "KG1") ~= nil, "no settings: sent a little later")
    end))

    test("GF-045-A 12 bad values are refused", done(function()
        local ns = login({ tabs = {} })
        local GS, b = ns.GuildStock, ns.Share.b36
        local t = b(T0())
        ok(GS.decode(1, "1;2;" .. t .. ";0;"), "an empty tab is fine")
        for _, v in ipairs({ "", "2;2;" .. t .. ";0;", "1;9;" .. t .. ";0;", "1;0;" .. t .. ";0;", "1;2;;0;", "1;2;" .. t .. ";;",
            "1;2;" .. t .. ";0;1.0", "1;2;" .. t .. ";0;1.1,1.2", "1;2;" .. t .. ";0;a", "1;2;" .. b(T0() + 9999) .. ";0;",
            "1;2;" .. t .. ";0;1.1;", "1;2;" .. t .. ";zz;" }) do eq(GS.decode(1, v), nil, "refused: " .. v) end
        eq(GS.decode(3, "1;2;" .. t .. ";0;"), nil, "tab 3 of 2")
        eq(GS.decodeSet("1;" .. t .. ";" .. B .. ";1,0," .. t .. "/1,1," .. t), nil, "a tab twice")
        eq(GS.decodeSet("1;" .. t .. ";" .. B .. ";9,0," .. t), nil, "no tab 9")
        eq(ns.Share.codecFor("KG9"), nil, "no group KG9"); eq(ns.Share.codecFor("KG0"), nil, "nor KG0")
        -- 98 different items: the value fits and comes back the same.
        local n = {}
        for i = 1, 98 do n[200000 + i * 37] = 1000 + i end
        local v = value(ns, n)
        ok(#v <= GS.MAX_VALUE, "size " .. #v)
        eq(GS.decode(1, v).kinds, 98, "a full tab")
    end))

    test("GF-045-A 13 0.16.61 and older: the groups are unknown there, not stored", done(function()
        local ns = login({ tabs = {} })
        local v = value(ns, { [CLOTH] = 1 })
        local keep = ns.Share.codecs
        ns.Share.codecs = {}
        for _, c in ipairs(keep) do
            if c.name ~= "GUILD_BANK_ITEMS" and c.name ~= "GUILD_BANK_SETTINGS" then ns.Share.codecs[#ns.Share.codecs + 1] = c end
        end
        eq(#ns.Share.codecs, #keep - 2, "two groups fewer")
        local a, b = offer(ns, C, "KG1", v), offer(ns, B, "KGS", setting(ns, B, {}, T0()))
        ns.Share.codecs = keep
        eq(a, "invalid", "KG1 not stored"); eq(b, "invalid", "KGS not stored")
        eq(offer(ns, C, "KG1", v), "new", "here it is")
    end))

    ---------------------------------------------------------------------------
    -- 3. The guild master's switch
    ---------------------------------------------------------------------------

    test("GF-045-A 14 the master turns a tab off: gone here and refused; on again: only readings after that", done(function()
        local ns = login({ leader = true, wait = 400, tabs = { { "一", true, { { CLOTH, 4 } } }, { "二", true, { { ORE, 9 } } } } })
        local GS = ns.GuildStock
        visit()
        offer(ns, C, "KG2", value(ns, { [ORE] = 8 }, T0()))
        eq(GS.setShared(2, false), "ok", "off")
        eq(GS.view().tabs[2].state, "closed", "closed at once")
        eq(rowOf(ns, ORE), nil, "no row")
        wow.advance(2)
        eq(ns.Share.get(A, "KG2"), nil, "my copy is gone"); eq(ns.Share.get(C, "KG2"), nil, "C's too")
        eq(offer(ns, C, "KG2", value(ns, { [ORE] = 8 }, T0())), "invalid", "refused")
        ok(sentGroups("KGS") >= 1, "the setting went out")
        local q = #V.queries
        visit()
        for i = q + 1, #V.queries do ok(V.queries[i] ~= 2, "a closed tab is not asked") end
        local before = value(ns, { [ORE] = 8 }, T0())
        wow.advance(5)
        eq(GS.setShared(2, true), "ok", "on again")
        eq(GS.view().tabs[2].state, "unseen", "還沒看過 until somebody looks")
        eq(offer(ns, C, "KG2", before), "invalid", "a reading from before does not count")
        visit()
        eq(GS.view().tabs[2].n and GS.view().tabs[2].n[ORE], 9, "read anew")
        eq(GS.setShared(2, true), "same", "nothing to change")
    end))

    test("GF-045-A 15 a member follows the current master only; nobody else can change it", done(function()
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 } } } } })
        local GS = ns.GuildStock
        visit()
        eq(GS.setShared(1, false), "no-authority", "not me")
        local t = T0()
        offer(ns, C, "KGS", setting(ns, C, { [1] = { on = false, epoch = t } }, t), t)
        eq(GS.view().tabs[1].state, "data", "C is not the master")
        offer(ns, B, "KGS", setting(ns, C, { [1] = { on = false, epoch = t } }, t), t)
        eq(GS.view().tabs[1].state, "data", "a list naming another master")
        offer(ns, B, "KGS", setting(ns, B, { [1] = { on = false, epoch = t + 1 } }, t + 1), t + 1)
        eq(GS.view().tabs[1].state, "closed", "the master's")
        eq(rowOf(ns, CLOTH), nil, "the items are gone from my list")
        wow.advance(1)
        eq(ns.Share.get(A, "KG1"), nil, "and from my save")
        -- The same settings lost from the store: still closed (the last ones are kept).
        ns.Share.dropRecord(B, "KGS")
        GS.invalidate()
        eq(GS.isClosed(1), true, "stays closed")
    end))

    test("GF-045-A 16 a new master goes on with the closed tabs, under their own name", done(function()
        local ns = login({ tabs = {} })
        local t = T0()
        offer(ns, B, "KG1", value(ns, { [CLOTH] = 4 }, t, 3))
        offer(ns, B, "KGS", setting(ns, B, { [3] = { on = false, epoch = t } }, t), t)
        eq(ns.GuildStock.isClosed(3), true, "B closed tab 3")
        wow.state.roster[1].rank, wow.state.roster[2].rank = "會長", "會員"
        IsGuildLeader = function() return true end
        wow.advance(400)
        ns.Bank.invalidate()
        eq(ns.GuildStock.isClosed(3), true, "still closed")
        wow.fire("GUILD_ROSTER_UPDATE"); wow.advance(40)
        local rec = ns.Share.get(A, "KGS")
        local s = rec and ns.GuildStock.decodeSet(rec.v)
        ok(s and s.leader == A and s.e[3] and not s.e[3].on, "mine now")
    end))

    test("GF-045-A 17 someone else's version under the master's id is written over", done(function()
        local ns = login({ leader = true, wait = 400, tabs = { { "一", true, { { CLOTH, 4 } } } } })
        local GS = ns.GuildStock
        eq(GS.setShared(1, false), "ok", "off")
        wow.advance(10)
        local t = T0()
        offer(ns, A, "KGS", setting(ns, A, { [1] = { on = true, epoch = t } }, t), t)
        eq(GS.isClosed(1), true, "my own setting stays here")
        wow.advance(5)
        local s = GS.decodeSet(ns.Share.get(A, "KGS").v)
        eq(s.e[1].on, false, "sent again as I left it"); ok(s.epoch > t, "newer than the other")
    end))

    test("GF-045-A 18 the master on a new computer waits for their own settings in the login window", done(function()
        local ns = login({ leader = true, wait = 30, tabs = {} })
        local GS = ns.GuildStock
        eq(GS.setShared(1, false), "wait", "may still come from the guild")
        local t = T0() - 5000
        offer(ns, A, "KGS", setting(ns, A, { [4] = { on = false, epoch = t } }, t), t)
        eq(GS.setShared(1, false), "ok", "now it is here")
        eq(GS.isClosed(4), true, "tab 4 stays closed"); eq(GS.isClosed(1), true, "tab 1 too")
    end))

    ---------------------------------------------------------------------------
    -- 4. 庫存, 調貨看板, the page
    ---------------------------------------------------------------------------

    -- B names C custodian with 10 cloth in the bags.
    local function keeper(ns)
        local Stock, t = ns.BankStock, T0()
        offer(ns, B, "K", ns.Bank.encode({ epoch = t, leader = B, entries = { { a = C, kinds = "bk", enabled = true, epoch = t } } }), t)
        offer(ns, C, "KSB", (Stock.encodePart({ [CLOTH] = 10 })), t)
        offer(ns, C, "KS", Stock.encodeHead({ bags = "1", tabs = {} }), t)
    end

    test("GF-045-A 19 庫存: one row with the custodians' and 公會倉庫's together, and where each part is", done(function()
        local ns = login({ tabs = {} })
        keeper(ns)
        offer(ns, B, "KG1", value(ns, { [CLOTH] = 5, [ORE] = 3 }))
        offer(ns, B, "KG2", value(ns, { [CLOTH] = 2 }))
        local K, UI = ns.BankStock, ns.BankUI
        local r = rowOf(ns, CLOTH)
        eq(r.total, 17, "10 + 5 + 2")
        eq(K.whoText(r), ns.shortName(ns.Share.memberFor(C).name) .. "、公會倉庫", "who has it")
        ok(K.whereText(r):find("公會倉庫 第 1 頁 5、第 2 頁 2", 1, true), "where: " .. K.whereText(r))
        eq(ns.BankRequests.itemAvailable(r), 10, "only the custodian's part can be asked for")
        eq(#K.contactChoices(r), 1, "公會倉庫 is nobody to whisper")
        eq(#UI.requestChoices(r), 1, "nor to ask")
        local o = rowOf(ns, ORE)
        eq(K.whoText(o), "公會倉庫", "only there")
        local can, why = UI.requestState(o)
        eq(can, false, "no 申領"); eq(why, "guild", "why")
        ok(UI.askWhyText(why):find("自己去公會倉庫領", 1, true), "said")
        eq(#K.filter({ holder = ns.GuildStock.HOLDER_ID }), 2, "the 保管人 filter has it")
        eq(K.filter({ holder = ns.GuildStock.HOLDER_ID, q = tostring(CLOTH) })[1].total, 7, "its part alone")
        eq(#K.filter({ online = true }), 0, "只看在線的保管人: C is offline, 公會倉庫 is no custodian")
        -- GF-063-A: the 庫存 list is gone; 調貨看板 (種類＝黑箱) says it.
        local SUI = ns.SupplyUI
        K.invalidate()
        ns.Framework.open("supply")
        SUI.setTab("guild"); SUI.setKind("have") -- GF-063-B: 有貨, both places (臨時黑箱 alone hides 公會倉庫's line)
        local found
        for i, d in ipairs(SUI.state.items) do if d.itemID == CLOTH then SUI.select(i); found = d end end
        ok(found, "on the board")
        local box, vault
        for _, w in ipairs(SUI.detailRowList()) do
            if w:IsShown() then
                if w.name:GetText() == SUI.STOCK_NAME then box = w elseif w.name:GetText() == ns.GuildStock.NAME then vault = w end
            end
        end
        ok(box and (box.note:GetText() or ""):find("可申領 10", 1, true), "the 黑箱 line says 可申領: " .. tostring(box and box.note:GetText()))
        ok(vault and (vault.note:GetText() or ""):find("第 1 頁 5", 1, true), "the 公會倉庫 line says where: " .. tostring(vault and vault.note:GetText()))
        -- 保管人 on the board: 公會倉庫 alone.
        SUI.setHolder(ns.GuildStock.HOLDER_ID)
        eq(#SUI.state.items, 2, "公會倉庫 has both")
        SUI.setHolder("online")
        eq(#SUI.state.items, 0, "只看在線的: C offline, 公會倉庫 is no custodian")
        SUI.setHolder("all")
        local tip = table.concat(UI.tipLines(r), "\n")
        ok(tip:find("公會倉庫 第 1 頁 5、第 2 頁 2｜剛剛看到", 1, true), "the tooltip: " .. tip)
    end))

    test("GF-045-A 20 without any custodian the stock still lists 公會倉庫", done(function()
        local ns = login({ tabs = {} })
        offer(ns, B, "KG1", value(ns, { [ORE] = 3 }))
        eq(rowOf(ns, ORE).total, 3, "there")
        -- GF-063-A: on 調貨看板, where the stock is listed now (GF-063-B: 存放地點＝公會倉庫).
        ns.BankStock.invalidate()
        ns.Framework.open("supply"); ns.SupplyUI.setTab("guild"); ns.SupplyUI.setPlace("vault")
        eq(#ns.SupplyUI.state.items, 1, "on the board")
        eq(ns.SupplyUI.stockEmpty(), nil, "not said to be empty")
    end))

    test("GF-045-A 21 調貨看板: a 公會倉庫 line of its own, no 聯絡, no 申領; the 黑箱 part as before", done(function()
        local ns = login({ tabs = {} })
        keeper(ns)
        offer(ns, B, "KG1", value(ns, { [CLOTH] = 5, [ORE] = 3 }))
        local UI = ns.SupplyUI
        ns.Framework.open("supply")
        UI.setTab("guild"); UI.refresh()
        local at = {}
        for i, d in ipairs(UI.state.items) do at[d.itemID] = i end
        ok(at[CLOTH] and at[ORE], "both items")
        local cloth, ore = UI.state.items[at[CLOTH]], UI.state.items[at[ORE]]
        -- GF-063-B: 臨時黑箱 and 公會倉庫 are a column each (was one 黑箱 column, 15 個).
        eq(cloth.cells[3], "10 個", "臨時黑箱"); eq(cloth.cells[4], "5 個", "公會倉庫"); eq(cloth.cells[5], "10 個", "可申領: the custodian's")
        eq(ore.cells[3], "", "no custodian"); eq(ore.cells[4], "3 個", "ore"); eq(ore.cells[5], "", "nothing to ask for")
        eq(ore.cells[6], "自取", "not 離線")
        ok(ore.stockLine:find("公會倉庫 3 個", 1, true), "marked: " .. ore.stockLine)
        ok(cloth.stockLine:find("10 個（1 位保管人", 1, true) and cloth.stockLine:find("公會倉庫 5 個", 1, true), cloth.stockLine)
        UI.select(at[CLOTH])
        local vault, box
        for _, r in ipairs(UI.detailRowList()) do
            if r:IsShown() then
                if r.name:GetText() == "公會倉庫" then vault = r elseif r.name:GetText() == UI.STOCK_NAME then box = r end
            end
        end
        ok(vault and box, "two lines")
        eq(box.what:GetText(), "共 10", "the 黑箱 part"); ok(box.ask:IsShown(), "with 申領")
        eq(vault.what:GetText(), "共 5", "公會倉庫's part")
        ok(not vault.contact:IsShown() and not vault.ask:IsShown(), "no buttons")
        ok(vault.note:GetText():find("第 1 頁 5｜自己去公會倉庫領", 1, true), "where: " .. tostring(vault.note:GetText()))
        eq(#UI.filterRows(UI.state.base, { search = "公會倉庫", kind = "all", scope = "all" }, "guild"), 2, "found by its name")
    end))

    test("GF-045-A 22 the 公會倉庫 page: every tab in words, the master's switch asks before turning off", done(function()
        local ns = login({ leader = true, wait = 400, tabs = { { "一", true, { { CLOTH, 4 } } }, { "二", false, {} }, { "三", true, {} } } })
        local UI, P = ns.BankUI, ns.GuildStockUI
        ns.Framework.open("bank")
        -- GF-063-A: a page button of its own (was a button on the 庫存 list).
        local btn
        for _, b in ipairs(UI.controls.views.buttons) do if b.key == "guildstock" then btn = b end end
        ok(btn and btn:IsShown() and btn:GetText() == "公會倉庫", "in the row of page buttons")
        press(btn)
        eq(UI.controls.view, "guildstock", "opened")
        ok(not UI.viewError, "no error: " .. tostring(UI.viewError))
        ok(not P.c.rows[1]:IsShown() and P.c.none:IsShown(), "nobody has seen it")
        visit()
        eq(P.c.rows[1].tab:GetText(), "第 1 頁（一）", "the name as this computer saw it")
        eq(P.c.rows[1].state:GetText(), "1 種，共 4 個", "what is in it")
        eq(P.c.rows[2].state:GetText(), ns.GuildStock.TEXT.noperm, "my rank")
        eq(P.c.rows[3].state:GetText(), "空的", "empty, read")
        ok(not P.c.rows[4]:IsShown(), "three tabs")
        press(P.c.switches[1])
        eq(ns.GuildStock.isClosed(1), false, "asks first")
        local box = ns.Widgets.confirmFrame()
        ok(box and box:IsShown(), "the question")
        press(box.yes)
        eq(ns.GuildStock.isClosed(1), true, "off")
        eq(P.c.rows[1].state:GetText(), ns.GuildStock.TEXT.closed, "said")
        eq(P.c.switches[1]:GetText(), "恢復分享", "the way back")
        press(P.c.switches[1])
        eq(ns.GuildStock.isClosed(1), false, "on again at once")
        -- GF-063-A: no 回庫存 (the 庫存 list is gone); the page buttons take you back.
        eq(P.c.back, nil, "no 回庫存 button")
        press(UI.controls.views.buttons[1])
        eq(UI.controls.view, "requests", "back to 申領")
        ok(ns.GuildStock.diagText():find("公會倉庫：1：", 1, true), "diag: " .. ns.GuildStock.diagText())
    end))

    test("GF-045-A 23 a member sees no switch; no guild: nothing read", done(function()
        local ns = login({ tabs = {} })
        offer(ns, B, "KG1", value(ns, { [CLOTH] = 4 }))
        ns.Framework.open("bank"); ns.BankUI.setView("guildstock")
        local P = ns.GuildStockUI
        ok(P.c.rows[1]:IsShown() and not P.c.switches[1]:IsShown(), "no switch")
        eq(P.c.rows[2].state:GetText(), "還沒看過", "tab 2")
        P.press(1)
        eq(ns.GuildStock.isClosed(1), false, "and pressing does nothing")
        local ns2 = login({ tabs = { { "一", true, { { CLOTH, 4 } } } }, inGuild = false })
        visit()
        eq(ns2.GuildStock.view().count, 0, "no guild"); eq(#V.queries, 0, "nothing asked")
    end))

    ---------------------------------------------------------------------------
    -- 5. Safety and size
    ---------------------------------------------------------------------------

    test("GF-045-A 24 the source never moves an item, opens the bank or polls; nothing in the outbox", done(function()
        for _, file in ipairs({ "GuildStock.lua", "GuildStockUI.lua" }) do
            local f = assert(io.open(ADDON_DIR .. "/" .. file, "r"))
            local src = f:read("*a")
            f:close()
            for _, name in ipairs({ "AutoStoreGuildBankItem", "PickupGuildBankItem", "SplitGuildBankItem", "SetCurrentGuildBankTab",
                "BuyGuildBankTab", "SetGuildBankTabInfo", "SetGuildBankTabPermissions", "SetGuildBankText", "WithdrawGuildBankMoney",
                "DepositGuildBankMoney", "CloseGuildBankFrame", "GuildBankFrame_LoadUI", "OnUpdate", "SendChatMessage", "outbox" }) do
                ok(not src:find(name, 1, true), file .. " does not name " .. name)
            end
        end
        local ns = login({ tabs = { { "一", true, { { CLOTH, 4 } } } } })
        visit()
        ok(ns.Share.get(A, "KG1"), "shared")
        local db = wow.logout().GreenFangToolkitDB
        local function has(t, seen)
            if type(t) == "string" then return t:find("KG1", 1, true) ~= nil end
            if type(t) ~= "table" or seen[t] then return false end
            seen[t] = true
            for k, x in pairs(t) do if k == "KG1" or has(x, seen) then return true end end
            return false
        end
        ok(not has(db.sync and db.sync.outbox or {}, {}), "not in GF Sync's outbox")
    end))

    test("GF-045-A 25 /gftk probe bank counts every tab and asks the server for nothing", done(function()
        local ns = login({ tabs = { { "材料", true, { { CLOTH, 20 }, { ORE, 3 } } }, { "藥草", false, { { HERB, 7 } } } } })
        GuildBankFrame = { IsShown = function() return true end }
        open(); wow.advance(20)
        V.noLink[ORE] = true
        local q = #V.queries
        local b = ns.Probe.run("bank").bank
        eq(b.guildBankTabs, "1:true,2,1 2:false,0,0", "viewable, items, links")
        eq(#V.queries, q, "nothing asked")
        close()
    end))

    test("GF-045-A 26 many readers leave one record per tab; the saved data survives a /reload", done(function()
        local r = wow.defaultRoster()
        for i = 1, 200 do
            r[#r + 1] = { name = "會員" .. i .. "-測試伺服器", rank = "會員", level = 20, class = "戰士", classToken = "WARRIOR",
                zone = "奧格瑪", online = true, guid = string.format("Player-0000-%08X", 0x1000 + i) }
        end
        local ns = login({ tabs = {}, roster = r })
        local t = T0() - 1000
        for i = 1, 200 do
            local a = string.format("0000-%08X", 0x1000 + i)
            for tab = 1, 8 do offer(ns, a, "KG" .. tab, value(ns, { [CLOTH] = i, [ORE] = tab }, t + i, 8), t + i) end
        end
        wow.advance(2)
        local n = 0
        for _, groups in pairs(ns.Share.store().rec) do for g in pairs(groups) do if g:find("^KG%d$") then n = n + 1 end end end
        eq(n, 8, "one record per tab")
        eq(rowOf(ns, CLOTH).total, 200 * 8, "the newest reading of each")
        local at = wow.state.now
        local db = wow.logout().GreenFangToolkitDB
        local ns2 = login({ tabs = {}, roster = r, saved = { GreenFangToolkitDB = db }, now = at })
        eq(ns2.GuildStock.view().tabs[8] and ns2.GuildStock.view().tabs[8].n[ORE], 8, "after a /reload")
    end))
end
