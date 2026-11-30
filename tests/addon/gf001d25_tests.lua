-- GF-001-D25 (owner 2026-11-30, first test with two clients: 「我剛剛下單跟做
-- 變動，感覺要一段時間才會更新，有辦法加速嗎?」; slow were 訂單, 調貨所／黑箱,
-- 冒險單 and the 職工檔案 kinds). How long from 甲's action to 乙's data and
-- to 乙's open page, both online, out of combat and instances. Three simulated
-- clients (GUILD to everyone, WHISPER to the name the server knows), the
-- clock advanced half a second at a time. A single action done by hand must
-- reach the others within about three seconds; quick repeats are merged; no
-- message in combat (sent after it); the rate gates still hold; an old client
-- (GF_OLD_ADDON_DIR: an export of 0.16.33's addon folder, else the current
-- code) keeps working with a new one. Made-up names, GUIDs and item IDs;
-- offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local realPrint = T.realPrint or print
    local OLD_DIR = os.getenv and os.getenv("GF_OLD_ADDON_DIR") or nil
    if OLD_DIR == "" then OLD_DIR = nil end
    local MEASURE_ONLY = os.getenv and os.getenv("GF_D25_MEASURE") == "1"

    local NOW = 1763370000
    local GUID = { A = "Player-0000-0000000A", B = "Player-0000-0000000B", C = "Player-0000-0000000C" }
    local AID, BID, CID = "0000-0000000A", "0000-0000000B", "0000-0000000C"
    local SKILL, RECIPES = 165, { 2149, 2152, 2153 } -- 製皮
    local ITEM, ITEM2 = 2589, 2592
    -- What "at once" means for one action done by hand (owner: 2-3 s).
    local QUICK = 3

    local SUFFIX = wow.BARE and "" or ("-" .. "測試伺服器")
    local SHORT = { A = "測試甲", B = "測試乙", C = "測試丙" }
    local function rosterName(k) return SHORT[k] .. SUFFIX end
    local function roster()
        return {
            { name = rosterName("A"), rank = "會員", level = 32, class = "德魯伊", classToken = "DRUID",
              zone = "雷霆崖", online = true, guid = GUID.A },
            { name = rosterName("B"), rank = "會長", level = 60, class = "戰士", classToken = "WARRIOR",
              zone = "奧格瑪", online = true, guid = GUID.B },
            { name = rosterName("C"), rank = "會員", level = 25, class = "法師", classToken = "MAGE",
              zone = "幽暗城", online = true, guid = GUID.C },
        }
    end
    local function tree()
        local t = { configID = 7001, treeID = 900, specID = 102, import = "BcQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
            groups = { { id = 11, name = "平衡", icon = 136096 }, { id = 12, name = "野性戰鬥", icon = 132276 },
                { id = 13, name = "恢復", icon = 136041 } }, nodes = {} }
        local function add(g, r) t.nodes[#t.nodes + 1] = { id = 100 + #t.nodes, group = g, ranks = r } end
        add(11, 5); add(12, 5); add(13, 2)
        return t
    end
    local function player(k)
        local p = wow.defaultPlayer()
        p.name, p.guid = SHORT[k], GUID[k]
        if k == "B" then p.level, p.class, p.classToken, p.guildRank = 60, "戰士", "WARRIOR", "會長" end
        if k == "C" then p.level, p.class, p.classToken = 25, "法師", "MAGE" end
        return p
    end

    -- A world: clients by key; t = seconds simulated so far.
    local function newWorld() return { clients = {}, order = {}, t = 0 } end
    local pending = {}
    local function use(c) wow.useClient(c.client); return c.ns end
    local function collect(c)
        local sent = c.client.state.sent
        for i = c.seen + 1, #sent do pending[#pending + 1] = { from = c, m = sent[i] } end
        c.seen = #sent
    end
    local function addClient(w, k, o)
        o = o or {}
        local c = { key = k, seen = 0 }
        wow.reset({ player = player(k), roster = roster(), now = o.at or (NOW + w.t), talents = o.talents,
            myRankIndex = k == "B" and 0 or 2 })
        c.ns = wow.login(o.old and (OLD_DIR or ADDON_DIR) or ADDON_DIR)
        c.ns.Share.rand = function(a, b) return (a + b) / 2 end
        c.client = wow.captureClient()
        w.clients[k] = c
        w.order[#w.order + 1] = k
        return c
    end
    local function deliver(w)
        local rounds = 0
        while #pending > 0 and rounds < 50 do
            rounds = rounds + 1
            local batch = pending
            pending = {}
            for _, p in ipairs(batch) do
                local m, from = p.m, rosterName(p.from.key)
                if m.chatType == "GUILD" then
                    for _, k in ipairs(w.order) do
                        local d = w.clients[k]
                        use(d)
                        wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "GUILD", from)
                        collect(d)
                    end
                elseif m.chatType == "WHISPER" then
                    for _, k in ipairs(w.order) do
                        if m.target == rosterName(k) or m.target == SHORT[k] then
                            local d = w.clients[k]
                            use(d)
                            wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "WHISPER", from)
                            collect(d)
                            break
                        end
                    end
                end
            end
        end
    end
    local function run(w, seconds, untilFn)
        local t = 0
        while t < seconds do
            for _, k in ipairs(w.order) do
                local c = w.clients[k]
                use(c)
                wow.advance(0.5)
                collect(c)
            end
            deliver(w)
            t = t + 0.5
            w.t = w.t + 0.5
            if untilFn and untilFn() then return t end
        end
        return nil
    end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            pending = {}
            wow.current = nil
            PlayerSpellsUtil, PlayerSpellsFrame = nil, nil
            if not okRun then error(err, 0) end
        end
    end

    -- 甲's bags (bag 0): BAG[slot] = { itemID, count }.
    local BAG
    local function installBags()
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
            GetContainerItemInfo = function(bag, slot)
                local e = bag == 0 and BAG[slot]
                if e then
                    return { itemID = e[1], stackCount = e[2], isBound = false, isLocked = false, iconFileID = 134939,
                        hyperlink = "|cffffffff|Hitem:" .. e[1] .. "::::::::|h[物品]|h|r" }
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
        local known = { [ITEM] = "測試礦", [ITEM2] = "測試皮" }
        GetItemInfo = function(id)
            if not known[id] then return nil end
            return known[id], "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. known[id] .. "]|h|r", 1, 1, 1, "商品", "", 20, "", 134939, 0, 7, 7, 0
        end
        C_Item = {
            GetItemIconByID = function(id) return known[id] and 134939 or nil end,
            GetItemNameByID = function(id) return known[id] end,
            RequestLoadItemDataByID = function() end,
            IsItemDataCachedByID = function(id) return known[id] ~= nil end,
            DoesItemExistByID = function() return true end,
        }
    end
    local function stockOf(ns, id)
        for _, r in ipairs(ns.BankStock.rows()) do if r.itemID == (id or ITEM) then return r.total end end
        return 0
    end

    -- 乙 (會長) appoints 甲 custodian of the bags; 甲 has recipes and talents,
    -- ticks the backpack and says yes; everybody has everything; then quiet.
    local function world(o)
        o = o or {}
        local w = newWorld()
        BAG = { [1] = { ITEM, 20 }, [2] = { ITEM2, 3 } }
        addClient(w, "A", { talents = tree(), old = o.oldA })
        addClient(w, "B")
        addClient(w, "C", { old = o.oldC })
        for _, k in ipairs(w.order) do use(w.clients[k]); installItems() end
        use(w.clients.A)
        installBags() -- 甲's client (each client keeps its own globals)
        run(w, 5)
        local ns = use(w.clients.B)
        eq(ns.Bank.appoint({ guid = GUID.A }, "b"), "ok", "乙 appoints 甲 (bags)")
        ns = use(w.clients.A)
        ns.Share.ownRecord("R" .. SKILL, ns.Share.encodeValue("R" .. SKILL, RECIPES))
        ok(run(w, 120, function() return use(w.clients.A).Bank.isCustodian(AID) and true or false end), "甲 is custodian")
        ns = use(w.clients.A)
        ns.Bank.setScope("bags", 0, true)
        ns.BankStock.setConsent(true)
        ok(run(w, 300, function()
            local c = use(w.clients.C)
            return stockOf(c) == 20 and c.Recipes.of(GUID.A, SKILL) ~= nil
        end), "丙 has 甲's stock and recipes: stock " .. tostring(stockOf(use(w.clients.C))) .. ", recipes " .. tostring(use(w.clients.C).Recipes.of(GUID.A, SKILL) ~= nil)
            .. ", KSB at 丙 " .. tostring(use(w.clients.C).Share.get(AID, "KSB") ~= nil) .. ", KSB at 甲 " .. tostring(use(w.clients.A).Share.get(AID, "KSB") ~= nil)
            .. ", 丙 guild " .. tostring(use(w.clients.C).guildState()) .. ", 丙 records " .. tostring(next(use(w.clients.C).Share.store().rec) ~= nil))
        run(w, 70) -- every timer of the setup has fired
        return w
    end

    -- What 乙 holds of author a: GFTKS records (and tombstones) or one ledger's.
    local function shareSig(ns, a)
        local parts = {}
        local s = ns.Share.store()
        for g, r in pairs((s and s.rec[a]) or {}) do parts[#parts + 1] = g .. "=" .. r.h end
        for g, t in pairs((s and s.tomb[a]) or {}) do parts[#parts + 1] = g .. "x" .. t end
        table.sort(parts)
        return table.concat(parts, ";")
    end
    local function ledgerSig(led)
        return function(ns, a)
            local l = led(ns)
            local parts = {}
            for g, r in pairs(l:records(a) or {}) do parts[#parts + 1] = g .. "=" .. r.h end
            table.sort(parts)
            return table.concat(parts, ";")
        end
    end
    local orderSig = ledgerSig(function(ns) return ns.Orders.ledger end)
    local advSig = ledgerSig(function(ns) return ns.Adventure.ledger end)

    -- One measurement: viewer's page (id, ui table name) open, actor acts; the
    -- seconds until the viewer's data for the actor changed and until the open
    -- page drew after that. Returns data, page, messages the actor sent.
    local RESULTS = {}
    local function measure(w, label, o)
        local viewer, actor = w.clients[o.viewer], w.clients[o.actor]
        local v = use(viewer)
        local draws = {}
        local cur = 0
        local restore
        if o.page then
            v.Framework.open(o.page)
            local ui = v[o.ui]
            local real = ui.refresh
            ui.refresh = function(...) draws[#draws + 1] = cur; return real(...) end
            restore = function() ui.refresh = real end
        end
        local before = o.sig(v, o.author)
        local ns = use(actor)
        local sentBefore = #actor.client.state.sent
        o.act(ns)
        local dataAt, pageAt
        local t = 0
        while t < (o.limit or 120) do
            cur = t + 0.5
            run(w, 0.5)
            t = t + 0.5
            if not dataAt and o.sig(use(viewer), o.author) ~= before then dataAt = t end
            if dataAt and o.page and not pageAt then
                for _, d in ipairs(draws) do if d >= dataAt then pageAt = d; break end end
            end
            if dataAt and (pageAt or not o.page) then break end
        end
        if restore then restore() end
        local sent = #actor.client.state.sent - sentBefore
        RESULTS[#RESULTS + 1] = { label = label, data = dataAt, page = pageAt, quick = o.quick, sent = sent }
        realPrint(string.format("     D25 %-22s data %5s s, page %5s s, %d messages", label,
            dataAt and string.format("%.1f", dataAt) or "-", pageAt and string.format("%.1f", pageAt) or "-", sent))
        if MEASURE_ONLY then
            -- GF_D25_MEASURE=1: only the numbers (the table in the notes, also on old code).
        elseif o.quick then
            ok(dataAt and dataAt <= QUICK, label .. ": 乙's data within " .. QUICK .. " s: " .. tostring(dataAt))
            if o.page then ok(pageAt and pageAt <= QUICK + 1, label .. ": 乙's open page within " .. (QUICK + 1) .. " s: " .. tostring(pageAt)) end
        else
            ok(dataAt and dataAt <= (o.most or 40), label .. ": arrives: " .. tostring(dataAt))
        end
        run(w, o.settle or 35) -- the next measurement starts quiet
        return dataAt, pageAt
    end

    ---------------------------------------------------------------------------
    -- 1. Each kind: 甲 (or 丙) acts, the other sees it.
    ---------------------------------------------------------------------------

    test("GF-001-D25 1 one action by hand reaches the other member's data and open page within about 3 s", done(function()
        local w = world()
        -- 訂單: 丙 orders from 甲; 甲 takes it, proposes a change, 丙 cancels a second one, 甲 delivers.
        local id, id2
        measure(w, "訂單 下單", { actor = "C", viewer = "A", author = CID, sig = orderSig, page = "orders", ui = "OrdersUI", quick = true,
            act = function(ns) id = ns.Orders.place({ recipe = RECIPES[1], item = 5000, skill = SKILL, qty = 1, crafter = AID, price = 100 }) end })
        ok(id and use(w.clients.A).Orders.get(id), "甲 has the order")
        measure(w, "訂單 接單", { actor = "A", viewer = "C", author = AID, sig = orderSig, page = "orders", ui = "OrdersUI", quick = true,
            act = function(ns) ok(ns.Orders.crafter(ns.Orders.get(id), "accept"), "甲 accepts") end })
        measure(w, "訂單 改單（提出修改）", { actor = "A", viewer = "C", author = AID, sig = orderSig, page = "orders", ui = "OrdersUI", quick = true,
            act = function(ns) ok(ns.Orders.crafter(ns.Orders.get(id), "propose", { price = 150, reason = "材料漲價" }), "甲 proposes") end })
        use(w.clients.C)
        id2 = w.clients.C.ns.Orders.place({ recipe = RECIPES[2], item = 5001, skill = SKILL, qty = 1, crafter = AID, price = 50 })
        run(w, 35)
        measure(w, "訂單 取消", { actor = "C", viewer = "A", author = CID, sig = orderSig, page = "orders", ui = "OrdersUI", quick = true,
            act = function(ns) ok(ns.Orders.customer(id2, "cancel"), "丙 cancels") end })
        measure(w, "訂單 完成（已交付）", { actor = "A", viewer = "C", author = AID, sig = orderSig, page = "orders", ui = "OrdersUI", quick = true,
            act = function(ns) ok(ns.Orders.crafter(ns.Orders.get(id), "delivered"), "甲 delivered") end })
        -- 冒險單: 甲 opens, 丙 signs up, 甲 changes the ticket, 甲 cancels.
        local tid
        measure(w, "冒險單 開單", { actor = "A", viewer = "C", author = AID, sig = advSig, page = "adventure", ui = "AdventureUI", quick = true,
            act = function(ns) tid = ns.Adventure.open({ dungeon = "smg", leaderRole = "d" }) end })
        measure(w, "冒險單 報名", { actor = "C", viewer = "A", author = CID, sig = advSig, page = "adventure", ui = "AdventureUI", quick = true,
            act = function(ns) ok(ns.Adventure.worker(tid, "apply"), "丙 signs up") end })
        measure(w, "冒險單 改單／時段", { actor = "A", viewer = "C", author = AID, sig = advSig, page = "adventure", ui = "AdventureUI", quick = true,
            act = function(ns) ok(ns.Adventure.editTicket(tid, { dungeon = "smg", leaderRole = "d", note = "晚點開" }), "甲 edits") end })
        measure(w, "冒險單 取消", { actor = "A", viewer = "C", author = AID, sig = advSig, page = "adventure", ui = "AdventureUI", quick = true,
            act = function(ns) ok(ns.Adventure.leader(tid, "cancel"), "甲 cancels") end })
        -- 調貨所: 丙 posts a need with terms, ends it.
        local lid
        measure(w, "調貨所 刊登＋交易條件", { actor = "C", viewer = "A", author = CID, sig = shareSig, page = "supply", ui = "SupplyUI", quick = true,
            act = function(ns)
                local l = ns.SupplyListings.create({ itemID = ITEM, direction = "need", category = "material", quantity = 5, days = 14 })
                ok(l, "丙 posts")
                lid = l and l.id
            end })
        measure(w, "調貨所 下架", { actor = "C", viewer = "A", author = CID, sig = shareSig, page = "supply", ui = "SupplyUI", quick = true,
            act = function(ns) ok(ns.SupplyListings.finish(lid, "cancelled"), "丙 ends it") end })
        -- 黑箱: 甲's note, 丙's request, 甲's approval (by hand); 甲's bags change (background).
        measure(w, "黑箱 備註", { actor = "A", viewer = "C", author = AID, sig = shareSig, page = "bank", ui = "BankUI", quick = true,
            act = function(ns) eq(ns.BankStock.setNote(ITEM, "一把收費 35S"), "saved", "甲 writes a note") end })
        local key
        measure(w, "黑箱 申領", { actor = "C", viewer = "A", author = CID, sig = shareSig, page = "bank", ui = "BankUI", quick = true,
            act = function(ns)
                local r
                r, key = ns.BankRequests.create({ keeper = AID, itemID = ITEM, qty = 3, purpose = "p" })
                eq(r, "ok", "丙 asks for 3")
            end })
        measure(w, "黑箱 核准", { actor = "A", viewer = "C", author = AID, sig = shareSig, page = "bank", ui = "BankUI", quick = true,
            act = function(ns) eq(ns.BankRequests.approve(key), "approved", "甲 approves") end })
        measure(w, "黑箱 庫存變動（背包）", { actor = "A", viewer = "C", author = AID, sig = shareSig, page = "bank", ui = "BankUI",
            act = function() BAG[1] = { ITEM, 15 }; wow.fire("BAG_UPDATE_DELAYED") end })
        -- 職工檔案: role (by hand), talents (by hand), 主分身 (by hand); professions,
        -- recipes and location come from the game (background).
        measure(w, "職責（主要職責）", { actor = "A", viewer = "C", author = AID, sig = shareSig, page = "roster", ui = "UI", quick = true,
            act = function(ns) ns.Profile.setMain("h") end })
        measure(w, "天賦", { actor = "A", viewer = "C", author = AID, sig = shareSig, page = "roster", ui = "UI", quick = true,
            act = function()
                local t = w.clients.A.client.state.talents
                t.nodes[#t.nodes + 1] = { id = 500, group = 13, ranks = 3 }
                wow.installTalents()
                wow.fire("TRAIT_CONFIG_UPDATED", 7001)
            end })
        measure(w, "主分身", { actor = "A", viewer = "C", author = AID, sig = shareSig, page = "roster", ui = "UI", quick = true,
            act = function(ns) eq(ns.Alts.setMain(GUID.B), true, "甲 names 乙 main") end })
        measure(w, "配方（專業視窗讀到）", { actor = "A", viewer = "C", author = AID, sig = shareSig,
            act = function(ns) ns.Share.ownRecord("R" .. SKILL, ns.Share.encodeValue("R" .. SKILL, { 2149, 2152, 2153, 2160 })) end })
        measure(w, "專業技能點", { actor = "A", viewer = "C", author = AID, sig = shareSig,
            act = function()
                local p = w.clients.A.client.state.player
                p.professions[1][3] = (p.professions[1][3] or 0) + 1
                wow.fire("SKILL_LINES_CHANGED")
            end })
        measure(w, "位置（換區域）", { actor = "A", viewer = "C", author = AID, sig = shareSig, most = 320,
            act = function()
                w.clients.A.client.state.zone = "奧格瑪"
                wow.fire("ZONE_CHANGED_NEW_AREA")
            end })
        local lines = {}
        for _, r in ipairs(RESULTS) do
            lines[#lines + 1] = string.format("%s=%s/%s", r.label, tostring(r.data), tostring(r.page))
        end
        realPrint("     D25 summary: " .. table.concat(lines, " | "))
    end))

    ---------------------------------------------------------------------------
    -- 2. Quick repeats are merged; combat; the rate gate.
    ---------------------------------------------------------------------------

    local function sentOf(c, prefix, from)
        local n = 0
        for i = (from or 0) + 1, #c.client.state.sent do
            if c.client.state.sent[i].prefix == prefix then n = n + 1 end
        end
        return n
    end

    test("GF-001-D25 2 ten quick changes go out as a few messages, the last one wins", done(function()
        local w = world()
        local c = w.clients.C
        local ns = use(c)
        local l, why = ns.SupplyListings.create({ itemID = ITEM, direction = "need", category = "material", quantity = 1, days = 14 })
        ok(l, "丙 posts: " .. tostring(why))
        run(w, 40)
        local from = #c.client.state.sent
        for i = 2, 11 do
            ns = use(c)
            ok(ns.SupplyListings.update(l.id, { quantity = i, category = "material", days = 14 }), "change " .. i)
            run(w, 0.5)
        end
        ok(run(w, 40, function()
            for _, e in ipairs(use(w.clients.A).SupplyListings.activeAll()) do
                if e.a == CID and e.quantity == 11 then return true end
            end
            return false
        end), "甲 has the last quantity")
        local n = sentOf(c, "GFTKS", from)
        realPrint(string.format("     D25 ten changes in 5 s: %d GFTKS messages", n))
        ok(n >= 1 and n <= 6, "merged: " .. n)
        -- 冒險單 notes ten times in 5 s on the ledger.
        local a = w.clients.A
        ns = use(a)
        local tid = ns.Adventure.open({ dungeon = "smg", leaderRole = "d" })
        run(w, 10)
        from = #a.client.state.sent
        for i = 1, 10 do
            ns = use(a)
            ns.Adventure.editTicket(tid, { dungeon = "smg", leaderRole = "d", note = "第" .. i .. "次" })
            run(w, 0.5)
        end
        run(w, 20)
        n = sentOf(a, "GFTKA", from)
        realPrint(string.format("     D25 ten ticket edits in 5 s: %d GFTKA messages", n))
        ok(n >= 1 and n <= 10, "merged: " .. n)
        eq(use(w.clients.C).Adventure.get(tid).note, "第10次", "丙 has the last note")
    end))

    test("GF-001-D25 3 nothing goes out in combat; it goes right after", done(function()
        local w = world()
        local a = w.clients.A
        local ns = use(a)
        wow.enterCombat()
        local from = #a.client.state.sent
        eq(ns.BankStock.setNote(ITEM, "戰鬥中寫的"), "saved", "note in combat")
        ns.Profile.setMain("t")
        run(w, 20)
        eq(#a.client.state.sent - from, 0, "nothing sent in combat")
        -- 同步與診斷 says the changes are queued (GF-001-D25 line), no names.
        ns = use(a)
        local text = ns.Diag.shareText()
        ok(text:find("我的變動在排隊", 1, true) and text:find("排隊中：會友資料 [1-9]"), text)
        ok(not text:find(SHORT.A, 1, true), "no name")
        use(a)
        wow.leaveCombat()
        local took = run(w, 10, function()
            local c = use(w.clients.C)
            local d = c.Share.decoded(AID, "KSN")
            return d and d.notes and d.notes[ITEM] == "戰鬥中寫的"
        end)
        ok(took and took <= QUICK, "sent right after combat: " .. tostring(took))
        run(w, 5)
        local after = use(a).Diag.speedText()
        ok(after:find("最近一次送出：%d+ 秒前") and after:find("我的變動都送出了", 1, true), after)
    end))

    test("GF-001-D25 4 the rate gates still hold (GFTKS 8 then 0.9/s, ledgers 6 then 0.5/s; client: 10 then 1/s a prefix)", done(function()
        local w = world()
        local a = w.clients.A
        local ns = use(a)
        run(w, 40)
        local from = #a.client.state.sent
        for i = 1, 30 do ns.Share.enqueue("S1~A~x" .. i, "ask") end
        for i = 1, 30 do ns.Orders.ledger:enqueue("L1~Z~" .. i, nil, true) end
        wow.advance(0.6)
        local s1, o1 = sentOf(a, "GFTKS", from), sentOf(a, "GFTKO", from)
        ok(s1 <= 8, "GFTKS burst at most 8: " .. s1)
        ok(o1 <= 6, "GFTKO burst at most 6: " .. o1)
        wow.advance(10)
        local s2, o2 = sentOf(a, "GFTKS", from), sentOf(a, "GFTKO", from)
        ok(s2 <= 8 + 10, "GFTKS about 0.9/s after: " .. s2)
        ok(o2 <= 6 + 6, "GFTKO about 0.5/s after: " .. o2)
        -- No second in which a prefix goes over the client's 10 messages.
        ok(s2 - s1 <= 10 and o2 - o1 <= 10, "under the client's per-prefix allowance")
    end))

    ---------------------------------------------------------------------------
    -- 3. An old client (0.16.33) and a new one.
    ---------------------------------------------------------------------------

    test("GF-001-D25 5 old (0.16.33) and new clients: orders, listings, notes, roles both ways", done(function()
        local w = world({ oldC = true })
        if OLD_DIR then realPrint("     D25: 丙 runs the real old code from GF_OLD_ADDON_DIR") end
        local c = use(w.clients.C)
        local id = c.Orders.place({ recipe = RECIPES[1], item = 5000, skill = SKILL, qty = 1, crafter = AID, price = 100 })
        ok(run(w, 30, function() return use(w.clients.A).Orders.get(id) ~= nil end), "old → new: order")
        local a = use(w.clients.A)
        a.Orders.crafter(a.Orders.get(id), "accept")
        ok(run(w, 30, function() local v = use(w.clients.C).Orders.get(id); return v and v.state ~= "waiting" end), "new → old: accepted")
        a = use(w.clients.A)
        eq(a.BankStock.setNote(ITEM, "新版寫的"), "saved", "new writes a note")
        ok(run(w, 40, function()
            local d = use(w.clients.C).Share.decoded(AID, "KSN")
            return d and d.notes and d.notes[ITEM] == "新版寫的"
        end), "new → old: note")
        a = use(w.clients.A)
        a.Profile.setMain("t")
        ok(run(w, 40, function()
            local r = use(w.clients.C).Profile.roles(GUID.A)
            return r and r.main == "t"
        end), "new → old: role")
        c = use(w.clients.C)
        ok(c.SupplyListings.create({ itemID = ITEM, direction = "offer", category = "material", quantity = 2, days = 7 }), "old posts")
        ok(run(w, 40, function()
            for _, e in ipairs(use(w.clients.A).SupplyListings.activeAll()) do if e.a == CID then return true end end
            return false
        end), "old → new: listing")
    end))
end
