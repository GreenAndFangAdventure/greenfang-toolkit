-- GF-009-17 (owner 2026-12-02: 「看板清單中來自黑箱的物品點下去時，子視窗應該也要有
-- 備註等顯示」): 調貨看板's 細項 window, on a 臨時黑箱 line, shows the custodians'
-- notes (KSN, read only through BankStock.rows(): valid custodians in the roster,
-- not older than their entry, only of those holding the item) and 可申領／保管.
-- (1) one custodian with a note, one without; (2) several custodians, each their
-- own note, my own custody its own line; (3) no notes: no 備註 line, no icon;
-- (4) a note of somebody not on the list, revoked, or older than the entry is
-- never shown; (5) long notes (60 characters, more than 3 custodians) wrap and
-- stay inside the window, never under 聯絡 (layout checks of GF-TEST-L).
-- Offline only (made-up names, GUIDs and item IDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D, E, F = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E", "0000-0000000F"
    local PEER_B = "測試乙-測試伺服器"
    local ITEM = 1001
    local SIXTY = string.rep("綠", 30) .. string.rep("皮", 30)

    local function roster()
        local r = wow.defaultRoster()
        r[#r + 1] = { name = "測試戊-測試伺服器", rank = "會員", level = 30, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-" .. E }
        r[#r + 1] = { name = "測試己-測試伺服器", rank = "會員", level = 30, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-" .. F }
        return r
    end

    local G
    local function installGame()
        G = { bags = {}, slots = { [0] = 20, [1] = 12, [2] = 10, [3] = 10, [4] = 5, [5] = 8 }, whispers = {} }
        C_Container = {
            GetContainerNumSlots = function(bag) return G.slots[bag] or 0 end,
            GetContainerItemInfo = function(bag, slot)
                local it = G.bags[bag] and G.bags[bag][slot]
                if not it then return nil end
                return { itemID = it[1], stackCount = it[2], isBound = false, isLocked = false, iconFileID = 134939,
                    hyperlink = "|cffffffff|Hitem:" .. it[1] .. "::::::::|h[物品]|h|r" }
            end,
        }
        G.enum = Enum
        Enum = {}
        for k, v in pairs(G.enum or {}) do Enum[k] = v end
        Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, AccountBankTab_1 = 15 }
        for i = 1, 9 do Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i end
        C_Item = {
            GetItemIconByID = function() return 134939 end,
            GetItemNameByID = function(id) return "物品" .. id end,
            RequestLoadItemDataByID = function() end,
            GetItemInfoInstant = function(id) return id, "類別", "子類別", "", 134939, 5, 0 end,
        }
        ChatFrame_SendTellWithMessage = function(name, text) G.whispers[#G.whispers + 1] = { name = name, text = text } end
    end
    local function removeGame()
        C_Container, C_Item, ChatFrame_SendTellWithMessage = nil, nil, nil
        if G then Enum = G.enum end
    end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end

    local function T0() return math.floor(wow.state.now) end
    local function vMsg(ns, a, g, t, v)
        return "S1~V~" .. a .. "~" .. g .. "~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
    end
    local function from(ns, text) return ns.Share.onMessage("GFTKS", text, "GUILD", PEER_B) end
    local function list(ns, epoch, entries)
        local d = { epoch = epoch, leader = B, entries = {} }
        for _, e in ipairs(entries) do d.entries[#d.entries + 1] = { a = e[1], kinds = e[2], enabled = e[3] ~= false, epoch = e[4] or epoch } end
        return assert(ns.Bank.encode(d))
    end
    local function setList(ns, entries, t)
        t = t or T0()
        from(ns, vMsg(ns, B, "K", t, list(ns, t, entries)))
        return t
    end
    local function offer(ns, a, g, v, t)
        return ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a)
    end
    local function offerStock(ns, a, bags, t)
        local K = ns.BankStock
        t = t or T0()
        offer(ns, a, "KSB", (K.encodePart(bags)), t)
        return offer(ns, a, "KS", K.encodeHead({ bags = "1", tabs = {} }), t)
    end
    local function offerNotes(ns, a, notes, t)
        return offer(ns, a, "KSN", ns.BankStock.encodeNotes(notes), t)
    end

    local function login()
        wow.reset({ roster = roster() })
        installGame()
        local ns = wow.loadAddon(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        ns.Supply.resetSession()
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(30)
        wow.advance(40)
        wow.state.sent = {}
        ns.Bank.invalidate()
        return ns
    end
    -- Me (A) a custodian with my bags shared; the list: A, C, E, F (D is not on it).
    local function custodian(mine)
        local ns = login()
        local t = setList(ns, { { A, "bk" }, { C, "bk" }, { E, "bk" }, { F, "bk" } })
        ns.Bank.setScope("bags", 0, true)
        ns.BankStock.setConsent(true)
        if mine then G.bags[0] = { { ITEM, mine } }; wow.fire("BAG_UPDATE_DELAYED"); wow.advance(0.01) end
        return ns, t
    end

    local function board(ns)
        ns.BankStock.invalidate()
        ns.Framework.open("supply")
        local UI = ns.SupplyUI
        UI.setTab("guild")
        UI.refresh()
        local idx
        for i, d in ipairs(UI.state.items) do if d.itemID == ITEM then idx = i end end
        ok(idx, "the item on 調貨看板")
        if idx then UI.select(idx) end
        return UI
    end
    local function lineOf(UI, name)
        for _, r in ipairs(UI.detailRowList()) do if r:IsShown() and r.name:GetText() == name then return r end end
        return nil
    end
    local function noteOf(r) return r.note:IsShown() and r.note:GetText() or "" end

    ---------------------------------------------------------------------------

    test("GF-009-17 1 one custodian has a note, one does not: the note under the 黑箱 line, named; 可申領 and 保管 too", done(function()
        local ns = custodian()
        local t = T0()
        offerStock(ns, C, { [ITEM] = 9 }, t)
        offerStock(ns, E, { [ITEM] = 3 }, t)
        offerNotes(ns, C, { [ITEM] = "一把 35S 入基金" }, t)
        local UI = board(ns)
        local r = lineOf(UI, UI.STOCK_NAME)
        ok(r, "the 黑箱 line")
        local text = noteOf(r)
        ok(text:find("備註（測試丙）：一把 35S 入基金", 1, true), "C's note, with C's name: " .. text)
        ok(not text:find("測試戊）：", 1, true), "E wrote none: no line for E")
        ok(r.noteIcon:IsShown(), "the note icon")
        ok(text:find("保管：測試丙 背包 9｜測試戊 背包 3", 1, true), "who keeps how many: " .. text)
        if ns.BankRequests then ok(text:find("可申領 12", 1, true), "可申領: " .. text) end
        ok(r.gfHeight > UI.MAIN_H, "the row grew for it")
        -- The tooltip still has every custodian's note in full.
        r:GetScript("OnEnter")(r)
        local all = {}
        for _, ln in ipairs(GameTooltip._lines) do all[#all + 1] = ln.text end
        ok(table.concat(all, "\n"):find("備註（測試丙）：一把 35S 入基金", 1, true), "in the tooltip too")
        -- One custodian only: 「備註：…」 without a name.
        local only = { stock = { itemID = ITEM, places = { { h = { name = "測試丙" }, bags = 9, bank = 0 } },
            notes = { { h = { name = "測試丙" }, s = "只有我" } } } }
        eq(UI.stockNoteText(only), "備註：只有我", "one custodian: no name")
    end))

    test("GF-009-17 2 several custodians, each their own note; my own custody its own line with my note", done(function()
        local ns = custodian(2)
        local t = T0()
        offerStock(ns, C, { [ITEM] = 9 }, t)
        offerStock(ns, E, { [ITEM] = 3 }, t)
        offerNotes(ns, C, { [ITEM] = "丙的備註" }, t)
        offerNotes(ns, E, { [ITEM] = "戊的備註" }, t)
        eq(ns.BankStock.setNote(ITEM, "我的備註"), "saved", "my own note")
        local UI = board(ns)
        local theirs, mine = lineOf(UI, UI.STOCK_NAME), lineOf(UI, UI.STOCK_OWN_NAME)
        ok(theirs and mine, "two 黑箱 lines")
        local text = noteOf(theirs)
        ok(text:find("備註（測試丙）：丙的備註", 1, true) and text:find("備註（測試戊）：戊的備註", 1, true), "each their own: " .. text)
        ok(not text:find("我的備註", 1, true), "mine is not on the others' line")
        local m = noteOf(mine)
        ok(m:find("備註：我的備註", 1, true), "mine on my own line, no name: " .. m)
        ok(not m:find("丙的備註", 1, true), "not theirs")
        ok(m:find("保管：測試甲 背包 2", 1, true), "my own place: " .. m)
        -- Rows never overlap.
        ok(mine.gfTop <= theirs.gfTop - theirs.gfHeight - UI.ROW_GAP + 0.01 or theirs.gfTop <= mine.gfTop - mine.gfHeight - UI.ROW_GAP + 0.01,
            "stacked, not overlapping")
    end))

    test("GF-009-17 3 no notes: no 備註 line and no icon; nothing else changes", done(function()
        local ns = custodian()
        offerStock(ns, C, { [ITEM] = 9 })
        local UI = board(ns)
        local r = lineOf(UI, UI.STOCK_NAME)
        ok(r, "the 黑箱 line")
        ok(not noteOf(r):find("備註", 1, true), "no 備註: " .. noteOf(r))
        ok(not r.noteIcon:IsShown(), "no note icon")
        eq(UI.stockNoteText({ stock = r.contact.entry.stock }), nil, "no note text")
        eq(UI.noteText({ stock = { places = {}, notes = nil } }), nil, "nil for a row without notes")
        -- A person line (not 黑箱) is unchanged: no note, 40 px.
        eq(UI.detailNoteText({ manual = { note = "" } }), nil, "a listing without a note: nothing")
        local tx, icon = UI.detailNoteText({ manual = { note = "送新人" } })
        eq(tx, "備註：送新人", "a listing's note as before"); eq(icon, true, "with its icon")
    end))

    test("GF-009-17 4 notes never shown: not on the list, revoked, older than the entry, an item the custodian does not hold", done(function()
        local ns, t0 = custodian()
        -- An old note of E (before the list's epoch): not taken.
        offerNotes(ns, E, { [ITEM] = "舊的備註" }, t0 - 100)
        wow.advance(5)
        local t = T0()
        offerStock(ns, C, { [ITEM] = 9 }, t)
        offerStock(ns, E, { [ITEM] = 3 }, t)
        offerStock(ns, D, { [ITEM] = 4 }, t)                -- D is not on the list
        offerNotes(ns, D, { [ITEM] = "丁不是保管人" }, t)
        offerNotes(ns, C, { [4242] = "丙沒有這個物品" }, t) -- C does not hold 4242
        offerNotes(ns, F, { [ITEM] = "己沒有這個物品" }, t) -- F holds nothing
        local UI = board(ns)
        local r = lineOf(UI, UI.STOCK_NAME)
        ok(r, "the 黑箱 line")
        local text = noteOf(r)
        for _, bad in ipairs({ "舊的備註", "丁不是保管人", "丙沒有這個物品", "己沒有這個物品" }) do
            ok(not text:find(bad, 1, true), "not shown: " .. bad)
        end
        ok(not text:find("測試丁", 1, true), "D is not a custodian: " .. text)
        -- C writes one, then is revoked: gone from the board with the note.
        offerNotes(ns, C, { [ITEM] = "丙的備註" }, t + 1)
        UI = board(ns)
        ok(noteOf(lineOf(UI, UI.STOCK_NAME)):find("丙的備註", 1, true), "C's note while on the list")
        wow.advance(5)
        local keep = {}
        for _, e in ipairs(ns.Bank.current().list.entries) do keep[e.a] = e.epoch end
        setList(ns, { { A, "bk", true, keep[A] }, { C, "bk", false }, { E, "bk", true, keep[E] }, { F, "bk", true, keep[F] } })
        UI = board(ns)
        local after = lineOf(UI, UI.STOCK_NAME)
        ok(after, "E's stock still there")
        ok(not noteOf(after):find("丙的備註", 1, true), "revoked C: the note is gone: " .. noteOf(after))
    end))

    test("GF-009-17 5 long notes (60 characters, 5 custodians) wrap inside the window, never under 聯絡; 「還有 N 位」", done(function()
        local ns = custodian(1)
        local t = T0()
        local who = { C, E, F }
        for i, a in ipairs(who) do
            offerStock(ns, a, { [ITEM] = 10 - i }, t)
            offerNotes(ns, a, { [ITEM] = SIXTY }, t)
        end
        eq(ns.BankStock.setNote(ITEM, SIXTY), "saved", "my own long note")
        local UI = board(ns)
        local r = lineOf(UI, UI.STOCK_NAME)
        ok(r, "the 黑箱 line")
        local text = noteOf(r)
        local n = 0
        for _ in text:gmatch(SIXTY) do n = n + 1 end
        eq(n, 3, "three custodians' notes in full")
        ok(r.note._wordWrap == true, "wraps (never cut)")
        eq(r.note._fixedWidth, UI.NOTE_W, "the detail's width")
        ok(r.gfNoteH >= 6 * UI.NOTE_LINE_H, "two lines a note at least: " .. tostring(r.gfNoteH))
        -- More than STOCK_NOTES_MAX: the rest are counted (built from a row of 5).
        local places, notes = {}, {}
        for i = 1, 5 do
            local h = { name = "測試" .. i }
            places[i] = { h = h, bags = 1, bank = 0 }
            notes[i] = { h = h, s = SIXTY }
        end
        local five = UI.stockNoteText({ stock = { itemID = ITEM, places = places, notes = notes } })
        ok(five:find(string.format(UI.STOCK_NOTES_MORE, 2), 1, true), "「還有 2 位」: " .. five)
        local info = UI.stockInfoText({ stock = { itemID = ITEM, places = places } })
        ok(info:find(" 等 5 位", 1, true) and not info:find("測試4", 1, true), "保管: three named, then 等 5 位: " .. info)
        -- The note starts under the main line (聯絡 is on it) and ends inside the window.
        local K = GFTESTL_KIT
        local nr, cr = K.rectOf(r.note), K.rectOf(r.contact)
        ok(nr and cr and nr.t <= cr.b + 0.5, "the note is under 聯絡, never beside it")
        local pr = K.rectOf(UI.detailPop)
        ok(pr and nr.b >= pr.b - 0.5 and nr.r <= pr.r + 0.5, "inside the window")
        ok(UI.detailPop._h <= UI.POP_H, "the window at most POP_H: " .. tostring(UI.detailPop._h))
        local mine = lineOf(UI, UI.STOCK_OWN_NAME)
        if mine and mine:IsShown() then
            local mr = K.rectOf(mine)
            ok(mr.t <= K.rectOf(r).b + 0.5, "my line under theirs")
        else
            ok(UI.detail.more:IsShown(), "my line is reached with the wheel (「還有」 said)")
        end
        local p = UI.detailPop
        p._gfTheme = ns.Theme.FONT.button
        eq(table.concat(K.layoutProblems(p), " | "), "", "layout: nothing overlaps")
        eq(table.concat(K.fitProblems(p), " | "), "", "fit: nothing cut")
        eq(table.concat((K.hitProblems(p)), " | "), "", "mouse: 聯絡 takes its click")
    end))

    ---------------------------------------------------------------------------
    -- 申領 on the 細項 window (owner 2026-12-03): the stock page's own button
    ---------------------------------------------------------------------------

    -- GF-063-A: the stock page's row is gone; its 申領 was BankUI.setAsk on the
    -- same item. What that would say (greyed or not, the words) for the item.
    local function stockAsk(ns, b)
        local B = ns.BankUI
        local item = b and b.item
        if not item then return nil end
        local can, why = B.requestState(item)
        return { disabled = not can, tip = can and B.ASK_TIP or (B.askWhyText(why) or B.ASK_TIP) }
    end
    -- The board's button as BankUI.setAsk sets it: enabled or not, and the tooltip words.
    local function same(ns, what)
        local UI = board(ns)
        local r = lineOf(UI, UI.STOCK_NAME)
        local b = r and r.ask
        ok(b and b:IsShown(), what .. ": 申領 on the 黑箱 line")
        local s = stockAsk(ns, b)
        ok(s, what .. ": the item's 申領 state")
        if b and s then
            eq(b.disabled == true, s.disabled == true, what .. ": greyed the same")
            eq(b.tip, s.tip, what .. ": the same words")
        end
        return b, s
    end

    test("GF-009-17 6 申領 on the others' 黑箱 line (not mine) opens the stock page's form for that item; 送出 says where to follow it", done(function()
        local ns = custodian(2)
        local t = T0()
        offerStock(ns, C, { [ITEM] = 9 }, t)
        offerStock(ns, E, { [ITEM] = 3 }, t)
        local UI = board(ns)
        local theirs, mine = lineOf(UI, UI.STOCK_NAME), lineOf(UI, UI.STOCK_OWN_NAME)
        ok(theirs and mine, "both 黑箱 lines")
        ok(theirs.ask:IsShown() and theirs.ask:GetText() == "申領", "申領 on the others' line")
        ok(not theirs.ask.disabled, "may be pressed")
        eq(theirs.ask.tip, ns.BankUI.ASK_TIP, "its tooltip says what it does")
        eq(theirs.src:GetText(), "", "條件's 黑箱 word gives way to it")
        ok(not mine.ask:IsShown(), "no 申領 on my own custody")
        -- GF-063-A: 備註 on my own line takes 條件's place (as 申領 on the others').
        ok(mine.noteBtn:IsShown(), "備註 on my own custody")
        eq(mine.src:GetText(), "", "條件 gives way to it")
        -- Not on a person line.
        for _, r in ipairs(UI.detailRowList()) do
            if r:IsShown() and r ~= theirs then ok(not r.ask:IsShown(), "only the others' 黑箱 line") end
        end
        wow.click(theirs.ask)
        local f = ns.BankUI.form
        ok(f and f:IsShown(), "the stock page's own 申領 window")
        eq(f.item.itemID, ITEM, "for this item")
        local ch = f.choices[f.keeperDrop.value]
        ok(ch and ch.usable and (ch.a == C or ch.a == E), "a custodian picked (not me)")
        for _, x in ipairs(f.choices) do ok(x.a ~= A, "I am not one of the choices on the others' line") end
        ok(UI.detailPop:IsShown(), "the 細項 window stays")
        f.qty:SetText("2")
        f.purposeDrop.choose("q")
        eq(ns.BankUI.submitRequest(), "ok", "sent")
        ok(not f:IsShown(), "the form closes")
        eq(#ns.BankRequests.minelist(), 1, "one request of mine")
        ok(UI.detailPop:IsShown(), "the 細項 window still there")
        eq(UI.detail.said:GetText(), UI.ASK_DONE, "where to follow it")
        ok(UI.detail.said:IsShown() and not UI.ASK_DONE:find("→", 1, true), "shown, plain glyphs")
        ok(UI.ASK_DONE:find("「臨時黑箱」的「申領」", 1, true), "says where: 臨時黑箱's 申領")
        -- Another row: the line goes.
        UI.select(UI.state.selected)
        ok(not UI.detail.said:IsShown(), "gone when a row is chosen again")
        -- Cancel is the existing one: 我的申領's 取消.
        eq(ns.BankRequests.cancel(ns.BankRequests.minelist()[1].key), "cancelled", "取消 works as before")
    end))

    test("GF-009-17 7 greyed like the stock page, the reason in the tooltip: 10 waiting, nothing 可申領, the list not trusted; only me: no button", done(function()
        local ns = custodian(1)
        local t = T0()
        offerStock(ns, C, { [ITEM] = 20 }, t)
        local b, s = same(ns, "free")
        ok(b and not b.disabled, "free: may be pressed")
        -- 10 waiting: full.
        local R = ns.BankRequests
        for i = 1, R.MAX_OPEN do eq(R.create({ keeper = C, itemID = ITEM, qty = 1, purpose = "q" }), "ok", "request " .. i) end
        b, s = same(ns, "full")
        ok(b and b.disabled, "full: grey")
        eq(b and b.tip, string.format(ns.BankUI.ASK_WHY.full, R.MAX_OPEN), "full: the reason")
        for _, v in ipairs(R.minelist()) do R.cancel(v.key) end
        -- Nothing 可申領 (all reserved): the one function both pages ask.
        local avail = R.available
        R.available = function() return 0 end
        b, s = same(ns, "none")
        R.available = avail
        ok(b and b.disabled, "none: grey")
        eq(b and b.tip, ns.BankUI.ASK_WHY.none, "none: the reason")
        -- The list not trusted (any more): the rule says so.
        local cur = ns.Bank.current
        ns.Bank.current = function() return { state = "none" } end
        local can, why = ns.BankUI.requestState({ itemID = ITEM, places = {} })
        ns.Bank.current = cur
        ok(not can and why == "list", "list not trusted: " .. tostring(why))
        ok(ns.BankUI.askWhyText("list"):find("名單", 1, true), "said in words")
        -- Only me: the stock page greys it (自己); 調貨看板 has no button on my own line.
        local ns2 = custodian(4)
        local UI2 = board(ns2)
        eq(lineOf(UI2, UI2.STOCK_NAME), nil, "no others' line")
        local mine = lineOf(UI2, UI2.STOCK_OWN_NAME)
        ok(mine and not mine.ask:IsShown(), "no 申領 on my own line")
        -- GF-063-A: the rule (BankUI.requestState) still says 自己 for my own row.
        local myRow
        for _, r in ipairs(ns2.BankStock.rows()) do if r.itemID == ITEM then myRow = r end end
        local can2, why2 = ns2.BankUI.requestState(myRow)
        ok(not can2 and why2 == "self", "only me: 「只有你自己保管」: " .. tostring(why2))
        eq(ns2.BankUI.askWhyText(why2), ns2.BankUI.ASK_WHY.self, "the words")
    end))

    test("GF-009-17 8 layout: 申領 beside 聯絡, inside the window, nothing cut or covered (with notes, with the line after 送出)", done(function()
        local ns = custodian()
        local t = T0()
        offerStock(ns, C, { [ITEM] = 9 }, t)
        offerStock(ns, E, { [ITEM] = 3 }, t)
        offerNotes(ns, C, { [ITEM] = SIXTY }, t)
        local UI = board(ns)
        local r = lineOf(UI, UI.STOCK_NAME)
        local K = GFTESTL_KIT
        local a, c = K.rectOf(r.ask), K.rectOf(r.contact)
        ok(a.r <= c.l + 0.5, "申領 left of 聯絡")
        ok(math.abs((a.t + a.b) / 2 - (c.t + c.b) / 2) < 0.5, "on the same line")
        local fr = K.rectOf(r.fresh)
        ok(a.l >= fr.r, "right of 時效")
        local p = UI.detailPop
        p._gfTheme = ns.Theme.FONT.button
        local function check(what)
            eq(table.concat(K.layoutProblems(p), " | "), "", what .. ": layout")
            eq(table.concat(K.fitProblems(p), " | "), "", what .. ": fit")
            eq(table.concat((K.hitProblems(p)), " | "), "", what .. ": mouse")
        end
        check("notes")
        wow.click(r.ask)
        local f = ns.BankUI.form
        f.purposeDrop.choose("q")
        eq(ns.BankUI.submitRequest(), "ok", "sent")
        check("after 送出")
        local said, pr = K.rectOf(UI.detail.said), K.rectOf(p)
        ok(said.b >= pr.b - 0.5, "the line inside the window")
    end))

    test("GF-009-17 9 說明 on the 細項 window: frames for 申領 and 聯絡, inside, not overlapping", done(function()
        local ns = custodian()
        offerStock(ns, C, { [ITEM] = 9 })
        local UI = board(ns)
        local p = UI.detailPop
        ok(p.gfHelpButton, "a 「說明」 button on the window")
        local H = ns.Help
        H.rectOf = function(o) -- (no screen offline: the layout kit's positions, as gfuir does)
            local r = GFTESTL_KIT.rectOf(o)
            if not r or r.r <= r.l or r.t <= r.b then return nil end
            return r
        end
        ok(H.start(p), "help starts")
        local keys, rects = {}, {}
        for _, b in ipairs(H.active.overlay.boxes) do
            if b:IsShown() then keys[b.gfKey] = true; rects[#rects + 1] = b.gfRect end
        end
        local got = {}
        for k in pairs(keys) do got[#got + 1] = k end
        table.sort(got)
        ok(keys.supply_detail_ask and keys.supply_detail_contact, "申領 and 聯絡 framed: " .. table.concat(got, ",") .. " key=" .. tostring(p.gfHelpKey) .. " n=" .. tostring(H.active.count) .. " entries=" .. #(H.entriesFor(p)))
        ok(H.TEXT.supply_detail_ask[2]:find("取消", 1, true), "the words say 取消 is there")
        for i = 1, #rects do for j = i + 1, #rects do ok(not H.overlaps(rects[i], rects[j]), "frames apart") end end
        local pr = H.rectOf(p)
        for _, r in ipairs(rects) do ok(H.inside(r, pr), "inside the window") end
        H.stop()
    end))
end
