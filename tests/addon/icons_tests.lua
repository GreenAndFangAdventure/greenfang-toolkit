-- GF-002-C (0.12.1): the game's own art in the 冒險 and 訂單 tabs, with
-- fallbacks. Made-up data only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local B = "0000-0000000B"
    local BS = "\\"
    local ROLES = "Interface" .. BS .. "LFGFrame" .. BS .. "UI-LFG-ICON-ROLES"
    local SM = "Interface" .. BS .. "LFGFrame" .. BS .. "LFGIcon-ScarletMonastery"
    local KEY = "Interface" .. BS .. "Icons" .. BS .. "INV_Misc_Key_03"
    local DEFEND = "Interface" .. BS .. "Icons" .. BS .. "Ability_Defend"

    local function login(opts)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR)
        ns.Adventure.resetSession()
        ns.GameIcons.reset()
        return ns
    end
    local function tex()
        local f = CreateFrame("Frame")
        return f:CreateTexture(nil, "ARTWORK")
    end
    local function ticket(id, extra)
        local e = { id = id, src = "g", ver = 1, cr = 1763000000, ds = "smg", qs = "", tm = "n", rt = 1, rh = 1, rd = 3,
            lr = "d", tg = 0, md = "a", st = "o", sa = 1763000000 }
        for k, v in pairs(extra or {}) do e[k] = v end
        return e
    end

    -- GF-002-F: the role sheet came out dark and cut in half on 16001; whole
    -- spell icons first, the sheet (with its box) is the last fallback.
    -- GF-002-J (owner 0.14.0): the group finder's round role icons first; the whole
    -- spell icons (cropped) after them; the old sheet last.
    test("GF-002-C role art: the round group finder icons first, then whole spell icons, the old sheet last", function()
        local STANCE = "Interface\\Icons\\Ability_Warrior_DefensiveStance"
        local PORTRAIT = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
        local STRIP = "Interface\\LFGFrame\\LFGRole"
        local ns = login()
        local G = ns.GameIcons
        local t = tex()
        ok(G.set(t, "role_t"), "set"); eq(t._texture, PORTRAIT, "the round portrait")
        eq(t._texCoord[1] .. "," .. t._texCoord[2], "0," .. (19 / 64), "the tank's place in it")
        GetTexCoordsForRoleSmallCircle = function(role) if role == "HEALER" then return 0.3, 0.6, 0.0, 0.3 end end
        G.set(t, "role_h")
        eq(t._texCoord[1] .. "," .. t._texCoord[2], "0.3,0.6", "the client's own layout when it has one")
        GetTexCoordsForRoleSmallCircle = nil
        ok(G.markup("role_h", 18):find("PORTRAITROLES", 1, true), "markup: the healer portrait")
        ns = login({ missingFiles = { [PORTRAIT] = true } })
        G = ns.GameIcons
        t = tex()
        ok(G.set(t, "role_t"), "the strip"); eq(t._texture, STRIP, "LFGRole"); eq(t._texCoord[1], 0.5, "tank: the third quarter")
        ns = login({ missingFiles = { [PORTRAIT] = true, [STRIP] = true } })
        G = ns.GameIcons
        t = tex()
        ok(G.set(t, "role_t"), "spell icon"); eq(t._texture, STANCE, "defensive stance")
        eq(t._texCoord[1] .. "," .. t._texCoord[2], "0.08,0.92", "a square icon: its dark edge cut")
        ns = login({ missingFiles = { [PORTRAIT] = true, [STRIP] = true, [STANCE] = true } })
        G = ns.GameIcons
        t = tex()
        ok(G.set(t, "role_t"), "fallback set"); eq(t._texture, DEFEND, "Ability_Defend instead")
        ns = login({ missingFiles = { [PORTRAIT] = true, [STRIP] = true, [STANCE] = true, [DEFEND] = true } })
        G = ns.GameIcons
        t = tex()
        ok(G.set(t, "role_t"), "last fallback"); eq(t._texture, ROLES, "role sheet")
        eq(t._texCoord[1], 0, "tank box left"); eq(t._texCoord[2], 19 / 64, "tank box right")
    end)

    test("GF-002-C dungeon art: each dungeon its own LFGIcon; the key when missing; never a broken texture", function()
        local ns = login()
        local G = ns.GameIcons
        -- GF-002-K: the WoW Forever lines have no LFGIcon art: the key.
        for _, d in ipairs(ns.AdventureData.DUNGEONS) do
            -- GF-072-A: 奧妮克希亞 (a Forever raid) has the game's own LFGIcon.
            if d.forever and not d.icon then eq(G.dungeonKey(d.id), "key", "Forever line -> key: " .. d.id)
            else ok(G.ART["dungeon_" .. d.id], "art entry for " .. d.id) end
        end
        local t = tex()
        G.set(t, G.dungeonKey("sml")); eq(t._texture, SM, "SM wing -> ScarletMonastery art")
        eq(G.dungeonKey("nope"), "key", "unknown dungeon -> key")
        ns = login({ missingFiles = { [SM] = true } })
        t = tex()
        ok(ns.GameIcons.set(t, ns.GameIcons.dungeonKey("sml")), "fallback")
        eq(t._texture, KEY, "the key")
        -- Every candidate missing: hidden, no error.
        local all = {}
        for _, c in ipairs(ns.GameIcons.ART.role_t) do all[c[1]] = true end
        ns = login({ missingFiles = all })
        t = tex()
        eq(ns.GameIcons.set(t, "role_t"), false, "nothing works -> false"); eq(t._shown, false, "hidden")
        eq(ns.GameIcons.set(t, "no-such-key"), false, "unknown key -> false")
    end)

    test("GF-002-C item 2: one icon per seat, taken ones bright, open ones grey", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        -- 1 tank, 1 healer, 3 dps; the leader is dps. GF-FIX-ADV (owner 0.16.48): the
        -- leader's seat is shown, taken -> 1 + 1 + 3 seats; a tank, a dps and the leader taken.
        local v = Adv.view(ticket("t1"), B, { ["0000-0000000C"] = { { id = "t1", ac = "ap", at = 10, ro = "t", rb = "" } },
            ["0000-0000000D"] = { { id = "t1", ac = "ap", at = 11, ro = "d", rb = "" } } }, { now = 20 })
        local list = U.slotList(v)
        eq(#list, 5, "5 seats (the leader's too)")
        local filled, byRole = 0, {}
        for _, s in ipairs(list) do
            if s.filled then filled = filled + 1 end
            byRole[s.role] = (byRole[s.role] or 0) + 1
        end
        eq(filled, 3, "3 taken"); eq(byRole.t .. byRole.h .. byRole.d, "113", "per role")
        eq(list[1].role .. tostring(list[1].filled), "ttrue", "tank taken"); eq(list[2].filled, false, "healer open")
        -- Quest ticket: a person per seat, the leader's first.
        local q = Adv.view(ticket("t2", { ds = "", qs = "1013", sz = 4 }), B, { ["0000-0000000C"] = { { id = "t2", ac = "ap", at = 10, ro = "d" } } }, { now = 20 })
        list = U.slotList(q)
        eq(#list, 4, "size 4"); eq(list[1].role, "any", "person"); ok(list[2].filled and not list[3].filled, "the leader and 1 taken")
    end)

    test("GF-002-C the row draws those seats with the game's role art and no '2/3'", function()
        local ns = login()
        local t = ns.Share.serverNow()
        local v = ns.Adventure.encodeList({ ticket("t1", { cr = t }) })
        ns.Adventure.ledger:offer(B, "T", t, ns.Share.hash(v), v)
        ns.Framework.open("adventure")
        local row
        for _, r in ipairs(ns.AdventureUI.rowFrames()) do if r.view and r.view.id == "t1" then row = r end end
        ok(row, "row")
        local shown, grey = 0, 0
        for _, s in ipairs(row.slots) do
            if s._shown then shown = shown + 1; if s._alpha and s._alpha < 1 then grey = grey + 1 end; ok(tostring(s._texture):find("Interface\\LFGFrame\\", 1, true) or tostring(s._texture):find("Interface\\Icons\\", 1, true), "role art") end
        end
        eq(shown, 5, "5 seat icons (GF-FIX-ADV: the leader's too)"); eq(grey, 4, "the others open (grey)")
        ok(not row.roles:GetText():find("/", 1, true), "no 2/3 text")
        eq(row.name:GetText(), "血色修道院：墓地", "GF-002-G: the full name on the row (two lines a row)")
        local lines = ns.AdventureUI.ticketTooltip(row.view)
        ok(lines[1]:find("血色修道院：墓地", 1, true), "tooltip has the full name and levels")
    end)

    -- GF-FIX-ADV (owner 0.16.48, 2026-12-05: 「看不到邀請與報名的人，且成團後定位與人數
    -- 顯示也不對」): a 成團 ticket keeps showing who is on it, and its seats count the leader.
    local function plain(s) return (tostring(s or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local C, D, A = "0000-0000000C", "0000-0000000D", "0000-0000000A"
    local function formed(ns, extra, acts)
        -- 3 people: the leader (測試乙) tanks; 測試丙 heals, 測試丁 dps -> full -> 成團.
        return ns.Adventure.view(ticket("fx1", (function()
            local e = { rt = 1, rh = 1, rd = 1, lr = "t" }
            for k, x in pairs(extra or {}) do e[k] = x end
            return e
        end)()), B, acts or { [C] = { { id = "fx1", ac = "ap", at = 10, ro = "h", rb = "" } },
            [D] = { { id = "fx1", ac = "ap", at = 11, ro = "d", rb = "" } } }, { now = 20 })
    end

    test("GF-FIX-ADV 成團: every seat shown taken, the leader's role among them; the checklist counts 3/3", function()
        local ns = login()
        local Adv, U = ns.Adventure, ns.AdventureUI
        local v = formed(ns)
        eq(v.state, "formed", "成團 (full)")
        eq(Adv.leaderSeat(v), "t", "the leader's seat: tank")
        local list = U.slotList(v)
        eq(#list, 3, "3 seats, not 2")
        local roles, filled = "", 0
        for _, s in ipairs(list) do roles = roles .. s.role; if s.filled then filled = filled + 1 end end
        eq(roles, "thd", "tank (the leader), healer, dps"); eq(filled, 3, "all taken")
        local cur = Adv.whyState(v, { me = B, party = {} }).groups[1].items
        local full
        for _, it in ipairs(cur) do if it.text == "滿員" then full = it end end
        ok(full, "成團 by 滿員"); eq(full.value, "3/3", "the leader counted, as 隊伍 does")
        eq(plain(U.roleText(v)), "1/1 1/1 1/1", "numbers per role count the leader too")
        -- A leader without a role on a dungeon ticket set no seat aside: nothing added.
        local nr = formed(ns, { lr = "" })
        eq(Adv.leaderSeat(nr), nil, "no role, no seat")
        eq(#U.slotList(nr), 3, "the 3 seats to fill")
    end)

    test("GF-FIX-ADV the row's tooltip lists the people on a 成團 ticket (members with roles, 候補, 邀請中)", function()
        local ns = login()
        local U = ns.AdventureUI
        -- 測試甲 asks for dps after it is full (候補).
        local v = formed(ns, nil, { [C] = { { id = "fx1", ac = "ap", at = 10, ro = "h", rb = "" } },
            [D] = { { id = "fx1", ac = "ap", at = 11, ro = "d", rb = "" } },
            [A] = { { id = "fx1", ac = "ap", at = 12, ro = "d", rb = "" } } })
        eq(v.state, "formed", "成團")
        local lines = U.peopleLines(v)
        eq(plain(lines[1]), " 測試乙（團長）   測試丙   測試丁", "the leader and the members")
        ok(lines[1]:find("|T", 1, true), "with role icons")
        eq(plain(lines[2]), "候補：測試甲", "the waiting list")
        -- An invitation not answered yet (邀請中); 待同意 on a 團長同意 ticket.
        local inv = formed(ns, { dc = A .. ":i:" .. ns.Share.b36(12) })
        eq(plain(inv.state), "formed", "成團 with an invitation out")
        lines = U.peopleLines(inv)
        eq(plain(lines[#lines]), "邀請中：測試甲", "who was invited")
        local pend = ns.Adventure.view(ticket("fx2", { md = "c", mc = 1 }), B,
            { [C] = { { id = "fx2", ac = "ap", at = 10, ro = "h", rb = "" } } }, { now = 20 })
        lines = U.peopleLines(pend)
        eq(plain(lines[#lines]), "待同意：測試丙", "waiting for the leader")
        -- The row: the mouse over a 成團 ticket shows those lines after the ticket's own.
        local t = ns.Share.serverNow()
        local e = ticket("fx3", { cr = t, sa = t, rt = 1, rh = 1, rd = 1, lr = "t" })
        local list = ns.Adventure.encodeList({ e })
        ns.Adventure.ledger:offer(B, "T", t, ns.Share.hash(list), list)
        for _, who in ipairs({ { C, "h" }, { D, "d" } }) do
            local w = ns.Adventure.encodeList({ { id = "fx3", ac = "ap", at = t, ro = who[2], rb = "" } })
            ns.Adventure.ledger:offer(who[1], "A", t, ns.Share.hash(w), w)
        end
        ns.Adventure.refresh()
        ns.Framework.open("adventure"); U.refresh()
        local row
        for _, r in ipairs(U.rowFrames()) do if r.view and r.view.id == "fx3" then row = r end end
        ok(row, "row"); eq(row.view.state, "formed", "成團 on the page")
        row:GetScript("OnEnter")(row)
        local tip = {}
        for _, l in ipairs(GameTooltip._lines) do tip[#tip + 1] = plain(l.text) end
        tip = table.concat(tip, "\n")
        ok(tip:find("測試乙（團長）", 1, true) and tip:find("測試丙", 1, true) and tip:find("測試丁", 1, true), "who is on it: " .. tip)
        local shown, grey = 0, 0
        for _, s in ipairs(row.slots) do if s._shown then shown = shown + 1; if s._alpha and s._alpha < 1 then grey = grey + 1 end end end
        eq(shown, 3, "3 seat icons"); eq(grey, 0, "all taken")
    end)

    test("GF-002-C time marks: now, clock for today, calendar for later", function()
        local ns = login()
        local U = ns.AdventureUI
        -- GF-UI-G (owner): 現在 and a set time share one small clock.
        ok(U.timeText({ timeMode = "n" }):find("PocketWatch_01", 1, true), "now")
        ok(U.timeText({ timeMode = "t", start = 1763000000, finish = 1763003600 }):find("PocketWatch", 1, true), "today")
        ok(U.timeText({ timeMode = "f", start = 1763000000, finish = 1763003600 }):find("PocketWatch_01", 1, true), "future: the same clock")
    end)

    test("GF-002-C item 8: dungeon colours by level (white fits, grey too low, red too high)", function()
        local ns = login()
        local G = ns.GameIcons
        eq(table.concat({ G.levelColor("smg", 30) }, ","), "1,1,1", "fits")
        eq(table.concat({ G.levelColor("smg", 60) }, ","), "0.55,0.55,0.55", "too low for me")
        eq(table.concat({ G.levelColor("smg", 10) }, ","), "1,0.3,0.3", "too high")
        local grid = ns.AdventureUI.dungeonGrid(UIParent, function() end)
        eq(#grid.buttons, #ns.AdventureData.DUNGEONS, "one icon per dungeon")
    end)

    test("GF-002-C item 7: the worker ticket picks dungeons and roles by clicking icons", function()
        local ns = login()
        local U = ns.AdventureUI
        local d = U.openWorker()
        U.pickWorkerDungeons(UIParent)
        local grid = U.grid()
        local sfk
        for _, b in ipairs(grid.buttons) do if b.dungeon == "sfk" then sfk = b end end
        wow.click(sfk)
        eq(d.dungeons[1], "sfk", "picked")
        ok(sfk.badge._shown, "ticked")
        wow.click(sfk)
        eq(#d.dungeons, 0, "click again: removed")
        grid:Hide() -- GF-002-F: the worker window comes back when the picker closes
        local f = _G[U.WORKER_NAME]
        wow.click(f.mainRoles.t)
        eq(d.main, "t", "main role by its icon")
        wow.click(f.altRoles.d)
        eq(d.alt, "d", "second role by its icon")
    end)

    test("GF-002-C fix: only one picker is open at a time (dungeon grid or quest menu)", function()
        local ns = login()
        local U = ns.AdventureUI
        GetNumQuestLogEntries = function() return 1 end
        GetQuestLogTitle = function() return "測試任務", 30, nil, false, false, false, nil, 1013 end
        local menuName = ns.Framework.MENU_NAME
        local function menuOpen() local m = _G[menuName]; return m ~= nil and m:IsShown() end
        local d = U.openTicket()
        U.pickDestination(UIParent)
        local grid = U.grid()
        ok(grid:IsShown(), "grid open"); ok(not menuOpen(), "no menu with it")
        ok(not grid.quest:IsShown(), "GF-002-H R-16.26: no quest cell in the grid (its own button)")
        local tf = _G[U.TICKET_NAME]
        grid:Hide()
        ok(tf.destQuest:IsShown() and not tf.destQuest.disabled, "the 任務 button")
        wow.click(tf.destQuest) -- GF-UI-O: the 活動 row's 任務
        local qp = U.questPickerFrame()
        ok(qp:IsShown(), "quest picker open"); ok(not grid:IsShown(), "grid closed")
        U.pickDestination(UIParent)
        ok(grid:IsShown() and not qp:IsShown(), "grid again; the quest picker closed")
        U.pickTime(UIParent, "t")
        U.pickStart(UIParent) -- GF-002-G: 開始 is a picker (a menu too)
        ok(U.picker():IsShown() and not grid:IsShown(), "the time picker closes the grid")
        GetNumQuestLogEntries, GetQuestLogTitle = nil, nil
        U.drawTicket()
        ok(tf.destQuest.disabled, "no quest log: 任務 is greyed")
        ok(d, "draft")
    end)

    test("GF-002-C orders: page arrows for the quantity, icons on the buttons and headers", function()
        local ns = login()
        local d = ns.OrdersUI.openOrder({ recipe = 2660, skill = 164, crafters = {} })
        local f = _G[ns.OrdersUI.POPUP_NAME]
        ok(f.minus.art and f.minus.art:find("PrevPage", 1, true), "previous-page arrow")
        ok(f.plus.art and f.plus.art:find("NextPage", 1, true), "next-page arrow")
        wow.click(f.plus)
        eq(d.qty, 2, "arrow adds one")
        eq(f.send:GetText(), "下單", "GF-UI-C: 下單 in words (no icon on text buttons)")
        -- Missing arrow art: text buttons, still working.
        local prev = "Interface" .. BS .. "Buttons" .. BS .. "UI-SpellbookIcon-PrevPage-Up"
        ns = login({ missingFiles = { [prev] = true } })
        local b = ns.OrdersUI.arrowButton(UIParent, "prev", "－")
        eq(b:GetText(), "－", "text fallback")
    end)
end
