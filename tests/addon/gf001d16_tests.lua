-- GF-001-D16: sharing between different players under this realm's real
-- conditions (owner 2026-11-28/29, 0.16.23-0.16.24): the guild roster and
-- CHAT_MSG_ADDON give names WITHOUT "-Realm", every character has a two-part
-- name 「名字 姓氏」 while UnitName("player") gives only 「名字」, and nobody
-- knew whether a WHISPER addressed 「名字 姓氏」 reaches anyone. Several
-- simulated clients (wow.captureClient / wow.useClient) pass the messages a
-- server would: GUILD to everyone (our own echo included), WHISPER only to
-- the name the server knows, else "No player named" back to the sender (or
-- lost without a word). Made-up names, GUIDs and item IDs; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local realPrint = T.realPrint or print

    local NOW = 1763370000
    local GUID = { A = "Player-0000-0000000A", B = "Player-0000-0000000B", C = "Player-0000-0000000C" }
    local AID, BID = "0000-0000000A", "0000-0000000B"
    local SKILL, RECIPES = 165, { 2149, 2152, 2153 } -- 製皮
    local ITEM = 2589

    -- names: "one" = 測試甲 (bare in 裸名字模式, else 測試甲-測試伺服器);
    --        "two" = 「測試甲 姓甲」 (this realm: name and surname, no realm).
    local SUFFIX = wow.BARE and "" or ("-" .. "測試伺服器")
    local SHORT = { A = "測試甲", B = "測試乙", C = "測試丙", D = "測試丁" }
    local SURNAME = { A = "姓甲", B = "姓乙", C = "姓丙", D = "姓丁" }
    local function rosterName(k, names)
        if names == "two" then return SHORT[k] .. " " .. SURNAME[k] end
        return SHORT[k] .. SUFFIX
    end

    local function roster(names, cOnline)
        return {
            { name = rosterName("A", names), rank = "會員", level = 32, class = "德魯伊", classToken = "DRUID",
              zone = "雷霆崖", online = true, guid = GUID.A },
            { name = rosterName("B", names), rank = "會長", level = 60, class = "戰士", classToken = "WARRIOR",
              zone = "奧格瑪", online = true, guid = GUID.B },
            { name = rosterName("C", names), rank = "會員", level = 25, class = "法師", classToken = "MAGE",
              zone = "幽暗城", online = cOnline ~= false, guid = GUID.C },
            { name = rosterName("D", names), rank = "新進", level = 12, class = "獵人", classToken = "HUNTER",
              zone = "杜洛塔", online = false, guid = "Player-0000-0000000D" },
        }
    end
    local function player(k)
        local p = wow.defaultPlayer()
        p.name = SHORT[k] -- UnitName("player"): the first part only
        p.guid = GUID[k]
        if k == "B" then p.level, p.class, p.classToken, p.guildRank = 60, "戰士", "WARRIOR", "會長" end
        if k == "C" then
            p.level, p.class, p.classToken = 25, "法師", "MAGE"
            p.professions = { [1] = { "裁縫", 136249, 100, 150, 0, 0, 197 } }
            p.professionIndexes = { 1 }
        end
        return p
    end

    -- A world: clients by key, the server's rules, message counts.
    --   opts.names  "one" | "two"
    --   opts.whisper  "sender" (the name as the server writes it, default),
    --                 "short" (only the part before the space; else "No player named"),
    --                 "lost" (whispers never arrive, no answer either)
    local function newWorld(opts)
        return { clients = {}, order = {}, opts = opts or {}, guild = 0, whisper = 0, notFound = 0, lost = 0 }
    end
    local function chatName(w, k) return rosterName(k, w.opts.names) end

    local function addClient(w, k, at)
        local c = { key = k, seen = 0 }
        wow.reset({ player = player(k), roster = roster(w.opts.names, w.opts.cOnline), now = at or NOW,
            myRankIndex = k == "B" and 0 or 2 })
        c.ns = wow.login(ADDON_DIR)
        c.ns.Share.rand = function(a, b) return (a + b) / 2 end
        c.client = wow.captureClient()
        w.clients[k] = c
        w.order[#w.order + 1] = k
        return c
    end
    local function use(c) wow.useClient(c.client); return c.ns end

    -- Who a WHISPER target reaches, or nil.
    local function whisperTo(w, target)
        local mode = w.opts.whisper or "sender"
        if mode == "lost" then return nil end
        for _, k in ipairs(w.order) do
            local full = chatName(w, k)
            local want = mode == "short" and SHORT[k] or full
            if target == want then return w.clients[k] end
            -- The normal realm also takes the name without the realm.
            if not wow.BARE and w.opts.names ~= "two" and mode == "sender" and target == SHORT[k] then return w.clients[k] end
        end
        return nil
    end

    local pending = {}
    local function collect(w, c)
        local sent = c.client.state.sent
        for i = c.seen + 1, #sent do pending[#pending + 1] = { from = c, m = sent[i] } end
        c.seen = #sent
    end
    local function deliver(w)
        local rounds = 0
        while #pending > 0 and rounds < 50 do
            rounds = rounds + 1
            local batch = pending
            pending = {}
            for _, p in ipairs(batch) do
                local m, from = p.m, chatName(w, p.from.key)
                if m.chatType == "GUILD" then
                    w.guild = w.guild + 1
                    for _, k in ipairs(w.order) do
                        local d = w.clients[k]
                        use(d)
                        wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "GUILD", from)
                        collect(w, d)
                    end
                elseif m.chatType == "WHISPER" then
                    w.whisper = w.whisper + 1
                    local d = whisperTo(w, m.target)
                    if d then
                        use(d)
                        wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "WHISPER", from)
                        collect(w, d)
                    elseif (w.opts.whisper or "sender") == "lost" then
                        w.lost = w.lost + 1
                    else
                        w.notFound = w.notFound + 1
                        use(p.from)
                        wow.systemMessage(string.format(ERR_CHAT_PLAYER_NOT_FOUND_S, m.target))
                        collect(w, p.from)
                    end
                end
            end
        end
    end
    -- Run every client dt seconds at a time (same clock), passing messages.
    local function run(w, seconds, untilFn)
        local t = 0
        while t < seconds do
            for _, k in ipairs(w.order) do
                local c = w.clients[k]
                use(c)
                wow.advance(0.5)
                collect(w, c)
            end
            deliver(w)
            t = t + 0.5
            if untilFn and untilFn() then return t end
        end
        return nil
    end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            pending = {}
            wow.current = nil
            if not okRun then error(err, 0) end
        end
    end

    -- 甲's bags: one stack of ITEM in the backpack (bag 0), the game's container API.
    local function installBags()
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
            GetContainerItemInfo = function(bag, slot)
                if bag == 0 and slot == 1 then
                    return { itemID = ITEM, stackCount = 20, isBound = false, isLocked = false, iconFileID = 134939,
                        hyperlink = "|cffffffff|Hitem:" .. ITEM .. "::::::::|h[物品]|h|r" }
                end
            end,
        }
        local e = {}
        for k, v in pairs(Enum or {}) do e[k] = v end
        e.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5 }
        for i = 1, 9 do e.BagIndex["CharacterBankTab_" .. i] = 5 + i end
        Enum = e
    end

    -- 乙 (guild master) names 甲 custodian of the bags (the K record, as
    -- 指定保管人 does); 甲 has recipes; once 甲 knows the list, 甲 ticks the
    -- backpack and says yes (the custodian's own steps), so 甲's stock goes out.
    local function seed(w)
        local b, a = w.clients.B, w.clients.A
        local ns = use(b)
        local t = math.floor(wow.state.now)
        local list = ns.Bank.encode({ epoch = t, leader = BID, entries = { { a = AID, kinds = "b", enabled = true, epoch = t } } })
        eq(ns.Share.ownRecord("K", list), "stored", "乙 publishes the custodian list")
        ns = use(a)
        installBags()
        eq(ns.Share.ownRecord("R" .. SKILL, ns.Share.encodeValue("R" .. SKILL, RECIPES)), "stored", "甲's recipes")
        run(w, 60, function() use(a); return a.ns.Bank.isCustodian(AID) and true or false end)
        ns = use(a)
        ok(ns.Bank.isCustodian(AID), "甲 got the list from 乙 and knows to be custodian")
        ns.Bank.setScope("bags", 0, true)
        ns.BankStock.setConsent(true)
        wow.advance(0.1)
        ok(ns.Share.get(AID, "KSB"), "甲's bags part is out")
    end

    local function crafters(ns)
        local p = ns.Recipes.index()[SKILL]
        local out = {}
        for _, m in ipairs(p and p.crafters or {}) do out[#out + 1] = m.guid end
        return table.concat(out, ",")
    end
    local function stockOf(ns)
        for _, r in ipairs(ns.BankStock.rows()) do if r.itemID == ITEM then return r.total end end
        return 0
    end
    local function cHas(w)
        local ns = use(w.clients.C)
        return ns.Recipes.of(GUID.A, SKILL) ~= nil and stockOf(ns) == 20
    end

    -- 甲 and 乙 are online with their data; 丙 installs the toolkit and logs in.
    local function scenario(opts)
        local w = newWorld(opts)
        addClient(w, "B")
        addClient(w, "A")
        seed(w)
        run(w, 60)
        local at = math.floor(w.clients.A.client.state.now)
        local c = addClient(w, "C", at - 10) -- wow.login runs 10 s: same clock as the others
        -- No saved data on 丙: nothing about 甲 yet.
        eq(c.ns.Recipes.of(GUID.A, SKILL), nil, "丙 starts empty")
        collect(w, c)
        local took = run(w, 300, function() return cHas(w) end)
        return w, took
    end

    test("GF-001-D16 1 two players, names as this realm writes them: 丙 gets 甲's recipes and 黑箱 stock", done(function()
        local w, took = scenario({})
        ok(took, "丙 has 甲's recipes and stock within 5 minutes")
        local ns = use(w.clients.C)
        eq(crafters(ns), GUID.A, "工匠配方: 甲 makes the recipes")
        eq(stockOf(ns), 20, "黑箱: 甲's 20 of the item")
        ok(ns.Share.stats.inRecipe >= 1 and ns.Share.stats.inStock >= 2, "counted by kind")
        eq(ns.Share.stats.notFound, 0, "no whisper failed")
        ok(ns.Share.stats.whisperIn >= 1, "the replies came by WHISPER")
        realPrint(string.format("     D16: %s names, after %.0f s (login + %d s of share delay); GUILD %d, WHISPER %d",
            wow.BARE and "bare" or "Name-Realm", took + 10, ns.Share.LOGIN_DELAY, w.guild, w.whisper))
        ok(took + 10 <= 90, "within a minute and a half of logging in: " .. took)
    end))

    test("GF-001-D16 2 「名字 姓氏」 names, the server whispers that name: data comes the same way", done(function()
        local w, took = scenario({ names = "two" })
        ok(took and took + 10 <= 90, "丙 has it within 90 s: " .. tostring(took))
        local ns = use(w.clients.C)
        eq(crafters(ns), GUID.A, "工匠配方")
        eq(ns.Share.stats.notFound, 0, "no whisper failed")
    end))

    test("GF-001-D16 3 the server knows only 「名字」: the next form is used, nothing lost", done(function()
        local w, took = scenario({ names = "two", whisper = "short" })
        ok(took, "丙 has it in the end")
        ok(w.notFound >= 1, "at least one 「名字 姓氏」 whisper came back as No player named")
        local ns = use(w.clients.A)
        eq(ns.Share.targetFor and ns.Share.usableForm(GUID.C:match("^Player%-(.+)$"), { name = "測試丙 姓丙" }), "測試丙",
            "甲 now whispers 丙 by the first part")
        ns = use(w.clients.C)
        eq(stockOf(ns), 20, "黑箱 arrived")
        ok(took + 10 <= 150, "within two and a half minutes: " .. took)
        realPrint(string.format("     D16: 「名字」-only whispers: after %.0f s; No player named %d", took + 10, w.notFound))
        -- The No player named lines for our own whispers are hidden.
        for _, line in ipairs(w.clients.A.client.state.systemShown) do
            ok(not line:find("No player named", 1, true), "hidden: " .. line)
        end
    end))

    test("GF-001-D16 4 whispers lost without a word: asked again on GUILD, 丙 still gets everything", done(function()
        local w, took = scenario({ names = "two", whisper = "lost" })
        ok(took, "丙 has it in the end")
        local ns = use(w.clients.C)
        ok(ns.Share.stats.reasked >= 1, "asked again")
        ok(ns.Share.whisperOff(), "丙 asks for GUILD replies from now on")
        eq(ns.Share.stats.whisperIn, 0, "nothing came by WHISPER")
        ok(took + 10 <= 150, "within two and a half minutes: " .. took)
        realPrint(string.format("     D16: whispers lost: after %.0f s; WHISPER sent %d, lost %d", took + 10, w.whisper, w.lost))
        ok(ns.Diag.shareText():find("沒收到改問公會", 1, true) ~= nil, "同步與診斷 says so")
        ok(ns.Diag.shareText():find("已改走公會頻道", 1, true) ~= nil, "and that it switched")
    end))

    test("GF-001-D16 5 isSelf: my own echo with 「名字 姓氏」 is me; probe says 認得是自己：是", done(function()
        local w = newWorld({ names = "two" })
        addClient(w, "A")
        local ns = use(w.clients.A)
        ok(ns.Comm.isSelf("測試甲 姓甲"), "the roster name with the surname")
        ok(ns.Comm.isSelf("測試甲姓甲"), "without the space")
        ok(ns.Comm.isSelf("測試甲"), "UnitName's part")
        ok(not ns.Comm.isSelf("測試乙 姓乙"), "someone else")
        ok(not ns.Comm.isSelf("測試甲 姓乙"), "a different surname is someone else")
        -- The old v1 broadcast echo is now "self", not stored as a member's data.
        ns.Comm.resetRx()
        wow.state.sent = {}
        ns.Comm.broadcast(true)
        local m = wow.state.sent[1]
        ok(m and m.prefix == "GFTK", "a v1 broadcast")
        wow.fireRaw("CHAT_MSG_ADDON", "GFTK", m.msg, "GUILD", "測試甲 姓甲")
        eq(ns.Comm.rx().self, 1, "counted as my echo")
        eq(ns.Comm.rx().ok, 0, "not as someone's data")
        wow.state.sent, wow.state.printed = {}, {}
        ns.handleSlash("probe share")
        wow.fireRaw("CHAT_MSG_ADDON", "GFTK", wow.state.sent[1].msg, "GUILD", "測試甲 姓甲")
        wow.advance(ns.Comm.PROBE_WAIT + 1)
        local out = table.concat(wow.state.printed, "\n")
        ok(out:find("認得是自己：是", 1, true), out)
        ok(out:find("只有名字（沒有伺服器）｜名字含空白", 1, true), out)
        ok(not out:find("測試甲", 1, true), "no name printed")
    end))

    test("GF-001-D16 6 同步與診斷: one more line, kinds received, whispers, other characters, no names", done(function()
        local w = scenario({})
        local ns = use(w.clients.C)
        local text = ns.Diag.shareText()
        ok(text:find("收下的紀錄（這次登入）：配方 1、黑箱庫存 2", 1, true), text)
        ok(text:find("存檔裡別的角色 2 位（有配方 1 位）", 1, true), text)
        ok(text:find("密語送出 %d+ 則（找不到玩家 0）") ~= nil, text)
        for _, k in ipairs({ "A", "B", "C" }) do ok(not text:find(SHORT[k], 1, true), "no name in it") end
        local lines = 0
        for _ in ns.Comm.rxText():gmatch("[^\n]+") do lines = lines + 1 end
        eq(lines, 3, "the receive block is three lines (one added)")
    end))

    test("GF-001-D16 7 a request without the WHISPER mark is answered on GUILD (no whisper left over)", done(function()
        local w = newWorld({})
        addClient(w, "A")
        local ns = use(w.clients.A)
        ns.Share.ownRecord("R" .. SKILL, ns.Share.encodeValue("R" .. SKILL, RECIPES))
        local rec = ns.Share.get(AID, "R" .. SKILL)
        local from = rosterName("B")
        -- 乙 marked an earlier request; this G has no mark.
        ns.Share.onMessage("GFTKS", "S1~Q~q1~0~0~w2", "GUILD", from)
        wow.state.sent = {}
        eq(ns.Share.onMessage("GFTKS", "S1~G~" .. AID .. ".R" .. SKILL .. "." .. ns.Share.b36(rec.t), "GUILD", from), "ok", "G taken")
        wow.advance(5)
        local whispers, guild = 0, 0
        for _, m in ipairs(wow.state.sent) do
            if m.chatType == "WHISPER" then whispers = whispers + 1 end
            if m.chatType == "GUILD" and m.msg:find("^S1~V~") then guild = guild + 1 end
        end
        eq(whispers, 0, "no whisper")
        eq(guild, 1, "the record on GUILD")
    end))

    ---------------------------------------------------------------------------
    -- B. 下單 → 行情 (owner screenshot: a coin in front, then 「12 銀」)
    ---------------------------------------------------------------------------

    local RECIPE, PRODUCT, ORE, STONE = 2660, 2862, 2770, 2835
    local function formLogin()
        wow.reset({})
        local ns = wow.login(ADDON_DIR)
        ns.Orders.resetSession(); ns.Prices.resetSession(); ns.Delivery.resetSession()
        C_Item = { GetItemCount = function() return 0 end, GetItemNameByID = function(id) return "物品" .. id end }
        ns.Prices.storeReagents(RECIPE, { output = PRODUCT, yield = 1, list = { { id = ORE, n = 3 }, { id = STONE, n = 2 } } })
        ns.Prices.db().vendor[STONE] = ns.Share.b36(40) .. ".1"
        local U = ns.OrdersUI
        U.openOrder({ recipe = RECIPE, skill = 164, crafters = {} })
        return ns, U, _G[U.POPUP_NAME]
    end
    local function tipText()
        local out = {}
        for _, l in ipairs(GameTooltip._lines or {}) do out[#out + 1] = tostring(l.text) end
        return table.concat(out, "\n")
    end
    local function has(s, sub) return tostring(s):find(sub, 1, true) ~= nil end

    test("GF-001-D16 8 行情: 「拍賣場價：」 in words, no coin in front; the hint stays", function()
        local ns, U, f = formLogin()
        ok(not f.marketIcon.tex:IsShown(), "no coin picture")
        eq(f.marketIcon.label._text, "拍賣場價：", "the words instead")
        ok(f.market._points[1][2] == f.marketIcon, "the price follows the words")
        f.marketIcon._scripts.OnEnter(f.marketIcon)
        ok(has(tipText(), "掃描行情"), "the same hint by the mouse")
        C_Item = nil
    end)

    test("GF-001-D16 9 行情 says how old: hours since my scan, days for a shared price, old ones warn", function()
        local ns, U, f = formLogin()
        local P = ns.Prices
        local today = P.today()
        local rk = P.homeKey()
        -- My own scan today, 3 hours ago.
        P.db().scan.last = { at = ns.Share.serverNow() - 3 * 3600 - 60, rk = rk }
        P.reference = function() return { price = 1200, newestDay = today, newestOwn = true } end
        P.marketOf = function() return { price = 1200, source = "scan" } end
        U.drawPopup()
        eq(f.market._text, U.money(1200) .. "（3 小時前掃描）", "hours since my scan")
        -- Less than an hour: minutes.
        P.db().scan.last.at = ns.Share.serverNow() - 600
        U.drawPopup()
        eq(f.market._text, U.money(1200) .. "（10 分鐘前掃描）", "minutes")
        -- Shared by guild members, two days ago (kept per day: days only).
        P.reference = function() return { price = 1200, newestDay = today - 2, newestOwn = false } end
        U.drawPopup()
        eq(f.market._text, U.money(1200) .. "（2 天前，會友分享）", "a shared price")
        local c = f.market._color
        eq(c[1] .. "," .. c[2], "1,1", "not old: white")
        -- My own scan of an older day: days.
        P.reference = function() return { price = 1200, newestDay = today - 1, newestOwn = true } end
        U.drawPopup()
        eq(f.market._text, U.money(1200) .. "（1 天前掃描）", "my scan yesterday")
        -- Old (3 days or more): the warning colour.
        P.reference = function() return { price = 1200, newestDay = today - 5, newestOwn = false, grey = true } end
        U.drawPopup()
        eq(f.market._text, U.money(1200) .. "（5 天前，會友分享）", "five days")
        c = f.market._color
        local w = ns.COLOR.warn
        eq(c[1] .. "," .. c[2] .. "," .. c[3], w[1] .. "," .. w[2] .. "," .. w[3], "old: warning colour")
        -- Today, shared.
        P.reference = function() return { price = 1200, newestDay = today, newestOwn = false } end
        U.drawPopup()
        eq(f.market._text, U.money(1200) .. "（今天，會友分享）", "today, shared")
        C_Item = nil
    end)

    test("GF-001-D16 10 材料: the icon's hint says where the price came from and how old it is", function()
        local ns, U, f = formLogin()
        local P = ns.Prices
        local today = P.today()
        -- ORE from the auction house, 4 days old; STONE from a merchant.
        local realPriceOf = P.priceOf
        P.reference = function(_, id)
            if id == ORE then return { price = 90, newestDay = today - 4, newestOwn = false, grey = true } end
        end
        P.priceOf = function(id, rk)
            if id == ORE then return { price = 90, source = "scan", grey = true } end
            return realPriceOf(id, rk)
        end
        U.drawPopup()
        local oreRow, stoneRow
        for _, r in ipairs(f.matRows) do
            if r.id == ORE then oreRow = r elseif r.id == STONE then stoneRow = r end
        end
        ok(oreRow and stoneRow, "both rows")
        oreRow.icon._scripts.OnEnter(oreRow.icon)
        ok(has(tipText(), "價格：拍賣場，4 天前，會友分享（很久以前的價格，可能不準）"), tipText())
        stoneRow.icon._scripts.OnEnter(stoneRow.icon)
        ok(has(tipText(), "價格：商人賣的價格"), tipText())
        C_Item = nil
    end)
end
