-- GF-056-A: 團本意願 batch 1-0 (GF-054-A §3.6, §5.8): the leader adds people
-- to the roster of their own raid ticket (toolkit or not), and the 1A probe
-- 伺服器時間 (Q1, Q2). Offline only; made-up names. I am A (測試甲).

return function(T)
    local test0, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local H = 3600

    local LEAK = { "IsInInstance", "IsInRaid", "IsInGroup", "GetNumGroupMembers", "UnitIsGroupLeader",
        "C_DateAndTime", "GetGameTime", "GetServerTime", "time" }
    local function test(name, fn)
        test0(name, function()
            local saved = {}
            for _, n in ipairs(LEAK) do saved[n] = rawget(_G, n) end
            local good, err = pcall(fn)
            for _, n in ipairs(LEAK) do _G[n] = saved[n] end
            if not good then error(err, 0) end
        end)
    end

    -- Forever names; three more members (E, F, G) online who never ran the toolkit.
    local EXTRA = { { "小綠 長牙", "PRIEST", "E" }, { "大綠 短牙", "MAGE", "F" }, { "老綠 斷牙", "ROGUE", "G" } }
    local function raidRoster()
        local r = wow.defaultRoster()
        r[2].name = "阿綠 牙山-測試伺服器"
        r[3].name = "小牙 石拳-測試伺服器"
        r[4].name = "小牙 鐵顎-測試伺服器"
        r[3].online = true
        r[4].online = true
        for _, x in ipairs(EXTRA) do
            r[#r + 1] = { name = x[1] .. "-測試伺服器", rank = "會員", level = 60, class = "?", classToken = x[2],
                zone = "奧格瑪", online = true, guid = "Player-0000-0000000" .. x[3] }
        end
        return r
    end
    local function login()
        wow.reset({ roster = raidRoster() })
        local ns = wow.login(ADDON_DIR)
        ns.Adventure.resetSession(); ns.Raid.resetSession()
        return ns
    end
    local function author(x) return "0000-0000000" .. x end
    local E, F, G = author("E"), author("F"), author("G")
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
    local function withdraw(ns, a, id, dt, from)
        local t = ns.Share.serverNow() + (dt or 1)
        local e = { id = id, ac = "wd", at = t, ro = "d", rb = "" }
        if from then e.ap, e.ak = from, "ap" end
        return offer(ns, a, "A", { e }, t)
    end
    local function raidTicket(ns, roles, lr, mode)
        return ns.Adventure.open({ dungeon = "barrow", roles = roles or { t = 2, h = 3, d = 5 }, leaderRole = lr or "t",
            mode = mode, slots = { { s = ns.Share.serverNow() + 2 * H, d = 3 * H } } })
    end
    local function myEntry(ns, id)
        for _, e in ipairs(ns.Adventure.listOf(A, "T")) do if e.id == id then return e end end
    end
    local function names(list)
        local out = {}
        for _, p in ipairs(list) do out[#out + 1] = p.name end
        return table.concat(out, ",")
    end

    test("GF-056-A 1 wire: 'm' and mr; 0.16.66's decoding drops 'm' and never takes it for an invitation", function()
        local ns = login()
        local Adv = ns.Adventure
        local s = "x1:k:a;x2:m:b;x3:p:c;x4:i:d;x5:z:e"
        local old = Adv.decodeDecisions(s)
        local kinds = {}
        for _, d in ipairs(old) do kinds[#kinds + 1] = d.a .. d.k end
        eq(table.concat(kinds, ","), "x1k,x3p,x4i", "0.16.66 reading: k / p / i only, m and z dropped")
        local all = Adv.decodeDecisions(s, true)
        eq(#all, 4, "with 'm' (still no z)")
        eq(all[2].k, "m", "m kept")
        local r = Adv.decodeAddRoles("x2:hb;x3:t;x4:q;x5:")
        eq(r.x2.role .. tostring(r.x2.bench), "htrue", "role + 候補")
        eq(r.x3.role, "t", "plain role"); eq(r.x4, nil, "a bad role dropped"); eq(r.x5, nil, "empty dropped")
        eq(Adv.encodeAddRoles({ b = { role = "d" }, a = { role = "h", bench = true } }), "a:hb;b:d", "sorted pairs")
        eq(Adv.encodeAddRoles({}), nil, "nothing: no field")

        -- The real ticket: E (no toolkit) added; the record still passes the old checks.
        local id = raidTicket(ns)
        ok(Adv.leaderAdd(id, E, "h"), "added")
        local e = myEntry(ns, id)
        ok(e.dc:find(E .. ":m:", 1, true), "dc carries the m: " .. tostring(e.dc))
        eq(e.mr, E .. ":h", "mr carries the role")
        local rec = Adv.ledger:get(A, "T")
        ok(Adv.decodeList(rec.v) ~= nil and #rec.v < 12000, "the T record decodes (0.16.66 keeps unknown fields as text)")
        -- A 0.16.66 replay: the same view with the old decoding (no 'm').
        local real = Adv.decodeDecisions
        Adv.decodeDecisions = function(x) return real(x) end
        local ov = Adv.view(e, A, {}, {})
        Adv.decodeDecisions = real
        eq(#ov.members, 0, "0.16.66: not on the ticket")
        eq(#ov.invited, 0, "0.16.66: not taken for an invitation")
        eq(#ov.waitlist + #ov.pending, 0, "0.16.66: nowhere")
        eq(next(ov.kicked), nil, "0.16.66: not kicked either")
        local nv = Adv.get(id)
        eq(#nv.members, 1, "this version: seated"); eq(nv.members[1].a, E, "E")
        -- The website upload keeps 0.16.66's reading (the m is not uploaded).
        local up = Adv.ticketUpload(e, nv)
        eq(up.decisions, nil, "no decision uploaded for the add")
    end)

    test("GF-056-A 2 add: toolkit or not, role chosen, 團長加的 mark, counts; only my open raid tickets", function()
        local ns = login()
        local Adv, R, RUI = ns.Adventure, ns.Raid, ns.RaidUI
        local id = raidTicket(ns, { t = 2, h = 3, d = 5 }, "t")
        eq(Adv.addCheck(Adv.get(id), E).reach, "maybe", "E never ran the toolkit")
        ok(Adv.leaderAdd(id, E, "h"), "E as healer")
        ok(Adv.leaderAdd(id, F, "d"), "F as dps")
        local v = Adv.get(id)
        local r = R.roster(v)
        eq(names(r.cols.h), "小綠 長牙", "E in the healer column"); ok(r.cols.h[1].added, "marked added")
        eq(names(r.cols.d), "大綠 短牙", "F in dps")
        eq(R.countText(r), "坦 1/2　補 1/3　輸出 1/5", "counted like any member (the leader on tank)")
        eq(v.left, 7, "seats left")
        RUI.open(v); wow.advance(1)
        local w = RUI.window()
        ok(w.cols.h:GetText():find("小綠 長牙|r 60（團長加的）", 1, true), "the mark: " .. w.cols.h:GetText())
        ok(not w.cols.t:GetText():find("團長加的", 1, true), "the leader has no mark")
        -- Not twice, not myself, not outside the roster; bad role.
        eq(select(2, Adv.leaderAdd(id, E, "h")), "already", "already seated")
        eq(select(2, Adv.leaderAdd(id, A, "t")), "self", "not myself")
        eq(select(2, Adv.leaderAdd(id, "0000-00000099", "t")), "not-member", "not a guild member")
        eq(select(2, Adv.leaderAdd(id, G, "x")), "role", "role t / h / d")
        -- Only raid tickets; only open ones; only mine.
        local dm = Adv.open({ dungeon = "dm", roles = { t = 1, h = 1, d = 3 }, leaderRole = "d",
            slots = { { s = ns.Share.serverNow() + 2 * H, d = 2 * H } } })
        eq(select(2, Adv.leaderAdd(dm, G, "d")), "raid", "not on a dungeon ticket")
        offer(ns, B, "T", { { id = "a" .. ns.Share.hash(B) .. ".zz1", src = "g", ver = 1, cr = ns.Share.serverNow(),
            ds = "barrow", rt = 2, rh = 3, rd = 5, lr = "t", st = "o", sa = ns.Share.serverNow(), md = "a",
            ts = "1-" .. ns.Share.b36(ns.Share.serverNow() + 2 * H) .. "-" .. ns.Share.b36(3 * H) .. "-" } })
        local bv = Adv.get("a" .. ns.Share.hash(B) .. ".zz1")
        ok(bv ~= nil, "B's raid ticket")
        eq(Adv.addBlocked(bv), "mine", "only the leader of the ticket (團本管理者 is 1A)")
        Adv.leader(id, "cancel")
        eq(select(2, Adv.leaderAdd(id, G, "d")), "closed", "not on a cancelled ticket")
    end)

    test("GF-056-A 3 右鍵: change role, bench (never refilled by itself), back, 移出; 復原 the last 30", function()
        local ns = login()
        local Adv, R = ns.Adventure, ns.Raid
        local id = raidTicket(ns, { t = 2, h = 3, d = 5 }, "t")
        ok(Adv.leaderAdd(id, E, "h"), "E healer")
        ok(Adv.leaderAddChange(id, E, { role = "t" }), "to tank")
        local v = Adv.get(id)
        eq(names(R.roster(v).cols.t), "測試甲,小綠 長牙", "now a tank")
        eq(v.added[E].role, "t", "mr says t")
        ok(Adv.leaderAddChange(id, E, { bench = true }), "to the bench")
        v = Adv.get(id)
        eq(#v.members, 0, "off the seats"); eq(v.waitlist[1].a, E, "on the bench"); ok(v.waitlist[1].held, "held")
        -- Someone leaves a tank seat: a held person is not refilled.
        apply(ns, B, id, "t", 1)
        withdraw(ns, B, id, 2, ns.Share.serverNow() + 1)
        v = Adv.get(id)
        eq(#v.members, 0, "E stays on the bench")
        ok(Adv.leaderAddChange(id, E, { bench = false }), "back")
        v = Adv.get(id)
        eq(v.members[1].a, E, "seated again"); eq(v.members[1].role, "t", "as tank")
        ok(Adv.leaderAddRemove(id, E), "移出")
        v = Adv.get(id)
        eq(#v.members, 0, "gone"); ok(v.kicked[E], "a kick like the ticket's own")
        local e = myEntry(ns, id)
        eq(e.mr, nil, "mr cleaned"); ok(e.dc:find(E .. ":k:", 1, true) and not e.dc:find(E .. ":m:", 1, true), "k replaced m")
        eq(select(2, Adv.leaderAddChange(id, E, { role = "h" })), "not-added", "no change after 移出")
        -- 復原, one at a time: back, bench, tank, the add.
        ok(Adv.addUndoLast(id), "undo 移出")
        v = Adv.get(id)
        eq(v.members[1] and v.members[1].a, E, "seated again"); eq(myEntry(ns, id).mr, E .. ":t", "tank again")
        ok(Adv.addUndoLast(id), "undo 回到名單")
        ok(Adv.get(id).waitlist[1].held, "on the bench again")
        ok(Adv.addUndoLast(id), "undo 移到候補")
        ok(Adv.addUndoLast(id), "undo 改職責")
        eq(Adv.get(id).members[1].role, "h", "healer again")
        ok(Adv.addUndoLast(id), "undo the add")
        v = Adv.get(id)
        eq(#v.members + #v.waitlist, 0, "as before"); eq(myEntry(ns, id).dc, nil, "no decision left")
        eq(select(2, Adv.addUndoLast(id)), "none", "nothing more")
        -- At most 30 steps kept.
        ok(Adv.leaderAdd(id, F, "d"), "F")
        for i = 1, 35 do Adv.leaderAddChange(id, F, { role = (i % 2 == 0) and "d" or "h" }) end
        eq(#Adv.addUndo[id], Adv.ADD_UNDO_MAX, "30 kept")
        -- A kick then an add: the add takes the kick's place (one decision per person).
        Adv.leader(id, "kick", G)
        ok(Adv.leaderAdd(id, G, "d"), "added after a kick")
        local n = 0
        for part in myEntry(ns, id).dc:gmatch("[^;]+") do if part:find(G, 1, true) then n = n + 1 end end
        eq(n, 1, "one decision for G")
        ok(Adv.get(id).added[G], "G added")
    end)

    test("GF-056-A 4 their own 退出 counts; signed up already = 核准入座; an invitation becomes a seat", function()
        local ns = login()
        local Adv = ns.Adventure
        -- Consent mode: B signs up and waits for the leader.
        local id = raidTicket(ns, { t = 2, h = 3, d = 5 }, "t", "c")
        apply(ns, B, id, "d", 1)
        local v = Adv.get(id)
        eq(v.pending[1] and v.pending[1].a, B, "B pending")
        local c = Adv.addCheck(v, B)
        ok(c.can, "can add a signed-up person"); eq(c.place, "p", "they are pending")
        wow.advance(5)
        ok(Adv.leaderAdd(id, B, "h"), "add B as healer")
        v = Adv.get(id)
        eq(v.members[1].a, B, "approved and seated"); eq(v.members[1].role, "h", "the leader's role")
        eq(v.members[1].added, nil, "no 團長加的 mark: they signed up themselves")
        eq(#v.pending, 0, "not pending any more")
        -- Their own later sign-up changes nothing (shown once).
        apply(ns, B, id, "d", 10)
        v = Adv.get(id)
        eq(#v.members, 1, "once"); eq(v.members[1].role, "h", "same seat")
        -- An unanswered invitation, then an add: seated, no longer 受邀請.
        Adv.leader(id, "invite", C)
        eq(#Adv.get(id).invited, 1, "invited")
        ok(Adv.leaderAdd(id, C, "d"), "add C")
        v = Adv.get(id)
        eq(#v.invited, 0, "the invitation went"); ok(v.added[C], "C added")
        -- D added (has the toolkit), then D presses 退出: their decision wins.
        wow.advance(5)
        ok(Adv.leaderAdd(id, D, "d"), "add D")
        wow.advance(5)
        withdraw(ns, D, id, 1)
        v = Adv.get(id)
        eq(Adv.placeOn(v, D), nil, "D left by themselves")
        ok(v.selfLeft[D], "the leader is told 自己退出")
        -- A role change by the leader afterwards does not put them back.
        ok(Adv.leaderAddChange(id, D, { role = "t" }), "the leader changes the role")
        eq(Adv.placeOn(Adv.get(id), D), nil, "still out: their 退出 is later than the add")
        local items = ns.RaidUI.lines(Adv.get(id))
        ok(items.selfLeft and items.selfLeft:find("小牙 鐵顎", 1, true), "名單 says who left: " .. tostring(items.selfLeft))
        -- Adding them again (asked first in the window) is a new add.
        c = Adv.addCheck(Adv.get(id), D)
        ok(c.left, "they left before")
        wow.advance(5)
        ok(Adv.leaderAdd(id, D, "d"), "again")
        v = Adv.get(id)
        eq(Adv.placeOn(v, D), "m", "back on"); eq(v.selfLeft[D], nil, "no longer listed as left")
        -- The same second: 退出 after the add (KIND_ORDER).
        local e = myEntry(ns, id)
        local tAdd
        for _, d in ipairs(Adv.decodeDecisions(e.dc, true)) do if d.a == D then tAdd = d.t end end
        offer(ns, D, "A", { { id = id, ac = "wd", at = tAdd, ro = "d", rb = "" } }, tAdd + 1)
        eq(Adv.placeOn(Adv.get(id), D), nil, "a 退出 of the same second still counts")
    end)

    test("GF-056-A 5 人數與成團, full role asks for the bench, one-click invite and 帶入報名者 take them", function()
        local ns = login()
        local Adv, R, P = ns.Adventure, ns.Raid, ns.RaidPlan
        local id = raidTicket(ns, { t = 1, h = 1, d = 2 }, "d")
        ok(Adv.leaderAdd(id, E, "h"), "healer"); ok(Adv.leaderAdd(id, F, "t"), "tank")
        ok(Adv.leaderAdd(id, G, "d"), "dps")
        local v = Adv.get(id)
        eq(v.left, 0, "every seat taken"); ok(v.full, "full")
        eq(v.state, "formed", "成團 (one slot: finalized by the first member, full)")
        -- One more dps: the role is full, they wait (and refill when a seat frees).
        -- (Adds within one second go in GUID order, as every replayed event: a second apart here.)
        wow.advance(1)
        ok(Adv.leaderAdd(id, B, "d"), "B as dps")
        v = Adv.get(id)
        eq(v.waitlist[1].a, B, "B waits"); eq(v.waitlist[1].held, nil, "not held: can refill")
        ok(Adv.leaderAddRemove(id, G), "G out")
        v = Adv.get(id)
        eq(Adv.placeOn(v, B), "m", "B refilled into the dps seat")
        -- One-click invite: the added ones are in the list (名-姓).
        local list = R.toInvite(v, { names = {} }, ns.now())
        local inv = {}
        for _, x in ipairs(list) do inv[#inv + 1] = x.name end
        local s = table.concat(inv, ",")
        ok(s:find("小綠-長牙", 1, true) and s:find("大綠-短牙", 1, true), "added people invited: " .. s)
        -- 團隊組成規劃 帶入報名者.
        local plan = P.new({ size = 10, dest = "barrow" })
        local n = P.importTicket(plan, v)
        ok(n >= 4, "brought in: " .. n)
        local got = {}
        for i = 1, plan.size do if plan.seats[i] then got[plan.seats[i].name] = plan.seats[i].role end end
        eq(got["小綠 長牙"], "h", "E as healer"); eq(got["大綠 短牙"], "t", "F as tank")
        -- The window: a full role asks first.
        local RUI = ns.RaidUI
        RUI.open(v); wow.advance(1)
        ns.Framework.moduleSettings("adventure")[RUI.HINT_SETTING] = true
        eq(RUI.addAs(C, "t"), "asked", "tank full: asks")
        ok(wow.popup().text:find("坐滿了", 1, true), "坐滿了，放候補？")
        wow.acceptPopup()
        eq(Adv.placeOn(Adv.get(id), C), "w", "C on the bench")
        ok(RUI.note:find("候補", 1, true), "said: " .. tostring(RUI.note))
    end)

    test("GF-056-A 6 the window: 加人 (hint once, name, role), right-click menus, 復原; only my ticket", function()
        local ns = login()
        local Adv, RUI = ns.Adventure, ns.RaidUI
        local id = raidTicket(ns, { t = 2, h = 3, d = 5 }, "t")
        RUI.open(Adv.get(id)); wow.advance(1)
        local w = RUI.window()
        eq(w.addButton:GetText(), "加人", "加人 button"); eq(w.undoButton:GetText(), "復原", "復原 button")
        eq(w.addButton._enabled, true, "on"); eq(w.undoButton._enabled, false, "nothing to undo yet")
        -- First press: the hint (舊版看不到), then the name box.
        wow.click(w.addButton)
        local pop = wow.popup()
        ok(pop and pop.text:find("舊版工具箱的人看不到團長加的人", 1, true), "hint first: " .. tostring(pop and pop.text))
        wow.acceptPopup()
        -- GF-072-A: then the one roster picker (no name box).
        local pk = ns.RosterPick.window(RUI.PICK_NAME)
        ok(pk and pk:IsShown() and wow.popup() == nil, "then the roster picker")
        pk:Hide()
        -- One match: the role menu (職責定位 unknown: 輸出 suggested first).
        local items = RUI.addByName("小綠", w.addButton)
        eq(items[1].text, "加入 小綠 長牙：選職責", "header"); eq(items[2].text, "輸出（建議）", "suggested first")
        local heal
        for _, it in ipairs(items) do if it.text == "補" then heal = it end end
        heal.fn()
        local v = Adv.get(id)
        eq(Adv.placeOn(v, E), "m", "added"); eq(v.members[1].role, "h", "as healer")
        ok(RUI.note:find("已加入 小綠 長牙（補）", 1, true) and RUI.note:find("不會收到通知", 1, true), "said: " .. RUI.note)
        -- Second press: no hint again.
        wow.click(w.addButton)
        ok(wow.popup() == nil and pk:IsShown(), "straight to the picker")
        pk:Hide()
        -- Several matches: a menu of names.
        local many = RUI.addByName("綠")
        ok(#many >= 3, "several names")
        eq(#RUI.addByName("沒有這個人"), 0, "none"); ok(RUI.note:find("找不到", 1, true), "said")
        -- Right-click on the healer column: E's menu.
        RUI.refresh()
        local menu = RUI.columnMenu("h", w.hits.h)
        eq(menu[1].text, "小綠 長牙（團長加的）", "E's menu")
        local texts = {}
        for _, it in ipairs(menu) do texts[#texts + 1] = it.text end
        eq(table.concat(texts, ","), "小綠 長牙（團長加的）,改成坦,改成輸出,移到候補,移出", "the items")
        eq(RUI.columnMenu("t"), nil, "no added people in the tank column")
        wow.click(w.hits.h, "RightButton")
        ok(_G[ns.Framework.MENU_NAME] and _G[ns.Framework.MENU_NAME]:IsShown(), "the right-click opens it")
        _G[ns.Framework.MENU_NAME]:Hide()
        menu[#menu].fn() -- 移出
        eq(Adv.placeOn(Adv.get(id), E), nil, "out")
        RUI.refresh()
        eq(w.undoButton._enabled, true, "復原 on")
        wow.click(w.undoButton)
        eq(Adv.placeOn(Adv.get(id), E), "m", "back")
        ok(RUI.note:find("已復原：小綠 長牙", 1, true), "said")
        -- Bench menu.
        local benchItem
        for _, it in ipairs(RUI.personMenu(E)) do if it.text == "移到候補" then benchItem = it end end
        benchItem.fn()
        local bm = RUI.columnMenu("bench")
        ok(bm and bm[1].text:find("小綠 長牙", 1, true), "bench menu")
        local back
        for _, it in ipairs(bm) do if it.text == "回到名單" then back = it end end
        ok(back, "回到名單 on the bench")
        -- Someone else's ticket: no 加人.
        offer(ns, B, "T", { { id = "a" .. ns.Share.hash(B) .. ".zz2", src = "g", ver = 1, cr = ns.Share.serverNow(),
            ds = "barrow", rt = 2, rh = 3, rd = 5, lr = "t", st = "o", sa = ns.Share.serverNow(), md = "a",
            ts = "1-" .. ns.Share.b36(ns.Share.serverNow() + 2 * H) .. "-" .. ns.Share.b36(3 * H) .. "-" } })
        RUI.open(Adv.get("a" .. ns.Share.hash(B) .. ".zz2")); wow.advance(1)
        eq(w.addButton._enabled, false, "加人 off on someone else's ticket")
        eq(RUI.pressAdd(), "mine", "refused")
    end)

    test("GF-056-A 7 通知: the person added is told; the leader is not told about own adds; 自己退出 is", function()
        local ns = login()
        local Adv = ns.Adventure
        local id = raidTicket(ns, { t = 2, h = 3, d = 5 }, "t")
        apply(ns, C, id, "d", 1)
        ok(Adv.leaderAdd(id, B, "h"), "B added")
        local v = Adv.get(id)
        local t = ns.Share.serverNow()
        -- As the leader: C's sign-up is news, B (added by me) is not.
        local mine = Adv.notifyEvents(v, A, nil, t)
        local keys = {}
        for _, e in ipairs(mine) do keys[#keys + 1] = e.module .. ":" .. e.key:gsub("^[^|]*|", "") end
        local s = table.concat(keys, ",")
        ok(s:find("adv_signup:sign|" .. C, 1, true), "C's sign-up: " .. s)
        ok(not s:find("sign|" .. B, 1, true), "not B (I added them)")
        -- As B: told the leader added them (adv_result).
        local theirs = Adv.notifyEvents(v, B, nil, t)
        local told
        for _, e in ipairs(theirs) do if e.key:find("|added|", 1, true) then told = e end end
        ok(told and told.module == "adv_result", "B is told")
        ok(told.text:find("把你加進了冒險單", 1, true), told and told.text or "-")
        -- B presses 退出: the leader is told.
        withdraw(ns, B, id, 3)
        v = Adv.get(id)
        local leftNews
        for _, e in ipairs(Adv.notifyEvents(v, A, nil, ns.Share.serverNow() + 5)) do
            if e.key:find("|selfleft|", 1, true) then leftNews = e end
        end
        ok(leftNews and leftNews.module == "adv_leader" and leftNews.text:find("自己退出", 1, true), "the leader is told")
    end)

    test("GF-056-A 8 探測 伺服器時間: a button, nothing listens or is sent; works with the calls missing", function()
        local ns = login()
        local L = ns.Probe.Live
        ns.Diag.open()
        wow.click(ns.Diag.probeButton)
        local blk
        for _, b in ipairs(L.ui.blocks()) do if b.key == "time" then blk = b end end
        ok(blk, "a 伺服器時間 section")
        eq(blk.buttons[1]:GetText(), "讀取", "讀取"); eq(blk.buttons[2]:GetText(), "複製", "複製")
        ok(blk.body:GetText():find("不送出任何資料", 1, true), "says nothing is sent")
        eq((GreenFangToolkitDB.probe and GreenFangToolkitDB.probe.live or {}).time, nil, "nothing saved before the button")
        -- Missing calls: no error.
        C_DateAndTime, GetGameTime = nil, nil
        local sentBefore = #(wow.state.sent or {})
        wow.click(blk.buttons[1])
        L.ui.refresh()
        local text = blk.body:GetText()
        ok(text:find("GetCurrentCalendarTime：沒有這個功能", 1, true), "calendar missing: " .. text)
        ok(text:find("GetGameTime：沒有這個功能", 1, true), "game time missing")
        ok(text:find("Q2 行事曆時間比 UTC：算不出來", 1, true), "Q2 cannot be worked out")
        eq(#L.registeredEvents(), 0, "no listener")
        eq(#(wow.state.sent or {}), sentBefore, "nothing sent")
        -- A call that errors.
        GetGameTime = function() error("boom") end
        wow.click(blk.buttons[1]); L.ui.refresh()
        ok(blk.body:GetText():find("GetGameTime：有，但呼叫出錯", 1, true), "an error is said, not raised")
        -- Both present: 21:05 server wall clock vs the UTC of GetServerTime.
        local srv = GetServerTime()
        local u = date("!*t", srv)
        local h, m = (u.hour + 8) % 24, u.min
        C_DateAndTime = { GetCurrentCalendarTime = function()
            return { year = 2026, month = 12, monthDay = 27, weekday = 1, hour = h, minute = m } end }
        GetGameTime = function() return h, m end
        wow.click(blk.buttons[1]); L.ui.refresh()
        text = blk.body:GetText()
        ok(text:find("Q1 C_DateAndTime.GetCurrentCalendarTime：有，回傳 2026-12-27 星期日", 1, true), "Q1 calendar: " .. text)
        ok(text:find("Q2 行事曆時間比 UTC：+8:00", 1, true), "Q2 calendar +8:00")
        ok(text:find("Q2 遊戲時間比 UTC：+8:00", 1, true), "Q2 game +8:00")
        ok(text:find("Q2 行事曆與遊戲時間：分鐘一樣", 1, true), "they agree")
        -- Half past: rounded to 15 minutes is said.
        eq(L.gapText(L.minuteGap(1, 7, 0, 0)), "+1:07（四捨五入到 15 分鐘 +1:00）", "rounded")
        eq(L.gapText(L.minuteGap(0, 0, 23, 0)), "+1:00", "across midnight")
        eq(L.gapText(L.minuteGap(23, 0, 0, 0)), "-1:00", "the other way")
        -- 複製 and 全部複製 have it; 清除紀錄 takes it away.
        ok(L.text():find("Q2 行事曆時間比 UTC", 1, true), "in 全部複製")
        ok(GreenFangToolkitDB.probe.live.time ~= nil, "saved on this computer only")
        L.clear()
        eq((GreenFangToolkitDB.probe.live or {}).time, nil, "清除紀錄 removes it")
        eq(#L.registeredEvents(), 0, "still no listener")
    end)
end
