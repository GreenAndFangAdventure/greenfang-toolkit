-- GF-028-B PR 2: 團本冒險業務 phase 1A (GF-028-A §11.1 #1, #3, #4, #20).
-- Raid destinations, the leader's 名單 window, one-click invite (behind a
-- setting, off until the probe P3 passes), the boss-fight message queue.
-- Offline only; made-up names. I am A (測試甲).

return function(T)
    local test0, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local A, B, C, D = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D"
    local H = 3600

    local LEAK = { "IsInInstance", "IsInRaid", "IsInGroup", "GetNumGroupMembers", "UnitIsGroupLeader", "GetRaidRosterInfo",
        "C_PartyInfo", "ERR_INVITE_PLAYER_S", "ERR_DECLINE_GROUP_S", "UnitExists", "GetUnitName" }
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

    -- Forever names 「名字 姓氏-伺服器」; three more members (E, F, G) online.
    local EXTRA = { { "小綠 長牙", "PRIEST", "E" }, { "大綠 短牙", "MAGE", "F" }, { "老綠 斷牙", "ROGUE", "G" } }
    local function raidRoster()
        local r = wow.defaultRoster()
        r[2].name = "阿綠 牙山-測試伺服器"
        r[3].name = "小牙 石拳-測試伺服器"
        r[4].name = "小牙 鐵顎-測試伺服器"
        r[3].online = true
        r[4].online = true
        for _, x in ipairs(EXTRA) do
            r[#r + 1] = { name = x[1] .. "-測試伺服器", rank = "會員", level = 60, class = "?", classToken = x[2],
                zone = "奧格瑪", online = true, guid = "Player-0000-0000000" .. x[3] }
        end
        return r
    end
    local function login()
        wow.reset({ roster = raidRoster() })
        local ns = wow.login(ADDON_DIR)
        ns.Adventure.resetSession(); ns.Raid.resetSession()
        return ns
    end
    local function offer(ns, a, g, list, t)
        local Adv = ns.Adventure
        local v = Adv.encodeList(list)
        local r = Adv.ledger:offer(a, g, t or ns.Share.serverNow(), ns.Share.hash(v), v)
        Adv.refresh()
        return r
    end
    local function apply(ns, a, id, role, dt)
        local t = ns.Share.serverNow() + (dt or 1)
        return offer(ns, a, "A", { { id = id, ac = "ap", at = t, ap = t, ak = "ap", ro = role, rb = "" } }, t)
    end
    local function raidTicket(ns, dest, roles, lr)
        local Adv = ns.Adventure
        local id = Adv.open({ dungeon = dest or "barrow", roles = roles or { t = 2, h = 3, d = 5 }, leaderRole = lr or "t",
            slots = { { s = ns.Share.serverNow() + 2 * H, d = 3 * H } } })
        return id
    end
    local function author(x) return "0000-0000000" .. x end

    test("GF-028-B2 1 three raid destinations: size, roles, 3 hours, map numbers unverified; 團本 filter", function()
        local ns = login()
        local Data, UI = ns.AdventureData, ns.AdventureUI
        ok(Data.has("raid"), "raid lines exist")
        local ids = {}
        for _, d in ipairs(Data.list("raid")) do ids[#ids + 1] = d.id .. ":" .. d.size end
        eq(table.concat(ids, ","), "barrow:10,hyjal:20,onyxia:40", "the three raids")
        eq(Data.byId.barrow.instance, nil, "no map number before the probe")
        ok(Data.byId.onyxia.unverified and Data.byId.hyjal.unverified, "marked unverified")
        local r = Data.defaultRoles("hyjal")
        eq(r.t .. "/" .. r.h .. "/" .. r.d, "3/5/12", "20-man roles")
        eq(Data.hours("onyxia"), 3, "3 hours"); eq(Data.hours("dm"), nil, "dungeons keep no length")
        local d = UI.newDraft()
        UI.setDraftDungeon(d, "barrow")
        eq(d.slots[1].dur, 3, "a new raid ticket's slot is 3 hours long")
        eq(d.roles.t .. "/" .. d.roles.h .. "/" .. d.roles.d, "2/3/5", "10-man roles")
        eq(ns.Raid.featureName(), "團本冒險業務", "the feature's name from F.NAMES")
        -- The 種類 filter: 團本 shows raid tickets only; 地城 leaves them out.
        local texts = {}
        for _, it in ipairs(UI.KIND_ITEMS) do texts[#texts + 1] = it.text end
        eq(table.concat(texts, ","), "全部,地城,任務,團本", "filter items")
        local raidId = raidTicket(ns)
        local dmId = ns.Adventure.open({ dungeon = "dm", roles = { t = 1, h = 1, d = 3 }, leaderRole = "d",
            slots = { { s = ns.Share.serverNow() + 2 * H, d = 2 * H } } })
        local Adv = ns.Adventure
        ok(UI.setKind("raid"), "團本 chosen")
        ok(UI.ticketPass(Adv.get(raidId)) and not UI.ticketPass(Adv.get(dmId)), "團本: raid only")
        UI.setKind("dungeon")
        ok(UI.ticketPass(Adv.get(dmId)) and not UI.ticketPass(Adv.get(raidId)), "地城: no raids")
        UI.setKind("all")
        ok(UI.ticketPass(Adv.get(dmId)) and UI.ticketPass(Adv.get(raidId)), "全部: both")
        -- Undo (§11.4): the raid lines are data only; removing one is back to before.
        Data.remove("barrow")
        ok(not Data.byId.barrow, "removed")
        eq(Adv.get(raidId) ~= nil, true, "an old ticket for it still reads")
        Data.add({ id = "barrow", short = "地深", name = "地深獸穴", min = 60, max = 60, category = "raid", size = 10, hours = 3 })
    end)

    test("GF-028-B2 2 名單: three columns with class colours, the leader, (副), bench and pending, counts and classes", function()
        local ns = login()
        local Adv, R = ns.Adventure, ns.Raid
        local id = raidTicket(ns, "barrow", { t = 1, h = 1, d = 2 }, "d")
        apply(ns, B, id, "t", 1)                 -- 阿綠 tank
        offer(ns, C, "A", { { id = id, ac = "ap", at = ns.Share.serverNow() + 2, ap = ns.Share.serverNow() + 2, ak = "ap",
            ro = "t", rb = "h" } })              -- 小牙石拳: tank asked, healer as second
        apply(ns, D, id, "d", 3)                 -- 鐵顎 dps
        apply(ns, author("E"), id, "d", 4)       -- 小綠: no seat left -> bench
        local v = Adv.get(id)
        local r = R.roster(v)
        eq(#r.cols.t, 1, "one tank"); eq(r.cols.t[1].name, "阿綠 牙山", "name without the server")
        eq(r.cols.t[1].class, "WARRIOR", "class from the roster")
        eq(r.cols.h[1].name, "小牙 石拳", "seated as healer"); eq(r.cols.h[1].alt, true, "on the second role")
        eq(#r.cols.d, 2, "leader and one dps"); ok(r.cols.d[1].leader, "the leader in their column")
        eq(#r.bench, 1, "bench"); eq(r.bench[1].main, "d", "bench role")
        eq(R.countText(r), "坦 1/1　補 1/1　輸出 2/2", "counts")
        ok(R.classText(r):find("戰 1", 1, true) and R.classText(r):find("德 1", 1, true), "class line: " .. R.classText(r))
        -- The window, from the leader's menu.
        local items = ns.AdventureUI.leaderMenu(v)
        eq(items[1].text, "名單", "名單 first on a raid ticket")
        items[1].fn()
        local RUI = ns.RaidUI
        ok(RUI.isShown(), "open")
        wow.advance(1)
        local w = RUI.window()
        ok(w.head:GetText():find("地深獸穴", 1, true), "title line")
        ok(w.counts:GetText():find("坦 1/1", 1, true), "counts")
        local warrior = ns.Icons.classColor("WARRIOR")
        local hex = string.format("|cff%02x%02x%02x", math.floor(warrior[1] * 255 + 0.5), math.floor(warrior[2] * 255 + 0.5),
            math.floor(warrior[3] * 255 + 0.5))
        ok(w.cols.t:GetText():find(hex .. "阿綠 牙山|r 60", 1, true), "class colour and level: " .. w.cols.t:GetText())
        ok(w.cols.h:GetText():find("（副）", 1, true), "(副) mark")
        ok(w.cols.d:GetText():find("（團長）", 1, true), "the leader marked")
        ok(w.lower:GetText():find("候補（1）", 1, true), "bench line")
        ok(w.lower:GetText():find("職業：", 1, true), "class line")
        ok(w.status:GetText():find("一鍵邀請還沒開", 1, true), "invite off by default")
        eq(w.inviteButton._enabled, false, "invite button off")
        -- An offline member is grey.
        wow.state.roster[4].online = false
        ns.Roster.collect(); Adv.refresh(); RUI.refresh()
        ok(w.cols.d:GetText():find("|cff808080小牙 鐵顎", 1, true), "offline grey")
        -- A dungeon ticket has no 名單.
        local dm = Adv.open({ dungeon = "dm", roles = { t = 1, h = 1, d = 3 }, leaderRole = "d",
            slots = { { s = ns.Share.serverNow() + 2 * H, d = 2 * H } } })
        eq(ns.AdventureUI.leaderMenu(Adv.get(dm))[1].text == "名單", false, "no 名單 on a dungeon ticket")
    end)

    test("GF-028-B2 3 one-click invite: off by default; 名-姓, asks first, only confirmed ones count, convert after the first", function()
        local ns = login()
        local Adv, R, RUI = ns.Adventure, ns.Raid, ns.RaidUI
        local calls = {}
        local n, inRaid = 1, false
        C_PartyInfo = { InviteUnit = function(name) calls[#calls + 1] = "invite:" .. name end,
            ConvertToRaid = function() calls[#calls + 1] = "convert"; inRaid = true end }
        GetNumGroupMembers = function() return n end
        IsInRaid = function() return inRaid end
        UnitIsGroupLeader = function() return true end
        ERR_INVITE_PLAYER_S = "你邀請了%s加入隊伍。"
        ERR_DECLINE_GROUP_S = "%s拒絕了你的組隊邀請。"
        local id = raidTicket(ns, "barrow", { t = 2, h = 3, d = 5 }, "t")
        apply(ns, B, id, "t", 1)
        apply(ns, C, id, "h", 2)
        apply(ns, D, id, "h", 3)
        apply(ns, author("E"), id, "h", 4)
        apply(ns, author("F"), id, "d", 5)
        apply(ns, author("G"), id, "d", 6)
        local v = Adv.get(id)
        eq(R.whyNot(v), "off", "off until P3 passes")
        eq(select(2, R.inviteAll(v)), "off", "nothing sent")
        eq(#calls, 0, "no invitation")
        RUI.open(v); wow.advance(1)
        eq(RUI.toggleSetting(), true, "turned on by the button")
        ok(RUI.window().settingButton:GetText():find("開", 1, true), "says 開")
        eq(RUI.window().inviteButton._enabled, true, "invite button on")
        -- Asks first: what cannot be undone.
        eq(RUI.pressInvite(), "asked", "asks")
        local pop = wow.popup()
        ok(pop and pop.text:find("收不回", 1, true), "invitations cannot be taken back")
        ok(pop.text:find("不能轉回小隊", 1, true), "more than 5: the raid cannot go back")
        eq(#calls, 0, "nothing before the answer")
        wow.acceptPopup()
        -- A party has room for 4: tank first, then healers (signup order).
        eq(table.concat(calls, ","), "invite:阿綠-牙山,invite:小牙-石拳,invite:小牙-鐵顎,invite:小綠-長牙", "名-姓, roster order")
        eq(R.pendingCount(), 4, "four waiting")
        -- The game confirms three; one never confirmed is free again after 5 s.
        for _, name in ipairs({ "阿綠 牙山", "小牙 石拳", "小綠 長牙" }) do wow.fireRaw("CHAT_MSG_SYSTEM", "你邀請了" .. name .. "加入隊伍。") end
        wow.fireRaw("CHAT_MSG_SYSTEM", "小牙 石拳拒絕了你的組隊邀請。")
        wow.advance(R.CONFIRM_WAIT + 1)
        eq(R.pendingCount(), 2, "only confirmed and unanswered ones hold a place")
        ok(R.statusText():find("沒邀成：小牙-石拳", 1, true), "the declined one named: " .. R.statusText())
        -- The first one joins: the party turns into a raid by itself.
        n = 2
        UnitExists = function(u) return u == "party1" or u == "player" end
        GetUnitName = function(u) if u == "party1" then return "阿綠 牙山" end end
        wow.fireRaw("GROUP_ROSTER_UPDATE"); wow.advance(1)
        eq(calls[#calls], "convert", "converted after the first joined")
        ok(R.statusText():find("已轉成團隊", 1, true), "said")
        -- Next press: in a raid now; the ones not in it and not waiting.
        GetRaidRosterInfo = function(i) if i == 1 then return "測試甲" end if i == 2 then return "阿綠 牙山" end end
        local before = #calls
        local sent = R.inviteAll(Adv.get(id))
        ok(sent >= 3, "the rest invited: " .. sent)
        local again = {}
        for i = before + 1, #calls do again[#again + 1] = calls[i] end
        local list = table.concat(again, ",")
        ok(not list:find("阿綠-牙山", 1, true), "not the one in the raid")
        ok(not list:find("小綠-長牙", 1, true), "not the one still waiting (confirmed)")
        ok(list:find("小牙-石拳", 1, true) and list:find("小牙-鐵顎", 1, true), "declined and unconfirmed ones again: " .. list)
        -- In combat: refused.
        wow.enterCombat()
        eq(R.whyNot(Adv.get(id)), "combat", "not in combat")
        wow.leaveCombat()
        -- Turning the setting off stops it.
        RUI.toggleSetting()
        eq(R.whyNot(Adv.get(id)), "off", "off again")
    end)

    test("GF-028-B2 4 轉團隊 by hand asks first; only a party leader of 2+", function()
        local ns = login()
        local R, RUI = ns.Raid, ns.RaidUI
        local converted = 0
        C_PartyInfo = { ConvertToRaid = function() converted = converted + 1 end }
        local n = 1
        GetNumGroupMembers = function() return n end
        UnitIsGroupLeader = function() return true end
        local id = raidTicket(ns)
        RUI.open(ns.Adventure.get(id)); wow.advance(1)
        ok(not R.canConvert(), "alone: no")
        eq(RUI.window().convertButton._enabled, false, "button off")
        n = 2
        RUI.refresh()
        eq(RUI.window().convertButton._enabled, true, "two in the party: on")
        eq(RUI.pressConvert(), "asked", "asks")
        ok(wow.popup().text:find("不能從團隊轉回小隊", 1, true), "says it cannot be undone")
        eq(converted, 0, "not before the answer")
        wow.acceptPopup()
        eq(converted, 1, "converted")
    end)

    test("GF-028-B2 5 boss fight queue: held between ENCOUNTER_START and END, not stale, only the latest copy", function()
        local ns = login()
        local Adv, R = ns.Adventure, ns.Raid
        local id = raidTicket(ns)
        wow.advance(5)
        local led = Adv.ledger
        local function sentCount()
            local c = 0
            for _, m in ipairs(wow.state.sent) do if m.prefix == "GFTKA" then c = c + 1 end end
            return c
        end
        local base = sentCount()
        local function mine()
            local c = 0
            for _, it in ipairs(led.queue) do if it.key == A .. "|T" then c = c + 1 end end
            return c
        end
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 10)
        ok(R.chatLocked(), "locked during the fight")
        ok(not ns.Share.canSend(), "Share.canSend says no")
        led:sendRecord(A, "T", nil, true)
        led:sendRecord(A, "T", nil, true)
        eq(mine(), 1, "only the latest copy waits")
        wow.advance(700) -- longer than the 600 s stale limit
        eq(sentCount(), base, "nothing sent during the fight")
        eq(mine(), 1, "still queued, not dropped as stale")
        wow.fireRaw("ENCOUNTER_END", 3001, "測試首領", 9, 10, 1)
        ok(not R.chatLocked(), "open after the fight")
        wow.advance(5)
        ok(sentCount() > base, "sent after ENCOUNTER_END")
        eq(mine(), 0, "ours left the queue")
        -- The client's lockdown counts inside an instance only (Forever answers true elsewhere).
        C_ChatInfo.InChatMessagingLockdown = function() return true end
        IsInInstance = function() return false end
        ok(not R.chatLocked(), "outside an instance: ignored")
        IsInInstance = function() return true, "raid" end
        ok(R.chatLocked(), "inside: locked")
        C_ChatInfo.InChatMessagingLockdown = function() return false end
        ok(not R.chatLocked(), "lockdown over")
        -- A lost ENCOUNTER_END does not hold messages for ever.
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 10)
        wow.advance(R.ENCOUNTER_MAX + 1)
        ok(not R.chatLocked(), "gives up after 20 minutes")
        wow.fireRaw("ENCOUNTER_START", 3001, "測試首領", 9, 10)
        wow.fireRaw("PLAYER_ENTERING_WORLD")
        ok(not R.chatLocked(), "a loading screen ends it too")
    end)

    test("GF-028-B2 6 raid tickets are never formed or finished by themselves (the leader presses)", function()
        local ns = login()
        local Adv = ns.Adventure
        local t0 = ns.Share.serverNow()
        local id = Adv.open({ dungeon = "barrow", roles = { t = 1, h = 1, d = 1 }, leaderRole = "d",
            slots = { { s = t0 - 60, d = 3 * H } } })
        apply(ns, B, id, "t", 1)
        local v = Adv.get(id)
        if not v.final then Adv.leader(id, "finalize", v.slots[1].id) end
        wow.state.units = { party1 = "Player-0000-0000000B" }
        local n, nf = Adv.checkAuto(nil, t0 + 10)
        eq(n, 0, "no 成行 by itself"); eq(nf, 0, "no 成團 by itself")
        eq(Adv.get(id).formed, false, "not formed")
        -- The same on a dungeon ticket still forms (unchanged).
        local dm = Adv.open({ dungeon = "dm", roles = { t = 1, h = 1, d = 1 }, leaderRole = "d",
            slots = { { s = t0 - 60, d = 3 * H } } })
        apply(ns, B, dm, "t", 1)
        local vd = Adv.get(dm)
        if not vd.final then Adv.leader(dm, "finalize", vd.slots[1].id) end
        local _, nf2 = Adv.checkAuto(nil, t0 + 10)
        eq(nf2, 1, "a dungeon ticket still forms by itself")
    end)
end
