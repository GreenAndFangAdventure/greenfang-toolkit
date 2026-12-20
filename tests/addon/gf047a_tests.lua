-- GF-047-A (0.16.61 in game): a member was listed as able to make a recipe
-- he says he never learned. Two faults found by reading Blizzard's Forever
-- code: an NPC's crafting window counted as my own (Blizzard's
-- Professions.InLocalCraftingMode excludes it), and a recipe once in my list
-- never left it, even when the game said learned = false. Plus the lines in
-- 同步與診斷. Offline only; docs/research/GF-047-A_notes.md has what is left.

return function(T)
    local test, eq, ok, wow, shareLogin = T.test, T.eq, T.ok, T.wow, T.shareLogin
    local A, B = "0000-0000000A", "0000-0000000B"

    local function window(extra)
        local ts = { skillLine = 165, recipes = { [2149] = true, [2152] = true, [2153] = false } }
        for k, v in pairs(extra or {}) do ts[k] = v end
        return ts
    end
    local function shared(ns, g)
        local r = ns.Share.get(A, g or "R165")
        return r and table.concat(ns.Share.decodeValue(g or "R165", r.v), ",") or nil
    end
    local function save(ns, ids) ns.Share.ownRecord("R165", ns.Share.encodeValue("R165", ids)) end
    local function has(text, part) ok(text:find(part, 1, true), "「" .. part .. "」 in: " .. text) end
    local function hasNot(text, part) ok(not text:find(part, 1, true), "no 「" .. part .. "」 in: " .. text) end

    test("GF-047-A an NPC's crafting window is not mine: nothing read, nothing added", function()
        local ns = shareLogin({ tradeSkill = window({ npc = true }) })
        wow.fire("TRADE_SKILL_SHOW")
        wow.advance(10)
        eq(shared(ns), nil, "nothing stored")
        eq(ns.Recipes.scan(), "not-own", "scan says why")
        ns = shareLogin({ tradeSkill = window() })
        wow.fire("TRADE_SKILL_SHOW")
        wow.state.tradeSkill.npc = true
        wow.state.tradeSkill.recipes = { [2149] = true, [2152] = true, [2153] = true, [2160] = true }
        wow.fire("TRADE_SKILL_LIST_UPDATE")
        wow.advance(10)
        eq(shared(ns), "2149,2152", "my own list is untouched")
    end)

    test("GF-047-A while the game switches windows nothing is read; read once it is done", function()
        local ns = shareLogin({ tradeSkill = window({ changing = true }) })
        wow.fire("TRADE_SKILL_SHOW")
        eq(shared(ns), nil, "not while it changes")
        wow.state.tradeSkill.changing = false
        wow.advance(3)
        eq(shared(ns), "2149,2152", "the later read has it")
    end)

    test("GF-047-A a recipe the game says I have not learned leaves my list after 5 s of my own window", function()
        local ns = shareLogin({ tradeSkill = window() })
        save(ns, { 2149, 2152, 2153 })
        wow.advance(60)
        wow.state.sent = {}
        wow.fire("TRADE_SKILL_SHOW")
        eq(shared(ns), "2149,2152,2153", "not at the first read (the list may still be loading)")
        wow.advance(6)
        eq(shared(ns), "2149,2152", "gone")
        wow.advance(60)
        local n = 0
        for _, m in ipairs(wow.state.sent) do
            local text = type(m) == "table" and (m.text or m.msg or m[2]) or m
            if tostring(text):find("~R165~", 1, true) then n = n + 1 end
        end
        ok(n >= 1, "the corrected list goes to the guild")
        ok(not ns.Diag.shareText():find("專業視窗有篩選", 1, true), "not called a filter")
    end)

    test("GF-047-A a half-loaded list removes nothing; learning it again brings it back", function()
        local ns = shareLogin({ tradeSkill = window({ recipes = { [2149] = true, [2152] = false, [2153] = false } }) })
        save(ns, { 2149, 2152 })
        wow.fire("TRADE_SKILL_SHOW")
        wow.advance(1)
        wow.state.tradeSkill.recipes[2152] = true
        wow.advance(10)
        eq(shared(ns), "2149,2152", "kept")
        -- Two short looks far apart do not add up.
        wow.state.tradeSkill.recipes[2152] = false
        ns.Recipes.scan()
        wow.advance(600)
        ns.Recipes.scan()
        eq(shared(ns), "2149,2152", "still kept: each look starts over")
        wow.fire("TRADE_SKILL_SHOW")
        wow.advance(6)
        eq(shared(ns), "2149", "removed after a full look")
        wow.state.tradeSkill.recipes[2152] = true
        wow.fire("TRADE_SKILL_LIST_UPDATE")
        eq(shared(ns), "2149,2152", "back at once when the game says learned")
        hasNot(ns.Recipes.readText(), "這次登入拿掉")
    end)

    test("GF-047-A a recipe the window does not list stays (a filter may hide it)", function()
        local ns = shareLogin({ tradeSkill = window() })
        save(ns, { 2149, 2152, 2160 })
        wow.fire("TRADE_SKILL_SHOW")
        wow.advance(10)
        eq(shared(ns), "2149,2152,2160", "kept")
        has(ns.Recipes.readText(), "視窗沒列出 1 筆")
        has(ns.Diag.shareText(), "專業視窗有篩選，配方沒有更新：製皮")
    end)

    test("GF-047-A the members' side: the shorter list replaces the longer one", function()
        local ns = shareLogin()
        local now = ns.Share.serverNow()
        for i, ids in ipairs({ { 2149, 2153 }, { 2149 } }) do
            local v = ns.Share.encodeValue("R165", ids)
            ns.Share.offer(B, "R165", now - 100 + i, ns.Share.hash(v), v, true, B)
        end
        eq(table.concat(ns.Share.decoded(B, "R165"), ","), "2149", "2153 is gone")
    end)

    test("GF-047-A 同步與診斷: asks for the window, then counts, names and what was removed", function()
        local ns = shareLogin({ tradeSkill = window() })
        save(ns, { 2149, 2152, 2153 })
        local text = ns.Recipes.readText()
        has(text, "製皮：請先打開專業視窗")
        wow.fire("TRADE_SKILL_SHOW")
        text = ns.Recipes.readText()
        has(text, "自己的專業視窗")
        has(text, "遊戲列出 3 筆，學過 2 筆")
        has(text, "我分享 3 筆")
        has(text, "遊戲說沒學過 1 筆：" .. ns.Recipes.name(2153))
        wow.advance(6)
        text = ns.Recipes.readText()
        has(text, "我分享 2 筆")
        has(text, "遊戲說沒學過 0 筆")
        has(text, "這次登入拿掉 1 筆：" .. ns.Recipes.name(2153))
        local found
        for _, sec in ipairs(ns.Diag.sections()) do
            if type(sec.title) == "string" and sec.title:find("我分享的配方", 1, true) then found = sec.text() end
        end
        eq(found, ns.Recipes.readText(), "the section shows it")
    end)

    test("GF-047-A 同步與診斷: at most five names and the total", function()
        local recipes, ids = { [2149] = true }, { 2149 }
        for id = 3001, 3008 do recipes[id] = false; ids[#ids + 1] = id end
        local ns = shareLogin({ tradeSkill = window({ recipes = recipes }) })
        save(ns, ids)
        wow.fire("TRADE_SKILL_SHOW")
        local text = ns.Recipes.readText()
        has(text, "遊戲說沒學過 8 筆：")
        has(text, ns.Recipes.name(3005) .. " 等")
        hasNot(text, ns.Recipes.name(3006))
    end)

    test("GF-047-A 同步與診斷: says whose window was open when it is not mine", function()
        for key, word in pairs({ linked = "別人連結的專業", guild = "公會的專業", guildMember = "會友的專業", npc = "NPC 的專業" }) do
            local ns = shareLogin({ tradeSkill = window({ [key] = true }) })
            wow.fire("TRADE_SKILL_SHOW")
            has(ns.Recipes.readText(), word .. "，沒有讀進來")
        end
    end)
end
