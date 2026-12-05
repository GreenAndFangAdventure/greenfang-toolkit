-- GF-008-A (owner 2026-12-05: 「睡袋請建立聯盟版本說明」): the Alliance route.
-- An Alliance character gets the Alliance route (Westfall first, then the
-- Barrens), the Horde one is unchanged; the data is complete, its map points
-- are on real maps, its quest IDs follow the chain. Offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login(faction, questLog)
        local p = wow.defaultPlayer()
        if faction then p.faction = faction end
        wow.reset({ player = p })
        _G.C_QuestLog = nil
        local ns = wow.login(ADDON_DIR)
        ns.SleepingBag.resetSession()
        _G.C_QuestLog = questLog
        return ns
    end
    local function plain(t)
        return (tostring(t):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
    -- The glyph rule (GF-000-D, as in gf008e_tests.lua).
    local function badGlyphs(s)
        local bad, i = {}, 1
        while i <= #s do
            local b = s:byte(i)
            local len = b < 0x80 and 1 or b < 0xE0 and 2 or b < 0xF0 and 3 or 4
            local cp = len == 1 and b or (b % (2 ^ (7 - len)))
            for k = 2, len do cp = cp * 64 + (s:byte(i + k - 1) or 0x80) % 64 end
            local good = cp < 0x80 or (cp >= 0x4E00 and cp <= 0x9FFF) or (cp >= 0x3400 and cp <= 0x4DBF)
                or (cp >= 0x3000 and cp <= 0x303F) or (cp >= 0xFF00 and cp <= 0xFFEF) or cp == 0x25B2 or cp == 0x25BC
            if not good then bad[#bad + 1] = string.format("U+%04X", cp) end
            i = i + len
        end
        return table.concat(bad, " ")
    end
    -- The classic uiMapIDs the routes use, by the names the client gives them.
    local MAPS = { [1413] = "貧瘠之地", [1436] = "西部荒野", [1442] = "石爪山脈", [1432] = "洛克莫丹",
        [1424] = "希爾斯布萊德丘陵", [1417] = "阿拉希高地", [1434] = "荊棘谷" }

    test("GF-008-A an Alliance character gets the Alliance route; the Horde keeps its own", function()
        local ns = login("Alliance")
        local SB = ns.SleepingBag
        eq(SB.route(), ns.SleepingBagRoutes.Alliance, "the Alliance route")
        eq(SB.route().title, "舒適的睡袋（聯盟路線）", "its title")
        ok(ns.Framework.get("sleepingbag").available(), "睡袋指南 is there")
        ns.Framework.open("sleepingbag")
        SB.refresh()
        ok(SB.progressLine._text:find("舒適的睡袋（聯盟路線）", 1, true), "the title on the page")
        local text = plain(SB.richText(16))
        ok(text:find("【第 1／5 步】西部荒野", 1, true), "Westfall first")
        ok(text:find("位置：西部荒野（37, 50）", 1, true), "its place")
        ok(text:find("任務：接「...你找到的紙條」", 1, true), "its quest")
        ok(text:find("狀態：待實地驗證", 1, true), "marked not field-tested")
        ok(text:find("第 2、3 步在部落地盤", 1, true), "the route's note")
        SB.nextStep()
        text = plain(SB.richText(16))
        ok(text:find("【第 2／5 步】貧瘠之地", 1, true), "then the Barrens")
        ok(text:find("任務：交「...你找到的紙條」接「墊腳石」", 1, true), "turn in, take Stepping Stones")
        ok(text:find("貧瘠之地（63, 38）（大約：棘齒城的碼頭）", 1, true), "the approximate point says so")
        -- The Horde is unchanged.
        ns = login("Horde")
        eq(ns.SleepingBag.route(), ns.SleepingBagRoutes.Horde, "the Horde route")
        ok(ns.SleepingBag.pageText():find("【第 1／5 步】貧瘠之地", 1, true), "Horde starts in the Barrens")
        eq(ns.SleepingBagRoutes.Horde.title, "舒適的睡袋（部落路線）", "Horde title unchanged")
    end)

    test("GF-008-A the Alliance route's data is complete, unverified, and its points are on real maps", function()
        local ns = login("Alliance")
        local route = ns.SleepingBagRoutes.Alliance
        eq(route.faction, "Alliance", "faction")
        eq(route.minLevel, 14, "level")
        ok(route.reward and route.note and route.source, "reward, note, source")
        eq(#route.steps, 5, "five steps")
        eq(#ns.SleepingBagCheck(route), 0, "SleepingBagCheck: " .. table.concat(ns.SleepingBagCheck(route), "；"))
        local ids = {}
        for _, st in ipairs(route.steps) do ids[#ids + 1] = st.id end
        eq(table.concat(ids, ","), "westfall,barrens,stonetalon,loch-modan,thoradin-wall", "the order")
        eq(table.concat(route.questChain, ","), "79008,79192,79980,79974,79975,79976", "the chain")
        local inChain = {}
        for _, id in ipairs(route.questChain) do
            inChain[id] = true
            ok(type(route.questNames[id]) == "string" and route.questNames[id] ~= "", "a name for " .. id)
        end
        local count = { multi = 0, single = 0, approx = 0 }
        local KIND = { start = true, turnin = true, route = true }
        for i, st in ipairs(route.steps) do
            local tag = "step " .. i .. " "
            for _, f in ipairs({ "zone", "zoneEN", "action", "tip", "landmark", "rpgHint", "object", "objectEN" }) do
                ok(type(st[f]) == "string" and st[f] ~= "", tag .. f)
            end
            eq(MAPS[st.mapID], st.zone, tag .. "mapID is the zone's")
            eq(st.verified, false, tag .. "待實地驗證")
            ok(st.x and st.y, tag .. "x / y")
            ok(not st.action:find("\n") and #st.action < 240, tag .. "one line to do")
            ok(not st.tip:find("\n") and #st.tip < 160, tag .. "one short reminder")
            ok(type(st.doneWhen) == "table", tag .. "doneWhen")
            for _, list in pairs(st.doneWhen) do for _, id in ipairs(list) do ok(inChain[id], tag .. "doneWhen in the chain") end end
            ok(type(st.quests) == "table" and #st.quests >= 1, tag .. "quests")
            for _, q in ipairs(st.quests) do
                if q.give then ok(inChain[q.give], tag .. "give in the chain") end
                if q.take then ok(inChain[q.take], tag .. "take in the chain") end
            end
            for _, p in ipairs(st.points) do
                ok(type(p.x) == "number" and p.x > 0 and p.x < 100 and type(p.y) == "number" and p.y > 0 and p.y < 100, tag .. "on the map")
                ok(KIND[p.kind], tag .. "kind")
                ok(count[p.conf], tag .. "conf")
                count[p.conf] = count[p.conf] + 1
                ok(type(p.src) == "string" and p.src ~= "", tag .. "source")
                if p.conf == "approx" then ok(p.approx, tag .. "the landmark it sits on") end
                if p.mapID and p.mapID ~= st.mapID then eq(MAPS[p.mapID], p.zone, tag .. "other map named") end
                for _, w in ipairs(p.words or {}) do ok(st.action:find(w, 1, true), tag .. "link word in the action: " .. w) end
            end
            local all = {}
            for _, f in ipairs({ "zone", "action", "tip", "landmark", "rpgHint", "object" }) do all[#all + 1] = st[f] end
            for _, p in ipairs(st.points) do all[#all + 1] = p.label; all[#all + 1] = p.approx or "" end
            eq(badGlyphs(table.concat(all)), "", tag .. "glyphs the game font has")
        end
        eq(count.multi .. "/" .. count.single .. "/" .. count.approx, "6/2/1", "多來源一致 / 單一來源 / 大約")
        local names = {}
        for _, n in pairs(route.questNames) do names[#names + 1] = n end
        eq(badGlyphs(table.concat(names) .. route.title .. route.note .. route.source), "", "route texts' glyphs")
    end)

    test("GF-008-A the quest log tells the Alliance step; the Horde's first quest does not count", function()
        local done, on = {}, {}
        local log = {
            IsQuestFlaggedCompleted = function(id) return done[id] == true end,
            IsOnQuest = function(id) return on[id] == true end,
        }
        local ns = login("Alliance", log)
        local SB = ns.SleepingBag
        eq(SB.detect().any, false, "nothing yet")
        done[79007] = true
        eq(SB.detect().any, false, "the Horde's 79007 is not this chain")
        done[79007] = nil
        on[79008] = true
        eq(SB.detect().step, 2, "79008 in the log: on the Barrens step")
        on[79008], done[79008], on[79192] = nil, true, true
        eq(SB.detect().step, 3, "79008 turned in: Stonetalon")
        done[79192], done[79980], on[79974] = true, true, true
        eq(SB.detect().step, 4, "the mound done: Loch Modan")
        done[79974], done[79975], done[79976] = true, true, true
        eq(SB.detect().step, 6, "finished")
    end)
end
