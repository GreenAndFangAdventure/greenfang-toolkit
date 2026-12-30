-- GF-066-A (owner, 0.16.72):
--   ①「下單的介面沒辦法拖動，可拖動可能比較好」: the small windows can be
--     dragged (ns.Widgets.draggable): on the screen, back in place when
--     opened again, nothing saved, no error in combat.
--   ②「個人頁面點配方後，篩選器把工匠設定成我自己…以為配方頁面出問題，沒有東西」:
--     a crafter a link brought is for that opening only; the 工匠 filter is
--     shown over the list with 清除; an empty list under a filter says so,
--     with 清除篩選. The same button on 冒險業務.
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow = T.test, T.eq, T.ok, T.wow
    local shareLogin, shareFrom, rMsg = T.shareLogin, T.shareFrom, T.rMsg
    local PEER, A_PEER, A_THIRD = T.PEER, T.A_PEER, T.A_THIRD
    local G_THIRD = "Player-0000-0000000C"

    -- The mock has no GetPoint: read back what SetPoint recorded, the way the
    -- client answers (SetPoint("CENTER", 0, 40) is CENTER, UIParent, CENTER, 0, 40).
    local function point(p)
        if type(p[2]) == "number" or p[2] == nil then return p[1], UIParent, p[1], p[2] or 0, p[3] or 0 end
        return p[1], p[2], p[3] or p[1], p[4] or 0, p[5] or 0
    end
    local function withPoints(f)
        f.GetNumPoints = function(self) return #(self._points or {}) end
        f.GetPoint = function(self, i) return point(self._points[i]) end
        return f
    end
    local function where(f)
        local a, _, _, x, y = point((f._points or {})[1] or {})
        return tostring(a) .. " " .. tostring(x) .. " " .. tostring(y)
    end
    -- What a drag does: OnDragStart, the client moves it (one new point), OnDragStop.
    local function drag(f, x, y)
        f._scripts.OnDragStart(f)
        f._points = { { "TOPLEFT", UIParent, "BOTTOMLEFT", x, y } }
        f._scripts.OnDragStop(f)
    end
    local function setup()
        local ns = shareLogin()
        local t = wow.state.now - 600
        shareFrom(ns, PEER, (rMsg(ns, A_PEER, 164, t, { 2660, 2661 })))
        shareFrom(ns, PEER, (rMsg(ns, A_THIRD, 164, t, { 2660, 3115 })))
        return ns
    end
    local function texts() return table.concat(wow.allTexts(), "\n") end
    local function has(s) return texts():find(s, 1, true) ~= nil end

    -- A ----------------------------------------------------------------------

    test("GF-066-A draggable: moves, stays on screen, back in place when opened again", function()
        local ns = shareLogin()
        local W = ns.Widgets
        eq(ns.makeDraggable, W.draggable, "one helper, two names")
        local f = withPoints(CreateFrame("Frame", "GF066A_Test", UIParent))
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        f:Show()
        eq(W.draggable(f), f, "returns the frame")
        ok(f._scripts.OnDragStart and f._scripts.OnDragStop, "drag scripts")
        drag(f, 300, 200)
        eq(where(f), "TOPLEFT 300 200", "moved")
        drag(f, 320, 220)
        eq(where(f), "TOPLEFT 320 220", "moved again")
        f:Hide()
        eq(where(f), "CENTER 0 40", "closed: back where it opened, not the first moved place")
        f:Show()
        eq(where(f), "CENTER 0 40", "opened again in place")
        f:Hide()
        eq(where(f), "CENTER 0 40", "closed without a drag: unchanged")
        eq(W.draggable(f), f, "a second call does nothing")
    end)

    test("GF-066-A draggable: no error in combat, nothing saved", function()
        local ns = shareLogin()
        local f = withPoints(CreateFrame("Frame", "GF066A_Combat", UIParent))
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        f:Show()
        ns.Widgets.draggable(f)
        local saved = {}
        f.SetUserPlaced = function(_, on) saved[#saved + 1] = on end
        wow.enterCombat()
        local okDrag = pcall(drag, f, 10, 10)
        local okHide = pcall(f.Hide, f)
        wow.leaveCombat()
        ok(okDrag and okHide, "drag and close in combat")
        eq(where(f), "CENTER 0 0", "back in place")
        eq(saved[1], false, "not kept in the game's layout file")
        eq(#wow.state.blocked, 0, "nothing blocked")
    end)

    test("GF-066-A 下單 and the other small windows are draggable", function()
        local ns = setup()
        local U = ns.OrdersUI
        U.openOrder({ recipe = 2660, skill = 164, crafters = {} })
        local pop = _G[U.POPUP_NAME]
        ok(pop and pop:IsShown(), "下單 open")
        ok(pop.gfDraggable, "下單 draggable")
        U.openServices()
        ok(_G[U.SERVICES_NAME].gfDraggable, "我的服務")
        U.editFee({ skill = 164 })
        ok(_G[U.FEE_NAME].gfDraggable, "工錢")
        U.openPaste()
        ok(_G[U.PASTE_NAME].gfDraggable, "匯入")
        ns.Widgets.confirm("測試", function() end)
        ok(_G[ns.Widgets.CONFIRM_NAME].gfDraggable, "the toolkit's own confirm box")
        ns.Widgets.confirm("測試", function() end) -- re-centred at every opening (as before)
        _G[ns.Widgets.CONFIRM_NAME]:Hide()
        if ns.CrossGuildUI and ns.CrossGuildUI.open then
            ok(ns.CrossGuildUI.open().gfDraggable, "跨公會（測試中）")
        end
    end)

    test("GF-066-A 下單: dragged, closed, opened again in its place", function()
        local ns = setup()
        local U = ns.OrdersUI
        U.openOrder({ recipe = 2660, skill = 164, crafters = {} })
        local pop = withPoints(_G[U.POPUP_NAME])
        local home = where(pop)
        drag(pop, 50, 700)
        eq(where(pop), "TOPLEFT 50 700", "moved")
        pop:Hide()
        U.openOrder({ recipe = 2660, skill = 164, crafters = {} })
        eq(where(pop), home, "opened again where it opens")
    end)

    -- B ----------------------------------------------------------------------

    test("GF-066-A 個人頁面「配方」: the crafter is for that opening only", function()
        local ns = setup()
        local R = ns.Recipes
        local me = ns.Data.player().guid
        ns.Framework.open("character")
        ok(ns.Character.recipesButton, "the profile page's 配方 button")
        wow.click(ns.Character.recipesButton)
        wow.advance(1.2)
        eq(ns.Framework.current(), "recipes", "on 配方")
        eq(R.state.guid, me, "only my recipes")
        eq(R.state.guidLink, true, "brought by the link")
        ok(R.crafterLine:IsShown() and R.crafterClear:IsShown(), "「只看工匠」 and 清除 shown")
        ok(has("只看工匠：" .. ns.shortName(ns.Data.player().name)), "the line names me")
        eq(#R.shownRows(), 0, "I share no recipes")
        ok(has(R.EMPTY_TEXT.noMatch), "the empty list says a filter is on")
        ok(R.emptyClear:IsShown(), "清除篩選 shown")
        -- Another page, then 配方 from the module list: the link's crafter is gone.
        ns.Framework.open("orders")
        ns.Framework.open("recipes")
        eq(R.state.guid, nil, "from the module list: every crafter")
        ok(not R.crafterLine:IsShown(), "no 「只看工匠」 line")
        ok(#R.shownRows() > 0, "the recipes are there")
        ok(not R.emptyClear:IsShown(), "no 清除篩選 with rows")
    end)

    test("GF-066-A a crafter picked on the page stays; 清除 clears it", function()
        local ns = setup()
        local R = ns.Recipes
        ns.Framework.open("recipes")
        wow.advance(1.2)
        R.crafterChoice.choose(G_THIRD)
        eq(R.state.guidLink, nil, "the player's own choice")
        ok(R.crafterLine:IsShown(), "shown over the list")
        ok(has("只看工匠：測試丙"), "named")
        ns.Framework.open("orders")
        ns.Framework.open("recipes")
        eq(R.state.guid, G_THIRD, "kept, as before")
        -- A link replaces it for its opening; the next plain opening has none.
        R.show(ns.Data.player().guid)
        eq(R.state.guidLink, true, "the link's")
        ns.Framework.open("orders")
        ns.Framework.open("recipes")
        eq(R.state.guid, nil, "the link took the place of the choice; gone after it")
        R.crafterChoice.choose(G_THIRD)
        wow.click(R.crafterClear)
        eq(R.state.guid, nil, "清除")
        ok(not R.crafterLine:IsShown(), "the line goes")
    end)

    test("GF-066-A 名冊「看配方」 and the window opened again", function()
        local ns = setup()
        local R = ns.Recipes
        R.show(G_THIRD) -- what the roster's 看配方 calls
        eq(R.state.guid, G_THIRD, "that member")
        ns.Framework.toggle() -- the window closed
        ok(not ns.Framework.isShown(), "closed")
        ns.Framework.toggle() -- and opened again (on 配方, the last page)
        eq(ns.Framework.current(), "recipes", "back on 配方")
        eq(R.state.guid, nil, "the link's crafter is gone")
    end)

    test("GF-066-A 清除篩選 turns every filter off", function()
        local ns = setup()
        local R = ns.Recipes
        ns.Framework.open("recipes")
        wow.advance(1.2)
        R.crafterChoice.choose(G_THIRD)
        local box = R.searchBox
        box:SetText("沒有這種東西"); box._scripts.OnTextChanged(box); R.refresh()
        wow.click(R.onlineCheck)
        eq(#R.shownRows(), 0, "nothing matches")
        ok(has(R.EMPTY_TEXT.noMatch), "目前的篩選沒有符合的配方")
        ok(R.emptyClear:IsShown(), "清除篩選")
        ok(R.anyFilter(), "a filter is on")
        wow.click(R.emptyClear)
        ok(not R.anyFilter(), "every filter off")
        eq(R.state.query, "", "搜尋 empty")
        eq(box:GetText(), "", "the box too")
        eq(R.onlineCheck.checked, false, "只看在線 off")
        eq(R.state.guid, nil, "工匠 全部")
        ok(#R.shownRows() > 0, "the recipes are back")
        ok(not R.emptyClear:IsShown(), "the button goes")
    end)

    test("GF-066-A 冒險業務: an empty filtered list has 清除篩選", function()
        local ns = shareLogin()
        local U = ns.AdventureUI
        ns.Framework.open("adventure")
        ok(U.emptyClear, "the button exists")
        U.filter.search = "沒有這種冒險單"
        U.refresh()
        ok(U.filtersOn(), "a filter is on")
        ok(U.emptyClear:IsShown(), "清除篩選 shown")
        wow.click(U.emptyClear)
        ok(not U.filtersOn(), "every filter off")
        ok(not U.emptyClear:IsShown(), "gone with no filter")
    end)
end
