-- GF-035-F: cross-guild campfires (X4; docs/contracts/cross-guild.md §6.4,
-- §11, §14; X0 kind "F"). Offline only: the channel, the map and the group
-- are mocked here (made-up names, maps and fires); nothing was checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local ME = "測試甲-測試伺服器"
    local MATE = "測試乙-測試伺服器"         -- in my guild's roster
    local OUT = "外人-別的伺服器"             -- another guild
    local LONE = "獨行俠-別的伺服器"          -- no guild
    local MAP, MAP_NAME = 1413, "貧瘠之地"

    ---------------------------------------------------------------------------
    -- Mocks: the channel API (as gf035a), the map and world map (as gf007b)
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
            local r = { 1, "頻道1", false, 2, "頻道2", false }
            for n, id in pairs(c.ids) do r[#r + 1] = id; r[#r + 1] = n; r[#r + 1] = false end
            return unpack(r)
        end
        return c
    end
    local game
    local function installGame()
        game = { pos = { x = 0.4123, y = 0.5234 }, auras = {} }
        local wm = CreateFrame("Frame", "WorldMapFrame", UIParent)
        wm:Hide()
        local canvas = CreateFrame("Frame", nil, wm)
        canvas:SetSize(1000, 700)
        wm.GetCanvas = function() return canvas end
        wm.SetMapID = function(self, id) self.mapID = id end
        wm.GetMapID = function(self) return self.mapID end
        wm.OnMapChanged = function() end
        _G.WorldMapFrame = wm
        _G.OpenWorldMap = function(id) wm:Show(); wm:SetMapID(id) end
        _G.hooksecurefunc = function(t, name, post)
            local orig = t[name]
            t[name] = function(...) local r = { orig(...) }; post(...); return unpack(r) end
        end
        _G.C_Map = {
            GetMapInfo = function(id) if id == MAP then return { mapID = id, name = MAP_NAME } end end,
            GetBestMapForUnit = function(unit) if unit == "player" then return MAP end end,
            GetPlayerMapPosition = function() return game.pos end,
            GetMapWorldSize = function(id) if id == MAP then return 4000, 2700 end end,
        }
        _G.GetTime = function() return wow.state.now end
        _G.C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return game.auras[id] end }
        game.wm = wm
    end
    local function clearAPI()
        JoinTemporaryChannel, LeaveChannelByName, GetChannelName, GetChannelList = nil, nil, nil, nil
        _G.IsInInstance, _G.IsInRaid, _G.GetNumGroupMembers = nil, nil, nil
        _G.WorldMapFrame, _G.OpenWorldMap, _G.C_UnitAuras = nil, nil, nil
    end
    local function done(fn) return function() local okRun, err = pcall(fn); clearAPI(); if not okRun then error(err, 0) end end end

    local function login(saved)
        wow.reset()
        installGame()
        local ns = wow.login(ADDON_DIR, saved)
        ns.CrossGuild.random = function(a) return a end
        return ns
    end
    local function xsent(kind)
        local out = {}
        for _, m in ipairs(wow.state.sent) do
            if m.prefix == "GFTKX" and (not kind or m.msg:find("^X1~" .. kind .. "~")) then out[#out + 1] = m end
        end
        return out
    end
    local function lastSent(kind)
        local list = xsent(kind)
        return list[#list]
    end
    local function from(sender, text)
        wow.fire("CHAT_MSG_ADDON", "GFTKX", text, "CHANNEL", sender)
    end
    local function connect(ns)
        chanAPI()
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
    local function b36(ns, n) return ns.Share.b36(n) end
    -- An F item as a placer outside sends it.
    local function item(ns, o)
        o = o or {}
        local now = ns.Camp.now()
        local p = o.p or (now - 60)
        local e = o.e or (p + 780)
        local XG = ns.CrossGuild
        local f = { b36(ns, o.map or MAP), b36(ns, o.x or 400), b36(ns, o.y or 500), b36(ns, p), b36(ns, e),
            tostring(o.t or 2), o.objs or "" }
        for i, v in ipairs(f) do f[i] = XG.esc(v) end
        return table.concat(f, ";")
    end
    local verSeq = 0
    local function fire(ns, sender, it)
        verSeq = verSeq + 1
        wow.advance(11) -- the core's 10 s per sender and kind
        from(sender, "X1~F~" .. b36(ns, ns.Share.serverNow() + verSeq) .. "~" .. (it or ""))
    end
    local function outsideFires(ns)
        local out = {}
        for _, f in ipairs(ns.Camp.fires()) do if f.xg then out[#out + 1] = f end end
        return out
    end
    -- Parse my F item (the fields as the receiver reads them).
    local function fields(ns, msg)
        local XG = ns.CrossGuild
        local payload = msg:match("^X1~F~[^~]*~(.*)$")
        local f = {}
        for v in (payload .. ";"):gmatch("([^;]*);") do f[#f + 1] = XG.unesc(v) end
        return f, payload
    end

    ---------------------------------------------------------------------------
    -- Switch off: as in 0.16.53
    ---------------------------------------------------------------------------

    test("GF-035-F off: my fire sends no GFTKX, an F is ignored, fires and diag as before, no db.xg", done(function()
        chanAPI()
        local ns = login()
        local C = ns.Camp
        eq(ns.CrossGuild.isOn(), false, "cross-guild off by default")
        eq(ns.CrossGuild.get("camp"), false, "camp to outside off by default")
        ok(ns.CrossGuild.kinds.F, "kind F registered at login (a definition only)")
        C.placed("c", 2)
        wow.advance(120)
        eq(#xsent(), 0, "no GFTKX at all")
        from(OUT, "X1~F~" .. b36(ns, ns.Share.serverNow()) .. "~" .. item(ns))
        eq(#outsideFires(ns), 0, "no outside fire")
        eq(C.xgActive(), false, "not active")
        eq(#C.xgReports(), 0, "no outside reports")
        local r1, r2 = C.reports(), C.allReports()
        eq(#r1, #r2, "allReports is the members' reports")
        for _, f in ipairs(C.fires()) do
            eq(f.xg, nil, "no xg field"); eq(f.xgN, nil, "no xgN"); eq(f.outside, nil, "no outside field")
        end
        ok(not C.diagText():find("公會外", 1, true), "diag text as before")
        eq(C.xgChanged(), false, "xgChanged does nothing")
        eq(ns.db.xg, nil, "no db.xg")
        ns.Framework.open("camp")
        for _, row in ipairs(ns.CampUI.widgets.rows) do eq(row.xgColored, nil, "no row coloured") end
    end))

    test("GF-035-F on, camp to outside off (default): my fire does not go out", done(function()
        local ns = login()
        connect(ns)
        ns.Camp.placed("c", 2)
        wow.advance(120)
        eq(#xsent("F"), 0, "no F (gate camp off)")
    end))

    ---------------------------------------------------------------------------
    -- Sending
    ---------------------------------------------------------------------------

    test("GF-035-F sends my fire: map, position rounded to ~10 yards, tier, objects, end <= placing + 14 min", done(function()
        local ns = login()
        connect(ns)
        local XG, C = ns.CrossGuild, ns.Camp
        XG.set("camp", true)
        C.placed("c", 2)
        wow.advance(2)
        local m = lastSent("F")
        ok(m, "an F went out")
        eq(m.chatType, "CHANNEL", "on the channel")
        local f = fields(ns, m.msg)
        eq(#f, 7, "seven fields")
        eq(ns.Share.unb36(f[1]), MAP, "map")
        local x, y = ns.Share.unb36(f[2]), ns.Share.unb36(f[3])
        local mine = C.mine()
        -- 4000 x 2700 yards: 10 yards = 2.5 / 3.7 thousandths.
        ok(math.abs(x - mine.x) <= 2 and math.abs(y - mine.y) <= 2, "close to the spot: " .. x .. "," .. y)
        local yx = C.yards(MAP, mine.x, mine.y, x, y)
        ok(yx <= 10, "within 10 yards: " .. yx)
        eq(C.xgCoarse(MAP, 412, 523), C.xgCoarse(MAP, 413, 523), "a step of one thousandth does not show")
        local p, e = ns.Share.unb36(f[4]), ns.Share.unb36(f[5])
        eq(p, mine.placedAt, "placing time")
        ok(e > p and e <= p + C.BASE, "end within 14 minutes of placing")
        eq(f[6], "2", "tier")
        local payload = select(2, fields(ns, m.msg))
        ok(not payload:find("測試", 1, true), "no name in the item (who sits there, who placed it)")
        -- The heartbeat: 60 s, checked by the core's minute loop (so 60 to 120 s apart).
        local n = #xsent("F")
        wow.advance(121)
        ok(#xsent("F") > n, "heartbeat within two minutes")
        -- No new snapshot for an unchanged fire on every aura change.
        eq(C.xgChanged(), false, "same item: nothing queued")
    end))

    test("GF-035-F withdraw: sharing off, camp off, the fire out each send an empty F", done(function()
        local ns = login()
        connect(ns)
        local XG, C = ns.CrossGuild, ns.Camp
        XG.set("camp", true)
        C.placed("c", 1)
        wow.advance(2)
        ok(lastSent("F").msg:match("~[^~]+$"), "a fire went out")
        -- 分享我的營火位置 off.
        C.setShare(false)
        wow.advance(20)
        ok(lastSent("F").msg:match("^X1~F~[%w]+~$"), "empty F after sharing off: " .. lastSent("F").msg)
        C.setShare(true)
        wow.advance(20)
        ok(not lastSent("F").msg:match("~$"), "back")
        -- 營火也給公會外 off.
        XG.set("camp", false)
        wow.advance(20)
        ok(lastSent("F").msg:match("~$"), "empty F after camp off")
        XG.set("camp", true)
        wow.advance(20)
        ok(not lastSent("F").msg:match("~$"), "back again")
        -- The fire went out (Campfire Nearby gone where I sat).
        C.atFire, C.atMine, C.nearbySeen = true, true, true
        eq(C.nearbyGone(), "out", "out")
        wow.advance(20)
        ok(lastSent("F").msg:match("~$"), "empty F after the fire went out")
        local n = #xsent("F")
        wow.advance(130)
        eq(#xsent("F"), n, "nothing more once empty")
    end))

    test("GF-035-F the switch off withdraws; in an instance my fire is not sent", done(function()
        local ns = login()
        connect(ns)
        local XG, C = ns.CrossGuild, ns.Camp
        XG.set("camp", true)
        C.placed("c", 1)
        wow.advance(2)
        XG.setOn(false)
        wow.advance(3)
        ok(lastSent("F").msg:match("~$"), "empty F when the switch goes off")
        -- In an instance.
        local ns2 = login()
        connect(ns2)
        ns2.CrossGuild.set("camp", true)
        _G.IsInInstance = function() return true end
        ns2.Camp.placed("c", 1)
        wow.advance(120)
        eq(#xsent("F"), 0, "no F in an instance")
    end))

    ---------------------------------------------------------------------------
    -- Receiving
    ---------------------------------------------------------------------------

    test("GF-035-F receives a fire outside: its own colour and source tag, no name unless grouped", done(function()
        local ns = login()
        connect(ns)
        hello(ns, OUT, "別的公會")
        fire(ns, OUT, item(ns, { objs = "" }))
        local list = outsideFires(ns)
        eq(#list, 1, "one outside fire")
        local f = list[1]
        eq(f.outside, true, "outside only")
        eq(f.name, ns.Camp.XG_NAME, "no name: not in my group")
        eq(f.xg.author, key(ns, OUT), "author")
        ok(f.xg.label:find("其他公會", 1, true), "X0 source tag: " .. f.xg.label)
        eq(f.mapID, MAP, "map")
        eq(f.tier, 2, "tier")
        -- My party: the name shows.
        _G.GetNumGroupMembers = function() return 1 end
        _G.IsInRaid = function() return false end
        local oldName = UnitName
        UnitName = function(unit)
            if unit == "party1" then return "外人", nil end
            return oldName(unit)
        end
        local f2 = outsideFires(ns)[1]
        UnitName = oldName
        eq(f2.name, ns.CrossGuild.short(key(ns, OUT)), "grouped: the placer's short name")
        -- The page row and the map pin.
        ns.Framework.open("camp")
        local row
        for _, r in ipairs(ns.CampUI.widgets.rows) do if r:IsShown() and r.fire and r.fire.outside then row = r end end
        ok(row, "a row for it")
        eq(row.xgColored, true, "row coloured")
        local c = ns.CampMap.XG_LABEL_COLOR
        eq(row.text._color[1], c[1], "row name in the outside colour")
        ns.CampMap.show(f)
        local pin
        for _, p in ipairs(ns.CampMap.pins()) do if p:IsShown() then pin = p end end
        ok(pin, "a pin")
        ns.CampMap.focus = nil
        ns.CampMap.refresh()
        eq(pin.border._vertex[1], ns.CampMap.XG_COLOR[1], "pin border in the outside colour")
        ok(ns.CampMap.XG_COLOR[1] ~= ns.CampMap.COLOR[1], "differs from the members' colour")
        pin:GetScript("OnEnter")(pin)
        local tagged = false
        for _, l in ipairs(GameTooltip._lines) do if tostring(l.text):find("公會外｜", 1, true) then tagged = true end end
        ok(tagged, "tooltip has the source tag")
        ok(ns.Camp.diagText():find("公會外的營火現在 1 個", 1, true), "diag")
    end))

    test("GF-035-F refuses: bad times, a member of my guild, the blacklist; only one fire per stranger", done(function()
        local ns = login()
        connect(ns)
        local XG, C = ns.CrossGuild, ns.Camp
        local now = C.now()
        hello(ns, OUT, "別的公會")
        fire(ns, OUT, item(ns, { p = now - 60, e = now - 60 + C.BASE + 1 }))
        eq(#outsideFires(ns), 0, "end after placing + 14 min: dropped whole")
        fire(ns, OUT, item(ns, { p = now + 700, e = now + 800 }))
        eq(#outsideFires(ns), 0, "placed more than 10 minutes ahead: dropped")
        fire(ns, OUT, item(ns, { p = now - 900, e = now - 100 }))
        eq(#outsideFires(ns), 0, "already out: dropped")
        fire(ns, OUT, item(ns, { p = now - 60, e = now - 70 }))
        eq(#outsideFires(ns), 0, "end before placing: dropped")
        fire(ns, OUT, item(ns, { t = 9 }))
        eq(#outsideFires(ns), 0, "tier out of range: dropped")
        eq(C.xgParse("abc"), nil, "malformed")
        -- Same guild: they come through the guild's CF, not the channel.
        fire(ns, MATE, item(ns))
        eq(#outsideFires(ns), 0, "a member's F from the channel is dropped")
        -- Two fires in one snapshot: a stranger keeps one.
        fire(ns, OUT, item(ns, { x = 100 }) .. "^" .. item(ns, { x = 900 }))
        local list = outsideFires(ns)
        eq(#list, 1, "one fire per stranger")
        eq(list[1].x, 100, "the first (newest)")
        -- Not relayed: an R of F is dropped.
        from(LONE, "X1~R~" .. XG.esc(key(ns, OUT)) .. "~F~" .. b36(ns, ns.Share.serverNow() + 99) .. "~" .. item(ns, { x = 600 }))
        eq(outsideFires(ns)[1].x, 100, "a relay of F changes nothing")
        -- Blacklist.
        XG.addBlack(key(ns, OUT), "")
        eq(#outsideFires(ns), 0, "blacklisted: filtered")
        XG.setFilter("b", true)
        eq(#outsideFires(ns), 1, "shown with the 顯示黑名單 filter")
    end))

    test("GF-035-F within 50 yards is one fire; a member's report keeps it a member's fire", done(function()
        local ns = login()
        connect(ns)
        local C = ns.Camp
        hello(ns, OUT, "別的公會")
        hello(ns, LONE, "")
        -- 4000 yards wide: 10 thousandths = 40 yards.
        fire(ns, OUT, item(ns, { x = 400, y = 500 }))
        fire(ns, LONE, item(ns, { x = 410, y = 500 }))
        local fires = C.fires()
        eq(#fires, 1, "two placers 40 yards apart: one fire")
        eq(fires[1].outside, true, "outside only")
        eq(#fires[1].names, 2, "two reports")
        fire(ns, LONE, item(ns, { x = 600, y = 500 }))
        eq(#C.fires(), 2, "800 yards apart: two fires")
        -- A member's fire at the same place (the guild record layer, faked here).
        local real = C.reports
        C.reports = function()
            return { { a = "member", name = "測試乙", mapID = MAP, x = 401, y = 501, placedAt = C.now() - 30,
                seenAt = C.now(), endAt = C.now() + 600, tier = 1, how = "c", objects = {} } }
        end
        local merged = C.fires()
        C.reports = real
        local f
        for _, g in ipairs(merged) do if g.authors.member then f = g end end
        ok(f, "the member's fire")
        eq(f.outside, false, "a member reports it: not coloured as outside")
        eq(f.names[1], "測試乙", "the member's name first")
        ok(f.xg, "the outside report is noted (tooltip tag)")
    end))

    test("GF-035-F a withdrawal removes it; one never withdrawn is gone within 14 minutes", done(function()
        local ns = login()
        connect(ns)
        local C = ns.Camp
        hello(ns, OUT, "別的公會")
        fire(ns, OUT, item(ns))
        eq(#outsideFires(ns), 1, "shown")
        fire(ns, OUT, "")
        eq(#outsideFires(ns), 0, "empty F: withdrawn")
        -- Placed 5 minutes ahead (allowed), end at placing + 14 min: kept 14 min from receipt at most.
        local now = C.now()
        fire(ns, OUT, item(ns, { p = now + 300, e = now + 300 + C.BASE }))
        eq(#outsideFires(ns), 1, "shown again")
        wow.advance(C.BASE - 20)
        eq(#outsideFires(ns), 1, "still there before 14 minutes")
        wow.advance(30)
        eq(#outsideFires(ns), 0, "gone within 14 minutes of receipt")
    end))
end
