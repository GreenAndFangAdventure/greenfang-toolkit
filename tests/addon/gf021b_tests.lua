-- GF-021-B (D-023; research GF-021-A §5): 冒險單主動邀請. The leader invites
-- from the guild roster or by a typed name (最近冒險夥伴 is an empty place
-- until GF-021-C), takes an unanswered invitation back (撤回: dc / iv lose the
-- "i", no kick), at most 剩餘座位 + 5 unanswered, a second invitation after a
-- 婉拒 asks first, and three levels of "has the toolkit" (yes: only the
-- invitation; maybe: the invitation and a ready whisper; not in the guild:
-- only the ready whisper). The wire format is the one since 0.12. Offline
-- only; made-up names only. I am A (測試甲).

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local H = 3600

    -- opened = "/w <name> <text>" of the last whisper box (SendTellWithMessage, the
    -- game's own; never sent); told = its name and text; sent = chat lines really sent (0).
    local opened, told, sent
    local function stubChat()
        opened, told, sent = nil, nil, 0
        _G.ChatFrame_SendTellWithMessage = function(name, text) told = { name = name, text = text }; opened = "/w " .. name .. " " .. text end
        _G.ChatFrame_OpenChat = function(line) opened = line end
        _G.SendChatMessage = function() sent = sent + 1 end
    end
    local function login(opts)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR)
        ns.Adventure.resetSession(); ns.Notify.resetSession()
        stubChat()
        return ns
    end
    -- Forever names: 「名字 姓氏-伺服器」 in the roster (GF-021-B review).
    local function spacedRoster()
        local r = wow.defaultRoster()
        r[2].name = "阿綠 牙山-測試伺服器"
        r[3].name = "小牙 石拳-測試伺服器"
        r[4].name = "小牙 鐵顎-測試伺服器"
        return r
    end
    local function settle() wow.advance(3) end
    local function offer(ns, a, g, list, t)
        local Adv = ns.Adventure
        local v = Adv.encodeList(list)
        local r = Adv.ledger:offer(a, g, t or ns.Share.serverNow(), ns.Share.hash(v), v)
        Adv.refresh()
        return r
    end
    local function myTicket(ns, roles)
        local Adv = ns.Adventure
        local id = Adv.open({ dungeon = "smg", roles = roles or { t = 1, h = 1, d = 3 }, leaderRole = "d",
            slots = { { s = ns.Share.serverNow() + 2 * H, d = 2 * H } } })
        return id, Adv.get(id)
    end
    local function myT(ns, id)
        for _, e in ipairs(ns.Adventure.listOf(A, "T")) do if e.id == id then return e end end
    end
    local function has(list, a) for _, x in ipairs(list or {}) do if x.a == a then return true end end return false end
    local function of(ns, module)
        local out = {}
        for _, e in ipairs(ns.Notify.list()) do if e.module == module then out[#out + 1] = e end end
        return out
    end

    ---------------------------------------------------------------------------
    -- 邀請
    ---------------------------------------------------------------------------

    test("GF-021-B 1 invite by a typed name: the leader's dc / iv, the invitee sees it, a ready whisper (not sent)", function()
        local ns = login()
        local Adv = ns.Adventure
        local id, v = myTicket(ns)
        ok(Adv.canInviteTo(v), "招募中: can invite")
        local c = Adv.inviteCheck(v, "測試丙")
        eq(c.a, C, "found by the name without the server")
        eq(c.reach, "maybe", "a member, nothing heard: 不確定")
        ok(c.can and c.whisper, "invitation and whisper")
        local r = Adv.invitePerson(v, c)
        ok(r.invited, "invited")
        ok(r.whisper, "whisper opened")
        local e = myT(ns, id)
        ok(e.dc:find(C .. ":i:", 1, true), "dc has C:i: " .. tostring(e.dc))
        local decoded = Adv.decodeDecisions(e.dc)
        eq(#decoded, 1, "one decision"); eq(decoded[1].k, "i", "the same letter as since 0.12")
        v = Adv.get(id)
        ok(has(v.invited, C), "in the invited list")
        ok(opened and opened:find("^/w 測試丙[^ ]* 嗨！我開了「"), "the whisper box got the name and the line: " .. tostring(opened))
        ok(opened:find("要一起嗎？", 1, true), "ends with the question")
        ok(not opened:find("|", 1, true), "no colour codes or links")
        eq(sent, 0, "nothing sent by itself")
    end)

    test("GF-021-B 2 the ready whisper: destination, time, the open seats; capped", function()
        local ns = login()
        local Adv = ns.Adventure
        local _, v = myTicket(ns, { t = 1, h = 1, d = 3 })
        local s = Adv.inviteWhisperText(v)
        ok(s:find("缺坦克、補師、輸出 2 位，要一起嗎？", 1, true), "open seats: " .. s)
        ok(#s <= Adv.WHISPER_MAX, "short enough")
        local long = { id = "x", dungeon = string.rep("很長的地城名字", 30), slots = {}, seats = { t = 1 } }
        local s2 = Adv.inviteWhisperText(long)
        ok(#s2 <= Adv.WHISPER_MAX, "a very long destination is cut: " .. #s2)
        ok(s2:find("要一起嗎？", 1, true), "the question stays")
        local q = Adv.inviteWhisperText({ id = "q", zone = "荒蕪之地", slots = {}, seats = { any = 3 } })
        ok(q:find("還缺 3 人", 1, true), "a quest ticket: 還缺 N 人: " .. q)
    end)

    test("GF-021-B 3 three levels: has the toolkit / not sure / not in the guild (§5.2)", function()
        local ns = login()
        local Adv = ns.Adventure
        local id, v = myTicket(ns)
        -- B's toolkit was heard just now (an adventure record).
        offer(ns, B, "A", { { id = "zzzz.1", ac = "ap", at = ns.Share.serverNow(), ro = "d", rb = "" } })
        eq(Adv.reach(B), "yes", "heard: 有裝")
        eq(Adv.reach(B, ns.Share.serverNow() + 15 * 86400), "maybe", "15 days later: 不確定")
        eq(Adv.reach(D), "maybe", "never heard")
        eq(Adv.reach(nil), "no", "no author: not in the guild")
        -- Yes: only the invitation.
        v = Adv.get(id)
        local c = Adv.inviteCheck(v, "測試乙")
        ok(c.can and not c.whisper, "有裝: no whisper")
        local r = Adv.invitePerson(v, c)
        ok(r.invited and not r.whisper and opened == nil, "only the invitation")
        -- Not in the guild: only the whisper; the invitation cannot go.
        v = Adv.get(id)
        local n = Adv.inviteCheck(v, "路人-別的伺服器")
        eq(n.reach, "no", "not in the guild"); eq(n.why, "not-member", "why")
        ok(not n.can and n.whisper, "only a whisper")
        eq(Adv.INVITE_WHY[n.why], "冒險單只限公會成員", "the reason the owner reads")
        local before = myT(ns, id).dc
        r = Adv.invitePerson(v, n)
        ok(not r.invited and r.whisper, "whisper only")
        eq(myT(ns, id).dc, before, "the ticket did not change")
        ok(opened:find("^/w 路人%-別的伺服器 "), "whisper to the typed name")
        ok(Adv.invitePerson(v, n).whisperHow == "text", "with its sentence")
    end)

    test("GF-021-B 4 the window: three ways in, 邀請 grey for a non-member, roster rows invite and take back", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        local id, v = myTicket(ns)
        local items = U.leaderMenu(v)
        local inv
        for _, it in ipairs(items) do if it.text:find(" 邀請", 1, true) then inv = it end end
        ok(inv, "邀請 in my ticket's menu")
        inv.fn()
        local f = U.inviteFrame()
        ok(f and f:IsShown(), "the window opened")
        eq(f.recent:GetText(), U.INVITE_RECENT_EMPTY, "最近冒險夥伴: the place for GF-021-C")
        -- The roster: B, C, D (not me).
        local names = {}
        for _, r in ipairs(f.rows) do if r:IsShown() then names[#names + 1] = r.name:GetText() end end
        eq(#names, 3, "three others: " .. table.concat(names, ","))
        -- A typed non-member: 邀請 grey with its reason, 密語 open.
        f.name:SetText("路人")
        f.drawName()
        ok(f.nameGo.disabled, "邀請 grey")
        eq(f.nameWhy:GetText(), "冒險單只限公會成員", "the reason")
        ok(not f.nameTell.disabled, "密語 stays")
        wow.click(f.nameTell)
        ok(opened and opened:find("^/w 路人 "), "the whisper is ready: " .. tostring(opened))
        -- A roster row: 邀請, then 撤回 on the same row.
        local rowC
        for _, r in ipairs(f.rows) do if r.x and r.x.a == C then rowC = r end end
        ok(rowC and not rowC.go.disabled, "C's 邀請")
        wow.click(rowC.go)
        ok(has(Adv.get(id).invited, C), "invited from the roster")
        ok(f.say:GetText():find("已邀請", 1, true), "said: " .. f.say:GetText())
        rowC = nil
        for _, r in ipairs(f.rows) do if r.x and r.x.a == C then rowC = r end end
        eq(f.rows[1].x.a, C, "invited people first")
        eq(rowC.go.mode, "uninvite", "the row now takes it back")
        wow.click(rowC.go)
        ok(not has(Adv.get(id).invited, C), "taken back")
        -- Search.
        f.search:SetText("測試丁")
        f.drawRoster()
        eq(#f.list, 1, "search: one")
        -- The menu has 撤回邀請 for each unanswered one.
        Adv.leader(id, "invite", D)
        local back
        for _, it in ipairs(U.leaderMenu(Adv.get(id))) do if it.text:find("撤回邀請 測試丁", 1, true) then back = it end end
        ok(back, "撤回邀請 in the menu")
        back.fn()
        ok(not has(Adv.get(id).invited, D), "taken back from the menu")
    end)

    ---------------------------------------------------------------------------
    -- 撤回
    ---------------------------------------------------------------------------

    test("GF-021-B 5 撤回: the 'i' leaves dc and iv; not a kick; only before an answer", function()
        local ns = login()
        local Adv = ns.Adventure
        local id = myTicket(ns)
        local base = myT(ns, id)
        local dc0, iv0 = base.dc, base.iv
        ok(Adv.leader(id, "invite", C, { 1 }), "invite C for slot 1")
        ok(myT(ns, id).iv:find(C, 1, true), "iv has C")
        ok(Adv.leader(id, "uninvite", C), "撤回")
        local e = myT(ns, id)
        eq(e.dc or "", dc0 or "", "dc as if never invited")
        eq(e.iv or "", iv0 or "", "iv as if never invited")
        local v = Adv.get(id)
        ok(not has(v.invited, C), "not invited")
        eq(v.kicked[C], nil, "not kicked (no 被移出)")
        local okN, why = Adv.leader(id, "uninvite", C)
        ok(not okN, "nothing to take back"); eq(why, "not-invited", "why")
        -- Someone else's decision stays.
        Adv.leader(id, "invite", B); Adv.leader(id, "invite", C)
        Adv.leader(id, "uninvite", C)
        ok(has(Adv.get(id).invited, B), "B still invited")
        -- After an answer: no 撤回 (移除 as before).
        local t = ns.Share.serverNow() + 1
        offer(ns, B, "A", { { id = id, ac = "ia", at = t, ro = "h", rb = "" } }, t)
        v = Adv.get(id)
        ok(has(v.members, B), "B accepted: a member")
        okN, why = Adv.leader(id, "uninvite", B)
        ok(not okN and why == "not-invited", "accepted: cannot be taken back")
        ok(has(Adv.get(id).members, B), "still a member")
    end)

    ---------------------------------------------------------------------------
    -- 上限, 再邀確認
    ---------------------------------------------------------------------------

    test("GF-021-B 6 at most 剩餘座位 + 5 unanswered invitations", function()
        local ns = login()
        local Adv = ns.Adventure
        local id, v = myTicket(ns, { t = 0, h = 1, d = 1 }) -- the leader is dps: 1 seat left
        eq(v.left, 1, "one seat left")
        eq(Adv.inviteLimit(v), 6, "1 + 5")
        for i = 1, 6 do ok(Adv.leader(id, "invite", string.format("0000-000000F%d", i)), "invite " .. i) end
        local okL, why = Adv.leader(id, "invite", "0000-000000F7")
        ok(not okL, "the 7th waits"); eq(why, "limit", "why")
        ok(Adv.leader(id, "invite", "0000-000000F1"), "inviting one already invited again: fine")
        v = Adv.get(id)
        eq(Adv.inviteRoom(v), 0, "no room")
        local c = Adv.inviteCheck(v, "測試丙")
        eq(c.why, "limit", "the check says so"); ok(c.whisper, "a not-sure member can still get a whisper")
        ok(Adv.leader(id, "uninvite", "0000-000000F2"), "take one back")
        ok(Adv.leader(id, "invite", "0000-000000F7"), "room again")
    end)

    test("GF-021-B 7 after a 婉拒, inviting again asks first", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        local id = myTicket(ns)
        ok(Adv.leader(id, "invite", C), "invite")
        local t = ns.Share.serverNow() + 1
        offer(ns, C, "A", { { id = id, ac = "ir", at = t, ro = "d", rb = "" } }, t)
        local v = Adv.get(id)
        ok(not has(v.invited, C), "refused: not invited")
        eq(v.refused[C], t, "remembered when")
        local c = Adv.inviteCheck(v, { a = C })
        ok(c.can and c.refused, "can, but asks")
        wow.advance(5) -- a while after the 婉拒
        eq(U.invitePerson(v, { a = C }), "confirm", "asks first")
        ok(not has(Adv.get(id).invited, C), "not yet")
        local f = ns.Widgets.confirmFrame()
        ok(f:IsShown() and f.text:GetText():find("婉拒過", 1, true), "the question: " .. f.text:GetText())
        wow.click(f.yes)
        v = Adv.get(id)
        ok(has(v.invited, C), "invited again after 確定")
        eq(v.refused[C], nil, "the new invitation clears the 婉拒")
        -- Without a 婉拒: no question.
        eq(U.invitePerson(v, { a = D }), "invited+whisper", "D: straight away")
    end)

    ---------------------------------------------------------------------------
    -- Replay: older versions, arrival order, 撤回 and 接受 at once
    ---------------------------------------------------------------------------

    test("GF-021-B 8 an 0.12-style replay agrees: the same letters, any arrival order", function()
        local ns = login()
        local Adv = ns.Adventure
        local t = ns.Share.serverNow()
        -- B's ticket with an invitation to C and to D, then C's 接受 and D's 婉拒.
        local tk = { id = "abbb.9", src = "g", ver = 1, cr = t, ds = "smg", qs = "", tm = "n", rt = 1, rh = 1, rd = 3,
            lr = "d", tg = 0, md = "a", st = "o", sa = t, dc = C .. ":i:" .. ns.Share.b36(t) .. ";" .. D .. ":i:" .. ns.Share.b36(t) }
        local recs = {
            { B, "T", { tk }, t },
            { C, "A", { { id = tk.id, ac = "ia", at = t + 5, ro = "h", rb = "" } }, t + 5 },
            { D, "A", { { id = tk.id, ac = "ir", at = t + 6, ro = "d", rb = "" } }, t + 6 },
        }
        local results = {}
        for k, order in ipairs({ { 1, 2, 3 }, { 3, 2, 1 }, { 2, 1, 3 } }) do
            ns = login()
            for _, i in ipairs(order) do offer(ns, recs[i][1], recs[i][2], recs[i][3], recs[i][4]) end
            local v = ns.Adventure.get(tk.id)
            local m = {}
            for _, x in ipairs(v.members) do m[#m + 1] = x.a end
            results[k] = table.concat(m, ",") .. "|" .. #v.invited .. "|" .. tostring(v.refused[D] ~= nil)
        end
        eq(results[1], C .. "|0|true", "C in, nobody waiting, D said no")
        eq(results[2], results[1], "order 2"); eq(results[3], results[1], "order 3")
        -- Only k / p / i on the wire: an older decoder (the same pattern since 0.12) reads all of it.
        for part in tk.dc:gmatch("[^;]+") do ok(part:match("^[^:]+:[kpi]:[0-9a-z]+$"), "0.12 reads " .. part) end
        -- 撤回 writes no new letter: the ticket is what an 0.12 client would write without the invitation.
        ns = login()
        local id = myTicket(ns)
        local before = myT(ns, id)
        Adv = ns.Adventure
        Adv.leader(id, "invite", C, { 1 })
        Adv.leader(id, "uninvite", C)
        local after = myT(ns, id)
        eq(Adv.encodeEntry(after):gsub("rv=%w+;?", ""), Adv.encodeEntry(before):gsub("rv=%w+;?", ""), "byte for byte (but the revision)")
    end)

    test("GF-021-B 9 撤回 and 接受 at once: the leader wins, either order; the invitee is told", function()
        local ns = login()
        local Adv = ns.Adventure
        local t = ns.Share.serverNow()
        local function bT(dc, bump)
            return { id = "abbb.7", src = "g", ver = 1, cr = t, ds = "smg", qs = "", tm = "n",
                ts = Adv.encodeTimes({ { id = 1, s = t + 2 * H, d = 2 * H } }), rt = 1, rh = 1, rd = 3,
                lr = "d", tg = 0, md = "a", st = "o", sa = t, dc = dc, rv = bump }
        end
        local invited = A .. ":i:" .. ns.Share.b36(t)
        -- Leader's view, both orders: C accepted at t + 5, the leader took it back at t + 3.
        local res = {}
        for k, order in ipairs({ { "T", "A" }, { "A", "T" } }) do
            ns = login(); Adv = ns.Adventure
            for _, g in ipairs(order) do
                if g == "T" then offer(ns, B, "T", { bT("", 2) }, t + 3)
                else offer(ns, C, "A", { { id = "abbb.7", ac = "ia", at = t + 5, ro = "h", rb = "" } }, t + 5) end
            end
            local v = Adv.get("abbb.7")
            res[k] = #v.members .. "|" .. #v.invited .. "|" .. tostring(v.lostAccept[C])
        end
        eq(res[1], "0|0|" .. tostring(t + 5), "not a member, not invited, the late 接受 noticed")
        eq(res[2], res[1], "the same in the other order")
        -- The invitee (me): invited, I press 接受, then the leader's 撤回 arrives.
        ns = login(); Adv = ns.Adventure
        offer(ns, B, "T", { bT(invited, 1) }, t)
        settle()
        ok(has(Adv.get("abbb.7").invited, A), "I am invited")
        ok(Adv.worker("abbb.7", "accept"), "I accept")
        settle()
        ok(has(Adv.get("abbb.7").members, A), "a member on my screen")
        wow.advance(5)
        offer(ns, B, "T", { bT("", 2) }, ns.Share.serverNow())
        settle()
        local v = Adv.get("abbb.7")
        ok(not has(v.members, A) and not has(v.invited, A), "the leader won")
        local told
        for _, e in ipairs(of(ns, "adv_result")) do if e.text:find("撤回了邀請", 1, true) then told = e end end
        ok(told, "told 團長撤回了邀請")
        -- Before my answer: also told, once.
        ns = login(); Adv = ns.Adventure
        offer(ns, B, "T", { bT(invited, 1) }, t)
        settle()
        wow.advance(5)
        offer(ns, B, "T", { bT("", 2) }, ns.Share.serverNow())
        settle()
        local n = 0
        for _, e in ipairs(of(ns, "adv_result")) do if e.text:find("撤回了邀請", 1, true) then n = n + 1 end end
        eq(n, 1, "told once")
        local events = Adv.notifyStats.events
        Adv.refresh(); Adv.notifyScan(); settle()
        eq(Adv.notifyStats.events, events, "not again on the next scan")
        -- My own 婉拒: nothing.
        ns = login(); Adv = ns.Adventure
        offer(ns, B, "T", { bT(invited, 1) }, t)
        settle()
        ok(Adv.worker("abbb.7", "refuse"), "I refuse")
        settle()
        for _, e in ipairs(of(ns, "adv_result")) do ok(not e.text:find("撤回了邀請", 1, true), "my own 婉拒 is not 撤回") end
    end)

    test("GF-021-B 11 說明 on the 邀請 window: the four parts have their words", function()
        local ns = login()
        local Adv, U, H = ns.Adventure, ns.AdventureUI, ns.Help
        local _, v = myTicket(ns)
        local f = U.openInvite(v)
        ok(f.gfHelpButton, "a 「說明」 button")
        eq(f.gfHelpKey, "advinvite", "its key")
        local keys = {}
        for _, e in ipairs(H.entriesFor(f)) do keys[e.key] = true end
        for _, k in ipairs({ "inv_count", "inv_recent", "inv_name", "inv_roster" }) do
            ok(keys[k], k .. " registered"); ok(H.TEXT[k] and H.TEXT[k][2] ~= "", k .. " has words")
        end
        ok(H.TEXT.inv_name[2]:find("Enter", 1, true), "says the player presses Enter")
        ok(H.TEXT.adv_list[2]:find("右鍵", 1, true), "the list says where 邀請 is")
    end)

    test("GF-021-B 12 review: names with a space (名字 姓氏) get the ready whisper; only the 名字 finds them; two alike: asks for the whole name", function()
        local ns = login({ roster = spacedRoster() })
        local Adv, U = ns.Adventure, ns.AdventureUI
        local id, v = myTicket(ns)
        -- The whole name, with and without the server.
        local m, a = Adv.findMember("阿綠 牙山-測試伺服器")
        eq(a, B, "full name")
        m, a = Adv.findMember("阿綠 牙山")
        eq(a, B, "without the server")
        -- Only the 名字.
        m, a = Adv.findMember("阿綠")
        eq(a, B, "only the 名字: the one 阿綠")
        local none, _, same = Adv.findMember("小牙")
        eq(none, nil, "two 小牙: nobody picked")
        eq(table.concat(same, ","), "小牙 石拳,小牙 鐵顎", "both named")
        local c = Adv.inviteCheck(v, "小牙")
        eq(c.why, "ambiguous", "asks for the whole name")
        ok(U.whyText(c):find("請打完整名字", 1, true) and U.whyText(c):find("小牙 鐵顎", 1, true), "says who: " .. U.whyText(c))
        -- Not sure (no toolkit heard): invitation and the whisper box, the spaced name kept.
        c = Adv.inviteCheck(v, "小牙 石拳")
        eq(c.a, C, "found"); eq(c.reach, "maybe", "not sure")
        local r = Adv.invitePerson(v, c)
        ok(r.invited, "invited")
        ok(r.whisper and r.whisperHow == "text", "the whisper box opened with its sentence")
        ok(told and told.name:find("^小牙 石拳"), "the name with its space: " .. tostring(told and told.name))
        ok(told.text:find("^嗨！我開了「"), "the sentence")
        eq(sent, 0, "nothing sent")
        -- Not in the guild, with a space: the whisper box too.
        stubChat()
        v = Adv.get(id)
        local n = Adv.inviteCheck(v, "路人 甲")
        eq(n.why, "not-member", "not in the guild")
        r = Adv.invitePerson(v, n)
        ok(r.whisper and told and told.name == "路人 甲", "whisper box for 「路人 甲」")
        -- The window: the 打名字 box with only a 名字 that two share.
        local f = U.openInvite(Adv.get(id))
        f.name:SetText("小牙")
        f.drawName()
        ok(f.nameGo.disabled and f.nameTell.disabled, "邀請 and 密語 grey")
        eq(f.nameWhy:GetText(), "請打完整名字", "short hint")
        ok(f.say:GetText():find("小牙 石拳", 1, true), "the names below: " .. f.say:GetText())
    end)

    test("GF-021-B 13 review: when the whisper box cannot open, plain words, never 「打好了」", function()
        local ns = login({ roster = spacedRoster() })
        local Adv, U = ns.Adventure, ns.AdventureUI
        local id, v = myTicket(ns)
        -- No SendTellWithMessage: a spaced name is never put after /w (the game cuts at the space).
        _G.ChatFrame_SendTellWithMessage = nil
        local tellName
        _G.ChatFrame_SendTell = function(name) tellName = name end
        local okW, how = Adv.openWhisper("路人 甲", "嗨")
        ok(okW and how == "name", "only the whisper box")
        eq(opened, nil, "no 「/w 路人 甲 …」 line")
        eq(tellName, "路人 甲", "the whole name")
        -- Nothing at all: false, and the window says so.
        _G.ChatFrame_SendTell, _G.ChatFrame_OpenChat = nil, nil
        ok(not Adv.openWhisper("路人 甲", "嗨"), "cannot open")
        U.openInvite(v)
        local res = U.invitePerson(Adv.get(id), "路人 甲")
        local f = U.inviteFrame()
        eq(res, "not-member", "nothing done")
        ok(f.say:GetText():find("冒險單只限公會成員", 1, true) and f.say:GetText():find("打不開密語框", 1, true), "plain reason: " .. f.say:GetText())
        f.name:SetText("路人 甲")
        wow.click(f.nameTell)
        eq(f.say:GetText(), Adv.WHISPER_SAY.fail, "the 密語 button says it too")
        -- Not sure + failed whisper: invited, and the words say the whisper did not open.
        local r2 = U.invitePerson(Adv.get(id), "小牙 鐵顎")
        eq(r2, "invited", "invited, no whisper")
        ok(f.say:GetText():find("已邀請", 1, true) and f.say:GetText():find("打不開密語框", 1, true), "both said: " .. f.say:GetText())
    end)

    test("GF-021-B 10 a closed or someone else's ticket: no 邀請", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        local id = myTicket(ns)
        ok(Adv.leader(id, "cancel", "manual"), "cancelled")
        local v = Adv.get(id)
        ok(not Adv.canInviteTo(v), "closed")
        eq(Adv.inviteCheck(v, "測試丙").why, "closed", "why")
        eq(U.openInvite(v), nil, "no window")
        local t = ns.Share.serverNow()
        offer(ns, B, "T", { { id = "abbb.5", src = "g", ver = 1, cr = t, ds = "smg", qs = "", tm = "n", rt = 1, rh = 1, rd = 3,
            lr = "d", tg = 0, md = "a", st = "o", sa = t } }, t)
        ok(not Adv.canInviteTo(Adv.get("abbb.5")), "B's ticket: not mine")
        eq(Adv.inviteCheck(Adv.get(id), "測試甲").why, "self", "myself")
    end)
    ---------------------------------------------------------------------------
    -- GF-021-B2 (owner 2026-12-04): a 邀請 button on the row (line 1, left of 刪除)
    ---------------------------------------------------------------------------

    local function rowOf(U, id)
        for _, r in ipairs(U.rowFrames()) do if r:IsShown() and r.view and r.view.id == id then return r end end
    end
    local function showList(ns)
        ns.Framework.open("adventure")
        ns.AdventureUI.refresh()
    end

    test("GF-021-B2 1 my own 招募中 ticket: 邀請 on line 1 left of 刪除, a plain tooltip; it opens the 邀請 window", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        local id = myTicket(ns)
        showList(ns)
        local row = rowOf(U, id)
        ok(row, "my row shown")
        ok(row.invite:IsShown(), "邀請 shown")
        ok(row.invite.textStyle, "a text button like the others")
        eq(row.invite.gfTextText:GetText(), "邀請", "its word")
        eq(row.invite._points[1][4], U.COL.invite, "x: left of 刪除")
        eq(row.invite._points[1][5], U.ACTION_Y1, "line 1, like 刪除")
        eq(U.COL.invite + U.ACTION_W + U.BUTTON_GAP, U.COL.delete, "a gap before 刪除")
        ok(row.delete:IsShown(), "刪除 still there")
        eq(row.who._fixedWidth, U.COL.whoInviteW, "my name ends before 邀請")
        ok(U.COL.who + U.COL.whoInviteW + U.BUTTON_GAP <= U.COL.invite, "no overlap with the name")
        row.invite:GetScript("OnEnter")(row.invite)
        local t = {}
        for _, l in ipairs(GameTooltip._lines or {}) do t[#t + 1] = tostring(l.text) end
        local text = table.concat(t, " ")
        ok(text:find(U.INVITE_TIP, 1, true), "tooltip says what it does: " .. text)
        wow.click(row.invite)
        local f = U.inviteFrame()
        ok(f and f:IsShown(), "the 邀請 window opened")
        eq(f.v and f.v.id, id, "for this ticket")
        -- The right-click menu keeps its 邀請.
        local found = false
        for _, it in ipairs(U.leaderMenu(Adv.get(id))) do if it.text:find("邀請", 1, true) and not it.text:find("撤回", 1, true) then found = true end end
        ok(found, "right-click 邀請 kept")
    end)

    test("GF-021-B2 2 no 邀請 on someone else's ticket or an ended one; a reused row gives the name its width back", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        local id = myTicket(ns)
        local t = ns.Share.serverNow()
        offer(ns, B, "T", { { id = "abbb.5", src = "g", ver = 1, cr = t, ds = "smg", qs = "", tm = "n", rt = 1, rh = 1, rd = 3,
            lr = "d", tg = 0, md = "a", st = "o", sa = t } }, t)
        showList(ns)
        local other = rowOf(U, "abbb.5")
        ok(other, "B's row shown")
        ok(not other.invite:IsShown(), "B's ticket: no 邀請")
        eq(other.who._fixedWidth, U.COL.whoW, "B's name: its whole width")
        ok(rowOf(U, id).invite:IsShown(), "mine: 邀請")
        ok(Adv.leader(id, "cancel", "manual"), "cancelled")
        ns.AdventureUI.refresh()
        for _, r in ipairs(U.rowFrames()) do
            if r:IsShown() and r.view and r.view.id == id then ok(not r.invite:IsShown(), "ended: no 邀請") end
            if r:IsShown() and not (r.view and Adv.canInviteTo(r.view)) then
                ok(not r.invite:IsShown(), "no 邀請 on a row that cannot invite")
                eq(r.who._fixedWidth, U.COL.whoW, "its name keeps the whole width")
            end
        end
    end)

    test("GF-021-B2 3 a pending applicant: 編輯 / 同意 / 組隊 on line 2, 邀請 / 刪除 on line 1; nothing overlaps, all inside the row", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        local id = myTicket(ns)
        ok(Adv.leader(id, "mode", "c"), "團長同意 mode")
        offer(ns, B, "A", { { id = id, ac = "ap", at = ns.Share.serverNow(), ro = "d", rb = "" } })
        settle()
        eq(#Adv.get(id).pending, 1, "one waiting for 同意")
        showList(ns)
        local row = rowOf(U, id)
        local boxes, names = {}, {}
        for _, b in ipairs(row.buttons) do
            if b:IsShown() then
                names[#names + 1] = b.action
                boxes[#boxes + 1] = { l = b.flowX, r = b.flowX + ns.OrdersUI.buttonSpan(b), line = 2, name = b.action }
            end
        end
        eq(table.concat(names, ","), "edit,approve,form", "line 2 unchanged")
        ok(row.invite:IsShown(), "邀請 shown too")
        boxes[#boxes + 1] = { l = U.COL.invite, r = U.COL.invite + U.ACTION_W, line = 1, name = "invite" }
        boxes[#boxes + 1] = { l = U.COL.delete, r = U.COL.delete + U.ACTION_W, line = 1, name = "delete" }
        boxes[#boxes + 1] = { l = U.COL.who, r = U.COL.who + row.who._fixedWidth, line = 1, name = "who" }
        for _, x in ipairs(boxes) do ok(x.l >= 0 and x.r <= U.ROW_WIDTH, x.name .. " inside the row") end
        for i = 1, #boxes do
            for j = i + 1, #boxes do
                local a, b = boxes[i], boxes[j]
                ok(a.line ~= b.line or a.r + U.BUTTON_GAP <= b.l or b.r + U.BUTTON_GAP <= a.l, a.name .. " × " .. b.name)
            end
        end
    end)

    test("GF-021-B2 4 說明: the 邀請 button has its box and words; 單子清單 says 按「邀請」", function()
        local ns = login()
        local H, U = ns.Help, ns.AdventureUI
        local id = myTicket(ns)
        showList(ns)
        local entry
        for _, e in ipairs(H.entriesFor(nil)) do if e.key == "adv_invite" then entry = e end end
        ok(entry, "adv_invite registered on the adventure page")
        eq(entry and entry.get(), rowOf(U, id).invite, "its box is the shown 邀請")
        ok(H.TEXT.adv_invite and H.TEXT.adv_invite[2] ~= "", "it has words")
        ok(H.TEXT.adv_list[2]:find("按「邀請」", 1, true), "the list's words say 按「邀請」")
    end)

    -- Leave the game's chat functions as other test files expect them.
    test("GF-021-B zz clean up the chat stubs", function()
        _G.ChatFrame_SendTellWithMessage, _G.ChatFrame_OpenChat, _G.ChatFrame_SendTell = nil, nil, nil
        _G.SendChatMessage = nil
    end)
end
