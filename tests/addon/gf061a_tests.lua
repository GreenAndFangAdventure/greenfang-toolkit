-- GF-061-A: 龍火護符併進名冊 (owner D-038 「龍火護符如果主清單可以篩選與設定，
-- 那就不用額外的介面」「只需要統計有或沒有」「個人要設定的資訊集中到個人頁面」).
--   1. No 龍火護符 window, no button for it under the roster; 團本意願 stays.
--   2. The roster shows 有／沒有／還沒標 only; the data (AT / ATM, the merge,
--      markFloor for 團本管理者) is as it was: 任務做完但身上沒有 is still
--      "quest" underneath, shown as 沒有.
--   3. The filter: its own group in 更多篩選, the tool bar count is the result.
--   4. The menu: greyed with the reason for who may not mark; 復原 there.
--   5. 個人頁面: 分享給公會 (the same setting) and marking oneself.
--   6. 誰可以標記別人: the guild master's right-click menu.
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D, E = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E"
    local AMULET, ICON = 16309, 134335

    local game
    local function member(name, a, level, rank, online)
        return { name = wow.serverName(name .. "-測試伺服器", "測試伺服器"), rank = rank or "會員", level = level, class = "戰士",
            classToken = "WARRIOR", zone = "奧格瑪", online = online ~= false, guid = "Player-" .. a }
    end
    -- B guild master; A (me), C, E 會員; D 新進. leader: A and B swap.
    local function roster(leaderMe)
        local r = wow.defaultRoster()
        r[#r + 1] = member("測試戊", E, 60)
        if leaderMe then r[1].rank, r[2].rank = "會長", "會員" end
        return r
    end
    local function removeGame() C_Item, C_QuestLog, IsGuildLeader = nil, nil, nil end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end
    -- opts: leader, bags (nil = the game cannot tell), saved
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
        local ns = wow.login(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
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
    local function memberOf(ns, a) for _, m in ipairs(ns.Roster.current().members) do if m.guid == "Player-" .. a then return m end end end
    local function find(items, key) for _, it in ipairs(items) do if it.key == key then return it end end end
    local function tick(UI, k) UI.amuletChecks[k]._scripts.OnClick(UI.amuletChecks[k]) end

    test("GF-061-A 1 no 龍火護符 window nor its button; 團本意願 right after 等級統計; the old names do not error", done(function()
        local ns = login()
        local UI = openRoster(ns)
        eq(ns.AttuneUI, nil, "no AttuneUI module")
        eq(_G.GreenFangToolkit_Attune, nil, "no window frame")
        eq(UI.attuneButton, nil, "no button on the roster")
        for _, f in ipairs(wow.state.frames) do
            if f.GetText and f:IsShown() then
                local t = f:GetText()
                ok(t ~= "龍火護符" or f._parent == UI.moreFilterMenu, "no 龍火護符 button shown: " .. tostring(f._parent))
            end
        end
        local rw = UI.raidWishButton
        ok(rw, "團本意願 is there")
        eq(rw._points[1][4], UI.levelStatsButton._points[1][4] + UI.levelStatsButton.gfWidth + 10, "right after 等級統計")
        -- 冒險指南 still has the 龍火護符 page.
        ns.Framework.open(ns.AttuneGuide.ID)
        eq(ns.Framework.current(), ns.AttuneGuide.ID, "任務怎麼做 is in 冒險指南")
        -- The help: the window's keys are gone, nothing registered for it.
        for _, k in ipairs({ "roster_attune", "at_counts", "at_list", "at_mark", "at_share", "at_guide", "at_rank" }) do
            eq(ns.Help.TEXT[k], nil, k .. " gone")
        end
        eq(ns.Help.POPUP.GreenFangToolkit_Attune, nil, "no pop-up help")
        eq(ns.Help.pages.attune, nil, "no page")
    end))

    test("GF-061-A 2 有／沒有／還沒標 on the screen; the data underneath unchanged (quest stays quest, wire as before, markFloor)", done(function()
        local ns = login()
        local At = ns.Attune
        eq(At.shownOf("have") .. At.shownOf("quest") .. At.shownOf("none") .. At.shownOf("unknown"), "havenonenoneunknown", "the grouping")
        eq(At.shownOf(nil), "unknown", "anything else: 還沒標")
        eq(table.concat(At.SHOWN_ORDER, ","), "have,none,unknown", "three on the screen")
        eq(At.SHOWN_TEXT.unknown, "還沒標", "its words")
        eq(table.concat(At.ORDER, ","), "have,quest,none,unknown", "the data's four states as before")
        eq(At.STATE.q, "quest", "q is still quest")
        offer(ns, C, "AT", "1;o=q")
        eq(At.stateOf(C).state, "quest", "stored and merged as quest")
        eq(ns.UI.amuletWord(At.stateOf(C)), "沒有", "shown as 沒有")
        eq(At.decodeAuto("1;o=q").o, "q", "the wire as before")
        eq(At.encodeAuto({ o = "q" }), "1;o=q", "encoded as before")
        -- 團本管理者 「跟龍火護符一樣」 still reads markFloor.
        local Rk = ns.RaidWish.Rank
        eq(Rk.rule().mode, "attune", "團本管理者 default: as 龍火護符")
        local d = { epoch = T0(), leader = B, entries = { { a = D, enabled = true, epoch = T0() - 5 } } }
        offer(ns, B, "KO", assert(ns.Bank.encodeOfficers(d)))
        ns.Bank.invalidate()
        eq(Rk.floorFor(D), At.markFloor(D, B), "the same floor as marking")
        ok(Rk.floorFor(D) ~= nil, "a 審核幹部 is 團本管理者")
        eq(Rk.floorFor(C), nil, "a member is not")
        local diag = At.diagText()
        ok(diag:find("沒有 1（其中任務做完但身上沒有 0）", 1, true) or diag:find("還沒標", 1, true), "the diag line in the roster's words: " .. diag)
    end))

    test("GF-061-A 3 the filter: three boxes in their own group, 任務做完 counts as 沒有, the tool bar count is the result", done(function()
        local ns = login({ bags = 1 }) -- me: 有
        offer(ns, B, "AT", "1;o=q"); offer(ns, C, "AT", "1;o=n") -- 乙 quest, 丙 沒有; 丁, 戊 還沒標
        local UI = openRoster(ns)
        local total = #ns.Roster.current().members
        tick(UI, "none")
        eq(UI.countText:GetText(), "2/" .. total, "沒有: 乙 (任務做完) and 丙")
        ok(UI.countText:IsShown(), "the count is on the tool bar")
        ok(UI.amuletDiagText():find("符合 2/" .. total, 1, true), "同步與診斷 says it: " .. UI.amuletDiagText())
        tick(UI, "none"); tick(UI, "unknown")
        eq(UI.countText:GetText(), "2/" .. total, "還沒標: 丁, 戊")
        tick(UI, "have")
        eq(UI.countText:GetText(), "3/" .. total, "有 or 還沒標")
        eq(UI.moreFilterCount(), 1, "one item on 更多篩選")
        ok(UI.filterStatusText():find("龍火護符 有、還沒標", 1, true), UI.filterStatusText())
        -- Its own group: the heading, three boxes, then the hint to 個人頁面.
        local y0 = UI.amuletLabel._points[1][5]
        local y1, y2, y3 = UI.amuletChecks.have._points[1][5], UI.amuletChecks.none._points[1][5], UI.amuletChecks.unknown._points[1][5]
        local yh = UI.amuletHint._points[1][5]
        ok(y0 > y1 and y1 > y2 and y2 > y3 and y3 > yh, "heading, 有, 沒有, 還沒標, hint, top to bottom")
        ok(UI.amuletHint:GetText():find("個人頁面", 1, true), "到個人頁面設定")
        ok(UI.levelBox._points[1][5] > y0, "under 等級 (the other filters first)")
    end))

    test("GF-061-A 4 the menu: greyed with the reason for who may not mark; 復原 there, greyed with nothing to take back", done(function()
        local ns = login() -- A 會員
        local UI = openRoster(ns)
        local other = UI.amuletMenuItems(memberOf(ns, C))
        eq(#other, 1, "one item")
        eq(other[1].disabled, true, "greyed")
        eq(other[1].text, "龍火護符：" .. UI.AMULET_RESULT["no-authority"], "with the reason (the window's words)")
        local pop = ns.showMenu(nil, UI.memberMenuItems(memberOf(ns, C)))
        local b
        for _, it in ipairs(pop.items) do if it:IsShown() and it:GetText() == other[1].text then b = it end end
        ok(b, "in the right-click menu")
        eq(b.off, true, "drawn greyed")
        eq(b._enabled, false, "not enabled")
        ok(ns.labelWidth(b:GetText()) + 8 <= pop._w, "the menu is wide enough for it")
        ns.closeMenus()
        -- On myself: 有／沒有／清除, then 復原.
        local sub = UI.amuletSubItems(memberOf(ns, A))
        local undo = find(sub, "amulet-undo")
        ok(undo.disabled and undo.fn == nil, "nothing to take back: greyed")
        find(sub, "amulet-n").fn()
        eq(ns.Attune.stateOf(A).state, "none", "marked 沒有")
        undo = find(UI.amuletSubItems(memberOf(ns, A)), "amulet-undo")
        ok(not undo.disabled, "now 復原 can be pressed")
        undo.fn()
        eq(ns.Attune.stateOf(A).state, "unknown", "taken back")
        ok(UI.amuletSaid:find("已復原", 1, true), "said in the chat frame")
        -- A member without a GUID (not readable): nothing at all.
        eq(#UI.amuletMenuItems({ name = "x" }), 0, "no GUID: nothing")
    end))

    test("GF-061-A 5 個人頁面: 龍火護符, 分享給公會 is the same setting (no new field), marking myself when the game cannot tell", done(function()
        local ns = login() -- bags nil: the game cannot tell
        ns.Framework.open("character")
        local P = ns.ProfileUI
        P.refresh()
        local c = P.controls
        eq(c.amuletLabel:GetText(), "龍火護符", "the row")
        eq(c.amuletText:GetText(), "還沒標", "nothing known yet")
        ok(c.amuletMarks.y:IsShown() and c.amuletMarks.n:IsShown(), "有／沒有 for myself")
        -- GF-064-A: 分享給公會 moved to 個人設定 (the same Attune.setShare); the row keeps its state.
        eq(c.amuletShare:GetText(), "分享：開", "on by default (Attune.sharing)")
        local before = {}
        for k in pairs(ns.db.attune) do before[#before + 1] = k end
        table.sort(before)
        ns.SettingsUI.open("share")
        local box = ns.SettingsUI.controls.share.amulet.box
        ok(box.checked, "個人設定: ticked")
        wow.click(box)
        eq(ns.Attune.sharing(), false, "off: Attune.setShare")
        ok(not box.checked, "drawn off")
        ns.Framework.open("character")
        eq(c.amuletShare:GetText(), "分享：關", "the row follows")
        ns.SettingsUI.open("share")
        wow.click(box)
        eq(ns.Attune.sharing(), true, "on again")
        ns.Framework.open("character")
        local after = {}
        for k in pairs(ns.db.attune) do after[#after + 1] = k end
        table.sort(after)
        eq(table.concat(after, ","), table.concat(before, ","), "no new saved field")
        wow.click(c.amuletMarks.y)
        local st = ns.Attune.stateOf(A)
        eq(st.state .. "/" .. st.src, "have/mark", "marked myself 有")
        eq(c.amuletText:GetText(), "有", "shown")
        ok(ns.UI.amuletSaid:find("自己", 1, true), "said: " .. tostring(ns.UI.amuletSaid))
        -- My own toolkit reads it: it wins, no buttons.
        local ns2 = login({ bags = 1 })
        ns2.Framework.open("character")
        ns2.ProfileUI.refresh()
        local c2 = ns2.ProfileUI.controls
        eq(c2.amuletText:GetText(), "有", "read by the toolkit")
        ok(not c2.amuletMarks.y:IsShown() and not c2.amuletMarks.n:IsShown(), "no buttons: the toolkit's answer wins")
        -- Its place: under 推薦, above 我的業務, inside the page's right half.
        local Y = ns2.ProfileUI.Y
        ok(Y.rec > Y.amulet and Y.amulet > Y.bizHead, "between 推薦 and 我的業務")
        ok(Y.biz - ns2.ProfileUI.BIZ_ROWS * ns2.ProfileUI.BIZ_ROW - 4 > Y.needs, "我的業務 still above 個人需求")
        local right = c2.amuletShare._points[1][4] + ns2.labelWidth("分享：開")
        ok(right <= ns2.ProfileUI.X + ns2.ProfileUI.W, "fits the half: " .. right)
        -- 說明: registered on the page, two sentences.
        local x = ns2.Help.TEXT.prof_amulet
        local _, n = x[2]:gsub("。", "")
        ok(n <= 2, "two sentences: " .. n)
        local found = false
        for _, e in ipairs(ns2.Help.pages.profile or ns2.Help.pages.character or {}) do if e.key == "prof_amulet" then found = true end end
        ok(found, "on 個人頁面's help")
    end))

    test("GF-061-A 6 誰可以標記別人: the guild master's right-click menu only; a pick takes effect, said in the chat frame", done(function()
        local ns, setLeader = login({ leader = true })
        local UI = openRoster(ns)
        local R = ns.AttuneRank
        ok(find(UI.amuletMenuItems(memberOf(ns, C)), "amuletrank"), "the guild master has it")
        local pop = UI.openAmuletRank()
        ok(pop and pop:IsShown(), "a second menu")
        ok(pop.items[1].header, "the setting on a gold line")
        ok(pop.items[1]:GetText():find("目前包含", 1, true), "with how many: " .. pop.items[1]:GetText())
        local pick
        for _, it in ipairs(R.menuItems(function(r) UI.amuletSay(R.RESULT[r]) end)) do if it.key == "atrank-3" then pick = it end end
        pick.fn()
        eq(R.rule().floor, 3, "picked")
        eq(UI.amuletSaid, R.RESULT.ok, "said")
        eq(R.summary(), "新進以上", "in words")
        ok(R.diagText():find("第 4 階以上", 1, true), "diag")
        setLeader(false); ns.Bank.invalidate()
        ok(not find(UI.amuletMenuItems(memberOf(ns, C)), "amuletrank"), "not the guild master: gone")
        eq(UI.openAmuletRank(), nil, "and nothing opens")
    end))
end
