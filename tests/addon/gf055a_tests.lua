-- GF-055-A: 名冊直接看、直接標龍火護符 (owner 2026-12-27 「我想要在職工清單介面
-- 就可看出龍火護符與設定比較方便」). On the roster, added only:
--   1. (GF-061-A) 任務做完但身上沒有 is 沒有 on the roster: no icon; 有 only.
--   2. The member card: a 龍火護符 line for everyone (有／沒有／還沒標), with where it is from.
--   3. The member menu: 龍火護符 (有／沒有／清除／復原), by Attune's own rule;
--      (GF-061-A) who may not mark sees it greyed with the reason.
--   4. 誰可以標記別人 for the guild master: (GF-061-A) its choices as a second menu.
--   5. Every item before them stays where it was.
-- Offline only (made-up names, ranks and GUIDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D, E = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E"
    local AMULET, ICON = 16309, 134335

    local function member(name, a, level, rank, online)
        return { name = wow.serverName(name .. "-測試伺服器", "測試伺服器"), rank = rank or "會員", level = level, class = "戰士",
            classToken = "WARRIOR", zone = "奧格瑪", online = online ~= false, guid = "Player-" .. a }
    end
    -- B guild master (0); A (me), C, E 會員 (2); D 新進 (3). leader: A and B swap.
    local function roster(leaderMe)
        local r = wow.defaultRoster()
        r[#r + 1] = member("測試戊", E, 60)
        if leaderMe then r[1].rank, r[2].rank = "會長", "會員" end
        return r
    end
    local function removeGame() C_Item, C_QuestLog, IsGuildLeader = nil, nil, nil end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end
    local function login(opts)
        opts = opts or {}
        wow.reset({ roster = opts.roster or roster(opts.leader) })
        C_Item = {
            GetItemCount = function() return nil end,
            RequestLoadItemDataByID = function() end,
            GetItemIconByID = function(id) if id == AMULET then return ICON end return nil end,
        }
        C_QuestLog = { IsQuestFlaggedCompleted = function() return nil end }
        local leader = opts.leader == true
        IsGuildLeader = function() return leader end
        local ns = wow.login(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        wow.advance(25)
        ns.Bank.invalidate()
        return ns
    end
    local function T0() return math.floor(wow.state.now) end
    local function offer(ns, a, g, v, t)
        local r = ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a)
        wow.advance(0.3)
        return r
    end
    local function ats(ns, rank, name)
        return assert(ns.AttuneRank.encode({ epoch = T0(), leader = B, rank = rank, name = name }))
    end
    local function openPage(ns)
        ns.Framework.open("roster")
        ns.UI.refresh(true)
        return ns.UI
    end
    local function rowOf(UI, a)
        for _, r in ipairs(UI.rows()) do if r:IsShown() and r.member and r.member.guid == "Player-" .. a then return r end end
    end
    local function memberOf(ns, a) local r = rowOf(ns.UI, a); return r and r.member end
    local function keys(items)
        local out = {}
        for _, it in ipairs(items) do if not it.header then out[#out + 1] = it.key end end
        return table.concat(out, ",")
    end
    local function find(items, key) for _, it in ipairs(items) do if it.key == key then return it end end end
    local function sentWith(g)
        local n = 0
        for _, s in ipairs(wow.state.sent) do if s.prefix == "GFTKS" and s.msg:find("~" .. g .. "~", 1, true) then n = n + 1 end end
        return n
    end

    test("GF-055-A 1 (GF-061-A) 有 only: bright; 任務做完, 沒有, 還沒標: none; the level still fits; reuse resets it", done(function()
        local ns = login()
        offer(ns, B, "AT", "1;o=h"); offer(ns, C, "AT", "1;o=q"); offer(ns, D, "AT", "1;o=n") -- E: not known
        local UI = openPage(ns)
        local rb, rc, rd, re = rowOf(UI, B), rowOf(UI, C), rowOf(UI, D), rowOf(UI, E)
        ok(rb.atIcon:IsShown() and rb.atIcon._desaturated == false and rb.atIcon._alpha == 1, "有: bright")
        eq(rb.atIcon._texture, ICON, "the game's own icon")
        ok(not rc.atIcon:IsShown(), "任務做完但身上沒有 is 沒有: none")
        ok(not rd.atIcon:IsShown() and not re.atIcon:IsShown(), "沒有、還沒標: none")
        local lv = UI.columns[UI.CELL.level]
        ok(rb.cell.level._fixedWidth + UI.AMULET_ICON <= lv.w, "the level and the icon side by side (GF-053-A width)")
        eq(rc.cell.level:GetText(), tostring(rc.member.level), "the level is still there")
        eq(rc.cell.level._fixedWidth, rc.levelW, "no icon: the whole cell")
        -- The tooltip of the icon says its answer.
        UI.showRowTooltip(rb, rb.atSlot)
        local l1 = GameTooltip._lines[1]
        eq(type(l1) == "table" and (l1.text or l1[1]) or l1, "龍火護符：有", "its tooltip")
        -- 丙 gets it: bright now; 乙 loses it: nothing.
        offer(ns, C, "AT", "1;o=h", T0() + 1); offer(ns, B, "AT", "1;o=n", T0() + 1)
        wow.advance(0.5)
        UI.refresh(false)
        rc, rb = rowOf(UI, C), rowOf(UI, B)
        ok(rc.atIcon:IsShown() and rc.atIcon._desaturated == false and rc.atIcon._alpha == 1, "丙 now 有: bright")
        ok(not rb.atIcon:IsShown(), "乙 now 沒有: none")
        -- Sorting the other way: the row frames change members, no icon is left over.
        UI.sortKey, UI.sortAscending = "name", false
        UI.refresh(true)
        for _, r in ipairs(UI.rows()) do
            if r:IsShown() and r.member then
                local st = ns.Attune.stateOf(ns.Share.authorOf(r.member.guid)).state
                eq(r.atIcon:IsShown(), st == "have", r.member.name .. ": shown by its own answer")
            end
        end
        eq(UI.AMULET_FADED, nil, "no faded look any more")
    end))

    test("GF-055-A 2 the member card has a 龍火護符 line for every member, with where it is from; it fits", done(function()
        local ns = login({ leader = true }) -- A guild master: may mark
        offer(ns, B, "AT", "1;o=h")
        local UI = openPage(ns)
        eq(ns.Attune.mark(C, "n"), "ok", "I mark 丙 沒有")
        wow.advance(0.5)
        UI.refresh(false)
        local function card(a)
            UI.showRowTooltip(rowOf(UI, a), nil)
            return UI.rosterCardText(), UI.rosterCard()
        end
        local tb, f = card(B)
        ok(tb:find("龍火護符：有　本人工具箱回報", 1, true), "乙: 有 and from their toolkit: " .. tb)
        eq(f.amuletText._fixedWidth, f._fixedWidth - 2 * UI.CARD.pad, "as wide as the card inside (it wraps, never cut)")
        ok(ns.measure(f.amuletText) <= UI.CARD.maxW - 2 * UI.CARD.pad, "one line at the widest card: " .. ns.measure(f.amuletText))
        local tc = card(C)
        ok(tc:find("龍火護符：沒有　" .. ns.Attune.nameOf(A) .. "標記", 1, true), "丙: 沒有, marked by me: " .. tc)
        local te = card(E)
        ok(te:find("龍火護符：還沒標", 1, true), "戊: 還沒標")
        ok(not te:find("還沒標　", 1, true), "no source when nothing is known")
        offer(ns, D, "AT", "1;o=q")
        UI.refresh(false)
        ok(card(D):find("龍火護符：沒有　本人工具箱回報", 1, true), "丁 (任務做完但身上沒有): 沒有 on the card")
        eq(UI.amuletCardText(nil), "", "no member: nothing")
        eq(UI.amuletCardText({ name = "x" }), "", "no GUID: nothing")
    end))

    test("GF-055-A 3 a member: 龍火護符 only on oneself (有／沒有／清除／復原); the items before it as they were", done(function()
        local ns = login() -- A 會員, B guild master
        local UI = openPage(ns)
        local mine = UI.memberMenuItems(memberOf(ns, A))
        ok(find(mine, "amulet"), "myself: 龍火護符")
        eq(mine[#mine].key, "amulet", "last")
        eq(find(mine, "amulet").text, "龍火護符", "its words")
        ok(not find(mine, "amuletrank"), "not the guild master: no 誰可以標記別人")
        local other = UI.memberMenuItems(memberOf(ns, C))
        ok(not find(other, "amulet") and not find(other, "amuletrank"), "someone else: neither may be used")
        -- GF-061-A: seen, greyed, with the reason.
        local off = find(other, "amulet-off")
        ok(off and off.disabled == true and off.fn == nil, "someone else: 龍火護符 greyed")
        ok(off.text:find(UI.AMULET_RESULT["no-authority"], 1, true), "with the reason: " .. off.text)
        local pop = ns.showMenu(nil, other)
        local last = pop.items[#other]
        eq(last.off, true, "drawn greyed")
        eq(last._scripts.OnClick, nil, "not clickable")
        ns.closeMenus()
        -- The items before it are what the menu was without GF-055-A.
        local before = {}
        for _, it in ipairs(ns.GuildAdmin.menuItems(memberOf(ns, A))) do before[#before + 1] = it.text end
        local now = {}
        for i = 1, #mine - 1 do now[#now + 1] = mine[i].text end
        eq(table.concat(now, ","), table.concat(before, ","), "the same items in the same order before 龍火護符")
        -- The second menu.
        local sub = UI.amuletSubItems(memberOf(ns, A))
        ok(sub[1].header and sub[1].text:find("：還沒標", 1, true), "a header: the answer now: " .. sub[1].text)
        ok(find(sub, "amulet-undo").disabled, "復原 greyed: nothing to take back yet")
        eq(keys(sub), "amulet-y,amulet-n,amulet-c,amulet-undo", "有、沒有、清除、復原")
        eq(sub[2].text .. sub[3].text .. sub[4].text .. sub[5].text, "有沒有清除復原", "their words")
        eq(#UI.amuletSubItems(memberOf(ns, C)), 0, "nothing for someone else")
        local popup = UI.openAmuletMenu(memberOf(ns, A))
        ok(popup and popup:IsShown(), "the second menu opens")
        eq(popup.items[2]:GetText(), "有", "with the items")
        -- Marking goes the usual way (ATM) and can be taken back.
        wow.state.sent = {}
        find(sub, "amulet-y").fn()
        local st = ns.Attune.stateOf(A)
        eq(st.state .. "/" .. st.src, "have/mark", "marked 有")
        ok(st.self, "by myself")
        ok(UI.amuletSaid:find("標成「有」", 1, true), "said in the chat frame: " .. tostring(UI.amuletSaid))
        wow.advance(35)
        ok(sentWith("ATM") >= 1, "sent as ATM (no new group)")
        eq(sentWith("ATX"), 0, "nothing else")
        find(UI.amuletSubItems(memberOf(ns, A)), "amulet-undo").fn()
        eq(ns.Attune.stateOf(A).state, "unknown", "復原: back")
        ok(UI.amuletSaid:find("已復原", 1, true), "said so")
        ok(find(UI.amuletSubItems(memberOf(ns, A)), "amulet-undo").disabled, "復原 greyed again")
        UI.amuletUndo()
        eq(UI.amuletSaid, UI.AMULET_RESULT.none, "nothing more to take back")
        -- Asked for someone else anyway (an old menu): refused, nothing marked.
        eq(UI.amuletMark(memberOf(ns, C), "y"), "no-authority", "refused")
        eq(ns.Attune.stateOf(C).state, "unknown", "nothing marked")
        -- The right click itself is as before (the member menu).
        eq(UI.rowClick(rowOf(UI, A), "RightButton", nil, nil), "member-menu", "right click: the member menu")
    end))

    test("GF-055-A 4 the rank the guild master picked, or 審核幹部: 龍火護符 on others too; back to the default: gone", done(function()
        local ns = login()
        local UI = openPage(ns)
        ok(not find(UI.memberMenuItems(memberOf(ns, C)), "amulet"), "default: not on 丙")
        offer(ns, B, "ATS", ats(ns, 2, "會員"))
        ok(find(UI.memberMenuItems(memberOf(ns, C)), "amulet"), "會員以上: on 丙")
        ok(not find(UI.memberMenuItems(memberOf(ns, C)), "amuletrank"), "still no 誰可以標記別人 (not the guild master)")
        eq(UI.openAmuletRank(), nil, "and it does nothing for me")
        find(UI.amuletSubItems(memberOf(ns, C)), "amulet-y").fn()
        local st = ns.Attune.stateOf(C)
        eq(st.state .. "/" .. st.by, "have/" .. A, "my mark counts")
        offer(ns, B, "ATS", ats(ns, nil, nil), T0() + 5)
        ok(not find(UI.memberMenuItems(memberOf(ns, C)), "amulet"), "back to the default: gone")
        ok(find(UI.memberMenuItems(memberOf(ns, A)), "amulet"), "on myself still")
        -- 審核幹部 (the 臨時黑箱 list).
        local d = { epoch = T0(), leader = B, entries = { { a = A, enabled = true, epoch = T0() } } }
        offer(ns, B, "KO", assert(ns.Bank.encodeOfficers(d)))
        ns.Bank.invalidate()
        ok(find(UI.memberMenuItems(memberOf(ns, C)), "amulet"), "審核幹部: on 丙")
    end))

    test("GF-055-A 5 the guild master: both items last; the own toolkit answer wins (only 復原); 誰可以標記別人 opens the choice", done(function()
        local ns = login({ leader = true }) -- A guild master
        local UI = openPage(ns)
        local items = UI.memberMenuItems(memberOf(ns, C))
        eq(items[#items - 1].key .. "," .. items[#items].key, "amulet,amuletrank", "the two, last")
        eq(items[#items].text, "誰可以標記別人", "its words")
        offer(ns, C, "AT", "1;o=h") -- 丙's own toolkit
        local sub = UI.amuletSubItems(memberOf(ns, C))
        eq(keys(sub), "amulet-undo", "only 復原")
        eq(sub[2].text, UI.AMULET_AUTO, "and why")
        ok(sub[2].header, "as a line, not a button")
        eq(UI.amuletMark(memberOf(ns, C), "n"), "ok", "a mark is still kept (as the window would)")
        eq(ns.Attune.stateOf(C).src, "auto", "but the toolkit's answer wins")
        -- 誰可以標記別人 (GF-061-A): its choices as a second menu, no window.
        find(items, "amuletrank").fn()
        eq(ns.AttuneUI, nil, "no 龍火護符 window")
        local pop = ns.showMenu(nil, ns.AttuneRank.menuItems())
        local n = 0
        for _, it in ipairs(pop.items) do if it:IsShown() and not it.header then n = n + 1 end end
        eq(n, #ns.AttuneRank.options(), "its picks")
        ok(UI.openAmuletRank(), "again: opens")
        local pick
        for _, it in ipairs(ns.AttuneRank.menuItems()) do if it.key == "atrank-2" then pick = it end end
        pick.fn()
        eq(ns.AttuneRank.rule().floor, 2, "a pick works as in the window")
        eq(ns.AttuneRank.choose(nil), "ok", "and back")
        eq(ns.AttuneRank.rule().state, "default", "the default")
    end))

    test("GF-055-A 6 the menu fits its words; 說明 of the list at most two sentences; no new saved field", done(function()
        local ns = login({ leader = true })
        local UI = openPage(ns)
        local popup = ns.showMenu(nil, UI.memberMenuItems(memberOf(ns, C)))
        for _, b in ipairs(popup.items) do
            if b:IsShown() then ok(ns.labelWidth(b:GetText()) + 8 <= popup._w, "fits: " .. tostring(b:GetText())) end
        end
        local sub = ns.showMenu(nil, UI.amuletSubItems(memberOf(ns, C)))
        for _, b in ipairs(sub.items) do
            if b:IsShown() then ok(ns.labelWidth(b:GetText()) + 8 <= sub._w, "fits: " .. tostring(b:GetText())) end
        end
        local help = ns.Help.TEXT.roster_list[2]
        local _, n = help:gsub("。", "")
        ok(n <= 2, "two sentences at most: " .. n)
        ok(not help:find("淡的", 1, true), "no faded icon any more (GF-061-A)")
        ok(help:find("個人頁面", 1, true), "says where to share one's own")
        -- Only the roster: no field of its own.
        local before = {}
        for k in pairs(ns.db.attune) do before[#before + 1] = k end
        table.sort(before)
        UI.showRowTooltip(rowOf(UI, C), nil)
        UI.amuletSubItems(memberOf(ns, C))
        local after = {}
        for k in pairs(ns.db.attune) do after[#after + 1] = k end
        table.sort(after)
        eq(table.concat(after, ","), table.concat(before, ","), "showing does not save anything")
    end))
end
