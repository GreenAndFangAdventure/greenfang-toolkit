-- GF-006-F (owner 2026-11-29): the order form has one 下單價格 (the total the
-- customer pays) and a read-only 建議價格; 工錢 and 合計 are gone. A crafter's
-- reference fee says per recipe whether it includes the materials (含料 /
-- 自備料). Old orders (0.16.24 and older: fe + qt, no pr) still show and
-- settle as before; old clients read a new order's total as its fee.
-- Offline only; not checked in the Forever client. Made-up names and GUIDs.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C = "0000-0000000A", "0000-0000000B", "0000-0000000C"
    local RECIPE, ITEM, SKILL = 2660, 2862, 164
    local ORE, STONE = 2770, 2835
    local NAMES = { [ITEM] = "測試銅錘", [ORE] = "測試銅錠", [STONE] = "測試石頭" }

    local function login(opts)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        return ns
    end
    local function has(s, sub) return tostring(s):find(sub, 1, true) ~= nil end
    local function lines()
        local out = {}
        for _, l in ipairs(GameTooltip._lines or {}) do out[#out + 1] = tostring(l.text) end
        return table.concat(out, "\n")
    end
    local function peer(ns, a, g, v)
        return ns.Orders.ledger:offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    local function services(ns, a, sv) return peer(ns, a, "O", ns.Orders.encodeServices(sv)) end
    local function orders(ns, a, list) return peer(ns, a, "W", ns.Orders.encodeList(list)) end
    local function job(ns, a, list) return peer(ns, a, "J", ns.Orders.encodeList(list)) end
    -- Prices: ORE 25 copper, STONE 375 copper (one each per craft).
    local function form(ns, crafter, prices)
        C_Item = { GetItemCount = function() return 0 end, GetItemNameByID = function(id) return NAMES[id] end }
        ns.Prices.storeReagents(RECIPE, { output = ITEM, yield = 1, list = { { id = ORE, n = 1 }, { id = STONE, n = 2 } } })
        for id, c in pairs(prices or { [ORE] = 25, [STONE] = 375 }) do ns.Prices.db().vendor[id] = ns.Share.b36(c) .. ".1" end
        ns.Framework.open("orders")
        local crafters = { { name = "測試乙", guid = "Player-" .. B, online = true } }
        local d = ns.OrdersUI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = crafters, crafter = crafter })
        return d, _G[ns.OrdersUI.POPUP_NAME]
    end
    local function typePrice(f, gold, silver, copper)
        f.price[1]:SetText(gold or ""); f.price[2]:SetText(silver or ""); f.price[3]:SetText(copper or "")
        f.price[1]._scripts.OnTextChanged(f.price[1], true)
    end

    ---------------------------------------------------------------------------
    -- 1. 含料 flag: wire, save, old keys untouched
    ---------------------------------------------------------------------------

    test("GF-006-F services: 含料 is its own key (mr / mf); the fee keys are unchanged; default 自備料", function()
        local ns = login()
        local O = ns.Orders
        O.setRecipeFee(RECIPE, 3500, SKILL, true)
        O.setFee(SKILL, 1000)
        local v = O.ledger:get(A, "O").v
        ok(has(v, "r" .. RECIPE .. "s" .. SKILL .. "=" .. ns.Share.b36(3500)), "the recipe fee as before: " .. v)
        ok(has(v, "f" .. SKILL .. "=" .. ns.Share.b36(1000)), "the profession fee as before")
        ok(has(v, "mr" .. RECIPE .. "=1"), "含料 on its own key")
        ok(not has(v, "mf" .. SKILL), "profession fee: 不含材料 by default, no key")
        local fee, withMats = O.feeFor("Player-" .. A, SKILL, RECIPE)
        eq(fee, 3500, "fee"); eq(withMats, true, "含料")
        fee, withMats = O.feeFor("Player-" .. A, SKILL, 9999)
        eq(fee, 1000, "profession fee"); eq(withMats, false, "自備料")
        -- Clearing the fee clears the flag.
        O.setRecipeFee(RECIPE, nil, SKILL, true)
        ok(not has(O.ledger:get(A, "O").v, "mr" .. RECIPE), "no flag without a fee")
        -- A 0.16.24 record (no m keys) reads 自備料; a stray flag without its fee is dropped.
        local sv = O.decodeServices("a=164,f164=" .. ns.Share.b36(500) .. ",mr9999=1")
        eq(sv.fees[SKILL], 500, "old fee"); eq(sv.feeMats[SKILL], nil, "no flag")
        eq(sv.recipeMats[9999], nil, "flag without a fee dropped")
        -- What a 0.16.24 decoder does with the new keys: they match none of its
        -- patterns (^a$, ^f%d+$, ^r%d+$, ^r%d+s%d+$), so it skips them.
        for _, k in ipairs({ "mr2660", "mf164" }) do
            ok(not (k:match("^f%d+$") or k:match("^r%d+$") or k:match("^r%d+s%d+$")), k .. " skipped by old clients")
        end
    end)

    test("GF-006-F fee window: 不含材料 / 含材料 (one on, 不含材料 first); saved and shown again", function()
        local ns = login()
        local U, O = ns.OrdersUI, ns.Orders
        local f = U.editFee({ recipe = RECIPE, skill = SKILL })
        ok(f.noMats.checked and not f.withMats.checked, "不含材料 by default")
        eq(f.noMats.label._text, "不含材料（客人自備）", "plain words"); eq(f.withMats.label._text, "含材料", "plain words")
        f.withMats._scripts.OnClick(f.withMats)
        ok(f.withMats.checked and not f.noMats.checked, "one of the two")
        f.withMats._scripts.OnEnter(f.withMats)
        ok(has(lines(), "含料") and has(lines(), "自備料"), "the hint says what the page shows")
        f.boxes.set(3500)
        f.save._scripts.OnClick(f.save)
        local fee, withMats = O.feeFor("Player-" .. A, SKILL, RECIPE)
        eq(fee, 3500, "saved"); eq(withMats, true, "含料 saved")
        f = U.editFee({ recipe = RECIPE, skill = SKILL })
        ok(f.withMats.checked, "shown again")
        f.noMats._scripts.OnClick(f.noMats)
        U.saveFee(0)
        fee, withMats = O.feeFor("Player-" .. A, SKILL, RECIPE)
        eq(fee, 0, "free"); eq(withMats, false, "自備料")
        -- The profession fee (我的服務 / the orders page bar) has the same choice.
        f = U.editFee({ skill = SKILL })
        f.withMats._scripts.OnClick(f.withMats)
        U.saveFee(1000)
        eq(select(2, O.feeFor("Player-" .. A, SKILL)), true, "profession fee 含料")
    end)

    test("GF-006-F 工匠配方 工錢 column: 「35 銀（含料）」「35 銀（自備料）」「沒填」; the fee filter still works", function()
        local ns = login()
        local U = ns.OrdersUI
        eq(U.feeText(3500, true), U.money(3500) .. "（含料）", "含料")
        eq(U.feeText(3500, false), U.money(3500) .. "（自備料）", "自備料")
        eq(U.feeText(nil, false), "沒填", "沒填")
        eq(U.feeText(0, false), "免費（自備料）", "free")
        eq(U.feeText(3500), U.money(3500), "no flag given: the amount only")
        services(ns, B, { active = { [SKILL] = true }, fees = {}, recipeFees = { [RECIPE] = 3500 },
            recipeSkill = { [RECIPE] = SKILL }, recipeMats = { [RECIPE] = true } })
        services(ns, C, { active = { [SKILL] = true }, fees = {}, recipeFees = { [RECIPE] = 5000 }, recipeSkill = { [RECIPE] = SKILL } })
        local row = { id = RECIPE, skill = SKILL, crafters = { { name = "測試乙", guid = "Player-" .. B }, { name = "測試丙", guid = "Player-" .. C } } }
        local fee, withMats = ns.Recipes.rowFee(row)
        eq(fee, 3500, "the lowest"); eq(withMats, true, "and its flag")
        ok(ns.Recipes.feeMatches(ns.Recipes.rowFee(row), "set"), "filter: 有填工錢")
        ok(ns.Recipes.feeMatches(ns.Recipes.rowFee(row), "max:4000"), "filter: up to an amount")
        ok(not ns.Recipes.feeMatches(ns.Recipes.rowFee(row), "free"), "filter: free")
        local tip = ns.Recipes.orderTipLines({ id = RECIPE, skill = SKILL, crafters = row.crafters })
        local text = {}
        for _, l in ipairs(tip) do text[#text + 1] = l[1] end
        ok(has(table.concat(text, "\n"), "（含料）"), "the row hint says 含料 too")
    end)

    ---------------------------------------------------------------------------
    -- 2. 建議價格 (pure)
    ---------------------------------------------------------------------------

    test("GF-006-F 建議價格: materials + fee (不含料); the quote alone (含料); 工錢未定; 無法估價", function()
        local ns = login()
        local U, T = ns.OrdersUI, ns.OrdersUI.TEXT
        local est = { total = 775, mats = {} }
        local sg = U.suggestOf({ crafter = B, feeQuoted = 3500, feeMats = false }, est)
        eq(sg.amount, 4275, "7 silver 75 + 35 silver"); ok(sg.complete, "complete")
        eq(sg.text, T.sugMats .. U.money(775) .. "＋" .. T.sugFee .. U.money(3500) .. T.sugNoMats, "how: " .. sg.text)
        ok(has(U.suggestText(sg), U.money(4275)), "the line starts with the amount")
        sg = U.suggestOf({ crafter = B, feeQuoted = 3500, feeMats = true }, est)
        eq(sg.amount, 3500, "含料: no material cost added again")
        eq(sg.text, T.sugQuote .. U.money(3500) .. T.sugWithMats, "工匠報價（含料）")
        sg = U.suggestOf({ crafter = "*", feeQuoted = 500, feeMats = false }, est)
        eq(sg.amount, 775, "guild order: the materials"); ok(not sg.complete, "not complete")
        ok(has(sg.text, T.sugFeeUnset) and has(sg.text, T.sugGuild), "公會單: 工錢未定")
        eq(U.suggestText(sg), sg.text, "no amount in front of 工錢未定")
        sg = U.suggestOf({ crafter = B }, est)
        ok(has(sg.text, T.sugFeeUnset) and not has(sg.text, T.sugGuild), "no fee: 工錢未定")
        sg = U.suggestOf({ crafter = B, feeQuoted = 3500, feeMats = false }, { unknown = true, total = 0, mats = {}, missing = { ORE } })
        eq(sg.amount, nil, "no price at all"); ok(has(sg.text, T.noEstimate), "無法估價 kept")
        sg = U.suggestOf({ crafter = B, feeQuoted = 3500, feeMats = false }, { unknown = true, total = 300, mats = { { total = 300 } } })
        ok(sg.lower and not sg.complete, "a price missing: at least, not complete")
        ok(has(U.suggestText(sg), "＞"), "「＞」")
        sg = U.suggestOf({ crafter = B, feeQuoted = 0, feeMats = false }, { total = 0, mats = {} })
        eq(sg.amount, 0, "all brought, free"); ok(has(sg.text, T.sugAllBrought) and has(sg.text, T.free), sg.text)
        sg = U.suggestOf({ crafter = B, feeQuoted = 3500, feeMats = false }, { noList = true, total = 0 })
        ok(not sg.complete and has(sg.text, T.sugNoList), "no list yet")
    end)

    ---------------------------------------------------------------------------
    -- 3. The order form
    ---------------------------------------------------------------------------

    test("GF-006-F form: 建議價格 and 下單價格 replace 工錢 and 合計; 行情 stays last", function()
        local ns = login()
        local U = ns.OrdersUI
        services(ns, B, { active = { [SKILL] = true }, fees = {}, recipeFees = { [RECIPE] = 3500 }, recipeSkill = { [RECIPE] = SKILL } })
        local d, f = form(ns, B)
        eq(table.concat(U.ORDER_FIELDS, ","), "成品,數量,對象,材料,材料費,建議價格,下單價格,行情", "the rows")
        eq(f.fieldStrings["工錢"], nil, "no 工錢"); eq(f.fieldStrings["合計"], nil, "no 合計")
        eq(f.fee, nil, "no fee boxes"); eq(f.total, nil, "no total")
        eq(d.crafter, B, "named crafter")
        ok(has(f.suggest._text, U.money(775 + 3500)), "建議價格: " .. f.suggest._text)
        ok(has(f.suggest._text, U.TEXT.sugNoMats), "says 不含料")
        -- Complete suggestion: 下單價格 filled in with it.
        eq(d.price, 4275, "下單價格 = 建議價格"); eq(f.price.get(), 4275, "in the boxes")
        -- Bring one stone: both follow while I have not typed.
        U.setBring(d, STONE, 1, 2); U.drawPopup()
        eq(d.price, 4275 - 375, "follows the suggestion")
        -- I type: it stays mine.
        typePrice(f, "", "50", "")
        eq(d.price, 5000, "my price"); ok(d.priceEdited, "edited")
        U.setBring(d, STONE, 0, 2); U.drawPopup()
        eq(d.price, 5000, "not overwritten by a redraw")
        -- Guild order: 工錢未定, the price starts empty.
        f.guild._scripts.OnClick(f.guild)
        eq(d.crafter, "*", "guild"); eq(d.price, nil, "empty again")
        ok(has(f.suggest._text, U.TEXT.sugFeeUnset), "工錢未定")
        eq(f.price.get(), nil, "boxes empty")
        C_Item = nil
    end)

    test("GF-006-F form: no 下單價格 = no order, the field says so; filled in = one total sent", function()
        local ns = login()
        local U, O = ns.OrdersUI, ns.Orders
        services(ns, B, { active = { [SKILL] = true }, fees = {}, recipeFees = {}, recipeSkill = {} })
        local d, f = form(ns, B)
        eq(d.feeQuoted, nil, "B filled in no fee"); eq(d.price, nil, "so 下單價格 is empty")
        local id, why = U.submit()
        eq(id, nil, "not placed"); eq(why, "no-price", "why")
        ok(f:IsShown(), "the form stays open")
        eq(f.priceNote._text, U.TEXT.priceMissing, "the words next to the field")
        eq(f.fieldStrings["下單價格"]._color[1], ns.COLOR.bad[1], "the field name turns red")
        eq(O.ledger:get(A, "W"), nil, "nothing written")
        typePrice(f, "1", "20", "")
        eq(f.priceNote._text, "", "the words go once it is filled in")
        id = U.submit()
        ok(id, "placed")
        local e = O.listOf(A, "W")[1]
        eq(e.pr, 12000, "pr = 下單價格"); eq(e.fe, 12000, "fe = the same (0.16.24 reads it as the fee)")
        eq(e.fq, nil, "no reference fee"); eq(e.qt, 775, "materials estimate kept")
        local v = O.get(id)
        eq(O.priceOf(v), 12000, "the price"); eq(v.price, 12000, "view")
        C_Item = nil
    end)

    test("GF-006-F form: 含料 quote fills the price with the quote; fq and fm recorded", function()
        local ns = login()
        local U, O = ns.OrdersUI, ns.Orders
        services(ns, B, { active = { [SKILL] = true }, fees = {}, recipeFees = { [RECIPE] = 3500 },
            recipeSkill = { [RECIPE] = SKILL }, recipeMats = { [RECIPE] = true } })
        local d, f = form(ns, B)
        eq(d.price, 3500, "the quote")
        ok(has(f.suggest._text, U.TEXT.sugQuote) and has(f.suggest._text, U.TEXT.sugWithMats), f.suggest._text)
        ok(not has(f.suggest._text, U.TEXT.sugMats), "no material cost repeated")
        local id = U.submit()
        local e = O.listOf(A, "W")[1]
        eq(e.pr, 3500, "pr"); eq(e.fq, 3500, "fq"); eq(e.fm, 1, "fm = the quote included the materials")
        local up = O.craftingFor(A).orders[id].w
        eq(up.price, 3500, "upload: price"); eq(up.fee, 3500, "upload: fee (same number)")
        eq(up.feeQuoted, 3500, "upload: feeQuoted"); eq(up.feeWithMats, true, "upload: feeWithMats")
        C_Item = nil
    end)

    test("GF-006-F hints: 建議價格 is only a reference, 下單價格 is what you pay; 說明模式 keys", function()
        local ns = login()
        local U = ns.OrdersUI
        local _, f = form(ns, B)
        f.priceIcon._scripts.OnEnter(f.priceIcon)
        ok(has(lines(), "只是參考") and has(lines(), "你出的價"), "下單價格 hint")
        f.price[2]._scripts.OnEnter(f.price[2])
        ok(has(lines(), "下單價格"), "the boxes explain too")
        f.suggestIcon._scripts.OnEnter(f.suggestIcon)
        ok(has(lines(), "只是參考") and has(lines(), "含料"), "建議價格 hint")
        local src = io.open(ADDON_DIR .. "/HelpText.lua", "rb"):read("*a")
        ok(has(src, "form_suggest") and has(src, "form_price"), "說明模式 has both")
        ok(not has(src, "form_fee") and not has(src, "form_total"), "the old two are gone")
        C_Item = nil
    end)

    ---------------------------------------------------------------------------
    -- 4. Old and new orders together
    ---------------------------------------------------------------------------

    test("GF-006-F compatibility: a 0.16.24 order (fe + qt, no pr) shows and uploads as before", function()
        local ns = login()
        local O = ns.Orders
        orders(ns, B, { { id = "gold.1", src = "g", ver = 1, cr = 1763000000, rc = RECIPE, it = ITEM, sk = SKILL, q = 1,
            cf = A, fe = 500, fq = 500, qt = 120, st = "o", sa = 1763000000 } })
        local v = O.get("gold.1")
        eq(v.price, nil, "no price"); eq(v.fee, 500, "fee"); eq(O.priceOf(v), 500, "pays the fee, as before")
        local up = O.craftingFor(B)
        ok(up == nil or up.orders == nil or up.orders["gold.1"] == nil or up.orders["gold.1"].w.price == nil, "no price uploaded")
        local h = O.wHalf({ id = "gold.1", fe = 500, fq = 500, qt = 120 }, B, 1)
        eq(h.price, nil, "wHalf: no price"); eq(h.fee, 500, "fee"); eq(h.quote, 120, "quote"); eq(h.feeWithMats, nil, "no flag")
        -- A new order from another member: the total in pr and fe.
        orders(ns, C, { { id = "gnew.1", src = "g", ver = 1, cr = 1763000000, rc = RECIPE, it = ITEM, sk = SKILL, q = 1,
            cf = A, fe = 4275, pr = 4275, fq = 3500, qt = 775, st = "o", sa = 1763000000 } })
        v = O.get("gnew.1")
        eq(v.price, 4275, "price"); eq(O.priceOf(v), 4275, "pays the price")
        -- On the wire pr is one more k=v field; fe still holds a number an old client reads.
        local wire = O.ledger:get(C, "W").v
        ok(has(wire, "pr=" .. ns.Share.b36(4275)) and has(wire, "fe=" .. ns.Share.b36(4275)), wire)
        -- An old client keeps unknown keys as strings and writes them back unchanged.
        local e = O.decodeEntry("id=g1,fe=" .. ns.Share.b36(100) .. ",pr=" .. ns.Share.b36(100))
        eq(e.pr, 100, "decoded as a number here")
        -- Old callers (web orders, tests) without a price keep fe and write no pr.
        local x = O.priceFields({}, { fee = 300, feeQuoted = 300 })
        eq(x.fe, 300, "fe"); eq(x.pr, nil, "no pr"); eq(x.fm, nil, "no fm")
    end)

    test("GF-006-F trade: the crafter is paid when the money covers the 下單價格", function()
        local ns = login()
        local O = ns.Orders
        -- A money-only trade is never judged (as before), so I hand over one of the two each time.
        local st = { money = 0, bag = 2 }
        local oldName = UnitName
        UnitName = function(u) if u == "NPC" then return "測試乙" end return oldName(u) end
        GetTradePlayerItemLink = function(i) return i == 1 and ("|Hitem:" .. ITEM .. ":0|h[x]|h") or nil end
        GetTradePlayerItemInfo = function(i) if i == 1 then return "x", 1, 1 end end
        GetTradeTargetItemLink, GetTradeTargetItemInfo = function() return nil end, function() return nil end
        GetTargetTradeMoney = function() return st.money end
        ERR_TRADE_COMPLETE = "交易完成。"
        C_Item = { GetItemCount = function(id) return id == ITEM and st.bag or 0 end }
        local now = ns.Share.serverNow()
        orders(ns, B, { { id = "gnew.2", src = "g", ver = 1, cr = now, rc = RECIPE, it = ITEM, sk = SKILL,
            cf = A, fe = 4275, pr = 4275, st = "o", sa = now, q = 2 } })
        O.crafter(O.get("gnew.2"), "accept")
        local function payWith(money)
            st.money = money
            wow.fire("TRADE_SHOW")
            wow.fire("TRADE_MONEY_CHANGED")
            wow.fire("TRADE_PLAYER_ITEM_CHANGED", 1)
            wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
            st.bag = st.bag - 1
            wow.fire("UI_INFO_MESSAGE", 0, ERR_TRADE_COMPLETE)
            wow.fire("TRADE_CLOSED")
            wow.advance(4)
        end
        payWith(4000)
        ok(not O.get("gnew.2").paid, "less than the price: not paid")
        payWith(4275)
        ok(O.get("gnew.2").paid, "the price: paid")
        UnitName = oldName
        GetTradePlayerItemLink, GetTradePlayerItemInfo, GetTradeTargetItemLink, GetTradeTargetItemInfo = nil, nil, nil, nil
        GetTargetTradeMoney, ERR_TRADE_COMPLETE, C_Item = nil, nil, nil
    end)

    test("GF-006-F upload: services carry feeWithMats / recipesWithMats next to the amounts", function()
        local ns = login()
        local O = ns.Orders
        O.setFee(SKILL, 1000, true)
        O.setRecipeFee(RECIPE, 3500, SKILL, true)
        O.setRecipeFee(2661, 200, SKILL, false)
        local v = O.craftingFor(A).services.value[tostring(SKILL)]
        eq(v.fee, 1000, "fee as before"); eq(v.feeWithMats, true, "feeWithMats")
        eq(v.recipes[tostring(RECIPE)], 3500, "recipe fee as before (still a number)")
        eq(v.recipesWithMats[tostring(RECIPE)], true, "recipesWithMats")
        eq(v.recipesWithMats["2661"], nil, "自備料: no key")
    end)

    ---------------------------------------------------------------------------
    -- 5. 提出修改 between two players (each its own login and save; the
    --    records travel as the ledger relays them)
    ---------------------------------------------------------------------------

    local function playerB()
        local p = wow.defaultPlayer()
        p.guid, p.name = "Player-" .. B, "測試乙"
        p.professions = { [1] = { "鍛造", 136241, 200, 300, 0, 0, SKILL } }
        p.professionIndexes = { 1 }
        return p
    end
    -- world: the halves each player wrote, as the ledger would relay them.
    local function duo()
        local d = { saved = {}, world = {}, clock = 1763370000 }
        function d.as(who)
            d.clock = d.clock + 600
            wow.reset({ now = d.clock, player = who == B and playerB() or nil })
            local ns = wow.login(ADDON_DIR, d.saved[who])
            ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
            ns.Prices.storeReagents(RECIPE, { output = ITEM, yield = 1, list = { { id = ORE, n = 1 }, { id = STONE, n = 2 } } })
            for key, r in pairs(d.world) do
                local a, g = key:match("^(.-)|(.)$")
                if a ~= who then ns.Orders.ledger:offer(a, g, r.t, ns.Share.hash(r.v), r.v) end
            end
            d.ns, d.who = ns, who
            return ns
        end
        function d.done()
            for _, g in ipairs({ "W", "J", "O" }) do
                local r = d.ns.Orders.ledger:get(d.who, g)
                if r then d.world[d.who .. "|" .. g] = { t = r.t, v = r.v } end
            end
            d.saved[d.who] = wow.logout()
        end
        return d
    end
    -- A orders from B (named, 1 copper ore brought), B takes it.
    local function placed(d)
        local ns = d.as(A)
        C_Item = { GetItemCount = function() return 0 end, GetItemNameByID = function(id) return NAMES[id] end }
        local id = ns.Orders.place({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1, crafter = B,
            mats = { [ORE] = 1 }, price = 5000 })
        d.done()
        ns = d.as(B)
        ns.Orders.crafter(ns.Orders.get(id), "accept")
        return id
    end
    local function rowButtons(ns, id)
        ns.Framework.open("orders")
        for _, r in ipairs(ns.OrdersUI.rowFrames()) do
            if r:IsShown() and r.view and r.view.id == id then
                local out = {}
                for _, b in ipairs(r.buttons) do if b:IsShown() and b.action then out[b.action] = b end end
                return out, r
            end
        end
        return {}
    end

    test("GF-006-F 提出修改: the crafter proposes price + materials + reason; the customer agrees", function()
        local d = duo()
        local id = placed(d)
        local ns = d.ns
        local U, O = ns.OrdersUI, ns.Orders
        local buttons = rowButtons(ns, id)
        ok(buttons.propose, "the crafter's row has 修改")
        eq(buttons.propose.label._text, "修改", "named 修改")
        buttons.propose._scripts.OnEnter(buttons.propose)
        ok(has(lines(), "下單價格") and has(lines(), "同意"), "the button explains itself")
        buttons.propose._scripts.OnClick(buttons.propose)
        local f = U.proposalWindow()
        ok(f and f:IsShown(), "the 修改 window"); eq(f.TitleText._text, "提出修改", "title")
        ok(has(f.oldPrice._text, U.money(5000)), "the old price")
        eq(f.price.get(), 5000, "the boxes start at the old price")
        -- Nothing changed: not sent.
        eq(select(2, U.sendProposal()), "no-change", "nothing to send")
        ok(has(f.status._text, U.PROP.noChange), "says so")
        f.price.set(8000)
        eq(f.rows[1].old._text, "1", "ore: 1 brought before"); eq(f.rows[2].old._text, "0", "stone: none")
        f.rows[1].box:SetText("0"); f.rows[2].box:SetText("2")
        f.reason:SetText("石頭漲價，請自備")
        ok(U.sendProposal(), "sent")
        ok(not f:IsShown(), "closed")
        local v = O.get(id)
        eq(v.proposal.status, "pending", "waiting for the customer"); eq(v.proposal.price, 8000, "price")
        eq(v.proposal.mats[STONE], 2, "stone"); eq(v.proposal.mats[ORE], nil, "no ore")
        eq(O.priceOf(v), 5000, "the order itself unchanged until the customer agrees")
        -- One open proposal: 修改 now shows it with 撤回.
        U.openProposal(v)
        ok(f.withdraw:IsShown() and not f.send:IsShown(), "撤回提議, no second proposal")
        ok(has(f.status._text, U.PROP.pending), "等下單人回覆")
        f:Hide()
        d.done()
        -- The customer logs in later (offline when it was sent): it arrives.
        ns = d.as(A)
        U, O = ns.OrdersUI, ns.Orders
        v = O.get(id)
        eq(v.proposal and v.proposal.status, "pending", "received after login")
        local att = O.attention(v, A, "Player-" .. A, O.now())
        eq(att and att.code, "proposal", "the row asks for an answer")
        local evs = O.notifyEvents(v, A, "Player-" .. A, O.now())
        local found
        for _, ev in ipairs(evs) do if ev.code == "proposal" then found = ev end end
        ok(found, "a notice"); ok(has(O.notifyText(v, found), "想修改"), O.notifyText(v, found))
        buttons = rowButtons(ns, id)
        ok(buttons.answer, "看修改 on the customer's row")
        buttons.answer._scripts.OnClick(buttons.answer)
        f = U.proposalWindow()
        eq(f.TitleText._text, "修改提議", "title")
        ok(has(f.newPrice._text, U.money(8000)), "the new price next to the old: " .. f.newPrice._text)
        eq(f.rows[1].newText._text, "0", "ore: 0 now"); eq(f.rows[2].newText._text, "2", "stone: 2 now")
        eq(f.reasonText._text, "石頭漲價，請自備", "the reason")
        ok(f.agree:IsShown() and f.disagree:IsShown(), "同意 / 不同意")
        ok(not f.withdraw:IsShown() and not f.send:IsShown(), "nothing else")
        f.agree._scripts.OnClick(f.agree)
        v = O.get(id)
        eq(v.proposal.status, "accepted", "accepted"); eq(O.priceOf(v), 8000, "the new price")
        eq(v.mats[STONE], 2, "stone brought now"); eq(v.mats[ORE], nil, "ore not")
        local w = O.listOf(A, "W")[1]
        eq(w.pr, 8000, "pr"); eq(w.fe, 8000, "fe follows (0.16.24 reads it)")
        d.done()
        -- The crafter hears it; the trade check uses the new price.
        ns = d.as(B)
        O = ns.Orders
        v = O.get(id)
        eq(O.priceOf(v), 8000, "the crafter sees the new price")
        local yes
        for _, ev in ipairs(O.notifyEvents(v, B, "Player-" .. B, O.now())) do if ev.code == "proposal-yes" then yes = ev end end
        ok(yes, "同意 notice for the crafter")
        C_Item = nil
    end)

    test("GF-006-F 提出修改: 不同意 keeps the order; the crafter is told and may propose again or 退單", function()
        local d = duo()
        local id = placed(d)
        local ns = d.ns
        ns.Orders.crafter(ns.Orders.get(id), "propose", { price = 9000, mats = { [ORE] = 1 }, reason = "太便宜" })
        d.done()
        ns = d.as(A)
        local v = ns.Orders.get(id)
        ns.OrdersUI.openProposal(v)
        local f = ns.OrdersUI.proposalWindow()
        f.disagree._scripts.OnClick(f.disagree)
        v = ns.Orders.get(id)
        eq(v.proposal.status, "declined", "declined"); eq(ns.Orders.priceOf(v), 5000, "the old price kept")
        eq(ns.Orders.proposalFor(v, A), nil, "nothing left to answer")
        d.done()
        ns = d.as(B)
        local O = ns.Orders
        v = O.get(id)
        local att = O.attention(v, B, "Player-" .. B, O.now())
        eq(att and att.code, "declined", "the crafter's row says 不同意")
        local no
        for _, ev in ipairs(O.notifyEvents(v, B, "Player-" .. B, O.now())) do if ev.code == "proposal-no" then no = ev end end
        ok(no and has(O.notifyText(v, no), "退單"), "the notice says what to do next")
        local buttons = rowButtons(ns, id)
        ok(buttons.release and buttons.propose, "退單 as before, and 修改 again")
        ns.OrdersUI.openProposal(v)
        f = ns.OrdersUI.proposalWindow()
        ok(f.send:IsShown(), "a new proposal is allowed")
        ok(has(f.status._text, ns.OrdersUI.PROP.declined), "the window says it was turned down")
        -- A new proposal gets a new id: the old 不同意 does not answer it.
        local before = v.proposal.at
        O.crafter(v, "propose", { price = 6000, mats = { [ORE] = 1 } })
        v = O.get(id)
        ok(v.proposal.at > before, "a new id"); eq(v.proposal.status, "pending", "waiting again")
        C_Item = nil
    end)

    test("GF-006-F 提出修改: the crafter withdraws; a directed order not taken yet is taken by proposing", function()
        local d = duo()
        local ns = d.as(A)
        local id = ns.Orders.place({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1, crafter = B, price = 5000 })
        d.done()
        ns = d.as(B)
        local O = ns.Orders
        local v = O.get(id)
        eq(v.state, "waiting", "not taken yet")
        ok(O.canPropose(v, B), "but it is mine: 修改 is there")
        ns.OrdersUI.openProposal(v)
        ok(has(ns.OrdersUI.proposalWindow().status._text, ns.OrdersUI.PROP.takes), "the window says it takes the order")
        O.crafter(v, "propose", { price = 7000, mats = {} })
        v = O.get(id)
        eq(v.state, "making", "taken"); eq(v.proposal.status, "pending", "and proposed")
        O.crafter(v, "withdraw")
        v = O.get(id)
        eq(v.proposal, nil, "withdrawn")
        d.done()
        ns = d.as(A)
        v = ns.Orders.get(id)
        eq(v.proposal, nil, "the customer sees nothing to answer")
        eq(ns.Orders.priceOf(v), 5000, "the price as it was")
        -- Someone else's guild order, or an order I placed: no 修改.
        ok(not ns.Orders.canPropose(v, A), "the customer cannot propose")
        C_Item = nil
    end)

    test("GF-006-F 提出修改: wire keys are new (0.16.24 keeps them as text); the reason is not uploaded", function()
        local ns = login()
        local O = ns.Orders
        local e = { id = "g1", st = "a" }
        O.applyPropose(e, { price = 8000, mats = { [STONE] = 2 }, reason = "原因,含/逗號~與斜線" }, 1763400000)
        local s = O.encodeEntry(e)
        local back = O.decodeEntry(s)
        eq(back.xr, "原因,含/逗號~與斜線", "separators escaped and back")
        eq(back.xp, 8000, "price"); eq(back.xm, STONE .. "*2", "mats"); eq(back.xt, 1763400000, "id")
        -- 0.16.24's decoder: the same k=v split; unknown keys are kept as text.
        local OLD_NUM = { ver = true, cr = true, rc = true, it = true, q = true, fe = true, fq = true, qt = true,
            sk = true, sa = true, gt = true, gv = true, ac = true, dt = true, lt = true, rt = true }
        for field in s:gmatch("[^,]+") do
            local k = field:match("^(%w+)=(.*)$")
            ok(k ~= nil, "a plain k=v field: " .. field)
            ok(not OLD_NUM[k] or k == "st", "not one 0.16.24 reads as its own: " .. tostring(k))
        end
        e = { id = "g1", st = "a" }
        O.applyPropose(e, { price = 100, mats = {}, reason = string.rep("長", 30) }, 1763400000)
        ok(#e.xr <= O.REASON_MAX, "reason cut to about 15 characters"); eq(e.xm, "0", "none brought: 0")
        local h = O.jHalf({ id = "g1", st = "a", xp = 8000, xm = STONE .. "*2", xr = "不上傳", xt = 1763400000 }, 1, nil)
        eq(h.proposal.price, 8000, "upload: price"); eq(h.proposal.proposedAt, 1763400000, "upload: when")
        eq(h.proposal.mats[tostring(STONE)], 2, "upload: mats")
        for k, v in pairs(h.proposal) do ok(v ~= "不上傳", "no reason uploaded: " .. k) end
        local wh = O.wHalf({ id = "g1", fe = 8000, pr = 8000, xa = 1763400000, xs = 1763400600 }, B, 1)
        eq(wh.proposalAgreed, 1763400000, "upload: agreed"); eq(wh.proposalAnsweredAt, 1763400600, "upload: when")
    end)

    test("GF-006-F 密語: on the row and in the 修改 window, to the other side; the roster name as it is", function()
        local d = duo()
        local id = placed(d)
        local ns = d.ns
        local sent
        ChatFrame_SendTellWithMessage = function(name, text) sent = { name = name, text = text } end
        local _, row = rowButtons(ns, id)
        ok(row.talk:IsShown(), "the 密語 icon on the row")
        row.talk._scripts.OnEnter(row.talk)
        ok(has(lines(), "密語"), "it says what it does")
        row.talk._scripts.OnClick(row.talk)
        eq(sent and sent.name, "測試甲-測試伺服器", "the customer, as the roster writes the name")
        ok(sent and has(sent.text, "委託單"), "a first line in the box: " .. tostring(sent and sent.text))
        sent = nil
        ns.OrdersUI.openProposal(ns.Orders.get(id))
        local f = ns.OrdersUI.proposalWindow()
        f.talk._scripts.OnClick(f.talk)
        eq(sent and sent.name, "測試甲-測試伺服器", "the window's 密語 too")
        ChatFrame_SendTellWithMessage = nil
        C_Item = nil
    end)
end
