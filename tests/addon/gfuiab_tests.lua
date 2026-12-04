-- GF-UI-AB (owner 2026-12-02: 「配方的流程、看板的流程、黑箱的流程我怕大家
-- 容易搞不懂。因為有哪些是自動判定，哪些是手動要處理可能要清晰一點」):
-- 委託訂單 (製作委託), 調貨看板 (綠皮調貨所) and 臨時黑箱 each get a 「流程」
-- button in the sub-tab row, at the same place, and a card in the 規則
-- card's look (Widgets.stepCard): each step line marked 【手動】 or 【自動】,
-- the numbers read from the code's constants. The text is FlowText.lua.
-- Layout, fit and mouse by GF-TEST-L's checks (GFTESTL_KIT), so this file
-- loads after gftestl_tests.lua. Offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local PAGES = { orders = "orders", supply = "supply", bank = "bank" }
    local ORDER = { "orders", "supply", "bank" }

    local function login()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        return ns
    end
    local function window(ns) return _G[ns.Framework.WINDOW_NAME] end
    local function centre(K, o) local r = K.rectOf(o); return (r.l + r.r) / 2, (r.t + r.b) / 2 end
    local function plain(t)
        return (tostring(t or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
    local function cjk(t)
        local n = 0
        for _ in plain(t):gmatch("[\228-\233][\128-\191][\128-\191]") do n = n + 1 end
        return n
    end
    local function textOf(f)
        local out = {}
        for _, e in ipairs(f.list) do out[#out + 1] = plain(e.head or e.text) end
        return table.concat(out, "\n")
    end
    local function has(text, s) return text:find(s, 1, true) ~= nil end
    -- Everything shown on the page (its own frames), by name and place.
    local function pageRects(ns, K, p)
        local out = {}
        for _, o in ipairs(wow.allObjects()) do
            local q, inside = o._parent, false
            while q do if q == p then inside = true; break end; q = q._parent end
            local shown = true
            local s = o
            while s do if s._shown == false then shown = false; break end; s = s._parent end
            if inside and shown and (o._kind == "Button" or o._kind == "CheckButton" or o._kind == "EditBox") then
                local okR, r = pcall(K.rectOf, o)
                if okR and r then
                    out[#out + 1] = string.format("%s %s %d,%d,%d,%d", o._kind, plain(o._text or ""), r.l, r.r, r.t, r.b)
                end
            end
        end
        return table.concat(out, " | ")
    end

    test("gfuiab GF-UI-AB 1 流程 on 製作委託, 綠皮調貨所 and 臨時黑箱: the same place in the sub-tab row, 2-4 characters, reached by the mouse; not on other pages", function()
        local ns = login()
        local F, K = ns.Framework, GFTESTL_KIT
        ok(K, "GF-TEST-L checks loaded")
        local where
        for _, id in ipairs(ORDER) do
            F.open(id)
            local b = F.flowButton()
            ok(b and b:IsShown(), id .. ": 流程 shown")
            eq(b and b.flowKey, PAGES[id], id .. ": its card")
            eq(b._parent, window(ns).subBar, id .. ": in the sub-tab row")
            eq(plain(b:GetText()):gsub("^%s+", ""), "流程", id .. ": its word")
            local n = cjk(b:GetText())
            ok(n >= 2 and n <= 4, id .. ": 2-4 characters (GF-UI-B)")
            local r = K.rectOf(b)
            local here = string.format("%d,%d,%d,%d", r.l, r.r, r.t, r.b)
            if where then eq(here, where, id .. ": the same place as on 製作委託") else where = here end
            eq(K.hitAt(centre(K, b)), b, id .. ": a click on 流程 reaches it")
            -- The row: no overlap, nothing cut or outside; the version still shown, right of 流程.
            local bar = window(ns).subBar
            bar._gfTheme = ns.Theme.FONT.button
            eq(table.concat(K.layoutProblems(bar), " | "), "", id .. ": sub-tab row, no overlap")
            eq(table.concat(K.fitProblems(bar), " | "), "", id .. ": sub-tab row, nothing cut")
            eq(table.concat((K.hitProblems(bar)), " | "), "", id .. ": sub-tab row, every button takes its click")
            local info = F.infoButton()
            ok(info:IsShown() and plain(info:GetText()) == ns.Themes.cornerText(F.versionText()), id .. ": the version still shown")
            ok(K.rectOf(info).l >= r.r + 8, id .. ": the version right of 流程")
            for _, t in ipairs(F.subTabButtons()) do
                if t:IsShown() then ok(K.rectOf(t).r + 8 <= r.l, id .. ": right of the sub-tabs") end
            end
            -- The mouse tip says what it is for (and that it is not 說明).
            b._scripts.OnEnter(b)
            eq((GameTooltip._lines[2] or {}).text, ns.FlowText.BUTTON_TIP, id .. ": the tip")
            b._scripts.OnLeave(b)
        end
        ok(not has(ns.FlowText.BUTTON_TIP, "說明"), "the tip is about steps")
        for _, id in ipairs({ "recipes", "character", "roster", "adventure", "settings" }) do
            if ns.Framework.panel(id) or true then
                local okOpen = pcall(F.open, id)
                if okOpen and F.current() == id then
                    eq(F.flowButton(), nil, id .. ": no 流程")
                end
            end
        end
    end)

    test("gfuiab GF-UI-AB 2 the cards: a press opens, a second press or ESC closes; another page or closing the window closes; in combat too", function()
        local ns = login()
        local F, FT = ns.Framework, ns.FlowText
        for _, id in ipairs(ORDER) do
            F.open(id)
            local b = F.flowButton()
            wow.click(b)
            local f = FT.card(PAGES[id])
            ok(f and f:IsShown(), id .. ": the card opens")
            eq(f.title:GetText(), FT.TITLE[PAGES[id]], id .. ": its title")
            ok(f.gfClose and f.gfClose:IsShown(), id .. ": its X")
            wow.click(b)
            ok(not f:IsShown(), id .. ": a second press closes it")
            wow.click(b)
            ok(f:IsShown(), id .. ": open again")
            wow.pressEscape()
            ok(not f:IsShown(), id .. ": ESC closes the card")
            ok(F.isShown(), id .. ": and only the card (the window stays)")
            wow.click(b)
            wow.click(f.gfClose)
            ok(not f:IsShown(), id .. ": the X closes it")
        end
        -- Another page: the card goes; a page without 流程 too.
        F.open("orders"); wow.click(F.flowButton())
        ok(FT.card("orders"):IsShown(), "orders card open")
        F.open("supply")
        ok(not FT.card("orders"):IsShown(), "another page closes it")
        wow.click(F.flowButton())
        F.open("recipes")
        ok(not FT.card("supply"):IsShown(), "a page without 流程 closes it")
        -- The window closing.
        F.open("bank"); wow.click(F.flowButton())
        ok(FT.card("bank"):IsShown(), "bank card open")
        window(ns):Hide()
        ok(not FT.card("bank"):IsShown(), "closing the window closes it")
        -- In combat: plain frames, nothing protected (as 規則).
        F.open("orders")
        wow.enterCombat()
        wow.click(F.flowButton())
        ok(FT.card("orders"):IsShown(), "opens in combat")
        wow.pressEscape()
        ok(not FT.card("orders"):IsShown(), "ESC closes in combat")
        wow.leaveCombat()
    end)

    test("gfuiab GF-UI-AB 3 every step line is marked 【手動】 or 【自動】 (word and colour), both kinds on each card, headings are titles", function()
        local ns = login()
        local W, FT = ns.Widgets, ns.FlowText
        eq(W.STEP_TAG.manual, "【手動】", "the manual mark")
        eq(W.STEP_TAG.auto, "【自動】", "the auto mark")
        ok(W.STEP_TAG_COLOR.manual ~= W.STEP_TAG_COLOR.auto, "two colours")
        for _, key in ipairs(ORDER) do
            local list = FT.lines(key)
            local n = { manual = 0, auto = 0 }
            for i, e in ipairs(list) do
                if e.head then
                    ok(e.tag == nil and plain(e.head) ~= "", key .. " line " .. i .. ": a heading")
                else
                    ok(e.tag == "manual" or e.tag == "auto", key .. " line " .. i .. " marked: " .. plain(e.text))
                    if n[e.tag] then n[e.tag] = n[e.tag] + 1 end
                    ok(plain(e.text) ~= "", key .. " line " .. i .. ": words")
                end
            end
            ok(n.manual >= 3 and n.auto >= 3, key .. ": both kinds (" .. n.manual .. " 手動, " .. n.auto .. " 自動)")
            ok(list[1].head ~= nil, key .. ": starts with a heading")
            -- Drawn: every text line has its mark beside it, in its colour, at every scroll place.
            ns.Framework.open(key)
            local f = FT.open(key, ns.Framework.flowButton())
            local seen = 0
            for off = 0, ns.Widgets.stepMaxOffset(f.list) do
                f.bar.scrollTo(off)
                for _, fs in ipairs(f.shown) do
                    if fs.gfTag then
                        seen = seen + 1
                        local tag = fs.gfTag
                        ok(tag:IsShown(), key .. ": the mark shown")
                        local which = tag:GetText() == W.STEP_TAG.manual and "manual" or (tag:GetText() == W.STEP_TAG.auto and "auto")
                        ok(which, key .. ": the mark's word (" .. tostring(tag:GetText()) .. ")")
                        local c = W.COLOR[W.STEP_TAG_COLOR[which or "manual"]]
                        local tc = tag._color or {}
                        ok(tc[1] == c[1] and tc[2] == c[2] and tc[3] == c[3], key .. ": the mark's colour")
                    end
                end
            end
            ok(seen >= n.manual + n.auto, key .. ": marks drawn (" .. seen .. ")")
            f:Hide()
        end
    end)

    test("gfuiab GF-UI-AB 4 the numbers come from the code: change a constant, the card says the new number", function()
        local ns = login()
        local FT, O, L, R = ns.FlowText, ns.Orders, ns.SupplyListings, ns.BankRequests
        local D = 86400
        local function card(key) return textOf({ list = FT.lines(key) }) end
        -- As they are now.
        local o = card("orders")
        local st = O.staleDays()
        ok(has(o, ns.OrdersUI.STATE_NAME.waiting .. " " .. st.waiting .. " 天"), "orders: 待受理 days")
        ok(has(o, ns.OrdersUI.STATE_NAME.making .. " " .. st.making .. " 天"), "orders: 已接單 days")
        ok(has(o, "超過 " .. st.checking .. " 天"), "orders: 待交付 days")
        ok(has(o, "交付滿 " .. math.floor(O.CRAFTER_CLOSE / D) .. " 天"), "orders: 工匠結案 days")
        ok(has(o, "後 " .. math.floor(O.KEEP_CLOSED / D) .. " 天，移到「歷史」"), "orders: history days")
        ok(has(o, "交付後 " .. st.unpaid .. " 天還沒付款"), "orders: GF-006-I unpaid days")
        local s = card("supply")
        ok(has(s, "可選 3／7／14／30 天，預設 14 天"), "supply: the listing days")
        ok(has(s, "再留 " .. math.floor(L.KEEP_ENDED / D) .. " 天"), "supply: ended kept")
        local b = card("bank")
        ok(has(b, math.floor(R.EXPIRE / D) .. " 天沒核准"), "bank: expiry")
        ok(has(b, "保留 " .. math.floor(R.KEEP / D) .. " 天"), "bank: kept")
        -- Changed: the card follows (each time it opens).
        local keep = { O.STALE_DAYS, O.CRAFTER_CLOSE, O.KEEP_CLOSED, L.DAYS, L.DEFAULT_DAYS, L.KEEP_ENDED, R.EXPIRE, R.KEEP }
        O.STALE_DAYS = { waiting = 5, making = 6, checking = 4, unpaid = 7 }
        O.CRAFTER_CLOSE, O.KEEP_CLOSED = 21 * D, 9 * D
        L.DAYS, L.DEFAULT_DAYS, L.KEEP_ENDED = { 2, 5 }, 5, 11 * D
        R.EXPIRE, R.KEEP = 3 * D, 45 * D
        local okRun, err = pcall(function()
            ns.Framework.open("orders")
            local btn = ns.Framework.flowButton()
            wow.click(btn)
            o = textOf(FT.card("orders"))
            ok(has(o, "待受理 5 天") and has(o, "已接單 6 天") and has(o, "超過 4 天"), "orders: new reminder days")
            ok(has(o, "交付滿 21 天") and has(o, "後 9 天"), "orders: new 工匠結案 / history days")
            ok(has(o, "交付後 7 天還沒付款") and has(o, "每 7 天一次"), "orders: GF-006-I new unpaid days")
            -- The player's own reminder days (/gftk orders days) are what the card says.
            ok(O.setStaleDays(8, 9, 10), "set my days")
            wow.click(btn); wow.click(btn)
            o = textOf(FT.card("orders"))
            ok(has(o, "待受理 8 天") and has(o, "已接單 9 天") and has(o, "超過 10 天"), "orders: my reminder days")
            s = card("supply")
            ok(has(s, "可選 2／5 天，預設 5 天") and has(s, "再留 11 天"), "supply: new days")
            b = card("bank")
            ok(has(b, "3 天沒核准") and has(b, "後 3 天沒交付") and has(b, "保留 45 天"), "bank: new days")
        end)
        O.STALE_DAYS, O.CRAFTER_CLOSE, O.KEEP_CLOSED, L.DAYS, L.DEFAULT_DAYS, L.KEEP_ENDED, R.EXPIRE, R.KEEP =
            keep[1], keep[2], keep[3], keep[4], keep[5], keep[6], keep[7], keep[8]
        if not okRun then error(err, 0) end
        -- The button names are the pages' own.
        o = card("orders")
        for _, k in ipairs({ "accept", "decline", "deliver", "deal", "return", "cancel", "release", "propose", "answer", "close" }) do
            ok(has(o, "「" .. ns.OrdersUI.BUTTON[k].tip .. "」"), "orders names " .. ns.OrdersUI.BUTTON[k].tip)
        end
        b = card("bank")
        for _, k in ipairs({ "approve", "reject", "deliver", "received", "notreceived", "withdraw", "cancel" }) do
            ok(has(b, "「" .. R.ACTION_TEXT[k] .. "」"), "bank names " .. R.ACTION_TEXT[k])
        end
        s = card("supply")
        ok(has(s, "「" .. ns.SupplyUI.POST_TEXT .. "」") and has(s, "「" .. ns.SupplyUI.MANUAL_TEXT .. "」"), "supply names")
    end)

    test("gfuiab GF-UI-AB 5 the cards' layout: no overlap, nothing outside, nothing cut, the X takes its click; scrolled to the end the last line is shown", function()
        local ns = login()
        local K, W, FT = GFTESTL_KIT, ns.Widgets, ns.FlowText
        local ui = UIParent and K.rectOf(UIParent)
        for _, id in ipairs(ORDER) do
            ns.Framework.open(id)
            local btn = ns.Framework.flowButton()
            wow.click(btn)
            local f = FT.card(PAGES[id])
            f._gfTheme = ns.Theme.FONT.button
            local function checks(what)
                eq(table.concat(K.layoutProblems(f), " | "), "", what .. ": no overlap, nothing outside")
                eq(table.concat(K.fitProblems(f), " | "), "", what .. ": nothing cut")
                eq(table.concat((K.hitProblems(f)), " | "), "", what .. ": every button takes its click")
            end
            checks(id .. " top")
            -- Each line fits its width by the toolkit's upper estimate as well (one line, no wrapping).
            local textW = W.stepTextWidth() - 16 - W.STEP_TAG_W
            for _, e in ipairs(f.list) do
                if e.text then
                    ok(ns.labelWidth(e.text) <= textW, id .. ": fits (" .. ns.labelWidth(e.text) .. " <= " .. textW .. ") " .. e.text)
                    ok(wow.textWidth(e.text, ns.LABEL_FONT) <= textW, id .. ": fits by the mock " .. e.text)
                end
            end
            ok(ns.labelWidth(W.STEP_TAG.manual) <= W.STEP_TAG_W - 8 and ns.labelWidth(W.STEP_TAG.auto) <= W.STEP_TAG_W - 8, "the marks fit their column")
            -- Under the button, right edges lined up, on the screen.
            local r, br = K.rectOf(f), K.rectOf(btn)
            eq(r.r, br.r, id .. ": right edge under 流程")
            ok(r.t <= br.b, id .. ": under 流程")
            if ui then ok(r.l >= ui.l and r.b >= ui.b, id .. ": on the screen") end
            eq(K.hitAt(centre(K, f.gfClose)), f.gfClose, id .. ": a click on the X reaches it")
            -- It scrolls: the bar works, the wheel works, the last line is shown at the end.
            local maxOff = W.stepMaxOffset(f.list)
            ok(maxOff > 0 and f.bar:IsShown(), id .. ": more lines than fit, the bar shown")
            f._scripts.OnMouseWheel(f, -1)
            eq(f.offset, math.min(2, maxOff), id .. ": the wheel moves two lines")
            f.bar.scrollTo(maxOff)
            local last = f.list[#f.list]
            local lastShown = f.shown[#f.shown]
            eq(lastShown and lastShown:GetText(), last.head or last.text, id .. ": the last line is shown at the end")
            checks(id .. " end")
            local lr = K.rectOf(lastShown)
            ok(lr.b >= r.b + W.CARD_PAD - 2, id .. ": the last line inside the card")
            f.bar.scrollTo(0)
            eq(f.shown[1]:GetText(), f.list[1].head, id .. ": back to the top")
            f:Hide()
        end
    end)

    test("gfuiab GF-UI-AB 6 the pages are as they were: every button in place with and without 流程 (委託 with 別人的單, 黑箱 申領 view)", function()
        local ns = login()
        local K, F = GFTESTL_KIT, ns.Framework
        local cases = {
            { id = "orders" }, { id = "supply" }, { id = "bank" },
            { id = "bank", view = "requests" }, { id = "bank", view = "setup" },
        }
        for _, c in ipairs(cases) do
            local what = c.id .. (c.view and (" " .. c.view) or "")
            local def
            for _, d in ipairs(F.availableModules()) do if d.id == c.id then def = d end end
            ok(def and def.flow == PAGES[c.id], what .. ": the page has flow")
            local function snap()
                F.open(c.id)
                if c.view then ns.BankUI.setView(c.view) end
                local p = F.panel(c.id)
                return pageRects(ns, K, p), p
            end
            local with, p = snap()
            if c.id == "orders" then ok(ns.OrdersUI.othersCheck and ns.OrdersUI.othersCheck:IsShown(), "GF-006-G 別人的單 is there") end
            ok(F.flowButton() ~= nil, what .. ": 流程 shown")
            -- The 流程 button stays clear of every part the page shows (the
            -- sub-tab row lies over the page's empty top band, as the sub-tabs do).
            local br = K.rectOf(F.flowButton())
            local clash = {}
            for _, o in ipairs(wow.allObjects()) do
                local q, inside = o._parent, false
                while q do if q == p then inside = true; break end; q = q._parent end
                local shown, s = true, o
                while s do if s._shown == false then shown = false; break end; s = s._parent end
                if inside and shown and o._kind ~= "Frame" and o._kind ~= "ScrollFrame" and not o._allPoints then
                    local okR, r = pcall(K.rectOf, o)
                    if okR and r and r.l < br.r and r.r > br.l and r.b < br.t and r.t > br.b then
                        clash[#clash + 1] = tostring(o._kind) .. " " .. plain(o._text or "")
                    end
                end
            end
            eq(table.concat(clash, " | "), "", what .. ": 流程 covers nothing of the page")
            local saved = def.flow
            def.flow = nil
            local without = snap()
            def.flow = saved
            eq(F.flowButton(), nil, what .. ": without flow, no button")
            eq(with, without, what .. ": every button of the page in the same place")
            ok(#with > 0, what .. ": buttons compared")
            -- The page's own checks still pass.
            snap()
            p._gfTheme = ns.Theme.FONT.button
            eq(table.concat((K.hitProblems(p)), " | "), "", what .. ": every button of the page takes its click")
        end
    end)

    test("gfuiab GF-UI-AB 7 說明 frames 流程 on the three pages (its words say 手動 and 自動), not on the others; the cards' glyphs are the game font's", function()
        local ns = login()
        local H, F = ns.Help, ns.Framework
        ok(H.TEXT.flow and H.TEXT.flow[1] == "流程", "the words' name")
        ok(has(H.TEXT.flow[2], "【手動】") and has(H.TEXT.flow[2], "【自動】"), "the words say both marks")
        local rectOf = H.rectOf
        H.rectOf = function(o) return GFTESTL_KIT.rectOf(o) end
        local okRun, err = pcall(function()
            for _, id in ipairs(ORDER) do
                F.open(id)
                local w = window(ns)
                local found
                for _, en in ipairs(H.entriesFor(w)) do
                    if en.key == "flow" then found = H.rectOfEntry(en) end
                end
                ok(found, id .. ": 說明 has 流程")
            end
            F.open("recipes")
            for _, en in ipairs(H.entriesFor(window(ns))) do
                if en.key == "flow" then eq(H.rectOfEntry(en), nil, "recipes: nothing for 流程") end
            end
        end)
        H.rectOf = rectOf
        if not okRun then error(err, 0) end
        -- Glyphs: ASCII, CJK, CJK punctuation (【】 are U+3010 / U+3011), full-width forms; the arrow is a texture.
        local function allowed(cp)
            return cp < 0x80 or (cp >= 0x4E00 and cp <= 0x9FFF) or (cp >= 0x3000 and cp <= 0x303F) or (cp >= 0xFF00 and cp <= 0xFFEF)
        end
        for _, key in ipairs(ORDER) do
            for _, e in ipairs(ns.FlowText.lines(key)) do
                local s = plain(e.head or e.text)
                local i = 1
                while i <= #s do
                    local c = s:byte(i)
                    local len = c < 0x80 and 1 or c < 0xE0 and 2 or c < 0xF0 and 3 or 4
                    local cp = len == 1 and c or (c % (2 ^ (7 - len)))
                    for k = 2, len do cp = cp * 64 + (s:byte(i + k - 1) or 0x80) % 64 end
                    ok(allowed(cp), string.format("%s: U+%04X in %q", key, cp, s))
                    i = i + len
                end
            end
        end
    end)
end
