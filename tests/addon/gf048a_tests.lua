-- GF-048-A (owner 2026-12-21: 「訂單最愛設定可開線進行」): 「加入最愛」/「移出最愛」 in
-- the right-click menu of every 工匠配方 row, without choosing the row first.
-- Offline only (made-up members, recipes and channel); nothing was checked in
-- the Forever client: docs/research/GF-048-A_notes.md lists the steps.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareLogin, shareFrom, rMsg = T.shareLogin, T.shareFrom, T.rMsg
    local PEER, A_PEER = T.PEER, T.A_PEER
    local BS, COOK = 164, 185
    local ADD, REMOVE = "加入最愛", "移出最愛"

    -- 測試乙 (online) makes 2660, 2661 and 2662.
    local function setup()
        local ns = shareLogin()
        shareFrom(ns, PEER, (rMsg(ns, A_PEER, BS, wow.state.now - 600, { 2660, 2661, 2662 })))
        ns.Recipes.show(nil, BS)
        wow.advance(1.2)
        ns.Recipes.refresh()
        return ns
    end
    -- The drawn row of a recipe (scrolled to it first: a long list draws a part).
    local function frameOf(ns, id)
        local R = ns.Recipes
        for i, d in ipairs(R.shownRows()) do
            if d.id == id then R.scrollFrame():SetVerticalScroll((i - 1) * ns.PAGE_ROW); R.layoutRows(); break end
        end
        for _, r in ipairs(R.rowFrames()) do if r:IsShown() and r.data and r.data.id == id then return r end end
    end
    local function inList(ns, id)
        for _, d in ipairs(ns.Recipes.shownRows()) do if d.id == id then return d end end
    end
    local function menuOf(ns)
        local menu, out = _G[ns.Framework.MENU_NAME], {}
        if not (menu and menu:IsShown()) then return out, "" end
        local texts = {}
        for _, b in ipairs(menu.items) do
            if b:IsShown() then out[b:GetText()] = b; texts[#texts + 1] = b:GetText() end
        end
        return out, table.concat(texts, "|")
    end
    local function rightClick(ns, id)
        local row = frameOf(ns, id)
        ok(row, "a row for " .. id)
        wow.click(row, "RightButton")
        return menuOf(ns)
    end
    local function starred(row) return row.name:GetText():find("RaidTargetingIcon_1", 1, true) ~= nil end

    test("GF-048-A right-click: 加入最愛 then 移出最愛, at once, nothing chosen; the other items as before", function()
        local ns = setup()
        local R = ns.Recipes
        local sent = #wow.state.sent
        local before = {}
        for i, d in ipairs(R.shownRows()) do before[i] = d.id end
        local items, text = rightClick(ns, 2662)
        eq(text, "下單|" .. ADD .. "|密語 測試乙", "下單 first, 最愛 before the whispers")
        wow.click(items[ADD])
        eq(R.isFav(2662), true, "starred")
        eq(R.shownRows()[1].id, 2662, "drawn again: starred first")
        ok(starred(frameOf(ns, 2662)), "a star before its name")
        eq(R.selection.id, nil, "no row was chosen")
        ok(R.favClear:IsShown(), "清除最愛 shown")
        ok(select(2, menuOf(ns)) == "", "the menu closed")
        items, text = rightClick(ns, 2662)
        eq(text, "下單|" .. REMOVE .. "|密語 測試乙", "now 移出最愛")
        wow.click(items[REMOVE])
        eq(R.isFav(2662), false, "taken back")
        ok(not starred(frameOf(ns, 2662)), "no star left on the row")
        ok(not R.favClear:IsShown(), "nothing starred: no 清除最愛")
        for i, d in ipairs(R.shownRows()) do eq(d.id, before[i], "the old order, place " .. i) end
        items = rightClick(ns, 2662)
        ok(items[ADD], "and it can be added again")
        eq(#wow.state.sent, sent, "nothing sent")
    end)

    test("GF-048-A the pane's star follows the menu; the menu does what it says when the star changed meanwhile", function()
        local ns = setup()
        local R = ns.Recipes
        wow.click(frameOf(ns, 2661))
        eq(R.selection.id, 2661, "chosen")
        eq(R.detail.fav.stars, 0, "grey star")
        wow.click((rightClick(ns, 2661))[ADD])
        eq(R.detail.fav.stars, 1, "lit by the menu")
        eq(R.selection.id, 2661, "still chosen")
        local items = rightClick(ns, 2661)
        wow.click(R.detail.fav) -- off by the pane while the menu says 移出最愛
        eq(R.isFav(2661), false, "off")
        wow.click(items[REMOVE])
        eq(R.isFav(2661), false, "移出最愛 never adds")
        eq(R.detail.fav.stars, 0, "grey again")
        -- Another row's menu leaves the chosen one alone.
        wow.click((rightClick(ns, 2660))[ADD])
        eq(R.selection.id, 2661, "the chosen row stays")
        eq(R.detail.fav.stars, 0, "its star too")
    end)

    test("GF-048-A 只看最愛 on: 移出最愛 takes the row (chosen or not) away without an error; 清除最愛 and 復原", function()
        local ns = setup()
        local R = ns.Recipes
        wow.click((rightClick(ns, 2660))[ADD])
        wow.click((rightClick(ns, 2661))[ADD])
        wow.click(R.favCheck)
        eq(#R.shownRows(), 2, "the two starred")
        wow.click(frameOf(ns, 2661))
        wow.click((rightClick(ns, 2660))[REMOVE])
        eq(#R.shownRows(), 1, "gone")
        eq(R.selection.id, 2661, "the chosen one stays")
        wow.click((rightClick(ns, 2661))[REMOVE])
        eq(#R.shownRows(), 0, "empty")
        eq(R.selection.id, nil, "the chosen row went: nothing chosen")
        for _, r in ipairs(R.rowFrames()) do ok(not r:IsShown(), "no row left drawn") end
        ok(not R.favClear:IsShown(), "no 清除最愛")
        wow.click(R.favCheck)
        eq(#R.shownRows(), 3, "all back with the box off")
        -- 清除最愛 / 復原 with a star from the menu.
        wow.click((rightClick(ns, 2660))[ADD])
        wow.click(R.favClear)
        eq(R.isFav(2660), false, "cleared")
        ok((rightClick(ns, 2660))[ADD], "the menu says 加入最愛 again")
        ns.Framework.closeMenu()
        wow.click(R.favClear)
        eq(R.isFav(2660), true, "復原")
        ok((rightClick(ns, 2660))[REMOVE], "and 移出最愛")
    end)

    test("GF-048-A a recipe nobody shares and a class service: the menu opens with 最愛", function()
        local ns = setup()
        local R, CS = ns.Recipes, ns.ClassServices
        R.show(nil)
        R.skillChoice.selected = nil
        R.allChoice.choose("all")
        local nobody, service
        for _, d in ipairs(R.shownRows()) do
            if d.unclaimed and not CS.isService(d.id) then nobody = nobody or d.id end
            if d.unclaimed and d.id == CS.ID_BASE + 698 then service = d.id end
        end
        ok(nobody and service, "both kinds are in the list")
        for _, id in ipairs({ nobody, service }) do
            local items = rightClick(ns, id)
            ok(items[ADD], id .. ": 加入最愛")
            wow.click(items[ADD])
            eq(R.isFav(id), true, id .. ": starred")
            ok(starred(frameOf(ns, id)), id .. ": the star shows")
            items = rightClick(ns, id)
            wow.click(items[REMOVE])
            eq(R.isFav(id), false, id .. ": taken back")
            ok(not starred(frameOf(ns, id)), id .. ": no star left")
        end
        eq(R.click({ data = nil }, "RightButton"), "none", "no row data: nothing")
        eq(R.favItem(nil), nil, "no data: no item")
    end)

    test("GF-048-A 只看外面: a recipe only someone outside the guild makes", function()
        local ids, nextId = {}, 5
        JoinTemporaryChannel = function(name) ids[name:lower()] = nextId; nextId = nextId + 1 end
        LeaveChannelByName = function(name) ids[tostring(name):lower()] = nil end
        GetChannelName = function(name) local id = ids[tostring(name):lower()]; if id then return id, name end return 0, nil end
        GetChannelList = function()
            local r = {}
            for n, id in pairs(ids) do r[#r + 1] = id; r[#r + 1] = n; r[#r + 1] = false end
            return unpack(r)
        end
        local okRun, err = pcall(function()
            wow.reset()
            local ns = wow.login(ADDON_DIR)
            local XG, R, OUT = ns.CrossGuild, ns.Recipes, "外人-別的伺服器"
            XG.random = function(a) return a end
            local function from(sender, text) wow.fire("CHAT_MSG_ADDON", "GFTKX", text, "CHANNEL", sender) end
            XG.setOn(true)
            wow.advance(30)
            local hello
            for _, m in ipairs(wow.state.sent) do if m.prefix == "GFTKX" and m.msg:find("^X1~H~") then hello = m.msg end end
            from("測試甲-測試伺服器", hello)
            wow.advance(3)
            from(OUT, XG.encode("H", { "1", "0.16.53", XG.esc("別的公會"), "", "" }))
            local id = ns.RecipeList.idAt(COOK, 2)
            from(OUT, "X1~B~" .. ns.Share.b36(ns.Share.serverNow()) .. "~" .. (ns.XgRecipes.encodeSkill(COOK, { id })))
            ns.Framework.open("recipes")
            wow.advance(1.2)
            R.scopeChoice.choose("x")
            local d = inList(ns, id)
            ok(d and d.crafters[1].outside, "an outside row")
            local n = #wow.state.sent
            wow.click((rightClick(ns, id))[ADD])
            eq(R.isFav(id), true, "starred")
            ok(starred(frameOf(ns, id)), "the star shows")
            wow.click((rightClick(ns, id))[REMOVE])
            eq(R.isFav(id), false, "taken back")
            eq(#wow.state.sent, n, "nothing sent")
            XG.setOn(false)
        end)
        JoinTemporaryChannel, LeaveChannelByName, GetChannelName, GetChannelList = nil, nil, nil, nil
        if not okRun then error(err, 0) end
    end)

    test("GF-048-A 說明: the list and 只看最愛 name the right-click, one or two sentences", function()
        local ns = setup()
        for _, k in ipairs({ "recipes_list", "recipes_favOnly" }) do
            local t = ns.Help.TEXT[k][2]
            ok(t:find("按右鍵", 1, true), k .. ": 按右鍵")
            local _, stops = t:gsub("。", "")
            ok(stops >= 1 and stops <= 2, k .. ": one or two sentences")
        end
    end)
end
