-- GF-072-A (D-041 and its 補充): 介面第一批. 確定 left, 取消 right, a 取消
-- on the forms that had none; one 「從名冊選人」 (search, class colours, role
-- icons) in the four places; role icons and class colours in the 重要道具 and
-- 團本意願 lists; each raid its own art; the 適合我 empty line; 副本 for 地城
-- in the forms; three small bugs. Offline only; not checked in the Forever
-- client. Made-up names.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login(opts)
        wow.reset(opts or {})
        local ns = wow.login(ADDON_DIR)
        ns.Adventure.resetSession()
        return ns
    end
    local function x(b)
        local p = b._points and b._points[#b._points]
        if not p then return nil end
        -- BOTTOMRIGHT, parent, BOTTOMRIGHT, x, y  or  RIGHT, other, LEFT, x, y
        return p[4], p[2], p[1]
    end
    -- Stub roles: guid -> { main, can }.
    local function roles(ns, by)
        ns.Profile.roles = function(guid)
            local r = by[guid]
            if not r then return { can = {}, state = "unknown" } end
            return { main = r[1], can = r[2] or {}, state = "shared" }
        end
    end
    local function plain(s) return (tostring(s or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

    test("GF-072-A 1 Widgets.confirm: 確定 left, 取消 right; 取消, X and ESC all mean 取消", function()
        local ns = login()
        local yes, no = 0, 0
        local f = ns.Widgets.confirm("刪除這個？", function() yes = yes + 1 end, function() no = no + 1 end)
        local xy, xn = x(f.yes), x(f.no)
        ok(xy < xn, "確定 left of 取消: " .. tostring(xy) .. " < " .. tostring(xn))
        eq(xn, -20, "取消 at the right edge")
        wow.click(f.no)
        eq(no, 1, "取消"); eq(yes, 0, "nothing done")
        ns.Widgets.confirm("刪除這個？", function() yes = yes + 1 end, function() no = no + 1 end)
        wow.pressEscape()
        ok(not f:IsShown(), "ESC closes it"); eq(no, 2, "ESC = 取消"); eq(yes, 0, "still nothing")
        ns.Widgets.confirm("刪除這個？", function() yes = yes + 1 end)
        wow.click(f.yes)
        eq(yes, 1, "確定 runs it")
    end)

    test("GF-072-A 2 the hand-made two-button boxes: the main button left, 取消 right; 取消 on the forms that had none", function()
        local ns = login()
        -- 冒險單: 取消 at the right end of the last row, 開單 left of it.
        local A = ns.AdventureUI
        A.openTicket()
        local tf = A.ticketForm()
        ok(tf.cancel and tf.cancel:IsShown(), "冒險單 has 取消")
        ok(x(tf.go) < x(tf.cancel), "開單 left of 取消")
        wow.click(tf.cancel)
        ok(not tf:IsShown(), "取消 closes the form (as the X)")
        -- 職工單.
        A.openWorker()
        local wf = _G[A.WORKER_NAME]
        ok(wf.cancel, "職工單 has 取消")
        local _, anchor, point = x(wf.save)
        eq(point, "RIGHT", "登記 sits left of 取消"); ok(anchor == wf.cancel, "anchored to 取消")
        wow.click(wf.cancel)
        ok(not wf:IsShown(), "取消 closes it")
        -- 申領 (BankUI) and 刊登 (SupplyUI) keep 取消 now on the right.
        local src = {}
        for _, file in ipairs({ "BankUI.lua", "SupplyUI.lua", "UI.lua", "OrdersUI.lua", "GuildBankUI.lua" }) do
            local h = io.open(ADDON_DIR .. "/" .. file, "r"); src[file] = h:read("*a"); h:close()
        end
        ok(src["BankUI.lua"]:find('f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)', 1, true), "申領: 取消 at the right")
        ok(src["BankUI.lua"]:find('f.no:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)', 1, true), "拒絕原因: 取消 at the right")
        ok(src["SupplyUI.lua"]:find('f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 16)', 1, true), "刊登: 取消 at the right")
        ok(src["SupplyUI.lua"]:find('f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)', 1, true), "備註: 取消 at the right")
        ok(src["UI.lua"]:find('f.save:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)', 1, true), "公會資訊: 儲存 left of 取消")
        local _, n = src["OrdersUI.lua"]:gsub('f.cancel = UI.textButton%(f, "取消"', "")
        eq(n, 3, "匯入碼, 下單, 工錢: a 取消 each")
        ok(src["GuildBankUI.lua"]:find('ex.cancel = T().button(f, "取消"', 1, true), "收支匯出: 取消")
    end)

    test("GF-072-A 3 no confirm runs unasked: RaidUI / RaidPlanUI without the game's box ask with our own", function()
        local ns = login()
        StaticPopup_Show = nil
        local P, PUI = ns.RaidPlan, ns.RaidPlanUI
        ns.handleSlash("raid")
        wow.advance(1)
        local plan = PUI.plan()
        ok(plan, "a plan")
        eq(PUI.pressDelete(), "asked", "asked, not done")
        ok(P.get(plan.id), "not deleted yet")
        local f = ns.Widgets.confirmFrame()
        ok(f and f:IsShown(), "our own confirm box")
        wow.click(f.no)
        ok(P.get(plan.id), "取消: still there")
        PUI.pressDelete(); wow.click(f.yes)
        eq(P.get(plan.id), nil, "確定: deleted")
        -- RaidUI's wrapper: the same (read in the file: no run() before asking).
        local h = io.open(ADDON_DIR .. "/RaidUI.lua", "r"); local s = h:read("*a"); h:close()
        local body = s:match("local function confirm%(textToAsk, run%)(.-)\nend")
        ok(body and body:find("ns.Widgets.confirm(textToAsk, run)", 1, true) and not body:find("\n    run()", 1, true), "RaidUI asks too")
    end)

    test("GF-072-A 4 the quest picker's 清除: a key that exists (no empty icon)", function()
        local ns = login()
        local h = io.open(ADDON_DIR .. "/AdventureUI.lua", "r"); local s = h:read("*a"); h:close()
        ok(not s:find('tex("cancel"', 1, true), "no tex(\"cancel\") left")
        ok(s:find('qpicker.clear = O.textButton(qpicker, tex("no", 18) .. " 清除"', 1, true), "清除 uses no")
        ok(ns.AdventureUI.GAME.no, "no is a key of UI.GAME")
        ok(ns.AdventureUI.tex("no", 18) ~= "", "and draws")
    end)

    test("GF-072-A 5 RosterPick: role icons (main bright, can fainter, words), nothing without data", function()
        local ns = login()
        local RP = ns.RosterPick
        roles(ns, { g1 = { "t", { t = true, h = true } }, g2 = { nil, { d = true } } })
        local list = RP.roleList("g1")
        eq(#list, 2, "main + one can"); eq(list[1].role, "t", "main first"); ok(list[1].main and not list[2].main, "flags")
        eq(#RP.roleList("nobody"), 0, "no data: nothing")
        eq(#RP.roleList(""), 0, "no guid: nothing")
        eq(RP.roleList("g1", "d")[1].role, "d", "a given main wins (團本意願: the counted role)")
        local f = RP.roleIcons(CreateFrame("Frame"), 16)
        f.set("g1")
        ok(f:IsShown() and f.icons[1]:IsShown() and f.icons[2]:IsShown() and not f.icons[3]:IsShown(), "two icons")
        eq(f.icons[1]._alpha, 1, "main at full strength"); eq(f.icons[2]._alpha, RP.DIM, "can fainter")
        f:GetScript("OnEnter")(f)
        local t = {}
        for _, l in ipairs(GameTooltip._lines or {}) do t[#t + 1] = tostring(l.text) end
        local text = table.concat(t, " ")
        ok(text:find("主要定位：坦", 1, true) and text:find("可支援：補", 1, true), "the words: " .. text)
        f.set("nobody")
        ok(not f:IsShown(), "no data: hidden, no error")
        -- Profile.roles throwing: still nothing, no error.
        ns.Profile.roles = function() error("boom") end
        eq(#RP.roleList("g1"), 0, "an error in Profile: nothing")
    end)

    test("GF-072-A 6 RosterPick.open: typing narrows, class colours, darker offline, a click picks and closes, ESC picks nothing", function()
        local ns = login()
        local RP = ns.RosterPick
        roles(ns, {})
        local picked
        local f = RP.open({ id = "GF072A_Pick", title = "測試", entries = function(q) return RP.rosterEntries(q) end,
            onPick = function(e) picked = e end })
        ok(f:IsShown(), "open")
        local p = f.panel
        local all = #p.list
        ok(all >= 3, "the roster: " .. all)
        -- Online first.
        local seenOff = false
        for _, e in ipairs(p.list) do
            if e.m.online == false then seenOff = true else ok(not seenOff, "online before offline") end
        end
        local r1 = p.rows[1]
        local cc = ns.Icons.classColor(p.list[1].m.classToken)
        eq(r1.name._color[1], cc[1], "class colour r"); eq(r1.name._color[2], cc[2], "class colour g")
        for i, e in ipairs(p.list) do
            if e.m.online == false and p.rows[i] then
                local c2 = ns.Icons.classColor(e.m.classToken)
                ok(math.abs(p.rows[i].name._color[1] - c2[1] * RP.OFFLINE_DIM) < 1e-6, "offline: darker")
            end
        end
        local name = ns.shortName(p.list[2].m.name)
        p.search:SetText(name); p.search:GetScript("OnTextChanged")(p.search)
        ok(#p.list >= 1 and #p.list < all, "typing narrows: " .. #p.list)
        wow.click(p.rows[1])
        ok(not f:IsShown(), "closed after a pick")
        eq(ns.shortName(picked.m.name), name, "the callback got that member")
        picked = nil
        RP.open({ id = "GF072A_Pick", entries = function(q) return RP.rosterEntries(q) end, onPick = function(e) picked = e end })
        eq(p.search:GetText(), "", "the search starts empty again")
        p.search:GetScript("OnEscapePressed")(p.search)
        ok(not f:IsShown() and picked == nil, "ESC: nothing picked")
    end)

    test("GF-072-A 7 the four places use the one picker, the same callbacks", function()
        local ns = login()
        -- 團本名單 加人 (RaidUI): a pick goes on to the role menu.
        local RUI = ns.RaidUI
        local got
        local old = RUI.roleMenu
        RUI.roleMenu = function(a, owner) got = a end
        local f = RUI.openPick("owner")
        ok(f and f:IsShown() and f.panel, "RaidUI: the shared picker")
        ok(#f.panel.list > 0, "members with the toolkit")
        for _, e in ipairs(f.panel.list) do ok(e.a, "each has an author (as before)") end
        local want = f.panel.list[1].a
        wow.click(f.panel.rows[1])
        eq(got, want, "roleMenu(author) as before")
        RUI.roleMenu = old
        -- 團隊規劃 從名冊加人 (RaidPlanUI): a pick comes into the plan.
        local P, PUI = ns.RaidPlan, ns.RaidPlanUI
        ns.handleSlash("raid"); wow.advance(1)
        eq(PUI.pressAddGuild(), "asked", "the picker")
        local pf = ns.RosterPick.window(PUI.PICK_NAME)
        ok(pf and pf:IsShown(), "RaidPlanUI: the shared picker")
        local m = pf.panel.list[1].m
        wow.click(pf.panel.rows[1])
        ok(PUI.note and PUI.note:find(ns.shortName(m.name), 1, true), "added: " .. tostring(PUI.note))
        -- 團本意願 加人 and 冒險單邀請: their own tests (GF-060-A, GF-021-B) click the same rows.
        ok(ns.RaidWishUI.pick, "RaidWishUI keeps UI.pick")
        local h = io.open(ADDON_DIR .. "/AdventureUI.lua", "r"); local s = h:read("*a"); h:close()
        ok(s:find("f.roster = ns.RosterPick.panel(f,", 1, true), "the invite window embeds the panel")
    end)

    test("GF-072-A 8 重要道具 list: a 定位 column, class colours; no data, no icons", function()
        local ns = login()
        local KI = ns.KeyItemsUI
        eq(KI.HEADS[1], "定位", "定位 first")
        KI.open()
        KI.opts.allLevels = true; KI.draw()
        local c = KI.c
        local first
        for _, r in ipairs(c.rows) do if r:IsShown() and r.entry then first = first or r end end
        ok(first, "a row")
        local me = first.entry.m
        roles(ns, { [me.guid] = { "h", { d = true } } })
        KI.draw()
        local rowMe, rowOther
        for _, r in ipairs(c.rows) do
            if r:IsShown() and r.entry then
                if r.entry.m.guid == me.guid then rowMe = r elseif not rowOther then rowOther = r end
            end
        end
        ok(rowMe and rowMe.roles, "my row with role icons")
        ok(rowMe.roles:IsShown() and rowMe.roles.icons[1]._alpha == 1 and rowMe.roles.icons[2]._alpha == ns.RosterPick.DIM, "主 bright, 可支援 fainter")
        if rowOther then ok(not rowOther.roles:IsShown(), "no data: no icons") end
        local cc = ns.Icons.classColor(rowMe.entry.m.classToken)
        local k = rowMe.entry.m.online == false and ns.RosterPick.OFFLINE_DIM or 1
        ok(math.abs(rowMe.name._color[1] - cc[1] * k) < 1e-6, "class colour (darker offline)")
    end)

    test("GF-072-A 9 三座團本 each its own art (loading screens, Onyxia's LFGIcon); instance not filled", function()
        local ns = login()
        local D, G = ns.AdventureData.byId, ns.GameIcons
        local LS = "Interface\\Glues\\LoadingScreens\\Expansion0\\Main\\"
        eq(D.barrow.art, 7963774, "地深獸穴 file ID"); eq(D.barrow.artPath, LS .. "loadscreen_thebarrowdeeps_7963774", "file name")
        eq(D.hyjal.art, 7963778, "海加爾 file ID"); eq(D.hyjal.artPath, LS .. "loadscreen_hyjalsummit_7963778", "file name")
        eq(D.onyxia.icon, "OnyxiaEncounter", "奧妮: its LFGIcon")
        eq(D.barrow.instance, nil, "no map ID yet"); eq(D.hyjal.instance, nil, "no map ID yet"); eq(D.onyxia.instance, 249, "249 kept")
        eq(G.ART.dungeon_barrow[1][1], 7963774, "art candidates: file ID first")
        eq(G.ART.dungeon_hyjal[2][1], LS .. "loadscreen_hyjalsummit_7963778", "then the name")
        eq(G.ART.dungeon_onyxia[1][1], "Interface\\LFGFrame\\LFGIcon-OnyxiaEncounter", "Onyxia: LFGIcon, then the fallbacks")
        ok(G.ART.dungeon_barrow[1][1] ~= G.ART.dungeon_hyjal[1][1], "not shared")
        eq(G.dungeonKey("barrow", true), "dungeon_barrow", "the picker: its own screen")
        eq(G.dungeonKey("onyxia", true), "dungeon_onyxia", "Onyxia in the picker")
    end)

    test("GF-072-A 10 the destination grid: an empty 適合我 says so; 全部 shows them", function()
        local p = wow.defaultPlayer(); p.level = 42
        local ns = login({ player = p })
        local A = ns.AdventureUI
        A.dungeonGrid(nil, function() end)
        local g = A.grid()
        g.tab, g.filter = "raid", "fit"; g.draw()
        eq(#g.shown, 0, "level 42: no raid fits")
        ok(g.empty:IsShown(), "the line shows")
        eq(g.empty:GetText(), A.GRID_EMPTY.raid, "its words")
        g.filter = "all"; g.draw()
        ok(#g.shown > 0 and not g.empty:IsShown(), "全部: the raids, no line")
        g.tab, g.filter = "dungeon", "fit"; g.draw()
        ok(#g.shown > 0 and not g.empty:IsShown(), "dungeons fit at 42: no line")
        eq(A.GRID_EMPTY.dungeon, "你的等級還沒有適合的地城，按「全部」可以看到全部", "the dungeon words")
    end)

    test("GF-072-A 11 副本 in the ticket and worker forms; the list's kind filter unchanged", function()
        local ns = login()
        local A = ns.AdventureUI
        A.openTicket()
        ok(plain(A.ticketForm().dest:GetText()):find("副本", 1, true), "冒險單: 副本")
        eq(A.WORKER_FIELDS[1], "副本", "職工單 field")
        A.openWorker()
        local wf = _G[A.WORKER_NAME]
        eq(wf.addDungeon:GetText(), "＋副本", "＋副本")
        local kinds = {}
        for _, it in ipairs(A.KIND_ITEMS) do kinds[#kinds + 1] = it.text end
        eq(table.concat(kinds, ","), "全部,地城,任務,團本", "the kind filter as before")
        -- The grid keeps its two tabs.
        eq(ns.AdventureData.CATEGORY_NAME.dungeon, "地城", "tab 地城"); eq(ns.AdventureData.CATEGORY_NAME.raid, "團本", "tab 團本")
    end)
end
