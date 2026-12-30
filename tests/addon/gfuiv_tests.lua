-- GF-UI-V: four things the owner found on 0.16.25. (1) 選擇任務 on a ticket:
-- the empty line sat on the 「區域」 button; it now sits under it and says why
-- and what next. (2) The ticket's quest logic: 「區域」, another zone, closing
-- never drop picks (only taking one out or 「清除」), 「其他」 is never written out as a place, the zone chosen
-- without quests reads 「已選地區」. (3) A recipe clicked opens its window
-- next to the row (clamped), not where the game left it. (4) 刊登's 類型 row
-- says it comes from the item; the toolkit's menus light under the mouse.
-- Offline, made-up quests and items.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        return ns
    end
    local ROWS = {
        { questID = 7900, title = "沒有地區的任務", level = 20 },
        { isHeader = true, title = "貧瘠之地" },
        { questID = 7001, title = "測試任務 甲", level = 20 },
        { questID = 7002, title = "測試任務 乙", level = 21 },
        { questID = 7003, title = "測試任務 丙", level = 22 },
    }
    local function questLog(rows)
        rows = rows or ROWS
        C_QuestLog = { GetNumQuestLogEntries = function() return #rows, 0 end, GetInfo = function(i) return rows[i] end }
    end
    local function run(fn)
        local okRun, err = pcall(fn)
        C_QuestLog, GetRealZoneText = nil, nil
        if not okRun then error(err, 0) end
    end
    local function zoneRow(qp, z) for _, r in ipairs(qp.zoneRows) do if r:IsShown() and r.zone == z then return r end end end
    local function questRow(qp, id) for _, r in ipairs(qp.rows) do if r:IsShown() and r.questId == id then return r end end end
    local function topY(f) local p = f._points and f._points[1]; return p and p[5] end
    local function has(list, x) for _, v in ipairs(list or {}) do if v == x then return true end end return false end

    test("GF-UI-V 1 選擇任務: a zone without quests: the line sits under 「區域」 and says why and what next", function()
        run(function()
            local ns = login(); questLog()
            GetRealZoneText = function() return "雷霆崖" end
            local U = ns.AdventureUI
            U.openTicket()
            local qp = U.pickQuests(UIParent)
            local here = zoneRow(qp, "雷霆崖")
            ok(here, "where I am is offered first")
            eq(here.count._text, "0", "no quests there")
            ok(not qp.empty:IsShown() or qp.empty._text == "", "the zone list is not empty")
            wow.click(here)
            eq(U.draft().zone, "雷霆崖", "the ticket's zone")
            ok(qp.back:IsShown(), "「區域」 shown")
            local text = qp.empty._text
            ok(text:find("雷霆崖", 1, true) and text:find("區域", 1, true) and text:find("完成", 1, true),
                "why (no quests of 雷霆崖) and what next (區域 / 完成): " .. text)
            ok(text ~= "沒有任務", "not the bare 沒有任務")
            local backY, backH = topY(qp.back), qp.back._h or ns.BUTTON_H or 30
            ok(backY and topY(qp.empty) and topY(qp.empty) <= backY - backH,
                "the line starts under 「區域」 (" .. tostring(topY(qp.empty)) .. " <= " .. tostring(backY) .. " - " .. tostring(backH) .. ")")
            ok((qp._h or 0) >= -topY(qp.empty) + U.QP_EMPTY_H, "the window is tall enough for the line")
            -- An empty log and no known place: one sentence about the log.
            eq(U.qpEmptyText({ zoneFirst = true }, nil), "你的任務日誌裡沒有任務：先在遊戲裡接任務，再回來選。", "empty log")
        end)
    end)

    test("GF-UI-V 2 選擇任務: 「區域」 and another zone keep the picks; 清除; 已選地區", function()
        run(function()
            local ns = login(); questLog()
            GetRealZoneText = function() return "雷霆崖" end
            local U = ns.AdventureUI
            U.openTicket()
            local qp = U.pickQuests(UIParent)
            wow.click(zoneRow(qp, "貧瘠之地"))
            wow.click(questRow(qp, 7001)); wow.click(questRow(qp, 7002))
            local d = U.draft()
            eq(#d.quests, 2, "two picked")
            -- Back to the list: nothing on the ticket changes (it used to empty it).
            wow.click(qp.back)
            eq(d.zone, "貧瘠之地", "the zone stays")
            eq(#d.quests, 2, "the quests stay")
            eq(zoneRow(qp, "貧瘠之地").count._text, "已選 2／3", "the list shows what is picked")
            -- Open again: straight to 貧瘠之地 with its picks.
            qp:Hide()
            qp = U.pickQuests(UIParent)
            ok(qp.back:IsShown() and questRow(qp, 7001).selected, "reopens on the ticket's zone")
            -- Another zone (owner 0.16.25): the picks stay; the ticket keeps the zone of its quests.
            wow.click(qp.back)
            wow.click(zoneRow(qp, "雷霆崖"))
            eq(#d.quests, 2, "opening another zone drops nothing")
            eq(d.zone, "貧瘠之地", "the zone of the picked quests")
            wow.click(qp.back)
            eq(zoneRow(qp, "貧瘠之地").count._text, "已選 2／3", "still 已選 2／3")
            -- Taken out one by one: only what the player takes out goes.
            wow.click(zoneRow(qp, "貧瘠之地"))
            wow.click(questRow(qp, 7001))
            eq(#d.quests, 1, "one taken out by hand")
            -- 清除: everything out at once.
            ok(qp.clear:IsShown() and not qp.clear.disabled, "清除 shown and usable")
            wow.click(qp.clear)
            eq(#d.quests, 0, "清除: no quests"); eq(d.zone, nil, "清除: no zone")
            ok(qp.clear.disabled, "nothing left to clear")
            -- A zone alone: 已選地區.
            wow.click(zoneRow(qp, "雷霆崖"))
            eq(d.zone, "雷霆崖", "a zone alone")
            wow.click(qp.back)
            local r = zoneRow(qp, "雷霆崖")
            eq(r.count._text, U.QP_ZONE_ONLY, "the zone chosen without quests: 已選地區")
            ok(r.chosen, "marked chosen")
            eq(zoneRow(qp, "貧瘠之地").count._text, "3", "the other zone back to its count")
        end)
    end)

    test("GF-UI-V 2c editing a ticket: 區域, another zone, closing and opening never drop its quests", function()
        run(function()
            local ns = login(); questLog()
            local U = ns.AdventureUI
            -- A saved ticket: two quests of 貧瘠之地 and one no longer in my log.
            U.openTicket({ id = "t1", quests = { 7001, 7002, 9999 }, zone = "貧瘠之地", roles = { t = 1, h = 1, d = 3 }, size = 5, tags = 0, slots = {} })
            local d = U.draft()
            eq(#d.quests, 3, "the ticket's quests")
            local qp = U.pickQuests(UIParent)
            ok(questRow(qp, 7001).selected and questRow(qp, 7002).selected, "opens on its zone, picks lit")
            wow.click(qp.back)
            eq(#d.quests, 3, "區域: all three kept")
            wow.click(zoneRow(qp, U.QP_OTHER))
            eq(#d.quests, 3, "another zone: all three kept")
            qp:Hide()
            qp = U.pickQuests(UIParent)
            eq(#d.quests, 3, "closed and opened: all three kept")
            eq(d.zone, "貧瘠之地", "zone kept")
        end)
    end)

    test("GF-UI-V 2b 選擇任務: 「其他」 is not a place: its quests kept, no zone written out", function()
        run(function()
            local ns = login(); questLog()
            local U = ns.AdventureUI
            U.openTicket()
            local qp = U.pickQuests(UIParent)
            wow.click(zoneRow(qp, U.QP_OTHER))
            local d = U.draft()
            eq(d.zone, nil, "其他 is not the ticket's zone")
            ok(qp.back:IsShown() and questRow(qp, 7900), "its quests listed")
            wow.click(questRow(qp, 7900))
            ok(has(d.quests, 7900), "picked")
            wow.click(qp.back)
            eq(zoneRow(qp, U.QP_OTHER).count._text, "已選 1／1", "the list shows it")
            -- Reopen: on 其他 (the zone of the first quest).
            qp:Hide()
            qp = U.pickQuests(UIParent)
            ok(questRow(qp, 7900) and questRow(qp, 7900).selected, "reopens on 其他")
            -- Opening 貧瘠之地 keeps the 其他 quest; the ticket still has no zone.
            U.ticketChooseZone(d, "貧瘠之地")
            ok(has(d.quests, 7900), "kept")
            eq(d.zone, nil, "the zone of its quest: none")
        end)
    end)

    test("GF-UI-V 3 a recipe's window opens next to the row and stays on the screen", function()
        local ns = login()
        local R, W = ns.Recipes, ns.Widgets
        local saved = ItemRefTooltip
        local tip = { _points = {} }
        function tip.SetOwner(self, owner, anchor) self._owner, self._anchor = owner, anchor end
        function tip.ClearAllPoints(self) self._points = {} end
        function tip.SetPoint(self, ...) self._points[#self._points + 1] = { ... } end
        function tip.SetClampedToScreen(self, on) self._clamped = on end
        function tip.SetHyperlink(self, h) self._link = h end
        function tip.Show(self) self._shown = true end
        ItemRefTooltip = tip
        local okRun, err = pcall(function()
            local row = CreateFrame("Button", nil, UIParent)
            ok(R.showDetail(2149, row), "shown")
            eq(tip._anchor, "ANCHOR_NONE", "not the game's kept place (ANCHOR_PRESERVE)")
            eq(tip._owner, row, "owned by the row")
            ok(#tip._points == 1 and tip._points[1][2] == row, "anchored to the row")
            ok(tip._clamped, "clamped to the screen")
            -- Without a row (old callers): the game's place, still clamped.
            R.showDetail(2149)
            eq(tip._anchor, "ANCHOR_PRESERVE", "no row: as before")
            -- The place itself: a row low on the screen opens above it, high opens below.
            local UW, UH = UIParent.GetWidth, UIParent.GetHeight
            UIParent.GetWidth = function() return 1365 end
            UIParent.GetHeight = function() return 768 end
            local function at(l, t)
                return { GetLeft = function() return l end, GetRight = function() return l + 500 end,
                    GetTop = function() return t end, GetBottom = function() return t - 28 end,
                    GetEffectiveScale = function() return 1 end }
            end
            local low, high = W.tipPlace(at(100, 120), tip), W.tipPlace(at(100, 700), tip)
            UIParent.GetWidth, UIParent.GetHeight = UW, UH
            ok(low.above and low.point:find("^BOTTOM"), "low row: above it")
            ok(not high.above and high.point:find("^TOP"), "high row: below it")
        end)
        ItemRefTooltip = saved
        if not okRun then error(err, 0) end
    end)

    test("GF-UI-V 4 刊登 類型: says it comes from the item; the item's type when known", function()
        local ns = login()
        local UI = ns.SupplyUI
        UI.openForm()
        local f = UI.form()
        eq(f.typeText._text, UI.TYPE_HINT.none, "no item yet: 選了物品後自動帶出")
        ok(f.typeHint, "shown as a hint (grey)")
        eq((UI.typeLineFor({ state = "loading" })), UI.TYPE_HINT.loading, "loading")
        eq((UI.typeLineFor({ state = "ready", typeText = "商品｜草藥" })), "商品｜草藥", "known")
        UI.setTypeLine({ state = "ready", typeText = "商品｜草藥" })
        eq(f.typeText._text, "商品｜草藥", "the item's type")
        ok(not f.typeHint, "white, not a hint")
        UI.setFormItem(nil)
        eq(f.typeText._text, UI.TYPE_HINT.none, "item cleared: the hint again")
    end)

    test("GF-UI-V 4b the toolkit's menus light under the mouse (drop-downs, right-click menus)", function()
        local ns = login()
        -- A drop-down (找物品's 全部類型 is one of these).
        local chosen
        local b = ns.choiceButton(UIParent, 140, 0, 0, function()
            return { { value = nil, text = "全部類型" }, { value = 7, text = "商品" } }
        end, function(v) chosen = v end, "全部類型")
        wow.click(b)
        ok(b.menu:IsShown(), "open")
        local it = b.menu.items[2]
        ok(it.gfMenuHover and #it.gfMenuHover == 2, "hover art made")
        ok(not it.gfMenuHover[1]:IsShown(), "dark before the mouse")
        it:GetScript("OnEnter")(it)
        ok(it.gfMenuLit and it.gfMenuHover[1]:IsShown() and it.gfMenuHover[2]:IsShown(), "lit under the mouse")
        eq(it.gfMenuHover[2]._texture, ns.Framework.MENU_HOVER_ART, "the game's list highlight")
        it:GetScript("OnLeave")(it)
        ok(not it.gfMenuLit and not it.gfMenuHover[1]:IsShown(), "dark again when the mouse leaves")
        wow.click(it)
        eq(chosen, 7, "still chooses")
        -- A right-click menu: items light; a header line stays dark.
        local m = ns.showMenu(UIParent, { { text = "標題", header = true, fn = function() end }, { text = "動作", fn = function() end } })
        local h, a = m.items[1], m.items[2]
        h:GetScript("OnEnter")(h); a:GetScript("OnEnter")(a)
        ok(not h.gfMenuLit, "the header line stays dark")
        ok(a.gfMenuLit, "an item lights")
        if ns.Framework.closeMenu then ns.Framework.closeMenu() end
    end)

    test("GF-UI-V 7 the world map: the toolkit stays (behind it), ESC closes the map first, not closed by the map", function()
        local ns = login()
        local F = ns.Framework
        local wm = CreateFrame("Frame", "WorldMapFrame", UIParent)
        wm:Hide()
        local okRun, err = pcall(function()
            F.mapHooked = nil
            ok(F.hookMap(), "hooked once the map exists")
            F.open("roster")
            local win = _G[F.WINDOW_NAME]
            local strata = win:GetFrameStrata()
            local c = ns.escCatcher()
            ok(c and c:IsShown(), "the ESC catcher is up")
            wm:Show(); wm:GetScript("OnShow")(wm)
            ok(F.isShown(), "the toolkit stays open")
            eq(win:GetFrameStrata(), F.BEHIND_STRATA, "behind the map")
            ok(not c:IsShown(), "ESC belongs to the map while it is open")
            -- The client hiding every window for the map is not ESC.
            c:Show(); c:Hide()
            ok(F.isShown(), "not closed by the client's close-all while the map is open")
            wm:Hide(); wm:GetScript("OnHide")(wm)
            ok(F.isShown(), "still open after the map")
            eq(win:GetFrameStrata(), strata, "its strata back")
            ok(c:IsShown(), "ESC is ours again")
            -- A real ESC with no map: the window closes.
            c:Hide()
            ok(not F.isShown(), "ESC closes it")
        end)
        WorldMapFrame = nil
        F.mapHooked = nil
        if not okRun then error(err, 0) end
    end)

    test("GF-UI-V 6 調貨看板: the list takes the page; who / 可申領 / 交易條件 on the row; a click opens the detail window next to it", function()
        local ns = login()
        local UI, L = ns.SupplyUI, ns.SupplyListings
        ns.Framework.open("supply")
        -- The row's own words (made-up people, no game).
        local function person(name, dir, qty, terms, online)
            return { member = { name = name .. "-測試伺服器", online = online }, direction = dir, qty = qty,
                manual = terms and { terms = terms, quantity = qty, note = "" } or nil, auto = not terms, fresh = "fresh" }
        end
        local it = { itemID = 2589, others = { person("測試甲", "need", 3, "negotiable", true), person("測試乙", "offer", 2, "negotiable"),
            person("測試丙", "offer", 1) }, needs = { 1 }, offers = { 1, 2 }, onlineCount = 1 }
        eq(UI.whoText(it), "測試甲 徵求 3、測試乙 供應 2 等 3 位", "刊登人: two names, then how many")
        eq(UI.termsSummary(it), L.termsText("negotiable", nil, true), "交易條件: the one they share")
        it.others[3].manual = { terms = "free", quantity = 1, note = "" }; it.others[3].auto = nil
        eq(UI.termsSummary(it), UI.TERMS_MANY, "two kinds: 多種（點列看）")
        eq(UI.termsSummary({ others = { person("測試丁", "offer", 1) } }), "", "自動 only: empty")
        -- The header: the full width, nine columns, none overlapping.
        UI.showTab("guild")
        ok(UI.state.wide and not UI.divider:IsShown(), "wide, no divider")
        local names = {}
        for i = 1, #UI.HEADINGS_WIDE.guild do names[i] = UI.header.cells[i]._text end
        eq(table.concat(names, ","), "物品,徵求,會友手上,臨時黑箱,公會倉庫,可申領,在線,時效,刊登人,交易條件", "the columns (GF-063-B: one per place)")
        -- Rows from the board: a click opens the window next to the row; the buttons are in it.
        local items = {}
        for i = 1, 40 do
            items[i] = { itemID = 2589 + i, item = { itemID = 2589 + i, others = { person("測試甲", "need", i, "negotiable", true) },
                needs = { 1 }, offers = {}, onlineCount = 1 }, cells = { "1 位", "", "", "", "1 位", "近期", "測試甲 徵求 " .. i, "面議" }, tip = {} }
        end
        UI.state.items, UI.state.base, UI.state.offset = items, items, 0
        UI.drawList()
        local row = UI.rows()[3]
        ok(row:IsShown() and row.cells[8]._text == "測試甲 徵求 3", "刊登人 on the row")
        ok(not UI.detailPop:IsShown(), "nothing open yet")
        wow.click(row)
        ok(UI.detailPop:IsShown(), "the detail window opens")
        eq(UI.detailPop._points[1][2], _G[ns.Framework.WINDOW_NAME], "GF-UI-V2: on the toolkit window's right")
        eq(UI.detailPop.row, row, "for the clicked row")
        local contact = UI.detailRowList()[1].contact
        ok(contact:IsShown() and contact._parent._parent == UI.detailPop, "聯絡 in the window")
        -- A row with nothing more: no window.
        items[5].item.others = {}
        items[5].people = nil
        UI.select(5)
        ok(not UI.detailPop:IsShown(), "a row without people opens nothing")
        -- The page closes: the window goes with it.
        UI.select(3)
        ok(UI.detailPop:IsShown(), "open again")
        ns.Framework.panel("supply"):Hide()
        ok(not UI.detailPop:IsShown(), "closed with the page")
        ns.Framework.panel("supply"):Show()
        -- D14: scrolling a long list never makes new row frames.
        local before = #UI.rows()
        local t0 = os.clock()
        for _ = 1, 200 do UI.scroll(-1) end
        for _ = 1, 200 do UI.scroll(1) end
        eq(#UI.rows(), before, "the same pooled rows (" .. before .. ")")
        ok(before <= UI.ROWS, "no more frames than visible rows")
        ok(os.clock() - t0 < 2, "400 scrolls in under 2 s offline: " .. (os.clock() - t0))
    end)

    test("GF-UI-V 6b 我的刊登: 交易條件 and 備註 on the row; 修改／續期／結束 in the window", function()
        local ns = login()
        local UI = ns.SupplyUI
        ns.Framework.open("supply")
        UI.showTab("mine")
        local l = { id = 1, direction = "need", itemID = 2589, quantity = 2, category = "material", status = "active",
            terms = "negotiable", note = "要很多", expiresAt = ns.Share.serverNow() + 86400 * 3 }
        local d = { itemID = 2589, listing = l, cells = { "徵求 2", "啟用中", "剩 3 天", "面議", "要很多" }, tip = {} }
        UI.state.items, UI.state.base, UI.state.offset = { d }, { d }, 0
        UI.drawList()
        local names = {}
        for i = 1, #UI.HEADINGS_WIDE.mine do names[i] = UI.header.cells[i]._text end
        eq(table.concat(names, ","), "物品,類型／數量,狀態,時效,交易條件,備註", "the columns")
        eq(UI.rows()[1].cells[6]._text, "要很多", "備註 on the row")
        wow.click(UI.rows()[1])
        ok(UI.detailPop:IsShown(), "window")
        ok(UI.detail.edit:IsShown() and UI.detail.renew:IsShown() and UI.detail.finish:IsShown(), "修改／續期／結束 kept")
    end)

    -- GF-UI-V2 (owner 0.16.26: 「能否是右邊的開啟畫面? 這樣有點重疊且太大佔空間」).
    local function board(ns, n, people)
        local UI = ns.SupplyUI
        local function person(i)
            return { member = { name = "測試" .. i .. "-測試伺服器", online = true }, direction = "need", qty = i, auto = true, fresh = "fresh" }
        end
        local items = {}
        for i = 1, n do
            local others = {}
            for k = 1, people do others[k] = person(k) end
            items[i] = { itemID = 2589 + i, item = { itemID = 2589 + i, others = others, needs = { 1 }, offers = {}, onlineCount = 1 },
                cells = { "1 位", "", "", "", "1 位", "近期", "", "" }, tip = { "提示" } }
        end
        UI.state.items, UI.state.base, UI.state.offset = items, items, 0
        UI.drawList()
        return items
    end

    test("GF-UI-V2 1 細項 opens right of the toolkit window (outside when it fits, else inside its right edge), level with the row", function()
        local ns = login()
        local UI, F = ns.SupplyUI, ns.Framework
        F.open("supply"); UI.showTab("guild")
        board(ns, 5, 1)
        local win = _G[F.WINDOW_NAME]
        local row = UI.rows()[3]
        local UW = UIParent.GetWidth
        win.GetRight = function() return 1300 end
        win.GetTop = function() return 900 end
        row.GetTop = function() return 700 end
        local okRun, err = pcall(function()
            UIParent.GetWidth = function() return 2133 end -- room on the right
            wow.click(row)
            local p = UI.detailPop._points[1]
            eq(p[1] .. ">" .. p[3], "TOPLEFT>TOPRIGHT", "outside the window's right edge")
            eq(p[2], win, "on the toolkit window"); eq(p[4], UI.POP_GAP, "a small gap")
            eq(p[5], -200, "level with the row (200 under the window's top)")
            eq(UI.detailPop.side, "outside", "outside")
            UIParent.GetWidth = function() return 1365 end -- no room
            wow.click(row)
            p = UI.detailPop._points[1]
            eq(p[1] .. ">" .. p[3], "TOPRIGHT>TOPRIGHT", "inside, against the window's right edge")
            eq(p[4], -UI.POP_INSET, "inset")
            ok(UI.detailPop._clamped ~= false, "clamped to the screen")
        end)
        UIParent.GetWidth = UW
        if not okRun then error(err, 0) end
    end)

    test("GF-UI-V2 2 細項 is as tall as its content: a listing's lines and buttons; few people; many people scroll", function()
        local ns = login()
        local UI = ns.SupplyUI
        ns.Framework.open("supply")
        UI.showTab("mine")
        local l = { id = 1, direction = "need", itemID = 2589, quantity = 2, category = "material", status = "active",
            terms = "negotiable", note = "要很多", expiresAt = ns.Share.serverNow() + 86400 * 3 }
        local d = { itemID = 2589, listing = l, cells = { "徵求 2", "啟用中", "剩 3 天", "面議", "要很多" }, tip = {} }
        UI.state.items, UI.state.base, UI.state.offset = { d }, { d }, 0
        UI.drawList()
        wow.click(UI.rows()[1])
        local h = UI.detailPop._h
        ok(h < 260, "a listing: a few lines and the buttons, no big empty part: " .. h)
        local e = UI.detail.edit._points[1]
        ok(e[5] > -(h - ns.BUTTON_H), "修改 inside the window, right under the lines")
        eq(UI.detailPop._w, UI.POP_W_MIN, "no room for a scroll bar it does not need")
        -- Two people: short, no scroll bar.
        UI.showTab("guild")
        board(ns, 3, 2)
        wow.click(UI.rows()[1])
        ok(UI.detailPop._h < 300, "two people: short: " .. UI.detailPop._h)
        ok(not UI.detailBar:IsShown(), "no scroll bar")
        -- Twelve people: as tall as it may get, the scroll bar shown.
        board(ns, 3, 12)
        wow.click(UI.rows()[2])
        ok(UI.detailPop._h > 400 and UI.detailPop._h <= UI.POP_H, "tall, at most POP_H: " .. UI.detailPop._h)
        ok(UI.detailBar:IsShown(), "the scroll bar")
        eq(UI.detailPop._w, UI.POP_W, "with room for it")
    end)

    test("GF-UI-V2 3 no tooltip over 細項: the opened row shows none; its item is on the window's icon, left of the window", function()
        local ns = login()
        local UI = ns.SupplyUI
        ns.Framework.open("supply"); UI.showTab("guild")
        board(ns, 4, 1)
        local row = UI.rows()[2]
        row:GetScript("OnEnter")(row)
        eq(GameTooltip._owner, row, "before: the row's tooltip")
        wow.click(row)
        ok(not GameTooltip:IsShown(), "the click hides it")
        GameTooltip._owner = nil
        row:GetScript("OnEnter")(row)
        ok(GameTooltip._owner ~= row, "the opened row: no tooltip over the window")
        local other = UI.rows()[3]
        other:GetScript("OnEnter")(other)
        eq(GameTooltip._owner, other, "other rows keep theirs")
        local hit = UI.detail.iconHit
        hit:GetScript("OnEnter")(hit)
        local p = GameTooltip._points[1]
        eq(p[1] .. ">" .. p[3], "TOPRIGHT>TOPLEFT", "the item's tooltip left of the window")
        eq(p[2], UI.detailPop, "beside 細項, never over it")
        -- 0.16.26's 「behind the profession window / map」 still covers it; the tab change closes it.
        ns.Framework.gameWindowShown("trade")
        eq(UI.detailPop:GetFrameStrata(), ns.Framework.BEHIND_STRATA, "behind the profession window")
        ns.Framework.gameWindowClosed("trade")
        ok(UI.detailPop:GetFrameStrata() ~= ns.Framework.BEHIND_STRATA, "back")
        UI.showTab("mine")
        ok(not UI.detailPop:IsShown(), "another tab closes it")
    end)
end
