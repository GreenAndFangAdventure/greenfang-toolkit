-- UI: the roster module (first module of the toolkit window) and the export
-- window. GF-UI-B (0.13.1, GF-UI-A §2.2): 16 px text, 36 px rows, 24 px class
-- and 28 px profession icons, a 40 px tool bar, a 28 px header with arrow
-- textures, no sentences or time stamps on the page (the scan time is in
-- 同步與診斷), race in the tooltip.

local _, ns = ...
local str, keyName = ns.str, ns.keyName
local Export = ns.Export
local Icons = ns.Icons
-- GF-070-A: the toolkit's language (Locale.lua); the Chinese text is the key.
local L, Lf, Ln, N_ = ns.L, ns.Lf, ns.Ln, ns.N_

local UI = {}
ns.UI = UI

local ROW_HEIGHT = ns.PAGE_ROW -- GF-UI-B: 36 (was 23)
local panel, exportWindow
local rowScroll, rowContent, searchBox
-- Only the rows in view exist (GF-001-D14, EVAL-1000 §3.5): a small pool is
-- refilled while scrolling. matching is the sorted, filtered member list.
local rowWidgets = {}
local matching = {}
local rosterControls = {} -- disabled when the roster is not available
local exportEdit, exportInfo, partLabel, prevPart, nextPart
local exportParts, exportPartIndex, exportFormat = {}, 1, ""
-- GF-018-E: the export window is shared (名冊, 公會銀行): what the info line,
-- the instruction and the title say comes with the parts (UI.showExport).
local exportInfoFn, exportInstruction
local sortHeaders = {}
local manualScan = false

UI.sortKey, UI.sortAscending = "name", true
UI.SORT_KEYS = { name = true, rank = true, race = true, class = true, professions = true,
    level = true, zone = true, online = true, roles = true }
-- Professions cell (GF-001-D18, was text since D8): one line, the
-- profession's built-in icon and its skill points ("[icon]300"), primary
-- first (GF-ROSTER-PROF: in five fixed slots, see below). A third primary
-- is counted as "+N". Members known only from the guild roster (no points)
-- get the icon alone; a profession without an icon falls back to its name.
-- "－" (full-width, faint) means no data. Row height is unchanged.
-- GF-001-D19: icons 20 px (were 14), full colour for names-only members;
-- each icon has its own short tooltip, and a click filters the roster.
-- GF-UI-B: profession icons 28 px (were 20), the hammer 16 px (was 10).
-- GF-ROSTER-PROF (owner 2026-12-05, 0.16.45 screenshot: each icon followed
-- the width of the points before it, 1 / 20 / 255, so the icons did not line
-- up from row to row): five slots at fixed places instead of one after the
-- other. 主專業 1, 主專業 2 (in the order the data gives them, which is the
-- order they had before), then 急救, 釣魚, 烹飪 each in a slot of its own
-- (the owner's screenshot order). An unlearnt profession leaves its slot
-- empty. Every slot is an icon and the widest points, "300", measured in the
-- label font; the gaps shrink to fit the column (UI.profSlotLayout). A third
-- primary (old data) is counted as "+N", as before.
local LIST_SLOTS, LIST_GAP, GROUP_GAP = 5, 8, 6
local ICON_SIZE, ICON_GAP = ns.ROW_ICON, 2
UI.PROF_PRIMARY_SLOTS = 2
UI.PROF_SECONDARY_ORDER = { 129, 356, 185 } -- 急救, 釣魚, 烹飪
UI.PROF_WIDEST = "300"
local CLASS_ICON, BADGE_SIZE, STATUS_ICON = 24, 16, 16
UI.ICON_SIZE, UI.CLASS_ICON, UI.BADGE_SIZE, UI.STATUS_ICON = ICON_SIZE, CLASS_ICON, BADGE_SIZE, STATUS_ICON
UI.ROLE_MAIN, UI.ROLE_CAN = 24, 16 -- GF-010
UI.TOOLKIT_ICON = 16 -- GF-010-C: the wrench (has the toolkit)
UI.TOOLKIT_ART = "Interface\\Icons\\INV_Misc_Wrench_01" -- the toolkit's own icon (TOC IconTexture)
UI.TOOLKIT_FILTER = N_("工具箱") -- the filter's check box (tooltip: 只看有裝工具箱的)
UI.TOOLKIT_FILTER_TIP = N_("只看有裝工具箱的")
UI.TOOLKIT_FILTER_NOTE = N_("收到過對方工具箱資料的會友")
UI.TOOLKIT_OLD_ALPHA = 0.5 -- last data older than Profile.EARLIER (過期)
local NO_DATA = N_("－") -- GF-070-A: "-" in English (UI.noData)
local SECONDARY_COLOR, NAMES_COLOR, TEXT_COLOR = { 0.72, 0.8, 0.74 }, { 0.6, 0.6, 0.6 }, { 1, 1, 1 }
local NO_DATA_COLOR = { 0.42, 0.42, 0.42 }
local NAMES_ALPHA, SECONDARY_ALPHA = 1, 0.85
local ONLINE_COLOR, OFFLINE_COLOR = ns.COLOR.good, ns.COLOR.disabled
local RANK_COLOR = { 0.85, 0.82, 0.65 }

-- Make each visible row from the stored snapshot, never from a stale chat printout.
-- GF-001-Q: two note columns on the right (公會註記 for everyone, 幹部註記
-- only for those the game lets see it).
-- GF-UI-B (GF-UI-A §2.2 item 1): reflowed for the 16 px font; 種族 moved to
-- the tooltip. 4 px between columns; the notes share the last 124 px when
-- the officer column is shown (each 60), else 公會註記 takes all of it.
local columns = {
    -- GF-010: 職責 (round role icons) between 職業 and 專業; 角色, 會階, 職業,
    -- 位置 and 狀態 gave the room (專業 keeps 300 for five icons with points).
    -- GF-UI-Z (owner's 0.16.35 screenshot): long realm names, ranks and zones
    -- were cut. 角色 fits 8 full-width characters and a space plus the wrench,
    -- 會階 9, 位置 6 (16 px font); 職業, 等級, 狀態, 專業 and the notes gave
    -- the room (專業 still fits five icons with three-digit points, 296 px).
    { name = N_("角色"), key = "name", x = 4, w = 158 },
    { name = N_("會階"), key = "rank", x = 166, w = 146 },
    { name = N_("職業"), key = "class", x = 316, w = 76, icon = true },
    { name = N_("職責"), key = "roles", x = 396, w = 62, roles = true },
    { name = N_("專業"), key = "professions", x = 462, w = 296 },
    { name = N_("等級"), key = "level", x = 762, w = 42, firstDescending = true, center = true },
    { name = N_("位置"), key = "zone", x = 808, w = 98 },
    { name = N_("狀態"), key = "online", x = 910, w = 52, firstDescending = true, status = true },
    { name = N_("公會註記"), key = "note", x = 966, w = 74, noSort = true, wSplit = 36 },
    { name = N_("幹部註記"), key = "officerNote", x = 1004, w = 36, noSort = true, officer = true },
}
UI.columns = columns
ns.Locale.register(columns, "name") -- GF-070-A: the column names in English
-- GF-070-A: the faint "－" of an empty cell ("-" in English).
function UI.noData() return L(NO_DATA) end
UI.ROW_WIDTH = 1040
UI.CELL = {}
for j, col in ipairs(columns) do UI.CELL[col.key] = j end

---------------------------------------------------------------------------
-- Sorting and filtering (pure; covered by offline tests)
---------------------------------------------------------------------------

-- GF-FIX-B (review high-1, mid-6): what is worked out of a member's own
-- roster fields (sort keys, the search text) is kept per member table while
-- Roster.version stays the same. A scan that changed anything gives a new
-- version (and changed members are new tables), so nothing stale is shown.
local memo = { version = false, by = setmetatable({}, { __mode = "k" }) }
local function memoOf(m)
    local v = ns.Roster and ns.Roster.version or 0
    if memo.version ~= v then memo.version, memo.by = v, setmetatable({}, { __mode = "k" }) end
    local e = memo.by[m]
    if not e then e = {}; memo.by[m] = e end
    return e
end
UI.memoWork = 0 -- values worked out, not taken from the memo (tests, measurements)
local NONE = {} -- a memoised nil
local function memoised(m, k, make)
    local e = memoOf(m)
    local v = e[k]
    if v == nil then
        UI.memoWork = UI.memoWork + 1
        v = make(m)
        if v == nil then v = NONE end
        e[k] = v
    end
    if v == NONE then return nil end
    return v
end
local function nameKey(m) return keyName(m.name) end
local function textKey(field)
    return function(m)
        local value = m[field]
        if type(value) ~= "string" or value == "" then return nil end
        return keyName(value)
    end
end
local textKeys = {}
local function professionsKey(m)
    if type(m.professions) ~= "table" or #m.professions == 0 then return nil end
    return keyName(table.concat(m.professions, "、"))
end
local ROLE_ORDER = { t = 1, h = 2, d = 3 }

-- Sort only the visible list; never alter the captured report.
-- Missing values stay at the bottom in either direction.
local function sortValue(m, key)
    if key == "level" then return type(m.level) == "number" and m.level or 0 end
    if key == "online" then return m.online == true and 1 or 0 end
    if key == "rank" then return type(m.rankIndex) == "number" and m.rankIndex or nil end
    if key == "roles" then -- GF-010: by main role (坦克, 治療, 輸出), 未設定 / 未知 last
        local main = ns.Profile and ns.Profile.roles(m.guid).main
        return main and ROLE_ORDER[main] or nil
    end
    if key == "professions" then return memoised(m, "sort:professions", professionsKey) end
    textKeys[key] = textKeys[key] or textKey(key)
    return memoised(m, "sort:" .. key, textKeys[key])
end
UI.sortValue = sortValue

-- GF-FIX-B (review high-1): decorate-sort. Each member's key is worked out
-- once per sort (the 職責 key once per member, not twice per comparison).
function UI.sortMembers(list, key, ascending)
    local vals, names = {}, {}
    for i = 1, #list do
        local m = list[i]
        local v = sortValue(m, key)
        vals[m] = v == nil and NONE or v
        names[m] = memoised(m, "name", nameKey) or ""
    end
    table.sort(list, function(a, b)
        local va, vb = vals[a], vals[b]
        if va == NONE and vb ~= NONE then return false end
        if vb == NONE and va ~= NONE then return true end
        if va ~= vb then
            if ascending then return va < vb end
            return va > vb
        end
        return names[a] < names[b]
    end)
    return list
end

-- skillLineIDs a member is known to have: shared or own skill points, and
-- the names from the guild roster. { [id] = true }
function UI.memberSkills(m, own)
    local set = {}
    local detail = UI.detailFor(m, own)
    for _, prof in ipairs(detail and detail.professions or {}) do
        local id = ns.Professions.skillLineOf(prof)
        if id then set[id] = true end
    end
    for _, name in ipairs(type(m.professions) == "table" and m.professions or {}) do
        local id = ns.Data.skillLineIDFor(str(name))
        if id then set[id] = true end
    end
    return set
end

-- Roster filters (GF-001-D19): skill (skillLineID), class (class token),
-- online (true = only online), minLevel (number). All optional.
-- GF-UI-C (owner): 專業 and 職業 are multi-select lists: skills / classes are
-- sets { [value] = true } (nil = everything; an empty set = nothing).
-- GF-010: roles = { t, h, d, unknown } (nil = everything): anyone who can fill a ticked role.
-- GF-053-A: 龍火護符 as the roster shows it (GF-061-A: Attune.shownOf,
-- 任務做完但身上沒有 is 沒有). GF-065-A: one group per key item of
-- Attune.GATES: keyItems = { [gate code] = { have, none, unknown } } (nil =
-- no such filter; a gate without a ticked box has no entry).
UI.filters = { skill = nil, class = nil, skills = nil, classes = nil, roles = nil, online = false, minLevel = nil, active = false,
    toolkit = false, keyItems = nil }

-- GF-053-A: a member's 龍火護符 answer for the roster, from Attune's cache
-- (kept by GUID until anything it depends on changes); own = UI.ownContext(),
-- which holds the cache for one pass. nil without Attune.
function UI.amuletState(m, own)
    local At = ns.Attune
    if not (At and m) then return nil end
    local memo
    if own then
        own.amulet = own.amulet or At.rosterMemo()
        memo = own.amulet
    end
    return At.rosterState(m.guid, memo)
end
-- GF-065-A: the same for any key item (gate of Attune.GATES; nil = the first).
-- The first one reads the roster memo above; another asks Attune.stateOf.
function UI.keyItemState(m, gate, own)
    local At = ns.Attune
    if not (At and m) then return nil end
    gate = gate or At.GATES[1]
    if gate == At.GATES[1] then return UI.amuletState(m, own) end
    if type(m.guid) ~= "string" or m.guid == "" then return { state = "unknown" } end
    return At.stateOf(ns.Share.authorOf(m.guid), gate.code)
end

local function passes(m, f, own)
    if not f then return true end
    if f.online and m.online ~= true then return false end
    if f.class and m.classToken ~= f.class then return false end
    if f.classes and not f.classes[str(m.classToken)] then return false end
    if f.roles and not (ns.Profile and ns.Profile.matches(m.guid, f.roles)) then return false end
    if f.minLevel and (type(m.level) ~= "number" or m.level < f.minLevel) then return false end
    -- GF-052-A: one band of 等級統計 (LevelStats.setBand); with 等級 N 以上 both apply.
    if f.levelBand and not (ns.LevelStats and ns.LevelStats.inBand(m, f.levelBand)) then return false end
    -- GF-053-A: 龍火護符, any of the ticked answers (no level limit of its own).
    -- GF-065-A: every key item with ticked boxes; all of them apply.
    if f.keyItems and ns.Attune then
        for _, g in ipairs(ns.Attune.GATES) do
            local set = f.keyItems[g.code]
            if set then
                local st = UI.keyItemState(m, g, own)
                if not (st and set[ns.Attune.shownOf(st.state)]) then return false end
            end
        end
    end
    if f.skill and not UI.memberSkills(m, own)[f.skill] then return false end
    if f.skills then
        local any = false
        for id in pairs(UI.memberSkills(m, own)) do if f.skills[id] then any = true end end
        if not any then return false end
    end
    -- GF-006-B (R-4.2): only crafters taking orders.
    if f.active and not (ns.Orders and ns.Orders.isActiveAny(m.guid)) then return false end
    -- GF-010-C: only members with the toolkit (data received from it, Roster.toolkit).
    if f.toolkit and not (ns.Roster.toolkit and ns.Roster.toolkit(m.guid)) then return false end
    return true
end

-- GF-FIX-B (review mid-6): the search text of a member is memoised (Roster.version).
local function searchBlob(m)
    return keyName(table.concat({
        str(m.name), str(m.race), str(m.class), Export.professionText(m),
        str(m.zone), str(m.guildRank)
    }, " "))
end
function UI.filterMembers(members, query, filters)
    local q = keyName(query)
    local out = {}
    local own = UI.ownContext() -- GF-FIX-B (review mid-7): the own record once per pass
    for _, m in ipairs(members or {}) do
        if (q == "" or memoised(m, "blob", searchBlob):find(q, 1, true)) and passes(m, filters, own) then
            out[#out + 1] = m
        end
    end
    return out
end

-- Options for the filter buttons: what the current roster has.
local PROFESSION_ORDER = { 164, 165, 171, 182, 186, 197, 202, 333, 393, 755, 773, 185, 129, 356 }

function UI.professionOptions()
    local s = ns.Roster.current()
    local have = {}
    local own = UI.ownContext()
    for _, m in ipairs(s and s.members or {}) do
        for id in pairs(UI.memberSkills(m, own)) do have[id] = true end
    end
    local list = {}
    for _, id in ipairs(PROFESSION_ORDER) do
        if have[id] then
            list[#list + 1] = { value = id, text = ns.Data.skillName(nil, id) or Lf("專業 %d", id), icon = ns.Icons.professionIcon(id) }
        end
    end
    return list
end

function UI.classOptions()
    local s = ns.Roster.current()
    local seen, list = {}, {}
    for _, m in ipairs(s and s.members or {}) do
        local token = str(m.classToken)
        if token ~= "" and not seen[token] then
            seen[token] = true
            list[#list + 1] = { value = token, text = str(m.class) ~= "" and m.class or token }
        end
    end
    table.sort(list, function(a, b) return keyName(a.text) < keyName(b.text) end)
    return list
end

-- The button text of a multi-select filter: 全部專業 / one name / N 個專業 / 未選.
function UI.choiceSummary(allText, unit)
    return function(b)
        if b.selected == nil then return L(allText) end
        local on = {}
        for _, o in ipairs((b.currentOptions or b.options)()) do if b.isOn(o.value) then on[#on + 1] = o end end
        if #on == 0 then return L("未選") end
        if #on == 1 then return on[1].text end
        -- GF-070-A: unit is the whole 「%d 個專業」 (an old caller's 「專業」 still works)
        return Ln(unit:find("%d", 1, true) and unit or ("%d 個" .. unit), #on)
    end
end
-- The filters follow the two lists (a copy of what is ticked).
function UI.syncChoiceFilters()
    local function copy(set) if not set then return nil end local o = {} for k, v in pairs(set) do o[k] = v end return o end
    UI.filters.skills = UI.skillChoice and copy(UI.skillChoice.selected) or nil
    UI.filters.classes = UI.classChoice and copy(UI.classChoice.selected) or nil
end

-- Only one profession ticked (offline tests and other pages).
function UI.setSkillFilter(id)
    if UI.skillChoice then
        if id then UI.skillChoice.setOnly(id) else UI.skillChoice.selectAll() end
    else
        UI.filters.skills = id and { [id] = true } or nil
        UI.refresh(true)
    end
end

-- GF-FIX-B: the first call runs fn at once; calls within gap after it make
-- one more run at the end of the gap (never later, never dropped).
UI.SEARCH_DELAY = 0.15
local held = {}
function UI.soon(key, gap, fn)
    if held[key] ~= nil then held[key] = true; return false end
    held[key] = false
    ns.after(gap, function() -- first: an error in fn must not hold the key for good
        local again = held[key]
        held[key] = nil
        if again then UI.soon(key, gap, fn) end
    end)
    fn()
    return true
end

function UI.loadSettings()
    local s = ns.settings()
    if UI.SORT_KEYS[s.sortKey] then UI.sortKey = s.sortKey end
    if type(s.sortAscending) == "boolean" then UI.sortAscending = s.sortAscending end
end

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------

-- GF-UI-B: every text button is the toolkit's 30 px textButton (GF-UI-A §1.3).
local function button(parent, text, w, h, x, y, callback)
    local b = ns.OrdersUI.textButton(parent, text, callback, w)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return b
end

-- GF-UI-B (GF-UI-A §2.2 item 8): the column being sorted is white with an
-- arrow texture (never arrow characters); the others stay gold.
local function updateSortHeaders()
    for _, entry in ipairs(sortHeaders) do
        local active = entry.col.key == UI.sortKey
        entry.label:SetText(entry.col.name)
        -- GF-070-A: an English name that does not fit its column takes a smaller font.
        if ns.Locale.isEnglish() then
            local cw = entry.col.w - 2
            local hw = math.min(ns.num((entry.heading:GetWidth())) or cw, cw)
            ns.Locale.fit(entry.label, hw - (active and 20 or 10))
        end
        if active then
            ns.setTextColor(entry.label, "white")
            ns.GameIcons.set(entry.arrow, UI.sortAscending and "sort_up" or "sort_down")
            entry.arrow:ClearAllPoints()
            entry.arrow:SetPoint("LEFT", entry.heading, "LEFT", ns.measure(entry.label) + 4, 0)
            entry.arrow:Show()
        else
            ns.setTextColor(entry.label, "gold")
            entry.arrow:Hide()
        end
        entry.heading.sortDir = active and (UI.sortAscending and "up" or "down") or nil
    end
end
UI.sortHeaders = function() return sortHeaders end

local function changeSort(col)
    if UI.sortKey == col.key then
        UI.sortAscending = not UI.sortAscending
    else
        UI.sortKey = col.key
        UI.sortAscending = not col.firstDescending
    end
    local s = ns.settings()
    s.sortKey, s.sortAscending = UI.sortKey, UI.sortAscending
    UI.refresh(true)
end

local function newRow(i)
    local row = CreateFrame("Frame", nil, rowContent)
    row.index = i
    row:SetSize(UI.ROW_WIDTH, ROW_HEIGHT)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    -- GF-001-Q: the selected member (its actions are in the bar under the list).
    -- GF-UI-B: the shared list-row selection (gold glow + a 3 px bar).
    row.selected = ns.rowSelect(row)
    row.cells, row.cell = {}, {}
    for j, col in ipairs(columns) do
        local font = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
        local x, w = col.x, col.w
        if col.icon then
            row.classIcon = row:CreateTexture(nil, "ARTWORK")
            row.classIcon:SetSize(CLASS_ICON, CLASS_ICON)
            row.classIcon:SetPoint("LEFT", row, "LEFT", col.x, 0)
            x, w = col.x + CLASS_ICON + 4, col.w - CLASS_ICON - 4
        end
        if col.roles then
            -- GF-010: the main role 24 px, then the others it can fill 16 px.
            row.roleMain = row:CreateTexture(nil, "ARTWORK")
            row.roleMain:SetSize(UI.ROLE_MAIN, UI.ROLE_MAIN)
            row.roleMain:SetPoint("LEFT", row, "LEFT", col.x, 0)
            row.roleMain:Hide()
            row.roleCan = {}
            for k = 1, 2 do
                local t = row:CreateTexture(nil, "ARTWORK")
                t:SetSize(UI.ROLE_CAN, UI.ROLE_CAN)
                t:SetPoint("LEFT", row, "LEFT", col.x + UI.ROLE_MAIN + 4 + (k - 1) * (UI.ROLE_CAN + 2), 0)
                t:Hide()
                row.roleCan[k] = t
            end
        end
        if col.key == "name" then
            -- GF-010-C: the toolkit's wrench at the right end of 角色 (who has it).
            row.tkIcon = row:CreateTexture(nil, "ARTWORK")
            row.tkIcon:SetSize(UI.TOOLKIT_ICON, UI.TOOLKIT_ICON)
            row.tkX = col.x + col.w - UI.TOOLKIT_ICON - 2
            row.tkIcon:SetPoint("LEFT", row, "LEFT", row.tkX, 0)
            row.tkIcon:Hide()
            row.tkSlot = { toolkit = true, x0 = row.tkX, x1 = row.tkX + UI.TOOLKIT_ICON }
            w = w - UI.TOOLKIT_ICON - 4
        end
        -- GF-065-A (owner D-038 修正 「我不喜歡龍火護符這樣讓欄位偏移」): no
        -- key item icon in 等級 any more; the level has the whole cell on
        -- every row. The answer is on the card and on 重要道具.
        if col.status then
            row.statusIcon = row:CreateTexture(nil, "ARTWORK")
            row.statusIcon:SetSize(STATUS_ICON, STATUS_ICON)
            row.statusIcon:SetPoint("LEFT", row, "LEFT", col.x, 0)
            x, w = col.x + STATUS_ICON + 4, col.w - STATUS_ICON - 4
        end
        font:SetPoint("LEFT", row, "LEFT", x, 0)
        font:SetWidth(w)
        font:SetHeight(ROW_HEIGHT)
        font:SetJustifyH(col.center and "CENTER" or "LEFT")
        font:SetWordWrap(false)
        font.colX, font.colW = x, w
        row.cells[j] = font
        row.cell[col.key] = font
        if col.key == "professions" then
            row.profX, row.profW = col.x, col.w
            row.profSlots = {}
            for k = 1, LIST_SLOTS do
                local icon = row:CreateTexture(nil, "ARTWORK")
                icon:SetSize(ICON_SIZE, ICON_SIZE)
                icon:Hide()
                local label = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
                label:SetHeight(ROW_HEIGHT)
                label:SetJustifyH("LEFT")
                label:SetWordWrap(false)
                -- GF-006-B (R-4.2): gold hammer corner on an active profession.
                local badge = row:CreateTexture(nil, "OVERLAY")
                badge:SetSize(BADGE_SIZE, BADGE_SIZE)
                badge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 4, -4)
                badge:Hide()
                local slot = { icon = icon, label = label, badge = badge }
                row.profSlots[k] = slot
            end
            row.profMore = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
            row.profMore:SetHeight(ROW_HEIGHT)
            -- Measures "300" for the slot width (never shown).
            row.profProbe = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
            row.profProbe:Hide()
        end
    end
    -- Hover: over a profession, only that profession; elsewhere, the
    -- member and each profession, short (GF-001-D19). No frame per icon: the
    -- row follows the cursor while it is over it (a roster can have hundreds
    -- of rows).
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        self.hoverSlot = false
        UI.hoverRow(self)
        self:SetScript("OnUpdate", UI.hoverRow)
    end)
    row:SetScript("OnLeave", function(self)
        self:SetScript("OnUpdate", nil)
        self.hoverSlot = nil
        GameTooltip:Hide()
        UI.hideRosterCard()
    end)
    row:SetScript("OnMouseUp", function(self, mouse)
        local x = UI.cursorX(self)
        UI.rowClick(self, mouse, UI.slotAt(self, x), x)
    end)
    rowWidgets[i] = row
    return row
end

-- GF-UI-B (owner): a left click on a member's profession icon opens that
-- member's recipes of that profession (filtering stays on the 專業 filter);
-- a left click anywhere else selects the member. Right-click is unchanged:
-- on a profession 「下單給〈名字〉」, elsewhere the member menu.
-- A plain frame, nothing secure. Returns what it did (offline tests).
-- GF-010: a left click on the 職責 cell opens the member's read-only card
-- (職工檔案); x is the cursor from the row's left edge.
function UI.onRolesCell(x)
    local col = columns[UI.CELL.roles]
    return type(x) == "number" and col ~= nil and x >= col.x and x < col.x + col.w
end
function UI.rowClick(row, mouse, slot, x)
    if mouse ~= "RightButton" and UI.onRolesCell(x) and row.member and ns.ProfileUI then
        UI.select(row.member)
        ns.ProfileUI.openCard(row.member)
        return "profile"
    end
    local id = slot and slot.entry and slot.entry.prof and ns.Professions.skillLineOf(slot.entry.prof)
    if mouse == "RightButton" and id and ns.OrdersUI then
        local m = { guid = row.memberGuid, name = row.memberName }
        ns.showMenu(row, ns.OrdersUI.rosterMenuItems(m, id))
        return "order-menu"
    end
    if mouse == "RightButton" then
        UI.select(row.member)
        local items = UI.memberMenuItems(row.member)
        if #items > 0 then ns.showMenu(row, items) end
        return "member-menu"
    end
    if id and row.memberGuid and ns.Recipes then
        ns.Recipes.show(row.memberGuid, id)
        return "recipes"
    end
    UI.select(row.member)
    return "select"
end

-- Cursor x from the row's left edge, or nil (offline tests: no cursor).
function UI.cursorX(row)
    if type(GetCursorPosition) ~= "function" or not row.GetLeft then return nil end
    local x = ns.num((GetCursorPosition()))
    local left = ns.num((row:GetLeft()))
    local scale = ns.num((row:GetEffectiveScale())) or 1
    if not (x and left and scale > 0) then return nil end
    return x / scale - left
end

-- The profession slot at x (from the row's left edge), or nil.
function UI.slotAt(row, x)
    if not x then return nil end
    for _, s in ipairs(row.profSlots or {}) do
        if s.entry and s.x0 and x >= s.x0 and x <= s.x1 then return s end
    end
    return nil
end

---------------------------------------------------------------------------
-- GF-UI-I (owner 0.16.2: 角色、階級、職責、專業擠在同一塊，技能點數和配方數沒對齊):
-- the member tooltip is a small card of its own in three sections.
--   角色  the name in its class colour; level, race, class; the full rank
--   職責  主職責 and 可支援 as the game's role icons with their names
--   專業  fixed columns: icon + name | 技能 | 配方 (numbers right-aligned)
-- A GameTooltip cannot hold fixed columns, so this is a frame. Only one
-- shows at a time: the card hides the GameTooltip, a profession icon's
-- GameTooltip hides the card, and leaving the row hides both.
---------------------------------------------------------------------------

UI.CARD_NAME = "GreenFangToolkit_RosterCard"
UI.CARD = { pad = 12, minW = 380, maxW = 560, line = 22, gap = 8, roleIcon = 20, canIcon = 18, profIcon = 18,
    profRows = 8, iconX = 12, nameX = 36, skillW = 96, recipeW = 64, colGap = 12 }
UI.CARD_HEAD = { char = N_("角色"), role = N_("職責"), talent = N_("天賦"), prof = N_("專業"), skill = N_("技能"), recipe = N_("配方") }
ns.Locale.register(UI.CARD_HEAD) -- GF-070-A
UI.CARD.talentIcon = 18 -- GF-011
local card

local function cardText(f, font, justify)
    local fs = ns.freeText(f:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT))
    fs:SetJustifyH(justify or "LEFT")
    fs.gfAlign = justify or "LEFT"
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

local function buildCard()
    local f = CreateFrame("Frame", UI.CARD_NAME, UIParent)
    f:SetFrameStrata("TOOLTIP")
    if f.SetFrameLevel then f:SetFrameLevel(80) end
    ns.Theme.panel(f)
    if f.EnableMouse then f:EnableMouse(false) end
    local hf = ns.Theme.FONT and ns.Theme.FONT.header or ns.FIELD_FONT
    f.head = { char = cardText(f, hf), role = cardText(f, hf), talent = cardText(f, hf), prof = cardText(f, hf) }
    for k, fs in pairs(f.head) do fs:SetText(UI.CARD_HEAD[k]) end
    f.name = cardText(f, ns.TITLE_FONT)
    f.facts = cardText(f, ns.LABEL_FONT)
    f.rank = cardText(f, ns.LABEL_FONT)
    if f.rank.SetWordWrap then f.rank:SetWordWrap(true) end
    -- GF-UI-Z: 位置 and the notes, whole (their roster cells may cut them).
    f.zone = cardText(f, ns.LABEL_FONT)
    f.note = cardText(f, ns.LABEL_FONT)
    f.officerNote = cardText(f, ns.LABEL_FONT)
    f.recText = cardText(f, ns.LABEL_FONT) -- GF-006-K: 推薦　成交 N 單（M 人）｜推薦 K
    f.amuletText = cardText(f, ns.LABEL_FONT) -- GF-055-A: 龍火護符：有　本人工具箱回報（12-27）
    for _, fs in ipairs({ f.zone, f.note, f.officerNote, f.recText, f.amuletText }) do
        if fs.SetWordWrap then fs:SetWordWrap(true) end
    end
    f.mainIcon = f:CreateTexture(nil, "ARTWORK")
    f.mainIcon:SetSize(UI.CARD.roleIcon, UI.CARD.roleIcon)
    f.mainText = cardText(f, ns.LABEL_FONT)
    f.canLabel = cardText(f, ns.LABEL_FONT)
    f.canLabel:SetText(L("可支援"))
    f.canIcon, f.canText = {}, {}
    for i = 1, 3 do
        f.canIcon[i] = f:CreateTexture(nil, "ARTWORK")
        f.canIcon[i]:SetSize(UI.CARD.canIcon, UI.CARD.canIcon)
        f.canText[i] = cardText(f, ns.LABEL_FONT)
    end
    f.age = cardText(f, ns.DISABLED_FONT)
    -- GF-011: 天賦 — per group its icon and points (14/32/5).
    f.talentIcon, f.talentText = {}, {}
    for i = 1, 4 do
        f.talentIcon[i] = f:CreateTexture(nil, "ARTWORK")
        f.talentIcon[i]:SetSize(UI.CARD.talentIcon, UI.CARD.talentIcon)
        f.talentText[i] = cardText(f, ns.LABEL_FONT)
    end
    f.talentSum = cardText(f, ns.LABEL_FONT)
    f.talentAge = cardText(f, ns.DISABLED_FONT)
    f.skillHead = cardText(f, ns.DISABLED_FONT, "RIGHT")
    f.skillHead:SetText(UI.CARD_HEAD.skill)
    f.recipeHead = cardText(f, ns.DISABLED_FONT, "RIGHT")
    f.recipeHead:SetText(UI.CARD_HEAD.recipe)
    f.rows = {}
    for i = 1, UI.CARD.profRows do
        local r = { icon = f:CreateTexture(nil, "ARTWORK") }
        r.icon:SetSize(UI.CARD.profIcon, UI.CARD.profIcon)
        r.name = cardText(f, ns.LABEL_FONT)
        r.skill = cardText(f, ns.LABEL_FONT, "RIGHT")
        r.recipes = cardText(f, ns.LABEL_FONT, "RIGHT")
        f.rows[i] = r
    end
    f:Hide()
    card = f
    return f
end
function UI.rosterCard() return card end
function UI.hideRosterCard() if card then card:Hide() end end

local function place(obj, x, y)
    obj:ClearAllPoints()
    obj:SetPoint("TOPLEFT", card, "TOPLEFT", x, y)
end
local function showIf(obj, on) if on then obj:Show() else obj:Hide() end end

-- The rows of the 專業 section: { prof, name, skill, recipes, secondary }.
function UI.cardProfessions(row)
    local out = {}
    if row.detail then
        for _, prof in ipairs(row.detail.professions) do
            local id = ns.Professions.skillLineOf(prof)
            local r = id and ns.Recipes and ns.Recipes.of(row.memberGuid, id)
            out[#out + 1] = { prof = prof, name = str(prof.name), skill = ns.Professions.valueText(prof) or "",
                recipes = r and tostring(#r.ids) or "", secondary = ns.Professions.isSecondary(prof) }
        end
    else
        for _, name in ipairs(row.rosterNames or {}) do
            out[#out + 1] = { prof = str(name), name = str(name), skill = "", recipes = "", secondary = false }
        end
    end
    return out
end

-- Fill and lay out the card for a roster row; returns the card.
function UI.fillRosterCard(row)
    local f = card or buildCard()
    local C = UI.CARD
    local m = row.member or {}
    local x, y = C.pad, -C.pad
    -- 角色
    place(f.head.char, x, y); y = y - C.line
    local cc = Icons.classColor(m.classToken)
    f.name:SetText(str(row.memberName))
    f.name:SetTextColor(cc[1], cc[2], cc[3])
    place(f.name, x, y); y = y - C.line - 2
    local facts = {}
    if type(m.level) == "number" and m.level > 0 then facts[#facts + 1] = tostring(m.level) end
    local race = Export.raceText(m)
    if str(race) ~= "" then facts[#facts + 1] = race end
    if str(m.class) ~= "" then facts[#facts + 1] = m.class end
    f.facts:SetText(table.concat(facts, "  "))
    place(f.facts, x, y)
    if #facts > 0 then y = y - C.line end
    f.rank:SetText(str(m.guildRank) ~= "" and Lf("階級　%s", str(m.guildRank)) or "")
    f.zone:SetText(str(m.zone) ~= "" and Lf("位置　%s", str(m.zone)) or "")
    local note, officer = "", nil
    if ns.GuildAdmin and m.name then note, officer = ns.GuildAdmin.notes(m.name) end
    f.note:SetText(str(note) ~= "" and Lf("公會註記　%s", str(note)) or "")
    f.officerNote:SetText((UI.officerVisible and str(officer) ~= "") and Lf("幹部註記　%s", str(officer)) or "")
    local rec = ns.Recommend and m.guid and ns.Recommend.statText(m.guid) or nil
    f.recText:SetText(rec and Lf("%s　%s", L(ns.Recommend.TEXT.label), rec) or "")
    f.amuletText:SetText(UI.amuletCardText(m))
    -- 職責
    local roleTexts = {}
    local p = ns.Profile and ns.Profile.roles(m.guid) or nil
    local Pr = ns.Profile
    -- 專業
    local profs = UI.cardProfessions(row)
    -- Width: wide enough for the name, the facts and every profession row; the
    -- rank wraps only past maxW (it is never cut).
    local nameW = 0
    for i = 1, math.min(#profs, C.profRows) do
        f.rows[i].name:SetText(profs[i].name)
        nameW = math.max(nameW, ns.measure(f.rows[i].name))
    end
    nameW = math.max(nameW, 72)
    local profW = C.nameX + nameW + C.colGap + C.skillW + C.colGap + C.recipeW + C.pad
    local w = math.max(C.minW, profW, ns.measure(f.name) + 2 * C.pad, ns.measure(f.facts) + 2 * C.pad,
        math.min(C.maxW, ns.measure(f.rank) + 2 * C.pad), math.min(C.maxW, ns.measure(f.zone) + 2 * C.pad),
        math.min(C.maxW, ns.measure(f.note) + 2 * C.pad), math.min(C.maxW, ns.measure(f.officerNote) + 2 * C.pad),
        math.min(C.maxW, ns.measure(f.recText) + 2 * C.pad), math.min(C.maxW, ns.measure(f.amuletText) + 2 * C.pad))
    w = math.min(w, math.max(C.maxW, profW))
    f:SetWidth(w)
    local inner = w - 2 * C.pad
    for _, fs in ipairs({ f.rank, f.zone, f.note, f.officerNote, f.recText, f.amuletText }) do
        fs:SetWidth(inner)
        place(fs, x, y)
        if str(fs:GetText()) ~= "" then
            local lines = math.max(1, math.ceil(ns.measure(fs) / inner))
            if fs.GetStringHeight and (fs:GetStringHeight() or 0) > C.line * lines then
                lines = math.ceil(fs:GetStringHeight() / C.line)
            end
            y = y - C.line * lines
        end
    end
    y = y - C.gap
    place(f.head.role, x, y); y = y - C.line
    if p and Pr then
        local main = p.main and Pr.ROLE_NAME[p.main]
        showIf(f.mainIcon, main ~= nil)
        if main then ns.GameIcons.set(f.mainIcon, ns.ProfileUI.GAME[p.main]); place(f.mainIcon, x, y + 1) end
        f.mainText:SetText(Lf("主職責 %s", L(main or (p.state == "unknown" and Pr.UNKNOWN_NAME or Pr.UNSET_NAME))))
        place(f.mainText, x + (main and (C.roleIcon + 6) or 0), y)
        roleTexts[#roleTexts + 1] = f.mainText:GetText()
        y = y - C.line - 2
        place(f.canLabel, x, y)
        f.canLabel:Show()
        local cx, n = x + ns.measure(f.canLabel) + 10, 0
        for _, r in ipairs(Pr.ROLES) do
            if p.can[r] then
                n = n + 1
                if n <= 3 then
                    ns.GameIcons.set(f.canIcon[n], ns.ProfileUI.GAME[r])
                    place(f.canIcon[n], cx, y + 1); f.canIcon[n]:Show()
                    f.canText[n]:SetText(L(Pr.ROLE_NAME[r]))
                    place(f.canText[n], cx + C.canIcon + 4, y); f.canText[n]:Show()
                    cx = cx + C.canIcon + 4 + ns.measure(f.canText[n]) + 12
                end
            end
        end
        for i = n + 1, 3 do f.canIcon[i]:Hide(); f.canText[i]:Hide() end
        if n == 0 then
            f.canText[1]:SetText(L(p.state == "unknown" and Pr.UNKNOWN_NAME or "無"))
            place(f.canText[1], cx, y); f.canText[1]:Show()
        end
        local age = Pr.ageText(p.at)
        f.age:SetText(age and L(age) or "")
        place(f.age, x + inner - ns.measure(f.age), y)
        y = y - C.line
    else
        f.mainIcon:Hide(); f.canLabel:Hide(); f.mainText:SetText(""); f.age:SetText("")
        for i = 1, 3 do f.canIcon[i]:Hide(); f.canText[i]:Hide() end
    end
    y = y - C.gap
    y = UI.fillCardTalents(f, m, x, y, inner)
    -- 專業: column heads on the section line, then fixed columns.
    local recipeR = w - C.pad
    local skillR = recipeR - C.recipeW - C.colGap
    place(f.head.prof, x, y)
    f.skillHead:SetWidth(C.skillW); place(f.skillHead, skillR - C.skillW, y)
    f.recipeHead:SetWidth(C.recipeW); place(f.recipeHead, recipeR - C.recipeW, y)
    local anyNumbers = false
    for _, e in ipairs(profs) do if e.skill ~= "" or e.recipes ~= "" then anyNumbers = true end end
    showIf(f.skillHead, anyNumbers); showIf(f.recipeHead, anyNumbers)
    y = y - C.line
    for i, r in ipairs(f.rows) do
        local e = profs[i]
        local on = e ~= nil
        showIf(r.name, on); showIf(r.skill, on); showIf(r.recipes, on)
        if on then
            if Icons.setProfessionIcon(r.icon, e.prof) then place(r.icon, C.iconX, y + 1) end
            r.name:SetWidth(nameW)
            local c = e.secondary and SECONDARY_COLOR or TEXT_COLOR
            r.name:SetTextColor(c[1], c[2], c[3])
            place(r.name, C.nameX, y)
            r.skill:SetText(e.skill); r.skill:SetWidth(C.skillW); place(r.skill, skillR - C.skillW, y)
            r.recipes:SetText(e.recipes); r.recipes:SetWidth(C.recipeW); place(r.recipes, recipeR - C.recipeW, y)
            y = y - C.line
        else
            r.icon:Hide()
        end
    end
    if #profs == 0 then y = y - 2 end
    f:SetHeight(-y + C.pad)
    f.roleTexts = roleTexts
    return f
end

-- GF-011: the 天賦 section (only when the member's talents are known):
-- 「天賦」 head, then each group's icon and points, the total 14/32/5 and age.
function UI.fillCardTalents(f, m, x, y, inner)
    local C = UI.CARD
    local t = ns.Talents and ns.Talents.of(m.guid) or nil
    f.talents = t
    -- GF-011-D: someone else with nothing shared says so in words (my own unread talents stay hidden).
    local none = not t and ns.Talents and m.guid ~= (ns.Profile and ns.Profile.selfGuid())
    showIf(f.head.talent, t ~= nil or none); showIf(f.talentSum, t ~= nil or none); showIf(f.talentAge, t ~= nil)
    for i = 1, 4 do f.talentIcon[i]:Hide(); f.talentText[i]:Hide() end
    if none then
        place(f.head.talent, x, y); y = y - C.line
        f.talentSum:SetText(L(ns.Talents.NONE_TEXT))
        f.talentAge:SetText("")
        place(f.talentSum, x, y)
        return y - C.line - C.gap
    end
    if not t then return y end
    place(f.head.talent, x, y); y = y - C.line
    local cx = x
    for i, g in ipairs(t.groups) do
        if i > 4 then break end
        if g.icon and f.talentIcon[i].SetTexture then
            f.talentIcon[i]:SetTexture(g.icon)
            place(f.talentIcon[i], cx, y + 1); f.talentIcon[i]:Show()
            cx = cx + C.talentIcon + 4
        end
        f.talentText[i]:SetText(tostring(g.spent))
        place(f.talentText[i], cx, y); f.talentText[i]:Show()
        cx = cx + ns.measure(f.talentText[i]) + 14
    end
    f.talentSum:SetText(t.text)
    place(f.talentSum, cx + 6, y)
    local age = ns.Profile and t.at and not t.own and ns.Profile.ageText(t.at) or ""
    f.talentAge:SetText(L(age))
    place(f.talentAge, x + inner - ns.measure(f.talentAge), y)
    return y - C.line - C.gap
end

-- The card's words, one line each (同步與診斷 and the offline tests): a
-- profession row reads 「鍛造 280 / 300　配方 2 個」.
function UI.rosterCardText()
    if not (card and card:IsShown()) then return "" end
    local out = {}
    local function add(fs) local t = fs and fs:IsShown() ~= false and str(fs:GetText()) or ""; if t ~= "" then out[#out + 1] = t end end
    add(card.name); add(card.facts); add(card.rank); add(card.recText); add(card.amuletText); add(card.mainText)
    local can = {}
    for i = 1, 3 do if card.canText[i]:IsShown() then can[#can + 1] = str(card.canText[i]:GetText()) end end
    if card.canLabel:IsShown() then out[#out + 1] = "可支援 " .. table.concat(can, "、") .. (str(card.age:GetText()) ~= "" and ("　" .. card.age:GetText()) or "") end
    if card.talentSum and card.talentSum:IsShown() ~= false and str(card.talentSum:GetText()) ~= "" then
        out[#out + 1] = "天賦 " .. card.talentSum:GetText() .. (str(card.talentAge:GetText()) ~= "" and ("　" .. card.talentAge:GetText()) or "")
    end
    for _, r in ipairs(card.rows) do
        if r.name:IsShown() then
            local t = str(r.name:GetText())
            if str(r.skill:GetText()) ~= "" then t = t .. " " .. r.skill:GetText() end
            if str(r.recipes:GetText()) ~= "" then t = t .. "　配方 " .. r.recipes:GetText() .. " 個" end
            out[#out + 1] = t
        end
    end
    return table.concat(out, "\n")
end

-- The card above the row (like the old tooltip, ANCHOR_TOP).
function UI.showRosterCard(row)
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    local f = UI.fillRosterCard(row)
    f:ClearAllPoints()
    f:SetPoint("BOTTOM", row, "TOP", 0, 2)
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f:Show()
    return f
end

-- Tooltip for a row: one profession when slot is given (GameTooltip, above
-- that icon), else the member card (GF-UI-I). Never both.
-- GF-010-C: the wrench's tooltip lines (tk = Roster.toolkit(guid)).
UI.TOOLKIT_HAS = N_("有裝工具箱") -- GF-026-A A2: one wording for every theme
function UI.toolkitLines(tk)
    if not tk then return {} end
    local lines = { L(UI.TOOLKIT_HAS) }
    if tk.version and tk.version ~= "" then lines[#lines + 1] = Lf("版本 %s", tk.version) end
    if tk.own then
        lines[#lines + 1] = L("本角色")
    else
        local okD, day = pcall(date, "%Y/%m/%d", tk.at)
        local age = ns.Profile and ns.Profile.ageText(tk.at) or ""
        lines[#lines + 1] = Lf("最後一次收到對方資料：%s%s", okD and day or "",
            age ~= "" and Lf("（%s）", L(age)) or "")
        lines[#lines + 1] = L("以上是那時的狀態")
    end
    return lines
end

-- The wrench under x (a slot-like table with toolkit = true), or nil.
function UI.toolkitAt(row, x)
    local s = row.tkSlot
    if not (x and s and row.tkIcon and row.tkIcon:IsShown()) then return nil end
    if x >= s.x0 and x <= s.x1 then return s end
    return nil
end

-- GF-061-A: where a member's 龍火護符 answer comes from, in words (was the
-- 龍火護符 window's; the card, the tooltip and 個人頁面 use it).
local function amuletDay(t)
    if type(t) ~= "number" or not date then return "" end
    local ok, r = pcall(date, "%m-%d", t)
    return ok and type(r) == "string" and r or ""
end
function UI.amuletSourceText(st)
    local At = ns.Attune
    if not (At and st and st.src) then return "" end
    -- GF-070-A: whole sentences (Lf), so the English can keep its own order.
    if st.src == "auto" then return L("本人工具箱回報") .. (st.t and Lf("（%s）", amuletDay(st.t)) or "") end
    local who = st.self and L("本人") or At.nameOf(st.by)
    if st.src == "cleared" then return Lf("%s清除了標記（%s）", who, amuletDay(st.t)) end
    return Lf("%s標記（%s）", who, amuletDay(st.t))
end
-- A member's answer in the roster's words (有 / 沒有 / 還沒標).
function UI.amuletWord(st)
    local At = ns.Attune
    return L(At.SHOWN_TEXT[At.shownOf(st and st.state)])
end

-- GF-055-A: the card's 龍火護符 line for every member: the answer (GF-061-A:
-- 有 / 沒有 / 還沒標), then where it comes from. "" without Attune or a GUID.
function UI.amuletCardText(m)
    local At = ns.Attune
    if not (At and m and type(m.guid) == "string" and m.guid ~= "") then return "" end
    local st = At.rosterState(m.guid)
    local line = Lf("%s：%s", L(At.itemName()), UI.amuletWord(st))
    local src = UI.amuletSourceText(st)
    if src ~= "" then line = line .. L("　") .. src end
    return line
end

-- GF-053-A: a member's answer in two lines: the item's name and the
-- answer, then where it comes from (GF-065-A: no icon in the row any more,
-- so no tooltip of its own; the card says the same in one line).
function UI.amuletLines(st)
    local At = ns.Attune
    if not (At and st) then return {} end
    local lines = { Lf("%s：%s", L(At.itemName()), UI.amuletWord(st)) }
    local src = UI.amuletSourceText(st)
    if src ~= "" then lines[#lines + 1] = src end
    return lines
end

function UI.showRowTooltip(row, slot)
    if slot and slot.toolkit then
        UI.hideRosterCard()
        ns.tooltipAbove(row, slot.x0 or 0)
        for i, line in ipairs(UI.toolkitLines(row.toolkit)) do
            if i == 1 then GameTooltip:AddLine(line) else GameTooltip:AddLine(line, 0.85, 0.85, 0.85) end
        end
        GameTooltip:Show()
        return GameTooltip
    end
    if slot then
        UI.hideRosterCard()
        ns.tooltipAbove(row, slot.x0 or 0) -- right above that icon (GF-001-D21)
        ns.Professions.addTooltipLines(GameTooltip, slot.entry.prof, row.memberGuid)
        GameTooltip:Show()
        return GameTooltip
    end
    return UI.showRosterCard(row)
end

-- While the cursor is over a row: redraw the tooltip when it moves onto
-- another profession (or off them).
function UI.hoverRow(row)
    local x = UI.cursorX(row)
    local slot = UI.slotAt(row, x) or UI.toolkitAt(row, x) or nil
    if slot == row.hoverSlot then return end
    row.hoverSlot = slot
    UI.showRowTooltip(row, slot)
end

-- "鍛造 34/75" (roster cell); just the name when the points are unknown.
function UI.shortLabel(prof)
    local name = str(prof.name)
    if type(prof.rank) ~= "number" then return name end
    if type(prof.max) == "number" and prof.max > 0 then
        return string.format("%s %d/%d", name, prof.rank, prof.max)
    end
    return string.format("%s %d", name, prof.rank)
end

-- "配方 120 個" for a member's profession, or nil.
function UI.recipeNote(guid, prof)
    local id = ns.Professions.skillLineOf(prof)
    local r = id and ns.Recipes and ns.Recipes.of(guid, id)
    if not r then return nil end
    return Ln("配方 %d 個", #r.ids)
end

function UI.hasRecipes(guid)
    local a = guid and ns.Share.authorOf(guid)
    for g in pairs(a and ns.Share.records(a) or {}) do
        if g:match("^R%d+$") then return true end
    end
    return false
end

-- "釣魚 150 / 225" (tooltip); just the name when the points are unknown.
function UI.skillLabel(prof)
    local value = ns.Professions.valueText(prof)
    return value and (str(prof.name) .. " " .. value) or str(prof.name)
end

-- "2026-11-20 21:05": the scan time without seconds (同步與診斷 only).
function UI.shortTime(s)
    local t = Export.timestampText(s)
    return (t:gsub("^(%d+%-%d+%-%d+ %d+:%d+):%d+$", "%1"))
end

-- Detailed professions for a roster member: the player's own character, or
-- what that member shared in game (D-011). nil = names only, as before.
-- GF-FIX-B (review mid-7): own = UI.ownContext(), made once per pass (a
-- refresh, a filter, a row fill); the own professions are read the first
-- time the own row is met in that pass and never kept longer.
function UI.ownContext()
    return { guid = ns.selfGUID and ns.selfGUID() or nil }
end
UI.ownReads = 0 -- own profession reads (tests, measurements)
function UI.detailFor(m, own)
    own = own or UI.ownContext()
    if own.guid and m.guid == own.guid then
        if own.detail == nil then
            UI.ownReads = UI.ownReads + 1
            local profs = ns.Data.ownProfessionsDetailed()
            own.detail = #profs > 0
                and { professions = ns.Professions.ordered(profs), source = "本人", at = ns.now() } or false
        end
        return own.detail or nil
    end
    local peer = ns.Comm and ns.Comm.peerFor(m.name)
    if peer and type(peer.professions) == "table" and #peer.professions > 0 then
        return { professions = ns.Professions.ordered(peer.professions), source = "公會成員分享",
            at = peer.reportedAt }
    end
    return nil
end

function UI.syncLine()
    if not ns.Sync.siteGuild() then return ns.Sync.otherGuildNote() end -- GF-026-A3
    return "下線後由 GF Sync 上傳（名冊不含位置與在線狀態）"
end
local syncLine = UI.syncLine

-- Outbox writes and shared data can come in bursts: redraw at most once a
-- second (GF-001-D11).
local function refreshSoon()
    if ns.isVisible(panel) and ns.Framework.current() == "roster" then
        ns.coalesce("roster-page", 1, function()
            if ns.isVisible(panel) and ns.Framework.current() == "roster" then UI.refresh(false) end
        end)
    end
end
ns.Sync.onChange(refreshSoon)
ns.Share.onUpdate(refreshSoon)

-- GF-UI-B (GF-UI-A §2.2 item 3): what the middle of the list shows instead
-- of rows: a 48 px icon and a 2-4 character name, never a sentence.
-- nil when there are rows to show.
UI.EMPTY = {
    loading = { art = "loading", text = N_("讀取中") },
    none = { art = "noguild", text = N_("未入會") },
    noRoster = { art = "refresh", text = "" }, -- the 更新 button itself sits under the icon
    noMatch = { art = "person", text = N_("沒有"), grey = true },
}
ns.Locale.register(UI.EMPTY, "text") -- GF-070-A
-- GF-067-A (as 配方 / 冒險業務, GF-066-A): no rows because of a filter: the
-- words say so, and 「清除篩選」 under them (UI.clearFilters, the 清除 button's).
UI.EMPTY_FILTERED = N_("目前的篩選沒有符合的會友")
UI.EMPTY_CLEAR = N_("清除篩選")
-- Any filter or search text that can leave the list empty.
function UI.anyFilter()
    local f = UI.filters
    if f.skill or f.class or f.skills or f.classes or f.roles or f.online or f.active or f.toolkit
        or f.minLevel or f.levelBand then return true end
    if type(f.keyItems) == "table" and next(f.keyItems) ~= nil then return true end
    return searchBox ~= nil and str(searchBox:GetText()) ~= ""
end
function UI.emptyState(s)
    local state = ns.guildState()
    if state ~= "guild" then return state end
    if not s then return "noRoster" end
    if #matching == 0 then return "noMatch" end
    return nil
end

-- Message for chat and 同步與診斷 when the roster is not available, or nil.
function UI.unavailableText()
    local state = ns.guildState()
    if state == "guild" then return nil end
    if state == "loading" then return L("公會資料讀取中，請稍候。") end
    return ns.NO_GUILD_TEXT.roster
end

local function setEnabled(w, on)
    if w.SetEnabled then
        w:SetEnabled(on)
    elseif on and w.Enable then
        w:Enable()
    elseif not on and w.Disable then
        w:Disable()
    end
end

function UI.refresh(resetScroll)
    if not panel then return end
    local unavailable = UI.unavailableText()
    for _, w in ipairs(rosterControls) do setEnabled(w, unavailable == nil) end
    if unavailable and searchBox and searchBox.ClearFocus then searchBox:ClearFocus() end
    local s = not unavailable and ns.Roster.current() or nil
    matching = {}
    if s then
        -- D-014 point 6, GF-UI-B: only what players use. The guild name is in the
        -- window title, the count on the tool bar; the scan time is in 同步與診斷.
        matching = UI.sortMembers(UI.filterMembers(s.members, searchBox and searchBox:GetText() or "", UI.filters),
            UI.sortKey, UI.sortAscending)
        UI.countText:SetText(string.format("%d/%d", #matching, #s.members))
    else
        UI.countText:SetText("")
    end
    UI.placeCount()
    UI.drawEmpty(UI.emptyState(s))
    UI.refreshMoreFilter()
    ns.Framework.refreshTitle()
    UI.refreshAdminButtons()
    if UI.selected then
        local still
        for _, m in ipairs(matching) do if m.name == UI.selected.name then still = m end end
        UI.selected = still
    end
    UI.drawActionBar()
    UI.drawCensus(s and matching or nil)
    updateSortHeaders()
    rowContent:SetHeight(math.max(1, #matching * ROW_HEIGHT))
    if resetScroll and rowScroll then rowScroll:SetVerticalScroll(0) end
    UI.drawnVersion = ns.Roster.version
    UI.lastRedraw = { why = UI.redrawWhy or "其他", at = ns.call(GetTime), shown = #matching, total = s and #s.members or 0 }
    UI.redrawWhy = nil
    UI.layoutRows(true)
    UI.placeOwnButtons()
    if ns.LevelStats then ns.LevelStats.redraw() end -- GF-052-A: its window, when open
end

-- GF-UI-Y: a redraw with its reason (同步與診斷 「名冊篩選」 shows the last one).
function UI.refreshFor(why, resetScroll)
    UI.redrawWhy = why
    if resetScroll == nil then resetScroll = true end
    UI.refresh(resetScroll)
    UI.redrawWhy = nil
end

-- GF-UI-Y: what the three drop-downs have picked and what the list shows, in
-- plain words, for 同步與診斷 (owner's screenshot tells "not picked" from
-- "picked but not filtered").
UI.FILTER_NAMES_MAX = 4
local function pickedText(b, allText)
    if not b then return "（還沒建立）" end
    if b.selected == nil then return allText end
    local on = {}
    for _, o in ipairs(b.currentOptions()) do if b.isOn(o.value) then on[#on + 1] = str(o.text) end end
    if #on == 0 then return "未選（不顯示任何人）" end
    if #on > UI.FILTER_NAMES_MAX then
        return table.concat(on, "、", 1, UI.FILTER_NAMES_MAX) .. string.format(" 等 %d 項", #on)
    end
    return table.concat(on, "、")
end
function UI.filterStatusText()
    local f = UI.filters
    local more = {}
    if f.online then more[#more + 1] = "在線" end
    if f.active then more[#more + 1] = "接單中" end
    if f.toolkit then more[#more + 1] = "工具箱" end
    if f.minLevel then more[#more + 1] = "等級 " .. f.minLevel .. " 以上" end
    if f.levelBand and ns.LevelStats then more[#more + 1] = "等級統計 " .. ns.LevelStats.bandText(f.levelBand) end -- GF-052-A
    if f.keyItems and ns.Attune then -- GF-053-A; GF-065-A: per key item
        for _, g in ipairs(ns.Attune.GATES) do
            local set = f.keyItems[g.code]
            if set then
                local on = {}
                for _, k in ipairs(ns.Attune.SHOWN_ORDER) do if set[k] then on[#on + 1] = ns.Attune.SHOWN_TEXT[k] end end
                more[#more + 1] = g.name .. " " .. table.concat(on, "、")
            end
        end
    end
    local q = searchBox and str(searchBox:GetText()) or ""
    local last = UI.lastRedraw
    local count = UI.countText and str(UI.countText:GetText()) or ""
    local menuOpen = (UI.skillChoice and UI.skillChoice.menu:IsShown() and "專業")
        or (UI.classChoice and UI.classChoice.menu:IsShown() and "職業")
        or (UI.moreFilterMenu and UI.moreFilterMenu:IsShown() and "更多篩選") or "無"
    return string.format("名冊篩選：專業：%s｜職業：%s｜更多篩選：%s｜搜尋：%s｜名單 %s｜最近重畫：%s｜開著的選單：%s",
        pickedText(UI.skillChoice, "全部"), pickedText(UI.classChoice, "全部"),
        #more > 0 and table.concat(more, "、") or "無", q ~= "" and ("「" .. q .. "」") or "無",
        count ~= "" and count or "（名冊頁還沒打開）",
        last and string.format("%s（%d/%d）", last.why, last.shown, last.total) or "還沒有", menuOpen)
end

-- Rows that fit in the scroll frame, plus one partly shown.
function UI.visibleRowCount()
    local h = rowScroll and ns.num((rowScroll:GetHeight())) or 0
    if not h or h <= 0 then h = 400 end
    return math.ceil(h / ROW_HEIGHT) + 1
end

-- Fill the pooled rows with the members in view.
-- GF-FIX-B (review mid-9): rows sit at their place in the scroll child, so a
-- scroll that keeps the same first row has nothing to refill; a refresh
-- (force) or a new first row refills them at once. The rows' scripts are set
-- once in newRow; nothing is made per scroll.
UI.rowFills = 0 -- layoutRows passes that refilled rows (tests, measurements)
local lastFirst, lastCount
function UI.layoutRows(force)
    if not rowScroll then return end
    local offset = ns.num((rowScroll:GetVerticalScroll())) or 0
    local first = math.max(1, math.floor(offset / ROW_HEIGHT) + 1)
    local count = UI.visibleRowCount()
    if not force and first == lastFirst and count == lastCount then return end
    lastFirst, lastCount = first, count
    UI.rowFills = UI.rowFills + 1
    local own = UI.ownContext()
    UI.officerLayout()
    for k = 1, math.max(count, #rowWidgets) do
        local i = first + k - 1
        local m = k <= count and matching[i] or nil
        local row = rowWidgets[k] or (m and newRow(k)) or nil
        if row then
            if m then
                row.index = i
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", rowContent, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
                ns.stripe(row.bg, i) -- GF-UI-B: the shared stripe
                UI.fillRow(row, m, own)
                row:Show()
            else
                row:Hide(); row.ownList = nil
            end
        end
    end
end

-- Professions cell (D18): icon + skill points per profession (own record or
-- what the member shared, D-011), in the five fixed slots (GF-ROSTER-PROF:
-- 主專業 ×2, 急救, 釣魚, 烹飪). Members without that data: dimmed icons of the names in the
-- guild roster, or a faint "－". Own row: remember where each profession is
-- so UI.placeOwnButtons can put a secure button on it.
--
-- Every label is measured with SetWidth(0) first. Before D18 a reused label
-- kept the fixed width of what it showed last, and the client measures text
-- within that width, so a longer name came out as "剝…" or only "…".
local function hideSlot(s)
    s.icon:Hide()
    if s.badge then s.badge:Hide() end
    s.label:SetText("")
    s.label:Hide()
    s.entry, s.x0, s.x1 = nil, nil, nil
end

-- The five slots of the 專業 cell (GF-ROSTER-PROF): { cellW, digitsW, slotW,
-- gap, groupGap, x = { x of slot 1..5 from the cell's left } }. Kept while
-- the cell width is the same and the font gave a width.
local profLayout
function UI.profSlotLayout(row)
    local cellW = row.profW
    if profLayout and profLayout.cellW == cellW then return profLayout end
    local probe = row.profProbe
    probe:SetWidth(0)
    probe:SetText(UI.PROF_WIDEST)
    local measured = ns.num((probe:GetStringWidth())) or 0
    local digitsW = measured > 0 and math.ceil(measured) or 30 -- font not ready: a guess, measured again next time
    local slotW = ICON_SIZE + ICON_GAP + digitsW
    local free = cellW - LIST_SLOTS * slotW
    local gap, groupGap = 0, 0
    if free >= 0 then
        gap = math.min(LIST_GAP, math.floor(free / (LIST_SLOTS - 1)))
        groupGap = math.min(GROUP_GAP, free - (LIST_SLOTS - 1) * gap)
    else
        slotW = math.floor(cellW / LIST_SLOTS) -- does not fit: no gaps, the points are cut
    end
    local L = { cellW = cellW, digitsW = digitsW, slotW = slotW, gap = gap, groupGap = groupGap, x = {} }
    for k = 1, LIST_SLOTS do
        L.x[k] = (k - 1) * (slotW + gap) + (k > UI.PROF_PRIMARY_SLOTS and groupGap or 0)
    end
    if measured > 0 then profLayout = L end
    return L
end
function UI.resetProfLayout() profLayout = nil end

-- Put one entry into slot s at x (from the cell's left), at most `room` wide.
-- With an icon: the icon and the points; without one (no file in the
-- client): the name alone, the points are in the tooltip.
local function placeEntry(row, s, e, x, room)
    local hasIcon = e.prof and Icons.setProfessionIcon(s.icon, e.prof) or false
    local text
    if hasIcon then text = e.points or "" else text = e.name end
    s.label:SetWidth(0)
    s.label:SetText(text)
    local textW = text ~= "" and (ns.num((s.label:GetStringWidth())) or 30) or 0
    local iconW = hasIcon and (ICON_SIZE + (textW > 0 and ICON_GAP or 0)) or 0
    local left = row.profX + x
    if hasIcon then
        s.icon:ClearAllPoints()
        s.icon:SetPoint("LEFT", row, "LEFT", left, 0)
        s.icon:SetAlpha(e.alpha)
        s.icon:Show()
    else
        s.icon:Hide()
    end
    if s.badge then
        local skill = e.prof and ns.Professions.skillLineOf(e.prof)
        if hasIcon and skill and ns.Orders and ns.Orders.isActive(row.memberGuid, skill) and ns.OrdersUI then
            ns.OrdersUI.setIcon(s.badge, "hammer")
        else
            s.badge:Hide()
        end
    end
    if textW > 0 then
        s.label:ClearAllPoints()
        s.label:SetPoint("LEFT", row, "LEFT", left + iconW, 0)
        if iconW + textW > room then s.label:SetWidth(math.max(1, room - iconW)) end
        s.label:SetTextColor(e.color[1], e.color[2], e.color[3])
        s.label:Show()
    else
        s.label:Hide()
    end
    -- Where this profession is, for its tooltip and click (not the "－").
    s.entry = e.prof and e or nil
    s.x0, s.x1 = left, left + room
end

-- Slot of each entry: primaries 1 and 2 in their order, secondaries by
-- UI.PROF_SECONDARY_ORDER. Returns the slot list and the primaries left over.
function UI.profSlotsFor(entries)
    local bySlot, primaries, extra = {}, 0, 0
    local secondarySlot = {}
    for i, id in ipairs(UI.PROF_SECONDARY_ORDER) do secondarySlot[id] = UI.PROF_PRIMARY_SLOTS + i end
    for _, e in ipairs(entries) do
        if e.secondary then
            local k = secondarySlot[ns.Professions.skillLineOf(e.prof)]
            if k and not bySlot[k] then bySlot[k] = e end
        elseif primaries < UI.PROF_PRIMARY_SLOTS then
            primaries = primaries + 1
            bySlot[primaries] = e
        else
            extra = extra + 1
        end
    end
    return bySlot, extra
end

local function fillProfessions(row, cell, m, own)
    local detail = UI.detailFor(m, own)
    local Prof = ns.Professions
    row.detail, row.memberName, row.memberGuid = detail, m.name, m.guid
    row.rosterNames = nil
    row.ownList = nil
    cell:SetText("")
    local entries = {}
    if detail then
        for _, prof in ipairs(detail.professions) do
            local secondary = Prof.isSecondary(prof)
            entries[#entries + 1] = { prof = prof, name = str(prof.name), secondary = secondary,
                points = type(prof.rank) == "number" and tostring(prof.rank) or nil,
                color = secondary and SECONDARY_COLOR or TEXT_COLOR,
                alpha = secondary and SECONDARY_ALPHA or 1 }
        end
    elseif type(m.professions) == "table" and #m.professions > 0 then
        row.rosterNames = m.professions
        local list = {}
        for _, name in ipairs(m.professions) do list[#list + 1] = { name = str(name) } end
        for _, prof in ipairs(Prof.ordered(list)) do
            entries[#entries + 1] = { prof = prof, name = prof.name, secondary = Prof.isSecondary(prof),
                color = NAMES_COLOR, alpha = NAMES_ALPHA }
        end
    end
    local own = detail and detail.source == "本人"
    if own then row.ownList = {} end
    row.profMore:SetText("")
    row.profMore:Hide()
    local slots = row.profSlots
    if #entries == 0 then
        for k = 2, #slots do hideSlot(slots[k]) end
        placeEntry(row, slots[1], { name = NO_DATA, color = NO_DATA_COLOR }, 0, row.profW)
        return
    end
    local L = UI.profSlotLayout(row)
    local bySlot, extra = UI.profSlotsFor(entries)
    for k, s in ipairs(slots) do
        local e = bySlot[k]
        if e then
            placeEntry(row, s, e, L.x[k], L.slotW)
            if own and e.prof then
                row.ownList[#row.ownList + 1] = { prof = e.prof, x = row.profX + L.x[k], w = L.slotW }
            end
        else
            hideSlot(s)
        end
    end
    if extra > 0 then
        -- Old data with a third primary: "+N" in the 烹飪 slot when that is
        -- empty, else at the cell's right end.
        row.profMore:ClearAllPoints()
        row.profMore:SetText("+" .. extra)
        if not bySlot[LIST_SLOTS] then
            row.profMore:SetPoint("LEFT", row, "LEFT", row.profX + L.x[LIST_SLOTS], 0)
        else
            row.profMore:SetPoint("RIGHT", row, "LEFT", row.profX + row.profW, 0)
        end
        row.profMore:Show()
    end
end
UI.NO_DATA = NO_DATA
-- Row frames and the scroll frame (offline tests).
function UI.rows() return rowWidgets end
function UI.scrollFrame() return rowScroll end

-- Secure buttons over the player's own professions in the roster (only
-- professions with a window, out of combat, while the own row is in view).
function UI.placeOwnButtons()
    if ns.inCombat() then return end
    local Prof = ns.Professions
    local ownRow
    -- The page, not the window: the window is shown right after the page.
    if ns.isVisible(panel) and ns.Framework.current() == "roster" then -- GF-011-B: not IsShown (closed window)
        for _, row in ipairs(rowWidgets) do
            if row:IsShown() and row.ownList then ownRow = row end
        end
    end
    local n = 0
    if ownRow and rowScroll then
        local offset = ns.num((rowScroll:GetVerticalScroll())) or 0
        local height = ns.num((rowScroll:GetHeight())) or 0
        local top = (ownRow.index - 1) * ROW_HEIGHT
        if top >= offset - 0.5 and top + ROW_HEIGHT <= offset + height + 0.5 then
            for _, e in ipairs(ownRow.ownList) do
                if Prof.windowSpell(e.prof) then
                    n = n + 1
                    Prof.bind("roster", n, ownRow, e.prof, e.x, 0, e.w, ROW_HEIGHT)
                end
            end
        end
    end
    Prof.hideFrom("roster", n + 1)
end

-- GF-UI-B: 公會註記 takes the officer column's room while that one is hidden.
function UI.officerLayout()
    local noteCol = columns[UI.CELL.note]
    local w = UI.officerVisible and noteCol.wSplit or noteCol.w
    for _, row in ipairs(rowWidgets) do row.cell.note:SetWidth(w); row.cell.note.colW = w end
    for _, entry in ipairs(sortHeaders) do
        if entry.col.key == "note" then entry.heading:SetSize(w - 2, UI.HEADER_H) end
    end
end

-- GF-010: 職責 cell: main role icon, then the other roles it can fill; a
-- faint 未設定 / 未知 when there is no main role (spec §5.2).
function UI.fillRoles(row, m)
    local cell = row.cell.roles
    if not (cell and row.roleMain) then return end
    local p = ns.Profile and ns.Profile.roles(m.guid) or { can = {}, state = "unknown" }
    row.roles = p
    for _, t in ipairs(row.roleCan) do t:Hide() end
    if p.main then
        ns.GameIcons.set(row.roleMain, "role_" .. p.main)
        local k = 0
        for _, r in ipairs(ns.Profile.ROLES) do
            if r ~= p.main and p.can[r] and k < #row.roleCan then
                k = k + 1
                ns.GameIcons.set(row.roleCan[k], "role_" .. r)
            end
        end
        cell:SetText("")
    else
        row.roleMain:Hide()
        cell:SetText(p.state == "unknown" and ns.Profile.UNKNOWN_NAME or ns.Profile.UNSET_NAME)
        cell:SetTextColor(NO_DATA_COLOR[1], NO_DATA_COLOR[2], NO_DATA_COLOR[3])
    end
end

---------------------------------------------------------------------------
-- GF-010 (spec §5.2): 人力盤點 (GF-UI-F: on its own row between the tool
-- bar and the column header, at most UI.CENSUS_MAX wide), left: per role its round
-- icon with 主 N 可 N (main role / can fill), then 未知 N and 在線 N; the
-- total is the member count on the tool bar (each member once). Counts are
-- over the list as filtered. A click on a role (or 未知) filters the list
-- to members who can fill it, like the profession icons; 清除 resets it.
---------------------------------------------------------------------------
UI.CENSUS_ICON, UI.CENSUS_STEP = 24, 128 -- room for 主999 可999
UI.CENSUS_MAX = 980
function UI.toggleRoleFilter(key)
    local set = UI.filters.roles or {}
    if set[key] then set[key] = nil else set[key] = true end
    UI.filters.roles = next(set) and set or nil
    UI.refresh(true)
end
function UI.buildCensus(f)
    local O = ns.OrdersUI
    local c = { roles = {}, page = f }
    local x = 20
    local keys = { "t", "h", "d" }
    for _, r in ipairs(keys) do
        local b = O.iconButton(f, UI.CENSUS_ICON, "unknown", nil, function() UI.toggleRoleFilter(r) end, "")
        ns.GameIcons.set(b.tex, "role_" .. r)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, UI.CENSUS_Y - 3)
        b.role = r
        c.roles[r] = b
        x = x + UI.CENSUS_STEP
    end
    c.unknown = O.textButton(f, N_("未知"), function() UI.toggleRoleFilter("unknown") end)
    c.unknown:SetPoint("TOPLEFT", f, "TOPLEFT", x, UI.CENSUS_Y)
    c.unknownX = x
    c.onlineIcon = f:CreateTexture(nil, "ARTWORK")
    c.onlineIcon:SetSize(16, 16)
    ns.GameIcons.set(c.onlineIcon, "online")
    c.online = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    UI.census = c
end
function UI.drawCensus(list)
    local c = UI.census
    if not (c and ns.Profile) then return end
    local n = ns.Profile.census(list or {})
    UI.censusCounts = n
    local P = ns.Profile
    local on = UI.filters.roles or {}
    for _, r in ipairs(P.ROLES) do
        local b = c.roles[r]
        ns.OrdersUI.setLabel(b, Lf("主%d 可%d", n.main[r], n.can[r]))
        ns.OrdersUI.setSelected(b, on[r] == true)
        b.tip = Lf("%s：主職責 %d 位，可支援 %d 位", L(P.ROLE_NAME[r]), n.main[r], n.can[r])
        if list then b:Show() else b:Hide() end
    end
    local unknown = n.main.unknown + n.main.unset
    c.unknown:SetText(Lf("未知 %d", unknown))
    c.unknown.gfWidth = ns.labelWidth(c.unknown:GetText()) + 28
    c.unknown:SetWidth(c.unknown.gfWidth)
    c.unknown.tip = Lf("未知 %d 位、未設定 %d 位", n.main.unknown, n.main.unset)
    ns.Theme.setSelected(c.unknown, on.unknown == true)
    c.online:SetText(Lf("在線 %d", n.online))
    local x = c.unknownX + c.unknown.gfWidth + 16
    local parent = c.page
    c.onlineIcon:ClearAllPoints(); c.onlineIcon:SetPoint("TOPLEFT", parent, "TOPLEFT", x, UI.CENSUS_Y - 7)
    c.online:ClearAllPoints(); c.online:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 20, UI.CENSUS_Y - 7)
    c.right = x + 20 + ns.measure(c.online)
    if list then c.unknown:Show(); c.onlineIcon:Show(); c.online:Show()
    else c.unknown:Hide(); c.onlineIcon:Hide(); c.online:Hide() end
end

-- One roster row: class icon and colour, rank, centred level, coloured status.
-- GF-010-C: the wrench when this computer has data from the member's toolkit
-- (Roster.toolkit, cached); nothing at all for the others (only not heard yet).
function UI.fillToolkit(row, m)
    local tk = ns.Roster.toolkit and ns.Roster.toolkit(m.guid) or nil
    row.toolkit = tk
    if not row.tkIcon then return end
    if tk then
        Icons.set(row.tkIcon, UI.TOOLKIT_ART)
        if row.tkIcon.SetTexCoord then row.tkIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        -- GF-070-A: by the age's code, not its words (GF-069-A A-4)
        local old = not tk.own and ns.Profile and ns.Profile.ageKey(tk.at) == "stale"
        row.tkIcon:SetAlpha(old and UI.TOOLKIT_OLD_ALPHA or 1)
        row.tkIcon:Show()
    else
        row.tkIcon:Hide()
    end
end

-- GF-TEST-L: what the 角色 cell shows. A member of my own realm by the
-- character name alone, as the game's guild roster does (Blizzard's classic
-- FriendsFrame: Ambiguate(fullName, "guild")); another realm, or my realm
-- not known (GetRealmName has given "", GF-001-D24), the full 名字-伺服器.
-- Display only: m.name (sorting, search, whispers, invites, keys) stays full.
local function realmKey(r) return (str(r):gsub("[%s'%-]", ""):lower()) end
function UI.displayName(full)
    full = str(full)
    local name, realm = full:match("^([^%-]+)%-(.+)$")
    if not name then return full end
    local mine = realmKey(ns.realm())
    if mine ~= "" and realmKey(realm) == mine then return name end
    return full
end

function UI.fillRow(row, m, own)
    local color = Icons.classColor(m.classToken)
    local cells = row.cells
    row.member = m
    if UI.selected and m.name == UI.selected.name then row.selected:Show() else row.selected:Hide() end
    local cell = row.cell
    cell.name:SetText(UI.displayName(m.name))
    cell.name:SetTextColor(color[1], color[2], color[3])
    UI.fillToolkit(row, m)
    cell.rank:SetText(str(m.guildRank))
    cell.rank:SetTextColor(RANK_COLOR[1], RANK_COLOR[2], RANK_COLOR[3])
    Icons.setClassIcon(row.classIcon, m.classToken)
    cell.class:SetText(str(m.class))
    cell.class:SetTextColor(color[1], color[2], color[3])
    UI.fillRoles(row, m)
    fillProfessions(row, cell.professions, m, own)
    cell.level:SetText(tostring(m.level or 0))
    -- GF-UI-B (GF-UI-A §2.2 items 6, 7): a faint "－" for no zone; a 16 px
    -- online / offline icon in front of the status.
    if str(m.zone) ~= "" then
        cell.zone:SetText(str(m.zone)); cell.zone:SetTextColor(1, 1, 1)
    else
        cell.zone:SetText(UI.noData()); cell.zone:SetTextColor(NO_DATA_COLOR[1], NO_DATA_COLOR[2], NO_DATA_COLOR[3])
    end
    local status = m.online and ONLINE_COLOR or OFFLINE_COLOR
    ns.GameIcons.set(row.statusIcon, m.online and "online" or "offline")
    -- GF-070-A: in English the round icon alone (Online / Offline do not fit
    -- the 52 px column); Chinese as before.
    cell.online:SetText(ns.Locale.isEnglish() and "" or (m.online and "在線" or "離線"))
    cell.online:SetTextColor(status[1], status[2], status[3])
    -- GF-001-Q: notes straight from the game's roster (memory only, never saved).
    local note, officer = "", nil
    if ns.GuildAdmin then note, officer = ns.GuildAdmin.notes(m.name) end
    cell.note:SetText(note)
    cell.note:SetTextColor(0.9, 0.9, 0.9)
    if UI.officerVisible then
        cell.officerNote:SetText(officer or "")
        cell.officerNote:SetTextColor(0.6, 1, 0.6)
        cell.officerNote:Show()
    else
        cell.officerNote:SetText("")
        cell.officerNote:Hide()
    end
end

---------------------------------------------------------------------------
-- GF-001-Q: guild management on the roster (ns.GuildAdmin does the work)
---------------------------------------------------------------------------

-- Right-click menu: the current rank (a header), 配方, then every action the
-- character may do (GF-UI-C: text only; the officer tools are only here).
UI.RECIPE_ICON = "Interface\\Icons\\INV_Scroll_04"
function UI.memberMenuItems(m)
    if not m or not ns.GuildAdmin then return {} end
    local items = {}
    local rest = ns.GuildAdmin.menuItems(m)
    local k = 1
    if rest[1] and rest[1].header then items[1] = rest[1]; k = 2 end
    if UI.hasRecipes(m.guid) then
        items[#items + 1] = { text = L("配方"), key = "recipes", fn = function() ns.Recipes.show(m.guid) end }
    end
    -- GF-011: the member's talents as a talentbuild link in the chat box.
    local T = ns.Talents
    -- GF-011-B: 「天賦樹」 opens the game's own talent window (view-only for others).
    if T and T.treeMode and T.treeMode(m.guid) then
        items[#items + 1] = { text = L(T.TREE_LABEL), key = "talenttree", fn = function() T.openTree(m.guid, m.name) end }
    end
    if T and T.canLink(T.of(m.guid)) then
        items[#items + 1] = { text = L(T.LINK_LABEL), key = "talentlink", fn = function() T.insertLink(m.guid, m.name) end }
    end
    for i = k, #rest do items[#items + 1] = rest[i] end
    -- GF-055-A: 龍火護符 last (every item above keeps its place).
    for _, it in ipairs(UI.amuletMenuItems(m)) do items[#items + 1] = it end
    return items
end

---------------------------------------------------------------------------
-- GF-055-A (owner 2026-12-27 「在職工清單介面就可看出龍火護符與設定」): 龍火護符
-- from the member menu. Who may mark whom is Attune's own rule (canMark:
-- oneself always; others only for 會長, 審核幹部 and the rank AttuneRank
-- allows). Marks go through Attune.mark / Attune.undo (ATM); a member's own
-- toolkit answer wins, so for them only 復原 is offered.
-- GF-061-A (owner D-038 「龍火護符如果主清單可以篩選與設定，那就不用額外的
-- 介面」): the 龍火護符 window is gone, so this menu is where marks are made:
--   * who may not mark this member sees 龍火護符 greyed with the reason;
--   * the second menu: the answer, 有 / 沒有 / 清除, 復原 (the last mark of
--     this session, whoever it was on: no button on the page for it);
--   * 誰可以標記別人 (the guild master only, Bank.canManage) opens
--     AttuneRank's choices as a second menu (a guild setting, not a
--     personal one: it stays with the roster's officer tools).
---------------------------------------------------------------------------
UI.AMULET_MENU = N_("龍火護符")
UI.AMULET_RANK_MENU = N_("誰可以標記別人")
UI.AMULET_AUTO = N_("本人工具箱回報，不能手動改")
UI.AMULET_MARK = { y = N_("有"), n = N_("沒有"), c = N_("清除") }
UI.AMULET_UNDO = N_("復原")
UI.AMULET_RESULT = { ["no-authority"] = N_("只有會長、審核幹部和會長選的階級以上可以標記別人"), roster = N_("名冊還沒載入"),
    ["not-found"] = N_("這個人不在名冊上"), same = N_("沒有改變"), none = N_("沒有可以復原的標記"), bad = N_("無法標記") }
-- GF-070-A: these words in English (nothing in Chinese).
ns.Locale.register(UI, { "AMULET_MENU", "AMULET_RANK_MENU", "AMULET_AUTO", "AMULET_UNDO" })
ns.Locale.register(UI.AMULET_MARK); ns.Locale.register(UI.AMULET_RESULT)

local function amuletAuthor(m)
    local At = ns.Attune
    if not (At and m and type(m.guid) == "string" and m.guid ~= "") then return nil end
    return ns.Share.authorOf(m.guid)
end
local function amuletTarget(m)
    local a = amuletAuthor(m)
    if not (a and ns.Attune.canMark(a)) then return nil end
    return a
end

-- GF-065-A: one item per key item of Attune.GATES (one more gate = one more
-- item, nothing else to change); 誰可以標記別人 once after them (one guild
-- setting for every key item). The first gate keeps GF-055-A's keys
-- (amulet, amulet-off, amulet-y ...); another one's are keyitem-<code>...
local function gateOf(gate) return gate or ns.Attune.GATES[1] end
function UI.keyItemKey(gate)
    gate = gateOf(gate)
    if gate == ns.Attune.GATES[1] then return "amulet" end
    return "keyitem-" .. gate.code
end
function UI.amuletMenuItems(m)
    local items = {}
    local At = ns.Attune
    if not At then return items end
    local may, who = amuletTarget(m), amuletAuthor(m)
    for _, g in ipairs(At.GATES) do
        local key = UI.keyItemKey(g)
        if may then
            items[#items + 1] = { text = L(g.name), key = key, fn = function() UI.openAmuletMenu(m, g) end }
        elseif who then
            -- Seen, greyed, with the reason.
            items[#items + 1] = { text = Lf("%s：%s", L(g.name), UI.AMULET_RESULT["no-authority"]), key = key .. "-off", disabled = true }
        end
    end
    if ns.AttuneRank and ns.Bank and ns.Bank.canManage() then
        items[#items + 1] = { text = UI.AMULET_RANK_MENU, key = "amuletrank", fn = function() UI.openAmuletRank() end }
    end
    return items
end
UI.keyItemMenuItems = UI.amuletMenuItems

-- The second menu: the member's answer (a header), then 有／沒有／清除 and
-- 復原. gate: one of Attune.GATES (nil = the first).
function UI.amuletSubItems(m, gate)
    local a = amuletTarget(m)
    if not a then return {} end
    local At = ns.Attune
    gate = gateOf(gate)
    local key = UI.keyItemKey(gate)
    local st = At.stateOf(a, gate.code)
    local items = { { text = Lf("%s：%s", UI.displayName(m.name), UI.amuletWord(st)), header = true } }
    if #At.GATES > 1 then items[1].text = L(gate.name) .. L("　") .. items[1].text end
    if st.src == "auto" then
        items[#items + 1] = { text = UI.AMULET_AUTO, header = true }
    else
        for _, s in ipairs({ "y", "n", "c" }) do
            items[#items + 1] = { text = UI.AMULET_MARK[s], key = key .. "-" .. s, fn = function() UI.amuletMark(m, s, gate) end }
        end
    end
    local undo = { text = UI.AMULET_UNDO, key = key .. "-undo", fn = function() UI.amuletUndo() end }
    if #At.undoList() == 0 then undo.disabled = true; undo.fn = nil end
    items[#items + 1] = undo
    return items
end
function UI.openAmuletMenu(m, gate)
    local items = UI.amuletSubItems(m, gate)
    if #items == 0 then return nil end
    return ns.showMenu(nil, items)
end

UI.amuletSaid = nil -- the last result line (tests)
local function amuletSay(t)
    UI.amuletSaid = t
    if t and t ~= "" then ns.say(t) end
end
UI.amuletSay = amuletSay
-- The words after a mark / an undo (the roster menu and 重要道具 say the same).
function UI.markResultText(r, a, s, gate)
    local At = ns.Attune
    if r ~= "ok" then return UI.AMULET_RESULT[r] or tostring(r) end
    local what = s == "c" and L(At.SHOWN_TEXT.unknown) or UI.AMULET_MARK[s]
    if #At.GATES > 1 then what = L(gateOf(gate).name) .. " " .. what end
    return Lf("已把 %s 標成「%s」", At.nameOf(a), what)
end
function UI.undoResultText(r, a)
    if r == "ok" and a then return Lf("已復原 %s 的上一個標記", ns.Attune.nameOf(a)) end
    return UI.AMULET_RESULT[r] or tostring(r)
end
-- Returns Attune.mark's answer; the result goes to the chat frame.
function UI.amuletMark(m, s, gate)
    local At = ns.Attune
    gate = gateOf(gate)
    local a = amuletTarget(m)
    if not a then amuletSay(UI.AMULET_RESULT["no-authority"]); return "no-authority" end
    local r = At.mark(a, s, gate.code)
    amuletSay(UI.markResultText(r, a, s, gate))
    return r
end
function UI.amuletUndo()
    local r, a = ns.Attune.undo()
    amuletSay(UI.undoResultText(r, a))
    return r
end

-- 誰可以標記別人: AttuneRank's choices as a second menu (the guild master only).
function UI.openAmuletRank()
    local R = ns.AttuneRank
    if not (R and ns.Bank and ns.Bank.canManage()) then return nil end
    local items = R.menuItems(function(res) amuletSay(R.RESULT[res] or tostring(res)) end)
    if #items == 0 then return nil end
    return ns.showMenu(nil, items)
end

function UI.select(m)
    UI.selected = m
    UI.drawActionBar()
    UI.layoutRows(true)
end

function UI.drawActionBar()
    local bar = UI.actionBar
    if not bar then return end
    local m = UI.selected
    local G = ns.GuildAdmin
    -- GF-UI-B (GF-UI-A §2.2 item 3): nobody chosen = an empty bar, no hint.
    if not (m and G) then
        bar.name:SetText("")
        for _, b in ipairs(bar.buttons) do b:Hide() end
        return
    end
    local c = Icons.classColor(m.classToken)
    bar.name:SetText(ns.shortName(m.name))
    bar.name:SetTextColor(c[1], c[2], c[3])
    -- GF-UI-C (owner): only the everyday actions (密語, 組隊, 查看 when the
    -- game can inspect this member), as 30 px text buttons. Officer tools
    -- are in the right-click menu.
    local list = G.barActions(m)
    -- GF-011-D: 「天賦樹」 right under the list when this member's talents can be opened.
    local T = ns.Talents
    if T and T.treeMode and T.treeMode(m.guid) and not ns.inCombat() then
        list[#list + 1] = { key = "talenttree", text = T.TREE_LABEL, fn = function(who) T.openTree(who.guid, who.name) end }
    end
    local shown = {}
    for i = 1, UI.BAR_MAX do
        local b = bar.buttons[i]
        local a = list[i]
        if not b then
            b = ns.OrdersUI.textButton(bar, N_("查看"), nil)
            bar.buttons[i] = b
        end
        if a then
            b:SetText(a.text)
            b.tip, b.action = nil, a.key
            local fn = a.fn
            b:SetScript("OnClick", function() fn(m); UI.drawActionBar() end)
            b:Show()
            shown[#shown + 1] = b
        else
            b:Hide(); b.action = nil
        end
    end
    local x = bar.nameWidth
    for _, b in ipairs(shown) do
        b:ClearAllPoints()
        b:SetPoint("LEFT", bar, "LEFT", x, 0)
        b.flowX = x
        x = x + b.gfWidth + 10
    end
end
UI.BAR_MAX = 4 -- 密語, 組隊, 查看, 天賦樹 (GF-011-D)
UI.BAR_NAME_W = 216 -- GF-UI-M: 12 characters at 18 px

-- 公會資訊: the message of the day and the guild info, with 編輯 where allowed.
-- GF-UI-C (owner: the info was cut off): the info sits in a scroll frame and
-- takes the height its text needs; 編輯 opens a large multi-line editor.
UI.GUILD_INFO_NAME = "GreenFangToolkit_GuildInfo"
UI.INFO_W, UI.INFO_H = 640, 480
function UI.openGuildInfo()
    local G = ns.GuildAdmin
    if not UI.guildInfo then
        local f = ns.popupWindow(UI.GUILD_INFO_NAME, UI.INFO_W, UI.INFO_H)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:SetPoint("CENTER", 0, 40)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        if f.TitleText then f.TitleText:SetText(L("公會資訊")) end
        local O = ns.OrdersUI
        local X, W = O.FIELD_X, UI.INFO_W - 2 * O.FIELD_X - 24
        O.fieldLabel(f, N_("今日訊息"), X, -52)
        f.editMotd = O.textButton(f, N_("編輯"), function() G.editMOTD() end)
        f.editMotd:SetPoint("TOPRIGHT", f, "TOPRIGHT", -24, -44)
        f.motd = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
        f.motd:SetPoint("TOPLEFT", f, "TOPLEFT", X, -84)
        f.motd:SetWidth(W + 24); f.motd:SetJustifyH("LEFT")
        if f.motd.SetWordWrap then f.motd:SetWordWrap(true) end
        O.fieldLabel(f, N_("公會資訊"), X, -140)
        f.editInfo = O.textButton(f, N_("編輯"), function() G.editInfo() end)
        f.editInfo:SetPoint("TOPRIGHT", f, "TOPRIGHT", -24, -132)
        local scroll = ns.createFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", f, "TOPLEFT", X, -172)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -44, 60)
        local content = CreateFrame("Frame", nil, scroll)
        content:SetSize(W, 1)
        scroll:SetScrollChild(content)
        f.infoScroll, f.infoContent, f.infoWidth = scroll, content, W
        f.info = content:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
        f.info:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        f.info:SetWidth(W); f.info:SetJustifyH("LEFT"); f.info:SetJustifyV("TOP")
        if f.info.SetWordWrap then f.info:SetWordWrap(true) end
        f.close = O.textButton(f, N_("完成"), function() f:Hide() end, 110)
        f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 18)
        f:Hide()
        UI.guildInfo = f
    end
    local f = UI.guildInfo
    f:Show()
    UI.drawGuildInfo()
    return f
end

-- The guild info editor (GF-UI-C): a multi-line edit box in a scroll frame,
-- several lines in view, 儲存 / 取消. ESC and a click on 取消 drop the edit.
UI.INFO_EDIT_NAME = "GreenFangToolkit_GuildInfoEdit"
function UI.openInfoEditor()
    local G = ns.GuildAdmin
    if not (G and G.can("info")) then return nil end
    if not UI.infoEditor then
        local f = ns.popupWindow(UI.INFO_EDIT_NAME, UI.INFO_W, UI.INFO_H)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:SetPoint("CENTER", 0, 40)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        if f.TitleText then f.TitleText:SetText(L("公會資訊")) end
        local O = ns.OrdersUI
        local X, W = O.FIELD_X, UI.INFO_W - 2 * O.FIELD_X - 24
        f.count = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        f.count:SetPoint("TOPLEFT", f, "TOPLEFT", X, -44)
        local scroll = ns.createFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", f, "TOPLEFT", X, -72)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -44, 60)
        local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
        bg:SetPoint("TOPLEFT", scroll, "TOPLEFT", -4, 4)
        bg:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 4, -4)
        bg:SetColorTexture(0, 0, 0, 0.45)
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject(ns.LABEL_FONT)
        box:SetWidth(W)
        box:SetHeight(UI.INFO_H - 140)
        if box.SetTextInsets then box:SetTextInsets(4, 4, 4, 4) end
        box:SetMaxLetters(G.INFO_MAX)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
        box:SetScript("OnTextChanged", function(self)
            f.count:SetText(string.format("%d/%d", #str(self:GetText()), G.INFO_MAX))
        end)
        scroll:SetScrollChild(box)
        f.box, f.scroll = box, scroll
        f.save = O.textButton(f, N_("儲存"), function() UI.saveInfoEditor() end, 96)
        -- 取消: back to the info window (only one popup is open at a time).
        f.cancel = O.textButton(f, N_("取消"), function() f:Hide(); UI.openGuildInfo() end, 96)
        -- GF-072-A (D-041 rule 1): the main button left, 取消 on the right (as the game's boxes).
        f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 18)
        f.save:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
        f:Hide()
        UI.infoEditor = f
    end
    local f = UI.infoEditor
    f.box:SetText(G.infoText())
    f.count:SetText(string.format("%d/%d", #G.infoText(), G.INFO_MAX))
    f:Show()
    if f.box.SetFocus then f.box:SetFocus() end
    return f
end
function UI.saveInfoEditor()
    local f = UI.infoEditor
    if not f then return false end
    local ok = ns.GuildAdmin.saveInfo(f.box:GetText())
    f:Hide()
    UI.openGuildInfo()
    return ok
end
function UI.drawGuildInfo()
    local f, G = UI.guildInfo, ns.GuildAdmin
    if not (f and G) then return end
    local motd, info = G.motd(), G.infoText()
    -- GF-UI-B (GF-UI-A §2.10 item 4): a faint "－" for nothing, no brackets.
    f.motd:SetText(motd ~= "" and motd or UI.noData())
    f.info:SetText(info ~= "" and info or UI.noData())
    local faint = NO_DATA_COLOR
    if motd ~= "" then f.motd:SetTextColor(1, 1, 1) else f.motd:SetTextColor(faint[1], faint[2], faint[3]) end
    if info ~= "" then f.info:SetTextColor(1, 1, 1) else f.info:SetTextColor(faint[1], faint[2], faint[3]) end
    -- The whole text: as high as it needs, the scroll frame shows the rest.
    local h = ns.textHeight(f.info, f.infoWidth)
    f.info:SetHeight(h)
    f.infoContent:SetHeight(math.max(1, h))
    if G.can("motd") then f.editMotd:Show() else f.editMotd:Hide() end
    if G.can("info") then f.editInfo:Show() else f.editInfo:Hide() end
end

-- Buttons of the bottom row (GF-UI-B, GF-UI-A §2.2 item 9): only what this
-- character may use, right-aligned left of 診斷.
UI.BOTTOM_Y = 12
function UI.refreshAdminButtons()
    local G = ns.GuildAdmin
    if not (G and UI.inviteButton) then return end
    local list = {}
    if G.can("invite") then UI.inviteButton:Show(); list[#list + 1] = UI.inviteButton else UI.inviteButton:Hide() end
    if G.has("GetGuildRosterMOTD") or G.has("GetGuildInfoText") then UI.infoButton:Show(); list[#list + 1] = UI.infoButton else UI.infoButton:Hide() end
    local x = UI.diagLeft or (UI.ROW_WIDTH + 20)
    for i = #list, 1, -1 do
        local b = list[i]
        x = x - 10 - b.gfWidth
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", x, UI.BOTTOM_Y)
    end
    UI.adminLeft = x
    local view = G.can("viewOfficer")
    UI.officerVisible = view
    for _, entry in ipairs(sortHeaders) do
        if entry.col.officer then if view then entry.heading:Show() else entry.heading:Hide() end end
    end
    if UI.guildInfo and UI.guildInfo:IsShown() then UI.drawGuildInfo() end
end

local function scanResult(ok, countOrReason)
    if ok then ns.say(string.format("名冊已更新：%d 位角色。", countOrReason)) end
    return ok
end

local function manualUpdate()
    local unavailable = UI.unavailableText()
    if unavailable then
        ns.say(unavailable)
        return
    end
    if not ns.Roster.request() then
        ns.say("遊戲未提供可用的公會名冊 API。")
        return
    end
    manualScan = true
    -- GF-UI-B: no sentence on the page; the 更新 button waits instead.
    if UI.updateButton and UI.updateButton.Disable then UI.updateButton:Disable() end
    ns.after(6.5, function() if UI.updateButton and UI.updateButton.Enable then UI.updateButton:Enable() end end)
    -- Club info and guild roster can arrive separately.
    ns.after(2, function()
        if not manualScan then return end
        if scanResult(ns.Roster.collect()) then
            manualScan = false
            UI.refresh(true)
        end
    end)
    ns.after(6, function()
        if not manualScan then return end
        local ok, countOrReason = ns.Roster.collect()
        if not scanResult(ok, countOrReason) then ns.say(countOrReason .. "，可稍後重按更新。") end
        manualScan = false
        UI.refresh(true)
    end)
end

-- Called by Init after an automatic scan; announces it if the player asked.
function UI.afterAutoScan(count)
    if manualScan then
        ns.say(string.format("名冊已更新：%d 位角色。", count))
        manualScan = false
    end
    -- GF-FIX-B (review mid-5): at once, but the list keeps its scroll place;
    -- a scan that changed nothing (same Roster.version) has nothing to redraw.
    if ns.Framework.isModuleShown("roster") and UI.drawnVersion ~= ns.Roster.version then UI.refreshFor("名冊更新", false) end
    if ns.LevelStats then ns.LevelStats.redraw() end -- GF-052-A: also while the page is closed
end

-- 「清除」: search text and every filter.
function UI.clearFilters()
    UI.filters.skill, UI.filters.class, UI.filters.online, UI.filters.minLevel = nil, nil, false, nil
    UI.filters.skills, UI.filters.classes, UI.filters.roles = nil, nil, nil
    UI.filters.active = false
    UI.filters.toolkit = false
    UI.filters.levelBand = nil -- GF-052-A
    UI.filters.keyItems = nil -- GF-053-A; GF-065-A: every key item
    for _, checks in pairs(UI.keyItemChecks or {}) do
        for _, c in pairs(checks) do c.set(false) end
    end
    if ns.LevelStats then ns.LevelStats.refreshIndicator(); ns.LevelStats.redraw() end
    if UI.toolkitCheck then UI.toolkitCheck.set(false) end

    if UI.activeCheck then UI.activeCheck.set(false) end
    if UI.skillChoice then UI.skillChoice.selected = nil; UI.skillChoice.refreshText() end
    if UI.classChoice then UI.classChoice.selected = nil; UI.classChoice.refreshText() end
    if UI.onlineCheck then UI.onlineCheck.set(false) end
    -- GF-FIX-B (review low-8): the boxes' OnTextChanged does not redraw
    -- while clearing; one redraw at the end.
    UI.clearing = true
    if UI.levelBox then UI.levelBox:SetText("") end
    if searchBox then searchBox:SetText("") end
    UI.clearing = false
    UI.refreshFor("清除")
end

-- GF-UI-S (owner 2026-11-28, from GF-UI-R's list D-1): 更多篩選, a drop-down
-- with the check boxes 在線, 接單中, 工具箱 and 等級 __ 以上 (several at once).
-- The button says how many are on, 「更多篩選（2）」, and is gold; 清除 clears
-- them. The list is made once with the page (no frames later, no timer); it
-- closes on a click outside or ESC like every drop-down (Core escRegister).
UI.MORE_FILTER_TEXT = N_("更多篩選")
UI.MORE_FILTER_ROW = 32
UI.MORE_FILTER_W = 200
UI.MORE_FILTER_ROWS = 4 -- GF-053-A: more with the key items (buildAmuletFilter; GF-065-A: 4 rows per key item, then the hint)
function UI.moreFilterCount()
    local f = UI.filters
    local n = 0
    if f.online then n = n + 1 end
    if f.active then n = n + 1 end
    if f.toolkit then n = n + 1 end
    if f.minLevel then n = n + 1 end
    -- GF-053-A: one per key item, however many of its answers are ticked.
    for _ in pairs(f.keyItems or {}) do n = n + 1 end
    return n
end
function UI.moreFilterText()
    local n = UI.moreFilterCount()
    return n > 0 and Lf("%s（%d）", L(UI.MORE_FILTER_TEXT), n) or L(UI.MORE_FILTER_TEXT)
end
function UI.refreshMoreFilter()
    local b = UI.moreFilterButton
    if not b then return nil end
    local text = UI.moreFilterText()
    if b.gfText ~= text then b.gfText = text; b:SetText(text) end
    -- Any on: the theme's chosen look (gold line, faint gold fill, gold text).
    local on = UI.moreFilterCount() > 0
    if b.gfSelected ~= on then ns.Theme.setSelected(b, on) end
    return text
end
function UI.buildMoreFilter(f, x, Y)
    local w = ns.labelWidth(Lf("%s（%d）", L(UI.MORE_FILTER_TEXT), 5)) + 20 + ns.Framework.DROP_ARROW -- text at 10, the arrow and 6 px on the right
    local b = ns.Theme.button(f, L(UI.MORE_FILTER_TEXT), w, ns.BUTTON_H)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", x, Y)
    b.gfWidth = w
    ns.dropArrow(b)
    local menu = ns.menuFrame(b) -- GF-UI-Y: on the screen, above the click-outside blocker, as multiChoiceButton's
    menu:SetSize(UI.MORE_FILTER_W, UI.MORE_FILTER_ROWS * UI.MORE_FILTER_ROW + 12) -- GF-053-A: set again below
    ns.escRegister(menu, ns.ESC_LEVEL.menu)
    b.menu = menu
    b:SetScript("OnClick", function()
        if menu:IsShown() then menu:Hide(); return end
        ns.closeMenus()
        menu:Show()
    end)
    b:HookScript("OnHide", function() menu:Hide() end)
    local RX, R = 8, UI.MORE_FILTER_ROW
    local function rowY(i) return -6 - (i - 1) * R end
    UI.onlineCheck = ns.checkBox(menu, N_("在線"), RX, rowY(1),
        function(on) UI.filters.online = on; UI.refreshFor("更多篩選：在線") end)
    -- GF-006-B (R-4.2): 只看接單中 (GF-UI-C: the words are enough).
    UI.activeCheck = ns.checkBox(menu, N_("接單中"), RX, rowY(2),
        function(on) UI.filters.active = on; UI.refreshFor("更多篩選：接單中") end)
    -- GF-010-C: 只看有裝工具箱的.
    UI.toolkitCheck = ns.checkBox(menu, UI.TOOLKIT_FILTER, RX, rowY(3),
        function(on) UI.filters.toolkit = on; UI.refreshFor("更多篩選：工具箱") end)
    UI.toolkitCheck:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L(UI.TOOLKIT_FILTER_TIP))
        GameTooltip:AddLine(L(UI.TOOLKIT_FILTER_NOTE), 0.85, 0.85, 0.85)
        GameTooltip:Show()
    end)
    UI.toolkitCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local ly = rowY(4)
    UI.levelLabel = ns.freeText(menu:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    UI.levelLabel:SetPoint("TOPLEFT", menu, "TOPLEFT", RX + 4, ly - 6)
    UI.levelLabel:SetText(L("等級"))
    local bx = RX + 4 + ns.labelWidth(L("等級")) + 8
    UI.levelBox = ns.Theme.editBox(menu)
    UI.levelBox:SetSize(40, ns.BUTTON_H)
    UI.levelBox:SetPoint("TOPLEFT", menu, "TOPLEFT", bx, ly)
    UI.levelBox:SetAutoFocus(false)
    UI.levelBox:SetMaxLetters(2)
    if UI.levelBox.SetNumeric then UI.levelBox:SetNumeric(true) end
    UI.levelBox:SetScript("OnTextChanged", function(self)
        local n = tonumber(str(self:GetText()))
        UI.filters.minLevel = (n and n > 1) and n or nil
        UI.refreshMoreFilter()
        if UI.clearing then return end
        UI.soon("level", UI.SEARCH_DELAY, function() if panel then UI.refreshFor("更多篩選：等級") end end)
    end)
    UI.levelBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    UI.levelBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    UI.levelSuffix = ns.freeText(menu:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    UI.levelSuffix:SetPoint("TOPLEFT", menu, "TOPLEFT", bx + 40 + 8, ly - 6) -- the box border is drawn ~6 px outside it
    UI.levelSuffix:SetText(L("以上"))
    UI.buildAmuletFilter(menu, RX, rowY)
    UI.moreFilterButton = b
    UI.moreFilterMenu = menu
    UI.refreshMoreFilter()
    return b
end

-- GF-053-A (owner 2026-12-27 「篩選器加上龍火護符」): under 等級, the words
-- 龍火護符 and a box per answer: several at once, none = no filter. With the
-- other filters, all apply; no level limit of its own (等級 N 以上 is there
-- for that). GF-061-A (D-038): its own group in 更多篩選, three boxes only
-- (有 / 沒有 / 還沒標, Attune.SHOWN_ORDER); how many match is the count the
-- tool bar always shows (12/80); a grey line under them says the own share
-- is set on 個人頁面. GF-065-A: one group per key item of Attune.GATES, in
-- its order (its name, three boxes); the hint once, under the last group.
-- UI.amuletChecks / amuletLabel are the first group's (GF-053-A's names).
UI.AMULET_FILTER = N_("龍火護符")
UI.AMULET_SELF_HINT = N_("分享自己的狀態：到個人頁面設定")
function UI.setKeyItemFilter(code, k, on)
    local all = UI.filters.keyItems or {}
    local set = all[code] or {}
    set[k] = on and true or nil
    if next(set) == nil then set = nil end
    all[code] = set
    if next(all) == nil then all = nil end
    UI.filters.keyItems = all
    local g = ns.Attune and ns.Attune.byCode[code]
    UI.refreshFor("更多篩選：" .. (g and g.name or code))
end
function UI.setAmuletFilter(k, on) UI.setKeyItemFilter(ns.Attune.GATES[1].code, k, on) end
-- Is any key item filter on (the redraw on new answers)?
function UI.keyItemFiltering() return UI.filters.keyItems ~= nil end
function UI.buildAmuletFilter(menu, RX, rowY)
    local At = ns.Attune
    UI.amuletChecks, UI.keyItemChecks, UI.keyItemLabels = {}, {}, {}
    if not At then return end
    local row = UI.MORE_FILTER_ROWS + 1
    local widest = 0
    for _, g in ipairs(At.GATES) do
        local label = ns.freeText(menu:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        label:SetPoint("TOPLEFT", menu, "TOPLEFT", RX + 4, rowY(row) - 6)
        label:SetText(L(g.name))
        UI.keyItemLabels[g.code] = label
        widest = math.max(widest, ns.labelWidth(L(g.name)))
        local checks = {}
        for i, k in ipairs(At.SHOWN_ORDER) do
            local code = g.code
            checks[k] = ns.checkBox(menu, At.SHOWN_TEXT[k], RX, rowY(row + i),
                function(on) UI.setKeyItemFilter(code, k, on) end)
            widest = math.max(widest, 28 + ns.labelWidth(L(At.SHOWN_TEXT[k])))
        end
        UI.keyItemChecks[g.code] = checks
        row = row + #At.SHOWN_ORDER + 1
    end
    UI.amuletChecks = UI.keyItemChecks[At.GATES[1].code] or {}
    UI.amuletLabel = UI.keyItemLabels[At.GATES[1].code]
    local rows = row
    UI.amuletHint = ns.freeText(menu:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
    UI.amuletHint:SetPoint("TOPLEFT", menu, "TOPLEFT", RX + 4, rowY(rows) - 6)
    UI.amuletHint:SetText(L(UI.AMULET_SELF_HINT))
    widest = math.max(widest, ns.labelWidth(L(UI.AMULET_SELF_HINT)))
    menu:SetSize(math.max(UI.MORE_FILTER_W, RX + widest + 16), rows * UI.MORE_FILTER_ROW + 12)
    UI.moreFilterRows = rows
    At.onChange(UI.onAttuneChange)
    if ns.Supply and ns.Supply.watch then
        ns.Supply.watch(function(kind) if kind == "combat" and UI.attunePending then UI.onAttuneChange() end end)
    end
end

-- GF-053-A: 同步與診斷, one line without names (GF-065-A: no icon in the
-- rows any more; the filter of each key item that has one).
function UI.amuletDiagText()
    local At = ns.Attune
    if not At then return "沒有龍火護符模組" end
    local parts = {}
    for _, g in ipairs(At.GATES) do
        local set = UI.filters.keyItems and UI.filters.keyItems[g.code]
        if set then
            local on = {}
            for _, k in ipairs(At.SHOWN_ORDER) do if set[k] then on[#on + 1] = At.SHOWN_TEXT[k] end end
            parts[#parts + 1] = g.name .. " " .. table.concat(on, "、")
        end
    end
    local count = (UI.filters.keyItems and UI.countText) and str(UI.countText:GetText()) or ""
    return string.format("名冊篩選：%s%s｜名冊列不放道具圖示｜重要道具 %d 種｜算過 %d 人｜資料更新重畫 %d 次%s",
        #parts > 0 and table.concat(parts, "；") or "沒有", count ~= "" and ("（符合 " .. count .. "）") or "",
        #At.GATES, At.rosterLookups, UI.attuneRedraws, UI.attunePending and "｜戰鬥後重畫" or "")
end

-- GF-053-A: new 龍火護符 answers (Attune.onChange, 0.2 s coalesced): the
-- page redraws where it stands (no jump of the scroll place). Filtering by
-- it: the list again; else only the rows in view (their icons). Not while
-- the page is closed (its show redraws) nor in combat (after it, once).
UI.attuneRedraws = 0 -- tests
function UI.onAttuneChange()
    if not (ns.isVisible(panel) and ns.Framework.current() == "roster") then UI.attunePending = nil; return end
    if ns.inCombat() then UI.attunePending = true; return end
    UI.attunePending = nil
    UI.attuneRedraws = UI.attuneRedraws + 1
    if UI.keyItemFiltering() then UI.refreshFor("重要道具", false) else UI.layoutRows(true) end
end

-- GF-UI-B (GF-UI-A §1.2, §2.2): the page from top to bottom:
--   tool bar (y -36, 30 px controls):
--     [更新] 搜尋 [box] [專業][職業] [更多篩選] [清除]   [人頭] 12/80 (GF-UI-S)
--   人力盤點 (y -72, GF-UI-F: moved up from the bottom row)
--   column header (y -108, 28 px, gold, arrow textures)
--   the list (36 px rows)
--   the chosen member's buttons (44 px bar)
--   bottom row: [邀請] [公會] on the right (GF-UI-S: 診斷 is gone)
-- GF-UI-M (owner: the list's last line was cut in half by the bottom row):
-- the list is 12 whole rows (680 - 138 - 110 = 432 = 12 x 36); the wheel
-- moves half a list (6 rows), so a scrolled list shows whole rows too.
UI.TOOLBAR_Y, UI.HEADER_Y, UI.HEADER_H, UI.LIST_TOP, UI.LIST_BOTTOM = -36, -108, 28, -138, 110
UI.LIST_ROWS = 12
UI.CENSUS_Y = -72
UI.CHOICE_W_EN = 150 -- GF-070-A: the 專業 / 職業 lists in English
UI.TOOLBAR_GAP = 8
UI.EMPTY_ICON = 48

-- The middle of the list when there are no rows (UI.EMPTY).
function UI.drawEmpty(state)
    local e = state and UI.EMPTY[state]
    UI.emptyKey = state
    if not e then
        UI.emptyIcon:Hide(); UI.emptyLabel:SetText(""); UI.emptyLabel:Hide(); UI.emptyUpdate:Hide()
        if UI.emptyClear then UI.emptyClear:Hide() end
        return
    end
    ns.GameIcons.set(UI.emptyIcon, e.art)
    if UI.emptyIcon.SetDesaturated then UI.emptyIcon:SetDesaturated(e.grey == true) end
    local filtered = state == "noMatch" and UI.anyFilter() -- GF-067-A
    UI.emptyLabel:SetText(filtered and L(UI.EMPTY_FILTERED) or e.text)
    if filtered or e.text ~= "" then UI.emptyLabel:Show() else UI.emptyLabel:Hide() end
    if state == "noRoster" then UI.emptyUpdate:Show() else UI.emptyUpdate:Hide() end
    if UI.emptyClear then if filtered then UI.emptyClear:Show() else UI.emptyClear:Hide() end end
end

-- The member count, right-aligned on the tool bar: [人頭] shown/all.
function UI.placeCount()
    local w = ns.measure(UI.countText)
    local right = UI.ROW_WIDTH + 20
    UI.countText:ClearAllPoints()
    UI.countText:SetPoint("TOPLEFT", panel, "TOPLEFT", right - w, UI.TOOLBAR_Y - 6)
    UI.countIcon:ClearAllPoints()
    UI.countIcon:SetPoint("TOPLEFT", panel, "TOPLEFT", right - w - 24, UI.TOOLBAR_Y - 5)
    if UI.countText:GetText() ~= "" then UI.countIcon:Show() else UI.countIcon:Hide() end
end

local function build(p)
    panel = p
    local f = p
    -- GF-009-13: the member card never stays on screen after the page closes (ESC, X).
    -- GF-011-B: and no hover tooltip of the page (a row's, a profession icon's) either.
    if p.HookScript then p:HookScript("OnHide", function()
        UI.hideRosterCard()
        ns.hideTooltipOf(p)
    end) end
    local G = ns.GuildAdmin
    local O = ns.OrdersUI
    local GI = ns.GameIcons
    local Y = UI.TOOLBAR_Y
    local x = 20
    local function after(w) x = x + w + UI.TOOLBAR_GAP end
    local function label(text)
        local l = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        l:SetPoint("TOPLEFT", f, "TOPLEFT", x, Y - 6)
        text = L(text) -- GF-070-A
        l:SetText(text)
        x = x + ns.labelWidth(text) + 2
        return l
    end
    -- GF-UI-C (item 12): text buttons in words only.
    UI.updateButton = button(f, N_("更新"), nil, nil, x, Y, manualUpdate)
    after(UI.updateButton.gfWidth)
    label(N_("搜尋"))
    searchBox = ns.Theme.editBox(f)
    searchBox:SetSize(120, ns.BUTTON_H)
    searchBox:SetPoint("TOPLEFT", f, "TOPLEFT", x + 4, Y)
    searchBox:SetAutoFocus(false)
    searchBox:SetMaxLetters(100)
    -- GF-FIX-B (review mid-6): the first key redraws at once; keys within
    -- SEARCH_DELAY after it make one more redraw, with the latest text.
    searchBox:SetScript("OnTextChanged", function()
        if UI.clearing then return end
        UI.soon("search", UI.SEARCH_DELAY, function() if panel then UI.refreshFor("搜尋") end end)
    end)
    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    UI.searchBox = searchBox
    after(124)
    -- GF-UI-C (owner): multi-select lists with check boxes.
    -- GF-070-A: wider in English (UI.CHOICE_W_EN), 110 in Chinese as before.
    local cw = ns.Locale.isEnglish() and UI.CHOICE_W_EN or 110
    UI.skillChoice = ns.multiChoiceButton(f, cw, x, Y, UI.professionOptions,
        function() UI.syncChoiceFilters(); UI.refreshFor("選了專業") end, UI.choiceSummary(N_("全部專業"), N_("%d 個專業")))
    after(cw)
    UI.classChoice = ns.multiChoiceButton(f, cw, x, Y, UI.classOptions,
        function() UI.syncChoiceFilters(); UI.refreshFor("選了職業") end, UI.choiceSummary(N_("全部職業"), N_("%d 個職業")))
    after(cw)
    -- GF-UI-S (owner 2026-11-28): 在線, 接單中, 工具箱 and 等級 __ 以上 in one
    -- drop-down, 更多篩選 (its count when any is on); 清除 still clears them.
    UI.buildMoreFilter(f, x, Y)
    after(UI.moreFilterButton.gfWidth)
    UI.clearButton = button(f, N_("清除"), nil, nil, x, Y, UI.clearFilters)
    after(UI.clearButton.gfWidth)
    UI.toolbarRight = x
    UI.countIcon = f:CreateTexture(nil, "ARTWORK")
    UI.countIcon:SetSize(20, 20)
    GI.set(UI.countIcon, "person")
    UI.countText = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    UI.countText:SetText("")
    rosterControls = { UI.updateButton, searchBox, UI.clearButton, UI.skillChoice, UI.classChoice,
        UI.moreFilterButton }
    -- Column header: 28 px, a faint bar with a line (GF-UI-D), gold names; the sorted one white with an arrow.
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 20, UI.HEADER_Y)
    header:SetSize(UI.ROW_WIDTH, UI.HEADER_H)
    ns.Theme.headerBar(header) -- GF-UI-D: a faint bar and a 1 px line under it
    UI.header = header
    for _, col in ipairs(columns) do
        local heading = CreateFrame("Button", nil, header)
        heading:SetPoint("LEFT", header, "LEFT", col.x, 0)
        heading:SetSize(col.w - 2, UI.HEADER_H)
        local text = heading:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
        text:SetPoint("LEFT", heading, "LEFT", 0, 0)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        local arrow = heading:CreateTexture(nil, "ARTWORK")
        arrow:SetSize(16, 16)
        arrow:Hide()
        if not col.noSort then
            heading:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            heading:SetScript("OnClick", function() changeSort(col) end)
            rosterControls[#rosterControls + 1] = heading
        end
        heading.fieldNamed = col.name
        sortHeaders[#sortHeaders + 1] = { col = col, label = text, heading = heading, arrow = arrow }
    end
    updateSortHeaders()
    rowScroll = ns.createFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    rowScroll:SetPoint("TOPLEFT", 20, UI.LIST_TOP)
    rowScroll:SetPoint("BOTTOMRIGHT", -40, UI.LIST_BOTTOM)
    rowContent = CreateFrame("Frame", nil, rowScroll)
    rowContent:SetSize(UI.ROW_WIDTH, 1)
    -- No rows: a 48 px icon and a short name in the middle (GF-UI-A §2.2 item 3).
    UI.emptyIcon = f:CreateTexture(nil, "ARTWORK")
    UI.emptyIcon:SetSize(UI.EMPTY_ICON, UI.EMPTY_ICON)
    UI.emptyIcon:SetPoint("TOP", f, "TOP", -20, UI.LIST_TOP - 80)
    UI.emptyIcon:Hide()
    UI.emptyLabel = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT))
    UI.emptyLabel:SetPoint("TOP", UI.emptyIcon, "BOTTOM", 0, -10)
    UI.emptyLabel:Hide()
    UI.emptyUpdate = O.textButton(f, N_("更新"), manualUpdate)
    UI.emptyUpdate:SetPoint("TOP", UI.emptyIcon, "BOTTOM", 0, -10)
    UI.emptyUpdate:Hide()
    UI.emptyClear = O.textButton(f, UI.EMPTY_CLEAR, function() UI.clearFilters() end) -- GF-067-A
    UI.emptyClear:SetPoint("TOP", UI.emptyLabel, "BOTTOM", 0, -12)
    UI.emptyClear:Hide()
    -- GF-001-Q: the selected member's actions (the same as the right-click menu).
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 20, UI.LIST_BOTTOM - 6)
    bar:SetSize(UI.ROW_WIDTH, 44)
    ns.Theme.barPanel(bar) -- GF-UI-D: a faint panel with a line on top
    bar.name = ns.freeText(bar:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    bar.name:SetPoint("LEFT", bar, "LEFT", 10, 0)
    -- GF-UI-M (owner: a long name ran under 密語): the name has its own
    -- width (12 Chinese characters fit; longer ends in 「…」) and the buttons
    -- start after it.
    bar.nameWidth = UI.BAR_NAME_W + 24
    bar.name:SetWidth(UI.BAR_NAME_W)
    bar.name:SetJustifyH("LEFT")
    bar.buttons = {}
    UI.actionBar = bar
    rowScroll:SetScrollChild(rowContent)
    -- Rows are refilled while scrolling; own-profession buttons follow
    -- (hidden when the row is out of view).
    rowScroll:HookScript("OnVerticalScroll", function()
        UI.layoutRows()
        UI.placeOwnButtons()
    end)
    -- They live on UIParent: hide them with the page (in combat they already are).
    p:HookScript("OnHide", function() ns.Professions.hideFrom("roster", 1) end)
    -- GF-011-B: placed only while the page is really on screen; the window shows
    -- after the page (Framework.open), and its OnShow reaches the page here.
    p:HookScript("OnShow", function() pcall(UI.placeOwnButtons) end)
    -- Bottom row: the guild buttons at the right end (refreshAdminButtons). GF-UI-S:
    -- 診斷 is gone (its colour is on the version); they take its place, the last
    -- one's right edge where 診斷's was (20 px from the page's right).
    UI.diagLeft = ns.Framework.PANEL_WIDTH - 20 + 10
    -- GF-001-Q, GF-UI-C (owner): 邀請 / 公會, text only (遊戲公會 is gone).
    UI.inviteButton = O.textButton(f, N_("邀請"), function() G.inviteGuild() end)
    UI.infoButton = O.textButton(f, N_("公會"), function() UI.openGuildInfo() end)
    UI.buildCensus(f)
    -- GF-052-A / GF-052-B: 等級統計 and 龍火護符 at the left end of the bottom row.
    if ns.LevelStats then ns.LevelStats.buildRosterButtons(f) end
end

ns.Framework.register({
    id = "roster",
    title = N_("公會名冊"),
    order = 10,
    create = build,
    -- GF-UI-B: the guild's name in the window title (it left the page).
    windowTitle = function()
        local s = ns.guildState() == "guild" and ns.Roster.current() or nil
        return s and str(s.guild) ~= "" and s.guild or nil
    end,
    show = function() if ns.GuildAdmin then ns.GuildAdmin.invalidate() end UI.refresh(true) end,
})

function UI.toggle() return ns.Framework.toggle("roster") end
function UI.isShown() return ns.Framework.isModuleShown("roster") end

---------------------------------------------------------------------------
-- Export window
---------------------------------------------------------------------------

-- GF-059-A: the website is named only for a guild on the sync list.
local function siteGuild() return ns.Sync and ns.Sync.siteGuild and ns.Sync.siteGuild() or false end
function UI.exportJsonName() return siteGuild() and "JSON（供網站匯入）" or "JSON（給程式讀）" end

local function rosterInfo()
    local s = ns.Roster.current()
    return string.format("%s｜公會：%s｜掃描：%s（本機）",
        exportFormat == "json" and UI.exportJsonName() or "TSV（供試算表使用）",
        str(s and s.guild), Export.timestampText(s))
end

local function refreshExport()
    if not exportWindow then return end
    local part = exportParts[exportPartIndex] or ""
    exportInfo:SetText(str((exportInfoFn or rosterInfo)()))
    partLabel:SetText(string.format("第 %d / %d 段（每段均需個別複製）", exportPartIndex, #exportParts))
    prevPart:SetEnabled(exportPartIndex > 1)
    nextPart:SetEnabled(exportPartIndex < #exportParts)
    exportEdit:SetText(part)
    exportEdit:SetHeight(math.max(400, math.ceil(#part / 70) * 18 + 60))
    exportWindow.scroll:SetVerticalScroll(0)
    exportEdit:SetFocus()
    exportEdit:HighlightText()
end

local function createExport()
    if exportWindow then return end
    local f = ns.popupWindow("GreenFangToolkit_ExportWindow", 920, 560)
    f:SetPoint("CENTER", 0, 10)
    ns.Widgets.draggable(f) -- GF-067-A: one drag for every window (on the screen, back in place when opened again, nothing saved)
    if f.TitleText then f.TitleText:SetText(UI.exportTitle()) end
    exportWindow = f
    exportInfo = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    exportInfo:SetPoint("TOPLEFT", 20, -37)
    exportInfo:SetWidth(870)
    exportInfo:SetJustifyH("LEFT")
    local instruction = f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
    instruction:SetPoint("TOPLEFT", 20, -58)
    instruction:SetWidth(870)
    instruction:SetJustifyH("LEFT")
    instruction:SetText(UI.exportInstruction())
    exportInstruction = instruction
    button(f, "全選內容", 120, 26, 20, -79, function()
        exportEdit:SetFocus()
        exportEdit:HighlightText()
    end)
    prevPart = button(f, "上一段", 99, 26, 148, -79, function()
        if exportPartIndex > 1 then exportPartIndex = exportPartIndex - 1; refreshExport() end
    end)
    nextPart = button(f, "下一段", 99, 26, 255, -79, function()
        if exportPartIndex < #exportParts then exportPartIndex = exportPartIndex + 1; refreshExport() end
    end)
    partLabel = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    partLabel:SetPoint("TOPLEFT", 374, -85)
    partLabel:SetWidth(480)
    partLabel:SetJustifyH("LEFT")
    local scroll = ns.createFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, -121)
    scroll:SetPoint("BOTTOMRIGHT", -37, 24)
    exportEdit = CreateFrame("EditBox", nil, scroll)
    exportEdit:SetMultiLine(true)
    exportEdit:SetAutoFocus(false)
    exportEdit:SetFontObject(ns.LABEL_FONT)
    exportEdit:SetWidth(836)
    exportEdit:SetHeight(405)
    exportEdit:SetTextInsets(4, 4, 4, 4)
    exportEdit:SetMaxLetters(0)
    exportEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
    scroll:SetScrollChild(exportEdit)
    f.scroll = scroll
    f:Hide()
end

UI.EXPORT_TITLE = "｜報告匯出" -- GF-026-A A2: after the theme's name (UI.exportTitle)
function UI.exportTitle() return ns.Themes.name() .. UI.EXPORT_TITLE end
UI.EXPORT_INSTRUCTION = "點「全選內容」，按 Ctrl+C 複製；JSON 每段都是有效 JSON，網站匯入時按 part 合併。"
UI.EXPORT_INSTRUCTION_PLAIN = "點「全選內容」，按 Ctrl+C 複製；JSON 每段都是有效 JSON，分成幾段時按 part 合併。" -- GF-059-A
function UI.exportInstruction() return siteGuild() and UI.EXPORT_INSTRUCTION or UI.EXPORT_INSTRUCTION_PLAIN end

-- GF-018-E: show parts in the export window. o = { parts, format, info
-- (string or function), title, instruction }; left out = the roster's words.
function UI.showExport(o)
    o = o or {}
    exportFormat = o.format == "json" and "json" or "tsv"
    exportParts = o.parts or {}
    exportPartIndex = 1
    local info = o.info
    exportInfoFn = type(info) == "function" and info or (info ~= nil and function() return info end) or nil
    createExport()
    if exportWindow.TitleText then exportWindow.TitleText:SetText(o.title or UI.exportTitle()) end
    exportInstruction:SetText(o.instruction or UI.exportInstruction())
    refreshExport()
    exportWindow:Show()
    return exportWindow
end
function UI.exportState() return { parts = exportParts, index = exportPartIndex, format = exportFormat } end

function UI.startExport(format)
    local unavailable = UI.unavailableText()
    if unavailable then ns.say(unavailable); return end
    local s = ns.Roster.current()
    if not s then ns.say("尚無名冊；先按「更新名冊」取得公會資料。"); return end
    local fmt = format == "json" and "json" or "tsv"
    UI.showExport({ format = fmt, parts = fmt == "json" and Export.jsonParts(s) or Export.tsvParts(s) })
end
