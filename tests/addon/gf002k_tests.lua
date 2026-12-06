-- GF-002-K (owner 2026-12-03: the picker had only the 25 classic dungeons):
-- the nine new five-player dungeons of WoW Forever (Blizzard's announcement
-- 24301455, names and levels as published) are in AdventureData. They have
-- no instance ID and no LFGIcon art: Adv.currentDungeon finds them by name
-- (the longest name wins: 奧卡茲監獄 is not 監獄), GameIcons draws the key.
-- An older client that gets one of the new ids keeps the ticket and shows
-- the raw id. Offline only; not checked in the Forever client. Made-up data.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local B = "0000-0000000B"
    local NEW = {
        { "thanes", "族長之廳", 13, 18, 3065 }, { "lordr", "羅德隆廢墟", 15, 20, 2999 },
        { "excav", "挖掘場：濕地", 24, 29, 2998 }, { "dalaran", "達拉然城", 28, 33, 2959 },
        { "drowned", "沉沒之城", 35, 40, 2970 }, { "kroldok", "克羅多克要塞", 40, 45, 3039 },
        { "alcaz", "奧卡茲監獄", 48, 53, 2994 }, { "blackmaw", "黑喉要塞", 55, 60, 2974 },
        { "shaper", "塑造者殿堂", 58, 60, 3001 },
    }

    local function login()
        wow.reset({})
        local ns = wow.login(ADDON_DIR)
        ns.Adventure.resetSession(); ns.Orders.resetSession()
        return ns
    end
    local function peer(ns, a, g, list, t)
        local v = ns.Adventure.encodeList(list)
        return ns.Adventure.ledger:offer(a, g, t or ns.Share.serverNow(), ns.Share.hash(v), v)
    end
    local function ticket(id, ds, t)
        return { id = id, src = "g", ver = 1, cr = t, ds = ds, qs = "", tm = "n", rt = 1, rh = 1, rd = 3,
            lr = "d", tg = 0, md = "a", st = "o", sa = t }
    end
    local function inside(name, instanceID)
        IsInInstance = function() return true end
        GetInstanceInfo = function() return name, "party", 1, "", 5, 0, false, instanceID end
    end
    local function outside() IsInInstance, GetInstanceInfo = nil, nil end
    local function ids(list) return table.concat(list or {}, ",") end

    test("GF-002-K 1 the nine Forever dungeons are in the list: official names and levels, 5 players, unique ASCII ids", function()
        local ns = login()
        local Data = ns.AdventureData
        eq(#Data.list("dungeon"), 34, "25 classic + 9 new, all on the 地城 tab")
        eq(#Data.list("raid"), 3, "GF-028-B: the three raids on the 團本 tab")
        local seen = {}
        for _, d in ipairs(Data.DUNGEONS) do
            ok(d.id:match("^[0-9a-z]+$") ~= nil, "ASCII id: " .. d.id)
            ok(not seen[d.id], "unique: " .. d.id); seen[d.id] = true
        end
        for _, n in ipairs(NEW) do
            local d = Data.byId[n[1]]
            ok(d ~= nil, "present: " .. n[1])
            eq(d.name, n[2], "name " .. n[1]); eq(d.min, n[3], "min " .. n[1]); eq(d.max, n[4], "max " .. n[1])
            ok(d.min <= d.max and d.max <= 60, "levels within 1-60: " .. n[1])
            ok(type(d.short) == "string" and d.short ~= "", "short " .. n[1])
            eq(d.category, "dungeon", "dungeon " .. n[1]); eq(d.size, 5, "5 players " .. n[1])
            -- GF-002-K3: the map ID from the client's data tables; still no LFGIcon art.
            eq(d.instance, n[5], "instance (map) ID: " .. n[1]); eq(d.icon, nil, "no LFGIcon art: " .. n[1])
            ok(d.forever, "marked forever: " .. n[1])
            local r = Data.defaultRoles(n[1]); eq(r.t .. r.h .. r.d, "113", "5-player roles " .. n[1])
            eq(Data.name(n[1]), n[2], "Data.name"); eq(Data.short(n[1]), d.short, "Data.short")
        end
        local classic = 0
        for _, d in ipairs(Data.list("dungeon")) do if not d.forever then classic = classic + 1 end end
        eq(classic, 25, "the classic 25 unchanged")
    end)

    test("GF-002-K 2 each new line sits between its neighbours by min level", function()
        local ns = login()
        local L = ns.AdventureData.DUNGEONS
        for i, d in ipairs(L) do
            if d.forever then
                if L[i - 1] then ok(L[i - 1].min <= d.min, d.id .. " after " .. L[i - 1].id) end
                if L[i + 1] then ok(d.min <= L[i + 1].min, d.id .. " before " .. L[i + 1].id) end
            end
        end
        eq(L[2].id .. "," .. L[3].id, "thanes,lordr", "13-18 and 15-20 right after 怒焰")
        local five = ns.AdventureData.list("dungeon")
        eq(five[#five].id, "shaper", "塑造者殿堂 last of the dungeons (GF-028-B: the raids after it)")
    end)

    test("GF-002-K 3 fits / forLevel / sorted with the new lines", function()
        local ns = login()
        local Data = ns.AdventureData
        ok(Data.fits("thanes", 13) and Data.fits("thanes", 10) and Data.fits("thanes", 21), "13-18 with the slack of 3")
        ok(not Data.fits("thanes", 9) and not Data.fits("thanes", 22), "outside the slack")
        ok(Data.fits("shaper", 55) and Data.fits("shaper", 60) and not Data.fits("shaper", 54), "58-60")
        ok(Data.fits("blackmaw", 52) and not Data.fits("blackmaw", 51), "55-60")
        local function has(list, id) for _, d in ipairs(list) do if d.id == id then return true end end return false end
        local at60 = Data.forLevel(60)
        ok(has(at60, "blackmaw") and has(at60, "shaper") and not has(at60, "thanes") and not has(at60, "alcaz"), "forLevel 60")
        local at30 = Data.forLevel(30)
        ok(has(at30, "excav") and has(at30, "dalaran") and not has(at30, "lordr") and not has(at30, "drowned"), "forLevel 30")
        -- sorted: the nearest range first, the list order on a tie.
        local s14 = Data.sorted("dungeon", 14)
        eq(s14[1].id .. "," .. s14[2].id .. "," .. s14[3].id, "rfc,thanes,lordr", "level 14: all three in range, list order")
        local s50 = Data.sorted("dungeon", 50, true)
        ok(has(s50, "alcaz") and not has(s50, "kroldok") and not has(s50, "thanes"), "適合我 at 50")
        for _, d in ipairs(s50) do ok(Data.fits(d.id, 50), "fits 50: " .. d.id) end
        local s42 = Data.sorted("dungeon", 42)
        local ranged = {}
        for _, d in ipairs(s42) do if d.min <= 42 and 42 <= d.max then ranged[#ranged + 1] = d.id end end
        eq(table.concat(ranged, ","), "sma,smc,rfd,kroldok,ul", "42: those in range, in list order")
        for i = 1, #ranged do eq(s42[i].id, ranged[i], "in range first: " .. ranged[i]) end
        local all = Data.sorted("dungeon", 31)
        eq(#all, 34, "全部: every line")
        local function dist(d) return 31 < d.min and d.min - 31 or 31 > d.max and 31 - d.max or 0 end
        for i = 2, #all do ok(dist(all[i - 1]) <= dist(all[i]), "nearest first: " .. all[i].id) end
        eq(Data.sorted("dungeon", nil)[2].id, "thanes", "no level: the list order")
    end)

    test("GF-002-K 4 Adv.currentDungeon finds the new dungeons by name; 奧卡茲監獄 is not the Stockades", function()
        local ns = login()
        local Adv = ns.Adventure
        for _, n in ipairs(NEW) do
            inside(n[2], 9000) -- an ID the data does not have
            eq(ids(Adv.currentDungeon()), n[1], "by name: " .. n[2])
            inside(n[2], nil)
            eq(ids(Adv.currentDungeon()), n[1], "by name, no ID: " .. n[2])
        end
        inside("暴風城監獄", nil); eq(ids(Adv.currentDungeon()), "stk", "暴風城監獄: the Stockades, not 奧卡茲監獄")
        inside("x", 34); eq(ids(Adv.currentDungeon()), "stk", "the Stockades by ID")
        inside("奧卡茲監獄", 34); eq(ids(Adv.currentDungeon()), "stk", "an ID match comes first")
        inside("達拉然", nil); eq(ids(Adv.currentDungeon()), "dalaran", "a shorter form of 達拉然城")
        inside("血色修道院", nil); eq(ids(Adv.currentDungeon()), "smg,sml,sma,smc", "the wings still share their base")
        inside("剃刀沼澤", nil); eq(ids(Adv.currentDungeon()), "rfk", "a classic name unchanged")
        inside("某個沒有的地方", nil); eq(Adv.currentDungeon(), nil, "unknown: nothing")
        inside("族", nil); eq(Adv.currentDungeon(), nil, "one character never matches")
        outside()
    end)

    test("GF-002-K 5 a ticket for a new dungeon: 完成 lights up inside it; the row and picker draw with the key art", function()
        local ns = login()
        local Adv, U, G = ns.Adventure, ns.AdventureUI, ns.GameIcons
        local id = Adv.open({ dungeon = "alcaz", leaderRole = "d" })
        local stk = Adv.open({ dungeon = "stk", leaderRole = "d" })
        ok(id and stk, "opened")
        inside("奧卡茲監獄", nil)
        Adv.onEnterWorld()
        ok(Adv.inDestination(Adv.get(id)), "inside 奧卡茲監獄")
        ok(not Adv.inDestination(Adv.get(stk)), "not the Stockades")
        outside(); Adv.onEnterWorld()
        eq(G.dungeonKey("alcaz"), "key", "no LFGIcon: the key (outside the picker and the list, GF-002-K3)")
        eq(G.dungeonKey("alcaz", true), "dungeon_alcaz", "GF-002-K3: the loading screen in the picker and the list")
        eq(G.dungeonKey("stk"), "dungeon_stk", "classic art unchanged")
        eq(U.destText(Adv.get(id)), "奧卡茲監獄", "row name"); eq(U.levelText("alcaz"), "48-53", "levels")
        U.openTicket()
        local grid = U.pickDestination(_G[U.TICKET_NAME].dest)
        wow.click(grid.filters[2])
        local cell
        for _, b in ipairs(grid.buttons) do if b.dungeon == "thanes" then cell = b end end
        ok(cell and cell:IsShown(), "族長之廳 has a cell")
        eq(cell.label:GetText(), "族長", "short label"); eq(cell.level:GetText(), "13-18", "level")
        grid:Hide()
    end)

    test("GF-002-K 6 an older client (no such line) keeps a new-dungeon ticket and shows the raw id", function()
        local ns = login()
        local Adv, Data, U = ns.Adventure, ns.AdventureData, ns.AdventureUI
        for _, n in ipairs(NEW) do Data.remove(n[1]) end
        eq(#Data.list("dungeon"), 25, "as before GF-002-K")
        local t = ns.Share.serverNow()
        peer(ns, B, "T", { ticket("t1", "thanes", t - 60) })
        local v = Adv.get("t1")
        ok(v ~= nil, "the record is taken (not refused)")
        eq(v.dungeon, "thanes", "the id kept as is")
        eq(Data.name("thanes"), "thanes", "Data.name: the raw id"); eq(Data.short("thanes"), "thanes", "Data.short")
        eq(U.destText(v), "thanes", "row"); eq(U.levelText("thanes"), "", "no levels")
        eq(ns.GameIcons.dungeonKey("thanes"), "key", "the key art")
        ok(not Data.fits("thanes", 15), "fits: false for an unknown id (unchanged)")
        local okM, why = Adv.matches(v, { dungeons = {}, quests = {}, main = "d", slots = { { now = true } } }, 15)
        eq(okM and "ok" or why, "dest", "no worker can have picked it: no match by dungeon")
        -- The same record on a client with the line: the full name.
        ns = login()
        peer(ns, B, "T", { ticket("t1", "thanes", t - 60) })
        eq(ns.AdventureUI.destText(ns.Adventure.get("t1")), "族長之廳", "new client: the name")
    end)

    -- GF-002-K2 (owner 2026-12-04): the names as the zh-TW client writes them
    -- (foreverchanges.pro and wowf.io agree); ids, levels and the wire unchanged.
    test("GF-002-K2 1 five names follow the game; ids and levels unchanged; found inside by name", function()
        local ns = login()
        local Data, Adv = ns.AdventureData, ns.Adventure
        local want = {
            { "bfd", "黑澗深淵", "黑澗淵", 24, 32, 48 }, { "stk", "暴風城監獄", "監獄", 24, 32, 34 },
            { "excav", "挖掘場：濕地", "挖掘場", 24, 29, 2998 }, { "st", "沉沒的神廟", "神廟", 50, 56, 109 },
            { "sma", "血色修道院：軍械庫", "軍械庫", 32, 42, 189 },
        }
        for _, w in ipairs(want) do
            local d = Data.byId[w[1]]
            eq(d.name, w[2], "name " .. w[1]); eq(d.short, w[3], "short " .. w[1])
            eq(d.min .. "-" .. d.max, w[4] .. "-" .. w[5], "levels unchanged " .. w[1]); eq(d.instance, w[6], "ID unchanged " .. w[1])
        end
        for _, d in ipairs(Data.DUNGEONS) do
            for _, old in ipairs({ "黑暗深淵", "黑暗淵", "阿塔哈卡神廟", "武器庫" }) do
                ok(not d.name:find(old, 1, true) and d.short ~= old, "old name gone: " .. old .. " in " .. d.id)
            end
        end
        -- Inside, with no usable ID: the client's names.
        local function at(name) inside(name, nil); return ids(Adv.currentDungeon()) end
        eq(at("黑澗深淵"), "bfd", "黑澗深淵"); eq(at("暴風城監獄"), "stk", "暴風城監獄")
        eq(at("沉沒的神廟"), "st", "沉沒的神廟 (not 沉沒之城)"); eq(at("沉沒之城"), "drowned", "沉沒之城 (not the temple)")
        eq(at("挖掘場：濕地"), "excav", "挖掘場：濕地"); eq(at("挖掘場"), "excav", "挖掘場 alone")
        eq(at("血色修道院"), "smg,sml,sma,smc", "the SM wings")
        inside("x", 34); eq(ids(Adv.currentDungeon()), "stk", "the Stockades by ID")
        outside()
        -- A ticket for st (an id every version knows) shows the new name.
        local id = Adv.open({ dungeon = "st", leaderRole = "d" })
        eq(ns.AdventureUI.destText(Adv.get(id)), "沉沒的神廟", "row name")
        eq(Data.short("sma"), "軍械庫", "short on a row")
    end)
end
