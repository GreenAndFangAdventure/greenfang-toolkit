-- AdventureUI (GF-002-B, spec §11, §8): the 「冒險」 page, the new-ticket
-- and worker-ticket popups, and the adventure number on the minimap button.
-- R-11.1: icons first, at most one or two buttons a row, no explanation
-- lines or time stamps; technical details only in 同步與診斷.
-- R-8.3: adventure rows start with the destination icon (orders start with
-- the item), and their state is the role-gap icons (orders use ⏳🔨📦✅❌).

local _, ns = ...
local str = ns.str

local UI = {}
ns.AdventureUI = UI

local function A() return ns.Adventure end
local function S() return ns.Share end
local Icons = ns.Icons

UI.ICON = {
    dungeon = "Interface\\Icons\\INV_Misc_Key_03",
    quest = "Interface\\Icons\\INV_Misc_Note_01",
    now = "Interface\\Icons\\Spell_Nature_TimeStop",
    t = "Interface\\Icons\\Ability_Defend",
    h = "Interface\\Icons\\Spell_Holy_Heal",
    d = "Interface\\Icons\\INV_Sword_04",
    any = "Interface\\Icons\\INV_Misc_GroupNeedMore",
    apply = "Interface\\Icons\\INV_Gauntlets_04",
    invite = "Interface\\Icons\\INV_Letter_15",
    yes = "Interface\\RaidFrame\\ReadyCheck-Ready",
    no = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    wait = "Interface\\RaidFrame\\ReadyCheck-Waiting",
    form = "Interface\\Icons\\Ability_Warrior_BattleShout",
    reopen = "Interface\\Buttons\\UI-RefreshButton",
    attention = "Interface\\GossipFrame\\AvailableQuestIcon",
    offline = "Interface\\FriendsFrame\\StatusIcon-Offline",
    online = "Interface\\FriendsFrame\\StatusIcon-Online",
    consent = "Interface\\Icons\\Spell_Holy_SealOfWisdom",
    direct = "Interface\\Icons\\Spell_Holy_SealOfMight",
    worker = "Interface\\Icons\\INV_Misc_Bag_10",
    tag_quest = "Interface\\Icons\\INV_Misc_Note_02", tag_farm = "Interface\\Icons\\Spell_Nature_Reincarnation",
    tag_slow = "Interface\\Icons\\Ability_Hunter_Pet_Turtle", tag_fast = "Interface\\Icons\\Ability_Rogue_Sprint",
    tag_voice = "Interface\\Icons\\Spell_Holy_Silence",
}
UI.ROLE_NAME = { t = "坦", h = "補", d = "輸出", any = "隊員" }
UI.TAG_KEYS = { "quest", "farm", "slow", "fast", "voice" }

-- GF-002-C: role, person, time and quest marks use the game's own art (GameIcons, with fallbacks).
-- GF-UI-G: 現在 and a set time (today, tomorrow, later) share one small clock.
UI.GAME = { t = "role_t", h = "role_h", d = "role_d", any = "person", now = "clock", today = "clock", future = "clock",
    quest = "quest", dungeon = "key", worker = "worker", yes = "yes", no = "no", adventure = "adventure",
    group = "group", lfg = "lfg", -- GF-002-G: several heads; the game's group finder
    final = "final", calendar = "calendar", -- GF-002-H: 定案 (a sealed scroll), 行事曆 (an agenda)
    -- GF-002-E: icons that match their meaning (MANUAL §3z).
    adjust = "adjust", direct = "direct", consent = "consent",
    -- GF-002-I: 邀請 (a group prayer; the letter stays for orders), 退回, 規則.
    invite = "invite", back = "back", rules = "rules", elite = "elite",
    tag_quest = "tag_quest", tag_farm = "tag_farm", tag_slow = "tag_slow", tag_fast = "tag_fast", tag_voice = "tag_voice" }
-- GF-002-J (owner 0.14.0: 「紅色按鈕上的圖示太大或有黑底」): square spell / item icons
-- are cropped (GameIcons.ICON_CROP), on textures and in text alike.
local function rawMarkup(path, size)
    if ns.GameIcons.isSquareIcon(path) then
        return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", path, size, size)
    end
    return "|T" .. path .. ":" .. tostring(size) .. "|t"
end
UI.MAX_SLOTS = 10 -- seat icons on a row (more: the numbers per role, R-17.16)
local function tex(key, size)
    local g = UI.GAME[key]
    if g then return ns.GameIcons.markup(g, size or 18) end -- GF-002-I: inline icons at least 16 px
    -- GF-FIX-D (review 美術): a file the client does not have draws nothing, not a green box.
    local path = UI.ICON[key] or key
    if not ns.GameIcons.has(path) then return "" end
    return rawMarkup(path, size or 18)
end
UI.tex = tex
UI.BUTTON_ICON = ns.BUTTON_H - 10 -- GF-002-J: icons inside a text button: at most its height - 8
local function cropRaw(t, path)
    if t.SetTexCoord then
        if ns.GameIcons.isSquareIcon(path) then t:SetTexCoord(0.08, 0.92, 0.08, 0.92) else t:SetTexCoord(0, 1, 0, 1) end
    end
end
local function setIcon(t, key)
    local g = UI.GAME[key]
    if g then return ns.GameIcons.set(t, g) end
    local path = UI.ICON[key] or key
    if Icons.set(t, path) then cropRaw(t, path); t:Show(); return true end
    t:Hide(); return false
end
UI.setIcon = setIcon

---------------------------------------------------------------------------
-- Pure helpers
---------------------------------------------------------------------------

-- Seconds the server clock is ahead of the local one.
-- GF-FIX-D (review 低-23): asked once per second of the local clock (both clocks
-- count whole seconds, so the difference cannot change in between).
local skewAt, skewValue
function UI.skew()
    local t = ns.now()
    if skewAt ~= t or skewValue == nil then
        skewValue = (ns.num((ns.call(GetServerTime))) or t) - t
        skewAt = t
    end
    return skewValue
end

-- GF-FIX-D (review 中-13): date() gives nil (or an error) for a time it cannot
-- show (Windows: past the year 3000). Never an error here: nil instead.
function UI.date(fmt, t)
    if type(t) ~= "number" then return nil end
    local okD, r = pcall(date, fmt, t)
    if okD then return r end
    return nil
end
-- A date table, for my own times (pickers, the calendar): today's when t cannot be shown.
local function dateTable(t) return UI.date("*t", t) or date("*t") end

-- Local "HH:MM" of a server time (R-4.2: stored as server time, shown local).
function UI.clock(t)
    if not t then return "" end
    return UI.date("%H:%M", t - UI.skew()) or ""
end
-- GF-002-F (owner: 「未來日期要包含年」): "2026/11/25".
function UI.day(t)
    if not t then return "" end
    return UI.date("%Y/%m/%d", t - UI.skew()) or ""
end
UI.WEEKDAY = ns.Locale.WEEKDAY_ZH -- GF-070-A: the one shared table (1 = Sunday); Locale.weekday for the toolkit's language
-- "2026/11/25（三）"
function UI.dayText(t)
    if not t then return "" end
    local d = UI.date("*t", t - UI.skew())
    if type(d) ~= "table" or not UI.WEEKDAY[d.wday] then return UI.day(t) end
    return UI.day(t) .. "（" .. UI.WEEKDAY[d.wday] .. "）"
end

-- Server time of 00:00 (the player's clock) dayOff days from the day of t (default now).
function UI.dayStart(dayOff, t)
    local skew = UI.skew()
    local localT = (t or S().serverNow()) - skew
    local d = UI.date("*t", localT)
    if type(d) ~= "table" then return localT - localT % 86400 + (dayOff or 0) * 86400 + skew end
    local midnight = localT - (d.hour * 3600 + d.min * 60 + d.sec)
    return midnight + (dayOff or 0) * 86400 + skew
end
-- Days between today (the player's clock) and t: 0 today, 1 tomorrow.
function UI.dayOffset(t)
    return math.floor((UI.dayStart(0, t) - UI.dayStart(0)) / 86400 + 0.5)
end
-- "今天" / "明天" / "2026/11/27"
function UI.dayWord(t)
    local off = UI.dayOffset(t)
    if off == 0 then return "今天" end
    if off == 1 then return "明天" end
    return UI.day(t)
end
-- "23:00～02:00（隔天）"
function UI.spanText(s, e)
    if not s then return "" end
    local text = UI.clock(s) .. "～" .. UI.clock(e)
    if e and UI.dayStart(0, e) ~= UI.dayStart(0, s) then text = text .. "（隔天）" end
    return text
end
-- "明天 00:30" (today's times without the word)
function UI.startText(t)
    if UI.dayOffset(t) == 0 then return UI.clock(t) end
    return UI.dayWord(t) .. " " .. UI.clock(t)
end

-- GF-002-H: one slot { now, s, d }: "現在" / "現在～22:30" / "今天 20:00" /
-- "明天 20:00～22:00" / "2026/11/27 23:00～01:00（隔天）". d = seconds or nil (no length).
function UI.slotText(sl, size)
    if not sl then return "" end
    if sl.now then
        return tex("now", size) .. " 現在" .. (sl.d and sl.s and ("～" .. UI.clock(sl.s + sl.d)) or "")
    end
    local icon = tex(UI.dayOffset(sl.s) <= 1 and "today" or "future", size)
    local e = sl.d and (sl.s + sl.d) or (sl.e ~= sl.s and sl.e) or nil
    return icon .. " " .. UI.dayWord(sl.s) .. " " .. (e and UI.spanText(sl.s, e) or UI.clock(sl.s))
end

-- GF-002-G (owner: 「時間設定簡化，不要這樣分三種」): one line, the day word first.
-- "現在～22:30" / "今天 20:00～22:00" / "2026/11/27 20:00～22:00"
-- GF-002-H: the finalized (or only) slot; else the first one and "+N" (R-16.8).
function UI.timeText(v)
    if v.slots and #v.slots > 0 then
        if v.slot then
            return UI.slotText(v.slot) .. ((#v.slots > 1 and v.final) and ("  " .. tex("final") .. " 定案") or "")
        end
        return UI.slotText(v.slots[1]) .. (#v.slots > 1 and ("  +" .. (#v.slots - 1)) or "")
    end
    if v.timeMode == "n" then
        return tex("now") .. " 現在" .. (v.finish and ("～" .. UI.clock(v.finish)) or "")
    end
    return tex(v.timeMode == "f" and "future" or "today") .. " " .. UI.dayWord(v.start) .. " " .. UI.spanText(v.start, v.finish)
end

-- GF-UI-N (owner 0.16.12: 「多個時段應該都要可以看出來才對」): a row of a ticket with
-- several slots names every one, short: 「今天 20:00、21:30、明天 19:00」 (the day only
-- when it changes, start times only). Too long for the column: the first ones and
-- 「等 N 個」 (N = all of them); the tooltip lists each in full. The 定案 one is gold
-- with the 定案 scroll, and comes first when it would otherwise be left out.
UI.FINAL_COLOR = "|cffffd100"
-- The day word short: 今天 / 明天 / 11/29 (the tooltip has the full date).
function UI.shortDay(t)
    local off = UI.dayOffset(t)
    if off == 0 or off == 1 then return UI.dayWord(t) end
    local d = UI.date("%m/%d", t - UI.skew())
    return d and (d:gsub("^0", ""):gsub("/0", "/")) or UI.dayWord(t)
end
function UI.slotShort(sl, prevDay)
    if sl.now then return "現在", "now" end
    local day = UI.shortDay(sl.s)
    if day == prevDay then return UI.clock(sl.s), day end
    return day .. " " .. UI.clock(sl.s), day
end
-- width: the column (px); measure(text): its width (the row's own FontString in
-- the game; the estimate ns.labelWidth when none is given).
function UI.rowTimeText(v, width, measure)
    local list = v.slots or {}
    if #list <= 1 then return UI.timeText(v) end
    width = width or (UI.COL.seats - UI.COL.time - 8)
    measure = measure or ns.labelWidth
    local n = #list
    local function build(order, k)
        local parts, prev = {}, nil
        for i = 1, k do
            local sl = order[i]
            local t
            t, prev = UI.slotShort(sl, prev)
            if v.final and sl.id == v.final then t = UI.FINAL_COLOR .. t .. "|r" .. tex("final", UI.TEXT_ICON) end
            parts[#parts + 1] = t
        end
        local text = tex(order[1].now and "now" or "today") .. " " .. table.concat(parts, "、")
        if k < n then text = text .. " 等 " .. n .. " 個" end
        return text
    end
    local text = build(list, n)
    if measure(text) <= width then return text end
    for k = n - 1, 1, -1 do
        local order = list
        if v.final then
            local at
            for i, sl in ipairs(list) do if sl.id == v.final then at = i end end
            if at and at > k then
                order = { list[at] }
                for i, sl in ipairs(list) do if i ~= at then order[#order + 1] = sl end end
            end
        end
        text = build(order, k)
        if k == 1 or measure(text) <= width then return text end
    end
    return text
end
-- The tooltip's 時段 lines (several slots only): each in full, the 定案 one marked.
function UI.slotTipLines(v)
    local out = {}
    if #(v.slots or {}) <= 1 then return out end
    out[1] = "時段 " .. #v.slots .. " 個"
    for _, sl in ipairs(v.slots) do
        local fin = v.final and sl.id == v.final
        out[#out + 1] = (fin and UI.FINAL_COLOR or "") .. UI.slotText(sl, 16) .. (fin and ("|r  " .. tex("final", 16) .. " 定案") or "")
    end
    return out
end

-- GF-002-C item 2: one entry per seat, in role order: { role, filled }.
-- GF-FIX-D (review 高-5, a second guard after the decode's limits): the seats are
-- counted first; more than MAX_SLOTS (the row shows numbers then) builds no list.
-- Returns the list (empty when over) and the number of seats.
-- GF-FIX-ADV (owner 0.16.48): the leader's own seat is in the list, taken (first of
-- its role): a 5-person ticket shows 5 seats, the leader's role among them.
-- Returns the seats { cap, filled } of one role ("any" on a quest ticket).
local function roleSeats(v, r)
    local cap = ns.num(v.capacity[r]) or 0
    local filled = cap - (ns.num(v.seats and v.seats[r]) or 0)
    if A().leaderSeat(v) == r then cap, filled = cap + 1, filled + 1 end
    return cap, filled
end
function UI.slotList(v)
    local out = {}
    local total = 0
    local roles = v.capacity.any and { "any" } or A().ROLES
    for _, r in ipairs(roles) do total = total + (roleSeats(v, r)) end
    if total > UI.MAX_SLOTS then return out, total end
    for _, r in ipairs(roles) do
        local cap, filled = roleSeats(v, r)
        for i = 1, cap do out[#out + 1] = { role = r, filled = i <= filled } end
    end
    return out, total
end

-- Role gaps as icons: a filled seat bright, an empty one grey (R-8.3).
function UI.roleText(v)
    local parts = {}
    for _, r in ipairs(v.capacity.any and { "any" } or A().ROLES) do
        local cap, filled = roleSeats(v, r)
        if cap > 0 or r == "any" then parts[#parts + 1] = tex(r) .. filled .. "/" .. cap end
    end
    return table.concat(parts, " ")
end

-- GF-FIX-ADV (owner 0.16.48: 「看不到邀請與報名的人」): who is on a ticket, for the
-- row's tooltip, in every state (成團 too, when 邀請 is gone from the row): the
-- leader and the accepted ones with their role this time, then 候補, 待同意 and
-- 邀請中 (invited, not answered). Names only (no times), R-11.1.
local function personName(a)
    local m = a and A().member(a)
    return m and ns.shortName(m.name) or "?"
end
function UI.peopleLines(v)
    local lines = {}
    if not v then return lines end
    local seat = A().leaderSeat(v)
    local team = { (seat and (tex(seat, 16) .. " ") or "") .. personName(v.leader) .. "（團長）" }
    for _, m in ipairs(v.members or {}) do
        team[#team + 1] = (m.role and (tex(m.role, 16) .. " ") or "") .. personName(m.a)
    end
    lines[#lines + 1] = table.concat(team, "  ")
    local function names(list, label)
        if not list or #list == 0 then return end
        local out = {}
        for _, x in ipairs(list) do out[#out + 1] = personName(x.a) end
        lines[#lines + 1] = label .. "：" .. table.concat(out, "、")
    end
    names(v.waitlist, "候補")
    names(v.pending, "待同意")
    names(v.invited, "邀請中")
    -- GF-035-D (D-032 第 4 點): the people from outside the guild the leader took (xn).
    if v.external and #v.external > 0 then lines[#lines + 1] = "公會外：" .. table.concat(v.external, "、") end
    return lines
end

-- GF-002-I (R-17.1): the names come from Adventure.STATE_NAME (one place).
UI.STATE_NAME = setmetatable({}, { __index = function(_, k) return A().STATE_NAME[k] end })
UI.TAG_NAME = { quest = "解任務", farm = "連刷", slow = "慢慢打", fast = "速刷", voice = "語音" }
function UI.tagText(tags)
    local out = {}
    for _, k in ipairs(UI.TAG_KEYS) do
        if math.floor((tags or 0) / A().TAGS[k]) % 2 == 1 then out[#out + 1] = tex("tag_" .. k) end
    end
    return table.concat(out, "")
end
function UI.tagNames(tags)
    local out = {}
    for _, k in ipairs(UI.TAG_KEYS) do
        if math.floor((tags or 0) / A().TAGS[k]) % 2 == 1 then out[#out + 1] = UI.TAG_NAME[k] end
    end
    return table.concat(out, "、")
end
-- GF-002-G (owner: 「備註和標記應該要可以直接看到」): the second line of a row:
-- each tag as its icon and name, then the note.
function UI.detailText(v)
    local parts = {}
    if #(v.quests or {}) > 0 and (v.dungeon or v.zone) then parts[#parts + 1] = UI.questLine(v) end
    for _, k in ipairs(UI.TAG_KEYS) do
        if math.floor((v.tags or 0) / A().TAGS[k]) % 2 == 1 then parts[#parts + 1] = tex("tag_" .. k, 18) .. " " .. UI.TAG_NAME[k] end
    end
    if v.mode == "c" then parts[#parts + 1] = tex("consent", 18) .. " 團長同意" end
    -- GF-035-D: 不限定 (and how many from outside) only while 跨公會 is on.
    if v.xg and not v.outside and A().xgOn() then
        parts[#parts + 1] = tex("any", 18) .. " 不限定" .. (v.external and ("（公會外 " .. #v.external .. "）") or "")
    end
    local text = table.concat(parts, "   ")
    if v.note and v.note ~= "" then text = text .. (text ~= "" and "   " or "") .. "|cffd0d0d0" .. v.note .. "|r" end
    return text
end

-- GF-002-H (R-16.28): a quest's name and level: the ticket's synced names (qn,
-- in-game only), else my own log.
function UI.questName(id, names, levels)
    local log = A().questLog() or {}
    local info = log[tonumber(id) or id]
    local name = (names and names[tonumber(id)]) or (info and info.title) or ("#" .. tostring(id))
    local lv = levels and levels[tonumber(id)]
    if lv == nil and info then lv = info.scaling and "s" or info.level end
    return name, lv
end
-- Quest difficulty colors (the game's own when it has them).
function UI.questColor(level)
    if type(level) ~= "number" then return 1, 0.82, 0 end
    if type(GetQuestDifficultyColor) == "function" then
        local okC, c = pcall(GetQuestDifficultyColor, level)
        if okC and type(c) == "table" and c.r then return c.r, c.g, c.b end
    end
    local diff = level - (A().myLevel() or level)
    if diff >= 5 then return 1, 0.1, 0.1 end
    if diff >= 3 then return 1, 0.5, 0.25 end
    if diff >= -2 then return 1, 1, 0 end
    if diff >= -8 then return 0.25, 0.75, 0.25 end
    return 0.5, 0.5, 0.5
end
function UI.levelMark(lv)
    if lv == "s" then return "" end
    if type(lv) ~= "number" or lv <= 0 then return "" end
    local r, g, b = UI.questColor(lv)
    return string.format("|cff%02x%02x%02x%d|r", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), lv)
end
-- "測試任務甲 24 +2"
function UI.questsText(ids, names, levels, max)
    max = max or 1
    local parts = {}
    for i, q in ipairs(ids or {}) do
        if i <= max then
            local name, lv = UI.questName(q, names, levels)
            local mark = UI.levelMark(lv)
            parts[#parts + 1] = name .. (mark ~= "" and (" " .. mark) or "")
        end
    end
    local text = table.concat(parts, "、")
    if #(ids or {}) > max then text = text .. " +" .. (#ids - max) end
    return text
end

-- GF-002-G (owner: 「名稱盡量完整顯示」): the full dungeon name on the row.
-- GF-002-H (R-16.28): a quest ticket shows its first quest's full name and level, +N.
function UI.destText(v)
    if v.dungeon then
        local d = ns.AdventureData.byId[v.dungeon]
        return d and d.name or ns.AdventureData.short(v.dungeon)
    end
    -- GF-002-J (R-17.20): the zone first; its quests on line 2.
    if v.zone then return v.zone end
    if #v.quests == 0 then return "任務" end
    return UI.questsText(v.quests, v.questNames, v.questLevels, 1)
end
-- The quests of a ticket for line 2: group / elite ones marked (R-17.20).
function UI.questLine(v)
    if #(v.quests or {}) == 0 then return "" end
    local first = tonumber(v.quests[1]) or v.quests[1]
    local mark = (v.groupQuests and v.groupQuests[first]) and (tex("elite", 18) .. " ") or ""
    return mark .. tex("quest", 18) .. " " .. UI.questsText(v.quests, v.questNames, v.questLevels, 1)
end
-- The zone a row belongs to for the 區域 filter (R-17.22): a quest ticket's zone, a
-- dungeon by its name (the quest log heads dungeons the same way).
function UI.zoneOf(v)
    if v.zone then return v.zone end
    if v.dungeon then
        local d = ns.AdventureData.byId[v.dungeon]
        return d and (d.name:match("^(.-)：") or d.name) or nil
    end
    return nil
end

-- GF-002-K3: big = true in the ticket list (a Forever dungeon's loading screen).
function UI.setDest(t, v, big)
    if v.dungeon then return ns.GameIcons.set(t, ns.GameIcons.dungeonKey(v.dungeon, big)) end
    return ns.GameIcons.set(t, "quest")
end

-- GF-002-F (owner: 「副本建議等級請清楚」): "26-36" (the game font has no en dash).
function UI.levelText(id)
    local d = ns.AdventureData.byId[id]
    return d and (d.min .. "-" .. d.max) or ""
end

-- Tooltip lines for a ticket: the levels and quest names (the rest is on the row).
function UI.ticketTooltip(v)
    local lines = {}
    if v.dungeon then
        local d = ns.AdventureData.byId[v.dungeon]
        lines[#lines + 1] = d and (d.name .. "  " .. UI.levelText(v.dungeon)) or v.dungeon
    end
    for _, q in ipairs(v.quests) do
        local name, lv = UI.questName(q, v.questNames, v.questLevels)
        local mark = UI.levelMark(lv)
        lines[#lines + 1] = tex("quest") .. " " .. name .. (mark ~= "" and ("  " .. mark) or "")
    end
    local tags = UI.tagNames(v.tags)
    if tags ~= "" then lines[#lines + 1] = tags end
    if v.note and v.note ~= "" then lines[#lines + 1] = v.note end
    for _, l in ipairs(UI.slotTipLines(v)) do lines[#lines + 1] = l end -- GF-UI-N
    return lines
end

---------------------------------------------------------------------------
-- The page. GF-002-G: two lines a row (owner: 「一筆單占用兩列」): line 1 the
-- 44 px destination art, the full name, the time, the open seats and the
-- leader; line 2 the tags with their names, the note, and the buttons.
---------------------------------------------------------------------------

local ROW_HEIGHT = 64 -- GF-UI-A §1.3: two-line rows 64 (a multiple of 4)
UI.ROW_HEIGHT = ROW_HEIGHT
UI.ROW_WIDTH = 1030
UI.LINE1, UI.LINE2 = 14, -14 -- y offsets of the two lines from the row's middle
local panel, scroll, content
local rowWidgets, shownRows = {}, {}
local popup, draft   -- the ticket window and its draft
local wpopup, wdraft -- the worker window and its draft

-- GF-002-J (R-17.23): 進行中 (active) or 已結束 (ended: 過期, 未成行, 取消, 成行 and my
-- closed worker ticket). R-17.22: the 區域 filter (nil = every zone).
UI.tab = "active"
UI.zoneFilter = nil
function UI.setTab(tab) UI.tab = tab == "ended" and "ended" or "active"; UI.refresh() end
local function zonePass(zones)
    local f = UI.zoneFilter
    if not f then return true end
    for _, z in ipairs(zones) do if f[z] then return true end end
    return false
end
local function workerZones(w)
    local out = {}
    for _, z in ipairs(w.zoneList or w.zones or {}) do out[#out + 1] = z end
    for z in pairs(type(w.zones) == "table" and w.zones[1] == nil and w.zones or {}) do out[#out + 1] = z end
    for _, d in ipairs(UI.dungeonIds(w)) do
        local info = ns.AdventureData.byId[d]
        if info then out[#out + 1] = info.name:match("^(.-)：") or info.name end
    end
    local log = A().questLog() or {}
    for _, q in ipairs(UI.questIds(w)) do
        local info = log[tonumber(q) or q]
        if info and info.zone then out[#out + 1] = info.zone end
    end
    return out
end
UI.workerZones = function(w) return workerZones(w) end
-- Every zone the page could show (the filter's options), sorted.
function UI.zoneOptions()
    local tickets, matched = A().rowsFor()
    local set = {}
    for _, r in ipairs(tickets) do local z = UI.zoneOf(r.view); if z then set[z] = true end end
    for _, w in pairs(A().workers()) do for _, z in ipairs(workerZones(w)) do set[z] = true end end
    local out = {}
    for z in pairs(set) do out[#out + 1] = { value = z, text = z } end
    table.sort(out, function(x, y) return x.text < y.text end)
    return out
end

---------------------------------------------------------------------------
-- GF-UI-P (owner 2026-11-28): the filter row, as 臨時黑箱's 庫存: 搜尋 (活動名、
-- 團長／職工名), 種類 (全部／地城／任務), 區域 (moved here from the top row) and
-- 只看有空位的 (冒險單 not full and still taking people; the other sections
-- are people looking for a group, so it leaves them alone). Typing redraws at
-- most UI.SEARCH_DELAY late. Each row's search text is kept until the data
-- changes (Adventure.rowsFor hands out a new list then), and the filtered page
-- is kept until the data or a filter changes.
---------------------------------------------------------------------------

UI.SEARCH_DELAY = 0.15
UI.FILTER_Y = -84 -- the filter row (the top buttons are at -40)
UI.LIST_Y = -124  -- the list starts under it
UI.SEARCH_W, UI.KIND_W, UI.ZONE_W = 180, 120, 120
UI.FILTER_X = { searchLabel = 24, search = 68, kindLabel = 268, kind = 312, zone = 452, room = 592 }
UI.KIND_ITEMS = { { value = "all", text = "全部" }, { value = "dungeon", text = "地城" }, { value = "quest", text = "任務" } }
-- GF-028-B (GF-028-A §8.3.2, §11.1 #1): 團本 (團本冒險業務) once AdventureData has a raid line; 地城 then leaves raids out.
if ns.AdventureData.has("raid") then
    UI.KIND_ITEMS[#UI.KIND_ITEMS + 1] = { value = "raid", text = ns.AdventureData.CATEGORY_NAME.raid }
end
UI.ROOM_LABEL = "只看有空位的"
UI.EMPTY_FILTERED = "沒有符合的項目，換個篩選試試"
UI.EMPTY_CLEAR = "清除篩選" -- GF-066-A: the button under it
UI.filter = { search = "", kind = "all", room = false }
UI.filterStats = { built = 0, hits = 0, hay = 0 }

local hayCache, hayEpoch = setmetatable({}, { __mode = "k" }), nil
local function plainLower(t)
    t = tostring(t or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return string.lower(t)
end
local function memberName(a)
    local m = a and A().member(a)
    return (m and m.name) or a or ""
end
-- The words a row is searched in (kept per object until the data changes).
local function hay(obj, build)
    local h = hayCache[obj]
    if h then return h end
    UI.filterStats.hay = UI.filterStats.hay + 1
    h = plainLower(build())
    hayCache[obj] = h
    return h
end
function UI.ticketHay(v)
    return hay(v, function() return UI.destText(v) .. " " .. memberName(v.leader) end)
end
function UI.workerHay(w, author)
    return hay(w, function()
        return UI.workerDest(w) .. " " .. UI.workerQuests(w) .. " " .. memberName(author)
    end)
end
local function searchPass(h)
    local q = UI.filter.search
    return q == "" or h:find(q, 1, true) ~= nil
end
local function kindPass(isDungeon, isQuest, isRaid)
    local k = UI.filter.kind
    return k == "all" or (k == "dungeon" and isDungeon and not isRaid) or (k == "quest" and isQuest)
        or (k == "raid" and isRaid) or false
end
local function raidId(id) return id ~= nil and ns.AdventureData.category(id) == "raid" end
function UI.ticketPass(v)
    if not kindPass(v.dungeon ~= nil, v.dungeon == nil or #(v.quests or {}) > 0, raidId(v.dungeon)) then return false end
    if UI.filter.room and UI.tab ~= "ended" and (v.closed or v.full or not (v.state == "open" or v.state == "final")) then
        return false
    end
    return searchPass(UI.ticketHay(v))
end
function UI.workerPass(w, author)
    local ids, raid, other = UI.dungeonIds(w), false, false
    for _, id in ipairs(ids) do if raidId(id) then raid = true else other = true end end
    if not kindPass(other, #UI.questIds(w) > 0, raid) then return false end
    return searchPass(UI.workerHay(w, author))
end
function UI.lfgPass(r)
    if not kindPass(not raidId(r.dungeon), false, raidId(r.dungeon)) then return false end
    return searchPass(hay(r, function()
        return UI.destText({ dungeon = r.dungeon, quests = {} }) .. " " .. tostring(r.leader or "") .. " " .. tostring(r.name or "")
    end))
end
function UI.filtersOn()
    local f = UI.filter
    return f.search ~= "" or f.kind ~= "all" or f.room or UI.zoneFilter ~= nil
end
local function zoneKey()
    if not UI.zoneFilter then return "" end
    local z = {}
    for k in pairs(UI.zoneFilter) do z[#z + 1] = tostring(k) end
    table.sort(z)
    return table.concat(z, "\1")
end
function UI.setSearch(text)
    local q = plainLower(text)
    q = q:gsub("^%s+", ""):gsub("%s+$", "")
    if q == UI.filter.search then return false end
    UI.filter.search = q
    UI.refresh()
    return true
end
function UI.setKind(kind)
    if kind ~= "dungeon" and kind ~= "quest" and not (kind == "raid" and ns.AdventureData.has("raid")) then kind = "all" end
    if kind == UI.filter.kind then return false end
    UI.filter.kind = kind
    if UI.kindDrop then UI.kindDrop.setValue(kind) end
    UI.refresh()
    return true
end
function UI.setRoom(on)
    UI.filter.room = on and true or false
    if UI.roomBox then UI.roomBox.set(UI.filter.room) end
    UI.refresh()
end
-- Every filter off (a jump to a ticket the filters hide: 我的業務, a notice).
function UI.clearFilters()
    UI.filter.search, UI.filter.kind, UI.filter.room = "", "all", false
    UI.zoneFilter = nil
    if UI.zoneButton then UI.zoneButton.selected = nil end
    if UI.searchBox then UI.searchBox:SetText(""); UI.searchBox.gfText = "" end
    if UI.kindDrop then UI.kindDrop.setValue("all") end
    if UI.roomBox then UI.roomBox.set(false) end
end

local pageCache = {}
function UI.pageRows()
    local tickets, matched = A().rowsFor()
    if hayEpoch ~= tickets then
        for k in pairs(hayCache) do hayCache[k] = nil end
        hayEpoch = tickets
    end
    local mine = A().myWorker()
    local L = ns.NativeLFG
    local lfgRes = L and L.results or nil
    local workers = A().workers()
    -- GF-035-D: with 跨公會 on the outside rows change on their own (no cache).
    if A().xgOn() then return UI.buildPageRows(tickets, matched, mine) end
    local f = UI.filter
    local key = table.concat({ UI.tab, zoneKey(), f.kind, tostring(f.room), f.search }, "\2")
    local pc = pageCache
    if pc.out and pc.tickets == tickets and pc.matched == matched and pc.mine == mine and pc.lfg == lfgRes
        and pc.key == key and pc.workers == workers then
        UI.filterStats.hits = UI.filterStats.hits + 1
        return pc.out
    end
    local out = UI.buildPageRows(tickets, matched, mine)
    pc.out, pc.tickets, pc.matched, pc.mine, pc.lfg, pc.key, pc.workers = out, tickets, matched, mine, lfgRes, key, workers
    UI.filterStats.built = UI.filterStats.built + 1
    return out
end
function UI.forgetPage() pageCache.out = nil end

function UI.buildPageRows(tickets, matched, mine)
    local out = {}
    local ended = UI.tab == "ended"
    local my = S().selfAuthor()
    if mine and (mine.closed == true) == ended and UI.workerPass(mine, my) then
        out[#out + 1] = { header = tex("worker", 20) .. " 我的職工單" }
        out[#out + 1] = { myWorker = mine }
    end
    local list = {}
    for _, r in ipairs(tickets) do
        if (r.view.closed == true) == ended and zonePass({ UI.zoneOf(r.view) }) and UI.ticketPass(r.view) then list[#list + 1] = r end
    end
    if #list > 0 then
        out[#out + 1] = { header = tex("adventure", 20) .. " 冒險單" }
        for _, r in ipairs(list) do out[#out + 1] = r end
    end
    if not ended and A().xgOn() then UI.xgAddRows(out) end -- GF-035-D
    if ended then return out end
    local shown = {}
    for _, r in ipairs(matched) do
        if zonePass(workerZones(r.w)) and UI.workerPass(r.w, r.worker) then shown[#shown + 1] = r end
    end
    if #shown > 0 then
        out[#out + 1] = { header = tex("worker", 20) .. " 職工單" }
        for _, r in ipairs(shown) do r.isWorker = true; out[#out + 1] = r end
    end
    -- GF-002-I (R-17.17): every other open worker ticket too (with its quests), after the matching ones.
    local others = {}
    for _, r in ipairs(UI.otherWorkers(matched)) do
        if zonePass(workerZones(r.otherWorker)) and UI.workerPass(r.otherWorker, r.worker) then others[#others + 1] = r end
    end
    if #others > 0 then
        out[#out + 1] = { header = tex("worker", 20) .. " 全部職工" }
        for _, r in ipairs(others) do out[#out + 1] = r end
    end
    -- GF-002-G: groups in the game's group finder for my dungeons (the last search).
    local lfg = UI.lfgRows()
    if #lfg > 0 and not UI.zoneFilter then
        local pass = {}
        for _, r in ipairs(lfg) do if UI.lfgPass(r) then pass[#pass + 1] = r end end
        if #pass > 0 then
            out[#out + 1] = { header = ns.GameIcons.markup("lfg", 20) .. " 尋求組隊" }
            for _, r in ipairs(pass) do out[#out + 1] = { lfg = r } end
        end
    end
    return out
end

-- GF-035-D (X2, contract §6.2): with 跨公會 on, after the guild's tickets:
-- my tickets without a guild, the outside signups on my 不限定 tickets, and the
-- tickets from outside (the filter row, the black list, the source tag).
UI.XG_HEAD = { own = " 我的冒險單（不限定）", signups = " 公會外報名", tickets = " 公會外的冒險單" }
function UI.xgAddRows(out)
    local Adv = A()
    local X = ns.CrossGuild
    if not (X and Adv.xgOn()) then return out end
    local function section(key, rows)
        if #rows == 0 then return end
        out[#out + 1] = { header = tex("adventure", 20) .. UI.XG_HEAD[key], xgHead = key }
        for _, r in ipairs(rows) do out[#out + 1] = r end
    end
    local own = {}
    if ns.guildState() == "none" then
        for _, it in ipairs(Adv.xgOwnViews()) do
            local v = it.view
            if not v.closed and zonePass({ UI.zoneOf(v) }) and UI.ticketPass(v) then own[#own + 1] = { xgOwn = v } end
        end
    end
    section("own", own)
    local signups = {}
    for _, it in ipairs(Adv.xgMine()) do
        for _, s in ipairs(Adv.xgSignupsFor(it.e.id)) do signups[#signups + 1] = { xgSignup = s, xgTicket = nil, ticket = it.view } end
    end
    section("signups", signups)
    local tickets = {}
    for _, it in ipairs(X.items("T", { filter = true })) do
        local v = Adv.xgView(it)
        if zonePass({ UI.zoneOf(v) }) and UI.ticketPass(v) then tickets[#tickets + 1] = { xgTicket = it, xgView = v } end
    end
    section("tickets", tickets)
    return out
end

-- GF-002-I (R-17.17): the open worker tickets of others not already listed as
-- matching mine; online first, then by name order.
function UI.otherWorkers(matched)
    local listed = {}
    for _, r in ipairs(matched or {}) do listed[r.worker] = true end
    local my = S().selfAuthor()
    local out = {}
    for a, w in pairs(A().workers()) do
        if a ~= my and not listed[a] then out[#out + 1] = { otherWorker = w, worker = a } end
    end
    table.sort(out, function(x, y)
        if x.otherWorker.online ~= y.otherWorker.online then return x.otherWorker.online end
        return x.worker < y.worker
    end)
    return out
end

-- The dungeons I care about now: my worker ticket's and my open tickets'.
function UI.myDungeons()
    local set, any = {}, false
    local w = A().myWorker()
    if w and w.closed then w = nil end
    for _, d in ipairs(w and w.dungeons or {}) do set[d] = true; any = true end
    local my = S().selfAuthor()
    for _, v in pairs(A().all()) do
        if v.leader == my and not v.closed and v.dungeon then set[v.dungeon] = true; any = true end
    end
    return any and set or nil
end
function UI.lfgRows()
    local L = ns.NativeLFG
    if not (L and L.available() and L.results) then return {} end
    local set = UI.myDungeons()
    if not set then return {} end
    return L.resultsFor(set)
end

-- The buttons a viewer gets on a ticket (R-6.3 – R-7.3, R-4.7, R-4.9).
function UI.buttonsFor(v)
    local my = S().selfAuthor()
    local out = {}
    if v.leader == my then
        if A().part().reopen[v.id] then return { "reopen", "dismiss" } end
        -- GF-002-I (R-17.5, R-17.7): 成行 steps back; the other ends reopen.
        if v.state == "done" then return { "back" } end
        if v.closed then return { "reopen" } end
        -- GF-002-H (R-16.8, R-16.15): 定案 first (several slots), then 組隊 (it only invites,
        -- R-17.3), then 完成 once 成團. GF-UI-A §2.4: 移除 and 退回 are in the right-click menu.
        if not v.formed then out[#out + 1] = "edit" end -- GF-002-G (成團: the right-click menu still has it)
        if #v.pending > 0 then out[#out + 1] = "approve" end
        if not v.final and #(v.slots or {}) > 1 then out[#out + 1] = "finalize"
        else out[#out + 1] = "form" end
        if v.formed then out[#out + 1] = "done" end
        return out
    end
    if v.closed then return out end
    for _, i in ipairs(v.invited) do if i.a == my then return { "accept", "refuse" } end end
    for _, list in ipairs({ v.members, v.waitlist, v.pending }) do
        for _, x in ipairs(list) do
            if x.a == my then
                -- GF-002-H (R-16.5): change my slots while the leader has not finalized one.
                if not v.final and #(v.slots or {}) > 1 then return { "slots", "withdraw" } end
                return { "withdraw" }
            end
        end
    end
    if not v.departed then out[#out + 1] = "apply" end
    return out
end

UI.BUTTON = {
    apply = { icon = "apply", tip = "申請" }, withdraw = { icon = "no", tip = "撤回" },
    accept = { icon = "yes", tip = "接受" }, refuse = { icon = "no", tip = "拒絕" },
    approve = { icon = "yes", tip = "同意" }, form = { icon = "group", tip = "組隊" },
    done = { icon = "yes", tip = "完成" }, remove = { icon = "no", tip = "移除" },
    reopen = { icon = "reopen", tip = "重開" }, dismiss = { icon = "no", tip = "不要" },
    invite = { icon = "invite", tip = "邀請" }, edit = { icon = "edit", tip = "編輯" },
    finalize = { icon = "final", tip = "定案" }, slots = { icon = "today", tip = "時段" }, -- GF-002-H
    back = { icon = "back", tip = "退回" }, -- GF-002-I (R-17.7)
}
-- GF-UI-N: 編輯 is GameIcons' "edit" (a pencil and a note), the one 編輯 / 修改 mark of the toolkit.
UI.GAME.edit = "edit"

-- GF-071-A: a game party holds 5; 組隊 only sends the invitations (it never turns
-- the party into a raid), so a ticket of more than 5 says so on 組隊's tooltip.
UI.FORM_RAID_NOTE = "超過 5 人：遊戲的小隊最多 5 人。前 4 位進隊後，請用遊戲的隊伍選單轉成團隊，再按一次組隊邀請其他人。"
function UI.formNote(v)
    local _, n = UI.slotList(v)
    if (n or 0) > 5 then return ns.L(UI.FORM_RAID_NOTE) end
    return nil
end

-- Press a ticket button. Returns a result (tests).
function UI.press(v, button, owner)
    local Adv = A()
    local r
    if button == "apply" and #(v.slots or {}) > 1 and not v.final then
        -- GF-002-H (R-16.5): tick the slots I can make (those matching my worker ticket first).
        local w = Adv.myWorker()
        local pre = w and Adv.overlapSlots(v, w.slots) or {}
        if #pre == 0 then for _, sl in ipairs(v.slots) do pre[#pre + 1] = sl.id end end
        if owner then
            UI.slotChooser(owner, { title = "申請", slots = v.slots, counts = v.slotCounts, selected = pre, multi = true,
                button = tex("apply", 18) .. " 申請", onDone = function(ids) Adv.worker(v.id, "apply", ids); UI.refresh() end })
            return "slots"
        end
        r = Adv.worker(v.id, "apply", pre)
    elseif button == "slots" then
        local mine
        for _, list in ipairs({ v.members, v.waitlist, v.pending }) do
            for _, x in ipairs(list) do if x.a == S().selfAuthor() then mine = x end end
        end
        local pre = (mine and mine.slots) or {}
        if not (mine and mine.slots) then for _, sl in ipairs(v.slots) do pre[#pre + 1] = sl.id end end
        UI.slotChooser(owner, { title = "時段", slots = v.slots, counts = v.slotCounts, selected = pre, multi = true,
            button = tex("yes", 18) .. " 儲存", onDone = function(ids) Adv.worker(v.id, "apply", ids); UI.refresh() end })
        return "slots"
    elseif button == "finalize" then
        -- R-16.7 / R-16.8: each slot with its signups per role; pick one.
        local best, n = nil, -1
        for _, sl in ipairs(v.slots) do
            local c = v.slotCounts[sl.id]
            if c and c.total > n then best, n = sl.id, c.total end
        end
        UI.slotChooser(owner, { title = "定案", slots = v.slots, counts = v.slotCounts, selected = { best }, multi = false,
            button = tex("final", 18) .. " 定案", onDone = function(ids) if ids[1] then Adv.leader(v.id, "finalize", ids[1]) end; UI.refresh() end })
        return "finalize"
    elseif button == "apply" then
        -- R-6.3: show the ticket's time first; ✓ confirms.
        if owner then
            return ns.showMenu(owner, { { text = UI.timeText(v) .. "  " .. tex("yes") .. " 申請", fn = function()
                Adv.worker(v.id, "apply"); UI.refresh()
            end } }) and "confirm" or "none"
        end
        r = Adv.worker(v.id, "apply")
    elseif button == "edit" then UI.openTicket(v); return "edit"
    elseif button == "withdraw" then r = Adv.worker(v.id, "withdraw")
    elseif button == "accept" then r = Adv.worker(v.id, "accept")
    elseif button == "refuse" then r = Adv.worker(v.id, "refuse")
    elseif button == "approve" then r = Adv.leader(v.id, "approve", v.pending[1] and v.pending[1].a)
    elseif button == "form" then r = Adv.form(v.id)
    elseif button == "done" then r = Adv.leader(v.id, "done")
    elseif button == "remove" then
        -- GF-019-B (D-022): 移除 ends the whole ticket: asks first.
        return UI.askRemove(v) and "confirm" or "none"
    elseif button == "back" then r = Adv.leader(v.id, "back")
    elseif button == "reopen" and not Adv.part().reopen[v.id] then
        -- GF-002-I (R-17.5): the same contents, a new time: the ticket window opens on it.
        UI.openTicket(v, "reopen")
        return "reopen"
    elseif button == "reopen" then r = Adv.reopen(v.id)
    elseif button == "dismiss" then Adv.dismissReopen(v.id); r = true
    end
    UI.refresh()
    return r
end

-- R-6.4 / R-16.5: invite a worker; with several slots, for the ones that fit them.
function UI.invite(v, a, w, owner)
    local Adv = A()
    if v.final or #(v.slots or {}) <= 1 then
        local r = Adv.leader(v.id, "invite", a, v.final and { v.final } or nil)
        UI.refresh()
        return r
    end
    local pre = Adv.overlapSlots(v, w and w.slots or {})
    if #pre == 0 then for _, sl in ipairs(v.slots) do pre[#pre + 1] = sl.id end end
    if not owner then local r = Adv.leader(v.id, "invite", a, pre); UI.refresh(); return r end
    UI.slotChooser(owner, { title = "邀請", slots = v.slots, counts = v.slotCounts, selected = pre, multi = true,
        button = tex("invite", 18) .. " 邀請", onDone = function(ids) Adv.leader(v.id, "invite", a, ids); UI.refresh() end })
    return "slots"
end

-- GF-060-A: the right-click menu on someone else's ticket (empty here; RaidUI adds to it).
function UI.otherMenu(v) return {} end

-- Leader's menu on their own ticket: kick, approve, the admission mode (R-4.5, R-6.6).
function UI.leaderMenu(v)
    local items = {}
    local Adv = A()
    -- GF-002-I: closed tickets: 退回 (成行) or 重開; open ones also step back and 移除 here.
    if v.closed then
        if v.state == "done" then
            items[#items + 1] = { text = tex("back") .. " 退回", fn = function() UI.press(v, "back") end }
        else
            items[#items + 1] = { text = tex("reopen") .. " 重開", fn = function() UI.press(v, "reopen") end }
        end
        return items
    end
    items[#items + 1] = { text = tex("edit") .. " 編輯", fn = function() UI.openTicket(v) end } -- GF-FIX-D: through tex()
    -- GF-021-B (D-023): 邀請 (招募中 / 已定案) and 撤回 for each unanswered invitation.
    if Adv.canInviteTo(v) then
        items[#items + 1] = { text = tex("invite") .. " 邀請", fn = function() UI.openInvite(v) end }
    end
    for _, i in ipairs(v.invited or {}) do
        local mm = Adv.member(i.a)
        items[#items + 1] = { text = tex("no") .. " 撤回邀請 " .. (mm and ns.shortName(mm.name) or "?"), fn = function() UI.uninvite(v, i.a) end }
    end
    if v.state == "formed" or (v.state == "final" and #(v.slots or {}) > 1) then
        items[#items + 1] = { text = tex("back") .. " 退回", fn = function() UI.press(v, "back") end }
    end
    items[#items + 1] = { text = tex("no") .. " 移除", fn = function() UI.press(v, "remove") end }
    for _, m in ipairs(v.pending) do
        local mm = Adv.member(m.a)
        items[#items + 1] = { text = tex("yes") .. " " .. (mm and ns.shortName(mm.name) or "?"), fn = function() Adv.leader(v.id, "approve", m.a); UI.refresh() end }
    end
    for _, list in ipairs({ v.members, v.waitlist }) do
        for _, m in ipairs(list) do
            local mm = Adv.member(m.a)
            items[#items + 1] = { text = tex("no") .. " " .. (mm and ns.shortName(mm.name) or "?"), fn = function() Adv.leader(v.id, "kick", m.a); UI.refresh() end }
        end
    end
    items[#items + 1] = { text = tex(v.mode == "c" and "direct" or "consent") .. " " .. (v.mode == "c" and "直接錄取" or "團長同意"),
        fn = function() Adv.leader(v.id, "mode", v.mode == "c" and "a" or "c"); UI.refresh() end }
    -- GF-035-D (contract §11): 不限定 <-> 只在公會內, and a name taken from outside out again.
    if Adv.xgOn() and ns.guildState() == "guild" then
        items[#items + 1] = { text = tex("any") .. " " .. (v.xg and "改成只在公會內" or "改成不限定"),
            fn = function() Adv.xgSetScope(v.id, v.xg and "g" or "x"); UI.refresh() end }
    end
    for _, name in ipairs(v.external or {}) do
        items[#items + 1] = { text = tex("no") .. " 公會外 " .. name,
            fn = function() Adv.xgRemoveExternalName(v.id, name); UI.refresh() end }
    end
    return items
end

local function iconButton(parent, size, key, tip, onClick, label)
    local b = ns.OrdersUI.iconButton(parent, size, UI.ICON[key] or key, tip, onClick, label)
    if UI.GAME[key] then ns.GameIcons.set(b.tex, UI.GAME[key]) else cropRaw(b.tex, UI.ICON[key] or key) end
    return b
end
UI.iconButton = iconButton
local function setButtonIcon(b, key)
    if UI.GAME[key] then return ns.GameIcons.set(b.tex, UI.GAME[key]) end
    local path = UI.ICON[key] or key
    local ok = Icons.set(b.tex, path)
    if ok then cropRaw(b.tex, path) end
    return ok
end

-- Row columns. Line 1: art, name, time, seats, leader. Line 2: details, the state
-- badge (GF-002-I, R-17.11: x = 640 on every row), buttons (GF-UI-A §2.4: from 740).
-- GF-UI-N (owner 0.16.12: 「角色文字沒有對齊」): the leader's class icon and line 2's
-- first button icon start on one line (cls = buttons) and are one size (ROW_ICON),
-- so the leader's name and the first button's name start on one line too (who).
-- GF-UI-P (owner 2026-11-28): every button on a row is the same outlined text button
-- (UI.textStyle, UI.ACTION_W wide), 刪除 / 移除 too; 刪除 ends at the row's right edge.
UI.ACTION_W = 76
UI.COL = { dest = 22, name = 76, time = 290, seats = 530, cls = 756, who = 756 + 28 + 4, whoW = 160,
    detail = 76, detailW = 552, badge = 640, buttons = 756, delete = UI.ROW_WIDTH - UI.ACTION_W }
UI.BUTTON_GAP = 8
-- GF-021-B2 (owner 2026-12-04): 邀請 on my own 招募中 / 已定案 rows sits on line 1, left of
-- 刪除 (line 2 is full with 編輯 / 同意 / 組隊); my own name there gets the room left.
UI.COL.invite = UI.COL.delete - UI.BUTTON_GAP - UI.ACTION_W
UI.COL.whoInviteW = UI.COL.invite - UI.BUTTON_GAP - UI.COL.who
UI.INVITE_TIP = "邀請公會成員加入這張冒險單"
UI.DEST_ICON = 44
-- GF-UI-P (GF-UI-O notes §3: 「清單列圖示大小種類太多」): a row's icons come in these
-- sizes only: the art 44, the leader's class 28 (ns.ROW_ICON), the small marks 20
-- (❗, seats, the state badge: Widgets.BADGE_ICON) and the icons inside its words 18
-- (UI.TEXT_ICON; the 在線／離線 mark on the class icon is one of those).
UI.ROW_SMALL = 20
UI.TEXT_ICON = 18
-- GF-UI-Q (owner 0.16.19: 「撤回按鈕與人名稍微有點間隔比較好看」): a row's text
-- buttons are 24 high (was 28: line 1's class icon and line 2's buttons touched
-- at the row's middle); line 2's buttons sit 2 px lower and line 1's 刪除 2 px
-- higher, so there are 4 px between the leader's class icon and a button below
-- it, and 8 px between 刪除 and a button below it.
UI.ACTION_H = 24
UI.ACTION_Y1, UI.ACTION_Y2 = UI.LINE1 + 2, UI.LINE2 - 2

local function newRow(i)
    local C = UI.COL
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(UI.ROW_WIDTH, ROW_HEIGHT)
    row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints()
    -- GF-UI-A §2.4 item 6: ❗ 20 px, between the two lines, on the art's middle line.
    row.att = row:CreateTexture(nil, "ARTWORK"); row.att:SetSize(UI.ROW_SMALL, UI.ROW_SMALL); row.att:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.dest = row:CreateTexture(nil, "ARTWORK"); row.dest:SetSize(UI.DEST_ICON, UI.DEST_ICON)
    row.dest:SetPoint("LEFT", row, "LEFT", C.dest + 4, 0)
    local function text(x, w, y, font)
        local fs = row:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT)
        fs:SetPoint("LEFT", row, "LEFT", x, y); fs:SetWidth(w); fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
        return fs
    end
    row.name = text(C.name, C.time - C.name - 8, UI.LINE1, ns.FIELD_FONT)
    row.time = text(C.time, C.seats - C.time - 8, UI.LINE1)
    -- GF-UI-N: how wide a time text is in this row's font (UI.rowTimeText).
    row.measureTime = function(s)
        row.time:SetText(s)
        local fs = row.time
        local w = ns.num((fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth()) or 0
        return w > 0 and w or ns.labelWidth(s)
    end
    row.roles = text(C.seats, C.cls - C.seats - 8, UI.LINE1)
    row.detail = text(C.detail, C.detailW, UI.LINE2)
    -- GF-002-C item 2: one icon per seat, bright when taken, grey when open.
    row.slots = {}
    for k = 1, UI.MAX_SLOTS do
        local s = row:CreateTexture(nil, "ARTWORK")
        s:SetSize(UI.ROW_SMALL, UI.ROW_SMALL)
        s:SetPoint("LEFT", row, "LEFT", C.seats + (k - 1) * (UI.ROW_SMALL + 2), UI.LINE1)
        s:Hide()
        row.slots[k] = s
    end
    row.cls = row:CreateTexture(nil, "ARTWORK"); row.cls:SetSize(ns.ROW_ICON, ns.ROW_ICON); row.cls:SetPoint("LEFT", row, "LEFT", C.cls, UI.LINE1)
    -- GF-UI-P: the 在線／離線 mark sits inside line 1 (it reached 4 px into line 2's first button).
    row.off = row:CreateTexture(nil, "OVERLAY"); row.off:SetSize(UI.TEXT_ICON, UI.TEXT_ICON); row.off:SetPoint("BOTTOMRIGHT", row.cls, "BOTTOMRIGHT", 4, 0)
    row.who = text(C.who, C.whoW, UI.LINE1)
    -- GF-002-I (R-17.11): the state badge; the mouse over it shows the ✓✗ checklist.
    row.badge = ns.Widgets.statusBadge(row)
    row.badge:SetPoint("LEFT", row, "LEFT", C.badge, UI.LINE2)
    row.badge:Hide()
    row.buttons = {}
    UI.ROW_BUTTON_X = C.buttons
    for k = 1, 4 do
        local b = iconButton(row, ns.ROW_ICON, "yes", nil)
        UI.textStyle(b, true) -- GF-UI-P: text buttons only
        b:SetPoint("LEFT", row, "LEFT", UI.ROW_BUTTON_X, UI.ACTION_Y2) -- laid out one after another (fillRow)
        row.buttons[k] = b
    end
    -- GF-002-J (owner 0.14.0): 刪除 on my own tickets, at the far right of line 1 (confirmed first).
    -- GF-UI-N (owner 0.16.12): my worker ticket's 移除 sits in the same place (row.deleteFn).
    row.delete = iconButton(row, ns.ROW_ICON, "no", "刪除", nil, "刪除")
    UI.textStyle(row.delete, true) -- GF-UI-P: the same text button as the others
    row.delete:SetPoint("LEFT", row, "LEFT", UI.COL.delete, UI.ACTION_Y1)
    row.delete.action = "delete"
    row.delete:SetScript("OnClick", function()
        if row.deleteFn then return row.deleteFn() end
        if row.view then UI.askDelete(row.view) end
    end)
    row.delete:Hide()
    -- GF-021-B2: 邀請 (Adv.canInviteTo only), the same text button; it opens the 邀請 window.
    row.invite = iconButton(row, ns.ROW_ICON, "invite", "邀請", nil, "邀請")
    UI.textStyle(row.invite, true)
    row.invite.tipLines = { "邀請", UI.INVITE_TIP }
    row.invite:SetPoint("LEFT", row, "LEFT", UI.COL.invite, UI.ACTION_Y1)
    row.invite.action = "invite"
    row.invite:SetScript("OnClick", function() if row.view then UI.openInvite(row.view) end end)
    row.invite:Hide()
    row.head = row:CreateFontString(nil, "ARTWORK", ns.Theme.FONT.header or ns.FIELD_FONT); row.head:SetPoint("LEFT", row, "LEFT", 6, 0)
    -- GF-016: the row 我的業務 opened (UI.focus). GF-UI-G: the chosen look (the olive
    -- fill and the brass 1 px frame); the mouse over a row lightens it a little.
    row.focusMark = ns.Theme.fill(row, ns.Theme.C.selFill, "BACKGROUND", 1)
    row.focusEdges = ns.Theme.border(row, ns.Theme.C.selLine, "BORDER")
    row.focusMark:Hide(); row.focusEdges.show(false)
    row.hoverFill = ns.Theme.fill(row, ns.Theme.C.hover, "BACKGROUND", 2)
    row.hoverFill:Hide()
    row:EnableMouse(true)
    if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    row:SetScript("OnMouseUp", function(self, mouse)
        local v = self.view
        if v and v.leader == S().selfAuthor() and mouse == "RightButton" then
            ns.showMenu(self, UI.leaderMenu(v))
        elseif v and mouse == "RightButton" and not v.closed then
            -- GF-060-A: someone else's ticket (RaidUI adds 名單 for a 團本管理者).
            local items = UI.otherMenu(v)
            if items and #items > 0 then ns.showMenu(self, items) end
        end
        -- GF-UI-J: a worker ticket taller than the screen: a click shows it all, scrolling.
        if self.workerTip and mouse ~= "RightButton" and UI.workerTipTooTall(self.workerTip.lines) then
            GameTooltip:Hide()
            UI.openWorkerDetail(self.workerTip.lines)
        end
    end)
    row:SetScript("OnEnter", function(self)
        -- GF-UI-J: a worker ticket's row: everything it holds (the row cuts it to 「+N」).
        if self.workerTip then return UI.workerTooltip(self, self.workerTip.lines) end
        local v = self.view
        if not v then return end
        local lines = UI.ticketTooltip(v)
        for _, l in ipairs(UI.peopleLines(v)) do lines[#lines + 1] = l end -- GF-FIX-ADV
        if #lines == 0 then return end
        ns.Widgets.rowTip(self) -- GF-UI-P: next to the mouse, beside the row
        for _, l in ipairs(lines) do GameTooltip:AddLine(l, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:HookScript("OnEnter", function(self) if not self.isHeader then self.hoverFill:Show() end end)
    row:HookScript("OnLeave", function(self) self.hoverFill:Hide() end)
    rowWidgets[i] = row
    return row
end

local function fillWho(row, a, name)
    local m = a and A().member(a)
    if m and Icons.setClassIcon(row.cls, m.classToken) then row.cls:Show() else row.cls:Hide() end
    row.who:SetText(m and ns.shortName(m.name) or ns.shortName(name or "?"))
    local c = Icons.classColor(m and m.classToken)
    row.who:SetTextColor(c[1], c[2], c[3])
end

-- A worker's dungeons / quests as ordered lists: my own (Adv.myWorker: lists) or
-- anyone's (Adv.workers: sets with dungeonList / questList).
local function dungeonIds(w) return w.dungeonList or (w.dungeons and w.dungeons[1] ~= nil and w.dungeons) or {} end
local function questIds(w)
    if w.questList then return w.questList end
    local q = w.quests or {}
    if q[1] ~= nil or next(q) == nil then return q end
    local out = {}
    for id in pairs(q) do out[#out + 1] = id end
    table.sort(out, function(x, y) return tostring(x) < tostring(y) end)
    return out
end
UI.dungeonIds, UI.questIds = dungeonIds, questIds

-- "死礦、影牙、黑澗淵 +8"
function UI.workerDest(w)
    local list = dungeonIds(w)
    local names = {}
    for i, d in ipairs(list) do if i <= 3 then names[#names + 1] = ns.AdventureData.short(d) end end
    local text = table.concat(names, "、")
    if #list > 3 then text = text .. " +" .. (#list - 3) end
    if text == "" then text = UI.workerQuestLine(w) end
    return text
end
-- GF-002-H (R-16.29): the chosen quests by name (+N), or 日誌全部 N.
function UI.workerQuests(w, max)
    if w.allQuests then return "日誌全部" .. (w.questCount and (" " .. w.questCount) or "") end
    local list = questIds(w)
    -- GF-002-J (R-17.21): whole zones first ("貧瘠之地 全區").
    local zones = w.zoneList or (type(w.zones) == "table" and w.zones[1] ~= nil and w.zones) or {}
    if #zones > 0 then
        local rest = #zones - 1 + #list
        return zones[1] .. " 全區" .. (rest > 0 and (" +" .. rest) or "")
    end
    if #list == 0 then return "" end
    return UI.questsText(list, w.questNames, nil, max or 2)
end
-- GF-002-I (R-17.17): the quest icon, the first quest's name and +N (or 日誌全部 N);
-- ❗ first when a quest of it is in my log too.
function UI.workerShares(w)
    if w.allQuests then return false end
    local log = A().questLog() or {}
    for _, q in ipairs(questIds(w)) do if log[tonumber(q) or q] then return true end end
    return false
end
function UI.workerQuestLine(w)
    local q = UI.workerQuests(w, 1)
    if q == "" then return "" end
    return (UI.workerShares(w) and (tex("attention", 18) .. " ") or "") .. tex("quest", 18) .. " " .. q
end
function UI.workerDetail(w)
    local parts = {}
    local list = dungeonIds(w)
    if #list > 3 then
        local rest = {}
        for i = 4, #list do rest[#rest + 1] = ns.AdventureData.short(list[i]) end
        parts[#parts + 1] = table.concat(rest, "、")
    end
    if #list > 0 then
        local q = UI.workerQuestLine(w)
        if q ~= "" then parts[#parts + 1] = q end
    end
    return table.concat(parts, "   ")
end
-- A worker's slots: the first two, then "+N" (GF-002-H: up to 5).
function UI.slotsText(slots)
    local out = {}
    for i, sl in ipairs(slots or {}) do
        if i <= 2 then out[#out + 1] = UI.slotText(sl) end
    end
    local text = table.concat(out, "  ")
    if #(slots or {}) > 2 then text = text .. "  +" .. (#slots - 2) end
    return text
end
-- GF-002-J (owner 0.14.0: 「職責用遊戲同款圓形圖示、不要文字」): role icons only (the
-- one exception to the 2-4 character rule); their names stay in the tooltips.
function UI.rolesName(main, alt)
    return tex(main or "d", 22) .. (alt and ("  " .. tex(alt, 18)) or "")
end
function UI.needText(need)
    local parts = {}
    for _, r in ipairs(A().ROLES) do
        local n = need and need[r]
        if n and n > 0 then parts[#parts + 1] = tex(r, 20) .. " " .. n end
    end
    return #parts > 0 and ("缺 " .. table.concat(parts, "  ")) or ""
end

-- GF-002-I (R-17.11): how the checklist writes times and the button to press.
function UI.whyFormat(it)
    if it.span then return UI.spanText(it.span[1], it.span[2]) end
    if it.at then return UI.startText(it.at) end
    return nil
end
function UI.whyAction(key)
    local spec = UI.BUTTON[key]
    if not spec then return nil end
    return tex(spec.icon, 16) .. " " .. spec.tip
end
UI.WHY_OPTS = { format = function(it) return UI.whyFormat(it) end, action = function(k) return UI.whyAction(k) end }
-- GF-FIX-D (review 中-9): one read of my party per page draw (layoutRows), not per row.
local passOpts
function UI.why(v) return A().whyState(v, passOpts) end
-- The checklist lines (tests and the 完成 button): Widgets.checklistLines with this page's formats.
function UI.whyLines(why) return ns.Widgets.checklistLines(why, UI.WHY_OPTS) end

-- GF-UI-G (owner trial): 密語 and 申請 in a row are thin outlined text buttons of one
-- width (UI.ACTION_W), so the action column lines up from row to row.
UI.TEXT_ACTIONS = { whisper = true, apply = true, lfgApply = true }
function UI.textStyle(b, on)
    local T = ns.Theme
    if on then
        if not b.gfTextEdges then
            b.gfTextFill = T.fill(b, T.C.fill, "BACKGROUND")
            b.gfTextEdges = T.border(b, T.C.line, "BORDER")
            b.gfTextText = ns.freeText(b:CreateFontString(nil, "ARTWORK", T.FONT.button))
            b.gfTextText:SetPoint("CENTER", b, "CENTER", 0, 0)
        end
        b.textStyle = true
        b.tex:Hide()
        b:SetSize(UI.ACTION_W, UI.ACTION_H) -- GF-UI-Q: 24 (was BUTTON_H - 2)
        b.gfWidth = UI.ACTION_W
        b.gfTextText:SetText(b.tip or ""); b.gfTextText:Show()
        b.gfTextFill:Show(); b.gfTextEdges.show(true)
        if b.label then b.label:SetText(""); b.label:Hide() end
        b.fieldNamed = b.tip -- its name is the word inside the frame
    elseif b.textStyle then
        b.textStyle = false
        b:SetSize(ns.ROW_ICON, ns.ROW_ICON)
        b.gfWidth = ns.ROW_ICON
        b.gfTextText:Hide(); b.gfTextFill:Hide(); b.gfTextEdges.show(false)
        b.fieldNamed = nil
        -- GF-UI-N (owner 0.16.12): a row that showed 密語 / 申請 (a text button) and is
        -- reused for a ticket kept its icon hidden: 編輯 came out as a bare word.
        b.tex:Show()
    end
    return b
end

-- GF-FIX-D (review 中-9): a row button's scripts are set once; what it does is
-- on the button (a ticket button: the ticket and the action; others: a function).
local function buttonEnter(self)
    if self.why then ns.Widgets.checklistTooltip(self, self.why, UI.WHY_OPTS); return end
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(self.tip)
    if self.tipNote then GameTooltip:AddLine(self.tipNote, 1, 0.82, 0, true) end -- GF-071-A
    GameTooltip:Show()
end
local function buttonClick(self, ...)
    if self.gfView then return UI.press(self.gfView, self.action, self) end
    if self.gfFn then return self.gfFn(self, ...) end
end
local function setButtons(row, list)
    for k, b in ipairs(row.buttons) do
        local spec = list[k]
        if spec then
            setButtonIcon(b, spec.icon); b.tip = spec.tip; b.action = spec.action
            ns.OrdersUI.setLabel(b, spec.tip) -- GF-002-D: the name next to the icon
            UI.textStyle(b, true) -- GF-UI-P: every row button is a text button
            -- GF-002-H (R-16.16): 完成 glows inside the destination.
            b.glowing = spec.glow == true
            if spec.glow then b.sel:Show(); b.shine:Show() else b.sel:Hide(); b.shine:Hide() end
            -- GF-UI-A §1.7: 完成 shows the same ✓✗ checklist as the badge.
            b.why = spec.why
            b.tipNote = spec.note -- GF-071-A: a second line in the tooltip
            b.gfView, b.gfFn = spec.view, spec.fn
            if not b.gfRowScripts then
                b:SetScript("OnEnter", buttonEnter)
                b:SetScript("OnClick", buttonClick)
                b.gfRowScripts = true
            end
            b:Show()
        else b:Hide(); b.action = nil; b.why = nil; b.tipNote = nil; b.gfView = nil; b.gfFn = nil end
    end
    UI.flowButtons(row)
end

-- GF-002-I: a row greyed out (過期, 已結案 ...): grey names, grey art.
local function grey(row, on)
    if row.dest.SetDesaturated then row.dest:SetDesaturated(on) end
    row.dest:SetAlpha(on and 0.6 or 1)
    if on then
        row.name:SetTextColor(0.5, 0.5, 0.5)
        row.time:SetTextColor(0.5, 0.5, 0.5)
    else
        local tc = ns.Theme.C.text
        row.time:SetTextColor(tc[1], tc[2], tc[3])
    end
end

local workerTipMeta = { __index = function(t, k)
    if k ~= "lines" then return nil end
    local lines = UI.workerTooltipLines(t.w, t.author)
    rawset(t, "lines", lines)
    return lines
end }
-- A worker ticket's row (mine, matching one of my tickets, or anyone's): R-17.17.
local function fillWorker(row, w, author)
    local ds = dungeonIds(w)
    if ds[1] then ns.GameIcons.set(row.dest, ns.GameIcons.dungeonKey(ds[1])) else ns.GameIcons.set(row.dest, "quest") end
    row.name:SetText(UI.workerDest(w))
    row.time:SetText(#(w.slots or {}) > 1 and UI.rowTimeText({ slots = w.slots }, nil, row.measureTime) or UI.slotsText(w.slots)) -- GF-UI-N
    row.roles:SetText(UI.rolesName(w.main, w.alt))
    row.detail:SetText(UI.workerDetail(w))
    fillWho(row, author)
    row.badge.set(A().whyWorker(w), UI.WHY_OPTS)
    grey(row, w.closed == true)
    -- GF-FIX-D (review 中-9): the tooltip lines are worked out when first read (the mouse over the row).
    row.workerTip = setmetatable({ w = w, author = author }, workerTipMeta)
end

---------------------------------------------------------------------------
-- GF-UI-J (owner, 0.16.2): a worker ticket's row shows 「監獄、基地」, one quest
-- and 「+3」; the mouse over it shows everything the ticket itself holds, in
-- groups (who, roles, dungeons, zones, quests, slots), every +N spelled out.
-- The tooltip goes to the side of the row with room. Taller than the screen:
-- a click on the row opens the same lines in a window that scrolls.
---------------------------------------------------------------------------

-- Lines { text, color = { r, g, b }, head = true for a group name }.
function UI.workerTooltipLines(w, author)
    local out = {}
    local C = ns.Theme.C
    local function add(text, color, head) out[#out + 1] = { text = text, color = color or C.text, head = head } end
    local function group(name) add(name, C.title, true) end
    local m = author and A().member(author)
    local cc = Icons.classColor(m and m.classToken)
    add((m and m.name) or ns.shortName(author or "?"), { cc[1], cc[2], cc[3] }, true)
    local why = A().whyWorker(w)
    local status = (w.online == false and author ~= S().selfAuthor()) and "離線" or "在線"
    add(((m and m.class) and (m.class .. "  ") or "") .. status .. "  " .. why.name, C.sub)
    group("職責")
    add(tex(w.main or "d", 18) .. " " .. (UI.ROLE_NAME[w.main or "d"] or "") ..
        (w.alt and ("   副 " .. tex(w.alt, 16) .. " " .. (UI.ROLE_NAME[w.alt] or "")) or ""))
    local ds = dungeonIds(w)
    if #ds > 0 then
        group("地城")
        for _, id in ipairs(ds) do
            local info = ns.AdventureData.byId[id]
            add(((info and info.name) or tostring(id)) .. "  " .. UI.levelText(id))
        end
    end
    local zones = w.zoneList or (type(w.zones) == "table" and w.zones[1] ~= nil and w.zones) or {}
    if #zones > 0 then
        group("區域")
        for _, z in ipairs(zones) do add(z .. " 全區") end
    end
    local qs = questIds(w)
    if w.allQuests or #qs > 0 then
        group("任務")
        if w.allQuests then add("日誌全部" .. (w.questCount and (" " .. w.questCount) or "")) end
        for _, q in ipairs(qs) do
            local name, lv = UI.questName(q, w.questNames)
            local mark = UI.levelMark(lv)
            add(name .. (mark ~= "" and ("  " .. mark) or ""))
        end
    end
    local slots = w.slots or {}
    if #slots > 0 then
        group("時段")
        for _, sl in ipairs(slots) do
            local len = (sl.d and sl.d > 0) and ("   預計 " .. UI.lengthText(sl.d)) or "" -- GF-014-03: the whole length
            add(UI.slotText(sl, 16) .. len)
        end
    end
    return out
end

-- GF-014-03: a slot's length in full: "2 小時" / "1 小時 30 分" / "45 分" (never rounded).
function UI.lengthText(d)
    d = math.floor((tonumber(d) or 0) / 60 + 0.5)
    local h, m = math.floor(d / 60), d % 60
    if h > 0 and m > 0 then return h .. " 小時 " .. m .. " 分" end
    if h > 0 then return h .. " 小時" end
    return m .. " 分"
end

-- GF-014-03: the screen in UIParent units (nil when unknown). At UI scale s the
-- game's UIParent is 768 / s high and as wide as the aspect ratio makes it:
-- 1280x720 and 1920x1080 are both 1365x768 at 1.0 and 2133x1200 at 0.64.
UI.SCREEN_MARGIN = 16
function UI.screenSize()
    local w = ns.num((UIParent and UIParent.GetWidth and UIParent:GetWidth()))
    local h = ns.num((UIParent and UIParent.GetHeight and UIParent:GetHeight()))
    if not (w and h and w >= 300 and h >= 300) then return nil end
    return w, h
end
-- A floating window on the screen whole: clamped, and smaller (SetScale) when
-- it is larger than the screen. w, h: the size the caller just gave it.
function UI.fitScreen(f, w, h)
    if not f then return f end
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    local W, H = UI.screenSize()
    local s = 1
    if W and w and h and w > 0 and h > 0 then
        local m = 2 * UI.SCREEN_MARGIN
        s = math.min(1, (W - m) / w, (H - m) / h)
    end
    if f.SetScale then f:SetScale(s) end
    f.gfFit = { w = w, h = h, scale = s, clamped = true }
    return f
end

-- How many tooltip lines fit on the screen (UIParent's height; 768 when unknown).
UI.TIP_LINE_H = 18
function UI.workerTipMaxLines()
    local h = ns.num((UIParent and UIParent.GetHeight and UIParent:GetHeight()))
    if not h or h < 300 then h = 768 end
    return math.floor((h - 60) / UI.TIP_LINE_H)
end
function UI.workerTipTooTall(lines) return #(lines or {}) > UI.workerTipMaxLines() end

-- Which side of the owner has room: right of it on the left half of the screen,
-- left of it on the right half; above it on the lower half, below on the upper.
function UI.tipAnchor(owner)
    local x, y
    if owner.GetCenter then x, y = owner:GetCenter() end
    x, y = ns.num(x), ns.num(y)
    local w = ns.num((UIParent and UIParent.GetWidth and UIParent:GetWidth()))
    local h = ns.num((UIParent and UIParent.GetHeight and UIParent:GetHeight()))
    if not (x and y and w and h and w >= 300 and h >= 300) then return "TOPLEFT", "BOTTOMLEFT" end
    local s, u = ns.num((owner:GetEffectiveScale())), ns.num((UIParent:GetEffectiveScale()))
    if s and u and u > 0 then x, y = x * s / u, y * s / u end
    local vert = y < h / 2 and "BOTTOM" or "TOP"
    local ownerV = vert == "BOTTOM" and "TOP" or "BOTTOM"
    if x > w / 2 then return vert .. "RIGHT", ownerV .. "RIGHT" end
    return vert .. "LEFT", ownerV .. "LEFT"
end

function UI.workerTooltip(owner, lines)
    if not (owner and lines and #lines > 0) then return nil end
    -- GF-UI-P (owner 2026-11-28: it sat at the window's right edge, over the buttons):
    -- next to the mouse, beside the row (Widgets.rowTip); UI.tipAnchor stays for other callers.
    local place = ns.Widgets.rowTip(owner)
    local p = place and place.point
    local max = UI.workerTipMaxLines()
    local tall = #lines > max
    local n = tall and (max - 1) or #lines
    for i = 1, n do
        local l = lines[i]
        GameTooltip:AddLine(l.text, l.color[1], l.color[2], l.color[3])
    end
    if tall then
        local c = ns.Theme.C.title
        GameTooltip:AddLine(tex("arrow", 16) .. " +" .. (#lines - n) .. "  點列看全部", c[1], c[2], c[3])
    end
    if GameTooltip.SetClampedToScreen then GameTooltip:SetClampedToScreen(true) end
    GameTooltip:Show()
    return p, tall
end

-- The full lines in a window that scrolls (ESC, a click outside or the X closes it).
UI.DETAIL_NAME = "GreenFangToolkit_WorkerDetail"
UI.DETAIL_W, UI.DETAIL_H = 460, 520
local detail
function UI.openWorkerDetail(lines)
    if not detail then
        local T = ns.Theme
        local f = CreateFrame("Frame", UI.DETAIL_NAME, UIParent)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:SetFrameStrata("TOOLTIP")
        if f.SetFrameLevel then f:SetFrameLevel(60) end
        T.formPanel(f)
        f:SetSize(UI.DETAIL_W, UI.DETAIL_H)
        f:EnableMouse(true)
        if f.SetClampedToScreen then f:SetClampedToScreen(true) end
        ns.escRegister(f, ns.ESC_LEVEL.grid)
        ns.Widgets.closeButton(f)
        local sc = ns.createFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        sc:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -36)
        sc:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -34, 14)
        local content = CreateFrame("Frame", nil, sc)
        content:SetSize(UI.DETAIL_W - 60, 1)
        sc:SetScrollChild(content)
        if sc.EnableMouseWheel then sc:EnableMouseWheel(true) end
        f.scroll, f.content, f.texts = sc, content, {}
        f:Hide()
        detail = f
    end
    local f = detail
    for i, l in ipairs(lines or {}) do
        local fs = f.texts[i]
        if not fs then
            fs = ns.freeText(f.content:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            fs:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -(i - 1) * (UI.TIP_LINE_H + 2))
            f.texts[i] = fs
        end
        fs:SetFontObject(l.head and (ns.Theme.FONT.header or ns.FIELD_FONT) or ns.LABEL_FONT)
        fs:SetText(l.text)
        fs:SetTextColor(l.color[1], l.color[2], l.color[3])
        fs:Show()
    end
    for i = #(lines or {}) + 1, #f.texts do f.texts[i]:Hide() end
    -- GF-014-03: as wide as the widest line (nothing cut, the 時段 lengths
    -- included) and never larger than the screen; the lines scroll.
    local widest = 0
    for i = 1, #(lines or {}) do
        local fs = f.texts[i]
        local wd = ns.num((ns.measure and ns.measure(fs)) or (fs.GetStringWidth and fs:GetStringWidth())) or 0
        if wd > widest then widest = wd end
    end
    local W, H = UI.screenSize()
    local m = 2 * UI.SCREEN_MARGIN
    local fw = math.max(UI.DETAIL_W, math.ceil(widest) + 80)
    local fh = math.min(UI.DETAIL_H, math.max(200, #(lines or {}) * (UI.TIP_LINE_H + 2) + 60))
    if W then fw, fh = math.min(fw, W - m), math.min(fh, H - m) end
    f:SetSize(fw, fh)
    f.content:SetWidth(fw - 60)
    f.contentWidth, f.widest = fw - 60, widest
    f.content:SetHeight(math.max(1, #(lines or {}) * (UI.TIP_LINE_H + 2)))
    if f.scroll.SetVerticalScroll then f.scroll:SetVerticalScroll(0) end
    f.lines = lines
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    UI.fitScreen(f, fw, fh)
    f:Show()
    return f
end
function UI.workerDetailFrame() return detail end

local function plainDest(v)
    return (UI.destText(v):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""))
end

-- GF-UI-N: the far-right line-1 button of a row: 刪除 (a ticket, fn nil: confirmed
-- first) or 移除 (my worker ticket).
function UI.setDelete(row, name, action, fn)
    row.delete.tip, row.delete.action, row.deleteFn = name, action, fn
    UI.textStyle(row.delete, true) -- GF-UI-P: its word inside the frame
    row.delete:Show()
end

-- GF-035-D: a cross-guild row. The source tag (X0's label) and the colour of
-- its name; the buttons: 報名／取消報名 and 黑名單 (outside tickets), 收／候補／
-- 不收 and 黑名單 (outside signups on my ticket), 移除 (my ticket without a guild).
UI.XG_DECISION = { k = "團長已收", w = "候補", r = "團長不收", x = "已撤回" }
UI.XG_ANSWER = { k = "收", w = "候補", r = "不收" }
local function colorCode(name)
    local c = ns.COLOR[name] or ns.COLOR.white
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255))
end
UI.xgColorCode = colorCode
function UI.xgNeedText(need)
    if need and need.any then return need.any > 0 and ("缺 " .. tex("any", 20) .. " " .. need.any) or "" end
    return UI.needText(need)
end
function UI.xgStatus(my)
    if not my then return nil end
    if my.st == "x" then return my.d == "x" and "已撤回" or "撤回中" end
    return my.d and UI.XG_DECISION[my.d] or "已申請，等團長回覆"
end
function UI.xgApply(it)
    local _, token = ns.call(UnitClass, "player")
    local main = A().myRoles(token)
    local w = A().myWorker()
    return A().xgApply(it.author, it.id, (w and not w.closed and w.main) or main)
end
function UI.fillXg(row, data)
    local Adv, X = A(), ns.CrossGuild
    row.off:Hide(); row.cls:Hide()
    grey(row, false)
    local function blackButton(author)
        return { icon = "no", tip = "黑名單", action = "xgBlack",
            fn = function() ns.CrossGuildUI.askBlack(author, function() UI.refresh() end) end }
    end
    if data.xgOwn then
        local v = data.xgOwn
        row.xg = v
        UI.setDest(row.dest, v, true)
        row.name:SetText(UI.destText(v))
        row.time:SetText(UI.rowTimeText(v, nil, row.measureTime))
        row.roles:SetText(UI.roleText(v))
        local ext = v.external and ("   " .. tex("any", 18) .. " 公會外：" .. table.concat(v.external, "、")) or ""
        row.detail:SetText(UI.detailText(v) .. ext)
        row.who:SetText(ns.shortName(X.myKey() or "")); ns.setTextColor(row.who, "white")
        setButtons(row, {})
        UI.setDelete(row, "移除", "xgCancel", function() Adv.xgCancelOwn(v.id); UI.refresh() end)
        return
    end
    if data.xgSignup then
        local it, v = data.xgSignup, data.ticket
        local r = it.rec or {}
        row.xg = it
        UI.setDest(row.dest, v, true)
        row.name:SetText(UI.destText(v))
        local slots = {}
        local set = Adv.decodeIds(r.sx)
        for _, sl in ipairs(v.slots or {}) do if not set or set[sl.id] then slots[#slots + 1] = sl end end
        row.time:SetText(UI.slotsText(slots))
        row.roles:SetText(UI.rolesName(r.role))
        row.who:SetText(it.short); ns.setTextColor(row.who, it.color)
        row.detail:SetText(colorCode(it.color) .. it.label .. "|r" .. (r.d and ("   " .. UI.XG_DECISION[r.d]) or ""))
        local list = {}
        for _, d in ipairs({ "k", "w", "r" }) do
            if r.d ~= d then
                list[#list + 1] = { icon = d == "k" and "yes" or d == "w" and "wait" or "no", tip = UI.XG_ANSWER[d],
                    action = "xg-" .. d, fn = function() Adv.xgDecide(it.id, it.author, d); UI.refresh() end }
            end
        end
        list[#list + 1] = blackButton(it.author)
        setButtons(row, list)
        return
    end
    local it, v = data.xgTicket, data.xgView
    row.xg = it
    UI.setDest(row.dest, v, true)
    row.name:SetText(UI.destText(v))
    row.time:SetText(UI.rowTimeText(v, nil, row.measureTime))
    row.roles:SetText(UI.xgNeedText(v.need))
    row.who:SetText(it.short); ns.setTextColor(row.who, it.color)
    local my = Adv.xgMySignup(it.author, it.id)
    local parts = { colorCode(it.color) .. it.label .. "|r" }
    if (v.ext or 0) > 0 then parts[#parts + 1] = tex("any", 18) .. " 公會外 " .. v.ext end
    local status = UI.xgStatus(my)
    if status then parts[#parts + 1] = colorCode("gold") .. status .. "|r" end
    local d = UI.detailText(v)
    if d ~= "" then parts[#parts + 1] = d end
    row.detail:SetText(table.concat(parts, "   "))
    local list = {}
    if it.relayed then
        -- contract §8: a relayed copy is not the leader's word (T is never relayed; kept safe).
    elseif my and my.st == "a" then
        list[#list + 1] = { icon = "no", tip = "撤回", action = "xgWithdraw",
            fn = function() Adv.xgWithdraw(it.author, it.id); UI.refresh() end }
    else
        list[#list + 1] = { icon = "apply", tip = "申請", action = "xgApply",
            fn = function() UI.xgApply(it); UI.refresh() end }
    end
    list[#list + 1] = blackButton(it.author)
    setButtons(row, list)
end

local function fillRow(row, data, i)
    -- GF-UI-A §1.8: one zebra for every page (Core's ns.stripe, GF-UI-B).
    -- GF-UI-G: the warm row pair of the theme (#272822 / #2E2D25).
    ns.Theme.stripe(row.bg, i)
    local parts = { row.att, row.dest, row.name, row.time, row.roles, row.cls, row.who, row.detail }
    row.view, row.mine, row.lfg, row.worker, row.why, row.workerTip = nil, nil, nil, nil, nil, nil
    row.xg = nil -- GF-035-D
    row.delete:Hide(); row.deleteFn = nil
    row.invite:Hide(); row.who:SetWidth(UI.COL.whoW) -- GF-021-B2
    for _, s in ipairs(row.slots) do s:Hide() end
    row.badge:Hide()
    row.isHeader = data.header ~= nil
    if data.header then
        row.hoverFill:Hide()
        for _, w in ipairs(parts) do w:Hide() end
        row.off:Hide()
        for _, b in ipairs(row.buttons) do b:Hide() end
        row.head:SetText(data.header); row.head:Show()
        return
    end
    row.head:Hide()
    for _, w in ipairs(parts) do w:Show() end
    -- GF-UI-G: gold is for the chosen, headers and the main action; names are the main text colour.
    local tc = ns.Theme.C.text
    row.name:SetTextColor(tc[1], tc[2], tc[3])
    grey(row, false)
    row.detail:SetText("")
    if data.attention then setIcon(row.att, "attention") else row.att:Hide() end
    if data.xgTicket or data.xgSignup or data.xgOwn then return UI.fillXg(row, data) end -- GF-035-D
    if data.myWorker then
        -- My own worker ticket (GF-002-F): visible, editable, removable.
        -- GF-002-I (R-17.10): once over: grey, 已結案, 重開 (same contents, new slots).
        local w = data.myWorker
        row.mine = w
        fillWorker(row, w, S().selfAuthor())
        row.off:Hide()
        if w.closed then
            setButtons(row, {
                { icon = "reopen", tip = "重開", action = "reopen-worker", fn = function() UI.openWorker("reopen") end },
            })
        else
            setButtons(row, {
                { icon = "edit", tip = "編輯", action = "edit", fn = function() UI.openWorker() end },
            })
        end
        -- GF-UI-N: 移除 where a ticket's 刪除 is (line 1, far right), not among line 2's buttons.
        UI.setDelete(row, "移除", "unregister", function() A().removeWorker(); UI.refresh() end)
        return
    end
    if data.lfg then
        -- A group in the game's group finder (the last search) for one of my dungeons.
        local r = data.lfg
        row.lfg = r
        ns.GameIcons.set(row.dest, ns.GameIcons.dungeonKey(r.dungeon, true)) -- GF-002-K3
        row.name:SetText(UI.destText({ dungeon = r.dungeon, quests = {} }))
        row.time:SetText(tex("now") .. " 現在  " .. tex("any", 18) .. " " .. (r.members or 0))
        row.roles:SetText(UI.needText(r.need))
        row.detail:SetText(r.comment ~= "" and ("|cffd0d0d0" .. r.comment .. "|r") or r.name)
        fillWho(row, nil, r.leader)
        row.off:Hide()
        local list = {}
        if ns.GuildAdmin and ns.GuildAdmin.canWhisper() and r.leader ~= "" then
            list[#list + 1] = { icon = "invite", tip = "密語", action = "whisper", fn = function() ns.GuildAdmin.whisper({ name = r.leader }) end }
        end
        if ns.NativeLFG.canApply() then
            local w = A().myWorker()
            list[#list + 1] = { icon = "apply", tip = "申請", action = "lfgApply", fn = function()
                local _, token = ns.call(UnitClass, "player")
                local main, alt = A().myRoles(token)
                ns.NativeLFG.apply(r, w and w.main or main, w and w.alt or alt)
            end }
        end
        setButtons(row, list)
        return
    end
    if data.isWorker or data.otherWorker then
        -- A worker matching one of my tickets: invite (R-6.4); or anyone's (R-17.17).
        local w = data.w or data.otherWorker
        row.worker = data.worker
        fillWorker(row, w, data.worker)
        if data.isWorker then
            -- Line 1 names the ticket it matches; the worker's quests stay on line 2 (R-17.17).
            local v = data.ticket
            UI.setDest(row.dest, v, true) -- GF-002-K3
            row.name:SetText(UI.destText(v))
            if #dungeonIds(w) == 0 then row.detail:SetText(UI.workerQuestLine(w)) end
        end
        if w.online then setIcon(row.off, "online") else setIcon(row.off, "offline") end
        if data.isWorker then
            local v = data.ticket
            setButtons(row, { { icon = "invite", tip = "邀請", action = "invite",
                fn = function(self) UI.invite(v, data.worker, w, self) end } })
        else setButtons(row, {}) end
        return
    end
    local v = data.view
    row.view = v
    UI.setDest(row.dest, v, true) -- GF-002-K3
    row.name:SetText(UI.destText(v))
    row.time:SetText(UI.rowTimeText(v, nil, row.measureTime))
    local why = UI.why(v)
    row.why = why
    row.badge.set(why, UI.WHY_OPTS)
    -- GF-002-I (R-17.5): ended rows are grey (過期 / 未成行 / 取消); 成行 keeps its colors.
    grey(row, v.closed and v.state ~= "done")
    row.roles:SetText("")
    local seats, seatCount = UI.slotList(v)
    if v.closed or seatCount > UI.MAX_SLOTS then
        -- Closed: the state is the badge's (R-17.11). R-17.16: 10 / 20 / 40 people get
        -- the numbers per role instead of an icon per seat.
        row.roles:SetText(UI.roleText(v))
    else
        for k, sl in ipairs(seats) do
            local s = row.slots[k]
            if not s then break end
            ns.GameIcons.set(s, UI.GAME[sl.role])
            if s.SetDesaturated then s:SetDesaturated(not sl.filled) end
            s:SetAlpha(sl.filled and 1 or 0.45)
            s.filled = sl.filled
        end
    end
    row.detail:SetText(UI.detailText(v))
    fillWho(row, v.leader)
    -- R-4.7: the leader is offline (委託者離線中).
    if v.leaderOffline then setIcon(row.off, "offline") else row.off:Hide() end
    local list = {}
    for _, name in ipairs(UI.buttonsFor(v)) do
        local spec = UI.BUTTON[name]
        list[#list + 1] = { icon = spec.icon, tip = spec.tip, action = name, view = v,
            glow = name == "done" and A().inDestination(v), why = name == "done" and why or nil,
            note = name == "form" and UI.formNote(v) or nil }
    end
    setButtons(row, list)
    -- GF-002-J: 刪除 on my own tickets (confirmed first).
    if v.leader == S().selfAuthor() then UI.setDelete(row, "刪除", "delete", nil) end -- its OnClick is set once (newRow)
    -- GF-021-B2: 邀請 where the right-click menu has it (招募中 / 已定案, mine).
    if A().canInviteTo(v) then row.invite:Show(); row.who:SetWidth(UI.COL.whoInviteW) end
end

-- GF-002-J (owner 0.14.0): 刪除 one of my tickets, after a confirmation.
function UI.askDelete(v)
    return ns.Widgets.confirm(tex("no", 18) .. " 刪除：" .. plainDest(v), function()
        A().deleteTicket(v.id)
        UI.refresh()
    end)
end
-- GF-019-B: 移除 (cancel the ticket) after a confirmation; the workers are told.
UI.REMOVE_ASK = " 移除冒險單：%s？報名的人會看到已取消，之後只能重開成新的一張"
function UI.askRemove(v)
    return ns.Widgets.confirm(tex("no", 18) .. string.format(UI.REMOVE_ASK, plainDest(v)), function()
        A().leader(v.id, "cancel", "manual")
        UI.refresh()
    end)
end
-- 清除 on 已結束: every ended ticket of mine, my closed worker ticket and my completion log.
function UI.askClear()
    return ns.Widgets.confirm(tex("no", 18) .. " 清除已結束和成行紀錄", function()
        A().clearEnded()
        UI.refresh()
    end)
end

-- GF-002-E: the row buttons follow each other by their measured names (line 2).
-- GF-UI-P: one width each (UI.ACTION_W); a button that would pass the row's right
-- edge is not shown (at most 3 are ever asked for: 756 + 3 × 76 + 2 × 8 = 1000 ≤ 1030).
function UI.flowButtons(row)
    local x = UI.ROW_BUTTON_X
    for _, b in ipairs(row.buttons) do
        if b:IsShown() then
            local w = ns.OrdersUI.buttonSpan(b)
            if x + w > UI.ROW_WIDTH then
                b:Hide()
            else
                b:ClearAllPoints()
                b:SetPoint("LEFT", row, "LEFT", x, UI.ACTION_Y2)
                b.flowX = x
                x = x + w + UI.BUTTON_GAP
            end
        end
    end
end

-- GF-FIX-D (review 中-9): scrolling inside the same rows (the same first row,
-- the same list, the same focus) changes nothing: no row is filled again.
-- UI.refresh passes force: the data may be new.
local laid = {}
function UI.layoutStats() return laid end
function UI.layoutRows(force)
    if not scroll then return end
    local offset = ns.num((scroll:GetVerticalScroll())) or 0
    local h = ns.num((scroll:GetHeight())) or 0
    if h <= 0 then h = 420 end
    local count = math.ceil(h / ROW_HEIGHT) + 1
    local first = math.max(1, math.floor(offset / ROW_HEIGHT) + 1)
    if not force and laid.rows == shownRows and laid.first == first and laid.count == count and laid.focus == UI.focusId then
        return
    end
    laid.rows, laid.first, laid.count, laid.focus = shownRows, first, count, UI.focusId
    laid.fills = (laid.fills or 0) + 1
    local okP, party = pcall(A().partyAuthors)
    passOpts = okP and { party = party } or nil
    for k = 1, math.max(count, #rowWidgets) do
        local i = first + k - 1
        local data = k <= count and shownRows[i] or nil
        local row = rowWidgets[k] or (data and newRow(k)) or nil
        if row then
            if data then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
                fillRow(row, data, i)
                local focused = data.view and UI.focusId ~= nil and data.view.id == UI.focusId
                if focused then row.focusMark:Show() else row.focusMark:Hide() end
                row.focusEdges.show(focused)
                row:Show()
            else row:Hide(); row.view = nil; row.mine = nil; row.lfg = nil end
        end
    end
    passOpts = nil
end
function UI.rowFrames() return rowWidgets end
function UI.scrollFrame() return scroll end
function UI.shownRows() return shownRows end

---------------------------------------------------------------------------
-- GF-016 (GPT review): 我的業務 opens the ticket itself. locate(id) gives the
-- tab that lists it ("active" / "ended"; pure: no frames needed) or nil when
-- the page does not list it (removed, past the keep time, or deleted here).
-- focus(id) switches to that tab, lifts a 區域 filter that hides it, scrolls
-- to it and lights it. A missing id changes nothing: false, "missing".
---------------------------------------------------------------------------

UI.focusId = nil
function UI.locate(id)
    if id == nil then return nil end
    local tickets = A().rowsFor()
    for _, r in ipairs(tickets) do
        if r.view.id == id then return r.view.closed == true and "ended" or "active", r.view end
    end
    return nil
end

function UI.scrollToRow(i)
    if not (scroll and i) then return end
    local h = ns.num((scroll:GetHeight())) or 0
    if h <= 0 then h = 420 end
    local total = #shownRows * ROW_HEIGHT
    local y = (i - 1) * ROW_HEIGHT - math.floor((h - ROW_HEIGHT) / 2)
    y = math.max(0, math.min(y, math.max(0, total - h)))
    scroll:SetVerticalScroll(y)
    UI.layoutRows()
end

function UI.focus(id)
    UI.closeFloating() -- GF-014-03: the jump shows the row, nothing left on top of it (drafts kept)
    local tab, v = UI.locate(id)
    if not tab then
        UI.focusId = nil
        if panel then UI.layoutRows() end
        return false, "missing"
    end
    UI.tab = tab
    if UI.zoneFilter and not zonePass({ UI.zoneOf(v) }) then
        UI.zoneFilter = nil
        if UI.zoneButton then UI.zoneButton.selected = nil end
    end
    UI.focusId = id
    if not panel then return true end
    UI.refresh()
    for i, r in ipairs(shownRows) do
        if r.view and r.view.id == id then UI.scrollToRow(i); return true end
    end
    -- GF-UI-P: a filter hides it: every filter off, then once more.
    if UI.filtersOn() then
        UI.clearFilters()
        UI.refresh()
        for i, r in ipairs(shownRows) do
            if r.view and r.view.id == id then UI.scrollToRow(i); return true end
        end
    end
    return true
end

-- R-11.3 / GF-002-C item 9: dungeon art, the number of people, the missing roles.
function UI.summaryText()
    local s = A().summary()
    if not s then return "" end
    local lack = {}
    for _, r in ipairs(A().ROLES) do if s.lack[r] then lack[#lack + 1] = tex(r, 20) end end
    return ns.GameIcons.markup(ns.GameIcons.dungeonKey(s.dungeon), 24) .. " " .. ns.AdventureData.short(s.dungeon)
        .. "  " .. tex("any", 20) .. s.count .. (#lack > 0 and ("   " .. table.concat(lack, " ")) or "")
end

function UI.refresh()
    UI.updateBadge()
    if wpopup and wpopup:IsShown() and wdraft then UI.drawWorkerTitle() end
    if UI.calendar and UI.calendar() and UI.calendar():IsShown() then UI.drawCalendar() end
    if not panel then return end
    shownRows = UI.pageRows()
    content:SetHeight(math.max(1, #shownRows * ROW_HEIGHT))
    UI.layoutRows(true)
    UI.emptyLine:SetText(#shownRows == 0 and (UI.filtersOn() and UI.EMPTY_FILTERED or "沒有冒險單") or "") -- GF-002-D
    -- GF-066-A: an empty list under a filter: 清除篩選 under the sentence.
    if UI.emptyClear then
        if #shownRows == 0 and UI.filtersOn() then UI.emptyClear:Show() else UI.emptyClear:Hide() end
    end
    -- GF-002-J: the tabs, the filter text, 清除 only on 已結束.
    for _, b in ipairs({ UI.activeTab, UI.endedTab }) do
        b.selected = b.tab == UI.tab
        if b.LockHighlight then if b.selected then b:LockHighlight() else b:UnlockHighlight() end end
    end
    if UI.zoneButton then UI.zoneButton.refreshText() end
    if UI.tab == "ended" then UI.clearButton:Show() else UI.clearButton:Hide() end
    if UI.wishButton then -- GF-060-A: 我的團本意願 on the 團本 view
        if UI.filter.kind == "raid" and ns.RaidWishUI then UI.wishButton:Show() else UI.wishButton:Hide() end
    end
    if #A().pendingInvites() > 0 then UI.nextInvite:Show() else UI.nextInvite:Hide() end
    if ns.NativeLFG and ns.NativeLFG.canSearch() then UI.lfgButton:Show() else UI.lfgButton:Hide() end
    if UI.xgBar then -- GF-035-D
        if A().xgOn() then
            UI.xgBar:Show(); UI.xgBar.refresh(); UI.xgHint:Show(); UI.xgHint.refresh()
        else UI.xgBar:Hide(); UI.xgHint:Hide() end
    end
    -- GF-UI-P: 進行中 follows the last shown button (no gap where 尋求組隊 is hidden).
    local after = UI.lfgButton:IsShown() and UI.lfgButton or UI.calendarButton
    if UI.activeTab.gfAfter ~= after then
        UI.activeTab.gfAfter = after
        UI.activeTab:ClearAllPoints()
        UI.activeTab:SetPoint("LEFT", after, "RIGHT", 24, 0)
    end
end

UI.XG_BAR_X = 130 -- right of 清除 (shown on 已結束 only)
local function build(p)
    -- GF-002-D: icon + name; GF-002-F: 16 px text, 20 px icons in the buttons.
    UI.newButton = ns.OrdersUI.textButton(p, tex("adventure", 20) .. " ＋冒險單")
    UI.newButton:SetPoint("TOPLEFT", p, "TOPLEFT", 24, -40)
    UI.newButton:SetScript("OnClick", function() UI.openTicket() end)
    UI.workerButton = ns.OrdersUI.textButton(p, tex("worker", 20) .. " ＋職工單")
    UI.workerButton:SetPoint("LEFT", UI.newButton, "RIGHT", 12, 0)
    UI.workerButton:SetScript("OnClick", function() UI.openWorker() end)
    -- GF-002-G: search the game's group finder (a click: the game allows it then).
    -- GF-UI-A §2.4 item 4: 「尋求組隊」 (the art already says search).
    UI.lfgButton = ns.OrdersUI.textButton(p, ns.GameIcons.markup("lfg", 20) .. " 尋求組隊", function()
        ns.NativeLFG.search()
    end)
    -- GF-002-H (R-16.12): the adventure calendar.
    UI.calendarButton = ns.OrdersUI.textButton(p, tex("calendar", 20) .. " 業務排程", function() UI.openCalendar() end)
    UI.calendarButton:SetPoint("LEFT", UI.workerButton, "RIGHT", 12, 0)
    UI.lfgButton:SetPoint("LEFT", UI.calendarButton, "RIGHT", 12, 0)
    -- GF-UI-A §2.4 item 4: the unnamed summary (dungeon, people, missing roles) is gone;
    -- the same is on 我的職工單. GF-002-I (R-17.13): 規則 at the right end.
    UI.rulesButton = ns.OrdersUI.textButton(p, tex("rules", 20) .. " 規則", function(self) UI.openRules(self) end)
    UI.rulesButton:SetPoint("TOPRIGHT", p, "TOPRIGHT", -24, -40)
    -- GF-002-J (R-17.22): 區域, a drop-down with check boxes (the toolkit's multi-choice button).
    UI.zoneButton = ns.multiChoiceButton(p, 120, 0, 0, function() return UI.zoneOptions() end, function()
        UI.zoneFilter = UI.zoneButton.selected -- nil = every zone
        UI.refresh()
    end, function(b)
        if not b.selected then return "區域" end
        local n = 0
        for _ in pairs(b.selected) do n = n + 1 end
        return "區域 " .. n
    end)
    -- GF-UI-P: the filter row under the buttons (as 臨時黑箱's 庫存): 搜尋, 種類, 區域, 只看有空位的.
    local FY, FX = UI.FILTER_Y, UI.FILTER_X
    UI.searchLabel = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    UI.searchLabel:SetPoint("TOPLEFT", p, "TOPLEFT", FX.searchLabel, FY - 6)
    UI.searchLabel:SetText("搜尋")
    UI.searchBox = ns.Theme.editBox(p, UI.SEARCH_W, ns.BUTTON_H)
    UI.searchBox:SetPoint("TOPLEFT", p, "TOPLEFT", FX.search, FY)
    if UI.searchBox.SetMaxLetters then UI.searchBox:SetMaxLetters(40) end
    UI.searchBox:SetScript("OnTextChanged", function(self)
        self.gfText = ns.str(self:GetText())
        ns.coalesce("adventure-search", UI.SEARCH_DELAY, function()
            if panel and panel:IsShown() then UI.setSearch(UI.searchBox.gfText) end
        end)
    end)
    UI.searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    UI.kindLabel = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    UI.kindLabel:SetPoint("TOPLEFT", p, "TOPLEFT", FX.kindLabel, FY - 6)
    UI.kindLabel:SetText("種類")
    UI.kindDrop = ns.Widgets.dropdown(p, UI.KIND_W, function(v) UI.setKind(v) end)
    UI.kindDrop:SetPoint("TOPLEFT", p, "TOPLEFT", FX.kind, FY)
    UI.kindDrop.setItems(UI.KIND_ITEMS); UI.kindDrop.setValue("all")
    UI.zoneButton:ClearAllPoints()
    UI.zoneButton:SetPoint("TOPLEFT", p, "TOPLEFT", FX.zone, FY)
    UI.roomBox = ns.checkBox(p, UI.ROOM_LABEL, FX.room, FY, function(on) UI.setRoom(on) end)
    -- R-17.23: 進行中 / 已結束 (after 尋求組隊, or after 業務排程 while it is hidden: UI.refresh).
    UI.activeTab = ns.OrdersUI.textButton(p, "進行中", function() UI.setTab("active") end)
    UI.activeTab.tab = "active"
    UI.activeTab:SetPoint("LEFT", UI.lfgButton, "RIGHT", 24, 0)
    UI.endedTab = ns.OrdersUI.textButton(p, "已結束", function() UI.setTab("ended") end)
    UI.endedTab.tab = "ended"
    UI.endedTab:SetPoint("LEFT", UI.activeTab, "RIGHT", 8, 0)
    -- 清除 (owner: test records): every ended ticket of mine and my completion log, confirmed first.
    UI.clearButton = ns.OrdersUI.textButton(p, tex("no", 20) .. " 清除", function() UI.askClear() end)
    UI.clearButton:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 24, 10)
    UI.clearButton:Hide()
    -- GF-028-C: 團隊組成規劃 without a ticket (the leader's menu on a raid ticket opens it too).
    UI.planButton = ns.OrdersUI.textButton(p, "團隊規劃", function() ns.RaidPlanUI.open() end)
    UI.planButton:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -40, 10)
    -- GF-060-A: 我的團本意願 left of it, on the 團本 view only (UI.refresh).
    UI.wishButton = ns.OrdersUI.textButton(p, "我的團本意願", function() if ns.RaidWishUI then ns.RaidWishUI.openMine() end end)
    UI.wishButton:SetPoint("RIGHT", UI.planButton, "LEFT", -10, 0)
    UI.wishButton:Hide()
    -- GF-035-D: 跨公會's filter row (同公會／其他公會／沒有公會／黑名單) and its channel
    -- hint, at the bottom; shown only while the switch is on (UI.refresh).
    local XGUI = ns.CrossGuildUI
    if XGUI then
        UI.xgBar = XGUI.filterBar(p, 0, 0, function() UI.refresh() end)
        UI.xgBar:ClearAllPoints()
        UI.xgBar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", UI.XG_BAR_X, 12)
        UI.xgBar:Hide()
        UI.xgHint = XGUI.channelHint(p)
        UI.xgHint:SetPoint("LEFT", UI.xgBar, "RIGHT", 8, 0)
        UI.xgHint:Hide()
    end
    scroll = ns.createFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, UI.LIST_Y)
    scroll:SetPoint("BOTTOMRIGHT", -40, 52)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(UI.ROW_WIDTH, 1)
    scroll:SetScrollChild(content)
    scroll:HookScript("OnVerticalScroll", function() UI.layoutRows() end)
    -- GF-UI-P (GF-UI-O notes §3: 32 px among 28s): a text button like 清除 and the top row.
    UI.nextInvite = ns.OrdersUI.textButton(p, tex("invite", 20) .. " 下一位", function() A().inviteNext(); UI.refresh() end)
    UI.nextInvite:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -310, 10)
    UI.nextInvite:Hide() -- only while names wait for a click (R-7.2 fallback)
    UI.emptyLine = p:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT)
    UI.emptyLine:SetPoint("TOP", p, "TOP", 0, -200)
    -- GF-066-A: 清除篩選 (every filter off, as UI.clearFilters; nothing saved).
    UI.emptyClear = ns.OrdersUI.textButton(p, UI.EMPTY_CLEAR, function() UI.clearFilters(); UI.refresh() end)
    UI.emptyClear:SetPoint("TOP", UI.emptyLine, "BOTTOM", 0, -12)
    UI.emptyClear:Hide()
    -- GF-014-03: the page goes (another page, the main window closed): its small
    -- windows go with it; a form keeps its draft.
    p:HookScript("OnHide", function() UI.closeFloating() end)
    panel = p
end

-- GF-035-D: without a guild the page stays closed (its one sentence) unless
-- 跨公會 is on; then it opens for the outside tickets (D-030 補充, D-031).
function UI.noGuildKey() if A().xgOn() then return nil end return "adventure" end
ns.Framework.register(setmetatable({
    id = "adventure",
    title = "冒險",
    order = 14,
    available = function() return ns.guildState() ~= "loading" end, -- GF-026-A
    create = build,
    show = function() UI.focusId = nil; pcall(A().xgSetup); A().markSeen(); UI.refresh() end,
    -- GF-014 / GF-016: 業務通知 opens this page, then focus(id) finds the row.
    focus = function(id) return UI.focus(id) end,
}, { __index = function(_, k) if k == "noGuild" then return UI.noGuildKey() end end }))

---------------------------------------------------------------------------
-- Times (R-4.2). GF-002-G: one 開始 control: 現在, any quarter today or
-- tomorrow (past midnight), or 其他日期. GF-002-H: the same picker sets each
-- slot's 長度 (不填 or 1-5 hours, R-16.2) and removes a slot.
---------------------------------------------------------------------------

-- Times every 15 minutes from now, on the player's clock (GF-002-D).
function UI.quarterTimes(from, count, step)
    step = step or 900
    local skew = UI.skew()
    local out = {}
    local t = math.ceil((from - skew) / step) * step + skew
    for i = 0, count - 1 do out[#out + 1] = t + i * step end
    return out
end
UI.DURATIONS = { 1, 2, 3, 4, 5 }
UI.MINUTES = { 0, 15, 30, 45 }
function UI.nextQuarter() return UI.quarterTimes(S().serverNow() + 1, 1)[1] end

-- The start picker: 現在, the hours of today and tomorrow (or of one other
-- day), the quarter, and 其他日期…. A menu: ESC or a click outside closes it.
UI.PICKER_NAME = "GreenFangToolkit_TimePicker"
local picker
function UI.timePicker(owner, opts)
    -- opts = { start = t or nil (現在), dayOff = n (other day) or nil, allowOther, onPick(t or nil), onOther(),
    --   GF-002-H: title, dur = hours or nil, onDur(hours or nil) (the 長度 row), onRemove() (the 移除 button) }
    if ns.Framework.closeMenu then ns.Framework.closeMenu() end
    local g = UI.grid and UI.grid()
    if g and g:IsShown() then g:Hide() end
    local O = ns.OrdersUI
    if not picker then
        picker = CreateFrame("Frame", UI.PICKER_NAME, UIParent)
        picker:SetFrameStrata("TOOLTIP")
        if picker.SetFrameLevel then picker:SetFrameLevel(60) end
        ns.makeOpaque(picker, 0)
        picker:EnableMouse(true)
        ns.escRegister(picker, ns.ESC_LEVEL.menu)
        picker.title = ns.freeText(picker:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT))
        picker.title:SetPoint("TOPLEFT", picker, "TOPLEFT", 14, -10)
        picker.title:SetText("開始")
        picker.now = O.textButton(picker, tex("now", 18) .. " 現在", function() picker.choose(nil) end, 96)
        picker.now:SetPoint("TOPLEFT", picker, "TOPLEFT", 70, -40)
        picker.dayLabels, picker.hours = {}, {}
        for i = 1, 3 do
            picker.dayLabels[i] = ns.freeText(picker:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        end
        for d = 1, 3 do
            picker.hours[d] = {}
            for h = 0, 23 do
                local b = O.textButton(picker, string.format("%02d", h), nil, nil, 40)
                b.hour, b.dayIndex = h, d
                picker.hours[d][h] = b
            end
        end
        picker.minLabel = ns.freeText(picker:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        picker.minLabel:SetText("分")
        picker.minutes = {}
        for i, m in ipairs(UI.MINUTES) do
            local b = O.textButton(picker, string.format(":%02d", m), function() picker.setMinute(m) end, nil, 52)
            b.minute = m
            picker.minutes[i] = b
        end
        -- GF-002-H (R-16.2): the length is optional: 不填 or 1-5 hours.
        picker.lenLabel = ns.freeText(picker:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        picker.lenLabel:SetText("長度")
        picker.lens = {}
        for i, h in ipairs({ false, 1, 2, 3, 4, 5 }) do
            local b = O.textButton(picker, h and (h .. " 小時") or "不填", function() picker.setLen(h or nil) end, nil, h and 76 or 64)
            b.hours = h or nil
            picker.lens[i] = b
        end
        picker.remove = O.textButton(picker, tex("no", 18) .. " 移除", function()
            picker:Hide(); if picker.opts.onRemove then picker.opts.onRemove() end
        end)
        -- GF-002-J (owner 0.14.0: the date list went off the screen): 日期 ▲ 11/27（五） ▼ steps
        -- one day at a time (today to 14 days) inside the picker; nothing opens below it.
        picker.dayField = ns.freeText(picker:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        picker.dayField:SetText("日期")
        picker.dayUp = iconButton(picker, ns.ROW_ICON, "sort_up", "前一天", function() picker.stepDay(-1) end)
        picker.dayUp.fieldNamed = "前一天"
        ns.GameIcons.set(picker.dayUp.tex, "sort_up")
        picker.dayText = ns.freeText(picker:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        picker.dayDown = iconButton(picker, ns.ROW_ICON, "sort_down", "後一天", function() picker.stepDay(1) end)
        picker.dayDown.fieldNamed = "後一天"
        ns.GameIcons.set(picker.dayDown.tex, "sort_down")
        picker.other = picker.dayDown -- 0.12.x scripts: the way to other days
        ns.Widgets.closeButton(picker)
        function picker.stepDay(n)
            local o = picker.opts
            local cur = (o.dayOff and o.dayOff >= 2) and o.dayOff or 1
            local nextOff = math.max(1, math.min(A().FUTURE_DAYS, cur + n))
            o.dayOff = nextOff >= 2 and nextOff or nil
            UI.timePicker(picker.owner, o)
        end
        picker.done = O.textButton(picker, tex("yes", 18) .. " 完成", function() picker:Hide() end, 96)
        picker:Hide()
        function picker.apply()
            local o = picker.opts
            local base = UI.dayStart(picker.sel.day)
            local t = base + picker.sel.hour * 3600 + picker.sel.minute * 60
            local first = UI.nextQuarter()
            if t < first then t = first end
            picker.sel.start = t
            o.onPick(t)
            picker.mark()
        end
        function picker.choose(t)
            picker.sel.start = t
            picker.opts.onPick(t)
            if picker.opts.onDur then picker.mark() else picker:Hide() end
        end
        function picker.setLen(h)
            picker.sel.dur = h
            if picker.opts.onDur then picker.opts.onDur(h) end
            picker.mark()
        end
        function picker.setMinute(m)
            if not picker.sel.hour then return end
            picker.sel.minute = m
            picker.apply()
        end
        function picker.mark()
            local sel = picker.sel
            for d = 1, 3 do
                for h = 0, 23 do
                    local b = picker.hours[d][h]
                    local on = sel.start ~= nil and b.day == sel.day and h == sel.hour
                    b.selected = on
                    if b.LockHighlight then if on then b:LockHighlight() else b:UnlockHighlight() end end
                end
            end
            for _, b in ipairs(picker.minutes) do
                local on = sel.start ~= nil and b.minute == sel.minute
                b.selected = on
                if b.LockHighlight then if on then b:LockHighlight() else b:UnlockHighlight() end end
            end
            picker.now.selected = sel.start == nil
            for _, b in ipairs(picker.lens) do
                local on = b.hours == sel.dur
                b.selected = on
                if b.LockHighlight then if on then b:LockHighlight() else b:UnlockHighlight() end end
            end
        end
    end
    picker.opts, picker.owner = opts, owner
    picker.title:SetText(opts.title or "開始")
    -- Which days: today and tomorrow, or the one other day.
    local days
    if opts.dayOff and opts.dayOff >= 2 then days = { opts.dayOff } else days = { 0, 1 } end
    local nowLocal = dateTable(S().serverNow() - UI.skew())
    local y = -40
    if opts.allowNow ~= false then picker.now:Show(); y = y - 40 else picker.now:Hide() end
    for i = 1, 3 do picker.dayLabels[i]:Hide(); for h = 0, 23 do picker.hours[i][h]:Hide() end end
    for i, dayOff in ipairs(days) do
        local label = picker.dayLabels[i]
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", picker, "TOPLEFT", 14, y - 6)
        label:SetText(dayOff == 0 and "今天" or dayOff == 1 and "明天" or UI.day(UI.dayStart(dayOff) + 43200))
        label:Show()
        local k = 0
        local labelW = dayOff >= 2 and ns.labelWidth(label:GetText()) + 10 or 56
        for h = 0, 23 do
            local b = picker.hours[i][h]
            -- today: only hours that still have a quarter ahead
            local okHour = not (dayOff == 0 and h < nowLocal.hour)
            if okHour then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", picker, "TOPLEFT", 14 + labelW + (k % 12) * 44, y - math.floor(k / 12) * 34)
                b.day = dayOff
                b:SetScript("OnClick", function(self)
                    picker.sel.day, picker.sel.hour, picker.sel.minute = self.day, self.hour, 0 -- an hour starts at :00
                    picker.apply()
                end)
                b:Show()
                k = k + 1
            end
        end
        y = y - math.max(1, math.ceil(k / 12)) * 34 - 6
    end
    picker.minLabel:ClearAllPoints()
    picker.minLabel:SetPoint("TOPLEFT", picker, "TOPLEFT", 14, y - 6)
    for i, b in ipairs(picker.minutes) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", picker, "TOPLEFT", 70 + (i - 1) * 58, y)
    end
    y = y - 40
    if opts.onDur then
        picker.lenLabel:ClearAllPoints()
        picker.lenLabel:SetPoint("TOPLEFT", picker, "TOPLEFT", 14, y - 6)
        picker.lenLabel:Show()
        local x = 70
        for _, b in ipairs(picker.lens) do
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", picker, "TOPLEFT", x, y); b:Show()
            x = x + b.gfWidth + 6
        end
        y = y - 40
    else
        picker.lenLabel:Hide()
        for _, b in ipairs(picker.lens) do b:Hide() end
    end
    -- 日期 ▲ date ▼ (GF-002-J): ▲ back to today / tomorrow, ▼ a day further.
    local stepX = 14
    if opts.allowOther ~= false then
        local shown = (opts.dayOff and opts.dayOff >= 2) and opts.dayOff or 0
        local d = dateTable(UI.dayStart(shown) + 43200 - UI.skew())
        picker.dayText:SetText(string.format("%d/%d（%s）", d.month, d.day, UI.WEEKDAY[d.wday]))
        picker.dayField:ClearAllPoints(); picker.dayField:SetPoint("TOPLEFT", picker, "TOPLEFT", 14, y - 6)
        picker.dayUp:ClearAllPoints(); picker.dayUp:SetPoint("TOPLEFT", picker, "TOPLEFT", 70, y + 1)
        picker.dayText:ClearAllPoints(); picker.dayText:SetPoint("TOPLEFT", picker, "TOPLEFT", 70 + ns.ROW_ICON + 8, y - 6)
        local textW = ns.labelWidth("12/30（三）")
        picker.dayDown:ClearAllPoints(); picker.dayDown:SetPoint("TOPLEFT", picker, "TOPLEFT", 70 + ns.ROW_ICON + 8 + textW + 8, y + 1)
        picker.dayField:Show(); picker.dayUp:Show(); picker.dayText:Show(); picker.dayDown:Show()
        ns.Widgets.setEnabled(picker.dayUp, shown >= 2)
        ns.Widgets.setEnabled(picker.dayDown, shown < A().FUTURE_DAYS)
        stepX = 70 + ns.ROW_ICON + 8 + textW + 8 + ns.ROW_ICON + 24
    else
        picker.dayField:Hide(); picker.dayUp:Hide(); picker.dayText:Hide(); picker.dayDown:Hide()
    end
    picker.remove:ClearAllPoints()
    picker.remove:SetPoint("TOPLEFT", picker, "TOPLEFT", stepX, y)
    if opts.onRemove then picker.remove:Show() else picker.remove:Hide() end
    picker.done:ClearAllPoints()
    picker.done:SetPoint("TOPRIGHT", picker, "TOPRIGHT", -14, y)
    y = y - 40
    picker:SetSize(14 + 56 + 12 * 44 + 14, -y + 6)
    picker.gfW, picker.gfH = 14 + 56 + 12 * 44 + 14, -y + 6
    -- The current choice.
    local sel = { start = opts.start, minute = 0, dur = opts.dur }
    if opts.start then
        local d = dateTable(opts.start - UI.skew())
        sel.day, sel.hour, sel.minute = UI.dayOffset(opts.start), d.hour, d.min - d.min % 15
    end
    picker.sel = sel
    picker.mark()
    picker:ClearAllPoints()
    picker:SetPoint("TOPLEFT", owner or UIParent, "BOTTOMLEFT", 0, -4)
    UI.fitScreen(picker, picker.gfW, picker.gfH) -- GF-014-03
    picker:Show()
    return picker
end
function UI.picker() return picker end

UI.TIME_NAME = { n = "現在", t = "今天", f = "之後" }
UI.TIME_KEY = { n = "now", t = "today", f = "future" }

---------------------------------------------------------------------------
-- New / edit adventure ticket (R-4.1 – R-4.5). GF-002-G: no full-width
-- buttons (owner: 「我不喜歡一個很長條的按鈕」), one 開始 control, editing.
---------------------------------------------------------------------------

UI.TICKET_NAME = "GreenFangToolkit_AdventurePopup"

function UI.newDraft()
    local _, token = ns.call(UnitClass, "player")
    local main = A().myRoles(token)
    -- GF-002-H: slots = { { id, now, start, dur (hours or nil = no length), dayOff } }, 1-5 (R-16.1).
    return { slots = { { now = true } }, roles = { t = 1, h = 1, d = 3 }, size = 5, tags = 0, note = "", mode = "a",
        leaderRole = main, quests = {} }
end

---------------------------------------------------------------------------
-- GF-002-H: slots in a draft (both windows). A draft slot is { id, now, start,
-- dur = hours or nil, dayOff }; the model's slot is { id, now, s, d = seconds }.
---------------------------------------------------------------------------

function UI.draftSlot(sl)
    local d = { id = sl.id, now = sl.now and true or false }
    local len = sl.d or (sl.e and sl.s and (sl.e - sl.s)) or nil
    if len and len > 0 then d.dur = math.max(1, math.min(5, math.floor(len / 3600 + 0.5))) end
    if not sl.now then
        d.start = sl.s
        local off = UI.dayOffset(sl.s)
        d.dayOff = off >= 2 and off or nil
    end
    return d
end
function UI.slotData(ds)
    return { id = ds.id, now = ds.now or nil, s = (not ds.now) and ds.start or nil, d = ds.dur and ds.dur * 3600 or nil }
end
-- For the chip text: a 現在 slot counts from now.
function UI.draftSlotView(ds)
    return { now = ds.now, s = ds.now and S().serverNow() or ds.start, d = ds.dur and ds.dur * 3600 or nil }
end
function UI.hasNow(d)
    for _, sl in ipairs(d and d.slots or {}) do if sl.now then return true end end
    return false
end

-- One slot: the 開始 picker with the 長度 row and 移除 (R-16.3).
function UI.editSlot(owner, list, i, redraw)
    local sl = list[i]
    if not sl then return nil end
    return UI.timePicker(owner, { title = "時段 " .. i, start = (not sl.now) and sl.start or nil, dayOff = sl.dayOff, dur = sl.dur,
        onPick = function(t)
            if t then
                sl.now, sl.start = false, t
                local off = UI.dayOffset(t)
                sl.dayOff = off >= 2 and off or nil -- GF-002-J: a day picked with the ▲ ▼ steps
            else sl.now, sl.start, sl.dayOff = true, nil, nil end
            redraw()
        end,
        onDur = function(h) sl.dur = h; redraw() end,
        onRemove = #list > 1 and function() table.remove(list, i); redraw() end or nil,
        onOther = function() UI.pickDay(owner, sl, redraw) end })
end

-- ＋時段: the next one a day after the last (tomorrow 20:00 after 現在), then its picker.
function UI.addSlot(list, redraw, owner)
    if #list >= A().MAX_SLOTS then return nil end
    local last = list[#list]
    local ns2 = {}
    if last and not last.now and last.start then
        local nextDay = last.start + 86400
        ns2.start = (UI.dayOffset(nextDay) <= A().FUTURE_DAYS) and nextDay or (last.start + 3600)
    else
        ns2.start = UI.dayStart(1) + 20 * 3600
    end
    ns2.now = false
    ns2.dur = last and last.dur or nil
    local off = UI.dayOffset(ns2.start)
    ns2.dayOff = off >= 2 and off or nil
    list[#list + 1] = ns2
    redraw()
    if owner then UI.editSlot(owner, list, #list, redraw) end
    return #list
end

-- The chips of a slot list (one button per slot, then ＋時段) from x, y; returns the lines used.
local function setTextWidth(b, text)
    b:SetText(text)
    b.gfWidth = ns.labelWidth(text) + 28
    b:SetSize(b.gfWidth, ns.BUTTON_H)
end
UI.setTextWidth = setTextWidth
function UI.drawSlotChips(f, list, chips, add, x, y, onChip)
    local shown = {}
    for i, ds in ipairs(list) do
        local c = chips[i]
        if not c then
            c = ns.OrdersUI.textButton(f, "", nil)
            chips[i] = c
        end
        c.slotIndex = i
        c:SetScript("OnClick", function(self) onChip(self, self.slotIndex) end)
        setTextWidth(c, UI.slotText(UI.draftSlotView(ds), 18))
        c:Show()
        shown[#shown + 1] = c
    end
    for i = #list + 1, #chips do chips[i]:Hide() end
    if #list < A().MAX_SLOTS then add:Show(); shown[#shown + 1] = add else add:Hide() end
    -- GF-UI-G: the chip being edited below is the chosen one.
    for i = 1, #list do ns.Theme.setSelected(chips[i], f.slotEditIndex == i) end
    return UI.wrapFlow(f, shown, x, y, f.width - 24, UI.CHIP_LINE, 12)
end

---------------------------------------------------------------------------
-- GF-UI-G: the time slot editor inside the form (冒險單 and 職工單 share it).
-- A click on a slot chip opens it under the 時段 row (one slot at a time; a
-- second click, 完成 or another chip closes / moves it): 開始 現在 or 指定時間,
-- 日期 (今天 / 明天 / the next days, with the real date), 開始時間 (one HH:MM
-- list every 15 minutes; today only what is still ahead) and 預計長度 (不填 or
-- 1-5 hours), and 移除. Everything goes into the form's draft; only the form's
-- 開單 / 儲存 / 登記 / 更新 saves it (the slot format and upload-api v1.6 times[]
-- are unchanged: UI.slotData). The date, the time and the chip all read the
-- same draft slot (sl.start), so they cannot disagree.
---------------------------------------------------------------------------

UI.SLOT_EDIT_LINE = 40
UI.SLOT_EDIT_H = 2 * UI.SLOT_EDIT_LINE + 16
UI.SLOT_DEFAULT_MIN = 20 * 60 -- 20:00 when a slot gets its first set time on another day

-- "11/26"
local function monthDay(t)
    local d = dateTable(t - UI.skew())
    return d.month .. "/" .. d.day, d
end
-- The days a slot can start on: today (only while a quarter is still ahead),
-- tomorrow, then each day up to Adventure.FUTURE_DAYS. value = days from today.
function UI.slotDayOptions()
    local out = {}
    local todayOpen = UI.dayOffset(UI.nextQuarter()) == 0
    for off = 0, A().FUTURE_DAYS do
        local md, d = monthDay(UI.dayStart(off) + 43200)
        local text = off == 0 and ("今天 " .. md) or off == 1 and ("明天 " .. md) or (md .. "（" .. UI.WEEKDAY[d.wday] .. "）")
        out[#out + 1] = { value = off, text = text, disabled = (off == 0 and not todayOpen) or nil }
    end
    return out
end
-- Minutes after midnight (player's clock) of a server time.
function UI.minuteOfDay(t)
    if not t then return nil end
    return math.floor((t - UI.dayStart(0, t)) / 60 + 0.5)
end
-- The start times of one day as one HH:MM list (every 15 minutes); today only
-- from the next quarter on. keep = a minute that must be listed (an older slot
-- at 20:10 shows as 20:10, not as nothing). value = minutes after midnight.
function UI.slotTimeOptions(dayOff, keep)
    local out = {}
    local base = UI.dayStart(dayOff or 0)
    local first = UI.nextQuarter()
    local seen = false
    for q = 0, 24 * 4 - 1 do
        local m = q * 15
        if keep and not seen and keep < m and keep % 15 ~= 0 then
            out[#out + 1] = { value = keep, text = string.format("%02d:%02d", math.floor(keep / 60), keep % 60) }
            seen = true
        end
        if base + m * 60 >= first then
            out[#out + 1] = { value = m, text = string.format("%02d:%02d", math.floor(m / 60), m % 60) }
            if m == keep then seen = true end
        end
    end
    if keep and not seen then
        local item = { value = keep, text = string.format("%02d:%02d", math.floor(keep / 60), keep % 60) }
        local at = #out + 1
        for i, it in ipairs(out) do if it.value > keep then at = i; break end end
        table.insert(out, at, item)
    end
    return out
end
UI.SLOT_LEN_OPTIONS = { { value = 0, text = "不填" }, { value = 1, text = "1 小時" }, { value = 2, text = "2 小時" },
    { value = 3, text = "3 小時" }, { value = 4, text = "4 小時" }, { value = 5, text = "5 小時" } }

-- What the editor shows for a draft slot: { now, day, minute, len } (all from sl).
function UI.slotFields(sl)
    if not sl then return nil end
    local out = { now = sl.now == true, len = sl.dur or 0 }
    if not sl.now and sl.start then
        out.day = UI.dayOffset(sl.start)
        out.minute = UI.minuteOfDay(sl.start)
    end
    return out
end

-- Draft changes (pure on the slot; the caller redraws).
local function setStart(sl, t)
    local first = UI.nextQuarter()
    if t < first then t = first end
    sl.now, sl.start = false, t
    local off = UI.dayOffset(t)
    sl.dayOff = off >= 2 and off or nil
    return sl
end
function UI.slotSetNow(sl, on)
    if on then
        if sl.start then sl.lastStart = sl.start end
        sl.now, sl.start, sl.dayOff = true, nil, nil
    elseif sl.now or not sl.start then
        local back = sl.lastStart
        sl.lastStart = nil
        setStart(sl, (back and back >= UI.nextQuarter()) and back or UI.nextQuarter())
    end
    return sl
end
function UI.slotSetDay(sl, dayOff)
    local m = (not sl.now and sl.start) and UI.minuteOfDay(sl.start) or UI.SLOT_DEFAULT_MIN
    return setStart(sl, UI.dayStart(dayOff) + m * 60)
end
function UI.slotSetMinute(sl, m)
    local off = (not sl.now and sl.start) and UI.dayOffset(sl.start) or 0
    return setStart(sl, UI.dayStart(off) + m * 60)
end
function UI.slotSetLength(sl, h)
    sl.dur = (h and h > 0) and h or nil
    return sl
end

-- The editor of form f: f.slotListFn() gives the draft's slots, f.slotRedraw() redraws the form.
function UI.slotEditor(f)
    if f.slotEdit then return f.slotEdit end
    local O, T = ns.OrdersUI, ns.Theme
    local e = CreateFrame("Frame", nil, f)
    e:SetSize(f.width - f.controlX - 24, UI.SLOT_EDIT_H)
    e.fill = T.fill(e, T.C.rowB, "BACKGROUND")
    e.edges = T.border(e, T.C.line, "BORDER")
    e:Hide()
    local function slot() local list = f.slotListFn(); return list and list[f.slotEditIndex or 0] end
    local function changed() f.slotRedraw() end
    local function label(text)
        local fs = ns.freeText(e:CreateFontString(nil, "ARTWORK", T.FONT.sub))
        fs:SetText(text)
        return fs
    end
    e.modeLabel, e.dayLabel, e.timeLabel, e.lenLabel = label("開始"), label("日期"), label("時間"), label("長度")
    e.nowButton = O.textButton(e, tex("now", 18) .. " 現在", function()
        local sl = slot(); if sl then UI.slotSetNow(sl, true); changed() end
    end, 96)
    e.atButton = O.textButton(e, "指定時間", function()
        local sl = slot(); if sl then UI.slotSetNow(sl, false); changed() end
    end, 110)
    e.day = ns.Widgets.dropdown(e, 150, function(off) local sl = slot(); if sl then UI.slotSetDay(sl, off); changed() end end)
    e.day.fieldNamed = "日期"
    e.time = ns.Widgets.dropdown(e, 104, function(m) local sl = slot(); if sl then UI.slotSetMinute(sl, m); changed() end end)
    e.time.fieldNamed = "時間"
    e.len = ns.Widgets.dropdown(e, 110, function(h) local sl = slot(); if sl then UI.slotSetLength(sl, h); changed() end end)
    e.len.fieldNamed = "長度"
    e.remove = O.textButton(e, tex("no", 18) .. " 移除", function() UI.removeEditedSlot(f) end)
    e.done = O.textButton(e, tex("yes", 18) .. " 完成", function() UI.closeSlotEditor(f) end)
    local L = UI.SLOT_EDIT_LINE
    local function at(w, x, y) w:ClearAllPoints(); w:SetPoint("TOPLEFT", e, "TOPLEFT", x, y) end
    -- Fill and place the fields from the slot (called on every form redraw).
    function e.draw()
        local list = f.slotListFn() or {}
        local sl = list[f.slotEditIndex or 0]
        if not sl then e:Hide(); return end
        local v = UI.slotFields(sl)
        local y1, y2 = -8, -8 - L
        at(e.modeLabel, 12, y1 - 7); at(e.nowButton, 56, y1)
        at(e.atButton, 56 + e.nowButton.gfWidth + 8, y1)
        T.setSelected(e.nowButton, v.now)
        T.setSelected(e.atButton, not v.now)
        e.remove:ClearAllPoints(); e.remove:SetPoint("TOPRIGHT", e, "TOPRIGHT", -12 - e.done.gfWidth - 8, y1)
        e.done:ClearAllPoints(); e.done:SetPoint("TOPRIGHT", e, "TOPRIGHT", -12, y1)
        if #list > 1 then e.remove:Show() else e.remove:Hide() end
        local x = 12
        if v.now then
            e.dayLabel:Hide(); e.day:Hide(); e.timeLabel:Hide(); e.time:Hide()
        else
            e.day.setItems(UI.slotDayOptions()); e.day.setValue(v.day)
            e.time.setItems(UI.slotTimeOptions(v.day, v.minute)); e.time.setValue(v.minute)
            at(e.dayLabel, x, y2 - 7); at(e.day, x + 44, y2); x = x + 44 + e.day.gfWidth + 16
            at(e.timeLabel, x, y2 - 7); at(e.time, x + 44, y2); x = x + 44 + e.time.gfWidth + 16
            e.dayLabel:Show(); e.day:Show(); e.timeLabel:Show(); e.time:Show()
        end
        e.len.setItems(UI.SLOT_LEN_OPTIONS); e.len.setValue(v.len)
        at(e.lenLabel, x, y2 - 7); at(e.len, x + 44, y2)
        e:Show()
    end
    f.slotEdit = e
    return e
end

-- Open slot i's editor in form f (closing the one that was open); i = the open one closes it.
function UI.openSlotEditor(f, i)
    if not f then return nil end
    local e = UI.slotEditor(f)
    if ns.closeMenus then ns.closeMenus() end
    f.slotEditIndex = i
    f.slotRedraw()
    return e
end
function UI.closeSlotEditor(f)
    if not f then return end
    if ns.closeMenus then ns.closeMenus() end
    f.slotEditIndex = nil
    if f.slotEdit then f.slotEdit:Hide() end
    if f.slotRedraw then f.slotRedraw() end
end
function UI.toggleSlotEditor(f, i)
    if f.slotEditIndex == i then UI.closeSlotEditor(f) else UI.openSlotEditor(f, i) end
end
-- ＋時段 (GF-UI-G): a new slot (as before: a day after the last), its editor open.
function UI.addSlotInline(f)
    local list = f.slotListFn()
    local n = UI.addSlot(list, function() end)
    if n then UI.openSlotEditor(f, n) end
    return n
end
function UI.removeEditedSlot(f)
    local list = f.slotListFn()
    local i = f.slotEditIndex
    if not (list and i and list[i]) or #list <= 1 then return false end
    table.remove(list, i)
    UI.closeSlotEditor(f)
    return true
end
-- Lay the editor out at (x, y) of form f when a slot is open; returns the height it takes (0 when closed).
function UI.placeSlotEditor(f, x, y)
    local list = f.slotListFn and f.slotListFn() or {}
    if not (f.slotEditIndex and list[f.slotEditIndex]) then
        f.slotEditIndex = nil
        if f.slotEdit then f.slotEdit:Hide() end
        return 0
    end
    local e = UI.slotEditor(f)
    e:ClearAllPoints()
    e:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
    e.draw()
    return UI.SLOT_EDIT_H + 8
end
function UI.slotEditFrame(f) return f and f.slotEdit end

-- A draft from my ticket's view (editing).
function UI.draftFrom(v)
    local d = UI.newDraft()
    d.editId = v.id
    d.dungeon = v.dungeon
    d.quests = {}
    for _, q in ipairs(v.quests) do d.quests[#d.quests + 1] = tonumber(q) or q end
    if v.roles then d.roles = { t = v.roles.t, h = v.roles.h, d = v.roles.d } end
    d.size = v.size or 5
    d.tags, d.note, d.mode = v.tags or 0, v.note or "", v.mode or "a"
    d.zone = v.zone -- GF-002-J (R-17.20)
    d.xg = v.xg -- GF-035-D: the scope the form starts at (only read with 跨公會 on)
    d.leaderRole = v.leaderRole or d.leaderRole
    d.slots = {}
    for _, sl in ipairs(v.slots or {}) do d.slots[#d.slots + 1] = UI.draftSlot(sl) end
    if #d.slots == 0 then d.slots = { { now = true } } end
    return d
end

-- The draft in the shape Adventure.open / editTicket take.
function UI.ticketData(d)
    local o = {}
    for k, v in pairs(d) do o[k] = v end
    o.slots = {}
    for _, ds in ipairs(d.slots or {}) do o.slots[#o.slots + 1] = UI.slotData(ds) end
    return o
end

-- GF-UI-A §2.5 item 2 / §3 item 16: no sentences: the field that is missing turns red with a ✗;
-- the two without a field get a mark and a number ("✗ 20/20", "✗ 結束").
UI.SUBMIT_FIELD = { ["no-destination"] = "活動", ["bad-time"] = "時段", ["too-far"] = "時段",
    ["xg-note"] = "備註" } -- GF-035-D: a 不限定 ticket's note may not go outside (contract §10.3)
UI.SUBMIT_ERROR = { ["too-many"] = A().MAX_TICKETS .. "/" .. A().MAX_TICKETS, closed = "結束" }
function UI.markField(f, name)
    for fname, fs in pairs(f.fieldStrings or {}) do
        if fname == name then fs:SetTextColor(1, 0.3, 0.3) else fs:SetTextColor(1, 0.82, 0) end
    end
    if not f.fieldMark then
        f.fieldMark = f:CreateTexture(nil, "OVERLAY")
        f.fieldMark:SetSize(16, 16)
    end
    local fs = name and f.fieldStrings and f.fieldStrings[name]
    if fs then
        ns.GameIcons.set(f.fieldMark, "no")
        f.fieldMark:ClearAllPoints()
        f.fieldMark:SetPoint("RIGHT", fs, "LEFT", -2, 0)
        f.fieldMark:Show()
    else f.fieldMark:Hide() end
    f.badField = name
end
function UI.submitTicket(d)
    d = d or draft
    if not d then return nil end
    local o = UI.ticketData(d)
    local id, why
    if d.editId then
        local ok
        ok, why = A().editTicket(d.editId, o)
        id = ok and d.editId or nil
    else
        id, why = A().open(o)
    end
    local lfgNote
    -- GF-002-G: also list it in the game's group finder (this click allows it).
    if id and UI.hasNow(d) and d.dungeon and d.lfg and ns.NativeLFG and ns.NativeLFG.canList() then
        local ok = ns.NativeLFG.list(d.dungeon, d.note)
        lfgNote = ok and "lfg-ok" or "lfg-failed"
    end
    -- GF-002-I (R-17.5): 重開 put the new one up: the ended ticket leaves my list.
    if id and d.reopenOf then A().forget(d.reopenOf); d.reopenOf = nil end
    if id and popup then popup:Hide() end
    if id then UI.dropDraft("ticket") end -- GF-014-03: saved, nothing to keep
    if not id and popup then
        UI.markField(popup, UI.SUBMIT_FIELD[why])
        popup.result:SetText(UI.SUBMIT_FIELD[why] and "" or (tex("no") .. " " .. (UI.SUBMIT_ERROR[why] or "")))
    end
    UI.refresh()
    return id, why, lfgNote
end

-- GF-UI-O (owner 2026-11-28: 「冒險單的功能太複雜了，按鈕有點多，先把快速設定按鈕，
-- 整合與內建蒐尋器相同」): the form reads like the game's 建立隊伍 screen. First look,
-- top to bottom: 活動 (the chosen dungeon / quests, two same-size buttons 地城 任務),
-- 職責 (the role icons with their numbers; quests: one 人數), 時段, 備註 (the
-- ticket's note; saved and shared as before), then 上架到尋求組隊 and 開單.
-- 更多設定 folds the rest: 錄取 and 標籤; folded, one line says their values (grey
-- while they are the defaults). GF-073-A: 人數 is set in a small panel the 職責 row opens. Every control is made once;
-- folding only shows / hides and moves them (no new frames, events or timers).
UI.TICKET_MAIN = { "活動", "職責", "時段", "備註" }
UI.XG_SCOPE_TEXT = "不限定（給公會外）"
UI.XG_CHECK_X = 300 -- after 上架到尋求組隊, on the same row
-- GF-073-A (owner: 「職責那邊可以點開有個小介面設定」): 人數 left 更多設定; the 職責
-- row opens the small 人數 panel (UI.openCountPanel), the one place to change it.
UI.TICKET_MORE = { "錄取", "標籤" }
UI.TICKET_FIELDS = { "活動", "職責", "時段", "備註", "錄取", "標籤" }
UI.TICKET_W = 820
UI.DEST_NAME_W = 320 -- the 活動 field (the name is cut with … past it), then 地城 任務
UI.MORE_TEXT = { closed = "＋ 更多設定", open = "－ 更多設定" }

-- What 更多設定 starts with: the destination's own roles (5 people: 1 1 3), 直接錄取, no tag.
function UI.ticketDefaultRoles(d)
    if d and d.dungeon then return ns.AdventureData.defaultRoles(d.dungeon) end
    return ns.AdventureData.defaultRoles(nil)
end
-- Which values differ from the defaults: { count, mode, tags }. GF-073-A: count is
-- the 人數 panel's (its 復原); 更多設定 holds only mode and tags.
function UI.ticketChanged(d)
    local out = { count = false, mode = false, tags = false }
    if not d then return out end
    if d.dungeon then
        local def, r = UI.ticketDefaultRoles(d), d.roles or {}
        for _, k in ipairs(A().ROLES) do if (r[k] or 0) ~= (def[k] or 0) then out.count = true end end
    elseif #(d.quests or {}) > 0 or d.zone then
        out.count = (d.size or 5) ~= 5
    end
    out.mode = d.mode == "c"
    out.tags = (d.tags or 0) ~= 0
    return out
end
function UI.ticketMoreIsDefault(d)
    local c = UI.ticketChanged(d)
    return not (c.mode or c.tags)
end
-- The folded line: "直接錄取｜無標籤", "團長同意｜解任務、語音"; isDefault.
-- GF-073-A: no 「人數已調整」 any more: the 職責 row shows the numbers themselves.
function UI.ticketMoreSummary(d)
    local c = UI.ticketChanged(d)
    local parts = { (d and d.mode == "c") and "團長同意" or "直接錄取" }
    local tags = {}
    for _, k in ipairs(UI.TAG_KEYS) do
        if d and math.floor((d.tags or 0) / A().TAGS[k]) % 2 == 1 then tags[#tags + 1] = UI.TAG_NAME[k] end
    end
    parts[#parts + 1] = #tags > 0 and table.concat(tags, "、") or "無標籤"
    return table.concat(parts, "｜"), not (c.mode or c.tags)
end

-- 活動: the chosen art + name + levels in one field; 地城 / 任務 change it.
local function drawDest(f)
    local d = draft
    if d.dungeon then
        ns.GameIcons.set(f.destIcon, ns.GameIcons.dungeonKey(d.dungeon, true)) -- GF-002-K3
        f.destIcon:Show()
        local info = ns.AdventureData.byId[d.dungeon]
        f.destName:SetText((info and info.name or d.dungeon) .. "  |cffb0b0b0" .. UI.levelText(d.dungeon) .. "|r")
    elseif #d.quests > 0 or d.zone then
        ns.GameIcons.set(f.destIcon, "quest")
        f.destIcon:Show()
        -- GF-002-J (R-17.20): the zone, then the first quest, +N.
        local q = #d.quests > 0 and UI.questsText(d.quests, nil, nil, 1) or ""
        f.destName:SetText((d.zone or "") .. ((d.zone and q ~= "") and "  " or "") .. q)
    else
        f.destIcon:Hide()
        f.destName:SetText("|cff9a9a9a還沒選，按右邊的地城或任務|r")
    end
    -- 任務 needs the quest log (as before); without it the button is dimmed, not gone.
    local hasLog = A().questLog() ~= nil
    f.destQuest.disabled = not hasLog
    f.destQuest:SetAlpha(hasLog and 1 or 0.4)
    f.destQuest.tip = not hasLog and (tex("no", 16) .. " 任務日誌") or nil
end

-- GF-002-J (owner 0.14.0: 「選項沒對齊」「錄取和標籤重疊」): options sit in even columns
-- from the control line; every row of a window uses the same column width.
UI.OPTION_COL = 150
UI.ROLE_COL = 72 -- role icons without names: 32 + a gap
function UI.gridPlace(f, list, x0, y, colW)
    colW = colW or UI.OPTION_COL
    for k, b in ipairs(list) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x0 + (k - 1) * colW, y)
        b.flowX, b.gridCol = x0 + (k - 1) * colW, k
    end
end

local function showIf(w, on) if on then w:Show() else w:Hide() end end
-- The widgets inside 更多設定 (made once in openTicket).
function UI.ticketMoreWidgets(f)
    local out = { f.fieldStrings["錄取"], f.fieldStrings["標籤"], f.direct, f.consent }
    for _, b in ipairs(f.tagList) do out[#out + 1] = b end
    return out
end

-- Rows under 時段 follow its chips (GF-002-H: up to 5 slots wrap) and the open slot
-- editor (GF-UI-G); 說明, 更多設定 (its three rows when open), then 上架 / 開單.
local function layoutTicket(f, lines, extra)
    local O = ns.OrdersUI
    local FX, X, STEP = O.FIELD_X, f.controlX, O.ROW_STEP
    local function label(name, yy)
        local fs = f.fieldStrings[name]
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", f, "TOPLEFT", FX, yy - 8)
    end
    local function at(w, x, yy) w:ClearAllPoints(); w:SetPoint("TOPLEFT", f, "TOPLEFT", x, yy) end
    local y = f.rowY[3] - lines * UI.CHIP_LINE - 10 - (extra or 0)
    f.rowY[4] = y; label("備註", y); at(f.note, X + 6, y)
    y = y - STEP
    f.rowY[5] = y; at(f.moreToggle, X, y); at(f.moreSummary, X + f.moreToggle.gfWidth + 12, y - 8)
    local open = f.moreOpen == true
    -- GF-073-A: rows 6 and 7 (錄取, 標籤); 人數's old row is gone (the 職責 panel),
    -- so 上架 / 開單 are row 8.
    if open then
        y = y - STEP; f.rowY[6] = y; label("錄取", y); UI.gridPlace(f, { f.direct, f.consent }, X, y)
        y = y - STEP; f.rowY[7] = y; label("標籤", y); UI.gridPlace(f, f.tagList, X, y)
    else
        f.rowY[6], f.rowY[7] = nil, nil
    end
    y = y - STEP
    f.rowY[8], f.rowY[9] = y, nil
    at(f.lfgCheck, X, y - 1)
    if f.xgCheck then at(f.xgCheck, X + UI.XG_CHECK_X, y - 1) end -- GF-035-D
    at(f.cancel, f.width - 24 - f.cancel.gfWidth, y)
    at(f.go, f.width - 24 - f.cancel.gfWidth - 10 - f.go.gfWidth, y)
    local h = -y + ns.BUTTON_H + 20
    f:SetHeight(h)
    UI.fitScreen(f, f.width, h) -- GF-014-03: many slots + the editor at 768 high
end

local function drawTicket()
    if not (popup and draft) then return end
    local f = popup
    if f.TitleText then f.TitleText:SetText(draft.editId and "編輯冒險單" or "冒險單") end
    if f.badField == "活動" and (draft.dungeon or #draft.quests > 0 or draft.zone) then UI.markField(f, nil)
    elseif f.badField and f.fieldStrings then UI.markField(f, f.badField) end
    f.go:SetText(tex("yes", 20) .. (draft.editId and " 儲存" or " 開單"))
    drawDest(f)
    -- 時段: one chip per slot, then ＋時段 (R-16.3). GF-UI-G: a chip opens its editor
    -- under the chips (inside the form), not a separate picker.
    local lines = math.max(1, UI.drawSlotChips(f, draft.slots, f.slotChips, f.addSlot, f.controlX, f.rowY[3],
        function(self, i) UI.toggleSlotEditor(f, i) end))
    f.startButton = f.slotChips[1]
    local extra = UI.placeSlotEditor(f, f.controlX, f.rowY[3] - lines * UI.CHIP_LINE - 2)
    local open = f.moreOpen == true
    for _, w in ipairs(UI.ticketMoreWidgets(f)) do showIf(w, open) end
    layoutTicket(f, lines, extra)
    -- 職責: the role icons with their numbers (dungeon), or one 人數 (quests).
    f.fieldStrings["職責"]:SetText(draft.dungeon and "職責" or "人數")
    for _, r in ipairs({ "t", "h", "d", "any" }) do
        local g = f.roleGroups[r]
        local show = (r == "any") == (draft.dungeon == nil)
        local n = tostring(r == "any" and draft.size or draft.roles[r]) -- GF-002-J: the icon says the role
        g.text:SetText(n)
        showIf(g.icon, show); showIf(g.text, show)
    end
    UI.placeRoleRow(f) -- GF-073-A: the edit mark after the numbers; the whole row opens the panel
    UI.drawCountPanel()
    ns.OrdersUI.setSelected(f.direct, draft.mode ~= "c")
    ns.OrdersUI.setSelected(f.consent, draft.mode == "c")
    for k, b in pairs(f.tagButtons) do ns.OrdersUI.setSelected(b, math.floor(draft.tags / A().TAGS[k]) % 2 == 1) end
    -- 更多設定: folded, its values in one line (grey = the defaults).
    f.moreToggle:SetText(open and UI.MORE_TEXT.open or UI.MORE_TEXT.closed)
    local text, isDefault = UI.ticketMoreSummary(draft)
    f.moreSummary:SetText(text)
    if isDefault then f.moreSummary:SetTextColor(0.6, 0.6, 0.6) else f.moreSummary:SetTextColor(1, 1, 1) end
    showIf(f.moreSummary, not open)
    -- 尋求組隊: only for 現在 with a dungeon, when the game lets us list.
    local L = ns.NativeLFG
    local canLfg = L and L.canList() and UI.hasNow(draft) and draft.dungeon ~= nil and not draft.editId
    if canLfg then f.lfgCheck:Show(); f.lfgCheck.label:Show(); f.lfgCheck.set(draft.lfg == true)
    else f.lfgCheck:Hide(); f.lfgCheck.label:Hide() end
    UI.drawScope(f)
end
-- GF-035-D (contract §1, D-030 補充): the scope of this ticket; a new one starts
-- at the setting (XG.defaultScope), an edited one at what it is now.
function UI.drawScope(f)
    if not (f and f.xgCheck and draft) then return end
    if not A().xgOn() then f.xgCheck:Hide(); f.xgCheck.label:Hide(); return end
    local noGuild = ns.guildState() == "none"
    if draft.scope == nil then
        draft.scope = draft.editId and (draft.xg and "x" or "g") or ns.CrossGuild.defaultScope("T")
    end
    if noGuild then draft.scope = "x" end
    f.xgCheck:Show(); f.xgCheck.label:Show()
    f.xgCheck.set(draft.scope == "x")
    ns.setTextColor(f.xgCheck.label, noGuild and "disabled" or "white")
end
UI.drawTicket = drawTicket

-- 更多設定: open / fold (on = nil toggles). Only Show / Hide and new places.
function UI.setTicketMore(on)
    if not popup then return nil end
    if on == nil then on = not popup.moreOpen end
    popup.moreOpen = on and true or false
    drawTicket()
    return popup.moreOpen
end

-- GF-073-A (owner: 「注意人數不要過多限制」): the leader sets any numbers the wire
-- takes, never only the destination's usual size. Each role 0 to ROLE_MAX (the
-- wire's Adv.COUNT_MAX: a bigger number would make everyone refuse the whole
-- record), the whole group COUNT_MIN to COUNT_MAX (a game raid holds 40). A quest
-- ticket: one 人數, COUNT_MIN to COUNT_MAX (the wire's sz also stops at 40).
-- More than the usual size (AdventureData.cap; quests 5) is allowed: the panel
-- says so in one line, nothing stops it.
UI.COUNT_MIN, UI.COUNT_MAX = 2, 40
function UI.roleCountMax() return A().COUNT_MAX.rt end
function UI.countTotal(d)
    d = d or draft
    if not d then return 0 end
    if not d.dungeon then return d.size or 5 end
    local n = 0
    for _, r in ipairs(A().ROLES) do n = n + ((d.roles or {})[r] or 0) end
    return n
end
-- The usual size of the destination (the hint's line), 5 for quests.
function UI.countUsual(d)
    d = d or draft
    if d and d.dungeon then return ns.AdventureData.cap(d.dungeon) end
    return 5
end
function UI.countSuggested(d)
    d = d or draft
    return d and d.dungeon and ns.AdventureData.size(d.dungeon) or 5
end
-- Can role (or "any") go up (n = 1) / down (n = -1) by one?
function UI.canChangeCount(role, n, d)
    d = d or draft
    if not d then return false end
    local total = UI.countTotal(d)
    if total + n < UI.COUNT_MIN or total + n > UI.COUNT_MAX then return false end
    if role == "any" then return d.dungeon == nil end
    if not d.dungeon then return false end
    local v = ((d.roles or {})[role] or 0) + n
    return v >= 0 and v <= UI.roleCountMax()
end
function UI.changeCount(role, n)
    if not draft then return end
    if UI.canChangeCount(role, n) then
        if role == "any" then draft.size = (draft.size or 5) + n
        else draft.roles[role] = (draft.roles[role] or 0) + n end
    end
    drawTicket()
end
-- 復原 in the panel: back to the destination's own numbers (quests: 5).
function UI.countsAreDefault(d)
    d = d or draft
    return not UI.ticketChanged(d).count
end
function UI.resetCounts()
    if not draft then return end
    if draft.dungeon then draft.roles = ns.AdventureData.defaultRoles(draft.dungeon)
    else draft.size = 5 end
    drawTicket()
end
-- A new destination (R-17.16). GF-073-A: its default roles come in only when
-- they differ from the old destination's (5 -> 10 -> 20 -> 40 and back); the
-- same default (two 5-person dungeons) keeps what the leader set, more than the
-- usual size included (the panel then says so). Never clamped.
function UI.setDraftDungeon(d, id)
    local Data = ns.AdventureData
    local before = Data.defaultRoles(d.dungeon)
    d.dungeon = id
    if id then
        local after = Data.defaultRoles(id)
        local same = true
        for _, r in ipairs(A().ROLES) do if before[r] ~= after[r] then same = false end end
        if not same or not d.roles then d.roles = after end
    end
    -- GF-028-B (P1-2): a raid's slots start 3 hours long (the leader can change it).
    local h = id and ns.AdventureData.hours(id)
    if h then for _, sl in ipairs(d.slots or {}) do if not sl.dur then sl.dur = h end end end
end

-- GF-073-A: the 職責 row (icons and numbers, then the edit mark) is one button;
-- it opens the 人數 panel next to it. The panel: one row a role (quests: one
-- 人數) of － number ＋, 合計 N／建議 M, a hint past the usual size, 復原 in the
-- bottom left (D-041 rule 3); every click counts at once (no 確定). The X in the
-- top right, ESC and a click outside close it (a menu-level frame).
UI.COUNT_PANEL_NAME = "GreenFangToolkit_TicketCounts"
UI.COUNT_PANEL_W = 260
UI.COUNT_TITLE = "人數"
UI.COUNT_TIP = "設定人數"
UI.COUNT_TOTAL = "合計 %d／建議 %d"
UI.COUNT_OVER = { dungeon = "超過這個副本一般的人數", quest = "超過一般小隊的人數" }
UI.COUNT_UNDO = "復原"
UI.COUNT_EDIT_SIZE = 16
-- Where the edit mark goes: after the last shown number.
function UI.placeRoleRow(f)
    if not (f and f.roleRow and draft) then return end
    local last = draft.dungeon and f.roleGroups.d or f.roleGroups.any
    local x = last.x + ns.ICON + 4 + ns.labelWidth("40") + 6
    f.roleEdit:ClearAllPoints()
    f.roleEdit:SetPoint("TOPLEFT", f, "TOPLEFT", x, f.rowY[2] - 7)
    f.roleRow:ClearAllPoints()
    f.roleRow:SetPoint("TOPLEFT", f, "TOPLEFT", f.controlX, f.rowY[2] + 1)
    f.roleRow:SetSize(x + UI.COUNT_EDIT_SIZE - f.controlX, ns.ICON)
end
function UI.countPanel() return popup and popup.countPanel end
function UI.openCountPanel()
    local p = UI.countPanel()
    if not (p and draft) then return nil end
    if ns.Framework.closeMenu then ns.Framework.closeMenu() end
    p:Show()
    UI.drawCountPanel()
    return p
end
function UI.toggleCountPanel()
    local p = UI.countPanel()
    if p and p:IsShown() then p:Hide(); return nil end
    return UI.openCountPanel()
end
function UI.drawCountPanel()
    local p = UI.countPanel()
    if not (p and p:IsShown() and draft) then return end
    local O = ns.OrdersUI
    local roles = draft.dungeon and { "t", "h", "d" } or { "any" }
    local y = -48
    for _, r in ipairs({ "t", "h", "d", "any" }) do
        local row = p.rows[r]
        local k
        for i, rr in ipairs(roles) do if rr == r then k = i end end
        local show = k ~= nil
        for _, w in ipairs({ row.icon, row.minus, row.num, row.plus }) do showIf(w, show) end
        if show then
            local ry = y - (k - 1) * O.ROW_STEP
            row.icon:ClearAllPoints(); row.icon:SetPoint("TOPLEFT", p, "TOPLEFT", 20, ry + 1)
            row.minus:ClearAllPoints(); row.minus:SetPoint("TOPLEFT", p, "TOPLEFT", 20 + ns.ICON + 16, ry + 1)
            row.num:ClearAllPoints(); row.num:SetPoint("TOPLEFT", p, "TOPLEFT", 20 + ns.ICON + 16 + 34 + 4, ry - 8)
            row.plus:ClearAllPoints(); row.plus:SetPoint("TOPLEFT", p, "TOPLEFT", 20 + ns.ICON + 16 + 34 + 8 + 40, ry + 1)
            row.num:SetText(tostring(r == "any" and (draft.size or 5) or (draft.roles[r] or 0)))
            ns.Widgets.setEnabled(row.minus, UI.canChangeCount(r, -1))
            ns.Widgets.setEnabled(row.plus, UI.canChangeCount(r, 1))
        end
    end
    local ty = y - #roles * O.ROW_STEP - 4
    local total = UI.countTotal()
    p.total:ClearAllPoints(); p.total:SetPoint("TOPLEFT", p, "TOPLEFT", 20, ty)
    p.total:SetText(ns.Lf(UI.COUNT_TOTAL, total, UI.countSuggested()))
    local over = total > UI.countUsual()
    p.over:ClearAllPoints(); p.over:SetPoint("TOPLEFT", p, "TOPLEFT", 20, ty - 22)
    p.over:SetText(ns.L(draft.dungeon and UI.COUNT_OVER.dungeon or UI.COUNT_OVER.quest))
    showIf(p.over, over)
    local by = ty - 22 - 22 - 6
    p.undo:ClearAllPoints(); p.undo:SetPoint("TOPLEFT", p, "TOPLEFT", 16, by)
    ns.Widgets.setEnabled(p.undo, not UI.countsAreDefault())
    p:SetSize(UI.COUNT_PANEL_W, -by + ns.BUTTON_H + 14)
end
-- opts: a view to edit (my own open ticket), or nil for a new one.
-- GF-002-I (R-17.5): mode "reopen": the same contents as v, a new time (現在 to start).
function UI.openTicket(v, mode)
    -- GF-014-03: a draft the form lost without 開單 (another window, the bell's
    -- jump, the main window closed, ESC) comes back for the same ticket.
    draft = (mode ~= "reopen" and UI.takeDraft("ticket", UI.ticketDraftKey(v)))
        or (v and UI.draftFrom(v) or UI.newDraft())
    if v and mode == "reopen" then
        draft.editId, draft.reopenOf = nil, v.id
        draft.slots = { { now = true } }
    end
    if not popup then
        local W = UI.TICKET_W
        local f = ns.popupWindow(UI.TICKET_NAME, W, 470)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:HookScript("OnHide", function() UI.keepDraft("ticket") end) -- GF-014-03
        ns.Theme.formPanel(f) -- GF-UI-G: the opaque form colour
        f:SetPoint("CENTER", 0, 40)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        local O = ns.OrdersUI
        local FX = O.FIELD_X
        local X = O.controlX(UI.TICKET_FIELDS)
        f.controlX, f.width = X, W
        f.rowY = {}
        for i = 1, 3 do f.rowY[i] = -48 - (i - 1) * O.ROW_STEP end
        local y = f.rowY
        local field = O.fieldLabel
        -- 活動 [art] name … [地城] [任務] (two text buttons of one size).
        field(f, "活動", FX, y[1] - 8)
        f.destIcon = f:CreateTexture(nil, "ARTWORK"); f.destIcon:SetSize(ns.ICON, ns.ICON)
        f.destIcon:SetPoint("TOPLEFT", f, "TOPLEFT", X, y[1] + 1)
        f.destName = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        f.destName:SetPoint("TOPLEFT", f, "TOPLEFT", X + ns.ICON + 8, y[1] - 8)
        f.destName:SetWidth(UI.DEST_NAME_W)
        if f.destName.SetWordWrap then f.destName:SetWordWrap(false) end
        f.destName:SetJustifyH("LEFT")
        -- GF-072-A (D-041 補充): 「副本」: one way in to both tabs (地城／團本), not 地城 alone.
        local dText, qText = tex("dungeon", 18) .. " 副本", tex("quest", 18) .. " 任務"
        local bw = math.max(ns.labelWidth(dText), ns.labelWidth(qText)) + 28
        f.dest = O.textButton(f, dText, function(self) UI.pickDestination(self) end, nil, bw)
        f.destQuest = O.textButton(f, qText, function(self) if not self.disabled then UI.pickQuests(self) end end, nil, bw)
        local bx = X + ns.ICON + 8 + UI.DEST_NAME_W + 12
        f.dest:SetPoint("TOPLEFT", f, "TOPLEFT", bx, y[1])
        f.destQuest:SetPoint("TOPLEFT", f, "TOPLEFT", bx + bw + 10, y[1])
        f.dest.flowX, f.destQuest.flowX = bx, bx + bw + 10
        -- 職責: [坦] 1  [補] 1  [輸出] 3 (one 人數 for quests), then the edit mark.
        -- GF-073-A: the row is one button (f.roleRow) that opens the 人數 panel; the
        -- icons and numbers are drawn on it (placed on the form's lines as before).
        field(f, "職責", FX, y[2] - 8)
        UI.makeRoleRow(f, X, y[2])
        f.roleGroups = {}
        local function group(r, gx)
            local g = { x = gx }
            g.icon = f.roleRow:CreateTexture(nil, "ARTWORK"); g.icon:SetSize(ns.ICON, ns.ICON)
            ns.GameIcons.set(g.icon, UI.GAME[r])
            g.icon:SetPoint("TOPLEFT", f, "TOPLEFT", gx, y[2] + 1)
            g.text = ns.freeText(f.roleRow:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            g.text:SetPoint("TOPLEFT", f, "TOPLEFT", gx + ns.ICON + 4, y[2] - 8)
            f.roleGroups[r] = g
            return g
        end
        -- GF-002-J: the three roles on the option columns.
        for k, r in ipairs({ "t", "h", "d" }) do group(r, X + (k - 1) * UI.OPTION_COL) end
        group("any", X)
        -- 時段 [現在] [明天 20:00～22:00] [＋時段] (GF-002-H, R-16.1 - R-16.3)
        field(f, "時段", FX, y[3] - 8)
        f.slotChips = {}
        f.addSlot = O.textButton(f, "＋時段", function() UI.addSlotInline(f) end)
        f.slotListFn = function() return draft and draft.slots end -- GF-UI-G: the slot editor
        f.slotRedraw = function() drawTicket() end
        -- 說明: the ticket's note (draft.note, saved and shared as before).
        field(f, "備註", FX, y[3] - 8)
        f.note = ns.Theme.editBox(f); f.note:SetSize(480, 30)
        if f.note.SetFontObject then f.note:SetFontObject(ns.LABEL_FONT) end
        f.note:SetAutoFocus(false)
        if f.note.SetMaxLetters then f.note:SetMaxLetters(A().NOTE_MAX) end
        f.note:SetScript("OnTextChanged", function(self) if draft then draft.note = A().cleanNote(self:GetText()) end end)
        f.note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        f.note.fieldNamed = "備註"
        -- 更多設定 and its folded line.
        f.moreToggle = O.textButton(f, UI.MORE_TEXT.closed, function() UI.setTicketMore() end,
            math.max(ns.labelWidth(UI.MORE_TEXT.closed), ns.labelWidth(UI.MORE_TEXT.open)) + 28)
        f.moreSummary = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        f.moreSummary:SetJustifyH("LEFT")
        field(f, "錄取", FX, y[3] - 8) -- 更多設定's rows are placed by layoutTicket
        f.direct = iconButton(f, ns.ICON, "direct", "直接錄取", function() draft.mode = "a"; drawTicket() end, "直接錄取")
        f.consent = iconButton(f, ns.ICON, "consent", "團長同意", function() draft.mode = "c"; drawTicket() end, "團長同意")
        f.modeButton = f.direct
        field(f, "標籤", FX, y[3] - 8)
        f.tagButtons, f.tagList = {}, {}
        for _, k in ipairs(UI.TAG_KEYS) do
            local b = iconButton(f, ns.ICON, "tag_" .. k, UI.TAG_NAME[k], function()
                local bit = A().TAGS[k]
                if math.floor(draft.tags / bit) % 2 == 1 then draft.tags = draft.tags - bit else draft.tags = draft.tags + bit end
                drawTicket()
            end, UI.TAG_NAME[k])
            f.tagButtons[k] = b
            f.tagList[#f.tagList + 1] = b
        end
        -- GF-002-G: also list in the game's group finder (現在 + a dungeon only).
        f.lfgCheck = ns.checkBox(f, ns.GameIcons.markup("lfg", 18) .. " 上架到尋求組隊", X, y[3], function(on) draft.lfg = on end)
        f.lfgCheck.tip = "尋求組隊"
        -- GF-035-D: 不限定 (給公會外), only while 跨公會 is on; without a guild always on.
        f.xgCheck = ns.checkBox(f, tex("any", 18) .. " " .. UI.XG_SCOPE_TEXT, X, y[3], function(on)
            if ns.guildState() == "none" then draft.scope = "x"; f.xgCheck.set(true)
            else draft.scope = on and "x" or "g" end
        end)
        f.xgCheck:Hide(); f.xgCheck.label:Hide()
        f.go = O.textButton(f, tex("yes", 20) .. " 開單", function() UI.submitTicket() end, 120)
        -- GF-072-A (D-041 rule 1): a 取消 on the right (as the X / ESC: nothing saved), the main button left of it.
        f.cancel = O.textButton(f, "取消", function() f:Hide() end, 80)
        f.result = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        f.result:SetPoint("RIGHT", f.go, "LEFT", -12, 0)
        if f.result.SetTextColor then f.result:SetTextColor(1, 0.4, 0.4) end
        f:Hide()
        popup = f
        f.countPanel = UI.makeCountPanel(f) -- GF-073-A
    end
    if popup.countPanel then popup.countPanel:Hide() end -- GF-073-A: a new form starts with it closed
    popup.note:SetText(draft.note or "")
    popup.result:SetText("")
    popup.slotEditIndex = nil -- GF-UI-G: a new form starts with every slot folded
    -- GF-UI-O: 更多設定 opens by itself when it holds something other than the defaults
    -- (editing / reopening a ticket with 團長同意, a tag or other numbers; a kept draft).
    popup.moreOpen = not UI.ticketMoreIsDefault(draft)
    UI.markField(popup, nil)
    popup:Show()
    drawTicket()
    return draft
end
function UI.draft() return draft end
function UI.ticketForm() return popup end -- GF-035-D (tests)

-- GF-073-A: the 職責 row as one button and its edit mark (made once with the form).
function UI.makeRoleRow(f, X, y)
    local row = CreateFrame("Button", nil, f)
    f.roleRow = row
    row:SetPoint("TOPLEFT", f, "TOPLEFT", X, y + 1)
    row:SetSize(3 * UI.OPTION_COL, ns.ICON)
    row:EnableMouse(true)
    if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp") end
    row.tip = UI.COUNT_TIP
    row.fieldNamed = "職責"
    row.gfHover = row:CreateTexture(nil, "HIGHLIGHT")
    row.gfHover:SetAllPoints(row)
    Icons.set(row.gfHover, "Interface\\Buttons\\UI-Listbox-Highlight2")
    if row.gfHover.SetBlendMode then row.gfHover:SetBlendMode("ADD") end
    if row.gfHover.SetAlpha then row.gfHover:SetAlpha(0.35) end
    row:SetScript("OnClick", function() UI.toggleCountPanel() end)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L(self.tip))
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.roleEdit = row:CreateTexture(nil, "ARTWORK")
    f.roleEdit:SetSize(UI.COUNT_EDIT_SIZE, UI.COUNT_EDIT_SIZE)
    ns.GameIcons.set(f.roleEdit, UI.GAME.edit) -- GF-UI-N: the toolkit's one 編輯 mark
    return row
end
-- Made once with the form (openTicket).
function UI.makeCountPanel(f)
    local O = ns.OrdersUI
    local p = ns.menuFrame(f.roleRow)
    p.gfName = UI.COUNT_PANEL_NAME
    _G[UI.COUNT_PANEL_NAME] = p
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", f.roleRow, "TOPRIGHT", 12, 8)
    ns.escRegister(p, ns.ESC_LEVEL.menu)
    p.title = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT))
    p.title:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -14)
    p.title:SetText(ns.L(UI.COUNT_TITLE))
    ns.Widgets.closeButton(p)
    p.rows = {}
    for _, r in ipairs({ "t", "h", "d", "any" }) do
        local row = {}
        row.icon = p:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(ns.ICON, ns.ICON)
        ns.GameIcons.set(row.icon, UI.GAME[r])
        row.minus = O.textButton(p, "－", function() UI.changeCount(r, -1) end, nil, 34); row.minus.fieldNamed = UI.ROLE_NAME[r]
        row.plus = O.textButton(p, "＋", function() UI.changeCount(r, 1) end, nil, 34); row.plus.fieldNamed = UI.ROLE_NAME[r]
        row.num = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        row.num:SetWidth(40)
        row.num:SetJustifyH("CENTER")
        p.rows[r] = row
    end
    p.total = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    p.over = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    if p.over.SetTextColor then p.over:SetTextColor(1, 0.6, 0.2) end
    p.undo = O.textButton(p, UI.COUNT_UNDO, function() UI.resetCounts() end)
    p:SetSize(UI.COUNT_PANEL_W, 200)
    f:HookScript("OnHide", function() p:Hide() end)
    p:Hide()
    return p
end


---------------------------------------------------------------------------
-- 選擇目的地 (GF-002-F): its own window; the ticket / worker window steps
-- aside while it is open. GF-002-G: with 現在, the dungeons people are
-- looking for in the game's group finder say so ("現在 2 隊").
---------------------------------------------------------------------------

UI.GRID_NAME = "GreenFangToolkit_DungeonGrid"
UI.GRID_COLUMNS, UI.GRID_CELL_W, UI.GRID_CELL_H = 8, 100, 124
-- GF-002-I (R-17.15): 地城 / 團本 tabs (團本 only once raid data exists), 適合我 / 全部,
-- sorted by my level; the cells scroll (3 rows show at a time).
UI.GRID_ROWS, UI.GRID_TOP = 3, 96
-- GF-072-A (D-041 補充; owner at level 40-something met an empty 團本 tab): a
-- tab with nothing under 適合我 says so in the grid.
UI.GRID_EMPTY = { raid = "你的等級還沒有適合的團本，按「全部」可以看到全部",
    dungeon = "你的等級還沒有適合的地城，按「全部」可以看到全部" }
local grid

-- The destinations the grid shows now (tests): the tab, the filter, my level.
function UI.gridList(tab, filter, level)
    return ns.AdventureData.sorted(tab or "dungeon", level, filter == "fit" and type(level) == "number")
end

function UI.dungeonGrid(owner, onClick, isOn, onQuest, returnTo, showLfg)
    if ns.Framework.closeMenu then ns.Framework.closeMenu() end
    local qp = UI.questPickerFrame and UI.questPickerFrame()
    if qp and qp:IsShown() then qp:Hide() end
    local Data = ns.AdventureData
    local C, W, H, ICON = UI.GRID_COLUMNS, UI.GRID_CELL_W, UI.GRID_CELL_H, ns.DUNGEON_ICON
    local O = ns.OrdersUI
    if not grid then
        grid = CreateFrame("Frame", UI.GRID_NAME, UIParent)
        ns.Widgets.draggable(grid) -- GF-066-A: drag it; back in place when opened again
        ns.Widgets.closeButton(grid) -- GF-002-J: an X on every picker
        grid:SetFrameStrata("TOOLTIP") -- above the click-outside blocker
        if grid.SetFrameLevel then grid:SetFrameLevel(50) end
        ns.makeOpaque(grid, 0)
        grid:EnableMouse(true)
        ns.escRegister(grid, ns.ESC_LEVEL.grid)
        grid.title = ns.freeText(grid:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT))
        grid.title:SetPoint("TOPLEFT", grid, "TOPLEFT", 20, -14)
        -- Tabs and the filter (text buttons, 2-3 characters; the chosen one is locked bright).
        grid.tabs = {}
        for _, cat in ipairs(Data.CATEGORIES) do
            local b = O.textButton(grid, Data.CATEGORY_NAME[cat], function() grid.tab = cat; grid.scroll:SetVerticalScroll(0); grid.draw() end)
            b.category = cat
            grid.tabs[#grid.tabs + 1] = b
        end
        grid.filters = {}
        for _, it in ipairs({ { "fit", "適合我" }, { "all", "全部" } }) do
            local b = O.textButton(grid, it[2], function() grid.filter = it[1]; grid.scroll:SetVerticalScroll(0); grid.draw() end)
            b.filter = it[1]
            grid.filters[#grid.filters + 1] = b
        end
        grid.scroll = ns.createFrame("ScrollFrame", nil, grid, "UIPanelScrollFrameTemplate")
        grid.scroll:SetPoint("TOPLEFT", grid, "TOPLEFT", 16, -UI.GRID_TOP)
        grid.scroll:SetSize(C * W, UI.GRID_ROWS * H)
        grid.content = CreateFrame("Frame", nil, grid.scroll)
        grid.content:SetSize(C * W, H)
        grid.scroll:SetScrollChild(grid.content)
        grid.buttons = {}
        grid.empty = ns.freeText(grid:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        grid.empty:SetPoint("TOPLEFT", grid, "TOPLEFT", 24, -UI.GRID_TOP - 16)
        grid.empty:Hide()
        local function texts(b, name)
            b.label = ns.freeText(b:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            b.label:SetPoint("TOP", b, "BOTTOM", 0, -4)
            b.label:SetText(name)
            b.level = ns.freeText(b:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            b.level:SetPoint("TOP", b.label, "BOTTOM", 0, -2)
            b.lfgCount = ns.freeText(b:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            b.lfgCount:SetPoint("TOP", b.level, "BOTTOM", 0, -2)
            b.lfgCount:SetTextColor(0.45, 0.85, 1)
        end
        -- One button per destination, kept in data order (grid.buttons[i] = DUNGEONS[i]).
        function grid.ensure()
            for i, d in ipairs(Data.DUNGEONS) do
                local b = grid.buttons[i]
                if not b then
                    b = iconButton(grid.content, ICON, "dungeon", nil)
                    texts(b, "")
                    grid.buttons[i] = b
                end
                b.dungeon = d.id
                b.category = d.category
                b.label:SetText(d.short or d.name)
                b.level:SetText(UI.levelText(d.id))
            end
            for i = #Data.DUNGEONS + 1, #grid.buttons do grid.buttons[i]:Hide(); grid.buttons[i].dungeon = nil end
        end
        grid.quest = iconButton(grid, ICON, "quest", nil)
        texts(grid.quest, "任務")
        grid.quest.level:SetText("")
        ns.GameIcons.set(grid.quest.tex, "quest")
        grid.quest:SetPoint("TOPLEFT", grid, "TOPLEFT", 16 + (W - ICON) / 2, -UI.GRID_TOP - UI.GRID_ROWS * H - 8)
        grid.done = O.textButton(grid, tex("yes", 20) .. " 完成", function() grid:Hide() end, 110)
        grid.done:SetPoint("BOTTOMRIGHT", grid, "BOTTOMRIGHT", -20, 14)
        grid:SetSize(32 + C * W + 24, UI.GRID_TOP + UI.GRID_ROWS * H + 60)
        grid.gfW, grid.gfH = 32 + C * W + 24, UI.GRID_TOP + UI.GRID_ROWS * H + 60 -- GF-014-03
        grid:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        grid:HookScript("OnHide", function(self)
            local back = self.returnTo
            self.returnTo = nil
            if back and not back:IsShown() then
                back:Show()
                if back == popup then drawTicket() elseif back == wpopup then UI.drawWorker() end
            end
        end)
        function grid.mark(b)
            local o = grid.opts
            if o.isOn then O.setSelected(b, o.isOn(b.dungeon))
            else
                b.sel:Hide(); b.shine:Hide(); b.selected = nil
                if b.tex.SetVertexColor then b.tex:SetVertexColor(1, 1, 1) end
            end
            if o.isOn and o.isOn(b.dungeon) then ns.GameIcons.set(b.badge, "yes") else b.badge:Hide() end
            b.label:SetTextColor(1, 1, 1)
        end
        function grid.draw()
            local o = grid.opts
            grid.ensure()
            -- Tabs: 團本 only with raid data (R-17.15); a tab without data falls back to 地城.
            if not Data.has(grid.tab) then grid.tab = "dungeon" end
            local shownTabs = {}
            for _, b in ipairs(grid.tabs) do
                if Data.has(b.category) then b:Show(); shownTabs[#shownTabs + 1] = b else b:Hide() end
                b.selected = b.category == grid.tab
                if b.LockHighlight then if b.selected then b:LockHighlight() else b:UnlockHighlight() end end
            end
            local x = O.flow(grid, shownTabs, 20, -50, 8)
            O.flow(grid, grid.filters, x + 24, -50, 8)
            for _, b in ipairs(grid.filters) do
                b.selected = b.filter == grid.filter
                if b.LockHighlight then if b.selected then b:LockHighlight() else b:UnlockHighlight() end end
            end
            local level = A().myLevel()
            local list = UI.gridList(grid.tab, grid.filter, level)
            local at = {}
            for k, d in ipairs(list) do at[d.id] = k end
            local counts = (o.showLfg and ns.NativeLFG and ns.NativeLFG.results) and ns.NativeLFG.counts() or {}
            for _, b in ipairs(grid.buttons) do
                local k = b.dungeon and at[b.dungeon]
                if b.dungeon then
                    local r, g, bl = ns.GameIcons.levelColor(b.dungeon, level)
                    b.level:SetTextColor(r, g, bl)
                    b.levelColor = { r, g, bl }
                end
                if k then
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", grid.content, "TOPLEFT", ((k - 1) % C) * W + (W - ICON) / 2, -8 - math.floor((k - 1) / C) * H)
                    ns.GameIcons.set(b.tex, ns.GameIcons.dungeonKey(b.dungeon, true)) -- GF-002-K3
                    b.tip = nil -- the name and levels are written out; no tooltip over the grid
                    b.lfgCount:SetText(counts[b.dungeon] and ("現在 " .. counts[b.dungeon] .. " 隊") or "")
                    grid.mark(b)
                    b:SetScript("OnClick", function(self)
                        grid.opts.onClick(self.dungeon)
                        if grid.opts.isOn then grid.mark(self) else grid:Hide() end
                    end)
                    b:Show()
                else b:Hide() end
            end
            grid.shown = list
            grid.content:SetHeight(math.max(1, math.ceil(#list / C)) * H + 8)
            local emptyText = #list == 0 and grid.filter == "fit" and UI.GRID_EMPTY[grid.tab] or nil
            if emptyText then grid.empty:SetText(emptyText); grid.empty:Show() else grid.empty:SetText(""); grid.empty:Hide() end
        end
        grid.tab, grid.filter = "dungeon", "fit"
        grid:Hide()
    end
    grid.opts = { onClick = onClick, isOn = isOn, showLfg = showLfg }
    grid.title:SetText(isOn and "選擇地城" or "選擇目的地")
    if isOn then grid.done:Show() else grid.done:Hide() end
    if onQuest then
        grid.quest:SetScript("OnClick", function(self) grid:Hide(); onQuest(self) end)
        grid.quest:Show()
    else
        grid.quest:Hide()
    end
    if type(A().myLevel()) ~= "number" then grid.filter = "all" end
    grid.scroll:SetVerticalScroll(0)
    grid.draw()
    -- The window it was opened from steps aside (nothing is covered).
    grid.returnTo = returnTo
    UI.fitScreen(grid, grid.gfW, grid.gfH) -- GF-014-03
    grid:Show()
    if returnTo and returnTo:IsShown() then returnTo:Hide() end
    return grid
end
function UI.grid() return grid end
ns.onExclusiveShow = function() if grid and grid:IsShown() then grid.returnTo = nil; grid:Hide() end end

-- Every menu on this page goes through here: the dungeon grid closes first.
function UI.menu(owner, items)
    if grid and grid:IsShown() then grid:Hide() end
    return ns.showMenu(owner, items)
end

local function titled(title, items)
    table.insert(items, 1, { text = "|cffffd100" .. title .. "|r", fn = function() end })
    return items
end
UI.titled = titled

-- Dungeons (the picker); its quest cell opens my quest log instead (R-4.1).
function UI.pickDestination(owner)
    local hasQuests = A().questLog() ~= nil
    -- GF-002-H (R-16.26): quests have their own button; the grid is dungeons only.
    return UI.dungeonGrid(owner, function(id) UI.setDraftDungeon(draft, id); draft.quests = {}; draft.questDungeon = nil; draft.zone = nil; drawTicket() end, nil,
        nil, popup, UI.hasNow(draft))
end

-- The picker's name for quests without a zone header in the log.
UI.QP_OTHER = "其他"
-- The zone a quest is listed under in the picker (its log header, else 其他).
function UI.questZoneKey(info)
    return (info and str(info.zone) ~= "") and info.zone or UI.QP_OTHER
end
-- The zone the picker opens on for a ticket: its zone, else the zone of its first quest.
function UI.ticketViewZone(d)
    if d.zone then return d.zone end
    local first = d.quests and d.quests[1]
    if not first then return nil end
    local info = (A().questLog() or {})[first]
    return info and UI.questZoneKey(info) or nil
end
-- GF-UI-V (owner 0.16.25: 「冒險單，修改時，退回區域，就把原本的選擇清空了」):
-- nothing picked is ever dropped by 「區域」, by opening another zone or by
-- closing and opening the window; only taking a quest out or 「清除」 does.
-- The ticket's zone: with quests, the zone of the first one (in my log;
-- a quest no longer in my log keeps the zone it had); without quests, the
-- zone last opened (a ticket for a zone alone). 其他 is not a place: no zone
-- (it was written out as the place 「其他」).
local function placeOf(z) return (z and z ~= UI.QP_OTHER) and z or nil end
function UI.ticketSyncZone(d)
    local log = A().questLog() or {}
    for _, q in ipairs(d.quests) do
        local info = log[q]
        if info then d.zone = placeOf(UI.questZoneKey(info)); break end
    end
    UI.questDungeonFor(d)
end
function UI.ticketChooseZone(d, z)
    if #d.quests == 0 then d.zone = placeOf(z) end
    UI.ticketSyncZone(d)
end
function UI.ticketClear(d)
    d.quests, d.zone = {}, nil
    UI.questDungeonFor(d)
end

function UI.pickQuests(owner)
    -- R-16.27: up to 5; a quest of a dungeon brings that dungeon along.
    -- GF-002-J (R-17.20): the zone first (the quest log's zones and where I am), then its quests.
    -- GF-UI-V (owner 0.16.25: 「任務冒險單邏輯有問題」): the zone shown is the
    -- picker's own; 「區域」 only goes back to the list and keeps the ticket's
    -- zone and quests (it used to throw them away). Choosing another zone
    -- changes the ticket.
    local view = UI.ticketViewZone(draft)
    return UI.questPicker(owner, { title = "選擇任務", max = A().MAX_QUESTS, zoneFirst = true,
        getZone = function() return view end,
        chosenZone = function() return draft.zone end,
        onZone = function(z)
            view = z
            if not z then return end
            UI.ticketChooseZone(draft, z)
            drawTicket()
        end,
        isOn = function(id) for _, x in ipairs(draft.quests) do if x == id then return true end end return false end,
        onToggle = function(id, info)
            for i, x in ipairs(draft.quests) do
                if x == id then
                    table.remove(draft.quests, i)
                    -- The last one out: the ticket keeps the zone it shows.
                    if #draft.quests == 0 and view then draft.zone = placeOf(view) end
                    UI.ticketSyncZone(draft); drawTicket(); return
                end
            end
            if #draft.quests >= A().MAX_QUESTS then return end
            draft.quests[#draft.quests + 1] = id
            UI.ticketSyncZone(draft)
            drawTicket()
        end,
        hasPicks = function() return #draft.quests > 0 or draft.zone ~= nil end,
        onClear = function() UI.ticketClear(draft); view = nil; drawTicket() end })
end
-- The dungeon a draft's quests belong to (the first dungeon quest), R-16.27.
function UI.questDungeonFor(d)
    local log = A().questLog() or {}
    local found
    for _, q in ipairs(d.quests) do
        local dg = UI.questDungeon(log[q])
        if dg then found = dg; break end
    end
    if found then d.dungeon, d.questDungeon = found, true
    elseif d.questDungeon then d.dungeon, d.questDungeon = nil, nil end
end

-- The dungeon a quest log zone header names (ids of AdventureData), or nil.
function UI.questDungeon(info)
    local zone = info and str(info.zone)
    if not zone or zone == "" then return nil end
    for _, dg in ipairs(ns.AdventureData.DUNGEONS) do
        local base = dg.name:match("^(.-)：") or dg.name
        if zone == dg.name or zone == base or zone:find(base, 1, true) then return dg.id end
    end
    return nil
end

-- Where I am (R-17.20: a zone without quests in my log can still be chosen).
function UI.currentZone()
    local z = ns.call(GetRealZoneText)
    if type(z) ~= "string" or z == "" then z = ns.call(GetZoneText) end
    return type(z) == "string" and z ~= "" and z or nil
end

---------------------------------------------------------------------------
-- GF-002-H (R-16.27, R-16.29): the quest picker. Grouped by the quest log's
-- zone headers; a row: the quest (or its dungeon's) art, the full name, the
-- level in its difficulty color; ❗ when an open adventure ticket wants it.
-- GF-002-J (R-17.20, R-17.21; owner 0.14.0): group / elite quests first with
-- their mark, the others dimmer; tickets pick the zone first; worker tickets
-- can take a whole zone (全區); pages (◀ 1/3 ▶) so it never leaves the screen.
---------------------------------------------------------------------------

UI.QUEST_PICKER_NAME = "GreenFangToolkit_QuestPicker"
UI.QP_ROW, UI.QP_HEAD, UI.QP_COL_W, UI.QP_MAX_Y = 30, 32, 420, 480
-- GF-UI-K: 全區 at a zone row's right end (after the count).
-- GF-UI-N (owner 0.16.12: the left column's 「全區」 ran over the right column's zone
-- names): the check and its name end QP_GAP before the next column; the zone name,
-- the elite mark and the count move left to make room (a long name ends in 「…」).
UI.QP_GAP, UI.QP_WHOLE_LABEL = 16, 40 -- 40: 「全選」 at 16 px with its margin
UI.QP_ZONE_WHOLE_X = UI.QP_COL_W - UI.QP_GAP - UI.QP_WHOLE_LABEL - 4 - 24
-- GF-UI-U (owner 0.16.24: 「母選項應該要可以看出來」): the count is 「已選 2／5」
-- once a zone has picks, so it is wider; the zone rows lost the purple group
-- mark (read as 「已選」), the quests keep it with a tip.
UI.QP_WHOLE_TEXT = "全選"
UI.QP_COUNT_W = 104 -- 「已選 12／15」
-- A zone row's columns: { name width, count x } with and without 全選.
function UI.qpZoneCols(whole)
    local countEnd = whole and (UI.QP_ZONE_WHOLE_X - 8) or (UI.QP_COL_W - 28)
    local countX = countEnd - UI.QP_COUNT_W
    return countX - 4 - 34, countX
end
-- GF-UI-U: how many of a zone's quests are picked: picked, all of them.
-- 日誌全部 or the zone's 全選 count as every one.
function UI.qpZoneSel(o, zone, quests)
    local total = #(quests or {})
    if total == 0 then return 0, 0 end
    if (o.all and o.all.on()) or (o.whole and zone ~= "其他" and o.whole.isOn(zone)) then return total, total end
    local n = 0
    for _, q in ipairs(quests) do if o.isOn(q.id) then n = n + 1 end end
    return n, total
end
-- 「5」 with nothing picked, else 「已選 2／5」.
function UI.qpCountText(sel, total)
    if (sel or 0) <= 0 then return tostring(total or 0) end
    return "已選 " .. sel .. "／" .. total
end
-- none / some / all (the 全選 box: empty, a bar in it, ticked).
function UI.qpState(sel, total)
    if (sel or 0) <= 0 or (total or 0) <= 0 then return "none" end
    return sel >= total and "all" or "some"
end
-- The picks of the whole log (日誌全部): picked, all of them.
function UI.qpLogSel(o, groups)
    local sel, total = 0, 0
    for _, gr in ipairs(groups or UI.questList()) do
        local s, t = UI.qpZoneSel(o, gr.zone, gr.quests)
        sel, total = sel + s, total + t
    end
    return sel, total
end
-- GF-UI-V (owner 0.16.25: 「沒有任務」 sat on the 「區域」 button): the empty
-- picker says why and what next, under the buttons.
UI.QP_ZONE_ONLY = "已選地區"
UI.QP_EMPTY_H = 60 -- up to three lines
function UI.qpEmptyText(o, zone)
    if o and o.zoneFirst and zone then
        return "你的任務日誌裡沒有「" .. zone .. "」的任務：按「區域」換一個有任務的地區，或按「完成」只寫地區、不帶任務。"
    end
    return "你的任務日誌裡沒有任務：先在遊戲裡接任務，再回來選。"
end
local qpicker
function UI.questList()
    local log = A().questLog() or {}
    local list = {}
    for id, info in pairs(log) do
        list[#list + 1] = { id = id, info = info, group = A().isGroupQuest(id, info) }
    end
    table.sort(list, function(x, y)
        local ox, oy = x.info.order or 0, y.info.order or 0
        if ox ~= oy then return ox < oy end
        return x.id < y.id
    end)
    local groups, byZone = {}, {}
    for _, q in ipairs(list) do
        local z = str(q.info.zone) ~= "" and q.info.zone or "其他"
        if not byZone[z] then byZone[z] = { zone = z, quests = {}, groups = 0 }; groups[#groups + 1] = byZone[z] end
        table.insert(byZone[z].quests, q)
        if q.group then byZone[z].groups = byZone[z].groups + 1 end
    end
    -- R-17.20: group / elite quests first in each zone (the log order otherwise).
    for _, gr in ipairs(groups) do
        table.sort(gr.quests, function(x, y)
            if x.group ~= y.group then return x.group end
            local ox, oy = x.info.order or 0, y.info.order or 0
            if ox ~= oy then return ox < oy end
            return x.id < y.id
        end)
    end
    return groups
end
-- The zones to choose from: where I am first (when it is not in the log), then the log's.
function UI.zoneList()
    local out, seen = {}, {}
    local here = UI.currentZone()
    for _, gr in ipairs(UI.questList()) do
        out[#out + 1] = { zone = gr.zone, count = #gr.quests, groups = gr.groups, here = gr.zone == here, quests = gr.quests }
        seen[gr.zone] = true
    end
    if here and not seen[here] then table.insert(out, 1, { zone = here, count = 0, groups = 0, here = true, quests = {} }) end
    return out
end

-- GF-UI-U: the 全選 box of a zone: ticked (all), a gold bar (some), empty (none).
function UI.qpCheck(b, state)
    b.state = state
    b.selected = state == "all"
    ns.GameIcons.set(b.tex, state == "all" and "check_on" or "check_off")
    if state == "some" then b.part:Show() else b.part:Hide() end
end
function UI.qpGreen(fs)
    local c = ns.Theme.C.good
    if fs then fs:SetTextColor(c[1], c[2], c[3]) end
end
-- The tip of a quest row: its name; the purple mark (團隊／精英), the exclamation mark (a ticket wants it).
UI.QP_GROUP_TIP = "紫色圖示：團隊／精英任務，通常要組隊才做得完，排在最前面。"
UI.QP_WANTED_TIP = "驚嘆號：有冒險單正在找這個任務。"
function UI.qpQuestTip(r)
    if not GameTooltip or not r.info then return end
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:AddLine(str(r.info.title), 1, 1, 1)
    if r.group then GameTooltip:AddLine(UI.QP_GROUP_TIP, 0.8, 0.6, 1, true) end
    if r.wanted then GameTooltip:AddLine(UI.QP_WANTED_TIP, 1, 0.82, 0, true) end
    GameTooltip:AddLine(r.selected and "已選；點一下取消" or "點一下選這個任務", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

function UI.questPicker(owner, opts)
    -- opts = { title, max, isOn(id), onToggle(id, info), all = { on, count, toggle() } (worker),
    --   zoneFirst, getZone(), onZone(zone) (ticket), whole = { isOn(zone), toggle(zone) } (worker) }
    if ns.Framework.closeMenu then ns.Framework.closeMenu() end
    local g = UI.grid and UI.grid()
    if g and g:IsShown() then g:Hide() end
    local O = ns.OrdersUI
    if not qpicker then
        qpicker = CreateFrame("Frame", UI.QUEST_PICKER_NAME, UIParent)
        qpicker:SetFrameStrata("TOOLTIP")
        if qpicker.SetFrameLevel then qpicker:SetFrameLevel(60) end
        ns.makeOpaque(qpicker, 0)
        qpicker:EnableMouse(true)
        ns.escRegister(qpicker, ns.ESC_LEVEL.menu)
        ns.Widgets.closeButton(qpicker)
        qpicker.title = ns.freeText(qpicker:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT))
        qpicker.title:SetPoint("TOPLEFT", qpicker, "TOPLEFT", 16, -12)
        qpicker.all = iconButton(qpicker, 28, "quest", nil, function() if qpicker.opts.all then qpicker.opts.all.toggle(); qpicker.draw() end end, "")
        -- 區域: back to the zones (tickets).
        qpicker.back = O.textButton(qpicker, tex("back", 18) .. " 區域", function()
            if qpicker.opts.onZone then qpicker.opts.onZone(nil) end
            qpicker.page = 1
            qpicker.draw()
        end)
        qpicker.heads, qpicker.rows, qpicker.zoneRows, qpicker.wholes = {}, {}, {}, {}
        qpicker.done = O.textButton(qpicker, tex("yes", 18) .. " 完成", function() qpicker:Hide() end, 96)
        -- GF-UI-V: the one way to take every pick out at once (left of 完成).
        -- GF-072-A: "cancel" was no key here (drew nothing); the same mark as the other 清除.
        qpicker.clear = O.textButton(qpicker, tex("no", 18) .. " 清除", function()
            if qpicker.opts.onClear and qpicker.opts.hasPicks and qpicker.opts.hasPicks() then
                qpicker.opts.onClear(); qpicker.page = 1; qpicker.draw()
            end
        end, 96)
        qpicker.prev = iconButton(qpicker, ns.ROW_ICON, "prev", "上一頁", function() qpicker.page = math.max(1, qpicker.page - 1); qpicker.draw() end)
        qpicker.prev.fieldNamed = "上一頁"
        qpicker.next = iconButton(qpicker, ns.ROW_ICON, "next", "下一頁", function() qpicker.page = math.min(qpicker.pages, qpicker.page + 1); qpicker.draw() end)
        qpicker.next.fieldNamed = "下一頁"
        ns.GameIcons.set(qpicker.prev.tex, "prev"); ns.GameIcons.set(qpicker.next.tex, "next")
        qpicker.pageText = ns.freeText(qpicker:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        -- GF-UI-V: placed under 「區域」 / 日誌全部 on every draw (it sat on 「區域」), wraps.
        qpicker.empty = qpicker:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
        qpicker.empty:SetWidth(UI.QP_COL_W - 20); qpicker.empty:SetJustifyH("LEFT")
        if qpicker.empty.SetWordWrap then qpicker.empty:SetWordWrap(true) end
        qpicker.page, qpicker.pages = 1, 1
        qpicker:Hide()
        local function row(k)
            local r = qpicker.rows[k]
            if r then return r end
            r = CreateFrame("Button", nil, qpicker)
            r:SetSize(UI.QP_COL_W - 20, UI.QP_ROW - 2)
            r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", r, "LEFT", 4, 0)
            r.want = r:CreateTexture(nil, "OVERLAY"); r.want:SetSize(16, 16); r.want:SetPoint("TOPLEFT", r.icon, "TOPLEFT", -6, 6)
            r.name = r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
            r.name:SetPoint("LEFT", r, "LEFT", 34, 0); r.name:SetWidth(UI.QP_COL_W - 150); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
            -- R-17.20: the group / elite mark before the level.
            r.elite = r:CreateTexture(nil, "ARTWORK"); r.elite:SetSize(18, 18); r.elite:SetPoint("LEFT", r, "LEFT", UI.QP_COL_W - 106, 0)
            r.level = r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
            r.level:SetPoint("LEFT", r, "LEFT", UI.QP_COL_W - 80, 0)
            -- GF-UI-A §1.5 / ★2: the list-row selection (gold title highlight + a 3 px bar), not flat yellow.
            r.pick = ns.Widgets.rowSelect(r)
            if r.SetHighlightTexture then r:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD") end
            ns.Theme.guardHover(r)
            r:SetScript("OnClick", function(self) qpicker.opts.onToggle(self.questId, self.info); qpicker.draw() end)
            -- GF-UI-U: what the purple mark and the exclamation mark mean, on the quest itself.
            r:SetScript("OnEnter", function(self) UI.qpQuestTip(self) end)
            r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            qpicker.rows[k] = r
            return r
        end
        local function zoneRow(k)
            local r = qpicker.zoneRows[k]
            if r then return r end
            r = CreateFrame("Button", nil, qpicker)
            r:SetSize(UI.QP_COL_W - 20, UI.QP_ROW - 2)
            r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", r, "LEFT", 4, 0)
            r.name = r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
            r.name:SetPoint("LEFT", r, "LEFT", 34, 0); r.name:SetWidth(UI.QP_COL_W - 150); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
            -- GF-UI-U: 「5」 or 「已選 2／5」 (green), right-aligned before 全選.
            r.count = r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
            r.count:SetWidth(UI.QP_COUNT_W); r.count:SetJustifyH("RIGHT")
            if r.count.SetWordWrap then r.count:SetWordWrap(false) end
            if r.SetHighlightTexture then r:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD") end
            ns.Theme.guardHover(r)
            r:SetScript("OnClick", function(self)
                qpicker.opts.onZone(self.zone)
                qpicker.page = 1
                qpicker.draw()
            end)
            qpicker.zoneRows[k] = r
            return r
        end
        local function head(k)
            local h = qpicker.heads[k]
            if h then return h end
            h = ns.freeText(qpicker:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
            h:SetTextColor(1, 0.82, 0)
            qpicker.heads[k] = h
            return h
        end
        -- R-17.21: 全區 next to a zone's name (worker tickets).
        local function whole(k)
            local b = qpicker.wholes[k]
            if b then return b end
            b = CreateFrame("Button", nil, qpicker)
            b:SetSize(24, 24)
            b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints()
            -- GF-UI-U: some of the zone picked: a gold bar in the empty box.
            b.part = b:CreateTexture(nil, "OVERLAY"); b.part:SetSize(12, 4); b.part:SetPoint("CENTER", b, "CENTER", 0, 0)
            ns.Theme.color(b.part, ns.Theme.C.gold, 1); b.part:Hide()
            ns.OrdersUI.setLabel(b, UI.QP_WHOLE_TEXT)
            b:SetScript("OnClick", function(self) qpicker.opts.whole.toggle(self.zone); qpicker.draw() end)
            qpicker.wholes[k] = b
            return b
        end
        function qpicker.draw()
            local o = qpicker.opts
            local wanted = A().wantedQuests()
            local top = -48
            if o.all then
                qpicker.all:Show()
                qpicker.all:ClearAllPoints(); qpicker.all:SetPoint("TOPLEFT", qpicker, "TOPLEFT", 16, top)
                -- GF-UI-U: the same rule as a zone: 「日誌全部 38」, or 「日誌全部 已選 7／38」.
                local sel, total = UI.qpLogSel(o)
                qpicker.allSel, qpicker.allState = sel, UI.qpState(sel, total)
                if sel > 0 then O.setLabel(qpicker.all, "日誌全部 " .. UI.qpCountText(sel, total))
                else O.setLabel(qpicker.all, "日誌全部" .. (o.all.count and (" " .. o.all.count) or "")) end
                O.setSelected(qpicker.all, o.all.on())
                if sel > 0 and not o.all.on() then UI.qpGreen(qpicker.all.label) end
                top = top - 40
            else qpicker.all:Hide() end
            local zone = o.zoneFirst and o.getZone() or nil
            if o.zoneFirst and zone then
                qpicker.back:Show()
                qpicker.back:ClearAllPoints(); qpicker.back:SetPoint("TOPLEFT", qpicker, "TOPLEFT", 16, top)
                top = top - 40
            else qpicker.back:Hide() end
            -- The entries, then pages of two columns.
            local entries = {}
            if o.zoneFirst and not zone then
                for _, z in ipairs(UI.zoneList()) do entries[#entries + 1] = { kind = "zone", z = z, h = UI.QP_ROW } end
            else
                for _, gr in ipairs(UI.questList()) do
                    if not zone or gr.zone == zone then
                        entries[#entries + 1] = { kind = "head", gr = gr, h = UI.QP_HEAD }
                        for _, q in ipairs(gr.quests) do entries[#entries + 1] = { kind = "quest", q = q, h = UI.QP_ROW } end
                    end
                end
            end
            local colH = UI.QP_MAX_Y + top -- the height a column may use
            local page, col, y = 1, 0, 0
            for _, e in ipairs(entries) do
                if y + e.h > colH and y > 0 then
                    col = col + 1; y = 0
                    if col > 1 then col, page = 0, page + 1 end
                end
                e.page, e.col, e.y = page, col, y
                y = y + e.h
            end
            qpicker.pages = page
            if qpicker.page > page then qpicker.page = page end
            local nh, nr, nz, nw = 0, 0, 0, 0
            local maxY, maxCol = 0, 0
            for _, e in ipairs(entries) do
                if e.page == qpicker.page then
                    local x, yy = 16 + e.col * UI.QP_COL_W, top - e.y
                    maxY = math.max(maxY, -yy + e.h); maxCol = math.max(maxCol, e.col)
                    if e.kind == "zone" then
                        nz = nz + 1
                        local r = zoneRow(nz)
                        r.zone = e.z.zone
                        local dg = UI.questDungeon({ zone = e.z.zone })
                        if dg then ns.GameIcons.set(r.icon, ns.GameIcons.dungeonKey(dg)) else ns.GameIcons.set(r.icon, e.z.here and "now" or "quest") end
                        local nameW, countX = UI.qpZoneCols(o.whole ~= nil)
                        r.name:SetWidth(nameW)
                        r.count:ClearAllPoints(); r.count:SetPoint("LEFT", r, "LEFT", countX, 0)
                        r.name:SetText(e.z.zone)
                        -- GF-UI-U: 「已選 2／5」 in green once something of the zone is picked.
                        local sel, total = UI.qpZoneSel(o, e.z.zone, e.z.quests)
                        r.sel, r.state = sel, UI.qpState(sel, total)
                        r.count:SetText(UI.qpCountText(sel, e.z.count))
                        -- GF-UI-V: the ticket's zone chosen without quests: 「已選地區」.
                        r.chosen = sel == 0 and o.chosenZone ~= nil and o.chosenZone() == e.z.zone
                        if r.chosen then r.count:SetText(UI.QP_ZONE_ONLY) end
                        if sel > 0 or r.chosen then UI.qpGreen(r.count); UI.qpGreen(r.name) else r.count:SetTextColor(0.85, 0.85, 0.85); r.name:SetTextColor(1, 1, 1) end
                        -- GF-UI-K: worker tickets take a whole zone right after its row (全區);
                        -- the row stops before the check so the two never overlap.
                        r:SetSize(o.whole and (UI.QP_ZONE_WHOLE_X - 10) or (UI.QP_COL_W - 20), UI.QP_ROW - 2)
                        r:ClearAllPoints(); r:SetPoint("TOPLEFT", qpicker, "TOPLEFT", x, yy); r:Show()
                        if o.whole and e.z.zone ~= "其他" and e.z.count > 0 then
                            nw = nw + 1
                            local b = whole(nw)
                            b.zone = e.z.zone
                            UI.qpCheck(b, r.state)
                            b:ClearAllPoints(); b:SetPoint("TOPLEFT", qpicker, "TOPLEFT", x + UI.QP_ZONE_WHOLE_X, yy - 2); b:Show()
                        end
                    elseif e.kind == "head" then
                        nh = nh + 1
                        local h = head(nh)
                        local sel, total = UI.qpZoneSel(o, e.gr.zone, e.gr.quests)
                        h.sel, h.state = sel, UI.qpState(sel, total)
                        h:SetText(e.gr.zone .. (sel > 0 and ("  " .. UI.qpCountText(sel, total)) or ""))
                        -- GF-UI-N: the zone name stops before 全區 (or the column's end); longer ends in 「…」.
                        h:SetWidth(o.whole and (UI.QP_ZONE_WHOLE_X - 8) or (UI.QP_COL_W - UI.QP_GAP - 8))
                        if h.SetWordWrap then h:SetWordWrap(false) end
                        h:SetJustifyH("LEFT")
                        h:ClearAllPoints(); h:SetPoint("TOPLEFT", qpicker, "TOPLEFT", x, yy - 6); h:Show()
                        if o.whole and e.gr.zone ~= "其他" then
                            nw = nw + 1
                            local b = whole(nw)
                            b.zone = e.gr.zone
                            UI.qpCheck(b, h.state)
                            b:ClearAllPoints(); b:SetPoint("TOPLEFT", qpicker, "TOPLEFT", x + UI.QP_ZONE_WHOLE_X, yy - 2); b:Show()
                        end
                    else
                        nr = nr + 1
                        local r = row(nr)
                        local q = e.q
                        r.questId, r.info, r.group = q.id, q.info, q.group
                        local dg = UI.questDungeon(q.info)
                        if dg then ns.GameIcons.set(r.icon, ns.GameIcons.dungeonKey(dg)) else ns.GameIcons.set(r.icon, "quest") end
                        r.name:SetText(str(q.info.title))
                        local lv = q.info.scaling and "s" or q.info.level
                        r.level:SetText(UI.levelMark(lv))
                        if q.group then ns.GameIcons.set(r.elite, "elite") else r.elite:Hide() end
                        -- R-17.20: the others dimmer, still selectable.
                        if q.group then r.name:SetTextColor(1, 1, 1); r.icon:SetAlpha(1)
                        else r.name:SetTextColor(0.72, 0.72, 0.72); r.icon:SetAlpha(0.6) end
                        if wanted[q.id] then setIcon(r.want, "attention"); r.want:Show() else r.want:Hide() end
                        r.wanted = wanted[q.id] == true
                        -- GF-UI-U: a quest under 日誌全部 or its zone's 全選 shows picked too
                        -- (clicking it takes it out and leaves the rest of the zone picked).
                        local all = (o.all and o.all.on()) or (o.whole and o.whole.isOn(q.info.zone))
                        local on = (o.isOn(q.id) or all) and true or false
                        r.selected = on
                        r.pick.set(on)
                        r:SetAlpha(1)
                        r:ClearAllPoints(); r:SetPoint("TOPLEFT", qpicker, "TOPLEFT", x, yy); r:Show()
                    end
                end
            end
            for k = nh + 1, #qpicker.heads do qpicker.heads[k]:Hide() end
            for k = nr + 1, #qpicker.rows do qpicker.rows[k]:Hide() end
            for k = nz + 1, #qpicker.zoneRows do qpicker.zoneRows[k]:Hide() end
            for k = nw + 1, #qpicker.wholes do qpicker.wholes[k]:Hide() end
            -- GF-UI-V: why there is nothing to pick, and what to do, in one sentence.
            local emptyText = #entries == 0 and UI.qpEmptyText(o, zone) or ""
            qpicker.empty:SetText(emptyText)
            qpicker.empty:ClearAllPoints(); qpicker.empty:SetPoint("TOPLEFT", qpicker, "TOPLEFT", 16, top - 4)
            if emptyText ~= "" then qpicker.empty:Show(); maxY = math.max(maxY, -top + UI.QP_EMPTY_H) else qpicker.empty:Hide() end
            local cols = qpicker.pages > 1 and 2 or (maxCol + 1)
            local width = 32 + cols * UI.QP_COL_W
            local height = (qpicker.pages > 1 and UI.QP_MAX_Y or math.max(maxY - top, 90 - top)) + 60
            qpicker:SetSize(width, height)
            UI.fitScreen(qpicker, width, height) -- GF-014-03
            qpicker.done:ClearAllPoints()
            qpicker.done:SetPoint("BOTTOMRIGHT", qpicker, "BOTTOMRIGHT", -16, 12)
            if o.onClear then
                qpicker.clear:ClearAllPoints(); qpicker.clear:SetPoint("RIGHT", qpicker.done, "LEFT", -10, 0)
                qpicker.clear:Show()
                local any = o.hasPicks and o.hasPicks() or false
                qpicker.clear.disabled = not any
                qpicker.clear:SetAlpha(any and 1 or 0.4)
            else qpicker.clear:Hide() end
            -- Pages: ◀ 1/3 ▶ at the bottom left (only with more than one).
            if qpicker.pages > 1 then
                qpicker.prev:ClearAllPoints(); qpicker.prev:SetPoint("BOTTOMLEFT", qpicker, "BOTTOMLEFT", 16, 14)
                qpicker.pageText:ClearAllPoints(); qpicker.pageText:SetPoint("LEFT", qpicker.prev, "RIGHT", 10, 0)
                qpicker.pageText:SetText(qpicker.page .. "/" .. qpicker.pages)
                qpicker.next:ClearAllPoints(); qpicker.next:SetPoint("LEFT", qpicker.pageText, "RIGHT", 10, 0)
                qpicker.prev:Show(); qpicker.next:Show(); qpicker.pageText:Show()
                ns.Widgets.setEnabled(qpicker.prev, qpicker.page > 1)
                ns.Widgets.setEnabled(qpicker.next, qpicker.page < qpicker.pages)
            else
                qpicker.prev:Hide(); qpicker.next:Hide(); qpicker.pageText:Hide()
            end
        end
    end
    qpicker.opts = opts
    qpicker.page = 1
    qpicker.title:SetText(opts.title or "任務")
    qpicker:ClearAllPoints()
    qpicker:SetPoint("TOPLEFT", owner or UIParent, owner and "BOTTOMLEFT" or "CENTER", 0, -4)
    UI.fitScreen(qpicker, qpicker.gfFit and qpicker.gfFit.w, qpicker.gfFit and qpicker.gfFit.h) -- GF-014-03
    qpicker:Show()
    qpicker.draw()
    return qpicker
end
function UI.questPickerFrame() return qpicker end

-- Set a slot's start directly (scripts and tests): "n" 現在, "t" the next quarter,
-- "f" 20:00 the day after tomorrow (其他日期). i = the slot (default 1).
function UI.pickTime(owner, mode, i)
    local sl = draft.slots[i or 1]
    if not sl then sl = {}; draft.slots[i or 1] = sl end
    if mode == "n" then sl.now, sl.start, sl.dayOff = true, nil, nil
    elseif mode == "t" then sl.now, sl.start, sl.dayOff = false, UI.nextQuarter(), nil
    else
        sl.now, sl.dayOff = false, 2
        sl.start = UI.dayStart(2) + 20 * 3600
    end
    drawTicket()
end

-- A slot's 開始 and 長度: the picker (現在, today / tomorrow, or the other day chosen).
function UI.pickStart(owner, i)
    return UI.editSlot(owner, draft.slots, i or 1, drawTicket)
end
-- The length of slot i in hours (nil = none); scripts and tests.
function UI.setDuration(h, i)
    local sl = draft.slots[i or 1]
    if sl then sl.dur = h end
    drawTicket()
end

-- 其他日期: the days after tomorrow (with the year), for one draft slot.
function UI.pickDay(owner, sl, redraw)
    sl = sl or draft.slots[1]
    redraw = redraw or drawTicket
    local items = {}
    for dayOff = 2, A().FUTURE_DAYS do
        items[#items + 1] = { text = UI.dayText(UI.dayStart(dayOff) + 43200), fn = function()
            local tod = (sl.start and not sl.now) and (sl.start - UI.dayStart(0, sl.start)) or 20 * 3600
            sl.now = false
            sl.dayOff = dayOff
            sl.start = UI.dayStart(dayOff) + tod
            redraw()
        end }
    end
    return UI.menu(owner, titled("日期", items))
end

---------------------------------------------------------------------------
-- Worker ticket (R-5.1 – R-5.4). GF-002-G: the chosen dungeons wrap over as
-- many lines as they need and the rows below move down (0.12.4 drew the
-- third line over 「任務」); 時段 uses the same 開始 / 時長 controls.
---------------------------------------------------------------------------

UI.WORKER_NAME = "GreenFangToolkit_WorkerPopup"

function UI.newWorkerDraft(mode)
    local mine = A().myWorker()
    if mine then
        local slots = {}
        for _, sl in ipairs(mine.slots or {}) do slots[#slots + 1] = UI.draftSlot(sl) end
        mine.slots = #slots > 0 and slots or { { now = true } }
        -- GF-002-I (R-17.10): 重開 = the same contents, new slots.
        if mine.closed or mode == "reopen" then mine.slots = { { now = true } }; mine.reopen = true end
        mine.closed, mine.closedAt = nil, nil
        return mine
    end
    local _, token = ns.call(UnitClass, "player")
    local main, alt = A().myRoles(token)
    return { dungeons = {}, quests = {}, allQuests = false, main = main, alt = alt, slots = { { now = true } } }
end

function UI.drawWorkerTitle()
    if not wpopup then return end
    local w = A().myWorker()
    local registered = w ~= nil and not w.closed
    -- GF-UI-A §2.6 item 1: no brackets in the title; the button says 更新 once registered.
    if wpopup.TitleText then wpopup.TitleText:SetText("職工單") end
    wpopup.save:SetText(tex("yes", 20) .. (registered and " 更新" or " 登記"))
    if registered then wpopup.remove:Show() else wpopup.remove:Hide() end
end

-- Lay buttons out left to right, wrapping before maxRight. Returns the number of lines.
function UI.wrapFlow(f, list, x0, y0, maxRight, lineH, gap)
    local x, y, lines = x0, y0, (#list > 0) and 1 or 0
    for _, b in ipairs(list) do
        local span = ns.OrdersUI.buttonSpan(b)
        if x > x0 and x + span > maxRight then
            x, y, lines = x0, y - lineH, lines + 1
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        b.flowX, b.flowY = x, y
        x = x + span + gap
    end
    return lines
end
UI.CHIP_LINE = 42

function UI.drawWorker()
    if not (wpopup and wdraft) then return end
    local f = wpopup
    local O = ns.OrdersUI
    local X = f.controlX
    for i, id in ipairs(wdraft.dungeons) do
        local c = f.chips[i]
        if not c then
            c = iconButton(f, ns.ICON, "dungeon", nil, function(self) UI.toggleWorkerDungeon(self.dungeon) end, "")
            f.chips[i] = c
        end
        ns.GameIcons.set(c.tex, ns.GameIcons.dungeonKey(id))
        c.dungeon = id
        c.tip = ns.AdventureData.byId[id] and ns.AdventureData.byId[id].name
        O.setLabel(c, ns.AdventureData.short(id))
        c:Show()
    end
    for i = #wdraft.dungeons + 1, #f.chips do f.chips[i]:Hide() end
    local shown = {}
    for i = 1, #wdraft.dungeons do shown[#shown + 1] = f.chips[i] end
    shown[#shown + 1] = f.addDungeon
    local lines = UI.wrapFlow(f, shown, X, f.top, f.width - 24, UI.CHIP_LINE, 16)
    -- The rows below follow the chips.
    local y = f.top - lines * UI.CHIP_LINE - 10
    local function place(fs, ctl, yy)
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", f, "TOPLEFT", O.FIELD_X, yy - 8)
        if ctl then ctl:ClearAllPoints(); ctl:SetPoint("TOPLEFT", f, "TOPLEFT", X, yy) end
    end
    place(f.questField, f.quests, y)
    -- GF-002-I (R-17.19): 自動 (group / elite quests I accept join this ticket), after 選擇任務.
    O.setSelected(f.autoAdd, A().autoAddOn())
    y = y - O.ROW_STEP
    place(f.mainField, nil, y); UI.gridPlace(f, f.mainList, X, y, UI.ROLE_COL); y = y - O.ROW_STEP
    place(f.altField, nil, y); UI.gridPlace(f, f.altList, X, y, UI.ROLE_COL); y = y - O.ROW_STEP
    -- GF-002-H: 時段 chips (1-5), each with its picker; the window grows with them.
    place(f.slotField, nil, y)
    local slotLines = math.max(1, UI.drawSlotChips(f, wdraft.slots, f.slotChips, f.addSlot, X, y,
        function(self, i) UI.toggleSlotEditor(f, i) end)) -- GF-UI-G: the same editor as the adventure ticket
    f.slots = f.slotChips[1]
    local extra = UI.placeSlotEditor(f, X, y - slotLines * UI.CHIP_LINE - 2)
    y = y - slotLines * UI.CHIP_LINE - 10 - extra
    f:SetHeight(-y + 70)
    UI.fitScreen(f, 740, -y + 70) -- GF-014-03
    for _, r in ipairs(A().ROLES) do
        O.setSelected(f.mainRoles[r], wdraft.main == r)
        O.setSelected(f.altRoles[r], wdraft.alt == r)
    end
    local qn = UI.workerQuests({ allQuests = wdraft.allQuests, quests = wdraft.quests, questNames = wdraft.questNames,
        questCount = wdraft.allQuests and A().questCount() or nil, zoneList = wdraft.zones }, 2)
    local qText = qn ~= "" and (tex("quest", 20) .. " " .. qn) or "選擇任務"
    f.quests:SetText(qText)
    f.quests.gfWidth = ns.labelWidth(qText) + 28
    f.quests:SetSize(f.quests.gfWidth, ns.BUTTON_H)
    f.autoAdd:ClearAllPoints()
    f.autoAdd:SetPoint("LEFT", f.quests, "RIGHT", 16, 0)
    UI.drawWorkerTitle()
end
local drawWorker = function() UI.drawWorker() end

UI.WORKER_FIELDS = { "副本", "任務", "職責", "副職責", "時段" } -- GF-072-A: 副本 (as the ticket form)
function UI.openWorker(mode)
    wdraft = (mode ~= "reopen" and UI.takeDraft("worker", UI.workerDraftKey(mode))) or UI.newWorkerDraft(mode) -- GF-014-03
    wdraft.draftMode = mode
    if not wpopup then
        local f = ns.popupWindow(UI.WORKER_NAME, 740, 420)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:HookScript("OnHide", function() UI.keepDraft("worker") end) -- GF-014-03
        ns.Theme.formPanel(f) -- GF-UI-G: the opaque form colour
        f:SetPoint("CENTER", 0, 40)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        local O = ns.OrdersUI
        local FX = O.FIELD_X
        local X = O.controlX(UI.WORKER_FIELDS)
        f.controlX, f.top, f.width = X, -48, 740
        local field = O.fieldLabel
        f.dungeonField = field(f, "副本", FX, f.top - 8)
        f.chips = {}
        f.addDungeon = O.textButton(f, "＋副本", function(self) UI.pickWorkerDungeons(self) end)
        f.questField = field(f, "任務", FX, 0)
        f.quests = O.textButton(f, "選擇任務", function(self) UI.pickWorkerQuests(self) end)
        f.autoAdd = iconButton(f, ns.ICON, "elite", "團體／精英任務", function() UI.toggleAutoAdd() end, "自動")
        f.mainField = field(f, "職責", FX, 0)
        f.altField = field(f, "副職責", FX, 0)
        f.mainRoles, f.altRoles, f.mainList, f.altList = {}, {}, {}, {}
        for _, r in ipairs(A().ROLES) do
            -- GF-002-J (owner): the round role icon alone; its name in the tooltip.
            local m = iconButton(f, ns.ICON, r, UI.ROLE_NAME[r], function()
                wdraft.main = r; if wdraft.alt == r then wdraft.alt = nil end; drawWorker()
            end)
            m.fieldNamed = UI.ROLE_NAME[r]
            f.mainRoles[r] = m
            f.mainList[#f.mainList + 1] = m
            local a = iconButton(f, ns.ICON, r, UI.ROLE_NAME[r], function()
                wdraft.alt = (wdraft.alt == r or wdraft.main == r) and nil or r; drawWorker()
            end)
            a.fieldNamed = UI.ROLE_NAME[r]
            f.altRoles[r] = a
            f.altList[#f.altList + 1] = a
        end
        f.roles = f.mainRoles.t
        f.slotField = field(f, "時段", FX, 0)
        f.slotChips = {}
        f.addSlot = O.textButton(f, "＋時段", function() UI.addSlotInline(f) end)
        f.slotListFn = function() return wdraft and wdraft.slots end -- GF-UI-G: the slot editor
        f.slotRedraw = function() drawWorker() end
        f.remove = iconButton(f, ns.ICON, "no", "移除", function() A().removeWorker(); f:Hide(); UI.refresh() end, "移除")
        f.remove:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", FX, 18)
        f.save = O.textButton(f, tex("yes", 20) .. " 登記", function() UI.saveWorker() end, 120)
        -- GF-072-A (D-041 rule 1): a 取消 on the right (as the X / ESC: nothing saved), the main button left of it.
        f.cancel = O.textButton(f, "取消", function() f:Hide() end, 80)
        f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 18)
        f.save:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
        f:Hide()
        wpopup = f
    end
    wpopup.slotEditIndex = nil -- GF-UI-G: a new form starts with every slot folded
    wpopup:Show()
    drawWorker()
    return wdraft
end
function UI.workerDraft() return wdraft end

function UI.saveWorker(d)
    d = d or wdraft
    local o = {}
    for k, v in pairs(d) do o[k] = v end
    o.slots = {}
    for _, ds in ipairs(d.slots or {}) do o.slots[#o.slots + 1] = UI.slotData(ds) end
    local ok = A().setWorker(o)
    if wpopup then wpopup:Hide() end
    if ok then UI.dropDraft("worker") end -- GF-014-03
    UI.refresh()
    return ok
end

-- GF-002-I (R-17.19): the toggle is kept per character at once (not with 登記).
function UI.toggleAutoAdd()
    A().setAutoAdd(not A().autoAddOn())
    if wpopup and wpopup.autoAdd then ns.OrdersUI.setSelected(wpopup.autoAdd, A().autoAddOn()) end
    return A().autoAddOn()
end

function UI.toggleWorkerDungeon(id)
    for i, x in ipairs(wdraft.dungeons) do if x == id then table.remove(wdraft.dungeons, i); drawWorker(); return false end end
    wdraft.dungeons[#wdraft.dungeons + 1] = id
    drawWorker()
    return true
end

function UI.pickWorkerDungeons(owner)
    return UI.dungeonGrid(owner, function(id) UI.toggleWorkerDungeon(id) end, function(id)
        for _, x in ipairs(wdraft.dungeons) do if x == id then return true end end
        return false
    end, nil, wpopup, UI.hasNow(wdraft))
end

function UI.pickWorkerQuests(owner)
    -- R-16.29: 日誌全部 (with the count) or the quests one by one; ❗ = an open ticket wants it.
    -- GF-UI-K (owner: 「操作盡量統一」): the same first view as the adventure
    -- ticket, the zones; a zone opens its quests. The rules stay the worker
    -- ticket's: any number, from any zones, 全區 on each zone, 日誌全部 on top.
    -- The open zone is only the picker's (nothing is saved for it).
    -- GF-UI-U (owner: 「母選項應該要可以看出來」): one rule for a zone and for
    -- the whole log: every quest under it picked = its box ticked (全選 /
    -- 日誌全部), one taken out = back to the others picked one by one.
    local zone = nil
    return UI.questPicker(owner, { title = "選擇任務", zoneFirst = true,
        getZone = function() return zone end,
        onZone = function(z) zone = z end,
        all = { count = A().questCount(), on = function() return wdraft.allQuests == true end,
            toggle = function() UI.workerPickAll(not wdraft.allQuests) end },
        -- GF-002-J (R-17.21): 全選 (全區) = every quest of that zone in my log.
        whole = { isOn = function(z) return UI.workerHasZone(z) end,
            toggle = function(z) UI.workerPickZone(z, not (wdraft.allQuests or UI.workerHasZone(z))) end },
        isOn = function(id) for _, x in ipairs(wdraft.quests) do if x == id then return true end end return false end,
        onToggle = function(id, info) UI.workerPickQuest(id, info) end })
end

-- GF-UI-U: the worker draft's quest picks (日誌全部, whole zones, quests one by
-- one), kept so a full zone is always its 全選 and a full log its 日誌全部.
local function removeValue(list, v)
    for i = #list, 1, -1 do if list[i] == v then table.remove(list, i) end end
end
local function hasValue(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end
function UI.workerHasZone(z) return hasValue(wdraft.zones, z) end
-- 日誌全部 off, everything it covered picked the other way (each zone 全選,
-- the quests without a zone one by one).
local function openAll()
    if not wdraft.allQuests then return end
    wdraft.allQuests = false
    wdraft.zones, wdraft.quests = {}, {}
    for _, gr in ipairs(UI.questList()) do
        if gr.zone == "其他" then
            for _, q in ipairs(gr.quests) do wdraft.quests[#wdraft.quests + 1] = q.id end
        else wdraft.zones[#wdraft.zones + 1] = gr.zone end
    end
end
-- Full zones become 全選; a full log becomes 日誌全部.
function UI.workerTidyQuests()
    wdraft.zones, wdraft.quests = wdraft.zones or {}, wdraft.quests or {}
    if wdraft.allQuests then return end
    local groups = UI.questList()
    local covered, total = 0, 0
    for _, gr in ipairs(groups) do
        local whole = gr.zone ~= "其他" and hasValue(wdraft.zones, gr.zone)
        local n = 0
        for _, q in ipairs(gr.quests) do if whole or hasValue(wdraft.quests, q.id) then n = n + 1 end end
        if not whole and gr.zone ~= "其他" and n > 0 and n == #gr.quests then
            for _, q in ipairs(gr.quests) do removeValue(wdraft.quests, q.id) end
            wdraft.zones[#wdraft.zones + 1] = gr.zone
        end
        covered, total = covered + n, total + #gr.quests
    end
    if total > 0 and covered == total then
        wdraft.allQuests = true
        wdraft.zones, wdraft.quests = {}, {}
    end
end
-- 日誌全部 on (everything) or off (nothing).
function UI.workerPickAll(on)
    wdraft.allQuests = on and true or false
    wdraft.zones, wdraft.quests = {}, {}
    drawWorker()
end
-- A zone's 全選 on (its quests go into it) or off (none of them).
function UI.workerPickZone(z, on)
    openAll()
    wdraft.zones, wdraft.quests = wdraft.zones or {}, wdraft.quests or {}
    removeValue(wdraft.zones, z)
    for _, gr in ipairs(UI.questList()) do
        if gr.zone == z then for _, q in ipairs(gr.quests) do removeValue(wdraft.quests, q.id) end end
    end
    if on then wdraft.zones[#wdraft.zones + 1] = z end
    UI.workerTidyQuests()
    drawWorker()
end
-- One quest: picked or not; out of a 全選 zone (or 日誌全部), the rest stay picked.
function UI.workerPickQuest(id, info)
    openAll()
    wdraft.zones, wdraft.quests = wdraft.zones or {}, wdraft.quests or {}
    local z = info and str(info.zone) ~= "" and info.zone or nil
    if z and hasValue(wdraft.zones, z) then
        removeValue(wdraft.zones, z)
        for _, gr in ipairs(UI.questList()) do
            if gr.zone == z then
                for _, q in ipairs(gr.quests) do if q.id ~= id and not hasValue(wdraft.quests, q.id) then wdraft.quests[#wdraft.quests + 1] = q.id end end
            end
        end
        removeValue(wdraft.quests, id)
    elseif hasValue(wdraft.quests, id) then
        removeValue(wdraft.quests, id)
    else
        wdraft.quests[#wdraft.quests + 1] = id
    end
    UI.workerTidyQuests()
    drawWorker()
end

function UI.pickWorkerRoles(owner)
    local items = {}
    for _, r in ipairs(A().ROLES) do
        items[#items + 1] = { text = tex(r) .. " " .. UI.ROLE_NAME[r], fn = function() wdraft.main = r; if wdraft.alt == r then wdraft.alt = nil end drawWorker() end }
    end
    return UI.menu(owner, items)
end

-- 時段: the same picker as the adventure ticket (開始, 長度, 其他日期, 移除).
-- Scripts and tests: set slot i's start (nil = 現在).
function UI.setWorkerSlot(t, i)
    local sl = wdraft.slots[i or 1]
    if not sl then sl = {}; wdraft.slots[i or 1] = sl end
    if t then sl.now, sl.start = false, t else sl.now, sl.start, sl.dayOff = true, nil, nil end
    drawWorker()
end
function UI.pickWorkerSlots(owner, i)
    return UI.editSlot(owner, wdraft.slots, i or 1, drawWorker)
end

---------------------------------------------------------------------------
-- GF-002-H (R-16.5, R-16.7, R-16.8): pick slots of a ticket: several (申請,
-- 邀請, change my slots) or one (定案), each with its signups per role.
---------------------------------------------------------------------------

UI.CHOOSER_NAME = "GreenFangToolkit_SlotChooser"
local chooser
function UI.slotChooser(owner, opts)
    -- opts = { title, slots, counts = { [id] = { t, h, d, any, total } }, selected = { ids }, multi, button, onDone(ids) }
    if ns.Framework.closeMenu then ns.Framework.closeMenu() end
    local O = ns.OrdersUI
    if not chooser then
        chooser = CreateFrame("Frame", UI.CHOOSER_NAME, UIParent)
        ns.Widgets.closeButton(chooser)
        chooser:SetFrameStrata("TOOLTIP")
        if chooser.SetFrameLevel then chooser:SetFrameLevel(60) end
        ns.makeOpaque(chooser, 0)
        chooser:EnableMouse(true)
        ns.escRegister(chooser, ns.ESC_LEVEL.menu)
        chooser.title = ns.freeText(chooser:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT))
        chooser.title:SetPoint("TOPLEFT", chooser, "TOPLEFT", 14, -10)
        chooser.rows = {}
        for i = 1, 5 do
            local b = iconButton(chooser, ns.ICON, "today", nil, function(self) chooser.toggle(self.slotId) end, "")
            b:SetPoint("TOPLEFT", chooser, "TOPLEFT", 18, -44 - (i - 1) * 44)
            b.count = ns.freeText(chooser:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            b.count:SetPoint("TOPLEFT", chooser, "TOPLEFT", 400, -44 - (i - 1) * 44 - 8)
            chooser.rows[i] = b
        end
        chooser.go = O.textButton(chooser, "", function()
            local ids = {}
            for _, b in ipairs(chooser.rows) do if b:IsShown() and b.selected then ids[#ids + 1] = b.slotId end end
            if #ids == 0 then return end
            chooser:Hide()
            chooser.opts.onDone(ids)
        end, 110)
        function chooser.toggle(id)
            local o = chooser.opts
            for _, b in ipairs(chooser.rows) do
                if b:IsShown() then
                    if o.multi then
                        if b.slotId == id then O.setSelected(b, not b.selected) end
                    else O.setSelected(b, b.slotId == id) end
                end
            end
        end
        chooser:Hide()
    end
    chooser.opts = opts
    chooser.title:SetText(opts.title or "時段")
    local pre = {}
    for _, id in ipairs(opts.selected or {}) do pre[id] = true end
    local n = 0
    for i, b in ipairs(chooser.rows) do
        local sl = opts.slots[i]
        if sl then
            n = i
            b.slotId = sl.id
            ns.GameIcons.set(b.tex, sl.now and "now" or (UI.dayOffset(sl.s) <= 1 and "today" or "future"))
            local label = UI.slotText({ now = sl.now, s = sl.s, d = sl.d }):gsub("^|T.-|t ", "")
            O.setLabel(b, label)
            O.setSelected(b, pre[sl.id] == true)
            local c = opts.counts and opts.counts[sl.id]
            local parts = {}
            if c then
                if (c.any or 0) > 0 then parts[#parts + 1] = tex("any", 18) .. " " .. c.any end
                for _, r in ipairs(A().ROLES) do if (c[r] or 0) > 0 then parts[#parts + 1] = tex(r, 18) .. " " .. c[r] end end
            end
            b.count:SetText(table.concat(parts, "  "))
            b:Show(); b.count:Show()
        else b:Hide(); b.count:Hide() end
    end
    chooser.go:SetText(opts.button or (tex("yes", 18) .. " 完成"))
    chooser.go:ClearAllPoints()
    chooser.go:SetPoint("BOTTOMRIGHT", chooser, "BOTTOMRIGHT", -14, 12)
    chooser:SetSize(600, 44 + n * 44 + 56)
    chooser:ClearAllPoints()
    chooser:SetPoint("TOPLEFT", owner or UIParent, owner and "BOTTOMLEFT" or "CENTER", 0, -4)
    UI.fitScreen(chooser, 600, 44 + n * 44 + 56) -- GF-014-03
    chooser:Show()
    return chooser
end
function UI.chooser() return chooser end

---------------------------------------------------------------------------
-- GF-002-H (R-16.12 - R-16.14): the adventure calendar. One week a page,
-- up to 14 days ahead; each day shows the destinations of the tickets with a
-- slot that day (only the finalized slot once there is one). Frames: mine
-- gold, my signups green, finalized slots shine. Click a day: its tickets.
-- Only the tickets the toolkit synced; never the game's calendar.
---------------------------------------------------------------------------

UI.CALENDAR_NAME = "GreenFangToolkit_AdventureCalendar"
UI.CAL_CELL_W, UI.CAL_CELL_H, UI.CAL_ICONS = 132, 150, 6
UI.CAL_PAGES = math.floor(14 / 7) + 1 -- days 0-14: three pages (the last one has day 14)
local calendar
UI.CAL_MINE = { 1, 0.82, 0.2 }
UI.CAL_SIGNED = { 0.35, 1, 0.45 }

-- The items of one day (dayOff from today): { view, slot, mine, signed, final }.
-- GF-FIX-D (review 低-23): every day's items in one pass (the calendar asks for
-- 8 days a draw), kept while the tickets (Adv.all), the second and I are the same.
local calBuckets = {}
function UI.calendarBuckets()
    local views, t, my = A().all(), S().serverNow(), S().selfAuthor()
    if calBuckets.days and calBuckets.views == views and calBuckets.at == t and calBuckets.me == my then
        return calBuckets.days
    end
    local days = {}
    local list = {}
    for _, v in pairs(views) do list[#list + 1] = v end
    table.sort(list, function(x, y) return x.id < y.id end)
    for _, v in ipairs(list) do
        if not v.closed then
            local slots = (v.final and v.slotById and v.slotById[v.final]) and { v.slotById[v.final] } or (v.slots or {})
            local mineRow
            for _, l in ipairs({ v.members, v.waitlist, v.pending }) do
                for _, x in ipairs(l) do if x.a == my then mineRow = x end end
            end
            local done = {}
            for _, sl in ipairs(slots) do
                local off = sl.now and 0 or UI.dayOffset(sl.s)
                if not done[off] then -- one entry per ticket a day
                    done[off] = true
                    local signed = false
                    if mineRow then
                        if not mineRow.slots then signed = true
                        else for _, id in ipairs(mineRow.slots) do if id == sl.id then signed = true end end end
                    end
                    days[off] = days[off] or {}
                    table.insert(days[off], { view = v, slot = sl, mine = v.leader == my, signed = signed, final = v.final == sl.id,
                        at = sl.now and 0 or sl.s })
                end
            end
        end
    end
    for _, out in pairs(days) do
        table.sort(out, function(x, y) if x.at ~= y.at then return x.at < y.at end return x.view.id < y.view.id end)
    end
    calBuckets.days, calBuckets.views, calBuckets.at, calBuckets.me = days, views, t, my
    return days
end
-- One day's items (read them, never change the list).
function UI.calendarItems(dayOff)
    return UI.calendarBuckets()[dayOff] or {}
end

-- GF-UI-Q (owner 0.16.19: 「上面的鑰匙圖案很重複，也看不懂作用」): the three
-- legend entries were one key icon each, told apart only by a faint glow. They
-- are a legend (not filters): each mark now has its own corner icon, the same on
-- the day's icons, the day's list and the legend, and the legend says it on hover.
--   我開的: a gold frame and the leader's crown (top left)
--   我報名: a green frame and the green check (top left)
--   已定案: the shine and the sealed scroll (bottom right)
UI.CAL_MARK = {
    mine = { art = "consent", color = UI.CAL_MINE, text = "我開的", tip = "你開的冒險單：金框，左上角有隊長皇冠" },
    signed = { art = "yes", color = UI.CAL_SIGNED, text = "我報名", tip = "你報名的冒險單：綠框，左上角有綠勾" },
    final = { art = "final", text = "已定案", tip = "時間已經定案的冒險單：圖示發亮，右下角有卷軸" },
}
UI.CAL_LEGEND = { "mine", "signed", "final" }

-- The marks on one icon frame ic (ic.tex the destination): the coloured frame,
-- the shine, the corner icons. size: the icon's size.
local function addMarks(ic, size)
    ic.glow = ic:CreateTexture(nil, "OVERLAY")
    local g = math.floor(size * 1.5 + 0.5) -- 32 -> 48 (GF-UI-A §2.8 item 4: 56 crowded the next icon)
    ic.glow:SetSize(g, g); ic.glow:SetPoint("CENTER", ic, "CENTER", 0, 0)
    if not Icons.set(ic.glow, ns.OrdersUI.GLOW) then ic.glow:SetColorTexture(1, 0.85, 0.4, 0.35) end
    if ic.glow.SetBlendMode then ic.glow:SetBlendMode("ADD") end
    ic.glow:Hide()
    ic.shine = ic:CreateTexture(nil, "OVERLAY"); ic.shine:SetAllPoints()
    if Icons.set(ic.shine, ns.OrdersUI.SHINE) then
        if ic.shine.SetBlendMode then ic.shine:SetBlendMode("ADD") end
        ic.shine:SetAlpha(0.6)
    end
    ic.shine:Hide()
    local c = math.max(12, math.floor(size / 2))
    ic.who = ic:CreateTexture(nil, "OVERLAY", nil, 2)
    ic.who:SetSize(c, c); ic.who:SetPoint("TOPLEFT", ic, "TOPLEFT", -3, 3)
    ic.who:Hide()
    ic.fin = ic:CreateTexture(nil, "OVERLAY", nil, 2)
    ic.fin:SetSize(c, c); ic.fin:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", 3, -3)
    ns.GameIcons.set(ic.fin, UI.CAL_MARK.final.art)
    ic.fin:Hide()
    return ic
end

local function frameIcon(cell, k)
    local ic = cell.icons[k]
    if ic then return ic end
    ic = CreateFrame("Frame", nil, cell)
    ic:SetSize(32, 32)
    ic.tex = ic:CreateTexture(nil, "ARTWORK"); ic.tex:SetAllPoints()
    addMarks(ic, 32)
    local col, row = (k - 1) % 3, math.floor((k - 1) / 3)
    ic:SetPoint("TOPLEFT", cell, "TOPLEFT", 12 + col * 38, -40 - row * 40)
    cell.icons[k] = ic
    return ic
end

-- Draw one icon: the destination, the frame and corner for mine / signed, the shine
-- and the scroll for finalized (the legend's marks).
function UI.calendarMark(ic, item)
    if item.view then UI.setDest(ic.tex, item.view) end
    local kind = item.mine and "mine" or item.signed and "signed" or nil
    local m = kind and UI.CAL_MARK[kind]
    if m then
        if ic.glow.SetVertexColor then ic.glow:SetVertexColor(m.color[1], m.color[2], m.color[3]) end
        ic.glow:Show()
        if ic.who then ns.GameIcons.set(ic.who, m.art); ic.who:Show() end
    else
        ic.glow:Hide()
        if ic.who then ic.who:Hide() end
    end
    if item.final then ic.shine:Show() else ic.shine:Hide() end
    if ic.fin then if item.final then ic.fin:Show() else ic.fin:Hide() end end
    ic.kind = kind or "other"
    ic.final = item.final
    ic:Show()
end

---------------------------------------------------------------------------
-- GF-UI-Q (owner 0.16.19: 「業務排成想要有周與月」): 週｜月. 週 = seven days from
-- the page's first day (as before: today, +7, +14); 月 = the month's days in a
-- 日-六 grid (6 rows), ◀ ▶ a month. Only days 0-14 hold tickets (Adv.FUTURE_DAYS),
-- so the others are dim and cannot be chosen. The choice is kept
-- (settings().calendarView). Each view's cells are made once and reused.
---------------------------------------------------------------------------

UI.CAL_VIEWS = { "week", "month" }
UI.CAL_MONTH_H, UI.CAL_MONTH_ICONS, UI.CAL_MONTH_ICON = 44, 2, 24
UI.CAL_TOP = -76           -- the week cells / the month's weekday line
UI.CAL_WIN_H = 640
UI.CAL_LIST_BOTTOM = -620  -- the day's list ends here
function UI.calendarView()
    local v = ns.settings().calendarView
    return v == "month" and "month" or "week"
end
function UI.setCalendarView(view)
    view = view == "month" and "month" or "week"
    local s = ns.db and ns.db.settings
    if s then s.calendarView = view end
    if calendar then
        calendar.page = 0
        if calendar.views then calendar.views.select(view) end
    end
    UI.drawCalendar()
    return view
end

-- Days in a month (year, month 1-12).
local function monthDays(y, m)
    if m == 2 then return (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) and 29 or 28 end
    if m == 4 or m == 6 or m == 9 or m == 11 then return 30 end
    return 31
end
-- The day offset (from today) of the 1st of the month `page` months from this one,
-- and that month's { year, month, days }.
function UI.monthStart(page)
    local d = dateTable(UI.dayStart(0) + 43200 - UI.skew())
    local off, y, m = -(d.day - 1), d.year, d.month
    for _ = 1, (page or 0) do
        off = off + monthDays(y, m)
        m = m + 1
        if m > 12 then m, y = 1, y + 1 end
    end
    return off, { year = y, month = m, days = monthDays(y, m) }
end
-- How many month pages hold a day 0-14 (this month, and the next when day 14 is in it).
function UI.monthPages()
    local n = 1
    while UI.monthStart(n) <= A().FUTURE_DAYS do n = n + 1 end
    return n
end

-- The marks' tooltips (the legend and the corner icons say the same).
local function legendEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(self.gfTip)
    GameTooltip:Show()
end
local function legendLeave() GameTooltip:Hide() end

local function makeCell(f, w, h)
    local cell = CreateFrame("Button", nil, f)
    cell:SetSize(w, h)
    cell.bg = cell:CreateTexture(nil, "BACKGROUND"); cell.bg:SetAllPoints()
    cell.head = ns.freeText(cell:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    cell.more = ns.freeText(cell:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    cell.icons = {}
    cell.frame = ns.Widgets.goldFrame(cell, 2)
    cell.pick = ns.Widgets.rowSelect(cell)
    if cell.SetHighlightTexture then cell:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD") end
    ns.Theme.guardHover(cell) -- GF-UI-D2: a day outside the 14 days stays dark
    cell:SetScript("OnClick", function(self)
        if not self.enabled then return end
        f.day = self.dayOff
        f.listOffset = 0
        UI.drawCalendar()
    end)
    return cell
end

-- A month cell's small icons (made when first needed, reused).
local function monthIcon(cell, k)
    local ic = cell.icons[k]
    if ic then return ic end
    local s = UI.CAL_MONTH_ICON
    ic = CreateFrame("Frame", nil, cell)
    ic:SetSize(s, s)
    ic.tex = ic:CreateTexture(nil, "ARTWORK"); ic.tex:SetAllPoints()
    addMarks(ic, s)
    ic:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -8 - (k - 1) * (s + 8), -(UI.CAL_MONTH_H - s) / 2)
    cell.icons[k] = ic
    return ic
end

local function makeMonth(f)
    local W, H = UI.CAL_CELL_W, UI.CAL_MONTH_H
    f.weekdays = {}
    for i = 1, 7 do
        local l = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        l:SetPoint("TOPLEFT", f, "TOPLEFT", 30 + (i - 1) * (W + 4), UI.CAL_TOP)
        l:SetText(UI.WEEKDAY[i])
        l:Hide()
        f.weekdays[i] = l
    end
    f.monthCells = {}
    for i = 1, 42 do
        local cell = makeCell(f, W, H)
        local col, row = (i - 1) % 7, math.floor((i - 1) / 7)
        cell:SetPoint("TOPLEFT", f, "TOPLEFT", 20 + col * (W + 4), UI.CAL_TOP - 24 - row * (H + 4))
        cell.head:SetPoint("TOPLEFT", cell, "TOPLEFT", 8, -4)
        cell.more:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", 8, 4)
        cell:Hide()
        f.monthCells[i] = cell
    end
end

-- Where the chosen day's list starts in each view (below the cells).
function UI.calendarListTop(view)
    if view == "month" then return UI.CAL_TOP - 24 - 6 * (UI.CAL_MONTH_H + 4) - 12 end
    return UI.CAL_TOP - UI.CAL_CELL_H - 16
end
function UI.calendarListRows(view)
    return math.floor((UI.calendarListTop(view) - 32 - UI.CAL_LIST_BOTTOM) / ns.PAGE_ROW)
end

local function drawCell(f, cell, off, opts)
    cell.dayOff = off
    local inRange = off >= 0 and off <= A().FUTURE_DAYS
    local t = UI.dayStart(off) + 43200
    local d = dateTable(t - UI.skew())
    local items = inRange and UI.calendarItems(off) or {}
    cell.items = items
    if opts.month then
        cell.head:SetText(tostring(d.day))
        local max = UI.CAL_MONTH_ICONS
        for k = 1, max do
            local item = items[k]
            if item then UI.calendarMark(monthIcon(cell, k), item)
            elseif cell.icons[k] then cell.icons[k]:Hide() end
        end
        cell.more:SetText(#items > 0 and (#items .. " 張") or "")
    else
        cell.head:SetText(UI.WEEKDAY[d.wday] .. " " .. d.day)
        for k = 1, UI.CAL_ICONS do
            local item = items[k]
            if item then UI.calendarMark(frameIcon(cell, k), item)
            elseif cell.icons[k] then cell.icons[k]:Hide() end
        end
        cell.more:SetText(#items > UI.CAL_ICONS and ("+" .. (#items - UI.CAL_ICONS)) or "")
    end
    local other = opts.month and d.month ~= opts.month
    if off == 0 then cell.head:SetTextColor(1, 0.82, 0)
    elseif other then cell.head:SetTextColor(0.5, 0.5, 0.5)
    else cell.head:SetTextColor(1, 1, 1) end
    -- GF-UI-A §2.8 item 1: today = a 2 px gold frame; the chosen day = the bright
    -- row highlight and the gold frame (both: one frame and the highlight).
    local st = ns.COLOR and ns.COLOR.stripe or { 1, 1, 1, 0.04 }
    cell.bg:SetColorTexture(st[1], st[2], st[3], inRange and st[4] or st[4] / 2)
    cell.today, cell.chosen = off == 0, off == f.day
    cell.frame.set(cell.today or cell.chosen)
    cell.pick.set(cell.chosen)
    if cell.SetAlpha then cell:SetAlpha(inRange and 1 or 0.4) end
    cell.enabled = inRange
    cell:Show()
end

function UI.drawCalendar()
    if not (calendar and calendar:IsShown()) then return end
    local f = calendar
    local view = UI.calendarView()
    f.view = view
    local month = view == "month"
    if month and not f.monthCells then makeMonth(f) end
    local last = A().FUTURE_DAYS
    if month then
        local pages = UI.monthPages()
        f.page = math.max(0, math.min(pages - 1, f.page or 0))
        local first, m = UI.monthStart(f.page)
        local d1 = dateTable(UI.dayStart(first) + 43200 - UI.skew())
        local lead = (d1.wday or 1) - 1 -- 日 first
        f.weekLabel:SetText(m.year .. " 年 " .. m.month .. " 月")
        for i, cell in ipairs(f.monthCells) do drawCell(f, cell, first - lead + i - 1, { month = m.month }) end
        for _, cell in ipairs(f.cells) do cell:Hide() end
        for _, l in ipairs(f.weekdays) do l:Show() end
        f.prev.tip, f.next.tip = "上個月", "下個月"
        ns.Widgets.setEnabled(f.prev, f.page > 0)
        ns.Widgets.setEnabled(f.next, f.page < pages - 1)
    else
        local first = (f.page or 0) * 7
        f.weekLabel:SetText(UI.day(UI.dayStart(first) + 43200):sub(6) .. " - " .. UI.day(UI.dayStart(math.min(first + 6, last)) + 43200):sub(6))
        for i, cell in ipairs(f.cells) do drawCell(f, cell, first + i - 1, {}) end
        if f.monthCells then for _, cell in ipairs(f.monthCells) do cell:Hide() end end
        if f.weekdays then for _, l in ipairs(f.weekdays) do l:Hide() end end
        f.prev.tip, f.next.tip = "上一週", "下一週"
        -- GF-UI-A §2.8 item 5: the arrows are greyed out, not hidden (the week does not jump).
        ns.Widgets.setEnabled(f.prev, f.page > 0)
        ns.Widgets.setEnabled(f.next, f.page < UI.CAL_PAGES - 1)
    end
    -- The chosen day's tickets, below the cells (scrolls when more than fit).
    local top = UI.calendarListTop(view)
    local fit = math.min(#f.list, UI.calendarListRows(view))
    local items = UI.calendarItems(f.day or 0)
    f.listOffset = math.max(0, math.min(f.listOffset or 0, #items - fit))
    f.dayLabel:ClearAllPoints(); f.dayLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 24, top)
    f.dayLabel:SetText(UI.dayText(UI.dayStart(f.day or 0) + 43200))
    f.empty:ClearAllPoints(); f.empty:SetPoint("TOPLEFT", f, "TOPLEFT", 24, top - 36)
    f.listBar:ClearAllPoints(); f.listBar:SetPoint("TOPLEFT", f, "TOPLEFT", 20 + UI.CAL_LIST_W + ns.Widgets.SCROLL_GAP, top - 32)
    f.listBar.setHeight(fit * ns.PAGE_ROW)
    for k, row in ipairs(f.list) do
        local item = k <= fit and items[f.listOffset + k] or nil
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", f, "TOPLEFT", 20, top - 32 - (k - 1) * ns.PAGE_ROW)
        if item then
            row.item = item
            UI.setDest(row.dest, item.view)
            row.name:SetText(UI.destText(item.view))
            row.time:SetText(UI.slotText(item.slot))
            row.seats:SetText(UI.roleText(item.view))
            -- GF-UI-A §2.8 item 3: the state badge; mine / signed / finalized as on the day's icons.
            row.badge.set(UI.why(item.view), UI.WHY_OPTS)
            UI.calendarMark(row.mark, { mine = item.mine, signed = item.signed, final = item.final })
            row.kind = row.mark.kind
            row:Show()
        else row:Hide(); row.item = nil end
    end
    f.listBar.sync(f.listOffset, #items, fit)
    if #items > fit then f.listBar:Show() else f.listBar:Hide() end
    f.empty:SetText(#items == 0 and "沒有冒險單" or "")
end

UI.CAL_LIST_W = 7 * (UI.CAL_CELL_W + 4) - 4 - ns.Widgets.SCROLL_W - ns.Widgets.SCROLL_GAP

function UI.openCalendar()
    if not calendar then
        local W, H = UI.CAL_CELL_W, UI.CAL_CELL_H
        local winW = 40 + 7 * (W + 4)
        local f = ns.popupWindow(UI.CALENDAR_NAME, winW, UI.CAL_WIN_H)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:SetPoint("CENTER", 0, 40)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        if f.TitleText then f.TitleText:SetText("業務排程") end
        f.prev = iconButton(f, ns.ROW_ICON, "prev", "上一週", function() f.page = math.max(0, (f.page or 0) - 1); UI.drawCalendar() end)
        ns.GameIcons.set(f.prev.tex, "prev")
        f.prev:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -36)
        f.weekLabel = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        f.weekLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 60, -42)
        f.next = iconButton(f, ns.ROW_ICON, "next", "下一週", function()
            local pages = UI.calendarView() == "month" and UI.monthPages() or UI.CAL_PAGES
            f.page = math.min(pages - 1, (f.page or 0) + 1); UI.drawCalendar()
        end)
        ns.GameIcons.set(f.next.tex, "next")
        f.next:SetPoint("TOPLEFT", f, "TOPLEFT", 200, -36)
        -- The legend: three different marks, as on the icons below; the mouse says what each is.
        local lx = 260
        f.legend = {}
        for _, key in ipairs(UI.CAL_LEGEND) do
            local m = UI.CAL_MARK[key]
            local e = CreateFrame("Frame", nil, f)
            local textW = ns.labelWidth(m.text)
            e:SetSize(24 + 8 + textW, 24)
            e:SetPoint("TOPLEFT", f, "TOPLEFT", lx, -38)
            e.icon = e:CreateTexture(nil, "ARTWORK"); e.icon:SetSize(24, 24); e.icon:SetPoint("LEFT", e, "LEFT", 0, 0)
            ns.GameIcons.set(e.icon, m.art)
            e.label = ns.freeText(e:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            e.label:SetPoint("LEFT", e.icon, "RIGHT", 8, 0)
            e.label:SetText(m.text)
            local c = m.color
            if c then e.label:SetTextColor(c[1], c[2], c[3]) end
            e.key, e.gfTip = key, m.tip
            e:EnableMouse(true)
            e:SetScript("OnEnter", legendEnter)
            e:SetScript("OnLeave", legendLeave)
            f.legend[#f.legend + 1] = e
            lx = lx + 24 + 8 + textW + 28
        end
        -- 週｜月 (the same selected look as 進行中｜已結束).
        f.views = ns.Widgets.subTabs(f, { { key = "week", text = "週", w = 72 }, { key = "month", text = "月", w = 72 } },
            winW - 20 - ns.Widgets.CLOSE_SIZE - 16 - 2 * 72 - 8, -36, function(key) UI.setCalendarView(key) end)
        f.cells = {}
        for i = 1, 7 do
            local cell = makeCell(f, W, H)
            cell:SetPoint("TOPLEFT", f, "TOPLEFT", 20 + (i - 1) * (W + 4), UI.CAL_TOP)
            cell.head:SetPoint("TOPLEFT", cell, "TOPLEFT", 10, -10)
            cell.more:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -8, 8)
            f.cells[i] = cell
        end
        f.dayLabel = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        f.list = {}
        local rows = math.max(UI.calendarListRows("week"), UI.calendarListRows("month"))
        for k = 1, rows do
            local row = CreateFrame("Frame", nil, f)
            row:SetSize(UI.CAL_LIST_W, ns.PAGE_ROW)
            row.dest = row:CreateTexture(nil, "ARTWORK"); row.dest:SetSize(ns.ROW_ICON, ns.ROW_ICON)
            row.dest:SetPoint("LEFT", row, "LEFT", 4, 0)
            -- The marks over the destination (the legend's), on their own frame.
            row.mark = CreateFrame("Frame", nil, row)
            row.mark:SetSize(ns.ROW_ICON, ns.ROW_ICON); row.mark:SetPoint("LEFT", row, "LEFT", 4, 0)
            addMarks(row.mark, ns.ROW_ICON)
            row.glow = row.mark.glow
            local function text(x, w)
                local fs = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
                fs:SetPoint("LEFT", row, "LEFT", x, 0); fs:SetWidth(w); fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
                return fs
            end
            row.name = text(40, 250)
            row.time = text(300, 250)
            row.seats = text(560, 190)
            row.badge = ns.Widgets.statusBadge(row)
            row.badge:SetPoint("LEFT", row, "LEFT", 760, 0)
            row:Hide()
            f.list[k] = row
        end
        f.listBar = ns.Widgets.scrollBar(f, 4 * ns.PAGE_ROW, function(o) f.listOffset = o; UI.drawCalendar() end)
        f.listBar:Hide()
        if f.EnableMouseWheel then f:EnableMouseWheel(true) end
        f:SetScript("OnMouseWheel", function(_, delta) f.listBar.scrollBy(-(tonumber(delta) or 0)) end)
        f.empty = f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT)
        f:Hide()
        calendar = f
    end
    calendar.page, calendar.day, calendar.listOffset = 0, 0, 0
    calendar.views.select(UI.calendarView())
    UI.fitScreen(calendar, 40 + 7 * (UI.CAL_CELL_W + 4), UI.CAL_WIN_H) -- GF-014-03
    calendar:Show()
    UI.drawCalendar()
    return calendar
end
function UI.calendar() return calendar end

---------------------------------------------------------------------------
-- GF-UI-Q (owner 0.16.19: 「冒險說明的規則很亂，而且只有圖看不懂，另外也過時了」):
-- the 規則 card is plain sentences under short headings (an icon by each heading
-- only helps). Every rule is what Adventure.lua does now; every number comes from
-- it (FUTURE_DAYS, AUTO_BEFORE, AUTO_NO_LENGTH, SLACK, UNFINISHED_AFTER,
-- OFFLINE_CLOSE, FINAL_DUE, AUTO_SHARE, autoNeeded). One line each (no wrapping),
-- so the card scrolls by lines (Widgets.scrollBar and the mouse wheel).
---------------------------------------------------------------------------

UI.RULES_NAME = "GreenFangToolkit_AdventureRules"
UI.RULE_SIZES = { 3, 4, 5, 10, 20, 40 }
UI.RULES_W, UI.RULES_VIEW = 720, 456
UI.RULES_HEAD_H, UI.RULES_LINE_H = 38, 28
UI.RULES_TEXT_W = UI.RULES_W - 2 * ns.Widgets.CARD_PAD - ns.Widgets.SCROLL_W - ns.Widgets.SCROLL_GAP - 12
UI.RULES_COL_X, UI.RULES_COL_W = 140, 64
local rules

local function stateWord(st)
    local c = ns.Widgets.color(st) or { 1, 1, 1 }
    return string.format("|cff%02x%02x%02x%s|r", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5), A().STATE_NAME[st] or st)
end

-- The card's lines: { head = text, icon = GameIcons key } | { text = text } | { cols = { label, n, n ... } }.
function UI.rulesText()
    local Adv = A()
    local S = stateWord
    local arrow = " " .. ns.GameIcons.markup("arrow", 18) .. " " -- the game font has no →; the old card's arrow
    local min = function(sec) return math.floor(sec / 60 + 0.5) .. " 分鐘" end
    local hrs = function(sec) return math.floor(sec / 3600 + 0.5) .. " 小時" end
    local share = math.floor(Adv.AUTO_SHARE * 100 + 0.5) .. "%"
    local floor = Adv.autoNeeded({ size = 1 })
    local out = {}
    local function head(icon, text) out[#out + 1] = { head = text, icon = icon } end
    local function line(text) out[#out + 1] = { text = text } end
    head("adventure", "一張冒險單怎麼走")
    line(S("open") .. arrow .. S("final") .. arrow .. S("formed") .. arrow .. S("done") .. "，照順序往下走。")
    line("沒走完的單，會停在" .. S("ended") .. "、" .. S("unfinished") .. "或" .. S("cancel") .. "。")
    line("結束的單會移到「已結束」，留一天後清掉。")
    head("state_final", "什麼時候算已定案")
    line("只有一個時段：團長錄取第一個人，就自動定案。")
    line("有好幾個時段：團長按「定案」，選定其中一個。")
    line("最早的時段前 " .. min(Adv.FINAL_DUE) .. "還沒定案，團長那列會出現提醒。")
    head("state_formed", "什麼時候算成團")
    line(S("final") .. "之後，下面任一項成立，就自動" .. S("formed") .. "：")
    line("一、名額全部錄取滿了。")
    line("二、在時段內，同一隊裡的已錄取人數夠了（看最後的表）。")
    line("「時段內」＝定案時段開始前 " .. min(Adv.AUTO_BEFORE) .. "，到時段結束。")
    line("時段沒寫長度時，從開始算 " .. hrs(Adv.AUTO_NO_LENGTH) .. "。")
    head("state_done", "什麼時候算成行")
    line(S("formed") .. "時，團長按「完成」，就" .. S("done") .. "。")
    line("也會自動成行：在時段內、隊伍人數夠，再加上：")
    line("地城單是進到目的地地城；任務單是交了單上的任務。")
    line("團長或任一位已錄取的人看到就算（要裝工具箱）。")
    line("還在" .. S("final") .. "就自動成行時，也一起算成團。")
    head("state_ended", "過期、未成行、取消")
    line(S("open") .. "或" .. S("final") .. "，時段過了還沒成團：" .. S("ended") .. "。")
    line("看定案的時段；還沒定案就看最後一個時段。")
    line("時段沒寫長度：開始後 " .. min(Adv.SLACK) .. "算過了。")
    line("時間選「現在」又沒寫長度：不會過期。")
    line(S("formed") .. "後，時段結束再過 " .. hrs(Adv.UNFINISHED_AFTER) .. "還沒成行：" .. S("unfinished") .. "。")
    line("時段開始後，團長離線 " .. min(Adv.OFFLINE_CLOSE) .. "還沒成團：" .. S("cancel") .. "。")
    line("團長刪除有人報名的單，也算" .. S("cancel") .. "。")
    head("back", "退回與重開")
    line("團長按「退回」，單子往回退一步：")
    line(S("done") .. arrow .. S("formed") .. arrow .. S("final") .. arrow .. S("open") .. "。")
    line("只有一個時段的單，不能從" .. S("final") .. "退回" .. S("open") .. "。")
    line("退回後要重新進地城或重新組隊，才會再自動成團、成行。")
    line(S("ended") .. "、" .. S("unfinished") .. "、" .. S("cancel") .. "的單，團長可以按「重開」。")
    line("重開：內容照舊、重新選時間；新單開好，舊單就拿掉。")
    head("group", "隊伍要幾個人")
    line("同一隊裡的已錄取人數（團長也算），要到單子人數的 " .. share .. "，")
    line("小數無條件進位，最少 " .. floor .. " 人：")
    local sizes, needs = { "單子人數" }, { "隊伍至少" }
    for _, n in ipairs(UI.RULE_SIZES) do
        sizes[#sizes + 1] = tostring(n)
        needs[#needs + 1] = tostring(Adv.autoNeeded({ size = n }))
    end
    out[#out + 1] = { cols = sizes }
    out[#out + 1] = { cols = needs, gold = true }
    return out
end
function UI.ruleHeight(e) return e.head and UI.RULES_HEAD_H or UI.RULES_LINE_H end

-- The first line the card can start from and still end on the last line.
function UI.rulesMaxOffset(list)
    local h, k = 0, #list
    while k >= 1 and h + UI.ruleHeight(list[k]) <= UI.RULES_VIEW do
        h = h + UI.ruleHeight(list[k]); k = k - 1
    end
    return k
end

function UI.drawRules()
    local f = rules
    if not f then return end
    local list = f.list or UI.rulesText()
    f.list = list
    local maxOff = UI.rulesMaxOffset(list)
    f.offset = math.max(0, math.min(f.offset or 0, maxOff))
    local used = { ruleIcons = 0, ruleHeads = 0, ruleTexts = 0, ruleCols = 0 }
    local FONT = { ruleHeads = ns.FIELD_FONT, ruleTexts = ns.LABEL_FONT, ruleCols = ns.LABEL_FONT }
    local function pool(kind)
        used[kind] = used[kind] + 1
        local p, n = f[kind], used[kind]
        local o = p[n]
        if not o then
            if kind == "ruleIcons" then o = f:CreateTexture(nil, "ARTWORK"); o:SetSize(24, 24)
            else
                o = ns.freeText(f:CreateFontString(nil, "ARTWORK", FONT[kind]))
                o:SetJustifyH("LEFT"); o:SetWordWrap(false)
            end
            p[n] = o
        end
        return o
    end
    local y = -52
    local x0 = ns.Widgets.CARD_PAD
    f.shown = {}
    for k = f.offset + 1, #list do
        local e = list[k]
        local h = UI.ruleHeight(e)
        if -y - 52 + h > UI.RULES_VIEW then break end
        if e.head then
            local ic = pool("ruleIcons")
            ns.GameIcons.set(ic, e.icon)
            ic:ClearAllPoints(); ic:SetPoint("TOPLEFT", f, "TOPLEFT", x0, y - 8); ic:Show()
            local fs = pool("ruleHeads")
            fs:SetWidth(UI.RULES_TEXT_W - 32)
            fs:SetText(e.head); fs:SetTextColor(1, 0.82, 0)
            fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", f, "TOPLEFT", x0 + 32, y - 12); fs:Show()
            f.shown[#f.shown + 1] = fs
        elseif e.cols then
            for i, s in ipairs(e.cols) do
                local fs = pool("ruleCols")
                local cx = i == 1 and (x0 + 16) or (x0 + UI.RULES_COL_X + (i - 2) * UI.RULES_COL_W)
                fs:SetWidth(i == 1 and (UI.RULES_COL_X - 20) or UI.RULES_COL_W)
                fs:SetJustifyH(i == 1 and "LEFT" or "CENTER")
                fs:SetText(s)
                if e.gold and i > 1 then fs:SetTextColor(1, 0.82, 0) else fs:SetTextColor(1, 1, 1) end
                fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", f, "TOPLEFT", cx, y - 6); fs:Show()
            end
        else
            local fs = pool("ruleTexts")
            fs:SetWidth(UI.RULES_TEXT_W - 16)
            fs:SetText(e.text); fs:SetTextColor(1, 1, 1)
            fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", f, "TOPLEFT", x0 + 16, y - 6); fs:Show()
            f.shown[#f.shown + 1] = fs
        end
        y = y - h
    end
    for kind, n in pairs(used) do
        for k = n + 1, #f[kind] do f[kind][k]:Hide() end
    end
    f.bar.sync(f.offset, #list, #list - maxOff)
    if maxOff > 0 then f.bar:Show() else f.bar:Hide() end
    return f
end

function UI.openRules(owner)
    if ns.Framework.closeMenu then ns.Framework.closeMenu() end
    if not rules then
        rules = ns.Widgets.flowCard(UI.RULES_NAME, "規則")
        ns.Widgets.closeButton(rules)
        rules.ruleIcons, rules.ruleHeads, rules.ruleTexts, rules.ruleCols = {}, {}, {}, {}
        rules:SetSize(UI.RULES_W, 52 + UI.RULES_VIEW + ns.Widgets.CARD_PAD)
        rules.bar = ns.Widgets.scrollBar(rules, UI.RULES_VIEW, function(o) rules.offset = o; UI.drawRules() end)
        rules.bar:SetPoint("TOPRIGHT", rules, "TOPRIGHT", -ns.Widgets.CARD_PAD + 4, -52)
        if rules.EnableMouseWheel then rules:EnableMouseWheel(true) end
        rules:SetScript("OnMouseWheel", function(_, delta) rules.bar.scrollBy(-(tonumber(delta) or 0) * 2) end)
    end
    rules.list, rules.offset = UI.rulesText(), 0 -- the numbers are read again each time it opens
    UI.drawRules()
    rules:ClearAllPoints()
    if owner then rules:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4) else rules:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
    UI.fitScreen(rules, UI.RULES_W, 52 + UI.RULES_VIEW + ns.Widgets.CARD_PAD) -- GF-014-03
    rules:Show()
    return rules
end
function UI.rules() return rules end

---------------------------------------------------------------------------
-- Minimap: a second number for adventures (R-8.2), its own color and corner
---------------------------------------------------------------------------

function UI.updateBadge()
    local b = ns.Framework.minimapButton
    if not b then return end
    if not b.adventureBadge then
        b.adventureBadge = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.adventureBadge:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
        b.adventureBadge:SetTextColor(1, 0.35, 0.3)
    end
    local n = ns.guildState() == "guild" and A().attentionCount() or 0
    b.adventureBadge:SetText(n > 0 and tostring(n) or "")
    UI.badgeCount = n
end

-- Two lines of numbers in the minimap tooltip (R-8.2).
ns.Framework.tooltipLines = ns.Framework.tooltipLines or {}
table.insert(ns.Framework.tooltipLines, function(tip)
    local a = UI.badgeCount or 0
    local o = ns.OrdersUI and ns.OrdersUI.badgeCount or 0
    if a > 0 then tip:AddLine(tex("dungeon") .. " 冒險 " .. a, 1, 0.5, 0.45) end
    if o > 0 then tip:AddLine(ns.OrdersUI.tex("making") .. " 委託 " .. o, 1, 0.82, 0) end
end)

A().onChanged = function()
    ns.coalesce("adventure-page", 1, function()
        -- GF-FIX-D (review 中-10): refresh already draws the badge.
        if ns.Framework.isModuleShown("adventure") then UI.refresh() else UI.updateBadge() end
    end)
end
-- GF-FIX-D (review 中-15): the group finder's results came: the page shows them now.
if ns.NativeLFG then
    ns.NativeLFG.onChanged = function()
        if ns.Framework.isModuleShown("adventure") then UI.refresh() end
    end
end

---------------------------------------------------------------------------
-- GF-014-03: windows that belong to this page, and drafts that survive them.
---------------------------------------------------------------------------

-- Every small window of 冒險業務 (the forms keep their drafts, see keepDraft).
-- (only those made so far: each is made the first time it opens)
function UI.floatingFrames()
    local out = {}
    for _, f in pairs({ detail, chooser, picker, qpicker, grid, rules, calendar, popup, wpopup }) do out[#out + 1] = f end
    return out
end
function UI.closeFloating()
    local n = 0
    for _, f in ipairs(UI.floatingFrames()) do
        if f.IsShown and f:IsShown() then
            if f == grid then f.returnTo = nil end
            f:Hide(); n = n + 1
        end
    end
    return n
end

-- A form closed without 開單 / 登記 keeps its draft for UI.DRAFT_KEEP; the same
-- form (a new ticket, the same ticket unchanged, my worker ticket unchanged)
-- opens with it again. Saving drops it.
UI.DRAFT_KEEP = 30 * 60
local keptDrafts = {}
function UI.ticketDraftKey(v)
    if not v then return "new" end
    return tostring(v.id) .. "@" .. tostring(v.edited or v.created or "")
end
function UI.workerDraftKey(mode)
    local mine = A().myWorker()
    return tostring(mode or "") .. "@" .. tostring(mine and mine.expires or "none")
end
function UI.keepDraft(kind)
    local d = kind == "ticket" and draft or wdraft
    if not d then return end
    local key
    if kind == "ticket" then
        local v = d.editId and A().get(d.editId)
        key = d.editId and UI.ticketDraftKey(v or { id = d.editId }) or "new"
        if d.reopenOf then return end -- 重開 always starts from the ended ticket
    else
        key = UI.workerDraftKey(d.draftMode)
    end
    keptDrafts[kind] = { key = key, draft = d, at = ns.now() }
end
function UI.takeDraft(kind, key)
    local k = keptDrafts[kind]
    keptDrafts[kind] = nil
    if k and k.key == key and ns.now() - k.at <= UI.DRAFT_KEEP then return k.draft end
    return nil
end
function UI.dropDraft(kind) keptDrafts[kind] = nil end
function UI.keptDraft(kind) return keptDrafts[kind] end

---------------------------------------------------------------------------
-- GF-021-B (D-023): 邀請 from my own ticket (招募中 or 已定案): one window,
-- three ways in. 最近冒險夥伴 (empty until GF-021-C), a typed name (邀請 /
-- 密語), the guild roster (search, 10 a page, 邀請 or 撤回 on each row). Built
-- once, the first time it opens; drawn again only on a click or a typed letter
-- (nothing each frame, no timer, no event).
---------------------------------------------------------------------------
UI.INVITE_NAME = "GreenFangToolkit_AdventureInvite"
UI.INVITE_W, UI.INVITE_ROWS, UI.INVITE_ROW_H = 640, 10, 30
UI.INVITE_RECENT_EMPTY = "（之後的版本會在這裡列出最近一起冒險的人）"
UI.INVITE_REFUSED_ASK = " %s 婉拒過這張冒險單的邀請，確定再邀一次？"
local inviteWin

-- The roster rows for the window: not me; invited first, then online, then by name.
function UI.inviteRoster(v, filter)
    local snap = ns.Roster and ns.Roster.current and ns.Roster.current()
    local my = S().selfAuthor()
    local key = ns.keyName(str(filter):match("^%s*(.-)%s*$"))
    local out = {}
    for _, m in ipairs(snap and snap.members or {}) do
        local a = m.guid and S().authorOf(m.guid)
        if a and a ~= my and (key == "" or ns.keyName(m.name):find(key, 1, true)) then
            out[#out + 1] = { a = a, m = m, invited = A().invitedNow(v, a) ~= nil }
        end
    end
    table.sort(out, function(x, y)
        if x.invited ~= y.invited then return x.invited end
        if (x.m.online or false) ~= (y.m.online or false) then return x.m.online == true end
        return ns.keyName(x.m.name) < ns.keyName(y.m.name)
    end)
    return out
end

-- The words after a name: 已邀請 / 已在單上 / 婉拒過, and 有裝 / 不確定.
function UI.inviteNote(v, c)
    local A_ = A()
    local parts = {}
    if c.why == "invited" then parts[#parts + 1] = "已邀請，等回應"
    elseif c.why == "already" then parts[#parts + 1] = "已在這張單上" end
    if c.refused then parts[#parts + 1] = "婉拒過" end
    if c.reach then parts[#parts + 1] = A_.REACH_NAME[c.reach] end
    return table.concat(parts, "，")
end

-- Invite (asking first when they said no before). Returns what happened (tests):
-- "invited", "invited+whisper", "whisper", "confirm", or the Adv.INVITE_WHY key.
function UI.invitePerson(v, who)
    local Adv = A()
    local c = Adv.inviteCheck(v, who)
    local function go()
        local r = Adv.invitePerson(v, c)
        local name = ns.shortName(c.name)
        -- GF-021-B review: the whisper's own result decides the words (never 「打好了」 when it failed).
        local said = r.whisperHow and Adv.WHISPER_SAY[r.whisperHow] or nil
        if r.invited and said then UI.inviteSay("已邀請 " .. name .. "；不確定他有沒有裝工具箱：" .. said)
        elseif r.invited then UI.inviteSay("已邀請 " .. name .. "，等他回應")
        elseif said then UI.inviteSay(Adv.INVITE_WHY["not-member"] .. "：" .. said)
        elseif r.why then UI.inviteSay(Adv.INVITE_WHY[r.why] or "沒有邀請成功") end
        UI.refresh()
        if inviteWin and inviteWin:IsShown() then inviteWin.draw() end
        return (r.invited and r.whisper and "invited+whisper") or (r.invited and "invited") or (r.whisper and "whisper") or r.why or c.why or "none"
    end
    if c.can and c.refused then
        ns.Widgets.confirm(tex("invite", 18) .. string.format(UI.INVITE_REFUSED_ASK, ns.shortName(c.name)), go)
        return "confirm"
    end
    if c.can or c.why == "not-member" then return go() end
    UI.inviteSay(UI.whyText(c))
    return c.why
end
-- 撤回 (before an answer). Returns Adv.leader's result.
-- The plain reason for a check that cannot invite; several members with that 名字: who they are.
function UI.whyText(c)
    if c.why == "ambiguous" then
        return string.format("有 %d 位會友叫「%s」：%s。請打完整名字（名字 姓氏），或在下面的名冊搜尋", #c.same, c.name, table.concat(c.same, "、"))
    end
    return A().INVITE_WHY[c.why] or ""
end
function UI.uninvite(v, a)
    local okU, why = A().leader(v.id, "uninvite", a)
    local m = A().member(a)
    UI.inviteSay(okU and ("已撤回對 " .. ns.shortName(m and m.name or "?") .. " 的邀請") or (A().INVITE_WHY[why] or "對方已經回應了"))
    UI.refresh()
    if inviteWin and inviteWin:IsShown() then inviteWin.draw() end
    return okU, why
end
function UI.inviteSay(text)
    if inviteWin then inviteWin.say:SetText(text or "") end
end

function UI.openInvite(v)
    if not (v and A().canInviteTo(v)) then return nil end
    if ns.Framework.closeMenu then ns.Framework.closeMenu() end
    local O, T = ns.OrdersUI, ns.Theme
    if not inviteWin then
        local f = CreateFrame("Frame", UI.INVITE_NAME, UIParent)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:SetFrameStrata("TOOLTIP")
        if f.SetFrameLevel then f:SetFrameLevel(60) end
        ns.makeOpaque(f, 0)
        f:EnableMouse(true)
        ns.escRegister(f, ns.ESC_LEVEL.menu)
        ns.Widgets.closeButton(f)
        local function label(font)
            local fs = ns.freeText(f:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT))
            fs:SetJustifyH("LEFT")
            return fs
        end
        f.title = label(ns.TITLE_FONT); f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -12)
        f.count = label(); f.count:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -42)
        -- 最近冒險夥伴 (GF-021-C).
        f.recentHead = label(ns.FIELD_FONT); f.recentHead:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -72)
        f.recentHead:SetText("最近冒險夥伴"); f.recentHead:SetTextColor(1, 0.82, 0)
        f.recent = label(); f.recent:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -98); f.recent:SetWidth(UI.INVITE_W - 32)
        -- 打名字.
        f.nameHead = label(ns.FIELD_FONT); f.nameHead:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -128)
        f.nameHead:SetText("打名字"); f.nameHead:SetTextColor(1, 0.82, 0)
        f.name = T.editBox(f, 240, 28)
        f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -154)
        f.nameGo = O.textButton(f, tex("invite", 18) .. " 邀請", function() UI.invitePerson(f.v, f.name:GetText()) end, 90)
        f.nameGo:SetPoint("LEFT", f.name, "RIGHT", 8, 0)
        f.nameGo.fieldNamed = "打名字 邀請"
        f.nameTell = O.textButton(f, "密語", function()
            local c = A().inviteCheck(f.v, f.name:GetText())
            if c.why == "ambiguous" then UI.inviteSay(UI.whyText(c))
            elseif c.name and c.name ~= "" and c.why ~= "self" then
                local okW, how = A().openWhisper(A().whisperTarget(c), A().inviteWhisperText(f.v))
                UI.inviteSay(A().WHISPER_SAY[okW and how or "fail"])
            end
        end, 70)
        f.nameTell:SetPoint("LEFT", f.nameGo, "RIGHT", 8, 0)
        f.nameWhy = label(); f.nameWhy:SetPoint("LEFT", f.nameTell, "RIGHT", 10, 0); f.nameWhy:SetWidth(180)
        f.name:SetScript("OnTextChanged", function() f.drawName() end)
        f.name:SetScript("OnEnterPressed", function(self) self:ClearFocus(); UI.invitePerson(f.v, self:GetText()) end)
        -- 公會名冊. GF-072-A (D-041 rule 9): the one roster picker (RosterPick):
        -- search, class colours, role icons; 邀請 or 撤回 on each row as before.
        f.rosterHead = label(ns.FIELD_FONT); f.rosterHead:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -196)
        f.rosterHead:SetText("公會名冊"); f.rosterHead:SetTextColor(1, 0.82, 0)
        f.roster = ns.RosterPick.panel(f, { x = 110, y = -190, width = UI.INVITE_W - 32, rows = UI.INVITE_ROWS,
            rowH = UI.INVITE_ROW_H, noteX = 200,
            entries = function(q) return UI.inviteRoster(f.v, q) end,
            note = function(x)
                local c = A().inviteCheck(f.v, { a = x.a })
                return (x.m.online and "在線" or "離線") .. "，" .. UI.inviteNote(f.v, c)
                    .. ((not c.can and c.why ~= "invited" and c.why ~= "already") and ("，" .. (A().INVITE_WHY[c.why] or "")) or "")
            end,
            button = function(x)
                local c = A().inviteCheck(f.v, { a = x.a })
                if c.why == "invited" then return tex("no", 18) .. " 撤回", true, "uninvite" end
                return tex("invite", 18) .. " 邀請", c.can or false, "invite"
            end,
            onButton = function(x, b)
                if b.mode == "uninvite" then UI.uninvite(f.v, x.a) else UI.invitePerson(f.v, { a = x.a }) end
            end,
            onDraw = function(list, p) f.list, f.page, f.pages = list, p.page, p.pages end })
        -- The rows start under the search line, at the left edge (as before).
        for i, r in ipairs(f.roster.rows) do
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -226 - (i - 1) * UI.INVITE_ROW_H)
        end
        local y = -226 - UI.INVITE_ROWS * UI.INVITE_ROW_H - 8
        f.roster.prev:ClearAllPoints(); f.roster.prev:SetPoint("TOPLEFT", f, "TOPLEFT", 16, y)
        f.search, f.rows = f.roster.search, f.roster.rows
        f.prev, f.next, f.pageText = f.roster.prev, f.roster.next, f.roster.pageText
        f.say = label(); f.say:SetPoint("TOPLEFT", f, "TOPLEFT", 16, y - 40); f.say:SetWidth(UI.INVITE_W - 32)
        function f.drawName()
            local c = A().inviteCheck(f.v, f.name:GetText())
            local typed = c.name and c.name ~= ""
            -- §5.2: not in the guild: 邀請 grey with its reason; 密語 stays.
            ns.Widgets.setEnabled(f.nameGo, typed and (c.can or false))
            ns.Widgets.setEnabled(f.nameTell, typed and c.why ~= "self" and c.why ~= "closed" and c.why ~= "ambiguous")
            if not typed then f.nameWhy:SetText("")
            elseif c.can then f.nameWhy:SetText(UI.inviteNote(f.v, c))
            elseif c.why == "ambiguous" then f.nameWhy:SetText("請打完整名字"); UI.inviteSay(UI.whyText(c))
            else f.nameWhy:SetText(c.why == "unknown" and "" or (A().INVITE_WHY[c.why] or "")) end
            return c
        end
        function f.drawRoster() return f.roster.draw() end
        function f.draw()
            local v = A().get(f.v.id) or f.v
            f.v = v
            f.title:SetText(tex("invite", 20) .. " 邀請到冒險單：" .. plainDest(v))
            f.count:SetText(string.format("未回應的邀請 %d／上限 %d（剩餘座位＋%d）", #(v.invited or {}), A().inviteLimit(v), A().INVITE_EXTRA))
            local recent = A().recentPartners()
            f.recent:SetText(#recent == 0 and UI.INVITE_RECENT_EMPTY or "")
            f.drawName()
            f.drawRoster()
        end
        f:Hide()
        inviteWin = f
    end
    local f = inviteWin
    f.v, f.page = v, 1
    f.name:SetText(""); f.roster.reset()
    f.say:SetText("")
    f.draw()
    local h = 226 + UI.INVITE_ROWS * UI.INVITE_ROW_H + 80
    f:SetSize(UI.INVITE_W, h)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    UI.fitScreen(f, UI.INVITE_W, h)
    f:Show()
    return f
end
function UI.inviteFrame() return inviteWin end
