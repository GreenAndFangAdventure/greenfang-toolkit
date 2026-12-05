-- GF-UI-AA (owner 2026-12-01: 「請把問題回報處連結放到工具箱內」): 同步與診斷
-- has a 「問題回報」 button; it opens a small window with a three-line how-to,
-- the report link in an edit box (selected, put back if typed over, Ctrl+C),
-- the toolkit's version and 關閉; ESC closes it. The link is only in
-- ns.Config.report.url; "" means no button. The layout, fit and mouse
-- checks are GF-TEST-L's (GFTESTL_KIT, tests/addon/gftestl_tests.lua).
-- Offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local URL = "https://discord.com/channels/1291774352815030293/1577175905892180031"

    local function login(url)
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        if url ~= nil then ns.Config.report.url = url end
        wow.advance(25)
        return ns
    end
    local function diag(ns)
        ns.Diag.open()
        local w = ns.Diag.window()
        w._gfTheme = ns.Theme.FONT.button
        return w
    end
    local function checks(K, root, what)
        local lay, parts = K.layoutProblems(root)
        eq(table.concat(lay, " | "), "", what .. ": no overlap, nothing outside")
        ok(parts >= 5, what .. ": parts measured (" .. tostring(parts) .. ")")
        eq(table.concat(K.fitProblems(root), " | "), "", what .. ": nothing cut")
        local hits, n = K.hitProblems(root)
        eq(table.concat(hits, " | "), "", what .. ": every button takes its click")
        return n
    end

    test("gfuiaa GF-UI-AA 1 the link is the setting; 問題回報 on 同步與診斷, 2-4 characters, reached by the mouse", function()
        local ns = login()
        eq(ns.Config.report.url, URL, "the link in Config")
        eq(ns.Diag.reportURL(), URL, "read from Config")
        local w = diag(ns)
        local b = ns.Diag.reportButton
        ok(b and b:IsShown() and b._parent == w, "the button on the window")
        eq(b:GetText(), "問題回報", "its name")
        local n = 0
        for _ in b:GetText():gmatch("[\192-\255][\128-\191]*") do n = n + 1 end
        ok(n >= 2 and n <= 4, "2-4 characters (GF-UI-B)")
        local K = GFTESTL_KIT
        ok(K, "GF-TEST-L checks loaded")
        local x, y = (function() local r = K.rectOf(b); return (r.l + r.r) / 2, (r.t + r.b) / 2 end)()
        eq(K.hitAt(x, y), b, "a click on 問題回報 reaches it")
        -- Its own row: above the bottom row, under the scrolling text.
        local br, sr = K.rectOf(b), K.rectOf(w.scroll)
        for _, other in ipairs({ ns.Diag.clearButton, ns.Diag.minimapButton, ns.Diag.testCheck }) do
            ok(K.rectOf(other).t < br.b, "above the bottom row")
        end
        ok(sr.b > br.t, "the text area ends above it")
        checks(K, w, "同步與診斷")
        -- The mouse tip says what it is for.
        b._scripts.OnEnter(b)
        ok((GameTooltip._lines[1] or {}).text == ns.Diag.REPORT_TIP, "the tip")
        -- A click opens the window.
        wow.click(b)
        ok(ns.Diag.reportWindow() and ns.Diag.reportWindow():IsShown(), "the window opens")
    end)

    test("gfuiaa GF-UI-AA 2 the window: how-to in three lines, the link whole and selected, the version, 關閉; layout checks", function()
        local ns = login()
        diag(ns)
        local f = ns.Diag.openReport()
        ok(f and f:IsShown(), "shown")
        f._gfTheme = ns.Theme.FONT.button
        eq(f.TitleText:GetText(), "綠皮冒險工具箱｜問題回報", "title")
        local lines = ns.Diag.reportLines()
        ok(#lines <= 3, "three lines at most")
        eq(f.how:GetText(), table.concat(lines, "\n"), "the how-to")
        ok(f.how:GetText():find("綠皮工具箱維修所", 1, true), "names the place (Config.report.place)")
        ok(f.how:GetText():find("Ctrl+C", 1, true), "says Ctrl+C")
        for _, word in ipairs({ "版本", "做了什麼", "預期", "實際", "截" }) do
            ok(f.how:GetText():find(word, 1, true), "the how-to has " .. word)
        end
        local e = f.link
        eq(e:GetText(), URL, "the link, exactly the setting")
        eq(e._focus, true, "the box has the keyboard")
        ok(e._highlight and e._highlight[1] == 0 and e._highlight[2] == -1, "all of it selected")
        eq(f.version:GetText(), "工具箱版本：" .. ns.VERSION, "the version")
        eq(f.close:GetText(), "關閉", "關閉")
        -- The whole link is in view: the box is wider than the link by the
        -- mock's width and by the toolkit's upper estimate (ns.labelWidth).
        local inner = e._w - 12 -- Theme.editBox text insets 6 + 6
        ok(wow.textWidth(URL, e._font) <= inner, "the link fits (mock " .. wow.textWidth(URL, e._font) .. " <= " .. inner .. ")")
        ok(ns.labelWidth(URL) <= inner, "the link fits (estimate " .. ns.labelWidth(URL) .. " <= " .. inner .. ")")
        local K = GFTESTL_KIT
        local n = checks(K, f, "問題回報")
        ok(n >= 1, "buttons pressed (" .. n .. ")")
        local r = K.rectOf(e)
        eq(K.hitAt((r.l + r.r) / 2, (r.t + r.b) / 2), e, "a click on the link reaches the box")
        -- Above 同步與診斷: a click on the window reaches it, not the one under it.
        r = K.rectOf(f.close)
        eq(K.hitAt((r.l + r.r) / 2, (r.t + r.b) / 2), f.close, "關閉 on top")
        wow.click(f.close)
        ok(not f:IsShown(), "關閉 closes")
        eq(e._focus, false, "and lets go of the keyboard")
        ok(ns.Diag.window():IsShown(), "同步與診斷 stays")
    end)

    test("gfuiaa GF-UI-AA 3 typed over, the link comes back selected; a click or Enter selects it; ESC closes", function()
        local ns = login()
        diag(ns)
        local f = ns.Diag.openReport()
        local e = f.link
        -- A key typed into the box (the client: the text changes, then OnTextChanged).
        e._text, e._highlight = URL .. "x", nil
        e._scripts.OnTextChanged(e, true)
        eq(e:GetText(), URL, "typed over: put back")
        ok(e._highlight, "selected again")
        e._text = ""
        e._scripts.OnTextChanged(e, true)
        eq(e:GetText(), URL, "deleted: put back")
        e._highlight = nil
        e._scripts.OnMouseUp(e)
        ok(e._highlight, "a click selects it all")
        e._highlight = nil
        e._scripts.OnEnterPressed(e)
        ok(e._highlight, "Enter selects it all")
        e._highlight = nil
        e._scripts.OnEditFocusGained(e)
        ok(e._highlight, "focus selects it all")
        -- The same text again (the client calls OnTextChanged for SetText too): nothing to do.
        e._highlight = nil
        e._scripts.OnTextChanged(e, false)
        eq(e._highlight, nil, "no loop on its own SetText")
        -- ESC in the box: the box's OnEscapePressed closes the window.
        e._scripts.OnEscapePressed(e)
        ok(not f:IsShown(), "ESC in the box closes it")
        ok(ns.Diag.window():IsShown(), "同步與診斷 stays")
        -- ESC with the box not focused: the toolkit's ESC order closes this one first.
        ns.Diag.openReport()
        ok(f:IsShown(), "open again")
        eq(e:GetText(), URL, "the link again")
        wow.pressEscape()
        ok(not f:IsShown(), "ESC closes the report window")
        ok(ns.Diag.window():IsShown(), "and only it (同步與診斷 still open)")
        wow.pressEscape()
        ok(not ns.Diag.window():IsShown(), "a second ESC closes 同步與診斷")
        -- Opened twice: one window, the link selected again.
        ns.Diag.openReport()
        e._highlight = nil
        eq(ns.Diag.openReport(), f, "the same window")
        ok(e._highlight and e._focus, "selected and focused again")
    end)

    test("gfuiaa GF-UI-AA 4 in combat it opens and closes as the other small windows (no lock); the how-to needs no network", function()
        local ns = login()
        diag(ns)
        wow.enterCombat()
        local f = ns.Diag.openReport()
        ok(f and f:IsShown(), "opens in combat (plain frames, nothing protected)")
        eq(f.link:GetText(), URL, "the link")
        wow.pressEscape()
        ok(not f:IsShown(), "ESC closes in combat")
        wow.leaveCombat()
    end)

    test("gfuiaa GF-UI-AA 5 no link set: no 問題回報 button, the window does not open, the page still passes its checks", function()
        for _, url in ipairs({ "", "   " }) do
            local ns = login(url)
            eq(ns.Diag.reportURL(), "", "empty")
            local w = diag(ns)
            eq(ns.Diag.reportButton, nil, "no button")
            for _, t in ipairs(wow.allTexts()) do ok(not t:find("問題回報", 1, true), "no 問題回報 anywhere") end
            eq(ns.Diag.openReport(), nil, "nothing opens")
            eq(ns.Diag.reportWindow(), nil, "no window made")
            -- GF-026-A A2: the 外觀 row is on that row, so the text area ends above it.
            local p = w.scroll._points[2]
            eq(p[5], ns.Diag.REPORT_ROW_Y + 38, "the scroll area ends above the 外觀 row")
            local K = GFTESTL_KIT
            checks(K, w, "同步與診斷 without the link")
            -- 說明: the entry has nothing to frame and is left out.
            local H = ns.Help
            local rectOf = H.rectOf
            H.rectOf = function(o) return GFTESTL_KIT.rectOf(o) end
            local framed = 0
            for _, en in ipairs(H.entriesFor(w)) do
                if en.key == "set_report" then eq(H.rectOfEntry(en), nil, "說明: nothing for set_report") end
                if H.rectOfEntry(en) then framed = framed + 1 end
            end
            ok(framed >= 6, "說明: the other parts still framed (" .. framed .. ")")
            H.rectOf = rectOf
        end
    end)

    test("gfuiaa GF-UI-AA 6 說明 mode frames 問題回報 with its words", function()
        local ns = login()
        local w = diag(ns)
        local H = ns.Help
        -- The mock has no GetLeft: Help reads the rectangles from the anchors
        -- (as gfuir_tests.lua does), here with GF-TEST-L's.
        local rectOf = H.rectOf
        H.rectOf = function(o) return GFTESTL_KIT.rectOf(o) end
        ok(H.TEXT.set_report and H.TEXT.set_report[1] == "問題回報", "the words' name")
        ok(H.TEXT.set_report[2]:find("Ctrl+C", 1, true), "the words say Ctrl+C")
        ok(H.start(w), "說明 on")
        local found = false
        for _, b in ipairs(H.active.overlay.boxes or {}) do
            if b:IsShown() and b.gfKey == "set_report" then found = true end
        end
        ok(found, "a box around 問題回報")
        H.stop()
        H.rectOf = rectOf
    end)
end
