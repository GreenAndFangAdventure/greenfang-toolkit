-- GF-PROBE-2 (D-025): the 「探測」 window (Probe.Live in Probe.lua). The mock
-- client gets the channel, quest, unit and item functions each test needs;
-- made-up names, IDs and GUIDs only.

return function(T)
    local test0, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    -- Globals the tests install; put back after each test so later files see the plain mock.
    local LEAK = { "JoinTemporaryChannel", "GetChannelName", "LeaveChannelByName", "ChatFrame_RemoveChannel",
        "ChatFrame1", "UnitExists", "UnitIsPlayer", "UnitIsUnit", "UnitName", "GetUnitName", "C_QuestLog",
        "GetQuestLogTitle", "GetInstanceInfo", "UnitIsVisible", "UnitInRange", "UnitIsConnected", "C_Map",
        "C_Item", "C_Spell", "C_UnitAuras", "GetTime", "ChatFrameUtil" }
    local function test(name, fn)
        test0(name, function()
            local saved = {}
            for _, n in ipairs(LEAK) do saved[n] = rawget(_G, n) end
            local good, err = pcall(fn)
            for _, n in ipairs(LEAK) do _G[n] = saved[n] end
            if not good then error(err, 0) end
        end)
    end

    local function login(saved)
        wow.reset()
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession(); ns.Adventure.resetSession()
        return ns
    end

    local OTHER = "阿綠"
    local OTHER_FULL = "阿綠 獠牙"
    local REALM = "別的伺服器"

    -- A channel the client joins at once; LeaveChannelByName recorded.
    local function installChannel(opts)
        opts = opts or {}
        local st = { joined = {}, left = {}, removed = {} }
        JoinTemporaryChannel = function(name, pw) st.joined[#st.joined + 1] = { name = name, pw = pw } end
        GetChannelName = function(name)
            for _, j in ipairs(st.joined) do if j.name == name and not opts.noId then return 5, name end end
            return 0
        end
        LeaveChannelByName = function(name) st.left[#st.left + 1] = name end
        ChatFrame_RemoveChannel = function(f, name) st.removed[#st.removed + 1] = name end
        ChatFrame1 = ChatFrame1 or CreateFrame("Frame")
        C_ChatInfo.GetChannelRosterInfo = function(id, i) if id == 5 and i <= 2 then return "x" .. i end end
        return st
    end

    -- Another player as the target.
    local function installTarget()
        local unitName = UnitName
        UnitExists = function(u) return u == "target" or u == "player" end
        UnitIsPlayer = function(u) return u == "target" or u == "player" end
        UnitIsUnit = function(a, b) return a == b end
        UnitName = function(u) if u == "target" then return OTHER, nil end return unitName(u) end
        GetUnitName = function(u) if u == "target" then return OTHER_FULL .. "-" .. REALM end end
        wow.state.units = { target = "Player-0000-0BADBEEF" }
    end

    local function sentBy(prefix)
        local out = {}
        for _, m in ipairs(wow.state.sent) do if m.prefix == prefix then out[#out + 1] = m end end
        return out
    end

    local function allStrings(t, acc, seen)
        acc, seen = acc or {}, seen or {}
        if type(t) ~= "table" or seen[t] then return acc end
        seen[t] = true
        for k, v in pairs(t) do
            if type(k) == "string" then acc[#acc + 1] = k end
            if type(v) == "string" then acc[#acc + 1] = v elseif type(v) == "table" then allStrings(v, acc, seen) end
        end
        return acc
    end
    local function savedHas(text)
        for _, s in ipairs(allStrings(GreenFangToolkitDB.probe)) do if s:find(text, 1, true) then return true end end
        return false
    end
    local function has(list, x) for _, v in ipairs(list) do if v == x then return true end end return false end
    local function body(ns, key)
        for _, b in ipairs(ns.Probe.Live.ui.blocks()) do if b.key == key then return b end end
    end

    test("GF-PROBE-2 1 off by default: no listener, nothing saved; 探測 on 同步與診斷 opens four sections", function()
        local ns = login()
        local L = ns.Probe.Live
        eq(#L.registeredEvents(), 0, "no event registered at login")
        eq(L.frame(), nil, "no frame made before a probe starts")
        ns.Diag.open()
        local b = ns.Diag.probeButton
        ok(b and b:IsShown(), "探測 button on 同步與診斷")
        eq(b:GetText(), "探測", "its name")
        wow.click(b)
        ok(L.ui.isShown(), "the probe window opens")
        local keys = {}
        for _, blk in ipairs(L.ui.blocks()) do keys[#keys + 1] = blk.key end
        eq(table.concat(keys, ","), "comm,adv,layer,fire,raid,party,locks,loot,time", "four sections, the four raid ones (GF-028-B) and 伺服器時間 (GF-056-A)")
        eq(GreenFangToolkitDB.probe and GreenFangToolkitDB.probe.live, nil, "opening saves nothing")
        eq(#L.registeredEvents(), 0, "still no listener")
        ok(body(ns, "comm").body:GetText():find("請另一位也打開這頁、按「接收」", 1, true), "two-player how-to on screen")
        ok(ns.Probe.diagText():find("按左下「探測」", 1, true), "the diag line points to it")
        ok(ns.Probe.diagText():find("/gftk probe", 1, true), "the old line stays")
        -- The layout of 同步與診斷 with the new button.
        local K = GFTESTL_KIT
        if K then
            local w = ns.Diag.window()
            w._gfTheme = ns.Theme.FONT.button
            local lay = K.layoutProblems(w)
            eq(table.concat(lay, " | "), "", "同步與診斷: no overlap")
            local hits = K.hitProblems(w)
            eq(table.concat(hits, " | "), "", "every button takes its click")
        end
    end)

    test("GF-PROBE-2 2 外包通訊 alone: YELL, a hidden channel (button and timer), the echo; left after 60 s", function()
        local ns = login()
        local L = ns.Probe.Live
        local ch = installChannel()
        wow.state.sent = {}
        local c = L.startComm()
        ok(c, "started")
        ok(has(L.registeredEvents(), "CHAT_MSG_ADDON"), "listens while testing")
        ok(has(L.registeredEvents(), "CHAT_MSG_CHANNEL_NOTICE"), "channel notices too")
        local s = sentBy(L.PREFIX)
        eq(#s, 1, "one message at once")
        eq(s[1].chatType, "YELL", "the YELL addon message")
        eq(#ch.joined, 1, "a channel joined")
        ok(ch.joined[1].name:find("^GFTKP"), "our channel name")
        ok(ch.joined[1].pw and ch.joined[1].pw ~= "", "with a password")
        eq(#ch.removed, 0, "the chat frames' channel lists are never changed (Happy Camper: taint)")
        eq(c.whisper.none, "notarget", "no target: no whisper")
        local token = s[1].msg:match("~(%w+)$")
        wow.fireRaw("CHAT_MSG_ADDON", L.PREFIX, "Y~" .. token, "YELL", "測試甲")
        eq(c.yell.echo, true, "own YELL echo heard")
        wow.advance(L.TIMER_SEND_DELAY + 0.1)
        s = sentBy(L.PREFIX)
        eq(s[2] and s[2].chatType, "CHANNEL", "the timer send")
        eq(s[2].target, 5, "to the channel number")
        eq(c.roster, 2, "channel roster read")
        ok(L.channelClick(), "頻道送")
        s = sentBy(L.PREFIX)
        eq(s[3].chatType, "CHANNEL", "the button send")
        ok(s[3].msg:find("^C1~"), "marked as the button send")
        wow.fireRaw("CHAT_MSG_ADDON", L.PREFIX, "C2~" .. token, "CHANNEL", "測試甲")
        -- A refusal notice of our channel is counted.
        wow.fireRaw("CHAT_MSG_CHANNEL_NOTICE", "NOT_ALLOWED_IN_CHANNEL", "", "", "5. " .. ch.joined[1].name, "", "", 0, 5, ch.joined[1].name)
        eq(c.notices.NOT_ALLOWED_IN_CHANNEL, 1, "server notice counted")
        ok(c.noticeText[1]:find("CHAT_MSG_CHANNEL_NOTICE|NOT_ALLOWED_IN_CHANNEL|5. GFTKP", 1, true), "raw notice kept: " .. c.noticeText[1])
        wow.advance(L.COMM_SECONDS)
        eq(ch.left[1], ch.joined[1].name, "the channel left")
        eq(c.running, false, "finished")
        eq(c.channel, nil, "no channel kept")
        eq(#L.registeredEvents(), 0, "listeners removed")
        ns.Diag.open(); L.ui.open(); wow.advance(1)
        local text = body(ns, "comm").body:GetText()
        ok(text:find("1 喊（YELL）：通", 1, true), text)
        ok(text:find("隱藏頻道（計時器送）：通", 1, true), text)
        ok(text:find("隱藏頻道（按鈕送）：不通", 1, true), text)
        ok(text:find("NOT_ALLOWED_IN_CHANNEL 1 次", 1, true), text)
        ok(text:find("頻道可能已滿或被拒（不一定是伺服器擋）", 1, true), text)
        ok(text:find("通知原文：CHAT_MSG_CHANNEL_NOTICE|NOT_ALLOWED_IN_CHANNEL", 1, true), text)
        -- Only YELL / CHANNEL / WHISPER under our prefix; no channel or YELL send of another prefix.
        for _, m in ipairs(wow.state.sent) do
            if m.prefix == L.PREFIX then ok(L.CHAT_TYPES[m.chatType], "allowed type " .. tostring(m.chatType))
            else ok(m.chatType == "GUILD" or m.chatType == "WHISPER", "other prefixes: GUILD / WHISPER only, got " .. tostring(m.chatType)) end
        end
    end)

    test("GF-PROBE-2 3 our channel's notices are hidden in chat; other channels are not", function()
        local ns = login()
        local L = ns.Probe.Live
        local ch = installChannel()
        L.startComm()
        local name = ch.joined[1].name
        local filters = wow.state.chatFilters.CHAT_MSG_CHANNEL_NOTICE or {}
        ok(#filters >= 1, "a notice filter")
        local hide = false
        for _, f in ipairs(filters) do if f(nil, "CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "5. " .. name, "", "", 0, 5, name) then hide = true end end
        ok(hide, "our join notice hidden")
        local other = false
        for _, f in ipairs(filters) do if f(nil, "CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "1. 綜合", "", "", 0, 1, "綜合") then other = true end end
        ok(not other, "綜合 not hidden")
        L.stopComm()
        eq(ch.left[1], name, "停止 leaves at once")
    end)

    test("GF-PROBE-2 4 密語 three forms to the target; not-found and the reply are noted; names never saved", function()
        local ns = login()
        local L = ns.Probe.Live
        installChannel()
        installTarget()
        wow.state.sent = {}
        local c = L.startComm()
        local w = {}
        for _, m in ipairs(sentBy(L.PREFIX)) do if m.chatType == "WHISPER" then w[#w + 1] = m.target end end
        eq(table.concat(w, "|"), OTHER .. "|" .. OTHER_FULL .. "|" .. OTHER_FULL .. "-" .. REALM, "three forms")
        eq(c.whisper[1].form, "只有名字", "form 1 label")
        wow.fireRaw("CHAT_MSG_SYSTEM", string.format(ERR_CHAT_PLAYER_NOT_FOUND_S, OTHER))
        eq(c.whisper[1].notFound, true, "not found noted for form 1")
        eq(c.whisper[2].notFound, nil, "not for form 2")
        local token = sentBy(L.PREFIX)[1].msg:match("~(%w+)$")
        wow.fireRaw("CHAT_MSG_ADDON", L.PREFIX, "R~" .. token, "WHISPER", OTHER_FULL .. "-" .. REALM)
        eq(c.reply, "名字 姓氏-伺服器", "the reply and how its sender is written")
        L.ui.open(); wow.advance(1)
        local text = body(ns, "comm").body:GetText()
        ok(text:find("「" .. OTHER_FULL .. "」", 1, true), "the name shown on screen")
        ok(text:find("跳出「找不到玩家」", 1, true), text)
        ok(not savedHas(OTHER), "no player name in the saved file")
        ok(not savedHas("BADBEEF"), "no player GUID in the saved file")
        wow.advance(L.COMM_SECONDS)
    end)

    test("GF-PROBE-2 5 接收: records what arrived and answers one whisper once; stops after 3 minutes", function()
        local ns = login()
        local L = ns.Probe.Live
        wow.state.sent = {}
        ok(L.startReceive(), "receiving")
        ok(has(L.registeredEvents(), "CHAT_MSG_ADDON"), "listening")
        wow.fireRaw("CHAT_MSG_ADDON", L.PREFIX, "Y~ab12", "YELL", OTHER_FULL)
        wow.fireRaw("CHAT_MSG_ADDON", L.PREFIX, "W2~ab12", "WHISPER", OTHER_FULL .. "-" .. REALM)
        wow.fireRaw("CHAT_MSG_ADDON", L.PREFIX, "W3~ab12", "WHISPER", OTHER_FULL .. "-" .. REALM)
        wow.fireRaw("CHAT_MSG_ADDON", "OTHER1", "W1~ab12", "WHISPER", OTHER_FULL) -- another prefix: ignored
        local rx = GreenFangToolkitDB.probe.live.rx
        eq(#rx.got, 3, "three arrived")
        eq(rx.got[2].shape, "名字 姓氏-伺服器", "sender shape kept")
        local replies = {}
        for _, m in ipairs(sentBy(L.PREFIX)) do replies[#replies + 1] = m.chatType .. ":" .. m.msg .. ":" .. tostring(m.target) end
        eq(table.concat(replies, ","), "WHISPER:R~ab12:" .. OTHER_FULL .. "-" .. REALM, "one reply, to the sender as written")
        ok(not savedHas(OTHER), "no name saved")
        L.ui.open(); wow.advance(1)
        ok(body(ns, "comm").body:GetText():find("寄件人寫成「" .. OTHER_FULL, 1, true), "the sender on screen")
        wow.advance(L.RECEIVE_SECONDS)
        ok(rx.endedAt, "ended")
        eq(#L.registeredEvents(), 0, "listener removed")
    end)

    test("GF-PROBE-2 6 combat: nothing starts and the window is not redrawn", function()
        local ns = login()
        local L = ns.Probe.Live
        installChannel()
        L.ui.open(); wow.advance(1)
        local before = body(ns, "adv").big:GetText()
        wow.enterCombat()
        wow.state.sent = {}
        local r, why = L.startComm()
        eq(r, nil, "comm refused"); eq(why, "combat", "because of combat")
        eq(select(2, L.setAdv(true)), "combat", "adv refused")
        eq(#wow.state.sent, 0, "nothing sent")
        eq(#L.registeredEvents(), 0, "nothing registered")
        L.ui.refresh()
        eq(body(ns, "adv").big:GetText(), before, "not redrawn in combat")
        wow.leaveCombat()
        ok(L.setAdv(true), "after combat it starts")
        wow.advance(4)
        ok(body(ns, "adv").big:GetText():find("記錄中", 1, true), "redrawn after combat")
        L.setAdv(false)
    end)

    -- Quest log and party for 冒險訊號.
    local function installQuests(list)
        C_QuestLog = C_QuestLog or {}
        C_QuestLog.GetNumQuestLogEntries = function() return #list, #list end
        C_QuestLog.GetInfo = function(i)
            local q = list[i]
            if q then return { questID = q.id, title = q.title, isHeader = false, isComplete = q.done and 1 or nil } end
        end
        GetQuestLogTitle = function(i)
            local q = list[i]
            if q then return q.title, 30, nil, false, false, q.done and 1 or nil, 0, q.id end
        end
    end

    test("GF-PROBE-2 7 冒險訊號: boss events, 未完成 to 完成 once, nearby party, transit ignored, cap", function()
        local ns = login()
        local L = ns.Probe.Live
        local quests = { { id = 101, title = "殺狼", done = false }, { id = 102, title = "送信", done = true } }
        installQuests(quests)
        GetInstanceInfo = function() return "死亡礦坑", "party", 1, "普通", 5, 0, false, 36, 5 end
        UnitExists = function(u) return u == "party1" or u == "player" end
        UnitIsVisible = function(u) return u == "party1" end
        UnitInRange = function(u) return false end
        UnitIsConnected = function(u) return true end
        C_Map = { GetBestMapForUnit = function(u) return 1429 end }
        ok(L.setAdv(true), "on")
        for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "QUEST_LOG_UPDATE", "PLAYER_LEAVING_WORLD" }) do
            ok(has(L.registeredEvents(), e), "listens " .. e)
        end
        wow.advance(2)
        local adv = GreenFangToolkitDB.probe.live.adv
        eq(adv.log[1].e, "BASE", "the first read builds the baseline")
        eq(adv.log[1].n, 2, "two quests")
        wow.fireRaw("ENCOUNTER_START", 1144, "礦坑首領", 1, 5)
        wow.fireRaw("ENCOUNTER_END", 1144, "礦坑首領", 1, 5, 1)
        wow.fireRaw("BOSS_KILL", 1144, "礦坑首領")
        eq(adv.log[2].e, "ENCOUNTER_START", "start logged")
        eq(adv.log[3].success, 1, "end logged with success")
        ok(adv.log[3].inst:find("死亡礦坑/party/1", 1, true), "GetInstanceInfo values: " .. tostring(adv.log[3].inst))
        eq(adv.log[3].near[1].visible, true, "party1 visible")
        eq(adv.log[3].near[1].inRange, false, "party1 not in range")
        eq(adv.log[3].near[1].sameMap, true, "same map")
        quests[1].done = true
        wow.fireRaw("UI_INFO_MESSAGE", 0, "灰狼：8/8")
        wow.fireRaw("QUEST_LOG_UPDATE")
        wow.advance(2)
        local done = adv.log[5]
        eq(done.e, "DONE", "未完成 to 完成")
        eq(done.q, 101, "that quest")
        eq(done.legacy, "1", "the old reading too")
        eq(done.info, "灰狼：8/8", "the info line")
        ok(done.order:find("UI_INFO_MESSAGE,QUEST_LOG_UPDATE", 1, true), "event order: " .. done.order)
        wow.fireRaw("QUEST_LOG_UPDATE"); wow.advance(2)
        eq(#adv.log, 5, "counted once")
        -- Loading screen: the client says 未完成 for a while; not believed.
        wow.fireRaw("PLAYER_LEAVING_WORLD")
        quests[2].done = false
        wow.fireRaw("QUEST_LOG_UPDATE"); wow.advance(2)
        eq(adv.log[7].e, "UNDONE", "noted"); eq(adv.log[7].ignored, true, "but ignored")
        quests[2].done = true
        wow.fireRaw("PLAYER_ENTERING_WORLD", false, false)
        wow.fireRaw("QUEST_LOG_UPDATE"); wow.advance(2)
        local dones = 0
        for _, e in ipairs(adv.log) do if e.e == "DONE" then dones = dones + 1 end end
        eq(dones, 1, "back from loading: not 完成 again")
        -- At most MAX entries.
        for i = 1, L.MAX.adv + 5 do wow.fireRaw("BOSS_KILL", i, "x") end
        eq(#adv.log, L.MAX.adv, "capped")
        ok((adv.dropped or 0) >= 5, "the rest counted")
        L.ui.open(); wow.advance(1)
        ok(body(ns, "adv").big:GetText():find("記錄中", 1, true), "big state line")
        L.setAdv(false)
        eq(#L.registeredEvents(), 0, "off: every listener removed")
        eq(adv.on, false, "saved as off")
    end)

    test("GF-PROBE-2 8 shared events: 位面 keeps PLAYER_TARGET_CHANGED when 冒險訊號 stops", function()
        local ns = login()
        local L = ns.Probe.Live
        L.setAdv(true); L.setLayer(true)
        ok(has(L.registeredEvents(), "PLAYER_TARGET_CHANGED"), "registered")
        L.setAdv(false)
        ok(has(L.registeredEvents(), "PLAYER_TARGET_CHANGED"), "kept for 位面")
        ok(not has(L.registeredEvents(), "ENCOUNTER_END"), "冒險 events gone")
        L.setLayer(false)
        eq(#L.registeredEvents(), 0, "all gone")
        local f = L.frame()
        eq(f:GetScript("OnUpdate"), nil, "no OnUpdate")
    end)

    test("GF-PROBE-2 9 位面: zone code from NPC / object GUIDs; players, combat and secrets skipped", function()
        local ns = login()
        local L = ns.Probe.Live
        C_Map = { GetBestMapForUnit = function() return 1413 end }
        wow.state.units = { target = "Creature-0-6871-0-1234-5678-0000ABCDEF" }
        ok(L.setLayer(true), "on (reads the current target)")
        local layer = GreenFangToolkitDB.probe.live.layer
        eq(layer.log[1].zone, "1234", "zone code")
        eq(layer.log[1].npc, 5678, "NPC id")
        eq(layer.log[1].server, "6871", "server part")
        eq(layer.log[1].spawnLen, 10, "spawn part length only")
        wow.fireRaw("PLAYER_TARGET_CHANGED")
        eq(#layer.log, 1, "same NPC once")
        wow.state.units = { target = "Player-0000-0BADBEEF", mouseover = "Vehicle-0-6871-0-1234-9999-0000000001" }
        wow.fireRaw("PLAYER_TARGET_CHANGED")
        eq(#layer.log, 1, "a player is not recorded")
        wow.fireRaw("UPDATE_MOUSEOVER_UNIT")
        eq(layer.log[2].kind, "Vehicle", "mouse over")
        wow.fireRaw("PLAYER_SOFT_INTERACT_CHANGED", nil, "GameObject-0-6871-0-1234-180000-0000000002")
        eq(layer.log[3].src, "soft", "soft interact")
        eq(layer.log[3].npc, 180000, "the object id")
        wow.enterCombat()
        wow.state.units = { target = "Creature-0-6871-0-4321-1111-0000000003" }
        wow.fireRaw("PLAYER_TARGET_CHANGED")
        eq(#layer.log, 3, "not in combat")
        eq(layer.counts.skipped, 1, "counted as skipped")
        wow.leaveCombat()
        local hiddenGuid = "Creature-0-6871-0-4321-2222-0000000004"
        wow.state.secrets[hiddenGuid] = true
        wow.state.units = { target = hiddenGuid }
        wow.fireRaw("PLAYER_TARGET_CHANGED")
        eq(layer.log[4].e, "SECRET", "a secret GUID noted")
        eq(layer.log[4].zone, nil, "without its parts")
        L.ui.open(); wow.advance(1)
        ok(body(ns, "layer").big:GetText():find("區域代號 1234", 1, true), "big zone code: " .. body(ns, "layer").big:GetText())
        ok(not savedHas("BADBEEF"), "no player GUID saved")
        L.setLayer(false)
    end)

    test("GF-PROBE-2 10 營火法術: spell ids, the kit's spell and cooldown, 營火在附近 on / off", function()
        local ns = login()
        local L = ns.Probe.Live
        local aura = false
        C_Item = { GetItemSpell = function(id) if id == L.KIT_ITEM then return "營火", 1307227 end end,
            GetItemCooldown = function() return 0, 0 end, GetItemCount = function() return 2 end }
        C_Spell = { GetSpellName = function(id) return id == 1307227 and "營火" or "治療之觸" end }
        C_UnitAuras = { GetPlayerAuraBySpellID = function(id) if id == L.FIRE_AURA and aura then return { spellId = id } end end }
        GetTime = function() return 1000 end
        ok(L.setFire(true), "on")
        local fire = GreenFangToolkitDB.probe.live.fire
        eq(fire.kit.spell, "營火", "kit spell name")
        eq(fire.kit.spellID, 1307227, "kit spell id")
        eq(fire.kit.count, 2, "kit count")
        eq(fire.auraAtStart, false, "no aura at start")
        ok(has(L.registeredEvents(), "UNIT_SPELLCAST_SUCCEEDED"), "listens to casts")
        wow.fireRaw("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-x", 5185)
        wow.fireRaw("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-y", 1307227)
        wow.fireRaw("UNIT_SPELLCAST_SUCCEEDED", "target", "Cast-z", 1307227)
        eq(#fire.log, 2, "player casts only")
        eq(fire.log[2].camp, true, "the campfire marked")
        aura = true
        wow.fireRaw("UNIT_AURA", "player"); wow.advance(2)
        eq(fire.log[3].e, "AURA_ON", "營火在附近 came")
        ok(fire.kitAfter, "kit read again after the cast")
        aura = false
        wow.advance(600)
        wow.fireRaw("UNIT_AURA", "player"); wow.advance(2)
        eq(fire.log[4].e, "AURA_OFF", "and went")
        ok(fire.log[4].since >= 600, "seconds after the fire")
        for i = 1, 30 do wow.fireRaw("UNIT_SPELLCAST_SUCCEEDED", "player", "c", 100 + i) end
        eq(#fire.log, L.MAX.fire, "keeps the last 20")
        L.ui.open(); wow.advance(1)
        ok(body(ns, "fire").body:GetText():find("營火套件 #279981", 1, true), "kit line on screen")
        L.setFire(false)
        eq(#L.registeredEvents(), 0, "off")
    end)

    test("GF-PROBE-2 11 a /reload in the middle: the channel is left 15 s after login; probes that were on carry on", function()
        local ns = login()
        local L = ns.Probe.Live
        local ch = installChannel()
        L.startComm()
        L.setAdv(true)
        local name = ch.joined[1].name
        eq(GreenFangToolkitDB.probe.live.comm.channel, name, "the channel kept for the cleanup")
        local saved = wow.logout()
        wow.reset()
        local ch2 = installChannel()
        local ns2 = wow.loadAddon(ADDON_DIR, saved)
        wow.fire("PLAYER_LOGIN")
        wow.advance(2)
        local L2 = ns2.Probe.Live
        eq(GreenFangToolkitDB.probe.live.comm.cut, true, "the test marked cut")
        ok(has(L2.registeredEvents(), "ENCOUNTER_END"), "冒險訊號 still on")
        eq(#ch2.left, 0, "not left yet")
        wow.advance(L2.LEAVE_AFTER_LOGIN)
        eq(ch2.left[1], name, "left after login")
        eq(GreenFangToolkitDB.probe.live.comm.channel, nil, "and forgotten")
        -- Left on for more than 3 hours: stops by itself at the next login.
        GreenFangToolkitDB.probe.live.adv.startedAt = ns2.now() - L2.AUTO_OFF - 3600
        local saved2 = wow.logout()
        wow.reset()
        local ns3 = wow.login(ADDON_DIR, saved2)
        eq(#ns3.Probe.Live.registeredEvents(), 0, "too old: off")
        eq(GreenFangToolkitDB.probe.live.adv.on, false, "saved as off")
    end)

    test("GF-PROBE-2 12 清除紀錄: asks, stops everything, leaves the channel, deletes the saved results", function()
        local ns = login()
        local L = ns.Probe.Live
        local ch = installChannel()
        L.startComm(); L.setAdv(true); L.setLayer(true); L.setFire(true)
        ok(#L.registeredEvents() > 0, "listening")
        L.ui.open()
        wow.click(L.ui.clearButton)
        ok(wow.popup(), "asks first")
        ok(GreenFangToolkitDB.probe.live, "nothing deleted before the answer")
        wow.acceptPopup()
        eq(GreenFangToolkitDB.probe.live, nil, "deleted")
        eq(#L.registeredEvents(), 0, "every listener removed")
        eq(ch.left[1], ch.joined[1].name, "channel left")
        ok(not L.commRunning(), "test stopped")
        ok(body(ns, "comm").big:GetText():find("還沒測", 1, true), "the window shows the empty state")
    end)

    test("GF-PROBE-2 13 the buttons: 開始 / 停止 toggles, 複製 opens the copy window, 全部複製", function()
        local ns = login()
        local L = ns.Probe.Live
        L.ui.open()
        local adv = body(ns, "adv")
        eq(adv.toggle:GetText(), "開始", "off")
        wow.click(adv.toggle)
        ok(L.isOn("adv"), "on by the button")
        eq(adv.toggle:GetText(), "停止", "says 停止")
        wow.click(adv.buttons[2])
        ok(ns.Probe.copyText():find("冒險訊號：記錄中", 1, true), "section copied")
        wow.click(L.ui.copyAllButton)
        local all = ns.Probe.copyText()
        ok(all:find("^GFTK%-PROBE2"), "copy-all header")
        for _, w in ipairs({ "外包通訊", "冒險訊號", "位面", "營火法術" }) do ok(all:find(w, 1, true), w) end
        wow.click(adv.toggle)
        ok(not L.isOn("adv"), "off by the button")
        for _, b in ipairs(L.ui.blocks()) do
            for _, btn in ipairs(b.buttons) do
                local n = 0
                for _ in btn:GetText():gmatch("[\192-\255][\128-\191]*") do n = n + 1 end
                ok(n >= 2 and n <= 4, "2-4 characters: " .. btn:GetText())
            end
        end
    end)

    test("GF-PROBE-2 14 review: ChatFrameUtil filters first; a late 「找不到玩家」 is noted and hidden; on-note", function()
        local ns = login()
        local L = ns.Probe.Live
        local added = {}
        ChatFrameUtil = { AddMessageEventFilter = function(e, fn) added[e] = added[e] or {}; table.insert(added[e], fn) end }
        local old = #(wow.state.chatFilters.CHAT_MSG_CHANNEL_NOTICE or {})
        installChannel()
        installTarget()
        local c = L.startComm()
        ok(added.CHAT_MSG_CHANNEL_NOTICE and #added.CHAT_MSG_CHANNEL_NOTICE >= 1, "channel notices through ChatFrameUtil")
        ok(added.CHAT_MSG_SYSTEM and #added.CHAT_MSG_SYSTEM >= 1, "system line filter through ChatFrameUtil")
        eq(#(wow.state.chatFilters.CHAT_MSG_CHANNEL_NOTICE or {}), old, "not the old shim as well")
        wow.advance(L.COMM_SECONDS + 1)
        ok(not L.commRunning(), "test over")
        wow.advance(50) -- about 110 s after the whispers
        local line = string.format(ERR_CHAT_PLAYER_NOT_FOUND_S, OTHER_FULL .. "-" .. REALM)
        local hidden = false
        for _, fn in ipairs(added.CHAT_MSG_SYSTEM) do if fn(nil, "CHAT_MSG_SYSTEM", line) == true then hidden = true end end
        ok(hidden, "the late line is hidden")
        eq(c.whisper[3].notFound, true, "and noted for form 3")
        ok(c.whisper[3].notFoundAfter >= 100, "seconds after sending: " .. tostring(c.whisper[3].notFoundAfter))
        local other = string.format(ERR_CHAT_PLAYER_NOT_FOUND_S, "路人甲")
        for _, fn in ipairs(added.CHAT_MSG_SYSTEM) do ok(fn(nil, "CHAT_MSG_SYSTEM", other) ~= true, "other names not hidden") end
        wow.advance(L.WHISPER_HIDE)
        for _, fn in ipairs(added.CHAT_MSG_SYSTEM) do ok(fn(nil, "CHAT_MSG_SYSTEM", line) ~= true, "not after WHISPER_HIDE") end
        L.ui.open(); wow.advance(1)
        ok(body(ns, "comm").body:GetText():find("約 2 分鐘才出現，是正常的", 1, true), "the note on screen")
        L.setAdv(true); L.setLayer(true); L.setFire(true); L.ui.refresh()
        for _, k in ipairs({ "adv", "layer", "fire" }) do
            ok(body(ns, k).body:GetText():find("重新登入或重新載入後仍會記錄，3 小時後自動停", 1, true), k .. ": on-note")
        end
        L.setAdv(false); L.ui.refresh()
        ok(not body(ns, "adv").body:GetText():find("3 小時後自動停", 1, true), "off: no on-note")
        L.setLayer(false); L.setFire(false)
    end)
end
