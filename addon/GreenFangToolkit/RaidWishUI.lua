-- RaidWishUI (GF-060-A; GF-054-A §3.1, §3.2): the 團本意願 window. Opened by
-- the roster page's button right of 龍火護符 (a guild-wide list belongs with
-- the roster) and by 我的團本意願 on the adventure page's 團本 view (it opens
-- on 我的設定). Top right: 團本管理者 (the guild master picks; others read it).
-- 我的設定: the raids, 我不去團本, the role from 職責定位, the hours of the
-- week (one set for every raid), 分享, 清除. 統計: each raid's count (and ！ N
-- not matching), a week of half hours (darker = more people; a hover tells
-- who), the hours most people can. 名單: everyone with a wish, the member's
-- own and the 團本管理者's side by side with their sources; 設定 / 清除 for a
-- 團本管理者; 搜尋, 只看在線, 只看沒裝工具箱, 只看不一致; 復原; 複製名單 (the
-- shown names in a selected box: Ctrl+C, no whispers in 1A). GF-060-A2: the
-- windows drag; ＋ 加人 picks from the whole roster; 清除 reads 移出.
-- Times are the server's (RaidWish.wallOf; 時間來源待探測確認).
-- GF-060-A4 (owner, 0.16.74: 「時間好複雜，好難用／太多按鈕」): the hours are
-- squares to click (one an hour, the same squares in 設定); the raids are
-- the game's icons; a row's 設定 / 移出 are in its menu (a click on the row);
-- the filters are one line (搜尋, 團本, 更多篩選). The look is Theme's.

local _, ns = ...
local str = ns.str

local UI = {}
ns.RaidWishUI = UI
local function RW() return ns.RaidWish end
local function Rk() return ns.RaidWish.Rank end

UI.WINDOW_NAME = "GreenFangToolkit_RaidWish"
UI.EDIT_NAME = "GreenFangToolkit_RaidWishEdit"
UI.COPY_NAME = "GreenFangToolkit_RaidWishCopy"
UI.PICK_NAME = "GreenFangToolkit_RaidWishPick"
-- GF-060-A2 / A3: the header (tabs, 團本管理者) then one page at a time
-- (Y below; every page uses window coordinates). 720 tall: 名單 shows 15 rows;
-- T.fit scales the window down on a small screen like every window.
UI.W, UI.H, UI.ROW_H, UI.ROWS = 960, 720, 28, 15
UI.BUTTON_TEXT = "團本意願"
UI.CELL_W, UI.CELL_H = 17, 22 -- 48 half hours x 17 = 816: the grid fills the width
UI.GRID_X = 60
UI.Y = { tabs = -40, rank = -40, rankNote = -74,
    list = -108, note = -142, -- 名單
    stat = -110, raids = -136, hours = -180, grid = -198, best = -360, goList = -400, -- 統計
    mine = -108, intro = -136, editor = -170 } -- 我的設定 (分享 under the editor's right column)
UI.GRID_Y = UI.Y.grid
UI.LIST_Y = -196
UI.PAGES = { { key = "list", text = "名單" }, { key = "stats", text = "統計" }, { key = "mine", text = "我的設定" } }
UI.PAGE_OK = { list = true, stats = true, mine = true }
UI.ALL_RAIDS = "全部團本"
UI.COL = { name = 8, role = 190, self = 250, mgr = 580 }
UI.INTRO = "點圖示選想去的團本，點格子選每週可以的時間（所有團本共用），改了馬上存。"
UI.MORE_FILTERS = "更多篩選"
UI.FILTERS = { { "online", "只看在線" }, { "notool", "只看沒裝工具箱" }, { "mismatch", "只看不一致" } }
UI.ROW_HINT = "按一下這一列：設定、移出"
UI.STAT_HINT = "每座幾人想去。按一下團本：格子和名單只看那一座（按「全部」回來）；按「到名單看」直接去名單頁看這些人。"
UI.ADD_TEXT = "＋ 加人"
UI.ADD_NOTE = "加人：從公會名冊選人（沒裝工具箱的也可以）。移出：只清管理者設定，本人的意願不動，可以復原。"
UI.ADD_NOTE_NO = "只有團本管理者可以加人、移出（會長在右上角選誰是團本管理者）。"
UI.SET_TIP = "幫這個人設定（管理者設定那一欄；本人的意願不動）"
UI.REMOVE_TIP = "移出：清掉管理者設定，本人的意願不動；可以按「復原」"
UI.REMOVE_NONE = "這個人沒有管理者設定；本人的意願只有本人能改"
UI.NO_ROSTER = "名冊還沒載入，先到公會名冊按「更新」。"
UI.NONE = "還沒有人設定團本意願。"
UI.MORE = "還有 %d 位，用滑鼠滾輪往下看"
UI.RESULT = { ["no-authority"] = "只有團本管理者可以設定別人", roster = "名冊還沒載入", ["not-found"] = "這個人不在名冊上",
    same = "沒有改變", none = "沒有可以復原的設定", bad = "無法設定", many = "時段太多（最多 14 段）", unknown = "還沒讀到角色資料" }
UI.ROLE_WORD = { t = "坦", h = "補", d = "輸出" }

local c = { rows = {}, raidBoxes = {}, raidButtons = {}, cells = {} }
UI.controls = c -- GF-064-A: tests look at the 分享給公會 line
UI.c = c
UI.opts = { query = "", online = false, notool = false, mismatch = false, raid = nil }

local function text(parent, font, x, y, w, wrap)
    local fs = ns.freeText(parent:CreateFontString(nil, "ARTWORK", font))
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(w); fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(wrap and true or false) end
    return fs
end
local function O() return ns.OrdersUI end
local function tip(owner, lines)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    for i, l in ipairs(lines) do
        if i == 1 then GameTooltip:AddLine(l, 1, 1, 1, true) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end
    end
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
-- GF-060-A2 (owner: 「團本介面無法拖曳」): drag by the window like the other
-- windows. GF-067-A: the one helper every window uses (ns.Widgets.draggable):
-- on the screen, back in place when opened again, nothing saved.
local function movable(f)
    return ns.Widgets.draggable(f)
end
UI.movable = movable

---------------------------------------------------------------------------
-- The roster page's button (LevelStats.buildRosterButtons places it)
---------------------------------------------------------------------------

function UI.buildRosterButton(page, x, y)
    c.open = O().textButton(page, UI.BUTTON_TEXT, function() UI.toggle() end)
    c.open:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", x, y)
    ns.UI.raidWishButton = c.open
    return c.open
end

---------------------------------------------------------------------------
-- GF-060-A4 (owner, 0.16.74: 「團本設定的時間好複雜，好難用／介面上太多按鈕」):
-- the hours are a week of squares: 星期一 - 日 across, the hours down, one
-- square an hour. A click turns a square on or off; holding the button and
-- moving paints the same way. Quick fills: 平日晚上, 週末下午, 週末晚上 (a
-- second press takes them off again), 全部清除 (asks first). 下午到半夜 by
-- default (12:00 - 隔天 02:00: the night's last hours stay under the evening
-- they belong to), 顯示全天 for the whole day.
-- What is saved is unchanged: RW's half-hour slots { d, s, l }, at most
-- RW.MAX_SLOTS after RW.normalize. An hour square is two half hours:
--   * old half-hour data (19:30 - 20:00) shows as half a square and is kept
--     as it is until that square is clicked; a click on a half square fills
--     the whole hour (it adds 30 minutes, it never drops any);
--   * more than RW.MAX_SLOTS runs: refused before saving (a quick fill as a
--     whole, a drag back to where it started), and the line says why;
--   * past midnight: the week is a ring (Saturday 23:00 - 隔天 01:00 is one run).
---------------------------------------------------------------------------

UI.EVENING = { from = 12, to = 26 } -- hours: 12:00 to 02:00 the next day
UI.FULL = { from = 0, to = 24 }
UI.DAY_ORDER = { 1, 2, 3, 4, 5, 6, 0 } -- 星期一 first (RW.WEEKDAY: 0 = 日)
UI.GRID = { labelW = 64, colW = 68, rowH = 28, rowHFull = 16, head = 22 }
UI.QUICK = {
    { key = "weeknight", text = "平日晚上", days = { 1, 2, 3, 4, 5 }, from = 20, to = 24, tip = "星期一到五 20:00～24:00" },
    { key = "weekendday", text = "週末下午", days = { 6, 0 }, from = 13, to = 18, tip = "星期六、日 13:00～18:00" },
    { key = "weekendnight", text = "週末晚上", days = { 6, 0 }, from = 20, to = 24, tip = "星期六、日 20:00～24:00" },
}
UI.GRID_NOTE = { many = "最多 %d 段（連在一起的格子算一段）：這次沒有存，先清掉一些再塗。",
    half = "有 %d 格只有半小時（舊的設定），照原樣保留；點一下會補滿那一小時。",
    hidden = "另外有 %d 小時在早上，按「顯示全天」看。" }
-- Raid icons: the game's own files only (a list per raid: the first the client
-- has). A raid with none of them (or a new raid) shows its short name instead.
-- Not checked in the WoW Forever client yet.
UI.RAID_ICON = {
    o = { "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
    h = { "Interface\\Icons\\Spell_Nature_ProtectionformNature", "Interface\\Icons\\Spell_Nature_Tranquility" },
    b = { "Interface\\Icons\\Ability_Racial_BearForm", "Interface\\Icons\\Spell_Nature_Sleep" },
}
UI.ICON = { size = 44, step = 58, rowH = 72 }

-- The half hours (0 - 335) under the square of day d at hour hr (hr 24, 25 =
-- 00, 01 of the next day).
function UI.halves(d, hr)
    local day = (d + math.floor(hr / 24)) % 7
    local k = day * RW().DAY + (hr % 24) * 2
    return k, k + 1
end
function UI.cellsOf(slots)
    return RW().cells(RW().normalize(slots or {}) or slots or {}) or {}
end
function UI.slotsOf(cells)
    local list = {}
    for k in pairs(cells) do list[#list + 1] = { d = math.floor(k / RW().DAY), s = k % RW().DAY, l = 1 } end
    return RW().normalize(list)
end

-- A raid's icon on a texture: true when one of the files worked.
local function raidIcon(tex, code)
    for _, file in ipairs(UI.RAID_ICON[code] or {}) do
        local G = ns.GameIcons
        if (not G or G.has(file)) and ns.Icons.set(tex, file) then
            if tex.SetTexCoord and G then tex:SetTexCoord(G.ICON_CROP[1], G.ICON_CROP[2], G.ICON_CROP[3], G.ICON_CROP[4]) end
            return true
        end
    end
    return false
end
UI.raidIcon = raidIcon

---------------------------------------------------------------------------
-- An editor: the raids (icons), (我不去團本), (職責), the hours (squares).
-- Used for 我的設定 (each change is saved at once) and in the 團本管理者's
-- 設定 popup (saved with 儲存). opts: noGo, roles, onChange, say.
---------------------------------------------------------------------------

local function buildEditor(parent, x, y, opts)
    local T = ns.Theme
    local G = UI.GRID
    local e = { boxes = {}, squares = {}, quick = {}, state = { raids = "", slots = {}, roles = "" }, cells = {}, full = false }
    -- The hours, left.
    e.timeLabel = T.sectionHeader(parent, "每週可以的時間（伺服器時間）", x, y, G.labelW + 7 * G.colW)
    e.dayHeads = {}
    for i, d in ipairs(UI.DAY_ORDER) do
        local fs = text(parent, ns.FIELD_FONT, x + G.labelW + (i - 1) * G.colW, y - 32, G.colW)
        fs:SetJustifyH("CENTER")
        fs:SetText("星期" .. RW().WEEKDAY[d])
        e.dayHeads[i] = fs
    end
    e.grid = CreateFrame("Frame", nil, parent)
    e.grid:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 54)
    e.grid:SetSize(G.labelW + 7 * G.colW, 24 * G.rowHFull)
    e.grid:SetScript("OnHide", function() e.endPaint() end)
    e.hourLabels = {}
    for row = 1, 24 do
        local fs = text(e.grid, ns.DISABLED_FONT, 0, 0, G.labelW - 6)
        e.hourLabels[row] = fs
        e.squares[row] = {}
        for i, d in ipairs(UI.DAY_ORDER) do
            local sq = CreateFrame("Button", nil, e.grid)
            sq.bg = sq:CreateTexture(nil, "BACKGROUND"); sq.bg:SetAllPoints()
            sq.top = sq:CreateTexture(nil, "ARTWORK")
            sq.top:SetPoint("TOPLEFT", sq, "TOPLEFT", 0, 0); sq.top:SetPoint("RIGHT", sq, "RIGHT", 0, 0)
            sq.bottom = sq:CreateTexture(nil, "ARTWORK")
            sq.bottom:SetPoint("BOTTOMLEFT", sq, "BOTTOMLEFT", 0, 0); sq.bottom:SetPoint("RIGHT", sq, "RIGHT", 0, 0)
            T.color(sq.bg, i % 2 == 1 and T.C.rowA or T.C.rowB)
            T.color(sq.top, T.C.selLine, 0.9); T.color(sq.bottom, T.C.selLine, 0.9)
            sq.d, sq.row = d, row
            if sq.RegisterForClicks then sq:RegisterForClicks("LeftButtonUp") end
            sq:SetScript("OnMouseDown", function(self) e.startPaint(self) end)
            sq:SetScript("OnMouseUp", function() e.endPaint() end)
            sq:SetScript("OnEnter", function(self)
                if e.paint then
                    local down = rawget(_G, "IsMouseButtonDown")
                    if type(down) == "function" and not down("LeftButton") then e.endPaint() else e.paintSquare(self) end
                end
                if not e.paint then UI.squareTip(e, self) end
            end)
            sq:SetScript("OnLeave", hideTip)
            e.squares[row][i] = sq
        end
    end
    e.note = text(parent, ns.DISABLED_FONT, x, y - 54 - 24 * G.rowHFull - 14, G.labelW + 7 * G.colW, true)
    -- The raids, the role, the quick fills: right.
    local rx = x + G.labelW + 7 * G.colW + 30
    local rw = 350
    e.raidLabel = T.sectionHeader(parent, "想去的團本（點圖示切換）", rx, y, rw)
    local per = math.max(1, math.floor((rw + UI.ICON.step - UI.ICON.size) / UI.ICON.step))
    local raids = RW().raids()
    for i, r in ipairs(raids) do
        local code = r.code
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(UI.ICON.size, UI.ICON.size)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", rx + ((i - 1) % per) * UI.ICON.step, y - 32 - math.floor((i - 1) / per) * UI.ICON.rowH)
        b.bg = T.fill(b, T.C.input)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3); b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
        b.hasIcon = raidIcon(b.icon, code)
        -- No icon: the short name in the square (the words stand in).
        b.word = ns.freeText(b:CreateFontString(nil, "OVERLAY", ns.LABEL_FONT))
        b.word:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.word:SetText(b.hasIcon and "" or (r.short or r.name))
        if b.hasIcon then b.word:Hide() else b.icon:Hide() end
        b.ring = T.border(b, T.C.selLine, "OVERLAY", 0, 2)
        b.name = text(parent, ns.DISABLED_FONT, 0, 0, UI.ICON.step)
        b.name:ClearAllPoints(); b.name:SetPoint("TOP", b, "BOTTOM", 0, -2)
        b.name:SetJustifyH("CENTER")
        b.name:SetText(r.short or r.name)
        b.code, b.raid = code, r
        function b.set(on)
            b.checked = on and true or false
            b.ring.show(b.checked)
            if b.icon.SetDesaturated then b.icon:SetDesaturated(not b.checked) end
            local a = b.checked and 1 or 0.35
            if b.icon.SetAlpha then b.icon:SetAlpha(a) end
            if b.word.SetAlpha then b.word:SetAlpha(a) end
            ns.setTextColor(b.name, b.checked and "white" or "disabled")
        end
        b:SetScript("OnClick", function() e.toggleRaid(code) end)
        b:SetScript("OnEnter", function(self)
            tip(self, { r.name, self.checked and "想去（點一下改成不去）" or "沒選（點一下改成想去）" })
        end)
        b:SetScript("OnLeave", hideTip)
        b.set(false)
        e.boxes[#e.boxes + 1] = b
    end
    local ny = y - 32 - math.max(1, math.ceil(#raids / per)) * UI.ICON.rowH
    if opts.noGo then
        e.noGo = ns.checkBox(parent, "我不去團本", rx, ny, function(on)
            e.state.noGo = on or nil
            e.changed()
        end)
        ny = ny - 36
    end
    e.roleLabel = text(parent, ns.FIELD_FONT, rx, ny - 6, 50)
    e.roleLabel:SetText("職責")
    if opts.roles then
        -- The manager's form: main role (or none) for people without 職責定位.
        e.role = ns.choiceButton(parent, 140, rx + 50, ny, function()
            return { { value = "", text = "不指定" }, { value = "t", text = "坦" }, { value = "h", text = "補" }, { value = "d", text = "輸出" } }
        end, function(v) e.state.roles = v or ""; e.changed() end, "不指定")
    else
        e.roleText = text(parent, ns.LABEL_FONT, rx + 50, ny - 6, rw - 50, true)
    end
    local qy = ny - 64
    e.quickLabel = T.sectionHeader(parent, "快速填時段", rx, qy, rw)
    local bw = math.floor((rw - 10) / 2)
    local spots = {}
    for i, q in ipairs(UI.QUICK) do
        local b = O().textButton(parent, q.text, function() e.pressQuick(q) end, bw)
        spots[i] = b
        b.q = q
        b:SetScript("OnEnter", function(self) tip(self, { q.text, q.tip .. "（再按一次拿掉）" }) end)
        b:SetScript("OnLeave", hideTip)
        e.quick[#e.quick + 1] = b
    end
    e.clear = O().textButton(parent, "全部清除", function() e.pressClear() end, bw)
    e.clear:SetScript("OnEnter", function(self) tip(self, { "全部清除", "清掉所有時段（包括沒顯示的），會先問你" }) end)
    e.clear:SetScript("OnLeave", hideTip)
    spots[#spots + 1] = e.clear
    for i, b in ipairs(spots) do
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", rx + ((i - 1) % 2) * (bw + 10), qy - 32 - math.floor((i - 1) / 2) * 36)
    end
    e.fullButton = O().textButton(parent, "顯示全天", function() e.setFull(not e.full) end, bw)
    e.fullButton:SetPoint("TOPLEFT", parent, "TOPLEFT", rx, qy - 32 - 2 * 36)
    e.count = text(parent, ns.DISABLED_FONT, rx + bw + 10, qy - 32 - 2 * 36 - 6, bw)
    e.bottomY = qy - 32 - 3 * 36 -- under the right column (mine: 分享)
    e.rightX = rx

    -- The squares shown: 下午到半夜 or the whole day.
    function e.range() return e.full and UI.FULL or UI.EVENING end
    function e.layout()
        local r = e.range()
        local n = r.to - r.from
        local h = e.full and G.rowHFull or G.rowH
        for row = 1, 24 do
            local hr = r.from + row - 1
            local lab = e.hourLabels[row]
            if row <= n then
                lab:ClearAllPoints(); lab:SetPoint("TOPLEFT", e.grid, "TOPLEFT", 0, -(row - 1) * h - (h - 14) / 2)
                lab:SetText(hr >= 24 and string.format("隔天%02d", hr - 24) or string.format("%02d:00", hr))
                lab:Show()
            else
                lab:Hide()
            end
            for i, sq in ipairs(e.squares[row]) do
                if row <= n then
                    sq:ClearAllPoints()
                    sq:SetPoint("TOPLEFT", e.grid, "TOPLEFT", G.labelW + (i - 1) * G.colW, -(row - 1) * h)
                    sq:SetSize(G.colW - 2, h - 2)
                    sq.top:SetHeight((h - 2) / 2); sq.bottom:SetHeight((h - 2) / 2)
                    sq.hr = hr
                    sq:Show()
                else
                    sq.hr = nil
                    sq:Hide()
                end
            end
        end
        e.fullButton:SetText(e.full and "只看下午到半夜" or "顯示全天")
    end
    function e.setFull(on)
        e.full = on and true or false
        e.layout()
        e.draw()
    end
    -- Hours outside 下午到半夜 (02:00 - 12:00) with something set.
    function e.hiddenHours()
        local n = 0
        for d = 0, 6 do
            for hr = 2, 11 do
                local a, b = UI.halves(d, hr)
                if e.cells[a] or e.cells[b] then n = n + 1 end
            end
        end
        return n
    end

    function e.set(st)
        e.state = { raids = st.raids or "", slots = st.slots or {}, noGo = st.noGo, roles = st.roles or "" }
        e.cells = UI.cellsOf(e.state.slots)
        e.paint, e.warn = nil, nil
        e.full = e.hiddenHours() > 0 -- something in the morning: open on the whole day
        e.layout()
        e.draw()
    end
    function e.toggleRaid(code)
        local set = e.state.raids:gsub(code, "")
        local on = not (not e.state.noGo and e.state.raids:find(code, 1, true))
        if on then set = set .. code end
        e.state.raids = RW().sortRaids(set)
        if on then e.state.noGo = nil end
        e.changed()
    end
    -- Try new cells: saved (true) or refused with the line why (false).
    function e.try(cells)
        local slots = UI.slotsOf(cells)
        if not slots then
            e.warn = string.format(UI.GRID_NOTE.many, RW().MAX_SLOTS)
            e.say("many")
            return false
        end
        e.cells, e.state.slots, e.warn = cells, slots, nil
        return true
    end
    local function copyCells()
        local out = {}
        for k in pairs(e.cells) do out[k] = true end
        return out
    end
    function e.squareOn(sq)
        local a, b = UI.halves(sq.d, sq.hr)
        return e.cells[a] and e.cells[b], (e.cells[a] or e.cells[b]) and not (e.cells[a] and e.cells[b])
    end
    -- A click or the start of a drag: the first square decides on or off.
    function e.startPaint(sq)
        if not sq.hr then return end
        local full = e.squareOn(sq)
        e.paint = { on = not full, before = copyCells(), slotsBefore = e.state.slots, done = {} }
        e.paintSquare(sq)
        if e.paint then e.grid:SetScript("OnUpdate", function() e.paintTick() end) end
    end
    -- While the button is held: the square under the cursor (in case the client
    -- sends no OnEnter while a button is down), and the end when it is let go.
    function e.paintTick()
        if not e.paint then e.grid:SetScript("OnUpdate", nil); return end
        local down = rawget(_G, "IsMouseButtonDown")
        if type(down) == "function" and not down("LeftButton") then e.endPaint(); return end
        local over = rawget(_G, "MouseIsOver")
        if type(over) ~= "function" then return end
        for row = 1, 24 do
            for _, s in ipairs(e.squares[row]) do
                if s.hr and e.paint and over(s) then e.paintSquare(s) end
            end
        end
    end
    function e.paintSquare(sq)
        local p = e.paint
        if not (p and sq.hr) then return end
        local id = sq.d * 100 + sq.hr
        if p.done[id] then return end
        p.done[id] = true
        local cells = copyCells()
        local a, b = UI.halves(sq.d, sq.hr)
        cells[a], cells[b] = p.on or nil, p.on or nil
        if not e.try(cells) then
            -- Too many runs: the whole drag goes back (nothing half saved).
            e.cells, e.state.slots = p.before, p.slotsBefore
            e.paint = nil
            e.draw()
            return
        end
        p.dirty = true
        e.draw()
    end
    function e.endPaint()
        local p = e.paint
        e.paint = nil
        e.grid:SetScript("OnUpdate", nil)
        if p and p.dirty then e.changed() end
    end
    -- One square by hand (tests, and the same as a click).
    function e.clickSquare(sq)
        e.startPaint(sq)
        e.endPaint()
    end
    function e.pressQuick(q)
        local cells = copyCells()
        local all = true
        for _, d in ipairs(q.days) do
            for hr = q.from, q.to - 1 do
                local a, b = UI.halves(d, hr)
                if not (cells[a] and cells[b]) then all = false end
            end
        end
        for _, d in ipairs(q.days) do
            for hr = q.from, q.to - 1 do
                local a, b = UI.halves(d, hr)
                cells[a], cells[b] = (not all) or nil, (not all) or nil
            end
        end
        if e.try(cells) then e.changed() else e.draw() end
    end
    function e.pressClear()
        if not next(e.cells) then return end
        ns.Widgets.confirm("清掉全部的時段（包括沒顯示的）？", function()
            e.cells, e.state.slots, e.warn = {}, {}, nil
            e.changed()
        end)
    end

    function e.draw()
        for _, b in ipairs(e.boxes) do b.set(not e.state.noGo and e.state.raids:find(b.code, 1, true) ~= nil) end
        if e.noGo then e.noGo.set(e.state.noGo) end
        if e.role then e.role.value = e.state.roles:sub(1, 1); e.role.refreshText() end
        local halfN = 0
        for row = 1, 24 do
            for _, sq in ipairs(e.squares[row]) do
                if sq.hr then
                    local a, b = UI.halves(sq.d, sq.hr)
                    if e.cells[a] then sq.top:Show() else sq.top:Hide() end
                    if e.cells[b] then sq.bottom:Show() else sq.bottom:Hide() end
                    if (e.cells[a] or e.cells[b]) and not (e.cells[a] and e.cells[b]) then halfN = halfN + 1 end
                end
            end
        end
        local lines = {}
        if e.warn then lines[#lines + 1] = e.warn end
        if halfN > 0 then lines[#lines + 1] = string.format(UI.GRID_NOTE.half, halfN) end
        local hidden = not e.full and e.hiddenHours() or 0
        if hidden > 0 then lines[#lines + 1] = string.format(UI.GRID_NOTE.hidden, hidden) end
        e.note:SetText(table.concat(lines, "\n"))
        ns.setTextColor(e.note, e.warn and "warn" or "disabled")
        e.count:SetText(string.format("%d 段（最多 %d 段）", #e.state.slots, RW().MAX_SLOTS))
        e.clear:SetEnabled(next(e.cells) ~= nil)
    end
    function e.changed()
        e.draw()
        if opts.onChange then opts.onChange(e.state) end
    end
    function e.say(r) if opts.say then opts.say(r) end end
    e.layout()
    return e
end
UI.buildEditor = buildEditor

-- A square's tooltip: the day and hour, on / half / off.
function UI.squareTip(e, sq)
    if not sq.hr then return nil end
    local hr = sq.hr % 24
    local day = (sq.d + math.floor(sq.hr / 24)) % 7
    local head = "星期" .. RW().WEEKDAY[sq.d] .. (sq.hr >= 24 and ("（隔天星期" .. RW().WEEKDAY[day] .. "）") or "")
        .. string.format(" %02d:00～%02d:00", hr, (hr + 1) % 24 == 0 and 24 or hr + 1)
    local a, b = UI.halves(sq.d, sq.hr)
    local line
    if e.cells[a] and e.cells[b] then line = "可以（點一下拿掉）"
    elseif e.cells[a] then line = string.format("只有 %02d:00～%02d:30（點一下補滿這一小時）", hr, hr)
    elseif e.cells[b] then line = string.format("只有 %02d:30～%02d:00（點一下補滿這一小時）", hr, (hr + 1) % 24 == 0 and 24 or hr + 1)
    else line = "不行（點一下改成可以；按住拖過可以連塗）" end
    local lines = { head, line }
    tip(sq, lines)
    return lines
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function say(r, done)
    if not c.result then return end
    c.result:SetText(r == "ok" and (done or "已儲存") or UI.RESULT[r] or tostring(r))
end
UI.say = say

-- The rank choice (團本管理者), top right (龍火護符's 誰可以標記別人 is in the roster menu since GF-061-A).
local function buildRank(f)
    local x, y = 470, UI.Y.rank
    c.rankLabel = text(f, ns.FIELD_FONT, x, y - 6, 100)
    c.rankLabel:SetText(Rk().LABEL)
    c.rankChoice = ns.choiceButton(f, 190, x + 100, y, Rk().options, function(v)
        local r = Rk().choose(v)
        if c.result then c.result:SetText(Rk().RESULT[r] or tostring(r)) end
        UI.draw()
    end, Rk().ATTUNE_TEXT, function(v)
        local s = Rk().rule().setting
        if s and s.rank == v then return Rk().textFor(s) end
        return nil
    end)
    c.rankLine = text(f, ns.LABEL_FONT, x + 100, y - 6, 370)
    -- GF-060-A2: 目前包含 N 個角色 under the choice, not crowded beside it.
    c.rankNote = text(f, ns.DISABLED_FONT, x + 100, UI.Y.rankNote, 370, true)
end
local function drawRank()
    local r = Rk().rule()
    local s = r.setting
    if ns.Bank.canManage() then
        c.rankChoice.value = s and s.rank or "="
        c.rankChoice.refreshText()
        c.rankChoice:Show(); c.rankLine:Hide()
    else
        c.rankChoice:Hide()
        local t = Rk().textFor(s)
        if r.state == "moved" or r.state == "missing" then t = t .. "（階級變了）" end
        c.rankLine:SetText(t); c.rankLine:Show()
    end
    if ns.Bank.canManage() and (r.state == "moved" or r.state == "missing") then
        c.rankNote:SetText(Rk().CHANGED); ns.setTextColor(c.rankNote, "warn")
    else
        c.rankNote:SetText(string.format("目前包含 %d 個角色", Rk().count())); ns.setTextColor(c.rankNote, "disabled")
    end
end

-- GF-060-A4: the brass of Theme (the chosen-row line), deeper = more people.
local function cellColor(tex, n, max, mine)
    if not tex.SetColorTexture then return end
    local C = ns.Theme.C
    if n <= 0 then tex:SetColorTexture(C.rowB[1], C.rowB[2], C.rowB[3], 0.9)
    else tex:SetColorTexture(C.selLine[1], C.selLine[2], C.selLine[3], 0.25 + 0.75 * (n / math.max(1, max))) end
end

-- GF-060-A3 (owner, 0.16.72: 「要有分頁，因為名單的數量可能會很多」): three
-- pages under one header. The header (every page): the tabs on the left, the
-- 團本管理者 choice on the right (it decides who may press 加人 / 設定 / 移出
-- on 名單, and a member reads who it is from any page). Each page is a frame
-- the size of the window, so its controls keep window coordinates (UI.Y.*).
local function newPage(f, key)
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    p:SetSize(UI.W, UI.H)
    p.key = key
    c.pages[key] = p
    return p
end

local function buildList(f, X, Y)
    local p = newPage(f, "list")
    -- GF-060-A4: one line of filters: 搜尋, 團本, 更多篩選 (the three 只看 in its menu).
    local sl = text(p, ns.FIELD_FONT, X, Y.list - 6, 50)
    sl:SetText("搜尋")
    c.listHead = sl
    c.search = ns.Theme.editBox(p)
    c.search:SetSize(170, ns.BUTTON_H)
    c.search:SetPoint("TOPLEFT", p, "TOPLEFT", X + 50, Y.list)
    c.search:SetAutoFocus(false)
    if c.search.SetMaxLetters then c.search:SetMaxLetters(24) end
    c.search:SetScript("OnTextChanged", function(self) UI.opts.query = str(self:GetText()); c.offset = 0; UI.draw() end)
    c.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- GF-060-A3: the raid filter on this page too (the same one 統計's buttons set).
    local rl = text(p, ns.FIELD_FONT, X + 240, Y.list - 6, 50)
    rl:SetText("團本")
    c.listRaidLabel = rl
    c.listRaid = ns.choiceButton(p, 200, X + 290, Y.list, function()
        local out = { { value = nil, text = UI.ALL_RAIDS } }
        for _, r in ipairs(RW().raids()) do out[#out + 1] = { value = r.code, text = r.name } end
        return out
    end, function(v) UI.setRaid(v) end, UI.ALL_RAIDS)
    c.moreFilters = O().textButton(p, UI.MORE_FILTERS .. "（3）", function(self) UI.filterMenu(self) end, 150)
    c.moreFilters:SetPoint("TOPLEFT", p, "TOPLEFT", X + 500, Y.list)
    c.moreFilters:SetScript("OnEnter", function(self) tip(self, { UI.MORE_FILTERS, "只看在線、只看沒裝工具箱、只看不一致" }) end)
    c.moreFilters:SetScript("OnLeave", hideTip)
    -- ＋ 加人 (GF-060-A2): pick anyone from the guild roster; grey for a member.
    c.add = O().textButton(p, UI.ADD_TEXT, function() UI.openPick() end, 100)
    c.add:SetPoint("TOPRIGHT", p, "TOPRIGHT", -20, Y.list)
    c.add:SetScript("OnEnter", function(self)
        tip(self, Rk().isManager() and { "加人", "從公會名冊選一個人，幫他設定團本意願（管理者設定）" } or { "加人", UI.ADD_NOTE_NO })
    end)
    c.add:SetScript("OnLeave", hideTip)
    c.addNote = text(p, ns.DISABLED_FONT, X, Y.note - 6, UI.W - 2 * X)
    -- The column heads on Theme's header bar (as 公會名冊).
    local W = ns.Widgets
    local rowW = UI.W - 40 - W.SCROLL_W - W.SCROLL_GAP
    c.headBar = CreateFrame("Frame", nil, p)
    c.headBar:SetPoint("TOPLEFT", p, "TOPLEFT", X, UI.LIST_Y + 26)
    c.headBar:SetSize(rowW, 24)
    ns.Theme.headerBar(c.headBar)
    c.heads = {}
    local HEAD = { { "會友", UI.COL.name, 170 }, { "職責", UI.COL.role, 60 }, { "本人意願", UI.COL.self, 320 },
        { "管理者設定", UI.COL.mgr, rowW - UI.COL.mgr - 8 } }
    for i, h in ipairs(HEAD) do
        c.heads[i] = text(p, ns.FIELD_FONT, X + h[2], UI.LIST_Y + 22, h[3])
        c.heads[i]:SetText(h[1])
    end
    c.offset = 0
    for i = 1, UI.ROWS do
        -- GF-060-A4: 設定 / 移出 in the row's menu (a click, left or right).
        local r = CreateFrame("Button", nil, p)
        r:SetSize(rowW, UI.ROW_H)
        r:SetPoint("TOPLEFT", p, "TOPLEFT", X, UI.LIST_Y - (i - 1) * UI.ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        ns.stripe(r.bg, i)
        local function col(cx, w)
            local fs = text(r, ns.LABEL_FONT, cx, 0, w)
            fs:ClearAllPoints(); fs:SetPoint("LEFT", r, "LEFT", cx, 0)
            return fs
        end
        r.name = col(UI.COL.name, UI.COL.role - UI.COL.name - 8)
        r.role = col(UI.COL.role, UI.COL.self - UI.COL.role - 8)
        r.self = col(UI.COL.self, UI.COL.mgr - UI.COL.self - 8)
        r.mgr = col(UI.COL.mgr, rowW - UI.COL.mgr - 8)
        if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        r:SetScript("OnClick", function(self) UI.rowMenu(self) end)
        r:SetScript("OnEnter", function(self) UI.rowTip(self) end)
        r:SetScript("OnLeave", hideTip)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, delta) UI.scroll(delta) end)
        if ns.menuHover then ns.menuHover(r) end -- the menus' hover light (hooked after the scripts)
        c.rows[i] = r
    end
    c.bar = W.scrollBar(p, UI.ROWS * UI.ROW_H, function(o) c.offset = o; UI.drawRows() end)
    c.bar:SetPoint("TOPLEFT", p, "TOPLEFT", X + rowW + W.SCROLL_GAP, UI.LIST_Y)
    c.more = text(p, ns.DISABLED_FONT, X, UI.LIST_Y - UI.ROWS * UI.ROW_H - 4, UI.W - 40)
    c.none = text(p, ns.LABEL_FONT, X, UI.LIST_Y - 10, UI.W - 40)
    c.undo = O().textButton(p, "復原", function() UI.pressUndo() end, 80)
    c.undo:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", X, 12)
    c.copy = O().textButton(p, "複製名單", function() UI.openCopy() end, 110)
    c.copy:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", X + 90, 12)
end

-- 更多篩選: the three 只看 (each says 開 / 關; a pick turns it over), 全部關掉.
function UI.filterOn()
    local n = 0
    for _, k in ipairs(UI.FILTERS) do if UI.opts[k[1]] then n = n + 1 end end
    return n
end
function UI.setFilter(key, on)
    UI.opts[key] = on and true or false
    c.offset = 0
    UI.draw()
end
function UI.filterMenu(owner)
    local items = { { text = UI.MORE_FILTERS, header = true } }
    for _, k in ipairs(UI.FILTERS) do
        local key = k[1]
        items[#items + 1] = { key = key, text = k[2] .. "：" .. (UI.opts[key] and "開" or "關"),
            fn = function() UI.setFilter(key, not UI.opts[key]) end }
    end
    if UI.filterOn() > 0 then
        items[#items + 1] = { key = "off", text = "全部關掉", fn = function()
            for _, k in ipairs(UI.FILTERS) do UI.opts[k[1]] = false end
            c.offset = 0; UI.draw()
        end }
    end
    ns.showMenu(owner, items)
    return items
end

-- A row's menu: 設定 / 移出 for a 團本管理者; for anyone else the same lines
-- grey, saying why. My own row: go to 我的設定.
function UI.rowMenu(r)
    local e = r and r.entry
    if not e then return nil end
    local name = RW().nameOf(e.a)
    if name == "?" then name = ns.shortName(e.m.name) end
    local items = { { text = name, header = true } }
    if e.a == ns.Share.selfAuthor() then
        items[#items + 1] = { key = "mine", text = "這是你：到「我的設定」改", fn = function() UI.showPage("mine") end }
    elseif not Rk().isManager() then
        items[#items + 1] = { key = "set", text = "設定（只有團本管理者可以）", disabled = true }
        items[#items + 1] = { key = "remove", text = "移出（只有團本管理者可以）", disabled = true }
        items[#items + 1] = { key = "why", text = "會長在右上角選誰是團本管理者", disabled = true }
    else
        items[#items + 1] = { key = "set", text = "設定（管理者設定；本人的意願不動）", fn = function() UI.openEdit(e.a) end }
        if e.L.mgr then
            items[#items + 1] = { key = "remove", text = "移出（清掉管理者設定，可以復原）", fn = function() UI.pressClear(e.a) end }
        else
            items[#items + 1] = { key = "remove", text = "移出（沒有管理者設定可以清）", disabled = true }
        end
    end
    ns.showMenu(r, items)
    return items
end

local function buildStats(f, X, Y)
    local p = newPage(f, "stats")
    c.statHead = text(p, ns.DISABLED_FONT, X, Y.stat, UI.W - 40)
    c.statHead:SetText(UI.STAT_HINT)
    c.statHint = c.statHead
    c.allRaids = O().textButton(p, "全部", function() UI.pickRaid(nil) end, 70)
    c.allRaids:SetPoint("TOPLEFT", p, "TOPLEFT", X, Y.raids)
    c.allRaids:SetScript("OnEnter", function(self) tip(self, { "全部團本", "名單列出所有人，格子顯示第一座" }) end)
    c.allRaids:SetScript("OnLeave", hideTip)
    local bx = X + 70 + 8
    for _, r in ipairs(RW().raids()) do
        local b = O().textButton(p, r.name .. " 999 人 ！99", function() UI.pickRaid(r.code) end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", bx, Y.raids)
        b.code = r.code
        b:SetScript("OnEnter", function(self) UI.raidTip(self) end)
        b:SetScript("OnLeave", hideTip)
        c.raidButtons[#c.raidButtons + 1] = b
        bx = bx + b.gfWidth + 8
    end
    c.hours = {}
    for h = 0, 24, 3 do
        local fs = text(p, ns.DISABLED_FONT, X + UI.GRID_X + h * 2 * UI.CELL_W - 20, Y.hours, 40)
        fs:SetJustifyH("CENTER")
        fs:SetText(tostring(h))
        c.hours[#c.hours + 1] = fs
    end
    c.days = {}
    for d = 0, 6 do
        local fs = text(p, ns.LABEL_FONT, X, UI.GRID_Y - d * UI.CELL_H - 3, 50)
        fs:SetText(RW().WEEKDAY[d])
        c.days[d] = fs
        for h = 0, RW().DAY - 1 do
            local k = d * RW().DAY + h
            local cell = CreateFrame("Frame", nil, p)
            cell:SetSize(UI.CELL_W - 1, UI.CELL_H - 1)
            cell:SetPoint("TOPLEFT", p, "TOPLEFT", X + UI.GRID_X + h * UI.CELL_W, UI.GRID_Y - d * UI.CELL_H)
            cell.tex = cell:CreateTexture(nil, "ARTWORK"); cell.tex:SetAllPoints()
            cell.k = k
            cell:EnableMouse(true)
            cell:SetScript("OnEnter", function(self) UI.cellTip(self) end)
            cell:SetScript("OnLeave", hideTip)
            c.cells[k] = cell
        end
    end
    c.best = text(p, ns.LABEL_FONT, X, Y.best, UI.W - 40, true)
    -- GF-060-A3: one click to 名單 with the same raid chosen.
    c.goList = O().textButton(p, "到名單看全部的人", function() UI.goList() end, 300)
    c.goList:SetPoint("TOPLEFT", p, "TOPLEFT", X, Y.goList)
    c.raidFilter = text(p, ns.DISABLED_FONT, X + 320, Y.goList - 6, UI.W - X - 340)
end

local function buildMine(f, X, Y)
    local p = newPage(f, "mine")
    c.mineHead = text(p, ns.TITLE_FONT, X, Y.mine, 300)
    c.mineHead:SetText("我的設定")
    c.intro = text(p, ns.DISABLED_FONT, X, Y.intro, UI.W - 40, true)
    if c.intro.SetSpacing then c.intro:SetSpacing(3) end
    c.editor = buildEditor(p, X, Y.editor, { noGo = true,
        onChange = function(st) say(RW().setMine(st)); UI.draw() end, say = say })
    -- GF-064-A (D-038 ③): 分享給公會 is on 職工檔案 → 個人設定 (the same
    -- RaidWish.setShare); here its state and 「個人設定」. 清除我的設定 clears the wish itself: it stays.
    -- GF-060-A4: under the editor's right column.
    local rx, by = c.editor.rightX, c.editor.bottomY
    c.clear = O().textButton(p, "清除我的設定", function() say(RW().clearMine(), "已清除"); UI.draw() end, 170)
    c.clear:SetPoint("TOPLEFT", p, "TOPLEFT", rx, by - 40)
    if ns.SettingsUI then
        c.share = ns.SettingsUI.hint(p, function() return ns.SettingsUI.stateText("分享給公會", RW().sharing()) end, "share", f)
        c.share.text:SetPoint("TOPLEFT", p, "TOPLEFT", rx, by - 6)
        c.share.button:SetPoint("LEFT", c.clear, "RIGHT", 10, 0)
    end
end

local function build()
    local f = ns.popupWindow(UI.WINDOW_NAME, UI.W, UI.H)
    f:SetPoint("CENTER", 0, 10)
    movable(f)
    ns.exclusivePopup(f)
    if f.TitleText then f.TitleText:SetText(UI.BUTTON_TEXT) end
    local X, Y = 20, UI.Y
    c.pages = {}
    c.tabs = ns.Widgets.subTabs(f, UI.PAGES, X, Y.tabs, function(key) UI.showPage(key) end)
    buildRank(f)
    buildList(f, X, Y)
    buildStats(f, X, Y)
    buildMine(f, X, Y)
    c.result = text(f, ns.LABEL_FONT, X + 220, 0, 520)
    c.result:ClearAllPoints(); c.result:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X + 220, 18)
    c.close = O().textButton(f, "關閉", function() f:Hide() end, 96)
    c.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 12)
    f:Hide()
    c.win = f
    return f
end
function UI.window() return c.win end

-- GF-060-A3: which page opens. UI.open(page) with page = "list" / "stats" /
-- "mine" opens that one (我的團本意願 asks for "mine"); else the page I was
-- on this login; else 我的設定 for someone who never filled anything, 名單 for
-- the rest. UI.page lives for this login only (nothing saved).
UI.page = nil
function UI.filledMine()
    local m = RW().mine()
    return m.raids ~= "" or #m.slots > 0 or m.noGo == true
end
function UI.startPage(want)
    if want and UI.PAGE_OK[want] then return want end
    if UI.page and UI.PAGE_OK[UI.page] then return UI.page end
    return UI.filledMine() and "list" or "mine"
end
function UI.showPage(key)
    if not UI.PAGE_OK[key] then key = "list" end
    UI.page = key
    if not c.win then return key end
    for k, p in pairs(c.pages) do if k == key then p:Show() else p:Hide() end end
    c.tabs.select(key)
    UI.draw()
    return key
end
function UI.open(page)
    local f = c.win or build()
    f:Show()
    c.editor.set(RW().mine())
    UI.showPage(UI.startPage(page))
    return f
end
function UI.openMine() return UI.open("mine") end
function UI.toggle()
    if c.win and c.win:IsShown() then c.win:Hide(); return nil end
    return UI.open()
end
function UI.goList()
    c.offset = 0
    return UI.showPage("list")
end

function UI.pickRaid(code)
    UI.opts.raid = UI.opts.raid ~= code and code or nil
    c.offset = 0
    UI.draw()
end
-- The 名單 page's choice: no toggling (picking it again keeps it).
function UI.setRaid(code)
    UI.opts.raid = code
    c.offset = 0
    UI.draw()
end
function UI.scroll(delta)
    c.offset = (c.offset or 0) - (tonumber(delta) or 0)
    UI.drawRows()
end

-- The raid shown in the grid: the picked one, else the first.
function UI.gridRaid(d)
    d = d or RW().data()
    return (UI.opts.raid and d.byCode[UI.opts.raid]) or d.raids[1]
end

local function names(list, max)
    local out = {}
    for i, r in ipairs(list) do
        if i > (max or 12) then out[#out + 1] = string.format("等，共 %d 人", #list); break end
        out[#out + 1] = RW().nameOf(r.a)
    end
    return table.concat(out, "、")
end

function UI.cellTip(cell)
    local x = UI.gridRaid()
    if not x then return end
    local k = cell.k
    local d, h = math.floor(k / RW().DAY), k % RW().DAY
    local rc = x.roleCells[k]
    local who = {}
    local inCell = RW().cells -- people whose counted wish covers this half hour
    for _, r in ipairs(x.people) do
        local cs = inCell(r.L.effective.slots)
        if cs and cs[k] then who[#who + 1] = r end
    end
    local lines = { string.format("%s 星期%s %s：%d 人（坦 %d 補 %d 輸出 %d%s）", x.raid.name, RW().WEEKDAY[d], RW().halfText(h),
        x.cells[k], rc.t, rc.h, rc.d, rc["?"] > 0 and ("、沒填職責 " .. rc["?"]) or "") }
    if #who > 0 then lines[#lines + 1] = names(who) end
    tip(cell, lines)
    return lines
end
function UI.raidTip(b)
    local x = RW().data().byCode[b.code]
    if not x then return end
    local lines = { string.format("%s：%d 人想去（算本人的意願；本人沒填才算管理者的設定）", x.raid.name, x.n) }
    if x.mismatch > 0 then lines[#lines + 1] = string.format("！ %d 人本人意願和管理者設定不一致：%s", x.mismatch, names(x.mismatchPeople)) end
    lines[#lines + 1] = "按一下：名單只看這座、格子顯示這座；再按一下回到全部"
    tip(b, lines)
    return lines
end
function UI.rowTip(r)
    local e = r.entry
    if not e then return end
    local L = e.L
    local lines = { RW().nameOf(e.a) }
    if L.self then lines[#lines + 1] = "本人：" .. RW().wishText(L.self) .. (L.self.t and ("（" .. UI.when(L.self.t) .. "）") or "") end
    if L.mgr then lines[#lines + 1] = "管理者 " .. RW().nameOf(L.mgr.by) .. "：" .. RW().wishText(L.mgr) .. "（" .. UI.when(L.mgr.t) .. "）" end
    if L.mismatch then lines[#lines + 1] = "！ 本人意願和管理者設定不一致（統計算本人的）" end
    if e.alt then lines[#lines + 1] = "跟 " .. RW().nameOf(e.alt.a) .. " 是同一人（主分身），只算一次" end
    if e.stale then lines[#lines + 1] = string.format("%d 天以上沒上線：不算進人數", RW().STALE_DAYS) end
    if L.selfState == "notool" then lines[#lines + 1] = "沒裝工具箱" end
    lines[#lines + 1] = e.a == ns.Share.selfAuthor() and "按一下：到「我的設定」改" or UI.ROW_HINT
    tip(r, lines)
    return lines
end
function UI.when(t)
    if type(t) ~= "number" or not date then return "" end
    local ok, s = pcall(date, "%m-%d %H:%M", t)
    return ok and s or ""
end

function UI.drawRows()
    local list = c.list or {}
    c.offset = math.max(0, math.min(c.offset or 0, #list - UI.ROWS))
    for i, r in ipairs(c.rows) do
        local e = list[c.offset + i]
        r.entry = e
        if e then
            local name = RW().nameOf(e.a)
            if name == "?" then name = ns.shortName(e.m.name) end
            if e.alt then name = name .. "（分身）" end
            r.name:SetText(name)
            ns.setTextColor(r.name, e.stale and "disabled" or (e.m.online and "white" or "disabled"))
            r.role:SetText(UI.ROLE_WORD[e.role] or "")
            r.self:SetText(RW().selfText(e.L) .. (e.L.mismatch and " ！" or ""))
            ns.setTextColor(r.self, e.L.self and "white" or "disabled")
            r.mgr:SetText(RW().mgrText(e.L) .. (e.L.mismatch and "（不一致）" or ""))
            ns.setTextColor(r.mgr, e.L.mgr and (e.L.mismatch and "warn" or "white") or "disabled")
            r:Show()
        else
            r:Hide()
        end
    end
    local rest = #list - c.offset - UI.ROWS
    c.more:SetText(rest > 0 and string.format(UI.MORE, rest) or "")
    c.bar.sync(c.offset, #list, UI.ROWS)
end

UI.lastView = nil -- tests
function UI.draw()
    local f = c.win
    if not (f and f:IsShown()) then return end
    c.intro:SetText(UI.INTRO)
    drawRank()
    -- 我的設定
    local P = ns.Profile
    local p = P and P.roles and P.roles(ns.selfGUID and ns.selfGUID())
    local rt = "還沒設定（到「職責定位」設定）"
    if p and p.main then
        local can = {}
        for _, r in ipairs({ "t", "h", "d" }) do if r ~= p.main and p.can[r] then can[#can + 1] = UI.ROLE_WORD[r] end end
        rt = UI.ROLE_WORD[p.main] .. (#can > 0 and ("（可支援：" .. table.concat(can, "、") .. "）") or "") .. "　（來自「職責定位」）"
    end
    c.editor.roleText:SetText(rt)
    if c.share then c.share.refresh() end
    -- 統計
    local v = RW().view(UI.opts)
    UI.lastView = v
    local d = v.data
    for _, b in ipairs(c.raidButtons) do
        local x = d.byCode[b.code]
        b:SetText((x and x.raid.name or b.code) .. " " .. (x and x.n or 0) .. " 人" .. ((x and x.mismatch > 0) and (" ！" .. x.mismatch) or ""))
        ns.Theme.setSelected(b, UI.opts.raid == b.code)
    end
    ns.Theme.setSelected(c.allRaids, UI.opts.raid == nil)
    local x = UI.gridRaid(d)
    local max = 0
    if x then for k = 0, RW().WEEK - 1 do if x.cells[k] > max then max = x.cells[k] end end end
    for k, cell in pairs(c.cells) do cellColor(cell.tex, x and x.cells[k] or 0, max) end
    local best = {}
    for _, run in ipairs(x and x.best or {}) do best[#best + 1] = RW().runText(run) end
    c.best:SetText(x and ((x.raid.name .. "　最多人可以的時段：") .. (#best > 0 and table.concat(best, "、") or "還沒有人填時間")) or "還沒有團本資料")
    local rname = UI.opts.raid and d.byCode[UI.opts.raid] and d.byCode[UI.opts.raid].raid.name or nil
    c.raidFilter:SetText(rname and ("名單也只看：" .. rname .. "（按「全部」回來）") or "")
    -- GF-060-A3: 到名單看 (the rows the list will show, with the other filters).
    c.goList:SetText(rname and string.format("到名單看 %s 的 %d 人", rname, #v.rows) or string.format("到名單看全部 %d 人", #v.rows))
    c.listRaid.value = UI.opts.raid
    c.listRaid.refreshText()
    local manager = Rk().isManager()
    c.add:SetEnabled(manager)
    c.addNote:SetText(manager and UI.ADD_NOTE or UI.ADD_NOTE_NO)
    ns.setTextColor(c.addNote, manager and "disabled" or "warn")
    local nf = UI.filterOn()
    c.moreFilters:SetText(nf > 0 and string.format("%s（%d）", UI.MORE_FILTERS, nf) or UI.MORE_FILTERS)
    ns.Theme.setSelected(c.moreFilters, nf > 0)
    -- 名單
    c.list = v.rows
    if #RW().undoList() > 0 then c.undo:Enable() else c.undo:Disable() end
    if not v.ready then c.none:SetText(UI.NO_ROSTER); c.none:Show()
    elseif #v.rows == 0 then c.none:SetText(UI.NONE); c.none:Show()
    else c.none:Hide() end
    for _, h in ipairs(c.heads) do if #v.rows > 0 then h:Show() else h:Hide() end end
    if #v.rows > 0 then c.headBar:Show() else c.headBar:Hide() end
    UI.drawRows()
end

---------------------------------------------------------------------------
-- 團本管理者: 設定 (a popup with the editor), 清除, 復原
---------------------------------------------------------------------------

local edit = {}
UI.edit = edit
local function buildEdit()
    -- GF-060-A4: the same squares and icons as 我的設定 (saved with 儲存).
    local f = ns.popupWindow(UI.EDIT_NAME, UI.W, 640)
    f:SetPoint("CENTER", 0, 0)
    movable(f)
    if f.TitleText then f.TitleText:SetText("團本意願：管理者設定") end
    edit.who = text(f, ns.FIELD_FONT, 20, -44, UI.W - 40, true)
    edit.editor = buildEditor(f, 20, -90, { roles = true, say = function(r) edit.note:SetText(UI.RESULT[r] or r) end })
    edit.note = text(f, ns.LABEL_FONT, edit.editor.rightX, edit.editor.bottomY - 6, 350, true)
    edit.save = O().textButton(f, "儲存", function() UI.saveEdit() end, 96)
    edit.save:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -126, 16)
    edit.cancel = O().textButton(f, "取消", function() f:Hide() end, 96)
    edit.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f:Hide()
    edit.win = f
    return f
end
function UI.openEdit(a)
    if not RW().canMark(a) then say("no-authority"); return nil end
    local f = edit.win or buildEdit()
    edit.a = a
    local L = RW().layers(a)
    local base = L.mgr or L.self or { raids = "", slots = {} }
    local roles = (L.mgr and L.mgr.roles) or ""
    if roles == "" then
        local p = ns.Profile and ns.Profile.roles and ns.Profile.roles(ns.Share.guidOf(a))
        roles = p and p.main or ""
    end
    local sl = {}
    for _, s in ipairs(base.slots or {}) do sl[#sl + 1] = { d = s.d, s = s.s, l = s.l } end
    edit.editor.set({ raids = base.raids, slots = sl, roles = roles })
    edit.who:SetText(RW().nameOf(a) .. "　本人意願：" .. RW().selfText(L) .. "　（管理者設定不會改本人的意願）")
    edit.note:SetText("")
    f:Show()
    return f
end
function UI.saveEdit()
    if not edit.a then return nil end
    local st = edit.editor.state
    local r = RW().mark(edit.a, { raids = st.raids, roles = st.roles, slots = st.slots })
    if r == "ok" or r == "same" then
        say(r, "已儲存 " .. RW().nameOf(edit.a) .. " 的管理者設定（可以按「復原」）")
        edit.win:Hide()
        UI.draw()
    else
        edit.note:SetText(UI.RESULT[r] or tostring(r))
    end
    return r
end
function UI.pressClear(a)
    local r = RW().mark(a, "c")
    say(r, "已移出 " .. RW().nameOf(a) .. " 的管理者設定（本人意願不變；可以按「復原」）")
    UI.draw()
    return r
end
function UI.pressUndo()
    local r, a = RW().undo()
    say(r, a and ("已復原 " .. RW().nameOf(a) .. " 的上一個管理者設定") or nil)
    UI.draw()
    return r
end

---------------------------------------------------------------------------
-- GF-060-A2 ＋ 加人: pick a member from the guild roster (with or without the
-- toolkit; me left out, 我的設定 is up top), typing narrows it; a click opens
-- the 設定 popup for them. Nothing is written until 儲存 there.
---------------------------------------------------------------------------

local pick = { rows = {}, offset = 0, query = "" }
UI.pick = pick
UI.PICK_ROWS = 10
UI.PICK_STATE = { set = "已自己填", nogo = "自己填了不去", none = "還沒填", noshare = "沒分享", notool = "沒裝工具箱" }

-- The roster members to pick from, by name; query = part of a name.
function UI.pickList(query)
    local q = ns.keyName(query or "")
    local out = {}
    local self = ns.Share.selfAuthor()
    for _, r in ipairs(RW().data().rows) do
        if r.a ~= self and (q == "" or ns.keyName(r.m.name):find(q, 1, true)) then out[#out + 1] = r end
    end
    table.sort(out, function(x, y) return str(x.m.name) < str(y.m.name) end)
    return out
end
function UI.pickState(r)
    local L = r.L
    local s = UI.PICK_STATE[L.selfState] or ""
    if L.mgr then s = s .. (s ~= "" and "，" or "") .. "已有管理者設定" end
    return s
end

local function buildPick()
    local f = ns.popupWindow(UI.PICK_NAME, 460, 120 + UI.PICK_ROWS * UI.ROW_H)
    f:SetPoint("CENTER", 0, 0)
    movable(f)
    if f.TitleText then f.TitleText:SetText("加人：從公會名冊選") end
    local sl = text(f, ns.FIELD_FONT, 20, -46, 50)
    sl:SetText("搜尋")
    pick.search = ns.Theme.editBox(f)
    pick.search:SetSize(200, ns.BUTTON_H)
    pick.search:SetPoint("TOPLEFT", f, "TOPLEFT", 70, -40)
    pick.search:SetAutoFocus(true)
    if pick.search.SetMaxLetters then pick.search:SetMaxLetters(24) end
    pick.search:SetScript("OnTextChanged", function(self) pick.query = str(self:GetText()); pick.offset = 0; UI.drawPick() end)
    pick.search:SetScript("OnEscapePressed", function() f:Hide() end)
    pick.count = text(f, ns.DISABLED_FONT, 280, -46, 160)
    for i = 1, UI.PICK_ROWS do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(420, UI.ROW_H)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -80 - (i - 1) * UI.ROW_H)
        b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
        ns.stripe(b.bg, i)
        b.name = text(b, ns.LABEL_FONT, 8, 0, 200)
        b.name:ClearAllPoints(); b.name:SetPoint("LEFT", b, "LEFT", 8, 0)
        b.state = text(b, ns.DISABLED_FONT, 210, 0, 200)
        b.state:ClearAllPoints(); b.state:SetPoint("LEFT", b, "LEFT", 210, 0)
        b:SetScript("OnClick", function(self) if self.entry then UI.choosePick(self.entry.a) end end)
        b:SetScript("OnEnter", function(self) if self.entry then tip(self, { RW().nameOf(self.entry.a), "按一下：幫他設定團本意願" }) end end)
        b:SetScript("OnLeave", hideTip)
        if b.EnableMouseWheel then b:EnableMouseWheel(true) end
        b:SetScript("OnMouseWheel", function(_, delta) pick.offset = pick.offset - (tonumber(delta) or 0); UI.drawPick() end)
        pick.rows[i] = b
    end
    pick.more = text(f, ns.DISABLED_FONT, 20, -84 - UI.PICK_ROWS * UI.ROW_H, 300)
    pick.close = O().textButton(f, "取消", function() f:Hide() end, 96)
    pick.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 12)
    f:Hide()
    pick.win = f
    return f
end
function UI.drawPick()
    if not pick.win then return end
    local list = UI.pickList(pick.query)
    pick.list = list
    pick.offset = math.max(0, math.min(pick.offset, #list - UI.PICK_ROWS))
    for i, b in ipairs(pick.rows) do
        local r = list[pick.offset + i]
        b.entry = r
        if r then
            b.name:SetText(RW().nameOf(r.a) ~= "?" and RW().nameOf(r.a) or ns.shortName(r.m.name))
            ns.setTextColor(b.name, r.m.online and "white" or "disabled")
            b.state:SetText(UI.pickState(r))
            b:Show()
        else
            b:Hide()
        end
    end
    pick.count:SetText(string.format("共 %d 人", #list))
    local rest = #list - pick.offset - UI.PICK_ROWS
    pick.more:SetText(rest > 0 and string.format(UI.MORE, rest) or (#list == 0 and "找不到這個名字" or ""))
end
function UI.openPick()
    if not Rk().isManager() then say("no-authority"); return nil end
    if not (ns.Roster and ns.Roster.current()) then say("roster"); return nil end
    local f = pick.win or buildPick()
    pick.query, pick.offset = "", 0
    pick.search:SetText("")
    f:Show()
    UI.drawPick()
    return f
end
function UI.choosePick(a)
    if pick.win then pick.win:Hide() end
    return UI.openEdit(a)
end

---------------------------------------------------------------------------
-- 複製名單: the names shown, in a selected box (Ctrl+C)
---------------------------------------------------------------------------

local copy = {}
UI.copyState = copy
function UI.copyText()
    local out = {}
    for _, r in ipairs(c.list or {}) do out[#out + 1] = ns.str(r.m.name) end
    return table.concat(out, " ")
end
function UI.openCopy()
    if not copy.win then
        local f = ns.popupWindow(UI.COPY_NAME, 620, 170)
        f:SetPoint("CENTER", 0, 0)
        movable(f)
        if f.TitleText then f.TitleText:SetText("複製名單") end
        copy.help = text(f, ns.LABEL_FONT, 20, -44, 580, true)
        copy.help:SetText("名單上現在列的人（照目前的篩選）。已經選好：按 Ctrl+C 複製。")
        copy.box = ns.Theme.editBox(f)
        copy.box:SetSize(580, ns.BUTTON_H)
        copy.box:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -84)
        copy.box:SetAutoFocus(true)
        local function sel(e)
            if e:GetText() ~= copy.text then e:SetText(copy.text) end
            if e.HighlightText then e:HighlightText() end
        end
        copy.box:SetScript("OnTextChanged", sel)
        copy.box:SetScript("OnEscapePressed", function() f:Hide() end)
        copy.close = O().textButton(f, "關閉", function() f:Hide() end, 96)
        copy.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
        f:Hide()
        copy.win = f
    end
    copy.text = UI.copyText()
    copy.box:SetText(copy.text)
    copy.win:Show()
    if copy.box.HighlightText then copy.box:HighlightText() end
    return copy.text
end

RW().onChange(function() if c.win and c.win:IsShown() then UI.draw() end end)
if ns.Roster and ns.Roster.onChange then ns.Roster.onChange(function() if c.win and c.win:IsShown() then UI.draw() end end) end

-- 說明 (Help loads before this file; several register calls add up).
if ns.Help then
    local H = ns.Help
    H.TEXT.roster_raidwish = { "團本意願", "每個人想去哪幾座團本、每週什麼時間可以，每座幾人、哪個時段最多人。有裝工具箱的人自己填，團本管理者可以幫沒裝的人設定。" }
    H.TEXT.adv_raidwish = { "我的團本意願", "打開「團本意願」，設定你想去的團本和每週可以的時間（伺服器時間）。" }
    H.TEXT.rw_rank = { "團本管理者", "會長選誰是團本管理者（預設跟龍火護符「誰可以標記別人」一樣，也可以只有會長或某個階級以上），隨時可以改回來。團本管理者可以幫別人設定團本意願，也可以在別人開的團本單上加人。" }
    H.TEXT.rw_mine = { "我的設定", "點團本圖示（亮的是想去），點格子選每週可以的時間，按住拖過可以連塗，「平日晚上」這些按鈕一次填好，改了馬上存。勾「我不去團本」大家會看到你不去；要不要分享給公會，按「個人設定」去改。" }
    H.TEXT.rw_stats = { "統計", "每座幾人想去：算本人的意願，本人沒填才算管理者的設定，分身只算一次，30 天沒上線的不算。！是本人和管理者設定不一致的人數，格子越深人越多（滑過看是誰），按「到名單看」直接到名單頁看這些人。" }
    H.TEXT.rw_list = { "名單", "本人意願和管理者設定分開兩欄，不一致標！，「更多篩選」裡有只看在線、只看沒裝工具箱、只看不一致；團本管理者按「＋ 加人」從公會名冊選人，按一下某一列可以「設定」「移出」（只動管理者那一欄），「復原」收回這次登入最後 50 筆。「複製名單」把現在列的名字放進框裡，按 Ctrl+C 複製。" }
    H.TEXT.rw_tabs = { "分頁", "「名單」看大家的意願，團本管理者在這裡加人、移出；「統計」看每座幾人和一週的格子；「我的設定」填自己的。這次登入會記得你上次停在哪一頁，沒填過的人先看到「我的設定」。" }
    H.POPUP[UI.WINDOW_NAME] = "raidwish"
    H.register("raidwish", {
        { key = "rw_tabs", get = function() return c.tabs and c.tabs.buttons end },
        { key = "rw_rank", get = function() return c.rankLabel and { c.rankLabel, c.rankChoice:IsShown() and c.rankChoice or c.rankLine, c.rankNote } end },
        { key = "rw_mine", get = function() return c.editor and { c.mineHead, c.editor.boxes, c.editor.grid, c.editor.quick, c.share and c.share.text, c.share and c.share.button, c.clear } end },
        { key = "rw_stats", get = function() return c.statHead and { c.statHead, c.allRaids, c.raidButtons, c.best } end },
        { key = "rw_list", get = function() return c.listHead and { c.listHead, c.moreFilters, c.add, c.heads, c.rows, c.undo, c.copy } end },
    })
    H.register("roster", { { key = "roster_raidwish", get = function() return ns.UI.raidWishButton end } })
    H.register("adventure", { { key = "adv_raidwish", get = function()
        local A = ns.AdventureUI
        return A and A.wishButton and A.wishButton:IsShown() and A.wishButton or nil
    end } })
end
