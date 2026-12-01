-- GF-010-D (spec v2.0 §5.1 「主分身關聯…先評估明確自願綁定，不推測同帳號角色」):
-- 主分身 with several simulated clients (as gf011d_tests.lua): 甲 names 乙
-- as its main; nobody else sees it until 乙 confirms; either side withdraws
-- and the third member (丙) drops it; 丙 cannot make a link alone or under
-- someone else's id; members who are not in the roster; an old client
-- without the group (simulated, or the real old code from GF_OLD_ADDON_DIR);
-- the group never reaches GF Sync's outbox; the own page, the window, the
-- notice and 同步與診斷. 丁 has no toolkit. Made-up names and GUIDs; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR, realPrint = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR, T.realPrint or print

    local OLD_DIR = os.getenv and os.getenv("GF_OLD_ADDON_DIR") or nil
    if OLD_DIR == "" then OLD_DIR = nil end

    local NOW = 1763370000
    local GUID = { A = "Player-0000-0000000A", B = "Player-0000-0000000B", C = "Player-0000-0000000C", D = "Player-0000-0000000D" }
    local AID = { A = "0000-0000000A", B = "0000-0000000B", C = "0000-0000000C", D = "0000-0000000D" }
    local SHORT = { A = "測試甲", B = "測試乙", C = "測試丙", D = "測試丁" }
    local SUFFIX = wow.BARE and "" or "-測試伺服器"

    local function rosterName(k) return SHORT[k] .. SUFFIX end
    local function roster()
        local rows = {}
        local info = { A = { 32, "德魯伊", "DRUID" }, B = { 60, "戰士", "WARRIOR" }, C = { 25, "法師", "MAGE" }, D = { 12, "獵人", "HUNTER" } }
        for _, k in ipairs({ "A", "B", "C", "D" }) do
            rows[#rows + 1] = { name = rosterName(k), rank = k == "B" and "會長" or "會員", level = info[k][1],
                class = info[k][2], classToken = info[k][3], zone = "雷霆崖", online = true, guid = GUID[k] }
        end
        return rows
    end

    local pending = {}
    local function use(c) wow.useClient(c.client); return c.ns end
    local function collect(c)
        local sent = c.client.state.sent
        for i = c.seen + 1, #sent do pending[#pending + 1] = { from = c, m = sent[i] } end
        c.seen = #sent
    end
    local function newWorld() return { clients = {}, order = {} } end
    local function addClient(w, k, opts)
        opts = opts or {}
        local p = wow.defaultPlayer()
        p.name, p.guid = SHORT[k], GUID[k]
        wow.reset({ player = p, roster = roster(), now = NOW, myRankIndex = k == "B" and 0 or 2 })
        local c = { key = k, seen = 0, old = opts.old }
        c.ns = wow.login(opts.old and OLD_DIR or ADDON_DIR)
        c.ns.Share.rand = function(a, b) return (a + b) / 2 end
        if opts.old and not OLD_DIR then
            -- 0.16.31 and older have no AL group and no Alts module.
            for i = #c.ns.Share.codecs, 1, -1 do
                if c.ns.Share.codecs[i].name == "ALTS" then table.remove(c.ns.Share.codecs, i) end
            end
            c.ns.Alts = nil
        end
        c.client = wow.captureClient()
        w.clients[k] = c
        w.order[#w.order + 1] = k
        return c
    end
    local function deliver(w)
        local rounds = 0
        while #pending > 0 and rounds < 50 do
            rounds = rounds + 1
            local batch = pending
            pending = {}
            for _, p in ipairs(batch) do
                local m, from = p.m, rosterName(p.from.key)
                if m.chatType == "GUILD" then
                    for _, k in ipairs(w.order) do
                        local d = w.clients[k]
                        use(d)
                        wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "GUILD", from)
                        collect(d)
                    end
                elseif m.chatType == "WHISPER" then
                    for _, k in ipairs(w.order) do
                        if m.target == rosterName(k) or m.target == SHORT[k] then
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
            if untilFn and untilFn() then return t end
        end
        return nil
    end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            pending = {}
            wow.current = nil
            if not okRun then error(err, 0) end
        end
    end

    -- 甲 (alt), 乙 (main), 丙 (third member) with the toolkit; 丁 only in the roster.
    local function world(opts)
        opts = opts or {}
        local w = newWorld()
        addClient(w, "B", { old = opts.oldB })
        addClient(w, "A")
        addClient(w, "C", { old = opts.oldC })
        run(w, 60)
        return w
    end
    local function mainSeen(w, viewer, k)
        local ns = use(w.clients[viewer])
        local m = ns.Alts.mainOf(GUID[k])
        return m and m.name or nil
    end
    local function memberRow(ns, k)
        for _, m in ipairs(ns.Roster.current().members) do if m.guid == GUID[k] then return m end end
    end
    local function cardAlt(w, viewer, k)
        local ns = use(w.clients[viewer])
        local f = ns.ProfileUI.openCard(memberRow(ns, k))
        local t = f.altText:IsShown() and f.altText:GetText() or ""
        f:Hide()
        return t
    end
    local function notices(ns)
        local out = {}
        for _, e in ipairs(ns.Notify.store().list) do if e.module == "alts" then out[#out + 1] = e end end
        return out
    end
    -- 甲 names 乙; 乙 confirms (as a player would: the module calls behind the buttons).
    local function link(w, viewer)
        viewer = viewer or "C"
        local a = use(w.clients.A)
        eq(a.Alts.setMain(GUID.B), true, "甲 names 乙")
        run(w, 10)
        local b = use(w.clients.B)
        eq(#b.Alts.requests(), 1, "乙 has the request")
        eq(b.Alts.confirm(GUID.A), true, "乙 confirms")
        ok(run(w, 30, function() return mainSeen(w, viewer, "A") ~= nil end), viewer .. " sees the link")
    end

    test("gf010d GF-010-D 1 甲 names 乙: only 甲 sees 等待; 乙 confirms; then 丙 sees it on both cards", done(function()
        local w = world()
        local a = use(w.clients.A)
        eq(a.Alts.setMain(GUID.B), true, "甲 names 乙")
        run(w, 10)
        a = use(w.clients.A)
        eq(a.Alts.mineText(), "等待 測試乙 確認", "甲's own line")
        ok(a.Alts.diagText():find("我的主要角色 測試乙（等待確認）", 1, true), "甲 diag: " .. a.Alts.diagText())
        eq(mainSeen(w, "C", "A"), nil, "丙 sees no link before 乙 confirms")
        eq(cardAlt(w, "C", "A"), "", "丙's card of 甲: nothing")
        eq(cardAlt(w, "C", "B"), "", "丙's card of 乙: nothing")
        eq(mainSeen(w, "B", "A"), nil, "乙 sees no link either")
        local b = use(w.clients.B)
        local req = b.Alts.requests()
        eq(#req, 1, "乙: one request"); eq(req[1].name, "測試甲", "from 甲")
        ok(b.Alts.mineText():find("1 位待確認", 1, true), "乙's own line: " .. b.Alts.mineText())
        local n = notices(b)
        eq(#n, 1, "乙: one notice"); eq(n[1].text, "說是你的分身：測試甲", "notice text (GF-010-E: the meaning first)")
        eq(n[1].actions[1].text, "確認", "button 1"); eq(n[1].actions[2].text, "不是", "button 2")
        -- 乙 presses 確認 on the notice.
        b.Notify.action(n[1], "yes")
        eq(#notices(b), 0, "the notice went")
        ok(run(w, 30, function() return mainSeen(w, "C", "A") ~= nil end), "丙 sees the link")
        eq(mainSeen(w, "C", "A"), "測試乙", "丙: 甲's main is 乙")
        eq(cardAlt(w, "C", "A"), "測試乙 的分身", "丙's card of 甲")
        eq(cardAlt(w, "C", "B"), "分身 測試甲", "丙's card of 乙")
        eq(cardAlt(w, "C", "D"), "", "丁: nothing")
        a = use(w.clients.A)
        eq(a.Alts.mineText(), "測試乙 的分身", "甲's own line")
        ok(a.Alts.diagText():find("我的主要角色 測試乙（已確認）", 1, true), "甲 diag: " .. a.Alts.diagText())
        b = use(w.clients.B)
        eq(b.Alts.mineText(), "分身 測試甲", "乙's own line")
        local c = use(w.clients.C)
        ok(c.Alts.diagText():find("收到會友關聯 2 筆（成立 1 組）", 1, true), "丙 diag: " .. c.Alts.diagText())
        -- 同步與診斷 lists the line.
        c.Diag.open()
        local found = false
        for _, l in ipairs(c.Diag.lines()) do
            local t = type(l) == "table" and l.GetText and l:GetText() or tostring(l)
            if tostring(t):find("主分身：我沒有設定主要角色", 1, true) then found = true end
        end
        ok(found, "同步與診斷 has the 主分身 line")
    end))

    test("gf010d GF-010-D 2 either side 解除: 丙 drops it; 不是 turns a request down", done(function()
        local w = world()
        link(w)
        -- The alt withdraws.
        local a = use(w.clients.A)
        eq(a.Alts.clearMain(), true, "甲 解除")
        ok(run(w, 30, function() return mainSeen(w, "C", "A") == nil end), "丙 dropped it after 甲 解除")
        eq(cardAlt(w, "C", "B"), "", "丙's card of 乙: no alts")
        local c = use(w.clients.C)
        ok(c.Share.store().tomb[AID.A] and c.Share.store().tomb[AID.A].AL, "丙 holds 甲's withdrawal (tombstone)")
        -- 乙's 確認 stays until 乙 解除 it: listed as 「對方已解除」.
        local b = use(w.clients.B)
        eq(b.Alts.mineText(), "沒有", "乙's line: no standing alt")
        local list = b.Alts.entries("")
        eq(list[1] and list[1].note, "對方已解除", "乙's window lists the kept 確認")
        eq(b.Alts.canPick(GUID.C), false, "乙 cannot name a main while it keeps a 確認")
        -- 甲 names 乙 again: 乙 had confirmed and never took it back.
        a = use(w.clients.A)
        a.Alts.setMain(GUID.B)
        ok(run(w, 30, function() return mainSeen(w, "C", "A") ~= nil end), "the link stands again")
        b = use(w.clients.B)
        eq(b.Alts.removeAlt(GUID.A), true, "乙 解除 甲")
        ok(run(w, 30, function() return mainSeen(w, "C", "A") == nil end), "丙 dropped it after 乙 解除")
        b = use(w.clients.B)
        eq(#b.Alts.requests(), 0, "乙 is not asked again by the same request")
        a = use(w.clients.A)
        eq(a.Alts.mineText(), "等待 測試乙 確認", "甲 waits again")
        -- 甲 asks again (a new request), 乙 says 不是.
        a.Alts.clearMain(); run(w, 5)
        a = use(w.clients.A)
        a.Alts.setMain(GUID.B); run(w, 10)
        b = use(w.clients.B)
        eq(#b.Alts.requests(), 1, "a new request shows")
        eq(b.Alts.reject(GUID.A), true, "不是")
        eq(#b.Alts.requests(), 0, "gone after 不是")
        eq(#notices(b), 0, "its notice too")
        run(w, 10)
        eq(mainSeen(w, "C", "A"), nil, "丙: no link")
    end))

    -- A forged message as 丙 sends it: S1~V~<author>~AL~<t>~<h>~<value>.
    local function forge(w, author, value, t)
        local c = use(w.clients.C)
        local msg = "S1~V~" .. author .. "~AL~" .. c.Share.b36(t) .. "~" .. c.Share.hash(value) .. "~" .. value
        for _, k in ipairs(w.order) do
            if k ~= "C" then
                use(w.clients[k])
                wow.fireRaw("CHAT_MSG_ADDON", "GFTKS", msg, "GUILD", rosterName("C"))
                collect(w.clients[k])
            end
        end
        deliver(w)
    end

    test("gf010d GF-010-D 3 丙 cannot make a link: its own claim alone, or records forged under 甲's / 乙's id", done(function()
        local w = world()
        -- 丙 names 乙; 乙 never confirms: nobody sees a link.
        local c = use(w.clients.C)
        eq(c.Alts.setMain(GUID.B), true, "丙 names 乙")
        run(w, 15)
        eq(mainSeen(w, "A", "C"), nil, "甲 sees no link for 丙")
        eq(mainSeen(w, "B", "C"), nil, "乙 sees no link for 丙")
        c = use(w.clients.C)
        c.Alts.clearMain(); run(w, 5)
        -- 丙 says 甲 is its alt (its own record) and forges 甲 naming 丙.
        c = use(w.clients.C)
        local e = c.Alts.own(); e.alts[AID.A] = true; c.Alts.version = c.Alts.version + 1
        for _, g in ipairs(c.Share.observeOwn()) do if g == "AL" then c.Share.sendRecord(AID.C, g, true) end end
        run(w, 5)
        forge(w, AID.A, AID.C .. ".", NOW + 70)
        run(w, 20)
        eq(mainSeen(w, "B", "A"), nil, "乙: the forged claim under 甲's id did not make a link")
        local a = use(w.clients.A)
        eq(a.Share.get(AID.A, "AL"), nil, "甲 did not take it")
        ok(a.Share.stats.healed >= 1, "甲 noticed the forgery")
        local b = use(w.clients.B)
        eq(b.Share.get(AID.A, "AL"), nil, "乙 holds 甲's withdrawal, not the forgery")
        -- 丙 forges both sides: 甲 names 乙 and 乙 lists 甲 (both online: both heal).
        forge(w, AID.A, AID.B .. ".", NOW + 90)
        forge(w, AID.B, "0." .. AID.A, NOW + 90)
        run(w, 20)
        eq(mainSeen(w, "B", "A"), nil, "乙: no link")
        eq(mainSeen(w, "A", "A"), nil, "甲: no link")
        local cAfter = use(w.clients.C)
        eq(cAfter.Alts.mainOf(GUID.A), nil, "even 丙 holds the healed records")
        -- A real link is not undone by a forged withdrawal.
        link(w)
        local cc = use(w.clients.C)
        local tomb = "S1~X~" .. AID.A .. "~AL~" .. cc.Share.b36(NOW + 200)
        for _, k in ipairs({ "A", "B" }) do
            use(w.clients[k]); wow.fireRaw("CHAT_MSG_ADDON", "GFTKS", tomb, "GUILD", rosterName("C")); collect(w.clients[k])
        end
        deliver(w)
        run(w, 20)
        eq(mainSeen(w, "B", "A"), "測試乙", "乙 still sees the link (甲 healed the forged withdrawal)")
    end))

    test("gf010d GF-010-D 4 rules: not myself, not an alt, not someone who left; a link to a member who left is hidden and not sent", done(function()
        local w = world()
        local a = use(w.clients.A)
        local okS, why = a.Alts.setMain(GUID.A)
        eq(okS, false, "not myself"); eq(why, "self", "why")
        okS, why = a.Alts.setMain("Player-0000-0000FFFF")
        eq(okS, false, "not in the roster"); eq(why, "member", "why")
        link(w)
        -- 丙 cannot name 甲 (an alt) as its main.
        local c = use(w.clients.C)
        okS, why = c.Alts.setMain(GUID.A)
        eq(okS, false, "an alt cannot be a main"); eq(why, "alt", "why")
        local names = {}
        for _, e in ipairs(c.Alts.entries("")) do names[#names + 1] = e.name end
        local list = table.concat(names, ",")
        ok(not list:find("測試甲", 1, true) and not list:find("測試丙", 1, true), "the picker leaves out 甲 and 丙: " .. list)
        ok(list:find("測試乙", 1, true) and list:find("測試丁", 1, true), "乙 and 丁 can be picked: " .. list)
        -- 乙 (a main with alts) cannot name a main.
        local b = use(w.clients.B)
        okS, why = b.Alts.setMain(GUID.C)
        eq(okS, false, "a main with alts"); eq(why, "mine", "why")
        -- 乙 leaves the guild: 丙's roster has no 乙.
        for _, k in ipairs({ "A", "C" }) do
            use(w.clients[k])
            for i = #wow.state.roster, 1, -1 do if wow.state.roster[i].guid == GUID.B then table.remove(wow.state.roster, i) end end
            wow.fire("GUILD_ROSTER_UPDATE"); wow.advance(5)
        end
        eq(mainSeen(w, "C", "A"), nil, "丙: 乙 left, the link is not shown")
        eq(cardAlt(w, "C", "A"), "", "丙's card of 甲: nothing")
        a = use(w.clients.A)
        eq(a.Alts.ownValue(), nil, "甲 no longer sends 乙 (not passed on)")
        eq(a.Alts.own().main, AID.B, "甲's own setting is kept (if 乙 comes back)")
    end))

    test("gf010d GF-010-D 5 an old client (no AL group) takes no harm; the link still forms between new ones", done(function()
        local w = world({ oldC = true })
        link(w, "B")
        local c = use(w.clients.C)
        local s = c.Share.store()
        ok(not (s.rec[AID.A] and s.rec[AID.A].AL), "the old client did not store 甲's AL")
        ok(not (s.rec[AID.B] and s.rec[AID.B].AL), "nor 乙's")
        eq(mainSeen(w, "B", "A"), "測試乙", "乙 has the link")
        -- The old client logging in later asks around: still fine.
        run(w, 120)
        -- The old 職工檔案 card still opens.
        c = use(w.clients.C)
        local f = c.ProfileUI.openCard(memberRow(c, "A"))
        ok(f and f:IsShown(), "old card opens")
        if OLD_DIR then realPrint("     GF-010-D: the old client was the real code from GF_OLD_ADDON_DIR") end
    end))

    test("gf010d GF-010-D 6 local: AL never reaches GF Sync's outbox; no new OnUpdate; 設定 greyed in combat", done(function()
        local w = world()
        local b = use(w.clients.B)
        ok(b.Share.isLocalGroup("AL"), "AL is local")
        local before = 0
        for _, f in ipairs(wow.state.frames) do if f._scripts.OnUpdate then before = before + 1 end end
        link(w)
        b = use(w.clients.B)
        local after = 0
        for _, f in ipairs(wow.state.frames) do if f._scripts.OnUpdate then after = after + 1 end end
        eq(after, before, "no OnUpdate added")
        -- The own page: line and 設定; combat greys it and the window does not open.
        b.Framework.open("character")
        eq(b.ProfileUI.controls.altText:GetText(), "分身 測試甲", "own page line")
        wow.enterCombat()
        b.ProfileUI.refresh()
        eq(b.ProfileUI.controls.altSet.gfEnabled, false, "設定 greyed in combat")
        eq(b.ProfileUI.controls.altSet.tip, "戰鬥中不能改", "why")
        eq(b.Alts.openWindow(), nil, "no window in combat")
        eq(b.Alts.removeAlt(GUID.A), false, "no change in combat")
        wow.leaveCombat()
        b.ProfileUI.refresh()
        eq(b.ProfileUI.controls.altSet.gfEnabled ~= false, true, "設定 back after combat")
        local saved = wow.logout()
        local db = saved.GreenFangToolkitDB or GreenFangToolkitDB
        local function walk(t, path)
            for k, v in pairs(t) do
                ok(k ~= "AL" and k ~= "alts", "outbox key " .. path .. "." .. tostring(k))
                if type(v) == "string" then ok(not v:find(AID.A .. ".", 1, true) and not v:find("0." .. AID.A, 1, true), "AL value in outbox at " .. path) end
                if type(v) == "table" then walk(v, path .. "." .. tostring(k)) end
            end
        end
        walk(db.sync.outbox, "outbox")
        w.order = { "A", "C" }
    end))

    test("gf010d GF-010-D 7 the 主分身 window: search, 選這位 asks first, 確認 / 解除 buttons", done(function()
        local w = world()
        local a = use(w.clients.A)
        a.Framework.open("character")
        eq(a.ProfileUI.controls.altText:GetText(), "沒有", "nothing set")
        wow.click(a.ProfileUI.controls.altSet)
        local f = a.Alts.window
        ok(f and f:IsShown(), "設定 opens the window")
        ok(f.search:IsShown(), "search shown")
        f.search:SetText("乙")
        a.Alts.refreshWindow()
        eq(f.rows[1].name:GetText(), "測試乙", "search finds 乙")
        eq(f.rows[2]:IsShown(), false, "only 乙")
        eq(f.rows[1].b1:GetText(), "選這位", "button")
        wow.click(f.rows[1].b1)
        eq(a.Alts.own().main, nil, "nothing changed before the confirm")
        local cf = a.Widgets.confirmFrame()
        ok(cf and cf:IsShown(), "asks first")
        wow.click(cf.yes or cf.ok or cf.accept)
        eq(a.Alts.own().main, AID.B, "set after 確定")
        eq(a.ProfileUI.controls.altText:GetText(), "等待 測試乙 確認", "own page line follows")
        ok(f.status:GetText():find("等待 測試乙 確認", 1, true), "window status")
        eq(f.search:IsShown(), false, "no search while waiting")
        ok(f.clear:IsShown(), "解除 shown")
        run(w, 10)
        -- 乙's window: the request with 確認 / 不是.
        local b = use(w.clients.B)
        b.Framework.open("character")
        ok(b.ProfileUI.controls.altText:GetText():find("1 位待確認", 1, true), "乙's line")
        local g = b.Alts.openWindow()
        eq(g.rows[1].name:GetText(), "測試甲", "request row")
        eq(g.rows[1].note:GetText(), "待你確認", "note (GF-010-E: at most five characters)")
        eq(g.rows[1].b1:GetText(), "確認", "確認")
        eq(g.rows[1].b2:GetText(), "不是", "不是")
        wow.click(g.rows[1].b1)
        eq(g.rows[1].note:GetText(), "你的分身", "now my alt")
        eq(g.rows[1].b1:GetText(), "解除", "解除")
        ok(run(w, 30, function() return mainSeen(w, "C", "A") == "測試乙" end), "丙 sees it")
    end))
end
