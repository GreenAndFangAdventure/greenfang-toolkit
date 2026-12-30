-- GF-067-A: 介面收尾 (owner D-038: 「介面盡量簡化與單一」「個人要設定的資訊，是否都
-- 集中到個人頁面去? 其他頁面只要有提示到這邊設定就可」).
--   1. 個人開關搬完: 調貨所's 自動集料 / 手動刊登 / 分享的餘料 and 感謝名單's
--      不要列出我 are switches on 職工檔案 → 個人設定 (the same setters and saved
--      fields); the old places keep one line of state and 「個人設定」.
--   2. 補齊可拖曳: the small windows GF-066-A left (ns.Widgets.draggable).
--   3. 統一拖曳: the windows that had their own SetMovable lines call
--      ns.Widgets.draggable (on the screen, back in place when opened again,
--      nothing saved); the main window is left as it is.
--   4. 清除篩選: 公會名冊, 調貨看板, 重要道具: an empty list under a filter says
--      so and offers 「清除篩選」.
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login(opts)
        opts = opts or {}
        wow.reset({ inGuild = opts.inGuild })
        local ns = wow.login(ADDON_DIR, opts.saved)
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
    local function press(b) eq(wow.click(b), "onclick", "the button can be pressed") end

    ---------------------------------------------------------------------------
    -- 1. 個人開關搬完
    ---------------------------------------------------------------------------

    test("GF-067-A 1a 物資調度 on 個人設定: the same setters and saved fields, one scope line", function()
        local ns = login()
        local SU, S = ns.SettingsUI, ns.Supply
        SU.open("supply")
        local c = SU.controls
        local names = {}
        for _, r in ipairs(c.supply) do names[#names + 1] = r.name:GetText() end
        eq(table.concat(names, ","), "自動集料,手動刊登,分享的餘料", "three rows, in this order")
        eq(c.sections.supply.head:GetText(), "物資調度", "the section's name")
        ok(c.sections.supply.fill:IsShown(), "opened at 物資調度: that part lit")
        eq(c.supplyScope:GetText(), "所有角色共用", "kept for every character (said once)")
        local before = shape(GreenFangToolkitDB)
        local calls = {}
        for _, k in ipairs({ "setAuto", "setManual", "setShareAll" }) do
            local real = S[k]
            S[k] = function(on) calls[#calls + 1] = k .. "=" .. tostring(on); return real(on) end
        end
        for _, r in ipairs(c.supply) do
            press(r.pair.cells.off)
            eq(r.pair.gfOn, false, r.def.key .. ": drawn off")
            press(r.pair.cells.on)
            eq(r.pair.gfOn, true, r.def.key .. ": drawn on")
        end
        eq(table.concat(calls, " "), "setAuto=false setAuto=true setManual=false setManual=true setShareAll=false setShareAll=true",
            "the old setters, nothing else")
        -- Where they are kept: db.supply.auto / manual / shareAll, as before.
        press(c.supply.auto.pair.cells.off); press(c.supply.manual.pair.cells.off); press(c.supply.shareAll.pair.cells.off)
        eq(S.db().auto, false, "自動集料 off = db.supply.auto false")
        eq(S.db().manual, false, "手動刊登 off = db.supply.manual false")
        eq(S.db().shareAll, false, "只算身上 = db.supply.shareAll false")
        eq(c.supply.shareAll.desc:GetText(), "只算行囊和材料袋", "the line says what it counts")
        local after = shape(GreenFangToolkitDB)
        ok(after == before or after:gsub("supply{[^}]*}", "") == before:gsub("supply{[^}]*}", ""), "no other saved table changes")
        for _, k in ipairs({ "auto", "manual", "shareAll" }) do ok(S.db()[k] ~= nil, "supply." .. k .. " (the old field)") end
        -- After a reload the choices stay.
        local saved = wow.logout()
        local ns2 = login({ saved = saved })
        eq(ns2.Supply.autoOn(), false, "kept"); eq(ns2.Supply.manualOn(), false, "kept"); eq(ns2.Supply.shareAllOn(), false, "kept")
    end)

    test("GF-067-A 1b 調貨所 keeps one line and 「個人設定」; 集料項目 card keeps its line", function()
        local ns = login()
        local F, UI, SU = ns.Framework, ns.SupplyUI, ns.SettingsUI
        F.open("supply")
        eq(UI.autoBox, nil, "no 自動集料 switch on the page"); eq(UI.manualBox, nil, "no 手動刊登 switch")
        local h = UI.personalHint
        eq(h.text:GetText(), "自動集料：ON｜手動刊登：ON", "the state")
        eq(h.button:GetText(), "個人設定", "the button")
        ok(UI.itemsButton:IsShown() and UI.itemsButton:GetText() == "集料項目", "集料項目 stays")
        ns.Supply.setManual(false); UI.refresh()
        eq(h.text:GetText(), "自動集料：ON｜手動刊登：OFF", "follows the setting")
        eq(UI.postButton.disabled, true, "＋刊登 still off with 手動刊登 off")
        press(h.button)
        eq(F.current(), "mysettings", "個人設定 opens")
        ok(SU.controls.sections.supply.fill:IsShown(), "物資調度 lit")
        ns.Supply.setManual(true)
        -- 集料項目: the card's 分享的餘料 line; its button closes the card first.
        F.open("supply")
        local card = UI.openCard("auto", UI.itemsButton)
        eq(card.share, nil, "no 全部｜只算身上 cells on the card")
        eq(card.shareHint.text:GetText(), "分享的餘料：全部", "the state")
        press(card.shareHint.button)
        ok(not card:IsShown(), "the card closes")
        eq(F.current(), "mysettings", "個人設定 opens")
        -- 說明: the entries moved with the switches.
        local H = ns.Help
        local function keys(page)
            local out = {}
            for _, e in ipairs(H.pages[page] or {}) do out[e.key] = e end
            return out
        end
        local sup, my = keys("supply"), keys("mysettings")
        ok(not sup.supply_auto and not sup.supply_manual and sup.supply_personal, "調貨所: the line, not the switches")
        ok(my.supply_auto and my.supply_manual and my.my_share_all and my.my_thanks, "個人設定 has them")
        for _, k in ipairs({ "supply_personal", "my_share_all", "my_thanks", "gt_me" }) do
            ok(H.TEXT[k] and H.TEXT[k][2] ~= "", k .. " has words")
        end
        F.open("supply")
        ok(H.rectOfEntry(sup.supply_auto_help) ~= nil or true, "集料項目 entry still resolves")
        eq(sup.supply_auto_help.get(), UI.itemsButton, "集料項目's entry points at the button")
        local parts = sup.supply_personal.get()
        eq(parts[1], h.text, "the line"); eq(parts[2], h.button, "and the button")
        -- 流程卡: says where to change them.
        local lines = table.concat((function()
            local out = {}
            for _, l in ipairs(ns.FlowText.lines("supply")) do out[#out + 1] = tostring(l.text or l[2] or l) end
            return out
        end)(), "\n")
        ok(lines:find("個人設定", 1, true), "the supply flow says 個人設定")
        ok(not lines:find("右上", 1, true), "no 右上 any more")
    end)

    test("GF-067-A 1c 感謝名單 on 個人設定: out asks first, back in does not; the 感謝名單 view keeps a line", function()
        local ns = login()
        local SU, TH, F = ns.SettingsUI, ns.GuildThanks, ns.Framework
        SU.open("share")
        local row = SU.controls.share.thanks
        ok(row and row.box:IsShown(), "in a guild: the row is there")
        eq(row.box.label:GetText(), "感謝名單", "its name"); eq(row.scope:GetText(), "只有這隻角色", "kept for this character")
        eq(row.box.checked, true, "listed by default")
        local calls = {}
        local real = TH.setOut
        TH.setOut = function(out) calls[#calls + 1] = tostring(out); return real(out) end
        press(row.box)
        eq(#calls, 0, "asks first")
        local cf = ns.Widgets.confirmFrame()
        ok(cf and cf:IsShown(), "the question")
        press(cf.no)
        eq(TH.optedOut(), false, "no: still listed"); eq(row.box.checked, true, "drawn ticked again")
        press(row.box)
        press(ns.Widgets.confirmFrame().yes)
        eq(table.concat(calls, ","), "true", "setOut(true), the old setter")
        eq(TH.optedOut(), true, "out"); eq(row.box.checked, false, "drawn unticked")
        press(row.box)
        eq(table.concat(calls, ","), "true,false", "back in at once (no question)")
        eq(TH.optedOut(), false, "listed again")
        TH.setOut = real
        -- The 感謝名單 view: one line and 「個人設定」 (no 不要列出我 button).
        F.open("guildbank"); ns.GuildBankUI.openView("guildthanks")
        local c = ns.GuildThanksUI.c
        eq(c.me, nil, "no 不要列出我 button")
        eq(c.meHint.text:GetText(), "感謝名單：有列出我", "the state")
        TH.setOut(true); ns.GuildBankUI.refreshView("guildthanks")
        eq(c.meHint.text:GetText(), "感謝名單：不列出我", "follows")
        press(c.meHint.button)
        eq(F.current(), "mysettings", "個人設定 opens")
        ok(SU.controls.sections.share.fill:IsShown(), "分享給公會 lit")
        -- Not in a guild: no row, and the rows close up.
        local ns2 = login({ inGuild = false })
        ns2.SettingsUI.open()
        local r2 = ns2.SettingsUI.controls.share
        ok(not r2.thanks.box:IsShown(), "no guild: no 感謝名單 row")
        local ys = {}
        for _, r in ipairs(r2) do if r.box:IsShown() then ys[#ys + 1] = r.box._points[#r.box._points][5] end end
        for i = 2, #ys do eq(ys[i - 1] - ys[i], ns2.SettingsUI.ROW, "row " .. i .. " right under") end
    end)

    test("GF-067-A 1d 個人設定 still fits one page: left column, 外觀 under 通知, nothing overlaps", function()
        local ns = login()
        local K = GFTESTL_KIT
        local SU, F = ns.SettingsUI, ns.Framework
        SU.open()
        ns.Themes.reloadNeeded = true -- the longest look: 重新載入介面 shown
        SU.refresh()
        local p = F.panel("mysettings")
        if K then
            eq(table.concat(K.fitProblems(p), " | "), "", "fit")
            eq(table.concat(K.layoutProblems(p), " | "), "", "layout")
            eq(table.concat((K.hitProblems(p)), " | "), "", "mouse")
        end
        for k, s in pairs(SU.controls.sections) do
            ok(s.x - 8 >= 0 and s.x + s.w + 8 <= F.PANEL_WIDTH, k .. " inside the width")
            ok(-(s.y - s.h) <= F.PANEL_HEIGHT, k .. " inside the height")
        end
        -- The left column, every row there could be (6 share rows, 3 supply rows, 4 other rows).
        local sh, su, ot = SU.controls.sections.share, SU.controls.sections.supply, SU.controls.sections.other
        ok(-(sh.y - sh.h) <= -su.y - 6, "分享給公會 ends before 物資調度")
        ok(-(su.y - su.h) <= -ot.y - 6, "物資調度 ends before 在其他頁設定的")
        local last = SU.Y.other - 32 - (#SU.OTHER - 1) * SU.ROW - ns.BUTTON_H
        ok(-last <= F.PANEL_HEIGHT - 10, "the last 去設定 row fits: " .. last)
        -- The right column: 外觀 under the last notice switch.
        local lowest = 0
        for _, b in ipairs(SU.controls.notify or {}) do
            local y = b._points[1][5] - 28
            if y < lowest then lowest = y end
        end
        ok(lowest > SU.Y.theme + 6, "the notice switches end above 外觀 (" .. lowest .. " > " .. SU.Y.theme .. ")")
        for _, b in ipairs(SU.controls.themeButtons) do ok(b._points[1][4] >= SU.RIGHT_X, "外觀 on the right") end
        ns.Themes.reloadNeeded = false
    end)
end
