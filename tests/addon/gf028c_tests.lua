-- GF-028-C: 團隊組成規劃 (RaidPlan.lua, RaidPlanUI.lua; D-027 addendum 2026-12-06).
-- Offline only; made-up names. I am A (測試甲).

return function(T)
    local test0, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local H = 3600

    local LEAK = { "IsInRaid", "IsInGroup", "GetNumGroupMembers", "UnitIsGroupLeader", "UnitIsGroupAssistant",
        "GetRaidRosterInfo", "SetRaidSubgroup", "SwapRaidSubgroup", "UnitAffectingCombat", "UnitName", "UnitExists",
        "UnitIsPlayer", "UnitIsUnit", "GetUnitName" }
    local function test(name, fn)
        test0(name, function()
            local saved = {}
            for _, n in ipairs(LEAK) do saved[n] = rawget(_G, n) end
            local good, err = pcall(fn)
            for _, n in ipairs(LEAK) do _G[n] = saved[n] end
            if not good then error(err, 0) end
        end)
    end

    local EXTRA = { { "小綠 長牙", "PRIEST", "E" }, { "大綠 短牙", "MAGE", "F" }, { "老綠 斷牙", "ROGUE", "G" } }
    local function roster()
        local r = wow.defaultRoster()
        r[2].name = "阿綠 牙山-測試伺服器"
        r[3].name = "小牙 石拳-測試伺服器"
        r[4].name = "小牙 鐵顎-測試伺服器"
        r[3].online, r[4].online = true, true
        for _, x in ipairs(EXTRA) do
            r[#r + 1] = { name = x[1] .. "-測試伺服器", rank = "會員", level = 60, class = "?", classToken = x[2],
                zone = "奧格瑪", online = true, guid = "Player-0000-0000000" .. x[3] }
        end
        return r
    end
    local function login()
        wow.reset({ roster = roster() })
        local ns = wow.login(ADDON_DIR)
        ns.Adventure.resetSession(); ns.Raid.resetSession()
        return ns
    end
    local function author(x) return "0000-0000000" .. x end
    local function offer(ns, a, g, list, t)
        local Adv = ns.Adventure
        local v = Adv.encodeList(list)
        local r = Adv.ledger:offer(a, g, t or ns.Share.serverNow(), ns.Share.hash(v), v)
        Adv.refresh()
        return r
    end
    local function apply(ns, a, id, role, dt)
        local t = ns.Share.serverNow() + (dt or 1)
        return offer(ns, a, "A", { { id = id, ac = "ap", at = t, ap = t, ak = "ap", ro = role, rb = "" } }, t)
    end
    local function raidTicket(ns, dest, roles, lr)
        return ns.Adventure.open({ dungeon = dest or "barrow", roles = roles or { t = 2, h = 3, d = 5 }, leaderRole = lr or "t",
            slots = { { s = ns.Share.serverNow() + 2 * H, d = 3 * H } } })
    end
    local function seatNames(plan, from, to)
        local out = {}
        for i = from, to do out[#out + 1] = plan.seats[i] and plan.seats[i].name or "-" end
        return table.concat(out, ",")
    end

    test("GF-028-C 1 no ticket, no raid: /gftk raid opens a 40-seat plan; 從名冊加人, sizes, roles, moves, 復原", function()
        local ns = login()
        local P, PUI = ns.RaidPlan, ns.RaidPlanUI
        ns.handleSlash("raid")
        ok(PUI.isShown(), "opened by /gftk raid")
        wow.advance(1)
        local w = PUI.window()
        local plan = PUI.plan()
        eq(plan.size, 40, "40 by default"); eq(#P.list(), 1, "one plan")
        for g = 1, 8 do ok(w.groups[g]:IsShown(), "group " .. g) end
        ok(w.guildButton:GetText():find("從", 1, true), "從…加人: " .. w.guildButton:GetText())
        -- The page button too.
        ns.Framework.open("adventure")
        ok(ns.AdventureUI.planButton and ns.AdventureUI.planButton:IsShown(), "團隊規劃 on the 冒險 page")
        -- 從名冊加人: several matches -> a menu; one -> straight in.
        local items = PUI.addGuild(w.guildButton, "小牙")
        eq(#items, 2, "two 小牙")
        items[1].fn()
        eq(seatNames(plan, 1, 1), "小牙 石拳", "seat 1")
        eq(plan.seats[1].class, "MAGE", "class from the roster"); eq(plan.seats[1].a, C, "the author id kept")
        PUI.addGuild(w.guildButton, "阿綠")
        PUI.addGuild(w.guildButton, "大綠")
        eq(seatNames(plan, 1, 3), "小牙 石拳,阿綠 牙山,大綠 短牙", "first free seats")
        eq(#PUI.addGuild(w.guildButton, "沒有這人"), 0, "no match: said")
        ok(w.status:GetText():find("找不到", 1, true), "not found line")
        PUI.addGuild(w.guildButton, "阿綠")
        eq(seatNames(plan, 1, 4), "小牙 石拳,阿綠 牙山,大綠 短牙,-", "already in: not twice")
        -- Roles: the right-click menu.
        local menu = PUI.menuFor(w.seats[2], { "s", 2 })
        local tank
        for _, it in ipairs(menu) do if it.text == "改成坦" then tank = it end end
        tank.fn()
        eq(plan.seats[2].role, "t", "now a tank")
        ok(w.counts:GetText():find("坦 1", 1, true), "counts: " .. w.counts:GetText())
        ok(w.classes:GetText():find("戰 1", 1, true), "classes: " .. w.classes:GetText())
        -- Move: pick seat 1, put it in group 2 (seat 6); pick seat 2 and swap with seat 6.
        PUI.pick({ "s", 1 }); eq(PUI.picked()[2], 1, "picked")
        ok(w.seats[1]:GetText():find("＞", 1, true), "marked")
        PUI.pick({ "s", 6 })
        eq(seatNames(plan, 1, 6), "-,阿綠 牙山,大綠 短牙,-,-,小牙 石拳", "moved to group 2")
        PUI.pick({ "s", 2 }); PUI.pick({ "s", 6 })
        eq(seatNames(plan, 2, 6), "小牙 石拳,大綠 短牙,-,-,阿綠 牙山", "swapped")
        -- To the bench and back.
        PUI.pick({ "s", 3 }); PUI.dropOnBench()
        eq(#plan.bench, 1, "on the bench"); ok(w.bench[1]:IsShown(), "bench button")
        PUI.pick({ "b", 1 }); PUI.pick({ "s", 11 })
        eq(#plan.bench, 0, "bench empty"); eq(seatNames(plan, 11, 11), "大綠 短牙", "seat 11 (group 3)")
        -- Size 10: groups 3-8 hidden, seat 11 to the bench.
        local sz = PUI.sizeMenu(w.sizeButton)
        sz[1].fn()
        eq(plan.size, 10, "10")
        ok(w.groups[2]:IsShown() and not w.groups[3]:IsShown(), "2 groups")
        eq(#plan.bench, 1, "seat 11 went to the bench")
        -- 復原 goes back one step at a time.
        ok(w.undoButton._enabled, "復原 on")
        PUI.pressUndo()
        eq(plan.size, 40, "size back"); eq(seatNames(plan, 11, 11), "大綠 短牙", "seat back")
        -- Remove.
        local m2 = PUI.menuFor(w.seats[2], { "s", 2 })
        m2[#m2].fn()
        eq(seatNames(plan, 2, 2), "-", "removed from the plan")
        PUI.pressUndo()
        eq(seatNames(plan, 2, 2), "小牙 石拳", "復原 brings them back")
        -- A second plan; rename; delete asks.
        local p2 = PUI.newPlan()
        ok(p2 and p2.id ~= plan.id, "new plan"); eq(#P.list(), 2, "two")
        eq(PUI.pressRename(), "asked", "rename asks a name")
        wow.acceptPopup("週四海加爾")
        eq(p2.name, "週四海加爾", "renamed")
        eq(PUI.pressDelete(), "asked", "delete asks")
        ok(wow.popup().text:find("不能復原", 1, true), "says it cannot be undone")
        wow.acceptPopup()
        eq(#P.list(), 1, "deleted")
        ok(ns.db.raidPlan, "kept in the save")
    end)

    test("GF-028-C 2 from a raid ticket: sign-ups come in (seated by role, waiting list on the bench), the leader's menu", function()
        local ns = login()
        local Adv, P, PUI = ns.Adventure, ns.RaidPlan, ns.RaidPlanUI
        local id = raidTicket(ns, "barrow", { t = 1, h = 1, d = 2 }, "d")
        apply(ns, B, id, "t", 1)
        apply(ns, C, id, "h", 2)
        apply(ns, D, id, "d", 3)
        apply(ns, author("E"), id, "d", 4) -- no seat: the waiting list
        local v = Adv.get(id)
        local items = ns.AdventureUI.leaderMenu(v)
        eq(items[1].text, "名單", "名單 first"); eq(items[2].text, "團隊規劃", "團隊規劃 second")
        items[2].fn()
        ok(PUI.isShown(), "open")
        wow.advance(1)
        local plan = PUI.plan()
        eq(plan.size, 10, "the raid's size"); eq(plan.ticket, id, "tied to the ticket"); eq(plan.dest, "barrow", "dest")
        eq(seatNames(plan, 1, 4), "阿綠 牙山,小牙 石拳,測試甲,小牙 鐵顎", "tank, healer, then dps (the leader took a dps seat)")
        eq(plan.seats[1].role, "t", "role from the ticket"); eq(plan.seats[2].role, "h", "healer")
        eq(#plan.bench, 1, "the waiting list on the bench"); eq(plan.bench[1].name, "小綠 長牙", "bench name")
        -- Again: nothing twice; a second open finds the same plan.
        eq(P.importTicket(plan, v), 0, "nothing new")
        ns.AdventureUI.leaderMenu(v)[2].fn()
        eq(#P.list(), 1, "same plan")
        -- 帶入報名者 lists my raid tickets.
        local menu = PUI.ticketMenu(PUI.window().ticketButton)
        eq(#menu, 1, "one raid ticket of mine")
        -- A dungeon ticket has no 團隊規劃.
        local dm = Adv.open({ dungeon = "dm", roles = { t = 1, h = 1, d = 3 }, leaderRole = "d",
            slots = { { s = ns.Share.serverNow() + 2 * H, d = 2 * H } } })
        for _, it in ipairs(ns.AdventureUI.leaderMenu(Adv.get(dm))) do ok(it.text ~= "團隊規劃", "not on a dungeon ticket") end
    end)

    test("GF-028-C 3 templates: save (same name asks), apply (復原), rename, delete asks, 還原刪除", function()
        local ns = login()
        local P, PUI = ns.RaidPlan, ns.RaidPlanUI
        PUI.open()
        wow.advance(1)
        local w = PUI.window()
        local plan = PUI.plan()
        PUI.addGuild(w.guildButton, "阿綠"); PUI.addGuild(w.guildButton, "大綠")
        P.setSize(plan, 20)
        eq(w.applyTemplate._enabled, false, "no template yet")
        eq(PUI.pressSaveTemplate(), "asked", "asks a name")
        wow.acceptPopup("海加爾標準")
        eq(#P.templates(), 1, "saved"); eq(P.templates()[1].size, 20, "with its size")
        ok(w.status:GetText():find("海加爾標準", 1, true), "said")
        -- The same name asks first.
        PUI.pressSaveTemplate(); wow.acceptPopup("海加爾標準")
        ok(wow.popup() and wow.popup().text:find("蓋掉", 1, true), "overwrite asks")
        wow.acceptPopup()
        eq(#P.templates(), 1, "still one")
        -- Apply to a new plan; 復原 undoes it.
        local p2 = PUI.newPlan()
        local apply = PUI.templateMenu(w.applyTemplate, "apply")
        apply[1].fn()
        eq(p2.size, 20, "size from the template"); eq(seatNames(p2, 1, 2), "阿綠 牙山,大綠 短牙", "seats from the template")
        PUI.pressUndo()
        eq(p2.size, 40, "復原"); eq(seatNames(p2, 1, 2), "-,-", "empty again")
        -- Rename: a taken name is refused.
        P.saveTemplate(plan, "奧妮克希亞")
        local manage = PUI.templateMenu(w.manageTemplate, "manage")
        manage[1].fn(); wow.acceptPopup("奧妮克希亞")
        ok(w.status:GetText():find("同名", 1, true), "taken")
        manage[1].fn(); wow.acceptPopup("海加爾 A")
        eq(P.templates()[1].name, "海加爾 A", "renamed")
        -- Delete asks; 還原刪除 brings it back.
        manage = PUI.templateMenu(w.manageTemplate, "manage")
        manage[2].fn()
        ok(wow.popup().text:find("還原刪除", 1, true), "says how to undo")
        wow.acceptPopup()
        eq(#P.templates(), 1, "deleted"); eq(w.restoreTemplate._enabled, true, "還原刪除 on")
        PUI.pressRestoreTemplate()
        eq(#P.templates(), 2, "back"); eq(P.templates()[1].name, "海加爾 A", "in its place")
    end)

    -- A raid in the mock: GetRaidRosterInfo reads rows; SetRaidSubgroup / SwapRaidSubgroup change them.
    local function raid(rows, opts)
        opts = opts or {}
        local calls = {}
        IsInRaid = function() return true end
        GetNumGroupMembers = function() return #rows end
        UnitIsGroupLeader = function() return opts.lead ~= false end
        UnitName = function(u) if u == "player" then return "測試甲" end end
        GetRaidRosterInfo = function(i) local r = rows[i]; if r then return r[1], r.rank or 0, r[2] end end
        SetRaidSubgroup = function(i, g)
            calls[#calls + 1] = "set:" .. i .. ">" .. g
            if not opts.stuck then rows[i][2] = g end
        end
        SwapRaidSubgroup = function(i, j)
            calls[#calls + 1] = "swap:" .. i .. "<>" .. j
            if not opts.stuck then rows[i][2], rows[j][2] = rows[j][2], rows[i][2] end
        end
        return calls
    end

    test("GF-028-C 4 一鍵分組: off by default; out of combat, leader or assistant; one move a step, checked; 還原分組", function()
        local ns = login()
        local P, PUI = ns.RaidPlan, ns.RaidPlanUI
        PUI.open()
        wow.advance(1)
        local w = PUI.window()
        local plan = PUI.plan()
        P.setSize(plan, 10)
        local function put(i, name) plan.seats[i] = { name = name, role = "d", class = "" } end
        put(1, "測試甲"); put(2, "阿綠 牙山"); put(6, "小牙 石拳"); put(7, "小綠 長牙")
        local rows = { { "測試甲", 1, rank = 2 }, { "阿綠 牙山-測試伺服器", 2 }, { "小牙 石拳", 1 }, { "小綠 長牙", 1 },
            { "路人 乙", 1 } }
        local calls = raid(rows)
        eq(P.whyNot(false), "off", "off until tested in game")
        eq(w.applyButton._enabled, false, "button off")
        eq(PUI.toggleSetting(), true, "turned on")
        ok(w.settingButton:GetText():find("開", 1, true), "says 開")
        PUI.refresh()
        eq(w.applyButton._enabled, true, "button on")
        -- In combat: no.
        wow.enterCombat()
        eq(P.whyNot(false), "combat", "combat")
        wow.leaveCombat()
        UnitAffectingCombat = function(u) return u == "raid3" end
        eq(P.whyNot(false), "combat", "someone in combat")
        UnitAffectingCombat = nil
        -- Not leader or assistant.
        UnitIsGroupLeader = function() return false end
        rows[1].rank = 0
        eq(P.whyNot(false), "lead", "leader or assistant only")
        UnitIsGroupAssistant = function() return true end
        eq(P.whyNot(false), nil, "an assistant may")
        -- Asks first, then one move per step.
        eq(PUI.pressApply(), "asked", "asks")
        ok(wow.popup().text:find("還原分組", 1, true), "says how to undo")
        wow.acceptPopup()
        eq(#calls, 1, "one move at once: " .. table.concat(calls, ","))
        ok(P.busy(), "busy")
        eq(P.whyNot(false), "busy", "a second press waits")
        wow.advance(P.STEP + 0.01)
        wow.advance(P.STEP + 0.01)
        wow.advance(P.STEP + 0.01)
        wow.advance(P.STEP + 0.01)
        ok(not P.busy(), "done")
        eq(rows[2][2], 1, "阿綠 to group 1"); eq(rows[3][2], 2, "石拳 to group 2"); eq(rows[4][2], 2, "小綠 to group 2")
        eq(rows[5][2], 1, "the one not in the plan stays")
        ok(P.status:find("完成", 1, true), "said: " .. P.status)
        -- 還原分組: back as before.
        eq(PUI.pressRestore(), "asked", "asks")
        wow.acceptPopup()
        for _ = 1, 8 do wow.advance(P.STEP + 0.01) end
        eq(rows[2][2] .. rows[3][2] .. rows[4][2], "211", "back as before")
        ok(P.status:find("還原分組完成", 1, true), "said: " .. P.status)
    end)

    test("GF-028-C 5 一鍵分組 stops when the roster does not follow, when combat starts, swaps when a group is full", function()
        local ns = login()
        local P, PUI = ns.RaidPlan, ns.RaidPlanUI
        PUI.open()
        local plan = PUI.plan()
        P.setSize(plan, 10)
        P.setGroupsOn(true)
        plan.seats[6] = { name = "阿綠 牙山", role = "d", class = "" }
        local rows = { { "測試甲", 1, rank = 2 }, { "阿綠 牙山", 1 } }
        local calls = raid(rows, { stuck = true })
        P.apply(plan)
        for _ = 1, P.TRIES + 1 do wow.advance(P.STEP + 0.01) end
        ok(not P.busy(), "stopped")
        ok(P.status:find("名單沒有跟上", 1, true), "said why: " .. P.status)
        eq(#calls, 1, "no second try of the move")
        -- Combat in the middle.
        calls = raid(rows)
        plan.seats[7] = { name = "測試甲", role = "d", class = "" }
        P.apply(plan)
        wow.enterCombat()
        wow.advance(P.STEP + 0.01)
        ok(not P.busy() and P.status:find("戰鬥", 1, true), "stopped by combat: " .. P.status)
        wow.leaveCombat()
        -- Group 2 full of people who should not be there: a swap.
        rows = { { "測試甲", 1, rank = 2 }, { "阿綠 牙山", 1 }, { "甲", 2 }, { "乙", 2 }, { "丙", 2 }, { "丁", 2 }, { "戊", 2 } }
        calls = raid(rows)
        plan.seats[7] = nil
        P.apply(plan)
        ok(calls[1]:find("^swap:2<>3") ~= nil, "swapped: " .. table.concat(calls, ","))
        wow.advance(P.STEP + 0.01); wow.advance(P.STEP + 0.01)
        eq(rows[2][2], 2, "in group 2"); eq(rows[3][2], 1, "the other to group 1")
    end)

    test("GF-028-C 6 發布: asks; members see their own line only; the ticket's leader only; 撤回發布; GFTKR", function()
        local ns = login()
        local P, PUI = ns.RaidPlan, ns.RaidPlanUI
        eq(P.PREFIX, "GFTKR", "its own prefix")
        PUI.open()
        wow.advance(1)
        local w = PUI.window()
        local plan = PUI.plan()
        PUI.addGuild(w.guildButton, "阿綠"); PUI.addGuild(w.guildButton, "大綠")
        P.move(plan, { "s", 2 }, { "s", 7 })
        eq(PUI.pressPublish(), "asked", "asks")
        ok(wow.popup().text:find("只看到自己", 1, true), "says who sees what")
        wow.acceptPopup()
        ok(plan.pub, "published"); eq(w.publishButton:GetText(), "撤回發布", "button says 撤回發布")
        local rec = P.ledger:get(A, "P")
        ok(rec, "my GFTKR record")
        local list = P.decode(rec.v)
        eq(#list, 1, "one plan"); eq(list[1].name, plan.name, "its name")
        local rows = {}
        for _, r in ipairs(list[1].rows) do rows[#rows + 1] = r.a .. ":" .. r.g end
        eq(table.concat(rows, ","), B .. ":1," .. author("F") .. ":2", "who and which group")
        -- Edited after publishing: 更新發布.
        wow.advance(2)
        P.setRole(plan, { "s", 1 }, "t")
        PUI.refresh()
        eq(w.publishButton:GetText(), "更新發布", "changed since")
        -- A plan of B's names me: I see my line.
        local t = ns.Share.serverNow()
        local other = { id = "p1", name = "週四團", size = 20, seats = { [8] = { a = A, name = "測試甲", role = "h" } }, bench = {} }
        local v = P.encodePlan(other, t)
        eq(P.ledger:offer(B, "P", t, ns.Share.hash(v), v), "new", "taken")
        local mine = P.forMe()
        eq(#mine, 1, "one for me"); eq(P.myLine(mine[1]), "第 2 隊　補", "group and role")
        PUI.refresh()
        ok(w.mine:GetText():find("週四團", 1, true) and w.mine:GetText():find("第 2 隊", 1, true), "shown: " .. w.mine:GetText())
        -- Tied to a ticket that C leads: not taken from B.
        local tid = "tC1"
        offer(ns, C, "T", { { id = tid, ds = "barrow", rt = 2, rh = 3, rd = 5, cr = t, st = "o" } }, t)
        other.ticket = tid
        local v2 = P.encodePlan(other, t + 1)
        P.ledger:offer(B, "P", t + 1, ns.Share.hash(v2), v2)
        eq(#P.forMe(), 0, "not the ticket's leader: ignored")
        -- Broken values are refused whole.
        eq(P.decode("id=p1,sz=25,t=1,r="), nil, "size 25")
        eq(P.decode("id=p1,sz=10,t=1,r=" .. B .. ":5:t"), nil, "group 5 in a 10")
        eq(P.decode("id=p1,sz=10,t=1,r=" .. B .. ":1:x"), nil, "role x")
        -- 撤回發布 (asks): my record no longer has it.
        P.publish(plan)
        PUI.refresh()
        eq(PUI.pressPublish(), "asked", "asks")
        ok(wow.popup().text:find("收不回", 1, true), "says what cannot be undone")
        wow.acceptPopup()
        ok(not plan.pub, "withdrawn")
        eq(#P.decode(P.ledger:get(A, "P").v), 0, "record without it")
        -- Deleting a published plan withdraws it.
        P.publish(plan)
        P.delete(plan.id)
        eq(#P.decode(P.ledger:get(A, "P").v), 0, "deleted: withdrawn")
    end)

    test("GF-028-C 8 GFTKR: a client without it (older version) takes nothing and nothing breaks; GFTKA digests untouched", function()
        local ns = login()
        local P, Adv = ns.RaidPlan, ns.Adventure
        local id = raidTicket(ns)
        local function digests(l)
            local out = {}
            for _, a in ipairs(l:authors()) do out[#out + 1] = a .. "=" .. l:digest(a) end
            table.sort(out)
            return table.concat(out, ",")
        end
        local before = digests(Adv.ledger)
        ok(wow.state.prefixes.GFTKR, "this version registers GFTKR")
        -- Publishing writes GFTKR only.
        local plan = P.new({ size = 10, ticket = id, dest = "barrow" })
        plan.seats[1] = { a = B, name = "阿綠 牙山", role = "t", class = "WARRIOR" }
        P.publish(plan)
        eq(digests(Adv.ledger), before, "GFTKA digests unchanged by publishing")
        ok(P.ledger:get(A, "P"), "GFTKR record")
        -- B's published plan as it comes over the wire.
        local t = ns.Share.serverNow()
        local other = { id = "p1", name = "週四團", size = 20, seats = { [8] = { a = A, name = "測試甲", role = "h" } }, bench = {} }
        local v = P.encodePlan(other, t)
        local msg = "L1~V~" .. B .. "~P~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
        ok(#msg <= 250, "one message")
        wow.fire("CHAT_MSG_ADDON", "GFTKR", msg, "GUILD", "阿綠 牙山-測試伺服器")
        ok(P.ledger:get(B, "P"), "this version takes it")
        eq(#P.forMe(), 1, "and shows my line")
        -- An older client: no GFTKR ledger (it never registered the prefix).
        ns = login()
        Adv = ns.Adventure
        raidTicket(ns)
        for i = #ns.Ledger.list, 1, -1 do
            if ns.Ledger.list[i].cfg.prefix == "GFTKR" then table.remove(ns.Ledger.list, i) end
        end
        local adv0, count0 = digests(Adv.ledger), Adv.ledger:count()
        local good = pcall(wow.fire, "CHAT_MSG_ADDON", "GFTKR", msg, "GUILD", "阿綠 牙山-測試伺服器")
        ok(good, "no error")
        eq((ns.Ledger.dispatch("GFTKR", msg, "GUILD", "阿綠 牙山-測試伺服器")), false, "no ledger takes it")
        eq(digests(Adv.ledger), adv0, "GFTKA digests untouched"); eq(Adv.ledger:count(), count0, "no GFTKA record")
        wow.advance(5)
        for _, m in ipairs(wow.state.sent) do ok(m.prefix ~= "GFTKR", "the older client sends nothing on GFTKR") end
    end)

    test("GF-028-C 9 發布 refused (too many rows, a refused record): not shown as published, the other published plans stay; bench cap", function()
        local ns = login()
        local P, PUI = ns.RaidPlan, ns.RaidPlanUI
        PUI.open()
        wow.advance(1)
        local w = PUI.window()
        local one = PUI.plan()
        one.seats[1] = { a = B, name = "阿綠 牙山", role = "t", class = "WARRIOR" }
        ok(P.publish(one), "the first plan published")
        local function published()
            local out = {}
            for _, p in ipairs(P.decode(P.ledger:get(A, "P").v)) do out[#out + 1] = p.id end
            return table.concat(out, ",")
        end
        eq(published(), one.id, "on the wire")
        -- A plan with 40 seats and 21 on the bench (as after 人數 40 -> 10 and back): 61 rows.
        local big = PUI.newPlan()
        for i = 1, 40 do big.seats[i] = { a = "0000-1" .. string.format("%07d", i), name = "甲" .. i, role = "d", class = "" } end
        for i = 1, 21 do big.bench[i] = { a = "0000-2" .. string.format("%07d", i), name = "乙" .. i, role = "d", class = "" } end
        eq(P.rows(big), 61, "61 rows")
        local r, why = P.publish(big)
        eq(r, nil, "refused"); eq(why, "rows", "too many rows"); eq(big.pub, nil, "not published")
        eq(PUI.pressPublish(), "asked", "asks"); wow.acceptPopup()
        ok(w.status:GetText():find("人太多", 1, true), "the window says why: " .. w.status:GetText())
        eq(w.publishButton:GetText(), "發布", "still 發布")
        eq(published(), one.id, "the first one is still published")
        -- The ledger refuses the record (any reason): put back, the others stay.
        local small = PUI.newPlan()
        small.seats[1] = { a = C, name = "小牙 石拳", role = "h", class = "MAGE" }
        local valid = P.ledger.cfg.validValue
        P.ledger.cfg.validValue = function() return false end
        r, why = P.publish(small)
        eq(r, nil, "refused"); eq(why, "refused", "by the ledger"); eq(small.pub, nil, "put back")
        eq(select(2, P.withdraw(one)), "refused", "a refused withdraw"); ok(one.pub, "still published")
        P.ledger.cfg.validValue = valid
        eq(published(), one.id, "the record as before")
        ok(P.publish(small), "published once it is accepted")
        eq(published(), small.id .. "," .. one.id, "both")
        -- The bench stops at 20 while editing.
        local p4 = PUI.newPlan()
        P.setSize(p4, 10)
        for i = 1, 10 do p4.seats[i] = { a = "0000-3" .. string.format("%07d", i), name = "丙" .. i, role = "d", class = "" } end
        for i = 1, P.MAX_BENCH do p4.bench[i] = { a = "0000-4" .. string.format("%07d", i), name = "丁" .. i, role = "d", class = "" } end
        eq(select(2, P.add(p4, { a = D, name = "小牙 鐵顎", role = "d", class = "" })), "bench", "add: bench full")
        eq(select(2, P.move(p4, { "s", 1 }, { "b" })), "bench", "move: bench full")
        PUI.refresh()
        PUI.pick({ "s", 1 }); PUI.dropOnBench()
        ok(w.status:GetText():find("候補已滿", 1, true), "said: " .. w.status:GetText())
        eq(p4.seats[1].name, "丙1", "stayed")
    end)

    test("GF-028-C 10 edits to a published plan go out only on 更新發布, not with another plan's publish or withdraw", function()
        local ns = login()
        local P = ns.RaidPlan
        local a = P.new({ size = 10, name = "甲團" })
        a.seats[1] = { a = B, name = "阿綠 牙山", role = "t", class = "WARRIOR" }
        ok(P.publish(a), "A published")
        local function rowsOf(id)
            for _, p in ipairs(P.decode(P.ledger:get(A, "P").v)) do
                if p.id == id then
                    local out = {}
                    for _, r in ipairs(p.rows) do out[#out + 1] = r.a .. ":" .. r.g .. ":" .. r.role end
                    return table.concat(out, ",")
                end
            end
        end
        eq(rowsOf(a.id), B .. ":1:t", "A as published")
        -- A edited, not published again.
        wow.advance(2)
        P.add(a, { a = C, name = "小牙 石拳", role = "h", class = "MAGE" })
        P.setRole(a, { "s", 1 }, "d")
        ok(P.dirty(a), "A has edits not published")
        -- B published, then withdrawn: A on the wire stays as published.
        local b = P.new({ size = 10, name = "乙團" })
        b.seats[1] = { a = D, name = "小牙 鐵顎", role = "d", class = "" }
        ok(P.publish(b), "B published")
        eq(rowsOf(a.id), B .. ":1:t", "A unchanged by B's publish")
        ok(P.withdraw(b), "B withdrawn")
        eq(rowsOf(a.id), B .. ":1:t", "A unchanged by B's withdraw")
        -- A over 60 rows locally does not stop B.
        for i = 1, 8 do a.seats[i + 2] = { a = "0000-5" .. string.format("%07d", i), name = "戊" .. i, role = "d", class = "" } end
        for i = 1, 55 do a.bench[i] = { a = "0000-6" .. string.format("%07d", i), name = "己" .. i, role = "d", class = "" } end
        ok(P.rows(a) > P.MAX_ROWS, "A too big now")
        ok(P.publish(b), "B still publishes")
        eq(rowsOf(a.id), B .. ":1:t", "A as published")
        -- 更新發布 sends A's edits (and is refused while it is too big).
        eq(select(2, P.publish(a)), "rows", "A too big to update")
        eq(rowsOf(a.id), B .. ":1:t", "A as published")
        for i = 1, 55 do a.bench[i] = nil end
        ok(P.publish(a), "A updated")
        ok(rowsOf(a.id):find(B .. ":1:d", 1, true) and rowsOf(a.id):find(C .. ":1:h", 1, true), "A's edits out: " .. rowsOf(a.id))
        ok(rowsOf(b.id), "B still there")
    end)

    test("GF-028-C 7 探測 P8: 移動目標 moves with SetRaidSubgroup and reads the group after; 移回", function()
        local ns = login()
        local L = ns.Probe.Live
        local rows = { { "測試甲", 1, rank = 2 }, { "阿綠 牙山", 1 } }
        local calls = raid(rows)
        UnitExists = function(u) return u == "target" or u == "player" end
        UnitIsPlayer = function() return true end
        UnitIsUnit = function() return false end
        UnitName = function(u) if u == "target" then return "阿綠" end if u == "player" then return "測試甲" end end
        local labels = {}
        for _, s in ipairs(ns.Probe.Live.ui.SECTIONS) do
            if s.key == "party" then for _, b in ipairs(s.buttons) do labels[#labels + 1] = b[1] end end
        end
        ok(table.concat(labels, ","):find("移動目標,移回", 1, true), "buttons: " .. table.concat(labels, ","))
        eq(select(2, L.moveTarget()), "idle", "needs 開始")
        L.setParty(true)
        local e = L.moveTarget()
        ok(e and e.e == "MOVE", "logged")
        eq(calls[1], "set:2>2", "SetRaidSubgroup to the next group with room")
        wow.advance(2.1)
        eq(#e.checks, #L.MOVE_CHECKS, "read after each wait"); eq(e.checks[1].sub, 2, "moved")
        local text = L.sectionText("party", true)
        ok(text:find("移動目標", 1, true) and text:find("0.1 秒後第 2 隊", 1, true), "shown: " .. text)
        L.moveBack()
        eq(calls[2], "set:2>1", "back to group 1")
        L.setParty(false)
    end)
end
