-- GF-053-A: 名冊「更多篩選」的龍火護符 (owner 2026-12-27 「篩選器加上龍火護符。
-- 另外是否可以有個符合遊戲龍火護符的標記?」). GF-061-A (D-038 「只需要統計有或
-- 沒有」): three boxes (有／沒有／還沒標; 任務做完但身上沒有 is 沒有), several at
-- once, with every other filter; and the game's own icon of item 16309 in 等級
-- for 有 only. The 龍火護符 window (test 9) is gone: the roster shows it.
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D, E, F = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E", "0000-0000000F"
    local AMULET, ICON = 16309, 134335

    local game
    local function installGame()
        C_Item = {
            GetItemCount = function(id) if id ~= AMULET then return 0 end return game.bags or 0 end,
            RequestLoadItemDataByID = function() end,
            GetItemIconByID = function(id)
                game.iconAsks = (game.iconAsks or 0) + 1
                if id ~= AMULET then return nil end
                return game.icon
            end,
        }
        C_QuestLog = { IsQuestFlaggedCompleted = function() return false end }
    end
    local function removeGame() C_Item, C_QuestLog = nil, nil end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end

    local function member(name, a, level, online)
        return { name = wow.serverName(name .. "-測試伺服器", "測試伺服器"), rank = "會員", level = level, class = "戰士",
            classToken = "WARRIOR", zone = "奧格瑪", online = online ~= false, guid = "Player-" .. a }
    end
    -- 甲 (me, A) 32 online; 乙 (B) 60 online; 丙 (C) 25 offline; 丁 (D) 12 offline;
    -- 戊 (E) 60 online; 己 (F) 60 offline, a long name.
    local function roster()
        local r = wow.defaultRoster()
        r[#r + 1] = member("測試戊", E, 60)
        local long = wow.longMember()
        long.guid, long.level, long.online = "Player-" .. F, 60, false
        r[#r + 1] = long
        return r
    end
    local function login(opts)
        opts = opts or {}
        game = { bags = opts.bags or 0, icon = opts.icon == nil and ICON or (opts.icon or nil) }
        wow.reset({ roster = opts.roster or roster() })
        installGame()
        local ns = wow.login(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        wow.advance(25)
        return ns
    end
    local function T0() return math.floor(wow.state.now) end
    local function offer(ns, a, v, t)
        local r = ns.Share.offer(a, "AT", t or T0(), ns.Share.hash(v), v, true, a)
        wow.advance(0.3)
        return r
    end
    -- 乙 有 (its toolkit), 丙 任務做完, 丁 沒有, 己 有; 甲 (me) 沒有 (bags 0); 戊 not known.
    local function answers(ns)
        offer(ns, B, "1;o=h"); offer(ns, C, "1;o=q"); offer(ns, D, "1;o=n"); offer(ns, F, "1;o=h")
    end
    local function openPage(ns)
        ns.Framework.open("roster")
        ns.UI.refresh(true)
        return ns.UI
    end
    local function tick(UI, k) UI.amuletChecks[k]._scripts.OnClick(UI.amuletChecks[k]) end
    local function count(UI) return UI.countText:GetText() end
    local function shownNames(UI)
        local out = {}
        for _, r in ipairs(UI.rows()) do if r:IsShown() and r.member then out[#out + 1] = r.member.name end end
        return out
    end
    local function rowOf(UI, a)
        for _, r in ipairs(UI.rows()) do if r:IsShown() and r.member and r.member.guid == "Player-" .. a then return r end end
    end

    test("GF-053-A 1 three boxes (有／沒有／還沒標) under 等級; each alone shows its members", done(function()
        local ns = login()
        answers(ns)
        local UI = openPage(ns)
        local At = ns.Attune
        local n = 0
        for _ in pairs(UI.amuletChecks) do n = n + 1 end
        eq(n, 3, "three boxes, no 任務做完但身上沒有")
        for _, k in ipairs(At.SHOWN_ORDER) do
            local c = UI.amuletChecks[k]
            ok(c and c._parent == UI.moreFilterMenu, k .. " in the drop-down")
            eq(c.label:GetText(), At.SHOWN_TEXT[k], k .. ": the roster's words")
        end
        eq(UI.amuletLabel:GetText(), "龍火護符", "a heading")
        eq(count(UI), "6/6", "nothing ticked: no filter")
        tick(UI, "have"); eq(count(UI), "2/6", "有: 乙, 己")
        tick(UI, "have"); eq(count(UI), "6/6", "off again: everyone")
        eq(UI.filters.amulet, nil, "none ticked = no filter")
        tick(UI, "none"); eq(count(UI), "3/6", "沒有: 丙 (任務做完但身上沒有), 丁 and me (my own read, 0 in bags)"); tick(UI, "none")
        tick(UI, "unknown"); eq(count(UI), "1/6", "還沒標: 戊"); tick(UI, "unknown")
        eq(count(UI), "6/6", "all off")
    end))

    test("GF-053-A 2 several at once; with 在線, 職業, 等級 N 以上 and 等級統計 every filter applies; no 60 limit of its own", done(function()
        local ns = login()
        answers(ns)
        local UI = openPage(ns)
        tick(UI, "have"); tick(UI, "unknown")
        eq(count(UI), "3/6", "有 or 還沒標: 乙, 己, 戊")
        UI.onlineCheck._scripts.OnClick(UI.onlineCheck)
        eq(count(UI), "2/6", "and online: 乙, 戊")
        UI.onlineCheck._scripts.OnClick(UI.onlineCheck)
        tick(UI, "unknown"); tick(UI, "none") -- 有 or 沒有
        eq(count(UI), "5/6", "乙, 己, 丙, 丁, me (25 and 12: no level limit)")
        UI.levelBox:SetText("30"); UI.levelBox._scripts.OnTextChanged(UI.levelBox); wow.advance(1)
        eq(count(UI), "3/6", "with 等級 30 以上: 丙 (25) and 丁 (12) go")
        UI.levelBox:SetText(""); UI.levelBox._scripts.OnTextChanged(UI.levelBox); wow.advance(1)
        UI.filters.classes = { MAGE = true }; UI.refresh(true)
        eq(count(UI), "1/6", "with 職業 法師: 丙")
        UI.filters.classes = nil
        ns.LevelStats.setBand(ns.LevelStats.bands()[1]) -- 60
        eq(count(UI), "2/6", "with 等級統計 60: 乙, 己")
        ns.LevelStats.setBand(nil)
        local text = UI.filterStatusText()
        ok(text:find("龍火護符 有、沒有", 1, true), "同步與診斷 says what is ticked, in order: " .. text)
    end))

    test("GF-053-A 3 the count on 更多篩選 counts it once; 清除 clears it; the menu still closes outside and on ESC", done(function()
        local ns = login()
        answers(ns)
        local UI = openPage(ns)
        local b, menu = UI.moreFilterButton, UI.moreFilterMenu
        b._scripts.OnClick(b)
        ok(menu:IsShown(), "opens")
        tick(UI, "have"); tick(UI, "none")
        ok(menu:IsShown(), "stays open while ticking")
        eq(UI.moreFilterCount(), 1, "one item however many answers")
        UI.onlineCheck._scripts.OnClick(UI.onlineCheck)
        UI.activeCheck._scripts.OnClick(UI.activeCheck)
        UI.toolkitCheck._scripts.OnClick(UI.toolkitCheck)
        UI.levelBox:SetText("10"); UI.levelBox._scripts.OnTextChanged(UI.levelBox)
        eq(UI.moreFilterText(), "更多篩選（5）", "all five")
        ok(b.gfWidth >= ns.labelWidth("更多篩選（5）") + 20, "the button is wide enough for （5）")
        ns.closeMenus()
        ok(not menu:IsShown(), "a click outside closes it")
        b._scripts.OnClick(b)
        wow.pressEscape()
        ok(not menu:IsShown(), "ESC closes it")
        UI.clearFilters()
        eq(UI.filters.amulet, nil, "清除 clears it")
        for k, c in pairs(UI.amuletChecks) do eq(c.checked, false, k .. " unticked") end
        eq(UI.moreFilterText(), "更多篩選", "no count")
        eq(count(UI), "6/6", "everyone")
        -- The menu has room for the three boxes and the hint under 等級 (not 4 rows any more).
        local h = menu._h
        local lastY = UI.amuletHint._points[1][5]
        ok(h >= -lastY + UI.MORE_FILTER_ROW - 6, "the hint inside the menu: " .. h .. " vs " .. lastY)
        ok(lastY < UI.amuletChecks.unknown._points[1][5], "under the last box")
        eq(UI.amuletHint:GetText(), UI.AMULET_SELF_HINT, "到個人頁面設定")
        local w = menu._w
        ok(w >= 8 + 4 + ns.labelWidth(UI.AMULET_SELF_HINT), "the longest words fit: " .. w)
    end))

    test("GF-053-A 4 new answers while filtering: the list follows, the scroll place stays", done(function()
        local r = roster()
        for i = 1, 60 do r[#r + 1] = member(string.format("成員%02d", i), string.format("0000-%08X", 0x3000 + i), 60) end
        local ns = login({ roster = r })
        for i = 1, 60 do offer(ns, string.format("0000-%08X", 0x3000 + i), "1;o=h") end
        local UI = openPage(ns)
        tick(UI, "have")
        eq(count(UI), "60/66", "60 have it")
        local sf = UI.scrollFrame()
        sf:SetVerticalScroll(10 * ns.PAGE_ROW)
        UI.layoutRows()
        local before = UI.attuneRedraws
        offer(ns, B, "1;o=h") -- 乙 now has it
        wow.advance(0.5)
        ok(UI.attuneRedraws > before, "redrawn on Attune.onChange")
        eq(count(UI), "61/66", "乙 joins the list")
        eq(sf:GetVerticalScroll(), 10 * ns.PAGE_ROW, "the scroll place stays")
        -- Not filtering: the rows in view get their icons, no scroll change either.
        UI.clearFilters()
        UI.filters.classes = { MAGE = true, HUNTER = true }; UI.refresh(true) -- 丙, 丁 (not the amulet filter)
        ok(not rowOf(UI, C).atIcon:IsShown(), "丙 no icon (任務做完)")
        offer(ns, C, "1;o=h")
        wow.advance(0.5)
        ok(rowOf(UI, C).atIcon:IsShown(), "丙's icon comes with the new answer")
        ok(not rowOf(UI, D).atIcon:IsShown(), "丁 still none")
        eq(sf:GetVerticalScroll(), 0, "still at the top")
    end))

    test("GF-053-A 5 in combat the redraw waits, once after it; a closed page does nothing", done(function()
        local ns = login()
        local UI = openPage(ns)
        tick(UI, "have")
        eq(count(UI), "0/6", "nobody known yet")
        wow.setCombat(true)
        local before = UI.attuneRedraws
        offer(ns, B, "1;o=h")
        wow.advance(0.5)
        eq(UI.attuneRedraws, before, "nothing in combat")
        ok(UI.attunePending, "waits")
        ok(UI.amuletDiagText():find("戰鬥後重畫", 1, true), "said in 同步與診斷")
        wow.setCombat(false)
        wow.fire("PLAYER_REGEN_ENABLED"); wow.advance(0.1)
        eq(UI.attuneRedraws, before + 1, "once after combat")
        eq(count(UI), "1/6", "乙 shows")
        ns.Framework.toggle()
        offer(ns, C, "1;o=h"); wow.advance(0.5)
        eq(UI.attuneRedraws, before + 1, "the page closed: nothing")
        openPage(ns)
        eq(count(UI), "2/6", "opening the page redraws")
    end))

    test("GF-053-A 6 the icon is the game's own and only on 有; none from the game: nothing drawn, asked again later", done(function()
        local ns = login({ icon = false })
        answers(ns)
        local UI = openPage(ns)
        for _, rr in ipairs(UI.rows()) do if rr:IsShown() then ok(not rr.atIcon:IsShown(), "no icon from the game: none drawn") end end
        ok(UI.amuletDiagText():find("遊戲沒給", 1, true), "同步與診斷 says so")
        local asks = game.iconAsks
        UI.refresh(false); UI.refresh(false)
        eq(game.iconAsks, asks, "not asked at every redraw")
        game.icon = ICON
        wow.advance(ns.Attune.ICON_RETRY + 1)
        UI.refresh(false)
        ok(rowOf(UI, B).atIcon:IsShown(), "asked again later: 乙 (有) has it")
        eq(rowOf(UI, B).atIcon._texture, ICON, "the file the game gave")
        for _, a in ipairs({ D, E }) do
            ok(not rowOf(UI, a).atIcon:IsShown(), a .. ": not 有, no icon (還沒標 is not 沒有)")
        end
        -- GF-061-A: 任務做完但身上沒有 (丙) is 沒有 on the roster: no faded icon any more.
        ok(not rowOf(UI, C).atIcon:IsShown(), "丙 (任務做完): no icon")
        ok(rowOf(UI, F).atIcon:IsShown(), "己 (有) too")
        ok(UI.amuletDiagText():find("讀得到", 1, true), "diag: the icon is there")
    end))

    test("GF-053-A 7 the icon sits in 等級, not over the name, the wrench or 位置; long names keep their width", done(function()
        local ns = login()
        answers(ns)
        local UI = openPage(ns)
        local cols = UI.columns
        local lv, zone, name = cols[UI.CELL.level], cols[UI.CELL.zone], cols[UI.CELL.name]
        local rf = rowOf(UI, F) -- the long name, 有
        local rd = rowOf(UI, D) -- 沒有
        ok(rf.atIcon:IsShown() and not rd.atIcon:IsShown(), "shown on 有 only")
        ok(rf.atSlot.x0 >= lv.x and rf.atSlot.x1 <= lv.x + lv.w, "inside 等級")
        ok(rf.atSlot.x1 < zone.x, "left of 位置")
        ok(rf.atSlot.x0 > name.x + name.w, "right of 角色 (name and wrench)")
        eq(rf.cell.name._fixedWidth, rd.cell.name._fixedWidth, "the name keeps its width")
        eq(rf.cell.name:GetText(), UI.displayName(wow.longMember().name), "the long name as before")
        eq(rf.cell.level:GetText(), "60", "the level still there")
        ok(rf.cell.level._fixedWidth + UI.AMULET_ICON <= lv.w, "the level and the icon fit side by side")
        eq(rd.cell.level._fixedWidth, rd.levelW, "no icon: the level has the whole cell")
        -- The wrench of the toolkit is still where it was.
        eq(rf.tkSlot.x0, name.x + name.w - UI.TOOLKIT_ICON - 2, "the wrench did not move")
    end))

    test("GF-053-A 8 a reused row loses the icon; the tooltip says the name and where it is known from; the click is as before", done(function()
        local ns = login()
        answers(ns)
        local UI = openPage(ns)
        UI.sortKey, UI.sortAscending = "name", true
        UI.refresh(true)
        local rows = {}
        for i, r in ipairs(UI.rows()) do if r:IsShown() then rows[i] = r.atIcon:IsShown() and r.member.guid or false end end
        -- Sort the other way: the same row frames take other members.
        UI.sortAscending = false
        UI.refresh(true)
        for _, r in ipairs(UI.rows()) do
            if r:IsShown() then
                local st = ns.Attune.stateOf(ns.Share.authorOf(r.member.guid)).state
                -- GF-061-A: 有 only (任務做完 is 沒有, no faded icon).
                eq(r.atIcon:IsShown(), st == "have", r.member.name .. ": icon only on 有 after reuse")
                if r.atIcon:IsShown() then ok(r.atIcon._desaturated ~= true, r.member.name .. ": bright") end
                if st ~= "have" then eq(r.cell.level._fixedWidth, r.levelW, "and the level width is back") end
            end
        end
        local rb = rowOf(UI, B)
        local tip = UI.showRowTooltip(rb, rb.atSlot)
        eq(tip, GameTooltip, "the GameTooltip, as the wrench's")
        local lines = {}
        for _, l in ipairs(GameTooltip._lines) do lines[#lines + 1] = type(l) == "table" and (l.text or l[1]) or l end
        eq(lines[1], "龍火護符：有", "the item's name and the answer")
        ok(tostring(lines[2]):find("本人工具箱回報", 1, true), "where from (UI.amuletSourceText): " .. tostring(lines[2]))
        eq(UI.amuletAt(rb, rb.atSlot.x0 + 2), rb.atSlot, "the cursor over it finds it")
        eq(UI.amuletAt(rowOf(UI, D), rb.atSlot.x0 + 2), nil, "no icon, no tooltip of its own (the card as before)")
        eq(UI.rowClick(rb, "LeftButton", nil, rb.atSlot.x0 + 2), "select", "a click on it selects, as before")
    end))

    test("GF-053-A 9 (GF-061-A) no 龍火護符 window: the 有 rows of the roster get the icon, the others none; none from the game: none", done(function()
        local ns = login()
        answers(ns)
        eq(ns.AttuneUI, nil, "the window's module is gone")
        eq(_G.GreenFangToolkit_Attune, nil, "no window frame")
        local UI = openPage(ns)
        local seen = 0
        for _, r in ipairs(UI.rows()) do
            if r:IsShown() and r.member then
                local st = ns.Attune.stateOf(ns.Share.authorOf(r.member.guid)).state
                eq(r.atIcon:IsShown(), st == "have", ns.shortName(r.member.name) .. ": only on 有")
                if r.atIcon:IsShown() then seen = seen + 1 end
            end
        end
        eq(seen, 2, "乙, 己")
        local ns2 = login({ icon = false })
        answers(ns2)
        local UI2 = openPage(ns2)
        for _, r in ipairs(UI2.rows()) do if r:IsShown() then ok(not r.atIcon:IsShown(), "no icon from the game: none in the rows") end end
    end))

    test("GF-053-A 10 1,000 members: each answer worked out once, redraws read the cache only; quick", done(function()
        local list = wow.defaultRoster()
        for i = #list + 1, 1000 do
            list[i] = member(string.format("成員%04d", i), string.format("0000-%08X", 0x4000 + i), 50 + i % 11, i % 2 == 0)
        end
        local ns = login({ roster = list })
        for i = 5, 400 do offer(ns, string.format("0000-%08X", 0x4000 + i), i % 3 == 0 and "1;o=h" or "1;o=n") end
        local UI = openPage(ns)
        tick(UI, "have")
        local first = ns.Attune.rosterLookups
        local asks = ns.Attune.iconAsks
        local t0 = os.clock()
        for _ = 1, 10 do UI.refresh(false) end
        local ms = (os.clock() - t0) * 1000 / 10
        eq(ns.Attune.rosterLookups, first, "ten redraws: no answer worked out again")
        eq(ns.Attune.iconAsks, asks, "nor the icon asked again")
        T.realPrint(string.format("     GF-053-A: one redraw of 1,000 with the amulet filter %.1f ms", ms))
        ok(ms < 150, "one redraw under 150 ms: " .. ms)
        eq(count(UI), string.format("%d/1000", 132), "有: every third of 5..400")
        -- A new record: worked out again once per member, not per redraw.
        offer(ns, B, "1;o=h"); wow.advance(0.5)
        local after = ns.Attune.rosterLookups
        ok(after - first <= 1000, "one pass after a change: " .. (after - first))
        UI.refresh(false); UI.refresh(false)
        eq(ns.Attune.rosterLookups, after, "then the cache again")
        local d = UI.amuletDiagText()
        ok(d:find("名冊篩選：有", 1, true), d)
        ok(not d:find("成員", 1, true), "no names")
    end))

    test("GF-053-A 11 help words: two sentences at most, the list names the icon; nothing new saved or sent", done(function()
        local ns = login()
        for _, k in ipairs({ "roster_more", "roster_list" }) do
            local x = ns.Help.TEXT[k]
            local _, n = x[2]:gsub("。", "")
            ok(n <= 2, k .. ": " .. n .. " sentences")
        end
        ok(ns.Help.TEXT.roster_more[2]:find("龍火護符", 1, true), "更多篩選 names it")
        ok(ns.Help.TEXT.roster_list[2]:find("護符圖示", 1, true), "the list names the icon")
        local UI = openPage(ns)
        wow.advance(40) -- what other modules save on their own, first
        local keys = {}
        for k in pairs(GreenFangToolkitDB) do keys[#keys + 1] = k end
        table.sort(keys)
        local before = table.concat(keys, ",")
        tick(UI, "have"); tick(UI, "unknown")
        wow.advance(40)
        keys = {}
        for k in pairs(GreenFangToolkitDB) do keys[#keys + 1] = k end
        table.sort(keys)
        eq(table.concat(keys, ","), before, "no new saved field")
        ok(UI.filters.amulet.have and UI.filters.amulet.unknown, "the filter is for this session")
    end))
end
