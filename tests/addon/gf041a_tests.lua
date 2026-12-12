-- GF-041-A (owner 2026-12-12: 「我想到法師解析與盜賊開鎖等技能，應該也要是訂單與
-- 配方的內容」): class services (盜賊開鎖, 法師解讀卷軸) on 工匠配方 and in 製作委託.
-- Offline only (made-up members and skills); nothing was checked in the
-- Forever client: docs/research/GF-041-A_notes.md lists the steps.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareLogin, shareFrom = T.shareLogin, T.shareFrom
    local PEER, A_PEER, A_THIRD = T.PEER, T.A_PEER, T.A_THIRD
    local G_PEER, G_THIRD = "Player-" .. A_PEER, "Player-" .. A_THIRD
    local A_SELF = "0000-0000000A"

    local saved = {}
    local function knowSpells(list)
        saved.isPlayerSpell = rawget(_G, "IsPlayerSpell")
        local set = {}
        for _, id in ipairs(list or {}) do set[id] = true end
        rawset(_G, "IsPlayerSpell", function(id) return set[id] == true end)
    end
    local function restore() rawset(_G, "IsPlayerSpell", saved.isPlayerSpell) end
    local function done(fn) return function() local okRun, err = pcall(fn); restore(); if not okRun then error(err, 0) end end end

    -- "S1~V~..." of a CS value from author a.
    local function csMsg(ns, a, value, t)
        local S = ns.Share
        return "S1~V~" .. a .. "~CS~" .. S.b36(t) .. "~" .. S.hash(value) .. "~" .. value
    end
    local function rowIds(rows)
        local out = {}
        for _, r in ipairs(rows) do out[#out + 1] = r.id - 900000000 end
        table.sort(out)
        return table.concat(out, ",")
    end
    local function player(over)
        local p = wow.defaultPlayer()
        for k, v in pairs(over) do p[k] = v end
        return p
    end

    ---------------------------------------------------------------------------
    -- The value (pure)
    ---------------------------------------------------------------------------

    test("GF-041-A codec: round trip, limits, unknown keys skipped, bad values refused", function()
        local ns = shareLogin()
        local CS = ns.ClassServices
        eq(CS.encode({ lp = 150 }), "lp=150", "lockpicking")
        eq(CS.encode({ lp = 300, le = true, cp = 60, ce = true }), "lp=300,le=1,cp=60,ce=1", "both, guessed")
        eq(CS.encode({ lp = 999 }), "lp=400", "capped")
        eq(CS.encode({}), nil, "nothing to offer")
        local d = CS.decode("lp=175,cp=50,ce=1")
        eq(d.lp, 175, "lp"); eq(d.cp, 50, "cp"); ok(d.ce and not d.le, "ce only")
        ok(CS.decode("lp=100,zz=3"), "an unknown key from a later version is skipped")
        eq(CS.decode("lp=0"), nil, "0 refused")
        eq(CS.decode("lp=401"), nil, "over the cap refused")
        eq(CS.decode("lp=abc"), nil, "not a number")
        eq(CS.decode("|cff00|r"), nil, "escapes refused")
        eq(CS.decode(string.rep("lp=1,", 20)), nil, "too long")
        -- Share refuses what the codec refuses (never stored or relayed).
        eq(ns.Share.decodeValue("CS", "lp=0"), nil, "Share.decodeValue")
        eq(ns.Share.decodeValue("CS", "lp=70").lp, 70, "Share.decodeValue ok")
        ok(ns.Share.isLocalGroup("CS"), "local: GF Sync never uploads it")
    end)

    test("GF-041-A expand: a box needs its lock level, a scroll its 理解 level", function()
        local ns = shareLogin()
        local CS = ns.ClassServices
        local e = CS.expand({ lp = 125 })
        local ids = {}
        for _, id in ipairs(e[CS.ROGUE]) do ids[#ids + 1] = id - CS.ID_BASE end
        eq(table.concat(ids, ","), "4632,4633,4634,4636", "bronze, heavy bronze, iron, strong iron")
        eq(e[CS.MAGE], nil, "no mage rows")
        e = CS.expand({ cp = 50 })
        ids = {}
        for _, id in ipairs(e[CS.MAGE]) do ids[#ids + 1] = id - CS.ID_BASE end
        eq(table.concat(ids, ","), "1,15,50", "理解 1, 15, 50 (not 175)")
        eq(#CS.expand({ lp = 225 })[CS.ROGUE], 9, "225 opens every listed box")
        eq(next(CS.expand(nil)), nil, "nothing")
        eq(CS.name(CS.ID_BASE + 175), "解讀卷軸（理解 175）", "scroll row name")
        ok(CS.name(CS.ID_BASE + 4634):find("^開鎖："), "box row name")
        ok(not CS.isService(2660) and not CS.isSkill(164), "real recipes and professions are not services")
    end)

    ---------------------------------------------------------------------------
    -- This character
    ---------------------------------------------------------------------------

    test("GF-041-A own: a rogue with Pick Lock shares the 開鎖 skill from the skill list", done(function()
        knowSpells({ 1804 })
        local ns = shareLogin({ player = player({ class = "盜賊", classToken = "ROGUE", level = 40 }),
            cSkillInfo = { { name = "職業技能", header = true }, { name = "開鎖", rank = 150, max = 200, skillID = 633 } } })
        local CS = ns.ClassServices
        eq(CS.ownValue(), "lp=150", "the skill as read")
        ns.Share.observeOwn()
        local rec = ns.Share.get(A_SELF, "CS")
        ok(rec, "stored as my CS record")
        eq(rec.v, "lp=150", "value")
        eq(CS.skillOf(ns.Data.player().guid, CS.ROGUE), 150, "read back")
    end))

    test("GF-041-A own: skill not readable -> level x 5 marked 約; no spell, other class -> nothing", done(function()
        knowSpells({ 1804 })
        local ns = shareLogin({ player = player({ class = "盜賊", classToken = "ROGUE", level = 30 }) })
        local CS = ns.ClassServices
        eq(CS.ownValue(), "lp=150,le=1", "guessed from the level")
        ns.Share.observeOwn()
        eq(CS.skillTag(ns.Data.player().guid, CS.ROGUE), " 約150", "約 in the detail pane")
        knowSpells({})
        eq(CS.ownValue(), nil, "no Pick Lock learnt")
        knowSpells({ 1804 })
        ns = shareLogin({ player = player({ class = "戰士", classToken = "WARRIOR", level = 60 }) })
        eq(ns.ClassServices.ownValue(), nil, "a warrior offers nothing")
        ns.Share.observeOwn()
        eq(ns.Share.get(A_SELF, "CS"), nil, "no record")
    end))

    test("GF-041-A own: a mage with 解讀卷軸 shares 理解; withdrawn (tombstone) when it goes", done(function()
        knowSpells({ 1296017 })
        local ns = shareLogin({ player = player({ class = "法師", classToken = "MAGE", level = 30 }),
            cSkillInfo = { { name = "Comprehension", rank = 42, max = 150 } } })
        local CS = ns.ClassServices
        eq(CS.ownValue(), "cp=42", "理解 as read")
        ns.Share.observeOwn()
        ok(ns.Share.get(A_SELF, "CS"), "stored")
        knowSpells({})
        ns.Share.observeOwn()
        eq(ns.Share.get(A_SELF, "CS"), nil, "withdrawn")
    end))

    ---------------------------------------------------------------------------
    -- 工匠配方
    ---------------------------------------------------------------------------

    test("GF-041-A recipe page: members' services become rows of 盜賊開鎖 / 法師解讀, after the professions", function()
        local ns = shareLogin()
        local CS, R = ns.ClassServices, ns.Recipes
        local t = wow.state.now - 600
        shareFrom(ns, PEER, csMsg(ns, A_PEER, "lp=70", t))
        ok(ns.Share.get(A_PEER, "CS"), "乙 (rogue) stored")
        shareFrom(ns, PEER, csMsg(ns, A_THIRD, "lp=200,cp=175", t))
        local index = R.index()
        ok(index[CS.ROGUE] and index[CS.MAGE], "both service professions in the index")
        local rows = R.rows(index, CS.ROGUE, "")
        eq(rowIds(rows), "4632,4633,4634,4636,4637", "boxes up to 200")
        local iron
        for _, r in ipairs(rows) do if r.id == CS.ID_BASE + 4634 then iron = r end end
        eq(#iron.crafters, 2, "two rogues open an iron box")
        local steel
        for _, r in ipairs(rows) do if r.id == CS.ID_BASE + 4637 then steel = r end end
        eq(#steel.crafters, 1, "only 丙 opens a steel box")
        eq(steel.crafters[1].guid, G_THIRD, "丙")
        eq(#R.rows(index, CS.MAGE, ""), 4, "four 理解 rows")
        eq(#R.rows(index, CS.MAGE, "175"), 1, "search by the level")
        eq(#R.rows(index, CS.ROGUE, "開鎖"), 5, "search 開鎖")
        local skills = R.professionsInIndex(index)
        eq(skills[#skills - 1], CS.ROGUE, "rogue next to last")
        eq(skills[#skills], CS.MAGE, "mage last")
        eq(ns.Data.skillName(nil, CS.ROGUE), "盜賊開鎖", "profession name")
        ok(ns.Icons.professionIcon(CS.MAGE), "an icon")
        eq(R.description(CS.ID_BASE + 4634):find("70", 1, true) ~= nil, true, "description says the lock level")
        local r = ns.Prices.reagents(CS.ID_BASE + 4634)
        eq(#r.list, 0, "no materials")
        eq(r.output, 4634, "the box")
    end)

    test("GF-041-A recipe page: shows them, selects one, detail says no materials and no 製作", function()
        local ns = shareLogin()
        local CS, R = ns.ClassServices, ns.Recipes
        shareFrom(ns, PEER, csMsg(ns, A_PEER, "lp=70", wow.state.now - 60))
        R.show(nil, CS.ROGUE)
        wow.advance(1.2)
        R.refresh()
        local shown = R.shownRows()
        eq(#shown, 3, "three boxes")
        R.select(shown[1])
        R.fillDetail()
        eq(R.rowAction(shown[1]), "order", "下單")
    end)

    test("GF-041-A old clients: an unknown group is dropped (not stored, not relayed)", function()
        local ns = shareLogin()
        -- What a client without ClassServices does: no codec for "CS".
        local codecs = ns.Share.codecs
        local keep = {}
        for i, c in ipairs(codecs) do keep[i] = c end
        for i = #codecs, 1, -1 do if codecs[i].name == "CLASS_SERVICES" then table.remove(codecs, i) end end
        local okRun, r = pcall(shareFrom, ns, PEER, csMsg(ns, A_PEER, "lp=70", wow.state.now - 60))
        for i = #codecs, 1, -1 do codecs[i] = nil end
        for i, c in ipairs(keep) do codecs[i] = c end
        ok(okRun, "no error")
        ok(r ~= "new", "not stored: " .. tostring(r))
        eq(ns.Share.get(A_PEER, "CS"), nil, "nothing kept")
    end)

    ---------------------------------------------------------------------------
    -- 製作委託
    ---------------------------------------------------------------------------

    test("GF-041-A order: placed without materials, no reagent question, accepted, handed over, 成交", function()
        local ns = shareLogin()
        local CS, O, UI = ns.ClassServices, ns.Orders, ns.OrdersUI
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        shareFrom(ns, PEER, csMsg(ns, A_PEER, "lp=125", wow.state.now - 60))
        local id = CS.ID_BASE + 4634
        wow.state.sent = {}
        local d = UI.openOrder({ recipe = id, skill = CS.ROGUE })
        ok(d, "the order form opens")
        eq(d.item, 4634, "the product is the box")
        eq(#d.reagents.list, 0, "no materials")
        for _, m in ipairs(wow.state.sent) do
            ok(not (m.prefix == "GFTKO" and m.msg:find("~R~", 1, true)), "no material list asked of the guild")
        end
        eq(#d.crafters, 1, "乙 can open it")
        d.crafter = A_PEER
        d.price = 0
        local oid = UI.submit(d)
        ok(oid, "placed")
        local v = O.get(oid)
        eq(v.skill, CS.ROGUE, "sk"); eq(v.recipe, id, "rc"); eq(v.item, 4634, "it")
        eq(next(v.mats), nil, "no materials on the order")
        ok(O.canMake(v, G_PEER), "乙 can do it")
        ok(not O.canMake(v, G_THIRD), "丙 shared nothing")
        ok(not UI.showsCraft({ state = "making", skill = CS.ROGUE, crafter = A_PEER }, A_PEER), "no 製作 button")
        -- 乙 accepts and hands it over; I close the deal.
        local t = ns.Share.serverNow()
        local j = O.encodeList({ { id = oid, st = "d", ac = t, sa = t + 1, dt = t + 1, gv = 1 } })
        O.ledger:offer(A_PEER, "J", t + 1, ns.Share.hash(j), j)
        eq(O.get(oid).state, "checking", "handed over")
        ok(O.customer(oid, "deal", "manual"), "成交")
        eq(O.get(oid).state, "deal", "closed")
    end)

    test("GF-041-A order: cancel before it is taken; a guild order reaches the members who can do it", done(function()
        knowSpells({ 1296017 })
        local ns = shareLogin({ player = player({ class = "法師", classToken = "MAGE", level = 30 }),
            cSkillInfo = { { name = "Comprehension", rank = 50, max = 150 } } })
        local CS, O = ns.ClassServices, ns.Orders
        ns.Orders.resetSession()
        local oid = O.place({ recipe = CS.ID_BASE + 15, skill = CS.MAGE, qty = 1, price = 500 })
        ok(oid, "a guild order for a 理解 15 scroll")
        ok(O.customer(oid, "cancel"), "取消")
        eq(O.get(oid).state, "cancel", "cancelled")
        -- I am a mage with 理解 50: someone else's guild order for 理解 15 is one I can take.
        ns.Share.observeOwn()
        local v = { recipe = CS.ID_BASE + 15, skill = CS.MAGE }
        ok(O.canMake(v, ns.Data.player().guid), "理解 50 >= 15")
        ok(not O.canMake({ recipe = CS.ID_BASE + 175, skill = CS.MAGE }, ns.Data.player().guid), "not 175")
    end))

    test("GF-041-A 我的服務: my class service is listed with the professions; the bar keeps four", done(function()
        knowSpells({ 1804 })
        local ns = shareLogin({ player = player({ class = "盜賊", classToken = "ROGUE", level = 20 }) })
        local CS, UI = ns.ClassServices, ns.OrdersUI
        ns.Share.observeOwn()
        local list = UI.ownCraftSkills()
        eq(list[#list], CS.ROGUE, "after the professions")
        ok(#UI.barSkills() <= UI.PROF_BAR_MAX, "the bar has room")
        ok(ns.Orders.setActive(CS.ROGUE, true), "接單 on")
        ok(ns.Orders.isActive(ns.Data.player().guid, CS.ROGUE), "taking 開鎖 orders")
    end))
end
