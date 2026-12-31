-- LevelStats (GF-052-A, owner 2026-12-26 「統計不同等級的數量」): how many
-- characters of the guild are at each level band, and how many of them are
-- online, from the roster alone (nobody needs the toolkit). A click on a
-- band shows only that band on the roster page; the page says so in its
-- bottom row (「只看等級 50～59」 with 取消) and 清除 clears it too.
--
-- Counted are characters, as the guild roster lists them: every alt counts.
-- Alts.lua knows only the alts both sides confirmed (no guessing), so the
-- window adds that number as a note, never takes it off the counts.
-- The level cap is ns.MAX_LEVEL (Config.lua), the one place it is written.
-- Nothing is saved, sent or uploaded. No event of its own: the window is
-- redrawn when the roster page is (UI.refresh calls LS.redraw).

local _, ns = ...
local str = ns.str

local LS = {}
ns.LevelStats = LS

LS.WINDOW_NAME = "GreenFangToolkit_LevelStats"
LS.W, LS.ROW_H, LS.TOP = 440, 30, -84
LS.COL = { band = 16, n = 200, online = 310 }
LS.TITLE = ns.N_("等級統計")
LS.BUTTON_TEXT = ns.N_("等級統計")
LS.NOTE = ns.N_("算的是角色數，分身也各算一個。點一列，名冊只看那個等級。")
LS.ALTS_NOTE = ns.N_("其中 %d 個是雙方都在工具箱確認過的分身；沒確認的分不出來。")
LS.NO_ROSTER = ns.N_("名冊還沒載入，先到公會名冊按「更新」。")
LS.UNKNOWN = ns.N_("等級不明")
LS.TOTAL = ns.N_("合計")
LS.FILTER_TEXT = ns.N_("只看等級 %s")
LS.CANCEL = ns.N_("取消")
-- GF-070-A: in English at Locale.init (nothing changes in Chinese).
ns.Locale.register(LS, { "TITLE", "BUTTON_TEXT", "NOTE", "ALTS_NOTE", "NO_ROSTER", "UNKNOWN", "TOTAL", "FILTER_TEXT", "CANCEL" })

---------------------------------------------------------------------------
-- Counting (pure)
---------------------------------------------------------------------------

-- The bands, top first: { lo, hi, text }. 60 alone, then tens down to 1～9
-- (ns.MAX_LEVEL 60: 60, 50～59, 40～49, 30～39, 20～29, 10～19, 1～9).
function LS.bands(max)
    max = math.floor(tonumber(max) or ns.MAX_LEVEL or 60)
    if max < 1 then max = 1 end
    local out = { { lo = max, hi = max, text = tostring(max) } }
    local hi = max - 1
    while hi >= 1 do
        local lo = math.max(1, math.floor(hi / 10) * 10)
        out[#out + 1] = { lo = lo, hi = hi, text = lo == hi and tostring(lo) or ns.Lf("%d～%d", lo, hi) }
        hi = lo - 1
    end
    return out
end

local function levelOf(m)
    local l = type(m) == "table" and tonumber(m.level) or nil
    if not l or l < 1 then return nil end
    return math.floor(l)
end

-- Does member m fall in band b? (a level above the cap counts in the top band)
function LS.inBand(m, b, max)
    if type(b) ~= "table" then return true end
    local l = levelOf(m)
    if b.unknown then return l == nil end
    if not l then return false end
    max = max or ns.MAX_LEVEL or 60
    if b.lo >= max then return l >= b.lo end
    return l >= b.lo and l <= b.hi
end

-- { rows = { { lo, hi, text, n, online } ... }, unknown = { n, online },
--   total = { n, online }, alts = confirmed alts (nil: Alts not loaded) }.
LS.counted = 0 -- passes over a roster (tests)
function LS.count(members, max)
    max = max or ns.MAX_LEVEL or 60
    LS.counted = LS.counted + 1
    local rows = LS.bands(max)
    for _, b in ipairs(rows) do b.n, b.online = 0, 0 end
    local unknown = { n = 0, online = 0, unknown = true, text = LS.UNKNOWN }
    local total = { n = 0, online = 0 }
    local alts = ns.Alts and ns.Alts.mainOf and 0 or nil
    for _, m in ipairs(type(members) == "table" and members or {}) do
        if type(m) == "table" then
            local l, row = levelOf(m), unknown
            if l then
                if l >= max then row = rows[1]
                else
                    for i = 2, #rows do if l >= rows[i].lo and l <= rows[i].hi then row = rows[i]; break end end
                end
            end
            local on = m.online == true
            row.n = row.n + 1
            total.n = total.n + 1
            if on then row.online = row.online + 1; total.online = total.online + 1 end
            if alts and str(m.guid) ~= "" then
                local okA, main = pcall(ns.Alts.mainOf, m.guid)
                if okA and main then alts = alts + 1 end
            end
        end
    end
    return { rows = rows, unknown = unknown, total = total, alts = alts }
end

---------------------------------------------------------------------------
-- The roster filter (UI.filters.levelBand)
---------------------------------------------------------------------------

function LS.band() return ns.UI and ns.UI.filters and ns.UI.filters.levelBand or nil end

function LS.bandText(b)
    if not b then return "" end
    return b.unknown and LS.UNKNOWN or str(b.text)
end

-- Show only band b on the roster (nil: everyone again). The 「等級 N 以上」
-- of 更多篩選 stays as it is: both apply.
function LS.setBand(b)
    local UI = ns.UI
    if not (UI and UI.filters) then return nil end
    if b then b = { lo = b.lo, hi = b.hi, text = b.text, unknown = b.unknown } end
    UI.filters.levelBand = b
    LS.refreshIndicator()
    if UI.refreshFor and ns.Framework.isModuleShown("roster") then UI.refreshFor(b and "等級統計" or "取消等級篩選", true) end
    LS.redraw()
    return b
end

local function sameBand(a, b)
    return a and b and a.lo == b.lo and a.hi == b.hi and (a.unknown == true) == (b.unknown == true)
end
-- A click on a row: that band; on the band already shown: everyone again.
function LS.pick(b)
    if sameBand(LS.band(), b) then return LS.setBand(nil) end
    return LS.setBand(b)
end

---------------------------------------------------------------------------
-- The roster page's bottom row: [等級統計] and, while a band is shown,
-- 「只看等級 …」 [取消]. Left end of the row; the guild buttons stay right.
---------------------------------------------------------------------------

local c = { rows = {} }
LS.c = c

function LS.buildRosterButtons(page)
    local O = ns.OrdersUI
    local y = ns.UI.BOTTOM_Y or 12
    c.page = page
    c.open = O.textButton(page, LS.BUTTON_TEXT, function() LS.toggle() end)
    c.open:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 20, y)
    ns.UI.levelStatsButton = c.open
    -- GF-061-A: the 龍火護符 button is gone (D-038: it is in the list, 更多篩選
    -- and the right-click menu); 團本意願 is right of 等級統計.
    local x = 20 + c.open.gfWidth + 10
    -- GF-060-A: 團本意願 (RaidWishUI, loaded later).
    if ns.RaidWishUI and ns.RaidWishUI.buildRosterButton then
        local b = ns.RaidWishUI.buildRosterButton(page, x, y)
        if b then x = x + b.gfWidth + 10 end
    end
    -- GF-065-A: 重要道具 right of 團本意願 (KeyItemsUI, loaded later).
    if ns.KeyItemsUI and ns.KeyItemsUI.buildRosterButton then
        local b = ns.KeyItemsUI.buildRosterButton(page, x, y)
        if b then x = x + b.gfWidth + 10 end
    end
    c.filterX = x
    c.filter = ns.freeText(page:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    c.filter:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", x, y + 7)
    ns.setTextColor(c.filter, "gold")
    c.cancel = O.textButton(page, LS.CANCEL, function() LS.setBand(nil) end)
    LS.refreshIndicator()
    return c.open
end

function LS.refreshIndicator()
    if not c.filter then return end
    local b = LS.band()
    if not b then
        c.filter:SetText(""); c.filter:Hide(); c.cancel:Hide()
        return
    end
    c.filter:SetText(ns.Lf(LS.FILTER_TEXT, LS.bandText(b)))
    c.filter:Show()
    c.cancel:ClearAllPoints()
    c.cancel:SetPoint("BOTTOMLEFT", c.page, "BOTTOMLEFT", c.filterX + ns.labelWidth(c.filter:GetText()) + 8, ns.UI.BOTTOM_Y or 12)
    c.cancel:Show()
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function text(parent, font, x, y, w, justify)
    local fs = ns.freeText(parent:CreateFontString(nil, "ARTWORK", font))
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(w); fs:SetJustifyH(justify or "LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

local NROWS = 10 -- 7 bands of a 60 cap, 等級不明, 合計, one spare
function LS.window() return c.win end

local function build()
    local H = LS.TOP - 30 + (NROWS + 1) * -LS.ROW_H
    local f = ns.popupWindow(LS.WINDOW_NAME, LS.W, -H + 96)
    f:SetPoint("CENTER", 0, 40)
    f:EnableMouse(true)
    ns.Widgets.draggable(f) -- GF-067-A: drag it; back in place when opened again
    ns.exclusivePopup(f)
    if f.TitleText then f.TitleText:SetText(LS.TITLE) end
    local W = LS.W - 40
    f.note = text(f, ns.DISABLED_FONT, 20, -44, W)
    if f.note.SetWordWrap then f.note:SetWordWrap(true) end
    f.note:SetText(LS.NOTE)
    local C = LS.COL
    f.heads = {
        text(f, ns.FIELD_FONT, 20 + C.band, LS.TOP, 150),
        text(f, ns.FIELD_FONT, 20 + C.n, LS.TOP, 90, "RIGHT"),
        text(f, ns.FIELD_FONT, 20 + C.online, LS.TOP, 90, "RIGHT"),
    }
    f.heads[1]:SetText(ns.L("等級")); f.heads[2]:SetText(ns.L("角色")); f.heads[3]:SetText(ns.L("在線"))
    for i = 1, NROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(W, LS.ROW_H)
        r:SetPoint("TOPLEFT", f, "TOPLEFT", 20, LS.TOP - 28 - (i - 1) * LS.ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        ns.stripe(r.bg, i)
        if r.SetHighlightTexture then r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD") end
        local function col(x, w, j)
            local fs = text(r, ns.LABEL_FONT, x, 0, w, j)
            fs:ClearAllPoints(); fs:SetPoint("LEFT", r, "LEFT", x, 0)
            return fs
        end
        r.band = col(C.band, 170)
        r.n = col(C.n, 90, "RIGHT")
        r.online = col(C.online, 90, "RIGHT")
        r:SetScript("OnClick", function(self) if self.band_ then LS.pick(self.band_) end end)
        c.rows[i] = r
    end
    f.alts = text(f, ns.DISABLED_FONT, 20, LS.TOP - 28 - NROWS * LS.ROW_H - 6, W)
    f.none = text(f, ns.LABEL_FONT, 20, LS.TOP - 40, W)
    f.clear = ns.OrdersUI.textButton(f, ns.N_("取消篩選"), function() LS.setBand(nil) end)
    f.clear:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 16)
    f.close = ns.OrdersUI.textButton(f, ns.N_("關閉"), function() f:Hide() end, 96)
    f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f:Hide()
    c.win = f
    return f
end

function LS.open()
    local f = c.win or build()
    f:Show()
    LS.redraw()
    return f
end
function LS.toggle()
    if c.win and c.win:IsShown() then c.win:Hide(); return nil end
    return LS.open()
end

local function fill(r, b, isTotal)
    local shown = LS.band()
    local on = not isTotal and sameBand(shown, b)
    r.band_ = (not isTotal) and b or nil
    r.band:SetText((isTotal and LS.TOTAL or LS.bandText(b)) .. (on and ns.L("（名冊只看這些）") or ""))
    r.n:SetText(tostring(b.n))
    r.online:SetText(tostring(b.online))
    local col = (isTotal or on) and "gold" or (b.n == 0 and "disabled" or "white")
    for _, fs in ipairs({ r.band, r.n, r.online }) do ns.setTextColor(fs, col) end
    if r.EnableMouse then r:EnableMouse(not isTotal) end
    r:Show()
end

LS.last = nil -- the last count drawn (tests, 同步與診斷)
function LS.redraw()
    local f = c.win
    if not (f and f:IsShown()) then return end
    local s = ns.Roster.current()
    if not s then
        for _, r in ipairs(c.rows) do r:Hide() end
        for _, h in ipairs(f.heads) do h:Hide() end
        f.none:SetText(LS.NO_ROSTER); f.none:Show(); f.alts:SetText("")
        LS.last = nil
        return
    end
    f.none:Hide()
    for _, h in ipairs(f.heads) do h:Show() end
    local n = LS.count(s.members)
    LS.last = n
    local i = 0
    for _, b in ipairs(n.rows) do
        i = i + 1
        if c.rows[i] then fill(c.rows[i], b) end
    end
    if n.unknown.n > 0 then i = i + 1; if c.rows[i] then fill(c.rows[i], n.unknown) end end
    i = i + 1
    if c.rows[i] then fill(c.rows[i], n.total, true) end
    for j = i + 1, #c.rows do c.rows[j]:Hide() end
    f.alts:SetText((n.alts and n.alts > 0) and ns.Lf(LS.ALTS_NOTE, n.alts) or "")
    if LS.band() then f.clear:Show() else f.clear:Hide() end
end

-- 同步與診斷: one line, no names.
function LS.diagText()
    local s = ns.Roster.current()
    if not s then return "名冊還沒載入" end
    local n = LS.count(s.members)
    local parts = {}
    for _, b in ipairs(n.rows) do parts[#parts + 1] = b.text .. "：" .. b.n end
    if n.unknown.n > 0 then parts[#parts + 1] = LS.UNKNOWN .. "：" .. n.unknown.n end
    local b = LS.band()
    return string.format("最高等級 %d｜%s｜合計 %d（在線 %d）｜名冊等級篩選：%s", ns.MAX_LEVEL or 60, table.concat(parts, "、"),
        n.total.n, n.total.online, b and LS.bandText(b) or "無")
end
