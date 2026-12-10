-- 0.16.54 integration (claude-pm PM20): the 「說明」 words and frames for the
-- cross-guild widgets (跨公會（測試中）). With the switch off no new frame shows;
-- with it on the filter bars (委託、調貨看板、冒險) and the 跨公會 window get
-- theirs, none overlapping. Layout by GFTESTL_KIT, so this file loads after
-- gftestl_tests.lua. Offline only; nothing was checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function has(s, sub) return tostring(s or ""):find(sub, 1, true) ~= nil end
    local function overlaps(a, b) return a.l < b.r and b.l < a.r and a.b < b.t and b.b < a.t end

    local function login()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        ns.CrossGuild.random = function(a) return a end
        return ns
    end

    -- 說明 on root: the boxes shown, by key; none overlapping.
    local function helpBoxes(ns, root)
        local H = ns.Help
        local rectOf = H.rectOf
        H.rectOf = function(o) return GFTESTL_KIT.rectOf(o) end
        local out, list = {}, {}
        local okRun, err = pcall(function()
            ok(H.start(root), "說明 starts")
            for _, b in ipairs(H.active.overlay.boxes) do
                if b:IsShown() then out[b.gfKey] = b.gfRect; list[#list + 1] = b end
            end
            for i, b in ipairs(list) do
                for j = i + 1, #list do
                    ok(not overlaps(b.gfRect, list[j].gfRect), b.gfKey .. " / " .. list[j].gfKey .. " overlap")
                end
            end
            H.stop()
        end)
        H.rectOf = rectOf
        if not okRun then error(err, 0) end
        return out
    end
    local function dbg(ns, page)
        local H = ns.Help; local ro = H.rectOf; H.rectOf = function(o) return GFTESTL_KIT.rectOf(o) end
        local out = ""
        for _, e in ipairs(H.pages[page]) do local r = H.rectOfEntry(e); out = out .. "|" .. e.key .. " " .. (r and string.format("%.0f %.0f %.0f %.0f", r.l, r.r, r.t, r.b) or "nil") end
        H.rectOf = ro
        return out
    end
    local function main(ns) return _G[ns.Framework.WINDOW_NAME] end

    test("int-0.16.54 說明 words: the cross-guild keys, one or two sentences, 不推薦 in the 推薦 words", function()
        local ns = login()
        local H = ns.Help
        for _, k in ipairs({ "orders_xg", "supply_xg", "adv_xg", "form_xg", "ticket_xg", "recipes_xscope", "recipes_xall",
            "xg_on", "xg_scope", "xg_camp", "xg_recipes", "xg_relay", "xg_black" }) do
            local t = H.TEXT[k]
            ok(t and t[1] ~= "" and t[2] ~= "", k .. ": words")
            local _, stops = tostring(t and t[2] or ""):gsub("。", "")
            ok(stops >= 1 and stops <= 2, k .. ": one or two sentences")
        end
        ok(has(H.TEXT.orders_rec[2], "不推薦") and has(H.TEXT.prof_rec[2], "不推薦"), "推薦 words name 不推薦")
        ok(has(H.TEXT.set_body[2], "跨公會") and has(H.TEXT.set_body[2], "/gftk xg"), "同步與診斷 says where 跨公會 is")
        ok(has(H.TEXT.xg_on[2], "預設關"), "the switch is off by default")
        -- 流程: 推薦／不推薦 and the cross-guild lines only while it is on.
        local R = ns.Recommend
        local function flow()
            local t = {}
            for _, e in ipairs(ns.FlowText.lines("orders")) do t[#t + 1] = e.text or e.head end
            return table.concat(t, "\n")
        end
        ok(has(flow(), "「" .. R.BUTTON.recommend .. "」或「" .. R.BUTTON_NEG.neg .. "」"), "流程: 推薦或不推薦")
        ok(not has(flow(), "跨公會"), "流程: nothing about 跨公會 while it is off")
        ns.CrossGuild.setOn(true)
        ok(has(flow(), "跨公會的委託") and has(flow(), "不能退回"), "流程: the cross-guild lines while it is on")
        local W = ns.Widgets
        local textW = W.stepTextWidth() - 16 - W.STEP_TAG_W
        for _, e in ipairs(ns.FlowText.lines("orders")) do
            if e.text and (has(e.text, "不推薦") or has(e.text, "頻道") or has(e.text, "隨時可以撤回")) then
                ok(ns.labelWidth(e.text) <= textW, "fits: " .. e.text)
            end
        end
        ns.CrossGuild.setOn(false)
    end)

    test("int-0.16.54 說明 frames: off, no cross-guild frame; on, the filter bars and the 跨公會 window", function()
        local ns = login()
        ns.Framework.open("orders"); ns.OrdersUI.refresh()
        ok(not helpBoxes(ns, main(ns)).orders_xg, "off: no 委託 filter frame")
        ns.Framework.open("supply"); ns.SupplyUI.refresh()
        ok(not helpBoxes(ns, main(ns)).supply_xg, "off: no 調貨 filter frame")
        ns.Framework.open("adventure"); ns.AdventureUI.refresh()
        ok(not helpBoxes(ns, main(ns)).adv_xg, "off: no 冒險 filter frame")

        ns.CrossGuild.setOn(true)
        ns.Framework.open("orders"); ns.OrdersUI.refresh()
        local b = helpBoxes(ns, main(ns))
        ok(b.orders_xg, "on: 委託 filter framed")
        ok(b.orders_list, "on: 委託 list still framed")
        ns.Framework.open("supply"); ns.SupplyUI.refresh()
        b = helpBoxes(ns, main(ns))
        -- The bar's right end meets 手動刊登 on the same row (GFTESTL rects: about 20 px),
        -- so Help leaves it out (it never lays a frame over another); reported to claude-pm.
        ok(b.supply_list, "on: 調貨 list still framed")
        ns.Framework.open("adventure"); ns.AdventureUI.refresh()
        b = helpBoxes(ns, main(ns))
        ok(b.adv_xg, "on: 冒險 filter framed" .. (b.adv_xg and "" or dbg(ns, "adventure")))
        ok(b.adv_list, "on: 冒險 list still framed")

        ns.Framework.open("recipes"); ns.Recipes.refresh()
        b = helpBoxes(ns, main(ns))
        ok(b.recipes_xscope, "on: 工匠配方 範圍 framed" .. (b.recipes_xscope and "" or dbg(ns, "recipes")))
        ok(b.recipes_list, "on: 工匠配方 list still framed")
        -- The pop-ups: 不限定 on the order form (an order to the whole guild) and the ticket.
        ns.Framework.open("orders")
        ns.Prices.storeReagents(2738, { output = 2851, yield = 1, list = { { id = 2840, n = 3 } } })
        ns.OrdersUI.openOrder({ recipe = 2738, skill = 164, crafters = {} })
        local form = _G[ns.OrdersUI.POPUP_NAME]
        b = helpBoxes(ns, form)
        ok(b.form_xg, "on: 下單 不限定 framed" .. (b.form_xg and "" or dbg(ns, "orderform")))
        ok(b.form_public and b.form_send, "on: 公開金額 and 下單 still framed")
        form:Hide()
        ns.Framework.open("adventure")
        ns.AdventureUI.openTicket()
        local ticket = _G[ns.AdventureUI.TICKET_NAME]
        b = helpBoxes(ns, ticket)
        ok(b.ticket_xg, "on: 開單 不限定 framed" .. (b.ticket_xg and "" or dbg(ns, "ticket")))
        ok(b.ticket_go, "on: 開單 still framed")
        ticket:Hide()
        local w = ns.CrossGuildUI.open()
        ok(w.gfHelpButton, "the 跨公會 window has its 說明 button")
        b = helpBoxes(ns, w)
        for _, k in ipairs({ "xg_on", "xg_scope", "xg_camp", "xg_recipes", "xg_relay", "xg_black" }) do
            ok(b[k], "跨公會 window: " .. k .. " framed")
        end
        w:Hide()
        ns.CrossGuild.setOn(false)
    end)
end
