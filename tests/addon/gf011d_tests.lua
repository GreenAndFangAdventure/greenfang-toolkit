-- GF-011-D (scope owner 2026-11-30: 「我覺得不需要提供沒有裝公會插件的人可以看」):
-- a member's talents come only from that member's own share (GFTKS group T).
-- The shared view end to end with several simulated clients (as
-- gf001d16_tests.lua): where 乙 sees 甲's talents (roster card, 職工檔案,
-- the bar under the list), how soon a change arrives, a reset, 甲 offline,
-- 乙 logging in later (relayed by 丙, the time not refreshed), 乙 unable to
-- read the realm name (GF-001-D24), a member without the toolkit
-- (「對方沒有分享天賦」), 甲's own page and 同步與診斷. Made-up names and
-- GUIDs; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local NOW = 1763370000
    local GUID = { A = "Player-0000-0000000A", B = "Player-0000-0000000B", C = "Player-0000-0000000C", D = "Player-0000-0000000D" }
    local SHORT = { A = "測試甲", B = "測試乙", C = "測試丙", D = "測試丁" }
    local SURNAME = { A = "姓甲", B = "姓乙", C = "姓丙", D = "姓丁" }
    local SUFFIX = wow.BARE and "" or "-測試伺服器"
    local IMPORT = "BcQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

    local function rosterName(k, names)
        if names == "two" then return SHORT[k] .. " " .. SURNAME[k] end
        return SHORT[k] .. SUFFIX
    end
    local function roster(names)
        local rows = {}
        local info = { A = { 32, "德魯伊", "DRUID" }, B = { 60, "戰士", "WARRIOR" }, C = { 25, "法師", "MAGE" }, D = { 12, "獵人", "HUNTER" } }
        for _, k in ipairs({ "A", "B", "C", "D" }) do
            rows[#rows + 1] = { name = rosterName(k, names), rank = k == "B" and "會長" or "會員", level = info[k][1],
                class = info[k][2], classToken = info[k][3], zone = "雷霆崖", online = true, guid = GUID[k] }
        end
        return rows
    end
    -- 甲's druid-like tree: 平衡 14 / 野性戰鬥 32 / 恢復 5.
    local function druid()
        local t = { configID = 7001, treeID = 900, specID = 102, import = IMPORT,
            groups = { { id = 11, name = "平衡", icon = 136096 }, { id = 12, name = "野性戰鬥", icon = 132276 },
                { id = 13, name = "恢復", icon = 136041 } }, nodes = {} }
        local function add(g, r) t.nodes[#t.nodes + 1] = { id = 100 + #t.nodes, group = g, ranks = r } end
        add(11, 5); add(11, 5); add(11, 4)
        for _ = 1, 6 do add(12, 5) end
        add(12, 2)
        add(13, 5)
        return t
    end

    local function newWorld(opts) return { clients = {}, order = {}, opts = opts or {} } end
    local pending = {}
    local function use(c) wow.useClient(c.client); return c.ns end
    local function collect(c)
        local sent = c.client.state.sent
        for i = c.seen + 1, #sent do pending[#pending + 1] = { from = c, m = sent[i] } end
        c.seen = #sent
    end
    local function addClient(w, k, opts, saved)
        opts = opts or {}
        local p = wow.defaultPlayer()
        p.name, p.guid = SHORT[k], GUID[k]
        if w.opts.noRealm and w.opts.noRealm[k] then p.realm = "" end
        wow.reset({ player = p, roster = roster(w.opts.names), now = opts.now or w.now or NOW, talents = opts.talents,
            myRankIndex = k == "B" and 0 or 2 })
        local c = { key = k, seen = 0 }
        c.ns = wow.login(ADDON_DIR, saved)
        c.ns.Share.rand = function(a, b) return (a + b) / 2 end
        c.client = wow.captureClient()
        w.clients[k] = c
        w.order[#w.order + 1] = k
        return c
    end
    local function leave(w, k)
        for i, key in ipairs(w.order) do if key == k then table.remove(w.order, i); break end end
        local c = w.clients[k]
        use(c)
        local saved = wow.logout()
        w.clients[k] = nil
        return saved
    end
    local function deliver(w)
        local rounds = 0
        while #pending > 0 and rounds < 50 do
            rounds = rounds + 1
            local batch = pending
            pending = {}
            for _, p in ipairs(batch) do
                local m, from = p.m, rosterName(p.from.key, w.opts.names)
                if m.chatType == "GUILD" then
                    for _, k in ipairs(w.order) do
                        local d = w.clients[k]
                        use(d)
                        wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "GUILD", from)
                        collect(d)
                    end
                elseif m.chatType == "WHISPER" then
                    for _, k in ipairs(w.order) do
                        local full = rosterName(k, w.opts.names)
                        if m.target == full or m.target == SHORT[k] then
                            local d = w.clients[k]
                            use(d)
                            wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "WHISPER", from)
                            collect(d)
                            break
                        end
                    end
                end
            end
        end
    end
    -- Run every client 0.5 s at a time on the same clock, passing messages; stop once untilFn() is true.
    local function run(w, seconds, untilFn)
        local t = 0
        while t < seconds do
            for _, k in ipairs(w.order) do
                local c = w.clients[k]
                use(c)
                wow.advance(0.5)
                collect(c)
            end
            deliver(w)
            t = t + 0.5
            w.now = (w.now or NOW) + 0.5
            if untilFn and untilFn() then return t end
        end
        return nil
    end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            pending = {}
            wow.current = nil
            PlayerSpellsUtil, PlayerSpellsFrame = nil, nil
            if not okRun then error(err, 0) end
        end
    end

    local function textOf(w, viewer, k)
        local ns = use(w.clients[viewer])
        local t = ns.Talents.of(GUID[k])
        return t and t.text or nil
    end
    local function rowFor(ns, k, names)
        local want = rosterName(k, names)
        for _, r in ipairs(ns.UI.rows()) do if r:IsShown() and r.memberName == want then return r end end
    end
    local function barKeys(ns)
        local out = {}
        for _, b in ipairs(ns.UI.actionBar.buttons) do if b:IsShown() then out[#out + 1] = b.action end end
        return table.concat(out, ",")
    end
    local function fakeWindow()
        local log = {}
        PlayerSpellsFrame = { IsInspecting = function() return true end }
        PlayerSpellsUtil = { InspectLoadout = function(data) log[#log + 1] = "inspect:" .. data end,
            OpenToClassTalentsTab = function() log[#log + 1] = "own" end }
        return log
    end

    -- 甲 (toolkit, talents) and 乙 (viewer) online; 丁 has no toolkit.
    local function pair(opts)
        local w = newWorld(opts)
        addClient(w, "B")
        addClient(w, "A", { talents = druid() })
        local got = run(w, 120, function() return textOf(w, "B", "A") ~= nil end)
        return w, got
    end

    local function seesAll(w, names)
        local ns = use(w.clients.B)
        local log = fakeWindow()
        ns.Framework.open("roster")
        -- Roster hover card.
        ns.UI.showRowTooltip(rowFor(ns, "A", names), nil)
        local card = ns.UI.rosterCardText()
        ok(card:find("天賦 14/32/5　近期", 1, true), "hover card: " .. card)
        -- Clicking the row: 天賦樹 right under the list.
        ns.UI.select(rowFor(ns, "A", names).member)
        ok(barKeys(ns):find("talenttree", 1, true), "the bar has 天賦樹: " .. barKeys(ns))
        local b
        for _, x in ipairs(ns.UI.actionBar.buttons) do if x:IsShown() and x.action == "talenttree" then b = x end end
        eq(b:GetText(), "天賦樹", "label")
        wow.click(b)
        eq(log[1], "inspect:102:32:" .. IMPORT, "the game's window, view only, 甲's build")
        -- 職工檔案 card.
        local f = ns.ProfileUI.openCard(rowFor(ns, "A", names).member)
        eq(f.talentText:GetText(), "14/32/5", "職工檔案: points")
        eq(f.tree.gfEnabled ~= false, true, "職工檔案: 天賦樹 enabled")
        -- 丁: no toolkit, nothing shared.
        ns.UI.showRowTooltip(rowFor(ns, "D", names), nil)
        ok(ns.UI.rosterCardText():find("天賦 對方沒有分享天賦", 1, true), "丁 hover: " .. ns.UI.rosterCardText())
        f = ns.ProfileUI.openCard(rowFor(ns, "D", names).member)
        eq(f.talentText:GetText(), "對方沒有分享天賦", "丁 card: in words")
        eq(f.tree.gfEnabled, false, "丁: 天賦樹 greyed"); eq(f.tree.tip, "沒有收到天賦", "why")
        ns.UI.select(rowFor(ns, "D", names).member)
        ok(not barKeys(ns):find("talenttree", 1, true), "丁: no dead 天賦樹 on the bar")
        local d = ns.Talents.diagText()
        ok(d:find("收到會友天賦 1 位（最近一次 ", 1, true), "同步與診斷: " .. d)
    end

    test("GF-011-D 1 甲 shares: 乙 sees points, 天賦樹 (bar and 職工檔案) and the age; 丁 without the toolkit says so", done(function()
        local w, got = pair()
        ok(got and got <= 60, "乙 had 甲's talents within a minute: " .. tostring(got))
        seesAll(w)
    end))

    test("GF-011-D 2 乙 cannot read the realm name (「名字 姓氏」 senders, GF-001-D24): the same", done(function()
        local w, got = pair({ names = "two", noRealm = { B = true } })
        eq(use(w.clients.B).realm(), "", "乙's realm unknown")
        ok(got, "乙 still got 甲's T record")
        seesAll(w, "two")
    end))

    test("GF-011-D 3 甲 changes talents: 乙 has the new points about half a minute later; a reset reads 0/0/0", done(function()
        local w = pair()
        local a = w.clients.A
        local function change(fn)
            use(a)
            fn(a.client.state.talents)
            wow.installTalents()
            wow.fire("TRAIT_CONFIG_UPDATED", 7001)
        end
        change(function(t) t.nodes[#t.nodes + 1] = { id = 500, group = 13, ranks = 3 } end)
        run(w, 1)
        eq(textOf(w, "B", "A"), "14/32/5", "not at once")
        local got = run(w, 90, function() return textOf(w, "B", "A") == "14/32/8" end)
        ok(got and got <= 45, "new points within 45 s: " .. tostring(got))
        -- 甲's own page follows too.
        local ns = use(a)
        ns.Framework.open("character")
        eq(ns.ProfileUI.controls.talentText:GetText(), "14/32/8", "甲's own page")
        -- Reset (every node unranked).
        change(function(t) for _, n in ipairs(t.nodes) do n.ranks = 0 end end)
        got = run(w, 90, function() return textOf(w, "B", "A") == "0/0/0" end)
        ok(got, "the reset reaches 乙 as 0/0/0 (never the old points)")
    end))

    test("GF-011-D 4 甲 offline: 乙 keeps 甲's talents with their age, also after 乙's /reload", done(function()
        local w = pair()
        leave(w, "A")
        eq(textOf(w, "B", "A"), "14/32/5", "still there")
        local ns = use(w.clients.B)
        ns.Framework.open("roster")
        wow.state.now = wow.state.now + 4 * 86400
        ns.UI.showRowTooltip(rowFor(ns, "A"), nil)
        ok(ns.UI.rosterCardText():find("天賦 14/32/5　稍早", 1, true), "4 days on: 稍早 " .. ns.UI.rosterCardText())
        local now = wow.state.now
        local saved = leave(w, "B")
        w.now = now
        local b = addClient(w, "B", nil, saved)
        eq(textOf(w, "B", "A"), "14/32/5", "after /reload")
        eq(b.ns.Talents.of(GUID.A).relayed, false, "from 甲 itself")
    end))

    test("GF-011-D 5 乙 logs in later, 甲 gone: 丙 relays 甲's talents; the time stays 甲's", done(function()
        local w = newWorld()
        addClient(w, "C")
        addClient(w, "A", { talents = druid() })
        ok(run(w, 120, function() return textOf(w, "C", "A") ~= nil end), "丙 has 甲's talents")
        local t0 = use(w.clients.C).Talents.of(GUID.A).at
        leave(w, "A")
        run(w, 30)
        addClient(w, "B")
        local got = run(w, 120, function() return textOf(w, "B", "A") ~= nil end)
        ok(got and got <= 90, "乙 caught up after login: " .. tostring(got))
        local t = use(w.clients.B).Talents.of(GUID.A)
        eq(t.text, "14/32/5", "points"); eq(t.relayed, true, "relayed by 丙")
        eq(t.at, t0, "the time is 甲's own (relaying never makes it newer)")
    end))

    test("GF-011-D 6 甲's own page: 天賦 14/32/5 and 天賦樹 (greyed in combat); 讀不到 without the trait API", done(function()
        local w = newWorld()
        local a = addClient(w, "A", { talents = druid() })
        local ns = use(a)
        local log = fakeWindow()
        ns.Framework.open("character")
        local c = ns.ProfileUI.controls
        eq(c.talentText:GetText(), "14/32/5", "the same summary the guild sees")
        eq(c.talentTree.gfEnabled ~= false, true, "天賦樹 enabled")
        wow.click(c.talentTree)
        eq(log[1], "own", "opens my own talent window")
        wow.enterCombat()
        ns.ProfileUI.refresh()
        eq(c.talentTree.gfEnabled, false, "greyed in combat"); eq(c.talentTree.tip, "戰鬥中不能開", "why")
        wow.leaveCombat()
        PlayerSpellsUtil, PlayerSpellsFrame = nil, nil
        local w2 = newWorld()
        local bare = addClient(w2, "A")
        ns = use(bare)
        ns.Framework.open("character")
        eq(ns.ProfileUI.controls.talentText:GetText(), "讀不到", "no trait API: 讀不到")
        eq(ns.ProfileUI.controls.talentTree.gfEnabled, false, "greyed")
        ok(ns.Talents.diagText():find("收到會友天賦 0 位（還沒收到）", 1, true), "同步與診斷: " .. ns.Talents.diagText())
    end))
end
