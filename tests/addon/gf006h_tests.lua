-- GF-006-H (owner 0.16.36, screenshots: 「如果一個配方很多人會的顯示是否不容易
-- 且點選後的子視窗感覺這樣也容易遮擋 … 讓右邊有一個細節窗」): 工匠配方 is a list on
-- the left and a fixed detail pane on the right. A row says the first crafter
-- and 「等 N 人」; a click shows the recipe in the pane (materials, the game's
-- text, every crafter with their fee; a click on one picks him for 下單).
-- No big row tooltip and no pinned recipe window any more.
-- Offline only; not checked in the Forever client. Made-up names and GUIDs.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareLogin, shareFrom, rMsg = T.shareLogin, T.shareFrom, T.rMsg
    local PEER = T.PEER
    local say = T.realPrint or print

    local SKILL, RECIPE, OTHER = 164, 2660, 2661
    local ORE, STONE, LONG_MAT, OUTPUT = 2770, 2835, 4400, 2862
    local MAT_NAMES = { [ORE] = "銅礦石", [STONE] = "劣質的石頭", [LONG_MAT] = "非常非常長的測試用材料名字甲乙丙", [OUTPUT] = "粗製磨刀石" }
    local LONG_RECIPE = "測試用的配方名字非常非常非常長一二三四五六七八九十"
    local DESC = "使用：讓一把近戰武器的傷害提高 2 點，持續 30 分鐘。\n這是測試用的第二行說明，夠長才會換行：甲乙丙丁戊己庚辛壬癸。\n第三行。\n第四行，讓說明一定要捲動。"

    local function has(s, sub) return tostring(s):find(sub, 1, true) ~= nil end
    local function guidOf(i) return string.format("Player-0000-%08X", 0x200 + i) end
    -- The default roster plus n crafters (every third online). Names: 「工匠01」…;
    -- long = one 6-character name (the longest a character name gets here).
    local function rosterWith(n, long)
        local r = wow.defaultRoster()
        for i = 1, n do
            local name = (long and i == n) and "綠皮獠牙隊長" or string.format("工匠%02d", i)
            r[#r + 1] = { name = name .. "-測試伺服器", rank = "會員", level = 60, class = "戰士", classToken = "WARRIOR",
                zone = "奧格瑪", online = i % 3 == 0, guid = guidOf(i) }
        end
        return r
    end
    -- Log in with n crafters of RECIPE (and OTHER for the first two), the names,
    -- materials and the game's text the client would give.
    local function setup(n, opts)
        opts = opts or {}
        local ns = shareLogin({ roster = rosterWith(n, opts.long) })
        local S = ns.Share
        local t = wow.state.now - 600
        for i = 1, n do
            local ids = { RECIPE }
            if i <= 2 then ids[2] = OTHER end
            shareFrom(ns, PEER, (rMsg(ns, S.authorOf(guidOf(i)), SKILL, t, ids)))
        end
        local get = C_Spell.GetSpellName
        C_Spell.GetSpellName = function(id) if opts.long and id == RECIPE then return LONG_RECIPE end return get(id) end
        C_Spell.GetSpellDescription = function(id) if id == RECIPE then return DESC end return nil end
        C_Item = { GetItemNameByID = function(id) return MAT_NAMES[id] end,
            GetItemCount = function(id) return id == ORE and 1 or 0 end, GetItemIconByID = function() return 134400 end }
        local mats = { { id = ORE, n = 2 }, { id = STONE, n = 1 } }
        if opts.manyMats then
            for k = 1, 5 do mats[#mats + 1] = { id = LONG_MAT + k, n = k } ; MAT_NAMES[LONG_MAT + k] = "材料" .. k end
            mats[#mats + 1] = { id = LONG_MAT, n = 12 }
        end
        ns.Prices.storeReagents(RECIPE, { output = OUTPUT, yield = 1, list = mats })
        ns.Recipes.show(nil, SKILL)
        return ns
    end
    local function rowOf(ns, id)
        local R = ns.Recipes
        for i, d in ipairs(R.shownRows()) do
            if d.id == id then
                local sc = R.scrollFrame()
                if sc and sc.SetVerticalScroll then sc:SetVerticalScroll((i - 1) * 36); R.layoutRows() end
                for _, r in ipairs(R.rowFrames()) do if r:IsShown() and r.data and r.data.id == id then return r end end
            end
        end
    end
    local function click(ns, id)
        local r = rowOf(ns, id)
        assert(r, "no row for " .. tostring(id))
        return r._scripts.OnClick(r, "LeftButton"), r
    end
    -- Every crafter name in the pane, scrolling its list from the top.
    local function paneNames(ns)
        local d = ns.Recipes.detail
        local out = {}
        d.crafterBar.scrollTo(0)
        local seen = {}
        while true do
            for _, r in ipairs(d.crafters) do
                if r:IsShown() and r.member and not seen[r.member.guid] then
                    seen[r.member.guid] = true
                    out[#out + 1] = r.member
                end
            end
            if not d.crafterBar.scrollBy(ns.Recipes.DETAIL_CRAFTERS) then break end
        end
        d.crafterBar.scrollTo(0)
        return out
    end
    local function services(ns, guid, on)
        local sv = ns.Orders.encodeServices({ active = { [SKILL] = on or nil }, fees = { [SKILL] = 3500 }, recipeFees = {}, recipeSkill = {} })
        local a = ns.Share.authorOf(guid)
        ns.Orders.ledger:offer(a, "O", ns.Share.serverNow(), ns.Share.hash(sv), sv)
    end

    ---------------------------------------------------------------------------
    -- 1. The row: the first crafter and 等 N 人
    ---------------------------------------------------------------------------

    test("gf006h GF-006-H row: 第一位 + 等 N 人 (taking orders and online first); one crafter: the name alone", function()
        local ns = setup(3)
        services(ns, guidOf(1), true) -- 工匠01 offline, taking orders: first
        ns.Recipes.refresh()
        local r = rowOf(ns, RECIPE)
        local text = r.who:GetText()
        ok(has(text, "工匠01") and has(text, "等 3 人"), "first and 等 3 人: " .. text)
        ok(not has(text, "工匠02") and not has(text, "、"), "no second name, no 、")
        ok(not r.who:IsTruncated(), "not cut")
        eq(ns.Recipes.crafterText({ { name = "甲-x" } }), "甲", "one: the name alone")
        -- OTHER: 工匠01, 工匠02 (two).
        ok(has(rowOf(ns, OTHER).who:GetText(), "等 2 人"), "two: 等 2 人")
        -- The widest: a hammer, a 6-character name and 等 26 人 fits 196 px.
        local hammer = ns.OrdersUI.tex("hammer", 16) .. " "
        r.who:SetText(hammer .. "綠皮獠牙隊長" .. string.format(ns.Recipes.MORE_TEXT, 26))
        ok(not r.who:IsTruncated(), "hammer + 6 characters + 等 26 人 fits: " .. wow.textWidth(r.who:GetText(), r.who._font))
    end)

    ---------------------------------------------------------------------------
    -- 2. The pane: what a click shows
    ---------------------------------------------------------------------------

    test("gf006h GF-006-H pane: a click shows name, profession, materials with bags, the game's text, every crafter in order", function()
        local ns = setup(8)
        local R = ns.Recipes
        services(ns, guidOf(4), true) -- 工匠04: taking orders, offline (i % 3 ~= 0)
        services(ns, guidOf(6), true) -- 工匠06: taking orders, online
        R.refresh()
        local d = R.detail
        ok(d.hint:IsShown() and d.hint:GetText() == "點左邊的配方看細節", "nothing chosen: the hint")
        ok(not d.order:IsShown() and not d.whoHead:IsShown(), "and nothing else")
        eq(select(1, click(ns, RECIPE)), nil, "clicked")
        eq(R.selection.id, RECIPE, "chosen")
        ok(not d.hint:IsShown(), "hint gone")
        eq(d.name:GetText(), "粗製磨刀石", "name")
        ok(has(d.prof:GetText(), "鍛造"), "profession: " .. tostring(d.prof:GetText()))
        eq(d.matHead:GetText(), "材料（背包／需要）", "the column says what the numbers are")
        eq(d.mats[1].name:GetText(), "銅礦石", "material 1")
        eq(d.mats[1].count:GetText(), "1/2", "1 in my bags of 2 needed")
        eq(d.mats[2].name:GetText(), "劣質的石頭", "material 2")
        eq(d.mats[2].count:GetText(), "0/1", "none in my bags")
        eq(d.icon.itemID, OUTPUT, "the product's icon shows the item")
        ok(has(d.desc:GetText(), "傷害提高 2 點") and has(d.desc:GetText(), "第四行"), "the game's text, whole")
        eq(d.whoHead:GetText(), "會做的人（8）", "count")
        local names = {}
        for _, m in ipairs(paneNames(ns)) do names[#names + 1] = ns.shortName(m.name) end
        eq(#names, 8, "every crafter (the 3rd and later too)")
        eq(names[1], "工匠06", "taking orders and online first")
        eq(names[2], "工匠04", "taking orders, offline next")
        ok(names[3] == "工匠03" or names[3] == "工匠09", "then online: " .. names[3])
        -- Fees per crafter.
        local fee
        for _, r in ipairs(d.crafters) do if r.member and r.member.guid == guidOf(6) then fee = r.fee:GetText() end end
        ok(fee and has(fee, "35"), "工匠06's fee: " .. tostring(fee))
        -- The selected row is marked; another click moves the mark.
        local row = rowOf(ns, RECIPE)
        ok(row.selFill:IsShown() and row.selBar:IsShown(), "the chosen row is marked")
        click(ns, OTHER)
        ok(not rowOf(ns, RECIPE).selFill:IsShown(), "mark moved off")
        ok(rowOf(ns, OTHER).selFill:IsShown(), "onto the new one")
        eq(d.whoHead:GetText(), "會做的人（2）", "the pane follows")
        eq(d.matEmpty:IsShown(), true, "materials not known yet: says so")
        ok(has(d.matEmpty:GetText(), "已向線上會友詢問"), "asked")
    end)

    test("gf006h GF-006-H pane: 25 crafters scroll, each takes its click; the picked one gets the order", function()
        local ns = setup(25)
        local R, K = ns.Recipes, GFTESTL_KIT
        click(ns, RECIPE)
        local d = R.detail
        eq(#paneNames(ns), 25, "all 25 by scrolling")
        ok(d.crafterBar.scrollable, "the bar scrolls")
        -- Every crafter row in view takes a click at its middle, at every offset.
        local checked = 0
        d.crafterBar.scrollTo(0)
        repeat
            for _, r in ipairs(d.crafters) do
                if r:IsShown() then
                    local rc = K.rectOf(r)
                    eq(K.hitAt((rc.l + rc.r) / 2, (rc.t + rc.b) / 2), r, "crafter row takes the click: " .. ns.shortName(r.member.name))
                    checked = checked + 1
                end
            end
        until not d.crafterBar.scrollBy(1)
        ok(checked >= 25, "rows checked: " .. checked)
        -- The wheel over the rows scrolls them.
        d.crafterBar.scrollTo(0)
        d.crafters[1]._scripts.OnMouseWheel(d.crafters[1], -1)
        eq(d.crafterBar.offset, 1, "wheel down: one row")
        -- Pick 工匠20, order from the pane: the form starts with him.
        local target
        for o = 0, 25 do
            d.crafterBar.scrollTo(o)
            for _, r in ipairs(d.crafters) do if r.member and r.member.guid == guidOf(20) then target = r end end
            if target then break end
        end
        ok(target, "工匠20 in view")
        target._scripts.OnClick(target, "LeftButton")
        eq(R.selection.pick, guidOf(20), "picked")
        ok(target.selFill:IsShown(), "marked")
        eq(d.pickLine:GetText(), "下單給：工匠20", "the line says so")
        d.order._scripts.OnClick(d.order)
        local draft = ns.OrdersUI.draft()
        eq(draft and draft.crafter, ns.Share.authorOf(guidOf(20)), "the order form: 工匠20")
        _G[ns.OrdersUI.POPUP_NAME]:Hide()
        -- The row's own 下單 of the chosen recipe also takes him.
        rowOf(ns, RECIPE).order._scripts.OnClick(rowOf(ns, RECIPE).order)
        eq(ns.OrdersUI.draft().crafter, ns.Share.authorOf(guidOf(20)), "row 下單: 工匠20 too")
        _G[ns.OrdersUI.POPUP_NAME]:Hide()
        -- Click him again: not picked; 下單 as before (nobody taking orders: a guild order).
        target._scripts.OnClick(target, "LeftButton")
        eq(R.selection.pick, nil, "unpicked")
        ok(has(d.pickLine:GetText(), "點一位工匠"), "the hint again")
        d.order._scripts.OnClick(d.order)
        eq(ns.OrdersUI.draft().crafter, "*", "as before: 公會單")
        _G[ns.OrdersUI.POPUP_NAME]:Hide()
        -- Right-click an online one: 密語.
        d.crafterBar.scrollTo(0)
        local online
        for _, r in ipairs(d.crafters) do if r.member and r.member.online then online = r; break end end
        local told
        _G.ChatFrame_SendTellWithMessage = function(name) told = name end
        online._scripts.OnClick(online, "RightButton")
        local menu = _G[ns.Framework.MENU_NAME]
        ok(menu and menu:IsShown(), "whisper menu")
        wow.click(menu.items[1])
        ok(has(told, ns.shortName(online.member.name)), "whisper to him: " .. tostring(told))
        _G.ChatFrame_SendTellWithMessage = nil
    end)

    test("gf006h GF-006-H pane: a search or filter that drops the chosen recipe empties it; one that keeps it keeps it", function()
        local ns = setup(3)
        local R = ns.Recipes
        click(ns, RECIPE)
        local box = R.searchBox
        box:SetText("磨刀")
        box._scripts.OnTextChanged(box)
        R.refresh()
        eq(R.selection.id, RECIPE, "still listed: still chosen")
        ok(R.detail.order:IsShown(), "pane kept")
        box:SetText("鎖甲")
        box._scripts.OnTextChanged(box)
        R.refresh()
        eq(R.selection.id, nil, "gone from the list: nothing chosen")
        ok(R.detail.hint:IsShown(), "the hint")
        ok(not R.detail.whoHead:IsShown(), "pane empty")
        box:SetText("")
        box._scripts.OnTextChanged(box)
        R.refresh()
        click(ns, RECIPE)
        R.crafterChoice.setValue(guidOf(3))
        R.state.guid = guidOf(3)
        R.refresh()
        eq(R.selection.id, RECIPE, "工匠03 makes it: kept")
        eq(R.detail.whoHead:GetText(), "會做的人（1）", "only 工匠03 now")
        -- A picked crafter filtered away is unpicked.
        R.state.guid = nil; R.refresh()
        local d = R.detail
        for _, r in ipairs(d.crafters) do if r.member and r.member.guid == guidOf(1) then r._scripts.OnClick(r, "LeftButton") end end
        eq(R.selection.pick, guidOf(1), "picked 工匠01")
        R.state.guid = guidOf(3); R.refresh()
        eq(R.selection.pick, nil, "filtered away: unpicked")
    end)

    ---------------------------------------------------------------------------
    -- 3a. The row's basic tooltip (owner 2026-12-02): what, and where
    ---------------------------------------------------------------------------

    local function tipText()
        local out = {}
        for _, l in ipairs(GameTooltip._lines or {}) do out[#out + 1] = tostring(l.text) end
        return table.concat(out, "\n")
    end
    -- The mock has no screen edges: give the window, the row and the screen
    -- theirs (GF-TEST-L's rectangles), and the tooltip a width.
    local function edges(ns, f, dx)
        local K = GFTESTL_KIT
        f.GetLeft = function(self) return K.rectOf(self).l + (dx or 0) end
        f.GetRight = function(self) return K.rectOf(self).r + (dx or 0) end
        f.GetTop = function(self) return K.rectOf(self).t end
        f.GetBottom = function(self) return K.rectOf(self).b end
    end

    test("gf006h GF-006-H row tooltip: only the basics (name, materials, one line); left or right of the window, never over the list or the pane", function()
        local ns = setup(8)
        local R, K = ns.Recipes, GFTESTL_KIT
        local r = rowOf(ns, RECIPE)
        ok(r._scripts.OnEnter, "the row has a tooltip again")
        r._scripts.OnEnter(r)
        local text = tipText()
        ok(has(text, "粗製磨刀石"), "the name: " .. text)
        ok(has(text, "銅礦石") and has(text, "劣質的石頭"), "the materials")
        ok(has(text, R.ROW_TIP_HINT), "one line: 點一下在右邊看細節")
        for i = 1, 8 do ok(not has(text, string.format("工匠%02d", i)), "no crafter name in it") end
        ok(not has(text, "會做的人") and not has(text, "工錢") and not has(text, "下單"), "no crafters, fees or how-to lines")
        eq(#(GameTooltip._lines or {}), 4, "four lines: name, two materials, the hint")
        -- With the game's own tooltip (SetSpellByID), that and the one line.
        GameTooltip.SetSpellByID = function(self, id) self:AddLine("遊戲的配方說明 " .. id) end
        GameTooltip.NumLines = function(self) return #self._lines end
        r._scripts.OnEnter(r)
        ok(has(tipText(), "遊戲的配方說明 " .. RECIPE) and has(tipText(), R.ROW_TIP_HINT), "the game's text and the hint")
        eq(#GameTooltip._lines, 2, "nothing else")
        GameTooltip.SetSpellByID, GameTooltip.NumLines = nil, nil
        -- Where: the window, the row and the screen with edges.
        local win = _G[ns.Framework.WINDOW_NAME]
        local wr = K.rectOf(win)
        ok(wr, "the window has a place")
        edges(ns, win); edges(ns, r)
        local uw, tw = UIParent.GetWidth, GameTooltip.GetWidth
        UIParent.GetWidth = function() return 1920 end
        GameTooltip.GetWidth = function() return 300 end
        local function tipRect()
            local p = GameTooltip._points[1]
            local w, h = 300, 120
            local x, y = p[4], p[5]
            if p[1] == "RIGHT" then return { l = x - w, r = x, t = y + h / 2, b = y - h / 2 } end
            if p[1] == "LEFT" then return { l = x, r = x + w, t = y + h / 2, b = y - h / 2 } end
        end
        local function apart(a, b) return a.r <= b.l or b.r <= a.l or a.t <= b.b or b.t <= a.b end
        local function check(side, what)
            r._scripts.OnEnter(r)
            eq(r.tipSide, side, what .. ": side")
            local tr = tipRect()
            ok(tr, what .. ": placed on the screen")
            local rr = K.rectOf(r)
            ok(math.abs((tr.t + tr.b) / 2 - (rr.t + rr.b) / 2) < 1, what .. ": at the row's height")
            for name, f in pairs({ row = r, ["下單"] = r.order, pane = R.detail, window = win }) do
                local fr = K.rectOf(f)
                if f ~= win then fr = { l = fr.l + (win.GetLeft(win) - wr.l), r = fr.r + (win.GetLeft(win) - wr.l), t = fr.t, b = fr.b } end
                if f == win then fr = { l = win.GetLeft(win), r = win.GetRight(win), t = fr.t, b = fr.b } end
                ok(apart(tr, fr), what .. ": not over the " .. name)
            end
            ok(tr.l >= 0 and tr.r <= 1920, what .. ": on the screen")
        end
        say(string.format("     GF-006-H row tooltip: window %d..%d of 1920; tooltip 300 wide", wr.l, wr.r))
        check(wr.l >= 306 and "left" or "right", "as placed")
        -- The window near the left edge: right of it.
        edges(ns, win, -(wr.l - 40)); edges(ns, r, -(wr.l - 40))
        check("right", "window at the left edge")
        -- The window as wide as the screen: beside the row (as every list).
        win.GetLeft = function() return 0 end
        win.GetRight = function() return 1920 end
        r._scripts.OnEnter(r)
        eq(r.tipSide, "row", "no room either side: beside the row")
        eq(GameTooltip._points[1][2], r, "on the row")
        win.GetLeft, win.GetRight, win.GetTop, win.GetBottom = nil, nil, nil, nil
        r.GetLeft, r.GetRight, r.GetTop, r.GetBottom = nil, nil, nil, nil
        UIParent.GetWidth, GameTooltip.GetWidth = uw, tw
        -- A click still only selects (nothing pinned), the tooltip is the same.
        eq(select(1, R.click(r, "LeftButton")), "select", "click: select")
    end)

    ---------------------------------------------------------------------------
    -- 3b. Filters when very many members make a recipe (owner 2026-12-02)
    ---------------------------------------------------------------------------

    test("gf006h GF-006-H filters with 200 crafters: 工匠 drop-down stays on screen, scrolls, the last one is clickable; 會做的人 too", function()
        local ns = setup(200)
        local R, K, W = ns.Recipes, GFTESTL_KIT, ns.Widgets
        services(ns, guidOf(5), true)   -- offline, taking orders
        services(ns, guidOf(6), true)   -- online, taking orders
        R.refresh()
        local dd = R.crafterChoice
        local items = dd.items
        ok(#items >= 201, "everyone in the list: " .. #items)
        eq(items[1].text, "全部", "全部 first")
        eq(items[2].value, guidOf(6), "taking orders and online next")
        eq(items[3].value, guidOf(5), "then taking orders")
        ok(has(items[2].text, "|T"), "a hammer in front")
        ok(items[4].online, "then online")
        ok(not items[#items].online and not items[#items].active, "the rest last")
        dd._scripts.OnClick(dd)
        ok(dd.isOpen(), "opened")
        local list = dd.list
        local shown = 0
        for _, row in ipairs(list.rows) do if row:IsShown() then shown = shown + 1 end end
        eq(shown, W.DROP_ROWS, "only " .. W.DROP_ROWS .. " lines")
        local lr = K.rectOf(list)
        ok(lr and lr.b >= 0 and lr.t <= 1080 and lr.l >= 0 and lr.r <= 1920, "on the screen: "
            .. (lr and string.format("%d..%d x %d..%d", lr.l, lr.r, lr.b, lr.t) or "?"))
        ok(list.down:IsShown(), "▼ shown")
        -- The wheel and ▼ go to the end; the last one is there and takes the click.
        list._scripts.OnMouseWheel(list, -1)
        eq(dd.offset, 3, "the wheel: three lines")
        local steps = 0
        while dd.offset < dd.maxOffset() and steps < 100 do list.down._scripts.OnClick(list.down); steps = steps + 1 end
        local last = items[#items]
        local lastRow
        for _, row in ipairs(list.rows) do if row:IsShown() and row.item == last then lastRow = row end end
        ok(lastRow, "the last one in view after " .. steps .. " clicks on ▼")
        local rr = K.rectOf(lastRow)
        eq(K.hitAt((rr.l + rr.r) / 2, (rr.t + rr.b) / 2), lastRow, "the last one takes the click")
        lastRow._scripts.OnClick(lastRow)
        ok(not dd.isOpen(), "closed after the pick")
        eq(R.state.guid, last.value, "chosen")
        for _, d in ipairs(R.shownRows()) do
            eq(#d.crafters, 1, "rows: only that crafter")
            eq(d.crafters[1].guid, last.value, "that crafter")
        end
        click(ns, RECIPE)
        eq(R.detail.whoHead:GetText(), "會做的人（1）", "the pane: only him")
        dd.choose(nil)
        eq(R.state.guid, nil, "全部 again")
        eq(R.detail.whoHead:GetText(), "會做的人（200）", "the pane: everyone")
        -- 會做的人 (我 / 別人): two lines, on the screen.
        local who = R.whoChoice
        who._scripts.OnClick(who)
        local menu = who.menu
        ok(menu and menu:IsShown(), "會做的人 list open")
        local mr = K.rectOf(menu)
        ok(mr and mr.b >= 0 and mr.r <= 1920, "會做的人 list on the screen (two lines: 我, 別人; it does not grow with the members)")
        ns.closeMenus()
    end)

    ---------------------------------------------------------------------------
    -- 3. Nothing covers the list any more
    ---------------------------------------------------------------------------

    test("gf006h GF-006-H no cover: no pinned recipe window; Shift-click links; right-click menu", function()
        local ns = setup(3)
        local R = ns.Recipes
        local pinned
        ItemRefTooltip = { SetOwner = function() end, SetHyperlink = function(_, h) pinned = h end, Show = function() end }
        local r = rowOf(ns, RECIPE)
        eq(select(1, R.click(r, "LeftButton")), "select", "a click selects")
        eq(pinned, nil, "no pinned recipe window")
        eq(R.ring, nil, "no ring")
        local calls = {}
        C_TradeSkillUI = C_TradeSkillUI or {}
        C_TradeSkillUI.GetRecipeLink = function(id) return "|Henchant:" .. id .. "|h[x]|h" end
        ChatEdit_InsertLink = function(link) calls[#calls + 1] = link; return true end
        IsShiftKeyDown = function() return true end
        eq(R.click(r, "LeftButton"), "link", "Shift-click: the link in chat")
        R.detail.icon._scripts.OnClick(R.detail.icon)
        eq(#calls, 2, "Shift-click on the pane's icon too")
        IsShiftKeyDown, ChatEdit_InsertLink, ItemRefTooltip = nil, nil, nil
        eq(R.click(r, "RightButton"), "menu", "right-click: the menu as before")
        ns.Framework.closeMenu()
        -- The item tooltip only on the pane's icons.
        R.detail.mats[1].icon._scripts.OnEnter(R.detail.mats[1].icon)
        eq(GameTooltip._owner, R.detail.mats[1].icon, "material icon: its tooltip")
        R.detail.mats[1].icon._scripts.OnLeave(R.detail.mats[1].icon)
    end)

    test("gf006h GF-006-H kept: name search (GF-006-E), 工匠 drop-down, Enter orders the first row", function()
        local ns = setup(4)
        local R = ns.Recipes
        local box = R.searchBox
        box:SetText("工匠02")
        box._scripts.OnTextChanged(box)
        R.refresh()
        local ids = {}
        for _, d in ipairs(R.shownRows()) do ids[#ids + 1] = d.id end
        table.sort(ids)
        eq(table.concat(ids, ","), RECIPE .. "," .. OTHER, "工匠02's two recipes")
        eq(#R.shownRows()[1].crafters, 1, "only 工匠02 on the row")
        box._scripts.OnEnterPressed(box)
        local draft = ns.OrdersUI.draft()
        ok(draft and _G[ns.OrdersUI.POPUP_NAME]:IsShown(), "Enter: the order form")
        eq(draft.crafter, ns.Share.authorOf(guidOf(2)), "with 工匠02")
        _G[ns.OrdersUI.POPUP_NAME]:Hide()
        box:SetText(""); box._scripts.OnTextChanged(box)
        R.state.guid = guidOf(4); R.refresh()
        eq(#R.shownRows(), 1, "工匠 drop-down: 工匠04's one recipe")
        R.state.guid = nil; R.refresh()
    end)

    ---------------------------------------------------------------------------
    -- 4. Layout (GF-TEST-L's checks): the list full, the pane full
    ---------------------------------------------------------------------------

    -- One-line texts that may end in 「…」 on purpose: the whole text is in the
    -- pane (list name and 會做的人), in the item's tooltip (a material's name),
    -- or in the crafter row's tooltip (name and fee).
    local function cutOk(ns, o)
        local p = o._parent
        if p and p.data and (p.name == o or p.who == o) then return "list row: the pane has it whole" end
        local d = ns.Recipes.detail
        for _, r in ipairs(d.mats) do if r.name == o then return "material: the item's tooltip on its icon" end end
        for _, r in ipairs(d.crafters) do if r.name == o or r.fee == o then return "crafter: the row's tooltip" end end
    end
    local function fit(ns, p, what)
        local K, cut, saved = GFTESTL_KIT, {}, {}
        for _, o in ipairs(wow.allObjects()) do
            if o._kind == "FontString" and o._fixedWidth and o._wordWrap == false and o:IsTruncated() and cutOk(ns, o) then
                cut[#cut + 1] = string.format("CUT-OK %s (%d > %d): %s", tostring(o._text):gsub("|T.-|t", "[icon]"),
                    wow.textWidth(o._text, o._font), o._fixedWidth, cutOk(ns, o))
                saved[o] = o._fixedWidth
                o._fixedWidth = nil
            end
        end
        local out = K.fitProblems(p)
        for o, w in pairs(saved) do o._fixedWidth = w end
        for _, c in ipairs(cut) do say("     " .. what .. " " .. c) end
        return out
    end

    test("gf006h GF-006-H layout: the list and the pane full (longest names, 8 materials, 4 lines of text, 25 crafters)", function()
        local ns = setup(25, { long = true, manyMats = true })
        local R, K = ns.Recipes, GFTESTL_KIT
        local p = ns.Framework.panel("recipes")
        p._gfTheme = ns.Theme.FONT.button
        services(ns, guidOf(25), true)
        R.refresh()
        click(ns, RECIPE)
        local d = R.detail
        eq(d.name:GetText(), LONG_RECIPE, "the longest name, whole in the pane")
        ok(d.matBar.scrollable, "8 materials scroll")
        -- The pane's widest rows: the long material at the top, the long name first.
        d.matBar.scrollTo(99) -- the last four: the long one is last
        local function check(what)
            local lay = K.layoutProblems(p)
            eq(table.concat(lay, " | "), "", what .. " layout")
            eq(table.concat(fit(ns, p, what), " | "), "", what .. " fit")
            local hits, n = K.hitProblems(p)
            eq(table.concat(hits, " | "), "", what .. " mouse")
            ok(n >= 10, what .. ": buttons pressed " .. n)
        end
        check("full")
        -- The long crafter name is shown, and whole.
        local longRow
        d.crafterBar.scrollTo(0)
        for _, r in ipairs(d.crafters) do if r.member and r.member.guid == guidOf(25) then longRow = r end end
        ok(longRow, "綠皮獠牙隊長 first (taking orders)")
        ok(not longRow.name:IsTruncated(), "6-character name + online icon fits")
        -- The list's row of the long recipe: cut on the row, whole in the pane.
        local row = rowOf(ns, RECIPE)
        ok(row.name:IsTruncated(), "the row cuts the longest name (by design)")
        eq(d.name._maxLines, 2, "the pane: up to two lines")
        ok(wow.textWidth(LONG_RECIPE, d.name._font) <= 2 * d.name._fixedWidth, "the longest name fits two lines: "
            .. wow.textWidth(LONG_RECIPE, d.name._font) .. " <= 2 x " .. d.name._fixedWidth)
        -- Every pane button and the pick line, then picked; scrolled to the end.
        d.crafters[2]._scripts.OnClick(d.crafters[2], "LeftButton")
        d.crafterBar.scrollTo(99)
        check("picked, scrolled")
        -- My own recipe: 製作 and 我的工錢 in the pane, side by side.
        R.select({ id = 2149, name = "粗糙皮靴", skill = 165, crafters = { { name = "測試甲-測試伺服器", guid = "Player-0000-0000000A", self = true, online = true } }, mine = true })
        ok(d.craft:IsShown() and d.order:IsShown() and d.order:GetText() == "我的工錢", "製作 + 我的工錢")
        local a, b = K.rectOf(d.craft), K.rectOf(d.order)
        ok(a.r <= b.l, "製作 left of 我的工錢")
        eq(table.concat(K.layoutProblems(d), " | "), "", "own recipe: pane layout")
        -- Nothing chosen: the hint in the middle of the pane.
        R.select(nil)
        eq(table.concat(K.layoutProblems(p), " | "), "", "empty pane: layout")
        -- The list's right edge stays left of the pane (its scroll bar between).
        local sc = K.rectOf(R.rowFrames()[1])
        local pane = K.rectOf(d)
        ok(sc.r + 6 <= pane.l, "list rows end before the pane: " .. (pane.l - sc.r))
    end)

    ---------------------------------------------------------------------------
    -- 5. Speed: 1,000 members (D14 performance style)
    ---------------------------------------------------------------------------

    test("gf006h GF-006-H performance: 1,000 crafters of one recipe: a click and a redraw", function()
        local ns = setup(999)
        local R = ns.Recipes
        local d0 = R.index()
        ok(d0 and d0[SKILL] and #d0[SKILL].recipes[RECIPE] >= 999, "999 crafters in the index")
        R.refresh()
        local row = rowOf(ns, RECIPE) -- scrolled to it first; only the click is timed
        local c0 = os.clock()
        R.click(row, "LeftButton")
        local clickMs = (os.clock() - c0) * 1000
        eq(R.detail.whoHead:GetText(), "會做的人（999）", "every one counted")
        c0 = os.clock()
        R.refresh()
        local refreshMs = (os.clock() - c0) * 1000
        local worst = 0
        for k = 1, 40 do
            c0 = os.clock(); R.detail.crafterBar.scrollTo(k * 24); worst = math.max(worst, (os.clock() - c0) * 1000)
        end
        say(string.format("     GF-006-H timing: click %.1f ms, redraw with the pane %.1f ms, pane scroll step worst %.1f ms (999 crafters)",
            clickMs, refreshMs, worst))
        ok(clickMs < 16, "a click within a frame")
        ok(worst < 16, "a scroll step within a frame")
        eq(R.SEARCH_DELAY, 0.15, "typing still waits 0.15 s")
    end)
end
