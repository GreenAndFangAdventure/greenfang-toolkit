-- KeyItemsUI (GF-065-A, owner D-038 修正 2026-12-30 「我不喜歡龍火護符這樣讓
-- 欄位偏移／且我評估未來搞不好會有其他的重要道具也要能夠納入」): the 重要道具
-- window, opened by the roster page's button right of 團本意願. It is the
-- 龍火護符 window of 0.16.71 (AttuneUI) made for every key item of
-- Attune.GATES:
--   * top: 道具 [the item ▼] (a menu of Attune.GATES; shown with one item
--     too, so it reads as a choice), the intro, 誰可以標記別人 (the setting
--     in force for everybody; a button for the guild master: the same
--     AttuneRank menu as the roster's right-click);
--   * the counts 有 / 沒有 / 還沒標 (Attune.shownOf: 任務做完但身上沒有 is
--     沒有), a click shows only those; 最高等級 only, or 全部等級;
--   * 搜尋, 只看在線; the members: 名字, 等級, 狀態, 從哪裡知道, and 有 /
--     沒有 / 清除 in one click each (no confirmation; 復原 below takes the
--     last one back). Who may not mark a row sees its buttons grey, and the
--     line under the list says why;
--   * no 分享 box (個人頁面 has it: one hint line), no 任務怎麼做 (冒險指南).
-- The data is Attune's (stateOf, mark, undo, view): nothing new is saved
-- or sent. Rows are made once; draw() only sets text and shows / hides.
-- The window drags (as RaidWishUI) and fits a small screen (Theme T.fit,
-- like every popup window).

local _, ns = ...
local str = ns.str
local L, Lf, N_ = ns.L, ns.Lf, ns.N_ -- GF-070-A: the toolkit's language

local UI = {}
ns.KeyItemsUI = UI
local function At() return ns.Attune end
local function O() return ns.OrdersUI end

UI.WINDOW_NAME = "GreenFangToolkit_KeyItems"
UI.W, UI.H, UI.ROW_H, UI.ROWS = 900, 700, 32, 12
UI.Y = { item = -40, intro = -78, counts = -104, scope = -140, rank = -140, search = -172 }
UI.LIST_Y = -220
-- GF-072-A (D-041 rule 7): 定位 icons first (main bright, can fainter, words on mouse-over).
UI.COL = { roles = 8, name = 68, level = 220, state = 280, src = 400, marks = 640 }
UI.MARK_W = 60
UI.BUTTON_TEXT = N_("重要道具")
UI.ITEM_LABEL = N_("道具")
UI.INTRO = N_("誰有%s（%s）。有裝工具箱的人自動回報，其他人由有權限的人標記；每個人也能標自己。")
UI.INTRO_NO_RAID = N_("誰有%s。有裝工具箱的人自動回報，其他人由有權限的人標記；每個人也能標自己。")
UI.NO_ROSTER = N_("名冊還沒載入，先到公會名冊按「更新」。")
UI.NONE = N_("沒有符合的會友。")
-- GF-067-A (as 配方 / 冒險業務): the list empty because of 有／沒有／還沒標, 搜尋
-- or 只看在線: say so, and 「清除篩選」 (全部等級 and the chosen 道具 stay).
UI.NONE_FILTERED = N_("目前的篩選沒有符合的會友")
UI.CLEAR = N_("清除篩選")
UI.MORE = N_("還有 %d 位，用滑鼠滾輪往下看")
UI.ALL_LEVELS = N_("全部等級")
UI.ONLINE = N_("只看在線")
UI.SELF_HINT = N_("分享自己的狀態：到個人頁面設定")
UI.RANK_LABEL = N_("誰可以標記別人：")
UI.RANK_BUTTON = N_("誰可以標記別人")
UI.WHY_NOT = N_("灰色按鈕：只有會長、審核幹部和會長選的階級以上可以標記別人；你可以標自己。")
UI.WHY_AUTO = N_("灰色按鈕：本人工具箱回報的，不能手動改。")
UI.MARK_TIP_NO = N_("只有會長、審核幹部和會長選的階級以上可以標記別人")
UI.MARK_TIP_AUTO = N_("本人工具箱回報，不能手動改")
UI.HEADS = { N_("定位"), N_("會友"), N_("等級"), N_("狀態"), N_("從哪裡知道"), N_("標記") }

-- GF-070-A: in English (nothing changes in Chinese).
ns.Locale.register(UI, { "BUTTON_TEXT", "ITEM_LABEL", "INTRO", "INTRO_NO_RAID", "NO_ROSTER", "NONE", "NONE_FILTERED",
    "CLEAR", "MORE", "ALL_LEVELS", "ONLINE", "SELF_HINT", "RANK_LABEL", "RANK_BUTTON", "WHY_NOT", "WHY_AUTO",
    "MARK_TIP_NO", "MARK_TIP_AUTO" })
ns.Locale.register(UI.HEADS)

local c = { rows = {}, counts = {}, offset = 0 }
UI.c = c
-- gate: the code of the chosen key item (nil = the first of Attune.GATES).
UI.opts = { gate = nil, allLevels = false, state = nil, query = "", online = false }

local function text(parent, font, x, y, w, justify)
    local fs = ns.freeText(parent:CreateFontString(nil, "ARTWORK", font))
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(w); fs:SetJustifyH(justify or "LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

-- The chosen key item (one of Attune.GATES; the first when the code is gone).
function UI.gate()
    local A = At()
    return (UI.opts.gate and A.byCode[UI.opts.gate]) or A.GATES[1]
end

---------------------------------------------------------------------------
-- The roster page's button (LevelStats.buildRosterButtons places it)
---------------------------------------------------------------------------

function UI.buildRosterButton(page, x, y)
    c.open = O().textButton(page, UI.BUTTON_TEXT, function() UI.toggle() end)
    c.open:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", x, y)
    ns.UI.keyItemsButton = c.open
    return c.open
end

---------------------------------------------------------------------------
-- The list: Attune.view over the level scope, then the shown answers
---------------------------------------------------------------------------

-- Returns rows { m, a, st, shown }, counts { have, none, unknown, total }
-- (the three the roster shows, over the level scope before the other
-- filters), ready (roster known).
function UI.view()
    local A = At()
    local v = A.view({ gate = UI.gate().code, allLevels = UI.opts.allLevels, query = UI.opts.query, online = UI.opts.online })
    local out = { rows = {}, counts = { have = 0, none = 0, unknown = 0, total = v.counts.total }, ready = v.ready }
    for _, k in ipairs(A.ORDER) do
        local s = A.shownOf(k)
        out.counts[s] = out.counts[s] + (v.counts[k] or 0)
    end
    for _, e in ipairs(v.rows) do
        e.shown = A.shownOf(e.st.state)
        if not UI.opts.state or UI.opts.state == e.shown then out.rows[#out.rows + 1] = e end
    end
    return out
end

---------------------------------------------------------------------------
-- Marks
---------------------------------------------------------------------------

local function say(t) c.result:SetText(t or "") end

-- May I press 有 / 沒有 / 清除 on this row? false, why (the tooltip words).
function UI.mayMark(e)
    if not e then return false, nil end
    if e.st.src == "auto" then return false, UI.MARK_TIP_AUTO end
    if not At().canMark(e.a) then return false, UI.MARK_TIP_NO end
    return true
end

function UI.press(row, s)
    local e = row and row.entry
    if not e then return nil end
    local may = UI.mayMark(e)
    if not may then return "no-authority" end
    local g = UI.gate()
    local r = At().mark(e.a, s, g.code)
    say(ns.UI.markResultText(r, e.a, s, g))
    UI.draw()
    return r
end

function UI.pressUndo()
    local r, a = At().undo()
    say(ns.UI.undoResultText(r, a))
    UI.draw()
    return r
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

-- 道具 ▼: every key item of Attune.GATES; the chosen one says （目前）.
function UI.itemMenuItems()
    local items = { { text = UI.ITEM_LABEL, header = true } }
    local cur = UI.gate()
    for _, g in ipairs(At().GATES) do
        local code = g.code
        items[#items + 1] = { text = L(g.name) .. (g == cur and L("（目前）") or ""), key = "keyitem-" .. code,
            fn = function() UI.choose(code) end }
    end
    return items
end
function UI.choose(code)
    if not At().byCode[code] then return nil end
    UI.opts.gate = code
    UI.opts.state = nil
    c.offset = 0
    say("")
    local g = UI.gate()
    if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then pcall(C_Item.RequestLoadItemDataByID, g.item) end
    UI.draw()
    return g
end

-- 誰可以標記別人 (the guild master): AttuneRank's menu, the same as the roster's.
function UI.openRank()
    local R = ns.AttuneRank
    if not (R and ns.Bank and ns.Bank.canManage()) then return nil end
    local items = R.menuItems(function(res) say(R.RESULT[res] or tostring(res)); UI.draw() end)
    if #items == 0 then return nil end
    return ns.showMenu(c.rank, items)
end

local function markTip(b)
    if not (GameTooltip and b.tip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:AddLine(b.tip, 1, 1, 1, true)
    GameTooltip:Show()
end

local function build()
    local f = ns.popupWindow(UI.WINDOW_NAME, UI.W, UI.H)
    f:SetPoint("CENTER", 0, 20)
    ns.Widgets.draggable(f) -- GF-067-A (was RaidWishUI.movable): back in place when opened again
    ns.exclusivePopup(f)
    if f.TitleText then f.TitleText:SetText(UI.BUTTON_TEXT) end
    local W = ns.Widgets
    local X, Y = 20, UI.Y
    -- 道具 [item ▼]
    c.itemLabel = text(f, ns.FIELD_FONT, X, Y.item - 6, 50)
    c.itemLabel:SetText(UI.ITEM_LABEL)
    c.item = O().textButton(f, L("龍火護符") .. " ▼", function(self) ns.showMenu(self, UI.itemMenuItems()) end, 180)
    c.item:SetPoint("TOPLEFT", f, "TOPLEFT", X + 50, Y.item)
    c.intro = text(f, ns.DISABLED_FONT, X, Y.intro, UI.W - 40)
    -- The counts: a click shows only those, again: everyone.
    local x = X
    for _, k in ipairs(At().SHOWN_ORDER) do
        local b = O().textButton(f, L(At().SHOWN_TEXT[k]) .. " 9999", function() UI.toggleState(k) end)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, Y.counts)
        b.state = k
        c.counts[k] = b
        x = x + b.gfWidth + 10
    end
    c.allLevels = ns.checkBox(f, UI.ALL_LEVELS, x + 10, Y.counts, function(on) UI.opts.allLevels = on; c.offset = 0; UI.draw() end)
    c.scope = text(f, ns.DISABLED_FONT, X, Y.scope, 400)
    -- 誰可以標記別人: the setting for everybody; the button for the guild master.
    c.rankText = text(f, ns.DISABLED_FONT, 440, Y.rank, 280)
    c.rank = O().textButton(f, UI.RANK_BUTTON, function() UI.openRank() end, 140)
    c.rank:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, Y.rank + 8)
    local sl = text(f, ns.FIELD_FONT, X, Y.search - 6, 50)
    sl:SetText(L("搜尋"))
    c.search = ns.Theme.editBox(f)
    c.search:SetSize(160, ns.BUTTON_H)
    c.search:SetPoint("TOPLEFT", f, "TOPLEFT", X + 50, Y.search)
    c.search:SetAutoFocus(false)
    if c.search.SetMaxLetters then c.search:SetMaxLetters(24) end
    c.search:SetScript("OnTextChanged", function(self) UI.opts.query = str(self:GetText()); c.offset = 0; UI.draw() end)
    c.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    c.online = ns.checkBox(f, UI.ONLINE, X + 240, Y.search, function(on) UI.opts.online = on; c.offset = 0; UI.draw() end)
    c.heads = {}
    local cols = { UI.COL.roles, UI.COL.name, UI.COL.level, UI.COL.state, UI.COL.src, UI.COL.marks }
    for i, h in ipairs(UI.HEADS) do
        c.heads[i] = text(f, ns.FIELD_FONT, X + cols[i], UI.LIST_Y + 24, 200)
        c.heads[i]:SetText(h)
    end
    local rowW = UI.W - 40 - W.SCROLL_W - W.SCROLL_GAP
    c.marks = {}
    for i = 1, UI.ROWS do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(rowW, UI.ROW_H)
        r:SetPoint("TOPLEFT", f, "TOPLEFT", X, UI.LIST_Y - (i - 1) * UI.ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        ns.stripe(r.bg, i)
        local function col(cx, w)
            local fs = text(r, ns.LABEL_FONT, cx, 0, w)
            fs:ClearAllPoints(); fs:SetPoint("LEFT", r, "LEFT", cx, 0)
            return fs
        end
        r.roles = ns.RosterPick.roleIcons(r, 16)
        r.roles:SetPoint("LEFT", r, "LEFT", UI.COL.roles, 0)
        r.name = col(UI.COL.name, UI.COL.level - UI.COL.name - 8)
        r.level = col(UI.COL.level, UI.COL.state - UI.COL.level - 8)
        r.state = col(UI.COL.state, UI.COL.src - UI.COL.state - 8)
        r.src = col(UI.COL.src, UI.COL.marks - UI.COL.src - 8)
        r.buttons = {}
        local bx = UI.COL.marks
        for _, s in ipairs({ "y", "n", "c" }) do
            local b = ns.Theme.button(r, ns.UI.AMULET_MARK[s], UI.MARK_W, ns.BUTTON_H)
            b:SetPoint("LEFT", r, "LEFT", bx, 0)
            b:SetScript("OnClick", function() UI.press(r, s) end)
            -- Greyed buttons still tell why under the mouse.
            if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
            b:SetScript("OnEnter", markTip)
            b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            b.mark = s
            r.buttons[s] = b
            c.marks[#c.marks + 1] = b
            bx = bx + UI.MARK_W + 6
        end
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, delta) UI.scroll(delta) end)
        c.rows[i] = r
    end
    c.bar = W.scrollBar(f, UI.ROWS * UI.ROW_H, function(o) c.offset = o; UI.drawRows() end)
    c.bar:SetPoint("TOPLEFT", f, "TOPLEFT", X + rowW + W.SCROLL_GAP, UI.LIST_Y)
    c.more = text(f, ns.DISABLED_FONT, X, UI.LIST_Y - UI.ROWS * UI.ROW_H - 4, 400)
    c.why = text(f, ns.DISABLED_FONT, X, UI.LIST_Y - UI.ROWS * UI.ROW_H - 26, UI.W - 40)
    c.none = text(f, ns.LABEL_FONT, X, UI.LIST_Y - 10, UI.W - 40)
    c.clear = O().textButton(f, UI.CLEAR, function() UI.clearFilters() end)
    c.clear:SetPoint("TOPLEFT", f, "TOPLEFT", X, UI.LIST_Y - 40)
    c.clear:Hide()
    c.undo = O().textButton(f, ns.UI.AMULET_UNDO, UI.pressUndo, 80)
    c.undo:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X, 16)
    c.result = text(f, ns.LABEL_FONT, X + 96, 0, 360)
    c.result:ClearAllPoints(); c.result:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X + 96, 22)
    c.hint = text(f, ns.DISABLED_FONT, 0, 0, 260)
    c.hint:ClearAllPoints(); c.hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X + 470, 22)
    c.hint:SetText(UI.SELF_HINT)
    c.close = O().textButton(f, N_("關閉"), function() f:Hide() end, 96)
    c.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f:Hide()
    c.win = f
    return f
end
function UI.window() return c.win end

function UI.open(code)
    local f = c.win or build()
    if code and At().byCode[code] then UI.opts.gate = code end
    local g = UI.gate()
    if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then pcall(C_Item.RequestLoadItemDataByID, g.item) end
    f:Show()
    UI.draw()
    return f
end
function UI.toggle()
    if c.win and c.win:IsShown() then c.win:Hide(); return nil end
    return UI.open()
end

function UI.toggleState(k)
    UI.opts.state = UI.opts.state ~= k and k or nil
    c.offset = 0
    UI.draw()
end

function UI.scroll(delta)
    c.offset = c.offset - (tonumber(delta) or 0)
    UI.drawRows()
end

local SHOWN_COLOR = { have = "good", none = "white", unknown = "disabled" }
function UI.drawRows()
    local list = c.list or {}
    c.offset = math.max(0, math.min(c.offset, #list - UI.ROWS))
    local A = At()
    for i, r in ipairs(c.rows) do
        local e = list[c.offset + i]
        r.entry = e
        if e then
            local nm = A.nameOf(e.a)
            r.name:SetText(nm ~= "?" and nm or ns.shortName(e.m.name))
            ns.RosterPick.colorName(r.name, e.m) -- GF-072-A: class colour, darker offline
            r.roles.set(e.m.guid)
            r.level:SetText(tostring(tonumber(e.m.level) or "?"))
            r.state:SetText(L(A.SHOWN_TEXT[e.shown]))
            ns.setTextColor(r.state, SHOWN_COLOR[e.shown])
            r.src:SetText(ns.UI.amuletSourceText(e.st))
            -- Seen by everybody; grey where I may not (the tooltip and the line below say why).
            local may, why = UI.mayMark(e)
            for _, b in pairs(r.buttons) do
                b.tip = why
                b:SetEnabled(may)
                b:Show()
            end
            r:Show()
        else
            r:Hide()
        end
    end
    local rest = #list - c.offset - UI.ROWS
    c.more:SetText(rest > 0 and Lf(UI.MORE, rest) or "")
    c.bar.sync(c.offset, #list, UI.ROWS)
end

-- The line under the list: why some buttons are grey (only when some are).
function UI.whyText(list)
    local noAuth, auto = false, false
    for _, e in ipairs(list or {}) do
        local may, why = UI.mayMark(e)
        if not may then
            if why == UI.MARK_TIP_AUTO then auto = true else noAuth = true end
        end
    end
    if noAuth then return UI.WHY_NOT end
    if auto then return UI.WHY_AUTO end
    return ""
end

UI.lastView = nil -- tests
function UI.draw()
    local f = c.win
    if not (f and f:IsShown()) then return end
    local A = At()
    local g = UI.gate()
    c.item:SetText(L(g.name) .. " ▼")
    local name = L(A.itemName(g))
    c.intro:SetText(g.raid and Lf(UI.INTRO, name, L(g.raid)) or Lf(UI.INTRO_NO_RAID, name))
    ns.Locale.fit(c.intro, UI.W - 40)
    local v = UI.view()
    UI.lastView = v
    c.list = v.rows
    for _, k in ipairs(A.SHOWN_ORDER) do
        local b = c.counts[k]
        b:SetText(L(A.SHOWN_TEXT[k]) .. " " .. v.counts[k])
        ns.Theme.setSelected(b, UI.opts.state == k)
    end
    c.allLevels.set(UI.opts.allLevels)
    c.online.set(UI.opts.online)
    c.scope:SetText(UI.opts.allLevels and Lf("全部等級共 %d 人", v.counts.total)
        or Lf("只算 %d 級，共 %d 人（勾「全部等級」看每個人）", ns.MAX_LEVEL or 60, v.counts.total))
    ns.Locale.fit(c.scope, 400)
    local R = ns.AttuneRank
    c.rankText:SetText(R and (UI.RANK_LABEL .. L(R.summary())) or "")
    ns.Locale.fit(c.rankText, 280)
    if R and ns.Bank and ns.Bank.canManage() then c.rank:Show() else c.rank:Hide() end
    c.undo:SetEnabled(#A.undoList() > 0)
    if not v.ready then
        c.none:SetText(UI.NO_ROSTER); c.none:Show()
    elseif #v.rows == 0 then
        c.none:SetText(UI.anyFilter() and UI.NONE_FILTERED or UI.NONE); c.none:Show()
    else
        c.none:Hide()
    end
    if v.ready and #v.rows == 0 and UI.anyFilter() then c.clear:Show() else c.clear:Hide() end
    for _, h in ipairs(c.heads) do if #v.rows > 0 then h:Show() else h:Hide() end end
    c.why:SetText(UI.whyText(v.rows))
    UI.drawRows()
end

-- GF-067-A: a filter that can leave the list empty is on.
function UI.anyFilter()
    local o = UI.opts
    return o.state ~= nil or str(o.query) ~= "" or o.online == true
end
-- 清除篩選: 有／沒有／還沒標 back to everyone, the search empty, 只看在線 off.
function UI.clearFilters()
    UI.opts.state, UI.opts.query, UI.opts.online = nil, "", false
    c.offset = 0
    if c.search and c.search.SetText then c.search:SetText("") end
    UI.draw()
end

-- 同步與診斷: one line without names.
function UI.diagText()
    local A = At()
    if not A then return "沒有龍火護符模組" end
    local names = {}
    for _, g in ipairs(A.GATES) do names[#names + 1] = g.name end
    local shown = c.win and c.win:IsShown()
    local v = shown and UI.lastView or nil
    return string.format("道具 %d 種（%s）｜目前：%s｜視窗：%s%s｜篩選：%s｜%s",
        #A.GATES, table.concat(names, "、"), UI.gate().name, shown and "開著" or "關著",
        v and string.format("（有 %d、沒有 %d、還沒標 %d，列出 %d）", v.counts.have, v.counts.none, v.counts.unknown, #v.rows) or "",
        UI.opts.state and A.SHOWN_TEXT[UI.opts.state] or "全部",
        UI.opts.allLevels and "全部等級" or string.format("只算 %d 級", ns.MAX_LEVEL or 60))
end

At().onChange(function() if c.win and c.win:IsShown() then UI.draw() end end)
