-- GF-046-A (0.16.61 in game, owner 2026-12-19):
--   1. a trade with only money in it never marked the order 已付款 on the
--      crafter's side: the Forever names have two parts and UnitName gives
--      the first one only, so the partner was never found in the roster; and
--      the money is now read when it is put in (TRADE_MONEY_CHANGED) and kept
--      from the accept on (late events read 0);
--   2. 「有人會做／全部」 has its own name 「列出」, away from 「工錢」;
--   3. 對象 = 公會單／指定工匠／不限定; a 召喚 order without 要召到哪 asks once.
-- Offline only (made-up names); docs/research/GF-046-A_notes.md lists what is
-- left to check in the Forever client.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareLogin = T.shareLogin
    local A, B, C = "0000-0000000A", "0000-0000000B", "0000-0000000C"
    local RECIPE, ITEM, SKILL = 2660, 2862, 164

    -- A Forever roster: 「名字 姓氏」, no realm (GF-001-D16).
    local function roster(opts)
        local r = wow.defaultRoster()
        r[2].name = "娜瑪 碎骨"
        r[3].name = (opts and opts.twin) and "娜瑪 長風" or "塔塔 墓梅"
        return r
    end
    local function login(opts)
        wow.reset({ roster = roster(opts) })
        local ns = wow.login(ADDON_DIR)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        return ns
    end
    local function offer(ns, a, g, list)
        wow.state.now = wow.state.now + 1
        local v = ns.Orders.encodeList(list)
        return ns.Orders.ledger:offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    -- B ordered a 召喚儀式 from me, I handed it over, B pressed 成交: 待付款.
    local function owed(ns, id, price, from)
        local t, CS = ns.Orders.now(), ns.ClassServices
        from = from or B
        offer(ns, from, "W", { { id = id, src = "g", ver = 1, cr = t - 3600, rc = CS.ID_BASE + 698, sk = CS.WARLOCK, q = 1,
            cf = A, pr = price, fe = price, st = "d", sa = t - 60 } })
        ns.Orders.ledger:put("J", ns.Orders.encodeList({ { id = id, cu = from, st = "d", ac = t - 3000, dt = t - 100, sa = t - 100, ch = "manual" } }))
        local v = ns.Orders.get(id)
        ok(v and ns.Orders.awaitingPay(v), "待付款 before the trade")
        return v
    end

    -- The trade window. names: what the unit API says of "NPC".
    local GLOBALS = { "UnitName", "UnitGUID", "GetUnitName", "GetTradePlayerItemLink", "GetTradePlayerItemInfo", "GetTradeTargetItemLink",
        "GetTradeTargetItemInfo", "GetTargetTradeMoney", "ERR_TRADE_COMPLETE", "ERR_TRADE_CANCELLED", "C_Item" }
    local function client(fn)
        return function()
            local st = { name = nil, guid = nil, mine = {}, theirs = {}, money = 0, bags = {} }
            local saved = {}
            local function start()
                for _, k in ipairs(GLOBALS) do saved[k] = { rawget(_G, k) } end
                local oldName, oldGuid = UnitName, UnitGUID
                UnitName = function(u) if u == "NPC" then return st.name, nil end return oldName(u) end
                UnitGUID = function(u) if u == "NPC" then return st.guid end return oldGuid(u) end
                local function link(list) return function(i) local s = st[list][i]; return s and ("item:" .. s.id) or nil end end
                local function info(list) return function(i) local s = st[list][i]; if s then return "x", 1, s.n end end end
                GetTradePlayerItemLink, GetTradePlayerItemInfo = link("mine"), info("mine")
                GetTradeTargetItemLink, GetTradeTargetItemInfo = link("theirs"), info("theirs")
                GetTargetTradeMoney = function() return st.money end
                ERR_TRADE_COMPLETE, ERR_TRADE_CANCELLED = "交易完成。", "交易取消。"
                C_Item = { GetItemCount = function(id) return st.bags[id] or 0 end }
            end
            local okRun, err = pcall(fn, st, start)
            for k, v in pairs(saved) do rawset(_G, k, v[1]) end
            if not okRun then error(err, 0) end
        end
    end
    local function complete() wow.fire("UI_INFO_MESSAGE", 0, ERR_TRADE_COMPLETE) end
    local function closed() wow.fire("TRADE_CLOSED"); wow.advance(6) end

    ---------------------------------------------------------------------------
    -- 1. The money of a trade
    ---------------------------------------------------------------------------

    test("GF-046-A pay: the unit API gives only 「名字」 of 「名字 姓氏」: the partner is found by GUID, 2 silver = 已付款", client(function(st, start)
        local ns = login(); start()
        owed(ns, "gb.a", 200)
        st.name, st.guid = "娜瑪", "Player-" .. B
        wow.fire("TRADE_SHOW")
        eq(ns.Delivery.current() and ns.Delivery.current().other, B, "the partner")
        st.money = 200
        wow.fire("TRADE_MONEY_CHANGED")
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        complete(); closed()
        eq(ns.Orders.get("gb.a").paid, true, "已付款")
    end))

    test("GF-046-A pay: no GUID: 「名字」 alone counts when one member has it; two of them, or a GUID outside the guild: nobody", client(function(st, start)
        local ns = login(); start()
        owed(ns, "gb.b", 200)
        st.name = "娜瑪"
        wow.fire("TRADE_SHOW")
        eq(ns.Delivery.current() and ns.Delivery.current().other, B, "one member called 娜瑪")
        closed()
        st.guid = "Player-0000-00000099"
        wow.fire("TRADE_SHOW")
        eq(ns.Delivery.current(), nil, "a stranger called 娜瑪: not followed")
        st.guid, st.name = nil, "娜瑪 外人"
        wow.fire("TRADE_SHOW")
        eq(ns.Delivery.current(), nil, "another surname: not him")
    end))
    test("GF-046-A pay: two members with the same first name and no GUID: not guessed; the full name decides", client(function(st, start)
        local ns = login({ twin = true }); start()
        owed(ns, "gb.c", 200)
        st.name = "娜瑪"
        wow.fire("TRADE_SHOW")
        eq(ns.Delivery.current(), nil, "two 娜瑪: nobody")
        eq(ns.Orders.local_().trades[1].code, "no-partner", "said in 同步與診斷")
        GetUnitName = function(u) return u == "NPC" and "娜瑪 碎骨" or nil end
        wow.fire("TRADE_SHOW")
        eq(ns.Delivery.current() and ns.Delivery.current().other, B, "GetUnitName's full name")
    end))

    local function trackedPay(name, steps, want)
        test("GF-046-A pay: " .. name, client(function(st, start)
            local ns = login(); start()
            owed(ns, "gb.d", 200)
            st.name, st.guid = "娜瑪 碎骨", "Player-" .. B
            wow.fire("TRADE_SHOW")
            steps(st, ns)
            eq(ns.Orders.get("gb.d").paid, want, want and "已付款" or "still 未付款")
        end))
    end
    trackedPay("the money put in after TRADE_SHOW is read on TRADE_MONEY_CHANGED, also without any accept event", function(st)
        st.money = 200
        wow.fire("TRADE_MONEY_CHANGED")
        st.money = 0 -- the window is emptied
        complete(); closed()
    end, true)
    trackedPay("a client without TRADE_MONEY_CHANGED: the accept reads it", function(st)
        st.money = 200
        wow.fire("TRADE_ACCEPT_UPDATE", 0, 1)
        complete(); closed()
    end, true)
    trackedPay("accepts reset and the money read 0 before 「交易完成」: the accepted money counts", function(st)
        st.money = 200
        wow.fire("TRADE_MONEY_CHANGED")
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        st.money = 0
        wow.fire("TRADE_ACCEPT_UPDATE", 0, 0)
        wow.fire("TRADE_MONEY_CHANGED")
        wow.fire("TRADE_CLOSED")
        complete(); wow.advance(6)
    end, true)
    trackedPay("late events after 「交易完成」 read 0: still paid", function(st)
        st.money = 200
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        complete()
        st.money = 0
        wow.fire("TRADE_ACCEPT_UPDATE", 0, 0)
        wow.fire("TRADE_MONEY_CHANGED")
        closed()
    end, true)
    trackedPay("another trade opened at once does not lose the first", function(st)
        st.money = 200
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        complete()
        wow.fire("TRADE_CLOSED")
        st.money = 0
        wow.fire("TRADE_SHOW")
        wow.advance(6)
    end, true)
    trackedPay("the money taken out again before both accept: nothing", function(st)
        st.money = 200
        wow.fire("TRADE_MONEY_CHANGED")
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 0)
        st.money = 0
        wow.fire("TRADE_ACCEPT_UPDATE", 0, 0)
        wow.fire("TRADE_MONEY_CHANGED")
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        complete(); closed()
    end, false)
    trackedPay("cancelled: nothing", function(st)
        st.money = 200
        wow.fire("TRADE_MONEY_CHANGED")
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 0)
        wow.fire("UI_INFO_MESSAGE", 0, ERR_TRADE_CANCELLED); closed()
    end, false)
    trackedPay("1 copper short: nothing (at least the price)", function(st)
        st.money = 199
        wow.fire("TRADE_MONEY_CHANGED"); wow.fire("TRADE_ACCEPT_UPDATE", 1, 1); complete(); closed()
    end, false)
    trackedPay("more than the price: paid; the crafter can take it back (改回未付款)", function(st, ns)
        st.money = 500
        wow.fire("TRADE_MONEY_CHANGED"); wow.fire("TRADE_ACCEPT_UPDATE", 1, 1); complete(); closed()
        eq(ns.Orders.get("gb.d").paid, true, "paid by 5 silver")
        ok(ns.Orders.press(ns.Orders.get("gb.d"), "unpaid"), "改回未付款")
        eq(ns.Orders.get("gb.d").paid, false, "back to 未付款")
        ok(ns.Orders.press(ns.Orders.get("gb.d"), "paid"), "已收款 again")
    end, true)

    test("GF-046-A pay: the payer's side marks nothing itself; the crafter's record makes it 已付款", client(function(st, start)
        local ns = login(); start()
        local t = ns.Orders.now()
        ns.Orders.ledger:put("W", ns.Orders.encodeList({ { id = "ga.p", src = "g", ver = 1, cr = t - 3600, rc = RECIPE, it = ITEM, sk = SKILL,
            q = 1, cf = B, pr = 200, fe = 200, st = "d", sa = t - 60 } }))
        local j = { id = "ga.p", cu = A, st = "d", ac = t - 3000, dt = t - 100, sa = t - 100, ch = "manual" }
        offer(ns, B, "J", { j })
        ok(ns.Orders.awaitingPay(ns.Orders.get("ga.p")), "待付款")
        st.name, st.guid = "娜瑪", "Player-" .. B
        wow.fire("TRADE_SHOW"); wow.fire("TRADE_MONEY_CHANGED"); wow.fire("TRADE_ACCEPT_UPDATE", 1, 1); complete(); closed()
        eq(ns.Orders.get("ga.p").paid, false, "not by my own trade")
        j.pd = "1"
        offer(ns, B, "J", { j })
        eq(ns.Orders.get("ga.p").paid, true, "his record: 已付款")
    end))

    test("GF-046-A pay: goods and money in one trade, found by GUID: delivered and paid", client(function(st, start)
        local ns = login(); start()
        local t = ns.Orders.now()
        offer(ns, B, "W", { { id = "gb.i", src = "g", ver = 1, cr = t - 3600, rc = RECIPE, it = ITEM, sk = SKILL, q = 1, cf = A,
            pr = 200, fe = 200, st = "o", sa = t - 3600 } })
        ns.Orders.ledger:put("J", ns.Orders.encodeList({ { id = "gb.i", cu = B, st = "a", ac = t - 3000, sa = t - 3000 } }))
        st.name, st.guid, st.bags = "娜瑪", "Player-" .. B, { [ITEM] = 1 }
        wow.fire("TRADE_SHOW")
        st.mine = { { id = ITEM, n = 1 } }
        wow.fire("TRADE_PLAYER_ITEM_CHANGED", 1)
        st.money = 200
        wow.fire("TRADE_MONEY_CHANGED")
        wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        st.bags = {}
        complete()
        st.mine, st.money = {}, 0
        wow.fire("TRADE_ACCEPT_UPDATE", 0, 0)
        wow.fire("BAG_UPDATE_DELAYED")
        closed()
        local v = ns.Orders.get("gb.i")
        eq(v.state, "checking", "待交付 handed over")
        eq(v.paid, true, "and paid")
    end))

    test("GF-046-A events: TRADE_MONEY_CHANGED registered under pcall; a client without it is only listed", function()
        local ns = login()
        ok(ns.orderEventFrame.events == nil or ns.orderEventFrame.events.TRADE_MONEY_CHANGED, "registered")
        for _, e in ipairs(ns.missingEvents) do ok(e ~= "TRADE_MONEY_CHANGED", "known here") end
        local f = assert(io.open(ADDON_DIR .. "/Init.lua", "rb"))
        local src = f:read("*a"); f:close()
        ok(src:find('"TRADE_MONEY_CHANGED"', 1, true), "in the pcall list")
    end)

    ---------------------------------------------------------------------------
    -- 2. 列出
    ---------------------------------------------------------------------------

    test("GF-046-A 列出: 有人會做／全部 has its own name, in front of 配方, far from 工錢", function()
        local ns = shareLogin()
        ns.Framework.open("recipes")
        local R = ns.Recipes
        eq(R.allLabel and R.allLabel:GetText(), "列出", "its name")
        local function left(o) return o._points[1][4] end
        local choice, name = left(R.allChoice), left(R.allLabel)
        ok(name + ns.labelWidth("列出") <= choice, "the name in front of the button")
        ok(choice + R.ALL_W < left(R.heads["配方"]), "then 配方")
        ok(left(R.heads["配方"]) + ns.labelWidth("配方") < left(R.heads["會做的人"]), "before 會做的人")
        ok(left(R.heads["工錢"]) - (choice + R.ALL_W) > 100, "not beside 工錢")
        eq(left(R.heads["會做的人"]), 20 + R.COL_WHO, "the other names where they were")
        eq(left(R.heads["工錢"]), 20 + R.COL_FEE, "工錢 too")
        eq(R.allChoice:GetText(), "有人會做", "same default")
    end)

    ---------------------------------------------------------------------------
    -- 3. 對象, 要召到哪
    ---------------------------------------------------------------------------

    local function click(b) b:GetScript("OnClick")(b, "LeftButton") end
    local function switchOn(ns) ns.Orders.xgOn = function() return true end end
    local function chosen(f)
        local out = {}
        for _, k in ipairs({ "guild", "named", "anyone" }) do if f[k]:IsShown() and f[k].selected then out[#out + 1] = k end end
        return table.concat(out, ",")
    end

    test("GF-046-A 對象: 公會單／指定工匠／不限定, one at a time; no check box below", function()
        local ns = shareLogin()
        local UI = ns.OrdersUI
        ns.Orders.resetSession()
        local d = UI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = {} })
        local f = _G[UI.POPUP_NAME]
        eq(f.xgCheck, nil, "the check box is gone")
        ok(not f.anyone:IsShown(), "switch off: two choices as before")
        eq(chosen(f), "guild", "公會單"); eq(d.scope, nil, "no scope")
        switchOn(ns)
        d = UI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = {} })
        ok(f.anyone:IsShown() and f.anyone.label:IsShown(), "switch on: the third one")
        eq(f.anyone.label:GetText(), "不限定", "its name")
        eq(chosen(f), "guild", "default 公會單"); eq(d.scope, "g", "guild")
        click(f.anyone)
        eq(chosen(f), "anyone", "only 不限定"); eq(d.scope, "x", "x"); eq(d.crafter, "*", "nobody named")
        click(f.guild)
        eq(chosen(f), "guild", "only 公會單"); eq(d.scope, "g", "g again")
        d.crafter = B; UI.drawPopup()
        eq(chosen(f), "named", "only 指定工匠")
        ok(f.anyone:IsShown(), "不限定 stays in its place")
        click(f.anyone)
        eq(d.crafter, "*", "no longer named"); eq(chosen(f), "anyone", "不限定")
        -- They fit, also with a long name.
        ok(f.anyone.flowX > f.named.flowX and f.named.flowX > f.guild.flowX, "in this order")
        local _, stops = UI.HINT.anyone[2]:gsub("。", "")
        ok(stops >= 1, "explained")
        eq(_G[UI.POPUP_NAME].fieldStrings["對象"]:GetText(), "對象", "on the 對象 row")
    end)

    test("GF-046-A 對象: the longest name still leaves 不限定 inside the window", function()
        wow.reset({ roster = (function() local r = wow.defaultRoster(); r[#r + 1] = wow.longMember(); return r end)() })
        local ns = wow.login(ADDON_DIR)
        local UI = ns.OrdersUI
        ns.Orders.resetSession(); switchOn(ns)
        ns.Orders.isActive = function() return true end
        local d = UI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = {} })
        d.crafter = "0000-0000000E"; UI.drawPopup()
        local f = _G[UI.POPUP_NAME]
        ok(f.named.label:GetText():find("接單中", 1, true), "the long words: " .. f.named.label:GetText())
        ok(f.anyone.flowX >= f.named.flowX + UI.buttonSpan(f.named) + 8, "after the name")
        ok(f.anyone.flowX + UI.buttonSpan(f.anyone) <= UI.POPUP_W - 8, "inside: " .. (f.anyone.flowX + UI.buttonSpan(f.anyone)))
    end)

    test("GF-046-A 對象: no guild: only 不限定; a crafter outside: 指定工匠, and one click back to 不限定", function()
        local ns = shareLogin()
        local UI = ns.OrdersUI
        ns.Orders.resetSession(); switchOn(ns)
        local real = ns.guildState
        ns.guildState = function() return "none" end
        local d = UI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = {} })
        local f = _G[UI.POPUP_NAME]
        eq(chosen(f), "anyone", "不限定"); eq(d.scope, "x", "x")
        click(f.guild)
        eq(d.scope, "x", "公會單 cannot be chosen"); eq(chosen(f), "anyone", "still 不限定")
        ns.guildState = real
        local k = "外人-別的伺服器"
        d = UI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = {}, xgTo = k, fee = 100 })
        eq(d.crafter, k, "named outside"); eq(chosen(f), "named", "指定工匠")
        ok(f.named.label:GetText():find("公會外", 1, true), "（公會外）")
        click(f.anyone)
        eq(d.xgTo, nil, "not named any more"); eq(d.crafter, "*", "anyone"); eq(d.scope, "x", "不限定"); eq(chosen(f), "anyone", "shown")
    end)

    test("GF-046-A 召喚 without 要召到哪: 下單 asks once, the second press sends; written: at once; other orders never ask", function()
        local ns = shareLogin()
        local CS, UI, O = ns.ClassServices, ns.OrdersUI, ns.Orders
        O.resetSession(); ns.Prices.resetSession()
        local function open(skill, id)
            local d = UI.openOrder({ recipe = CS.ID_BASE + id, skill = skill, crafters = {} })
            d.price = 0
            return d, _G[UI.POPUP_NAME]
        end
        local function count() return #O.listOf(A, "W") end
        local d, f = open(CS.WARLOCK, 698)
        ok(not f.destNote:IsShown(), "nothing said yet")
        local n = count()
        click(f.send)
        eq(count(), n, "first press: not sent"); ok(f:IsShown(), "the form stays")
        ok(f.destNote:IsShown() and f.destNote:GetText():find("還沒寫要召到哪", 1, true), "says so")
        click(f.send)
        eq(count(), n + 1, "second press: sent"); ok(not f:IsShown(), "closed")
        -- Spaces are not a place; written after the reminder: gone, sent at once.
        d, f = open(CS.WARLOCK, 698)
        ok(not f.destNote:IsShown(), "a new order starts clean")
        d.dest = "  "
        click(f.send)
        ok(f.destNote:IsShown(), "spaces only: asked")
        f.destBox:SetText("黑石山門口"); f.destBox:GetScript("OnTextChanged")(f.destBox, true)
        ok(not f.destNote:IsShown(), "typing clears it")
        click(f.send)
        eq(count(), n + 2, "sent at once")
        -- Written from the start.
        d, f = open(CS.WARLOCK, 698)
        d.dest = "黑石山門口"
        click(f.send)
        eq(count(), n + 3, "no question")
        -- A portal has no place to write.
        d, f = open(CS.PORTAL, 11417)
        click(f.send)
        eq(count(), n + 4, "portal: no question")
        -- No price: that comes first.
        d, f = open(CS.WARLOCK, 698)
        d.price = nil
        local _, why = UI.submit(d)
        eq(why, "no-price", "the price first"); ok(not f.destNote:IsShown(), "not both at once")
    end)
end
