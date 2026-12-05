-- GF-009-Q: more 自動集料 rules from quests (伐木機操作手冊 6504, 能量水晶 4284,
-- 食人妖部族項鍊 2880), a need of its own per item (list chapters), chapters
-- that share one quest, and doneItemID (holding the bound chapter = done).
-- The data is checked against itself; the gaps are checked as the quest
-- state changes. Offline only; made-up names only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local SHRED_PAGE = function(n) return 16644 + n end
    local CH1, CH2, CH3 = 16642, 16643, 16644
    local RED, BLUE, YELLOW, GREEN = 11186, 11184, 11188, 11185
    local NECK = 9259

    local G
    local function installGame(opts)
        opts = opts or {}
        G = { quests = opts.quests or {}, bags = opts.bags or {} }
        C_QuestLog = {
            IsQuestFlaggedCompleted = function(id) return G.quests[id] == "done" end,
            IsOnQuest = function(id) return G.quests[id] == "active" end,
        }
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 20 or 0 end,
            GetContainerItemInfo = function(bag, slot)
                local it = G.bags[bag] and G.bags[bag][slot]
                if not it then return nil end
                return { itemID = it[1], stackCount = it[2], isBound = it[3] == true, isLocked = false, iconFileID = 134939 }
            end,
        }
        GetItemInfo = function(id) return "測試物品" .. id, "|cffffffff|Hitem:" .. id .. "::::::::|h[物]|h|r", 1, 1, 1, "", "", 20, "", 134939, 0, 15, 0, 0 end
        C_Item = {
            GetItemIconByID = function() return 134939 end,
            GetItemNameByID = function(id) return "測試物品" .. id end,
            RequestLoadItemDataByID = function() end,
        }
    end
    local function removeGame() C_QuestLog, C_Container, GetItemInfo, C_Item = nil, nil, nil, nil end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            removeGame()
            if not okRun then error(err, 0) end
        end
    end
    local function login(opts)
        opts = opts or {}
        wow.reset(opts)
        installGame(opts)
        local ns = wow.loadAddon(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        ns.Supply.resetSession(); ns.SupplyListings.resetSession()
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(30)
        ns.Supply.setAuto(true)
        wow.advance(40)
        return ns
    end
    -- Bags as { [itemID] = n } for Supply.compute (all tradeable).
    local function bags(t)
        local out = {}
        for id, n in pairs(t or {}) do out[id] = { count = n, eligible = n } end
        return out
    end
    local function stateOf(map) return function(id) return map[id] or "idle" end end
    local function count(m) local n = 0; for _ in pairs(m) do n = n + 1 end; return n end

    ---------------------------------------------------------------------------
    -- 1. The data
    ---------------------------------------------------------------------------

    test("GF-009-Q rules: every rule valid, enabled, nums and ItemIDs never shared", function()
        wow.reset()
        local ns = wow.loadAddon(ADDON_DIR)
        local Rules = ns.SupplyRules
        eq(#Rules.validate(), 0, "no problems")
        eq(Rules.LIBRARY_VERSION, 1, "library version unchanged (older clients ignore the new groups)")
        local nums, owner = {}, {}
        for _, r in ipairs(Rules.list) do
            ok(r.usable, r.collectionID .. " usable")
            eq(r.state, "enabled", r.collectionID .. " enabled (GF-009-R, owner 2026-12-05; 附錄 A §12.1 exception)")
            ok(not nums[r.num], r.collectionID .. " num " .. r.num .. " not reused")
            nums[r.num] = true
            ok(r.candidateTradeable == true, r.collectionID .. " tradeable")
            for id in pairs(r.items) do
                ok(not owner[id], "item " .. id .. " in one rule only")
                owner[id] = r.collectionID
            end
            for id in pairs(r.watch) do
                ok(not owner[id], "done item " .. id .. " in one rule only")
                owner[id] = r.collectionID
            end
        end
        local function ids(r) local t = {}; for _, id in ipairs(r.order) do t[#t + 1] = id end; return table.concat(t, ",") end
        local shred = Rules.byID("shredder_manual")
        eq(shred.num, 2, "伐木機操作手冊 is C2")
        eq(ids(shred), "16645,16646,16647,16648,16649,16650,16651,16652,16653,16654,16655,16656", "12 pages")
        eq(shred.chapters[1].items[1].label, "第1頁", "page label")
        ok(shred.watch[CH1] and shred.watch[CH2] and shred.watch[CH3], "the three chapters are read")
        ok(not shred.items[CH1], "a chapter is never shared (soulbound)")
        local cry = Rules.byID("power_crystals")
        eq(cry.num, 3, "能量水晶 is C3")
        eq(ids(cry), "11186,11184,11188,11185", "four colours")
        for _, id in ipairs(cry.order) do eq(cry.items[id].need, 7, "7 of " .. id) end
        local neck = Rules.byID("troll_necklaces")
        eq(neck.num, 4, "食人妖部族項鍊 is C4")
        eq(neck.items[NECK].need, 5, "5 necklaces")
        eq(Rules.byID("green_hills_pages").items[2725].need, 1, "荊棘谷 pages still need 1")
    end)

    test("GF-009-R the four rules are enabled and active without 試用; a player who turned it off stays off", done(function()
        local opts = { quests = { [4284] = "active" } }
        wow.reset(opts)
        installGame(opts)
        local ns = wow.loadAddon(ADDON_DIR)
        local Rules, S = ns.SupplyRules, ns.Supply
        S.rand = function(a) return a end
        S.resetSession()
        wow.fire("PLAYER_LOGIN"); wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(30)
        local want = { "green_hills_pages", "shredder_manual", "power_crystals", "troll_necklaces" }
        for _, id in ipairs(want) do
            local r = Rules.byID(id)
            ok(r and r.usable, id .. " usable")
            eq(r.state, "enabled", id .. " enabled")
        end
        -- Without the player's 試用 (s.auto never set): the four are active.
        eq(S.db().auto, nil, "the player never touched the switch")
        eq(#Rules.active(false), 4, "four active without 試用")
        eq(S.autoOn(), true, "自動集料 on by default")
        eq(#S.activeRules(), 4, "all four active")
        for _, id in ipairs(want) do ok(S.isActive(Rules.byID(id)), id .. " active") end
        -- The experimental mechanism stays: an experimental rule still needs 試用.
        local x = { collectionID = "x_exp", num = 95, rulesVersion = 1, state = "experimental",
            chapters = { { questID = 1, title = "x", list = { { itemID = 990950, need = 1 } } } } }
        Rules.list[#Rules.list + 1] = x
        Rules.validate()
        ok(x.usable, "the experimental rule is valid")
        eq(#Rules.active(false), 4, "experimental left out without 試用")
        eq(#Rules.active(true), 5, "experimental in with 試用")
        table.remove(Rules.list); Rules.validate()
        -- A player who turned it off stays off (also after a reload: the saved false wins).
        S.setAuto(false)
        eq(S.autoOn(), false, "off"); eq(#S.activeRules(), 0, "nothing active")
        local saved = GreenFangToolkitDB
        wow.reset(opts); installGame(opts)
        local ns2 = wow.loadAddon(ADDON_DIR, { GreenFangToolkitDB = saved })
        wow.fire("PLAYER_LOGIN")
        eq(ns2.Supply.autoOn(), false, "still off after a reload")
    end))

    test("GF-009-Q validate: a bad list, a twice-listed item or a clashing done item turns the rule off", function()
        wow.reset()
        local ns = wow.loadAddon(ADDON_DIR)
        local Rules = ns.SupplyRules
        local function one(rule)
            local list = { rule }
            local problems = Rules.validate(list)
            return rule.usable, problems
        end
        local base = function(chapters) return { collectionID = "t", num = 90, rulesVersion = 1, state = "experimental", chapters = chapters } end
        eq((one(base({ { questID = 1, list = { { itemID = 5, need = 2 } } } }))), true, "a good list")
        eq((one(base({ { questID = 1, list = { { itemID = 5, need = 0 } } } }))), false, "need 0")
        eq((one(base({ { questID = 1, list = { { itemID = 5.5 } } } }))), false, "not a whole ItemID")
        eq((one(base({ { questID = 1, list = {} } }))), false, "empty list")
        eq((one(base({ { questID = 1, list = { { itemID = 5 } } }, { questID = 2, list = { { itemID = 5 } } } }))), false, "an item twice")
        eq((one(base({ { questID = 1, list = { { itemID = 5 } }, doneItemID = 5 } }))), false, "done item is an item")
        eq((one(base({ { list = { { itemID = 5 } } } }))), false, "no quest")
        -- A done item another rule already uses: the later rule is off.
        local a = { collectionID = "a", num = 91, rulesVersion = 1, state = "experimental",
            chapters = { { questID = 1, list = { { itemID = 7 } } } } }
        local b = { collectionID = "b", num = 92, rulesVersion = 1, state = "experimental",
            chapters = { { questID = 2, list = { { itemID = 8 } }, doneItemID = 7 } } }
        local problems = Rules.validate({ a, b })
        ok(a.usable and not b.usable, "the second one is off")
        eq(#problems, 1, "one problem")
        Rules.validate()
    end)

    ---------------------------------------------------------------------------
    -- 2. The gaps as the quest moves
    ---------------------------------------------------------------------------

    test("GF-009-Q 伐木機操作手冊: idle keeps 1, on the quest all 12, a bound chapter frees its pages, done frees all", function()
        wow.reset()
        local ns = wow.loadAddon(ADDON_DIR)
        local S, rule = ns.Supply, ns.SupplyRules.byID("shredder_manual")
        local have = bags({ [SHRED_PAGE(1)] = 2, [SHRED_PAGE(5)] = 1 })
        local idle = S.compute(rule, stateOf({}), have)
        eq(count(idle.missing), 0, "idle: nothing missing")
        eq(idle.surplus[SHRED_PAGE(1)], 1, "idle: keeps one page 1")
        eq(idle.surplus[SHRED_PAGE(5)], nil, "idle: the only page 5 is kept")
        local on = S.compute(rule, stateOf({ [6504] = "active" }), have)
        eq(count(on.missing), 10, "on the quest: 10 of 12 pages missing")
        eq(on.missing[SHRED_PAGE(1)], nil, "page 1 there"); eq(on.missing[SHRED_PAGE(2)], 1, "page 2 missing")
        eq(on.surplus[SHRED_PAGE(1)], 1, "a second page 1 is extra")
        -- Chapter 1 bound (pages 1-4 used up), a page 1 dropped later.
        local bound = bags({ [CH1] = 1, [SHRED_PAGE(1)] = 1 })
        local ch = S.compute(rule, stateOf({ [6504] = "active" }), bound)
        for p = 1, 4 do eq(ch.missing[SHRED_PAGE(p)], nil, "chapter 1 held: page " .. p .. " not missing") end
        eq(ch.missing[SHRED_PAGE(5)], 1, "chapter 2 still wants page 5")
        eq(ch.surplus[SHRED_PAGE(1)], 1, "the late page 1 is extra")
        eq(ch.surplus[CH1], nil, "the chapter itself is never offered")
        local fin = S.compute(rule, stateOf({ [6504] = "done" }), have)
        eq(count(fin.missing), 0, "done: nothing missing")
        eq(fin.surplus[SHRED_PAGE(1)], 2, "done: every page is extra")
        eq(fin.surplus[SHRED_PAGE(5)], 1, "done: page 5 too")
        local unk = S.compute(rule, function() return nil end, have)
        eq(count(unk.missing) + count(unk.surplus), 0, "unknown quest state: nothing guessed")
    end)

    test("GF-009-Q 能量水晶 and 食人妖部族項鍊: needs of their own; idle keeps one turn-in", function()
        wow.reset()
        local ns = wow.loadAddon(ADDON_DIR)
        local S, Rules = ns.Supply, ns.SupplyRules
        local cry = Rules.byID("power_crystals")
        local have = bags({ [RED] = 3, [GREEN] = 10 })
        local on = S.compute(cry, stateOf({ [4284] = "active" }), have)
        eq(on.missing[RED], 4, "3 of 7 red: 4 missing")
        eq(on.missing[BLUE], 7, "no blue: 7 missing"); eq(on.missing[YELLOW], 7, "no yellow: 7 missing")
        eq(on.missing[GREEN], nil, "green enough"); eq(on.surplus[GREEN], 3, "3 green extra")
        local idle = S.compute(cry, stateOf({}), have)
        eq(count(idle.missing), 0, "idle: nothing missing")
        eq(idle.surplus[GREEN], 3, "idle keeps 7"); eq(idle.surplus[RED], nil, "3 red kept")
        local fin = S.compute(cry, stateOf({ [4284] = "done" }), have)
        eq(fin.surplus[GREEN], 10, "done: all extra"); eq(fin.surplus[RED], 3, "done: red too")
        local neck = Rules.byID("troll_necklaces")
        local n = S.compute(neck, stateOf({ [2880] = "active" }), bags({ [NECK] = 2 }))
        eq(n.missing[NECK], 3, "2 of 5: 3 missing")
        local n2 = S.compute(neck, stateOf({ [2880] = "active" }), bags({ [NECK] = 8 }))
        eq(n2.missing[NECK], nil, "enough"); eq(n2.surplus[NECK], 3, "3 extra")
        eq(S.compute(neck, stateOf({}), bags({ [NECK] = 5 })).surplus[NECK], nil, "idle keeps 5")
    end)

    ---------------------------------------------------------------------------
    -- 3. Through a real scan and the wire
    ---------------------------------------------------------------------------

    test("GF-009-Q scan: the bound chapter is read from the bags but never sent; each rule its own group", done(function()
        local ns = login({ quests = { [6504] = "active", [4284] = "active" },
            bags = { [0] = { { CH1, 1, true }, { SHRED_PAGE(9), 2 }, { RED, 9 } } } })
        local S, Rules = ns.Supply, ns.SupplyRules
        ok(S.wanted()[CH1], "the chapter is looked for")
        eq(S.scanNow(), "ok", "scan")
        local sh = S.last.snaps.shredder_manual
        eq(sh.missing[SHRED_PAGE(1)], nil, "chapter 1 in the bags: its pages are not missing")
        eq(sh.missing[SHRED_PAGE(5)], 1, "chapter 2 pages missing")
        eq(sh.missing[SHRED_PAGE(9)], nil, "page 9 there"); eq(sh.surplus[SHRED_PAGE(9)], 1, "the second page 9 is extra")
        local cr = S.last.snaps.power_crystals
        eq(cr.surplus[RED], 2, "9 red: 2 extra"); eq(cr.missing[BLUE], 7, "blue missing")
        -- Wire: C2 / C3 values decode back; the chapter is not in it.
        local v2 = S.encode(Rules.byID("shredder_manual"), sh)
        ok(not v2:find(ns.Share.b36(CH1) .. ".", 1, true), "the chapter is not in the snapshot")
        local d2 = S.decode("C2", v2)
        ok(d2 and d2.missing[SHRED_PAGE(5)] == 1 and d2.surplus[SHRED_PAGE(9)] == 1, "C2 round trip")
        local d3 = S.decode("C3", S.encode(Rules.byID("power_crystals"), cr))
        ok(d3 and d3.missing[BLUE] == 7 and d3.surplus[RED] == 2, "C3 round trip")
        eq(S.decode("C3", "1/" .. ns.Share.b36(SHRED_PAGE(1)) .. ".1/"), nil, "a page in the crystal group is refused")
        eq(S.decode("C1", "1/" .. ns.Share.b36(RED) .. ".1/"), nil, "a crystal in the 荊棘谷 group is refused")
        -- What older clients read is unchanged: C1 still carries only 荊棘谷 pages.
        eq(S.encode(Rules.byID("green_hills_pages"), { missing = { [2725] = 1 }, surplus = {} }), "1/" .. ns.Share.b36(2725) .. ".1/", "C1 value as before")
        -- The 規則 card says how many the quest wants.
        local UI = ns.SupplyUI
        local f = UI.openCard("auto")
        local seven = 0
        for _, row in ipairs(f.itemRows) do
            if row:IsShown() and row.count:IsShown() and row.count._text == "x7" then seven = seven + 1 end
        end
        eq(seven, 4, "four crystals marked x7")
        eq(Rules.byID("power_crystals").chapters[1].items[1].label, "紅色水晶", "short labels (the group says 能量水晶)")
        eq(UI.CARD_COLS, 4, "four across: a four-page chapter is one row")
        -- GF-009-R (owner: 「介面有點重疊」): no label over a row, no cut name, 正式規則 on the heads.
        local w = UI.CARD_W - 2 * ns.Widgets.CARD_PAD
        local texts, heads = {}, 0
        for _, fs in ipairs(f.gfTexts or {}) do
            if fs:IsShown() then
                local top = fs._points[1][5]
                texts[#texts + 1] = { top = top, bottom = top - ns.textHeight(fs, w), text = fs._text }
                if fs._text:find("正式規則", 1, true) then heads = heads + 1 end
                ok(not fs._text:find("實驗", 1, true), "no 實驗 on the card: " .. fs._text)
            end
        end
        eq(heads, 4, "the four heads say 正式規則")
        local shown = 0
        for _, row in ipairs(f.itemRows) do
            if row:IsShown() then
                shown = shown + 1
                local top = row._points[1][5]
                local bottom = top - row._h
                ok(row.icon._h <= row._h, "the icon fits its row")
                ok(ns.labelWidth(row.name._text) <= row.nameWidth, "the name fits: " .. row.name._text .. " (" .. ns.labelWidth(row.name._text) .. " <= " .. row.nameWidth .. ")")
                ok(row._points[1][4] + row._w <= ns.Widgets.CARD_PAD + w, "inside the card: " .. row.name._text)
                for _, t in ipairs(texts) do
                    ok(t.bottom >= top or t.top <= bottom, "「" .. t.text .. "」 not over 「" .. row.name._text .. "」")
                end
            end
        end
        eq(shown, 32, "every item drawn")
        eq(UI.cardCols(Rules.byID("power_crystals").chapters[1].items, w) < 4, true, "the crystals use fewer columns")
        eq(UI.cardCols(Rules.byID("green_hills_pages").chapters[1].items, w), 4, "pages stay four across")
        f:Hide()
    end))
end
