-- GF-006-G (owner 2026-12-01 「可設定金額是否公開，並可以篩選是否看得到別人的
-- 單」): the order list can show the orders between other members (看別人的單,
-- off by default, remembered; only to look at), and the customer chooses
-- 公開金額 on the order form (off by default, remembered). Not public: the
-- customer, the named crafter, the crafter who took it and, on a guild order,
-- whoever knows the recipe see the price; everyone else sees 「不公開」.
-- New on the wire: pp = "1" on the customer's W entry. Old clients keep it as
-- unknown text; an order without it is not public.
-- Offline only; not checked in the Forever client. Made-up names and GUIDs.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local say = T.realPrint or print

    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local RECIPE, ITEM, SKILL = 2660, 2862, 164
    local WIDEST_FIT = 99999 -- GF-006-I: every amount the form takes (5 gold digits) fits the 138 px

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        return ns
    end
    local function has(s, sub) return tostring(s):find(sub, 1, true) ~= nil end
    local function peer(ns, a, g, v)
        return ns.Orders.ledger:offer(a, g, ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    local function orders(ns, a, list) return peer(ns, a, "W", ns.Orders.encodeList(list)) end
    local function job(ns, a, list) return peer(ns, a, "J", ns.Orders.encodeList(list)) end
    -- A customer's W entry. pub = true writes pp = "1"; nil writes nothing (as 0.16.35 does).
    local function w(ns, id, cf, pub, extra)
        local t = ns.Share.serverNow()
        local e = { id = id, src = "g", ver = 1, cr = t - 60, rc = RECIPE, it = ITEM, sk = SKILL, q = 1,
            cf = cf or "*", pr = 12345, fe = 12345, st = "o", sa = t - 60 }
        if pub then e.pp = "1" end
        for k, v in pairs(extra or {}) do e[k] = v end
        return e
    end
    -- I (A) know RECIPE or not (Recipes.of, the shared recipe lists).
    local function canMake(ns, yes)
        local R = ns.Recipes
        R.of = function(guid, skill)
            if yes and guid == "Player-" .. A and skill == SKILL then return { ids = { RECIPE } } end
            return nil
        end
    end
    -- The row frame of every listed order: the page draws only the rows in
    -- view, so scroll to each one in turn (as the player does).
    -- Frames are reused while scrolling: rows[id] scrolls to that order and
    -- gives the frame showing it now (nil when the page does not list it).
    local function rowsOf(ns)
        local UI = ns.OrdersUI
        return setmetatable({}, { __index = function(_, id)
            for i, data in ipairs(UI.shownRows()) do
                if data.view and data.view.id == id then
                    UI.scrollToRow(i)
                    for _, r in ipairs(UI.rowFrames()) do
                        if r.view == data.view and r:IsShown() then return r end
                    end
                end
            end
        end })
    end
    local function shownButtons(row)
        local n = 0
        for _, b in ipairs(row.buttons) do if b:IsShown() then n = n + 1 end end
        return n
    end

    ---------------------------------------------------------------------------
    -- 1. The wire: pp = "1", only when chosen; nothing else changes
    ---------------------------------------------------------------------------

    test("gf006g GF-006-G wire: 公開金額 writes pp=1 on W; not public writes nothing; the other fields as before", function()
        local ns = login()
        local O = ns.Orders
        local id1 = O.place({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1, crafter = B, price = 500, pricePublic = true })
        local id2 = O.place({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1, crafter = B, price = 500 })
        ok(id1 and id2, "placed")
        local v = O.ledger:get(A, "W").v
        local list = O.decodeList(v)
        local e1, e2
        for _, e in ipairs(list) do if e.id == id1 then e1 = e elseif e.id == id2 then e2 = e end end
        eq(e1.pp, "1", "public: pp = \"1\" (a string, as pd)")
        eq(e2.pp, nil, "not public: no key at all")
        -- Same fields otherwise (fe = pr, cf, ...).
        e1.pp = nil; e1.id, e2.id = "x", "x"; e1.cr, e2.cr = 0, 0; e1.sa, e2.sa = 0, 0
        eq(O.encodeEntry(e1), O.encodeEntry(e2), "nothing else differs")
        ok(has(v, ",pp=1,") or has(v, ",pp=1/") or v:find(",pp=1$"), "on the wire as pp=1: " .. v)
        eq(O.get(id1).pricePublic, true, "view: public")
        eq(O.get(id2).pricePublic, false, "view: not public")
    end)

    ---------------------------------------------------------------------------
    -- 2. Old clients: 0.16.35's decoder (copied below, unchanged on this
    -- branch) keeps pp as text; its re-encode writes it back; the ledger
    -- takes the record; an old order (no pp) is not public.
    ---------------------------------------------------------------------------

    test("gf006g GF-006-G old clients: 0.16.35 decodes a W with pp, keeps it, re-encodes it, shows the same order", function()
        local ns = login()
        local O, S = ns.Orders, ns.Share
        -- 0.16.35 Orders.lua decodeEntry / NUM, as they are on origin/main 3c59f3a.
        local OLD_NUM = { ver = true, cr = true, rc = true, it = true, q = true, fe = true, fq = true, qt = true,
            pr = true, fm = true, xp = true, xt = true, xa = true, xd = true, xs = true,
            sk = true, sa = true, gt = true, gv = true, ac = true, dt = true, lt = true, rt = true }
        local function oldDecode(s)
            local e = {}
            for field in tostring(s):gmatch("[^,]+") do
                local k, v = field:match("^(%w+)=(.*)$")
                if not k then return nil end
                if OLD_NUM[k] then
                    local n = S.unb36(v)
                    if not n then return nil end
                    e[k] = n
                else
                    e[k] = ns.Ledger.unesc(v)
                end
            end
            return e
        end
        local new = O.encodeEntry(w(ns, "gb.1", C, true))
        local old = oldDecode(new)
        ok(old ~= nil, "0.16.35 decodes it (no error, not dropped)")
        eq(old.pp, "1", "pp kept as unknown text")
        eq(old.id, "gb.1", "id"); eq(old.pr, 12345, "price"); eq(old.cf, C, "crafter")
        eq(O.encodeEntry(old), new, "written back unchanged (another computer of mine merging it)")
        -- This branch's decoder is the same as the old one for every key.
        local cur = O.decodeEntry(new)
        for k, v in pairs(old) do eq(cur[k], v, "same value for " .. k) end
        -- The NUM table did not change (pp is not a number on the wire).
        for k in pairs(OLD_NUM) do ok(has(O.encodeEntry({ id = "x", [k] = 1 }), k .. "=1"), k .. " still a number") end
        eq(O.encodeEntry({ id = "x", pp = "1" }), "id=x,pp=1", "pp written as text")
        -- The ledger takes it (validValue decodes the list), the view is complete.
        local got = orders(ns, B, { w(ns, "gb.1", C, true), w(ns, "gb.2", C, nil) })
        ok(got == "new" or got == "stored", "the ledger takes it: " .. tostring(got))
        local v1, v2 = O.get("gb.1"), O.get("gb.2")
        ok(v1 and v2, "both orders there")
        eq(v1.pricePublic, true, "with pp: public")
        eq(v2.pricePublic, false, "without pp (0.16.35 and older): not public")
        eq(O.priceOf(v1), 12345, "price read as before")
    end)

    ---------------------------------------------------------------------------
    -- 3. Who sees the price
    ---------------------------------------------------------------------------

    test("gf006g GF-006-G price rule: customer, named crafter, taker, can-make on guild orders; others 不公開; old = not public", function()
        local ns = login()
        local O = ns.Orders
        local me, myGuid = A, "Player-" .. A
        canMake(ns, false)
        -- B's orders; C took the guild ones (J); A is someone else unless named.
        orders(ns, B, {
            w(ns, "gb.d.me", A, false),        -- directed to me
            w(ns, "gb.d.c", C, false),         -- directed to C
            w(ns, "gb.d.c.pub", C, true),
            w(ns, "gb.g", "*", false),         -- guild, waiting
            w(ns, "gb.g.pub", "*", true),
            w(ns, "gb.g.c", "*", false),       -- guild, C took it
            w(ns, "gb.g.me", "*", false),      -- guild, I took it
            w(ns, "gb.old", C, nil),           -- 0.16.35: no flag
        })
        local t = ns.Share.serverNow()
        job(ns, C, { { id = "gb.g.c", cu = B, st = "a", ac = t - 30, sa = t - 30 } })
        job(ns, A, { { id = "gb.g.me", cu = B, st = "a", ac = t - 30, sa = t - 30 } })
        orders(ns, A, { w(ns, "ga.mine", C, false) })
        local function see(id) return O.priceVisible(O.get(id), me, myGuid) end
        local cant = {
            ["gb.d.me"] = true, ["gb.d.c"] = false, ["gb.d.c.pub"] = true, ["gb.g"] = false, ["gb.g.pub"] = true,
            ["gb.g.c"] = false, ["gb.g.me"] = true, ["gb.old"] = false, ["ga.mine"] = true,
        }
        for id, want in pairs(cant) do eq(see(id), want, "I cannot make it: " .. id) end
        eq(O.get("gb.g.c").crafter, C, "C has it"); eq(O.get("gb.g.me").crafter, A, "I have it")
        canMake(ns, true)
        local can = {
            ["gb.d.me"] = true, ["gb.d.c"] = false, ["gb.d.c.pub"] = true, ["gb.g"] = true, ["gb.g.pub"] = true,
            ["gb.g.c"] = true, ["gb.g.me"] = true, ["gb.old"] = false, ["ga.mine"] = true,
        }
        for id, want in pairs(can) do eq(see(id), want, "I can make it: " .. id) end
        -- From the other sides: B (customer) and C (named / taker) always; D only public.
        for _, id in ipairs({ "gb.d.c", "gb.g.c", "gb.old" }) do
            local v = O.get(id)
            eq(O.priceVisible(v, B, "Player-" .. B), true, id .. ": the customer")
            eq(O.priceVisible(v, C, "Player-" .. C), true, id .. ": the crafter")
            eq(O.priceVisible(v, D, "Player-" .. D), false, id .. ": someone else")
        end
        eq(O.priceVisible(O.get("gb.d.c.pub"), D, "Player-" .. D), true, "public: someone else too")
    end)

    ---------------------------------------------------------------------------
    -- 4. The lists: others only on request, never a reminder or a count
    ---------------------------------------------------------------------------

    test("gf006g GF-006-G lists: others in their own list only when asked; no attention, no count, no notice; old closed ones go", function()
        local ns = login()
        local O = ns.Orders
        canMake(ns, false)
        local t = ns.Share.serverNow()
        orders(ns, B, {
            w(ns, "gb.d.c", C, false, { cr = t - 9 * 86400, sa = t - 9 * 86400 }), -- stale (9 days waiting)
            w(ns, "gb.g", "*", false),
            w(ns, "gb.deal.new", C, false, { st = "d", sa = t - 86400 }),
            w(ns, "gb.deal.old", C, false, { st = "d", sa = t - 8 * 86400, pd = "1" }), -- GF-006-I: paid
            w(ns, "gb.deal.owed", C, false, { st = "d", sa = t - 8 * 86400 }), -- GF-006-I: 待付款
            w(ns, "gb.d.me", A, false),
        })
        job(ns, C, { { id = "gb.deal.new", cu = B, st = "d", ac = t - 3 * 86400, dt = t - 2 * 86400, sa = t - 2 * 86400 } })
        local me, myGuid = A, "Player-" .. A
        local r0, p0 = O.rowsFor(me, myGuid)
        local count0 = O.attentionCount()
        local r, p, others = O.rowsFor(me, myGuid, true)
        eq(#r, #r0, "收到的 the same"); eq(#p, #p0, "我下的 the same")
        local ids = {}
        for _, row in ipairs(others) do
            ids[row.view.id] = true
            eq(row.attention, nil, row.view.id .. ": no attention")
            ok(row.other, row.view.id .. ": marked as someone else's")
        end
        ok(ids["gb.d.c"] and ids["gb.g"] and ids["gb.deal.new"], "open and recently closed ones")
        ok(not ids["gb.deal.old"], "closed (and paid) more than 7 days ago: gone")
        ok(ids["gb.deal.owed"], "GF-006-I: 成交 but not paid (待付款): stays")
        ok(not ids["gb.d.me"], "mine is not in others")
        eq(r[1] and r[1].view.id, "gb.d.me", "mine stays in 收到的")
        eq(O.attentionCount(), count0, "count unchanged")
        local _, _, none = O.rowsFor(me, myGuid)
        eq(#none, 0, "nothing without asking")
        -- Notices: none of the others' orders gives one (stale, new, guild I cannot make).
        for _, row in ipairs(others) do
            eq(#O.notifyEvents(row.view, me, myGuid, t, O.staleDays()), 0, row.view.id .. ": no notice")
        end
        -- markSeen marks nothing of theirs.
        O.markSeen()
        for k in pairs(O.local_().seen) do ok(not k:find("^gb%.d%.c|"), "not seen-marked: " .. k) end
        -- The test mode's orders to myself are mine, never someone else's.
        O.setTestMode(true)
        O.placeTest({ recipe = RECIPE, item = ITEM, skill = SKILL, qty = 1, crafter = A, price = 1 })
        local _, _, again = O.rowsFor(me, myGuid, true)
        for _, row in ipairs(again) do ok(not row.view.test, "no test order in others") end
        O.setTestMode(false)
    end)

    ---------------------------------------------------------------------------
    -- 5. The page: the box, the part, no buttons, 密語, 不公開
    ---------------------------------------------------------------------------

    local function fillOthers(ns)
        canMake(ns, false)
        local t = ns.Share.serverNow()
        orders(ns, B, {
            w(ns, "gb.d.c", C, false),
            w(ns, "gb.d.c.pub", C, true, { pr = 99999, fe = 99999 }), -- 9 gold 99 99 (the widest that fits)
            w(ns, "gb.g", "*", false),
            w(ns, "gb.g.d", "*", false),
            w(ns, "gb.d.me", A, false),
        })
        job(ns, D, { { id = "gb.g.d", cu = B, st = "a", ac = t - 30, sa = t - 30 } })
    end

    test("gf006g GF-006-G page: 看別人的單 off by default; on adds 別人的單 (no buttons, 工匠 name, 不公開); remembered", function()
        local ns = login()
        local O, UI = ns.Orders, ns.OrdersUI
        fillOthers(ns)
        ns.Framework.open("orders")
        UI.refresh()
        ok(UI.othersCheck and UI.othersCheck:IsShown(), "the box is on the page")
        eq(UI.othersCheck.label:GetText(), "別人的單", "its words (UI-B ★4: 2-4 characters)")
        eq(UI.othersCheck.checked, false, "off by default")
        local rows = rowsOf(ns)
        ok(rows["gb.d.me"] and not rows["gb.d.c"], "off: only mine")
        local badge = 0
        for _, r in ipairs(UI.shownRows()) do if r.attention then badge = badge + 1 end end
        -- Click it (the box's own OnClick, as the mouse does).
        UI.othersCheck._scripts.OnClick(UI.othersCheck)
        eq(O.showOthers(), true, "saved")
        eq(ns.db.settings.modules.orders.showOthers, true, "in the saved settings")
        local heads = {}
        for _, r in ipairs(UI.shownRows()) do if r.header then heads[#heads + 1] = r.header end end
        ok(has(heads[#heads], "別人的單"), "the last part is 別人的單: " .. tostring(heads[#heads]))
        local n = 0
        for _, r in ipairs(UI.shownRows()) do if r.attention then n = n + 1 end end
        eq(n, badge, "the count did not change")
        rows = rowsOf(ns)
        for _, id in ipairs({ "gb.d.c", "gb.d.c.pub", "gb.g", "gb.g.d" }) do
            local row = rows[id]
            ok(row, id .. " on the page")
            eq(shownButtons(row), 0, id .. ": no button")
            ok(not row.att:IsShown(), id .. ": no attention mark")
            ok(row.crafterLink:IsShown(), id .. ": the crafter part")
            ok(has(row.who:GetText(), "測試乙"), id .. ": the customer's name")
        end
        eq(rows["gb.d.c"].fee:GetText(), "不公開", "not public: 不公開")
        ok(not rows["gb.d.c"].coin:IsShown(), "no coin")
        ok(rows["gb.d.c.pub"].fee:GetText() ~= "不公開" and has(rows["gb.d.c.pub"].fee:GetText(), "99"), "public: the amount")
        eq(rows["gb.g"].fee:GetText(), "不公開", "guild order I cannot make: 不公開")
        ok(has(rows["gb.d.c"].crafterLink.text:GetText(), "工匠：測試丙"), "named crafter shown")
        ok(has(rows["gb.g.d"].crafterLink.text:GetText(), "工匠：測試丁"), "the taker shown")
        eq(rows["gb.g"].crafterLink.text:GetText(), "公會單，等人接", "nobody yet")
        eq(rows["gb.g"].crafterLink._mouse, false, "words only: no click")
        ok(not rows["gb.d.me"].crafterLink:IsShown(), "my own row: no crafter part")
        ok(shownButtons(rows["gb.d.me"]) > 0, "my own row keeps its buttons")
        -- 密語: the customer's name and the crafter's name open a whisper to each.
        local told = {}
        _G.ChatFrame_SendTellWithMessage = function(name) told[#told + 1] = name end
        local row = rows["gb.d.c"]
        ok(row.talk:IsShown(), "the customer's name is a button")
        row.talk._scripts.OnClick(row.talk)
        row.crafterLink._scripts.OnClick(row.crafterLink)
        ok(has(told[1], "測試乙"), "whisper the customer: " .. tostring(told[1]))
        ok(has(told[2], "測試丙"), "whisper the crafter: " .. tostring(told[2]))
        _G.ChatFrame_SendTellWithMessage = nil
        -- Scrolling back to my row: the amount again, white (a reused frame).
        UI.othersCheck._scripts.OnClick(UI.othersCheck)
        eq(O.showOthers(), false, "off again")
        rows = rowsOf(ns)
        ok(not rows["gb.d.c"], "off: theirs gone")
        ok(rows["gb.d.me"].fee:GetText() ~= "不公開", "mine shows its amount")
        -- Remembered over a logout.
        UI.othersCheck._scripts.OnClick(UI.othersCheck)
        local saved = wow.logout()
        local ns2 = login(nil, saved)
        ns2.Framework.open("orders")
        eq(ns2.OrdersUI.othersCheck.checked, true, "checked after logging in again")
        eq(ns2.Orders.showOthers(), true, "still on")
    end)

    test("gf006g GF-006-G form: 公開金額 off by default, saved on the order, remembered for the next one", function()
        local ns = login()
        local O, UI = ns.Orders, ns.OrdersUI
        ns.Prices.storeReagents(RECIPE, { output = ITEM, yield = 1, list = { { id = 2770, n = 1 } } })
        ns.Framework.open("orders")
        local crafters = { { name = "測試乙", guid = "Player-" .. B, online = true } }
        local d = UI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = crafters, crafter = B })
        local f = _G[UI.POPUP_NAME]
        ok(f.publicCheck and f.publicCheck:IsShown(), "the box is on the form")
        eq(f.publicCheck.label:GetText(), "公開金額", "its words")
        eq(f.publicCheck.checked, false, "off by default")
        eq(d.pricePublic, false, "the draft: not public")
        d.price = 700
        local id = UI.submit(d)
        eq(O.get(id).pricePublic, false, "placed: not public")
        d = UI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = crafters, crafter = B })
        f.publicCheck._scripts.OnClick(f.publicCheck)
        eq(d.pricePublic, true, "checked: the draft")
        eq(O.pricePublicDefault(), true, "remembered")
        d.price = 800
        id = UI.submit(d)
        eq(O.get(id).pricePublic, true, "placed: public")
        d = UI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = crafters, crafter = B })
        eq(f.publicCheck.checked, true, "the next form starts checked")
        eq(d.pricePublic, true, "and its draft")
        local saved = wow.logout()
        local ns2 = login(nil, saved)
        eq(ns2.Orders.pricePublicDefault(), true, "after logging in again")
    end)

    ---------------------------------------------------------------------------
    -- 6. Help words: the two new parts; 「全部」 (hidden for good) is gone
    ---------------------------------------------------------------------------

    test("gf006g GF-006-G help: 看別人的單 and 公開金額 are marked; recipes_all no longer points at a hidden button", function()
        local ns = login()
        local H = ns.Help
        ok(H.TEXT.orders_others and H.TEXT.form_public, "words for both")
        eq(H.TEXT.recipes_all, nil, "全部 gone from the words")
        local found = {}
        for page, list in pairs(H.pages) do
            for _, e in ipairs(list) do found[e.key] = page end
        end
        eq(found.orders_others, "orders", "on the orders page")
        eq(found.form_public, "orderform", "on the order form")
        eq(found.recipes_all, nil, "not registered")
        ns.Framework.open("orders")
        for _, e in ipairs(H.pages.orders) do
            if e.key == "orders_others" then
                local got = e.get()
                eq(got[1], ns.OrdersUI.othersCheck, "points at the box")
                eq(got[2], ns.OrdersUI.othersCheck.label, "and its words")
            end
        end
    end)

    ---------------------------------------------------------------------------
    -- 7. Layout (GF-TEST-L's checks): the page full of others' rows, the form
    ---------------------------------------------------------------------------

    -- By design: the 密語 button lies over the name it carries (GF-006-F), the
    -- material icons sit on their row; the checks see the name and the button.
    local function designed(p)
        return (p:find("」 × Button", 1, true) or p:find("Button × 「", 1, true)) and p:find("測試", 1, true) and true or false
    end
    local function problems(list)
        local out = {}
        for _, p in ipairs(list) do if not designed(p) then out[#out + 1] = p end end
        return out
    end

    test("gf006g GF-006-G layout: the orders page with 別人的單 full: no overlap, nothing cut (不公開, the longest amount), every click lands", function()
        local K = GFTESTL_KIT
        ok(K, "GF-TEST-L checks loaded")
        local ns = login()
        local UI = ns.OrdersUI
        fillOthers(ns)
        ns.Orders.setShowOthers(true)
        ns.Framework.open("orders")
        local p = ns.Framework.panel("orders")
        p._gfTheme = ns.Theme.FONT.button
        UI.refresh()
        local rows = rowsOf(ns)
        ok(rows["gb.d.c"] and rows["gb.d.c.pub"], "others in view")
        local lay = K.layoutProblems(p)
        local designedSeen = #lay - #problems(lay)
        say("     GF-006-G layout: " .. #lay .. " found, " .. designedSeen .. " by design (密語 over its name)")
        eq(table.concat(problems(lay), " | "), "", "page layout")
        eq(table.concat(K.fitProblems(p), " | "), "", "page fit (不公開, 9 gold 99 99)")
        local hits, m = K.hitProblems(p)
        eq(table.concat(hits, " | "), "", "page mouse")
        ok(m >= 8, "buttons pressed: " .. m)
        -- The box's words take the click (its hit area reaches over them).
        local b = UI.othersCheck
        local lr = K.rectOf(b.label)
        eq(K.hitAt((lr.l + lr.r) / 2, (lr.t + lr.b) / 2), b, "看別人的單 words take the click")
        -- The crafter name and the customer's name take theirs.
        local row = rows["gb.d.c"]
        local r = K.rectOf(row.crafterLink)
        eq(K.hitAt((r.l + r.r) / 2, (r.t + r.b) / 2), row.crafterLink, "工匠 name takes the click")
        r = K.rectOf(row.who)
        eq(K.hitAt((r.l + r.r) / 2, (r.t + r.b) / 2), row.talk, "the customer's name takes the click (密語)")
        -- 不公開 and the long amount fit.
        ok(not rows["gb.d.c"].fee:IsTruncated(), "不公開 fits")
        -- Amounts: GF-006-G found that the 108 px cut anything from 10 gold
        -- with silver and copper; GF-006-I gave the amount 138 px (the coin's
        -- place too, when there is no coin): every amount the form takes fits.
        local fee = rows["gb.d.c.pub"].fee
        local widest
        for _, g in ipairs({ 9, 99, 999, 9999, 99999 }) do
            fee:SetText(ns.OrdersUI.money(g * 10000 + 9999))
            local px = wow.textWidth(fee:GetText(), fee._font)
            if fee:IsTruncated() then say(string.format("     CUT amount %d gold 99 silver 99 copper: %d px > %d", g, px, fee._fixedWidth))
            else say(string.format("     fits: %d gold 99 silver 99 copper: %d px", g, px)); widest = g end
        end
        eq(widest, WIDEST_FIT, "the widest amount that fits")
        ns.OrdersUI.refresh()
        -- Many rows (scrolled to the end): still no overlap.
        local t = ns.Share.serverNow()
        local list = {}
        for i = 1, 30 do list[i] = w(ns, "gc." .. i, i % 2 == 0 and D or "*", i % 3 == 0, { cr = t - i }) end
        orders(ns, C, list)
        UI.refresh()
        local sc = UI.scrollFrame()
        sc:SetVerticalScroll(#UI.shownRows() * 36)
        UI.layoutRows()
        eq(table.concat(problems(K.layoutProblems(p)), " | "), "", "scrolled: layout")
        eq(table.concat(K.fitProblems(p), " | "), "", "scrolled: fit")
        eq(table.concat((K.hitProblems(p)), " | "), "", "scrolled: mouse")
    end)

    test("gf006g GF-006-G layout: the order form with 公開金額: no overlap, nothing cut, the box and its words take the click", function()
        local K = GFTESTL_KIT
        local ns = login()
        local UI = ns.OrdersUI
        ns.Prices.storeReagents(RECIPE, { output = ITEM, yield = 1, list = { { id = 2770, n = 1 } } })
        ns.Framework.open("orders")
        UI.openOrder({ recipe = RECIPE, skill = SKILL, crafters = { { name = "測試乙", guid = "Player-" .. B } }, crafter = B })
        local f = _G[UI.POPUP_NAME]
        f._gfTheme = ns.Theme.FONT.button
        local lay = K.layoutProblems(f)
        local mine = {}
        for _, p in ipairs(lay) do if p:find("公開金額", 1, true) or p:find("CheckButton", 1, true) then mine[#mine + 1] = p end end
        eq(table.concat(mine, " | "), "", "公開金額 touches nothing")
        if #lay > #mine then say("     GF-006-G form layout (not 公開金額): " .. table.concat(lay, " | ")) end
        local fit = K.fitProblems(f)
        local fitMine = {}
        for _, p in ipairs(fit) do if p:find("公開金額", 1, true) then fitMine[#fitMine + 1] = p end end
        eq(table.concat(fitMine, " | "), "", "公開金額 not cut")
        local b = f.publicCheck
        local r = K.rectOf(b)
        eq(K.hitAt((r.l + r.r) / 2, (r.t + r.b) / 2), b, "the box takes the click")
        local lr = K.rectOf(b.label)
        eq(K.hitAt((lr.l + lr.r) / 2, (lr.t + lr.b) / 2), b, "its words take the click")
        local sr = K.rectOf(f.send)
        ok(math.abs((r.t + r.b) / 2 - (sr.t + sr.b) / 2) <= 1, "on the 下單 button's line")
        ok(lr.r < sr.l, "left of 下單")
    end)

    ---------------------------------------------------------------------------
    -- 8. Speed: 1,000 members, 3,000 orders (D14 performance style)
    ---------------------------------------------------------------------------

    test("gf006g GF-006-G performance: 1,000 members and 3,000 orders: the list with others, scrolling", function()
        local roster = { wow.defaultRoster()[1] }
        for i = 2, 1000 do
            roster[i] = { name = string.format("成員%04d-測試伺服器", i), rank = "會員", level = 60, class = "戰士",
                classToken = "WARRIOR", zone = "奧格瑪", online = i % 3 == 0, guid = string.format("Player-0000-%08X", 0x100 + i) }
        end
        local ns = login({ roster = roster })
        local O, UI, S = ns.Orders, ns.OrdersUI, ns.Share
        canMake(ns, true)
        local t = S.serverNow()
        for i = 2, 1000 do
            local a = S.authorOf(roster[i].guid)
            local list = {}
            for k = 1, 3 do
                local cf = k == 1 and "*" or S.authorOf(roster[2 + ((i * 7 + k) % 998)].guid)
                list[k] = w(ns, "g" .. i .. "." .. k, cf, k == 3, { cr = t - i * 60 - k })
            end
            orders(ns, a, list)
        end
        local n = 0
        for _ in pairs(O.all()) do n = n + 1 end
        eq(n, 2997, "orders merged")
        ns.Framework.open("orders")
        O.setShowOthers(false)
        local c0 = os.clock(); UI.refresh(); local offMs = (os.clock() - c0) * 1000
        O.setShowOthers(true)
        c0 = os.clock(); UI.refresh(); local onMs = (os.clock() - c0) * 1000
        ok(#UI.shownRows() > 2000, "rows listed: " .. #UI.shownRows())
        local sc = UI.scrollFrame()
        local worst = 0
        for k = 1, 50 do
            sc:SetVerticalScroll(k * 37 * 36)
            c0 = os.clock(); UI.layoutRows(true); worst = math.max(worst, (os.clock() - c0) * 1000)
        end
        say(string.format("     GF-006-G timing: page refresh %.1f ms off, %.1f ms with others (%d rows); scroll step worst %.1f ms",
            offMs, onMs, #UI.shownRows(), worst))
        ok(worst < 16, "a scroll step within one frame")
        ok(onMs < 500, "opening with others under half a second")
    end)
end
