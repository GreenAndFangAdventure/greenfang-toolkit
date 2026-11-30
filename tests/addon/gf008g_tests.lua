-- GF-008-G (owner 2026-11-30: 「睡袋任務我發現有一些細節不說清楚不容易處理，比如每個
-- 階段的任務名稱，特別要注意的地方」「但我希望文字要精簡不煩瑣」): every step has one
-- 任務 line (交「…」接「…」, per place on a step with two); names from the
-- client's C_QuestLog.GetTitleForQuestID when it has them, else the route's
-- table; never an error or an empty name. Offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login(questLog)
        wow.reset()
        _G.C_QuestLog = nil
        local ns = wow.login(ADDON_DIR)
        ns.SleepingBag.resetSession()
        _G.C_QuestLog = questLog
        ns.Framework.open("sleepingbag")
        ns.SleepingBag.refresh()
        return ns
    end
    local function plain(t)
        return (tostring(t):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
    local function lineOf(text, label)
        for l in (text .. "\n"):gmatch("(.-)\n") do
            if l:sub(1, #label) == label then return l end
        end
        return nil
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

    local EXPECT = {
        "接「...你找到的紙條」",
        "交「...你找到的紙條」接「墊腳石」",
        "雜物交「墊腳石」接「匆匆忙忙」；土堆交「匆匆忙忙」接「濕身秀」",
        "交「濕身秀」接「鷹之拳」",
        "包包交「鷹之拳」接「必是此地」；背包交「必是此地」拿睡袋",
    }

    test("GF-008-G every step has one 任務 line (no client names: the route's table), on the page and in the plain text", function()
        local ns = login(nil)
        local SB = ns.SleepingBag
        local route = SB.route()
        eq(#route.steps, 5, "still five steps")
        for i = 1, #route.steps do
            SB.jumpTo(i)
            local page = plain(SB.richText(20))
            eq(lineOf(page, "任務："), "任務：" .. EXPECT[i], "step " .. i .. ": the page")
            eq(lineOf(SB.pageText(), "任務："), "任務：" .. EXPECT[i], "step " .. i .. ": the plain text")
            ok(page:find("位置：", 1, true) < page:find("任務：", 1, true), "step " .. i .. ": under 位置")
            ok(page:find("任務：", 1, true) < page:find("要做的事：", 1, true), "step " .. i .. ": above 要做的事")
            eq(badGlyphs(SB.pageText()), "", "step " .. i .. ": glyphs the game font has")
            ok(not lineOf(page, "任務："):find("[A-Za-z][A-Za-z][A-Za-z]"), "step " .. i .. ": no English")
        end
        _G.C_QuestLog = nil
    end)

    test("GF-008-G the client's quest titles win; asked to load once when it has none", function()
        local asked = {}
        local ns = login({
            GetTitleForQuestID = function(id) return id ~= 79192 and ("用戶端" .. id) or nil end,
            RequestLoadQuestByID = function(id) asked[#asked + 1] = id end,
        })
        local SB = ns.SleepingBag
        asked = {}
        SB.jumpTo(2)
        eq(lineOf(SB.pageText(), "任務："), "任務：交「用戶端79007」接「墊腳石」", "client title; no title -> the table")
        SB.refresh()
        SB.pageText()
        eq(#asked <= 1 and (asked[1] == nil or asked[1] == 79192), true, "the missing one asked for at most once: " .. table.concat(asked, ","))
        SB.resetSession()
        asked = {}
        SB.pageText()
        SB.pageText()
        eq(table.concat(asked, ","), "79192", "once per session, not on every draw")
        SB.jumpTo(3)
        eq(lineOf(plain(SB.richText(20)), "任務："), "任務：雜物交「墊腳石」接「用戶端79980」；土堆交「用戶端79980」接「用戶端79974」", "step 3")
        _G.C_QuestLog = nil
    end)

    test("GF-008-G no client title: errors, empty or odd answers fall back to the table; never empty", function()
        local cases = {
            { GetTitleForQuestID = function() error("boom") end },
            { GetTitleForQuestID = function() return "" end },
            { GetTitleForQuestID = function() return 42 end },
            { GetTitleForQuestID = function() return nil end, RequestLoadQuestByID = function() error("boom") end },
            { IsQuestFlaggedCompleted = function() return false end }, -- no GetTitleForQuestID at all
            "C_QuestLog is not a table",
        }
        for n, q in ipairs(cases) do
            local ns = login(q)
            local SB = ns.SleepingBag
            for i = 1, 5 do
                SB.jumpTo(i)
                eq(lineOf(SB.pageText(), "任務："), "任務：" .. EXPECT[i], "case " .. n .. ", step " .. i)
            end
            _G.C_QuestLog = nil
        end
        local ns = login(nil)
        eq(ns.SleepingBag.questName(12345), "任務 12345", "an ID with no name anywhere: 任務 <ID>")
        eq(ns.SleepingBag.questLine({ id = "x" }), nil, "a step listing no quests: no line")
    end)

    test("GF-008-G data: quests follow the chain, the must-have warnings are there, the item's zhTW name, check passes", function()
        local ns = login(nil)
        local route = ns.SleepingBagRoutes.Horde
        eq(#ns.SleepingBagCheck(route), 0, "SleepingBagCheck: no problems")
        local chain = {}
        for _, id in ipairs(route.questChain) do chain[id] = true end
        for i, st in ipairs(route.steps) do
            ok(type(st.quests) == "table" and #st.quests >= 1, "step " .. i .. ": quests")
            for _, e in ipairs(st.quests) do
                for _, id in ipairs({ e.give, e.take }) do
                    ok(chain[id], "step " .. i .. ": " .. id .. " is in the chain")
                    ok(type(route.questNames[id]) == "string" and route.questNames[id] ~= "", "step " .. i .. ": " .. id .. " has a name")
                end
                if #st.quests > 1 then ok(e.at and e.at ~= "", "step " .. i .. ": each place named") end
            end
            ok(st.tip and not st.tip:find("\n") and #st.tip < 160, "step " .. i .. ": one short 提醒")
        end
        local s = route.steps
        ok(s[1].tip:find("爐石", 1, true) and s[1].tip:find("奧格瑪", 1, true) and s[1].tip:find("30 級", 1, true), "before setting out: hearth in Orgrimmar, level 30")
        ok(s[4].tip:find("窄平台", 1, true) and s[4].tip:find("不是壩底", 1, true), "step 4: the narrow ledge, not the dam's foot")
        ok(s[5].tip:find("只點包包拿不到睡袋", 1, true) and s[5].tip:find("背包", 1, true), "step 5: the satchel under the bag")
        eq(route.reward, "舒適的睡袋", "the item's zhTW name")
        eq(route.id, "cozy-sleeping-bag-horde", "the route's key unchanged")
        eq(table.concat(route.fromLayout1, ","), "1,2,2,3,3,3,4,4,5,6", "nine-step saves still moved over")
    end)
end
