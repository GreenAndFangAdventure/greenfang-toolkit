-- GF-064-A: 個人設定集中到個人頁面 (owner D-038 ③④: 「個人要設定的資訊，是否都
-- 集中到個人頁面去? 其他頁面只要有提示到這邊設定就可」; design GF-062-A §3.8).
--   1. 職工檔案 has two pages: 角色資料, 個人設定.
--   2. 分享給公會: each switch calls the setter its old place called; nothing
--      new is saved; 參加評價 is optOut drawn the other way round; scope words.
--   3. The old places keep a line of state and 「個人設定」 (it closes the
--      pop-up and opens the page at that part).
--   4. 通知: the bell's 「設定」 opens the page's 通知 part; the same switches.
--   5. 外觀 on the page; 同步與診斷 keeps one line.
--   6. 在其他頁設定的: state lines and 「去設定」 (read only).
--   7. Layout: inside the page, nothing overlaps, every button can be pressed.
--   8. 說明 keys moved with their switches; the neutral theme's words.
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login(saved)
        wow.reset()
        local ns = wow.login(ADDON_DIR, saved)
        ns.Share.rand = function(a) return a end
        wow.advance(25)
        return ns
    end
    local function keysOf(t)
        local out = {}
        for k in pairs(type(t) == "table" and t or {}) do out[#out + 1] = tostring(k) end
        table.sort(out)
        return table.concat(out, ",")
    end
    -- The saved tables' key lists, two levels down (a new or renamed field shows).
    local function shape(db)
        local out = {}
        for k, v in pairs(db) do
            out[#out + 1] = tostring(k)
            if type(v) == "table" then out[#out + 1] = tostring(k) .. "{" .. keysOf(v) .. "}" end
        end
        table.sort(out)
        return table.concat(out, " ")
    end

    test("GF-064-A 1 職工檔案: 角色資料 then 個人設定 on the sub-tab row", function()
        local ns = login()
        local F = ns.Framework
        local pages = F.pagesOf("profile")
        local ids = {}
        for _, d in ipairs(pages) do ids[#ids + 1] = d.id .. "=" .. F.pageTitle(d) end
        eq(table.concat(ids, ","), "character=角色資料,mysettings=個人設定", "two pages, in this order")
        F.open("mysettings")
        eq(F.currentEntry(), "profile", "under 職工檔案")
        local shown = {}
        for _, b in ipairs(F.subTabButtons()) do if b:IsShown() then shown[#shown + 1] = b:GetText() end end
        eq(table.concat(shown, ","), "角色資料,個人設定", "the sub-tabs")
    end)

    test("GF-064-A 2 分享給公會: the same setters, nothing new saved, 參加評價 = not optOut, scope words", function()
        local ns = login()
        local SU = ns.SettingsUI
        SU.open()
        local c = SU.controls
        local names = {}
        for _, r in ipairs(c.share) do names[#names + 1] = r.box.label:GetText() .. "/" .. r.scope:GetText() end
        -- GF-067-A: 感謝名單 (was 不要列出我 on 公會銀行) is the sixth, in a guild.
        eq(table.concat(names, ","), "職責定位/只有這隻角色,龍火護符/只有這隻角色,團本意願/只有這隻角色,所在地區/所有角色共用,參加評價/只有這隻角色,感謝名單/只有這隻角色",
            "six rows and where each is kept")
        local before = shape(GreenFangToolkitDB)
        local guid = wow.state.player.guid
        -- Each switch: off, then on again, through the page.
        local reads = {
            prof = function() return ns.Profile.sharing() end,
            amulet = function() return ns.Attune.sharing() end,
            raid = function() return ns.RaidWish.sharing() end,
            where = function() return ns.Sync.shareLocation() end,
            rec = function() return ns.Recommend.participating() end,
        }
        for key, read in pairs(reads) do
            local box = c.share[key].box
            eq(box.checked, true, key .. ": on by default")
            wow.click(box)
            eq(read(), false, key .. ": off by the page")
            eq(box.checked, false, key .. ": drawn off")
            wow.click(box)
            eq(read(), true, key .. ": on again")
        end
        eq(shape(GreenFangToolkitDB), before, "no saved table gains or loses a key (all back on)")
        -- Where the off states are kept: the old fields (settings.shareLocation = false is the old off state).
        wow.click(c.share.rec.box)
        eq(ns.db.recommend.chars[guid].optOut, true, "參加評價 off = optOut (saved as before)")
        wow.click(c.share.where.box)
        eq(GreenFangToolkitDB.settings.shareLocation, false, "所在地區 off = settings.shareLocation false")
        wow.click(c.share.prof.box)
        eq(ns.db.profile.chars[guid].share, false, "職責定位 off = profile share false")
        wow.click(c.share.raid.box)
        eq(ns.db.raidWish.chars[guid].noShare, true, "團本意願 off = noShare")
        wow.click(c.share.amulet.box)
        eq(ns.db.attune.chars[guid].noShare, true, "龍火護符 off = noShare")
    end)

    test("GF-064-A 3 the old places: a line of state and 「個人設定」, which closes the pop-up and lights the part", function()
        local ns = login()
        local SU, F = ns.SettingsUI, ns.Framework
        -- 角色資料: 職責定位
        F.open("character")
        local P = ns.ProfileUI
        P.refresh()
        local h = P.controls.shareHint
        eq(h.text:GetText(), "分享給公會：開", "角色資料 says it")
        eq(h.button:GetText(), "個人設定", "and the button")
        ok(not P.controls.share, "no switch left there")
        ns.Profile.setShare(false)
        P.refresh()
        eq(h.text:GetText(), "分享給公會：關", "follows")
        wow.click(h.button)
        eq(F.current(), "mysettings", "opens 個人設定")
        eq(SU.focus, "share", "分享給公會 lit")
        ok(SU.controls.sections.share.fill:IsShown(), "its fill shown")
        ok(not SU.controls.sections.notify.fill:IsShown(), "only that part")
        eq(SU.controls.share.prof.box.checked, false, "the page agrees")
        -- 團本意願 window
        local w = ns.RaidWishUI.open()
        local c = ns.RaidWishUI.controls or {}
        local share = c.share
        ok(share and share.text:GetText() == "分享給公會：開", "團本意願 says it: " .. tostring(share and share.text:GetText()))
        ok(share.button:IsShown(), "個人設定 there")
        ok(c.clear and c.clear:IsShown(), "清除我的設定 stays (it clears the wish itself)")
        wow.click(share.button)
        ok(not w:IsShown(), "the window closes")
        eq(F.current(), "mysettings", "the page opens")
        -- Switching page puts the light out.
        F.open("character")
        eq(SU.focus, nil, "no part lit after leaving")
    end)

    test("GF-064-A 4 通知: the bell's 設定 opens the page's 通知; the same switches, saved as before", function()
        local ns = login()
        local SU, N, NU = ns.SettingsUI, ns.Notify, ns.NotifyUI
        ns.Framework.open("roster")
        NU.open()
        local list = NU.list()
        eq(list.settings, nil, "no switches inside the list any more")
        wow.click(list.setup)
        ok(not list:IsShown(), "the list closes")
        eq(ns.Framework.current(), "mysettings", "個人設定 opens")
        eq(SU.focus, "notify", "at 通知")
        local boxes = SU.controls.notify
        eq(#boxes, #NU.settingsRows(), "every switch")
        local cols = {}
        for _, b in ipairs(boxes) do cols[b.col] = true end
        ok(cols[0] and cols[1], "two columns")
        local radar
        for _, b in ipairs(boxes) do if b.key == "radar" then radar = b end end
        local was = N.enabled("radar")
        eq(radar.gfOn, was, "需求雷達 drawn as set")
        radar:SetChecked(not was); radar._scripts.OnClick(radar)
        eq(N.enabled("radar"), not was, "switched by the page")
        local off = GreenFangToolkitDB.settings.modules.notify and GreenFangToolkitDB.settings.modules.notify.off
        ok(type(off) == "table", "saved where it was (settings.modules.notify.off)")
        N.setEnabled("radar", was)
        SU.refresh()
        eq(radar.gfOn, was, "redrawn from the setting")
        eq(SU.controls.notifyNote:GetText(), SU.NOTIFY_NOTE, "says which are per character")
    end)

    test("GF-064-A 5 外觀 on the page; 同步與診斷 keeps 「外觀：…｜分享位置：…」 and 個人設定", function()
        local ns = login()
        local SU = ns.SettingsUI
        SU.open("theme")
        local b = SU.controls.themeButtons
        eq(#b, 4, "自動 綠皮 爐石 中性")
        eq(SU.controls.themeScope:GetText(), "只有這隻角色", "per character")
        ns.Diag.open()
        local h = ns.Diag.themeHint
        local t0 = h.text:GetText()
        ok(t0:find("^外觀：") and t0:find("（自動）", 1, true) and t0:find("分享位置：開", 1, true), "the line: " .. t0)
        eq(#(ns.Diag.themeButtons or {}), 0, "no theme buttons left there")
        wow.click(b[3]) -- 爐石
        eq(ns.Themes.choice(), "hearth", "chosen on the page")
        ns.Diag.refresh()
        ok(h.text:GetText():find("外觀：爐石", 1, true) and not h.text:GetText():find("自動", 1, true), "同步與診斷 follows: " .. h.text:GetText())
        ok(SU.controls.reload:IsShown(), "重新載入介面 on the page when the colours wait")
        wow.click(h.button)
        ok(not ns.Diag.window():IsShown(), "同步與診斷 closes")
        eq(ns.Framework.current(), "mysettings", "the page opens")
    end)

    test("GF-064-A 6 在其他頁設定的: state lines and 去設定 (read only)", function()
        local ns = login()
        local SU = ns.SettingsUI
        SU.open("other")
        local before = shape(GreenFangToolkitDB)
        local o = SU.controls.other
        ok(o.raid.state:IsShown(), "團本意願 shown")
        eq(o.raid.state:GetText(), "還沒填", "nothing set yet")
        ns.RaidWish.setMine({ raids = "b", slots = { { d = 1, s = 40, l = 4 } } })
        SU.refresh()
        eq(o.raid.state:GetText(), "想去 1 個團本、每週 1 段", "after setting")
        -- GF-067-A: 調貨所 and 感謝名單 are switches on this page now (物資調度, 分享給公會): no line here.
        eq(o.supply, nil, "no 調貨所 line"); eq(o.thanks, nil, "no 感謝名單 line")
        ok(SU.controls.supply.auto.pair:IsShown(), "物資調度 on the page instead")
        ok(o.xg.state:GetText() == "關", "跨公會 off by default")
        ok(not o.bank.state:IsShown(), "保管公產 only for a custodian")
        ok(o.services.state:IsShown(), "我的服務")
        -- The rows close up: no gap where a row is hidden.
        local ys = {}
        for _, r in ipairs(o) do if r.go:IsShown() then ys[#ys + 1] = r.go._points[1][5] end end
        for i = 2, #ys do eq(ys[i - 1] - ys[i], SU.ROW, "row " .. i .. " right under") end
        -- 去設定
        wow.click(o.raid.go)
        ok(ns.RaidWishUI.window():IsShown(), "團本意願 window")
        ns.RaidWishUI.window():Hide()
        wow.click(o.services.go)
        ok(ns.OrdersUI.servicesPopup:IsShown(), "我的服務 window")
        ns.OrdersUI.servicesPopup:Hide()
        wow.click(o.xg.go)
        ok(ns.CrossGuildUI.window():IsShown(), "跨公會 window")
        ns.CrossGuildUI.window():Hide()
        ns.RaidWish.clearMine()
        -- Reading the lines wrote nothing (the wish set above is cleared again: RaidWish's own fields).
        eq(shape(GreenFangToolkitDB), before, "no saved table gains or loses a key")
    end)

    test("GF-064-A 7 layout: inside the page, nothing overlaps, every button can be pressed", function()
        local ns = login()
        local K = GFTESTL_KIT
        ns.SettingsUI.open()
        ns.Themes.reloadNeeded = true -- the longest look: 重新載入介面 shown
        ns.SettingsUI.refresh()
        local p = ns.Framework.panel("mysettings")
        if K then
            eq(table.concat(K.fitProblems(p), " | "), "", "fit")
            eq(table.concat(K.layoutProblems(p), " | "), "", "layout")
            eq(table.concat((K.hitProblems(p)), " | "), "", "mouse")
        end
        -- Every part inside 1100 x 680 (no scrolling needed).
        local SU = ns.SettingsUI
        for k, s in pairs(SU.controls.sections) do
            ok(s.x - 8 >= 0 and s.x + s.w + 8 <= ns.Framework.PANEL_WIDTH, k .. " inside the width")
            ok(-(s.y - s.h) <= ns.Framework.PANEL_HEIGHT, k .. " inside the height")
        end
        local last = SU.Y.other - 32 - (#SU.OTHER - 1) * SU.ROW - ns.BUTTON_H
        ok(-last <= ns.Framework.PANEL_HEIGHT - 10, "the last 去設定 row fits: " .. last)
        ns.Themes.reloadNeeded = false
        -- The old places: the state line clear of its neighbours.
        ns.Framework.open("character")
        local cp = ns.Framework.panel("character")
        if K then
            local bad = {}
            for _, s in ipairs(K.layoutProblems(cp)) do if s:find("分享", 1, true) or s:find("個人設定", 1, true) then bad[#bad + 1] = s end end
            eq(table.concat(bad, " | "), "", "角色資料: the new lines meet nothing")
        end
    end)

    test("GF-064-A 8 說明: the keys moved with their switches; neutral theme words; the toc", function()
        local ns = login()
        local H = ns.Help
        local function keys(page)
            local out = {}
            for _, e in ipairs(H.pages[page] or {}) do out[e.key] = true end
            return out
        end
        local my, ch, st = keys("mysettings"), keys("character"), keys("settings")
        for _, k in ipairs({ "prof_share", "set_location", "my_amulet", "my_raid", "my_rec", "my_theme", "my_other", "my_notify" }) do
            ok(my[k], "個人設定 has " .. k)
            ok(H.TEXT[k] and H.TEXT[k][2] ~= "", k .. " has words")
        end
        ok(not ch.prof_share and ch.prof_share_hint, "角色資料: the hint, not the switch")
        ok(not st.set_location and st.set_personal, "同步與診斷: the line, not the switch")
        -- (The frames on the page: gfuir_tests 「every page of the main window」 checks mysettings too.)
        -- The neutral theme: 臨時黑箱 becomes its word in the tips.
        ns.Themes.choose("neutral")
        local tip
        for _, d in ipairs(ns.SettingsUI.OTHER) do if d.key == "bank" then tip = d.tip end end
        ok(tip:find(ns.Themes.term("bank"), 1, true) and not tip:find("臨時黑箱", 1, true), "neutral words: " .. tip)
        ns.Themes.choose("auto")
        -- The toc lists the file once, last.
        local f = assert(io.open(ADDON_DIR .. "/GreenFangToolkit.toc", "rb"))
        local toc = f:read("*a"); f:close()
        local _, n2 = toc:gsub("SettingsUI%.lua", "")
        eq(n2, 1, "SettingsUI.lua in the toc once")
    end)
end
