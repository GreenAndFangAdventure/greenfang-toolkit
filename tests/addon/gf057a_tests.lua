-- GF-057-A 配方正確性 (D-037 ①, before CurseForge). The owner's save
-- (2026-12-27) had a member with enchanting 12/75 sharing 132 enchanting
-- recipes (up to 附魔武器 - 十字軍): a window that was not his was read as
-- his own. Two more guards in Recipes.windowKind (a closed window; a window
-- whose skill level is not mine / a profession I do not have), and the
-- material cache now follows the game when it changes a recipe (SAF-T標籤
-- 1266893 kept 亞麻披風 after the client changed it to 亞麻布). Offline only;
-- docs/research/GF-057-A_recipe-correctness.md (private repo) has the rest.

return function(T)
    local test, eq, ok, wow, shareLogin = T.test, T.eq, T.ok, T.wow, T.shareLogin
    local A = "0000-0000000A"

    -- The default test character: 製皮 151/225, 剝皮, 釣魚, 烹飪 60.
    local function window(extra)
        local ts = { skillLine = 165, recipes = { [2149] = true, [2152] = true, [2153] = false } }
        for k, v in pairs(extra or {}) do ts[k] = v end
        return ts
    end
    local function shared(ns, g)
        local r = ns.Share.get(A, g or "R165")
        return r and table.concat(ns.Share.decodeValue(g or "R165", r.v), ",") or nil
    end
    local function has(text, part) ok(text:find(part, 1, true), "「" .. part .. "」 in: " .. text) end

    test("GF-057-A a window at someone else's skill level is not read, even when no flag says so", function()
        -- A linked leatherworker at 300 whose flags the client did not set.
        local ns = shareLogin({ tradeSkill = window({ skillLevel = 300,
            recipes = { [2149] = true, [2152] = true, [2153] = true, [2160] = true } }) })
        wow.fire("TRADE_SKILL_SHOW")
        wow.advance(10)
        eq(shared(ns), nil, "nothing stored")
        eq(ns.Recipes.scan(), "not-own", "scan says why")
        eq(ns.Recipes.windowKind(), "otherRank", "the kind")
        has(ns.Recipes.readText(), "等級和我不同的專業（應該是別人的），沒有讀進來（視窗 300 點，我 151 點）")
    end)

    test("GF-057-A my own window at my level (or with a bonus) is read as before", function()
        local ns = shareLogin({ tradeSkill = window({ skillLevel = 151 }) })
        wow.fire("TRADE_SKILL_SHOW")
        eq(shared(ns), "2149,2152", "read")
        ns = shareLogin({ tradeSkill = window({ skillLevel = 136, skillModifier = 15 }) })
        wow.fire("TRADE_SKILL_SHOW")
        eq(shared(ns), "2149,2152", "level + bonus = mine")
        ns = shareLogin({ tradeSkill = window({ skillLevel = 152 }) })
        wow.fire("TRADE_SKILL_SHOW")
        eq(shared(ns), "2149,2152", "one skill-up apart (the two reads are not at the same moment)")
        ns = shareLogin({ tradeSkill = window({ skillLevel = 0 }) })
        wow.fire("TRADE_SKILL_SHOW")
        eq(shared(ns), "2149,2152", "no level from the client: as before")
    end)

    test("GF-057-A a profession I do not have is never read", function()
        local ns = shareLogin({ tradeSkill = { skillLine = 333, recipes = { [7418] = true, [13628] = true } } })
        wow.fire("TRADE_SKILL_SHOW")
        wow.advance(10)
        eq(shared(ns, "R333"), nil, "no enchanting list")
        has(ns.Recipes.readText(), "我沒有學的專業，沒有讀進來")
        -- My profession list unreadable: the flags alone decide, as before.
        ns = shareLogin({ tradeSkill = { skillLine = 333, recipes = { [7418] = true } }, noProfessionsAPI = true })
        wow.fire("TRADE_SKILL_SHOW")
        eq(shared(ns, "R333"), "7418", "read when the client gives no professions")
    end)

    test("GF-057-A the reads 2 s and 5 s after opening skip a window that was closed", function()
        local ns = shareLogin({ tradeSkill = window() })
        wow.fire("TRADE_SKILL_SHOW")
        eq(shared(ns), "2149,2152", "read at once")
        -- Closed within 2 s; the client still holds some other list afterwards.
        wow.state.tradeSkill.recipes = { [2149] = true, [2152] = true, [2153] = true, [2160] = true }
        wow.fire("TRADE_SKILL_CLOSE")
        wow.advance(10)
        eq(shared(ns), "2149,2152", "nothing added after closing")
        eq(ns.Recipes.windowKind(), "closed", "the kind")
        wow.fire("TRADE_SKILL_LIST_UPDATE")
        eq(shared(ns), "2149,2152", "a list update with no window open reads nothing")
        -- Opened again: read again.
        wow.state.tradeSkill.recipes = { [2149] = true, [2152] = true, [2153] = true }
        wow.fire("TRADE_SKILL_SHOW")
        eq(shared(ns), "2149,2152,2153", "the next opening reads")
    end)

    test("GF-057-A a wrong list is cleaned by my own window even when it came from someone else's", function()
        local ns = shareLogin({ tradeSkill = window() })
        ns.Share.ownRecord("R165", ns.Share.encodeValue("R165", { 2149, 2152, 2153, 2160 }))
        wow.state.tradeSkill.recipes = { [2149] = true, [2152] = true, [2153] = false, [2160] = false }
        wow.state.tradeSkill.skillLevel = 151
        wow.fire("TRADE_SKILL_SHOW")
        wow.advance(6)
        eq(shared(ns), "2149,2152", "the two the game says I never learned are gone")
        has(ns.Recipes.readText(), "這次登入拿掉 2 筆")
    end)

    local function slots(list)
        local s = {}
        for _, r in ipairs(list) do s[#s + 1] = { reagents = { { itemID = r[1] } }, quantityRequired = r[2], reagentType = 1 } end
        return s
    end

    test("GF-057-A materials: the game's new list replaces an old cached one (once per session)", function()
        local ns = shareLogin()
        local P = ns.Prices
        P.storeReagents(2149, { output = 2318, yield = 1, list = { { id = 2570, n = 1 }, { id = 249409, n = 1 } } })
        local calls = 0
        C_TradeSkillUI = C_TradeSkillUI or {}
        C_TradeSkillUI.GetRecipeSchematic = function(id)
            calls = calls + 1
            if id ~= 2149 then return nil end
            return { outputItemID = 2318, quantityMin = 1, reagentSlotSchematics = slots({ { 2589, 1 }, { 249409, 1 } }) }
        end
        local r, from = P.reagents(2149)
        eq(from, "client", "from the client")
        eq(r.list[1].id, 2589, "the new material")
        eq(P.cachedReagents(2149).list[1].id, 2589, "stored")
        r, from = P.reagents(2149)
        eq(from, "cache", "then the cache")
        eq(calls, 1, "asked the client once")
    end)

    test("GF-057-A materials: same list or nothing from the client keeps the cache", function()
        local ns = shareLogin()
        local P = ns.Prices
        local old = { output = 2318, yield = 1, list = { { id = 2318, n = 3 } } }
        P.storeReagents(2152, old)
        P.storeReagents(2153, old)
        C_TradeSkillUI = C_TradeSkillUI or {}
        C_TradeSkillUI.GetRecipeSchematic = function(id)
            if id == 2152 then return { outputItemID = 2318, quantityMin = 1, reagentSlotSchematics = slots({ { 2318, 3 } }) } end
            return {} -- 2153: the client gives no materials
        end
        local r, from = P.reagents(2152)
        eq(from, "cache", "same list")
        r, from = P.reagents(2153)
        eq(from, "cache", "empty answer: kept")
        eq(r.list[1].n, 3, "the cached list")
    end)

    test("GF-057-A materials: reading my own window refreshes my cached recipes", function()
        local ns = shareLogin({ tradeSkill = window() })
        ns.Prices.storeReagents(2152, { output = 5957, yield = 1, list = { { id = 2318, n = 1 } } })
        C_TradeSkillUI.GetRecipeSchematic = function(id)
            return { outputItemID = 5957, quantityMin = 1, reagentSlotSchematics = slots({ { 2318, 2 }, { 2320, 1 } }) }
        end
        wow.fire("TRADE_SKILL_SHOW")
        wow.advance(1)
        local r = ns.Prices.cachedReagents(2152)
        eq(#r.list, 2, "the new list")
        eq(r.list[1].n, 2, "the new count")
    end)
end
