-- GF-035-E: cross-guild orders and named outside crafters (X3; contract
-- docs/contracts/cross-guild.md v0.2 §6.3, §3 xg, §4 O / J, §8, §11, §14).
-- Offline only: the channel API is mocked as in gf035a_tests.lua (made-up
-- names, guilds, recipes and items); nothing was checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local ME = "測試甲-測試伺服器"
    local OUT = "外人-別的伺服器"             -- another guild
    local OUT2 = "外人二-別的伺服器"          -- another guild
    local RELAYER = "轉述者-別的伺服器"
    local RECIPE, ITEM, SKILL = 2660, 2862, 164
    local DAY = 86400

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
            for i = 1, 3 do r[#r + 1] = i; r[#r + 1] = "頻道" .. i; r[#r + 1] = false end
            for n, id in pairs(c.ids) do r[#r + 1] = id; r[#r + 1] = n; r[#r + 1] = false end
            return unpack(r)
        end
        return c
    end
    local function clearAPI()
        JoinTemporaryChannel, LeaveChannelByName, GetChannelName, GetChannelList = nil, nil, nil, nil
        UnitIsPlayer, ChatFrameUtil = nil, nil
    end
    local function done(fn) return function() local okRun, err = pcall(fn); clearAPI(); if not okRun then error(err, 0) end end end

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.CrossGuild.random = function(a) return a end
        ns.Orders.resetSession()
        wow.advance(0)
        return ns
    end
    local function xsent(kind)
        local out = {}
        for _, m in ipairs(wow.state.sent) do
            if m.prefix == "GFTKX" and (not kind or m.msg:find("^X1~" .. kind .. "~")) then out[#out + 1] = m end
        end
        return out
    end
    local function lastSent(kind)
        local list = xsent(kind)
        return list[#list]
    end
    local function from(sender, text, chatType)
        wow.fire("CHAT_MSG_ADDON", "GFTKX", text, chatType or "CHANNEL", sender)
    end
    local function connect(ns)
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
        from(sender, ns.CrossGuild.encode("H", { "1", "0.16.53", ns.CrossGuild.esc(guild or "別的公會"), "", "" }))
    end
    local function b36(ns, n) return ns.Share.b36(n) end
    local function knows(ns, ids)
        local set = {}
        for _, id in ipairs(ids or { RECIPE }) do set[#set + 1] = id end
        ns.Recipes.of = function() return { ids = set } end
    end
    -- An O item as a customer outside sends it.
    local function item(ns, f)
        return ns.Orders.xgEncodeItem(f)
    end
    local function snapO(ns, sender, ver, items)
        from(sender, "X1~O~" .. b36(ns, ver) .. "~" .. table.concat(items, "^"))
    end
    local function notices(ns, text)
        local out = {}
        for _, e in ipairs(ns.Notify.list()) do
            if not text or e.text:find(text, 1, true) then out[#out + 1] = e end
        end
        return out
    end
    local function myW(ns)
        return ns.Orders.listOf(ns.Share.selfAuthor(), "W")
    end
    local function decodeSnap(ns, msg)
        local parts = ns.CrossGuild.split(msg, "~")
        local list = {}
        for _, s in ipairs(ns.CrossGuild.split(parts[4] or "", "^")) do
            if s ~= "" then list[#list + 1] = ns.Orders.xgDecodeItem(s) end
        end
        return list, parts[4] or ""
    end
    local function jText(ns, customerKey, id, j, ver)
        local XG = ns.CrossGuild
        return "X1~J~@" .. XG.esc(customerKey) .. "~" .. XG.esc(id) .. "~" .. XG.esc(ns.Orders.encodeEntry(j)) .. "~" .. b36(ns, ver)
    end
    local function order(o)
        local base = { recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1, crafter = "*", price = 5000 }
        for k, v in pairs(o or {}) do base[k] = v end
        return base
    end
    local function rowsReceived(ns)
        local r = ns.Orders.rowsFor(ns.Share.selfAuthor(), ns.Data.player().guid)
        return r
    end
    local function rowById(list, id)
        for _, row in ipairs(list) do if row.view and row.view.id == id then return row end end
    end

    ---------------------------------------------------------------------------
    -- Switch off: everything as in 0.16.53 (contract §0 point 7)
    ---------------------------------------------------------------------------

    test("GF-035-E off: the order window, W, rows and saved data as in 0.16.53", done(function()
        chanAPI()
        local ns = login()
        local O, U = ns.Orders, ns.OrdersUI
        eq(O.xgOn(), false, "switch off")
        -- Registered with the core (nothing goes out while off).
        ok(ns.CrossGuild.kinds.O and ns.CrossGuild.kinds.J, "O and J registered")
        eq(ns.CrossGuild.kinds.O.relay, true, "O may be relayed")
        -- A caller passing scope = "x" while off changes nothing.
        local id = O.place(order({ scope = "x" }))
        ok(id, "placed")
        local e = myW(ns)[1]
        eq(e.xg, nil, "no xg field on W while off")
        ok(not O.encodeEntry(e):find("xg=", 1, true), "W text without xg")
        eq(#O.xgViews(), 0, "no cross-guild views")
        eq(#O.xgSnapshot(), 0, "nothing to send")
        local d = U.openOrder({ recipe = RECIPE, skill = SKILL, crafters = {} })
        eq(d.scope, nil, "the draft has no scope")
        eq(d.xgTo, nil, "no outside crafter")
        local f = _G[U.POPUP_NAME]
        ok(f.xgCheck and not f.xgCheck:IsShown(), "no 不限定 box in the order window")
        ok(not f.xgCheck.label:IsShown(), "nor its words")
        -- openNew for an outside key while off: an ordinary guild draft.
        local d2 = O.openNew({ rc = RECIPE, sk = SKILL, cf = "外人 別的伺服器" })
        eq(d2.xgTo, nil, "no outside crafter while off")
        -- The page rows as before (my order, no xg row) and no filter bar.
        local _, placed = O.rowsFor(ns.Share.selfAuthor(), ns.Data.player().guid)
        eq(#placed, 1, "my one order")
        ok(not placed[1].view.xg, "not a cross-guild view")
        eq(U.xgBar, nil, "no filter bar made")
        -- Customer actions as before (cancel writes W only).
        ok(O.customer(id, "cancel"), "cancel")
        eq(#xsent(), 0, "nothing on GFTKX")
        local saved = wow.logout()
        eq(saved.GreenFangToolkitDB.xg, nil, "no xg table saved")
    end))

    test("GF-035-E off: the files never send chat text or touch X0 / help files", function()
        for _, file in ipairs({ "Orders.lua", "OrdersUI.lua" }) do
            local f = assert(io.open(ADDON_DIR .. "/" .. file, "rb"))
            local src = f:read("*a"):gsub("%-%-[^\n]*", "")
            f:close()
            for _, name in ipairs({ "SendChatMessage", "ChatFrame_RemoveChannel", "JoinTemporaryChannel" }) do
                ok(not src:find(name, 1, true), file .. " does not use " .. name)
            end
        end
    end)

    test("GF-035-E W keeps xg = \"1\" through encode, decode and the self merge (older versions keep unknown keys)", function()
        local ns = login()
        local O = ns.Orders
        local e = { id = "gabc.1", src = "g", ver = 1, cr = 1763000000, rc = RECIPE, sk = SKILL, q = 1, cf = "*", st = "o",
            sa = 1763000000, xg = "1" }
        local text = O.encodeEntry(e)
        ok(text:find("xg=1", 1, true), "xg on the wire: " .. text)
        local back = O.decodeEntry(text)
        eq(back.xg, "1", "decoded as text")
        eq(O.encodeEntry(back), text, "same text again")
        local list = O.decodeList(O.encodeList({ e, { id = "gabc.2", st = "o", sa = 1, zz = "old" } }))
        eq(list[1].xg, "1", "in a list"); eq(list[2].zz, "old", "an unknown key is kept as text (as in 0.16.53)")
        local m = O.mergeEntry("W", back, { id = "gabc.1", st = "x", sa = 1763000100 })
        eq(m.st, "x", "newer state"); eq(m.xg, nil, "a copy without xg written later wins (the newer state is the base)")
        m = O.mergeEntry("W", { id = "gabc.1", st = "x", sa = 1763000100, xg = "1" }, back)
        eq(m.xg, "1", "kept on the newer copy")
    end)

    ---------------------------------------------------------------------------
    -- Placing (§1 scope.O, §3, §6.3)
    ---------------------------------------------------------------------------

    test("GF-035-E 不限定 guild order: xg on W, O snapshot fields, nothing that must not leave", done(function()
        chanAPI()
        local ns = login()
        local O = ns.Orders
        connect(ns)
        eq(ns.CrossGuild.defaultScope("O"), "g", "default 只在公會內 (contract §1)")
        local idX = O.place(order({ scope = "x", price = 12345, pricePublic = true, mats = { [2770] = 4 }, quote = 99 }))
        local idG = O.place(order({ scope = "g" }))
        local idM = O.place(order({ scope = "x", crafter = "0000-0000000B" })) -- named to a member
        local idH = O.place(order({ scope = "x", price = 777 }))               -- 不公開金額
        local byId = {}
        for _, e in ipairs(myW(ns)) do byId[e.id] = e end
        eq(byId[idX].xg, "1", "不限定")
        eq(byId[idG].xg, nil, "只在公會內")
        eq(byId[idM].xg, nil, "a member's named order never leaves the guild")
        wow.advance(2)
        local s = lastSent("O")
        ok(s, "O snapshot sent")
        eq(s.chatType, "CHANNEL", "on the channel")
        local list, raw = decodeSnap(ns, s.msg)
        eq(#list, 2, "two 不限定 orders")
        local got = {}
        for _, f in ipairs(list) do got[f.id] = f end
        ok(got[idX] and got[idH], "both")
        ok(not got[idG] and not got[idM], "not the guild-only or named one")
        eq(got[idX].rc, RECIPE, "rc"); eq(got[idX].it, ITEM, "it"); eq(got[idX].sk, SKILL, "sk"); eq(got[idX].q, 1, "q")
        eq(got[idX].pr, 12345, "出價 when public")
        eq(got[idH].pr, nil, "no price when not public")
        eq(got[idX].m, "2770*4", "who brings which material")
        eq(got[idX].st, "o", "state")
        eq(got[idX].cf, nil, "not named")
        for _, k in ipairs({ "qt=", "fe=", "pd=", "xr=", "ex=", "pp=", "fq=", "src=" }) do
            ok(not (";" .. raw):find(";" .. k, 1, true) and not raw:find("^" .. k), "no " .. k)
        end
        -- Back to 只在公會內 (§11): withdrawn outside.
        ok(O.xgSetScope(idX, "g"), "scope back")
        wow.advance(2)
        list = decodeSnap(ns, lastSent("O").msg)
        eq(#list, 1, "one left")
        eq(list[1].id, idH, "the other")
        -- Cancel the last: an empty snapshot (withdrawal).
        ok(O.customer(idH, "cancel"), "cancel")
        wow.advance(2)
        list = decodeSnap(ns, lastSent("O").msg)
        eq(#list, 0, "withdrawn")
    end))

    test("GF-035-E the order window: 不限定 box only while on, default from settings, never for a member", done(function()
        chanAPI()
        local ns = login()
        local O, U = ns.Orders, ns.OrdersUI
        connect(ns)
        local d = U.openOrder({ recipe = RECIPE, skill = SKILL, crafters = {} })
        local f = _G[U.POPUP_NAME]
        eq(d.scope, "g", "default 只在公會內")
        ok(f.xgCheck:IsShown(), "box shown")
        eq(f.xgCheck.checked, false, "unchecked")
        ns.CrossGuild.setScope("O", "x")
        d = U.openOrder({ recipe = RECIPE, skill = SKILL, crafters = {} })
        eq(d.scope, "x", "the setting's default")
        eq(f.xgCheck.checked, true, "checked")
        f.xgCheck:GetScript("OnClick")(f.xgCheck)
        eq(d.scope, "g", "unticked = 只在公會內")
        -- A named member: the box goes away.
        d.crafter = "0000-0000000B"
        U.drawPopup()
        ok(not f.xgCheck:IsShown(), "hidden for a member's named order")
        -- Switch off: gone again.
        ns.CrossGuild.setOn(false)
        d = U.openOrder({ recipe = RECIPE, skill = SKILL, crafters = {} })
        ok(not f.xgCheck:IsShown(), "hidden when off")
        eq(d.scope, nil, "no scope when off")
    end))

    ---------------------------------------------------------------------------
    -- The crafter side: 不指定 (canMake), named, J, undo (§6.3, §11)
    ---------------------------------------------------------------------------

    test("GF-035-E crafter: 不指定 order I can make = 「有人要做 X」, a row with 接單; one I cannot make = nothing", done(function()
        chanAPI()
        local ns = login()
        local O = ns.Orders
        ns.Notify.setEnabled("order_guild", true)
        connect(ns)
        hello(ns, OUT, "別的公會")
        knows(ns, { RECIPE })
        local t = ns.Share.serverNow()
        snapO(ns, OUT, t, {
            item(ns, { id = "gq1.a", cr = t, rc = RECIPE, it = ITEM, sk = SKILL, q = 2, st = "o", sa = t - 60 }),
            item(ns, { id = "gq1.b", cr = t - 30, rc = 9999, it = 1, sk = SKILL, q = 1, st = "o", sa = t - 30 }),
        })
        wow.advance(1)
        local received = rowsReceived(ns)
        local row = rowById(received, "gq1.a")
        ok(row, "a row for the order I can make")
        ok(not rowById(received, "gq1.b"), "none for the one I cannot make")
        ok(row.view.xg and row.view.xgAuthor == key(ns, OUT), "from outside")
        eq(row.view.state, "waiting", "waiting")
        local b = O.buttons(row.view, ns.Share.selfAuthor())
        eq(b[1], "accept", "接單")
        ok(row.attention, "the ❗ (as a guild order I can make)")
        eq(#notices(ns, "有人要做"), 1, "「有人要做 X」 notice")
        -- Off: the notice module's switch decides (default off, as order_guild).
    end))

    test("GF-035-E crafter: named to me = 「指定你做」; named to someone else = not listed; 接單 sends J @customer without 留言", done(function()
        chanAPI()
        local ns = login()
        local O, XG = ns.Orders, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        knows(ns, {})
        local me = XG.myKey()
        local t = ns.Share.serverNow()
        snapO(ns, OUT, t, {
            item(ns, { id = "gq2.a", cr = t, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, st = "o", sa = t - 60, cf = me, pr = 900 }),
            item(ns, { id = "gq2.b", cr = t - 60, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, st = "o", sa = t - 60, cf = "別人 別處-x" }),
        })
        wow.advance(1)
        local received = rowsReceived(ns)
        local row = rowById(received, "gq2.a")
        ok(row, "named to me (even without the recipe)")
        ok(not rowById(received, "gq2.b"), "named to someone else: not mine")
        eq(row.view.crafter, me, "I am the named crafter")
        local b = O.buttons(row.view, ns.Share.selfAuthor())
        eq(table.concat(b, ","), "accept,decline,propose", "接單 / 不接 / 修改 (the guild's buttons)")
        eq(#notices(ns, "指定你做"), 1, "「指定你做」 notice")
        ok(notices(ns, "指定你做")[1].text:find("外人", 1, true), "with the customer's short name")
        -- 提出修改 with a reason, then 接單.
        ok(O.press(row.view, "accept"), "接單")
        wow.advance(2)
        local j = lastSent("J")
        ok(j, "J sent")
        local parts = XG.split(j.msg, "~")
        eq(parts[3], "@" .. XG.esc(key(ns, OUT)), "@ the customer")
        eq(XG.unesc(parts[4]), "gq2.a", "order id")
        local entry = O.decodeEntry(XG.unesc(parts[5]))
        eq(entry.st, "a", "accepted"); ok(entry.ac, "accept time")
        eq(entry.cu, nil, "no cu on the wire")
        ok(O.crafter(rowById(rowsReceived(ns), "gq2.a").view, "propose", { price = 1000, reason = "材料漲價" }), "修改")
        wow.advance(2)
        entry = O.decodeEntry(XG.unesc(XG.split(lastSent("J").msg, "~")[5]))
        eq(entry.xp, 1000, "proposal price goes")
        eq(entry.xr, nil, "留言 (reason) never leaves")
        local v = rowById(rowsReceived(ns), "gq2.a").view
        eq(v.state, "making", "making (my half)")
    end))

    test("GF-035-E crafter: 退單 waits 5 s and can be undone; resend J when the customer is heard; lost to another", done(function()
        chanAPI()
        local ns = login()
        local O, U, XG = ns.Orders, ns.OrdersUI, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        knows(ns, { RECIPE })
        local t = ns.Share.serverNow()
        snapO(ns, OUT, t, { item(ns, { id = "gq3.a", cr = t - 60, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, st = "o", sa = t - 60 }) })
        wow.advance(1)
        ok(O.press(rowById(rowsReceived(ns), "gq3.a").view, "accept"), "接單")
        wow.advance(2)
        local nJ = #xsent("J")
        local row = { view = rowById(rowsReceived(ns), "gq3.a").view }
        eq(U.press(row, "release"), "delayed", "退單 waits")
        eq(U.press(row, "release"), "undone", "復原 within 5 s")
        wow.advance(6)
        eq(#xsent("J"), nJ, "nothing sent")
        eq(rowById(rowsReceived(ns), "gq3.a").view.state, "making", "still mine")
        -- The customer did not confirm (no tk): heard again after 60 s = J again.
        wow.advance(61)
        hello(ns, OUT, "別的公會")
        wow.advance(2)
        eq(#xsent("J"), nJ + 1, "J again")
        -- The customer gave it to someone else: my row goes.
        wow.advance(11)
        snapO(ns, OUT, t + 100, { item(ns, { id = "gq3.a", cr = t - 60, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, st = "o",
            sa = t - 60, tk = "別人 別處-x" }) })
        ok(not rowById(rowsReceived(ns), "gq3.a"), "taken by another: not listed")
        wow.advance(61)
        hello(ns, OUT, "別的公會")
        wow.advance(2)
        eq(#xsent("J"), nJ + 1, "no more J for a lost order")
    end))

    ---------------------------------------------------------------------------
    -- The customer side: J, merge with Orders.view, named crafter only (§6.3)
    ---------------------------------------------------------------------------

    test("GF-035-E customer: outside J merged by Orders.view; tk / ts back; no lock to him; deal", done(function()
        chanAPI()
        local ns = login()
        local O, XG = ns.Orders, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        hello(ns, OUT2, "別的公會")
        local id = O.place(order({ scope = "x" }))
        wow.advance(2)
        local me = XG.myKey()
        local t = ns.Share.serverNow()
        from(OUT, jText(ns, me, id, { id = id, st = "a", ac = t - 9999, sa = t }, t))
        local v = O.xgPlacedViews()[id]
        eq(v.state, "making", "taken")
        eq(v.crafter, key(ns, OUT), "by the outside crafter")
        eq(v.xgCrafterKey, key(ns, OUT), "his key for X5")
        local j = O.xgOutsideJobs()[id][key(ns, OUT)]
        ok(j.ac >= t - O.XG_ACCEPT_SLACK, "an accept dated far back is moved to its arrival")
        -- A later accept from someone else does not take it (earliest wins).
        wow.advance(5)
        from(OUT2, jText(ns, me, id, { id = id, st = "a", ac = t + 5, sa = t + 5 }, t + 5))
        eq(O.xgPlacedViews()[id].crafter, key(ns, OUT), "still the first")
        -- My row shows him; the guild page's ledger view still says waiting (never locked to him).
        local _, placed = O.rowsFor(ns.Share.selfAuthor(), ns.Data.player().guid)
        eq(rowById(placed, id).view.crafter, key(ns, OUT), "row merged")
        ns.ordersStarted = true
        O.maintain(); wow.advance(61); O.maintain()
        for _, e in ipairs(myW(ns)) do if e.id == id then eq(e.lk, nil, "no lock written for an outside crafter") end end
        -- The snapshot says who has it and which J I hold.
        wow.advance(2)
        local list = decodeSnap(ns, lastSent("O").msg)
        eq(list[1].tk, key(ns, OUT), "tk")
        eq(list[1].ts, t, "ts = his J's version")
        -- An older J does not go back.
        wow.advance(11)
        from(OUT, jText(ns, me, id, { id = id, st = "b", sa = t }, t - 1))
        eq(O.xgPlacedViews()[id].state, "making", "old J dropped")
        -- Delivered, then my 成交.
        wow.advance(11)
        from(OUT, jText(ns, me, id, { id = id, st = "d", ac = t, sa = t + 20, dt = t + 20, gv = 1 }, t + 20))
        eq(O.xgPlacedViews()[id].state, "checking", "delivered")
        local deals = {}
        O.xgOnDeal(function(view) deals[#deals + 1] = view end)
        ok(O.customer(id, "deal"), "成交")
        eq(O.xgPlacedViews()[id].state, "deal", "deal")
        O.xgMaintain()
        eq(#deals, 1, "X5 hook: one deal")
        eq(deals[1].xgCrafterKey, key(ns, OUT), "crafter key for 評分")
        O.xgMaintain()
        eq(#deals, 1, "once")
    end))

    test("GF-035-E customer: a J for a named order only from him; not @me / black / same guild dropped", done(function()
        chanAPI()
        local ns = login()
        local O, XG = ns.Orders, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        hello(ns, OUT2, "別的公會")
        local id = O.place(order({ xgTo = key(ns, OUT) }))
        ok(id and id:sub(1, 1) == "x", "an x id (db.xg.own.O)")
        ok(O.xgOwnEntry(id), "kept in db.xg")
        for _, e in ipairs(myW(ns)) do ok(e.id ~= id, "never in the guild ledger") end
        local me = XG.myKey()
        local t = ns.Share.serverNow()
        from(OUT2, jText(ns, me, id, { id = id, st = "a", ac = t, sa = t }, t))
        eq(O.xgPlacedViews()[id].state, "waiting", "someone else's J dropped")
        from(OUT, "X1~J~" .. XG.esc(id) .. "~" .. XG.esc(O.encodeEntry({ id = id, st = "a", ac = t, sa = t })) .. "~" .. b36(ns, t))
        eq(O.xgPlacedViews()[id].state, "waiting", "a J without @ dropped")
        XG.addBlack(key(ns, OUT), "")
        wow.advance(11)
        from(OUT, jText(ns, me, id, { id = id, st = "a", ac = t, sa = t }, t))
        eq(O.xgPlacedViews()[id].state, "waiting", "black: dropped")
        XG.removeBlack(key(ns, OUT))
        wow.advance(11)
        from(OUT, jText(ns, me, id, { id = id, st = "a", ac = t, sa = t, zz = 1 }, t + 1))
        local v = O.xgPlacedViews()[id]
        eq(v.state, "making", "his J counts (工匠按接單才成立)")
        eq(O.xgOutsideJobs()[id][key(ns, OUT)].zz, nil, "unknown keys dropped")
        ok(O.xgOwnEntry(id).dl, "his answer = delivered")
        -- Undo (§11): my cancel waits 5 s in the page and can be undone.
        local U = ns.OrdersUI
        local row = { view = v }
        eq(U.press(row, "cancel"), "delayed", "cancel waits")
        eq(U.press(row, "cancel"), "undone", "undone")
        wow.advance(6)
        eq(O.xgPlacedViews()[id].state, "making", "still open")
    end))

    ---------------------------------------------------------------------------
    -- Named crafter offline: pend, delivery on seen, 5 days void (§6.3, D-032 #13)
    ---------------------------------------------------------------------------

    test("GF-035-E named crafter offline: kept in pend with at, sent when he is heard, void after 5 days, cancel any time", done(function()
        chanAPI()
        local ns = login()
        local O, XG = ns.Orders, ns.CrossGuild
        connect(ns)
        local k = key(ns, OUT)
        local id = O.place(order({ xgTo = k, price = 3000, pricePublic = true }))
        local x = XG.store(false)
        ok(x.pend[id] and x.pend[id].at and x.pend[id].to == k, "pend with at and to")
        wow.advance(2)
        local s = lastSent("O")
        ok(not s or #decodeSnap(ns, s.msg) == 0, "not sent before he is heard")
        local v = O.xgPlacedViews()[id]
        ok(v.xgPending, "shown as waiting for him")
        eq(table.concat(O.buttons(v, ns.Share.selfAuthor()), ","), "cancel", "I can cancel")
        hello(ns, OUT, "別的公會")
        eq(x.pend[id], nil, "delivered: out of pend")
        wow.advance(2)
        local list = decodeSnap(ns, lastSent("O").msg)
        eq(#list, 1, "now in my snapshot"); eq(list[1].cf, k, "cf = his key"); eq(list[1].pr, 3000, "public price")
        -- A second one, he never comes back: void after 5 days.
        local id2 = O.place(order({ xgTo = key(ns, OUT2) }))
        ok(x.pend[id2], "pending")
        wow.advance(5 * DAY + 60)
        O.xgMaintain()
        eq(O.xgPlacedViews()[id2].state, "cancel", "void after 5 days")
        eq(x.pend[id2], nil, "out of pend")
        eq(#notices(ns, "5 天沒送到"), 1, "the customer is told")
        -- A third: cancelled before it went out.
        local id3 = O.place(order({ xgTo = key(ns, OUT2) }))
        ok(O.customer(id3, "cancel"), "cancel")
        eq(x.pend[id3], nil, "pend cleared")
        hello(ns, OUT2, "別的公會")
        wow.advance(2)
        for _, f in ipairs(decodeSnap(ns, lastSent("O").msg)) do ok(f.id ~= id3, "a cancelled undelivered order never goes out") end
    end))

    ---------------------------------------------------------------------------
    -- Relayed orders (§8): marked, cannot be taken, 「等他上線時通知我」
    ---------------------------------------------------------------------------

    test("GF-035-E relayed order: 轉述 tag, only 「等他上線時通知我」, the author's own copy makes it takeable", done(function()
        chanAPI()
        local ns = login()
        local O, XG = ns.Orders, ns.CrossGuild
        connect(ns)
        hello(ns, RELAYER, "別的公會")
        knows(ns, { RECIPE })
        local t = ns.Share.serverNow()
        local ak = key(ns, OUT)
        local it = item(ns, { id = "gq5.a", cr = t - 60, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, st = "o", sa = t - 60 })
        from(RELAYER, "X1~R~" .. XG.esc(ak) .. "~O~" .. b36(ns, t) .. "~" .. it)
        local row = rowById(rowsReceived(ns), "gq5.a")
        ok(row, "listed")
        ok(row.view.xgRelayed, "relayed")
        eq(row.attention, nil, "no ❗ for a relayed order")
        eq(table.concat(O.buttons(row.view, ns.Share.selfAuthor()), ","), "xgwatch", "only 等他上線時通知我")
        eq(O.crafter(row.view, "accept"), false, "cannot be taken")
        eq(#xsent("J"), 0, "no J")
        local label = XG.label(ak, row.view.xgBy)
        ok(label:find("轉述，未經本人確認", 1, true), "X0's label says 轉述")
        eq(ns.OrdersUI.TEXT.xgRelayed, "轉述，未經本人確認", "the row's tag words")
        ok(O.press(row.view, "xgwatch"), "等他上線時通知我")
        ok(O.xgWatching(ak), "watching")
        eq(#O.buttons(row.view, ns.Share.selfAuthor()), 0, "pressed once")
        -- He comes online and sends his own copy.
        hello(ns, OUT, "別的公會")
        eq(#notices(ns, "上線了"), 1, "told")
        snapO(ns, OUT, t + 1, { it })
        row = rowById(rowsReceived(ns), "gq5.a")
        ok(not row.view.xgRelayed, "now his own")
        eq(O.buttons(row.view, ns.Share.selfAuthor())[1], "accept", "takeable")
    end))

    ---------------------------------------------------------------------------
    -- X6 entry: Orders.openNew (§7.6 「指定他下單」)
    ---------------------------------------------------------------------------

    test("GF-035-E Orders.openNew: the existing window with the values; a named outside crafter; place", done(function()
        chanAPI()
        local ns = login()
        local O, U, XG = ns.Orders, ns.OrdersUI, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        local k = key(ns, OUT)
        local d = O.openNew({ rc = RECIPE, it = ITEM, sk = SKILL, cf = k, fee = 2500, feeMats = true })
        local f = _G[U.POPUP_NAME]
        ok(f:IsShown(), "the order window")
        eq(d.recipe, RECIPE, "rc"); eq(d.item, ITEM, "it"); eq(d.skill, SKILL, "sk")
        eq(d.xgTo, k, "named outside crafter"); eq(d.crafter, k, "selected")
        eq(d.scope, "x", "不限定")
        eq(d.feeQuoted, 2500, "his fee"); eq(d.feeMats, true, "含料")
        ok(f.xgCheck:IsShown() and f.xgCheck.checked, "不限定 shown and fixed")
        f.xgCheck:GetScript("OnClick")(f.xgCheck)
        eq(f.xgCheck.checked, true, "cannot be unticked for an outside crafter")
        ok(f.named.label:GetText():find("公會外", 1, true), "named button says 公會外")
        d.price = 2500
        local id = U.submit(d)
        ok(id and O.xgOwnEntry(id), "placed in db.xg")
        eq(O.xgOwnEntry(id).cf, k, "cf")
        -- openNew without cf: a guild order with scope.
        d = O.openNew({ rc = RECIPE, sk = SKILL, scope = "x" })
        eq(d.crafter, "*", "whole guild"); eq(d.scope, "x", "不限定")
        -- A member's key as cf: an ordinary named order.
        d = O.openNew({ rc = RECIPE, sk = SKILL, cf = "0000-0000000B" })
        eq(d.xgTo, nil, "a member is not outside")
    end))

    ---------------------------------------------------------------------------
    -- Without a guild (D-030 補充): always 不限定, x ids checked by hash (§5.4)
    ---------------------------------------------------------------------------

    test("GF-035-E without a guild: orders in db.xg with x ids; an x id that is not the sender's is dropped", done(function()
        chanAPI()
        local ns = login({ inGuild = false })
        local O, XG = ns.Orders, ns.CrossGuild
        connect(ns)
        eq(XG.defaultScope("O"), "x", "always 不限定")
        local id = O.place(order({ scope = "x" }))
        ok(id and id:find("^x" .. ns.Share.hash(XG.myKey()) .. "%."), "x<hash(my key)>.")
        wow.advance(2)
        eq(#decodeSnap(ns, lastSent("O").msg), 1, "sent")
        local _, placed = O.rowsFor(O.xgMe(), ns.Data.player().guid)
        ok(rowById(placed, id), "on my page")
        -- Receiving: an x id must name its sender.
        hello(ns, OUT, "")
        knows(ns, { RECIPE })
        local t = ns.Share.serverNow()
        local good = "x" .. ns.Share.hash(key(ns, OUT)) .. ".1.1"
        snapO(ns, OUT, t, {
            item(ns, { id = good, cr = t, rc = RECIPE, sk = SKILL, q = 1, st = "o", sa = t }),
            item(ns, { id = "xzzzz.1.1", cr = t, rc = RECIPE, sk = SKILL, q = 1, st = "o", sa = t }),
            item(ns, { id = "gok.2", cr = t + 9999, rc = RECIPE, sk = SKILL, q = 1, st = "o", sa = t }),
        })
        local ids = {}
        for _, it in ipairs(XG.items("O")) do ids[#ids + 1] = it.id end
        eq(table.concat(ids, ","), good, "only the one whose id names its sender (and not from the future)")
    end))

    test("GF-035-E strangers' cap: my snapshot keeps the newest 5 open orders", done(function()
        chanAPI()
        local ns = login()
        local O = ns.Orders
        connect(ns)
        for i = 1, 7 do O.place(order({ scope = "x" })); wow.advance(1) end
        wow.advance(2)
        local _, _, n = ns.CrossGuild.snapshotText("O")
        eq(#ns.Orders.xgSnapshot(), 7, "seven 不限定 orders")
        eq(n, 5, "cap 5 (contract §10.2)")
    end))

    test("GF-035-E switching off: no outside rows, withdraws, the guild order stays a guild order", done(function()
        chanAPI()
        local ns = login()
        local O = ns.Orders
        connect(ns)
        hello(ns, OUT, "別的公會")
        knows(ns, { RECIPE })
        local id = O.place(order({ scope = "x" }))
        local t = ns.Share.serverNow()
        snapO(ns, OUT, t, { item(ns, { id = "gq9.a", cr = t, rc = RECIPE, sk = SKILL, q = 1, st = "o", sa = t }) })
        ok(rowById(rowsReceived(ns), "gq9.a"), "outside row while on")
        wow.advance(2)
        ns.CrossGuild.setOn(false)
        wow.advance(1)
        local withdraw = lastSent("O")
        eq(#decodeSnap(ns, withdraw.msg), 0, "empty O = withdrawn")
        local received, placed = O.rowsFor(ns.Share.selfAuthor(), ns.Data.player().guid)
        ok(not rowById(received, "gq9.a"), "no outside row")
        local row = rowById(placed, id)
        ok(row and not row.view.xg, "my order: an ordinary guild row")
        eq(#O.xgViews(), 0, "no xg views")
    end))
end
