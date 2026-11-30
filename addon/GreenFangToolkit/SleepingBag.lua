-- Sleeping bag route helper (GF-008-A), a toolkit module.
--   RPG mode:    landmark and direction; coordinates and the full route only
--                after the player presses "顯示座標與走法".
--   Normal mode: the current step with its place, what to do, one reminder (GF-008-E).
-- Both modes share one progress per character (settings.modules.sleepingbag
-- .characters[GUID]). Progress is confirmed by hand; no quest IDs are used yet.
--
-- GF-008-B (owner 2026-11-26: 「睡袋指南先只有一般模式就好」): only normal
-- mode is shown. The RPG code and the saved mode stay (SB.RPG_ON brings the
-- switch back); a character saved in "rpg" keeps its mode and its step and
-- simply sees normal mode. 看地圖 opens the world map on the step's zone with
-- a pin (SleepingBagMap.lua). GF-008-C (owner: 「每一步都應該要有地圖處」):
-- every step has a map; a step without x / y opens its map without a pin.
-- GF-008-D: a short guide (位置 first, one action, one tip), the map colour
-- legend, and the route chosen by its faction field.
-- GF-008-E (owner 2026-11-28: 步驟太多太囉嗦、改用上一步／下一步): five steps,
-- each with a place; the page shows only the current step, with 上一步 /
-- 下一步 (完成 on the last) and 第 N／M 步. The step is saved per character
-- (settings.modules.sleepingbag.characters[GUID].step, layout = 2; a step
-- saved by the nine-step layout is moved over once). There is no automatic
-- step from quest progress (no quest IDs yet), so only the buttons move it.
-- GF-008-F (owner 2026-11-28): the text is bigger, with A－ / A＋ (saved in
-- settings.modules.sleepingbag.textSize, not per character); the colour legend
-- is written in its colours; places with coordinates are links that open the
-- map on that point; the quest log tells which step the character is really
-- on (route.questChain, step.doneWhen) as one line with 跳到第 N 步 for the
-- player to press; the page never moves the step by itself.
-- GF-008-G (owner 2026-11-30: 每個階段的任務名稱、特別要注意的地方，文字要精簡):
-- one 任務 line under 位置 (交「…」接「…」, per place on a step with two);
-- the names come from the client (C_QuestLog.GetTitleForQuestID) when it has
-- them, else from route.questNames. No new event, no timer, nothing per frame: an
-- uncached name is asked for once (RequestLoadQuestByID) and shows the next
-- time the page is drawn.

local _, ns = ...
local str = ns.str

local SB = {}
ns.SleepingBag = SB
SB.ID = "sleepingbag"
SB.MODES = { rpg = "RPG 模式", normal = "一般模式" }
SB.RPG_ON = false -- GF-008-B: true shows the RPG / normal switch again

local panel, modeButton, progressLine, bodyText, revealButton, nextButton, backButton, resetButton, mapButton, stepLabel
local scroll, scrollChild, scrollBar, sizer, hintLine, jumpButton

---------------------------------------------------------------------------
-- State (pure; covered by offline tests)
---------------------------------------------------------------------------

-- GF-008-D: the route whose `faction` field is the player's (Horde when the
-- faction is not known yet). An Alliance route is only data (SleepingBagData).
function SB.route(faction)
    faction = faction or ns.Data.player().faction
    if faction == nil or faction == "" then faction = "Horde" end
    for _, route in pairs(ns.SleepingBagRoutes or {}) do
        if type(route) == "table" and route.faction == faction then return route end
    end
    return nil
end

function SB.state()
    local s = ns.Framework.charState(SB.ID)
    local route = SB.route()
    local count = route and #route.steps or 0
    if type(s.step) ~= "number" or s.step < 1 then s.step = 1 end
    -- GF-008-E: a step saved by the nine-step layout, moved over once.
    if route and route.layout and s.layout ~= route.layout then
        if s.layout == nil and route.fromLayout1 then s.step = route.fromLayout1[s.step] or s.step end
        s.layout = route.layout
    end
    if s.step > count + 1 then s.step = count + 1 end -- count + 1 = finished
    if not SB.MODES[s.mode] then s.mode = "rpg" end
    if type(s.revealed) ~= "table" then s.revealed = {} end
    if type(s.completedAt) ~= "table" then s.completedAt = {} end
    return s
end

function SB.isFinished()
    local route = SB.route()
    return route ~= nil and SB.state().step > #route.steps
end

function SB.currentStep()
    local route = SB.route()
    if not route then return nil end
    return route.steps[SB.state().step]
end

-- GF-008-B: the mode the page shows (normal while the RPG switch is off).
function SB.viewMode()
    if SB.RPG_ON then return SB.state().mode end
    return "normal"
end

function SB.setMode(mode)
    if not SB.MODES[mode] then return end
    SB.state().mode = mode
    SB.refresh()
end

function SB.toggleMode()
    SB.setMode(SB.state().mode == "rpg" and "normal" or "rpg")
end

-- 下一步 (完成 on the last step): the current step is done.
function SB.complete()
    local s, step = SB.state(), SB.currentStep()
    if not step then return false end
    s.completedAt[step.id] = ns.now()
    s.step = s.step + 1
    SB.refresh()
    return true
end

SB.nextStep = SB.complete -- GF-008-E: the button's name

-- GF-008-E: what the step row shows: 第 N／M 步, 上一步 lit, 下一步 or 完成 lit.
function SB.nav()
    local route, s = SB.route(), SB.state()
    local total = route and #route.steps or 0
    local done = s.step > total
    return {
        index = math.min(s.step, total), total = total, finished = done,
        label = done and ("全部完成（共 " .. total .. " 步）") or string.format("第 %d／%d 步", s.step, total),
        prev = s.step > 1,
        next = not done,
        nextText = (done or s.step == total) and "完成" or "下一步",
    }
end

function SB.back()
    local s = SB.state()
    if s.step <= 1 then return false end
    s.step = s.step - 1
    SB.refresh()
    return true
end

function SB.reset()
    local s = SB.state()
    s.step, s.revealed, s.completedAt = 1, {}, {}
    SB.refresh()
end

function SB.reveal()
    local step = SB.currentStep()
    if not step then return end
    SB.state().revealed[step.id] = true
    SB.refresh()
end

-- GF-008-C / D: the step's position line, always first. Integers on the page
-- (as the guides write them); the map's zone (a continent, a point on another
-- map), how sure the numbers are, or why the map has no point.
local function int(v) return math.floor(v) end
local CONF = { multi = "多來源一致", single = "單一來源" }
local function pointText(st, p)
    local zone = p.zone or st.mapZone or st.zone
    local t = string.format("%s（%d, %d）", zone, int(p.x), int(p.y))
    if p.conf == "approx" then return t .. "（大約：" .. str(p.approx or p.label) .. "）" end
    return t .. "（" .. (CONF[p.conf] or "單一來源") .. "）"
end
local function coords(step, all)
    local pts = step.points or {}
    if #pts > 0 then
        local out = {}
        for i, p in ipairs(pts) do
            if i == 1 or all then out[#out + 1] = pointText(step, p) .. (all and p.label and ("：" .. p.label) or "") end
        end
        return table.concat(out, "；")
    end
    local zone = step.mapZone or step.zone
    if step.noPin then return zone .. "（地圖不標位置：" .. step.noPin .. "）" end
    return step.zone .. "（座標待實地確認）"
end
SB.coords = coords

local VERIFY = "｜待實地驗證"

-- GF-008-G: a quest's name: the client's title for the ID when it has one,
-- else the route's table, else 任務 <ID>. Never an error, never empty.
local asked = {} -- IDs asked for this session (RequestLoadQuestByID)
function SB.questName(id, route)
    route = route or SB.route()
    local q = rawget(_G, "C_QuestLog")
    if type(q) == "table" and type(q.GetTitleForQuestID) == "function" then
        local ok, t = pcall(q.GetTitleForQuestID, id)
        if ok and type(t) == "string" and t ~= "" then return t end
        if not asked[id] and type(q.RequestLoadQuestByID) == "function" then
            asked[id] = true
            pcall(q.RequestLoadQuestByID, id)
        end
    end
    local names = route and type(route.questNames) == "table" and route.questNames or {}
    local t = names[id]
    if type(t) == "string" and t ~= "" then return t end
    return "任務 " .. tostring(id)
end

-- GF-008-G: the step's 任務 line without its label (nil: the step lists none).
-- 交「A」接「B」; a step with two places names each one: 雜物交「…」接「…」；土堆…
function SB.questLine(step, route)
    local qs = type(step) == "table" and type(step.quests) == "table" and step.quests or {}
    local parts = {}
    for _, e in ipairs(qs) do
        local t = (#qs > 1 and e.at) or ""
        if e.give then t = t .. "交「" .. SB.questName(e.give, route) .. "」" end
        if e.take then t = t .. "接「" .. SB.questName(e.take, route) .. "」" end
        if e.reward then t = t .. e.reward end
        if t ~= "" then parts[#parts + 1] = t end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "；")
end

-- Lines describing one step for a mode. RPG hides coordinates and travel
-- details until revealed. GF-008-D: normal mode is short and fixed: 位置 first,
-- one line to do, one tip, then how to get there.
function SB.stepLines(step, mode, revealed)
    local lines = {}
    local function add(label, value) if value and value ~= "" then lines[#lines + 1] = label .. value end end
    if mode == "rpg" and not revealed then
        add("地區：", step.zone)
        add("地標：", step.landmark)
        add("方向：", step.rpgHint)
        if step.object then add("目標：", step.object) end
        lines[#lines + 1] = "（座標與詳細走法已隱藏，按「顯示座標與走法」揭示）" .. VERIFY
        return lines
    end
    -- GF-008-E: where, what, one reminder; nothing else.
    add("位置：", coords(step, true))
    add("任務：", SB.questLine(step))
    add("要做的事：", step.action)
    add("提醒：", step.tip)
    lines[#lines + 1] = "狀態：待實地驗證"
    return lines
end

---------------------------------------------------------------------------
-- GF-008-F: the text size (A－ / A＋), one for every character
---------------------------------------------------------------------------

function SB.textSize()
    local m = ns.Framework.moduleSettings(SB.ID)
    for _, v in ipairs(ns.Theme.READ_SIZES) do if v == m.textSize then return v end end
    return ns.Theme.READ_DEFAULT
end
function SB.setTextSize(size)
    ns.Framework.moduleSettings(SB.ID).textSize = size
    SB.refresh()
end

---------------------------------------------------------------------------
-- GF-008-F: the step the quest log says the character is on
--   SB.detect() -> { ok = false, why = "..." }        no way to tell here
--               -> { ok = true, any = false }          no record of the chain
--               -> { ok = true, any = true, step = N } N = #steps + 1: finished
-- Only C_QuestLog (the Forever client has no global quest API). Called when
-- the page is drawn; the quest events at the end redraw an open page.
-- Nothing per frame, nothing saved.
---------------------------------------------------------------------------

local turnedIn = {} -- QUEST_TURNED_IN this session (the flag can lag the event)
function SB.resetSession() turnedIn = {}; asked = {} end

local function questLog()
    local q = rawget(_G, "C_QuestLog")
    if type(q) ~= "table" or type(q.IsQuestFlaggedCompleted) ~= "function" then return nil end
    return q
end
local function completed(q, id)
    if turnedIn[id] then return true end
    local ok, v = pcall(q.IsQuestFlaggedCompleted, id)
    return ok and v == true
end
local function onQuest(q, id)
    local ok, v
    if type(q.IsOnQuest) == "function" then
        ok, v = pcall(q.IsOnQuest, id)
        return ok and v == true
    end
    if type(q.GetLogIndexForQuestID) == "function" then
        ok, v = pcall(q.GetLogIndexForQuestID, id)
        return ok and type(v) == "number" and v > 0
    end
    return false
end
local function anyOf(list, test, q)
    for _, id in ipairs(type(list) == "table" and list or {}) do if test(q, id) then return true end end
    return false
end

function SB.detect()
    local route = SB.route()
    if not (route and type(route.questChain) == "table") then return { ok = false, why = "這條路線沒有任務編號" } end
    local q = questLog()
    if not q then return { ok = false, why = "這個客戶端查不到任務紀錄" } end
    local any = false
    for _, id in ipairs(route.questChain) do
        if completed(q, id) or onQuest(q, id) then any = true; break end
    end
    if not any then return { ok = true, any = false } end
    local step = #route.steps + 1
    for i, st in ipairs(route.steps) do
        local d = st.doneWhen
        local done = type(d) == "table" and (anyOf(d.completed, completed, q) or anyOf(d.onQuest, onQuest, q))
        if not done then step = i; break end
    end
    return { ok = true, any = true, step = step }
end

-- The line under the buttons, and the step 跳到 offers (nil: no button).
function SB.hint()
    local d, s, route = SB.detect(), SB.state(), SB.route()
    if not d.ok then return "任務進度：無法自動判斷（" .. d.why .. "），請自己按上一步／下一步。", nil end
    if not d.any then return "任務進度：任務記錄裡還沒有這條任務（還沒接第一個任務，或這個伺服器的任務編號不同）。", nil end
    local total = route and #route.steps or 0
    local where = d.step > total and "已經做完整條任務" or ("實際大概在第 " .. d.step .. " 步")
    if d.step == s.step then return "任務進度：依任務記錄，你" .. where .. "，和目前顯示的一樣。", nil end
    local shown = s.step > total and "全部完成" or ("第 " .. s.step .. " 步")
    return "任務進度：依任務記錄，你" .. where .. "（目前顯示" .. shown .. "）。", d.step
end

function SB.jumpTo(n)
    local route = SB.route()
    n = tonumber(n)
    if not (route and n and n >= 1 and n <= #route.steps + 1) then return false end
    SB.state().step = n
    SB.refresh()
    return true
end

---------------------------------------------------------------------------
-- GF-008-F: places with coordinates are links (|Hgfsb:<step>:<point>|h);
-- the text's frame opens the map on a click.
---------------------------------------------------------------------------

SB.LINK_COLOR = { 1.00, 0.60, 0.20 }
SB.LINK_TIP = "點一下在地圖上標出"
local function link(stepIndex, pointIndex, text)
    return string.format("|Hgfsb:%d:%d|h%s%s|r|h", stepIndex, pointIndex, ns.SleepingBagMap.hex(SB.LINK_COLOR), text)
end
SB.link = link
-- "gfsb:2:1" -> 2, 1
function SB.parseLink(l)
    local a, b = str(l):match("^gfsb:(%d+):(%d+)")
    return tonumber(a), tonumber(b)
end

-- The first point on the step's own map.
local function ownPoint(step)
    for i, p in ipairs(step.points or {}) do
        if (not p.mapID or p.mapID == step.mapID) and p.x and p.y then return i end
    end
    return nil
end

-- Each point's words in a text become links (the first time each word appears).
local function linkWords(text, step, stepIndex)
    if not text or text == "" then return text end
    local hits = {}
    for pi, p in ipairs(step.points or {}) do
        if p.x and p.y then
            for _, w in ipairs(type(p.words) == "table" and p.words or {}) do
                local a, b = text:find(w, 1, true)
                if a then hits[#hits + 1] = { a = a, b = b, pi = pi } end
            end
        end
    end
    table.sort(hits, function(x, y) return x.a < y.a end)
    local out, at = {}, 1
    for _, h in ipairs(hits) do
        if h.a >= at then
            out[#out + 1] = text:sub(at, h.a - 1)
            out[#out + 1] = link(stepIndex, h.pi, text:sub(h.a, h.b))
            at = h.b + 1
        end
    end
    out[#out + 1] = text:sub(at)
    return table.concat(out)
end
SB.linkWords = linkWords

local function richCoords(step, stepIndex)
    local pts = step.points or {}
    if #pts == 0 then return coords(step, true) end
    local out = {}
    for i, p in ipairs(pts) do
        local zone = p.zone or step.mapZone or step.zone
        local place = string.format("%s（%d, %d）", zone, int(p.x), int(p.y))
        local rest = pointText(step, p):sub(#place + 1)
        out[#out + 1] = link(stepIndex, i, place) .. rest .. (p.label and ("：" .. p.label) or "")
    end
    return table.concat(out, "；")
end

-- The page as drawn: links, the legend in its colours (SB.pageText stays plain).
function SB.richText(size)
    local route = SB.route()
    if not route or SB.isFinished() or SB.viewMode() ~= "normal" then return SB.pageText() end
    local s = SB.state()
    local i, step = s.step, route.steps[s.step]
    local out = {}
    local own = ownPoint(step)
    out[#out + 1] = string.format("【第 %d／%d 步】%s", i, #route.steps, own and link(i, own, step.zone) or step.zone)
    out[#out + 1] = "位置：" .. richCoords(step, i)
    local quests = SB.questLine(step, route)
    if quests then out[#out + 1] = "任務：" .. quests end
    if step.action and step.action ~= "" then out[#out + 1] = "要做的事：" .. linkWords(step.action, step, i) end
    if step.tip and step.tip ~= "" then out[#out + 1] = "提醒：" .. step.tip end
    out[#out + 1] = "狀態：待實地驗證"
    local Map = ns.SleepingBagMap
    if Map and Map.legendLines then
        for _, line in ipairs(Map.legendLines(size and math.floor(size * 0.8) or nil)) do out[#out + 1] = line end
    end
    out[#out + 1] = ""
    out[#out + 1] = route.note .. "需要 " .. route.minLevel .. " 級以上。資料來源：" .. route.source
    return table.concat(out, "\n")
end

-- A link was clicked: the map on that point (only for the step on the page).
function SB.openLink(l)
    local si, pi = SB.parseLink(l)
    local step, Map = SB.currentStep(), ns.SleepingBagMap
    if not (si and pi and step and Map) or si ~= SB.state().step then return false end
    local r, why = Map.show(step, si, pi)
    if not r and why == "combat" then ns.say("戰鬥中不能打開地圖，脫離戰鬥後再點一次。") end
    return r, why
end

-- Whole page text for the current state (mode: the one to draw; default the shown one).
function SB.pageText(mode)
    local route = SB.route()
    if not route then return "目前沒有你陣營的路線資料。" end
    local s = SB.state()
    mode = mode or SB.viewMode()
    local out = {}
    if SB.isFinished() then
        out[#out + 1] = "已完成全部 " .. #route.steps .. " 步。獎勵：" .. route.reward
        out[#out + 1] = "按「重設進度」可以從頭再走一次。"
        return table.concat(out, "\n")
    end
    local step = route.steps[s.step]
    out[#out + 1] = string.format("【第 %d／%d 步】%s", s.step, #route.steps, step.zone)
    for _, line in ipairs(SB.stepLines(step, mode, s.revealed[step.id])) do out[#out + 1] = line end
    if mode == "normal" then
        -- GF-008-D: what the map colours mean (the text says 大約 too).
        -- GF-008-E: only the current step; no list of every step.
        if ns.SleepingBagMap and ns.SleepingBagMap.LEGEND then out[#out + 1] = ns.SleepingBagMap.LEGEND end
    end
    out[#out + 1] = ""
    out[#out + 1] = route.note .. "需要 " .. route.minLevel .. " 級以上。資料來源：" .. route.source
    return table.concat(out, "\n")
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------

function SB.refresh()
    if not panel then return end
    local route, s = SB.route(), SB.state()
    local total = route and #route.steps or 0
    local mode = SB.viewMode()
    modeButton:SetText("目前：" .. SB.MODES[mode])
    if SB.RPG_ON then modeButton:Show() else modeButton:Hide() end -- GF-008-B
    local nav = SB.nav()
    progressLine:SetText(string.format("%s｜共 %d 步｜%s", route and route.title or "", total,
        "每一步都待實地驗證，走到哪一步請自己按"))
    -- GF-008-F: the text in the chosen size, with links and the coloured legend; it scrolls.
    local size = SB.textSize()
    bodyText:SetFontObject(ns.Theme.readFont(size))
    local text = SB.richText(size)
    bodyText:SetText(text)
    sizer.sync()
    SB.layoutScroll(size, select(2, text:gsub("\n", "")) + 1)
    local hint, jump = SB.hint()
    hintLine:SetText(hint)
    if jump then
        jumpButton:SetText(jump > total and "跳到完成" or ("跳到第 " .. jump .. " 步"))
        jumpButton.gfStep = jump
        jumpButton:Show()
    else
        jumpButton.gfStep = nil
        jumpButton:Hide()
    end
    local step = SB.currentStep()
    if mode == "rpg" and step ~= nil and not s.revealed[step.id] then revealButton:Show() else revealButton:Hide() end
    -- GF-008-E: 上一步 dim on the first step; 下一步 says 完成 on the last, dim when finished.
    stepLabel:SetText(nav.label)
    nextButton:SetText(nav.nextText)
    nextButton:SetEnabled(nav.next)
    backButton:SetEnabled(nav.prev)
    -- GF-008-B / C: 看地圖 for a step whose map this client can show (every step has one);
    -- not lit in combat (the world map cannot be opened then).
    local Map = ns.SleepingBagMap
    local can = Map and step and Map.canShow(step)
    if can then mapButton:Show() else mapButton:Hide() end
    mapButton:SetEnabled(can and not ns.inCombat() or false)
    if Map then Map.update(step, s.step) end
end

-- GF-008-F: how far the text reaches (the client measures it; offline, by
-- lines), in steps of one line; the bar scrolls the frame by those steps.
SB.SCROLL_PAD = 24
function SB.layoutScroll(size, lines)
    local lineH = size + 4
    local h = ns.num(bodyText.GetStringHeight and bodyText:GetStringHeight()) or 0
    if h <= 0 then h = lines * lineH end
    h = h + SB.SCROLL_PAD
    local view = ns.num(scroll:GetHeight()) or 0
    if view <= 0 then view = 400 end
    scrollChild:SetHeight(math.max(view, h))
    local total, visible = math.ceil(h / lineH), math.floor(view / lineH)
    local offset = math.min(scrollBar.offset or 0, math.max(0, total - visible))
    scrollBar.lineH = lineH
    scroll:SetVerticalScroll(offset * lineH)
    scrollBar.sync(offset, total, visible)
end

-- GF-008-B: 看地圖 for the current step.
function SB.showMap()
    local step, Map = SB.currentStep(), ns.SleepingBagMap
    if not (step and Map) then return false end
    return Map.show(step, SB.state().step)
end

local function button(parent, text, w, x, y, fn)
    local b = ns.Theme.button(parent, nil, w, ns.BUTTON_H) -- GF-UI-D: the theme's button
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", fn)
    return b
end

local function build(p)
    panel = p
    progressLine = p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
    progressLine:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -38)
    progressLine:SetWidth(950)
    progressLine:SetJustifyH("LEFT")
    modeButton = button(p, "", 260, 20, -64, SB.toggleMode)
    -- GF-008-B: without the mode switch the row starts at the left edge.
    local x0 = SB.RPG_ON and 290 or 20
    -- GF-008-E: 上一步｜第 N／M 步｜下一步, then 看地圖.
    backButton = button(p, "上一步", 90, x0, -64, SB.back)
    stepLabel = p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
    stepLabel:SetPoint("TOPLEFT", p, "TOPLEFT", x0 + 98, -70)
    stepLabel:SetWidth(170)
    stepLabel:SetJustifyH("CENTER")
    SB.stepLabel = stepLabel
    nextButton = button(p, "下一步", 90, x0 + 276, -64, SB.complete)
    SB.backButton, SB.nextButton = backButton, nextButton
    revealButton = button(p, "顯示座標與走法", 150, x0 + 374, -64, SB.reveal)
    mapButton = button(p, "看地圖", 100, x0 + 374 + (SB.RPG_ON and 158 or 0), -64, function() SB.showMap() end)
    mapButton.tip = "在世界地圖上標出這一步的位置"
    SB.mapButton = mapButton
    resetButton = button(p, "重設進度", 100, 880, -64, SB.reset)
    -- GF-008-F: A－ / A＋ left of 重設進度.
    sizer = ns.Widgets.textSizer(p, { get = SB.textSize, set = SB.setTextSize })
    sizer.minus:SetPoint("TOPLEFT", p, "TOPLEFT", 772, -64)
    sizer.plus:SetPoint("TOPLEFT", p, "TOPLEFT", 824, -64)
    SB.sizer = sizer
    -- GF-008-F: what the quest log says, and 跳到第 N 步 (the player presses it).
    hintLine = p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    hintLine:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -106)
    hintLine:SetWidth(830)
    hintLine:SetJustifyH("LEFT")
    SB.hintLine = hintLine
    jumpButton = button(p, "", 120, 860, -100, function(self) if self.gfStep then SB.jumpTo(self.gfStep) end end)
    jumpButton:Hide()
    SB.jumpButton = jumpButton
    -- GF-008-F: a plain scroll frame with the toolkit's scroll bar (GF-UI-P).
    scroll = CreateFrame("ScrollFrame", nil, p)
    scroll:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -138)
    scroll:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -40, 20)
    scrollChild = CreateFrame("Frame", nil, scroll)
    scrollChild:SetSize(930, 400)
    scroll:SetScrollChild(scrollChild)
    scrollBar = ns.Widgets.scrollBar(p, 300, function(offset)
        scroll:SetVerticalScroll(offset * (scrollBar.lineH or 24))
    end)
    scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", ns.Widgets.SCROLL_GAP, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", ns.Widgets.SCROLL_GAP, 0)
    SB.scrollBar, SB.scroll = scrollBar, scroll
    if scroll.EnableMouseWheel then scroll:EnableMouseWheel(true) end
    scroll:SetScript("OnMouseWheel", function(_, delta) scrollBar.scrollBy(-(tonumber(delta) or 0) * 2) end)
    -- GF-008-F: the links in the text.
    if scrollChild.SetHyperlinksEnabled then scrollChild:SetHyperlinksEnabled(true) end
    scrollChild:SetScript("OnHyperlinkClick", function(_, l) SB.openLink(l) end)
    scrollChild:SetScript("OnHyperlinkEnter", function(self, _, text)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        GameTooltip:AddLine((str(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), 1, 0.82, 0)
        GameTooltip:AddLine(SB.LINK_TIP, 1, 1, 1)
        GameTooltip:Show()
    end)
    scrollChild:SetScript("OnHyperlinkLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    SB.scrollChild = scrollChild
    bodyText = scrollChild:CreateFontString(nil, "ARTWORK", ns.Theme.readFont(SB.textSize()))
    bodyText:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 4, -4)
    bodyText:SetWidth(920)
    SB.bodyText = bodyText
    bodyText:SetJustifyH("LEFT")
    bodyText:SetJustifyV("TOP")
    if bodyText.SetSpacing then bodyText:SetSpacing(4) end
    -- GF-UI-R: the 說明 mode frames these (HelpText.lua); nothing else reads them.
    SB.progressLine, SB.modeButton, SB.revealButton, SB.resetButton = progressLine, modeButton, revealButton, resetButton
end

ns.Framework.register({
    id = SB.ID,
    title = "睡袋路線",
    order = 20,
    -- Only the Horde route exists so far; Alliance players do not see the entry
    -- (GF-008-D: SB.route() finds no route with faction = "Alliance").
    available = function() return SB.route() ~= nil end,
    create = build,
    show = SB.refresh,
})

-- GF-008-F: the quest log changed while the page is open: draw it again (the
-- 任務進度 line). Two quest events; nothing happens while the page is closed.
local questEvents = CreateFrame("Frame")
-- A client without these events: the line is still right whenever the page opens.
pcall(function() questEvents:RegisterEvent("QUEST_TURNED_IN") end)
pcall(function() questEvents:RegisterEvent("QUEST_ACCEPTED") end)
questEvents:SetScript("OnEvent", function(_, event, id)
    if event == "QUEST_TURNED_IN" and tonumber(id) then turnedIn[tonumber(id)] = true end
    if panel and panel.IsVisible and panel:IsVisible() then SB.refresh() end
end)
