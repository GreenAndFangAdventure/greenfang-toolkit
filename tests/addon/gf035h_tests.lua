-- GF-035-H: cross-guild artisan recipes X6 (docs/contracts/cross-guild.md §7,
-- §14.6, §14.8). Offline only: the channel API is mocked here (made-up names
-- and recipes); nothing was checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local ME = "測試甲-測試伺服器"
    local OUT = "外人-別的伺服器"             -- another guild
    local LONE = "獨行俠-別的伺服器"          -- no guild
    local RELAYER = "轉述者-別的伺服器"
    local COOK = 185

    local function chanAPI()
        local c = { ids = {}, nextId = 5 }
        JoinTemporaryChannel = function(name)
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

    local function login(saved)
        wow.reset()
        local ns = wow.login(ADDON_DIR, saved)
        ns.CrossGuild.random = function(a) return a end
        return ns
    end
    local function xsent(kind, chatType)
        local out = {}
        for _, m in ipairs(wow.state.sent) do
            if m.prefix == "GFTKX" and (not chatType or m.chatType == chatType)
                and (not kind or m.msg:find("^X1~" .. kind .. "~") or m.msg == "X1~" .. kind) then
                out[#out + 1] = m
            end
        end
        return out
    end
    local function lastSent(kind) local l = xsent(kind); return l[#l] end
    local function from(sender, text, chatType)
        wow.fire("CHAT_MSG_ADDON", "GFTKX", text, chatType or "CHANNEL", sender)
    end
    local function connect(ns)
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        from(ME, lastSent("H").msg)
        wow.advance(3)
        eq(ns.CrossGuild.status().state, "ok", "connected")
    end
    local function key(ns, sender) return ns.CrossGuild.keyOf(wow.serverName(sender)) end
    local function hello(ns, sender, guild)
        from(sender, ns.CrossGuild.encode("H", { "1", "0.16.53", ns.CrossGuild.esc(guild or ""), "", "" }))
    end
    local function b36(ns, n) return ns.Share.b36(n) end
    -- Cooking recipes of the fixed list (places 1, 2, 7) and one not on it.
    local function cook(ns, i) return ns.RecipeList.idAt(COOK, i) end
    local OFF_LIST = 1999999
    local function learn(ns, ids)
        ns.Share.ownRecord("R" .. COOK, ns.Share.encodeValue("R" .. COOK, ids))
    end
    local function bitem(ns, ids, lv)
        return (ns.XgRecipes.encodeSkill(COOK, ids, lv))
    end
    local function sendB(ns, sender, ver, items)
        from(sender, "X1~B~" .. b36(ns, ver) .. "~" .. table.concat(items, "^"))
    end
    local function ids(rows)
        local t = {}
        for _, r in ipairs(rows) do t[#t + 1] = r.id end
        return table.concat(t, ",")
    end
    local function rowOf(ns, id)
        for _, r in ipairs(ns.Recipes.shownRows()) do if r.id == id then return r end end
    end

    ---------------------------------------------------------------------------
    -- Switch off: the recipe page and everything else as in 0.16.53
    ---------------------------------------------------------------------------

    test("GF-035-H off: no B/G/Y, no widgets, the page's rows exactly the guild's", done(function()
        chanAPI()
        local ns = login()
        local R, XR = ns.Recipes, ns.XgRecipes
        ok(XR, "ns.XgRecipes loaded")
        eq(XR.enabled(), false, "off by default")
        learn(ns, { cook(ns, 1), cook(ns, 2), OFF_LIST })
        wow.advance(5)
        ns.Framework.open("recipes")
        wow.advance(1.2)
        local index = R.index()
        local expect = R.rowsFor(index, R.pageSkills(index), "", nil, {})
        eq(ids(R.shownRows()), ids(expect), "the same rows as Recipes.rowsFor")
        eq(R.scopeChoice, nil, "no 只看公會／全部／只看外面")
        R.select(R.shownRows()[1])
        eq(R.detail.xAll, nil, "no 發給所有會做的人")
        eq(R.detail.crafters[1].xPick, nil, "no 指定")
        eq(R.detail.crafters[R.DETAIL_CRAFTERS].member, nil, "the fifth crafter line is still a crafter line")
        eq(#xsent(), 0, "nothing on GFTKX")
        eq(XR.mineChanged(), false, "a new recipe does nothing")
        eq((XR.ask(cook(ns, 1))), false, "who-can-make does nothing")
        eq((XR.open(key(ns, OUT))), false, "open does nothing")
        -- Data from an earlier session that had it on changes nothing while off.
        local saved = wow.logout()
        eq(saved.GreenFangToolkitDB.xg, nil, "no xg table")
        saved.GreenFangToolkitDB.xg = { v = 1, cfg = { on = false, rcScope = "x" }, rc = { B = { [key(ns, OUT)] = {
            v = 1, at = ns.now(), items = { ["185"] = { r = { l = 1, s = COOK, b = "z", x = "" }, k = ns.now() + 9999 } } } } } }
        ns = login(saved)
        learn(ns, { cook(ns, 1), cook(ns, 2), OFF_LIST })
        ns.Framework.open("recipes")
        wow.advance(1.2)
        index = ns.Recipes.index()
        eq(ids(ns.Recipes.shownRows()), ids(ns.Recipes.rowsFor(index, ns.Recipes.pageSkills(index), "", nil, {})),
            "cached outside recipes are not shown while off")
        eq(#xsent(), 0, "nothing sent")
    end))

    test("GF-035-H off: the files never send chat text", function()
        for _, file in ipairs({ "XgRecipes.lua" }) do
            local f = assert(io.open(ADDON_DIR .. "/" .. file, "rb"))
            local src = f:read("*a"):gsub("%-%-[^\n]*", "")
            f:close()
            for _, name in ipairs({ "SendChatMessage", "ChatFrame_RemoveChannel", "SendAddonMessage" }) do
                ok(not src:find(name, 1, true), file .. " does not use " .. name)
            end
        end
        local list = table.concat(wow.TOC_FILES, ",")
        -- GF-039-A: later cross-guild files are appended after it (Everyone.lua).
        ok(list:find("RecipeListData.lua,XgRecipes.lua", 1, true), "XgRecipes.lua appended after RecipeListData.lua")
    end)

    ---------------------------------------------------------------------------
    -- The bitmap (§7.1, §14.8)
    ---------------------------------------------------------------------------

    test("GF-035-H bitmap: 6 bits a character, list places, IDs not on the list, round trip", function()
        local ns = login()
        local XR = ns.XgRecipes
        local item, extra = XR.encodeSkill(COOK, { cook(ns, 1), cook(ns, 2), cook(ns, 7), OFF_LIST, OFF_LIST + 5 })
        eq(extra, 2, "two not on the list")
        local lv, sk, bm, ex = item:match("^(%d+);(%d+);([^;]*);(.*)$")
        eq(tonumber(lv), ns.RecipeList.version, "lv")
        eq(tonumber(sk), COOK, "profession")
        eq(bm, "31", "places 1+2 = 3 in the first character, place 7 = 1 in the second")
        eq(ex, ns.Share.encodeIDs({ OFF_LIST, OFF_LIST + 5 }), "ID differences in base 36")
        ok(not item:find("[~%^%%,=|]"), "only ; between the fields, nothing the core splits on")
        local rec = XR.decodeItem(item)
        local got = XR.idsOf(rec)
        local want = { cook(ns, 1), cook(ns, 2), cook(ns, 7), OFF_LIST, OFF_LIST + 5 }
        table.sort(want)
        eq(table.concat(got, ","), table.concat(want, ","), "round trip")
        -- The whole list fits: every cooking recipe, 125 bits = 21 characters.
        local all = {}
        for i = 1, ns.RecipeList.size(COOK) do all[i] = cook(ns, i) end
        local full = XR.encodeSkill(COOK, all)
        eq(#full:match("^%d+;%d+;([^;]*);"), math.ceil(ns.RecipeList.size(COOK) / 6), "one character per 6 recipes")
        eq(#XR.idsOf(XR.decodeItem(full)), #all, "all back")
        eq(XR.decodeItem("1;999;3;"), nil, "an unknown profession: dropped")
        eq(XR.decodeItem("1;185;3!;"), nil, "a bad character: dropped")
        eq(XR.decodeItem("1;185;3;zz..1"), nil, "bad differences: dropped")
    end)

    test("GF-035-H bitmap: the sender's lv decides how many places are read (§14.8)", function()
        local ns = login()
        local XR, D = ns.XgRecipes, ns.RecipeListData
        local n = ns.RecipeList.size(COOK)
        -- A newer sender (lv 2) with a bit past my list: ignored, the rest read.
        local chars = {}
        for c = 1, math.ceil((n + 1) / 6) do chars[c] = "0" end
        local last = math.floor(n / 6) + 1
        chars[1] = "1"
        chars[last] = XR.ALPHA:sub(2 ^ (n % 6) + 1, 2 ^ (n % 6) + 1)
        local got = XR.idsOf({ l = 2, s = COOK, b = table.concat(chars), x = "" })
        eq(table.concat(got, ","), tostring(cook(ns, 1)), "place n+1 of a newer list is skipped")
        -- An older sender: only its own count of places.
        local oldN, oldLv, oldVer = D.n[1][COOK], D.lv, ns.RecipeList.version
        D.n[1][COOK] = 5
        D.lv, ns.RecipeList.version = 2, 2
        D.n[2] = { [COOK] = n }
        local okRun, err = pcall(function()
            local got2 = XR.idsOf({ l = 1, s = COOK, b = "1Z", x = "" }) -- place 1, and places 7+ (beyond 5)
            eq(table.concat(got2, ","), tostring(cook(ns, 1)), "an lv 1 bitmap: its first 5 places only")
        end)
        D.n[1][COOK], D.lv, ns.RecipeList.version, D.n[2] = oldN, oldLv, oldVer, nil
        if not okRun then error(err, 0) end
    end)

    ---------------------------------------------------------------------------
    -- Sending B (§7.1, §2.7)
    ---------------------------------------------------------------------------

    test("GF-035-H on: my B and the H summary; a new recipe within a second; recipes off = empty B", done(function()
        chanAPI()
        local ns = login()
        local XG, XR = ns.CrossGuild, ns.XgRecipes
        learn(ns, { cook(ns, 1), cook(ns, 2), OFF_LIST })
        connect(ns)
        local h = lastSent("H")
        ok(h.msg:find("185:3:", 1, true), "H carries profession:count:hash (" .. h.msg .. ")")
        wow.advance(5)
        local b = lastSent("B")
        ok(b, "B sent after connecting")
        ok(b.msg:find(bitem(ns, { cook(ns, 1), cook(ns, 2), OFF_LIST }), 1, true), "my cooking item (" .. b.msg .. ")")
        eq(b.chatType, "CHANNEL", "on the channel")
        -- Learnt one more (Recipes.scan stores it): B again within a second.
        local before = #xsent("B")
        learn(ns, { cook(ns, 1), cook(ns, 2), cook(ns, 3), OFF_LIST })
        XR.mineChanged()
        wow.advance(1)
        wow.advance(3)
        eq(#xsent("B"), before + 1, "a new B")
        ok(lastSent("B").msg:find(bitem(ns, { cook(ns, 1), cook(ns, 2), cook(ns, 3), OFF_LIST }), 1, true), "with it")
        -- Public recipes off: an empty B (withdrawal) and no summary in H.
        XG.set("recipes", false)
        wow.advance(4)
        ok(lastSent("B").msg:match("^X1~B~[0-9a-z]+~$"), "empty B (" .. lastSent("B").msg .. ")")
        XG.sendHello()
        wow.advance(2)
        ok(lastSent("H").msg:match("~$"), "H without the summary")
    end))

    test("GF-035-H Recipes.scan storing a new list sends B (switch on only)", done(function()
        chanAPI()
        local ns = login()
        local XR = ns.XgRecipes
        local calls = 0
        local real = XR.mineChanged
        XR.mineChanged = function() calls = calls + 1; return real() end
        learn(ns, { cook(ns, 1) })
        -- The scan's hook: the same call the scan makes after Share.ownRecord stored.
        local f = assert(io.open(ADDON_DIR .. "/Recipes.lua", "rb"))
        local src = f:read("*a"); f:close()
        ok(src:find('if r == "stored" and ns.XgRecipes then ns.XgRecipes.mineChanged() end', 1, true), "scan calls it")
        eq(real(), false, "off: nothing")
        eq(#xsent(), 0, "nothing sent")
    end))

    test("GF-035-H the B heartbeat grows with the channel: 15 min up to 450, 0.5 a second", done(function()
        chanAPI()
        local ns = login()
        local XG, XR = ns.CrossGuild, ns.XgRecipes
        learn(ns, { cook(ns, 1) })
        connect(ns)
        eq(XR.interval(), 900, "few people: 15 minutes")
        eq(XG.kinds.B.interval, 900, "what the core reads")
        local who = XG.store(true).who
        for i = 1, 50 do who["人" .. i] = { at = ns.now() } end
        eq(XR.interval(), 900, "50 people: 15 minutes")
        for i = 51, 999 do who["人" .. i] = { at = ns.now() } end
        eq(XR.interval(), 2000, "1000 people: 2000 s (0.5 a second)")
        for i = 1, 999 do who["人" .. i] = nil end
        -- The heartbeat: B again after 15 minutes.
        wow.advance(10)
        local n = #xsent("B")
        wow.advance(1000)
        ok(#xsent("B") > n, "heartbeat B")
    end))

    ---------------------------------------------------------------------------
    -- Receiving B, the page (§7.5, §7.6)
    ---------------------------------------------------------------------------

    test("GF-035-H receiving B: kept in db.xg.rc.B; 全部 adds outside crafters after the guild's", done(function()
        chanAPI()
        local ns = login()
        local XG, XR, R = ns.CrossGuild, ns.XgRecipes, ns.Recipes
        learn(ns, { cook(ns, 1) })
        connect(ns)
        hello(ns, OUT, "別的公會")
        sendB(ns, OUT, ns.Share.serverNow(), { bitem(ns, { cook(ns, 1), cook(ns, 2), OFF_LIST }) })
        local e = GreenFangToolkitDB.xg.rc.B[key(ns, OUT)]
        ok(e and e.items["185"], "stored under rc.B")
        eq(GreenFangToolkitDB.xg.got.B, nil, "not in got")
        ns.Framework.open("recipes")
        wow.advance(1.2)
        ok(R.scopeChoice and R.scopeChoice:IsShown(), "the scope choice shows")
        eq(XR.scope(), "a", "全部 by default")
        eq(R.scopeChoice:GetText(), "全部", "its text")
        ok(R.scopeLabel and R.scopeLabel:IsShown(), "0.16.58: named 來源")
        eq(R.scopeLabel:GetText(), "來源", "label text")
        local r1 = rowOf(ns, cook(ns, 1))
        ok(r1, "my recipe's row")
        eq(#r1.crafters, 2, "me and the outside crafter")
        ok(not r1.crafters[1].outside, "the guild first")
        ok(r1.crafters[2].outside, "then outside")
        eq(r1.crafters[2].name, "外人", "short name")
        ok(rowOf(ns, cook(ns, 2)), "a recipe only outside")
        ok(rowOf(ns, OFF_LIST), "a recipe not on the list")
        -- 只看外面: my own line goes; 只看公會: exactly the guild rows.
        R.scopeChoice.choose("x")
        eq(XR.scope(), "x", "saved")
        eq(GreenFangToolkitDB.xg.cfg.rcScope, "x", "in db.xg.cfg")
        r1 = rowOf(ns, cook(ns, 1))
        eq(#r1.crafters, 1, "only outside")
        ok(r1.crafters[1].outside, "outside")
        eq(r1.mine, true, "still mine (製作)")
        R.scopeChoice.choose("g")
        local index = R.index()
        eq(ids(R.shownRows()), ids(R.rowsFor(index, R.pageSkills(index), "", nil, {})), "只看公會 = the guild's rows")
        -- A crafter's name in 搜尋 finds his recipes.
        R.scopeChoice.choose("a")
        R.searchBox:SetText("外人")
        wow.advance(0.5)
        eq(#R.shownRows(), 3, "his three recipes")
        R.searchBox:SetText("")
        wow.advance(0.5)
        -- Switch off: the page is the guild's again and the choice hides.
        XG.setOn(false)
        R.refresh()
        ok(not R.scopeChoice:IsShown(), "hidden when off")
        ok(not R.scopeLabel:IsShown(), "its label too")
        eq(ids(R.shownRows()), ids(R.rowsFor(R.index(), R.pageSkills(R.index()), "", nil, {})), "guild rows")
    end))

    test("GF-035-H order of crafters: online, last heard, relayed; relayed marked", done(function()
        chanAPI()
        local ns = login()
        local XG, XR = ns.CrossGuild, ns.XgRecipes
        learn(ns, { cook(ns, 1) })
        connect(ns)
        local item = bitem(ns, { cook(ns, 1) })
        hello(ns, LONE, "")
        sendB(ns, LONE, ns.Share.serverNow(), { item })
        wow.advance(400) -- LONE not heard for 400 s: last heard
        hello(ns, OUT, "別的公會")
        sendB(ns, OUT, ns.Share.serverNow(), { item })
        from(RELAYER, "X1~R~" .. XG.esc(key(ns, "遠方-別的伺服器")) .. "~B~" .. b36(ns, ns.Share.serverNow()) .. "~" .. item)
        ns.Framework.open("recipes")
        wow.advance(1.2)
        local r = rowOf(ns, cook(ns, 1))
        local list = {}
        for _, m in ipairs(r.crafters) do list[#list + 1] = m.outside and m.name or "我" end
        eq(table.concat(list, ","), "我,外人,獨行俠,遠方", "guild, online, last heard, relayed")
        eq(r.crafters[2].online, true, "外人 online")
        eq(r.crafters[3].online, false, "獨行俠 last heard")
        ok(XR.sourceText(r.crafters[3]):find("最後聽到", 1, true), "最後聽到")
        eq(r.crafters[4].relayed, true, "relayed")
        eq(XR.sourceText(r.crafters[4]), "轉述（轉述者）", "轉述 and who")
    end))

    test("GF-035-H recipes off there: an empty B drops his copy here", done(function()
        chanAPI()
        local ns = login()
        local XR = ns.XgRecipes
        connect(ns)
        hello(ns, OUT, "別的公會")
        local v = ns.Share.serverNow()
        sendB(ns, OUT, v, { bitem(ns, { cook(ns, 2) }) })
        eq(#XR.outside()[COOK].recipes[cook(ns, 2)], 1, "known")
        wow.advance(11)
        from(OUT, "X1~B~" .. b36(ns, v + 11) .. "~")
        eq(XR.outside()[COOK], nil, "gone")
    end))

    ---------------------------------------------------------------------------
    -- G / g (§7.2)
    ---------------------------------------------------------------------------

    test("GF-035-H opening an outside crafter: G by whisper; his g fills names and services", done(function()
        chanAPI()
        local ns = login()
        local XG, XR, R = ns.CrossGuild, ns.XgRecipes, ns.Recipes
        learn(ns, { cook(ns, 1) })
        connect(ns)
        hello(ns, OUT, "別的公會")
        sendB(ns, OUT, ns.Share.serverNow(), { bitem(ns, { cook(ns, 1) }) })
        ns.Framework.open("recipes")
        wow.advance(1.2)
        R.select(rowOf(ns, cook(ns, 1)))
        local m = R.selection.data.crafters[2]
        ok(m.outside, "the outside crafter")
        R.pickCrafter(m, "LeftButton")
        eq(R.selection.pick, "x:" .. key(ns, OUT), "picked")
        wow.advance(4)
        local g = lastSent("G")
        ok(g, "G sent")
        eq(g.chatType, "WHISPER", "by whisper")
        ok(g.msg:find("^X1~G~@"), "to him")
        eq(select(2, XR.open(key(ns, OUT))), "wait", "not again within a minute")
        -- His answer: an extra recipe with its name, taking orders, a fee.
        local fields = { bitem(ns, { cook(ns, 1), OFF_LIST + 7 }), "s185:1:" .. b36(ns, 5000) .. ":0",
            b36(ns, OFF_LIST + 7) .. "=" .. XG.esc("秘製,烤肉") }
        from(OUT, XG.encode("g", { "@" .. XG.esc(XG.myKey()), fields[1], fields[2], fields[3] }), "WHISPER")
        local full = GreenFangToolkitDB.xg.rc.g[key(ns, OUT)]
        ok(full, "kept in rc.g")
        eq(full.names[OFF_LIST + 7], "秘製,烤肉", "the name")
        eq(full.svc.s[COOK].fee, 5000, "the fee")
        R.refresh()
        ok(rowOf(ns, OFF_LIST + 7), "the extra recipe is a row")
        eq(rowOf(ns, OFF_LIST + 7).name, "秘製,烤肉", "named by him")
        local om = rowOf(ns, cook(ns, 1)).crafters[2]
        eq(XR.isActive(om, COOK), true, "taking orders")
        ok(XR.memberLine(om, COOK, cook(ns, 1)):find("在線", 1, true), "online")
        -- An answer nobody asked for is dropped.
        from(LONE, XG.encode("g", { "@" .. XG.esc(XG.myKey()), fields[1], "", "" }), "WHISPER")
        eq(GreenFangToolkitDB.xg.rc.g[key(ns, LONE)], nil, "unasked g dropped")
    end))

    test("GF-035-H answering G: my whole list by whisper; once a minute; not with recipes off", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        learn(ns, { cook(ns, 1), OFF_LIST })
        connect(ns)
        hello(ns, OUT, "別的公會")
        from(OUT, XG.encode("G", { "@" .. XG.esc(XG.myKey()), "" }), "WHISPER")
        wow.advance(4)
        local g = xsent("g", "WHISPER")
        eq(#g, 1, "g by whisper")
        ok(g[1].msg:find(bitem(ns, { cook(ns, 1), OFF_LIST }), 1, true), "my item")
        ok(g[1].msg:find("s185:", 1, true), "my services")
        wow.advance(11)
        from(OUT, XG.encode("G", { "@" .. XG.esc(XG.myKey()), "" }), "WHISPER")
        wow.advance(2)
        eq(#xsent("g"), 1, "not twice in a minute")
        XG.set("recipes", false)
        wow.advance(60)
        from(OUT, XG.encode("G", { "@" .. XG.esc(XG.myKey()), "" }), "WHISPER")
        wow.advance(2)
        eq(#xsent("g"), 1, "recipes off: no answer")
    end))

    ---------------------------------------------------------------------------
    -- Y / Z (§7.3)
    ---------------------------------------------------------------------------

    test("GF-035-H who can make it: Y on choosing a recipe, 30 s apart, 60 s reuse; Z shows them", done(function()
        chanAPI()
        local ns = login()
        local XG, XR, R = ns.CrossGuild, ns.XgRecipes, ns.Recipes
        learn(ns, { cook(ns, 1), cook(ns, 2) })
        connect(ns)
        ns.Framework.open("recipes")
        wow.advance(1.2)
        R.select(rowOf(ns, cook(ns, 1)))
        wow.advance(4)
        local y = lastSent("Y")
        ok(y and y.msg:find("~" .. b36(ns, cook(ns, 1)) .. "~", 1, true), "Y for the recipe")
        R.select(rowOf(ns, cook(ns, 2)))
        wow.advance(4)
        eq(#xsent("Y"), 1, "not again within 30 s")
        eq(select(2, XR.ask(cook(ns, 2))), "wait", "wait")
        -- Someone else asked about recipe 3 lately: use those answers.
        hello(ns, OUT, "別的公會")
        from(LONE, XG.encode("Y", { "q1", b36(ns, cook(ns, 3)), "" }))
        wow.advance(30)
        eq(select(2, XR.ask(cook(ns, 3))), "reuse", "asked within 60 s by someone")
        from(OUT, XG.encode("Z", { XG.esc(key(ns, LONE)), "q1", b36(ns, cook(ns, 3)), "1", b36(ns, 3000) }))
        local list = XR.outside()[COOK].recipes[cook(ns, 3)]
        eq(#list, 1, "his answer counts for me too")
        eq(list[1].online, true, "just answered: online")
        eq(XR.feeOf(list[1], COOK, cook(ns, 3)), 3000, "his fee")
        eq(XR.isActive(list[1], COOK), true, "taking orders")
        wow.advance(31)
        eq(select(2, XR.ask(cook(ns, 3))), nil, "after 60 s: ask again")
        ok(lastSent("Y"), "Y")
    end))

    test("GF-035-H answering Y: Z after 1-5 s; not when 10 answered; not without the recipe", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        learn(ns, { cook(ns, 1) })
        connect(ns)
        hello(ns, OUT, "別的公會")
        from(OUT, XG.encode("Y", { "abc", b36(ns, cook(ns, 1)), "" }))
        wow.advance(8)
        local z = lastSent("Z")
        ok(z, "Z sent")
        eq(z.msg:find("X1~Z~" .. XG.esc(key(ns, OUT)) .. "~abc~", 1, true), 1, "asker, query (" .. z.msg .. ")")
        eq(z.chatType, "CHANNEL", "on the channel (the others count it)")
        wow.advance(11)
        from(OUT, XG.encode("Y", { "def", b36(ns, cook(ns, 2)), "" }))
        wow.advance(4)
        eq(#xsent("Z"), 1, "a recipe I do not have: no answer")
        -- Ten answers heard before my turn: I stay quiet.
        ns.CrossGuild.random = function(_, b) return b end -- wait the longest (5 s)
        wow.advance(11)
        from(OUT, XG.encode("Y", { "ghi", b36(ns, cook(ns, 1)), "" }))
        for i = 1, 10 do
            from("工匠" .. i .. "-別的伺服器", XG.encode("Z", { XG.esc(key(ns, OUT)), "ghi", b36(ns, cook(ns, 1)), "0", "" }))
        end
        wow.advance(8)
        eq(#xsent("Z"), 1, "ten answered: none from me")
    end))

    ---------------------------------------------------------------------------
    -- Buckets (§7.4)
    ---------------------------------------------------------------------------

    test("GF-035-H an empty cache asks the missing crafters' buckets, one a minute; U k for mine sends B", done(function()
        chanAPI()
        local ns = login()
        local XG, XR = ns.CrossGuild, ns.XgRecipes
        learn(ns, { cook(ns, 1) })
        connect(ns)
        -- Nobody said they have recipes: no U at all.
        wow.advance(40)
        eq(#xsent("U"), 0, "nobody missing: no U")
        -- A walk with two crafters heard (H with a recipe summary) but no B here.
        XR.resetSession()
        local A, B2 = "甲工匠-別的伺服器", nil
        for i = 1, 40 do
            local name = "乙工匠" .. i .. "-別的伺服器"
            if XG.bucketOf(key(ns, name)) ~= XG.bucketOf(key(ns, A)) then B2 = name; break end
        end
        from(A, XG.encode("H", { "1", "0.16.53", "", "", "185:3:abc" }))
        from(B2, XG.encode("H", { "1", "0.16.53", "", "", "164:9:def" }))
        local ka, kb = key(ns, A), key(ns, B2)
        eq(XR.startWalk(), true, "walk")
        wow.advance(31)
        local u = xsent("U")
        eq(#u, 1, "one U after waiting for the Q answers")
        local first = math.min(XG.bucketOf(ka), XG.bucketOf(kb))
        eq(u[1].msg, "X1~U~" .. first, "the lower missing bucket first")
        wow.advance(62)
        eq(#xsent("U"), 2, "the other a minute later")
        wow.advance(130)
        eq(#xsent("U"), 2, "each asked once")
        -- Someone asks my bucket: my B goes (the core does it for B).
        local before = #xsent("B")
        hello(ns, OUT, "別的公會")
        from(OUT, "X1~U~" .. XG.bucketOf(XG.myKey()))
        wow.advance(15)
        ok(#xsent("B") > before, "B for my bucket")
        -- Not walking when the cache has someone.
        XR.resetSession()
        sendB(ns, OUT, ns.Share.serverNow(), { bitem(ns, { cook(ns, 2) }) })
        eq(XR.startWalk(), false, "cache not empty: no walk")
    end))

    ---------------------------------------------------------------------------
    -- Ordering, the detail pane (§7.6), diagnostics (§14.8)
    ---------------------------------------------------------------------------

    test("GF-035-H 指定 and 發給所有會做的人: Orders.openNew when there, else the order window", done(function()
        chanAPI()
        local ns = login()
        local R, XR = ns.Recipes, ns.XgRecipes
        learn(ns, { cook(ns, 1) })
        connect(ns)
        hello(ns, OUT, "別的公會")
        sendB(ns, OUT, ns.Share.serverNow(), { bitem(ns, { cook(ns, 1), cook(ns, 2) }) })
        ns.Framework.open("recipes")
        wow.advance(1.2)
        R.select(rowOf(ns, cook(ns, 1)))
        local f = R.detail
        ok(f.xAll and f.xAll:IsShown(), "發給所有會做的人 shows")
        eq(f.xAll:GetText(), "發給所有會做的人（不指定）", "its words")
        ok(not f.crafters[R.DETAIL_CRAFTERS]:IsShown(), "in the last crafter line's place")
        ok(f.crafters[1].xPick:IsShown(), "指定 on a crafter line")
        ok(f.crafters[2].fee:GetText():find("在線", 1, true), "where his list is from")
        -- X3's Orders.openNew (not in this branch): a stand-in records the call.
        local got
        ns.Orders.openNew = function(o) got = o; return "opened" end
        wow.click(f.crafters[2].xPick)
        eq(got and got.cf, key(ns, OUT), "designated to him")
        eq(got.scope, "x", "across guilds")
        eq(got.rc, cook(ns, 1), "the recipe")
        eq(got.sk, COOK, "the profession")
        got = nil
        wow.click(f.xAll)
        eq(got and got.cf, nil, "to everyone who can make it")
        eq(got.scope, "x", "across guilds")
        -- Without openNew: the existing order window (not designated outside).
        ns.Orders.openNew = nil
        local opened
        local real = ns.OrdersUI.openOrder
        ns.OrdersUI.openOrder = function(o) opened = o; return "draft" end
        R.select(rowOf(ns, cook(ns, 2)))
        R.orderFromDetail()
        ok(opened and opened.recipe == cook(ns, 2), "fallback: the order window")
        eq(#opened.crafters, 0, "no guild crafter; nobody designated")
        ns.OrdersUI.openOrder = real
        -- Switch off: the pane as before.
        ns.CrossGuild.setOn(false)
        R.refresh()
        R.select(R.shownRows()[1])
        ok(not f.xAll:IsShown(), "hidden")
        ok(not f.crafters[1].xPick:IsShown(), "指定 hidden")
    end))

    test("GF-035-H diagnostics: 配方清單 v1：清單上 ○ 個、清單外 ○ 個（names）", function()
        local ns = login()
        learn(ns, { cook(ns, 1), cook(ns, 2), OFF_LIST })
        local t = ns.XgRecipes.diagText()
        ok(t:find("^配方清單 v1：清單上 2 個、清單外 1 個（"), t)
        ok(ns.Diag.shareText():find("配方清單 v1", 1, true), "in 同步與診斷")
    end)
end
