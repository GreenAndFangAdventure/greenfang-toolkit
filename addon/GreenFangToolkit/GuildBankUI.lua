-- GuildBankUI (GF-017): the 公會銀行 view. GF-063-A (D-038 補充①): its own
-- page 公會銀行 under 物資調度 (after 調貨所 and 臨時黑箱; was a view of
-- 臨時黑箱), with two views on the page's sub-tab row: 存款與紀錄 (this one)
-- and 感謝名單 (GuildThanksUI). See the end of this file.
--   Top: the balance in gold / silver / copper (the game's coin icons) and
--     who saw it how long ago; nobody yet: 「還沒有人打開過公會銀行」, never 0.
--   Totals: the last 7 and 30 days (deposits, spending, net); when the log
--     covers less, 「只有最近 N 天的紀錄」.
--   The log: kind icon, name, 存入 / 支出, the amount (green in, red out),
--     how long ago. Reused rows (as many as fit), the wheel, 「還有 N 筆」;
--     filters 全部 / 存入 / 支出 and a name search (redrawn at most 0.15 s late).
-- GF-018-E (owner 2026-12-02): the longer history kept on this computer.
--   月份: a drop-down (the shared ns.Widgets.dropdown) with 近期紀錄 (the log
--     as before) and every month there is anything for; a month shows all
--     its lines (recent and archived) and its totals in the two total lines,
--     or, once only its totals are left, one row per name and kind. The
--     filters and the name search work on every month.
--   Between two of my reads that do not touch, one row 「…這段期間沒人打開公會
--     銀行，可能有漏」 (or 「只讀到部分紀錄」 when lines are known inside).
--   One line under the totals when detail goes next month (the same sentence
--     as the 業務通知).
--   匯出 (top right): a small window to pick TSV / JSON and 本月 / 近三個月 /
--     全部明細 / 每月合計; the parts open in the shared export window
--     (ns.UI.showExport). Every member may export (owner: 看得到就能匯出).
-- build() makes every frame once; draw() only sets text and shows / hides.
-- Game art only; sizes from the shared constants (ns.ROW_ICON, ns.BUTTON_H,
-- ns.PAGE_ROW).

local _, ns = ...
local str = ns.str

local UI = {}
ns.GuildBankUI = UI

UI.KEY, UI.TEXT, UI.ORDER = "guildbank", "公會銀行", 40
UI.W, UI.H = 1060, 560        -- (kept for old callers; the page size comes from BankUI.VIEW_W / VIEW_H)
UI.ORIGIN = { x = 20, y = -84 } -- where the view starts on the page when BankUI does not say (GF-UI-P)
UI.BOTTOM = 8                  -- room left under the view
UI.ROW_H = ns.PAGE_ROW or 36
UI.MORE_H = 26
UI.SEARCH_DELAY = 0.15
-- GF-018-E: warn (the detail-goes line) between the totals and the filters.
UI.Y = { money = 0, seen = -30, sum7 = -64, sum30 = -90, warn = -116, filters = -146, head = -188, rows = -214 }
-- GF-018-E: 收支 140 px wide (was 100: 「支出：買分頁領出」 was cut).
UI.COL = { icon = 6, name = 44, kind = 300, amount = 440, ago = 720 }
UI.HEADINGS = { { "種類", 6 }, { "角色", 44 }, { "收支", 300 }, { "金額", 440 }, { "多久前", 720 } }
UI.FILTERS = { { key = "all", text = "全部" }, { key = "in", text = "存入" }, { key = "out", text = "支出" } }
UI.MORE_TEXT = "還有 %d 筆，用滑鼠滾輪往下看"
UI.EMPTY_FILTER = "沒有符合的紀錄，換個篩選或名字試試"
UI.EMPTY_MONTH = "這個月沒有紀錄"
UI.RECENT_TEXT = "近期紀錄"
UI.EXPORT_W, UI.MONTH_W, UI.THANKS_W = 72, 170, 100
UI.EXPORT_NAME = "GreenFangToolkit_GuildBankExport"
UI.EXPORT_SIZE = { w = 628, h = 250 } -- GF-072-A: +108 for 取消 (the status line keeps its width)
UI.FORMATS = { { key = "tsv", text = "TSV" }, { key = "json", text = "JSON" } }
UI.EXPORT_HINT = "TSV 可以貼到試算表；JSON 每段都是完整的 JSON。資料多時會分成幾段，每段各自複製。"
UI.EXPORT_TEXT = {
    working = "整理中：%d / %d 筆", months = "整理中：第 %d / %d 個月", combat = "戰鬥中不能匯出，戰鬥結束後再按「開始匯出」",
    stopped = "戰鬥中已停止，戰鬥結束後再按「開始匯出」", none = "讀不到公會資料，稍後再試", empty = "這個範圍沒有紀錄",
}

local c = { built = false, offset = 0, kind = "all", search = "", draws = 0, month = nil, format = "tsv", range = "month" }
UI.c = c

local function GB() return ns.GuildBank end
local function T() return ns.Theme end

local function text(parent, font, x, y, w)
    local fs = ns.freeText(parent:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT))
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if w then fs:SetWidth(w); fs:SetJustifyH("LEFT") end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

local function shown(f, on) if on then f:Show() else f:Hide() end end

-- Copper in one colour with the game's coin icons: "|cff..12|r[金] 3[銀]".
local COLOR = { good = { 0.25, 1, 0.35 }, bad = { 1, 0.25, 0.25 } }
UI.COLOR = COLOR
function UI.coins(copper, color, size)
    local cv = math.floor(math.abs(tonumber(copper) or 0))
    local g, s, cu = math.floor(cv / 10000), math.floor(cv / 100) % 100, cv % 100
    local tex = T().TEX.coin
    local n = size or 0
    local hex = color and T().hex(color) or nil
    local out = {}
    local function part(v, t)
        out[#out + 1] = (hex and (hex .. v .. "|r") or tostring(v)) .. "|T" .. t .. ":" .. n .. ":" .. n .. ":2:0|t"
    end
    if g > 0 then part(g, tex.gold) end
    if s > 0 then part(s, tex.silver) end
    if cu > 0 or #out == 0 then part(cu, tex.copper) end
    return table.concat(out, " ")
end

---------------------------------------------------------------------------
-- Build (once)
---------------------------------------------------------------------------

local function row(p, i, w)
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(w, UI.ROW_H)
    r:SetPoint("TOPLEFT", p, "TOPLEFT", 0, UI.Y.rows - (i - 1) * UI.ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
    ns.stripe(r.bg, i)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(ns.ROW_ICON, ns.ROW_ICON)
    r.icon:SetPoint("LEFT", r, "LEFT", UI.COL.icon, 0)
    local function col(x, cw, font)
        local fs = ns.freeText(r:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT))
        fs:SetPoint("LEFT", r, "LEFT", x, 0); fs:SetWidth(cw); fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        return fs
    end
    r.name = col(UI.COL.name, UI.COL.kind - UI.COL.name - 8)
    r.kind = col(UI.COL.kind, UI.COL.amount - UI.COL.kind - 8)
    r.amount = col(UI.COL.amount, UI.COL.ago - UI.COL.amount - 8)
    r.ago = col(UI.COL.ago, w - UI.COL.ago - 8)
    -- GF-018-E: a gap row is one sentence across the row.
    r.gap = col(UI.COL.name, w - UI.COL.name - 8, ns.DISABLED_FONT)
    r.gap:Hide()
    if r.EnableMouseWheel then r:EnableMouseWheel(true) end
    r:SetScript("OnMouseWheel", function(_, delta) UI.scroll(delta) end)
    r:Hide()
    return r
end

function UI.build(page)
    if c.built then return c.panel end
    c.built = true
    c.panel = page
    local pw = (page.GetWidth and ns.num(page:GetWidth())) or 0
    local ph = (page.GetHeight and ns.num(page:GetHeight())) or 0
    -- A page not laid out yet (or too small to be the page) gets 臨時黑箱's page size.
    local B = ns.BankUI
    if pw < 600 then pw = (B and B.VIEW_W) or 1100 end
    if ph < 300 then ph = (B and B.VIEW_H) or 680 end
    -- GF-UI-P (owner 2026-11-28: 「目前存款」 sat on the 綠皮調貨所／臨時黑箱 tabs and
    -- the 庫存／申領… buttons): the view frame is the whole page, buttons included;
    -- everything here goes in c.root, from where 臨時黑箱 says added views start
    -- (BankUI.addView: x = UI.X, y = UI.Y.status), as 庫存 / 申領 / 保管人 do.
    local ox = (B and B.X) or UI.ORIGIN.x
    local oy = (B and B.Y and B.Y.status) or UI.ORIGIN.y
    local parent = CreateFrame("Frame", nil, page)
    parent:SetPoint("TOPLEFT", page, "TOPLEFT", ox, oy)
    local w, h = pw - 2 * ox, ph + oy - UI.BOTTOM
    parent:SetSize(w, h)
    c.root = parent
    c.w = w
    -- GF-UI-P: the rows leave a column on the right for the scroll bar.
    local W = ns.Widgets
    local rowW = w - W.SCROLL_W - W.SCROLL_GAP
    c.rowW = rowW
    -- GF-018-E: 匯出 at the top right, at the rows' right edge.
    c.export = T().button(parent, "匯出", UI.EXPORT_W, ns.BUTTON_H)
    c.export:SetPoint("TOPLEFT", parent, "TOPLEFT", rowW - UI.EXPORT_W, UI.Y.money)
    c.export:SetScript("OnClick", function() UI.openExport() end)
    -- GF-063-A: 感謝名單 is a view of the page now (its sub-tab row), no button here.
    c.moneyLabel = text(parent, ns.FIELD_FONT, 0, UI.Y.money, 100)
    c.moneyLabel:SetText("目前存款")
    c.money = text(parent, ns.LABEL_FONT, 104, UI.Y.money, rowW - UI.EXPORT_W - 16 - 104)
    c.seen = text(parent, ns.DISABLED_FONT, 0, UI.Y.seen, w)
    c.sum7 = text(parent, ns.LABEL_FONT, 0, UI.Y.sum7, w)
    c.sum30 = text(parent, ns.LABEL_FONT, 0, UI.Y.sum30, w)
    c.warn = text(parent, ns.LABEL_FONT, 0, UI.Y.warn, w)
    if c.warn.SetTextColor then c.warn:SetTextColor(1, 0.82, 0) end
    -- Filters: 全部 / 存入 / 支出, then the name search, then 月份.
    c.filters = {}
    local x = 0
    for _, f in ipairs(UI.FILTERS) do
        local b = T().button(parent, f.text, 72, ns.BUTTON_H)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, UI.Y.filters)
        local key = f.key
        b.key = key
        b:SetScript("OnClick", function() UI.setKind(key) end)
        c.filters[#c.filters + 1] = b
        x = x + 72 + 8
    end
    c.searchLabel = text(parent, ns.FIELD_FONT, x + 16, UI.Y.filters - 6, 70)
    c.searchLabel:SetText("角色名")
    c.search = T().editBox(parent, 180, ns.BUTTON_H)
    c.search:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 86, UI.Y.filters)
    c.search:SetScript("OnTextChanged", function(self)
        c.search.gfText = str(self:GetText())
        ns.coalesce("guildbank-search", UI.SEARCH_DELAY, function()
            if c.search.gfText ~= c.searchApplied then UI.setSearch(c.search.gfText) end
        end)
    end)
    local mx = x + 86 + 180 + 16
    c.monthLabel = text(parent, ns.FIELD_FONT, mx, UI.Y.filters - 6, 40)
    c.monthLabel:SetText("月份")
    c.monthDrop = W.dropdown(parent, UI.MONTH_W, function(v) UI.setMonth(v) end)
    c.monthDrop:SetPoint("TOPLEFT", parent, "TOPLEFT", mx + 44, UI.Y.filters)
    c.monthDrop.setItems({ { value = "recent", text = UI.RECENT_TEXT } })
    c.monthDrop.setValue("recent")
    local cx = mx + 44 + UI.MONTH_W + 16
    c.count = text(parent, ns.DISABLED_FONT, cx, UI.Y.filters - 6, math.max(120, rowW - cx))
    -- Column heads and the line under them.
    c.heads = {}
    for i, hd in ipairs(UI.HEADINGS) do
        -- GF-018-E: each head's box ends before the next column (was 200 px: the boxes overlapped).
        local nextX = UI.HEADINGS[i + 1] and UI.HEADINGS[i + 1][2] or (rowW - 8)
        local fs = text(parent, T().FONT and T().FONT.header or ns.FIELD_FONT, hd[2], UI.Y.head, math.min(200, nextX - hd[2] - 4))
        fs:SetText(hd[1])
        c.heads[#c.heads + 1] = fs
    end
    if T().hline then c.headLine = T().hline(parent, UI.Y.head - 22, 0, 0) end
    c.nRows = math.max(3, math.floor((h + UI.Y.rows - UI.MORE_H - 4) / UI.ROW_H))
    c.rows = {}
    for i = 1, c.nRows do c.rows[i] = row(parent, i, rowW) end
    c.bar = W.scrollBar(parent, c.nRows * UI.ROW_H, function(o)
        c.offset = o
        UI.drawRows((UI.currentRows()))
    end)
    c.bar:SetPoint("TOPLEFT", parent, "TOPLEFT", rowW + W.SCROLL_GAP, UI.Y.rows)
    c.empty = text(parent, ns.DISABLED_FONT, 8, UI.Y.rows - 8, w - 16)
    c.more = text(parent, ns.DISABLED_FONT, 0, UI.Y.rows - c.nRows * UI.ROW_H - 4, w)
    -- A big note for the states without data (no guild, another guild ...).
    c.note = text(parent, ns.LABEL_FONT, 0, UI.Y.seen, w)
    if parent.EnableMouseWheel then parent:EnableMouseWheel(true) end
    if parent.SetScript then parent:SetScript("OnMouseWheel", function(_, delta) UI.scroll(delta) end) end
    UI.selectFilter()
    return parent
end

---------------------------------------------------------------------------
-- Draw (any number of times; no frame is made here)
---------------------------------------------------------------------------

function UI.currentRows() return GB().rows(c.kind, c.searchApplied or "", c.month) end

function UI.selectFilter()
    for _, b in ipairs(c.filters or {}) do
        local chosen = b.key == c.kind
        T().setSelected(b, chosen)
        if b.SetEnabled then b:SetEnabled(not chosen) end
    end
end

function UI.setKind(kind)
    if kind ~= "all" and kind ~= "in" and kind ~= "out" then return end
    c.kind, c.offset = kind, 0
    UI.selectFilter()
    UI.draw()
end

function UI.setSearch(s)
    c.searchApplied = str(s)
    c.offset = 0
    UI.draw()
end

-- GF-018-E: "recent" / nil = 近期紀錄, or "YYYY-MM".
function UI.setMonth(M)
    if M == "recent" or M == nil or not GB().validMonth(M) then M = nil end
    c.month, c.offset = M, 0
    if c.monthDrop and c.monthDrop.value ~= (M or "recent") then c.monthDrop.setValue(M or "recent") end
    UI.draw()
end

function UI.scroll(delta)
    if not c.built then return end
    local rows = UI.currentRows()
    local maxOff = math.max(0, #rows - c.nRows)
    c.offset = math.max(0, math.min(maxOff, c.offset - (tonumber(delta) or 0)))
    UI.drawRows(rows)
end

local function summaryLine(label, s, days)
    if not s.any then return label .. "：" .. GB().TEXT.logNone end
    local line = string.format("%s：存入 %s　支出 %s　淨增減 %s%s", label,
        UI.coins(s.income, COLOR.good), UI.coins(s.spend, COLOR.bad),
        s.net < 0 and "-" or (s.net > 0 and "+" or ""), UI.coins(s.net, s.net < 0 and COLOR.bad or COLOR.good))
    if s.covered then
        line = line .. "（" .. (s.covered < 1 and "只有不到 1 天的紀錄" or string.format("只有最近 %d 天的紀錄", s.covered)) .. "）"
    end
    return line
end
UI.summaryLine = summaryLine

local function whenText(e, now)
    if e.total then return string.format("每月合計 %d 次", e.c or 0) end
    if c.month then
        local okD, s = pcall(date, "%m/%d %H:%M", math.floor(e.t))
        return (okD and s or "") .. (e.p > GB().HOUR and "（大約）" or "")
    end
    return GB().agoText(e.t, now) .. (e.p > GB().HOUR and "（大約）" or "")
end

function UI.drawRows(rows)
    local now = ns.Share.serverNow()
    local maxOff = math.max(0, #rows - c.nRows)
    if c.offset > maxOff then c.offset = maxOff end
    for i, r in ipairs(c.rows) do
        local e = rows[c.offset + i]
        if e and e.gap then
            r.icon:Hide(); r.name:Hide(); r.kind:Hide(); r.amount:Hide(); r.ago:Hide()
            r.gap:SetText(GB().gapText(e))
            r.gap:Show()
            r.isGap = true
            r:Show()
        elseif e then
            r.icon:Show(); r.name:Show(); r.kind:Show(); r.amount:Show(); r.ago:Show()
            r.gap:Hide()
            r.isGap = nil
            local inc = GB().INCOME[e.k]
            local out = GB().SPEND[e.k]
            ns.Icons.set(r.icon, GB().ICON[e.k] or GB().ICON.o)
            r.name:SetText(e.n ~= "" and ns.shortName(e.n) or "（沒有名字）")
            local kindText = inc and "存入" or out and "支出" or "其他"
            local detail = GB().KIND_NAME[e.k] or ""
            r.kind:SetText(kindText .. ((detail ~= kindText and detail ~= "") and ("：" .. detail) or ""))
            r.amount:SetText((inc and "+" or out and "-" or "") .. UI.coins(e.a, inc and COLOR.good or out and COLOR.bad or nil))
            r.ago:SetText(whenText(e, now))
            r:Show()
        else
            r:Hide()
        end
    end
    local rest = #rows - c.offset - c.nRows
    c.more:SetText(rest > 0 and string.format(UI.MORE_TEXT, rest) or "")
    if c.bar then c.bar.sync(c.offset, #rows, c.nRows) end
end

-- What is on the page now (tests and scripts).
function UI.shown()
    local out = {}
    for _, r in ipairs(c.rows or {}) do
        if r:IsShown() then
            if r.isGap then out[#out + 1] = { gap = r.gap:GetText() }
            else out[#out + 1] = { name = r.name:GetText(), kind = r.kind:GetText(), amount = r.amount:GetText(), ago = r.ago:GetText() } end
        end
    end
    return out
end

-- The 月份 list: 近期紀錄, then every month with anything (newest first).
local monthsKey
function UI.refreshMonths()
    local g = GB().guildData()
    local key = tostring(GB().version) .. "|" .. tostring(g)
    if monthsKey == key then return end
    monthsKey = key
    local items = { { value = "recent", text = UI.RECENT_TEXT } }
    for _, M in ipairs(g and GB().months(g) or {}) do items[#items + 1] = { value = M, text = GB().monthText(M) } end
    c.monthDrop.setItems(items)
    if c.month then
        local found = false
        for _, it in ipairs(items) do if it.value == c.month then found = true end end
        if not found then c.month = nil end
    end
    c.monthDrop.setValue(c.month or "recent")
end

-- The page's warning line: the notice's sentence and where the button is.
UI.WARN_WHERE = "（右上角「匯出」）"
function UI.warnLine()
    local w = GB().warning()
    return w and (w .. UI.WARN_WHERE) or ""
end

function UI.draw()
    if not c.built then return end
    c.draws = c.draws + 1
    local st = GB().status()
    local ok = st.state == "ok" or st.state == "never" or st.state == "noapi" or st.state == "unread"
    -- No guild / loading: one sentence, nothing else.
    local parts = { c.moneyLabel, c.money, c.seen, c.sum7, c.sum30, c.warn, c.searchLabel, c.search, c.count, c.more, c.empty,
        c.headLine, c.monthLabel, c.monthDrop, c.export }
    for _, f in ipairs(parts) do if f then shown(f, ok) end end
    for _, b in ipairs(c.filters) do shown(b, ok) end
    if c.bar then shown(c.bar, ok) end
    for _, h in ipairs(c.heads) do shown(h, ok) end
    if not ok then
        c.note:SetText(GB().TEXT[st.state] or GB().TEXT.none)
        c.note:Show()
        for _, r in ipairs(c.rows) do r:Hide() end
        return
    end
    c.note:Hide()
    local now = ns.Share.serverNow()
    local TX = GB().TEXT
    if st.state == "ok" then
        c.money:SetText(UI.coins(st.best.money, nil, 16))
        c.seen:SetText(string.format("由 %s 在%s看到", st.best.by ~= "" and st.best.by or "會友", GB().agoText(st.best.at, now)))
    else
        c.money:SetText(TX[st.state])
        c.seen:SetText(st.state == "never" and TX.neverHint or "")
    end
    UI.refreshMonths()
    local log = st.log or {}
    local g = GB().guildData()
    if c.month then
        local tot = GB().monthTotals(g, c.month)
        c.sum7:SetText(summaryLine(GB().monthText(c.month), { income = tot.income, spend = tot.spend, net = tot.net, any = tot.n > 0 }))
        c.sum30:SetText(tot.frozen
            and string.format("這個月的明細已清除，只剩每月合計（%d 筆；這台電腦讀到 %d 天）", tot.n, tot.days)
            or string.format("這個月共 %d 筆；這台電腦自己讀到其中 %d 天", tot.n, tot.days))
    else
        c.sum7:SetText(summaryLine("最近 7 天", GB().summary(log, 7, now), 7))
        c.sum30:SetText(summaryLine("最近 30 天", GB().summary(log, 30, now), 30))
    end
    c.warn:SetText(UI.warnLine())
    local rows, n = UI.currentRows()
    local any = c.month and #rows > 0 or #log > 0
    c.count:SetText((any or c.month) and string.format("共 %d 筆", n or #rows) or "")
    if c.month and n == 0 and #rows == 0 and (c.kind == "all" and str(c.searchApplied) == "") then
        c.empty:SetText(UI.EMPTY_MONTH)
    elseif not c.month and #log == 0 then
        c.empty:SetText(st.logRead == "0" and TX.logEmpty or st.logRead == "?" and TX.logUnread or TX.logNone)
    elseif n == 0 then
        c.empty:SetText(UI.EMPTY_FILTER)
    else
        c.empty:SetText("")
    end
    UI.drawRows(rows)
end

---------------------------------------------------------------------------
-- GF-018-E: 匯出 (a small window: format, range, 開始匯出)
---------------------------------------------------------------------------

local ex = {}
UI.ex = ex

local function selectIn(list, key)
    for _, b in ipairs(list) do
        local chosen = b.key == key
        T().setSelected(b, chosen)
        if b.SetEnabled then b:SetEnabled(not chosen) end
    end
end

function UI.buildExport()
    if ex.frame then return ex.frame end
    local S = UI.EXPORT_SIZE
    local f = ns.popupWindow(UI.EXPORT_NAME, S.w, S.h)
    f:SetPoint("CENTER", 0, 40)
    ns.Widgets.draggable(f) -- GF-067-A: one drag for every window (on the screen, back in place when opened again, nothing saved)
    f.TitleText:SetText("公會銀行收支匯出")
    ex.frame = f
    local function label(s, y)
        local fs = text(f, ns.FIELD_FONT, 20, y - 6, 60)
        fs:SetText(s)
        return fs
    end
    ex.formatLabel = label("格式", -46)
    ex.formats = {}
    local x = 90
    for _, it in ipairs(UI.FORMATS) do
        local b = T().button(f, it.text, 72, ns.BUTTON_H)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -46)
        b.key = it.key
        b:SetScript("OnClick", function() c.format = it.key; selectIn(ex.formats, c.format) end)
        ex.formats[#ex.formats + 1] = b
        x = x + 72 + 8
    end
    ex.rangeLabel = label("範圍", -86)
    ex.ranges = {}
    x = 90
    for _, key in ipairs(ns.Export.RANGES) do
        local words = ns.Export.RANGE_TEXT[key]
        local bw = ns.Widgets.chars(words) <= 2 and 72 or 100
        local b = T().button(f, words, bw, ns.BUTTON_H)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -86)
        b.key = key
        b:SetScript("OnClick", function() c.range = key; selectIn(ex.ranges, c.range) end)
        ex.ranges[#ex.ranges + 1] = b
        x = x + bw + 8
    end
    ex.hint = text(f, ns.DISABLED_FONT, 20, -128, S.w - 40)
    if ex.hint.SetWordWrap then ex.hint:SetWordWrap(true) end
    ex.hint:SetText(UI.EXPORT_HINT)
    ex.status = text(f, ns.LABEL_FONT, 20, -S.h + 54, S.w - 40 - 110 - 12 - 96 - 12)
    ex.start = T().button(f, "開始匯出", 110, ns.BUTTON_H)
    -- GF-072-A (D-041 rule 1): a 取消 on the right (as the X / ESC: nothing saved), the main button left of it.
    ex.cancel = T().button(f, "取消", 96, ns.BUTTON_H)
    ex.cancel:SetPoint("TOPLEFT", f, "TOPLEFT", S.w - 20 - 96, -S.h + 60)
    ex.cancel:SetScript("OnClick", function() f:Hide() end) -- stops a running export (OnHide below)
    ex.start:SetPoint("TOPLEFT", f, "TOPLEFT", S.w - 20 - 96 - 12 - 110, -S.h + 60)
    ex.start:SetScript("OnClick", function() UI.runExport() end)
    if f.HookScript then f:HookScript("OnHide", function() if ex.running then ns.Export.stopBank(); ex.running = false; ex.start:SetEnabled(true) end end) end
    f:Hide()
    return f
end

function UI.openExport()
    local f = UI.buildExport()
    selectIn(ex.formats, c.format)
    selectIn(ex.ranges, c.range)
    ex.status:SetText("")
    ex.start:SetEnabled(not ex.running)
    f:Show()
    return f
end

function UI.runExport()
    if ex.running then return false end
    if ns.inCombat() then ex.status:SetText(UI.EXPORT_TEXT.combat); return false end
    ex.running = true
    ex.start:SetEnabled(false)
    ex.status:SetText(string.format(UI.EXPORT_TEXT.months, 0, 1))
    local format, range = c.format, c.range
    ns.Export.startBank({ format = format, range = range }, function(parts, info)
        ex.running = false
        ex.start:SetEnabled(true)
        if not parts then
            ex.status:SetText(UI.EXPORT_TEXT[info] or UI.EXPORT_TEXT.none)
            return
        end
        if info.rows == 0 then ex.status:SetText(UI.EXPORT_TEXT.empty); return end
        ex.status:SetText("")
        ex.frame:Hide()
        local guild = str((ns.call(GetGuildInfo, "player")))
        ns.UI.showExport({
            format = format, parts = parts, title = ns.Themes.name() .. "｜公會銀行收支匯出",
            info = string.format("%s｜%s｜%d 筆｜公會：%s", format == "json" and "JSON" or "TSV（可貼到試算表）",
                ns.Export.RANGE_TEXT[range] or range, info.rows, guild),
            instruction = "點「全選內容」，按 Ctrl+C 複製；資料多時分成幾段，每段各自複製。JSON 每段都是完整的 JSON。",
        })
    end, function(done, total, monthsDone, monthsTotal)
        if monthsDone < monthsTotal or total == 0 then
            ex.status:SetText(string.format(UI.EXPORT_TEXT.months, monthsDone, monthsTotal))
        else
            ex.status:SetText(string.format(UI.EXPORT_TEXT.working, done, total))
        end
    end)
    return true
end

---------------------------------------------------------------------------
-- The data changed: redraw soon, only while the view is shown.
---------------------------------------------------------------------------

function UI.changed()
    if not c.built then return end
    ns.coalesce("guildbank-draw", 0.1, function()
        if c.panel and c.panel.IsVisible and c.panel:IsVisible() then UI.draw() end
    end)
end
ns.GuildBank.onChanged = UI.changed

---------------------------------------------------------------------------
-- GF-063-A (D-038 補充①: 公會銀行（金幣＋感謝名單）放「物資調度」第三頁，順序
-- 調貨所、黑箱、公會銀行，左邊不加大入口): the page 公會銀行. Its views (as
-- 臨時黑箱's UI.addView): { key, text, order, build(parent), draw() }; the
-- parent is a frame of the page's size, things go from x = BankUI.X,
-- y = BankUI.Y.status down (the sub-tab row is at the top, as on 臨時黑箱),
-- so the views look as they did on 臨時黑箱. build once, the first time the
-- view is shown; draw each time it is shown and on UI.refreshView(key).
-- Old notices and callers that still say page "bank", tab "guildbank" /
-- "guildthanks" are sent here by BankUI (BankUI.MOVED).
---------------------------------------------------------------------------

UI.PAGE_ID = "guildbank"
UI.PAGE_TITLE = "公會銀行" -- the game's name: the same in every theme
UI.PAGE_ORDER = 18 -- 臨時黑箱 is 17, 調貨所 16
UI.VIEW_TEXT = "存款與紀錄"
UI.PAGE_VIEWS = { { key = UI.KEY, text = UI.VIEW_TEXT, order = 10, build = UI.build, draw = UI.draw } }
local pg = { built = {}, frames = {}, view = UI.KEY }
UI.pg = pg

local function sortPageViews()
    table.sort(UI.PAGE_VIEWS, function(x, y)
        if (x.order or 0) ~= (y.order or 0) then return (x.order or 0) < (y.order or 0) end
        return x.key < y.key
    end)
end
function UI.pageView(key)
    for _, v in ipairs(UI.PAGE_VIEWS) do if v.key == key then return v end end
    return nil
end

local function makeStrip()
    if pg.strip then for _, b in ipairs(pg.strip.buttons) do b:Hide() end end
    local items = {}
    for _, v in ipairs(UI.PAGE_VIEWS) do items[#items + 1] = { key = v.key, text = v.text } end
    local B = ns.BankUI
    pg.strip = T().tabStrip(pg.panel, items, (B and B.X) or UI.ORIGIN.x, (B and B.Y and B.Y.views) or -40,
        function(key) UI.setView(key) end)
    pg.buttons = {}
    for _, b in ipairs(pg.strip.buttons) do pg.buttons[b.key] = b end
    pg.strip.select(pg.view)
end

-- Another file adds a view (GuildThanksUI). Returns true when added.
function UI.addPageView(def)
    if type(def) ~= "table" or type(def.key) ~= "string" or def.key == "" or str(def.text) == "" then return false end
    if UI.pageView(def.key) then return false end
    UI.PAGE_VIEWS[#UI.PAGE_VIEWS + 1] = { key = def.key, text = def.text, build = def.build, draw = def.draw,
        order = tonumber(def.order) or (100 + #UI.PAGE_VIEWS) }
    sortPageViews()
    if pg.panel then makeStrip() end
    return true
end

local function drawView()
    local def = UI.pageView(pg.view)
    if def and type(def.draw) == "function" then
        local okDraw, err = pcall(def.draw)
        if not okDraw then UI.viewError = pg.view .. ": " .. tostring(err) end
    end
end

-- Show one view (built the first time). Returns true when there is such a view.
function UI.setView(key)
    local def = UI.pageView(key)
    if not def then return false end
    pg.view = key
    if not pg.panel then return true end -- the page builds it when it is first shown
    if pg.strip then pg.strip.select(key) end
    if not pg.built[key] then
        local f = CreateFrame("Frame", nil, pg.panel)
        f:SetAllPoints(pg.panel)
        pg.frames[key], pg.built[key] = f, true
        if type(def.build) == "function" then
            local okBuild, err = pcall(def.build, f)
            if not okBuild then UI.viewError = key .. ": " .. tostring(err) end
        end
    end
    for k, f in pairs(pg.frames) do if k == key then f:Show() else f:Hide() end end
    drawView()
    return true
end
function UI.currentView() return pg.view end

-- Draw a view again when it is the one shown (from its own file).
function UI.refreshView(key)
    if pg.panel and pg.panel:IsShown() and pg.view == key then drawView(); return true end
    return false
end

function UI.buildPage(p)
    pg.panel = p
    sortPageViews()
    makeStrip()
    UI.setView(pg.view)
end
function UI.showPage() UI.setView(pg.view) end

-- Open the page on one view (a notice, an old caller of 臨時黑箱's tab).
function UI.openView(key)
    if not UI.pageView(key) then key = UI.KEY end
    pg.view = key
    local F = ns.Framework
    local shown = F and F.open(UI.PAGE_ID)
    if shown and shown.id == UI.PAGE_ID then UI.setView(key); return true end
    return false
end

-- Kept for old callers: the page registers once (it was 臨時黑箱's view).
function UI.register()
    local F = ns.Framework
    if type(F) ~= "table" or type(F.register) ~= "function" then return false end
    if UI.registered then return false end
    UI.registered = true
    if F.NAMES and F.NAMES.page then F.NAMES.page[UI.PAGE_ID] = UI.PAGE_TITLE end
    F.register({
        id = UI.PAGE_ID,
        noGuild = "guildBank",
        title = UI.PAGE_TITLE,
        short = UI.PAGE_TITLE,
        subTitle = UI.PAGE_TITLE,
        entry = "logistics",
        order = UI.PAGE_ORDER,
        create = UI.buildPage,
        show = UI.showPage,
    })
    return true
end
UI.register()

-- A notice (公會銀行's 清除提醒, 感謝名單's news) opens the page on its view.
if ns.Notify and ns.Notify.setFocus then
    ns.Notify.setFocus(UI.PAGE_ID, function(_, target)
        local tab = type(target) == "table" and target.tab or nil
        if tab and UI.pageView(tab) then UI.setView(tab); return true end
        return false
    end)
end
