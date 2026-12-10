-- GF-036-A (D-033, owner: 「可以搜尋…配方用途（例如手套加敏、上身加力量）；配方和
-- 玩家可以加⭐設最愛，效率好的玩家⭐⭐」): 工匠配方 用途搜尋 and 個人最愛.
-- Offline only (made-up items, stats and names); nothing was checked in the
-- Forever client: GetRecipeSchematic for recipes I do not know and the
-- GetItemStats keys are written in docs/research/GF-036-A_notes.md.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareLogin, shareFrom, rMsg = T.shareLogin, T.shareFrom, T.rMsg
    local PEER, A_PEER, A_THIRD = T.PEER, T.A_PEER, T.A_THIRD
    local G_PEER, G_THIRD = "Player-0000-0000000B", "Player-0000-0000000C"
    local say = T.realPrint or print

    -- Recipes: 2660 makes gloves with agility, 2661 a chest with strength,
    -- 3115 makes nothing the client tells (as 附魔), 7777 is 「附魔手套 - 敏捷」.
    local GLOVES, CHEST = 90001, 90002
    local ENCHANT = 7777
    local items = {
        [GLOVES] = { name = "測試手套", loc = "INVTYPE_HAND", stats = { ITEM_MOD_AGILITY_SHORT = 5, ITEM_MOD_STAMINA_SHORT = 3 } },
        [CHEST] = { name = "測試胸甲", loc = "INVTYPE_CHEST", stats = { ITEM_MOD_STRENGTH_SHORT = 7 } },
    }
    local cached = {} -- [item] = true: GetItemInfo answers (else nil: not loaded yet)
    local saved = {}
    local function fakeItems(allCached)
        for id in pairs(items) do cached[id] = allCached ~= false end
        saved.ts, saved.stats, saved.spell = C_TradeSkillUI, rawget(_G, "GetItemStats"), C_Spell and C_Spell.GetSpellName
        C_TradeSkillUI = { GetRecipeSchematic = function(id)
            if id == 2660 then return { outputItemID = GLOVES } end
            if id == 2661 then return { outputItemID = CHEST } end
            return nil
        end }
        C_Item = {
            GetItemInfoInstant = function(id) local it = items[id]; if it then return id, "護甲", "布甲", it.loc end end,
            GetItemInfo = function(id)
                local it = items[id]
                if not (it and cached[id]) then return nil end
                return it.name, "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[" .. it.name .. "]|h|r", 2, 30, 25, "護甲", "布甲", 1, it.loc
            end,
            GetItemNameByID = function(id) local it = items[id]; return it and cached[id] and it.name or nil end,
            RequestLoadItemDataByID = function() end,
            GetItemIconByID = function() return 134400 end,
        }
        rawset(_G, "GetItemStats", function(link)
            local id = tonumber(tostring(link):match("item:(%d+)"))
            local it = items[id]
            if not it then return nil end
            local out = {}
            for k, v in pairs(it.stats) do out[k] = v end
            return out
        end)
        if C_Spell then
            local get = saved.spell
            C_Spell.GetSpellName = function(id) if id == ENCHANT then return "附魔手套 - 敏捷" end return get(id) end
        end
    end
    local function restore()
        C_TradeSkillUI = saved.ts
        rawset(_G, "GetItemStats", saved.stats)
        if C_Spell and saved.spell then C_Spell.GetSpellName = saved.spell end
    end
    local function done(fn) return function() local okRun, err = pcall(fn); restore(); if not okRun then error(err, 0) end end end

    local function ids(list)
        local out = {}
        for _, r in ipairs(list) do out[#out + 1] = r.id end
        table.sort(out)
        return table.concat(out, ",")
    end
    local function order(list)
        local out = {}
        for _, r in ipairs(list) do out[#out + 1] = r.id end
        return table.concat(out, ",")
    end
    -- 測試乙 (online): 2660, 2661, 7777; 測試丙 (offline): 2660, 3115.
    local function setup(allCached)
        local ns = shareLogin()
        fakeItems(allCached)
        ns.Recipes.resetUse()
        local t = wow.state.now - 600
        shareFrom(ns, PEER, (rMsg(ns, A_PEER, 164, t, { 2660, 2661, ENCHANT })))
        shareFrom(ns, PEER, (rMsg(ns, A_THIRD, 164, t, { 2660, 3115 })))
        return ns
    end
    local function type_(ns, text)
        local box = ns.Recipes.searchBox
        box:SetText(text)
        box._scripts.OnTextChanged(box)
        ns.Recipes.refresh()
    end
    local function open(ns)
        ns.Recipes.show(nil, 164)
        wow.advance(1.2)
        ns.Recipes.refresh()
        return ns.Recipes
    end
    local function keys(list)
        local out = {}
        for _, c in ipairs(list or {}) do out[#out + 1] = c.key end
        return table.concat(out, ",")
    end

    ---------------------------------------------------------------------------
    -- 用途搜尋
    ---------------------------------------------------------------------------

    test("GF-036-A 用途搜尋: the words (slot, stat, 加敏 and the like, with or without spaces)", done(function()
        local ns = setup()
        local R = ns.Recipes
        eq(keys(R.parseUse("手套 敏捷")), "hand,agi", "手套 敏捷")
        eq(keys(R.parseUse("手套加敏")), "hand,agi", "手套加敏 (no space, 加敏)")
        eq(keys(R.parseUse("上身 力量")), "chest,str", "上身 = 胸甲")
        eq(keys(R.parseUse("加力上身")), "str,chest", "加力上身")
        eq(keys(R.parseUse("加耐")), "sta", "加耐")
        eq(keys(R.parseUse("加智")), "int", "加智")
        eq(keys(R.parseUse("加精")), "spi", "加精")
        eq(keys(R.parseUse("手腕")), "wrist", "手腕 is not 手 + 腕")
        eq(keys(R.parseUse("雙手武器")), "twohand", "the longest word wins")
        eq(R.parseUse("精金"), nil, "精金: 金 is no known word -> the name search only")
        eq(R.parseUse("粗製磨刀石"), nil, "a recipe name")
        eq(R.parseUse("加"), nil, "only fillers")
        eq(R.parseUse(""), nil, "empty")
    end))

    test("GF-036-A 用途搜尋: the crafted item's slot and stats; the recipe's own name; name search as before", done(function()
        local ns = setup()
        local R = ns.Recipes
        local index = R.index()
        eq(ids(R.rows(index, 164, "手套 敏捷", nil)), "2660," .. ENCHANT, "gloves with agility + 附魔手套 - 敏捷 (by its name)")
        eq(ids(R.rows(index, 164, "手套加敏", nil)), "2660," .. ENCHANT, "no space")
        eq(ids(R.rows(index, 164, "上身 力量", nil)), "2661", "上身 力量")
        eq(ids(R.rows(index, 164, "上身", nil)), "2661", "a slot alone")
        eq(ids(R.rows(index, 164, "加耐", nil)), "2660", "a stat alone")
        eq(ids(R.rows(index, 164, "手套 力量", nil)), "", "both must hold")
        eq(ids(R.rows(index, 164, "加智", nil)), "", "nobody has it")
        -- A row found by its use keeps every crafter (as a name match).
        for _, r in ipairs(R.rows(index, 164, "手套 敏捷", nil)) do
            if r.id == 2660 then eq(#r.crafters, 2, "both crafters"); ok(not r.byName, "not 'found by a crafter name'") end
        end
        -- Name and crafter search unchanged.
        eq(ids(R.rows(index, 164, "測試丙", nil)), "2660,3115", "crafter name")
        local all = ids(R.rows(index, 164, "", nil))
        eq(all, "2660,2661,3115," .. ENCHANT, "everything with an empty box")
        eq(ids(R.rows(index, 164, "附魔", nil)), tostring(ENCHANT), "recipe name")
        -- The page: what 搜尋 shows.
        R = open(ns)
        type_(ns, "手套 加敏")
        eq(ids(R.shownRows()), "2660," .. ENCHANT, "page")
        type_(ns, "")
        eq(ids(R.shownRows()), all, "cleared: everything")
    end))

    test("GF-036-A 用途搜尋: an item not loaded yet does not count; asked for; the page is drawn again when it comes", done(function()
        local ns = setup(false)
        local R = open(ns)
        type_(ns, "上身 力量")
        eq(ids(R.shownRows()), "", "not loaded yet: not counted")
        ok(R.useWaiting[CHEST], "asked for (waiting)")
        -- The slot alone needs no server trip (GetItemInfoInstant).
        type_(ns, "上身")
        eq(ids(R.shownRows()), "2661", "slot known at once")
        type_(ns, "上身 力量")
        cached[CHEST] = true
        ok(ns.Widgets.itemAnswer(CHEST, true), "the answer is ours")
        ok(not R.useWaiting[CHEST], "no longer waiting")
        wow.advance(1)
        eq(ids(R.shownRows()), "2661", "drawn again with the stats")
        eq(R.useItemArrived(CHEST), false, "an item nobody waits for: nothing")
    end))

    test("GF-036-A 用途搜尋: 1,500 recipes of 1,000 members, a usage query stays quick (cached item data)", done(function()
        local ns = setup()
        local R = ns.Recipes
        local p = { crafters = {}, recipes = {}, idsOf = {} }
        for i = 1, 1000 do
            local m = { name = string.format("Crafter%04d-Realm", i), guid = "G" .. i }
            p.crafters[i] = m
            p.idsOf[m.guid] = {}
            for k = 1, 30 do
                local id = 100000 + ((i * 7 + k * 13) % 1500)
                local l = p.recipes[id]
                if not l then l = {}; p.recipes[id] = l end
                l[#l + 1] = m
                p.idsOf[m.guid][#p.idsOf[m.guid] + 1] = id
            end
        end
        local idx = { [164] = p }
        local t0 = os.clock()
        R.rows(idx, 164, "手套 敏捷", nil)
        local first = (os.clock() - t0) * 1000
        t0 = os.clock()
        R.rows(idx, 164, "手套 敏捷", nil)
        local again = (os.clock() - t0) * 1000
        say(string.format("     GF-036-A timing: usage query %.1f ms first, %.1f ms again", first, again))
        ok(again < 200, string.format("again %.1f ms", again))
    end))

    ---------------------------------------------------------------------------
    -- 個人最愛
    ---------------------------------------------------------------------------

    test("GF-036-A 最愛: a recipe star, crafter stars (none, one, two, none), saved here only", done(function()
        local ns = setup()
        local R = open(ns)
        local sent0 = #wow.state.sent
        local outbox0 = #((ns.db.sync and ns.db.sync.outbox) or {})
        eq(R.isFav(2661), false, "not starred")
        eq(R.toggleFav(2661), true, "starred")
        eq(R.isFav(2661), true, "is starred")
        eq(R.cycleStars({ guid = G_THIRD }), 1, "one star")
        eq(R.cycleStars({ guid = G_THIRD }), 2, "two stars")
        eq(R.cycleStars({ guid = G_THIRD }), 0, "again: none")
        eq(R.cycleStars({ key = "外人-別的伺服器", outside = true }), 1, "someone outside the guild (author key)")
        eq(R.stars({ key = "外人-別的伺服器", outside = true }), 1, "kept by x:key")
        local fav = ns.db.settings.modules.recipes.fav
        eq(fav.r[2661], true, "saved in settings.modules.recipes.fav")
        eq(fav.c["x:外人-別的伺服器"], 1, "outside crafter key")
        eq(fav.c[G_THIRD], nil, "none = nothing saved")
        eq(R.toggleFav(2661), false, "a second click takes it back")
        wow.advance(30)
        eq(#wow.state.sent, sent0, "nothing sent (Share / GFTKX / anything)")
        eq(#((ns.db.sync and ns.db.sync.outbox) or {}), outbox0, "nothing for GF Sync")
        eq(ns.db.xg, nil, "nothing cross-guild")
        eq(ns.db.fav, nil, "not a top-level table")
    end))

    test("GF-036-A 最愛: starred first (recipes, then a crafter's two stars, one), crafters inside a row, 只看最愛", done(function()
        local ns = setup()
        local R = open(ns)
        local before = R.shownRows()
        eq(#before, 4, "four recipes")
        -- Nothing starred: the same rows, the same order.
        local rows = R.rowsFor(R.index(), { 164 }, "", nil, {})
        ok(R.applyFav(rows, false) == rows, "unchanged: the same table")
        R.toggleFav(3115)
        R.cycleStars({ guid = G_THIRD }) -- 測試丙: 2660, 3115
        R.cycleStars({ guid = G_THIRD })
        R.refresh()
        local after = R.shownRows()
        eq(after[1].id, 3115, "the starred recipe first")
        eq(after[2].id, 2660, "then the row with a two-star crafter")
        eq(after[2].crafters[1].guid, G_THIRD, "the starred crafter first in the row (測試乙 is online and was first)")
        ok(R.crafterText(after[2].crafters, 164):find("RaidTargetingIcon_1", 1, true), "a star before his name on the row")
        ok(R.rowFrames()[1].name:GetText():find("RaidTargetingIcon_1", 1, true), "a star before the starred recipe's name")
        -- 只看最愛.
        R.favCheck._scripts.OnClick(R.favCheck)
        eq(ids(R.shownRows()), "2660,3115", "only starred recipes and recipes of starred crafters")
        R.cycleStars({ guid = G_THIRD }) -- none
        R.toggleFav(3115) -- none
        R.refresh()
        eq(#R.shownRows(), 0, "nothing starred, 只看最愛 on: empty")
        eq(R.EMPTY_TEXT.noMatch ~= nil, true)
        R.favCheck._scripts.OnClick(R.favCheck)
        eq(order(R.shownRows()), order(before), "box off: as before")
    end))

    test("GF-036-A 最愛: 清除最愛 and 5 seconds of 復原; the buttons in the pane", done(function()
        local ns = setup()
        local R = open(ns)
        ok(not R.favClear:IsShown(), "nothing starred: no 清除最愛")
        R.click({ data = R.shownRows()[1] }, "LeftButton")
        local d = R.detail
        ok(d.fav:IsShown(), "the pane's star")
        d.fav._scripts.OnClick(d.fav)
        eq(R.isFav(R.selection.id), true, "the pane's star starred it")
        -- A crafter's star in the pane.
        local row
        for _, r in ipairs(d.crafters) do if r:IsShown() and r.member and not r.member.self then row = r; break end end
        ok(row and row.star:IsShown(), "a crafter's star button")
        local who = row.member
        row.star._scripts.OnClick(row.star)
        eq(R.stars(who), 1, "one star")
        row = nil
        for _, r in ipairs(d.crafters) do if r.member == who then row = r end end
        eq(row.star.stars, 1, "shown: one")
        row.star._scripts.OnClick(row.star)
        eq(R.stars(who), 2, "two stars")
        for _, r in ipairs(d.crafters) do if r.member == who then row = r end end
        ok(row.star.b:IsShown(), "the second star shows")
        ok(R.favClear:IsShown() and R.favClear:GetText():find("清除最愛", 1, true), "清除最愛 shown")
        eq(R.pressClearFav(), "cleared", "cleared")
        eq(R.favCount(), 0, "nothing starred")
        ok(R.favClear:GetText():find("復原", 1, true), "復原 on the button")
        wow.advance(3)
        eq(R.pressClearFav(), "undone", "taken back within 5 seconds")
        eq(R.favCount(), 2, "both back")
        eq(R.stars(who), 2, "two stars back")
        R.pressClearFav()
        wow.advance(6)
        R.refresh()
        eq(R.canUndoFav(), false, "after 5 seconds: no 復原")
        ok(not R.favClear:IsShown(), "and the button is gone (nothing starred)")
        eq(R.undoClearFav(), false, "too late")
        -- Me: no star button on my own line.
        R.select({ id = 2149, name = "粗糙皮靴", skill = 165,
            crafters = { { name = "測試甲-測試伺服器", guid = "Player-0000-0000000A", self = true, online = true } }, mine = true })
        ok(not d.crafters[1].star:IsShown(), "no star on myself")
    end))

    test("GF-036-A layout: the new check box, button and stars overlap nothing and stay on the page", done(function()
        local ns = setup()
        local R = open(ns)
        local K = GFTESTL_KIT
        R.toggleFav(2660)
        R.refresh()
        R.click({ data = R.shownRows()[1] }, "LeftButton")
        local p = R.favCheck._parent
        local function mine(list)
            local out = {}
            for _, s in ipairs(list) do out[#out + 1] = s end
            return table.concat(out, " | ")
        end
        local lay = K.layoutProblems(p)
        eq(mine(lay), "", "page layout")
        eq(mine(K.fitProblems(p)), "", "texts and button words fit")
        eq(mine(K.layoutProblems(R.detail)), "", "pane layout")
        -- Positions: 只看最愛 after 只看在線, 清除最愛 between 接單中 and 工錢.
        local a, b, c, fc = K.rectOf(R.onlineCheck.label), K.rectOf(R.favCheck), K.rectOf(R.activeCheck), K.rectOf(R.favClear)
        ok(a.r < b.l, "after 只看在線")
        ok(K.rectOf(R.favCheck.label).r < c.l, "before 接單中")
        ok(K.rectOf(R.activeCheck.label).r < fc.l, "清除最愛 after 接單中")
        ok(fc.r < K.rectOf(R.feeChoice).l - 70, "before 工錢")
        eq(R.favClear.gfHeight, 30, "a 30 px text button")
        eq(R.FAV_TEXT.clear, "清除最愛", "4 characters")
        eq(R.FAV_TEXT.only, "只看最愛", "4 characters")
        local h, pr = K.rectOf(R.favClear), K.rectOf(p)
        ok(h.b - pr.t >= -113, "above the list header line: " .. (h.b - pr.t))
    end))
end
