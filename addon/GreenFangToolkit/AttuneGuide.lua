-- AttuneGuide (GF-053-B, owner 2026-12-27 「在冒險指南內加入相關的任務資訊，
-- 請去搜尋並確認正確性」): the 龍火護符 page of 冒險指南. One page lists every
-- step of the own faction's chain (AttuneGuideData.lua); each step is marked
-- from the character's own quest log:
--   done     every checked quest ID of the step is flagged completed
--   active   one of them is in the quest log
--   passed   neither, but a later step (a later phase) is done or active: the
--            chain is in order, so the step is behind the player. Said as 已過,
--            never as 完成 (the log did not say so; docs/research/GF-053-B_notes.md).
--   todo     the log says neither, and nothing later either
--   none     no state: the log cannot be read, or the step has no checked ID
-- The four 顱骨的試煉 share one phase (parallel: each is marked on its own and
-- none makes another one 已過); the six 真正的大師 are one step counted in
-- parts. Quest names come from the client (C_QuestLog.GetTitleForQuestID),
-- asked for once a session (RequestLoadQuestByID, no polling), else the data's
-- names. The faction is the player's; not known yet: the page says so, no
-- route is guessed. The top says 你已經有了 when Attune reads the amulet.
-- Read-only: nothing is shared, nothing new is saved (the text size is the
-- sleeping bag guide's, settings.modules.sleepingbag.textSize). Quest events
-- redraw an open page; nothing per frame, no timer.

local _, ns = ...
local str = ns.str

local AG = {}
ns.AttuneGuide = AG
AG.ID = "attuneguide"
AG.TITLE = "龍火護符"

AG.HEAD = "每個角色都要自己做一次。進奧妮克希亞的巢穴時，龍火護符要放在背包（不必裝備，放銀行不算）。"
AG.NO_FACTION = "還讀不到你的陣營，等一下再打開這一頁。"
AG.NO_ROUTE = "沒有你陣營的路線資料。"
AG.HAVE = "你已經有龍火護符了。"
AG.HAVE_BANK = "你已經有龍火護符了，但不在背包：進場前從銀行拿出來。"
AG.QUEST_ONLY = "任務紀錄說最後一個任務做完了，但背包和銀行都沒有龍火護符。"
AG.NO_LOG = "這個客戶端查不到任務紀錄，步驟不打勾，請自己對照。"
AG.NO_RECORD = "任務紀錄裡還沒有這條任務鏈的任何一步。"
AG.TAG = { done = "【完成】", active = "【進行中】", passed = "【已過】" }
AG.TAG_COLOR = { done = "good", active = "warn", passed = "muted" }
AG.LEGEND = "【完成】任務紀錄說做完了｜【進行中】在任務記錄裡｜【已過】後面的步驟已經做了或正在做，所以這一步應該過了"
AG.UNCHECKED = "（編號沒查到，不自動判斷）"
AG.MAP_TIP = "點一下打開這一區的地圖"
AG.UNSURE = "未確認"

local panel, bodyText, scroll, scrollChild, scrollBar, sizer, statusLine, mapButton

---------------------------------------------------------------------------
-- The route (pure)
---------------------------------------------------------------------------

-- The player's faction, or nil while the game has not told it.
function AG.faction()
    local p = ns.Data and ns.Data.player and ns.Data.player() or {}
    local f = str(p.faction)
    if f == "Horde" or f == "Alliance" then return f end
    return nil
end

-- The own faction's route; nil and why ("faction": not known, "route": none).
function AG.route(faction)
    faction = faction or AG.faction()
    if not faction then return nil, "faction" end
    for _, r in pairs(ns.AttuneGuideRoutes or {}) do
        if type(r) == "table" and r.faction == faction then return r end
    end
    return nil, "route"
end

-- The IDs of a step that the quest log may judge (each one checked, GF-053-B notes).
function AG.checkedIDs(step)
    local out = {}
    for _, q in ipairs(type(step) == "table" and step.quests or {}) do
        if type(q) == "table" and q.checked and tonumber(q.id) then out[#out + 1] = q.id end
    end
    return out
end

---------------------------------------------------------------------------
-- Quest names: the client's, else the data's (never empty, never an error)
---------------------------------------------------------------------------

local asked = {}     -- IDs asked to load this session
local turnedIn = {}  -- QUEST_TURNED_IN this session (the flag can lag the event)
AG.stats = { asked = 0, redraws = 0 }
function AG.resetSession()
    asked, turnedIn = {}, {}
    AG.stats = { asked = 0, redraws = 0 }
end

local function questAPI()
    local q = rawget(_G, "C_QuestLog")
    return type(q) == "table" and q or nil
end

-- The game's title of a quest, or nil (asks the client to load it once).
function AG.gameTitle(id)
    local q = questAPI()
    if not (q and type(q.GetTitleForQuestID) == "function" and tonumber(id)) then return nil end
    local ok, t = pcall(q.GetTitleForQuestID, id)
    if ok and type(t) == "string" and t ~= "" then return t end
    if not asked[id] and type(q.RequestLoadQuestByID) == "function" then
        asked[id] = true
        AG.stats.asked = AG.stats.asked + 1
        pcall(q.RequestLoadQuestByID, id)
    end
    return nil
end

-- A quest entry's name: the game's title for its ID (checked IDs only: an
-- unchecked number may be another quest on this server), else the data's.
function AG.questName(q)
    if type(q) ~= "table" then return "" end
    local t = q.checked and AG.gameTitle(q.id) or nil
    if t then return t end
    return str(q.name) ~= "" and q.name or ("任務 " .. tostring(q.id))
end

-- The step's name: its quests' names, the same name once (真正的大師 x6).
function AG.stepName(step)
    local names, seen = {}, {}
    for _, q in ipairs(step.quests or {}) do
        local n = AG.questName(q)
        if n ~= "" and not seen[n] then seen[n] = true; names[#names + 1] = n end
    end
    return table.concat(names, "、")
end

---------------------------------------------------------------------------
-- Progress from the own quest log (pure but for C_QuestLog)
---------------------------------------------------------------------------

-- true / false, or nil when the game would not tell (no API, an error, not a boolean).
local function completed(q, id)
    if turnedIn[id] then return true end
    if type(q.IsQuestFlaggedCompleted) ~= "function" then return nil end
    local ok, v = pcall(q.IsQuestFlaggedCompleted, id)
    if not ok or type(v) ~= "boolean" then return nil end
    return v
end
local function onQuest(q, id)
    if type(q.IsOnQuest) == "function" then
        local ok, v = pcall(q.IsOnQuest, id)
        if ok and type(v) == "boolean" then return v end
        return nil
    end
    if type(q.GetLogIndexForQuestID) == "function" then
        local ok, v = pcall(q.GetLogIndexForQuestID, id)
        if not ok then return nil end
        return type(v) == "number" and v > 0
    end
    return nil
end

-- { ok = false, why } (the log cannot be read), or
-- { ok = true, any, steps = { [i] = { state, parts, partsDone, read } } }.
function AG.progress(route)
    route = route or AG.route()
    if not route then return { ok = false, why = "route", steps = {} } end
    local q = questAPI()
    if not (q and type(q.IsQuestFlaggedCompleted) == "function") then
        return { ok = false, why = "log", steps = {} }
    end
    local out = { ok = true, any = false, steps = {}, unread = 0 }
    for i, step in ipairs(route.steps) do
        local ids = AG.checkedIDs(step)
        local s = { state = "none", parts = #ids, partsDone = 0, read = #ids > 0 }
        if #ids > 0 then
            local allDone, anyActive, unknown = true, false, false
            for _, id in ipairs(ids) do
                local c = completed(q, id)
                if c == true then s.partsDone = s.partsDone + 1 else allDone = false end
                if c == nil then unknown = true end
                local a = onQuest(q, id)
                if a == true then anyActive = true end
            end
            if step.anyOf then allDone = s.partsDone > 0; s.parts = 1; s.partsDone = math.min(s.partsDone, 1) end
            if allDone then s.state = "done"
            elseif anyActive then s.state = "active"
            elseif unknown and s.partsDone == 0 then s.state = "none"; s.read = false; out.unread = out.unread + 1
            else s.state = "todo" end
            if s.state == "done" or s.state == "active" or s.partsDone > 0 then out.any = true end
        end
        out.steps[i] = s
    end
    -- In order: a later phase done or active makes an earlier step 已過.
    local latest = nil
    for i, step in ipairs(route.steps) do
        local s = out.steps[i]
        if s.state == "done" or s.state == "active" or s.partsDone > 0 then
            if not latest or (step.phase or i) > latest then latest = step.phase or i end
        end
    end
    if latest then
        for i, step in ipairs(route.steps) do
            local s = out.steps[i]
            if (step.phase or i) < latest and s.state ~= "done" and s.state ~= "active" then s.state = "passed" end
        end
    end
    return out
end

-- The step the page points at: the first that is neither done nor 已過.
function AG.currentIndex(route, prog)
    route, prog = route or AG.route(), prog or AG.progress(route)
    if not (route and prog.ok and prog.any) then return 1 end
    for i = 1, #route.steps do
        local s = prog.steps[i].state
        if s ~= "done" and s ~= "passed" then return i end
    end
    return #route.steps
end

---------------------------------------------------------------------------
-- The amulet (Attune's own read: bags and bank), and whether it is in the bags
---------------------------------------------------------------------------

function AG.amulet()
    local A = ns.Attune
    if not (A and A.readGate and A.GATES and A.GATES[1]) then return nil end
    local gate = A.GATES[1]
    local okRead, st = pcall(A.readGate, gate, AG.faction() or "")
    if not okRead then return nil end
    local inBags = nil
    if st == "h" and type(C_Item) == "table" and type(C_Item.GetItemCount) == "function" then
        local ok, n = pcall(C_Item.GetItemCount, gate.item, false)
        if ok and type(n) == "number" and not (ns.isSecret and ns.isSecret(n)) then inBags = n > 0 end
    end
    return st, inBags
end

function AG.amuletLine()
    local st, inBags = AG.amulet()
    if st == "h" then return inBags == false and AG.HAVE_BANK or AG.HAVE end
    if st == "q" then return AG.QUEST_ONLY end
    return nil
end

---------------------------------------------------------------------------
-- Text (links on the zone names open the zone's map: |Hgfat:<step>|h)
---------------------------------------------------------------------------

AG.LINK_COLOR = { 1.00, 0.60, 0.20 }
local function hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
local function colored(name, text)
    local c = ns.COLOR and ns.COLOR[name] or nil
    if type(c) ~= "table" then return text end
    return hex(c) .. text .. "|r"
end
function AG.parseLink(l)
    return tonumber(str(l):match("^gfat:(%d+)"))
end

local function stepTag(s, rich)
    local t = s and AG.TAG[s.state]
    if not t then return "" end
    return rich and colored(AG.TAG_COLOR[s.state], t) or t
end

-- The lines of one step: 「N. 【tag】名字（地區）」, then what to do, then one tip.
function AG.stepLines(i, step, s, rich)
    local zone = step.where or step.zone
    if rich and step.mapID then zone = string.format("|Hgfat:%d|h%s%s|r|h", i, hex(AG.LINK_COLOR), zone) end
    local head = string.format("%d. %s%s（%s）", i, stepTag(s, rich), AG.stepName(step), zone)
    if s and s.parts > 1 and s.state ~= "done" and s.partsDone > 0 then
        head = head .. string.format("　已做 %d／%d 段", s.partsDone, s.parts)
    end
    if #AG.checkedIDs(step) == 0 then head = head .. AG.UNCHECKED end
    local out = { head, "　　" .. step.text }
    if step.tip and step.tip ~= "" then out[#out + 1] = "　　提醒：" .. step.tip end
    return out
end

-- The whole page as lines (rich: colours and links; plain for tests and diag).
function AG.lines(rich)
    local out = {}
    local route, why = AG.route()
    out[#out + 1] = AG.HEAD
    if not route then
        out[#out + 1] = why == "faction" and AG.NO_FACTION or AG.NO_ROUTE
        return out
    end
    local have = AG.amuletLine()
    if have then out[#out + 1] = rich and colored(have == AG.QUEST_ONLY and "warn" or "good", have) or have end
    out[#out + 1] = string.format("%s｜%s｜等級：%s", route.title, route.dungeons, route.level)
    local prog = AG.progress(route)
    if not prog.ok then out[#out + 1] = AG.NO_LOG
    elseif not prog.any then out[#out + 1] = AG.NO_RECORD
    else out[#out + 1] = AG.LEGEND end
    out[#out + 1] = ""
    for i, step in ipairs(route.steps) do
        for _, l in ipairs(AG.stepLines(i, step, prog.ok and prog.steps[i] or nil, rich)) do out[#out + 1] = l end
    end
    out[#out + 1] = ""
    for _, n in ipairs(route.notes or {}) do out[#out + 1] = n end
    out[#out + 1] = "資料來源：" .. route.source
    return out
end
function AG.pageText() return table.concat(AG.lines(false), "\n") end
function AG.richText() return table.concat(AG.lines(true), "\n") end

---------------------------------------------------------------------------
-- The map (SleepingBagMap opens the zone; a pin only where the data has one)
---------------------------------------------------------------------------

function AG.mapStep(step)
    return { id = "attune-" .. tostring(step.id), pinTitle = AG.TITLE .. "：" .. str(step.where or step.zone), zone = step.zone, zoneEN = step.zoneEN, mapID = step.mapID,
        points = step.points, noPin = step.points == nil and "沒有兩個以上來源一致的座標" or nil }
end

-- Open step i's zone on the world map. Returns what SleepingBagMap.show does.
function AG.showMap(i)
    local route = AG.route()
    local step = route and route.steps[tonumber(i) or 0]
    local Map = ns.SleepingBagMap
    if not (step and step.mapID and Map) then return false, "none" end
    local r, why = Map.show(AG.mapStep(step), i)
    if not r and why == "combat" then ns.say("戰鬥中不能打開地圖，脫離戰鬥後再點一次。") end
    return r, why
end
function AG.openLink(l) return AG.showMap(AG.parseLink(l)) end
function AG.showCurrentMap()
    local route = AG.route()
    if not route then return false, "none" end
    return AG.showMap(AG.currentIndex(route))
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

-- The sleeping bag guide's size (one saved value for both guides).
function AG.textSize()
    local SB = ns.SleepingBag
    if SB and SB.textSize then return SB.textSize() end
    return ns.Theme.READ_DEFAULT
end
function AG.setTextSize(size)
    ns.Framework.moduleSettings(ns.SleepingBag and ns.SleepingBag.ID or "sleepingbag").textSize = size
    AG.refresh()
end

function AG.isShown() return panel ~= nil and panel.IsVisible ~= nil and panel:IsVisible() end

AG.SCROLL_PAD = 24
local function layoutScroll(size, lines)
    local lineH = size + 4
    local h = ns.num(bodyText.GetStringHeight and bodyText:GetStringHeight()) or 0
    if h <= 0 then h = lines * lineH end
    h = h + AG.SCROLL_PAD
    local view = ns.num(scroll:GetHeight()) or 0
    if view <= 0 then view = 480 end
    scrollChild:SetHeight(math.max(view, h))
    local total, visible = math.ceil(h / lineH), math.floor(view / lineH)
    local offset = math.min(scrollBar.offset or 0, math.max(0, total - visible))
    scrollBar.lineH = lineH
    scroll:SetVerticalScroll(offset * lineH)
    scrollBar.sync(offset, total, visible)
end

function AG.refresh()
    if not panel then return end
    AG.stats.redraws = AG.stats.redraws + 1
    local size = AG.textSize()
    bodyText:SetFontObject(ns.Theme.readFont(size))
    local text = AG.richText()
    bodyText:SetText(text)
    sizer.sync()
    layoutScroll(size, select(2, text:gsub("\n", "")) + 1)
    local route = AG.route()
    statusLine:SetText(route and "點地名打開那一區的地圖；資料來自網路攻略與暴雪公告，未實機驗證" or "")
    local Map = ns.SleepingBagMap
    local step = route and route.steps[AG.currentIndex(route)]
    local can = step and step.mapID and Map and Map.canShow(AG.mapStep(step))
    if can then mapButton:Show() else mapButton:Hide() end
    mapButton:SetEnabled(can and not ns.inCombat() or false)
end

function AG.open()
    return ns.Framework.open(AG.ID)
end

local function build(p)
    panel = p
    statusLine = p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
    statusLine:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -40)
    statusLine:SetWidth(720)
    statusLine:SetJustifyH("LEFT")
    AG.statusLine = statusLine
    mapButton = ns.Theme.button(p, nil, 140, ns.BUTTON_H)
    mapButton:SetPoint("TOPLEFT", p, "TOPLEFT", 610, -64)
    mapButton:SetText("看目前這一步")
    mapButton:SetScript("OnClick", function() AG.showCurrentMap() end)
    mapButton.tip = "打開目前這一步那一區的世界地圖"
    AG.mapButton = mapButton
    sizer = ns.Widgets.textSizer(p, { get = AG.textSize, set = AG.setTextSize })
    sizer.minus:SetPoint("TOPLEFT", p, "TOPLEFT", 772, -64)
    sizer.plus:SetPoint("TOPLEFT", p, "TOPLEFT", 824, -64)
    AG.sizer = sizer
    scroll = CreateFrame("ScrollFrame", nil, p)
    scroll:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -104)
    scroll:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -40, 20)
    scrollChild = CreateFrame("Frame", nil, scroll)
    scrollChild:SetSize(930, 480)
    scroll:SetScrollChild(scrollChild)
    scrollBar = ns.Widgets.scrollBar(p, 300, function(offset)
        scroll:SetVerticalScroll(offset * (scrollBar.lineH or 24))
    end)
    scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", ns.Widgets.SCROLL_GAP, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", ns.Widgets.SCROLL_GAP, 0)
    AG.scroll, AG.scrollBar, AG.scrollChild = scroll, scrollBar, scrollChild
    if scroll.EnableMouseWheel then scroll:EnableMouseWheel(true) end
    scroll:SetScript("OnMouseWheel", function(_, delta) scrollBar.scrollBy(-(tonumber(delta) or 0) * 2) end)
    if scrollChild.SetHyperlinksEnabled then scrollChild:SetHyperlinksEnabled(true) end
    scrollChild:SetScript("OnHyperlinkClick", function(_, l) AG.openLink(l) end)
    scrollChild:SetScript("OnHyperlinkEnter", function(self, _, text)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        GameTooltip:AddLine((str(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), 1, 0.82, 0)
        GameTooltip:AddLine(AG.MAP_TIP, 1, 1, 1)
        GameTooltip:Show()
    end)
    scrollChild:SetScript("OnHyperlinkLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    bodyText = scrollChild:CreateFontString(nil, "ARTWORK", ns.Theme.readFont(AG.textSize()))
    bodyText:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 4, -4)
    bodyText:SetWidth(920)
    bodyText:SetJustifyH("LEFT")
    bodyText:SetJustifyV("TOP")
    if bodyText.SetSpacing then bodyText:SetSpacing(4) end
    AG.bodyText = bodyText
end

ns.Framework.NAMES.page[AG.ID] = AG.TITLE
ns.Framework.register({
    id = AG.ID,
    title = AG.TITLE,
    entry = "handbook",
    subTitle = AG.TITLE,
    order = 40, -- after 睡袋指南 (20) and 野外營地 (30)
    create = build,
    show = AG.refresh,
})

---------------------------------------------------------------------------
-- 同步與診斷: one line, no names
---------------------------------------------------------------------------

local WORD = { done = "完成", active = "進行中", passed = "已過", todo = "未做", none = "不判斷" }
function AG.diagText()
    local route, why = AG.route()
    if not route then return why == "faction" and "陣營還讀不到" or "沒有這個陣營的路線" end
    local prog = AG.progress(route)
    local parts = {}
    for i = 1, #route.steps do
        local s = prog.ok and prog.steps[i]
        parts[#parts + 1] = i .. (s and WORD[s.state] or "不判斷") .. ((s and s.parts > 1) and ("(" .. s.partsDone .. "/" .. s.parts .. ")") or "")
    end
    local st = AG.amulet()
    local fromGame, ids = 0, 0
    for _, step in ipairs(route.steps) do
        for _, id in ipairs(AG.checkedIDs(step)) do
            ids = ids + 1
            if AG.gameTitle(id) then fromGame = fromGame + 1 end
        end
    end
    return string.format("%s：共 %d 步｜任務紀錄：%s｜%s｜護符：%s｜任務名 遊戲給的 %d／%d、要求載入 %d｜重畫 %d",
        route.faction == "Horde" and "部落" or "聯盟", #route.steps,
        prog.ok and (prog.any and "讀得到" or "讀得到、沒有紀錄") or "讀不到",
        table.concat(parts, " "),
        st == "h" and "有" or st == "q" and "任務做完但身上沒有" or st == "n" and "沒有" or "讀不到",
        fromGame, ids, AG.stats.asked, AG.stats.redraws)
end

---------------------------------------------------------------------------
-- Events: the quest log changed, a name arrived, combat (the map button)
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_DATA_LOAD_RESULT",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, id)
    if event == "QUEST_TURNED_IN" and tonumber(id) then turnedIn[tonumber(id)] = true end
    -- A name arrived: only the ones this page asked for redraw it.
    if event == "QUEST_DATA_LOAD_RESULT" and not asked[tonumber(id) or 0] then return end
    if AG.isShown() then AG.refresh() end
end)
