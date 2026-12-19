-- GF-044-A (owner 2026-12-13: 「下單的部分，因為可以用不指定的訂單（公會或公共），
-- 所以不應該是只有在已知配方中選擇，包含職業服務也是一樣」「刊登也是沒有人有的東西
-- 來做，為何配方不能？」): 工匠配方 lists and orders recipes and class services
-- nobody in the guild shares (有人會做／全部, a search, an item or recipe link);
-- a class service order to the whole guild may go to anyone (不限定), its
-- 要召到哪 through the notes' filter (cross-guild §10.3).
-- Offline only (made-up members, recipes, items and channel); nothing was
-- checked in the Forever client: docs/research/GF-044-A_notes.md lists the steps.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareLogin, shareFrom, rMsg = T.shareLogin, T.shareFrom, T.rMsg
    local PEER, A_PEER = T.PEER, T.A_PEER
    local A_SELF = "0000-0000000A"
    local BS = 164

    local function share(ns, skill, ids, t)
        local m = rMsg(ns, A_PEER, skill, t or (wow.state.now - 600), ids)
        shareFrom(ns, PEER, m)
    end
    local function csMsg(ns, a, value, t)
        local S = ns.Share
        return "S1~V~" .. a .. "~CS~" .. S.b36(t) .. "~" .. S.hash(value) .. "~" .. value
    end
    local function rowsOf(ns) return ns.Recipes.shownRows() end
    local function find(rows, id, skill)
        for i, r in ipairs(rows) do if r.id == id and (not skill or r.skill == skill) then return r, i end end
        return nil
    end
    local function unclaimedCount(rows)
        local n = 0
        for _, r in ipairs(rows) do if r.unclaimed then n = n + 1 end end
        return n
    end
    local function setSearch(ns, text)
        local R = ns.Recipes
        R.searchBox:SetText(text)
        R.state.query = text
        R.searchChanged(text)
        R.refresh()
    end
    -- The client's recipe facts: crafted items and professions (C_TradeSkillUI).
    local function schematics(products, skills)
        rawset(_G, "C_TradeSkillUI", {
            GetRecipeSchematic = function(id)
                local item = products[id]
                return item and { recipeID = id, outputItemID = item, quantityMin = 1, reagentSlotSchematics = {} } or nil
            end,
            GetProfessionInfoByRecipeID = function(id)
                local s = skills and skills[id]
                return s and { professionID = s, parentProfessionID = s } or nil
            end,
        })
    end

    ---------------------------------------------------------------------------
    -- The default page is as in 0.16.60
    ---------------------------------------------------------------------------

    test("GF-044-A default 有人會做: the same rows as before, the full list never read", function()
        local ns = shareLogin()
        local R = ns.Recipes
        share(ns, BS, { 2661 })
        local reads = 0
        local plain = R.allIdsOf
        R.allIdsOf = function(...) reads = reads + 1; return plain(...) end
        wow.state.spellLookups = {}
        ns.Framework.open("recipes")
        local rows = rowsOf(ns)
        eq(#rows, 1, "one shared recipe")
        eq(rows[1].id, 2661, "銅質鎖甲")
        eq(unclaimedCount(rows), 0, "nothing nobody shares")
        eq(reads, 0, "the fixed list is not read on the default page")
        for _, id in ipairs(wow.state.spellLookups) do ok(id ~= 2662, "no name asked for a recipe nobody shares") end
        ok(R.allChoice and R.allChoice:IsShown(), "有人會做／全部 shown")
        eq(R.allChoice:GetText(), "有人會做", "default 有人會做")
        eq(R.allOn(), false, "off")
        R.allIdsOf = plain
    end)

    test("GF-044-A 全部: every recipe of the list and every service, the shared ones first", function()
        local ns = shareLogin() -- the mock player is Horde
        local R, CS = ns.Recipes, ns.ClassServices
        share(ns, BS, { 2661 })
        ns.Framework.open("recipes")
        R.allChoice.choose("all")
        eq(R.allOn(), true, "on")
        eq(R.allChoice:GetText(), "全部", "the button says 全部")
        local rows = rowsOf(ns)
        local listed = 0
        for _, s in ipairs(ns.RecipeList.skills()) do listed = listed + ns.RecipeList.size(s) end
        -- services: 9 boxes + 4 scrolls + 3 Horde portals + 召喚
        eq(#rows, listed + 17, "every recipe once and every service of my faction")
        eq(rows[1].id, 2661, "the shared recipe first")
        ok(not rows[1].unclaimed, "with its crafters")
        eq(unclaimedCount(rows), listed - 1 + 17, "the rest nobody shares")
        local seen = {}
        for _, r in ipairs(rows) do
            local k = r.skill .. ":" .. r.id
            ok(not seen[k], "once: " .. k)
            seen[k] = true
        end
        ok(find(rows, CS.ID_BASE + 11417, CS.PORTAL), "奧格瑪 portal")
        ok(not find(rows, CS.ID_BASE + 10059, CS.PORTAL), "no Alliance portal for the Horde")
        ok(find(rows, CS.ID_BASE + 698, CS.WARLOCK), "召喚儀式")
        ok(find(rows, CS.ID_BASE + 175, CS.MAGE), "解讀卷軸（理解 175）")
        ok(find(rows, CS.ID_BASE + 5760, CS.ROGUE), "恆金保險箱")
        -- The row: 還沒人登記, no fee, 下單.
        local data = find(rows, 2662, BS)
        ok(data and data.unclaimed, "銅質護腕 nobody shares")
        eq(R.rowAction(data), "order", "下單")
        local opts = R.skillOptions()
        local has = {}
        for _, o in ipairs(opts) do has[o.value] = true end
        ok(has[202] and has[CS.WARLOCK], "專業 lists every profession and service in 全部")
        -- The first rows in view: the shared one, then 還沒人登記.
        local frames = R.rowFrames()
        eq(frames[1].who:GetText():find("還沒人登記", 1, true), nil, "row 1 names its crafter")
        eq(frames[2].who:GetText(), "還沒人登記", "row 2: 還沒人登記")
        eq(frames[2].fee:GetText(), "", "no fee on it")
        eq(frames[2].order:GetText(), "下單", "下單 on it")
        ok(frames[2].order:IsShown(), "shown")
        -- Back to 有人會做: as before.
        R.allChoice.choose(nil)
        eq(#rowsOf(ns), 1, "one row again")
        eq(R.allChoice:GetText(), "有人會做", "the button says 有人會做")
    end)

    test("GF-044-A search: always every recipe, nobody's after the shared; unknown names never match", function()
        local ns = shareLogin()
        local R = ns.Recipes
        share(ns, BS, { 2661 })
        ns.Framework.open("recipes")
        setSearch(ns, "銅質")
        local rows = rowsOf(ns)
        eq(#rows, 2, "銅質鎖甲 and 銅質護腕")
        eq(rows[1].id, 2661, "the shared one first")
        ok(rows[2].id == 2662 and rows[2].unclaimed, "then the one nobody shares")
        setSearch(ns, "配方")
        eq(#rowsOf(ns), 0, "「配方 #id」 (no name yet) is not a match")
        setSearch(ns, "")
        eq(#rowsOf(ns), 1, "empty box: as before")
        -- A filter about crafters: only the shared ones.
        setSearch(ns, "銅質")
        R.onlineCheck.set(true); R.state.online = true; R.refresh()
        eq(unclaimedCount(rowsOf(ns)), 0, "只看在線: no row without crafters")
        R.state.online = false; R.onlineCheck.set(false)
        R.state.active = true; R.refresh()
        eq(unclaimedCount(rowsOf(ns)), 0, "接單中: none either")
        R.state.active = nil
        R.state.guid = "Player-" .. A_PEER; R.refresh()
        eq(unclaimedCount(rowsOf(ns)), 0, "one crafter picked: none")
        R.state.guid = nil; R.refresh()
        eq(unclaimedCount(rowsOf(ns)), 1, "back")
        -- One profession ticked: only its recipes.
        R.skillChoice.selected = { [165] = true }; R.refresh()
        eq(#rowsOf(ns), 0, "製皮 has no 銅質")
        R.skillChoice.selected = nil; R.refresh()
        eq(#rowsOf(ns), 2, "all professions again")
    end)

    test("GF-044-A a guild with no shared recipe: a search still finds them", function()
        local ns = shareLogin()
        ns.Framework.open("recipes")
        eq(#rowsOf(ns), 0, "nothing shared")
        setSearch(ns, "粗製")
        local rows = rowsOf(ns)
        eq(#rows, 2, "粗製磨刀石 and 粗製砂輪")
        ok(rows[1].unclaimed and rows[2].unclaimed, "nobody shares them")
    end)

    ---------------------------------------------------------------------------
    -- An item dropped or linked, a recipe link
    ---------------------------------------------------------------------------

    test("GF-044-A item: dragged onto 搜尋 or linked: the recipes that make it", function()
        local ns = shareLogin()
        local R = ns.Recipes
        schematics({ [2660] = 2862, [3115] = 3470, [2661] = 2864 })
        share(ns, BS, { 2661 })
        ns.Framework.open("recipes")
        local cleared = 0
        rawset(_G, "GetCursorInfo", function() return "item", 2862 end)
        rawset(_G, "ClearCursor", function() cleared = cleared + 1 end)
        R.searchBox:GetScript("OnReceiveDrag")(R.searchBox)
        local rows = rowsOf(ns)
        eq(#rows, 1, "one recipe makes it")
        eq(rows[1].id, 2660, "粗製磨刀石")
        ok(rows[1].unclaimed, "nobody shares it")
        eq(cleared, 1, "the cursor is emptied")
        -- A link of an item a shared recipe makes.
        rawset(_G, "GetCursorInfo", function() return nil end)
        R.takeSearchText("|cffffffff|Hitem:2864::::::::|h[銅質鎖甲]|h|r")
        rows = rowsOf(ns)
        eq(#rows, 1, "one")
        ok(rows[1].id == 2661 and not rows[1].unclaimed, "the shared one, with its crafter")
        eq(R.searchBox:GetText(), "銅質鎖甲", "the box shows the name, not the link")
        -- Typing forgets the item.
        setSearch(ns, "粗製")
        eq(R.state.item, nil, "item forgotten")
        eq(#rowsOf(ns), 2, "a name search again")
        -- A link put into the box (paste): the same.
        R.searchBox:SetText("|cffffffff|Hitem:3470::::::::|h[粗製砂輪]|h|r")
        R.searchChanged(R.searchBox:GetText())
        rows = rowsOf(ns)
        eq(#rows, 1, "粗製砂輪"); eq(rows[1].id, 3115, "its recipe")
    end)

    test("GF-044-A recipe link: that recipe, also one outside the fixed list", function()
        local ns = shareLogin()
        local R = ns.Recipes
        schematics({}, { [99001] = BS })
        ns.Framework.open("recipes")
        R.takeSearchText("|cffffd000|Henchant:2662|h[鍛造：銅質護腕]|h|r")
        local rows = rowsOf(ns)
        eq(#rows, 1, "one"); eq(rows[1].id, 2662, "銅質護腕"); ok(rows[1].unclaimed, "nobody shares it")
        eq(R.searchBox:GetText(), "銅質護腕", "its name in the box")
        R.takeSearchText("|cffffd000|Henchant:99001|h[鍛造：新東西]|h|r")
        rows = rowsOf(ns)
        eq(#rows, 1, "清單外: still one row")
        ok(rows[1].id == 99001 and rows[1].skill == BS, "with its profession")
        eq(R.rowAction(rows[1]), "order", "下單")
        -- A link whose profession the client does not tell: nothing to order (no profession).
        R.takeSearchText("|cffffd000|Henchant:99002|h[不知道]|h|r")
        eq(#rowsOf(ns), 0, "nothing")
    end)

    ---------------------------------------------------------------------------
    -- Ordering a recipe nobody shares
    ---------------------------------------------------------------------------

    test("GF-044-A order: nobody shares it: 公會單 only, 指定工匠 greyed, a guild order is placed", function()
        local ns = shareLogin()
        local R, UI, O = ns.Recipes, ns.OrdersUI, ns.Orders
        O.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        ns.Framework.open("recipes")
        setSearch(ns, "銅質護腕")
        local data = rowsOf(ns)[1]
        ok(data and data.unclaimed, "the row")
        R.pressOrder({ data = data })
        local d = UI.draft()
        ok(d and d.recipe == 2662 and d.skill == BS, "the order form for it")
        eq(d.crafter, "*", "公會單")
        eq(#d.crafters, 0, "nobody to pick")
        local f = _G[UI.POPUP_NAME]
        eq(f.named.nobody, true, "指定工匠 greyed")
        eq(f.named.hintExtra and f.named.hintExtra[1], UI.TEXT.nobodyNamed, "says why")
        eq(UI.pickCrafter(f.named), nil, "no menu")
        ok(not d.suggest.complete, "建議價格: materials only (工錢未定)")
        d.price = 2500
        local id = UI.submit(d)
        ok(id, "placed")
        local v = O.get(id)
        eq(v.recipe, 2662, "rc"); eq(v.skill, BS, "sk")
        local w
        for _, e in ipairs(O.listOf(A_SELF, "W")) do if e.id == id then w = e end end
        eq(w and w.cf, "*", "to the whole guild")
        -- The detail pane says it too.
        R.select(data)
        eq(R.detail.pickLine:GetText(), R.ALL_TEXT.pick, "還沒人登記會做")
        ok(R.detail.order:IsShown(), "下單 in the pane")
    end)

    test("GF-044-A a member who knows it (0.16.60 and older): canMake still decides, nothing new on the wire", function()
        local ns = shareLogin()
        local O = ns.Orders
        O.resetSession()
        local id = O.place({ recipe = 2662, skill = BS, qty = 1, crafter = "*", price = 100 })
        local id2 = O.place({ recipe = 2661, skill = BS, qty = 1, crafter = "*", price = 100 })
        ok(id and id2, "placed")
        local function keysOf(oid)
            local w
            for _, e in ipairs(O.listOf(A_SELF, "W")) do if e.id == oid then w = e end end
            local keys = {}
            for k in pairs(w) do keys[#keys + 1] = k end
            table.sort(keys)
            return table.concat(keys, ",")
        end
        eq(keysOf(id), keysOf(id2), "the same W fields as a guild order for a shared recipe")
        ok(O.canMake({ recipe = 2662, skill = BS }, "Player-" .. A_PEER) == false, "a member without it: not his")
        share(ns, BS, { 2662 })
        ok(O.canMake({ recipe = 2662, skill = BS }, "Player-" .. A_PEER), "a member who shares it later: his")
    end)

    ---------------------------------------------------------------------------
    -- Class services: listed for everyone; 不限定 with the cross-guild switch
    ---------------------------------------------------------------------------

    local ME = "測試甲-測試伺服器"
    local OUT = "外人-別的伺服器"
    local function chanAPI()
        local c = { ids = {}, nextId = 5 }
        rawset(_G, "JoinTemporaryChannel", function(name) c.ids[name:lower()] = c.nextId; c.nextId = c.nextId + 1 end)
        rawset(_G, "LeaveChannelByName", function(name) c.ids[tostring(name):lower()] = nil end)
        rawset(_G, "GetChannelName", function(name)
            local id = c.ids[tostring(name):lower()]
            if id then return id, name end
            return 0, nil
        end)
        rawset(_G, "GetChannelList", function()
            local r = {}
            for n, id in pairs(c.ids) do r[#r + 1] = id; r[#r + 1] = n; r[#r + 1] = false end
            return unpack(r)
        end)
    end
    local function xsent(kind)
        local out = {}
        for _, m in ipairs(wow.state.sent) do
            if m.prefix == "GFTKX" and (not kind or m.msg:find("^X1~" .. kind .. "~")) then out[#out + 1] = m end
        end
        return out
    end
    local function from(sender, text) wow.fire("CHAT_MSG_ADDON", "GFTKX", text, "CHANNEL", sender) end
    local function xlogin(opts)
        chanAPI()
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR)
        ns.CrossGuild.random = function(a) return a end
        ns.Share.rand = function(a) return a end
        ns.Orders.resetSession()
        wow.advance(25)
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        local h = xsent("H")
        from(ME, h[#h].msg)
        wow.advance(3)
        eq(ns.CrossGuild.status().state, "ok", "connected")
        return ns
    end
    local function snapList(ns)
        local s = xsent("O")
        local parts = ns.CrossGuild.split(s[#s].msg, "~")
        local list = {}
        for _, x in ipairs(ns.CrossGuild.split(parts[4] or "", "^")) do
            if x ~= "" then list[#list + 1] = ns.Orders.xgDecodeItem(x) end
        end
        return list
    end

    test("GF-044-A services: switch off: no 不限定 box, a guild order as in 0.16.60", function()
        local ns = shareLogin()
        local CS, UI, O = ns.ClassServices, ns.OrdersUI, ns.Orders
        O.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        local d = UI.openOrder({ recipe = CS.ID_BASE + 698, skill = CS.WARLOCK, crafters = {} })
        eq(d.scope, nil, "no scope")
        local f = _G[UI.POPUP_NAME]
        ok(not f.anyone:IsShown(), "no 不限定")
        d.dest = "www.example 門口"; d.price = 0
        local id = UI.submit(d)
        ok(id, "a guild order: no filter on 要召到哪")
        eq(O.get(id).xg, nil, "no xg")
    end)

    test("GF-044-A services: 不限定 order to anyone; 要召到哪 filtered before it leaves; never to a named outsider", function()
        local ns = xlogin()
        local CS, UI, O = ns.ClassServices, ns.OrdersUI, ns.Orders
        ns.Prices.resetSession(); ns.Delivery.resetSession()
        local sid = CS.ID_BASE + 698
        local d = UI.openOrder({ recipe = sid, skill = CS.WARLOCK, crafters = {} })
        eq(d.scope, "g", "default 只在公會內")
        local f = _G[UI.POPUP_NAME]
        ok(f.anyone:IsShown(), "不限定 on a service order")
        eq(f.named.nobody, true, "nobody shares 召喚: 公會單 only")
        f.anyone:GetScript("OnClick")(f.anyone)
        eq(d.scope, "x", "chosen")
        -- A blocked 要召到哪: nothing placed, the form says why.
        d.dest = "加line買金 www"; d.price = 0
        local none, why = UI.submit(d)
        eq(none, nil, "not placed"); eq(why, "dest-blocked", "why")
        eq(f.priceNote:GetText(), UI.TEXT.destBlocked, "the form says so")
        ok(f:IsShown(), "the form stays open")
        -- A plain one goes.
        d.dest = "黑石山門口"
        local id = UI.submit(d)
        ok(id, "placed")
        local w
        for _, e in ipairs(O.listOf(A_SELF, "W")) do if e.id == id then w = e end end
        eq(w.xg, "1", "不限定")
        eq(w.ds, "黑石山門口", "ds")
        wow.advance(3)
        local got
        for _, x in ipairs(snapList(ns)) do if x.id == id then got = x end end
        ok(got, "in my O snapshot")
        eq(got.sk, CS.WARLOCK, "sk"); eq(got.rc, sid, "rc"); eq(got.ds, "黑石山門口", "要召到哪 goes with it")
        -- A portal order: 不限定 too; no ds.
        local pid = O.place({ recipe = CS.ID_BASE + 11417, skill = CS.PORTAL, qty = 1, crafter = "*", price = 0, scope = "x" })
        ok(pid, "portal order placed")
        local pw
        for _, e in ipairs(O.listOf(A_SELF, "W")) do if e.id == pid then pw = e end end
        eq(pw and pw.xg, "1", "portal: 不限定 too"); eq(pw and pw.ds, nil, "no 要召到哪 on a portal")
        -- Never to a named crafter outside.
        local n2, why2 = O.place({ recipe = sid, skill = CS.WARLOCK, qty = 1, price = 0, xgTo = "外人 別處-x" })
        eq(n2, nil, "refused"); eq(why2, "guild-only", "why")
        -- A ds on a guild order that is not a service never goes out.
        local f2 = O.xgItemOf({ id = "g1.a", cr = 1, rc = 2660, sk = BS, q = 1, st = "o", sa = 1, ds = "x" }, nil)
        eq(f2.ds, nil, "only on a service")
        -- A ds the filter would block (written by an older version) is left out of the snapshot.
        local f3 = O.xgItemOf({ id = "g1.b", cr = 1, rc = sid, sk = CS.WARLOCK, q = 1, st = "o", sa = 1, ds = "代練 www" }, nil)
        eq(f3.ds, nil, "blocked: not sent")
        ns.CrossGuild.setOn(false)
    end)

    test("GF-044-A services from outside: a warlock outside sees 召喚 with 要召到哪; a blocked one is hidden", function()
        local saved = rawget(_G, "IsPlayerSpell")
        rawset(_G, "IsPlayerSpell", function(id) return id == 698 end)
        local p = wow.defaultPlayer()
        p.class, p.classToken, p.level = "術士", "WARLOCK", 40
        local okRun, err = pcall(function()
            local ns = xlogin({ player = p })
            local CS, O, XG = ns.ClassServices, ns.Orders, ns.CrossGuild
            from(OUT, XG.encode("H", { "1", "0.16.60", XG.esc("別的公會"), "", "" }))
            local t = ns.Share.serverNow()
            local sid = CS.ID_BASE + 698
            local items = {
                O.xgEncodeItem({ id = "gs1.a", cr = t, rc = sid, sk = CS.WARLOCK, q = 1, st = "o", sa = t - 60, ds = "黑石山門口" }),
                O.xgEncodeItem({ id = "gs1.b", cr = t - 10, rc = sid, sk = CS.WARLOCK, q = 1, st = "o", sa = t - 60, ds = "賣金 www" }),
                O.xgEncodeItem({ id = "gs1.c", cr = t - 20, rc = CS.ID_BASE + 175, sk = CS.MAGE, q = 1, st = "o", sa = t - 60 }),
                O.xgEncodeItem({ id = "gs1.d", cr = t - 30, rc = 2660, sk = BS, q = 1, st = "o", sa = t - 60, ds = "x" }),
            }
            from(OUT, "X1~O~" .. ns.Share.b36(t) .. "~" .. table.concat(items, "^"))
            wow.advance(1)
            local byId = {}
            for _, v in ipairs(O.xgCrafterViews()) do byId[v.id] = v end
            ok(byId["gs1.a"], "召喚 I can do (my own value, never shared outside)")
            eq(byId["gs1.a"] and byId["gs1.a"].dest, "黑石山門口", "要召到哪 shown")
            ok(not byId["gs1.b"], "a blocked 要召到哪 hides the order")
            ok(not byId["gs1.c"], "解讀卷軸: a warlock cannot")
            ok(not byId["gs1.d"], "a recipe I do not know")
            ok(XG.stats.noteBlocked >= 1, "counted")
            ns.CrossGuild.setOn(false)
        end)
        rawset(_G, "IsPlayerSpell", saved)
        if not okRun then error(err, 0) end
    end)

    test("GF-044-A old versions: an O item with ds decodes as before; parse drops a ds off a service or too long", function()
        local ns = shareLogin()
        local O, CS = ns.Orders, ns.ClassServices
        local s = "id=g1.a;cr=1;rc=" .. ns.Share.b36(CS.ID_BASE + 698) .. ";sk=" .. ns.Share.b36(CS.WARLOCK) .. ";q=1;ds=門口"
        local f = O.xgDecodeItem(s)
        eq(f.ds, "門口", "an unknown key stays a string (what 0.16.60 does with it)")
        local XG = ns.CrossGuild
        XG.store(true)
        local id, g = O.xgParse(s, { author = "外人 別處-x" })
        eq(id, "g1.a", "parsed"); eq(g.ds, "門口", "kept on a service")
        local _, g2 = O.xgParse("id=g1.b;cr=1;rc=" .. ns.Share.b36(2660) .. ";sk=" .. ns.Share.b36(BS) .. ";q=1;ds=門口", { author = "外人 別處-x" })
        eq(g2.ds, nil, "dropped off a recipe order")
        local _, g3 = O.xgParse(s:gsub("ds=門口", "ds=" .. string.rep("門", 20)), { author = "外人 別處-x" })
        eq(g3.ds, nil, "too long: dropped")
    end)

    test("GF-044-A services listed for everyone: 全部 shows them with nobody sharing; a member's row keeps its maker", function()
        local ns = shareLogin()
        local R, CS = ns.Recipes, ns.ClassServices
        shareFrom(ns, PEER, csMsg(ns, A_PEER, "sm=1", wow.state.now - 60))
        ns.Framework.open("recipes")
        setSearch(ns, "召喚")
        local rows = rowsOf(ns)
        eq(#rows, 1, "one 召喚儀式 row")
        ok(not rows[1].unclaimed and #rows[1].crafters == 1, "乙 makes it")
        setSearch(ns, "傳送門")
        rows = rowsOf(ns)
        eq(#rows, 3, "the three Horde portals")
        ok(rows[1].unclaimed, "nobody shares them")
        setSearch(ns, "開鎖")
        eq(#rowsOf(ns), #CS.BOXES, "every box")
    end)

    ---------------------------------------------------------------------------
    -- Layout and 說明 (GF-UI-R rules), switch on and off
    ---------------------------------------------------------------------------

    local SW, SH = 1920, 1080
    local resolve
    local function sizeOf(o)
        local w, h = o._w or o._fixedWidth, o._h
        if o._kind == "FontString" then
            w = (type(o._fixedWidth) == "number" and o._fixedWidth > 0) and o._fixedWidth or wow.textWidth(o._text, o._font)
            h = h or 16
        end
        return w, h
    end
    local function px(R, point)
        point = point or "CENTER"
        local x = point:find("LEFT") and R.l or point:find("RIGHT") and R.r or (R.l + R.r) / 2
        local y = point:find("TOP") and R.t or point:find("BOTTOM") and R.b or (R.t + R.b) / 2
        return x, y
    end
    resolve = function(o, depth)
        depth = depth or 0
        if o == nil or o == UIParent or depth > 40 then return { l = 0, b = 0, r = SW, t = SH } end
        local parent = o._parent or UIParent
        local pts = o._points or {}
        if #pts == 0 then return resolve(parent, depth + 1) end
        local e = {}
        for _, p in ipairs(pts) do
            local point, rel, relPoint, x, y = p[1], nil, nil, 0, 0
            if type(p[2]) == "number" then rel, relPoint, x, y = parent, point, p[2], p[3] or 0
            elseif p[2] == nil then rel, relPoint = parent, point
            else
                rel = type(p[2]) == "string" and _G[p[2]] or p[2]
                if type(p[3]) == "number" then relPoint, x, y = point, p[3], p[4] or 0
                else relPoint, x, y = p[3] or point, p[4] or 0, p[5] or 0 end
            end
            local R = resolve(rel, depth + 1)
            local ax, ay = px(R, relPoint)
            ax, ay = ax + x, ay + y
            if point:find("LEFT") then e.l = ax elseif point:find("RIGHT") then e.r = ax else e.cx = ax end
            if point:find("TOP") then e.t = ay elseif point:find("BOTTOM") then e.b = ay else e.cy = ay end
        end
        local w, h = sizeOf(o)
        w, h = w or 0, h or 0
        local l, r, t, b = e.l, e.r, e.t, e.b
        if l and not r then r = l + w elseif r and not l then l = r - w elseif not l then l = (e.cx or 0) - w / 2; r = l + w end
        if t and not b then b = t - h elseif b and not t then t = b + h elseif not t then t = (e.cy or 0) + h / 2; b = t - h end
        return { l = l, r = r, t = t, b = b }
    end
    local function rect(o)
        local r = resolve(o)
        if not r or r.r <= r.l or r.t <= r.b then return nil end
        return r
    end
    local function overlaps(a, b) return a.l < b.r and b.l < a.r and a.b < b.t and b.b < a.t end

    local function layoutCheck(ns, what)
        local R = ns.Recipes
        local mine = rect(R.allChoice)
        ok(mine, what .. ": placed")
        local others = {
            { "來源", R.scopeChoice }, { "來源 label", R.scopeLabel }, { "部位", R.slotChoice }, { "部位 label", R.slotLabel },
            { "屬性", R.statChoice }, { "屬性 label", R.statLabel },
            { "只看在線", R.onlineCheck }, { "只看在線 label", R.onlineCheck and R.onlineCheck.label },
            { "接單中", R.activeCheck }, { "接單中 label", R.activeCheck and R.activeCheck.label },
            { "只看最愛", R.favCheck }, { "只看最愛 label", R.favCheck and R.favCheck.label },
            { "清除最愛", R.favClear }, { "工錢", R.feeChoice }, { "專業", R.skillChoice }, { "會做的人", R.whoChoice },
            { "工匠", R.crafterChoice }, { "搜尋", R.searchBox },
            { "列出", R.allLabel }, { "配方", R.heads["配方"] }, { "會做的人 head", R.heads["會做的人"] }, { "工錢 head", R.heads["工錢"] }, -- GF-046-A
        }
        for _, o in ipairs(others) do
            local w = o[2]
            if w and (not w.IsShown or w:IsShown()) then
                local r = rect(w)
                if r then ok(not overlaps(mine, r), what .. ": not on " .. o[1]) end
            end
        end
        -- 說明: frames never overlap.
        local H = ns.Help
        H.rectOf = rect
        local win = _G[ns.Framework.WINDOW_NAME]
        ok(H.start(win), what .. ": help starts")
        local boxes = {}
        for _, b in ipairs(H.active.overlay.boxes) do if b:IsShown() then boxes[#boxes + 1] = b end end
        local found = false
        for i, b in ipairs(boxes) do
            if b.gfKey == "recipes_listAll" then found = true end
            for j = i + 1, #boxes do
                ok(not overlaps(b.gfRect, boxes[j].gfRect), what .. ": " .. b.gfKey .. " / " .. boxes[j].gfKey .. " overlap")
            end
        end
        ok(found, what .. ": 有人會做／全部 has its frame")
        H.stop()
    end

    test("GF-044-A layout: 有人會做／全部 clear of 來源, 部位, 屬性 and the check boxes; 說明 frames apart (switch off)", function()
        local ns = shareLogin()
        ns.Framework.open("recipes")
        layoutCheck(ns, "off")
        local t = ns.Help.TEXT.recipes_listAll
        local _, stops = t[2]:gsub("。", "")
        ok(stops >= 1 and stops <= 2, "one or two sentences")
    end)

    test("GF-044-A layout: the same with the cross-guild switch on (來源 shown)", function()
        local ns = xlogin()
        ns.Framework.open("recipes")
        ns.Recipes.refresh()
        ok(ns.Recipes.scopeChoice and ns.Recipes.scopeChoice:IsShown(), "來源 shown")
        layoutCheck(ns, "on")
        ns.CrossGuild.setOn(false)
    end)
end
