-- GF-042-A (owner 2026-12-12: 「法師傳送門與術士招人服務我覺得也可以／可以提供地區，
-- 與是否要費用等等」): 法師傳送門 and 術士召喚 as class services, 地區 from the
-- shared location (Z), 要召到哪 on a 召喚 order.
-- Offline only (made-up members and spells); nothing was checked in the
-- Forever client: docs/research/GF-042-A_notes.md lists the steps.

return function(T)
    local test, eq, ok, wow = T.test, T.eq, T.ok, T.wow
    local shareLogin, shareFrom = T.shareLogin, T.shareFrom
    local PEER, A_PEER, A_THIRD = T.PEER, T.A_PEER, T.A_THIRD
    local G_PEER = "Player-" .. A_PEER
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

    local function msg(ns, a, g, value, t)
        local S = ns.Share
        return "S1~V~" .. a .. "~" .. g .. "~" .. S.b36(t) .. "~" .. S.hash(value) .. "~" .. value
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

    test("GF-042-A codec: pg / sm after the old keys; limits; 0.16.59 can still read the value", function()
        local ns = shareLogin()
        local CS = ns.ClassServices
        eq(CS.encode({ pg = 7 }), "pg=7", "portals")
        eq(CS.encode({ sm = true }), "sm=1", "summon")
        eq(CS.encode({ cp = 200, ce = true, pg = 56 }), "cp=200,ce=1,pg=56", "new keys after the old ones")
        eq(CS.encode({ pg = 64 }), nil, "a bit nobody knows is not sent")
        local d = CS.decode("cp=50,pg=9,sm=1")
        eq(d.pg, 9, "pg"); eq(d.sm, true, "sm"); eq(d.cp, 50, "cp kept")
        eq(CS.decode("pg=0"), nil, "pg 0 refused")
        eq(CS.decode("pg=64"), nil, "pg over 63 refused")
        eq(CS.decode("sm=x"), nil, "not a number")
        -- 0.16.58/59 read every field with ^(%l%l?)=(%d+)$ and skip unknown keys:
        -- the longest new value still has that shape and fits its 64 bytes.
        local v = CS.encode({ lp = 400, le = true, cp = 400, ce = true, pg = 63, sm = true })
        ok(#v <= CS.MAX_VALUE, "fits: " .. v)
        for field in v:gmatch("[^,]+") do ok(field:match("^(%l%l?)=(%d+)$"), "old pattern: " .. field) end
    end)

    test("GF-042-A expand: only my faction's portals; 召喚 for sm", function()
        local ns = shareLogin() -- the mock player is Horde
        local CS = ns.ClassServices
        local e = CS.expand({ pg = 63 })
        local ids = {}
        for _, id in ipairs(e[CS.PORTAL]) do ids[#ids + 1] = id - CS.ID_BASE end
        eq(table.concat(ids, ","), "11417,11418,11420", "Orgrimmar, Undercity, Thunder Bluff")
        eq(e[CS.MAGE], nil, "no scroll rows from pg")
        eq(CS.expand({ pg = 7 })[CS.PORTAL], nil, "Alliance portals are not listed for the Horde")
        e = CS.expand({ sm = true })
        eq(#e[CS.WARLOCK], 1, "one 召喚 row")
        eq(e[CS.WARLOCK][1], CS.ID_BASE + 698, "召喚儀式")
        eq(CS.name(CS.ID_BASE + 11417), "傳送門：奧格瑪", "portal row name")
        eq(CS.name(CS.ID_BASE + 698), "召喚儀式", "summon row name")
        ok(CS.icon(CS.ID_BASE + 11420):find("PortalThunderBluff", 1, true), "the portal's icon")
        ok(CS.description(CS.ID_BASE + 11418):find("幽暗城", 1, true), "description names the city")
        ok(CS.description(CS.ID_BASE + 698):find("靈魂碎片", 1, true), "description says the shard is the warlock's")
        eq(#CS.reagents(CS.ID_BASE + 698).list, 0, "no materials")
        ok(CS.isSkill(CS.PORTAL) and CS.isSkill(CS.WARLOCK), "service professions")
        eq(ns.Data.skillName(nil, CS.WARLOCK), "術士召喚", "profession name")
        eq(ns.Data.skillName(nil, CS.PORTAL), "法師傳送門", "profession name")
    end)

    test("GF-042-A expand: an Alliance member sees the Alliance portals", function()
        local ns = shareLogin({ player = player({ faction = "Alliance" }) })
        local CS = ns.ClassServices
        local ids = {}
        for _, id in ipairs(CS.expand({ pg = 63 })[CS.PORTAL]) do ids[#ids + 1] = id - CS.ID_BASE end
        eq(table.concat(ids, ","), "10059,11416,11419", "Stormwind, Ironforge, Darnassus")
    end)

    ---------------------------------------------------------------------------
    -- This character
    ---------------------------------------------------------------------------

    test("GF-042-A own: a mage shares the portals learnt (level and spell), with 理解", done(function()
        knowSpells({ 1296017, 11417, 11418, 11420 })
        local ns = shareLogin({ player = player({ class = "法師", classToken = "MAGE", level = 45 }),
            cSkillInfo = { { name = "Comprehension", rank = 100, max = 225 } } })
        local CS = ns.ClassServices
        eq(CS.ownValue(), "cp=100,pg=24", "Orgrimmar 8 + Undercity 16; Thunder Bluff needs 50")
        ns = shareLogin({ player = player({ class = "法師", classToken = "MAGE", level = 50 }),
            cSkillInfo = { { name = "Comprehension", rank = 100, max = 250 } } })
        eq(ns.ClassServices.ownValue(), "cp=100,pg=56", "all three Horde portals at 50")
        ns.Share.observeOwn()
        eq(ns.Share.get(A_SELF, "CS").v, "cp=100,pg=56", "stored as my CS record")
    end))

    test("GF-042-A own: a warlock with 召喚儀式 shares sm; not before 20 or without the spell", done(function()
        knowSpells({ 698 })
        local ns = shareLogin({ player = player({ class = "術士", classToken = "WARLOCK", level = 20 }) })
        eq(ns.ClassServices.ownValue(), "sm=1", "summon")
        ns = shareLogin({ player = player({ class = "術士", classToken = "WARLOCK", level = 19 }) })
        eq(ns.ClassServices.ownValue(), nil, "level 19")
        knowSpells({})
        ns = shareLogin({ player = player({ class = "術士", classToken = "WARLOCK", level = 60 }) })
        eq(ns.ClassServices.ownValue(), nil, "not learnt")
        knowSpells({ 698, 11417 })
        ns = shareLogin({ player = player({ class = "盜賊", classToken = "ROGUE", level = 60 }) })
        eq(ns.ClassServices.ownValue(), nil, "a rogue knows neither (and no Pick Lock here)")
    end))

    ---------------------------------------------------------------------------
    -- 工匠配方 and 地區
    ---------------------------------------------------------------------------

    test("GF-042-A recipe page: portal and 召喚 rows, makers listed, services in their own order", function()
        local ns = shareLogin()
        local CS, R = ns.ClassServices, ns.Recipes
        local t = wow.state.now - 600
        shareFrom(ns, PEER, msg(ns, A_PEER, "CS", "pg=24", t))
        shareFrom(ns, PEER, msg(ns, A_THIRD, "CS", "lp=100,sm=1", t))
        local index = R.index()
        ok(index[CS.PORTAL] and index[CS.WARLOCK] and index[CS.ROGUE], "three service professions")
        eq(rowIds(R.rows(index, CS.PORTAL, "")), "11417,11418", "乙's two portals")
        eq(#R.rows(index, CS.PORTAL, "幽暗城"), 1, "search by the city")
        eq(#R.rows(index, CS.WARLOCK, ""), 1, "召喚儀式")
        local skills = R.professionsInIndex(index)
        eq(skills[#skills - 2], CS.ROGUE, "rogue"); eq(skills[#skills - 1], CS.PORTAL, "then portals")
        eq(skills[#skills], CS.WARLOCK, "warlock last")
        ok(ns.Orders.canMake({ recipe = CS.ID_BASE + 698, skill = CS.WARLOCK }, "Player-" .. A_THIRD), "丙 can summon")
        ok(not ns.Orders.canMake({ recipe = CS.ID_BASE + 698, skill = CS.WARLOCK }, G_PEER), "乙 cannot")
        ok(not ns.Orders.canMake({ recipe = CS.ID_BASE + 11420, skill = CS.PORTAL }, G_PEER), "no Thunder Bluff")
    end)

    test("GF-042-A 地區: the shared location of an online maker; nothing offline or unshared", function()
        local ns = shareLogin()
        local CS = ns.ClassServices
        local t = wow.state.now - 60
        shareFrom(ns, PEER, msg(ns, A_PEER, "CS", "sm=1", t))
        eq(CS.whereOf(G_PEER, true), nil, "no Z shared: nothing")
        shareFrom(ns, PEER, msg(ns, A_PEER, "Z", ns.Share.encodeValue("Z", { zone = "杜洛塔", subZone = "剃刀嶺" }), t))
        eq(CS.whereOf(G_PEER, true), "杜洛塔 - 剃刀嶺", "zone and subzone")
        eq(CS.whereOf(G_PEER, false), nil, "offline: an old place says nothing about now")
        eq(string.format(CS.TEXT.where, "杜洛塔"), "在 杜洛塔", "shown after the fee")
        -- The location is the member's own switch (分享位置); a withdrawn one is gone.
        eq(shareFrom(ns, PEER, "S1~X~" .. A_PEER .. "~Z~" .. ns.Share.b36(t + 10)), "tomb", "withdrawn")
        eq(CS.whereOf(G_PEER, true), nil, "nothing after the withdrawal")
    end)

    test("GF-042-A recipe page: the detail shows 免費 and the area of an online maker", function()
        local ns = shareLogin()
        local CS, R = ns.ClassServices, ns.Recipes
        local t = wow.state.now - 60
        shareFrom(ns, PEER, msg(ns, A_PEER, "CS", "sm=1", t))
        shareFrom(ns, PEER, msg(ns, A_PEER, "Z", ns.Share.encodeValue("Z", { zone = "杜洛塔" }), t))
        R.show(nil, CS.WARLOCK)
        wow.advance(1.2)
        R.refresh()
        local shown = R.shownRows()
        eq(#shown, 1, "one row")
        R.select(shown[1])
        R.fillDetail()
        eq(R.rowAction(shown[1]), "order", "下單")
        local m = shown[1].crafters[1]
        ok(m and m.guid == G_PEER, "乙 makes it")
        local where = CS.whereOf(m.guid, m.online)
        if m.online then eq(where, "杜洛塔", "online: the area") else eq(where, nil, "offline: none") end
        eq(ns.OrdersUI.feeText(0), "免費", "a fee of 0 reads 免費")
    end)

    ---------------------------------------------------------------------------
    -- 製作委託
    ---------------------------------------------------------------------------

    test("GF-042-A order: 召喚 with 要召到哪 (cleaned, kept short, never uploaded, guild only)", function()
        local ns = shareLogin()
        local CS, O, UI = ns.ClassServices, ns.Orders, ns.OrdersUI
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        shareFrom(ns, PEER, msg(ns, A_PEER, "CS", "sm=1", wow.state.now - 60))
        local id = CS.ID_BASE + 698
        local d = UI.openOrder({ recipe = id, skill = CS.WARLOCK })
        ok(d, "the order form opens")
        eq(#d.reagents.list, 0, "no materials")
        local f = _G[UI.POPUP_NAME]
        ok(f and f.destBox and f.destBox:IsShown(), "要召到哪 box shown")
        ok(not f.matHead.need:IsShown(), "no material column names")
        d.dest = "黑石深淵門口|cffff0000"
        d.crafter = A_PEER
        d.price = 0
        local oid = UI.submit(d)
        ok(oid, "placed")
        local v = O.get(oid)
        eq(v.skill, CS.WARLOCK, "sk"); eq(v.recipe, id, "rc"); eq(v.item, nil, "no item")
        ok(v.dest and v.dest:find("黑石深淵門口", 1, true) and not v.dest:find("|c", 1, true), "要召到哪 cleaned: " .. tostring(v.dest))
        eq(O.notifyItemName(v):find("^召喚儀式（到 黑石深淵門口") ~= nil, true, "the order's name: " .. O.notifyItemName(v))
        -- Not uploaded: wHalf lists its fields.
        local w
        for _, e in ipairs(O.listOf(A_SELF, "W")) do if e.id == oid then w = e end end
        ok(w and w.ds, "ds on my W entry")
        local h = O.wHalf(w, A_SELF, 1)
        for k, val in pairs(h) do ok(val ~= w.ds, "not uploaded as " .. k) end
        -- A long destination is cut to Orders.DEST_MAX bytes.
        ok(#O.cleanDest(string.rep("副本", 40)) <= O.DEST_MAX, "short")
        -- Guild only: 不限定 is not kept on a service; a crafter outside is refused.
        local x = O.place({ recipe = id, skill = CS.WARLOCK, qty = 1, price = 0, scope = "x" })
        ok(x, "placed")
        eq(O.get(x).xg, nil, "no cross-guild flag")
        local none, why = O.place({ recipe = id, skill = CS.WARLOCK, qty = 1, price = 0, xgTo = "someone" })
        eq(none, nil, "refused"); eq(why, "guild-only", "why")
    end)

    test("GF-042-A order: a portal order says no materials and has no 要召到哪", function()
        local ns = shareLogin()
        local CS, UI = ns.ClassServices, ns.OrdersUI
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        shareFrom(ns, PEER, msg(ns, A_PEER, "CS", "pg=8", wow.state.now - 60))
        local d = UI.openOrder({ recipe = CS.ID_BASE + 11417, skill = CS.PORTAL })
        ok(d, "opens")
        local f = _G[UI.POPUP_NAME]
        ok(not f.destBox:IsShown(), "no 要召到哪")
        eq(f.matEmpty:GetText(), CS.TEXT.noMats, "不需要材料")
        eq(ns.Orders.notifyItemName({ recipe = CS.ID_BASE + 11417, skill = CS.PORTAL, qty = 1 }), "傳送門：奧格瑪", "name")
    end)

    test("GF-042-A 我的服務: a warlock's 術士召喚 row and the 分享位置 switch (same setting)", done(function()
        knowSpells({ 698 })
        local ns = shareLogin({ player = player({ class = "術士", classToken = "WARLOCK", level = 40 }) })
        local CS, UI = ns.ClassServices, ns.OrdersUI
        ns.Share.observeOwn()
        local list = UI.ownCraftSkills()
        eq(list[#list], CS.WARLOCK, "after the professions")
        local f = UI.openServices()
        -- GF-064-A: the switch is on 個人設定; 我的服務 keeps its state and 「個人設定」.
        ok(f.where.text:IsShown() and f.where.button:IsShown(), "the line shows")
        local function says(on) return f.where.text:GetText():find(on and "：開" or "：關", 1, true) ~= nil end
        ok(says(ns.Sync.shareLocation()), "follows 分享位置: " .. f.where.text:GetText())
        local before = ns.Sync.shareLocation()
        ns.Sync.setShareLocation(not before)
        UI.drawServices()
        ok(says(not before), "one setting")
        ns.Sync.setShareLocation(before)
        ok(ns.Orders.setActive(CS.WARLOCK, true), "接單 on")
        ok(ns.Orders.isActive(ns.Data.player().guid, CS.WARLOCK), "taking 召喚 orders")
        f:Hide()
    end))
end
