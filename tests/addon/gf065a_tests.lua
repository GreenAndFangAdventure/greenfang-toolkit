-- GF-065-A: 名冊列不放道具圖示、加回一頁通用的「重要道具」 (owner D-038 修正
-- 2026-12-30 「我不喜歡龍火護符這樣讓欄位偏移／且我評估未來搞不好會有其他的
-- 重要道具也要能夠納入」).
--   1. The roster rows: no key item icon; 等級 at the same place and width
--      on every row (有 or not). The card still says the answer and source.
--   2. 更多篩選 and the right-click menu: one group / item per key item of
--      Attune.GATES (a second gate added in the test gets its own).
--   3. 重要道具: the button right of 團本意願; 道具 ▼ (one item too); 有 /
--      沒有 / 還沒標 (任務做完 counts as 沒有), a click shows only those; the
--      top level only, or 全部等級; 搜尋, 只看在線; one-click 有 / 沒有 /
--      清除, 復原; grey for who may not (and why); 誰可以標記別人 for the
--      guild master; drags; fits a small screen; nothing new saved.
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D, E, F = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E", "0000-0000000F"
    local AMULET, ICON = 16309, 134335

    local game
    local function member(name, a, level, rank, online)
        return { name = wow.serverName(name .. "-測試伺服器", "測試伺服器"), rank = rank or "會員", level = level, class = "戰士",
            classToken = "WARRIOR", zone = "奧格瑪", online = online ~= false, guid = "Player-" .. a }
    end
    -- A me (會員, or 會長 with leader), B 會長, C 會員, D 新進 offline, E 會員, F level 40.
    local function roster(leaderMe)
        local r = {
            member("測試甲", A, 60), member("測試乙", B, 60, "會長"), member("測試丙", C, 60),
            member("測試丁", D, 60, "新進", false), member("測試戊", E, 60), member("測試己", F, 40),
        }
        if leaderMe then r[1].rank, r[2].rank = "會長", "會員" end
        return r
    end
    local function removeGame() C_Item, C_QuestLog, IsGuildLeader = nil, nil, nil end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end
    -- opts: leader, bags (nil = the game cannot tell), gate2 (a second key item, test only)
    local function login(opts)
        opts = opts or {}
        game = { bags = opts.bags }
        wow.reset({ roster = roster(opts.leader) })
        C_Item = {
            GetItemCount = function(id) if game.bags == nil then return nil end if id ~= AMULET then return 0 end return game.bags end,
            RequestLoadItemDataByID = function() end,
            GetItemIconByID = function(id) if id == AMULET then return ICON end return nil end,
        }
        C_QuestLog = { IsQuestFlaggedCompleted = function() return nil end }
        local leader = opts.leader == true
        IsGuildLeader = function() return leader end
        local ns = wow.login(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        if opts.gate2 then
            -- What one more line in Attune.GATES would be (this login's copy only).
            local g = { id = "test", code = "z", item = 99999, name = "測試鑰匙", raid = "測試團本", quests = {} }
            ns.Attune.GATES[#ns.Attune.GATES + 1] = g
            ns.Attune.byCode[g.code] = g
        end
        wow.advance(25)
        ns.Bank.invalidate()
        return ns, function(on) leader = on end
    end
    local function T0() return math.floor(wow.state.now) end
    local function offer(ns, a, g, v, t)
        local r = ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a)
        wow.advance(0.3)
        return r
    end
    local function openRoster(ns)
        ns.Framework.open("roster")
        ns.UI.refresh(true)
        return ns.UI
    end
    local function rowOf(UI, a)
        for _, r in ipairs(UI.rows()) do if r:IsShown() and r.member and r.member.guid == "Player-" .. a then return r end end
    end
    local function memberOf(ns, a) for _, m in ipairs(ns.Roster.current().members) do if m.guid == "Player-" .. a then return m end end end
    local function find(items, key) for _, it in ipairs(items) do if it.key == key then return it end end end
    local function openKeyItems(ns)
        local UI = openRoster(ns)
        wow.click(UI.keyItemsButton)
        return ns.KeyItemsUI, ns.KeyItemsUI.c
    end
    local function ns_short(n) return (tostring(n):gsub("%-.*$", "")) end
    local function shownNames(KI)
        local out = {}
        for _, e in ipairs(KI.lastView.rows) do out[#out + 1] = ns_short(e.m.name) end
        return table.concat(out, ",")
    end
    -- 乙 有 (own toolkit), 丙 任務做完 (own toolkit), 丁 沒有 (own toolkit); 甲, 戊 還沒標; 己 level 40 有.
    local function answers(ns)
        offer(ns, B, "AT", "1;o=h"); offer(ns, C, "AT", "1;o=q"); offer(ns, D, "AT", "1;o=n"); offer(ns, F, "AT", "1;o=h")
    end

    test("GF-065-A 1 no key item icon in the roster rows: 等級 at the same place and width with or without 有", done(function()
        local ns = login({ bags = 1 })
        answers(ns)
        local UI = openRoster(ns)
        eq(UI.AMULET_ICON, nil, "no icon size any more")
        eq(UI.fillAmulet, nil, "no icon fill")
        eq(UI.amuletAt, nil, "no icon hover")
        local rb, rd, re = rowOf(UI, B), rowOf(UI, D), rowOf(UI, E) -- 有, 沒有, 還沒標
        ok(rb and rd and re, "the rows are there")
        local lv = UI.columns[UI.CELL.level]
        for _, r in ipairs({ rb, rd, re }) do
            eq(r.atIcon, nil, ns_short(r.member.name) .. ": no icon texture")
            eq(r.cell.level.colX, lv.x, "level starts at the column")
            eq(r.cell.level.colW, lv.w, "and has the whole column")
        end
        eq(rb.cell.level._fixedWidth, rd.cell.level._fixedWidth, "有 and 沒有: the same width")
        eq(rb.cell.level._fixedWidth, re.cell.level._fixedWidth, "有 and 還沒標: the same width")
        eq(rb.cell.level._points[1][4], rd.cell.level._points[1][4], "the same x")
        eq(rb.cell.level:GetText(), "60", "the level")
        -- Redraws with new answers do not move it either.
        offer(ns, E, "AT", "1;o=h"); wow.advance(0.5)
        eq(rowOf(UI, E).cell.level._fixedWidth, rd.cell.level._fixedWidth, "戊 now 有: still the same width")
        -- The card says it as before.
        eq(UI.amuletCardText(memberOf(ns, B)):sub(1, #"龍火護符：有"), "龍火護符：有", "the card: " .. UI.amuletCardText(memberOf(ns, B)))
        ok(UI.amuletCardText(memberOf(ns, B)):find("本人工具箱回報", 1, true), "and where it comes from")
        eq(UI.amuletCardText(memberOf(ns, C)):sub(1, #"龍火護符：沒有"), "龍火護符：沒有", "任務做完 is 沒有 on the card")
        ok(UI.amuletDiagText():find("名冊列不放道具圖示", 1, true), "同步與診斷 says it: " .. UI.amuletDiagText())
    end))

    test("GF-065-A 2 a second key item in Attune.GATES: its own filter group and menu item, nothing else changed", done(function()
        local ns = login({ leader = true, gate2 = true })
        local At = ns.Attune
        answers(ns)
        local UI = openRoster(ns)
        ok(UI.keyItemChecks.o and UI.keyItemChecks.z, "a group per key item")
        eq(UI.amuletChecks, UI.keyItemChecks.o, "the first is GF-053-A's")
        eq(UI.keyItemLabels.z:GetText(), "測試鑰匙", "its name")
        local yo, yz = UI.keyItemLabels.o._points[1][5], UI.keyItemLabels.z._points[1][5]
        ok(yo > UI.keyItemChecks.o.unknown._points[1][5] and UI.keyItemChecks.o.unknown._points[1][5] > yz, "one under the other")
        ok(yz > UI.keyItemChecks.z.unknown._points[1][5] and UI.keyItemChecks.z.unknown._points[1][5] > UI.amuletHint._points[1][5], "the hint last")
        ok(UI.moreFilterMenu._h >= -UI.amuletHint._points[1][5] + UI.MORE_FILTER_ROW - 6, "the menu has room for both")
        -- Mark 戊 有 on the second item: only that filter finds him.
        eq(At.mark("0000-0000000E", "y", "z"), "ok", "marked on z")
        UI.keyItemChecks.z.have._scripts.OnClick(UI.keyItemChecks.z.have)
        local total = #ns.Roster.current().members
        eq(UI.countText:GetText(), "1/" .. total, "z 有: 戊 only")
        UI.amuletChecks.have._scripts.OnClick(UI.amuletChecks.have)
        eq(UI.countText:GetText(), "0/" .. total, "both apply: nobody has both")
        eq(UI.moreFilterCount(), 2, "two items on 更多篩選")
        ok(UI.filterStatusText():find("測試鑰匙 有", 1, true) and UI.filterStatusText():find("龍火護符 有", 1, true), UI.filterStatusText())
        UI.clearFilters()
        eq(UI.filters.keyItems, nil, "清除 clears both")
        ok(not UI.keyItemChecks.z.have.checked, "unticked")
        -- The menu: one item per key item, 誰可以標記別人 once.
        local items = UI.amuletMenuItems(memberOf(ns, C))
        eq(items[1].key .. "," .. items[2].key .. "," .. items[3].key, "amulet,keyitem-z,amuletrank", "per key item, then the rank once")
        eq(items[2].text, "測試鑰匙", "its name")
        local sub = UI.amuletSubItems(memberOf(ns, E), At.byCode.z)
        ok(sub[1].text:find("測試鑰匙", 1, true), "the header names the item when there are several")
        find(sub, "keyitem-z-n").fn()
        eq(At.stateOf("0000-0000000E", "z").state, "none", "marked 沒有 on z")
        eq(At.stateOf("0000-0000000E", "o").state, "unknown", "龍火護符 untouched")
        ok(UI.amuletSaid:find("測試鑰匙", 1, true), "said with the item: " .. UI.amuletSaid)
        -- 重要道具: the item menu lists both; choosing one shows its answers.
        local KI, c = openKeyItems(ns)
        local mi = KI.itemMenuItems()
        eq(#mi, 3, "a header and two items")
        ok(mi[2].text:find("（目前）", 1, true), "the first is chosen")
        mi[3].fn()
        eq(KI.gate().code, "z", "chose 測試鑰匙")
        eq(c.item:GetText(), "測試鑰匙 ▼", "the button says it")
        ok(c.intro:GetText():find("測試團本", 1, true), "the intro: " .. c.intro:GetText())
        eq(c.counts.none:GetText(), "沒有 1", "戊 沒有 on z")
        eq(c.counts.have:GetText(), "有 0", "nobody 有")
        KI.choose("o")
        eq(c.counts.have:GetText(), "有 1", "back on 龍火護符: 乙 (top level only)")
        -- A member who may not be marked: greyed per item.
        local ns2 = login({ gate2 = true })
        local off = ns2.UI.amuletMenuItems(memberOf(ns2, C))
        eq(off[1].key .. "," .. off[2].key, "amulet-off,keyitem-z-off", "both greyed")
        ok(off[1].disabled and off[2].disabled, "disabled")
    end))

    test("GF-065-A 3 重要道具: the button right of 團本意願, the window, 道具 ▼ with one item, the counts and the level scope", done(function()
        local ns = login({ bags = 1 })
        answers(ns)
        local UI = openRoster(ns)
        local rw, kb = UI.raidWishButton, UI.keyItemsButton
        ok(kb, "the button is there")
        eq(kb:GetText(), "重要道具", "its words")
        eq(kb._points[1][4], rw._points[1][4] + rw.gfWidth + 10, "right of 團本意願")
        ok(kb._points[1][4] + kb._w + 10 <= (UI.adminLeft or 0), "left of the guild buttons")
        wow.click(kb)
        local KI, c = ns.KeyItemsUI, ns.KeyItemsUI.c
        ok(KI.window():IsShown(), "opens")
        eq(_G.GreenFangToolkit_KeyItems, KI.window(), "its name (the help page)")
        eq(KI.window().TitleText:GetText(), "重要道具", "title")
        ok(c.item:IsShown(), "the item choice is shown with one item")
        eq(c.item:GetText(), "龍火護符 ▼", "it says the item")
        local mi = KI.itemMenuItems()
        eq(#mi, 2, "a header and the one item")
        ok(mi[1].header, "the header")
        local pop = ns.showMenu(c.item, mi)
        ok(pop and pop:IsShown(), "the menu opens")
        ns.closeMenus()
        -- Top level (60) only: 甲 有 (me, bags), 乙 有, 丙 任務做完 = 沒有, 丁 沒有, 戊 還沒標; 己 (40) not counted.
        eq(c.counts.have:GetText(), "有 2", "甲, 乙")
        eq(c.counts.none:GetText(), "沒有 2", "丙 (任務做完), 丁")
        eq(c.counts.unknown:GetText(), "還沒標 1", "戊")
        eq(c.counts.quest, nil, "no fourth count")
        ok(c.scope:GetText():find("只算 60 級，共 5 人", 1, true), c.scope:GetText())
        wow.click(c.allLevels)
        eq(c.counts.have:GetText(), "有 3", "全部等級: 己 too")
        ok(c.scope:GetText():find("全部等級共 6 人", 1, true), c.scope:GetText())
        wow.click(c.allLevels)
        -- A click on a count shows only those; again: everyone.
        wow.click(c.counts.none)
        eq(shownNames(KI), "測試丁,測試丙", "沒有: 丙 and 丁 (sorted by name)")
        eq(c.rows[1].state:GetText(), "沒有", "the words of the roster")
        wow.click(c.counts.none)
        eq(#KI.lastView.rows, 5, "everyone again")
        -- The rows: 名字, 等級, 狀態, 從哪裡知道.
        wow.click(c.counts.have)
        local r = c.rows[1]
        eq(ns_short(r.entry.m.name), "測試乙", "乙 first")
        eq(r.level:GetText(), "60", "level")
        eq(r.state:GetText(), "有", "state")
        ok(r.src:GetText():find("本人工具箱回報", 1, true), "where from: " .. r.src:GetText())
        eq(c.hint:GetText(), "分享自己的狀態：到個人頁面設定", "the hint to 個人頁面")
        eq(c.share, nil, "no 分享 box here")
        eq(c.guide, nil, "no 任務怎麼做 here")
        ok(KI.diagText():find("道具 1 種（龍火護符）", 1, true) and KI.diagText():find("有 2", 1, true), "diag: " .. KI.diagText())
    end))

    test("GF-065-A 4 marks: one click, 復原; grey for who may not, with why; 搜尋 and 只看在線", done(function()
        local ns = login() -- A 會員, the game cannot tell
        answers(ns)
        local KI, c = openKeyItems(ns)
        local At = ns.Attune
        -- Rows: 甲 (me), 乙 (auto), 丙 (auto), 丁 (auto), 戊.
        local function row(a) for _, r in ipairs(c.rows) do if r:IsShown() and r.entry and r.entry.m.guid == "Player-" .. a then return r end end end
        local ra, re, rb = row(A), row(E), row(B)
        ok(ra.buttons.y._enabled ~= false, "myself: 有 can be pressed")
        eq(re.buttons.y._enabled, false, "someone else: grey")
        ok(re.buttons.y:IsShown(), "but seen")
        eq(re.buttons.y.tip, KI.MARK_TIP_NO, "the tooltip says why")
        eq(rb.buttons.n._enabled, false, "their own toolkit answered: grey")
        eq(rb.buttons.n.tip, KI.MARK_TIP_AUTO, "and why")
        eq(c.why:GetText(), KI.WHY_NOT, "the line under the list says why")
        eq(wow.click(re.buttons.y), "ignored", "a grey button does nothing")
        eq(At.stateOf(E).state, "unknown", "戊 unchanged")
        eq(c.undo._enabled, false, "復原 grey: nothing to take back")
        wow.click(ra.buttons.y)
        eq(At.stateOf(A).state .. "/" .. At.stateOf(A).src, "have/mark", "marked myself 有 in one click")
        ok(c.result:GetText():find("標成「有」", 1, true), "said: " .. c.result:GetText())
        eq(c.counts.have:GetText(), "有 2", "the count follows")
        ok(c.undo._enabled ~= false, "復原 can be pressed")
        wow.click(c.undo)
        eq(At.stateOf(A).state, "unknown", "taken back")
        ok(c.result:GetText():find("已復原", 1, true), c.result:GetText())
        -- 搜尋 and 只看在線.
        local function search(t) c.search:SetText(t); c.search._scripts.OnTextChanged(c.search) end
        search("戊")
        eq(shownNames(KI), "測試戊", "search")
        search("")
        wow.click(c.online)
        ok(not shownNames(KI):find("測試丁", 1, true), "丁 is offline: gone")
        eq(#KI.lastView.rows, 4, "the others")
        wow.click(c.online)
        -- The guild master: every row but the toolkit answers.
        local ns2 = login({ leader = true })
        answers(ns2)
        local KI2, c2 = openKeyItems(ns2)
        local r2
        for _, r in ipairs(c2.rows) do if r:IsShown() and r.entry.m.guid == "Player-" .. E then r2 = r end end
        ok(r2.buttons.y._enabled ~= false, "戊: may be marked")
        eq(c2.why:GetText(), KI2.WHY_AUTO, "only the toolkit rows are grey: that is why")
        wow.click(r2.buttons.n)
        eq(ns2.Attune.stateOf(E).state, "none", "marked 沒有 in one click")
        wow.click(r2.buttons.c)
        eq(ns2.Attune.stateOf(E).state, "unknown", "清除")
        eq(ns2.Attune.stateOf(E).src, "cleared", "with where it comes from")
        ok(r2.src:GetText():find("清除了標記", 1, true), r2.src:GetText())
    end))

    test("GF-065-A 5 誰可以標記別人: the setting for everybody, the button for the guild master (the same as the roster menu)", done(function()
        local ns, setLeader = login({ leader = true })
        local KI, c = openKeyItems(ns)
        local R = ns.AttuneRank
        ok(c.rankText:GetText():find("誰可以標記別人：", 1, true), c.rankText:GetText())
        ok(c.rank:IsShown(), "the guild master has the button")
        wow.click(c.rank)
        local pick
        for _, it in ipairs(R.menuItems()) do if it.key == "atrank-3" then pick = it end end
        local pop = KI.openRank()
        ok(pop and pop:IsShown() and pop.items[1].header, "AttuneRank's menu")
        ns.closeMenus()
        pick.fn()
        eq(R.rule().floor, 3, "picked")
        KI.draw()
        ok(c.rankText:GetText():find("新進以上", 1, true), "the line follows: " .. c.rankText:GetText())
        ok(find(ns.UI.amuletMenuItems(memberOf(ns, C)), "amuletrank"), "the roster menu still has it")
        setLeader(false); ns.Bank.invalidate()
        KI.draw()
        ok(not c.rank:IsShown(), "not the guild master: no button")
        eq(KI.openRank(), nil, "nothing opens")
        ok(c.rankText:GetText():find("新進以上", 1, true), "the setting still shown")
    end))

    test("GF-065-A 6 the window drags, fits a small screen, ESC-closes like the others; nothing new saved or sent", done(function()
        local ns = login({ bags = 1 })
        answers(ns)
        local UI = openRoster(ns)
        wow.advance(40)
        local keys = {}
        for k in pairs(GreenFangToolkitDB) do keys[#keys + 1] = k end
        table.sort(keys)
        local before = table.concat(keys, ",")
        wow.click(UI.keyItemsButton)
        local KI = ns.KeyItemsUI
        local f = KI.window()
        ok(f:GetScript("OnDragStart") and f:GetScript("OnDragStop"), "the window drags")
        local Th = ns.Theme
        local fitted = false
        for _, x in ipairs(Th.fitFrames) do if x == f then fitted = true end end
        ok(fitted, "fitted like every window")
        UIParent.GetWidth, UIParent.GetHeight = function() return 1280 end, function() return 640 end
        local s = Th.fitScale(KI.W, KI.H)
        UIParent.GetWidth, UIParent.GetHeight = nil, nil
        ok(s < 1, "scaled on a 640-high screen: " .. tostring(s))
        -- Layout: the list ends above the bottom row, the why line too.
        local listEnd = KI.LIST_Y - KI.ROWS * KI.ROW_H - 26 - 16
        ok(-listEnd + 16 + ns.BUTTON_H <= KI.H, "the list and the bottom row do not overlap: " .. listEnd)
        wow.advance(40)
        keys = {}
        for k in pairs(GreenFangToolkitDB) do keys[#keys + 1] = k end
        table.sort(keys)
        eq(table.concat(keys, ","), before, "no new saved field")
        KI.toggle()
        ok(not f:IsShown(), "the button again closes it")
    end))

    test("GF-065-A 7 help: the roster's words and 重要道具's page; no 圖示 any more", done(function()
        local ns = login()
        local H = ns.Help
        ok(not H.TEXT.roster_list[2]:find("圖示", 1, true), "the list no longer names an icon")
        ok(H.TEXT.roster_list[2]:find("重要道具", 1, true), "it points to 重要道具")
        ok(H.TEXT.roster_keyitems, "the button's words")
        eq(H.POPUP.GreenFangToolkit_KeyItems, "keyitems", "the window has a help page")
        for _, k in ipairs({ "ki_item", "ki_counts", "ki_rank", "ki_search", "ki_list", "ki_undo" }) do
            ok(H.TEXT[k], k)
            local _, n = H.TEXT[k][2]:gsub("。", "")
            ok(n <= 2, k .. ": two sentences at most (" .. n .. ")")
        end
        local found = false
        for _, e in ipairs(H.pages.roster or {}) do if e.key == "roster_keyitems" then found = true end end
        ok(found, "on the roster's help")
        local KI = openKeyItems(ns)
        for _, e in ipairs(H.pages.keyitems or {}) do ok(e.get() ~= nil, e.key .. ": its frames are there") end
    end))
end
