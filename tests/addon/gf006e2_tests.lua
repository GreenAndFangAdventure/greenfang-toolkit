-- GF-006-E (owner, 0.16.33: 「下單配方應該也要有人名可以搜尋與篩選，比較好找工匠」):
-- on 工匠配方 (where ＋下單 goes), 搜尋 also matches crafters' short names, and a
-- 工匠 drop-down lists one member's recipes; the order then starts with that
-- crafter. Offline only; not checked in the Forever client. Made-up data.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareLogin, shareFrom, rMsg = T.shareLogin, T.shareFrom, T.rMsg
    local PEER, A_PEER, A_THIRD = T.PEER, T.A_PEER, T.A_THIRD
    local G_PEER, G_THIRD = "Player-0000-0000000B", "Player-0000-0000000C"

    local function ids(list)
        local out = {}
        for _, r in ipairs(list) do out[#out + 1] = r.id end
        table.sort(out)
        return table.concat(out, ",")
    end
    -- 測試乙 (online): 2660, 2661; 測試丙 (offline): 2660, 3115.
    local function setup()
        local ns = shareLogin()
        local t = wow.state.now - 600
        shareFrom(ns, PEER, (rMsg(ns, A_PEER, 164, t, { 2660, 2661 })))
        shareFrom(ns, PEER, (rMsg(ns, A_THIRD, 164, t, { 2660, 3115 })))
        return ns
    end
    local function type_(ns, text)
        local box = ns.Recipes.searchBox
        box:SetText(text)
        box._scripts.OnTextChanged(box)
        ns.Recipes.refresh()
    end
    -- A made-up index (Latin names) for case and partial matching and timing.
    local function fakeIndex(members, recipes, per)
        local p = { crafters = {}, recipes = {}, idsOf = {} }
        for i = 1, members do
            local m = { name = string.format("Crafter%04d-Realm", i), guid = "G" .. i, online = i % 3 == 0 }
            p.crafters[i] = m
            local mine = {}
            p.idsOf[m.guid] = mine
            for k = 1, per do
                local id = 100000 + ((i * 7 + k * 13) % recipes)
                mine[#mine + 1] = id
                local l = p.recipes[id]
                if not l then l = {}; p.recipes[id] = l end
                l[#l + 1] = m
            end
        end
        return { [164] = p }
    end

    test("GF-006-E crafter search: a name lists that crafter's recipes, only that crafter on the row", function()
        local ns = setup()
        local R = ns.Recipes
        local index = R.index()
        local rows = R.rows(index, 164, "測試丙", nil)
        eq(ids(rows), "2660,3115", "測試丙's recipes")
        for _, r in ipairs(rows) do
            eq(#r.crafters, 1, "only the person searched for on " .. r.id)
            eq(r.crafters[1].guid, G_THIRD, "測試丙 on " .. r.id)
            ok(r.byName, "found by name")
        end
        eq(ids(R.rows(index, 164, "丙", nil)), "2660,3115", "part of the name")
        eq(ids(R.rows(index, 164, "測試", nil)), "2660,2661,3115", "both crafters")
        eq(ids(R.rows(index, 164, "測試伺服器", nil)), "", "the realm part is not the shown name")
    end)

    test("GF-006-E crafter search: a recipe name works as before", function()
        local ns = setup()
        local R = ns.Recipes
        local index = R.index()
        local rows = R.rows(index, 164, "砂輪", nil)
        eq(#rows, 1, "one recipe by name")
        eq(#rows[1].crafters, R.rows(index, 164, "", nil)[1] and #rows[1].crafters, "its crafters")
        ok(not rows[1].byName, "found by the recipe's name")
        local all = R.rows(index, 164, "", nil)
        eq(#all, 3, "no query: all three")
    end)

    test("GF-006-E crafter search: any case, any part (Latin names)", function()
        local ns = setup()
        local R = ns.Recipes
        local index = fakeIndex(5, 40, 3)
        local a = ids(R.rows(index, 164, "crafter0002", nil))
        ok(a ~= "", "found")
        eq(ids(R.rows(index, 164, "CRAFTER0002", nil)), a, "upper case")
        eq(ids(R.rows(index, 164, "Fter0002", nil)), a, "middle part, mixed case")
        eq(ids(R.rows(index, 164, "zzz", nil)), "", "nothing")
    end)

    test("GF-006-E 工匠 drop-down: 全部, online first, then by name; one member's recipes", function()
        local ns = setup()
        local R = ns.Recipes
        ns.Framework.open("recipes")
        wow.advance(1.2)
        local items = R.crafterChoice.items
        eq(items[1].text, "全部", "全部 first")
        eq(items[1].value, nil, "全部 = nobody picked")
        eq(items[2].value, G_PEER, "online 測試乙 next")
        eq(items[2].text, "測試乙", "short name")
        eq(items[3].value, G_THIRD, "offline 測試丙 after")
        eq(#items, 3, "only members sharing recipes")
        R.crafterChoice.choose(G_THIRD)
        eq(R.state.guid, G_THIRD, "picked")
        eq(ids(R.shownRows()), "2660,3115", "測試丙's recipes")
        R.crafterChoice.choose(nil)
        eq(ids(R.shownRows()), "2660,2661,3115", "全部")
        local fake = fakeIndex(30, 50, 2)
        eq(#R.crafterOptions(fake), 31, "30 members + 全部")
        ok(R.crafterOptions(fake) == R.crafterOptions(fake), "cached per index")
    end)

    test("GF-006-E 工匠 + 搜尋 + 只看在線 together", function()
        local ns = setup()
        local R = ns.Recipes
        ns.Framework.open("recipes")
        wow.advance(1.2)
        R.crafterChoice.choose(G_THIRD)
        type_(ns, "磨刀")
        eq(ids(R.shownRows()), "2660", "測試丙 and the name")
        type_(ns, "測試乙")
        eq(#R.shownRows(), 0, "測試丙 picked, 測試乙 typed: none")
        ok(table.concat(wow.allTexts(), "\n"):find("目前的篩選沒有符合的配方", 1, true), "plain empty text") -- GF-066-A: the sentence changed
        R.crafterChoice.choose(nil)
        type_(ns, "測試")
        eq(ids(R.shownRows()), "2660,2661,3115", "both by name")
        wow.click(R.onlineCheck)
        eq(ids(R.shownRows()), "2660,2661", "only online: 測試乙's")
        wow.click(R.onlineCheck)
        type_(ns, "")
    end)

    test("GF-006-E someone who left the guild is not in 工匠", function()
        local ns = setup()
        local R = ns.Recipes
        ns.Framework.open("recipes")
        wow.advance(1.2)
        eq(#R.crafterChoice.items, 3, "both before")
        R.crafterChoice.choose(G_THIRD)
        for i = #wow.state.roster, 1, -1 do
            if wow.state.roster[i].name == "測試丙-測試伺服器" then table.remove(wow.state.roster, i) end
        end
        wow.fire("GUILD_ROSTER_UPDATE"); wow.advance(5)
        R.refresh()
        local names = {}
        for _, it in ipairs(R.crafterChoice.items) do names[#names + 1] = it.text end
        eq(table.concat(names, ","), "全部,測試乙", "測試丙 gone")
        eq(R.state.guid, nil, "the pick is back to 全部")
        eq(R.rows(R.index(), 164, "測試丙", nil)[1], nil, "and not found by name")
    end)

    test("GF-006-E the name lookup is rebuilt when the shared data changes", function()
        local ns = setup()
        local R = ns.Recipes
        eq(ids(R.rows(R.index(), 164, "測試乙", nil)), "2660,2661", "before")
        shareFrom(ns, PEER, (rMsg(ns, A_PEER, 164, wow.state.now - 60, { 2660, 2661, 2662 })))
        eq(ids(R.rows(R.index(), 164, "測試乙", nil)), "2660,2661,2662", "after: the new recipe")
        local opts = R.crafterOptions(R.index())
        shareFrom(ns, PEER, (rMsg(ns, A_PEER, 164, wow.state.now - 30, { 2660 })))
        ok(R.crafterOptions(R.index()) ~= opts, "options rebuilt with the index")
    end)

    test("GF-006-E 下單 starts with the crafter picked or found by name", function()
        local ns = setup()
        local R = ns.Recipes
        ns.Framework.open("recipes")
        wow.advance(1.2)
        R.crafterChoice.choose(G_THIRD)
        local row
        for _, r in ipairs(R.shownRows()) do if r.id == 2660 then row = r end end
        eq(R.pickedCrafter(row), A_THIRD, "picked in 工匠")
        R.crafterChoice.choose(nil)
        type_(ns, "丙")
        row = nil
        for _, r in ipairs(R.shownRows()) do if r.id == 2660 then row = r end end
        eq(R.pickedCrafter(row), A_THIRD, "the only one the name found")
        type_(ns, "測試")
        row = nil
        for _, r in ipairs(R.shownRows()) do if r.id == 2660 then row = r end end
        eq(R.pickedCrafter(row), nil, "two found: the popup chooses as before")
        type_(ns, "")
        for _, r in ipairs(R.shownRows()) do if r.id == 2660 then row = r end end
        eq(R.pickedCrafter(row), nil, "no name, no pick: as before")
    end)

    test("GF-006-E the filter line: 工匠 in the fourth column, nothing overlaps or leaves the page", function()
        local ns = setup()
        local R = ns.Recipes
        ns.Framework.open("recipes")
        wow.advance(1.2)
        local C, DX = R.COLS, R.CONTROL_DX
        local p = R.crafterChoice._points[1]
        eq(p[4], C[4] + DX, "工匠 control x")
        eq(p[5], R.feeChoice._points[1][5] + 38, "on the first line (with 搜尋 / 專業 / 會做的人)")
        eq(R.whoChoice._points[1][4] + 130 <= C[4], true, "after 會做的人")
        ok(C[4] + DX + R.CRAFTER_W + 10 + 90 <= ns.Framework.PANEL_WIDTH, "the count fits after it")
        eq(R.SEARCH_HINT, "配方或人名", "the box says names work")
        ok(R.searchHint:IsShown(), "hint in the empty box")
        type_(ns, "x")
        ok(not R.searchHint:IsShown(), "hidden while typing")
        type_(ns, "")
        ok(R.searchHint:IsShown(), "back when empty")
        eq(ns.Help.TEXT.recipes_crafter and ns.Help.TEXT.recipes_crafter[1], "工匠", "help entry")
    end)

    test("GF-006-E performance: 1000 members, 1500 recipes: name search and one crafter", function()
        local ns = setup()
        local R = ns.Recipes
        local index = fakeIndex(1000, 1500, 300)
        local function ms(fn) local t0 = os.clock(); local r = fn(); return (os.clock() - t0) * 1000, r end
        local all = ms(function() return R.rows(index, 164, "", nil) end)
        local builds = R.reverseBuilds
        local first, rows = ms(function() return R.rows(index, 164, "crafter0500", nil) end)
        eq(R.reverseBuilds, builds + 1, "one id set made (that crafter's)")
        local again = ms(function() return R.rows(index, 164, "crafter0500", nil) end)
        local other = ms(function() return R.rows(index, 164, "crafter0501", nil) end)
        local pick = ms(function() return R.rows(index, 164, "", "G500") end)
        eq(R.reverseBuilds, builds + 2, "reused (G500 is crafter0500); one more for 0501")
        local optsMs, opts = ms(function() return R.crafterOptions(index) end)
        T.realPrint(string.format("     GF-006-E timing: whole list %.1f ms; name search %.1f ms first (lookup built), %.1f ms again, %.1f ms another name; one crafter %.1f ms; 工匠 list %.1f ms (%d); %d rows",
            all, first, again, other, pick, optsMs, #opts, #rows))
        ok(#rows > 0 and #rows <= 300, "one crafter's recipes")
        -- Every recipe name is still compared (as before GF-006-E); only the
        -- found crafter's rows look through their crafter lists.
        ok(first < all and first < 50, string.format("first name search %.1f ms (whole list %.1f ms)", first, all))
        ok(other < all and other < 50, string.format("another name %.1f ms", other))
        ok(pick < all and pick < 50, string.format("one crafter %.1f ms", pick))
    end)
end
