-- GF-040-A (owner 2026-12-12: 「物品屬性沒有可選與篩選」, 「兩頁都加」): 部位 and
-- 屬性 menus on 工匠配方 (the crafted item; the recipe's own name counts too,
-- as 用途搜尋) and on 調貨看板 (the listed item; something not worn is hidden
-- while either is chosen). Both reuse GF-036-A's concepts and item check.
-- Layout checks (GFTESTL_KIT) with cross-guild off and on. Offline only;
-- made-up items, stats and names; nothing checked in the Forever client.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareLogin, shareFrom, rMsg = T.shareLogin, T.shareFrom, T.rMsg
    local PEER, A_PEER, A_THIRD = T.PEER, T.A_PEER, T.A_THIRD

    -- 2660 makes gloves (agility, stamina), 2661 a chest (strength); 3115
    -- makes nothing the client tells; 7777 is 「附魔手套 - 敏捷」 (no item).
    local GLOVES, CHEST, POTION, CLOTH, LATE = 990401, 990402, 990403, 990404, 990405
    local ENCHANT = 7777
    local items = {
        [GLOVES] = { name = "測試手套", loc = "INVTYPE_HAND", classID = 4, stats = { ITEM_MOD_AGILITY_SHORT = 5, ITEM_MOD_STAMINA_SHORT = 3 } },
        [CHEST] = { name = "測試胸甲", loc = "INVTYPE_CHEST", classID = 4, stats = { ITEM_MOD_STRENGTH_SHORT = 7 } },
        [POTION] = { name = "測試藥水", loc = "", classID = 0, stats = {} },
        [CLOTH] = { name = "測試布", loc = "", classID = 7, stats = {} },
        [LATE] = { name = "測試晚到靴", loc = "INVTYPE_FEET", classID = 4, stats = { ITEM_MOD_AGILITY_SHORT = 2 } },
    }
    local cached = {} -- [item] = true: the client has its data (else nil: not loaded yet)
    local saved = {}
    local function fakeItems(allCached)
        for id in pairs(items) do cached[id] = allCached ~= false end
        saved.ts, saved.stats, saved.item, saved.gii = C_TradeSkillUI, rawget(_G, "GetItemStats"), C_Item, rawget(_G, "GetItemInfo")
        saved.spell = C_Spell and C_Spell.GetSpellName
        C_TradeSkillUI = { GetRecipeSchematic = function(id)
            if id == 2660 then return { outputItemID = GLOVES } end
            if id == 2661 then return { outputItemID = CHEST } end
            return nil
        end }
        local function info(id)
            local it = items[id]
            if not (it and cached[id]) then return nil end
            return it.name, "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[" .. it.name .. "]|h|r", 2, 30, 25, "", "", 1, it.loc,
                134400, 0, it.classID, 0, 0
        end
        C_Item = {
            -- No server trip for the slot (as the game): known even before the data.
            GetItemInfoInstant = function(id) local it = items[id]; if it then return id, "", "", it.loc, 134400, it.classID end end,
            GetItemInfo = info,
            GetItemNameByID = function(id) local it = items[id]; return it and cached[id] and it.name or nil end,
            GetItemIconByID = function(id) return items[id] and 134400 or nil end,
            RequestLoadItemDataByID = function() end,
        }
        rawset(_G, "GetItemInfo", info)
        rawset(_G, "GetItemStats", function(link)
            local id = tonumber(tostring(link):match("item:(%d+)"))
            local it = items[id]
            if not it then return nil end
            local out = {}
            for k, v in pairs(it.stats) do out[k] = v end
            return out
        end)
        if C_Spell and saved.spell then
            local get = saved.spell
            C_Spell.GetSpellName = function(id) if id == ENCHANT then return "附魔手套 - 敏捷" end return get(id) end
        end
    end
    local function restore()
        C_TradeSkillUI, C_Item = saved.ts, saved.item
        rawset(_G, "GetItemStats", saved.stats)
        rawset(_G, "GetItemInfo", saved.gii)
        if C_Spell and saved.spell then C_Spell.GetSpellName = saved.spell end
    end
    local function done(fn) return function() local okRun, err = pcall(fn); restore(); if not okRun then error(err, 0) end end end

    local function ids(list)
        local out = {}
        for _, r in ipairs(list) do out[#out + 1] = r.id or r.itemID end
        table.sort(out)
        return table.concat(out, ",")
    end
    local function joined(list)
        local out = {}
        for _, s in ipairs(list) do out[#out + 1] = s end
        return table.concat(out, " | ")
    end

    ---------------------------------------------------------------------------
    -- 工匠配方
    ---------------------------------------------------------------------------

    -- 測試乙 (online): 2660, 2661, 7777; 測試丙 (offline): 2660, 3115.
    local function recipes(allCached)
        local ns = shareLogin()
        fakeItems(allCached)
        ns.Recipes.resetUse()
        local t = wow.state.now - 600
        shareFrom(ns, PEER, (rMsg(ns, A_PEER, 164, t, { 2660, 2661, ENCHANT })))
        shareFrom(ns, PEER, (rMsg(ns, A_THIRD, 164, t, { 2660, 3115 })))
        ns.Recipes.show(nil, 164)
        wow.advance(1.2)
        ns.Recipes.refresh()
        return ns, ns.Recipes
    end

    test("GF-040-A 工匠配方: the menus' choices (全部 first) are 用途搜尋's concepts", done(function()
        local _, R = recipes()
        for _, kind in ipairs({ "slot", "stat" }) do
            local opts = R.attrOptions(kind)
            eq(opts[1].value, nil, kind .. ": 全部 first")
            eq(opts[1].text, "全部", kind .. ": its word")
            for i = 2, #opts do ok(R.concept(opts[i].value), kind .. ": " .. opts[i].text .. " is a USE_WORDS concept") end
        end
        eq(#R.attrOptions("slot"), 19, "18 slots and 全部")
        eq(#R.attrOptions("stat"), 13, "12 stats and 全部")
        ok(R.concept("hand").inv and R.concept("agi").stat, "a slot has inv, a stat has stat keys")
        eq(R.attrConcepts(nil, nil), nil, "both 全部: no filter")
        eq(#R.attrConcepts("hand", "agi"), 2, "both chosen")
        ok(R.slotChoice and R.slotChoice:IsShown() and R.statChoice:IsShown(), "both menus shown")
        eq(R.slotChoice:GetText(), "全部", "部位 starts at 全部")
        eq(R.statChoice:GetText(), "全部", "屬性 starts at 全部")
        eq(R.slotLabel:GetText(), "部位", "field name 部位")
        eq(R.statLabel:GetText(), "屬性", "field name 屬性")
    end))

    test("GF-040-A 工匠配方: 部位, 屬性, both, with 搜尋; 全部 shows everything again", done(function()
        local _, R = recipes()
        local all = ids(R.shownRows())
        eq(all, "2660,2661,3115," .. ENCHANT, "all four recipes")
        R.slotChoice.choose("hand")
        eq(ids(R.shownRows()), "2660," .. ENCHANT, "手部: the gloves + 附魔手套 (its name)")
        eq(R.slotChoice:GetText(), "手部", "the button says it")
        R.statChoice.choose("str")
        eq(ids(R.shownRows()), "", "手部 and 力量: none")
        R.slotChoice.choose(nil)
        eq(ids(R.shownRows()), "2661", "力量 alone: the chest")
        R.statChoice.choose("agi")
        eq(ids(R.shownRows()), "2660," .. ENCHANT, "敏捷: gloves + 附魔手套 - 敏捷")
        R.statChoice.choose("sta")
        eq(ids(R.shownRows()), "2660", "耐力: only the gloves")
        -- With 搜尋 (且).
        R.searchBox:SetText("測試丙")
        R.searchBox._scripts.OnTextChanged(R.searchBox)
        R.refresh()
        eq(ids(R.shownRows()), "2660", "耐力 and 測試丙's recipes")
        R.statChoice.choose("str")
        eq(ids(R.shownRows()), "", "力量 and 測試丙: none (the empty line says so)")
        R.searchBox:SetText("")
        R.searchBox._scripts.OnTextChanged(R.searchBox)
        -- Undo: 全部 on both is the page as before.
        R.statChoice.choose(nil)
        R.refresh()
        eq(ids(R.shownRows()), all, "全部 on both: all four again")
        R.setAttr("feet", "spi")
        eq(select(1, R.attrState()), "feet", "setAttr")
        eq(R.slotChoice:GetText(), "腳部", "the button follows")
        R.setAttr("nonsense", nil)
        eq(select(1, R.attrState()), nil, "an unknown key is 全部")
        eq(ids(R.shownRows()), all, "all again")
    end))

    test("GF-040-A 工匠配方: an item not loaded yet comes back by itself when it arrives", done(function()
        local ns, R = recipes(false)
        R.statChoice.choose("agi")
        eq(ids(R.shownRows()), tostring(ENCHANT), "the gloves' stats are not known yet: only the name match")
        ok(R.useWaiting[GLOVES], "the gloves were asked for")
        cached[GLOVES] = true
        ns.Widgets.itemAnswer(GLOVES, true)
        wow.advance(R.USE_REDRAW + 0.1)
        eq(ids(R.shownRows()), "2660," .. ENCHANT, "the gloves are in now")
    end))

    test("GF-040-A 工匠配方 layout: second line, column 4, nothing overlaps (cross-guild off and on; 還沒記到配方 shown)", done(function()
        local ns, R = recipes()
        local K = GFTESTL_KIT
        local p = R.slotChoice._parent
        local function check(what)
            eq(joined((K.layoutProblems(p))), "", what .. ": page layout")
            eq(joined(K.fitProblems(p)), "", what .. ": texts and button words fit")
        end
        check("off")
        local s, t, fee, crafter = K.rectOf(R.slotChoice), K.rectOf(R.statChoice), K.rectOf(R.feeChoice), K.rectOf(R.crafterChoice)
        local sl, tl, pr = K.rectOf(R.slotLabel), K.rectOf(R.statLabel), K.rectOf(p)
        eq(s.t, fee.t, "on the second line (工錢's)")
        eq(sl.l - pr.l, R.COLS[4], "部位 at column 4 (under 工匠)")
        ok(fee.r < sl.l, "after 工錢")
        ok(sl.r < s.l and s.r < tl.l and tl.r < t.l, "label, choice, label, choice in a row")
        ok(t.r - pr.l <= R.DETAIL_X + R.DETAIL_W, "inside the detail pane's right edge: " .. (t.r - pr.l))
        ok(s.b > crafter.b - 60 and s.t < crafter.b, "under 工匠")
        ok(s.b - pr.t > R.DETAIL_Y, "above the detail pane")
        -- The choice with the longest word fits.
        R.slotChoice.choose("twohand")
        R.statChoice.choose("ap")
        eq(joined(K.fitProblems(p)), "", "雙手武器 / 攻擊強度 fit")
        R.setAttr(nil, nil)
        -- 「…還沒記到配方」: under the list, the list a line shorter.
        R.unrecordedLine:SetText(string.format(R.UNRECORDED_TEXT, "製皮、裁縫等"))
        R.unrecordedLine:Show(); R.openButton:Show()
        R.placeList(false)
        ok(R.placeList(true), "the list moved")
        check("還沒記到配方")
        local line, btn = K.rectOf(R.unrecordedLine), K.rectOf(R.openButton)
        ok(line.t < s.b and btn.t < s.b, "no longer on the second line")
        ok(btn.b >= pr.b, "inside the page")
        ok(not R.placeList(true), "no move when nothing changes")
        R.placeList(false)
        R.unrecordedLine:Hide(); R.openButton:Hide()
        -- Cross-guild on: 來源 on the header line; the menus stay clear of it.
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        R.refresh()
        ok(R.scopeChoice and R.scopeChoice:IsShown(), "來源 shown")
        check("cross-guild on")
        local sc = K.rectOf(R.scopeChoice)
        ok(sc.t < s.b or sc.r < sl.l, "來源 not under the menus")
        ns.CrossGuild.setOn(false)
        wow.advance(2)
        R.refresh()
        check("cross-guild off again")
    end))

    ---------------------------------------------------------------------------
    -- 調貨看板
    ---------------------------------------------------------------------------

    local function supply()
        wow.reset()
        fakeItems()
        C_QuestLog = { IsQuestFlaggedCompleted = function() return false end, IsOnQuest = function() return false end }
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 20 or 0 end,
            GetContainerItemInfo = function() return nil end,
        }
        local ns = wow.loadAddon(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        ns.Supply.resetSession(); ns.SupplyListings.resetSession()
        if ns.Supply.db() then ns.Supply.db().auto = false end
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(40)
        ns.Recipes.resetUse()
        local L = ns.SupplyListings
        for _, l in ipairs({ { "need", GLOVES }, { "offer", CHEST }, { "offer", POTION }, { "need", CLOTH } }) do
            ok(L.create({ direction = l[1], itemID = l[2], quantity = 1, days = 14, note = "", category = "other" }), "listing " .. l[2])
        end
        ns.Framework.open("supply")
        ns.SupplyUI.setTab("guild")
        ns.SupplyUI.refresh()
        return ns, ns.SupplyUI
    end
    local function rows(UI) return ids(UI.state.items) end
    local function supplyDone(fn)
        return done(function() local okRun, err = pcall(fn); C_QuestLog, C_Container = nil, nil; if not okRun then error(err, 0) end end)
    end

    test("GF-040-A 調貨看板: 部位, 屬性, both; not worn items hidden while chosen; 全部 and 清除 bring them back; both tabs", supplyDone(function()
        local ns, UI = supply()
        local everything = GLOVES .. "," .. CHEST .. "," .. POTION .. "," .. CLOTH
        eq(rows(UI), everything, "全部: four rows")
        ok(UI.slotChoice:IsShown() and UI.statChoice:IsShown(), "both menus on 調貨看板")
        eq(UI.slotChoice:GetText(), "全部", "部位 全部")
        UI.slotChoice.choose("hand")
        eq(rows(UI), tostring(GLOVES), "手部: the gloves; potion and cloth hidden")
        ok(UI.filtersOn(), "a filter is on")
        UI.statChoice.choose("agi")
        eq(rows(UI), tostring(GLOVES), "手部 and 敏捷")
        UI.statChoice.choose("str")
        eq(rows(UI), "", "手部 and 力量: none")
        UI.slotChoice.choose(nil)
        eq(rows(UI), tostring(CHEST), "力量: the chest")
        -- With the other filters (且).
        UI.setKind("need")
        eq(rows(UI), "", "力量 and 徵求: none")
        UI.setKind("all")
        UI.statChoice.choose(nil)
        eq(rows(UI), everything, "全部 on both: all four again")
        ok(not UI.filtersOn(), "no filter")
        -- 我的刊登: the same menus, my listings.
        UI.showTab("mine")
        ok(UI.slotChoice:IsShown() and UI.statChoice:IsShown(), "both menus on 我的刊登")
        UI.slotChoice.choose("chest")
        eq(rows(UI), tostring(CHEST), "my chest only")
        UI.showTab("guild")
        eq(rows(UI), tostring(CHEST), "the choice stays across tabs")
        -- A jump (UI.setTab) clears every filter, these two too.
        UI.setTab("guild")
        eq(UI.state.filter.slot, nil, "cleared")
        eq(UI.slotChoice:GetText(), "全部", "the button too")
        eq(rows(UI), everything, "all again")
        UI.setAttr("slot", "nonsense")
        eq(UI.state.filter.slot, nil, "an unknown key is 全部")
    end))

    test("GF-040-A 調貨看板: an item not loaded yet is hidden, then shown when it arrives", supplyDone(function()
        local ns, UI = supply()
        local base = UI.state.base
        local r = {}
        for k, v in pairs(base[1]) do r[k] = v end
        r.itemID, r.people, r.hay = LATE, nil, nil
        base[#base + 1] = r
        cached[LATE] = nil
        ns.Recipes.resetUse()
        UI.statChoice.choose("agi")
        eq(rows(UI), tostring(GLOVES), "the boots' stats are not known: hidden for now")
        cached[LATE] = true
        ns.Widgets.itemAnswer(LATE, true)
        wow.advance(UI.ATTR_REDRAW + 0.1)
        eq(rows(UI), GLOVES .. "," .. LATE, "the boots are in now")
    end))

    test("GF-040-A 調貨看板 layout: the tab row, after the tabs, before 自動集料; nothing overlaps (cross-guild off and on)", supplyDone(function()
        local ns, UI = supply()
        local K = GFTESTL_KIT
        local p = UI.slotChoice._parent
        -- Found before GF-040-A (0.16.58 too): the column header's words are 16 px in a
        -- 28 px header row, which the kit calls 「leaves its row」; not this line's.
        local function notHeader(list)
            local out = {}
            for _, s in ipairs(list) do if not s:find("leaves its row", 1, true) or not s:find("[cells.", 1, true) then out[#out + 1] = s end end
            return out
        end
        local function check(what)
            eq(joined(notHeader((K.layoutProblems(p)))), "", what .. ": page layout")
            eq(joined(K.fitProblems(p)), "", what .. ": texts and button words fit")
        end
        check("off")
        local pr = K.rectOf(p)
        local s, t, sl, tl = K.rectOf(UI.slotChoice), K.rectOf(UI.statChoice), K.rectOf(UI.slotLabel), K.rectOf(UI.statLabel)
        local right = -math.huge
        for _, b in ipairs(UI.tabs.buttons) do right = math.max(right, K.rectOf(b).r) end
        ok(right < sl.l, "after the tabs: " .. (right - pr.l) .. " < " .. (sl.l - pr.l))
        ok(sl.r < s.l and s.r < tl.l and tl.r < t.l, "label, choice, label, choice in a row")
        ok(t.r - pr.l + UI.ATTR_ROOM <= UI.SWITCH_X.name, "ends " .. UI.ATTR_ROOM .. " px before 自動集料: " .. (t.r - pr.l))
        eq(s.t - pr.t, UI.BAR_Y, "on the tab row")
        ok(s.b > K.rectOf(UI.postButton).t, "above 刊登")
        UI.slotChoice.choose("twohand")
        UI.statChoice.choose("ap")
        eq(joined(K.fitProblems(p)), "", "雙手武器 / 攻擊強度 fit")
        UI.slotChoice.choose(nil); UI.statChoice.choose(nil)
        -- The off hint of cross-guild sits on the 刊登 row: still clear.
        ok(UI.xgOffHint == nil or not UI.xgOffHint:IsShown() or K.rectOf(UI.xgOffHint).t < s.b, "the off hint below")
        UI.showTab("mine")
        check("我的刊登")
        UI.showTab("guild")
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        UI.refresh()
        ok(UI.xgBar and UI.xgBar:IsShown(), "the cross-guild filter bar shows")
        check("cross-guild on")
        ok(K.rectOf(UI.xgBar).t < s.b, "the bar is on the 刊登 row, below the menus")
        ns.CrossGuild.setOn(false)
        wow.advance(2)
        UI.refresh()
        check("cross-guild off again")
    end))
end
