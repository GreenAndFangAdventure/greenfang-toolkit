-- GF-007-B 野外營地: my campfire, the members' campfires (GFTKS group CF),
-- the world-map pins, the two switches and the first-time confirm. Several
-- simulated clients pass the GUILD / WHISPER messages a server would (the
-- way of tests/addon/gf001d16_tests.lua). Made-up names, GUIDs, maps and
-- spell answers; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local NOW = 1763370000
    local GUID = { A = "Player-0000-0000000A", B = "Player-0000-0000000B", C = "Player-0000-0000000C" }
    local AID, BID = "0000-0000000A", "0000-0000000B"
    local SUFFIX = wow.BARE and "" or "-測試伺服器"
    local SHORT = { A = "測試甲", B = "測試乙", C = "測試丙" }
    local MAP, MAP_NAME = 1413, "貧瘠之地"

    local function roster()
        return {
            { name = SHORT.A .. SUFFIX, rank = "會員", level = 32, class = "德魯伊", classToken = "DRUID",
              zone = MAP_NAME, online = true, guid = GUID.A },
            { name = SHORT.B .. SUFFIX, rank = "會長", level = 60, class = "戰士", classToken = "WARRIOR",
              zone = "奧格瑪", online = true, guid = GUID.B },
            { name = SHORT.C .. SUFFIX, rank = "會員", level = 25, class = "法師", classToken = "MAGE",
              zone = MAP_NAME, online = true, guid = GUID.C },
        }
    end
    local function player(k, noRealm)
        local p = wow.defaultPlayer()
        p.name, p.guid = SHORT[k], GUID[k]
        if k == "B" then p.level, p.class, p.classToken, p.guildRank = 60, "戰士", "WARRIOR", "會長" end
        if noRealm then p.realm = "" end
        return p
    end

    -- The game parts every client has: a map with names, my position, a world
    -- map with a canvas; auras (opts.aura = the nearby aura's table) and spells.
    local function installGame(c, opts)
        opts = opts or {}
        c.calls = { aura = 0 }
        c.pos = { x = 0.4123, y = 0.5234 }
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
            GetPlayerMapPosition = function() return c.pos end,
        }
        _G.GetTime = function() return wow.state.now end
        -- c.auras[spellID] = the aura table on me (GF-007-C: every camp aura by ID).
        c.auras = opts.auras or {}
        _G.C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
            c.calls.aura = c.calls.aura + 1
            return c.auras[id]
        end }
        _G.C_Map.GetMapWorldSize = function(id) if id == MAP then return 4000, 2700 end end
        c.wm, c.canvas = wm, canvas
    end

    local function newWorld(opts) return { clients = {}, order = {}, opts = opts or {} } end
    local function addClient(w, k, at)
        local c = { key = k, seen = 0 }
        wow.reset({ player = player(k, w.opts.noRealm and w.opts.noRealm[k]), roster = roster(), now = at or NOW,
            myRankIndex = k == "B" and 0 or 2 })
        installGame(c, w.opts.game and w.opts.game[k])
        c.ns = wow.login(ADDON_DIR)
        c.ns.Share.rand = function(a, b) return (a + b) / 2 end
        c.client = wow.captureClient()
        w.clients[k] = c
        w.order[#w.order + 1] = k
        return c
    end
    local function use(c) wow.useClient(c.client); return c.ns end

    local pending = {}
    local function collect(c)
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
                local m, from = p.m, SHORT[p.from.key] .. SUFFIX
                if m.chatType == "GUILD" then
                    for _, k in ipairs(w.order) do
                        local d = w.clients[k]
                        use(d)
                        wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "GUILD", from)
                        collect(d)
                    end
                elseif m.chatType == "WHISPER" then
                    for _, k in ipairs(w.order) do
                        local d = w.clients[k]
                        if m.target == SHORT[k] .. SUFFIX or m.target == SHORT[k] then
                            use(d)
                            wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "WHISPER", from)
                            collect(d)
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

    -- Two clients that know each other (the catch-up done).
    local function world(opts)
        local w = newWorld(opts)
        addClient(w, "A")
        addClient(w, "B")
        if opts and opts.three then addClient(w, "C") end
        run(w, 40)
        return w, w.clients.A, w.clients.B
    end
    -- 甲 places a fire with the spell; answers the confirm box (yes / no / nil: leave it).
    local function castFire(c, answer)
        local ns = use(c)
        wow.fireRaw("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1307227)
        local f = ns.Widgets.confirmFrame()
        if answer == "yes" then ok(f and f:IsShown(), "the confirm box is up"); wow.click(f.yes)
        elseif answer == "no" then ok(f and f:IsShown(), "the confirm box is up"); wow.click(f.no) end
        return ns
    end
    local function campSent(c)
        for _, m in ipairs(c.client.state.sent) do
            if tostring(m.msg):find("~" .. AID .. "~CF~", 1, true) then return true end
        end
        return false
    end
    local function openPage(ns)
        ns.Framework.open("camp")
        return ns.CampUI.widgets
    end
    local function rowTexts(wd)
        local out = {}
        -- GF-007-E: name｜map｜time, three columns now.
        for _, r in ipairs(wd.rows) do
            if r:IsShown() then out[#out + 1] = r.text:GetText() .. "｜" .. r.where:GetText() .. "｜" .. r.time:GetText() end
        end
        return out
    end
    local function shownPins(ns)
        local n = 0
        for _, p in ipairs(ns.CampMap.pins()) do if p:IsShown() then n = n + 1 end end
        return n
    end

    test("GF-007-B 1 甲 places a fire: confirm first, then 乙's list and map show it; at 0 it goes", done(function()
        local w, a, b = world()
        local ns = castFire(a)
        ok(ns.Camp.mine(), "甲's fire is recorded")
        eq(ns.Camp.lastHow, "c", "found by the spell")
        ok(not campSent(a), "nothing sent before the confirm")
        castFire(a, nil)
        wow.click(ns.Widgets.confirmFrame().yes)
        ok(ns.Camp.agreed(), "agreed")
        wow.advance(3)
        ok(campSent(a), "sent after yes")
        run(w, 10, function() use(b); return #b.ns.Camp.fires() > 0 end)
        ns = use(b)
        local fires = ns.Camp.fires()
        eq(#fires, 1, "乙 has 甲's fire")
        eq(fires[1].mapID, MAP, "map")
        eq(fires[1].x, 412, "x in 0.1 %")
        local wd = openPage(ns)
        local rows = rowTexts(wd)
        eq(rows[1], "測試甲｜貧瘠之地｜約剩 13 分", "the row")
        -- The world map on 貧瘠之地: one pin.
        b.wm:Show()
        b.wm:SetMapID(MAP)
        eq(shownPins(ns), 1, "one pin on the map")
        local p = ns.CampMap.pins()[1]
        local cw = b.canvas:GetWidth() -- (the mock gives every frame one width)
        eq(p.px, 412 / 1000 * cw, "pin x: 41.2 % across the canvas")
        -- 看地圖 on the row: opens the map there.
        b.wm:Hide()
        wow.click(wd.rows[1].map)
        ok(b.wm:IsShown() and b.wm.mapID == MAP, "看地圖 opens the map on the fire's map")
        -- Past the estimate: gone from the list and the map (the minute redraw).
        run(w, 820) -- GF-007-G: 14 minutes less 30 s
        ns = use(b)
        eq(#ns.Camp.fires(), 0, "gone from the list")
        eq(#rowTexts(ns.CampUI.widgets), 0, "no row")
        eq(shownPins(ns), 0, "no pin")
        eq(ns.CampUI.widgets.empty:GetText(), "目前沒有會友分享營火", "empty text")
        eq(ns.Share.get(AID, "CF"), nil, "the record was dropped")
    end))

    test("GF-007-B 2 the confirm said no: nothing goes out, sharing is off", done(function()
        local w, a, b = world()
        local ns = castFire(a, "no")
        wow.advance(3)
        ok(not campSent(a), "nothing sent")
        eq(ns.Camp.shareOn(), false, "sharing switched off")
        ok(not ns.Camp.agreed(), "not agreed")
        run(w, 10)
        eq(#use(b).Camp.fires(), 0, "乙 sees nothing")
        -- A second fire does not ask again (sharing is off) and sends nothing.
        ns = castFire(a)
        ok(not (ns.Widgets.confirmFrame():IsShown()), "no second box")
        wow.advance(3)
        ok(not campSent(a), "still nothing sent")
    end))

    test("GF-007-B 3 an old record (catch-up after the fire went out) is refused, not stored, not relayed", done(function()
        local w, a, b = world()
        castFire(a, "yes")
        local ns = use(a)
        local rec = ns.Share.get(AID, "CF")
        ok(rec, "甲 holds the record")
        local t, h, v = rec.t, rec.h, rec.v
        run(w, 860) -- GF-007-G: past the 14-minute estimate
        ns = use(a)
        ns.Camp.fires()
        eq(ns.Share.get(AID, "CF"), nil, "甲 dropped its own run-out record (not offered again)")
        ns = use(b)
        eq(#ns.Camp.fires(), 0, "ran out: not listed")
        eq(ns.Share.get(AID, "CF"), nil, "乙 dropped it")
        local before = ns.Camp.stats.expired
        eq(ns.Share.offer(AID, "CF", t, h, v, false, AID), "invalid", "the same old record comes again")
        eq(ns.Share.get(AID, "CF"), nil, "not stored")
        eq(ns.Camp.stats.expired, before + 1, "counted as expired once")
        eq(ns.Share.offer(AID, "CF", t, h, v, false, AID), "invalid", "and again")
        eq(ns.Camp.stats.expired, before + 1, "not counted twice")
        eq(#ns.Camp.fires(), 0, "not shown")
    end))

    test("GF-007-B 4 甲 turns sharing off: 乙 drops 甲's fire", done(function()
        local w, a, b = world()
        castFire(a, "yes")
        run(w, 10, function() use(b); return #b.ns.Camp.fires() > 0 end)
        eq(#use(b).Camp.fires(), 1, "乙 has it")
        local ns = use(a)
        local wd = openPage(ns)
        ok(wd.share.checked, "the switch shows on")
        wow.click(wd.share)
        eq(ns.Camp.shareOn(), false, "off")
        run(w, 10, function() use(b); return #b.ns.Camp.fires() == 0 end)
        ns = use(b)
        eq(#ns.Camp.fires(), 0, "乙 dropped it")
        eq(ns.Share.get(AID, "CF"), nil, "no record at 乙")
        -- Back on: the fire goes out again (still burning), no second confirm.
        ns = use(a)
        wow.click(ns.CampUI.widgets.share)
        ok(not ns.Widgets.confirmFrame():IsShown(), "no second confirm")
        run(w, 10, function() use(b); return #b.ns.Camp.fires() > 0 end)
        eq(#use(b).Camp.fires(), 1, "乙 has it again")
    end))

    test("GF-007-B 5 乙 turns the map off: only 乙's map, 甲 still shares; 看地圖 still shows that one", done(function()
        local w, a, b = world()
        castFire(a, "yes")
        run(w, 10, function() use(b); return #b.ns.Camp.fires() > 0 end)
        local ns = use(b)
        local wd = openPage(ns)
        wow.click(wd.map)
        eq(ns.Camp.mapOn(), false, "乙's map switch off")
        b.wm:Show()
        b.wm:SetMapID(MAP)
        eq(shownPins(ns), 0, "no pins on 乙's map")
        eq(#rowTexts(wd), 1, "the list still has it")
        b.wm:Hide()
        wow.click(wd.rows[1].map)
        eq(shownPins(ns), 1, "看地圖 shows the one picked")
        ns = use(a)
        ok(ns.Camp.mapOn() and ns.Camp.shareOn(), "甲's switches unchanged")
    end))

    test("GF-007-B 6 nothing detected: the button records the fire (shorter estimate)", done(function()
        local w, a, b = world()
        local ns = use(a)
        local wd = openPage(ns)
        eq(ns.CampUI.mineLines()[1], "附近沒有營火", "no fire yet")
        wow.click(wd.place)
        local m = ns.Camp.mine()
        ok(m, "recorded by the button")
        eq(m.how, "b", "how")
        eq(ns.Camp.lastHow, "b", "lastHow")
        ok(m.endAt - m.placedAt <= ns.Camp.BASE - ns.Camp.MARGIN - ns.Camp.CLOCK - ns.Camp.BUTTON_LATE, "button: the shortest")
        wow.click(ns.Widgets.confirmFrame().yes)
        ok(ns.CampUI.mineLines()[1]:find("你的營火：貧瘠之地，約剩 12 分（估計）｜由按鈕記下", 1, true), ns.CampUI.mineLines()[1])
        run(w, 10, function() use(b); return #b.ns.Camp.fires() > 0 end)
        eq(#use(b).Camp.fires(), 1, "乙 has it")
    end))

    test("GF-007-B 7 the estimate is never longer than the base; a forged long end is cut", done(function()
        local _, a = world()
        local ns = use(a)
        local C = ns.Camp
        for _, how in ipairs({ "c", "b" }) do
            local e = C.estimateEnd(NOW, how)
            ok(e - NOW < C.BASE, how .. " shorter than the base")
            ok(e - NOW >= 5 * 60, how .. " still a few minutes")
        end
        local now = C.now()
        local d = C.decode(C.encode({ mapID = MAP, x = 1, y = 2, placedAt = now, seenAt = now, endAt = now + 3600, tier = 1, how = "c" }))
        eq(d.endAt, now + C.BASE - C.MARGIN - C.CLOCK, "cut to the cap")
        -- GF-007-C: a fire only sat at may claim C.CONFIRM_TTL after its last word, no more.
        d = C.decode(C.encode({ mapID = MAP, x = 1, y = 2, seenAt = now, endAt = now + 3600, how = "s" }))
        eq(d.endAt, now + C.CONFIRM_TTL, "sat at: cut to the confirm time")
        eq(d.placedAt, nil, "no placing time")
        eq(C.decode("1a.1.2..zz.zz.1.c."), nil, "placed without a placing time refused")
        eq(C.decode("1a.1.2.zz.zz.zz.1.s."), nil, "sat at with a placing time refused")
        eq(C.decode("garbage"), nil, "garbage refused")
        eq(C.leftText(now + 59, now), "約剩不到 1 分（估計）", "under a minute")
        eq(C.leftText(now + 119, now), "約剩 1 分（估計）", "minutes rounded down")
        eq(C.leftText(now, now), nil, "0: nothing")
    end))

    test("GF-007-B 8 the receiver cannot read the realm: still gets the fire", done(function()
        local w, a, b = world({ noRealm = { B = true } })
        castFire(a, "yes")
        run(w, 20, function() use(b); return #b.ns.Camp.fires() > 0 end)
        local ns = use(b)
        eq(ns.realm(), "", "乙 has no realm name")
        eq(#ns.Camp.fires(), 1, "乙 has 甲's fire")
    end))

    test("GF-007-B 9 in combat nothing is handled: spell, aura and button", done(function()
        local welcoming = { name = "歡迎營火", spellId = 1229739, duration = 60, expirationTime = 0, auraInstanceID = 3 }
        local nearby = { name = "營火在附近", spellId = 1283391, duration = 0, expirationTime = 0, auraInstanceID = 4 }
        local w, a = world()
        local ns = use(a)
        wow.enterCombat()
        a.auras[1229739], a.auras[1283391] = welcoming, nearby
        local calls = a.calls.aura
        wow.fireRaw("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1307227)
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        eq(ns.Camp.mine(), nil, "no fire recorded in combat")
        eq(a.calls.aura, calls, "no aura read in combat")
        eq(select(2, ns.Camp.placed("b")), "combat", "the button refuses in combat")
        -- After combat the auras are read once: I sit at a fire.
        wow.leaveCombat()
        wow.advance(2)
        ok(ns.Camp.mine(), "found after combat")
        eq(ns.Camp.mine().how, "s", "sitting at it")
        eq(ns.Camp.lastHow, "s", "lastHow")
    end))

    test("GF-007-B 11 同步與診斷 says the switches, the counts and how the fire was found", done(function()
        local w, a, b = world()
        castFire(a, "yes")
        run(w, 10, function() use(b); return #b.ns.Camp.fires() > 0 end)
        local ns = use(a)
        local text = ns.Camp.diagText()
        ok(text:find("分享我的營火位置：開（已同意送出位置）", 1, true), text)
        ok(text:find("在地圖上顯示會友營火：開", 1, true), text)
        ok(text:find("這次登入送出 1 筆", 1, true), text)
        ok(text:find("上次記到營火是靠：放營火的施法", 1, true), text)
        ns = use(b)
        text = ns.Camp.diagText()
        ok(text:find("收到 1 筆", 1, true), text)
        ok(text:find("會友的營火現在 1 個", 1, true), text)
        ns.Diag.open()
        local found
        for i, h in ipairs(ns.Diag.heads()) do
            if h:GetText() == "野外營地（GF-007）" then found = ns.Diag.lines()[i]:GetText() end
        end
        ok(found and found:find("分享我的營火位置", 1, true) and found:find("營地增益：", 1, true), tostring(found))
    end))

    test("GF-007-B 12 the page: switches on by default, object list, no timer when closed", done(function()
        local _, a = world()
        local ns = use(a)
        local wd = openPage(ns)
        ok(wd.share.checked and wd.map.checked, "both switches on by default")
        eq(wd.cells[8][2]:GetText(), "營地帳篷", "the object list (製皮, first tier)")
        eq(#ns.CampData.PROFESSIONS, 12, "12 professions")
        ok(ns.Camp.isTicking(), "the minute redraw runs while the page is open")
        ns.Framework.open("roster")
        wow.advance(61)
        ok(not ns.Camp.isTicking(), "stops once nothing shows it")
        wow.advance(200)
        ok(not ns.Camp.isTicking(), "and stays stopped")
    end))

    test("GF-007-B 13 1,000 stored fires: list, sweep and pins stay quick", done(function()
        local _, a = world()
        local ns = use(a)
        local s = ns.Share.store()
        local now = ns.Camp.now()
        for i = 1, 1000 do
            local id = string.format("0001-%08X", i)
            -- (one map each: on one map, reports 50 yards apart are one fire)
            local v = ns.Camp.encode({ mapID = 2000 + i, x = 500, y = 500, placedAt = now - 60, seenAt = now - 60, endAt = now + 300, tier = 1, how = "c" })
            s.rec[id] = s.rec[id] or {}
            s.rec[id].CF = { t = now, h = ns.Share.hash(v), v = v, heardAt = now }
        end
        ns.Share.recount()
        local t0 = os.clock()
        eq(#ns.Camp.fires(), 1000, "all listed")
        local wd = openPage(ns)
        eq(#rowTexts(wd), ns.Camp.MAX_ROWS, "only the visible rows are drawn")
        ok(wd.empty:GetText():find("另有 992 個", 1, true), wd.empty:GetText())
        a.wm:Show()
        a.wm:SetMapID(2001)
        wow.advance(400)
        eq(#ns.Camp.fires(), 0, "all gone after the estimate")
        ok(os.clock() - t0 < 5, "quick: " .. (os.clock() - t0))
    end))

    ---------------------------------------------------------------------------
    -- GF-007-C: the fire I sit at (anyone's), as the CampWise / campfires
    -- AddOns do: Welcoming Campfire = sitting there; Campfire Nearby gone at
    -- the spot = it went out; gone far away = I left.
    ---------------------------------------------------------------------------

    local WELCOMING = { name = "歡迎營火", spellId = 1229739, duration = 60, expirationTime = 0, auraInstanceID = 3 }
    local NEARBY = { name = "營火在附近", spellId = 1283391, duration = 0, expirationTime = 0, auraInstanceID = 4 }
    local function sit(c)
        use(c)
        c.auras[1229739], c.auras[1283391] = WELCOMING, NEARBY
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        local f = c.ns.Widgets.confirmFrame()
        if f and f:IsShown() then wow.click(f.yes) end
        c.auras[1229739] = nil -- the minute countdown turns into Camp Benefits
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
    end
    local function rowsOf(c) use(c); return c.ns.CampUI.friendRows() end

    test("GF-007-C 1 甲 sits at a stranger's fire: 乙 sees 不明（他沒放） while 甲 stays; at the spot it goes out: gone", done(function()
        local w, a, b = world()
        sit(a)
        local ns = use(a)
        ok(ns.Camp.atFire, "甲 is at a fire")
        eq(ns.Camp.mine().how, "s", "sat at, not placed")
        eq(ns.CampUI.mineLines()[1], "你在營火旁：貧瘠之地｜每分鐘告訴會友一次", "甲's page")
        run(w, 10, function() return #rowsOf(b) > 0 end)
        eq(rowsOf(b)[1].text, "測試甲｜貧瘠之地｜不明（他沒放）", "乙's row")
        -- 甲 stays 5 minutes: confirmed every minute, so it stays at 乙.
        run(w, 300)
        eq(#rowsOf(b), 1, "still listed while 甲 confirms")
        ok(use(a).Camp.stats.sent >= 5, "sent about once a minute: " .. use(a).Camp.stats.sent)
        -- Campfire Nearby goes, 甲 has not moved: it went out.
        use(a)
        a.auras[1283391] = nil
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        eq(use(a).Camp.mine(), nil, "甲's record gone")
        run(w, 10, function() return #rowsOf(b) == 0 end)
        eq(#rowsOf(b), 0, "gone at 乙 at once")
    end))

    test("GF-007-C 2 甲 walks away: withdrawn; 甲 stops confirming: gone after the confirm time", done(function()
        local w, a, b = world()
        sit(a)
        run(w, 10, function() return #rowsOf(b) > 0 end)
        use(a)
        a.pos = { x = 0.6, y = 0.5234 } -- 0.19 of a 4000-yard map: far away
        a.auras[1283391] = nil
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        eq(a.ns.Camp.mine(), nil, "left: record gone")
        run(w, 10, function() return #rowsOf(b) == 0 end)
        eq(#rowsOf(b), 0, "乙 dropped it")
        -- Again, and this time 甲 goes quiet (the game closed): it ages out.
        a.pos = { x = 0.4123, y = 0.5234 }
        sit(a)
        run(w, 10, function() return #rowsOf(b) > 0 end)
        use(a)
        a.ns.Camp.atFire = false -- no more confirms, no withdrawal
        run(w, 100)
        eq(#rowsOf(b), 1, "still there within the confirm time")
        run(w, 80)
        eq(#rowsOf(b), 0, "gone after it")
    end))

    test("GF-007-C 3 甲 and 丙 at one fire: one row at 乙 (50 yards); 甲 placed it: the estimate shows", done(function()
        local w, a, b = world({ three = true })
        local c = w.clients.C
        castFire(a, "yes")
        c.pos = { x = 0.4140, y = 0.5240 } -- about 7 yards from 甲
        sit(c)
        run(w, 10, function() local r = rowsOf(b); return #r > 0 and r[1].text:find("等 2 人", 1, true) ~= nil end)
        local rows = rowsOf(b)
        eq(#rows, 1, "one fire")
        eq(rows[1].text, "測試甲 等 2 人｜貧瘠之地｜約剩 13 分", "both, and 甲's estimate")
        -- 丙 moves to another fire far off: two rows.
        use(c)
        c.pos = { x = 0.8, y = 0.2 }
        c.auras[1283391] = nil
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        sit(c)
        run(w, 10, function() return #rowsOf(b) == 2 end)
        eq(#rowsOf(b), 2, "two fires")
    end))

    test("GF-007-C 4 my own fire: walking off keeps it (estimate); going out at the spot withdraws it", done(function()
        local w, a, b = world()
        castFire(a, "yes")
        use(a)
        a.auras[1283391] = NEARBY
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        a.pos = { x = 0.7, y = 0.5 }
        a.auras[1283391] = nil
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        ok(a.ns.Camp.mine(), "my fire still burns after I left")
        run(w, 10, function() return #rowsOf(b) > 0 end)
        ok(rowsOf(b)[1].text:find("約剩", 1, true), rowsOf(b)[1].text)
        -- Back, and it goes out while I stand there.
        use(a)
        a.pos = { x = 0.4123, y = 0.5234 }
        a.auras[1229739], a.auras[1283391] = WELCOMING, NEARBY
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        eq(a.ns.Camp.mine().how, "c", "still my placed fire")
        a.auras[1229739], a.auras[1283391] = nil, nil
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        eq(a.ns.Camp.mine(), nil, "went out")
        run(w, 10, function() return #rowsOf(b) == 0 end)
        eq(#rowsOf(b), 0, "乙 dropped it")
    end))

    test("GF-007-C 5 what is at the camp: the Camp Benefits tooltip, only when given at this fire", done(function()
        local w, a, b = world()
        local lines = { { leftText = "獲得以下營地效果：" }, { leftText = "營地帳篷：休息經驗提高。\n砂輪：力量提高 6。" },
            { leftText = "51:00" } }
        sit(a)
        use(a)
        _G.C_TooltipInfo = { GetUnitBuffByAuraInstanceID = function(unit, id)
            if unit == "player" and id == 9 then return { lines = lines } end
        end }
        -- From an earlier fire (given before I sat down): not this camp's.
        a.auras[1229741] = { name = "營地效果", spellId = 1229741, duration = 3600,
            expirationTime = wow.state.now + 1000, auraInstanceID = 9 }
        local text = table.concat(a.ns.CampUI.mineLines(), "\n")
        ok(text:find("這個營地有：坐下拿到這裡的營地效果後列出", 1, true), text)
        -- Given now, at this fire.
        a.auras[1229741].expirationTime = wow.state.now + 3600
        text = table.concat(a.ns.CampUI.mineLines(), "\n")
        ok(text:find("這個營地有：營地帳篷、砂輪", 1, true), text)
        run(w, 65, function() use(b); local f = b.ns.Camp.fires()[1]; return f and #f.objects == 2 end)
        local f = use(b).Camp.fires()[1]
        eq(b.ns.Camp.objectNames(f.objects), "營地帳篷、砂輪", "乙 knows what is there")
        _G.C_TooltipInfo = nil
        use(a)
        _G.C_TooltipInfo = nil
    end))

    test("GF-007-C 6 auras secret (C_Secrets): nothing read, the page says so", done(function()
        local w, a = world()
        local ns = use(a)
        _G.C_Secrets = { ShouldAurasBeSecret = function() return true end }
        a.auras[1229739], a.auras[1283391] = WELCOMING, NEARBY
        local calls = a.calls.aura
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        eq(ns.Camp.mine(), nil, "nothing recorded")
        eq(a.calls.aura, calls, "no aura read")
        ok(ns.CampUI.mineLines()[2]:find("遊戲暫時不給看", 1, true), ns.CampUI.mineLines()[2])
        _G.C_Secrets = nil
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        ok(ns.Camp.mine(), "read once it is allowed")
    end))

    test("GF-007-C 7 the object table: first tier by default, all three on the button", done(function()
        local _, a = world()
        local ns = use(a)
        local wd = openPage(ns)
        eq(wd.heads[2]:GetText(), "物品", "first tier heads")
        eq(wd.cells[8][1]:GetText() .. "|" .. wd.cells[8][2]:GetText() .. "|" .. wd.cells[8][3]:GetText(), "製皮|營地帳篷|休息經驗", "製皮")
        wow.click(wd.more)
        eq(wd.heads[3]:GetText(), "第二階（140）", "three tiers")
        eq(wd.cells[8][2]:GetText() .. "|" .. wd.cells[8][3]:GetText() .. "|" .. wd.cells[8][4]:GetText(), "營地帳篷|製皮架|縫紉機", "製皮 tiers")
        eq(wd.more:GetText(), "只看第一階", "the button")
        eq(#ns.CampData.OBJECTS, 36, "36 objects (the campfires are Cooking's first tier; GF-007-G: the Horde banner last)")
        wow.click(wd.more)
        eq(wd.heads[2]:GetText(), "物品", "back")
    end))

    ---------------------------------------------------------------------------
    -- GF-007-E (owner 2026-12-03: 「會友的營地為何沒有顯示剩餘時間?」「時間獨立
    -- 出來顯示，地圖上也顯示吧」): the time in a column of its own, why there is
    -- none, the minute countdown, and the time under the map pins.
    ---------------------------------------------------------------------------
    local function tipOf(frame)
        frame._scripts.OnEnter(frame)
        local lines = {}
        for _, l in ipairs(GameTooltip._lines or {}) do lines[#lines + 1] = l.text end
        return table.concat(lines, "\n")
    end
    local function rowOf(wd, i)
        local r = wd.rows[i or 1]
        return r:IsShown() and { r.text:GetText(), r.where:GetText(), r.time:GetText() } or nil, r
    end
    local function pinOf(ns, i)
        local p = ns.CampMap.pins()[i or 1]
        return p and p:IsShown() and p or nil
    end

    test("GF-007-E 1 甲 placed, 丙 sits there: the time column counts down every minute; past the estimate 「估計時間到了」; 丙 leaves: gone", done(function()
        local w, a, b = world({ three = true })
        local c = w.clients.C
        castFire(a, "yes")
        c.pos = { x = 0.4140, y = 0.5240 } -- about 7 yards from 甲
        sit(c)
        run(w, 10, function() local r = rowsOf(b); return #r > 0 and r[1].text:find("等 2 人", 1, true) ~= nil end)
        local ns = use(b)
        local wd = openPage(ns)
        local cells, row = rowOf(wd)
        eq(table.concat(cells, "｜"), "測試甲 等 2 人｜貧瘠之地｜約剩 13 分", "three columns")
        eq(row.time._color[1], 1, "a real time is white")
        eq(wd.friendHeads.time:GetText(), "剩餘時間", "the column's head")
        eq(wd.friendHeads.map:GetText(), "地圖", "the map column's head")
        local tip = tipOf(row)
        ok(tip:find("約剩 13 分（估計）", 1, true) and tip:find(ns.Camp.TIME.leftWhy, 1, true), tip)
        ok(ns.Camp.isTicking(), "the page's minute redraw runs")
        ok(ns.Camp.nextTick() <= ns.Camp.TICK, "at most a minute apart: " .. ns.Camp.nextTick())
        -- The map: 「7 分」 under the pin, the same words in its tooltip.
        b.wm:Show()
        b.wm:SetMapID(MAP)
        local p = pinOf(ns)
        ok(p, "a pin")
        eq(p.label:GetText(), "13 分", "the time under the pin")
        eq(p.labelAt, "below", "under it")
        ok(p.label:IsShown(), "shown")
        ok(tipOf(p):find("約剩 13 分（估計）", 1, true), "the pin's tooltip has the time")
        eq(p._scripts.OnUpdate, nil, "no per-frame script on the pin")
        -- A minute later, nothing touched: both moved on by themselves.
        run(w, 61)
        ns = use(b)
        cells = rowOf(ns.CampUI.widgets)
        eq(cells[3], "約剩 12 分", "the column a minute later")
        eq(pinOf(ns).label:GetText(), "12 分", "the pin a minute later")
        -- Past 甲's estimate (13.5 minutes after placing): 丙 still sits there.
        run(w, 760)
        ns = use(b)
        cells, row = rowOf(ns.CampUI.widgets)
        ok(cells, "still listed: 丙 is there")
        eq(table.concat(cells, "｜"), "測試丙｜貧瘠之地｜估計時間到了", "the estimate ran out")
        eq(row.time._color[1], 0.75, "grey")
        tip = tipOf(row)
        ok(tip:find("剩餘時間：估計時間到了", 1, true) and tip:find(ns.Camp.TIME.pastWhy, 1, true), tip)
        eq(pinOf(ns).label:GetText(), "時間到", "the pin says so too")
        ok(tipOf(pinOf(ns)):find(ns.Camp.TIME.pastWhy, 1, true), "and its tooltip")
        -- 丙 walks off: gone at once (as before).
        use(c)
        c.pos = { x = 0.8, y = 0.2 }
        c.auras[1283391] = nil
        wow.fireRaw("UNIT_AURA", "player", {})
        wow.advance(2)
        run(w, 10, function() return #rowsOf(b) == 0 end)
        run(w, 3) -- the redraw after a change waits a second
        ns = use(b)
        eq(#rowsOf(b), 0, "gone")
        eq(rowOf(ns.CampUI.widgets), nil, "no row on the page")
        eq(pinOf(ns), nil, "no pin")
    end))

    test("GF-007-E 2 sat at only: 「不明（他沒放）」 in the column and 「不明」 under the pin, the reason in both tooltips", done(function()
        local w, a, b = world()
        sit(a)
        run(w, 10, function() return #rowsOf(b) > 0 end)
        local ns = use(b)
        local wd = openPage(ns)
        local cells, row = rowOf(wd)
        eq(table.concat(cells, "｜"), "測試甲｜貧瘠之地｜不明（他沒放）", "the row")
        eq(row.time._color[1], 0.75, "grey")
        local tip = tipOf(row)
        ok(tip:find("剩餘時間：不明（他沒放）", 1, true) and tip:find(ns.Camp.TIME.satWhy, 1, true), tip)
        b.wm:Show()
        b.wm:SetMapID(MAP)
        local p = pinOf(ns)
        eq(p and p.label:GetText(), "不明", "under the pin")
        ok(tipOf(p):find(ns.Camp.TIME.satWhy, 1, true), "the pin's tooltip says why")
        -- Nobody placed it, so it never turns into 「估計時間到了」.
        run(w, 300)
        cells = rowOf(use(b).CampUI.widgets)
        eq(cells and cells[3], "不明（他沒放）", "still 不明 five minutes on")
    end))

    test("GF-007-E 3 the words: under a minute, a withdrawn estimate is forgotten, an old one too", done(function()
        local _, a = world()
        local ns = use(a)
        local C = ns.Camp
        local now = C.now()
        local function t(f) local k, cell, pin = C.fireTime(f, now); return k .. "|" .. cell .. "|" .. pin end
        eq(t({ estimate = now + 59 }), "left|不到 1 分|<1 分", "under a minute")
        eq(t({ estimate = now + 60 }), "left|約剩 1 分|1 分", "a minute")
        eq(t({ estimate = now + 7 * 60 + 59 }), "left|約剩 7 分|7 分", "minutes rounded down (the short side)")
        eq(t({ estimate = now - 1, pastEstimate = now - 1 }), "past|估計時間到了|時間到", "ran out")
        eq(t({}), "sat|不明（他沒放）|不明", "nobody placed it")
        eq(C.fireTimeText({ estimate = now + 300 }, now), "約剩 5 分（估計）", "tooltip: the old words")
        eq(C.fireTimeText({}, now), "剩餘時間：不明（他沒放）", "tooltip: no time")
        -- Every column text fits its column at the upper estimate.
        for _, s in ipairs({ "約剩 59 分", "不到 1 分", C.TIME.sat, C.TIME.past }) do
            ok(ns.labelWidth(s) <= ns.CampUI.FCOL.time.w, s .. ": " .. ns.labelWidth(s) .. " px in " .. ns.CampUI.FCOL.time.w)
        end
        -- The memory: nothing saved, cleared with the session.
        local mem = C.pastEstimates()
        mem.X = { mapID = MAP, x = 1, y = 1, endAt = now + 100 }
        mem.Y = { mapID = MAP, x = 1, y = 1, endAt = now - C.PAST_KEEP - 1 }
        mem.Z = { mapID = MAP, x = 1, y = 1, endAt = now - 10 }
        C.reports()
        eq(mem.X, nil, "taken back before its end (no record): forgotten")
        eq(mem.Y, nil, "older than PAST_KEEP: forgotten")
        ok(mem.Z, "ran out ten seconds ago: kept")
        C.resetSession()
        eq(next(C.pastEstimates()), nil, "cleared with the session")
    end))

    test("GF-007-E 4 map: fires close together keep their words apart (under, above, else none); far ones under", done(function()
        local _, a = world()
        local ns = use(a)
        local C, M = ns.Camp, ns.CampMap
        local now = C.now()
        local fires = C.fires
        local function fire(i, x, y, est)
            return { a = "A" .. i, authors = { ["A" .. i] = true }, names = { "甲" .. i }, name = "甲" .. i, mapID = MAP,
                x = x, y = y, endAt = now + 400, estimate = est and now + est or nil, objects = {}, tier = 1 }
        end
        C.fires = function()
            return { fire(1, 500, 500, 400), fire(2, 502, 500, 200), fire(3, 504, 500), fire(4, 100, 900, 60) }
        end
        a.wm:Show()
        a.wm:SetMapID(MAP)
        local n = M.refresh()
        eq(n, 4, "four pins")
        local half = M.PIN_SIZE / 2
        local rects = {}
        for i = 1, n do
            local p = M.pins()[i]
            rects[#rects + 1] = { l = p.px - half, r = p.px + half, b = p.py - half, t = p.py + half, who = "pin " .. i }
        end
        local shownWords = 0
        for i = 1, n do
            local p = M.pins()[i]
            if p.labelAt then
                shownWords = shownWords + 1
                ok(p.label:IsShown(), "pin " .. i .. " words shown")
                rects[#rects + 1] = { l = p.labelRect.l, r = p.labelRect.r, b = p.labelRect.b, t = p.labelRect.t, who = "words " .. i }
            else
                ok(not p.label:IsShown(), "pin " .. i .. " words hidden (the tooltip has them)")
            end
        end
        for i = 1, #rects do
            for j = i + 1, #rects do
                local x, y = rects[i], rects[j]
                local hit = x.l < y.r and y.l < x.r and x.b < y.t and y.b < x.t
                -- (pins themselves may overlap: they are where the fires are)
                if x.who:find("words", 1, true) or y.who:find("words", 1, true) then
                    ok(not hit, x.who .. " and " .. y.who .. " do not overlap")
                end
            end
        end
        eq(M.pins()[1].labelAt, "below", "the first under its pin")
        eq(M.pins()[2].labelAt, "above", "the second, under taken: above")
        eq(M.pins()[4].labelAt, "below", "a far one under its pin")
        eq(M.pins()[4].label:GetText(), "1 分", "its time")
        ok(shownWords >= 3, "words shown: " .. shownWords)
        C.fires = fires
    end))

    ---------------------------------------------------------------------------
    -- GF-007-G (owner 2026-12-04, D-025; research GF-007-F §1b/§1e/§1f): making
    -- a campfire kit (the Cooking recipe) is not placing a fire; using the kit
    -- (1307227 / 1307252 / 1307237, or what C_Item.GetItemSpell says) is. The
    -- estimate is 14 minutes; the purple campfire; the Horde banner; the
    -- game's names; an old save still loads. The spell IDs come from other
    -- AddOns and are not checked in the game: offline only.
    ---------------------------------------------------------------------------

    test("GF-007-G 1 making a kit (the three recipes) records no fire; nothing is sent", done(function()
        local w, a, b = world()
        local ns = use(a)
        for _, recipe in ipairs({ 1229737, 1283400, 1291341 }) do
            wow.fireRaw("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", recipe)
            wow.advance(1)
            eq(ns.Camp.mine(), nil, "recipe " .. recipe .. ": no fire")
        end
        eq(ns.Camp.placeTier(1229737), nil, "a recipe is never placing")
        ok(not (ns.Widgets.confirmFrame() and ns.Widgets.confirmFrame():IsShown()), "no confirm box")
        run(w, 10)
        ok(not campSent(a), "nothing sent")
        eq(#use(b).Camp.fires(), 0, "乙 sees no fire")
        eq(use(a).Camp.lastHow, nil, "nothing found this session")
    end))

    test("GF-007-G 2 placing (each tier's spell) records the fire with its tier, 14 minutes less the clock", done(function()
        local _, a = world()
        local ns = use(a)
        ns.Camp.settings().agreed = true
        for tier, spell in ipairs({ 1307227, 1307252, 1307237 }) do
            ns.Camp.settings().mine = {}
            wow.fireRaw("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", spell)
            wow.advance(1)
            local m = ns.Camp.mine()
            ok(m, "spell " .. spell .. ": a fire")
            eq(m.tier, tier, "tier")
            eq(m.how, "c", "by the spell")
            eq(m.endAt - m.placedAt, 14 * 60 - 30, "14 minutes less 30 s")
        end
        eq(ns.Camp.BASE, 840, "the base is 14 minutes")
        eq(ns.CampUI.mineLines()[1]:match("約剩 (%d+) 分"), "13", "shows 13 minutes at first")
        -- The button: a minute shorter still (pressed a while after placing).
        ns.Camp.settings().mine = {}
        local m = ns.Camp.placed("b")
        eq(m.endAt - m.placedAt, 14 * 60 - 30 - 60, "button: 12.5 minutes")
        eq(ns.Camp.tierName(1), "基礎營火", "the tier's name (the fallback is the game's word)")
        eq(ns.Camp.tierName(4), nil, "no tier 4")
    end))

    test("GF-007-G 3 the kit's spell from C_Item.GetItemSpell counts as placing; asked once, kept", done(function()
        local _, a = world()
        local ns = use(a)
        ns.Camp.settings().agreed = true
        local asked = 0
        _G.C_Item = { GetItemSpell = function(item)
            asked = asked + 1
            if item == 279961 then return "放置營火", 1399999 end
            if item == 279981 then return "基礎營火", 1229737 end -- a recipe answer is never taken
        end }
        eq(ns.Camp.placeTier(1399999), 2, "the client's answer: tier 2")
        wow.fireRaw("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1399999)
        wow.advance(1)
        local m = ns.Camp.mine()
        ok(m, "the client's answer counts")
        eq(m.tier, 2, "tier 2 (the 279961 kit)")
        local n = asked
        eq(ns.Camp.placeTier(1399999), 2, "kept")
        eq(asked, n, "not asked again")
        eq(ns.Camp.placeTier(1229737), nil, "the recipe still is not placing")
        eq(ns.Camp.placeTier(12345), nil, "another spell is not")
        _G.C_Item = nil
        ns.Camp.resetSession()
        eq(ns.Camp.placeTier(1399999), nil, "without C_Item: only the known spells")
        eq(ns.Camp.placeTier(1307227), 1, "the known spell still works")
    end))

    test("GF-007-G 4 a placed fire runs out at 14 minutes (less the clock): 乙 drops it", done(function()
        local w, a, b = world()
        castFire(a, "yes")
        local rec = use(a).Share.get(AID, "CF")
        ok(rec, "sent")
        run(w, 10, function() return #rowsOf(b) > 0 end)
        run(w, 790)
        eq(#rowsOf(b), 1, "still there at 13 minutes")
        run(w, 30)
        eq(#rowsOf(b), 0, "gone after 13.5 minutes")
        -- The wire format did not change: nine fields, as old versions read it.
        local d = { mapID = MAP, x = 1, y = 2, placedAt = NOW, seenAt = NOW, endAt = NOW + 810, tier = 1, how = "c" }
        local v = use(a).Camp.encode(d)
        ok(v:match("^(%w+)%.(%w*)%.(%w*)%.(%w*)%.(%w+)%.(%w+)%.(%w+)%.([cbs])%.(%w*)$"), "old versions' pattern reads it: " .. v)
    end))

    test("GF-007-G 5 the purple campfire: 紫焰 or Camp Benefits over an hour shows 效果加倍 (on my page only)", done(function()
        local w, a, b = world()
        sit(a)
        use(a)
        local C = a.ns.Camp
        a.auras[1229741] = { name = "營地效果", spellId = 1229741, duration = 3600, expirationTime = wow.state.now + 3600, auraInstanceID = 9 }
        ok(not C.doubled(), "a plain fire: not doubled")
        local text = table.concat(a.ns.CampUI.mineLines(), "\n")
        ok(not text:find("效果加倍", 1, true), text)
        a.auras[1229741].duration = 7200
        ok(C.doubled(), "2 hours: doubled")
        text = table.concat(a.ns.CampUI.mineLines(), "\n")
        ok(text:find("紫色營火：效果加倍（營地增益 2 小時）", 1, true), text)
        a.auras[1229741].duration = 3600
        a.auras[1328375] = { name = "紫焰", spellId = 1328375, duration = 0, expirationTime = 0, auraInstanceID = 11 }
        ok(C.doubled(), "紫焰 on me: doubled")
        text = table.concat(a.ns.CampUI.mineLines(), "\n")
        ok(text:find("紫焰", 1, true) and text:find("效果加倍", 1, true), text)
        -- Not on the wire: 乙's copy has no such field.
        run(w, 65)
        local v = use(a).Share.get(AID, "CF").v
        eq(select(2, v:gsub("%.", "")), 8, "still nine fields")
        -- In combat nothing is read.
        use(a)
        wow.enterCombat()
        ok(not C.doubled(), "in combat: not read")
        wow.leaveCombat()
    end))

    test("GF-007-G 6 the Horde banner: code z, the Horde's in the table and its tooltip name; the Alliance's for an Alliance player", done(function()
        local _, a = world()
        local ns = use(a)
        local D = ns.CampData
        eq(#D.OBJECTS, 36, "36 objects, the list is full")
        local o = D.BY_SPELL[1229504]
        ok(o, "the Horde banner is an object")
        eq(o.code, "z", "the last code")
        -- 0.16.43's codes: the object's place in the table, Cooking's campfire left out.
        eq(D.BY_SPELL[1230564].code, "0", "old codes unchanged (鍊金術 1)")
        eq(D.BY_SPELL[1229432].code, "l", "old codes unchanged (製皮 1)")
        eq(D.BY_SPELL[1263425].code, "u", "the Alliance banner keeps its code")
        eq(D.BY_SPELL[1263067].code, "y", "鐵爐 keeps the last old code")
        eq(D.decode("lu")[2], D.BY_SPELL[1263425], "an old record's codes read the same")
        local oldFaction = UnitFactionGroup
        UnitFactionGroup = function() return "Horde" end
        eq(D.byName("陣營旌旗"), o, "a Horde player's tooltip line: the Horde banner")
        eq(D.tierSpell(D.PROFESSIONS[11].tiers[1]), 1229504, "the table shows the Horde one")
        UnitFactionGroup = function() return "Alliance" end
        eq(D.byName("陣營旌旗"), D.BY_SPELL[1263425], "an Alliance player's: the Alliance banner")
        eq(D.tierSpell(D.PROFESSIONS[11].tiers[1]), 1263425, "the table shows the Alliance one")
        UnitFactionGroup = nil
        eq(D.byName("陣營旌旗"), D.BY_SPELL[1263425], "faction unknown: the first")
        UnitFactionGroup = oldFaction
    end))

    test("GF-007-G 7 the table: the game's names, the Cooking row (Cooking 1), the effect words and the notes", done(function()
        local _, a = world()
        local ns = use(a)
        local wd = openPage(ns)
        eq(wd.cells[12][1]:GetText() .. "|" .. wd.cells[12][2]:GetText() .. "|" .. wd.cells[12][3]:GetText() .. "|" .. wd.cells[12][4]:GetText(),
            "烹飪|基礎營火|營火，可放 3 件物品|1", "Cooking: the campfire at Cooking 1")
        eq(wd.cells[3][3]:GetText(), "護甲、全屬性與抗性", "附魔's effect")
        eq(wd.cells[2][2]:GetText(), "砂輪", "鍛造 1: the game's word")
        eq(wd.cells[1][2]:GetText(), "法力井", "鍊金術 1: the game's word")
        eq(wd.cells[10][2]:GetText(), "營地椅子", "剝皮 1: the game's word")
        ok(wd.note:GetText():find("烹飪 1 級", 1, true), wd.note:GetText())
        eq(ns.CampUI.cellNote(1263083), "工具箱註記：只是工作台", "工程學 3")
        eq(ns.CampUI.cellNote(1262985), "工具箱註記：會教「追蹤野獸」", "剝皮 2")
        eq(ns.CampUI.cellNote(1262975), "工具箱註記：會長礦點", "採礦 2")
        eq(ns.CampUI.cellNote(1229432), nil, "no note")
    end))

    test("GF-007-G 8 an old save loads: my fire of the 10-minute estimate, old fallback names, stored records", done(function()
        local w, a, b = world()
        local ns = use(a)
        local now = ns.Camp.now()
        -- 0.16.43's record: placed by the spell, 600 - 120 - 30 s.
        ns.Camp.settings().agreed = true
        ns.Camp.settings().mine = {}
        ns.Camp.settings().mine[GUID.A] = { mapID = MAP, x = 412, y = 523, placedAt = now - 60, seenAt = now - 60,
            endAt = now - 60 + 450, tier = 1, how = "c", objects = { ns.CampData.BY_CODE["l"] } }
        local m = ns.Camp.mine()
        ok(m, "loaded")
        eq(m.endAt, now - 60 + 450, "its end is kept as saved (not lengthened)")
        ok(ns.CampUI.mineLines()[1]:find("約剩 6 分（估計）", 1, true), ns.CampUI.mineLines()[1])
        ok(ns.Camp.publish(), "sent as before")
        run(w, 10, function() return #rowsOf(b) > 0 end)
        eq(#rowsOf(b), 1, "乙 reads it")
        eq(rowsOf(b)[1].fire.objects[1], use(b).CampData.BY_SPELL[1229432], "its object code reads the same")
        -- An old fallback name in a tooltip line still finds nothing wrong: the game's name is used.
        eq(use(a).CampData.byName("營地帳篷"), use(a).CampData.BY_SPELL[1229432], "the game's name")
    end))
end
