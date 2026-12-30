-- GF-063-B (owner 0.16.74: 「調貨所應該要可以篩選出在黑庫還是公倉等等的存放地點
-- 才對」; 公會倉庫 was the last 保管人 choice, shown only after 種類＝黑箱):
--   1 存放地點, always there on 調貨看板: 全部／臨時黑箱／公會倉庫／會友手上
--     (the theme's names); 保管人 beside it only while it is 臨時黑箱.
--   2 種類 is 全部／徵求／有貨 (我的刊登: 全部／徵求／供應): a place sets 有貨,
--     全部 or 徵求 puts the place back to 全部; never two choices that fight.
--   3 a row says where the goods are: 會友手上, 臨時黑箱 and 公會倉庫 are a
--     column each (an item in two places has a number in both).
--   4 清除篩選 and every jump clear it; old callers (setKind "stock" /
--     "offer", 保管人＝公會倉庫, 到調貨看板) still land on the same rows.
-- Only the page and its words change: no record, message or saved key.
-- Offline only (made-up names, GUIDs and item IDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, E = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000E"
    local PEER_B = "測試乙-測試伺服器"
    -- BOXED: my 臨時黑箱 only; VAULTED: 公會倉庫 only; BOTH: both; OFFERED: B's
    -- 供應 listing; WANTED: B's 徵求 listing.
    local BOXED, VAULTED, BOTH, OFFERED, WANTED = 6301, 6302, 6303, 6304, 6305

    local function roster()
        local r = wow.defaultRoster()
        local name = "測試戊-測試伺服器"
        if wow.BARE then name = wow.serverName(name, "測試伺服器") end
        r[#r + 1] = { name = name, rank = "會員", level = 30, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-" .. E }
        return r
    end

    local G
    local function installGame()
        G = { bags = {} }
        C_QuestLog = { IsQuestFlaggedCompleted = function() return false end, IsOnQuest = function() return false end }
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 20 or 0 end,
            GetContainerItemInfo = function(bag, slot)
                local it = bag == 0 and G.bags[slot]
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
            GetItemInfoInstant = function(id) return id, "類別", "子類別", "", 134939, 7, 0 end,
            IsItemDataCachedByID = function() return true end,
        }
        GetItemInfo = function(id)
            local n = "物品" .. id
            return n, "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. n .. "]|h|r", 1, 1, 1, "", "", 20, "", 134939, 0, 7, 0, 0
        end
    end
    local function removeGame()
        C_QuestLog, C_Container, C_Item, GetItemInfo = nil, nil, nil, nil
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
        for _, e in ipairs(entries) do d.entries[#d.entries + 1] = { a = e[1], kinds = e[2], enabled = true, epoch = epoch } end
        return assert(ns.Bank.encode(d))
    end
    local function offer(ns, a, g, v, t) return ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a) end
    local function offerStock(ns, a, bags, t)
        local K = ns.BankStock
        t = t or T0()
        offer(ns, a, "KSB", (K.encodePart(bags)), t)
        return offer(ns, a, "KS", K.encodeHead({ bags = "1", tabs = {} }), t)
    end
    local function peerListings(ns, rows)
        local t = T0() - 60
        local out = {}
        for i, l in ipairs(rows) do
            out[i] = { id = i, direction = l[1], category = "other", itemID = l[2], quantity = l[3] or 1, createdAt = t,
                expiresAt = t + 86400, rev = 1, note = "" }
        end
        from(ns, vMsg(ns, B, "L", t, ns.SupplyListings.encode(out)))
    end

    local function login()
        wow.reset({ roster = roster() })
        installGame()
        local ns = wow.loadAddon(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        ns.Supply.resetSession(); ns.SupplyListings.resetSession()
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(70)
        wow.state.sent = {}
        ns.Bank.invalidate()
        return ns
    end
    -- The whole picture: custodians A (me, BOXED 5 and BOTH 2), C (offline)
    -- and E (online, BOTH 3); 公會倉庫 has VAULTED 4 and BOTH 6; B offers
    -- OFFERED and asks for WANTED.
    local function world()
        local ns = login()
        local t = T0()
        from(ns, vMsg(ns, B, "K", t, list(ns, t, { { A, "bk" }, { C, "bk" }, { E, "bk" } })))
        ns.Bank.setScope("bags", 0, true)
        ns.BankStock.setConsent(true)
        G.bags[1] = { BOXED, 5 }; G.bags[2] = { BOTH, 2 }
        wow.fire("BAG_UPDATE_DELAYED"); wow.advance(0.01)
        offerStock(ns, E, { [BOTH] = 3 })
        offer(ns, B, "KG1", ns.GuildStock.encode({ tabs = 2, t = T0(), n = { [VAULTED] = 4, [BOTH] = 6 }, more = 0 }))
        ns.Supply.setManual(true)
        peerListings(ns, { { "offer", OFFERED, 2 }, { "need", WANTED, 1 } })
        wow.advance(5)
        ns.BankStock.invalidate()
        ns.Framework.open("supply")
        local UI = ns.SupplyUI
        UI.setTab("guild")
        UI.refresh()
        return ns, UI
    end
    local function ids(UI)
        local t, n = {}, 0
        for _, d in ipairs(UI.state.items) do t[d.itemID] = true; n = n + 1 end
        return t, n
    end
    local function rowOf(UI, id)
        for i, d in ipairs(UI.state.items) do if d.itemID == id then return d, i end end
        return nil
    end
    local function texts(items) local out = {} for _, o in ipairs(items) do out[#out + 1] = o.text end return table.concat(out, "／") end
    local function shownLines(UI)
        local out = {}
        for _, r in ipairs(UI.detailRowList()) do if r:IsShown() then out[#out + 1] = r.name:GetText() end end
        return table.concat(out, "／")
    end

    ---------------------------------------------------------------------------
    -- 1. 存放地點 is always there
    ---------------------------------------------------------------------------

    test("GF-063-B 1 存放地點 on 調貨看板 at once (種類 全部): 全部／臨時黑箱／公會倉庫／會友手上; 保管人 only with 臨時黑箱", done(function()
        local ns, UI = world()
        ok(UI.placeDrop:IsShown() and UI.placeLabel:IsShown(), "shown with 種類 全部")
        eq(UI.placeLabel:GetText(), "存放地點", "its name")
        eq(texts(UI.placeDrop.items), "全部／臨時黑箱／公會倉庫／會友手上", "the choices")
        eq(UI.placeDrop.value, "all", "全部")
        eq(texts(UI.kindDrop.items), "全部／徵求／有貨", "種類 has no place in it any more")
        ok(not UI.holderDrop:IsShown(), "no 保管人 yet")
        ok(UI.scopeDrop:IsShown(), "範圍 is there")
        UI.placeDrop.choose("stock")
        ok(UI.holderDrop:IsShown() and UI.holderLabel:IsShown(), "臨時黑箱: 保管人 beside it")
        ok(UI.scopeDrop:IsShown(), "and 範圍 stays")
        local h = texts(UI.holderDrop.items)
        ok(h:find("^全部保管人／只看在線的／"), h)
        ok(not h:find("公會倉庫", 1, true), "公會倉庫 is not a 保管人: " .. h)
        UI.placeDrop.choose("vault")
        ok(not UI.holderDrop:IsShown(), "公會倉庫: no 保管人")
        -- 我的刊登: my listings are all mine; no 存放地點, 種類 says 供應.
        UI.showTab("mine")
        ok(not UI.placeDrop:IsShown() and not UI.placeLabel:IsShown() and not UI.holderDrop:IsShown(), "我的刊登: none")
        eq(texts(UI.kindDrop.items), "全部／徵求／供應", "我的刊登's 種類")
        UI.showTab("guild")
        ok(UI.placeDrop:IsShown(), "back")
        eq(UI.state.filter.place, "vault", "the choice kept for 調貨看板")
    end))

    test("GF-063-B 1b where it sits: the 刊登 row, after the cross-guild bar or its hint, inside the page", done(function()
        local ns, UI = world()
        local PX = UI.PLACE_X

        if UI.xgOffHint then
            ok(UI.XG_BAR_X + UI.xgOffHint:GetWidth() < PX.label, "after the hint: " .. (UI.XG_BAR_X + UI.xgOffHint:GetWidth()))
        end
        ok(PX.label + ns.labelWidth("存放地點") + 4 <= PX.drop, "the label fits")
        ok(PX.drop + UI.PLACE_W + 8 <= PX.holderLabel, "the choice ends before 保管人")
        ok(PX.holderLabel + ns.labelWidth("保管人") + 4 <= PX.holder, "保管人's label fits")
        ok(PX.holder + UI.HOLDER_W <= UI.SWITCH_RIGHT, "inside the page")
        ok(UI.HINT_X + UI.HINT_W <= UI.SWITCH_RIGHT, "under 個人設定's line (BAR_Y), not on it")
        ok(UI.BAR_Y ~= UI.TOOL_Y, "another row")
        -- Every choice's words fit the box (the theme's longest).
        for _, id in ipairs({ "greenfang", "hearth", "neutral" }) do
            ns.Themes.choose(id)
            for _, it in ipairs(UI.PLACE_ITEMS) do
                ok(ns.labelWidth(it.text) + 24 <= UI.PLACE_W, id .. ": " .. it.text .. " fits")
            end
        end
        ns.Themes.choose("auto")
    end))

    ---------------------------------------------------------------------------
    -- 2. 種類 and 存放地點 never fight
    ---------------------------------------------------------------------------

    test("GF-063-B 2 each place lists what is there; 有貨 = all of them; 徵求 = the asked-for", done(function()
        local ns, UI = world()
        local all, n = ids(UI)
        ok(all[BOXED] and all[VAULTED] and all[BOTH] and all[OFFERED] and all[WANTED], "全部 (" .. n .. ")")
        UI.setPlace("stock")
        local k = ids(UI)
        ok(k[BOXED] and k[BOTH] and not k[VAULTED] and not k[OFFERED] and not k[WANTED], "臨時黑箱")
        UI.setPlace("vault")
        k = ids(UI)
        ok(k[VAULTED] and k[BOTH] and not k[BOXED] and not k[OFFERED], "公會倉庫")
        UI.setPlace("member")
        k = ids(UI)
        ok(k[OFFERED] and not k[BOXED] and not k[VAULTED] and not k[BOTH] and not k[WANTED], "會友手上")
        UI.setPlace("all")
        eq(UI.state.filter.kind, "have", "全部 keeps 種類")
        k = ids(UI)
        ok(k[BOXED] and k[VAULTED] and k[BOTH] and k[OFFERED] and not k[WANTED], "有貨")
        UI.setKind("need")
        k = ids(UI)
        ok(k[WANTED] and not k[OFFERED] and not k[BOXED], "徵求")
    end))

    test("GF-063-B 2b a place sets 種類 to 有貨; 全部 or 徵求 puts the place back; the drop-downs follow", done(function()
        local ns, UI = world()
        UI.placeDrop.choose("vault")
        eq(UI.state.filter.kind, "have", "有貨"); eq(UI.kindDrop.value, "have", "shown")
        UI.kindDrop.choose("need")
        eq(UI.state.filter.place, "all", "徵求: 存放地點 全部"); eq(UI.placeDrop.value, "all", "shown")
        UI.placeDrop.choose("stock")
        eq(UI.state.filter.kind, "have", "徵求 → 有貨 when a place is chosen")
        UI.kindDrop.choose("have")
        eq(UI.state.filter.place, "stock", "有貨 again keeps the place")
        UI.kindDrop.choose("all")
        eq(UI.state.filter.place, "all", "全部 puts it back")
        -- 範圍 is not touched by either.
        UI.setScope("need")
        UI.setPlace("stock")
        eq(UI.state.filter.scope, "need", "範圍 stays")
        UI.setKind("bogus")
        eq(UI.state.filter.kind, "all", "unknown = 全部"); eq(UI.state.filter.place, "all", "and its place")
        UI.setPlace("bogus")
        eq(UI.state.filter.place, "all", "an unknown place = 全部")
    end))

    test("GF-063-B 2c 我的刊登: 有貨 reads 供應 (my 供應 listings); the board's place waits", done(function()
        local ns, UI = world()
        local L = ns.SupplyListings
        ok(L.create({ direction = "need", itemID = 6390, quantity = 1, days = 14, note = "" }), "my need")
        ok(L.create({ direction = "offer", itemID = 6391, quantity = 1, days = 14, note = "" }), "my offer")
        UI.setPlace("vault")
        UI.showTab("mine")
        local k, n = ids(UI)
        ok(k[6391] and not k[6390], "有貨 = 供應 (" .. n .. ")")
        UI.setKind("need")
        k = ids(UI)
        ok(k[6390] and not k[6391], "徵求")
        UI.setKind("offer")
        eq(UI.state.filter.kind, "have", "the old value is 供應")
        UI.showTab("guild")
        eq(UI.state.filter.place, "all", "徵求 on 我的刊登 put the place back")
    end))

    ---------------------------------------------------------------------------
    -- 3. A row says where
    ---------------------------------------------------------------------------

    test("GF-063-B 3 columns 會友手上／臨時黑箱／公會倉庫: a number in each place it is; the theme's names", done(function()
        local ns, UI = world()
        local H = UI.HEADINGS_WIDE.guild
        eq(table.concat(H, "／"), "物品／徵求／會友手上／臨時黑箱／公會倉庫／可申領／在線／時效／刊登人／交易條件", "the header")
        local both = rowOf(UI, BOTH)
        eq(both.cells[3], "5 個", "臨時黑箱: 2 + 3"); eq(both.cells[4], "6 個", "公會倉庫 6")
        eq(both.cells[2], "", "nobody offers it")
        local boxed = rowOf(UI, BOXED)
        eq(boxed.cells[3], "5 個", "mine"); eq(boxed.cells[4], "", "not in 公會倉庫")
        local vaulted = rowOf(UI, VAULTED)
        eq(vaulted.cells[3], "", "no custodian"); eq(vaulted.cells[4], "4 個", "公會倉庫")
        eq(vaulted.cells[5], "", "nothing to ask for"); eq(vaulted.cells[6], "自取", "go and take it")
        local offered = rowOf(UI, OFFERED)
        eq(offered.cells[2], "1 位", "會友手上: B"); eq(offered.cells[3] .. offered.cells[4], "", "no stock")
        -- The page shows them: header and row cells in their columns.
        local hd = UI.header.cells
        eq(hd[4]:GetText(), "臨時黑箱", "drawn"); eq(hd[5]:GetText(), "公會倉庫", "drawn")
        local _, i = rowOf(UI, BOTH)
        UI.state.offset = math.max(0, i - 1); UI.drawList()
        local r
        for _, x in ipairs(UI.rows()) do if x.index == i and x:IsShown() then r = x end end
        ok(r, "the row is drawn")
        eq(r.cells[4]:GetText(), "5 個", "on screen"); eq(r.cells[5]:GetText(), "6 個", "on screen")
        -- Columns do not run into each other.
        local spec = UI.COLS_WIDE.guild
        for c = 2, #spec do ok(spec[c - 1].x + spec[c - 1].w <= spec[c].x, spec[c - 1].key .. " before " .. spec[c].key) end
        ok(spec[#spec].x + spec[#spec].w <= spec.baseW, "inside the list")
        for c = 1, 5 do
            local name = H[c + 1]
            ok(ns.labelWidth(name) <= spec[c].w + 4, name .. " fits its column")
        end
        -- Themes: the 臨時黑箱 column's name.
        for id, bank in pairs({ greenfang = "臨時黑箱", hearth = "臨時庫房", neutral = "臨時倉庫" }) do
            ns.Themes.choose(id)
            eq(UI.HEADINGS_WIDE.guild[4], bank, id)
            eq(UI.HEADINGS_WIDE.guild[5], "公會倉庫", id .. ": 公會倉庫 is the game's")
        end
        ns.Themes.choose("auto")
    end))

    test("GF-063-B 3b the 細項 follows the place: 公會倉庫 alone, 臨時黑箱 alone, or both", done(function()
        local ns, UI = world()
        local _, i = rowOf(UI, BOTH)
        UI.select(i)
        local t = shownLines(UI)
        ok(t:find(UI.VAULT_NAME, 1, true) and t:find(UI.STOCK_NAME, 1, true), "全部: both: " .. t)
        UI.setPlace("vault")
        _, i = rowOf(UI, BOTH); UI.select(i)
        t = shownLines(UI)
        ok(t:find(UI.VAULT_NAME, 1, true) and not t:find(UI.STOCK_NAME, 1, true), "公會倉庫 alone: " .. t)
        UI.setPlace("stock")
        _, i = rowOf(UI, BOTH); UI.select(i)
        t = shownLines(UI)
        ok(t:find(UI.STOCK_NAME, 1, true) and not t:find(UI.VAULT_NAME, 1, true), "臨時黑箱 alone: " .. t)
    end))

    ---------------------------------------------------------------------------
    -- 4. 保管人, 清除篩選, old callers
    ---------------------------------------------------------------------------

    test("GF-063-B 4 保管人 under 臨時黑箱: one custodian, 只看在線的; the old 公會倉庫 choice is the place", done(function()
        local ns, UI = world()
        UI.setPlace("stock")
        ok(UI.setHolder(E), "E")
        local k = ids(UI)
        ok(k[BOTH] and not k[BOXED], "E holds only BOTH")
        eq(rowOf(UI, BOTH).cells[3], "3 個", "E's 3")
        UI.setPlace("vault")
        eq(UI.state.filter.holder, "all", "leaving 臨時黑箱 puts 保管人 back")
        eq(rowOf(UI, BOTH).cells[3], "5 個", "every custodian again")
        -- 保管人 chosen while another place is in force: 臨時黑箱 comes with it.
        UI.setHolder("online")
        eq(UI.state.filter.place, "stock", "臨時黑箱"); eq(UI.state.filter.holder, "online", "只看在線的")
        -- The old 保管人＝公會倉庫 (GF-063-A) is 存放地點 公會倉庫.
        UI.setHolder(ns.GuildStock.HOLDER_ID)
        eq(UI.state.filter.place, "vault", "公會倉庫"); eq(UI.state.filter.holder, "all", "no 保管人")
        k = ids(UI)
        ok(k[VAULTED] and k[BOTH] and not k[BOXED], "its rows")
    end))

    test("GF-063-B 4b 清除篩選 and every jump clear 存放地點 and 保管人; it counts as a filter", done(function()
        local ns, UI = world()
        eq(UI.filtersOn(), false, "nothing on")
        UI.setPlace("vault")
        eq(UI.filtersOn(), true, "存放地點 counts")
        UI.setSearch("物品" .. BOXED)
        eq(#UI.state.items, 0, "BOXED is not in 公會倉庫")
        ok(UI.emptyClear:IsShown(), "清除篩選 is offered")
        eq(wow.click(UI.emptyClear), "onclick", "pressed")
        eq(UI.state.filter.place, "all", "存放地點 全部"); eq(UI.state.filter.kind, "all", "種類 全部")
        eq(UI.placeDrop.value, "all", "shown")
        ok(rowOf(UI, BOXED), "back")
        UI.setPlace("stock"); UI.setHolder(E)
        UI.setTab("need")
        eq(UI.state.filter.place, "all", "a jump clears it"); eq(UI.state.filter.holder, "all", "and 保管人")
        eq(UI.holderFilter(), nil, "no cut")
        UI.setPlace("member")
        UI.setTab("guild")
        eq(UI.state.filter.place, "all", "the 調貨看板 jump too")
    end))

    test("GF-063-B 4c old callers: setKind 黑箱 / 供應, 到調貨看板 and 臨時黑箱's old 庫存 key", done(function()
        local ns, UI = world()
        UI.setKind("stock")
        eq(UI.state.filter.kind, "have", "有貨"); eq(UI.state.filter.place, "stock", "臨時黑箱")
        local k = ids(UI)
        ok(k[BOXED] and k[BOTH] and not k[VAULTED], "the old 黑箱 rows, the custodians'")
        UI.setKind("offer")
        eq(UI.state.filter.place, "member", "會友手上")
        k = ids(UI)
        ok(k[OFFERED] and not k[BOXED], "the old 供應 rows")
        -- 臨時黑箱's 「到調貨看板」.
        ns.Framework.open("bank")
        eq(wow.click(ns.BankUI.controls.toBoard), "onclick", "pressed")
        eq(ns.Framework.current(), "supply", "調貨看板")
        eq(UI.state.filter.place, "stock", "臨時黑箱"); eq(UI.placeDrop.value, "stock", "shown")
        ok(ns.BankUI.BOARD_HINT:find("存放地點", 1, true), "its line says where: " .. ns.BankUI.BOARD_HINT)
        -- An old notice with tab "offer" is 範圍 我可能有多的, as before.
        UI.setTab("offer")
        eq(UI.state.filter.scope, "offer", "範圍"); eq(UI.state.filter.place, "all", "存放地點 全部")
    end))

    test("GF-063-B 5 說明 and the words say 存放地點 (every theme); nothing sent", done(function()
        local ns, UI = world()
        local Hp = ns.Help.TEXT
        ok(Hp.supply_place and Hp.supply_place[1] == "存放地點", "存放地點 has its 說明")
        local has = false
        for _, e in ipairs(ns.Help.pages.supply or {}) do if e.key == "supply_place" then has = true end end
        ok(has, "and is marked on the page")
        ok(Hp.supply_holder[2]:find("存放地點選臨時黑箱", 1, true), Hp.supply_holder[2])
        ok(not Hp.supply_holder[2]:find("公會倉庫", 1, true), "公會倉庫 is not a 保管人 any more")
        ok(Hp.vault_list[2]:find("存放地點選公會倉庫", 1, true), Hp.vault_list[2])
        ok(ns.GuildStockUI.INTRO:find("存放地點選公會倉庫", 1, true), ns.GuildStockUI.INTRO)
        for _, key in ipairs({ "supply_kind", "supply_place", "supply_holder", "bank_views", "bank_toboard", "vault_list" }) do
            ok(not Hp[key][2]:find("種類選", 1, true), key .. " does not send anybody to 種類")
        end
        for id, bank in pairs({ greenfang = "臨時黑箱", hearth = "臨時庫房", neutral = "臨時倉庫" }) do
            ns.Themes.choose(id)
            ok(ns.Themes.tr(Hp.supply_place[2]):find(bank, 1, true), id .. ": " .. ns.Themes.tr(Hp.supply_place[2]))
            ok(UI.PLACE_TIP:find(bank, 1, true), id .. ": the tip")
            ok(ns.BankUI.BOARD_HINT:find(bank, 1, true), id .. ": 申領's line")
        end
        ns.Themes.choose("auto")
        -- Filters are the page's own (state.filter): nothing sent.
        wow.state.sent = {}
        UI.setPlace("vault"); UI.setPlace("stock"); UI.setHolder(E); UI.clearFilters(); UI.refresh()
        eq(#wow.state.sent, 0, "nothing sent")
    end))
end
