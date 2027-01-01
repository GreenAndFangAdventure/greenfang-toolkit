-- GF-071-A (owner 2027-01-01 「照建議改」): the group sizes of 黑石塔. The
-- client's data tables of 1.60.1 (wago.tools, build 1.60.1.71619): Map 229
-- MaxPlayers 10; GroupFinderActivity 812 (黑下) 5, 837 (黑上) 10. 黑上 is a
-- 10-person dungeon (2 3 5); 黑下 starts at 5 (1 1 3) and the leader may raise
-- it to 10; every other dungeon stays 5. Both stay dungeons (not raids).
-- Offline only (made-up names and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local B = "0000-0000000B"

    local function login(opts)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR)
        ns.Orders.resetSession(); ns.Adventure.resetSession()
        return ns
    end
    local function offer(ns, a, g, list, t)
        local v = ns.Adventure.encodeList(list)
        local r = ns.Adventure.ledger:offer(a, g, t or ns.Share.serverNow(), ns.Share.hash(v), v)
        ns.Adventure.refresh()
        return r
    end
    local function roles(r) return r.t .. "/" .. r.h .. "/" .. r.d end
    local function total(r) return (r.t or 0) + (r.h or 0) + (r.d or 0) end

    test("GF-071-A 1 data: 黑上 10 (2 3 5), 黑下 5 up to 10, every other dungeon 5; still dungeons", function()
        local ns = login()
        local Data = ns.AdventureData
        eq(Data.size("ubrs"), 10, "黑上 10"); eq(Data.cap("ubrs"), 10, "黑上 up to 10")
        eq(roles(Data.defaultRoles("ubrs")), "2/3/5", "黑上 starts 2 3 5")
        eq(Data.size("lbrs"), 5, "黑下 starts at 5"); eq(Data.cap("lbrs"), 10, "黑下 up to 10")
        eq(roles(Data.defaultRoles("lbrs")), "1/1/3", "黑下 starts 1 1 3")
        eq(Data.category("ubrs"), "dungeon", "黑上 a dungeon"); eq(Data.category("lbrs"), "dungeon", "黑下 a dungeon")
        for _, d in ipairs(Data.list("dungeon")) do
            if d.id ~= "ubrs" and d.id ~= "lbrs" then
                ok(d.size == 5 and Data.cap(d.id) == 5, "5 people: " .. d.id)
            end
        end
        for _, d in ipairs(Data.list("raid")) do eq(Data.cap(d.id), d.size, "a raid's cap is its size: " .. d.id) end
        eq(Data.cap("nope"), 5, "an unknown id: 5")
        -- A line added later without a cap gets its size; a cap below the size is raised.
        ok(Data.add({ id = "zz", name = "測試", min = 1, max = 2, size = 10, cap = 3 }), "added")
        eq(Data.cap("zz"), 10, "never below the size")
        Data.remove("zz")
    end)

    test("GF-071-A 2 the ticket form: ＋ stops at 10 on 黑下, at 10 on 黑上, at 5 elsewhere; a new place resets roles", function()
        local ns = login()
        local U, Adv = ns.AdventureUI, ns.Adventure
        local d = U.openTicket()
        U.setDraftDungeon(d, "lbrs")
        eq(roles(d.roles), "1/1/3", "黑下 starts 1 1 3"); U.drawTicket()
        ok(U.ticketMoreIsDefault(d), "the default (人數 not changed)")
        for _ = 1, 7 do U.changeCount("d", 1) end
        eq(roles(d.roles), "1/1/8", "raised to 10 (the 6th and 7th ＋ do nothing)")
        U.changeCount("t", 1)
        eq(total(d.roles), 10, "10 already: ＋ does nothing")
        ok(U.ticketChanged(d).count, "人數已調整")
        U.changeCount("d", -1); U.changeCount("t", 1)
        eq(roles(d.roles), "2/1/7", "one seat moved (undo by the other button)")
        -- Another 5-person dungeon: the 10 roles go back to 1 1 3 (more than it takes).
        U.setDraftDungeon(d, "brd")
        eq(roles(d.roles), "1/1/3", "黑石深淵: back to 5")
        U.changeCount("d", 1)
        eq(roles(d.roles), "1/1/3", "黑石深淵 stops at 5")
        -- 黑上: 2 3 5, ＋ stops at 10; then 黑下: back to 1 1 3 (the size differs).
        U.setDraftDungeon(d, "ubrs")
        eq(roles(d.roles), "2/3/5", "黑上 2 3 5")
        U.changeCount("d", 1)
        eq(roles(d.roles), "2/3/5", "黑上 stops at 10")
        U.changeCount("d", -2)
        eq(roles(d.roles), "2/3/3", "fewer is fine")
        U.setDraftDungeon(d, "lbrs")
        eq(roles(d.roles), "1/1/3", "黑下 from 黑上: 1 1 3")
        -- 黑下 with 4 people kept when moving to a 5-person one (not more than it takes).
        U.changeCount("d", -1)
        U.setDraftDungeon(d, "strat")
        eq(roles(d.roles), "1/1/2", "4 people stay 4")
        -- A 黑下 ticket of 10 opens and reads back as 10 (the 4 roles kept: both take 5).
        U.setDraftDungeon(d, "lbrs")
        eq(roles(d.roles), "1/1/2", "kept")
        U.changeCount("d", 1)
        for _ = 1, 6 do U.changeCount("h", 1) end
        eq(roles(d.roles), "1/6/3", "10 on 黑下")
        local id = U.submitTicket()
        ok(id, "opened")
        local v = Adv.get(id)
        eq(roles(v.roles), "1/6/3", "saved as set")
        eq(Adv.autoNeeded(v), 6, "成團 / 成行: 60% of 10")
        -- Editing it keeps the 10 and the ＋ still stops at 10.
        local e = U.openTicket(v)
        eq(roles(e.roles), "1/6/3", "the edit form starts at 10")
        U.changeCount("d", 1)
        eq(total(e.roles), 10, "still 10")
        U.changeCount("h", -5)
        eq(roles(e.roles), "1/1/3", "back to 5 by the － buttons")
    end)

    test("GF-071-A 3 組隊 on a ticket of more than 5 says to convert to a raid first; 5 says nothing", function()
        local ns = login()
        local U, Adv = ns.AdventureUI, ns.Adventure
        local big = Adv.open({ dungeon = "ubrs", roles = { t = 2, h = 3, d = 5 }, leaderRole = "t" })
        local small = Adv.open({ dungeon = "dm", roles = { t = 1, h = 1, d = 3 }, leaderRole = "d" })
        local low = Adv.open({ dungeon = "lbrs", roles = { t = 1, h = 1, d = 3 }, leaderRole = "d" })
        ok(U.formNote(Adv.get(big)):find("轉成團隊", 1, true), "10: the note")
        eq(U.formNote(Adv.get(small)), nil, "5: no note")
        eq(U.formNote(Adv.get(low)), nil, "黑下 at 5: no note")
        ns.Framework.open("adventure")
        local found = {}
        for _, r in ipairs(U.rowFrames()) do
            if r:IsShown() and r.view then
                for _, b in ipairs(r.buttons) do
                    if b:IsShown() and b.action == "form" then found[r.view.id] = b end
                end
            end
        end
        ok(found[big] and found[big].tipNote == U.FORM_RAID_NOTE, "the 組隊 button of the 10 carries the note")
        ok(found[small] and found[small].tipNote == nil, "the 5 does not")
        -- The text follows the help rules: at most two sentences.
        local _, n = U.FORM_RAID_NOTE:gsub("。", "")
        ok(n <= 2, "two sentences at most")
    end)

    test("GF-071-A 4 compatibility: a 10-person ticket from someone else reads whole, also with the old 5-person data", function()
        local ns = login()
        local Adv, U, Data = ns.Adventure, ns.AdventureUI, ns.AdventureData
        local t = ns.Share.serverNow()
        offer(ns, B, "T", {
            { id = "abbb.1", src = "g", ver = 1, cr = t, ds = "ubrs", qs = "", tm = "n", rt = 2, rh = 3, rd = 5, lr = "t", tg = 0, md = "a", st = "o", sa = t },
            { id = "abbb.2", src = "g", ver = 1, cr = t + 1, ds = "lbrs", qs = "", tm = "n", rt = 1, rh = 2, rd = 7, lr = "d", tg = 0, md = "a", st = "o", sa = t },
            { id = "abbb.3", src = "g", ver = 1, cr = t + 2, ds = "lbrs", qs = "", tm = "n", rt = 1, rh = 1, rd = 3, lr = "d", tg = 0, md = "a", st = "o", sa = t },
        })
        local function seats(id)
            local v = Adv.get(id)
            local _, n = U.slotList(v)
            return v and (v.capacity.t .. "/" .. v.capacity.h .. "/" .. v.capacity.d .. " of " .. n)
        end
        eq(seats("abbb.1"), "1/3/5 of 10", "黑上 10: the leader's seat taken")
        eq(seats("abbb.2"), "1/2/6 of 10", "黑下 raised to 10")
        eq(seats("abbb.3"), "1/1/2 of 5", "黑下 at 5 as before")
        -- The old data (0.16.76 and before: 黑上 5, no cap): what an older toolkit
        -- reads from the same records is the same (the seats come from rt / rh / rd).
        local u, l = Data.byId.ubrs, Data.byId.lbrs
        u.size, u.cap, l.cap = 5, 5, 5
        Adv.resetSession(); Adv.refresh()
        eq(seats("abbb.1"), "1/3/5 of 10", "old data: still 10")
        eq(seats("abbb.2"), "1/2/6 of 10", "old data: still 10")
        u.size, u.cap, l.cap = 10, 10, 10
        Data.rebuild()
        eq(Data.size("ubrs"), 10, "back")
        -- The wire already takes up to 40 a role (Adv.COUNT_MAX): 10 is never cut.
        local e = Adv.decodeEntry(Adv.encodeEntry({ id = "x.1", ds = "ubrs", rt = 2, rh = 3, rd = 5 }))
        eq(e.rt .. "/" .. e.rh .. "/" .. e.rd, "2/3/5", "round trip")
        -- The 組隊 button of someone else's ticket is not mine: no note there.
        eq(U.buttonsFor(Adv.get("abbb.1"))[1], "apply", "I can apply")
    end)

    test("GF-071-A 5 the group finder: 黑上 and 黑下 share the map; the size tells them apart", function()
        local ns = login()
        local L = ns.NativeLFG
        local api = C_LFGList
        C_LFGList = {
            GetActivityInfoTable = function(id)
                if id == 812 then return { mapID = 229, fullName = "x", maxNumPlayers = 5 } end
                if id == 837 then return { mapID = 229, fullName = "y", maxNumPlayers = 10 } end
                if id == 900 then return { mapID = 229, fullName = "z" } end
                if id == 901 then return { mapID = 229, fullName = "黑石塔上層", maxNumPlayers = 5 } end
                if id == 902 then return { mapID = 189, fullName = "w", maxNumPlayers = 5 } end
                return nil
            end,
            GetAvailableActivities = function() return { 812, 837 } end,
        }
        L.reset()
        eq(L.dungeonOfActivity(812), "lbrs", "812: 黑下 (5)")
        eq(L.dungeonOfActivity(837), "ubrs", "837: 黑上 (10)")
        eq(L.dungeonOfActivity(900), "lbrs", "no size: the first line as before")
        eq(L.dungeonOfActivity(901), "ubrs", "the same name wins")
        eq(L.dungeonOfActivity(902), "smg", "other wings as before (the first)")
        eq(L.activityFor("ubrs"), 837, "listing 黑上 finds 837")
        eq(L.activityFor("lbrs"), 812, "listing 黑下 finds 812")
        C_LFGList = api
        L.reset()
    end)

    test("GF-071-A 6 English: the 組隊 note in ASCII", function()
        local ns = login({ locale = "enUS" })
        local U, Adv = ns.AdventureUI, ns.Adventure
        local id = Adv.open({ dungeon = "ubrs", roles = { t = 2, h = 3, d = 5 }, leaderRole = "t" })
        local s = U.formNote(Adv.get(id))
        ok(s and not s:find("[\128-\255]") and s:find("raid", 1, true), "English: " .. tostring(s))
    end)
end
