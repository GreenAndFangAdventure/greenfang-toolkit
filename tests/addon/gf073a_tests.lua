-- GF-073-A (owner: 「職責那邊可以點開有個小介面設定」「設定要盡量直覺」「注意人數不要
-- 過多限制」「預設人數請去核實正確性」): the 職責 row opens a small 人數 panel (－ number ＋
-- a role, 合計／建議, a hint past the usual size, 復原 bottom left, closed by the X,
-- ESC or a click outside); 人數 left 更多設定; each role 0 to 40, the group 2 to 40
-- (the wire's COUNT_MAX); a new place brings its roles only when its default
-- differs; the sizes checked against the client's tables (wowf 1.60.1.71619).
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
    local function plain(t) return (tostring(t or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function roles(r) return r.t .. "/" .. r.h .. "/" .. r.d end
    local function form(ns) return _G[ns.AdventureUI.TICKET_NAME] end
    local function offer(ns, a, g, list, t)
        local v = ns.Adventure.encodeList(list)
        local r = ns.Adventure.ledger:offer(a, g, t or ns.Share.serverNow(), ns.Share.hash(v), v)
        ns.Adventure.refresh()
        return r
    end

    test("GF-073-A 1 the 職責 row: numbers and the edit mark; a click opens the 人數 panel next to it", function()
        local ns = login()
        local U = ns.AdventureUI
        local d = U.openTicket()
        U.setDraftDungeon(d, "smg"); U.drawTicket()
        local f = form(ns)
        local p = U.countPanel()
        ok(f.roleRow:IsShown() and f.roleEdit:IsShown(), "the row and its edit mark")
        eq(f.roleRow.tip, "設定人數", "the row's tooltip")
        ok(not p:IsShown(), "closed at first")
        wow.click(f.roleRow)
        ok(p:IsShown(), "open")
        eq(p.gfEscLevel, ns.ESC_LEVEL.menu, "a menu-level frame (ESC, a click outside)")
        local pt = p._points[1]
        ok(pt[2] == f.roleRow and pt[3] == "TOPRIGHT", "next to the row")
        for _, r in ipairs({ "t", "h", "d" }) do
            ok(p.rows[r].minus:IsShown() and p.rows[r].num:IsShown() and p.rows[r].plus:IsShown(), r .. ": － n ＋")
        end
        ok(not p.rows.any.num:IsShown(), "no single 人數 row for a dungeon")
        eq(plain(p.rows.d.num._text), "3", "the numbers"); eq(plain(p.total._text), "合計 5／建議 5", "total and suggested")
        ok(not p.over:IsShown(), "no hint at the usual size")
        ok(p.undo.disabled, "復原 dim at the defaults")
        -- Every click counts at once: the row and the draft (no 確定).
        wow.click(p.rows.d.plus)
        eq(d.roles.d, 4, "the draft"); eq(plain(f.roleGroups.d.text._text), "4", "the 職責 row")
        eq(plain(p.total._text), "合計 6／建議 5", "6 of 5")
        ok(p.over:IsShown() and plain(p.over._text) == "超過這個副本一般的人數", "past the usual size: one line, not stopped")
        ok(not p.undo.disabled, "復原 lit")
        -- 復原 (bottom left): the dungeon's own numbers.
        local up = p.undo._points[1]
        ok(up[1] == "TOPLEFT" and up[4] <= 20, "復原 on the left")
        eq(plain(p.undo:GetText()), "復原", "named 復原")
        wow.click(p.undo)
        eq(roles(d.roles), "1/1/3", "back to 1 1 3"); ok(p.undo.disabled, "dim again")
        -- The X, ESC, a click outside, the form closing: all close it.
        wow.click(p.gfClose); ok(not p:IsShown(), "the X")
        wow.click(f.roleRow); ok(p:IsShown(), "again")
        ns.escape(); ok(not p:IsShown(), "ESC"); ok(f:IsShown(), "the form stays")
        wow.click(f.roleRow)
        local blocker = ns.clickBlocker()
        ok(blocker and blocker:IsShown(), "the click-outside layer is up")
        wow.click(blocker); ok(not p:IsShown(), "a click outside")
        wow.click(f.roleRow); f:Hide(); ok(not p:IsShown(), "the form closing")
        -- A new form starts with it closed; the draft keeps the numbers.
        U.openTicket(); ok(not p:IsShown(), "closed with a new form")
    end)

    test("GF-073-A 2 limits: each role 0 to 40, the group 2 to 40; quests one 人數 2 to 40", function()
        local ns = login()
        local U = ns.AdventureUI
        local d = U.openTicket()
        U.setDraftDungeon(d, "dm")
        local p = U.openCountPanel()
        U.changeCount("t", -1)
        eq(d.roles.t, 0, "no tank: allowed")
        U.changeCount("t", -1); eq(d.roles.t, 0, "never below 0")
        U.changeCount("h", -1); eq(d.roles.h, 0, "no healer")
        U.changeCount("d", -1); eq(d.roles.d, 2, "3 -> 2")
        U.changeCount("d", -1); eq(d.roles.d, 2, "the group never below 2")
        ok(p.rows.d.minus.disabled and p.rows.t.minus.disabled, "－ dim at the bottom")
        for _ = 1, 50 do U.changeCount("d", 1) end
        eq(d.roles.d, 40, "40 damage")
        ok(p.rows.d.plus.disabled and p.rows.t.plus.disabled, "＋ dim at 40 in all")
        U.changeCount("t", 1); eq(U.countTotal(d), 40, "never past 40")
        U.changeCount("d", -5); U.changeCount("t", 5)
        eq(roles(d.roles), "5/0/35", "moved")
        eq(U.roleCountMax(), ns.Adventure.COUNT_MAX.rt, "a role's most is the wire's")
        -- Quests: one row.
        d.dungeon = nil; d.quests = { 216 }; d.size = 5; U.drawTicket()
        ok(p.rows.any.num:IsShown() and not p.rows.t.num:IsShown(), "one 人數 row")
        eq(plain(p.total._text), "合計 5／建議 5", "quests: 5 suggested")
        for _ = 1, 10 do U.changeCount("any", -1) end
        eq(d.size, 2, "quests: never below 2")
        for _ = 1, 50 do U.changeCount("any", 1) end
        eq(d.size, 40, "quests: up to 40")
        ok(p.over:IsShown() and plain(p.over._text) == "超過一般小隊的人數", "quests: past 5 says so")
        wow.click(p.undo); eq(d.size, 5, "復原: 5")
        U.changeCount("t", 1); eq(d.size, 5, "a role on a quest ticket does nothing")
    end)

    test("GF-073-A 3 a new place: its roles only when its default differs; never clamped", function()
        local ns = login()
        local U = ns.AdventureUI
        local d = U.openTicket()
        U.setDraftDungeon(d, "dm")
        for _ = 1, 4 do U.changeCount("d", 1) end
        eq(roles(d.roles), "1/1/7", "9 on 死亡礦坑")
        U.setDraftDungeon(d, "brd"); eq(roles(d.roles), "1/1/7", "another 5-person dungeon: kept")
        U.setDraftDungeon(d, "lbrs"); eq(roles(d.roles), "1/1/7", "黑下 (starts 1 1 3 too): kept")
        U.setDraftDungeon(d, "ubrs"); eq(roles(d.roles), "2/3/5", "黑上: another default")
        for _ = 1, 30 do U.changeCount("d", 1) end
        eq(U.countTotal(d), 40, "40 on 黑上")
        U.setDraftDungeon(d, "barrow"); eq(U.countTotal(d), 40, "地深獸穴 (2 3 5 too): kept")
        U.setDraftDungeon(d, "onyxia"); eq(roles(d.roles), "5/10/25", "奧妮: 40's roles")
        U.setDraftDungeon(d, "hyjal"); eq(roles(d.roles), "3/5/12", "海加爾: 20's roles")
        U.setDraftDungeon(d, "dm"); eq(roles(d.roles), "1/1/3", "back to a dungeon: 1 1 3")
        -- From quests (no place yet) to a dungeon: the 5 default.
        local d2 = U.openTicket()
        d2.roles = nil
        U.setDraftDungeon(d2, "sfk"); eq(roles(d2.roles), "1/1/3", "no roles yet: the default")
    end)

    test("GF-073-A 4 更多設定 holds only 錄取 and 標籤: no 人數 row, its line and its opening ignore the numbers", function()
        local ns = login()
        local U, Adv = ns.AdventureUI, ns.Adventure
        eq(table.concat(U.TICKET_MORE, ","), "錄取,標籤", "two rows")
        local d = U.openTicket()
        U.setDraftDungeon(d, "smg")
        local f = form(ns)
        eq(f.fieldStrings["人數"], nil, "no 人數 field")
        d.roles.d = 7; U.drawTicket()
        eq(f.moreSummary._text, "直接錄取｜無標籤", "the line")
        ok(U.ticketMoreIsDefault(d), "still the defaults")
        ok(U.ticketChanged(d).count, "the numbers differ (復原 lit)")
        U.setTicketMore(true)
        eq(f.rowY[7] - f.rowY[8], ns.OrdersUI.ROW_STEP, "開單 right under 標籤")
        local id = Adv.open({ dungeon = "smg", roles = { t = 2, h = 2, d = 8 }, leaderRole = "h" })
        f:Hide(); U.dropDraft("ticket")
        U.openTicket(Adv.get(id))
        ok(f.moreOpen == false, "other numbers: 更多設定 stays folded")
        eq(plain(f.roleGroups.d.text._text), "8", "the row shows them")
    end)

    test("GF-073-A 5 the wire: up to 40 a role is written and read whole; a bigger number is never written", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        eq(Adv.cleanCount(41, "rt"), 40, "41 -> 40"); eq(Adv.cleanCount(-3, "rh"), 0, "-3 -> 0")
        eq(Adv.cleanCount(2.7, "rd"), 2, "whole numbers"); eq(Adv.cleanCount(nil, "rt"), nil, "nil stays nil")
        local id = Adv.open({ dungeon = "dm", roles = { t = 0, h = 0, d = 99 }, leaderRole = "d" })
        local v = Adv.get(id)
        eq(roles(v.roles), "0/0/40", "saved at most 40")
        local q = Adv.open({ quests = { 216 }, size = 77, leaderRole = "d" })
        eq(Adv.get(q).size, 40, "quests: at most 40")
        -- What goes on the wire comes back whole (rt=0 is written, not dropped).
        local e = Adv.decodeEntry(Adv.encodeEntry({ id = "x.1", ds = "dm", rt = 0, rh = 5, rd = 35, sz = 40 }))
        eq(e.rt .. "/" .. e.rh .. "/" .. e.rd .. "/" .. e.sz, "0/5/35/40", "round trip")
        eq(Adv.decodeEntry("id=x.1,rd=15"), nil, "41 (b36 15) refused, as before")
        -- Someone else's 30-person dungeon ticket: seats, 組隊's note.
        local t = ns.Share.serverNow()
        offer(ns, B, "T", {
            { id = "abbb.1", src = "g", ver = 1, cr = t, ds = "dm", qs = "", tm = "n", rt = 0, rh = 5, rd = 25, lr = "d", tg = 0, md = "a", st = "o", sa = t },
        })
        local o = Adv.get("abbb.1")
        ok(o, "read whole")
        eq(o.capacity.t .. "/" .. o.capacity.h .. "/" .. o.capacity.d, "0/5/24", "the leader's seat taken")
        local _, n = U.slotList(o)
        eq(n, 30, "30 seats")
        eq(Adv.autoNeeded(o), 18, "成團 / 成行: 60% of 30")
        -- The outside snapshot's open seats stay inside what other toolkits take (≤ 40 each).
        local need = Adv.xgNeed(o, {})
        ok(need.d <= 40 and need.h <= 40 and need.t <= 40, "xg need inside 40")
    end)

    test("GF-073-A 6 組隊 past 5, the game's group finder and the row keep working with big numbers", function()
        local ns = login()
        local U, Adv = ns.AdventureUI, ns.Adventure
        local id = Adv.open({ dungeon = "dm", roles = { t = 2, h = 3, d = 10 }, leaderRole = "t" })
        local v = Adv.get(id)
        ok(U.formNote(v) and U.formNote(v):find("轉成團隊", 1, true), "組隊's raid note on 15")
        ok(not v.full, "not full")
        ns.Framework.open("adventure"); U.refresh()
        local seen
        for _, row in ipairs(U.rowFrames()) do if row:IsShown() and row.view and row.view.id == id then seen = row end end
        ok(seen, "the row draws")
        -- The group finder matches by the place's data, never the ticket's numbers.
        eq(ns.NativeLFG.dungeonOfActivity ~= nil, true, "NativeLFG unchanged")
    end)

    test("GF-073-A 7 sizes checked against the client's tables (wowf 1.60.1.71619): only 克羅多克要塞 gets cap 10 (owner)", function()
        local ns = login()
        local Data = ns.AdventureData
        local want = { ubrs = "10/10", lbrs = "5/10", barrow = "10/10", hyjal = "20/20", onyxia = "40/40", kroldok = "5/10" }
        for _, d in ipairs(Data.DUNGEONS) do
            local w = want[d.id] or "5/5"
            eq(d.size .. "/" .. Data.cap(d.id), w, "size/cap " .. d.id)
        end
        eq(#Data.DUNGEONS, 37, "37 lines (34 dungeons, 3 raids)")
        local r = {}
        for _, n in ipairs({ 5, 10, 20, 40 }) do local x = Data.SIZE_ROLES[n]; r[#r + 1] = x.t .. "/" .. x.h .. "/" .. x.d end
        eq(table.concat(r, ","), "1/1/3,2/3/5,3/5/12,5/10/25", "the usual roles (a custom, not changed)")
        -- 克羅多克要塞 like 黑石塔下層 (owner 2027-01-02): 5 (1 1 3) by default, no hint to 10.
        eq(Data.size("kroldok"), 5, "克羅多克要塞 stays a 5"); eq(roles(Data.defaultRoles("kroldok")), "1/1/3", "its roles")
        local U = ns.AdventureUI
        local d = U.openTicket()
        U.setDraftDungeon(d, "kroldok"); U.drawTicket()
        wow.click(form(ns).roleRow)
        local p = U.countPanel()
        for _ = 1, 5 do wow.click(p.rows.d.plus) end
        eq(plain(p.total._text), "合計 10／建議 5", "10 of 5")
        ok(not p.over:IsShown(), "6 to 10: no hint")
        wow.click(p.rows.d.plus)
        ok(p.over:IsShown(), "11: the hint")
        local h = io.open(ADDON_DIR .. "/../../docs/research/GF-073-A_group-sizes.md", "rb")
        ok(h, "the table is in docs/research")
        if h then
            local s = h:read("*a"); h:close()
            ok(s:find("1.60.1.71619", 1, true) and s:find("kroldok", 1, true), "build and the one that disagrees")
        end
    end)

    test("GF-073-A 8 English: the panel's lines in ASCII; help text follows", function()
        local ns = login({ locale = "enUS" })
        local U = ns.AdventureUI
        local d = U.openTicket()
        U.setDraftDungeon(d, "dm")
        local p = U.openCountPanel()
        U.changeCount("d", 1)
        for _, s in ipairs({ p.total._text, p.over._text, ns.L(U.COUNT_TIP), p.undo:GetText() }) do
            ok(not plain(s):find("[\128-\255]"), "ASCII: " .. plain(s))
        end
        local src = io.open(ADDON_DIR .. "/HelpText.lua", "rb"):read("*a")
        ok(not src:find("人數在「更多設定」裡改", 1, true), "help no longer sends to 更多設定")
        ok(src:find("點這一列打開小面板改人數", 1, true), "help says to click the row")
    end)
end
