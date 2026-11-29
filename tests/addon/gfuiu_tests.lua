-- GF-UI-U: the 選擇任務 picker shows what is picked under each zone (owner
-- 0.16.24: 「職工單子選項有選時，母選項應該要可以看出來」): 「已選 2／5」 in green,
-- the 全選 box empty / a gold bar / ticked; a zone picked full ticks itself, one
-- taken out goes back to some; 日誌全部 the same for the whole log. The zone
-- rows lost the purple group mark (read as 「已選」); the quests keep it with a
-- tip. 全區 reads 全選 on the box. The picker has a 「說明」 button. Offline,
-- made-up quests.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        return ns
    end
    local ROWS = {
        { isHeader = true, title = "貧瘠之地" },
        { questID = 7001, title = "測試任務 甲", level = 20 },
        { questID = 7002, title = "測試任務 乙", level = 21 },
        { questID = 7003, title = "測試任務 精英", level = 22, suggestedGroup = 3 },
        { isHeader = true, title = "灰谷" },
        { questID = 7101, title = "測試任務 丙", level = 24 },
        { questID = 7102, title = "測試任務 丁", level = 25 },
    }
    local function questLog()
        C_QuestLog = { GetNumQuestLogEntries = function() return #ROWS, 0 end, GetInfo = function(i) return ROWS[i] end }
    end
    local function plain(s) return (tostring(s or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function zoneRow(qp, z) for _, r in ipairs(qp.zoneRows) do if r:IsShown() and r.zone == z then return r end end end
    local function check(qp, z) for _, b in ipairs(qp.wholes) do if b:IsShown() and b.zone == z then return b end end end
    local function questRow(qp, id) for _, r in ipairs(qp.rows) do if r:IsShown() and r.questId == id then return r end end end
    local function green(fs)
        local c, g = fs._color or fs._textColor, { 0.25, 1, 0.35 }
        if not c then return nil end
        return math.abs((c[1] or c.r or 0) - g[1]) < 0.01 and math.abs((c[2] or c.g or 0) - g[2]) < 0.01
    end
    local function run(fn)
        local okRun, err = pcall(fn)
        C_QuestLog = nil
        if not okRun then error(err, 0) end
    end

    test("GF-UI-U 1 a zone row: 「5」, then 「已選 2／5」 in green and a bar in 全選; full ticks itself; one out goes back", function()
        run(function()
            local ns = login(); questLog()
            local U = ns.AdventureUI
            U.openWorker()
            local qp = U.pickWorkerQuests(UIParent)
            local wd = U.workerDraft()
            local z = zoneRow(qp, "貧瘠之地")
            eq(z.count._text, "3", "nothing picked: the count alone")
            eq(z.state, "none", "none"); eq(check(qp, "貧瘠之地").state, "none", "an empty box")
            ok(not check(qp, "貧瘠之地").part:IsShown(), "no bar")
            eq(qp.all.label._text, "日誌全部 5", "日誌全部 5 (nothing picked)")
            -- Two of 貧瘠之地.
            wow.click(z)
            wow.click(questRow(qp, 7001)); wow.click(questRow(qp, 7002))
            ok(questRow(qp, 7001).selected and questRow(qp, 7002).selected, "both lit")
            local head
            for _, h in ipairs(qp.heads) do if h:IsShown() then head = h end end
            ok(plain(head._text):find("已選 2／3", 1, true), "the open zone's header says 已選 2／3: " .. plain(head._text))
            eq(check(qp, "貧瘠之地").state, "some", "its box: some")
            wow.click(qp.back)
            z = zoneRow(qp, "貧瘠之地")
            eq(z.count._text, "已選 2／3", "the zone row: 已選 2／3")
            eq(z.state, "some", "some")
            local w = check(qp, "貧瘠之地")
            ok(w.part:IsShown() and not w.selected, "the box: a bar, not ticked")
            ok(green(z.count), "the count in green")
            eq(zoneRow(qp, "灰谷").count._text, "2", "the other zone untouched")
            eq(qp.all.label._text, "日誌全部 已選 2／5", "日誌全部 says the total too")
            -- The third: the zone is full, its 全選 ticks itself.
            wow.click(zoneRow(qp, "貧瘠之地"))
            wow.click(questRow(qp, 7003))
            wow.click(qp.back)
            w = check(qp, "貧瘠之地")
            ok(w.selected and not w.part:IsShown(), "all three: 全選 ticked")
            eq(zoneRow(qp, "貧瘠之地").count._text, "已選 3／3", "已選 3／3")
            eq(table.concat(wd.zones, ","), "貧瘠之地", "kept as the whole zone")
            eq(#wd.quests, 0, "not also one by one")
            -- One taken out: back to some, the other two still picked.
            wow.click(zoneRow(qp, "貧瘠之地"))
            ok(questRow(qp, 7001).selected and questRow(qp, 7003).selected, "under 全選 every quest shows picked")
            wow.click(questRow(qp, 7002))
            ok(not questRow(qp, 7002).selected and questRow(qp, 7001).selected and questRow(qp, 7003).selected, "only that one out")
            wow.click(qp.back)
            eq(check(qp, "貧瘠之地").state, "some", "back to some")
            eq(zoneRow(qp, "貧瘠之地").count._text, "已選 2／3", "已選 2／3 again")
            eq(#(wd.zones or {}), 0, "the zone no longer whole")
            -- The form's row says the same.
            local f = _G[U.WORKER_NAME]
            ok(plain(f.quests:GetText()):find("測試任務 甲", 1, true), "the form names the quests: " .. plain(f.quests:GetText()))
            -- 全選 on: everything of the zone; off: nothing.
            wow.click(check(qp, "貧瘠之地"))
            eq(zoneRow(qp, "貧瘠之地").count._text, "已選 3／3", "全選 on: 3／3")
            ok(plain(f.quests:GetText()):find("貧瘠之地 全區", 1, true), "the form: the zone whole")
            wow.click(check(qp, "貧瘠之地"))
            eq(zoneRow(qp, "貧瘠之地").count._text, "3", "全選 off: nothing")
            eq(#wd.quests + #(wd.zones or {}), 0, "nothing left")
            qp:Hide()
        end)
    end)

    test("GF-UI-U 2 日誌全部: every zone full ticks it; one quest out leaves the rest picked", function()
        run(function()
            local ns = login(); questLog()
            local U = ns.AdventureUI
            U.openWorker()
            local qp = U.pickWorkerQuests(UIParent)
            local wd = U.workerDraft()
            wow.click(check(qp, "貧瘠之地"))
            ok(not wd.allQuests, "one zone: not yet")
            eq(qp.all.label._text, "日誌全部 已選 3／5", "3／5")
            wow.click(check(qp, "灰谷"))
            ok(wd.allQuests, "both zones full: 日誌全部 on")
            ok(qp.all.selected, "its button lit")
            eq(qp.all.label._text, "日誌全部 已選 5／5", "5／5")
            local f = _G[U.WORKER_NAME]
            ok(plain(f.quests:GetText()):find("日誌全部 5", 1, true), "the form: 日誌全部 5: " .. plain(f.quests:GetText()))
            ok(check(qp, "灰谷").selected and check(qp, "貧瘠之地").selected, "every 全選 ticked under 日誌全部")
            -- One quest out.
            wow.click(zoneRow(qp, "灰谷"))
            wow.click(questRow(qp, 7101))
            ok(not wd.allQuests, "日誌全部 off")
            wow.click(qp.back)
            eq(qp.all.label._text, "日誌全部 已選 4／5", "4／5")
            ok(check(qp, "貧瘠之地").selected, "the other zone stays whole")
            eq(check(qp, "灰谷").state, "some", "灰谷: some")
            eq(table.concat(wd.quests, ","), "7102", "灰谷's other quest one by one")
            -- 日誌全部 itself: on = all, off = nothing.
            wow.click(qp.all)
            ok(wd.allQuests, "on"); eq(qp.all.label._text, "日誌全部 已選 5／5", "all")
            wow.click(qp.all)
            ok(not wd.allQuests, "off"); eq(qp.all.label._text, "日誌全部 5", "nothing picked")
            eq(#wd.quests + #wd.zones, 0, "nothing left")
            qp:Hide()
        end)
    end)

    test("GF-UI-U 3 the adventure ticket's picker counts too; no purple mark on zones; the quests' mark has a tip", function()
        run(function()
            local ns = login(); questLog()
            local U = ns.AdventureUI
            U.openTicket()
            local qp = U.pickQuests(UIParent)
            for _, r in ipairs(qp.zoneRows) do
                if r:IsShown() then ok(not r.elite, "no purple mark on the zone row " .. r.zone) end
            end
            wow.click(zoneRow(qp, "貧瘠之地"))
            wow.click(questRow(qp, 7003))
            local head
            for _, h in ipairs(qp.heads) do if h:IsShown() then head = h end end
            ok(plain(head._text):find("已選 1／3", 1, true), "已選 1／3 on the adventure ticket: " .. plain(head._text))
            ok(not check(qp, "貧瘠之地"), "no 全選 on the adventure ticket")
            local r = questRow(qp, 7003)
            ok(r.elite:IsShown(), "the group quest keeps its mark")
            r:GetScript("OnEnter")(r)
            local lines = {}
            for _, l in ipairs(GameTooltip._lines or {}) do lines[#lines + 1] = tostring(l.text) end
            local tip = table.concat(lines, "\n")
            ok(tip:find("團隊／精英任務", 1, true), "the tip says what purple means: " .. tip)
            ok(tip:find("已選", 1, true), "and that it is picked")
            qp:Hide()
        end)
    end)

    test("GF-UI-U 4 the box reads 全選; the picker has 說明 with its parts; the words fit the game font", function()
        run(function()
            local ns = login(); questLog()
            local U, H = ns.AdventureUI, ns.Help
            U.openWorker()
            local qp = U.pickWorkerQuests(UIParent)
            eq(check(qp, "貧瘠之地").label._text, "全選", "全選 (was 全區)")
            ok(qp.gfHelpButton and qp.gfHelpButton:IsShown(), "a 說明 button")
            eq(qp.gfHelpKey, "questpicker", "its page")
            local keys = {}
            for _, e in ipairs(H.pages.questpicker or {}) do keys[e.key] = true end
            for _, k in ipairs({ "qp_all", "qp_zones", "qp_whole", "qp_quests", "qp_done" }) do
                ok(keys[k], "part " .. k); ok(H.TEXT[k], "words for " .. k)
            end
            ok(H.TEXT.qp_quests[2]:find("紫色", 1, true), "說明 says what purple means")
            ok(H.TEXT.qp_whole[2]:find("一部分", 1, true), "說明 says what the bar means")
            for _, t in ipairs({ U.QP_GROUP_TIP, U.QP_WANTED_TIP, U.qpCountText(2, 5) }) do
                ok(not t:find("\226\134", 1, true) and not t:find("\226\128\166", 1, true), "no arrows or ellipsis: " .. t)
            end
            -- The count fits its cell.
            ok(ns.labelWidth(U.qpCountText(12, 15)) <= U.QP_COUNT_W, "已選 12／15 fits: " .. ns.labelWidth(U.qpCountText(12, 15)))
            qp:Hide()
        end)
    end)

    test("GF-UI-U 5 speed: drawing a 40-quest picker with picks stays cheap", function()
        run(function()
            local ns = login()
            local rows = {}
            for z = 1, 8 do
                rows[#rows + 1] = { isHeader = true, title = "測試區域" .. z }
                for i = 1, 5 do rows[#rows + 1] = { questID = 9000 + z * 10 + i, title = "測試任務 " .. z .. "-" .. i, level = 20 } end
            end
            C_QuestLog = { GetNumQuestLogEntries = function() return #rows, 0 end, GetInfo = function(i) return rows[i] end }
            local U = ns.AdventureUI
            U.openWorker()
            local qp = U.pickWorkerQuests(UIParent)
            local wd = U.workerDraft()
            for z = 1, 8 do wd.quests[#wd.quests + 1] = 9000 + z * 10 + 1 end
            local t0 = os.clock()
            for _ = 1, 20 do qp.draw() end
            local dt = (os.clock() - t0) / 20
            ok(dt < 0.25, "one draw: " .. string.format("%.3f", dt) .. " s")
            eq(zoneRow(qp, "測試區域1").count._text, "已選 1／5", "counted")
            qp:Hide()
        end)
    end)
end
