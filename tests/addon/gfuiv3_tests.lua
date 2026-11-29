-- GF-UI-V3 (owner, 0.16.27: 「子視窗的邊框不夠明顯，各界面的子視窗都是」):
-- every window that floats over the main window takes one look from one
-- function (ns.Theme.subWindow): a 2 px brass ring outside it, a 4 px dark
-- shadow outside the ring, a dark 1 px cut inside, a fill a little lighter
-- than the main window, a title band on windows with a title. The main window
-- keeps its own look. Only the game's white square, tinted; no new art.
-- Offline, made-up data.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        return ns
    end
    local function hex(c)
        return string.format("%02X%02X%02X", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
    end
    local function colorOf(t) return t._color or t._colorTexture end
    -- The ring: four edges, thickness px, just outside the frame (offset -px).
    local function checkEdges(edges, px, out, want, what)
        eq(#edges, 4, what .. ": four sides")
        eq(edges[1]._h, px, what .. ": top " .. px .. " px")
        eq(edges[3]._fixedWidth, px, what .. ": left " .. px .. " px")
        local p = edges[1]._points[1]
        eq(p[4], -out, what .. ": outside the frame by " .. out)
        eq(p[5], out, what .. ": above the frame by " .. out)
        eq(hex(colorOf(edges[1])), want, what .. ": colour")
    end
    local function checkSub(f, what)
        ok(f, what .. ": built")
        ok(f.gfSub, what .. ": through ns.Theme.subWindow")
        ok(f.gfRing and f.gfShadow, what .. ": ring and shadow")
    end
    -- Every texture of the look (ring, shadow, inner cut, fill, title band): a
    -- flat colour or the game's white square; nothing else, no path of our own.
    local function checkArt(ns, f, what)
        local allowed = { [ns.Theme.TEX.flat] = true, [ns.Theme.TEX.flatFallback] = true }
        local look = {}
        for _, set in ipairs({ f.gfRing or {}, f.gfShadow or {}, f.gfEdges or {} }) do
            for _, t in ipairs(set) do look[#look + 1] = t end
        end
        look[#look + 1] = f.gfOpaque; look[#look + 1] = f.gfTitleBand
        local n = 0
        for _, t in pairs(look) do
            n = n + 1
            ok(t._texture == nil or allowed[t._texture], what .. ": game texture only (" .. tostring(t._texture) .. ")")
            ok(colorOf(t) or t._vertex, what .. ": a flat colour")
        end
        ok(n >= 8, what .. ": ring, shadow and line textures")
    end

    test("GF-UI-V3 1 the look: 2 px brass ring, 4 px shadow, dark inner cut, its own fill (T.SUB)", function()
        local ns = login()
        local Th = ns.Theme
        local S = Th.SUB
        eq(S.ring, 2, "ring 2 px"); eq(S.shadow, 4, "shadow 4 px")
        eq(hex(S.ringColor), "B9925F", "the brass of the chosen row (selLine)")
        eq(hex(S.ringColor), hex(Th.C.selLine), "same colour family as the chosen row")
        eq(S.ringColor[4], 1, "ring opaque")
        eq(hex(S.shadowColor), "000000", "shadow black"); eq(S.shadowColor[4], 0.6, "shadow 60 %")
        eq(hex(S.inner), "141210", "inner cut near-black")
        eq(hex(S.fill), "2C2926", "sub-window fill")
        ok(hex(S.fill) ~= hex(Th.C.main), "the fill differs from the main window's")
        local f = ns.popupWindow("GreenFangToolkit_GFUIV3Test", 400, 300)
        checkSub(f, "a pop-up window")
        checkEdges(f.gfRing, 2, 2, "B9925F", "ring")
        checkEdges(f.gfShadow, 4, 6, "000000", "shadow")
        eq(f.gfShadow[1]._layer, "BACKGROUND", "shadow under everything")
        eq(hex(colorOf(f.gfEdges[1])), "141210", "the old 1 px line is the dark cut")
        eq(f.gfEdges[1]._h, 1, "still 1 px")
        eq(hex(colorOf(f.gfOpaque)), "2C2926", "its fill")
        ok(f.gfTitleBand, "a title band")
        eq(f.gfTitleBand._h, Th.TITLE_H - 1, "as tall as the title")
        eq(hex(colorOf(f.gfTitleBand)), "3A332A", "the chosen-row fill")
        eq(hex(colorOf(f.gfTitleLine)), "B9925F", "a brass line under the title")
        checkArt(ns, f, "pop-up")
        -- Once only: calling again adds nothing.
        local n = #f._textures
        Th.subWindow(f, true); Th.subWindow(f)
        eq(#f._textures, n, "no new textures on a second call")
    end)

    test("GF-UI-V3 2 the main window keeps its own look (no ring, its fill)", function()
        local ns = login()
        ns.Framework.open("supply")
        local win = _G[ns.Framework.WINDOW_NAME]
        ok(win.gfMain, "marked main")
        ok(not win.gfSub and not win.gfRing and not win.gfTitleBand, "no sub-window ring or band")
        eq(hex(colorOf(win.gfOpaque)), hex(ns.Theme.C.main), "the main fill")
        eq(hex(colorOf(win.gfEdges[1])), hex(ns.Theme.C.line), "its 1 px grey line")
    end)

    test("GF-UI-V3 3 every kind of sub-window goes through the one function", function()
        local ns = login()
        local F, W, UI = ns.Framework, ns.Widgets, ns.SupplyUI
        -- 調貨看板 細項 (GF-UI-V2's window).
        F.open("supply"); UI.showTab("guild")
        local items = {}
        for i = 1, 3 do
            items[i] = { itemID = 2589 + i, item = { itemID = 2589 + i, others = { { member = { name = "測試" .. i .. "-測試伺服器", online = true },
                direction = "need", qty = i, auto = true, fresh = "fresh" } }, needs = { 1 }, offers = {}, onlineCount = 1 },
                cells = { "1 位", "", "", "", "1 位", "近期", "", "" }, tip = { "提示" } }
        end
        UI.state.items, UI.state.base, UI.state.offset = items, items, 0
        UI.drawList()
        wow.click(UI.rows()[1])
        checkSub(UI.detailPop, "調貨 細項")
        ok(UI.detailPop.gfTitleBand, "調貨 細項: title band")
        checkArt(ns, UI.detailPop, "調貨 細項")
        -- The confirm box.
        W.confirm("測試？", function() end)
        checkSub(W.confirmFrame(), "confirm box"); checkArt(ns, W.confirmFrame(), "confirm box")
        W.confirmFrame():Hide()
        -- A right-click menu.
        ns.showMenu(UIParent, { { text = "甲", fn = function() end } })
        checkSub(_G[F.MENU_NAME], "right-click menu")
        _G[F.MENU_NAME]:Hide()
        -- A choice button's list and a drop-down list.
        local cb = ns.choiceButton(UIParent, 120, 0, 0, { { value = 1, text = "一" } }, function() end, "全部")
        checkSub(cb.menu, "choice list")
        local dd = W.dropdown(UIParent, 120, function() end)
        checkSub(dd.list, "drop-down list")
        -- A flow card, the 業務通知 list.
        checkSub(W.flowCard("GreenFangToolkit_GFUIV3Card", "卡"), "flow card")
        if ns.NotifyUI and ns.NotifyUI.open then
            ns.NotifyUI.open()
            local l = ns.NotifyUI.list and ns.NotifyUI.list() or _G[ns.NotifyUI.LIST_NAME]
            checkSub(l, "業務通知 list")
            l:Hide()
        end
        -- The 冒險單 / 職工單 forms and the export window.
        if ns.UI and ns.UI.openExport then pcall(ns.UI.openExport) end
        -- Sweep: every panel built so far is either the main window or a sub-window.
        local n = 0
        for _, o in ipairs(wow.allObjects()) do
            if o.gfOpaque then
                n = n + 1
                ok(o.gfMain or o.gfSub, "panel " .. tostring(o._name) .. ": main window or sub-window look")
                if o.gfSub then checkArt(ns, o, tostring(o._name)) end
            end
        end
        ok(n >= 8, "the sweep saw the panels (" .. n .. ")")
    end)

    test("GF-UI-V3 4 a recipe's window (the game's ItemRefTooltip) gets the ring of the toolkit's own, the tooltip untouched", function()
        local ns = login()
        local R = ns.Recipes
        local saved = ItemRefTooltip
        local tip = CreateFrame("Frame", nil, UIParent)
        function tip.SetOwner() end
        function tip.SetHyperlink(self, h) self._link = h end
        ItemRefTooltip = tip
        local okRun, err = pcall(function()
            local row = CreateFrame("Button", nil, UIParent)
            ok(R.showDetail(2149, row), "shown")
            local ring = R.ring
            checkSub(ring, "recipe ring")
            ok(ring:IsShown(), "ring shown")
            ok(not ring.gfOpaque, "no fill: the game's window shows through")
            eq(ring._points[1][2], tip, "around the tooltip")
            ok(not tip.gfSub and not tip.gfRing, "the game's tooltip itself is not restyled")
            checkEdges(ring.gfRing, 2, 2, "B9925F", "recipe ring")
            checkArt(ns, ring, "recipe ring")
            tip:Hide()
            ok(not ring:IsShown(), "goes with the tooltip")
            tip:Show(); R.showDetail(2149, row)
            ok(ring:IsShown(), "back with the recipe")
            R.showRing(tip, false)
            ok(not ring:IsShown(), "hidden when not ours")
        end)
        ItemRefTooltip = saved
        if not okRun then error(err, 0) end
    end)

    test("GF-UI-V3 6 on the screen edge the ring and shadow stay on the screen (clamp rect grows by 6 px); fit keeps room", function()
        local ns = login()
        local Th = ns.Theme
        local out = Th.SUB.ring + Th.SUB.shadow
        eq(out, 6, "6 px outside the frame")
        local f = CreateFrame("Frame", nil, UIParent)
        local got
        f.SetClampRectInsets = function(self, l, r, t, b) got = { l, r, t, b } end
        Th.panel(f)
        ok(got, "the clamp rect insets are set")
        eq(table.concat(got or {}, ","), "-6,6,6,-6", "grown 6 px on every side (left, right, top, bottom)")
        eq(table.concat(f.gfClampInsets, ","), "-6,6,6,-6", "kept on the frame")
        -- Every kind already built: the detail window, the confirm box, a drop-down list.
        ns.Framework.open("supply")
        ns.Widgets.confirm("測試？", function() end)
        eq(table.concat(ns.Widgets.confirmFrame().gfClampInsets, ","), "-6,6,6,-6", "confirm box")
        local dd = ns.Widgets.dropdown(UIParent, 120, function() end)
        eq(table.concat(dd.list.gfClampInsets, ","), "-6,6,6,-6", "drop-down list")
        eq(table.concat(ns.popupWindow("GreenFangToolkit_GFUIV3Edge", 300, 200).gfClampInsets, ","), "-6,6,6,-6", "pop-up window")
        -- The main window: no ring, its clamp rect is its own.
        ok(_G[ns.Framework.WINDOW_NAME].gfClampInsets == nil, "main window: untouched")
        -- Fitting a window to the screen leaves more room than the ring needs.
        ok(Th.FIT_MARGIN >= out, "T.fit's margin " .. Th.FIT_MARGIN .. " >= " .. out)
    end)

    test("GF-UI-V3 5 no art of the toolkit's own: no AddOns texture paths, the look's code names only the white square", function()
        for _, file in ipairs({ "Theme.lua", "Recipes.lua", "Core.lua", "Widgets.lua", "Framework.lua", "SupplyUI.lua" }) do
            local fh = assert(io.open(ADDON_DIR .. "/" .. file, "rb"))
            local src = fh:read("*a"); fh:close()
            ok(not src:lower():find("interface\\\\addons", 1, true), file .. ": no packaged art")
            ok(not src:find("%.tga\"") and not src:find("%.blp\""), file .. ": no image files")
        end
        local fh = assert(io.open(ADDON_DIR .. "/Theme.lua", "rb"))
        local src = fh:read("*a"); fh:close()
        local block = src:match("T%.SUB = {.-\nend\n")
        ok(block, "the T.SUB block is there")
        ok(not block:find("Interface\\", 1, true), "the sub-window look names no texture path (flat colours only)")
    end)
end
