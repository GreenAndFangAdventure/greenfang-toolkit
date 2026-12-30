-- GF-053-B: 冒險指南's 龍火護符 page (owner 2026-12-27). One page with the own
-- faction's whole chain, each step marked from the own quest log (完成 /
-- 進行中 / 已過), names from the client first, 你已經有了 from Attune's own
-- read, a 任務怎麼做 button on the 龍火護符 window. Offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local AMULET = 16309
    local game
    local function questLog()
        return {
            IsQuestFlaggedCompleted = function(id)
                if game.logError then error("boom") end
                return game.done[id] == true
            end,
            IsOnQuest = function(id)
                if game.logError then error("boom") end
                return game.active[id] == true
            end,
            GetTitleForQuestID = function(id) return game.titles[id] end,
            RequestLoadQuestByID = function(id) game.asked[#game.asked + 1] = id end,
        }
    end
    local function install()
        _G.C_QuestLog = (not game.noLog) and questLog() or nil
        _G.C_Item = {
            GetItemCount = function(id, bank)
                if id ~= AMULET then return 0 end
                return (game.bags or 0) + (bank and (game.bank or 0) or 0)
            end,
            RequestLoadItemDataByID = function() end,
        }
    end
    local function clear() _G.C_QuestLog, _G.C_Item = nil, nil end
    local function done(fn) return function() local okRun, err = pcall(fn); clear(); if not okRun then error(err, 0) end end end

    -- opts: faction ("Horde" / "Alliance" / ""), done, active, titles, noLog, logError, bags, bank
    local function login(opts)
        opts = opts or {}
        game = { done = opts.done or {}, active = opts.active or {}, titles = opts.titles or {}, asked = {},
            noLog = opts.noLog, logError = opts.logError, bags = opts.bags, bank = opts.bank }
        local p = wow.defaultPlayer()
        if opts.faction ~= nil then p.faction = opts.faction end
        wow.reset({ player = p })
        clear()
        local ns = wow.login(ADDON_DIR)
        install()
        ns.AttuneGuide.resetSession()
        return ns
    end
    local function plain(t) return (tostring(t):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function lineOf(text, start)
        for l in (text .. "\n"):gmatch("(.-)\n") do if l:sub(1, #start) == start then return l end end
        return nil
    end
    local function states(ns)
        local p, out = ns.AttuneGuide.progress(), {}
        for i, s in ipairs(p.steps) do out[i] = s.state end
        return table.concat(out, ","), p
    end
    local function routeIDs(ns, faction)
        local out = {}
        for _, st in ipairs(ns.AttuneGuide.route(faction).steps) do
            for _, q in ipairs(st.quests) do out[#out + 1] = q.id end
        end
        return out
    end

    test("GF-053-B data: every step has a place, a map, words and checked IDs; no ID twice", done(function()
        local ns = login()
        local AG = ns.AttuneGuide
        for _, f in ipairs({ "Horde", "Alliance" }) do
            local r = AG.route(f)
            ok(r, f .. " route")
            eq(r.faction, f, "its faction")
            local seen = {}
            for i, st in ipairs(r.steps) do
                ok(type(st.where) == "string" and st.where ~= "", f .. " step " .. i .. " where")
                ok(type(st.zone) == "string" and type(st.mapID) == "number", f .. " step " .. i .. " map")
                ok(type(st.text) == "string" and st.text ~= "", f .. " step " .. i .. " text")
                ok(#st.text <= 3 * 70, f .. " step " .. i .. " one short sentence")
                ok(#st.quests >= 1, f .. " step " .. i .. " has a quest")
                for _, q in ipairs(st.quests) do
                    ok(not seen[q.id], f .. " quest " .. q.id .. " once")
                    seen[q.id] = true
                    ok(q.name and q.name ~= "", "fallback name " .. q.id)
                    ok(q.checked == true and q.src, "checked with a source " .. q.id)
                end
                for _, p in ipairs(st.points or {}) do
                    eq(p.conf, "multi", f .. " step " .. i .. ": only pins two guides agree on")
                    ok(p.x > 0 and p.x < 100 and p.y > 0 and p.y < 100, "inside the map")
                end
            end
        end
        eq(#AG.route("Horde").steps, 15, "Horde: 15 steps (four tests)")
        eq(#AG.route("Alliance").steps, 11, "Alliance: 11 steps")
        -- The chains end where Attune reads the last quest.
        local hs, as = AG.route("Horde").steps, AG.route("Alliance").steps
        eq(hs[#hs].quests[1].id, ns.Attune.GATES[1].quests.Horde, "Horde ends at Attune's quest")
        eq(as[#as].quests[1].id, ns.Attune.GATES[1].quests.Alliance, "Alliance ends at Attune's quest")
        local a, h = {}, {}
        for _, id in ipairs(routeIDs(ns, "Alliance")) do a[id] = true end
        for _, id in ipairs(routeIDs(ns, "Horde")) do h[id] = true end
        for id in pairs(a) do ok(not h[id], "no ID in both chains " .. id) end
    end))

    test("GF-053-B the page shows only the own faction's route", done(function()
        local ns = login({ faction = "Horde" })
        local t = ns.AttuneGuide.pageText()
        ok(t:find("龍火護符（部落）", 1, true) and t:find("鮮血與雷霆", 1, true), "Horde chain")
        ok(not t:find("真正的大師", 1, true), "no Alliance quest")
        ns = login({ faction = "Alliance" })
        t = ns.AttuneGuide.pageText()
        ok(t:find("龍火護符（聯盟）", 1, true) and t:find("真正的大師", 1, true), "Alliance chain")
        ok(not t:find("鮮血與雷霆", 1, true), "no Horde quest")
        ok(t:find(ns.AttuneGuide.HEAD, 1, true), "the head: every character, in the bags")
    end))

    test("GF-053-B faction not known yet: says so, no route guessed", done(function()
        local ns = login({ faction = "" })
        local AG = ns.AttuneGuide
        local r, why = AG.route()
        eq(r, nil, "no route"); eq(why, "faction", "because of the faction")
        local t = AG.pageText()
        ok(t:find(AG.NO_FACTION, 1, true), "said")
        ok(not t:find("鮮血與雷霆", 1, true) and not t:find("真正的大師", 1, true), "no steps")
        eq(AG.diagText(), "陣營還讀不到", "diag")
        ns.Framework.open(AG.ID)
        ok(plain(AG.bodyText:GetText()):find(AG.NO_FACTION, 1, true), "the page draws")
        eq(AG.showCurrentMap(), false, "no map")
    end))

    test("GF-053-B no quest log API, or it errors: nothing is marked", done(function()
        local ns = login({ noLog = true })
        local AG = ns.AttuneGuide
        local p = AG.progress()
        eq(p.ok, false, "not readable")
        local t = AG.pageText()
        ok(t:find(AG.NO_LOG, 1, true), "said")
        ok(not t:find("【完成】", 1, true) and not t:find("【進行中】", 1, true) and not t:find("【已過】", 1, true), "no tags")
        ok(AG.diagText():find("任務紀錄：讀不到", 1, true), "diag")
        ns = login({ logError = true, done = { [4903] = true } })
        AG = ns.AttuneGuide
        local s = states(ns)
        ok(not s:find("done") and not s:find("active") and not s:find("passed"), "an error marks nothing: " .. s)
        ok(not AG.pageText():find("【", 1, true) or not AG.pageText():find("【完成】", 1, true), "no 完成")
    end))

    test("GF-053-B no record yet: nothing marked, one line says so", done(function()
        local ns = login()
        local s, p = states(ns)
        eq(p.ok, true, "readable"); eq(p.any, false, "nothing")
        ok(not s:find("done") and not s:find("passed"), s)
        ok(ns.AttuneGuide.pageText():find(ns.AttuneGuide.NO_RECORD, 1, true), "said")
        eq(ns.AttuneGuide.currentIndex(), 1, "points at step 1")
    end))

    test("GF-053-B progress: done, active, and earlier steps 已過 (never 完成)", done(function()
        -- Horde: 4903 done, 4974 in the log; 98325 and 4941 have no record.
        local ns = login({ done = { [4903] = true }, active = { [4974] = true } })
        local AG = ns.AttuneGuide
        local s = states(ns)
        eq(s, "passed,done,passed,active,todo,todo,todo,todo,todo,todo,todo,todo,todo,todo,todo", "states")
        local t = AG.pageText()
        ok(lineOf(t, "1. "):find("【已過】", 1, true), "step 1 已過")
        ok(lineOf(t, "2. "):find("【完成】", 1, true), "step 2 完成")
        ok(lineOf(t, "3. "):find("【已過】", 1, true) and not lineOf(t, "3. "):find("【完成】", 1, true), "step 3 not 完成")
        ok(lineOf(t, "4. "):find("【進行中】", 1, true), "step 4 進行中")
        ok(not lineOf(t, "5. "):find("【", 1, true), "step 5 no tag")
        ok(t:find(AG.LEGEND, 1, true), "the legend says what 已過 means")
        eq(AG.currentIndex(), 4, "current: the active step")
        ok(AG.diagText():find("1已過 2完成 3已過 4進行中 5未做", 1, true), "diag per step: " .. AG.diagText())
        ok(not AG.diagText():find("測試甲", 1, true), "no names in diag")
    end))

    test("GF-053-B the four 顱骨的試煉 are parallel: each its own, none makes another 已過", done(function()
        local ns = login({ done = { [6570] = true, [6583] = true }, active = { [6585] = true } })
        local s = states(ns)
        -- 1-8 已過 (6570 done is step 9), 9 done, 10 todo, 11 done, 12 todo, 13 active, 14-15 todo
        eq(s, "passed,passed,passed,passed,passed,passed,passed,passed,done,todo,done,todo,active,todo,todo", "states")
        -- After the four: 6601 done makes every test 已過 where not done.
        ns = login({ done = { [6582] = true, [6601] = true } })
        s = states(ns)
        eq(s, "passed,passed,passed,passed,passed,passed,passed,passed,passed,done,passed,passed,passed,done,todo", "after the tests")
        eq(ns.AttuneGuide.currentIndex(), 15, "current: the last step")
    end))

    test("GF-053-B 真正的大師: six quests, one step, counted in parts; the same name once", done(function()
        local ns = login({ faction = "Alliance", done = { [4182] = true, [4183] = true, [4184] = true }, active = { [4185] = true } })
        local AG = ns.AttuneGuide
        local _, p = states(ns)
        eq(p.steps[2].state, "active", "in the log")
        eq(p.steps[2].partsDone, 2, "two of six done"); eq(p.steps[2].parts, 6, "six")
        local l = lineOf(AG.pageText(), "2. ")
        ok(l:find("已做 2／6 段", 1, true), l)
        local _, n = l:gsub("真正的大師", "")
        eq(n, 1, "the name once")
        -- Five of six, none in the log: not done, todo with parts.
        ns = login({ faction = "Alliance", done = { [4183] = true, [4184] = true, [4185] = true, [4186] = true, [4223] = true } })
        _, p = states(ns)
        eq(p.steps[2].state, "todo", "not done until the sixth")
        eq(p.steps[1].state, "passed", "but step 1 is behind")
        ns = login({ faction = "Alliance", done = { [4183] = true, [4184] = true, [4185] = true, [4186] = true, [4223] = true, [4224] = true } })
        _, p = states(ns)
        eq(p.steps[2].state, "done", "all six: done")
        ok(not lineOf(ns.AttuneGuide.pageText(), "2. "):find("段", 1, true), "no parts when done")
    end))

    test("GF-053-B 盛大的假面舞會 under two IDs: either one counts", done(function()
        for _, id in ipairs({ 6403, 99435 }) do
            local ns = login({ faction = "Alliance", done = { [id] = true } })
            local _, p = states(ns)
            eq(p.steps[9].state, "done", "done by " .. id)
            ok(not lineOf(ns.AttuneGuide.pageText(), "9. "):find("段", 1, true), "no parts")
            eq(p.steps[8].state, "passed", "the step before is behind")
        end
    end))

    test("GF-053-B names: the game's title first, asked once, the data's until it arrives", done(function()
        local ns = login({ titles = { [4903] = "遊戲的督軍命令" } })
        local AG = ns.AttuneGuide
        ns.Framework.open(AG.ID)
        local t = plain(AG.bodyText:GetText())
        ok(lineOf(t, "2. "):find("遊戲的督軍命令", 1, true), "the game's title")
        ok(lineOf(t, "1. "):find("鮮血與雷霆", 1, true), "no title: the data's name")
        local asked = #game.asked
        ok(asked >= 14, "the others asked to load: " .. asked)
        AG.refresh(); AG.refresh()
        eq(#game.asked, asked, "asked once a session, no polling")
        -- The name arrives: the event redraws the open page.
        game.titles[98325] = "遊戲的鮮血"
        wow.fire("QUEST_DATA_LOAD_RESULT", 98325, true)
        ok(lineOf(plain(AG.bodyText:GetText()), "1. "):find("遊戲的鮮血", 1, true), "redrawn with the name")
        local before = AG.stats.redraws
        wow.fire("QUEST_DATA_LOAD_RESULT", 12345, true)
        eq(AG.stats.redraws, before, "another quest's data does not redraw")
    end))

    test("GF-053-B the quest log changes: an open page redraws; a closed one does not", done(function()
        local ns = login()
        local AG = ns.AttuneGuide
        ns.Framework.open(AG.ID)
        ok(not plain(AG.bodyText:GetText()):find("【完成】", 1, true), "nothing yet")
        wow.fire("QUEST_TURNED_IN", 98325, 0, 0)
        ok(lineOf(plain(AG.bodyText:GetText()), "1. "):find("【完成】", 1, true), "turned in this session counts at once")
        ns.Framework.toggle()
        local before = AG.stats.redraws
        wow.fire("QUEST_ACCEPTED", 4903)
        eq(AG.stats.redraws, before, "closed: not drawn")
    end))

    test("GF-053-B the amulet: 你已經有了; in the bank says to take it out; quest only", done(function()
        local ns = login({ bags = 1 })
        local t = ns.AttuneGuide.pageText()
        ok(lineOf(t, ns.AttuneGuide.HAVE), "you have it")
        ns = login({ bank = 1 })
        ok(ns.AttuneGuide.pageText():find(ns.AttuneGuide.HAVE_BANK, 1, true), "in the bank")
        ns = login({ done = { [6602] = true } })
        ok(ns.AttuneGuide.pageText():find(ns.AttuneGuide.QUEST_ONLY, 1, true), "quest done, no amulet")
        ns = login()
        local t2 = ns.AttuneGuide.pageText()
        ok(not t2:find(ns.AttuneGuide.HAVE, 1, true) and not t2:find(ns.AttuneGuide.QUEST_ONLY, 1, true), "nothing to say")
        _G.C_Item = nil
        ok(not ns.AttuneGuide.pageText():find(ns.AttuneGuide.HAVE, 1, true), "no item API: not said")
    end))

    test("GF-053-B (GF-061-A) the 龍火護符 window is gone: the roster has no 任務怎麼做; 冒險指南 still opens the page", done(function()
        local ns = login()
        eq(ns.AttuneUI, nil, "no window")
        ns.Framework.open("roster")
        ns.UI.refresh(true)
        local found = false
        for _, f in ipairs(wow.state.frames or {}) do
            if f.GetText and f:GetText() == "任務怎麼做" and f:IsShown() then found = true end
        end
        ok(not found, "no 任務怎麼做 button on the roster")
        ns.Framework.open(ns.AttuneGuide.ID)
        eq(ns.Framework.current(), ns.AttuneGuide.ID, "the page is open")
        ok(ns.Framework.isShown(), "the window is shown")
        eq(ns.Framework.entryOf(ns.Framework.get(ns.AttuneGuide.ID)), "handbook", "under 冒險指南")
        local names = {}
        for _, d in ipairs(ns.Framework.pagesOf("handbook")) do names[#names + 1] = ns.Framework.pageTitle(d) end
        ok(table.concat(names, ","):find("龍火護符", 1, true), "a sub-tab: " .. table.concat(names, ","))
    end))

    test("GF-053-B map: a link opens the zone; combat says why and dims the button", done(function()
        local ns = login()
        local AG = ns.AttuneGuide
        ns.Framework.open(AG.ID)
        local rich = AG.bodyText:GetText()
        ok(rich:find("|Hgfat:1|h", 1, true), "step 1's place is a link")
        eq(AG.parseLink("gfat:6"), 6, "parsed")
        local Map = ns.SleepingBagMap
        local shown
        local real = Map.show
        Map.show = function(step, i) shown = { step = step, i = i }; return "map" end
        eq(AG.openLink("gfat:6"), "map", "opened")
        eq(shown.step.zone, "淒涼之地", "step 6's zone")
        eq(shown.step.points, nil, "Rexxar walks: no pin")
        AG.openLink("gfat:1")
        eq(shown.step.points[1].label, "督軍高圖斯", "a pin two guides agree on")
        ok(shown.step.pinTitle:find("龍火護符", 1, true), "the pin names this page")
        Map.show = real
        wow.enterCombat()
        local r, why = AG.showMap(1)
        eq(r, false, "not in combat"); eq(why, "combat", "why")
        ok(table.concat(wow.printed(), "\n"):find("戰鬥中不能打開地圖", 1, true), "said")
        AG.refresh()
        ok(not AG.mapButton:IsEnabled(), "button dim in combat")
        ok(plain(AG.bodyText:GetText()):find("鮮血與雷霆", 1, true), "the page still draws in combat")
        wow.leaveCombat()
    end))

    test("GF-053-B read only: no new share group, nothing sent, nothing new saved", done(function()
        local ns = login({ done = { [4903] = true } })
        local AG = ns.AttuneGuide
        local sent = #wow.state.sent
        ns.Framework.open(AG.ID)
        AG.refresh()
        wow.fire("QUEST_TURNED_IN", 4941, 0, 0)
        eq(#wow.state.sent, sent, "nothing sent")
        eq(ns.Framework.moduleSettings(AG.ID).characters, nil, "no per-character state")
        AG.setTextSize(24)
        eq(ns.Framework.moduleSettings("sleepingbag").textSize, 24, "the sleeping bag guide's size")
        eq(AG.textSize(), 24, "read back")
        eq(ns.SleepingBag.textSize(), 24, "one value for both")
    end))
end
