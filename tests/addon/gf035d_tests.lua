-- GF-035-D: cross-guild adventure tickets X2 (docs/contracts/cross-guild.md
-- v0.2 §6.2, §3 xg / xn, §4 T / S / D, §14). Offline only: the channel API
-- is mocked here (made-up names, guilds and tickets); nothing was checked in
-- game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local ME = "測試甲-測試伺服器"
    local MATE = "測試乙-測試伺服器"         -- in my guild's roster
    local OUT = "外人-別的伺服器"             -- another guild
    local LONE = "獨行俠-別的伺服器"          -- no guild
    local THIRD = "路人-別的伺服器"

    ---------------------------------------------------------------------------
    -- The channel API (as gf035a_tests.lua)
    ---------------------------------------------------------------------------

    local function chanAPI()
        local c = { joins = {}, ids = {}, nextId = 5 }
        JoinTemporaryChannel = function(name)
            c.joins[#c.joins + 1] = name
            c.ids[name:lower()] = c.nextId
            c.nextId = c.nextId + 1
        end
        LeaveChannelByName = function(name) c.ids[tostring(name):lower()] = nil end
        GetChannelName = function(name)
            local id = c.ids[tostring(name):lower()]
            if id then return id, name end
            return 0, nil
        end
        GetChannelList = function()
            local r = {}
            for n, id in pairs(c.ids) do r[#r + 1] = id; r[#r + 1] = n; r[#r + 1] = false end
            return unpack(r)
        end
        return c
    end
    local function clearAPI()
        JoinTemporaryChannel, LeaveChannelByName, GetChannelName, GetChannelList = nil, nil, nil, nil
    end
    local function done(fn) return function() local okRun, err = pcall(fn); clearAPI(); if not okRun then error(err, 0) end end end

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.Adventure.resetSession()
        ns.CrossGuild.random = function(a) return a end
        ns.Adventure.xgSetup()
        return ns
    end
    local function xsent()
        local out = {}
        for _, m in ipairs(wow.state.sent) do if m.prefix == "GFTKX" then out[#out + 1] = m end end
        return out
    end
    local function lastSent(kind)
        local list = xsent()
        for i = #list, 1, -1 do
            if list[i].msg:find("^X1~" .. kind .. "~") then return list[i] end
        end
    end
    local function countSent(kind)
        local n = 0
        for _, m in ipairs(xsent()) do if m.msg:find("^X1~" .. kind .. "~") then n = n + 1 end end
        return n
    end
    local function from(sender, text, chatType)
        wow.fire("CHAT_MSG_ADDON", "GFTKX", text, chatType or "CHANNEL", sender)
    end
    local function connect(ns)
        chanAPI()
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        local h = lastSent("H")
        ok(h, "the self check's H went out")
        from(ME, h.msg)
        wow.advance(3)
        eq(ns.CrossGuild.status().state, "ok", "connected")
    end
    local function key(ns, sender) return ns.CrossGuild.keyOf(wow.serverName(sender)) end
    local function hello(ns, sender, guild)
        from(sender, ns.CrossGuild.encode("H", { "1", "0.16.53", ns.CrossGuild.esc(guild or ""), "", "" }))
    end
    local function b36(ns, n) return ns.Share.b36(n) end
    local function ser(ns, v) return wow.serializeSV("x", v) end

    -- A ticket draft as Adventure.open takes it.
    local function draft(extra)
        local o = { dungeon = "smg", slots = { { now = true } }, roles = { t = 1, h = 1, d = 3 }, leaderRole = "d",
            tags = 0, note = "", mode = "a" }
        for k, v in pairs(extra or {}) do o[k] = v end
        return o
    end
    -- One outside snapshot item (contract §6.2 fields), fields overridable.
    local function titem(ns, f)
        local t = ns.Share.serverNow()
        local d = { f.id or "a1abc.x1", b36(ns, f.cr or (t - 60)), f.ds == nil and "smg" or f.ds, f.qs or "", f.zn or "",
            f.ts or ("1n-" .. b36(ns, t - 60) .. "--"), f.need or "t1h0d2", f.lv or "30-30", b36(ns, f.tg or 0),
            f.nt or "", b36(ns, f.ext or 0), f.st or "o", f.md or "a", f.lr or "d" }
        for i, x in ipairs(d) do d[i] = ns.CrossGuild.esc(x) end
        return table.concat(d, ";")
    end
    local snapVer = 0
    local function snap(ns, sender, items)
        snapVer = math.max(snapVer + 1, ns.Share.serverNow())
        from(sender, "X1~T~" .. b36(ns, snapVer) .. "~" .. table.concat(items, "^"))
    end
    local function signup(ns, sender, id, role, st, ver, to)
        from(sender, ns.CrossGuild.encode("S", { "@" .. ns.CrossGuild.esc(to or key(ns, ME)), ns.CrossGuild.esc(id),
            role or "h", "", b36(ns, ver or ns.Share.serverNow()), st or "a" }))
    end
    local function myT(ns)
        local rec = ns.Adventure.ledger:get(ns.Share.selfAuthor(), "T")
        return rec and ns.Adventure.decodeList(rec.v) or {}
    end

    ---------------------------------------------------------------------------
    -- Switch off: as in 0.16.53
    ---------------------------------------------------------------------------

    test("GF-035-D off: tickets, page, form, menu and uploads as in 0.16.53; no db.xg", done(function()
        local ns = login()
        local Adv, UI = ns.Adventure, ns.AdventureUI
        eq(ns.CrossGuild.isOn(), false, "off by default")
        local id = Adv.open(draft({ scope = "x", note = "慢慢打" }))
        ok(id, "opened")
        local e = myT(ns)[1]
        eq(e.xg, nil, "no xg while off, even when asked")
        eq(e.xn, nil, "no xn")
        ok(not Adv.encodeEntry(e):find("xg=", 1, true), "the record as before")
        local v = Adv.get(id)
        eq(v.xg, nil, "view: no xg"); eq(v.external, nil, "view: no external")
        ok(Adv.editTicket(id, draft({ scope = "x", note = "改" })), "edit")
        eq(myT(ns)[1].xg, nil, "edit: still no xg")
        eq(Adv.xgSetScope(id, "x"), false, "the scope cannot change while off")
        -- The page, the menu, the form.
        ns.Framework.open("adventure")
        for _, r in ipairs(UI.shownRows()) do ok(not r.xgHead and not r.xgTicket and not r.xgSignup, "no cross-guild rows") end
        ok(UI.xgBar and not UI.xgBar:IsShown(), "no filter row")
        ok(not UI.xgHint:IsShown(), "no channel hint")
        for _, it in ipairs(UI.leaderMenu(Adv.get(id))) do
            ok(not it.text:find("不限定", 1, true) and not it.text:find("只在公會內", 1, true), "menu as before: " .. it.text)
        end
        ok(not UI.detailText(Adv.get(id)):find("不限定", 1, true), "no 不限定 mark")
        local d = UI.openTicket()
        ok(not d.scope, "the draft has no scope")
        local form = UI.ticketForm()
        ok(form.xgCheck and not form.xgCheck:IsShown(), "no 不限定 check box")
        local okS, why = UI.submitTicket()
        local _ = okS
        ok(why ~= "xg-note", "submit as before")
        -- Upload, ledger snapshot, db.xg.
        local up = Adv.uploadFor(ns.Share.selfAuthor())
        ok(up and up.tickets, "upload as before")
        eq(Adv.xgCheck(), false, "no snapshot while off")
        eq(#xsent(), 0, "nothing on GFTKX")
        eq(ns.db.xg, nil, "no db.xg")
        -- Without a guild the page keeps its one sentence (GF-026-A).
        wow.logout()
        local ns2 = login({ inGuild = false })
        eq(ns2.AdventureUI.noGuildKey(), "adventure", "closed without a guild")
        ns2.Framework.open("adventure")
        local cp = ns2.Framework.closedPanel()
        ok(cp and cp:IsShown(), "the one sentence shows")
        eq(ns2.db.xg, nil, "no db.xg without a guild either")
    end))

    test("GF-035-D xg / xn: kept by an older reader, any order, commas inside xn survive", done(function()
        local ns = login()
        local Adv = ns.Adventure
        local t = ns.Share.serverNow()
        local e = { id = "a1.x1", src = "g", ver = 1, cr = t, ds = "smg", qs = "", tm = "n", rt = 1, rh = 1, rd = 3, lr = "d",
            tg = 0, md = "a", st = "o", sa = t, xg = "1", xn = "外人,獨行俠" }
        local s = Adv.encodeList({ e })
        ok(s:find("xg=1", 1, true), "xg on the wire")
        ok(s:find("xn=外人%2C獨行俠", 1, true), "the comma is escaped: " .. s)
        local back = Adv.decodeList(s)[1]
        eq(back.xg, "1"); eq(back.xn, "外人,獨行俠")
        eq(Adv.encodeList({ back }), s, "re-encoded the same (a reader that does not know them keeps them)")
        -- A guild leader's record with them is taken by the ledger (the older code path).
        local B = "0000-0000000B"
        local r = Adv.ledger:offer(B, "T", t, ns.Share.hash(s), s)
        ok(r == "stored" or r == "same" or r == "new", "stored: " .. tostring(r))
        local v = Adv.get("a1.x1")
        ok(v, "the view still works")
        eq(table.concat(v.external, ","), "外人,獨行俠", "the names")
        eq(v.state, "open", "state as before")
        local lines = table.concat(ns.AdventureUI.peopleLines(v), "\n")
        ok(lines:find("公會外：外人、獨行俠", 1, true), "a member sees the names (D-032 第 4 點)")
        -- The upload never carries xn or xg (contract §3, D-024).
        local up = ser(ns, Adv.uploadFor(B))
        ok(not up:find("外人", 1, true) and not up:find("獨行俠", 1, true), "no outside names in the upload")
        ok(not up:find("xn", 1, true) and not up:find("xg", 1, true), "no xn / xg keys in the upload")
        eq(ns.db.xg, nil, "still no db.xg (switch off)")
        -- At most 10 names; junk dropped.
        local many = {}
        for i = 1, 12 do many[#many + 1] = "人" .. i end
        eq(#Adv.decodeExternal(table.concat(many, ",")), 10, "at most 10")
        eq(Adv.decodeExternal(""), nil); eq(Adv.encodeExternal({}), nil)
        eq(Adv.encodeExternal({ "a,b" }), "ab", "a comma in a name cannot split it")
    end))

    ---------------------------------------------------------------------------
    -- Scope (contract §1, D-030 補充, D-032 第 3 點)
    ---------------------------------------------------------------------------

    test("GF-035-D scope: the setting's default, per ticket, the form, 改成只在公會內 / 不限定", done(function()
        local ns = login()
        local Adv, XG, UI = ns.Adventure, ns.CrossGuild, ns.AdventureUI
        connect(ns)
        local a = Adv.open(draft())
        eq(myT(ns)[1].xg, nil, "default 只在公會內")
        XG.setScope("T", "x")
        local b = Adv.open(draft())
        local c = Adv.open(draft({ scope = "g" }))
        local by = {}
        for _, e in ipairs(myT(ns)) do by[e.id] = e end
        eq(by[b].xg, "1", "the setting 不限定")
        eq(by[c].xg, nil, "the form's choice wins")
        ok(Adv.xgSetScope(a, "x")); ok(Adv.xgSetScope(b, "g"))
        by = {}
        for _, e in ipairs(myT(ns)) do by[e.id] = e end
        eq(by[a].xg, "1", "改成不限定"); eq(by[b].xg, nil, "改成只在公會內 (退回)")
        -- A note that may not go outside: refused for 不限定 only.
        local id, why = Adv.open(draft({ scope = "x", note = "賣金 便宜" }))
        eq(id, nil); eq(why, "xg-note", "blocked note")
        ok(Adv.open(draft({ scope = "g", note = "賣金 便宜" })), "inside the guild as before")
        -- The form: the check box, the draft's scope, the menu.
        local d = UI.openTicket()
        eq(d.scope, "x", "the form starts at the setting")
        d.dungeon = "smc"
        local nid = UI.submitTicket()
        ok(nid, "submitted")
        local items = {}
        for _, it in ipairs(UI.leaderMenu(Adv.get(nid))) do items[#items + 1] = it.text end
        ok(table.concat(items, "|"):find("改成只在公會內", 1, true), "the menu offers 只在公會內")
        local ed = UI.openTicket(Adv.get(nid))
        eq(ed.scope, "x", "editing starts at what it is")
        ed.scope = "g"
        ok(UI.submitTicket(), "saved")
        local e2
        for _, e in ipairs(myT(ns)) do if e.id == nid then e2 = e end end
        eq(e2.xg, nil, "edit: back to 只在公會內")
        ok(UI.detailText(Adv.get(a)):find("不限定", 1, true), "the 不限定 mark on line 2")
    end))

    ---------------------------------------------------------------------------
    -- Snapshot out (contract §6.2): only the allowed fields, at most 3
    ---------------------------------------------------------------------------

    test("GF-035-D snapshot: only §6.2 fields, outside count, 7 days, at most 3, withdrawn", done(function()
        local ns = login()
        local Adv, XG = ns.Adventure, ns.CrossGuild
        connect(ns)
        local t = ns.Share.serverNow()
        local id = Adv.open(draft({ scope = "x", note = "慢慢打", tags = 4 }))
        -- A guild member applies (direct admit): their name must never go out.
        local B = "0000-0000000B"
        local act = { { id = id, ac = "ap", at = t + 1, ro = "h", rb = "" } }
        local s = Adv.encodeList(act)
        Adv.ledger:offer(B, "A", t + 1, ns.Share.hash(s), s)
        ok(#Adv.get(id).members == 1, "a guild member took a seat")
        local text = XG.snapshotText("T")
        local items = XG.split(text:match("^X1~T~[0-9a-z]+~(.*)$"), "^")
        eq(#items, 1, "one item")
        local f = XG.split(items[1], ";")
        eq(#f, 14, "14 fields (contract §6.2)")
        eq(XG.unesc(f[1]), id); eq(XG.unesc(f[3]), "smg"); eq(XG.unesc(f[10]), "慢慢打")
        eq(XG.unesc(f[7]), "t1h0d2", "open seats (the healer seat taken)")
        eq(XG.unesc(f[11]), "0", "nobody from outside yet")
        for _, bad in ipairs({ "測試乙", B, ns.Share.selfAuthor(), "mb=", "dc=", "iv=", "rv" }) do
            ok(not text:find(bad, 1, true), "no " .. bad .. " in the snapshot")
        end
        wow.advance(5)
        ok(lastSent("T") or countSent("P") > 0, "the snapshot went out")
        -- Slots past 7 days stay home; a ticket with only those is not sent.
        Adv.open(draft({ scope = "x", slots = { { s = t + 8 * 86400, d = 3600 } } }))
        eq(#XG.split(XG.snapshotText("T"):match("~([^~]*)$"), "^"), 1, "8 days ahead: not sent")
        -- Cap 3 (contract §10.2), newest first.
        for i = 1, 4 do wow.advance(2); Adv.open(draft({ scope = "x", note = "第" .. i })) end
        local all = Adv.xgSnapshot()
        ok(#all >= 5, "my snapshot lists them all")
        local sent = XG.split(XG.snapshotText("T"):match("~([^~]*)$"), "^")
        eq(#sent, 3, "at most 3 go out")
        ok(sent[1]:find(XG.esc("第4"), 1, true), "the newest first")
        -- Cancel / 只在公會內: they leave the snapshot (the next one withdraws them).
        for _, it in ipairs(Adv.xgMine()) do Adv.leader(it.e.id, "cancel", "manual") end
        eq(#Adv.xgSnapshot(), 0, "nothing left to send")
        wow.advance(5)
        local last = lastSent("T")
        ok(last and last.msg:match("^X1~T~[0-9a-z]+~$"), "an empty snapshot withdraws them")
    end))

    ---------------------------------------------------------------------------
    -- Snapshot in (contract §4, §6.2, §10.3)
    ---------------------------------------------------------------------------

    test("GF-035-D parse: 7 days, created in the future, note filter, counts, hashed ids", done(function()
        local ns = login()
        local Adv, XG = ns.Adventure, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        hello(ns, LONE, "")
        local t = ns.Share.serverNow()
        snap(ns, OUT, { titem(ns, { id = "a1.ok", nt = "缺補" }),
            titem(ns, { id = "a1.far", ts = "1-" .. b36(ns, t + 8 * 86400) .. "-" .. b36(ns, 3600) .. "-" }),
            titem(ns, { id = "a1.fut", cr = t + 3600 }) })
        local got = {}
        for _, it in ipairs(XG.items("T")) do got[it.id] = it end
        ok(got["a1.ok"], "a good one")
        eq(got["a1.ok"].rec.note, "缺補")
        eq(got["a1.far"], nil, "a slot 8 days ahead: dropped")
        eq(got["a1.fut"], nil, "created an hour ahead: dropped")
        wow.advance(11)
        snap(ns, OUT, { titem(ns, { id = "a1.gold", nt = "賣金找我" }), titem(ns, { id = "a1.ext", ext = 11 }),
            titem(ns, { id = "a1.need", need = "t99h0d0" }) })
        eq(#XG.items("T"), 0, "blocked note, 11 outside, 99 seats: all dropped (and the old copy replaced)")
        -- Ids of people without a guild carry their key's hash (contract §5.4).
        local good = "x" .. ns.Share.hash(key(ns, LONE)) .. ".k1.1"
        snap(ns, LONE, { titem(ns, { id = good }), titem(ns, { id = "xzzzz.k1.2" }), titem(ns, { id = "Bad Id" }) })
        local ids = {}
        for _, it in ipairs(XG.items("T")) do ids[#ids + 1] = it.id end
        eq(table.concat(ids, ","), good, "only the id with the right hash")
        -- Same-guild senders are ignored on the channel (they come through the guild).
        hello(ns, MATE, "綠皮與獠牙冒險事務所")
        snap(ns, MATE, { titem(ns, { id = "a1.mate" }) })
        for _, it in ipairs(XG.items("T")) do ok(it.id ~= "a1.mate", "same guild dropped") end
        -- 4 from one leader: at most 3 kept (陌生人上限).
        wow.advance(11)
        snap(ns, OUT, { titem(ns, { id = "a1.1" }), titem(ns, { id = "a1.2" }), titem(ns, { id = "a1.3" }), titem(ns, { id = "a1.4" }) })
        local n = 0
        for _, it in ipairs(XG.items("T")) do if it.author == key(ns, OUT) then n = n + 1 end end
        eq(n, 3, "cap 3")
        -- The view the page reads.
        local v = Adv.xgView(XG.items("T")[1])
        ok(v.outside and v.dungeon == "smg" and v.need.d == 2, "xgView")
    end))

    ---------------------------------------------------------------------------
    -- Signups: the leader's side (S in, D out, xn)
    ---------------------------------------------------------------------------

    test("GF-035-D leader: outside signup, 收／候補／不收, xn in the guild record, never uploaded", done(function()
        local ns = login()
        local Adv, XG = ns.Adventure, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        local id = Adv.open(draft({ scope = "x" }))
        signup(ns, OUT, id, "h")
        local list = Adv.xgSignupsFor(id)
        eq(#list, 1, "one outside signup")
        eq(list[1].rec.role, "h")
        ok(list[1].label:find("其他公會", 1, true), "source tag: " .. list[1].label)
        -- Nobody else hears about it: the snapshot only counts taken people.
        ok(not XG.snapshotText("T"):find("外人", 1, true), "no names in T")
        -- 收
        ok(Adv.xgDecide(id, key(ns, OUT), "k"))
        wow.advance(3)
        local d = lastSent("D")
        ok(d, "an answer went out")
        eq(d.msg:find("X1~D~@" .. XG.esc(key(ns, OUT)) .. "~", 1, true), 1, "only to that person: " .. d.msg)
        ok(d.msg:find("~k$"), "收")
        eq(myT(ns)[1].xn, XG.short(key(ns, OUT)), "xn holds the short name")
        local f = XG.split(XG.split(XG.snapshotText("T"):match("~([^~]*)$"), "^")[1], ";")
        eq(XG.unesc(f[11]), "1", "one from outside"); eq(XG.unesc(f[7]), "t1h0d2", "the healer seat taken")
        -- The upload and the sync payload never carry the name (D-024).
        local up = ser(ns, Adv.uploadFor(ns.Share.selfAuthor()))
        ok(not up:find("外人", 1, true), "not in the upload")
        -- 候補 (退回): out of xn again; 收 again.
        ok(Adv.xgDecide(id, key(ns, OUT), "w"))
        eq(myT(ns)[1].xn, nil, "候補: not in xn")
        ok(Adv.xgDecide(id, key(ns, OUT), "k"))
        -- They cancel: out of xn, a D x tells them it arrived.
        wow.advance(11)
        signup(ns, OUT, id, "h", "x")
        eq(myT(ns)[1].xn, nil, "cancelled: out of xn")
        eq(#Adv.xgSignupsFor(id), 0, "no open signup")
        wow.advance(3)
        ok(lastSent("D").msg:find("~x$"), "the cancel is answered")
        -- Old versions, same guild, black list, not my ticket: nothing kept.
        hello(ns, MATE, "綠皮與獠牙冒險事務所")
        signup(ns, MATE, id, "d")
        hello(ns, THIRD, "")
        XG.addBlack(key(ns, THIRD), "測試")
        signup(ns, THIRD, id, "d")
        hello(ns, LONE, "")
        signup(ns, LONE, "a1.notmine", "d")
        eq(#Adv.xgSignupsFor(id), 0, "same guild, black list, someone else's ticket: dropped")
        -- 不收 without a seat; 收 refused when the role is full.
        wow.advance(11)
        signup(ns, LONE, id, "t")
        ok(Adv.xgDecide(id, key(ns, LONE), "r"))
        wow.advance(11)
        signup(ns, LONE, id, "t", "a")
        eq(Adv.xgSignupsFor(id)[1].rec.d, "r", "applying again keeps 不收")
        ok(Adv.xgDecide(id, key(ns, LONE), "k"), "the tank seat")
        hello(ns, "第三人-別的伺服器", "")
        signup(ns, "第三人-別的伺服器", id, "t")
        local okK, why = Adv.xgDecide(id, key(ns, "第三人-別的伺服器"), "k")
        eq(okK, false); eq(why, "full", "no tank seat left")
        -- Remove a name by hand (the leader's menu): that person gets 不收.
        local names = Adv.get(id).external
        eq(#names, 1)
        ok(Adv.xgRemoveExternalName(id, names[1]))
        eq(Adv.get(id).external, nil, "gone")
        eq(Adv.xgSignupsFor(id)[1].rec.d, "r", "their signup: 不收")
        -- A name with no signup behind it (the switch was off meanwhile) just goes.
        ok(Adv.xgSetExternal(id, nil, true, "舊名字"))
        ok(Adv.xgRemoveExternalName(id, "舊名字"))
        eq(Adv.get(id).external, nil, "gone too")
    end))

    ---------------------------------------------------------------------------
    -- Signups: my side (S out, D in)
    ---------------------------------------------------------------------------

    test("GF-035-D applicant: 申請, the answer only for me, 撤回, sent again once the leader is heard", done(function()
        local ns = login()
        local Adv, XG = ns.Adventure, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        snap(ns, OUT, { titem(ns, { id = "a1.t" }) })
        local k = key(ns, OUT)
        ok(Adv.xgApply(k, "a1.t", "h"), "applied")
        wow.advance(3)
        local s = lastSent("S")
        ok(s and s.msg:find("^X1~S~@"), "S to the leader: " .. tostring(s and s.msg))
        ok(s.msg:find("~h~~[0-9a-z]+~a$"), "role, slots, version, a")
        eq(Adv.xgMySignup(k, "a1.t").st, "a")
        eq(Adv.xgApply(k, "a1.none", "h"), false, "a ticket I do not have")
        -- Someone else's D (not the leader) changes nothing.
        hello(ns, THIRD, "")
        from(THIRD, XG.encode("D", { "@" .. XG.esc(key(ns, ME)), XG.esc("a1.t"), "k" }))
        eq(Adv.xgMySignup(k, "a1.t").d, nil, "only the leader answers")
        from(OUT, XG.encode("D", { "@" .. XG.esc(key(ns, ME)), XG.esc("a1.t"), "k" }))
        eq(Adv.xgMySignup(k, "a1.t").d, "k", "團長已收")
        -- Unanswered signups go again when the leader is heard (5 minutes apart).
        wow.advance(11)
        snap(ns, OUT, { titem(ns, { id = "a1.t" }), titem(ns, { id = "a1.u" }) })
        ok(Adv.xgApply(k, "a1.u", "d"))
        wow.advance(3)
        local before = countSent("S")
        wow.advance(Adv.XG_RESEND + 1)
        snap(ns, OUT, { titem(ns, { id = "a1.t" }), titem(ns, { id = "a1.u" }) })
        wow.advance(3)
        eq(countSent("S"), before + 1, "a1.u again (a1.t was answered)")
        -- 撤回
        ok(Adv.xgWithdraw(k, "a1.t"))
        wow.advance(3)
        ok(lastSent("S").msg:find("~x$"), "撤回 sent")
        eq(Adv.xgMySignup(k, "a1.t").st, "x")
        from(OUT, XG.encode("D", { "@" .. XG.esc(key(ns, ME)), XG.esc("a1.t"), "x" }))
        eq(Adv.xgMySignup(k, "a1.t").d, "x", "the leader got it")
        -- 退回: apply again starts over.
        ok(Adv.xgApply(k, "a1.t", "h"))
        eq(Adv.xgMySignup(k, "a1.t").d, nil, "a new signup")
        -- Black list: no 申請.
        XG.addBlack(k, "")
        eq(Adv.xgApply(k, "a1.t", "h"), false, "black list")
    end))

    ---------------------------------------------------------------------------
    -- No guild: my tickets in db.xg.own.T (D-030 補充, contract §10.4)
    ---------------------------------------------------------------------------

    test("GF-035-D no guild: the page opens, always 不限定, own tickets in db.xg.own.T, 移除", done(function()
        local ns = login({ inGuild = false })
        local Adv, XG, UI = ns.Adventure, ns.CrossGuild, ns.AdventureUI
        connect(ns)
        eq(XG.defaultScope("T"), "x", "always 不限定")
        eq(UI.noGuildKey(), nil, "the page opens")
        local id = Adv.open(draft({ scope = "g", note = "新手友善" }))
        ok(id, "opened")
        ok(id:match("^x" .. ns.Share.hash(XG.myKey()) .. "%."), "x<hash>.<time>.<seq>: " .. id)
        eq(#(XG.own("T").list), 1, "kept in db.xg.own.T")
        eq(Adv.get(id), nil, "not in the guild's tickets")
        local text = XG.snapshotText("T")
        ok(text:find(XG.esc(id), 1, true), "it goes out")
        -- An outside signup and 收 (xn on the own entry).
        hello(ns, OUT, "別的公會")
        signup(ns, OUT, id, "t")
        ok(Adv.xgDecide(id, key(ns, OUT), "k"))
        eq(XG.own("T").list[1].xn, XG.short(key(ns, OUT)))
        -- The page.
        ns.Framework.open("adventure")
        eq(ns.Framework.isModuleShown("adventure"), true, "shown")
        local heads = {}
        for _, r in ipairs(UI.shownRows()) do if r.xgHead then heads[#heads + 1] = r.xgHead end end
        eq(table.concat(heads, ","), "own,signups", "my ticket and its signup")
        local d = UI.openTicket()
        eq(d.scope, "x", "the form: 不限定")
        -- 移除
        ok(Adv.xgCancelOwn(id))
        eq(#Adv.xgSnapshot(), 0, "nothing to send")
        wow.advance(Adv.KEEP_CLOSED + 60)
        Adv.xgPruneOwn()
        eq(#(XG.own("T").list), 0, "gone after a day")
    end))

    ---------------------------------------------------------------------------
    -- The page with the switch on
    ---------------------------------------------------------------------------

    test("GF-035-D page: filter row, source tags, 申請 / 撤回, 收, black list filter", done(function()
        local ns = login()
        local Adv, XG, UI = ns.Adventure, ns.CrossGuild, ns.AdventureUI
        connect(ns)
        hello(ns, OUT, "別的公會")
        hello(ns, LONE, "")
        snap(ns, OUT, { titem(ns, { id = "a1.o", nt = "缺補" }) })
        snap(ns, LONE, { titem(ns, { id = "x" .. ns.Share.hash(key(ns, LONE)) .. ".k.1", ds = "rfk" }) })
        local mine = Adv.open(draft({ scope = "x" }))
        signup(ns, OUT, mine, "h")
        ns.Framework.open("adventure")
        ok(UI.xgBar:IsShown(), "the filter row")
        local heads, rows = {}, {}
        for _, r in ipairs(UI.shownRows()) do
            if r.xgHead then heads[#heads + 1] = r.xgHead end
            if r.xgTicket then rows[#rows + 1] = r end
        end
        eq(table.concat(heads, ","), "signups,tickets")
        eq(#rows, 2, "two outside tickets")
        -- The rows themselves.
        local okL, errL = pcall(UI.layoutRows, true)
        ok(okL, "rows laid out: " .. tostring(errL))
        -- Scroll a row of the list into view and give its frame (the list only draws what shows).
        local function frameFor(pred)
            for i, r in ipairs(UI.shownRows()) do
                if pred(r) then
                    UI.scrollToRow(i)
                    UI.layoutRows(true)
                    for _, row in ipairs(UI.rowFrames()) do
                        if row:IsShown() and row.xg and (row.xg == r.xgTicket or row.xg == r.xgSignup) then return row end
                    end
                end
            end
        end
        local tagged = 0
        for _, id in ipairs({ "a1.o", "x" .. ns.Share.hash(key(ns, LONE)) .. ".k.1" }) do
            local row = frameFor(function(r) return r.xgTicket and r.xgTicket.id == id end)
            ok(row, id .. " drawn")
            local txt = row and row.detail:GetText() or ""
            if txt:find("其他公會", 1, true) or txt:find("沒有公會", 1, true) then tagged = tagged + 1 end
        end
        eq(tagged, 2, "source tags on line 2")
        -- 申請 from the row's button.
        local applyRow = frameFor(function(r) return r.xgTicket and r.xgTicket.id == "a1.o" end)
        local btn
        for _, b in ipairs(applyRow.buttons) do if b:IsShown() and b.action == "xgApply" then btn = b end end
        ok(btn, "申請 button")
        wow.click(btn)
        eq(Adv.xgMySignup(key(ns, OUT), "a1.o").st, "a", "applied from the page")
        -- 收 from the signup row.
        local srow = frameFor(function(r) return r.xgSignup and r.xgSignup.id == mine end)
        ok(srow, "signup row")
        local kb
        for _, b in ipairs(srow.buttons) do if b:IsShown() and b.action == "xg-k" then kb = b end end
        ok(kb, "收 button")
        wow.click(kb)
        eq(myT(ns)[1].xn, XG.short(key(ns, OUT)), "收 from the page")
        -- The filter row: 沒有公會 off hides LONE's ticket; black list hides OUT's.
        XG.setFilter("n", false)
        UI.refresh()
        local n = 0
        for _, r in ipairs(UI.shownRows()) do if r.xgTicket then n = n + 1 end end
        eq(n, 1, "沒有公會 filtered out")
        XG.addBlack(key(ns, OUT), "")
        UI.refresh()
        n = 0
        for _, r in ipairs(UI.shownRows()) do if r.xgTicket then n = n + 1 end end
        eq(n, 0, "black list filtered out")
        -- Off again: the page as before.
        XG.setOn(false)
        UI.refresh()
        for _, r in ipairs(UI.shownRows()) do ok(not r.xgHead, "no cross-guild rows after switching off") end
        ok(not UI.xgBar:IsShown(), "no filter row")
    end))

    ---------------------------------------------------------------------------
    -- Nothing from outside reaches the event record, the log, the uploads
    ---------------------------------------------------------------------------

    test("GF-035-D privacy: outside tickets / signups never reach Adv.all, the log, events or the upload", done(function()
        local ns = login()
        local Adv, XG = ns.Adventure, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        snap(ns, OUT, { titem(ns, { id = "a1.secret" }) })
        Adv.xgApply(key(ns, OUT), "a1.secret", "d")
        local id = Adv.open(draft({ scope = "x" }))
        signup(ns, OUT, id, "h")
        Adv.xgDecide(id, key(ns, OUT), "k")
        eq(Adv.get("a1.secret"), nil, "not among the guild's tickets")
        Adv.maintain()
        local log = ser(ns, Adv.myLog())
        ok(not log:find("a1.secret", 1, true) and not log:find("外人", 1, true), "not in the completion log")
        local up = ser(ns, Adv.uploadFor(ns.Share.selfAuthor()))
        ok(not up:find("a1.secret", 1, true) and not up:find("外人", 1, true), "not in the upload")
        -- Everything saved outside db.xg: the outside ticket id appears nowhere; the
        -- name only in the guild's own ticket record (xn), never in sync / outbox / events.
        local saved = wow.logout()
        local db = saved.GreenFangToolkitDB
        for k, v in pairs(db) do
            if k ~= "xg" then
                local s = ser(ns, v)
                ok(not s:find("a1.secret", 1, true), k .. ": no outside ticket id")
                if k ~= "ledger" and k ~= "adventure" then ok(not s:find("外人", 1, true), k .. ": no outside name") end
            end
        end
        if db.sync then ok(not ser(ns, db.sync):find("外人", 1, true), "sync clean") end
        if db.events then ok(not ser(ns, db.events):find("外人", 1, true), "events clean") end
    end))
end
