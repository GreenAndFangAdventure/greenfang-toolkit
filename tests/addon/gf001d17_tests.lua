-- GF-001-D17 (owner 0.16.25 in game): 「會長自己就是保管人」 cannot find where
-- to start sharing; 調貨看板 and 臨時黑箱 not seen by members. Two or three
-- simulated clients (the same world as gf001d16_tests.lua: GUILD to everyone,
-- WHISPER only to the name the server knows, or lost), names 「名字 姓氏」.
-- Made-up names, GUIDs and item IDs; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local realPrint = T.realPrint or print

    local NOW = 1763370000
    local GUID = { A = "Player-0000-0000000A", B = "Player-0000-0000000B", C = "Player-0000-0000000C", D = "Player-0000-0000000D" }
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
              zone = "杜洛塔", online = true, guid = GUID.D },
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

    -- The item API on the current client (a listing needs a known, tradeable item).
    local function installItems()
        GetItemInfo = function(id)
            if id ~= ITEM then return nil end
            return "測試礦", "|cffffffff|Hitem:" .. id .. "::::::::|h[測試礦]|h|r", 1, 1, 1, "商品", "", 20, "", 134939, 0, 7, 7, 0
        end
        C_Item = {
            GetItemIconByID = function(id) return id == ITEM and 134939 or nil end,
            GetItemNameByID = function(id) return id == ITEM and "測試礦" or nil end,
            RequestLoadItemDataByID = function() end,
            IsItemDataCachedByID = function(id) return id == ITEM end,
            DoesItemExistByID = function() return true end,
        }
    end
    local function listingsOf(ns, a)
        local n = 0
        for _, e in ipairs(ns.SupplyListings.activeAll()) do if e.a == a and not e.own then n = n + 1 end end
        return n
    end
    -- 調貨看板 (Supply.view "board") has a's 徵求 of ITEM.
    local function onBoard(ns, a)
        for _, it in ipairs(ns.Supply.view("board")) do
            if it.itemID == ITEM then
                for _, e in ipairs(it.needs or {}) do if e.a == a then return true end end
            end
        end
        return false
    end
    local function stockOf(ns)
        for _, r in ipairs(ns.BankStock.rows()) do if r.itemID == ITEM then return r.total end end
        return 0
    end
    local function names(text)
        for _, k in ipairs({ "A", "B", "C", "D" }) do
            if text:find(SHORT[k], 1, true) or text:find(GUID[k], 1, true) then return SHORT[k] end
        end
        return nil
    end
    local CHANGE_DELAY = 30
    local G -- BankStock.GUIDE of the client in use
    local function guideOf(ns)
        G = ns.BankStock.GUIDE
        local c = ns.BankUI.controls
        return c.guide:GetText(), c.guideButton:IsShown() and c.guideButton.gfLabel or nil, c
    end

    ---------------------------------------------------------------------------
    -- A + B: 會長 (乙) appoints himself through the page, with this realm's
    -- names; every step is said in words with the button beside it; the
    -- bags go out only after 確定.
    ---------------------------------------------------------------------------

    test("GF-001-D17 1 會長自己是保管人: each step in words, the button does it, nothing shared before 確定", done(function()
        local w = newWorld({ names = "two" })
        addClient(w, "A")
        addClient(w, "B")
        local ns = use(w.clients.B)
        installBags()
        ns.Framework.open("bank")
        local text, button, c = guideOf(ns)
        eq(text, G.appoint, "step 1 in words")
        eq(button, "指定保管人", "the guild master gets the button")
        wow.click(c.guideButton)
        eq(c.view, "setup", "the button opens 保管人與分享設定")
        ok(ns.BankUI.picker and ns.BankUI.picker:IsShown(), "... and the member picker")
        ns.BankUI.picker:Hide()
        -- Typed as the roster writes it: that is me.
        eq(ns.Bank.memberA("測試乙 姓乙"), BID, "「名字 姓氏」 is me")
        eq(ns.Bank.appoint("測試乙 姓乙", "bk"), "ok", "the guild master appoints himself")
        ok(ns.Bank.isCustodian(BID), "custodian")
        eq(ns.Bank.myRole(), "leader", "role stays 會長")
        ns.BankUI.refresh()
        ok(c.role:GetText():find("會長", 1, true), "身分 on 保管人與分享設定: " .. c.role:GetText())
        text, button = guideOf(ns)
        eq(text, G.scope, "step 2: ticks")
        eq(button, "勾選範圍", "its button")
        ok(c.scope.bags[1]:IsShown() and not c.scope.bags[1].disabled, "the boxes are there for the guild master")
        ok(c.share:IsShown() and c.share.disabled, "the switch waits for a tick")
        eq(c.share.label:GetText(), "同意分享庫存給公會", "the switch says 同意")
        ns.BankUI.setView("requests") -- GF-063-A: 申領 (no 庫存 page)
        wow.click(c.guideButton)
        eq(c.view, "setup", "勾選範圍 opens the page with the boxes")
        -- The first tick asks; 取消 = not shared.
        wow.click(c.scope.bags[1])
        local f = ns.Widgets.confirmFrame()
        ok(f and f:IsShown(), "asked at the first tick")
        wow.click(f.no)
        wow.advance(1)
        eq(ns.Share.get(BID, "KSB"), nil, "nothing shared without 確定")
        text, button = guideOf(ns)
        eq(text, G.declined, "step 3 after 取消")
        eq(button, "同意分享", "its button")
        -- 同意分享 opens the same confirm box; only 確定 shares.
        wow.click(c.guideButton)
        ok(f:IsShown(), "同意分享 asks first")
        eq(ns.Share.get(BID, "KSB"), nil, "still nothing before 確定")
        wow.click(f.yes)
        wow.advance(1)
        ok(ns.Share.get(BID, "KSB"), "shared after 確定")
        text, button = guideOf(ns)
        eq(text, string.format(G.sharing, 1), "「你正在分享」")
        eq(button, "停止分享", "and how to stop")
        ok(c.mine:GetText():find("我分享了：背包 1 種", 1, true), c.mine:GetText())
        wow.click(c.guideButton) -- 停止分享
        eq(ns.BankStock.mine().consent, false, "stopped at once")
        eq(ns.Share.get(BID, "KS").v, ns.BankStock.EMPTY, "the others drop mine")
        text, button = guideOf(ns)
        eq(button, "同意分享", "back to step 3")
        -- In combat 同意分享 says to wait (no box).
        wow.state.combat = true
        wow.click(c.guideButton)
        ok(not f:IsShown(), "no box in combat")
        eq(c.guide:GetText(), ns.BankUI.GUIDE_COMBAT, "says why")
        wow.state.combat = false
    end))

    test("GF-001-D17 2 a member sees who is to do the step, and no button; then 已在分享，共 N 樣", done(function()
        local w = newWorld({ names = "two" })
        addClient(w, "B")
        addClient(w, "A")
        run(w, 5)
        local a = use(w.clients.A)
        a.Framework.open("bank")
        local text, button = guideOf(a)
        eq(text, string.format(G.appointBy, "測試乙 姓乙"), "step 1: who")
        eq(button, nil, "no button for a member")
        local b = use(w.clients.B)
        installBags()
        eq(b.Bank.appoint({ guid = GUID.B }, "b"), "ok", "乙 appoints himself")
        ok(run(w, 60, function() return use(w.clients.A).Bank.isCustodian(BID) and true or false end), "the list came")
        a = use(w.clients.A)
        a.BankUI.refresh()
        text, button = guideOf(a)
        eq(text, string.format(G.othersBy, "測試乙 姓乙"), "steps 2-3: who")
        eq(button, nil, "no button")
        b = use(w.clients.B)
        b.Bank.setScope("bags", 0, true)
        b.BankStock.setConsent(true)
        ok(run(w, 60, function() return stockOf(use(w.clients.A)) == 20 end), "the stock came")
        run(w, 1)
        text, button = guideOf(use(w.clients.A))
        eq(text, string.format(G.on, 1), "已在分享，共 1 樣")
        eq(button, nil, "no button")
    end))

    ---------------------------------------------------------------------------
    -- C: 黑箱 (會長 = 保管人) and 調貨看板 between players, whispers working
    -- and lost, a member logging in later.
    ---------------------------------------------------------------------------

    for _, mode in ipairs({ "sender", "lost" }) do
        local label = mode == "lost" and "（密語到不了）" or ""
        test("GF-001-D17 3 調貨看板與黑箱" .. label .. ": online at once, logging in later too", done(function()
            local w = newWorld({ names = "two", whisper = mode })
            addClient(w, "A")
            addClient(w, "B")
            run(w, 40)
            -- 甲 posts a 徵求 on 調貨看板.
            local ns = use(w.clients.A)
            installItems()
            ok(ns.SupplyListings.create({ itemID = ITEM, direction = "need", category = "material", quantity = 5, days = 14 }), "甲 posts")
            local b = use(w.clients.B)
            b.Framework.open("supply")
            local draws = 0
            local real = b.SupplyUI.refresh
            b.SupplyUI.refresh = function(...) draws = draws + 1; return real(...) end
            local online = run(w, 60, function() return onBoard(use(w.clients.B), AID) end)
            ok(online and online <= CHANGE_DELAY + 5, "乙 (online) has it on 調貨看板: " .. tostring(online))
            run(w, 1)
            ok(draws >= 1 and draws <= 3, "乙's open 調貨看板 redrew by itself: " .. draws)
            -- 乙 = 會長 = 保管人 shares his bags.
            b = use(w.clients.B)
            installBags()
            eq(b.Bank.appoint({ guid = GUID.B }, "b"), "ok", "乙 appoints himself")
            b.Bank.setScope("bags", 0, true)
            b.BankStock.setConsent(true)
            ok(run(w, 60, function() return stockOf(use(w.clients.A)) == 20 end), "甲 (online) sees 乙's stock")
            -- 丙 logs in afterwards: both come.
            local c = addClient(w, "C", math.floor(w.clients.A.client.state.now) - 10)
            collect(w, c)
            local late = run(w, 300, function()
                local u = use(c)
                return onBoard(u, AID) and stockOf(u) == 20
            end)
            ok(late, "丙 (logged in later) has the listing and the stock")
            realPrint(string.format("     D17%s: 調貨看板 online after %.0f s; logging in: both after %.0f s", label, online or -1, (late or -1) + 10))
            local u = use(c)
            local d = u.Diag.boardText()
            ok(d:find("收下別人的刊登 1 筆（1 位", 1, true), d)
            ok(not d:find("這次登入還沒收到", 1, true), "a time: " .. d)
            eq(names(d), nil, "no names")
            d = u.Diag.bankText()
            ok(d:find("我是保管人：否", 1, true) and d:find("收下別人的 1 樣（1 位保管人", 1, true), d)
            eq(names(d), nil, "no names")
            d = use(w.clients.A).Diag.boardText()
            ok(d:find("我刊登中 1 筆", 1, true) and d:find("送出 [1-9]") ~= nil, d)
            d = use(w.clients.B).Diag.bankText()
            ok(d:find("我是保管人：是（我是會長）｜我勾了 1 個範圍｜我同意分享：已同意｜我分享 1 樣", 1, true), d)
            ok(d:find("現在：" .. string.format(G.sharing, 1), 1, true), d)
            if mode == "lost" then
                -- 丙 now knows whispers fail and answers on GUILD: 丁, logging in
                -- after, needs no 40 s wait for what 丙 holds.
                local dd = addClient(w, "D", math.floor(w.clients.A.client.state.now) - 10)
                collect(w, dd)
                local later = run(w, 300, function()
                    local x = use(dd)
                    return onBoard(x, AID) and stockOf(x) == 20
                end)
                ok(later and later <= late, "丁 (after 丙) gets both no later: " .. tostring(later))
                realPrint(string.format("     D17（密語到不了）: the next one logging in: both after %.0f s", (later or -1) + 10))
            end
        end))
    end

    ---------------------------------------------------------------------------
    -- C: once whispers are known not to arrive, everybody is answered on
    -- GUILD (a member on 0.16.24 still asks for whispers), and the next
    -- login knows it at once; a whisper that arrives clears it.
    ---------------------------------------------------------------------------

    test("GF-001-D17 4 whispers known lost: answers go on GUILD, kept for the next login, cleared by a whisper", done(function()
        local w = newWorld({ names = "two" })
        addClient(w, "A")
        addClient(w, "B")
        local ns = use(w.clients.A)
        installItems()
        ok(ns.SupplyListings.create({ itemID = ITEM, direction = "offer", category = "material", quantity = 2, days = 7 }), "a listing")
        -- GF-001-D25: the listing goes on GUILD a second later (was 30 s); an ask
        -- within Share.RESEND of that is not answered again. Ask after it.
        wow.advance(ns.Share.RESEND + 5)
        local rec = ns.Share.get(AID, "L")
        local from = rosterName("B", "two")
        local function ask()
            wow.state.sent = {}
            ns.Share.onMessage("GFTKS", "S1~G~" .. AID .. ".L." .. ns.Share.b36(rec.t) .. "~w2", "GUILD", from)
            wow.advance(8)
            local wh, gu = 0, 0
            for _, m in ipairs(wow.state.sent) do
                if m.msg:find("^S1~V~") then
                    if m.chatType == "WHISPER" then wh = wh + 1 else gu = gu + 1 end
                end
            end
            return wh, gu
        end
        local wh = ask()
        eq(wh, 1, "whispers not known lost: an old client's marked ask is whispered")
        -- What a session learnt (no whisper came) is in the save: the next login knows.
        GreenFangToolkitDB.share.noWhisper = math.floor(ns.Share.serverNow())
        ok(ns.Share.loadWhisperOff(), "the next login knows")
        local gu
        wh, gu = ask()
        eq(wh, 0, "no whisper")
        eq(gu, 1, "the record on GUILD (an old client takes V on GUILD)")
        ok(ns.Diag.boardText():find("補資料：走公會頻道", 1, true), "同步與診斷 says so")
        -- A whisper arrives after all: back to whispers, the save forgets it.
        ns.Share.onMessage("GFTKS", "S1~X~" .. BID .. "~B~" .. ns.Share.b36(math.floor(ns.Share.serverNow()) - 5), "WHISPER", from)
        ok(not ns.Share.whisperOff(), "whispers do arrive")
        eq(GreenFangToolkitDB.share.noWhisper, nil, "forgotten")
        -- Old knowledge expires.
        GreenFangToolkitDB.share.noWhisper = math.floor(ns.Share.serverNow()) - ns.Share.NO_WHISPER_KEEP - 1
        ok(not ns.Share.loadWhisperOff(), "older than the keep: tried again")
        eq(GreenFangToolkitDB.share.noWhisper, nil, "and dropped")
    end))

    ---------------------------------------------------------------------------
    -- D: 同步與診斷 before anything is set up, no names.
    ---------------------------------------------------------------------------

    test("GF-001-D17 5 同步與診斷: 黑箱與調貨看板 near the top; nothing set up yet; no names", done(function()
        local w = newWorld({ names = "two" })
        addClient(w, "A")
        addClient(w, "B")
        local ns = use(w.clients.A)
        G = ns.BankStock.GUIDE
        local b = ns.Diag.bankText()
        ok(b:find("黑箱：我是保管人：否｜我勾了 0 個範圍｜我同意分享：不適用｜我分享 0 樣（這次登入送出 0 筆）｜收下別人的 0 樣（0 位保管人；這次登入收下 0 筆）｜現在：" .. G.appoint, 1, true), b)
        local d = ns.Diag.boardText()
        ok(d:find("調貨看板：我刊登中 0 筆｜這次登入送出 0 次｜收下別人的刊登 0 筆（0 位；這次登入收下 0 次）｜最後一次收到：這次登入還沒收到", 1, true), d)
        eq(names(b .. d), nil, "no names")
        ns.Diag.open()
        local found
        for i, h in ipairs(ns.Diag.heads()) do
            if h:GetText() == "黑箱與調貨看板（分享狀況）" then found = i end
        end
        eq(found, 3, "the third section (under 上傳到公會網站 and 關於網站)")
        ok(ns.Diag.lines()[found]:GetText():find("調貨看板：", 1, true), "both lines")
        -- 手動刊登 off: said, since then neither mine nor the others' show.
        ns.Supply.setManual(false)
        ok(ns.Diag.boardText():find("手動刊登已關", 1, true), "says 手動刊登 is off")
    end))
end
