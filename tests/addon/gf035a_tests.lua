-- GF-035-A: the cross-guild transport core X0 (docs/contracts/cross-guild.md
-- §1, §2, §5, §8, §10, §11). Offline only: the channel API is mocked here
-- (made-up names, guilds and items); nothing was checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local ME = "測試甲-測試伺服器"
    local MATE = "測試乙-測試伺服器"         -- in my guild's roster
    local OUT = "外人-別的伺服器"             -- another guild
    local LONE = "獨行俠-別的伺服器"          -- no guild
    local RELAYER = "轉述者-別的伺服器"
    local CHAN = { "GFTKX1E", "GFTKX1EB", "GFTKX1EC", "GFTKX1ED", "GFTKX1EE" }

    ---------------------------------------------------------------------------
    -- The channel API (not in mock.lua: only these tests use it)
    ---------------------------------------------------------------------------

    local api
    local function chanAPI(opts)
        opts = opts or {}
        local c = { joins = {}, leaves = {}, ids = {}, nextId = 5, others = opts.others or 3, refuse = opts.refuse or {} }
        JoinTemporaryChannel = function(name, pw)
            c.joins[#c.joins + 1] = { name = name, pw = pw }
            if c.refuse[name] then return end
            c.ids[name:lower()] = c.nextId
            c.nextId = c.nextId + 1
        end
        LeaveChannelByName = function(name)
            c.leaves[#c.leaves + 1] = name
            c.ids[tostring(name):lower()] = nil
        end
        GetChannelName = function(name)
            local id = c.ids[tostring(name):lower()]
            if id then return id, name end
            return 0, nil
        end
        GetChannelList = function()
            local r = {}
            for i = 1, c.others do r[#r + 1] = i; r[#r + 1] = "頻道" .. i; r[#r + 1] = false end
            for n, id in pairs(c.ids) do r[#r + 1] = id; r[#r + 1] = n; r[#r + 1] = false end
            return unpack(r)
        end
        api = c
        return c
    end
    local function clearAPI()
        JoinTemporaryChannel, LeaveChannelByName, GetChannelName, GetChannelList = nil, nil, nil, nil
        UnitIsPlayer, ChatFrameUtil = nil, nil
        api = nil
    end
    local function done(fn) return function() local okRun, err = pcall(fn); clearAPI(); if not okRun then error(err, 0) end end end

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.CrossGuild.random = function(a) return a end
        return ns
    end
    local function xsent(chatType)
        local out = {}
        for _, m in ipairs(wow.state.sent) do
            if m.prefix == "GFTKX" and (not chatType or m.chatType == chatType) then out[#out + 1] = m end
        end
        return out
    end
    local function lastSent(kind)
        local list = xsent()
        for i = #list, 1, -1 do
            if not kind or list[i].msg:find("^X1~" .. kind .. "~") or list[i].msg == "X1~" .. kind then return list[i] end
        end
    end
    local function from(sender, text, chatType)
        wow.fire("CHAT_MSG_ADDON", "GFTKX", text, chatType or "CHANNEL", sender)
    end
    local function notice(kind, name, event, who)
        wow.fire(event or "CHAT_MSG_CHANNEL_NOTICE", kind, who or "", "", "5. " .. name, "", "", 0, 5, name)
    end
    -- Switch on and get through the self check (our own H comes back).
    local function connect(ns)
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        local h = lastSent("H")
        ok(h, "the self check's H went out")
        from(ME, h.msg)
        wow.advance(3)
        eq(ns.CrossGuild.status().state, "ok", "connected")
        return h
    end
    local function key(ns, sender) return ns.CrossGuild.keyOf(wow.serverName(sender)) end
    local function hello(ns, sender, guild)
        from(sender, ns.CrossGuild.encode("H", { "1", "0.16.53", ns.CrossGuild.esc(guild or ""), "", "" }))
    end
    local function b36(ns, n) return ns.Share.b36(n) end

    -- A test kind with the shape a feature line gives (contract §4 snapshots).
    local function registerL(ns, mine, kind)
        local XG = ns.CrossGuild
        XG.register(kind or "L", {
            snapshot = function() return mine or {} end,
            parse = function(s)
                local id, note = s:match("^([^=]+)=(.*)$")
                if not id then return nil end
                local n = XG.note(XG.unesc(note))
                if n == nil then return nil end
                return id, { note = n }, ns.now() + 86400
            end,
            relay = (kind == "O") or nil,
        })
    end
    local function snap(ns, sender, kind, ver, items)
        from(sender, "X1~" .. kind .. "~" .. b36(ns, ver) .. "~" .. table.concat(items, "^"))
    end

    ---------------------------------------------------------------------------
    -- Switch off: everything as in 0.16.53
    ---------------------------------------------------------------------------

    test("GF-035-A off: no channel, no prefix, no events, no db.xg, GFTKX ignored as before", done(function()
        local c = chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        ok(XG, "ns.CrossGuild loaded")
        eq(XG.isOn(), false, "off by default")
        wow.advance(120)
        eq(#c.joins, 0, "no join")
        eq(wow.state.prefixes.GFTKX, nil, "GFTKX not registered")
        eq(XG.eventsOn(), false, "no events")
        for _, e in ipairs(XG.EVENTS) do eq(XG.frame._events[e], nil, e .. " not registered") end
        eq(wow.state.chatFilters.CHAT_MSG_CHANNEL, nil, "no channel chat filter")
        eq(wow.state.chatFilters.CHAT_MSG_CHANNEL_NOTICE, nil, "no notice chat filter")
        local before = ns.Comm.rx().other
        from(OUT, "X1~H~1~0.16.53~別的公會~~")
        eq(ns.Comm.rx().other, before + 1, "counted as before (other)")
        eq(ns.Comm.rx().xg, 0, "nothing in the cross-guild bucket")
        eq(#xsent(), 0, "nothing sent")
        eq(XG.changed("L"), false, "changed does nothing")
        eq((XG.send("S", { "x" })), false, "send does nothing")
        ok(not ns.Comm.rxText():find("跨公會", 1, true), "diag text as before")
        local saved = wow.logout()
        eq(saved.GreenFangToolkitDB.xg, nil, "no xg table saved")
        -- The files never name what would change the chat frames or the channel.
        for _, file in ipairs({ "CrossGuild.lua", "CrossGuildUI.lua" }) do
            local f = assert(io.open(ADDON_DIR .. "/" .. file, "rb"))
            local src = f:read("*a"):gsub("%-%-[^\n]*", "")
            f:close()
            for _, name in ipairs({ "ChatFrame_RemoveChannel", "SendChatMessage", "SetChannelPassword", "ChannelBan",
                "ChannelKick", "ChannelModerator", "ChannelMute", "SetChannelOwner", "ChatFrame_AddChannel", "OnUpdate" }) do
                ok(not src:find(name, 1, true), file .. " does not use " .. name)
            end
        end
    end))

    -- 0.16.54: later cross-guild files (RecipeListData, XgRecipes) are appended
    -- after these two; what matters is that both come after every old module.
    test("GF-035-A the TOC loads CrossGuild.lua then CrossGuildUI.lua after the old modules", function()
        local list = table.concat(wow.TOC_FILES, ",")
        ok(list:find("RaidPlanUI.lua,CrossGuild.lua,CrossGuildUI.lua", 1, true), "appended after RaidPlanUI")
    end)

    ---------------------------------------------------------------------------
    -- Joining (§2.2 points 1, 2) and the self check (GF-032-A §2j)
    ---------------------------------------------------------------------------

    test("GF-035-A join waits for login 30 s, the channel list to settle and the end of combat", done(function()
        local c = chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        XG.setOn(true)
        eq(wow.state.prefixes.GFTKX, true, "prefix registered when switched on")
        ok(XG.eventsOn(), "events on")
        wow.advance(15) -- 25 s after login
        eq(#c.joins, 0, "not before 30 s after login")
        wow.fire("CHANNEL_UI_UPDATE")
        wow.advance(8)
        eq(#c.joins, 0, "the channel list changed 8 s ago")
        wow.enterCombat()
        wow.advance(10)
        eq(#c.joins, 0, "not in combat")
        wow.leaveCombat()
        wow.advance(6)
        eq(#c.joins, 1, "joined")
        eq(c.joins[1].name, "GFTKX1E", "main channel")
        eq(c.joins[1].pw, XG.PASSWORD, "the fixed password")
        for _, e in ipairs(XG.HIDE_EVENTS) do ok(wow.state.chatFilters[e], e .. " filtered") end
    end))

    test("GF-035-A self check: H after joining, own echo = ok, then Q and my snapshots", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns, { "a1=" .. XG.esc("鐵礦,便宜") })
        XG.setOn(true)
        wow.advance(30)
        eq(XG.status().state, "check", "checking")
        local h = lastSent("H")
        ok(h, "H sent")
        eq(h.chatType, "CHANNEL", "on the channel")
        eq(h.target, 5, "channel number")
        ok(h.msg:find("^X1~H~1~", 1), "H: protocol 1 (" .. h.msg .. ")")
        ok(h.msg:find("綠皮與獠牙冒險事務所", 1, true), "my guild's name (self-claimed)")
        eq(#xsent(), 1, "only H during the check")
        from(ME, h.msg)
        eq(XG.status().state, "ok", "echo heard")
        wow.advance(3)
        ok(lastSent("Q"), "Q sent")
        local l = lastSent("L")
        ok(l and l.msg:find("a1=", 1, true), "my snapshot sent")
        ok(l.msg:find("%2C", 1, true), "a comma inside an item is escaped")
        eq(XG.status().hint, "跨公會已連線", "hint")
    end))

    test("GF-035-A no echo in 30 s: next spare, the silent name waits 300 s", done(function()
        local c = chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        XG.setOn(true)
        wow.advance(30)
        eq(XG.status().state, "check", "checking")
        wow.advance(35)
        eq(c.leaves[1], "GFTKX1E", "left the silent channel")
        wow.advance(5)
        eq(c.joins[#c.joins].name, "GFTKX1EB", "spare B")
        local bad = GreenFangToolkitDB.xg.ch.bad.gftkx1e
        eq(bad.why, "silent", "why")
        eq(bad.untilAt - ns.now() > 280 and bad.untilAt - ns.now() <= 300, true, "about 300 s")
    end))

    ---------------------------------------------------------------------------
    -- Refusals (§2.2 points 3 to 6, 9)
    ---------------------------------------------------------------------------

    test("GF-035-A NOT_ALLOWED = full: spare, main again after 600 s, a full spare after 300 s", done(function()
        local c = chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        notice("NOT_ALLOWED", "GFTKX1E")
        eq(c.leaves[#c.leaves], "GFTKX1E", "left")
        eq(GreenFangToolkitDB.xg.ch.bad.gftkx1e.untilAt - ns.now(), 600, "main: 600 s")
        wow.advance(6)
        eq(c.joins[#c.joins].name, "GFTKX1EB", "spare B")
        local h = lastSent("H"); from(ME, h.msg)
        eq(XG.status().state, "ok", "ok on the spare")
        eq(XG.status().spare, true, "spare")
        eq(XG.status().hint, "目前在備用頻道，看到的人可能不完整", "spare hint")
        notice("NOT_ALLOWED_IN_CHANNEL", "GFTKX1EB")
        eq(GreenFangToolkitDB.xg.ch.bad.gftkx1eb.untilAt - ns.now(), 300, "spare: 300 s")
        wow.advance(6)
        eq(c.joins[#c.joins].name, "GFTKX1EC", "spare C")
        from(ME, lastSent("H").msg)
        -- On a spare: back to the main channel once its 600 s are over.
        wow.advance(620)
        local names = {}
        for _, j in ipairs(c.joins) do names[#names + 1] = j.name end
        eq(c.joins[#c.joins].name, "GFTKX1E", "main again (" .. table.concat(names, ",") .. ")")
    end))

    test("GF-035-A wrong password, banned, kicked: 24 hours; INVALID_NAME stops for the session", done(function()
        local c = chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        notice("WRONG_PASSWORD", "GFTKX1E")
        eq(GreenFangToolkitDB.xg.ch.bad.gftkx1e.untilAt - ns.now(), 86400, "24 h")
        eq(GreenFangToolkitDB.xg.ch.bad.gftkx1e.why, "wrong_password", "why")
        wow.advance(6)
        eq(c.joins[#c.joins].name, "GFTKX1EB", "spare B")
        notice("BANNED", "GFTKX1EB")
        eq(GreenFangToolkitDB.xg.ch.bad.gftkx1eb.why, "banned", "banned")
        wow.advance(6)
        eq(c.joins[#c.joins].name, "GFTKX1EC", "spare C")
        from(ME, lastSent("H").msg)
        notice("PLAYER_KICKED", "GFTKX1EC", "CHAT_MSG_CHANNEL_NOTICE_USER", "別人-別的伺服器")
        eq(GreenFangToolkitDB.xg.ch.bad.gftkx1ec, nil, "someone else kicked: nothing")
        notice("PLAYER_KICKED", "GFTKX1EC", "CHAT_MSG_CHANNEL_NOTICE_USER", wow.serverName(ME))
        eq(GreenFangToolkitDB.xg.ch.bad.gftkx1ec.why, "kicked", "I was kicked")
        wow.advance(6)
        eq(c.joins[#c.joins].name, "GFTKX1ED", "spare D")
        local joins = #c.joins
        notice("INVALID_NAME", "GFTKX1ED")
        eq(XG.status().state, "disabled", "stopped")
        eq(XG.active(), false, "not active")
        eq(XG.isOn(), true, "the switch stays on (next login tries again)")
        wow.advance(3600)
        eq(#c.joins, joins, "no more joins this session")
        ok(XG.status().hint:find("這次登入先停用", 1, true), "hint")
    end))

    test("GF-035-A a player's channel of the same name, or another addon's: leave, 24 hours", done(function()
        local c = chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        wow.fire("CHAT_MSG_CHANNEL", "", "某人", "", "5. GFTKX1E", "", "", 0, 5, "GFTKX1E")
        eq(XG.mem().channel, "GFTKX1E", "an empty line is nothing")
        wow.fire("CHAT_MSG_CHANNEL", "有人在嗎", "某人", "", "5. GFTKX1E", "", "", 0, 5, "GFTKX1E")
        eq(GreenFangToolkitDB.xg.ch.bad.gftkx1e.why, "taken", "taken by a player")
        eq(c.leaves[#c.leaves], "GFTKX1E", "left")
        wow.advance(6)
        from(ME, lastSent("H").msg)
        eq(XG.mem().channel, "GFTKX1EB", "on B")
        local id = GetChannelName("GFTKX1EB")
        for i = 1, 100 do wow.fire("CHAT_MSG_ADDON", "OTHERX", "x" .. i, "CHANNEL", "某人-別的伺服器", "", 0, id, "GFTKX1EB") end
        eq(XG.mem().channel, "GFTKX1EB", "100 in 5 minutes: still fine")
        wow.fire("CHAT_MSG_ADDON", "OTHERX", "x", "CHANNEL", "某人-別的伺服器", "", 0, id, "GFTKX1EB")
        eq(GreenFangToolkitDB.xg.ch.bad.gftkx1eb.why, "other-addon", "101: taken by another addon")
        -- Another channel's addon messages are not counted.
        wow.advance(6)
        from(ME, lastSent("H").msg)
        for i = 1, 150 do wow.fire("CHAT_MSG_ADDON", "OTHERX", "y" .. i, "CHANNEL", "某人-別的伺服器", "", 0, 1, "交易") end
        eq(XG.mem().channel, "GFTKX1EC", "other channels do not count")
    end))

    test("GF-035-A channel list full: no join, hint once, joins when a channel is left", done(function()
        local c = chanAPI({ others = 10 })
        local ns = login()
        local XG = ns.CrossGuild
        XG.setOn(true)
        wow.advance(40)
        eq(#c.joins, 0, "no join while full")
        eq(XG.status().state, "full", "full")
        local st = XG.status()
        eq(st.hint, "你的聊天頻道已滿，離開一個頻道後會自動連線", "hint")
        eq(XG.status().onceFull, nil, "the one-time flag only the first time")
        c.others = 9
        wow.fire("CHANNEL_UI_UPDATE")
        wow.advance(12)
        eq(#c.joins, 1, "joined after a channel was left")
    end))

    test("GF-035-A every name refused: down, retried later", done(function()
        local c = chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        wow.advance(30)
        for _, n in ipairs(CHAN) do XG.markBad(n, 300, "test") end
        XG.setOn(true)
        wow.advance(5)
        eq(#c.joins, 0, "nothing to join")
        eq(XG.status().state, "down", "down")
        eq(XG.status().hint, "跨公會暫時不通，稍後自動重試", "hint")
        wow.advance(300)
        eq(c.joins[1] and c.joins[1].name, "GFTKX1E", "main again after its time")
    end))

    test("GF-035-A hiding: our channel's lines and notices only; no chat frame is changed", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        eq(XG.chatFilter(nil, "CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "5. GFTKX1E", "", "", 0, 5, "GFTKX1E"), true, "notice hidden")
        eq(XG.chatFilter(nil, "CHAT_MSG_CHANNEL_JOIN", "", "某人", "", "5. GFTKX1EB", "", "", 0, 5, "GFTKX1EB"), true, "spare's join hidden")
        eq(XG.chatFilter(nil, "CHAT_MSG_CHANNEL", "賣東西", "某人", "", "2. 交易 - 奧格瑪", "", "", 0, 2, "交易 - 奧格瑪"), false, "trade shown")
        eq(XG.chatFilter(nil, "CHAT_MSG_CHANNEL", "嗨", "某人", "", "6. GFTKP123", "", "", 0, 6, "GFTKP123"), false, "the probe's channel is not ours")
        -- 「找不到玩家」 only for a name we whispered.
        XG.register("G", { onMessage = function() return true end, whisper = true })
        hello(ns, OUT, "別的公會")
        XG.send("G", { "" }, { to = key(ns, OUT), whisper = true })
        wow.advance(2)
        local w = xsent("WHISPER")
        eq(#w, 1, "whisper sent")
        eq(w[1].target, wow.serverName(OUT), "to the sender as the server wrote it")
        local gone
        XG.on("offline", function(k) gone = k end)
        eq(XG.systemFilter(nil, nil, string.format(ERR_CHAT_PLAYER_NOT_FOUND_S, "別人")), false, "someone else: shown")
        eq(XG.systemFilter(nil, nil, string.format(ERR_CHAT_PLAYER_NOT_FOUND_S, wow.serverName(OUT))), true, "hidden")
        eq(gone, key(ns, OUT), "offline told")
    end))

    ---------------------------------------------------------------------------
    -- Format, parts (§2.4)
    ---------------------------------------------------------------------------

    test("GF-035-A long snapshots go in parts of at most 250 bytes and come back whole", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        local mine = {}
        for i = 1, 10 do mine[i] = "id" .. i .. "=" .. XG.esc(string.rep("長備註", 10)) end
        registerL(ns, mine)
        connect(ns)
        wow.advance(20)
        local parts = {}
        for _, m in ipairs(xsent("CHANNEL")) do
            ok(#m.msg <= 250, "at most 250 bytes (" .. #m.msg .. ")")
            if m.msg:find("^X1~P~") then parts[#parts + 1] = m.msg end
        end
        ok(#parts >= 2 and #parts <= 8, "in parts: " .. #parts)
        -- Over 8 parts: the oldest items are left out.
        local text, _, n = XG.snapshotText("L")
        ok(XG.cut(text, "ffff"), "fits")
        eq(n, 10, "10 fit")
        for i = 1, 10 do mine[i] = "id" .. i .. "=" .. XG.esc(string.rep("長備註", 13)) end
        XG.kinds.L.cap = 40
        for i = 11, 40 do mine[i] = "id" .. i .. "=" .. XG.esc(string.rep("長備註", 13)) end
        local text2, _, n2 = XG.snapshotText("L")
        ok(XG.cut(text2, "ffff") ~= nil and n2 < 40, "trimmed to fit 8 parts: " .. n2)
        -- The receiver puts the parts together (a stranger, the same way).
        XG.kinds.L.cap = nil
        hello(ns, OUT, "別的公會")
        local whole = "X1~L~" .. b36(ns, ns.now()) .. "~" .. table.concat(mine, "^", 1, 10)
        local cut = XG.cut(whole, "ab")
        ok(#cut >= 2, "cut")
        for i = #cut, 1, -1 do from(OUT, cut[i]) end
        local items = XG.items("L")
        eq(#items, 10, "all ten items (cap 10)")
        eq(items[1].rec.note, string.rep("長備註", 13):sub(1, #items[1].rec.note), "note")
    end))

    test("GF-035-A parts: 30 s to arrive, never mixed between senders, at most 8", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns)
        connect(ns)
        hello(ns, OUT, "別的公會"); hello(ns, LONE, "")
        local body = {}
        for i = 1, 6 do body[i] = "p" .. i .. "=" .. XG.esc(string.rep("字", 40)) end
        local cut = XG.cut("X1~L~" .. b36(ns, ns.now()) .. "~" .. table.concat(body, "^"), "c1")
        from(OUT, cut[1])
        wow.advance(31)
        for i = 2, #cut do from(OUT, cut[i]) end
        eq(#XG.items("L"), 0, "the first part was too old")
        wow.advance(31)
        for i = 1, #cut - 1 do from(OUT, cut[i]) end
        from(LONE, cut[#cut])
        eq(#XG.items("L"), 0, "the last part from someone else does not complete it")
        from(OUT, "X1~P~zz~1~9~x")
        eq(XG.stats.drop.malformed, 1, "9 parts refused")
    end))

    ---------------------------------------------------------------------------
    -- Sending: priority and limits (§2.5, §2.6)
    ---------------------------------------------------------------------------

    test("GF-035-A send queue: one a second, priority, recipe 3 s, relay 5 s, combat holds all but a camp withdraw", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        wow.advance(10)
        local n0 = #xsent()
        XG.send("Z", { "1" }, { prio = "recipe" })
        XG.send("Z", { "2" }, { prio = "recipe" })
        XG.send("S", { "a" })
        XG.send("R", { "r1" }, { prio = "relay" })
        XG.send("R", { "r2" }, { prio = "relay" })
        XG.send("F", { "" }, { prio = "camp" })
        wow.advance(0.5)
        local list = xsent()
        eq(#list, n0 + 1, "one now")
        eq(list[#list].msg, "X1~F~", "camp first")
        wow.advance(1)
        eq(xsent()[#xsent()].msg, "X1~S~a", "then data")
        wow.advance(1)
        eq(xsent()[#xsent()].msg, "X1~Z~1", "then recipe")
        wow.advance(1)
        eq(xsent()[#xsent()].msg, "X1~R~r1", "recipe 2 waits 3 s: relay goes")
        wow.advance(1)
        eq(#xsent(), n0 + 4, "nothing: recipe gap 3 s and relay gap 5 s")
        wow.advance(1)
        eq(xsent()[#xsent()].msg, "X1~Z~2", "recipe 2 after 3 s")
        wow.advance(4)
        eq(xsent()[#xsent()].msg, "X1~R~r2", "relay 2 after 5 s")
        -- Combat: only a camp withdrawal.
        XG.register("F", { snapshot = function() return {} end, prio = "camp" })
        XG.mem().sentEmpty.F = false
        wow.enterCombat()
        XG.send("S", { "b" })
        XG.stop() -- withdraws (F) while in combat
        XG.mem().started = true -- keep it running for the check below
        wow.advance(1)
        eq(xsent()[#xsent()].msg:match("^X1~F~[^~]+~$") ~= nil, true, "the camp withdrawal went in combat")
        wow.leaveCombat()
    end))

    test("GF-035-A whispers: six a minute; a send error 7 pauses 120 s; 3 retries up to 5 times", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        XG.register("G", { onMessage = function() return true end, whisper = true })
        hello(ns, OUT, "別的公會")
        for i = 1, 8 do XG.send("G", { tostring(i) }, { to = key(ns, OUT), whisper = true }) end
        wow.advance(30)
        eq(#xsent("WHISPER"), 6, "six in a minute")
        wow.advance(40)
        eq(#xsent("WHISPER"), 8, "the rest in the next minute")
        -- Result 7 (no such channel): wait 120 s.
        local send = C_ChatInfo.SendAddonMessage
        local answer = 7
        C_ChatInfo.SendAddonMessage = function(p, m, t, g)
            if p == "GFTKX" and t == "CHANNEL" and answer then return answer end
            return send(p, m, t, g)
        end
        local n = #xsent("CHANNEL")
        XG.send("S", { "x" })
        wow.advance(2)
        answer = nil
        wow.advance(60)
        eq(#xsent("CHANNEL"), n, "paused")
        wow.advance(70)
        eq(#xsent("CHANNEL"), n + 1, "sent after the pause")
        answer = 3
        XG.send("S", { "y" })
        wow.advance(10)
        eq(#XG.queue(), 0, "dropped after 5 retries")
        answer = nil
        C_ChatInfo.SendAddonMessage = send
    end))

    ---------------------------------------------------------------------------
    -- Receiving: limits (§2.6), @ (§2.4)
    ---------------------------------------------------------------------------

    test("GF-035-A receiving limits: duplicates, one a kind per 10 s, 12 a minute, recipes 20, relays 10", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        local got = 0
        for _, k in ipairs({ "S", "D", "J", "C", "K", "M", "N", "V", "W", "X", "a", "b", "c", "d" }) do
            XG.register(k, { onMessage = function() got = got + 1; return true end })
        end
        XG.register("Y", { onMessage = function() got = got + 1; return true end })
        from(OUT, "X1~S~1")
        from(OUT, "X1~S~1")
        eq(XG.stats.drop.dup, 1, "duplicate")
        from(OUT, "X1~S~2")
        eq(XG.stats.drop.rate, 1, "same kind within 10 s")
        eq(got, 1, "one")
        wow.advance(10)
        from(OUT, "X1~S~3")
        eq(got, 2, "after 10 s")
        for _, k in ipairs({ "D", "J", "C", "K", "M", "N", "V", "W", "X", "a", "b", "c" }) do from(OUT, "X1~" .. k .. "~1") end
        eq(got, 12, "12 a minute")
        eq(XG.stats.drop.rate, 3, "the 13th and 14th dropped")
        for i = 1, 22 do from(OUT, "X1~Y~" .. i) end
        eq(got, 32, "recipe kinds: 20 a minute of their own")
        wow.advance(61)
        local before = XG.stats.drop.rate
        XG.set("relay", true)
        for i = 1, 12 do from(OUT, "X1~R~" .. i) end
        eq(XG.stats.drop.rate - before, 2, "relays: 10 a minute")
    end))

    test("GF-035-A @ messages: only the one named handles them", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        local seen = {}
        XG.register("S", { onMessage = function(m) seen[#seen + 1] = m; return true end })
        from(OUT, "X1~S~@" .. XG.esc(key(ns, LONE)) .. "~t1")
        eq(#seen, 0, "for someone else")
        eq(XG.stats.drop["not-me"], 1, "dropped")
        wow.advance(11)
        from(OUT, "X1~S~@" .. XG.esc(XG.myKey()) .. "~t1~more")
        eq(#seen, 1, "for me")
        eq(seen[1].to, XG.myKey(), "to")
        eq(seen[1].fields[1], "t1", "the @ is not a field")
        eq(seen[1].fields[2], "more", "extra fields kept for the kind to ignore")
        eq(seen[1].author, key(ns, OUT), "author = the sender")
        -- A whisper only for kinds that take whispers.
        wow.advance(11)
        from(OUT, "X1~S~t2", "WHISPER")
        eq(#seen, 1, "S by whisper refused")
        -- Unknown kinds are ignored; a newer protocol too.
        from(OUT, "X1~q~x")
        eq(XG.stats.drop["unknown-kind"], 1, "unknown kind")
        from(OUT, "X2~H~2")
        eq(XG.stats.drop.version, 1, "another protocol")
    end))

    ---------------------------------------------------------------------------
    -- Identity (§5)
    ---------------------------------------------------------------------------

    test("GF-035-A identity: same guild, other guild, no guild, unknown, claims my guild", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns)
        connect(ns)
        hello(ns, MATE, "綠皮與獠牙冒險事務所")
        hello(ns, OUT, "別的公會")
        hello(ns, LONE, "")
        hello(ns, RELAYER, "綠皮與獠牙冒險事務所")
        eq(XG.identity(key(ns, MATE)).class, "g", "in my roster")
        eq((XG.label(key(ns, MATE))), "同公會", "label")
        eq(XG.identity(key(ns, OUT)).class, "o", "other guild")
        eq((XG.label(key(ns, OUT))), "其他公會（自稱：別的公會）", "label")
        eq(XG.identity(key(ns, LONE)).class, "n", "no guild")
        eq((XG.label(key(ns, LONE))), "沒有公會", "label")
        eq(XG.identity("不明-別的伺服器").class, "u", "no H yet")
        eq(XG.filterClass("不明-別的伺服器"), "n", "filtered as no guild")
        eq((XG.label("不明-別的伺服器")), "未知", "label")
        local id = XG.identity(key(ns, RELAYER))
        eq(id.class, "o", "claims my guild, not in the roster: other guild")
        ok(id.notInRoster, "flagged")
        eq((XG.label(key(ns, RELAYER))), "自稱：綠皮與獠牙冒險事務所（不在名冊上）", "label")
        -- A guild member's snapshot from the channel is dropped (it came through the guild).
        wow.advance(11)
        snap(ns, MATE, "L", ns.now(), { "m1=x" })
        eq(XG.stats.drop["same-guild"], 1, "same guild dropped")
        eq(#XG.items("L"), 0, "nothing stored")
        -- Without a guild, nobody is same guild.
        wow.state.inGuild = false
        eq(XG.identity(key(ns, MATE)).class, "o", "no guild: no roster")
        eq(XG.defaultScope("L"), "x", "no guild: always anyone")
        wow.state.inGuild = true
        eq(XG.defaultScope("L"), "g", "default: only the guild")
        XG.setScope("O", "x")
        eq(XG.defaultScope("O"), "x", "set per feature")
        eq(XG.defaultScope("T"), "g", "others unchanged")
    end))

    test("GF-035-A guild check: target or group, 7 days, an unread guild changes nothing", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        hello(ns, LONE, "")
        local units = {}
        local oldName, oldGuild = UnitName, GetGuildInfo
        UnitIsPlayer = function(u) return units[u] ~= nil end
        UnitName = function(u) if units[u] then return units[u][1], units[u][2] end return oldName(u) end
        GetGuildInfo = function(u) if units[u] then return units[u][3] end return oldGuild(u) end
        units.target = { "外人", "別的伺服器", "別的公會" }
        wow.fire("PLAYER_TARGET_CHANGED")
        eq(XG.identity(key(ns, OUT)).check, "ok", "matches")
        eq((XG.label(key(ns, OUT))), "其他公會（已核對：別的公會）", "label")
        units.target = { "外人", "別的伺服器", nil }
        wow.fire("PLAYER_TARGET_CHANGED")
        eq(XG.identity(key(ns, OUT)).check, "ok", "unread: kept")
        units.mouseover = { "獨行俠", "別的伺服器", "某公會" }
        wow.fire("UPDATE_MOUSEOVER_UNIT")
        eq(XG.identity(key(ns, LONE)).check, "bad", "claims none, is in one")
        eq(select(2, XG.label(key(ns, LONE))), "bad", "red")
        -- In a group (party1).
        units.target, units.mouseover = nil, nil
        GetNumGroupMembers = function() return 1 end
        units.party1 = { "外人", "別的伺服器", "冒牌公會" }
        wow.fire("GROUP_ROSTER_UPDATE")
        wow.advance(3)
        eq(XG.identity(key(ns, OUT)).check, "bad", "group check")
        eq((XG.label(key(ns, OUT))), "自稱：別的公會，公會不符", "label")
        -- 7 days later: back to self-claimed (the who entry is kept alive by a new H).
        wow.advance(7 * 86400 - 10)
        hello(ns, OUT, "別的公會")
        wow.advance(20)
        hello(ns, OUT, "別的公會")
        eq(XG.identity(key(ns, OUT)).check, nil, "expired")
        UnitName, GetGuildInfo, GetNumGroupMembers = oldName, oldGuild, nil
    end))

    ---------------------------------------------------------------------------
    -- Snapshots: versions, caps, withdrawals (§4, §10.2)
    ---------------------------------------------------------------------------

    test("GF-035-A snapshots: newer only, a stranger's cap, a withdrawal, time checks", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns)
        connect(ns)
        hello(ns, OUT, "別的公會")
        local t = ns.now()
        local items = {}
        for i = 1, 12 do items[i] = "n" .. i .. "=x" end
        snap(ns, OUT, "L", t, items)
        eq(#XG.items("L"), 10, "cap 10 (the first ten, newest first)")
        wow.advance(11)
        snap(ns, OUT, "L", t - 5, { "old=x" })
        eq(XG.stats.drop.old, 1, "older version dropped")
        eq(#XG.items("L"), 10, "unchanged")
        wow.advance(11)
        snap(ns, OUT, "L", t + 20, {})
        eq(#XG.items("L"), 0, "withdrawn")
        wow.advance(11)
        snap(ns, OUT, "L", t + 10, { "back=x" })
        eq(#XG.items("L"), 0, "an old packet cannot bring it back")
        wow.advance(11)
        snap(ns, OUT, "L", t + 99999, { "f=x" })
        eq(XG.stats.drop.future, 1, "a version from the future")
        -- A blocked note drops its item, not the rest.
        wow.advance(11)
        snap(ns, OUT, "L", t + 40, { "a=" .. XG.esc("便宜賣金 www"), "b=" .. XG.esc("鐵礦二十組") })
        local list = XG.items("L")
        eq(#list, 1, "one left")
        eq(list[1].id, "b", "the clean one")
        ok(XG.stats.noteBlocked >= 1, "counted")
    end))

    ---------------------------------------------------------------------------
    -- Relays (§8)
    ---------------------------------------------------------------------------

    test("GF-035-A relays: only O and B, first hand only, the author's own copy wins", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns, nil, "O")
        registerL(ns, nil, "L")
        ok(XG.kinds.O.relay, "O relayable")
        eq(XG.kinds.L.relay, nil, "L not")
        connect(ns)
        hello(ns, RELAYER, "第三公會")
        local A = key(ns, OUT)
        local t = ns.now()
        local function relay(sender, author, kind, ver, payload)
            from(sender, "X1~R~" .. XG.esc(author) .. "~" .. kind .. "~" .. b36(ns, ver) .. "~" .. payload)
        end
        relay(RELAYER, A, "O", t, "o1=委託")
        local list = XG.items("O")
        eq(#list, 1, "stored as a relay")
        ok(list[1].relayed, "flagged")
        eq(list[1].by, key(ns, RELAYER), "relayer")
        ok(list[1].label:find("轉述，未經本人確認", 1, true), "label says relay: " .. list[1].label)
        eq(list[1].color, "disabled", "grey")
        wow.advance(6)
        relay(RELAYER, A, "L", t, "l1=x")
        eq(XG.stats.drop["relay-kind"], 1, "L cannot be relayed")
        relay(RELAYER, A, "F", t, "")
        eq(XG.stats.drop["relay-kind"], 2, "F cannot be relayed")
        relay(RELAYER, A, "R", t, "")
        eq(XG.stats.drop["relay-kind"], 3, "a relay cannot be relayed")
        -- Older or the same version from another relayer: the first stays.
        hello(ns, LONE, "")
        relay(LONE, A, "O", t, "o2=別的")
        eq(XG.items("O")[1].id, "o1", "same version: first kept")
        wow.advance(6)
        relay(LONE, A, "O", t + 5, "o3=更新")
        eq(XG.items("O")[1].id, "o3", "newer replaces")
        -- The author's own copy replaces it, whatever the version.
        hello(ns, OUT, "別的公會")
        wow.advance(11)
        snap(ns, OUT, "O", t - 100, { "o9=本人" })
        list = XG.items("O")
        eq(#list, 1, "one")
        eq(list[1].id, "o9", "the author's own")
        eq(list[1].relayed, false, "not a relay")
        wow.advance(6)
        relay(RELAYER, A, "O", t + 50, "o4=x")
        eq(XG.stats.drop["direct-wins"], 1, "a relay after the author's own copy")
        -- My own data, a black-listed relayer, a guild member's data: dropped.
        wow.advance(6)
        relay(RELAYER, XG.myKey(), "O", t, "m=x")
        eq(XG.stats.drop["relay-mine"], 1, "mine")
        wow.advance(6)
        relay(RELAYER, key(ns, MATE), "O", t, "m=x")
        eq(XG.stats.drop["same-guild"], 1, "a guild member's")
        XG.addBlack(key(ns, RELAYER), "亂轉")
        wow.advance(6)
        relay(RELAYER, "某作者-別的伺服器", "O", t, "z=x")
        eq(XG.stats.drop.black, 1, "a black-listed relayer")
        -- Relays off: none kept, none taken.
        XG.removeBlack(key(ns, RELAYER))
        wow.advance(6)
        relay(RELAYER, "某作者-別的伺服器", "O", t, "z=x")
        ok(GreenFangToolkitDB.xg.rl.O[key(ns, "某作者-別的伺服器")], "stored")
        XG.set("relay", false)
        eq(next(GreenFangToolkitDB.xg.rl), nil, "all relays deleted")
        wow.advance(6)
        relay(RELAYER, "某作者二-別的伺服器", "O", t, "z=x")
        eq(XG.stats.drop["relay-off"], 1, "not taken")
    end))

    test("GF-035-A relaying: what I got first hand from authors not online, 20 at most, 3 days", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns, nil, "O")
        connect(ns)
        local senders = {}
        for i = 1, 22 do
            senders[i] = "作者" .. i .. "-別的伺服器"
            hello(ns, senders[i], "")
            snap(ns, senders[i], "O", ns.now(), { "o" .. i .. "=單" })
            wow.advance(1)
        end
        eq(XG.relayRound(), 0, "everyone still online")
        wow.advance(301)
        local relayed = {}
        XG.mem().relayHeard[ "O|" .. key(ns, senders[22]) ] = ns.now()
        eq(XG.relayRound(), 20, "20 authors at most")
        wow.advance(120)
        for _, m in ipairs(xsent("CHANNEL")) do
            local a = m.msg:match("^X1~R~([^~]+)~O~")
            if a then relayed[XG.unesc(a)] = m.msg end
        end
        eq(relayed[key(ns, senders[22])], nil, "someone relayed it lately: not again")
        local any = relayed[key(ns, senders[2])]
        ok(any and any:find("~o2=單$"), "the author's own words, as received: " .. tostring(any))
        -- A relay I received is never relayed on.
        hello(ns, RELAYER, "")
        from(RELAYER, "X1~R~" .. XG.esc("遠方-別的伺服器") .. "~O~" .. b36(ns, ns.now()) .. "~r=x")
        wow.advance(1000)
        XG.relayRound()
        wow.advance(200)
        for _, m in ipairs(xsent("CHANNEL")) do
            ok(not m.msg:find(XG.esc(key(ns, "遠方-別的伺服器")), 1, true), "second hand never sent")
        end
        -- Relays are kept 3 days.
        ok(GreenFangToolkitDB.xg.rl.O, "kept")
        wow.advance(3 * 86400)
        eq(GreenFangToolkitDB.xg.rl.O, nil, "gone after 3 days")
    end))

    ---------------------------------------------------------------------------
    -- Black list, filter, notes (§10.1, §1, §10.3)
    ---------------------------------------------------------------------------

    test("GF-035-A black list: not my guild, 40-character note, 200 at most, ignore list, undo", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        local okAdd, why = XG.addBlack(key(ns, MATE), "x")
        eq(okAdd, false, "same guild refused"); eq(why, "same-guild", "why")
        eq(XG.addBlack(XG.myKey(), "x"), false, "myself refused")
        ok(XG.addBlack(key(ns, OUT), string.rep("壞", 50)), "added")
        eq(XG.chars(GreenFangToolkitDB.xg.black[key(ns, OUT)].note), 40, "note cut to 40 characters")
        ok(XG.isBlack(key(ns, OUT)), "black")
        eq((XG.label(key(ns, OUT))), "黑名單｜其他公會（自稱：別的公會）", "label")
        eq(XG.passes(key(ns, OUT)), false, "filtered")
        XG.setFilter("b", true)
        eq(XG.passes(key(ns, OUT)), true, "shown when b is on")
        XG.setFilter("b", false)
        -- The game's ignore list counts.
        C_FriendList.IsIgnored = function(n) return n == "獨行俠" end
        hello(ns, LONE, "")
        ok(XG.isBlack(key(ns, LONE)), "ignored in the game")
        C_FriendList.IsIgnored = nil
        -- Removed: 5 seconds to take it back.
        ok(XG.removeBlack(key(ns, OUT)), "removed")
        eq(XG.isBlack(key(ns, OUT)), false, "not black")
        ok(XG.undoRemoveBlack(), "undone")
        ok(XG.isBlack(key(ns, OUT)), "black again")
        XG.removeBlack(key(ns, OUT))
        wow.advance(6)
        eq(XG.undoRemoveBlack(), false, "too late")
        -- 200 at most.
        for i = 1, 200 do ok(XG.addBlack("人" .. i .. "-別的伺服器"), "add " .. i) end
        local full, w2 = XG.addBlack("再一人-別的伺服器")
        eq(full, false, "201st refused"); eq(w2, "full", "why")
        ok(XG.addBlack("人1-別的伺服器", "改備註"), "an existing one can still be changed")
        -- Someone on the list who is in my guild now: kept, not in effect.
        local x = GreenFangToolkitDB.xg
        x.black[key(ns, MATE)] = { at = ns.now() }
        eq(XG.isBlack(key(ns, MATE)), false, "not in effect while in my guild")
        local inGuild
        for _, e in ipairs(XG.blackList()) do if e.key == key(ns, MATE) then inGuild = e.inGuild end end
        eq(inGuild, true, "listed as in my guild")
    end))

    test("GF-035-A filter: three classes and the black list; defaults all three on", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會"); hello(ns, LONE, "")
        local f = XG.get("filter")
        ok(f.g and f.o and f.n and not f.b, "defaults")
        ok(XG.passes(key(ns, MATE)) and XG.passes(key(ns, OUT)) and XG.passes(key(ns, LONE)), "all shown")
        XG.setFilter("o", false)
        eq(XG.passes(key(ns, OUT)), false, "other guild hidden")
        eq(XG.passes(key(ns, LONE)), true, "no guild shown")
        XG.setFilter("n", false)
        eq(XG.passes("不明-別的伺服器"), false, "unknown goes with no guild")
        XG.setFilter("g", false)
        eq(XG.passes(key(ns, MATE)), false, "same guild hidden")
    end))

    test("GF-035-A notes: 40 characters, no addresses, gold selling or levelling (full width too)", done(function()
        local ns = login()
        local XG = ns.CrossGuild
        eq(XG.noteCheck("收鐵礦二十組，價格好談"), "收鐵礦二十組，價格好談", "plain")
        eq(XG.noteCheck(""), "", "empty")
        for _, bad in ipairs({ "看 www.example 便宜", "ｗｗｗ．ａｂｃ", "http://x", "便宜賣金", "收 金 幣",
            "代 練 60 級", "代.練", "加ＱＱ123", "便宜g幣", "Discord 找我" }) do
            eq((XG.noteCheck(bad)), nil, "blocked: " .. bad)
        end
        eq(select(2, XG.noteCheck(string.rep("字", 41))), "long", "41 characters")
        ok(XG.noteCheck(string.rep("字", 40)), "40 is fine")
        eq(XG.noteCheck("|cffff0000紅|r字"), "cffff0000紅r字", "no escapes")
    end))

    -- PM19 (X1 notes §3.7): normalize touches ASCII only. %s and lower() went
    -- by the C locale and broke UTF-8 bytes (「加」 E5 8A A0), so 加line passed.
    test("GF-035-A notes: normalize is ASCII only; Chinese and English mixed, blocked and not", done(function()
        local ns = login()
        local XG = ns.CrossGuild
        for _, t in ipairs({ "加", "某", "加某", "收鐵礦", "價格好談", "黑名單", "跨公會" }) do
            eq(XG.normalize(t), t, "Chinese bytes kept: " .. t)
        end
        eq(XG.normalize("加 LINE\t買\n便宜"), "加line買便宜", "ASCII spaces gone, A-Z lowered")
        eq(XG.normalize("ＡＢｃ　加"), "abc加", "full width folded")
        eq(XG.normalize("\195\128\160x"), "\195\128\160x", "other bytes untouched")
        for _, bad in ipairs({ "加line買便宜", "加LINE買便宜", "加 Line 找我", "加ｌｉｎｅ", "便宜 WTS Gold",
            "收 QQ 群", "加微信 VX123", "Power Level 包到滿", "ＤＩＳＣＯＲＤ 見" }) do
            eq((XG.noteCheck(bad)), nil, "blocked: " .. bad)
        end
        for _, fine in ipairs({ "加購材料再找我", "Line 天賦的來", "收 Mount 材料", "晚上 OK 白天不行",
            "加油 ICC 25 人", "某某公會團長" }) do
            eq(XG.noteCheck(fine), fine, "passes: " .. fine)
        end
    end))

    ---------------------------------------------------------------------------
    -- Q, U, H (§2.7, §7.4)
    ---------------------------------------------------------------------------

    test("GF-035-A Q: answered once in 300 s after a short wait; U: my bucket sends my B", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns, { "a=x" })
        XG.register("B", { snapshot = function() return { "bits" } end, parse = function() return nil end, prio = "recipe",
            hello = function() return "164:10:abc" end })
        connect(ns)
        wow.advance(20)
        local n = #xsent()
        from(OUT, "X1~Q~abc")
        wow.advance(1)
        eq(#xsent(), n, "waits 2 s or more")
        wow.advance(10)
        ok(#xsent() > n, "answered")
        ok(lastSent("H").msg:find("164:10:abc", 1, true), "H carries the recipe summary")
        local n2 = #xsent()
        wow.advance(20)
        from(LONE, "X1~Q~def")
        wow.advance(20)
        eq(#xsent(), n2, "not again within 300 s")
        eq(XG.stats.drop["q-wait"], 1, "counted")
        -- U.
        local mine = XG.bucketOf(XG.myKey())
        local other = (mine + 1) % 16
        n = #xsent()
        from(OUT, "X1~U~" .. other)
        wow.advance(20)
        eq(#xsent(), n, "another bucket: nothing")
        wow.advance(11)
        from(OUT, "X1~U~" .. mine)
        wow.advance(20)
        ok(lastSent("B") and #xsent() > n, "my bucket: my B")
        eq(XG.requestBucket(mine), false, "asked within 10 minutes by someone: not again")
        ok(XG.requestBucket(other) == false, "other heard lately too")
        local free = (mine + 2) % 16
        ok(XG.requestBucket(free), "a quiet bucket")
        eq(select(2, XG.requestBucket((mine + 3) % 16)), "wait", "one a minute")
        -- Recipes off: an empty B, and no summary in H.
        XG.set("recipes", false)
        wow.advance(5)
        ok(lastSent("B").msg:match("^X1~B~[^~]+~$"), "empty B")
    end))

    ---------------------------------------------------------------------------
    -- Keeping (§10.4)
    ---------------------------------------------------------------------------

    test("GF-035-A keeping: got 300 items, who 500 and 7 days, items 5 days, seen 365, pend 5", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns, nil, "O")
        connect(ns)
        for i = 1, 70 do
            local s = "人" .. i .. "-別的伺服器"
            local items = {}
            for j = 1, 5 do items[j] = "o" .. j .. "=x" end
            snap(ns, s, "O", ns.now(), items)
            wow.advance(0.2)
        end
        eq(XG.itemCount(), 300, "300 items at most")
        local x = GreenFangToolkitDB.xg
        ok(x.got.O[key(ns, "人70-別的伺服器")], "the newest kept")
        eq(x.got.O[key(ns, "人1-別的伺服器")], nil, "the oldest gone")
        -- who: 500.
        for i = 1, 520 do x.who["測" .. i .. "-x"] = { at = ns.now() - 1000 + i } end
        XG.prune()
        local n = 0
        for _ in pairs(x.who) do n = n + 1 end
        eq(n, 500, "who: 500")
        x.seen.a = { at = ns.now() - 366 * 86400 }; x.seen.b = { at = ns.now() - 364 * 86400 }
        x.pend.a = { at = ns.now() - 6 * 86400 }; x.pend.b = { at = ns.now() - 4 * 86400 }
        XG.prune()
        eq(x.seen.a, nil, "seen 365 days"); ok(x.seen.b, "seen kept")
        eq(x.pend.a, nil, "pend 5 days"); ok(x.pend.b, "pend kept")
        -- Items: their own end (here 1 day), at most 5 days.
        wow.advance(86400 + 61)
        eq(XG.itemCount(), 0, "items past their end are gone")
        wow.advance(7 * 86400)
        n = 0
        for _ in pairs(x.who) do n = n + 1 end
        ok(n <= 1, "who: 7 days unheard gone (" .. n .. ")")
    end))

    ---------------------------------------------------------------------------
    -- Switching off (§2.2 point 10, §11), GF Sync, diag
    ---------------------------------------------------------------------------

    test("GF-035-A switch off: withdraw, leave after 5 s, drop what came, stop listening", done(function()
        local c = chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns, { "a=x" })
        connect(ns)
        wow.advance(5)
        ok(lastSent("L").msg:find("a=x", 1, true), "my L out")
        hello(ns, OUT, "別的公會")
        snap(ns, OUT, "L", ns.now(), { "o=x" })
        eq(#XG.items("L"), 1, "theirs in")
        XG.setOn(false)
        eq(XG.isOn(), false, "off")
        wow.advance(2)
        ok(lastSent("L").msg:match("^X1~L~[^~]+~$"), "an empty L (withdrawal)")
        eq(c.leaves[#c.leaves], nil, "not left yet")
        wow.advance(4)
        eq(c.leaves[#c.leaves], "GFTKX1E", "left after 5 s")
        eq(#XG.items("L"), 0, "what came is dropped")
        eq(XG.eventsOn(), false, "events off")
        local n = #xsent()
        wow.advance(3600)
        eq(#xsent(), n, "nothing more sent")
        local rx0, xg0 = XG.stats.rx, ns.Comm.rx().xg
        from(OUT, "X1~H~1~x~y~~")
        eq(XG.stats.rx, rx0, "not handled after off")
        eq(ns.Comm.rx().xg, xg0, "not in the cross-guild bucket after off")
        -- On again: joins again.
        XG.setOn(true)
        wow.advance(5)
        eq(c.joins[#c.joins].name, "GFTKX1E", "joined again")
    end))

    test("GF-035-A GF Sync never reads db.xg; diag counts GFTKX apart from 不在名冊", done(function()
        chanAPI()
        local ns = login()
        local XG = ns.CrossGuild
        registerL(ns)
        connect(ns)
        local before = ns.Comm.rx().roster
        hello(ns, OUT, "標記外公會")
        snap(ns, OUT, "L", ns.now(), { "q=" .. XG.esc("標記備註") })
        XG.addBlack(key(ns, OUT), "標記黑名單")
        eq(ns.Comm.rx().roster, before, "not counted as not in the roster")
        ok(ns.Comm.rx().xg >= 2, "counted as cross-guild")
        ok(ns.Comm.rxText():find("跨公會", 1, true), "diag says so")
        ok(XG.diagText():find("收下", 1, true), XG.diagText())
        local saved = wow.logout()
        ok(saved.GreenFangToolkitDB.xg, "xg saved")
        local text = wow.serializeSV("GreenFangToolkitDB", saved.GreenFangToolkitDB.sync)
        for _, mark in ipairs({ "標記外公會", "標記備註", "標記黑名單", "外人" }) do
            ok(not text:find(mark, 1, true), "the sync table has no " .. mark)
        end
        ok(#saved.GreenFangToolkitDB.sync.outbox > 0, "the outbox was written")
    end))

    test("GF-035-A a saved switch: on at the next login, joins on its own", done(function()
        local c = chanAPI()
        local ns = login()
        ns.CrossGuild.setOn(true)
        local saved = wow.logout()
        clearAPI()
        c = chanAPI()
        local ns2 = login(nil, saved)
        ok(ns2.CrossGuild.isOn(), "on")
        ok(ns2.CrossGuild.eventsOn(), "listening from ADDON_LOADED (the channel list settling)")
        wow.advance(30)
        eq(c.joins[1] and c.joins[1].name, "GFTKX1E", "joined")
    end))

    ---------------------------------------------------------------------------
    -- UI pieces
    ---------------------------------------------------------------------------

    test("GF-035-A UI: settings, filter bar, source tag, channel hint, black list window", done(function()
        chanAPI()
        local ns = login()
        local XG, U = ns.CrossGuild, ns.CrossGuildUI
        local p = U.settingsPanel(UIParent, 0, 0)
        eq(p.on.checked, false, "off")
        eq(p.hint:GetText(), "關著時：不加入頻道，不送也不收公會外的資料", "hint off")
        p.on:GetScript("OnClick")(p.on)
        eq(XG.isOn(), true, "switched on by the box")
        p.scope.L:GetScript("OnClick")(p.scope.L)
        eq(XG.defaultScope("L"), "x", "listing scope")
        p.camp:GetScript("OnClick")(p.camp)
        eq(XG.get("camp"), true, "camp")
        p.relay:GetScript("OnClick")(p.relay)
        eq(XG.get("relay"), false, "relay off")
        local bar = U.filterBar(UIParent, 0, 0)
        bar.boxes.o:GetScript("OnClick")(bar.boxes.o)
        eq(XG.get("filter").o, false, "filter o")
        local hint = U.channelHint(UIParent)
        eq(hint.refresh(), "等遊戲頻道都加入後再連線", "waiting")
        wow.advance(30)
        from(ME, lastSent("H").msg)
        eq(hint.refresh(), "", "nothing to say when connected")
        hello(ns, OUT, "別的公會")
        local tag = U.sourceTag(UIParent)
        tag.set(key(ns, OUT))
        eq(tag:GetText(), "其他公會（自稱：別的公會）", "tag")
        eq(U.askBlack(key(ns, MATE)), false, "no black list for my guild")
        ok(U.askBlack(key(ns, OUT)), "asked")
        local a = U.askFrame()
        a.edit:SetText("不守信用")
        a.yes:GetScript("OnClick")(a.yes)
        eq(GreenFangToolkitDB.xg.black[key(ns, OUT)].note, "不守信用", "added with the note")
        local w = U.blackWindow()
        ok(w:IsShown(), "window")
        eq(w.rows[1].name:GetText(), "外人", "listed")
        w.rows[1].remove:GetScript("OnClick")(w.rows[1].remove)
        ok(w.undo:IsShown(), "undo offered")
        w.undo:GetScript("OnClick")(w.undo)
        ok(GreenFangToolkitDB.xg.black[key(ns, OUT)], "back")
        U.open()
        ok(U.window():IsShown(), "/gftk xg window")
        ns.handleSlash("xg")
        ok(U.window():IsShown(), "slash")
    end))

    -- §14.7: 事務設定 opens 同步與診斷; a section at the end of its text holds
    -- 「跨公會（測試中）」, which opens the window. Nothing above it moves.
    test("gf035a 事務設定 has 跨公會（測試中）: its own section at the end, a 跨公會 button opens the window", done(function()
        local ns = login()
        local U, D, K = ns.CrossGuildUI, ns.Diag, GFTESTL_KIT
        local secs = D.sections()
        eq(secs[#secs].title, "跨公會（測試中）", "the last section")
        eq(U.DIAG_SECTION, #secs, "its index")
        ns.Framework.open("orders")
        local s = ns.Framework.settingsButton()
        ok(not D.isShown(), "closed")
        s:GetScript("OnClick")(s)
        ok(D.isShown(), "事務設定 opens 同步與診斷")
        local w = D.window()
        local head = D.heads()[#secs]
        eq(head:GetText(), "跨公會（測試中）", "the heading")
        eq(D.lines()[#secs]:GetText(), "跨公會：關閉", "the text while off")
        local b = U.diagButton
        ok(b and b:IsShown() and b._parent == w.content, "the button in the scrolling text")
        eq(b:GetText(), "跨公會", "its name (GF-UI-B: 2-4 characters)")
        eq(b._h, 30, "30 px (GF-UI-B)")
        local br, hr, lr = K.rectOf(b), K.rectOf(head), K.rectOf(D.lines()[#secs])
        eq(br.t, hr.t + 8, "on the title row, 8 px into the gap above")
        eq(br.b, lr.t, "its bottom meets the text's top")
        local prev = K.rectOf(D.lines()[#secs - 1])
        ok(br.t <= prev.b, "clear of the section above")
        ok(br.l > hr.l + ns.labelWidth("跨公會（測試中）"), "right of the title")
        ok(br.r <= K.rectOf(w.content).r, "inside the text width")
        eq(K.hitAt((br.l + br.r) / 2, (br.t + br.b) / 2), b, "a click reaches it")
        ok(not U.window() or not U.window():IsShown(), "window closed before the click")
        b:GetScript("OnClick")(b)
        ok(U.window():IsShown(), "the click opens 跨公會（測試中）")
        -- A second open keeps the one button; a setting change redraws the text.
        D.open()
        eq(U.diagButton, b, "one button")
        ns.CrossGuild.setOn(true)
        ok(D.lines()[#secs]:GetText() ~= "跨公會：關閉", "redrawn when switched on")
        ns.CrossGuild.setOn(false)
    end))
end
