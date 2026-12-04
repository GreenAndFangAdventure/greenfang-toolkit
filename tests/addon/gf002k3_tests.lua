-- GF-002-K3 (owner 2026-12-04: 「新地城請去找對應的圖，遊戲內應該都有」): the
-- nine WoW Forever dungeons have no LFGIcon art in the client; their own new
-- loading screens stand in (file ID, then file name, then the key), cropped
-- to the middle square, only in the destination picker, the ticket list and
-- the ticket's destination, and let go when the frame hides. Their map IDs
-- (instance) come from the client's data tables of 1.60.1. The probe's
-- 「地城圖示」 section. Offline only; not checked in the Forever client.
-- Research: GreenFang_Toolkit docs/research/GF-002-K3_forever-dungeon-icons.md.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local LS = "Interface\\Glues\\LoadingScreens\\"
    local KEY = "Interface\\Icons\\INV_Misc_Key_03"
    -- id, map ID, loading screen file ID, file name (from the client's tables).
    local NINE = {
        { "thanes", 3065, 7963781, "Camelot160\\Main\\loadscreen_camelot_oldironforge" },
        { "lordr", 2999, 7963782, "Camelot160\\Main\\loadscreen_camelot_ruinsoflordaeron" },
        { "excav", 2998, 7963777, "Camelot160\\Main\\loadscreen_camelot_excavation" },
        { "dalaran", 2959, 7963775, "Camelot160\\Main\\loadscreen_camelot_dalaran" },
        { "drowned", 2970, 7963741, "Expansion0\\Main\\loadscreen_thedrownedcity_7963741" },
        { "kroldok", 3039, 7963780, "Expansion0\\Main\\loadscreen_kroldokstronghold_7963780" },
        { "alcaz", 2994, 7963734, "Expansion0\\Main\\loadscreen_alcazprison_7963734" },
        { "blackmaw", 2974, 7963784, "Expansion0\\Main\\loadscreen_blackmawhold_7963784" },
        { "shaper", 3001, 7963783, "Expansion0\\Main\\loadscreen_theshapersterrace_7963783" },
    }

    local function login(opts)
        wow.reset(opts or {})
        local ns = wow.login(ADDON_DIR)
        ns.Adventure.resetSession(); ns.Orders.resetSession()
        ns.GameIcons.reset()
        return ns
    end
    local function tex()
        local f = CreateFrame("Frame")
        return f:CreateTexture(nil, "ARTWORK"), f
    end
    local function inside(name, instanceID)
        IsInInstance = function() return true end
        GetInstanceInfo = function() return name, "party", 1, "", 5, 0, false, instanceID end
    end
    local function outside() IsInInstance, GetInstanceInfo = nil, nil end
    local function crop(t) return table.concat(t._texCoord or {}, ",") end

    test("GF-002-K3 1 the nine: map ID, loading screen file ID and name; classic lines unchanged", function()
        local ns = login()
        local Data = ns.AdventureData
        local seenArt, seenMap = {}, {}
        for _, n in ipairs(NINE) do
            local d = Data.byId[n[1]]
            eq(d.instance, n[2], "map ID " .. n[1]); eq(d.art, n[3], "file ID " .. n[1])
            eq(d.artPath, LS .. n[4], "file name " .. n[1]); eq(d.icon, nil, "no LFGIcon " .. n[1])
            ok(not seenArt[d.art] and not seenMap[d.instance], "one each: " .. n[1])
            seenArt[d.art], seenMap[d.instance] = true, true
        end
        local classic = 0
        for _, d in ipairs(Data.DUNGEONS) do
            if not d.forever then
                classic = classic + 1
                ok(d.icon and not d.art and not d.artPath, "classic: LFGIcon only: " .. d.id)
                ok(not seenMap[d.instance], "no map ID shared with a new one: " .. d.id)
            end
        end
        eq(classic, 25, "25 classic")
    end)

    test("GF-002-K3 2 candidates: file ID, file name, key; the big art only where asked", function()
        local ns = login()
        local G = ns.GameIcons
        for _, n in ipairs(NINE) do
            local art = G.ART["dungeon_" .. n[1]]
            eq(#art, 3, "three candidates " .. n[1])
            eq(art[1][1], n[3], "file ID first"); eq(art[2][1], LS .. n[4], "then the name"); eq(art[3][1], KEY, "then the key")
            ok(art[1].big and art[2].big and not art[3].big, "the two screens are big")
            eq(G.dungeonKey(n[1]), "key", "elsewhere: the key " .. n[1])
            eq(G.dungeonKey(n[1], true), "dungeon_" .. n[1], "picker / list: the screen " .. n[1])
        end
        eq(G.dungeonKey("dm"), "dungeon_dm", "classic: its LFGIcon"); eq(G.dungeonKey("dm", true), "dungeon_dm", "the same with big")
        eq(G.dungeonKey("nope", true), "key", "unknown id: the key")
        eq(G.ART.dungeon_dm[1][1], "Interface\\LFGFrame\\LFGIcon-Deadmines", "classic art unchanged")
    end)

    test("GF-002-K3 3 set: the file ID cropped to the middle square; a missing file falls through", function()
        local ns = login()
        local G = ns.GameIcons
        local t = tex()
        ok(G.set(t, G.dungeonKey("thanes", true)), "set")
        eq(t._texture, 7963781, "the file ID"); eq(crop(t), "0.3143,0.6857,0.17,0.83", "the middle square, no grey bands")
        ns = login({ missingFiles = { [7963781] = true } })
        G = ns.GameIcons
        t = tex()
        ok(G.set(t, G.dungeonKey("thanes", true)), "set by name")
        eq(t._texture, LS .. NINE[1][4], "the file name"); eq(crop(t), "0.3143,0.6857,0.17,0.83", "the same crop")
        ns = login({ missingFiles = { [7963781] = true, [LS .. NINE[1][4]] = true } })
        G = ns.GameIcons
        t = tex()
        ok(G.set(t, G.dungeonKey("thanes", true)), "the key")
        eq(t._texture, KEY, "key"); eq(crop(t), "0.08,0.92,0.08,0.92", "a square icon's crop")
        eq(t.gfBigKey, nil, "the key is not big")
    end)

    test("GF-002-K3 4 the big file is let go when its frame hides and put back when it shows", function()
        local ns = login()
        local G = ns.GameIcons
        local t, f = tex()
        G.set(t, G.dungeonKey("alcaz", true))
        eq(t._texture, 7963734, "drawn")
        f:Hide()
        eq(t._texture, nil, "hidden: no file kept")
        f:Show()
        eq(t._texture, 7963734, "shown: back")
        -- The same texture redrawn with a classic dungeon: nothing to let go.
        G.set(t, G.dungeonKey("dm", true))
        f:Hide()
        eq(t._texture, "Interface\\LFGFrame\\LFGIcon-Deadmines", "small art stays")
        f:Show()
        eq(t._texture, "Interface\\LFGFrame\\LFGIcon-Deadmines", "and is not changed on show")
        -- Hidden twice, shown once: one put back.
        G.set(t, G.dungeonKey("shaper", true))
        f:Hide(); f:Hide(); f:Show()
        eq(t._texture, 7963783, "back once")
        -- has() does not keep a file on its probe texture (nothing to see: it is
        -- cleared at once, so a second ask is the cache).
        ok(G.has(7963784), "the client has it (mock)"); ok(G.has(7963784), "cached")
    end)

    test("GF-002-K3 5 inline markup gives the file's own size and the crop in pixels", function()
        local ns = login()
        local G = ns.GameIcons
        eq(G.markup("dungeon_thanes", 24), "|T7963781:24:24:0:0:2992:1684:940:2052:286:1398|t", "the square of 2992 x 1684")
        ok(G.markup("dungeon_dm", 24):find("LFGIcon-Deadmines", 1, true) ~= nil, "classic markup unchanged")
        eq(G.markup(G.dungeonKey("thanes"), 24), G.markup("key", 24), "outside the picker: the key")
    end)

    test("GF-002-K3 6 the picker and the ticket list draw the screen; leaving the picker lets it go", function()
        local ns = login()
        local Adv, U, G = ns.Adventure, ns.AdventureUI, ns.GameIcons
        U.openTicket()
        local grid = U.pickDestination(_G[U.TICKET_NAME].dest)
        wow.click(grid.filters[2])
        local cell, dm
        for _, b in ipairs(grid.buttons) do
            if b.dungeon == "kroldok" then cell = b end
            if b.dungeon == "dm" then dm = b end
        end
        ok(cell and cell:IsShown(), "克羅多克要塞 has a cell")
        eq(cell.tex._texture, 7963780, "its loading screen")
        eq(dm.tex._texture, "Interface\\LFGFrame\\LFGIcon-Deadmines", "死亡礦坑: its LFGIcon")
        grid:Hide()
        eq(cell.tex._texture, nil, "closed: the screen let go")
        eq(dm.tex._texture, "Interface\\LFGFrame\\LFGIcon-Deadmines", "small art kept")
        -- A ticket for a new dungeon: its row draws the screen.
        local t = tex()
        U.setDest(t, { dungeon = "drowned" }, true)
        eq(t._texture, 7963741, "the list's setDest with big")
        U.setDest(t, { dungeon = "drowned" })
        eq(t._texture, KEY, "setDest elsewhere: the key")
        ok(Adv.open({ dungeon = "drowned", leaderRole = "d" }), "a ticket opens")
    end)

    test("GF-002-K3 7 inside: found by map ID first; the group finder matches by map ID", function()
        local ns = login()
        local Adv, L = ns.Adventure, ns.NativeLFG
        for _, n in ipairs(NINE) do
            inside("Some English Name", n[2])
            eq(table.concat(Adv.currentDungeon() or {}, ","), n[1], "by map ID: " .. n[1])
        end
        inside("黑喉要塞", 9999); eq(table.concat(Adv.currentDungeon() or {}, ","), "blackmaw", "unknown ID: by name still")
        outside()
        local saved = C_LFGList
        C_LFGList = { GetActivityInfoTable = function(id)
            if id == 1980 then return { mapID = 2994, fullName = "Alcaz Prison" } end
            if id == 1 then return { mapID = 36, fullName = "x" } end
        end }
        L.reset()
        eq(L.dungeonOfActivity(1980), "alcaz", "奧卡茲監獄 by map ID (an English name would not match)")
        eq(L.dungeonOfActivity(1), "dm", "classic unchanged")
        C_LFGList = saved; L.reset()
    end)

    test("GF-002-K3 8 the probe's 地城圖示 section: files, activities, where I am", function()
        local ns = login({ missingFiles = { [LS .. NINE[2][4]] = true } })
        local P = ns.Probe
        local saved = C_LFGList
        C_LFGList = { GetActivityInfoTable = function(id)
            if id == 1984 then return { mapID = 3065, minLevel = 13, maxLevelSuggestion = 20, fullName = "Hall of Thanes" } end
            if id == 1985 then return { mapID = 777, minLevel = 35, maxLevelSuggestion = 42 } end
            if id == 1986 then error("boom") end
        end }
        inside("族長之廳", 3065)
        local r = P.dungeonIcons()
        eq(r.thanes, "id:yes path:yes map:3065", "族長之廳")
        eq(r.lordr, "id:yes path:- map:2999", "a missing file name: -")
        eq(r.act1984, "map 3065 (thanes) 13-20", "activity: map and levels")
        eq(r.act1985, "map 777 (not ours) 35-42", "a map ID we do not have")
        eq(r.act1986, "err", "an error"); eq(r.act1978, "nil", "no such activity")
        ok(r.activityFields:find("mapID", 1, true) ~= nil, "field names of an activity")
        eq(r.here, "族長之廳 party 3065 (thanes)", "where I am")
        outside()
        r = P.dungeonIcons()
        eq(r.here, "not in an instance", "outside")
        C_LFGList = nil
        eq(P.dungeonIcons().activities, "no GetActivityInfoTable", "no API")
        C_LFGList = saved
        -- In the full run and its text (only from the button; not in combat).
        local run = P.run("main")
        ok(run and type(run.dungeonIcons) == "table", "section in the run")
        ok(P.text and true, "text exists")
    end)

    test("GF-002-K3 9 a line taken out loses its art; added back, it has it again", function()
        local ns = login()
        local Data, G = ns.AdventureData, ns.GameIcons
        local d = Data.byId.shaper
        Data.remove("shaper")
        eq(G.ART.dungeon_shaper, nil, "no art left behind"); eq(G.dungeonKey("shaper", true), "key", "the key")
        ok(Data.add(d), "back")
        eq(G.dungeonKey("shaper", true), "dungeon_shaper", "the screen again")
    end)
end
