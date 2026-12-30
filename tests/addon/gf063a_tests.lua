-- GF-063-A (D-038, design docs/research/GF-062-A_ui-consolidation.md §3):
-- 倉庫／黑箱整併, three steps.
--   1 調貨看板 gets what 臨時黑箱's stock list had: 保管人 in 範圍's place
--     while 種類 is 黑箱 (全部保管人／只看在線的／each custodian／公會倉庫),
--     備註 on my own 黑箱 line of the 細項, why it is empty.
--   2 公會銀行 (gold and 感謝名單) is 物資調度's third page.
--   3 臨時黑箱 keeps 申領／保管人與分享設定／公會倉庫 (申領 first); its 庫存
--     list is gone, 「到調貨看板」 and old callers open 調貨看板 (種類＝黑箱).
-- Only the page and its words change: no record, message or saved key.
-- Offline only (made-up names, GUIDs and item IDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, E = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000E"
    local PEER_B = "測試乙-測試伺服器"
    local ITEM, ITEM2 = 1001, 1002

    local function roster()
        local r = wow.defaultRoster()
        local name = "測試戊-測試伺服器"
        if wow.BARE then name = wow.serverName(name, "測試伺服器") end
        r[#r + 1] = { name = name, rank = "會員", level = 30, class = "戰士",
            classToken = "WARRIOR", zone = "奧格瑪", online = true, guid = "Player-" .. E }
        return r
    end

    local G
    local function installGame()
        G = { bags = {}, slots = { [0] = 20, [1] = 12, [2] = 10, [3] = 10, [4] = 5, [5] = 8 } }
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
    end
    local function removeGame()
        C_Container, C_Item = nil, nil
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
    local function offer(ns, a, g, v, t) return ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a) end
    local function offerStock(ns, a, bags, t)
        local K = ns.BankStock
        t = t or T0()
        offer(ns, a, "KSB", (K.encodePart(bags)), t)
        return offer(ns, a, "KS", K.encodeHead({ bags = "1", tabs = {} }), t)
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
        wow.advance(70)
        wow.state.sent = {}
        ns.Bank.invalidate()
        return ns
    end
    -- Me (A) a custodian, my bags shared (mine = how many of ITEM I hold);
    -- the list: A, C (offline in the default roster), E (online).
    local function custodian(mine)
        local ns = login()
        local t = setList(ns, { { A, "bk" }, { C, "bk" }, { E, "bk" } })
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
        return UI
    end
    local function rowOf(UI, id)
        for i, d in ipairs(UI.state.items) do if d.itemID == id then return d, i end end
        return nil
    end
    local function texts(items) local out = {} for _, o in ipairs(items) do out[#out + 1] = o.text end return table.concat(out, "／") end
    local function lineOf(UI, name)
        for _, r in ipairs(UI.detailRowList()) do if r:IsShown() and r.name:GetText() == name then return r end end
        return nil
    end

    ---------------------------------------------------------------------------
    -- 第一期：調貨看板補齊黑箱庫存清單的功能
    ---------------------------------------------------------------------------

    -- GF-063-B: 保管人 is next to 存放地點 (臨時黑箱) now, and 範圍 stays.
    test("GF-063-A 1.1 存放地點＝臨時黑箱 (GF-063-B, was 種類＝黑箱): 保管人 beside it; the choices are 臨時黑箱's custodians", done(function()
        local ns = custodian(2)
        offerStock(ns, C, { [ITEM] = 9 })
        offerStock(ns, E, { [ITEM] = 3, [ITEM2] = 4 })
        local UI = board(ns)
        ok(UI.scopeDrop:IsShown() and not UI.holderDrop:IsShown(), "全部: 範圍 is shown, 保管人 is not")
        UI.setKind("stock")
        eq(UI.state.filter.place, "stock", "the old 黑箱 is 存放地點 臨時黑箱")
        ok(UI.holderDrop:IsShown() and UI.holderLabel:IsShown(), "臨時黑箱: 保管人 is shown")
        ok(UI.scopeDrop:IsShown() and UI.scopeLabel:IsShown(), "and 範圍 stays")
        local t = texts(UI.holderDrop.items)
        ok(t:find("^全部保管人／只看在線的／"), "全部 and 只看在線的 first: " .. t)
        ok(t:find("測試甲（自己）", 1, true), "me, marked: " .. t)
        ok(t:find("測試丙", 1, true) and t:find("測試戊", 1, true), "the others: " .. t)
        ok(not t:find("公會倉庫", 1, true), "公會倉庫 is a 存放地點, not a 保管人")
        eq(UI.holderDrop.value, "all", "全部保管人")
        -- Right of 存放地點 on the 刊登 row.
        eq(UI.FILTER_X.holderLabel, UI.PLACE_X.holderLabel, "the same place")
        ok(UI.PLACE_X.drop + UI.PLACE_W < UI.PLACE_X.holderLabel, "after 存放地點")
    end))

    test("GF-063-A 1.2 one custodian: only what he holds; the 黑箱 count and the 細項 are his alone", done(function()
        local ns = custodian(2)
        offerStock(ns, C, { [ITEM] = 9 })
        offerStock(ns, E, { [ITEM] = 3, [ITEM2] = 4 })
        local UI = board(ns)
        UI.setKind("stock")
        local d = rowOf(UI, ITEM)
        eq(UI.stockQty(d.item), 14, "all three: 2 + 9 + 3")
        ok(UI.setHolder(E), "E chosen")
        d = rowOf(UI, ITEM)
        ok(d, "E has ITEM")
        eq(UI.stockQty(d.item), 3, "only E's 3")
        ok(rowOf(UI, ITEM2), "and ITEM2")
        UI.setHolder(C)
        ok(rowOf(UI, ITEM) and not rowOf(UI, ITEM2), "C has only ITEM")
        eq(UI.stockQty(rowOf(UI, ITEM).item), 9, "C's 9")
        UI.setHolder(A)
        d = rowOf(UI, ITEM)
        eq(UI.stockQty(d.item), 2, "my own 2")
        ok(d.item.stockOwn and not d.item.stock, "my own line only")
        -- 細項: the line is mine alone.
        local _, i = rowOf(UI, ITEM)
        UI.select(i)
        ok(lineOf(UI, UI.STOCK_OWN_NAME) and not lineOf(UI, UI.STOCK_NAME), "only 我保管的")
        -- A custodian not chosen any more (unknown) is 全部 again.
        eq(UI.setHolder("nobody"), true, "an unknown value")
        eq(UI.state.filter.holder, "all", "is 全部")
    end))

    test("GF-063-A 1.3 只看在線的: offline custodians drop out (BankStock's rule); I count as online", done(function()
        local ns = custodian(2)
        offerStock(ns, C, { [ITEM] = 9 })          -- C is offline in the roster
        offerStock(ns, E, { [ITEM2] = 4 })
        local UI = board(ns)
        UI.setKind("stock")
        UI.setHolder("online")
        local d = rowOf(UI, ITEM)
        eq(UI.stockQty(d.item), 2, "only mine (C is offline)")
        ok(rowOf(UI, ITEM2), "E is online")
        -- The same rule as 臨時黑箱's own filter.
        local cut = ns.BankStock.filter({ online = true })
        local n = 0
        for _, r in ipairs(cut) do if r.itemID == ITEM then n = r.total end end
        eq(n, 2, "BankStock.filter agrees")
        -- 公會倉庫 is nobody to meet: not online.
        eq(UI.placePasses({ h = { guild = true, own = false, a = "~guild" }, bags = 0, bank = 5 }, "online"), false, "公會倉庫 is not online")
        eq(UI.placePasses({ h = { guild = true, a = ns.GuildStock.HOLDER_ID }, bags = 0, bank = 5 }, ns.GuildStock.HOLDER_ID), true,
            "公會倉庫 chosen")
    end))

    test("GF-063-A 1.4 範圍 and 保管人 put back to 全部 when 種類 changes; 我的刊登 and a jump clear it", done(function()
        local ns = custodian(2)
        offerStock(ns, E, { [ITEM] = 3 })
        local UI = board(ns)
        UI.setScope("need")
        UI.setKind("stock")
        eq(UI.state.filter.scope, "need", "GF-063-B: 範圍 stays (保管人 has a place of its own)")
        UI.setScope("all")
        UI.setHolder(E)
        UI.setKind("all")
        eq(UI.state.filter.holder, "all", "leaving 黑箱 puts 保管人 back")
        eq(UI.holderFilter(), nil, "no cut")
        eq(UI.stockQty(rowOf(UI, ITEM).item), 5, "every custodian again")
        UI.setKind("stock"); UI.setHolder(E)
        UI.showTab("mine")
        -- GF-063-B: 存放地點 and 保管人 wait for 調貨看板 (as 範圍 does); no cut on 我的刊登.
        eq(UI.holderFilter(), nil, "我的刊登: no 保管人 cut")
        UI.showTab("guild"); UI.setKind("stock"); UI.setHolder(E)
        UI.setTab("need")
        eq(UI.state.filter.holder, "all", "a jump clears it")
    end))

    test("GF-063-A 1.5 備註 on my own 黑箱 line: written through BankStock, seen on the board; not on the others' line", done(function()
        local ns = custodian(2)
        offerStock(ns, E, { [ITEM] = 3 })
        local UI = board(ns)
        local _, i = rowOf(UI, ITEM)
        UI.select(i)
        local mine, theirs = lineOf(UI, UI.STOCK_OWN_NAME), lineOf(UI, UI.STOCK_NAME)
        ok(mine and theirs, "two lines")
        ok(mine.noteBtn:IsShown(), "備註 on mine")
        ok(not theirs.noteBtn:IsShown(), "not on the others'")
        ok(theirs.ask:IsShown(), "theirs keeps 申領")
        ok(not mine.ask:IsShown(), "no 申領 on mine")
        eq(wow.click(mine.noteBtn), "onclick", "pressed")
        local f = UI.stockNote
        ok(f and f:IsShown(), "the small window")
        eq(f.itemID, ITEM, "for the item")
        ok(f.hint:GetText():find("0/", 1, true), "the count: " .. f.hint:GetText())
        f.box:SetText("一把 35S 入基金")
        eq(UI.saveStockNote(), "saved", "saved")
        ok(not f:IsShown(), "closed")
        eq(ns.BankStock.myNote(ITEM), "一把 35S 入基金", "BankStock has it")
        _, i = rowOf(UI, ITEM); UI.select(i)
        mine = lineOf(UI, UI.STOCK_OWN_NAME)
        ok(mine.note:GetText():find("一把 35S 入基金", 1, true), "under my line: " .. tostring(mine.note:GetText()))
        -- Too long: told, kept open.
        UI.openStockNote(mine.noteBtn.entry)
        f.box:SetText(string.rep("長", ns.BankStock.NOTE_MAX + 1))
        eq(UI.saveStockNote(), "too-long", "too long")
        ok(f:IsShown(), "still open")
        ok(f.hint:GetText():find(tostring(ns.BankStock.NOTE_MAX), 1, true), "says the limit")
        -- 清除.
        eq(UI.saveStockNote(""), "cleared", "cleared")
        eq(ns.BankStock.myNote(ITEM), "", "gone")
        -- The page going away takes the window with it.
        UI.openStockNote(mine.noteBtn.entry)
        ns.Framework.open("roster")
        ok(not f:IsShown(), "closed with the page")
    end))

    test("GF-063-A 1.6 no 備註 for somebody who may not write notes (not a custodian)", done(function()
        local ns = login()
        setList(ns, { { C, "bk" }, { E, "bk" } })
        offerStock(ns, E, { [ITEM] = 3 })
        local UI = board(ns)
        local _, i = rowOf(UI, ITEM)
        UI.select(i)
        local theirs = lineOf(UI, UI.STOCK_NAME)
        ok(theirs and not theirs.noteBtn:IsShown(), "no 備註")
        eq(UI.openStockNote(theirs.noteBtn.entry), nil, "cannot open it")
        eq(UI.stockNoteShown({ own = true, stock = { places = {} } }), false, "not a custodian: never")
    end))

    test("GF-063-A 1.7 種類＝黑箱 and empty: why, in 臨時黑箱's words (no list, nobody shares, no custodian)", done(function()
        local ns = login()
        local UI = board(ns)
        UI.setKind("stock")
        local key, t1 = UI.stockEmpty()
        eq(key, "list", "no list yet")
        eq(t1, ns.BankUI.STOCK_EMPTY.list[1], "還沒有保管人名單")
        setList(ns, { { C, "bk" }, { E, "bk" } })
        UI.refresh()
        key, t1 = UI.stockEmpty()
        eq(key, "none", "custodians, nobody shares")
        eq(t1, ns.BankUI.STOCK_EMPTY.none[1], "保管人還沒分享庫存")
        -- Something in stock but filtered away: the usual words.
        offerStock(ns, E, { [ITEM] = 3 })
        UI.refresh()
        eq(UI.stockEmpty(), nil, "there is stock")
        UI.setHolder(C)
        eq(#UI.state.items, 0, "C holds nothing")
        eq(UI.stockEmpty(), nil, "filtered away: not a reason")
        -- Not 黑箱: never.
        UI.setKind("need")
        eq(UI.stockEmpty(), nil, "徵求")
    end))

    test("GF-063-A 1.8 the three themes: 保管人's tip and the 存放地點 choice follow the theme's 黑箱 name", done(function()
        local ns = login()
        local UI = ns.SupplyUI
        for id, short in pairs({ greenfang = "黑箱", hearth = "庫房", neutral = "倉庫" }) do
            ns.Themes.choose(id)
            ok(UI.HOLDER_TIP:find("存放地點選臨時" .. short .. "時", 1, true), id .. ": " .. UI.HOLDER_TIP)
            local kind
            for _, it in ipairs(UI.PLACE_ITEMS) do if it.value == "stock" then kind = it.text end end
            eq(kind, "臨時" .. short, id .. ": 存放地點") -- GF-063-B (was a 種類 choice)
            ok(ns.Themes.tr(ns.Help.TEXT.supply_detail_note[2]):find(ns.Themes.tr("臨時黑箱"), 1, true), id .. ": 說明")
        end
        ns.Themes.choose("auto")
    end))

    ---------------------------------------------------------------------------
    -- 第二期：公會銀行（金幣＋感謝名單）獨立成「物資調度」第三頁
    ---------------------------------------------------------------------------

    test("GF-063-A 2.1 物資調度 has three pages in order 調貨所, 臨時黑箱, 公會銀行 (every theme); no new left entry", done(function()
        local ns = login()
        local F = ns.Framework
        local want = { greenfang = "綠皮調貨所|臨時黑箱|公會銀行", hearth = "旅店交換櫃台|臨時庫房|公會銀行", neutral = "調貨所|臨時倉庫|公會銀行" }
        for id, w in pairs(want) do
            ns.Themes.choose(id)
            local names = {}
            for _, d in ipairs(F.pagesOf("logistics")) do names[#names + 1] = F.pageTitle(d) end
            eq(table.concat(names, "|"), w, id)
        end
        ns.Themes.choose("auto")
        eq(F.entryOf(F.get("guildbank")), "logistics", "under 物資調度")
        for _, e in ipairs(F.ENTRIES) do ok(e ~= "guildbank", "not an entry of its own") end
        -- Two views on its own tab row; none of them on 臨時黑箱 any more.
        F.open("guildbank")
        local G = ns.GuildBankUI
        local keys = {}
        for _, b in ipairs(G.pg.strip.buttons) do if b:IsShown() then keys[#keys + 1] = b.key .. "=" .. b:GetText() end end
        eq(table.concat(keys, ","), "guildbank=存款與紀錄,guildthanks=感謝名單", "存款與紀錄, 感謝名單")
        eq(G.currentView(), "guildbank", "存款與紀錄 first")
        F.open("bank")
        for _, b in ipairs(ns.BankUI.controls.views.buttons) do
            ok(b.key ~= "guildbank" and b.key ~= "guildthanks", "not on 臨時黑箱: " .. tostring(b.key))
        end
        eq(ns.BankUI.viewDef("guildbank"), nil, "no such view of 臨時黑箱")
        eq(ns.BankUI.viewDef("guildthanks"), nil, "nor 感謝名單")
    end))

    test("GF-063-A 2.2 old notices and old callers (page bank, tab guildbank / guildthanks) land on the new page", done(function()
        local ns = login()
        local N, F, G = ns.Notify, ns.Framework, ns.GuildBankUI
        F.open("supply")
        eq(N.go({ page = "bank", tab = "guildbank", id = "2026-12" }), "focused", "an old 清除提醒")
        eq(F.current(), "guildbank", "the page 公會銀行")
        eq(G.currentView(), "guildbank", "存款與紀錄")
        F.open("supply")
        eq(N.go({ page = "bank", tab = "guildthanks", id = "thanks" }), "focused", "an old 感謝名單 notice")
        eq(F.current(), "guildbank", "the page 公會銀行")
        eq(G.currentView(), "guildthanks", "感謝名單")
        -- An old caller of 臨時黑箱's tab.
        F.open("bank")
        ok(ns.BankUI.setView("guildbank"), "BankUI.setView(guildbank)")
        eq(F.current(), "guildbank", "goes to the new page")
        eq(G.currentView(), "guildbank", "on 存款與紀錄")
        -- 臨時黑箱's own tabs still work from a notice.
        eq(N.go({ page = "bank", tab = "requests", id = "x" }), "focused", "申領")
        eq(F.current(), "bank", "臨時黑箱")
        eq(ns.BankUI.controls.view, "requests", "on 申領")
        -- New notices point at the page itself.
        eq(N.go({ page = "guildbank", tab = "guildthanks", id = "thanks" }), "focused", "a new one")
        eq(G.currentView(), "guildthanks", "感謝名單")
        eq(N.go({ page = "guildbank" }), "page", "a folded notice (no tab): the page")
        -- Going back to a version without the page (revert): a notice for an
        -- unknown page opens nothing and breaks nothing (Notify.go's rule).
        eq(N.go({ page = "nosuchpage", tab = "guildbank", id = "x" }), "none", "an unknown page: nothing")
    end))

    test("GF-063-A 2.3 the page remembers where it was; no guild: one sentence; nothing new is saved", done(function()
        local ns = login()
        local F, G = ns.Framework, ns.GuildBankUI
        F.open("guildbank")
        G.setView("guildthanks")
        F.open("supply"); F.open("guildbank")
        eq(G.currentView(), "guildthanks", "the view kept this session")
        eq(ns.settings().lastModule, "guildbank", "the page id (the same key as every page)")
        local db = wow.logout().GreenFangToolkitDB
        local function keys(t) local out = {} for k in pairs(t or {}) do out[#out + 1] = tostring(k) end table.sort(out) return table.concat(out, ",") end
        ok(not keys(db.settings.modules):find("guildbank", 1, true), "no module settings of its own: " .. keys(db.settings.modules))
        -- Without a guild: closed, the guild bank's sentence.
        wow.reset({ inGuild = false })
        installGame()
        local ns2 = wow.loadAddon(ADDON_DIR)
        wow.fire("PLAYER_LOGIN"); wow.fire("PLAYER_ENTERING_WORLD"); wow.advance(5)
        eq(ns2.Framework.closedText(ns2.Framework.get("guildbank")), ns2.NO_GUILD_TEXT.guildBank, "no guild: the sentence")
    end))

    ---------------------------------------------------------------------------
    -- 第三期：臨時黑箱拿掉庫存清單（存貨只在調貨看板）
    ---------------------------------------------------------------------------

    test("GF-063-A 3.1 臨時黑箱: 申領 first, then 保管人與分享設定 and 公會倉庫; no 庫存 page", done(function()
        local ns = custodian(2)
        ns.Framework.open("bank")
        local UI, c = ns.BankUI, ns.BankUI.controls
        eq(c.view, "requests", "申領 first")
        local names, keys = {}, {}
        for _, b in ipairs(c.views.buttons) do
            if b:IsShown() then names[#names + 1] = b:GetText(); keys[#keys + 1] = b.key end
        end
        eq(table.concat(names, "|"), "申領|保管人與分享設定|公會倉庫", "three buttons")
        eq(table.concat(keys, ","), "requests,setup,guildstock", "their keys")
        eq(c.stockView, nil, "no stock view"); eq(c.stockRows, nil, "no stock rows")
        eq(UI.drawStock, nil, "nothing draws a stock list"); eq(UI.setFilter, nil, "no stock filters")
        eq(ns.GuildStockUI.c and ns.GuildStockUI.c.back, nil, "公會倉庫 has no 回庫存")
        -- 公產範圍 and sharing stay on 保管人與分享設定.
        UI.setView("setup")
        ok(c.share:IsShown() and c.scope.bags[1]:IsShown(), "sharing and its scope there")
    end))

    test("GF-063-A 3.2 「到調貨看板」 and the old 庫存 tab open 調貨看板 with 存放地點＝臨時黑箱", done(function()
        local ns = custodian(2)
        offerStock(ns, E, { [ITEM] = 3 })
        ns.Framework.open("bank")
        local UI, c = ns.BankUI, ns.BankUI.controls
        ok(c.toBoard:IsShown() and c.boardHint:IsShown(), "the button and its line on 申領")
        eq(c.boardHint:GetText(), UI.BOARD_HINT, "the line")
        eq(wow.click(c.toBoard), "onclick", "pressed")
        local S = ns.SupplyUI
        eq(ns.Framework.current(), "supply", "調貨看板")
        eq(S.state.tab, "guild", "公會看板")
        eq(S.state.filter.place, "stock", "存放地點＝臨時黑箱") -- GF-063-B (was 種類＝黑箱)
        ok(rowOf(S, ITEM), "the stock is there")
        -- The old key.
        ns.Framework.open("bank")
        UI.setView("setup")
        eq(UI.MOVED.stock, "supply", "庫存 moved")
        ok(UI.setView("stock"), "an old caller")
        eq(ns.Framework.current(), "supply", "調貨看板 again")
        eq(S.state.filter.place, "stock", "存放地點＝臨時黑箱 again")
        -- A notice for the 庫存 tab (no version sends one; an old one would).
        ns.Framework.open("roster")
        ns.Notify.go({ page = "bank", tab = "stock", id = "x" })
        eq(ns.Framework.current(), "supply", "a notice for 庫存 lands on 調貨看板")
        -- Back on 臨時黑箱: 申領, not a page that is gone.
        ns.Framework.open("bank")
        ok(c.view == "requests" or c.view == "setup", "a page that exists: " .. tostring(c.view))
    end))

    test("GF-063-A 3.3 the three themes: the 申領 line, the empty 我的申領 and 流程 say the theme's 黑箱 name", done(function()
        local ns = login()
        local UI = ns.BankUI
        for id, short in pairs({ greenfang = "黑箱", hearth = "庫房", neutral = "倉庫" }) do
            ns.Themes.choose(id)
            -- GF-063-B: 存放地點選臨時黑箱 (was 種類選「黑箱」).
            ok(UI.BOARD_HINT:find("存放地點選臨時" .. short, 1, true), id .. ": " .. UI.BOARD_HINT)
            ok(UI.REQ_EMPTY.mine[2]:find("「臨時" .. short .. "」", 1, true), id .. ": " .. UI.REQ_EMPTY.mine[2])
            ok(ns.GuildStockUI.INTRO:find("存放地點選公會倉庫", 1, true), id .. ": " .. ns.GuildStockUI.INTRO)
            ok(ns.Themes.tr(ns.Help.TEXT.bank_toboard[2]):find(ns.Themes.tr("臨時黑箱"), 1, true), id .. ": 說明 (臨時黑箱 in full, GF-UI-S)")
        end
        ns.Themes.choose("auto")
    end))

    test("GF-063-A 3.4 說明 and 流程 no longer send anybody to a 庫存 list", done(function()
        local ns = login()
        for k, v in pairs(ns.Help.TEXT) do
            local all = table.concat(v, " ")
            ok(not all:find("「庫存」", 1, true) and not all:find("庫存清單", 1, true) and not all:find("庫存分頁", 1, true), k .. ": " .. all)
        end
        local f = assert(io.open(ADDON_DIR .. "/FlowText.lua", "r"))
        local src = f:read("*a"); f:close()
        ok(src:find("會友在調貨看板選臨時黑箱，按「申領」", 1, true), "流程: the board (GF-063-B: the 存放地點 choice)")
        ok(not src:find("「庫存」", 1, true), "流程: no 「庫存」")
    end))
end
