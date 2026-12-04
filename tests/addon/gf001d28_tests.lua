-- GF-001-D28 (GF-020-B 甲＋丙, D-025): one-to-one addon WHISPERs between
-- members. This realm writes a sender 「名字 姓氏-伺服器」 and silently drops a
-- whisper addressed that way ("No player named" comes about 110 s later, if at
-- all), so a whisper first goes to 「名字 姓氏」, then 「名字-姓氏」, and only
-- then the name as written. Whispers (Share and the ledgers together) go at
-- most Share.WHISPER_PER_MIN a minute and wait Share.WHISPER_PAUSE after the
-- server says too fast or a send fails; GUILD messages are not held.
-- Made-up names and GUIDs; offline only. Run alone: run_lupa.py --only GF-001-D28

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local GUID_A, GUID_B = "Player-0000-0000000A", "Player-0000-0000000B"
    local A_B = "0000-0000000B"

    local function roster()
        return {
            { name = "測試甲 姓甲", rank = "會員", level = 32, class = "德魯伊", classToken = "DRUID",
              zone = "雷霆崖", online = true, guid = GUID_A },
            { name = "測試乙 姓乙", rank = "會長", level = 60, class = "戰士", classToken = "WARRIOR",
              zone = "奧格瑪", online = true, guid = GUID_B },
        }
    end
    local function login(realm)
        local p = wow.defaultPlayer()
        p.name, p.guid, p.realm = "測試甲", GUID_A, realm or "測試伺服器"
        wow.reset({ player = p, roster = roster() })
        local ns = wow.login(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        wow.advance(25)
        return ns, wow.captureClient().state
    end
    local function notFound(name)
        return wow.systemMessage(string.format(ERR_CHAT_PLAYER_NOT_FOUND_S, name))
    end
    local function whispers(state, from)
        local n = 0
        for i = (from or 0) + 1, #state.sent do
            if state.sent[i].chatType == "WHISPER" then n = n + 1 end
        end
        return n
    end
    -- 乙 is heard just now (so Share may whisper them).
    local function hear(ns, sender)
        local v = ns.Share.encodeValue("B", { level = 44, classToken = "WARRIOR" })
        local t = ns.Share.serverNow()
        ns.Share.onMessage(ns.Share.PREFIX, "S1~V~" .. A_B .. "~B~" .. ns.Share.b36(t) .. "~"
            .. ns.Share.hash(v) .. "~" .. v, "GUILD", sender or "測試乙 姓乙-測試伺服器")
    end

    test("GF-001-D28 1 name forms: only a name, 名字 姓氏, with the realm, realm unreadable", function()
        local ns = login()
        local F = ns.Share.nameForms
        ok(T.deepEq(F("測試甲"), { "測試甲" }), "only a name: as it is")
        ok(T.deepEq(F("測試甲 姓甲"), { "測試甲 姓甲", "測試甲-姓甲" }), "名字 姓氏: then 名字-姓氏")
        -- (別的伺服器: the 裸名字模式 run keeps this text as it is.)
        ok(T.deepEq(F("測試甲 姓甲-別的伺服器"), { "測試甲 姓甲", "測試甲-姓甲", "測試甲 姓甲-別的伺服器" }),
            "with the realm: without it first, the name as written last")
        ok(T.deepEq(F("測試甲-別的伺服器"), { "測試甲", "測試甲-別的伺服器" }), "Name-Realm: Name first")
        ok(T.deepEq(F("測試甲 姓甲-"), { "測試甲 姓甲", "測試甲-姓甲", "測試甲 姓甲-" }),
            "realm unreadable (「名字 姓氏-」)")
        ok(T.deepEq(F(""), {}), "nothing")
        local ns2 = login("")
        eq(ns2.realm(), "", "the realm cannot be read")
        eq(ns2.Share.whisperName("測試乙 姓乙-測試伺服器"), "測試乙 姓乙", "still 名字 姓氏 first")
        eq(ns2.Share.whisperName("測試乙 姓乙"), "測試乙 姓乙", "a bare sender too")
    end)

    test("GF-001-D28 2 ledgers and Share whisper 名字 姓氏 first; No player named moves on, even 110 s late", function()
        local ns, state = login()
        local S = ns.Share
        eq(S.whisperName("測試乙 姓乙-測試伺服器"), "測試乙 姓乙", "ledger: without the realm first")
        eq(S.whisperName("測試乙"), "測試乙", "ledger: only a name stays")
        eq(S.whisperName("無此人-測試伺服器"), "無此人", "not in the roster: without the realm too")
        local a = S.authorOf(GUID_B)
        eq(S.usableForm(a, { name = "測試乙 姓乙-測試伺服器" }), "測試乙 姓乙", "Share: without the realm first")
        hear(ns)
        eq(S.targetFor(a), nil, "no WHISPER mark yet: GUILD")
        -- The server does not know 「測試乙 姓乙」: its answer comes 110 s later.
        S.noteWhisper("測試乙 姓乙")
        wow.advance(110)
        ok(notFound("測試乙 姓乙"), "the late No player named line is ours and hidden")
        eq(S.whisperName("測試乙 姓乙-測試伺服器"), "測試乙-姓乙", "next: 名字-姓氏")
        S.noteWhisper("測試乙-姓乙", "測試乙 姓乙-測試伺服器")
        ok(notFound("測試乙-姓乙"), "hidden")
        -- Last the name as written (裸名字模式: that is 「名字 姓氏」 again, so the first part).
        eq(S.whisperName("測試乙 姓乙-測試伺服器"), wow.BARE and "測試乙" or "測試乙 姓乙-測試伺服器",
            "last: the name as written")
        eq(#state.systemShown, 0, "nothing shown in chat")
        eq(S.stats.notFound, 2, "counted")
    end)

    test("GF-001-D28 3 whisper pace: at most 15 a minute (Share and ledgers together); GUILD not held", function()
        local ns, state = login()
        local S = ns.Share
        hear(ns)
        local a = S.authorOf(GUID_B)
        local led = ns.Ledger.list[1]
        local start = #state.sent
        for i = 1, 12 do S.enqueue("S1~X~" .. i, "data", { a = a, name = "測試乙 姓乙" }) end
        led.lastHeard[ns.keyName("測試乙 姓乙-測試伺服器")] = ns.now()
        for i = 1, 8 do led:enqueue("L1~X~" .. i, "測試乙 姓乙-測試伺服器", true) end
        S.enqueue("S1~Z~guild", "claim")
        wow.advance(30)
        local guildSent = false
        for i = start + 1, #state.sent do
            local m = state.sent[i]
            if m.chatType == "GUILD" and m.msg == "S1~Z~guild" then guildSent = true end
            if m.chatType == "WHISPER" then eq(m.target, "測試乙 姓乙", "whispered without the realm") end
        end
        ok(guildSent, "the GUILD message behind the whispers went")
        eq(whispers(state, start), 15, "15 whispers in the first minute, not 20")
        ok(S.whisperQueueText():find("排隊 5 則", 1, true), S.whisperQueueText())
        -- Keep 乙 heard (they are asking), let the minute pass.
        for _ = 1, 8 do wow.advance(5); hear(ns); led.lastHeard[ns.keyName("測試乙 姓乙-測試伺服器")] = ns.now() end
        eq(whispers(state, start), 20, "the other 5 went after the minute")
        ok(S.whisperQueueText():find("排隊 0 則", 1, true), S.whisperQueueText())
        ok(S.whisperQueueText():find("上次暫停：沒有", 1, true), "no pause yet")
    end)

    test("GF-001-D28 4 too fast or a failed send: whispers wait 60 s, then go again; GUILD goes meanwhile", function()
        local ns, state = login()
        local S = ns.Share
        hear(ns)
        local a = S.authorOf(GUID_B)
        local real = C_ChatInfo.SendAddonMessage
        local answer = 3 -- the server: too fast
        C_ChatInfo.SendAddonMessage = function(p, m, ch, to)
            if ch == "WHISPER" and answer then return answer end
            return real(p, m, ch, to)
        end
        local start = #state.sent
        S.enqueue("S1~X~1", "data", { a = a, name = "測試乙 姓乙" })
        wow.advance(2)
        ok(not S.whisperReady(), "paused")
        ok(S.whisperQueueText():find("伺服器說太快", 1, true), S.whisperQueueText())
        ok(S.whisperQueueText():find("暫停中", 1, true), "says it is paused")
        answer = nil
        S.enqueue("S1~Z~guild", "claim")
        wow.advance(5)
        eq(whispers(state, start), 0, "no whisper during the pause")
        ok(state.sent[#state.sent].chatType == "GUILD", "GUILD went during the pause")
        for _ = 1, 12 do wow.advance(5); hear(ns) end
        ok(S.whisperReady(), "pace back after 60 s")
        eq(whispers(state, start), 1, "the held whisper went after the pause")
        -- A send that fails some other way (9, a general error) also pauses;
        -- 12 (that player is offline) does not.
        answer = 9
        S.enqueue("S1~X~2", "data", { a = a, name = "測試乙 姓乙" })
        wow.advance(2)
        ok(not S.whisperReady(), "paused after a failed send")
        ok(S.whisperQueueText():find("送出失敗", 1, true), S.whisperQueueText())
        ok(S.whisperQueueText():find("排隊 1 則", 1, true), "the failed whisper is kept: " .. S.whisperQueueText())
        answer = nil
        for _ = 1, 13 do wow.advance(5); hear(ns) end
        eq(whispers(state, start), 2, "it went after the pause")
        eq(state.sent[#state.sent].msg, "S1~X~2", "the same message")
        answer = 12
        S.enqueue("S1~X~3", "data", { a = a, name = "測試乙 姓乙" })
        wow.advance(2)
        ok(S.whisperReady(), "an offline player does not pause the others")
        C_ChatInfo.SendAddonMessage = real
    end)

    test("GF-001-D28 5 ledger whispers wait for the pace; the ledger's GUILD messages do not", function()
        local ns, state = login()
        local S = ns.Share
        local led = ns.Ledger.list[1]
        S.whisperGate.pausedUntil = ns.now() + 60
        local start = #state.sent
        led.lastHeard[ns.keyName("測試乙 姓乙")] = ns.now()
        led:enqueue("L1~X~w", "測試乙 姓乙", true)
        led:enqueue("L1~X~g", nil, true)
        wow.advance(10)
        eq(whispers(state, start), 0, "the ledger whisper waits")
        local seen = false
        for i = start + 1, #state.sent do if state.sent[i].msg == "L1~X~g" then seen = true end end
        ok(seen, "the ledger's GUILD message went (" .. tostring(state.sent[#state.sent].msg) .. ")")
        ok(S.whisperQueueText():find("排隊 1 則", 1, true), S.whisperQueueText())
        led.lastHeard[ns.keyName("測試乙 姓乙")] = ns.now() + 60
        wow.advance(55)
        eq(whispers(state, start), 1, "then it went")
    end)

    test("GF-001-D28 7 a quiet requester gets all 60 whispers (Share 40, ledger 20) though the pace holds them minutes", function()
        local ns, state = login()
        local S = ns.Share
        hear(ns) -- heard once, then quiet
        local a = S.authorOf(GUID_B)
        local led = ns.Ledger.list[1]
        local heard = "測試乙 姓乙-測試伺服器"
        led.lastHeard[ns.keyName(heard)] = ns.now()
        local start = #state.sent
        for i = 1, 40 do ok(S.enqueue("S1~X~" .. i, "data", { a = a, name = "測試乙 姓乙" }), "queued " .. i) end
        for i = 1, 20 do led:enqueue("L1~X~" .. i, heard, true) end
        wow.advance(55)
        eq(whispers(state, start), 15, "15 in the first minute")
        wow.advance(205) -- past TARGET_FRESH (120 s) since they were heard
        eq(whispers(state, start), 60, "all 60 went in about four minutes, none dropped")
        eq(S.stats.dropped, 0, "Share dropped none")
        eq(led.stats.dropped, 0, "the ledger dropped none")
        -- Not held by the pace: someone quiet for 120 s is still not whispered.
        wow.enterCombat()
        S.enqueue("S1~X~late", "data", { a = a, name = "測試乙 姓乙" })
        wow.advance(130)
        wow.leaveCombat()
        wow.advance(5)
        eq(whispers(state, start), 60, "a member quiet for 2 minutes (not held by the pace) is not whispered")
        eq(S.stats.dropped, 1, "dropped as before")
    end)

    test("GF-001-D28 8 a whisper that keeps failing is tried 3 times, then dropped; the ledger keeps it too", function()
        local ns, state = login()
        local S = ns.Share
        hear(ns)
        local a = S.authorOf(GUID_B)
        local real = C_ChatInfo.SendAddonMessage
        local tries = 0
        C_ChatInfo.SendAddonMessage = function(p, m, ch, to)
            if ch == "WHISPER" then tries = tries + 1; return 9 end
            return real(p, m, ch, to)
        end
        S.enqueue("S1~X~1", "data", { a = a, name = "測試乙 姓乙" })
        for _ = 1, 30 do wow.advance(5); hear(ns) end
        eq(tries, 3, "tried three times, a minute apart")
        eq(S.whisperQueueText():find("排隊 0 則", 1, true) ~= nil, true, S.whisperQueueText())
        eq(S.stats.dropped, 1, "then dropped")
        -- The ledger: one failure, then it goes.
        tries = 0
        local led = ns.Ledger.list[1]
        S.whisperGate.pausedUntil = 0
        local fail = true
        C_ChatInfo.SendAddonMessage = function(p, m, ch, to)
            if ch == "WHISPER" and fail then tries = tries + 1; fail = false; return 11 end
            return real(p, m, ch, to)
        end
        local start = #state.sent
        led.lastHeard[ns.keyName("測試乙 姓乙")] = ns.now()
        led:enqueue("L1~X~w", "測試乙 姓乙", true)
        wow.advance(5)
        eq(tries, 1, "failed once")
        eq(led:queued(), 1, "kept in the ledger queue")
        wow.advance(65)
        eq(whispers(state, start), 1, "sent after the pause")
        eq(led:queued(), 0, "and gone from the queue")
        C_ChatInfo.SendAddonMessage = real
    end)

    test("GF-001-D28 6 同步與診斷 has the whisper line, no names", function()
        local ns = login()
        local text = ns.Diag.shareText()
        ok(text:find("一對一密語：排隊 0 則（每分鐘最多 15 則）｜上次暫停：沒有", 1, true), text)
        ok(not text:find("測試乙", 1, true), "no names")
    end)
end
