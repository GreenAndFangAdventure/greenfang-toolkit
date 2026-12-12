-- GF-035-C: cross-guild listings X1 (docs/contracts/cross-guild.md §6.1, §3
-- group LX, §4, §10, §11, §14). Offline only: the channel API and the item
-- API are mocked here (made-up names, guilds and items); nothing was checked
-- in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local ME = "測試甲-測試伺服器"
    local MATE = "測試乙-測試伺服器"     -- in my guild's roster
    local OUT = "外人-別的伺服器"         -- another guild
    local LONE = "獨行俠-別的伺服器"      -- no guild
    local ITEM, ITEM2, ITEM3 = 2589, 2592, 2770
    local DAY = 86400

    ---------------------------------------------------------------------------
    -- Mocked game pieces (channel and items), removed after each test
    ---------------------------------------------------------------------------

    local function chanAPI()
        local c = { joins = {}, ids = {}, nextId = 5 }
        JoinTemporaryChannel = function(name)
            c.joins[#c.joins + 1] = name
            c.ids[name:lower()] = c.nextId
            c.nextId = c.nextId + 1
        end
        LeaveChannelByName = function(name) c.ids[tostring(name):lower()] = nil end
        GetChannelName = function(name)
            local id = c.ids[tostring(name):lower()]
            if id then return id, name end
            return 0, nil
        end
        GetChannelList = function()
            local r = {}
            for i = 1, 3 do r[#r + 1] = i; r[#r + 1] = "頻道" .. i; r[#r + 1] = false end
            for n, id in pairs(c.ids) do r[#r + 1] = id; r[#r + 1] = n; r[#r + 1] = false end
            return unpack(r)
        end
        return c
    end
    local function installItems()
        local known = { [ITEM] = "測試礦", [ITEM2] = "測試皮", [ITEM3] = "測試布" }
        GetItemInfo = function(id)
            if not known[id] then return nil end
            return known[id], "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. known[id] .. "]|h|r", 1, 1, 1, "商品", "", 20, "",
                134939, 0, 7, 7, 0
        end
        C_Item = {
            GetItemIconByID = function(id) return known[id] and 134939 or nil end,
            GetItemNameByID = function(id) return known[id] end,
            RequestLoadItemDataByID = function() end,
            IsItemDataCachedByID = function(id) return known[id] ~= nil end,
            DoesItemExistByID = function() return true end,
        }
    end
    local function clear()
        JoinTemporaryChannel, LeaveChannelByName, GetChannelName, GetChannelList = nil, nil, nil, nil
        UnitIsPlayer, ChatFrameUtil = nil, nil
        GetItemInfo, C_Item = nil, nil
    end
    local function done(fn)
        return function() local okRun, err = pcall(fn); clear(); if not okRun then error(err, 0) end end
    end

    local function login(opts, saved)
        wow.reset(opts)
        chanAPI()
        installItems()
        local ns = wow.login(ADDON_DIR, saved)
        ns.CrossGuild.random = function(a) return a end
        wow.advance(70) -- the share login and Supply.start (L.start)
        return ns
    end
    local function xsent()
        local out = {}
        for _, m in ipairs(wow.state.sent) do if m.prefix == "GFTKX" then out[#out + 1] = m end end
        return out
    end
    local function lastSent(kind)
        local list = xsent()
        for i = #list, 1, -1 do
            if list[i].msg:find("^X1~" .. kind .. "~") then return list[i] end
        end
    end
    local function from(sender, text)
        wow.fire("CHAT_MSG_ADDON", "GFTKX", text, "CHANNEL", sender)
    end
    local function connect(ns)
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        local h = lastSent("H")
        ok(h, "the self check's H went out")
        from(ME, h.msg)
        wow.advance(3)
        eq(ns.CrossGuild.status().state, "ok", "connected")
    end
    local function key(ns, sender) return ns.CrossGuild.keyOf(wow.serverName(sender)) end
    local function hello(ns, sender, guild)
        from(sender, ns.CrossGuild.encode("H", { "1", "0.16.53", ns.CrossGuild.esc(guild or ""), "", "" }))
    end
    -- An outside snapshot of kind L (cut into parts when long).
    local seq = 0
    local function snapL(ns, sender, items, ver)
        local XG = ns.CrossGuild
        ver = ver or math.floor(ns.Share.serverNow())
        local text = XG.encode("L", { ns.Share.b36(ver), table.concat(items, "^") })
        seq = seq + 1
        for _, part in ipairs(XG.cut(text, "t" .. seq)) do from(sender, part) end
    end
    local function item(ns, o)
        local t = math.floor(ns.Share.serverNow())
        local l = { id = o.id or 1, direction = o.direction or "offer", category = o.category or "material",
            itemID = o.itemID or ITEM, quantity = o.quantity or 3, createdAt = o.createdAt or (t - 60),
            expiresAt = o.expiresAt or (t + 7 * DAY), days = o.days or 7, terms = o.terms, price = o.price }
        return ns.SupplyListings.xgItem(l, o.note or "")
    end
    local function post(ns, o)
        o = o or {}
        local l, why = ns.SupplyListings.create({ itemID = o.itemID or ITEM, direction = o.direction or "need",
            category = "material", quantity = o.quantity or 5, days = o.days or 14, note = o.note, scope = o.scope,
            terms = o.terms, price = o.price })
        ok(l, "posted: " .. tostring(why))
        return l
    end
    local function lItems(msg)
        local payload = msg:match("^X1~L~[^~]*~(.*)$") or ""
        local out = {}
        for s in (payload .. "^"):gmatch("([^^]*)%^") do if s ~= "" then out[#out + 1] = s end end
        return out
    end
    local function xgRows(ns)
        local out = {}
        for _, e in ipairs(ns.SupplyUI.guildEntries()) do if e.xg then out[#out + 1] = e end end
        return out
    end

    ---------------------------------------------------------------------------
    -- Switch off: as in 0.16.53
    ---------------------------------------------------------------------------

    test("GF-035-C off: a listing is as in 0.16.53 (no scope, no LX, no GFTKX, page and form unchanged)", done(function()
        local ns = login()
        local L, UI, Share = ns.SupplyListings, ns.SupplyUI, ns.Share
        eq(ns.CrossGuild.isOn(), false, "off by default")
        local l = post(ns, { scope = "x" })
        eq(l.xg, nil, "no scope stored while off (even when asked)")
        eq(L.scopeFor("x"), nil, "scopeFor nil while off")
        wow.advance(5)
        local a = Share.selfAuthor()
        ok(Share.get(a, "L"), "the L record as before")
        eq(Share.get(a, "LX"), nil, "no LX record while off")
        local list = Share.decoded(a, "L")
        eq(#list, 1, "one listing in L")
        local v = Share.get(a, "L").v
        local fields = 0
        for _ in (v .. "."):gmatch("([^.]*)%.") do fields = fields + 1 end
        eq(fields, 9, "the 9 fields of L")
        eq(#xsent(), 0, "nothing on GFTKX")
        eq(#L.xgEntries(), 0, "no outside entries")
        eq(#xgRows(ns), 0, "the board reads only the guild")
        eq(L.setScope(l.id, "x"), false, "no scope change while off")
        eq(l.xg, nil, "still no scope")
        -- The page: the same module definition, no new pieces.
        eq(UI.def.noGuild, "supply", "noGuild as before")
        ns.Framework.open("supply")
        eq(UI.xgBar, nil, "no cross-guild filter bar")
        -- 0.16.57 (owner「加提示」): where the filter would be, a sentence and 打開跨公會.
        ok(UI.xgOffHint and UI.xgOffHint:IsShown(), "the off hint on 調貨看板")
        eq(UI.xgOffHint.label:GetText(), UI.XG_OFF_TEXT, "its sentence")
        wow.click(UI.xgOffHint.button)
        ok(ns.CrossGuildUI.window() and ns.CrossGuildUI.window():IsShown(), "打開跨公會 opens the 跨公會 window")
        ns.CrossGuildUI.window():Hide()
        UI.openForm()
        eq(UI.form().scope, nil, "no 範圍 in the form")
        eq(UI.formState.scope, nil, "form scope nil")
        UI.closeForm(true)
        UI.setTab("mine")
        UI.select(1)
        eq(UI.detail.scope, nil, "no scope button")
        for _, line in ipairs(UI.baseFor("mine")[1].tip) do ok(not line:find("範圍", 1, true), "no 範圍 line: " .. line) end
        local saved = wow.logout()
        eq(saved.GreenFangToolkitDB.xg, nil, "no db.xg saved")
    end))

    test("GF-035-C off without a guild: the page still says its one sentence", done(function()
        local ns = login({ inGuild = false })
        eq(ns.SupplyUI.def.noGuild, "supply", "closed as before")
        ok(ns.Framework.closedText(ns.SupplyUI.def), "the sentence")
    end))

    ---------------------------------------------------------------------------
    -- Group LX (contract §3)
    ---------------------------------------------------------------------------

    test("GF-035-C LX: ids of the 不限定 listings, L keeps 9 fields, an older client drops LX", done(function()
        local ns = login()
        local L, Share = ns.SupplyListings, ns.Share
        connect(ns)
        local l1 = post(ns, { scope = "x" })
        local l2 = post(ns, { itemID = ITEM2, scope = "g" })
        wow.advance(5)
        local a = Share.selfAuthor()
        eq(l1.xg, true, "不限定")
        eq(l2.xg, nil, "只在公會內")
        eq(Share.get(a, "LX").v, Share.b36(l1.id), "LX = the 不限定 id")
        ok(Share.isLocalGroup("LX"), "LX is local (GF Sync leaves it out)")
        local v = Share.get(a, "L").v
        for item in (v .. ","):gmatch("([^,]*),") do
            local n = 0
            for _ in (item .. "."):gmatch("([^.]*)%.") do n = n + 1 end
            eq(n, 9, "9 fields per listing in L")
        end
        eq(#Share.decoded(a, "L"), 2, "both listings in L for the guild")
        local set = L.decodeScope(nil, Share.get(a, "LX").v)
        ok(set[l1.id] and not set[l2.id], "decoded")
        eq(L.decodeScope(nil, "1,1"), nil, "duplicate id rejected")
        -- 0.16.53 knows no codec for LX: Share.offer refuses it (validGroup).
        for _, c in ipairs(Share.codecs) do
            if c.name ~= "LISTING-SCOPE" then eq(c.match("LX"), false, tostring(c.name) .. " does not match LX") end
        end
        local mineCodec
        for i, c in ipairs(Share.codecs) do if c.name == "LISTING-SCOPE" then mineCodec = i end end
        ok(mineCodec, "the LX codec is registered")
        local saved = table.remove(Share.codecs, mineCodec)
        local res = Share.offer("Player-1234-0000AAAA", "LX", math.floor(Share.serverNow()), Share.hash("1"), "1", true)
        table.insert(Share.codecs, mineCodec, saved)
        eq(res, "invalid", "an older client drops LX")
        eq(Share.offer("Player-1234-0000AAAA", "LX", math.floor(Share.serverNow()), Share.hash("1"), "1", true), "new",
            "this client keeps it")
    end))

    ---------------------------------------------------------------------------
    -- Scope: default, change after posting, withdraw (contract §11)
    ---------------------------------------------------------------------------

    test("GF-035-C scope: default from the setting, change after posting, 改回只在公會內 and 取消 withdraw", done(function()
        local ns = login()
        local L, XG = ns.SupplyListings, ns.CrossGuild
        connect(ns)
        eq(XG.defaultScope("L"), "g", "default 只在公會內")
        local l = post(ns)
        eq(l.xg, nil, "new listing: 只在公會內")
        wow.advance(5)
        local m = lastSent("L")
        ok(not m or #lItems(m.msg) == 0, "nothing outside")
        XG.setScope("L", "x")
        local l2 = post(ns, { itemID = ITEM2 })
        eq(l2.xg, true, "the setting says 不限定")
        wow.advance(5)
        m = lastSent("L")
        ok(m, "an L snapshot went out")
        eq(#lItems(m.msg), 1, "one item")
        local id = L.xgParse(lItems(m.msg)[1])
        eq(id, l2.id, "the 不限定 one")
        -- Change the first one after posting.
        ok(L.setScope(l.id, "x"), "改成不限定")
        wow.advance(5)
        eq(#lItems(lastSent("L").msg), 2, "both outside")
        eq(ns.Share.get(ns.Share.selfAuthor(), "LX").v, ns.Share.b36(l.id) .. "," .. ns.Share.b36(l2.id), "LX follows")
        -- Back to 只在公會內: withdrawn outside.
        ok(L.setScope(l.id, "g"), "改回只在公會內")
        wow.advance(5)
        eq(#lItems(lastSent("L").msg), 1, "one left outside")
        -- 取消: withdrawn.
        ok(L.finish(l2.id, "cancelled"), "取消")
        wow.advance(5)
        eq(#lItems(lastSent("L").msg), 0, "empty snapshot = withdrawn")
        eq(ns.Share.get(ns.Share.selfAuthor(), "LX").v, "", "LX empty")
        eq(L.setScope(l2.id, "x"), false, "an ended listing has no scope to change")
        -- Edit with the form's scope.
        local l3 = post(ns, { itemID = ITEM3, scope = "g" })
        eq(l3.xg, nil, "form chose 只在公會內")
        ok(L.update(l3.id, { quantity = 2, category = "material", days = 7, scope = "x" }), "edited to 不限定")
        eq(l3.xg, true, "now 不限定")
        -- Switching cross-guild off sends the withdrawal (X0) and LX empties on the next change.
        XG.setOn(false)
        wow.advance(10)
        ok(L.renew(l3.id), "a change while off")
        wow.advance(5)
        eq(ns.Share.get(ns.Share.selfAuthor(), "LX").v, "", "LX empty while off")
    end))

    ---------------------------------------------------------------------------
    -- What goes out (contract §6.1) and what never does
    ---------------------------------------------------------------------------

    test("GF-035-C snapshot: only the fields of §6.1, the note checked, round trip", done(function()
        local ns = login()
        local L, XG = ns.SupplyListings, ns.CrossGuild
        connect(ns)
        local l = post(ns, { scope = "x", direction = "offer", quantity = 7, note = "換皮也可", terms = "price", price = 12345 })
        local bad = post(ns, { itemID = ITEM2, scope = "x", note = "看www.example.com" })
        wow.advance(5)
        local items = lItems(lastSent("L").msg)
        eq(#items, 1, "the blocked note keeps its listing in the guild")
        local f = {}
        for x in (items[1] .. ";"):gmatch("([^;]*);") do f[#f + 1] = XG.unesc(x) end
        eq(#f, 10, "ten fields")
        local id, rec = L.xgParse(items[1])
        eq(id, l.id, "id")
        eq(rec.itemID, ITEM, "item")
        eq(rec.direction, "offer", "供應")
        eq(rec.category, "material", "category")
        eq(rec.quantity, 7, "quantity")
        eq(rec.terms, "price", "terms")
        eq(rec.price, 12345, "price")
        eq(rec.note, "換皮也可", "note")
        eq(rec.expiresAt, l.expiresAt, "end")
        local keys = {}
        for k in pairs(rec) do keys[#keys + 1] = k end
        table.sort(keys)
        eq(table.concat(keys, ","), "category,createdAt,direction,expiresAt,id,itemID,note,price,quantity,terms",
            "nothing else (no rev, status, days, guid, name)")
        ok(not lastSent("L").msg:find(ns.Share.selfAuthor(), 1, true), "no author id in the items")
        ok(bad, "the other listing exists in the guild")
    end))

    test("GF-035-C never outside: 匿名刊登, collection lists, the radar, automatic collection", done(function()
        local ns = login()
        local L, XG = ns.SupplyListings, ns.CrossGuild
        connect(ns)
        local l = post(ns, { scope = "x" })
        local anon = post(ns, { itemID = ITEM2, scope = "x" })
        anon.anon = true -- D-028 匿名刊登 (開發中, guild only)
        -- Collection rules, the automatic collection and the radar read
        -- Supply.entries / SupplyRules; the snapshot must not.
        local origEntries, origRules = ns.Supply.entries, ns.SupplyRules.list
        ns.Supply.entries = function()
            return { { key = "x", a = "me", own = true, itemID = ITEM3, direction = "need", qty = 9, auto = 9, t = 0 } }
        end
        ns.SupplyRules.list = { { order = { ITEM3 }, items = { [ITEM3] = true } } }
        local items = L.xgItems()
        ns.Supply.entries, ns.SupplyRules.list = origEntries, origRules
        eq(#items, 1, "only the plain listing")
        eq((L.xgParse(items[1])), l.id, "the plain one")
        for _, s in ipairs(items) do ok(not s:find(ns.Share.b36(ITEM3), 1, true), "no automatic / rule item") end
        eq(L.encodeScope({ l, anon }), ns.Share.b36(l.id), "LX leaves the anonymous one out too")
        -- Every GFTKX message: only H, Q and L kinds from this line, and L only my listing.
        ok(L.setScope(l.id, "g") and L.setScope(l.id, "x"), "a change")
        wow.advance(5)
        for _, m in ipairs(xsent()) do
            local kind = m.msg:match("^X1~(%a)~") or m.msg:match("^X1~P~")
            ok(kind == "H" or kind == "Q" or kind == "L", "kind " .. tostring(kind))
            ok(not m.msg:find(ns.Share.b36(ITEM2) .. ";", 1, true) or not m.msg:find("^X1~L~"), "no anonymous item")
        end
        -- 0.16.54: the other cross-guild lines register their own kinds too
        -- (T S D O J F C B G g Y Z); this line adds L.
        ok(XG.kinds.L, "this line registers kind L")
    end))

    ---------------------------------------------------------------------------
    -- Receiving (contract §4 time rules, D-029; §10.3 notes)
    ---------------------------------------------------------------------------

    test("GF-035-C parse: start, end and note rules; renewed listings still pass", done(function()
        local ns = login()
        local L = ns.SupplyListings
        local t = math.floor(ns.Share.serverNow())
        ok(L.xgParse(item(ns, {})), "a good one")
        eq(L.xgParse(item(ns, { createdAt = t + 700 })), nil, "start more than 10 minutes ahead")
        ok(L.xgParse(item(ns, { createdAt = t + 500, expiresAt = t + DAY })), "start within 10 minutes")
        eq(L.xgParse(item(ns, { createdAt = t - DAY, expiresAt = t - DAY })), nil, "end not after start")
        eq(L.xgParse(item(ns, { createdAt = t - 60, expiresAt = t - 60 + 30 * DAY + 3601, days = 31 })), nil,
            "end past start + 30 days + 1 hour")
        ok(L.xgParse(item(ns, { createdAt = t - 60, expiresAt = t - 60 + 30 * DAY + 3600, days = 31 })), "exactly the slack")
        eq(L.xgParse(item(ns, { createdAt = t - 10 * DAY, expiresAt = t - 1 })), nil, "already ended")
        eq(L.xgParse(item(ns, { note = "www.example.com" })), nil, "web address")
        eq(L.xgParse(item(ns, { note = "代練找我" })), nil, "power levelling")
        eq(L.xgParse(item(ns, { quantity = 1000 })), nil, "quantity")
        eq(L.xgParse("1;o;m;" .. ns.Share.b36(ITEM)), nil, "too few fields")
        ok(L.xgParse(item(ns, {}) .. ";extra;more"), "new fields at the end are ignored")
        local id, rec = L.xgParse(item(ns, { terms = nil }))
        ok(id and rec.terms == nil, "no terms = 未標示")
        -- A listing renewed long after it was made: start = its current period.
        local old = { id = 3, direction = "need", category = "material", itemID = ITEM, quantity = 1,
            createdAt = t - 40 * DAY, expiresAt = t + 14 * DAY, days = 14 }
        ok(L.xgParse(L.xgItem(old, "")), "renewed listing passes")
    end))

    test("GF-035-C board: outside listings merge into 調貨看板 with source, filter, black list and the cap", done(function()
        local ns = login()
        local L, XG, UI = ns.SupplyListings, ns.CrossGuild, ns.SupplyUI
        connect(ns)
        hello(ns, OUT, "別的公會")
        hello(ns, LONE, "")
        wow.advance(11)
        snapL(ns, OUT, { item(ns, { id = 1, itemID = ITEM, direction = "offer", note = "便宜賣" }) })
        snapL(ns, LONE, { item(ns, { id = 7, itemID = ITEM, direction = "need" }) })
        snapL(ns, MATE, { item(ns, { id = 2, itemID = ITEM2 }) })
        wow.advance(2)
        local rows = xgRows(ns)
        eq(#rows, 2, "two outside entries (a guild mate's from the channel is dropped)")
        local byA = {}
        for _, e in ipairs(rows) do byA[e.xg.author] = e end
        local eo = byA[key(ns, OUT)]
        ok(eo, "其他公會")
        eq(eo.manual.note, "便宜賣", "note")
        ok(tostring(eo.member.name):find("外人", 1, true), "聯絡 whispers the sender's name: " .. tostring(eo.member.name))
        eq(eo.member.online, true, "heard just now = 在線")
        ok(eo.xg.label:find("其他公會", 1, true), "source tag: " .. eo.xg.label)
        ok(byA[key(ns, LONE)].xg.label:find("沒有公會", 1, true), "沒有公會")
        -- One item row on the board with both (Supply.view, the same rules).
        local view = ns.Supply.view("board", UI.guildEntries())
        local it
        for _, x in ipairs(view) do if x.itemID == ITEM then it = x end end
        ok(it, "the item row")
        eq(#it.offers, 1, "one 供應")
        eq(#it.needs, 1, "one 徵求")
        -- My own listing of the same item stays mine.
        post(ns, { scope = "x" })
        view = ns.Supply.view("board", UI.guildEntries())
        for _, x in ipairs(view) do if x.itemID == ITEM then it = x end end
        ok(it.mineNeed, "my own 徵求 on the same row")
        -- Filter (contract §1): 其他公會 off.
        XG.setFilter("o", false)
        eq(#xgRows(ns), 1, "其他公會 filtered out")
        XG.setFilter("o", true)
        -- Black list (contract §10.1): left out unless 顯示黑名單.
        ok(XG.addBlack(key(ns, OUT), "不守信"), "black-listed")
        eq(#xgRows(ns), 1, "the black-listed one is gone")
        XG.setFilter("b", true)
        eq(#xgRows(ns), 2, "顯示黑名單 brings it back")
        XG.setFilter("b", false)
        XG.removeBlack(key(ns, OUT))
        -- Stranger cap: 10 per author.
        wow.advance(11)
        local many = {}
        for i = 1, 12 do many[i] = item(ns, { id = i, itemID = 100000 + i }) end
        snapL(ns, OUT, many)
        wow.advance(2)
        local n = 0
        for _, e in ipairs(xgRows(ns)) do if e.xg.author == key(ns, OUT) then n = n + 1 end end
        eq(n, 10, "at most 10 from one stranger")
        -- Withdrawn: an empty snapshot.
        wow.advance(11)
        snapL(ns, OUT, {})
        wow.advance(2)
        eq(#xgRows(ns), 1, "withdrawn")
    end))

    ---------------------------------------------------------------------------
    -- Without a guild (D-030 補充: 自己開單只能選不限定; db.xg.own)
    ---------------------------------------------------------------------------

    test("GF-035-C no guild: listings in db.xg.own.L, always 不限定, the page opens", done(function()
        local ns = login({ inGuild = false })
        local L, XG, UI = ns.SupplyListings, ns.CrossGuild, ns.SupplyUI
        connect(ns)
        eq(XG.defaultScope("L"), "x", "no guild: 不限定")
        local l = post(ns, { scope = "g" })
        eq(l.xg, true, "forced 不限定")
        eq(L.scopeOf(l), "x", "scope x")
        local x = XG.store(false)
        ok(x.own.L and x.own.L.list[l.id] == l, "stored in db.xg.own.L")
        local s = ns.Supply.db()
        for _, m in pairs(s.listings) do
            for _, v in pairs(type(m) == "table" and m.list or {}) do ok(v ~= l, "not in the guild listings") end
        end
        eq(L.setScope(l.id, "g"), false, "只在公會內 refused without a guild")
        wow.advance(5)
        eq(#lItems(lastSent("L").msg), 1, "sent outside")
        eq(UI.def.noGuild, nil, "the page opens while cross-guild is on")
        eq(ns.Framework.closedText(UI.def), nil, "no closed sentence")
        hello(ns, OUT, "別的公會")
        wow.advance(11)
        snapL(ns, OUT, { item(ns, { id = 4, itemID = ITEM2 }) })
        wow.advance(2)
        ns.Framework.open("supply")
        UI.refresh()
        eq(UI.state.failed, false, "the page reads without a guild")
        local found = false
        for _, d in ipairs(UI.state.items) do if d.itemID == ITEM2 then found = true end end
        ok(found, "the outside listing is on the board")
        UI.openForm()
        eq(UI.formState.scope, "x", "the form says 不限定")
        UI.closeForm(true)
        -- Cancel withdraws; off again: closed as before.
        ok(L.finish(l.id, "cancelled"), "取消")
        wow.advance(5)
        eq(#lItems(lastSent("L").msg), 0, "withdrawn")
        XG.setOn(false)
        eq(UI.def.noGuild, "supply", "closed again when off")
        local saved = wow.logout()
        ok(saved.GreenFangToolkitDB.xg.own.L, "my own listings kept in db.xg")
    end))

    ---------------------------------------------------------------------------
    -- The page pieces (CrossGuildUI filter bar, source tag; form 範圍)
    ---------------------------------------------------------------------------

    test("GF-035-C page: filter bar, source tag on outside rows, form 範圍, scope button", done(function()
        local ns = login()
        local L, XG, UI = ns.SupplyListings, ns.CrossGuild, ns.SupplyUI
        connect(ns)
        hello(ns, OUT, "別的公會")
        wow.advance(11)
        snapL(ns, OUT, { item(ns, { id = 1, itemID = ITEM3, note = "可議" }) })
        wow.advance(2)
        ns.Framework.open("supply")
        UI.refresh()
        ok(UI.xgBar and UI.xgBar:IsShown(), "the filter bar on 調貨看板")
        ok(not UI.xgOffHint or not UI.xgOffHint:IsShown(), "no off hint while on")
        -- 0.16.58 (owner screenshot): the bar ends before 手動刊登 (labelWidth is the upper estimate).
        ok(UI.XG_BAR_X + UI.xgBar:GetWidth() - UI.XG_BAR_GAP + UI.XG_BAR_ROOM <= UI.SWITCH_X.name,
            "filter bar ends " .. UI.XG_BAR_ROOM .. " px before 手動刊登: " .. (UI.XG_BAR_X + UI.xgBar:GetWidth()))
        local idx
        for i, d in ipairs(UI.state.items) do if d.itemID == ITEM3 then idx = i end end
        ok(idx, "the outside row")
        UI.select(idx)
        UI.drawDetail()
        local r = UI.detailRowList()[1]
        ok(r.xgTag and r.xgTag:IsShown(), "source tag shown")
        ok(tostring(r.xgTag:GetText()):find("其他公會", 1, true), "tag text: " .. tostring(r.xgTag:GetText()))
        eq(r.note:GetText(), "備註：可議", "the note under the tag")
        local tipHas = false
        for _, line in ipairs(r.tipLines or {}) do if line:find("來源：", 1, true) then tipHas = true end end
        ok(tipHas, "來源 in the tooltip")
        -- The form: 範圍 from the setting, then the chosen one is saved.
        UI.openForm()
        local f = UI.form()
        ok(f.scope, "範圍 in the form")
        eq(UI.formState.scope, "g", "default 只在公會內")
        wow.click(f.scope.buttons[2])
        eq(UI.formState.scope, "x", "不限定 chosen")
        UI.formState.itemID = ITEM
        f.qty:SetText("2")
        local l = UI.submitForm()
        ok(l, "posted from the form")
        eq(l.xg, true, "saved as 不限定")
        -- 我的刊登: the scope button turns it back.
        UI.setTab("mine")
        local mi
        for i, d in ipairs(UI.state.items) do if d.listing and d.listing.id == l.id then mi = i end end
        UI.select(mi)
        ok(UI.detail.scope and UI.detail.scope:IsShown(), "scope button")
        eq(UI.detail.scope:GetText(), "改成只在公會內", "its text")
        UI.toggleScope(l)
        eq(l.xg, nil, "back to 只在公會內")
        eq(UI.xgBar:IsShown(), false, "no filter bar on 我的刊登")
        -- Switched off: the pieces hide.
        XG.setOn(false)
        UI.refresh()
        eq(UI.xgBar:IsShown(), false, "filter bar hidden")
        ok(not UI.xgOffHint or not UI.xgOffHint:IsShown(), "no off hint on 我的刊登")
        UI.openForm()
        eq(UI.formState.scope, nil, "no scope in the form")
        ok(not f.scope.buttons[1]:IsShown(), "範圍 hidden")
        UI.closeForm(true)
    end))
end
