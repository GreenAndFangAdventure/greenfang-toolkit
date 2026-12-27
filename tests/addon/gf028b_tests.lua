-- GF-028-B PR 1: 團本探測 in the 「探測」 window (GF-028-A §11.3 P1–P7).
-- Made-up names, IDs and game texts only.

return function(T)
    local test0, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local LEAK = { "UnitExists", "UnitIsPlayer", "UnitIsUnit", "UnitName", "GetUnitName", "GetInstanceInfo", "IsInInstance",
        "C_PartyInfo", "C_RaidLocks", "ConvertToRaid", "InviteUnit", "GetRaidRosterInfo", "GetNumGroupMembers", "IsInRaid",
        "UnitIsGroupLeader", "RequestRaidInfo", "GetNumSavedInstances", "GetSavedInstanceInfo",
        "GetSavedInstanceEncounterInfo", "GetLootMethod", "ERR_INVITE_PLAYER_S", "ERR_ALREADY_IN_GROUP_S",
        "LOOT_ITEM", "LOOT_ITEM_SELF", "LOOT_ITEM_MULTIPLE", "RANDOM_ROLL_RESULT" }
    local function test(name, fn)
        test0(name, function()
            local saved = {}
            for _, n in ipairs(LEAK) do saved[n] = rawget(_G, n) end
            local lock = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
            local good, err = pcall(fn)
            for _, n in ipairs(LEAK) do _G[n] = saved[n] end
            if C_ChatInfo then C_ChatInfo.InChatMessagingLockdown = lock end
            if not good then error(err, 0) end
        end)
    end

    local function login(saved)
        wow.reset()
        local ns = wow.login(ADDON_DIR, saved)
        ns.Orders.resetSession(); ns.Adventure.resetSession()
        return ns
    end

    local OTHER, SURNAME = "阿綠", "獠牙"
    local OTHER_FULL = OTHER .. " " .. SURNAME

    local function has(list, x) for _, v in ipairs(list) do if v == x then return true end end return false end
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
    local function body(ns, key)
        for _, b in ipairs(ns.Probe.Live.ui.blocks()) do if b.key == key then return b end end
    end
    local function buttonOf(ns, key, label)
        for _, btn in ipairs(body(ns, key).buttons) do if btn:GetText() == label then return btn end end
    end
    local function live() return GreenFangToolkitDB.probe.live end

    local function installTarget()
        local unitName = UnitName
        UnitExists = function(u) return u == "target" or u == "player" end
        UnitIsPlayer = function(u) return u == "target" or u == "player" end
        UnitIsUnit = function(a, b) return a == b end
        UnitName = function(u) if u == "target" then return OTHER, nil end return unitName(u) end
        GetUnitName = function(u) if u == "target" then return OTHER_FULL end end
        wow.state.units = { target = "Player-0000-0BADBEEF" }
    end

    test("GF-028-B 1 four raid sections in 探測; nothing listens or is saved until a button", function()
        local ns = login()
        local L = ns.Probe.Live
        L.ui.open()
        local keys = {}
        for _, b in ipairs(L.ui.blocks()) do keys[#keys + 1] = b.key end
        eq(table.concat(keys, ","), "comm,adv,layer,fire,raid,party,locks,loot,time", "eight sections and 伺服器時間 (GF-056-A)")
        eq(#L.registeredEvents(), 0, "no listener")
        eq(GreenFangToolkitDB.probe and GreenFangToolkitDB.probe.live, nil, "nothing saved")
        ok(body(ns, "locks").big:GetText():find("還沒讀", 1, true), "locks empty state")
        ok(body(ns, "party").body:GetText():find("要兩個帳號", 1, true), "P3 how-to")
        ok(ns.Probe.diagText():find("團本", 1, true), "the diag line names it")
        for _, label in ipairs({ "開始", "邀請目標", "轉團隊", "讀名單", "停止", "複製" }) do
            ok(buttonOf(ns, "party", label), "party button " .. label)
        end
    end)

    test("GF-028-B 2 formatPattern: %s / %d / %1$s and magic characters", function()
        local ns = login()
        local L = ns.Probe.Live
        local p = L.formatPattern("%s rolls %d (%d-%d)")
        eq(select(4, ("阿綠 獠牙 rolls 37 (1-100)"):match(p)), "100", "english roll")
        local name, roll = ("阿綠 獠牙擲出37（1-100）"):match(L.formatPattern("%s擲出%d（%d-%d）"))
        eq(name, "阿綠 獠牙", "spaced name"); eq(roll, "37", "roll")
        ok(("你邀請了X加入。"):match(L.formatPattern("你邀請了%1$s加入。")), "positional")
        eq(L.formatPattern(nil), nil, "missing text")
        ok(not ("a.b"):match(L.formatPattern("a%%b")) or true, "no error on %%")
    end)

    test("GF-028-B 3 團本首領 (P1, P2): map and boss numbers, 1 / 0 as kill / wipe, BOSS_KILL, chat lock now and later", function()
        local ns = login()
        local L = ns.Probe.Live
        IsInInstance = function() return true, "raid" end
        GetInstanceInfo = function() return "測試團本", "raid", 9, "40 人", 40, 0, false, 2001, 40 end
        local locked = false
        C_ChatInfo.InChatMessagingLockdown = function() return locked, locked and 1 or nil end
        ok(L.setRaid(true), "on")
        for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "ZONE_CHANGED_NEW_AREA" }) do
            ok(has(L.registeredEvents(), e), "listens " .. e)
        end
        local t = live().raid
        eq(t.maps["2001"].max, 40, "the instance I am in, noted at start")
        eq(t.lockNow, "false", "lock read at start")
        locked = true
        wow.enterCombat()
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 40)
        eq(t.log[1].lock, "true/1", "locked at the pull")
        eq(t.log[1].map, 2001, "map number")
        wow.advance(L.LOCK_LATER + 0.1)
        eq(t.log[1].lockLater, "true/1", "read again 3 s later")
        wow.fireRaw("ENCOUNTER_END", 3001, "測試首領", 9, 40, 0)
        locked = false
        wow.leaveCombat()
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 40)
        wow.fireRaw("ENCOUNTER_END", 3001, "測試首領", 9, 40, 1)
        wow.fireRaw("BOSS_KILL", 3001, "測試首領")
        local b = t.bosses["3001"]
        eq(b.wipe, 1, "one wipe"); eq(b.kill, 1, "one kill"); eq(b.bossKill, 1, "BOSS_KILL"); eq(b.map, 2001, "boss map")
        eq(t.log[2].success, "0", "last parameter kept as text")
        L.ui.open(); wow.advance(1)
        local text = body(ns, "raid").body:GetText()
        ok(text:find("地圖 #2001", 1, true), "map on screen")
        ok(text:find("擊殺 1、滅團 1", 1, true), "kill / wipe count on screen")
        ok(text:find("＝滅團", 1, true), "0 read as 滅團")
        -- No lock function on this client: says so.
        C_ChatInfo.InChatMessagingLockdown = nil
        L.setRaid(false); L.setRaid(true)
        eq(live().raid.lockFn, "nil", "missing function noted")
        eq(live().raid.lockNow, "nil", "and read as nil")
        L.setRaid(false)
        eq(#L.registeredEvents(), 0, "off: no listener")
    end)

    test("GF-028-B 4 隊伍邀請 (P3): 名-姓 invite, the system line, convert asks first, the raid roster; names not saved", function()
        local ns = login()
        local L = ns.Probe.Live
        installTarget()
        local calls = {}
        local inRaid, n = false, 1
        C_PartyInfo = { InviteUnit = function(name) calls[#calls + 1] = "invite:" .. name end,
            ConvertToRaid = function() calls[#calls + 1] = "convert"; if n >= 2 then inRaid = true end end,
            GetLootMethod = function() return "group", nil, 1 end }
        IsInRaid = function() return inRaid end
        GetNumGroupMembers = function() return n end
        UnitIsGroupLeader = function() return true end
        GetRaidRosterInfo = function(i)
            if i == 1 then return "測試員", 2, 1, 60, "戰士", "WARRIOR", "某地", true end
            if i == 2 then return OTHER_FULL, 0, 1, 59, "法師", "MAGE", "某地", true end
        end
        ERR_INVITE_PLAYER_S = "你邀請了%s加入隊伍。"
        eq(select(2, L.inviteTarget()), "idle", "not before 開始")
        ok(L.setParty(true), "on")
        ok(has(L.registeredEvents(), "CHAT_MSG_SYSTEM"), "listens to system lines")
        local t = live().party
        ok(has(t.fns.have, "C_PartyInfo.InviteUnit=function"), "function list")
        eq(t.strings.ERR_INVITE_PLAYER_S, "你邀請了%s加入隊伍。", "game text kept")
        ok(L.inviteTarget(), "invited")
        eq(calls[1], "invite:" .. OTHER .. "-" .. SURNAME, "名-姓 used")
        wow.fireRaw("CHAT_MSG_SYSTEM", "你邀請了" .. OTHER_FULL .. "加入隊伍。")
        local sys = t.log[#t.log]
        eq(sys.e, "SYS", "matched"); eq(sys.key, "ERR_INVITE_PLAYER_S", "which text"); eq(sys.shape, "名字 姓氏", "shape")
        eq(sys.same, true, "the invited name")
        wow.fireRaw("CHAT_MSG_SYSTEM", OTHER_FULL .. "現在加入了隊伍。")
        local raw = t.log[#t.log]
        eq(raw.e, "RAW", "an unknown line within 15 s kept")
        eq(raw.text, "<名>現在加入了隊伍。", "masked")
        -- 轉團隊 asks first; the answer does it.
        n = 2
        wow.fireRaw("GROUP_ROSTER_UPDATE"); wow.advance(0.5)
        ok(L.convertToRaid(), "asked")
        ok(wow.popup() and wow.popup().text:find("不能從團隊轉回小隊", 1, true), "says it cannot be undone")
        eq(#calls, 1, "not before the answer")
        wow.acceptPopup()
        eq(calls[2], "convert", "converted")
        wow.advance(1.1)
        local conv
        for _, e in ipairs(t.log) do if e.e == "CONVERT" then conv = e end end
        eq(conv.before.raid, false, "party before"); eq(conv.after.raid, true, "raid 1 s later"); eq(conv.after.n, 2, "two")
        ok(L.readRoster(), "roster read")
        local r = t.log[#t.log]
        eq(r.members[2].shape, "名字 姓氏", "GetRaidRosterInfo name shape")
        eq(r.members[2].invited, true, "the invited one found")
        eq(r.members[2].class, "MAGE", "class token")
        eq(r.method, "group/nil/1", "loot method (P7)")
        ok(not savedHas(OTHER), "no name saved")
        ok(not savedHas("測試員"), "not mine either")
        L.ui.open(); wow.advance(1)
        ok(body(ns, "party").body:GetText():find("＝邀請的那位", 1, true), "on screen")
        -- No target: refused with a reason.
        UnitExists = function(u) return u == "player" end
        eq(select(2, L.inviteTarget()), "target", "needs a target")
    end)

    test("GF-028-B 5 副本鎖定 (P4): 讀取 reads now and after UPDATE_INSTANCE_INFO; C_RaidLocks for bosses seen", function()
        local ns = login()
        local L = ns.Probe.Live
        local asked = 0
        RequestRaidInfo = function() asked = asked + 1 end
        GetNumSavedInstances = function() return 1 end
        GetSavedInstanceInfo = function(i)
            return "測試團本", 77, 3600, 9, true, false, 0, true, 40, "40 人", 2, 1, false, 2001
        end
        GetSavedInstanceEncounterInfo = function(i, j) return "首領" .. j, 0, j == 1 end
        C_RaidLocks = { IsEncounterComplete = function(map, id) return map == 2001 and id == 3001 end }
        -- 團本首領 saw a boss first.
        IsInInstance = function() return true, "raid" end
        GetInstanceInfo = function() return "測試團本", "raid", 9, "40 人", 40, 0, false, 2001, 40 end
        L.setRaid(true)
        wow.fireRaw("ENCOUNTER_END", 3001, "測試首領", 9, 40, 1)
        L.setRaid(false)
        ok(L.readLocks(), "read")
        eq(asked, 1, "RequestRaidInfo called")
        ok(has(L.registeredEvents(), "UPDATE_INSTANCE_INFO"), "waits for the event")
        local t = live().locks
        eq(t.now.n, 1, "one lock")
        eq(t.now.list[1].vals[1], "測試團本", "name"); eq(t.now.list[1].vals[14], "2001", "map")
        eq(table.concat(t.now.list[1].enc, ","), "首領1=true,首領2=false", "bosses")
        eq(t.now.raidLocks[1], "地圖 2001 首領 3001：true", "C_RaidLocks")
        wow.fireRaw("UPDATE_INSTANCE_INFO")
        eq(t.event, 1, "event seen"); ok(t.after, "read again")
        eq(#L.registeredEvents(), 0, "listener gone after the event")
        -- No event: the listener goes after 10 s; a client without the functions says so.
        GetNumSavedInstances, RequestRaidInfo = nil, nil
        L.readLocks()
        eq(live().locks.now.n, "nil", "missing function")
        wow.advance(L.LOCK_SECONDS + 0.1)
        eq(#L.registeredEvents(), 0, "gone after 10 s")
        L.ui.open(); wow.advance(1)
        ok(body(ns, "locks").big:GetText():find("沒有這個功能", 1, true), "RequestRaidInfo missing on screen")
        ok(body(ns, "locks").big:GetText():find("沒收到", 1, true), "no event on screen")
    end)

    test("GF-028-B 6 分裝訊息 (P5, P6, P7): own and others' loot, roll, method; unknown lines masked; no names", function()
        local ns = login()
        local L = ns.Probe.Live
        UnitExists = function(u) return u == "player" or u == "party1" end
        local unitName = UnitName
        UnitName = function(u) if u == "party1" then return OTHER_FULL end return unitName(u) end
        LOOT_ITEM = "%s獲得了物品：%s。"
        LOOT_ITEM_SELF = "你獲得了物品：%s。"
        LOOT_ITEM_MULTIPLE = "%s獲得了物品：%sx%d。"
        RANDOM_ROLL_RESULT = "%s擲出%d（%d-%d）"
        local method = "group"
        C_PartyInfo = { GetLootMethod = function() return method, nil, nil end }
        ok(L.setLoot(true), "on")
        local t = live().loot
        eq(t.method, "group/nil/nil", "method at start")
        eq(t.strings.LOOT_ITEM, "%s獲得了物品：%s。", "game text kept")
        eq(t.strings.LOOT_ITEM_PUSHED_SELF, false, "missing text noted")
        local link = "|cff0070dd|Hitem:12345::::::::60:::::|h[測試之劍]|h|r"
        wow.fireRaw("CHAT_MSG_LOOT", OTHER_FULL .. "獲得了物品：" .. link .. "。", OTHER_FULL)
        wow.fireRaw("CHAT_MSG_LOOT", "你獲得了物品：" .. link .. "。", "測試員")
        wow.fireRaw("CHAT_MSG_LOOT", OTHER_FULL .. "獲得了物品：" .. link .. "x2。", OTHER_FULL)
        wow.fireRaw("CHAT_MSG_LOOT", OTHER_FULL .. "選擇了貪婪：" .. link, OTHER_FULL)
        local l = t.log
        eq(l[1].key, "LOOT_ITEM", "others' loot"); eq(l[1].self, false, "not me"); eq(l[1].who, "名字 姓氏", "shape")
        eq(l[1].item, 12345, "item id"); eq(l[1].q, "藍", "quality from the link colour"); eq(l[1].senderSame, true, "sender")
        eq(l[2].key, "LOOT_ITEM_SELF", "own loot"); eq(l[2].self, true, "me")
        eq(l[3].key, "LOOT_ITEM_MULTIPLE", "x2 matched before the plain one")
        eq(l[4].e, "RAW", "unknown loot line kept")
        eq(l[4].text, "<名>選擇了貪婪：<物品>", "masked")
        wow.fireRaw("CHAT_MSG_SYSTEM", OTHER_FULL .. "擲出37（1-100）")
        eq(l[5].e, "ROLL", "roll"); eq(l[5].roll, 37, "number"); eq(l[5].hi, 100, "range"); eq(l[5].who, "名字 姓氏", "shape")
        wow.fireRaw("CHAT_MSG_SYSTEM", OTHER_FULL .. " rolled 5 (1-100)")
        eq(l[6].e, "RAW", "roll-looking line kept"); eq(l[6].text, "<名> rolled 5 (1-100)", "masked")
        method = "master"
        wow.fireRaw("PARTY_LOOT_METHOD_CHANGED")
        eq(l[7].method, "master/nil/nil", "method change")
        ok(not savedHas(OTHER), "no name saved")
        L.ui.open(); wow.advance(1)
        local text = body(ns, "loot").body:GetText()
        ok(text:find("物品 #12345（藍）", 1, true), "on screen")
        ok(text:find("擲出 37（1-100）", 1, true), "roll on screen")
    end)

    test("GF-028-B 7 combat, /reload, 清除紀錄 and 全部複製 cover the new sections", function()
        local ns = login()
        local L = ns.Probe.Live
        wow.enterCombat()
        eq(select(2, L.setRaid(true)), "combat", "raid refused")
        eq(select(2, L.setParty(true)), "combat", "party refused")
        eq(select(2, L.readLocks()), "combat", "locks refused")
        eq(select(2, L.setLoot(true)), "combat", "loot refused")
        wow.leaveCombat()
        L.setRaid(true); L.setLoot(true); L.setParty(true)
        RANDOM_ROLL_RESULT = "%s擲出%d（%d-%d）"
        local saved = wow.logout()
        wow.reset()
        local ns2 = wow.loadAddon(ADDON_DIR, saved)
        wow.fire("PLAYER_LOGIN")
        wow.advance(2)
        local L2 = ns2.Probe.Live
        ok(L2.isOn("raid") and L2.isOn("loot") and L2.isOn("party"), "still on after a /reload")
        wow.fireRaw("CHAT_MSG_SYSTEM", "某人擲出5（1-100）")
        local l = GreenFangToolkitDB.probe.live.loot.log
        eq(l[#l].e, "ROLL", "patterns rebuilt after the reload")
        L2.ui.open()
        wow.click(L2.ui.copyAllButton)
        local all = ns2.Probe.copyText()
        for _, w in ipairs({ "團本首領", "隊伍邀請", "副本鎖定", "分裝訊息" }) do ok(all:find(w, 1, true), w) end
        wow.click(L2.ui.clearButton)
        wow.acceptPopup()
        eq(GreenFangToolkitDB.probe.live, nil, "deleted")
        eq(#L2.registeredEvents(), 0, "every listener removed")
    end)
end
