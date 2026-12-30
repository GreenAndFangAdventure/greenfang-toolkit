-- GF-052-A: 等級統計 (owner 2026-12-26). Characters per level band and how
-- many are online, from the roster only; a click shows one band on the roster
-- page (said in its bottom row, 取消 / 清除 undo it); 等級 N 以上 still works.
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function member(i, level, online)
        return { name = wow.serverName("等級" .. i .. "-測試伺服器", "測試伺服器"), rank = "會員", level = level,
            class = "戰士", classToken = "WARRIOR", zone = "奧格瑪", online = online == true,
            guid = string.format("Player-0000-%08X", 0x2000 + i) }
    end
    local function login(roster)
        wow.reset({ roster = roster })
        local ns = wow.login(ADDON_DIR)
        wow.advance(5)
        return ns
    end
    local function openPage(ns)
        ns.Framework.open("roster")
        ns.UI.refresh(true)
        return ns.UI
    end
    local function rowsText(ns)
        local out = {}
        for _, r in ipairs(ns.LevelStats.c.rows) do
            if r:IsShown() then out[#out + 1] = r.band:GetText() .. "=" .. r.n:GetText() .. "/" .. r.online:GetText() end
        end
        return table.concat(out, " ")
    end
    local function press(b) eq(wow.click(b), "onclick", "the button can be pressed") end

    test("GF-052-A 1 bands from the one level cap: 60, 50～59 … 1～9; another cap moves them all", function()
        local ns = login()
        eq(ns.MAX_LEVEL, 60, "the cap is written once (Config.lua)")
        local t = {}
        for _, b in ipairs(ns.LevelStats.bands()) do t[#t + 1] = b.text end
        eq(table.concat(t, " "), "60 50～59 40～49 30～39 20～29 10～19 1～9", "the bands of 60")
        t = {}
        for _, b in ipairs(ns.LevelStats.bands(70)) do t[#t + 1] = b.text end
        eq(table.concat(t, " "), "70 60～69 50～59 40～49 30～39 20～29 10～19 1～9", "a cap of 70")
        t = {}
        for _, b in ipairs(ns.LevelStats.bands(65)) do t[#t + 1] = b.text end
        eq(t[1] .. " " .. t[2] .. " " .. t[#t], "65 60～64 1～9", "a cap of 65")
    end)

    test("GF-052-A 2 counts characters and online ones per band, a total; unknown levels have their own row", function()
        local r = { member(1, 60, true), member(2, 60, false), member(3, 59, true), member(4, 50, false),
            member(5, 1, true), member(6, 9, false), member(7, 10, true), member(8, 0, false), member(9, 61, true) }
        local ns = login(r)
        local n = ns.LevelStats.count(ns.Roster.current().members)
        eq(n.rows[1].n .. "/" .. n.rows[1].online, "3/2", "60 (and a level above the cap) in the top band")
        eq(n.rows[2].n .. "/" .. n.rows[2].online, "2/1", "50～59")
        eq(n.rows[6].n .. "/" .. n.rows[6].online, "1/1", "10～19")
        eq(n.rows[7].n .. "/" .. n.rows[7].online, "2/1", "1～9")
        eq(n.unknown.n, 1, "level 0 (not read) is not 1～9")
        eq(n.total.n .. "/" .. n.total.online, "9/5", "the total is every character")
        ns.LevelStats.open()
        local text = rowsText(ns)
        ok(text:find("等級不明=1/0", 1, true), "the unknown row shows: " .. text)
        ok(text:find("合計=9/5", 1, true), "the total row last")
        ok(ns.LevelStats.window().note:GetText():find("分身也各算一個", 1, true), "says alts count too")
    end)

    test("GF-052-A 3 the button on the roster page opens it; a row filters the roster, the page says so, 取消 undoes it", function()
        local ns = login()
        local UI = openPage(ns)
        eq(UI.countText:GetText(), "4/4", "everyone")
        press(UI.levelStatsButton)
        ok(ns.LevelStats.window():IsShown(), "the window opens")
        eq(rowsText(ns), "60=1/1 50～59=0/0 40～49=0/0 30～39=1/1 20～29=1/0 10～19=1/0 1～9=0/0 合計=4/2", "the default roster")
        press(ns.LevelStats.c.rows[4]) -- 30～39
        eq(UI.countText:GetText(), "1/4", "only 30～39 (測試甲 32)")
        ok(ns.LevelStats.c.filter:IsShown(), "the page shows the filter")
        eq(ns.LevelStats.c.filter:GetText(), "只看等級 30～39", "in words")
        ok(ns.LevelStats.c.cancel:IsShown(), "with 取消")
        ok(ns.LevelStats.c.rows[4].band:GetText():find("名冊只看這些", 1, true), "the window marks the row")
        ok(UI.filterStatusText():find("等級統計 30～39", 1, true), "同步與診斷 says it")
        press(ns.LevelStats.c.cancel)
        eq(UI.countText:GetText(), "4/4", "取消: everyone again")
        ok(not ns.LevelStats.c.filter:IsShown(), "the words go")
        press(ns.LevelStats.c.rows[1]); eq(UI.countText:GetText(), "1/4", "60")
        press(ns.LevelStats.c.rows[1]); eq(UI.countText:GetText(), "4/4", "the same row again: everyone")
        press(ns.LevelStats.c.rows[5]); eq(UI.countText:GetText(), "1/4", "20～29")
        press(UI.clearButton)
        eq(UI.countText:GetText(), "4/4", "清除 clears it too")
        eq(UI.filters.levelBand, nil, "nothing left")
        press(ns.LevelStats.c.rows[2])
        eq(UI.countText:GetText(), "0/4", "an empty band shows nobody")
        press(ns.LevelStats.window().clear)
        eq(UI.countText:GetText(), "4/4", "取消篩選 in the window")
    end)

    test("GF-052-A 4 「等級 N 以上」 still works, alone and with a band", function()
        local ns = login()
        local UI = openPage(ns)
        UI.levelBox:SetText("20"); UI.levelBox._scripts.OnTextChanged(UI.levelBox) -- the client runs it on SetText
        wow.advance(1)
        eq(UI.countText:GetText(), "3/4", "20 and above (32, 60, 25)")
        ns.LevelStats.setBand(ns.LevelStats.bands()[5]) -- 20～29
        eq(UI.countText:GetText(), "1/4", "both apply")
        ns.LevelStats.setBand(nil)
        eq(UI.countText:GetText(), "3/4", "the band gone, 20 and above stays")
        ok(UI.filterStatusText():find("等級 20 以上", 1, true), "still said")
    end)

    test("GF-052-A 5 the bottom-row buttons stay left of 邀請 / 公會 and inside the page", function()
        local ns = login()
        local UI = openPage(ns)
        ns.LevelStats.setBand(ns.LevelStats.bands()[2])
        local function x(w) return w._points[1][4] end
        local list = { UI.levelStatsButton }
        -- GF-061-A: no 龍火護符 button any more; 團本意願 right after 等級統計.
        eq(ns.UI.attuneButton, nil, "no 龍火護符 button")
        if ns.UI.raidWishButton then
            list[#list + 1] = ns.UI.raidWishButton
            eq(x(ns.UI.raidWishButton), x(UI.levelStatsButton) + UI.levelStatsButton.gfWidth + 10, "團本意願 right after 等級統計")
        end
        list[#list + 1] = ns.LevelStats.c.cancel
        for i = 2, #list do ok(x(list[i - 1]) + list[i - 1]._w <= x(list[i]), "in order, no overlap " .. i) end
        local right = x(ns.LevelStats.c.cancel) + ns.LevelStats.c.cancel._w
        ok(right + 10 <= (UI.adminLeft or 0), "left of the guild buttons: " .. right .. " < " .. tostring(UI.adminLeft))
        ok(x(UI.levelStatsButton) >= 20, "inside the page")
    end)

    test("GF-052-A 6 confirmed alts are a note only; no roster: the window says so; ESC closes it", function()
        local ns = login()
        ns.Alts.mainOf = function(guid) if guid == "Player-0000-0000000A" then return { a = "x" } end end
        ns.LevelStats.open()
        ok(ns.LevelStats.window().alts:GetText():find("1 個是雙方都在工具箱確認過的分身", 1, true), "the note")
        ok(rowsText(ns):find("合計=4/2", 1, true), "the counts do not change")
        wow.reset({ inGuild = false })
        local ns2 = wow.login(ADDON_DIR)
        ns2.LevelStats.open()
        eq(ns2.LevelStats.window().none:GetText(), ns2.LevelStats.NO_ROSTER, "no roster")
        eq(ns2.LevelStats.diagText(), "名冊還沒載入", "diag")
        wow.pressEscape()
        ok(not ns2.LevelStats.window():IsShown(), "ESC closes it")
    end)

    test("GF-052-A 7 250 members: one count per redraw, quick; the diag line has no names", function()
        local r = {}
        for i = 1, 250 do r[i] = member(i, (i % 60) + 1, i % 3 == 0) end
        local ns = login(r)
        local UI = openPage(ns)
        ns.LevelStats.open()
        local before = ns.LevelStats.counted
        local t0 = os.clock()
        for _ = 1, 20 do ns.LevelStats.redraw() end
        local spent = os.clock() - t0
        eq(ns.LevelStats.counted - before, 20, "one pass per redraw")
        ok(spent < 2, "20 redraws of 250 in " .. string.format("%.3f", spent) .. " s")
        eq(ns.LevelStats.last.total.n, 250, "all counted")
        ns.LevelStats.setBand(ns.LevelStats.bands()[1])
        eq(UI.countText:GetText(), "4/250", "60: levels 60 (i = 59, 119, 179, 239)")
        local d = ns.LevelStats.diagText()
        ok(d:find("合計 250", 1, true) and d:find("名冊等級篩選：60", 1, true), d)
        ok(not d:find("等級1", 1, true), "no names")
    end)

    test("GF-052-A 8 help words: two sentences at most; nothing saved or sent", function()
        local ns = login()
        for _, k in ipairs({ "roster_levels", "ls_rows" }) do
            local x = ns.Help.TEXT[k]
            ok(x and x[1] ~= "" and x[2] ~= "", k)
            local _, n = x[2]:gsub("。", "")
            ok(n <= 2, k .. ": " .. n .. " sentences")
        end
        wow.state.sent = {}
        local UI = openPage(ns)
        ns.LevelStats.open()
        ns.LevelStats.setBand(ns.LevelStats.bands()[1])
        wow.advance(40)
        local mine = 0
        for _, s in ipairs(wow.state.sent) do if s.msg:find("LevelStats", 1, true) then mine = mine + 1 end end
        eq(mine, 0, "nothing on the wire")
        eq(GreenFangToolkitDB.levelStats, nil, "nothing saved")
        ok(UI.filters.levelBand ~= nil, "the filter is for this session")
    end)
end
