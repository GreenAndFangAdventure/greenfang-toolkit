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
-- shown names in a selected box: Ctrl+C, no whispers in 1A).
-- Times are the server's (RaidWish.wallOf; 時間來源待探測確認).

local _, ns = ...
local str = ns.str

local UI = {}
ns.RaidWishUI = UI
local function RW() return ns.RaidWish end
local function Rk() return ns.RaidWish.Rank end

UI.WINDOW_NAME = "GreenFangToolkit_RaidWish"
UI.EDIT_NAME = "GreenFangToolkit_RaidWishEdit"
UI.COPY_NAME = "GreenFangToolkit_RaidWishCopy"
UI.W, UI.H, UI.ROW_H, UI.ROWS = 960, 790, 28, 7
UI.BUTTON_TEXT = "團本意願"
UI.CELL_W, UI.CELL_H = 12, 13
UI.GRID_X, UI.GRID_Y = 60, -318
UI.LIST_Y = -560
UI.COL = { name = 8, role = 190, self = 250, mgr = 540, buttons = 800 }
UI.INTRO = "想去哪幾座團本、每週什麼時間可以（伺服器時間，所有團本共用）。有裝工具箱的人自己填；團本管理者可以幫沒裝的人設定，兩邊分開顯示。"
UI.NO_ROSTER = "名冊還沒載入，先到公會名冊按「更新」。"
UI.NONE = "還沒有人設定團本意願。"
UI.MORE = "還有 %d 位，用滑鼠滾輪往下看"
UI.RESULT = { ["no-authority"] = "只有團本管理者可以設定別人", roster = "名冊還沒載入", ["not-found"] = "這個人不在名冊上",
    same = "沒有改變", none = "沒有可以復原的設定", bad = "無法設定", many = "時段太多（最多 14 段）", unknown = "還沒讀到角色資料" }
UI.ROLE_WORD = { t = "坦", h = "補", d = "輸出" }

local c = { rows = {}, raidBoxes = {}, raidButtons = {}, cells = {} }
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
-- Adding a slot: 星期 -> 開始 (hour) -> :00 / :30 -> 長度 (menus)
---------------------------------------------------------------------------

UI.LENGTHS = { 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 16, 20, 24, 48 } -- half hours
local function lengthText(l)
    local h = l / 2
    return (h % 1 == 0) and string.format("%d 小時", h) or string.format("%.1f 小時", h)
end
-- onPick({ d, s, l }) once all four are chosen.
function UI.slotMenu(owner, onPick)
    local items = { { text = "星期幾（伺服器時間）", header = true } }
    for _, d in ipairs({ 1, 2, 3, 4, 5, 6, 0 }) do
        items[#items + 1] = { text = "星期" .. RW().WEEKDAY[d], fn = function()
            local hours = { { text = "星期" .. RW().WEEKDAY[d] .. "：幾點開始", header = true } }
            for h = 0, 23 do
                hours[#hours + 1] = { text = string.format("%02d 點", h), fn = function()
                    ns.showMenu(owner, {
                        { text = string.format("%02d:00", h), fn = function() UI.lengthMenu(owner, d, h * 2, onPick) end },
                        { text = string.format("%02d:30", h), fn = function() UI.lengthMenu(owner, d, h * 2 + 1, onPick) end },
                    })
                end }
            end
            ns.showMenu(owner, hours)
        end }
    end
    ns.showMenu(owner, items)
    return items
end
function UI.lengthMenu(owner, d, s, onPick)
    local items = { { text = "星期" .. RW().WEEKDAY[d] .. " " .. RW().halfText(s) .. " 起，可以多久", header = true } }
    for _, l in ipairs(UI.LENGTHS) do
        items[#items + 1] = { text = lengthText(l) .. "（到 " .. RW().halfText(s + l) .. (s + l > RW().DAY and "，隔天" or "") .. "）",
            fn = function() onPick({ d = d, s = s, l = l }) end }
    end
    ns.showMenu(owner, items)
    return items
end
-- 移除一段: a menu of the slots.
function UI.removeMenu(owner, slots, onRemove)
    if #slots == 0 then return nil end
    local items = { { text = "移除哪一段", header = true } }
    for i, sl in ipairs(slots) do
        items[#items + 1] = { text = RW().slotText(sl), fn = function() onRemove(i) end }
    end
    ns.showMenu(owner, items)
    return items
end

---------------------------------------------------------------------------
-- An editor: the raids, (我不去團本), (職責), the hours. Used for 我的設定
-- (each change is saved at once) and in the 團本管理者's 設定 popup.
---------------------------------------------------------------------------

local function buildEditor(parent, x, y, opts)
    local e = { boxes = {}, state = { raids = "", slots = {}, roles = "" } }
    e.raidLabel = text(parent, ns.FIELD_FONT, x, y - 6, 60)
    e.raidLabel:SetText("想去")
    local bx = x + 60
    for _, r in ipairs(RW().raids()) do
        local code = r.code
        local b = ns.checkBox(parent, r.name, bx, y, function(on)
            local set = e.state.raids:gsub(code, "")
            if on then set = set .. code end
            e.state.raids = RW().sortRaids(set)
            if on then e.state.noGo = nil end
            e.changed()
        end)
        b.code = code
        e.boxes[#e.boxes + 1] = b
        bx = bx + 28 + ns.labelWidth(r.name) + 24
    end
    if opts.noGo then
        e.noGo = ns.checkBox(parent, "我不去團本", bx + 10, y, function(on)
            e.state.noGo = on or nil
            e.changed()
        end)
    end
    local ry = y - 36
    e.roleLabel = text(parent, ns.FIELD_FONT, x, ry - 6, 60)
    e.roleLabel:SetText("職責")
    if opts.roles then
        -- The manager's form: main role (or none) for people without 職責定位.
        e.role = ns.choiceButton(parent, 140, x + 60, ry, function()
            return { { value = "", text = "不指定" }, { value = "t", text = "坦" }, { value = "h", text = "補" }, { value = "d", text = "輸出" } }
        end, function(v) e.state.roles = v or ""; e.changed() end, "不指定")
    else
        e.roleText = text(parent, ns.LABEL_FONT, x + 60, ry - 6, 420)
    end
    local ty = ry - 36
    e.timeLabel = text(parent, ns.FIELD_FONT, x, ty - 6, 150)
    e.timeLabel:SetText("每週可以的時間")
    e.slotsText = text(parent, ns.LABEL_FONT, x + 150, ty - 6, opts.slotsW or 460, true)
    e.add = O().textButton(parent, "+ 加一段", function(self)
        UI.slotMenu(self, function(sl)
            local list = {}
            for _, s in ipairs(e.state.slots) do list[#list + 1] = s end
            list[#list + 1] = sl
            local merged = RW().normalize(list)
            if not merged then e.say("many"); return end
            e.state.slots = merged
            e.changed()
        end)
    end)
    e.add:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 150 + (opts.slotsW or 460) + 10, ty)
    e.remove = O().textButton(parent, "移除一段", function(self)
        UI.removeMenu(self, e.state.slots, function(i)
            table.remove(e.state.slots, i)
            e.changed()
        end)
    end)
    e.remove:SetPoint("LEFT", e.add, "RIGHT", 8, 0)
    function e.set(st)
        e.state = { raids = st.raids or "", slots = st.slots or {}, noGo = st.noGo, roles = st.roles or "" }
        e.draw()
    end
    function e.draw()
        for _, b in ipairs(e.boxes) do b.set(not e.state.noGo and e.state.raids:find(b.code, 1, true) ~= nil) end
        if e.noGo then e.noGo.set(e.state.noGo) end
        if e.role then e.role.value = e.state.roles:sub(1, 1); e.role.refreshText() end
        local parts = {}
        for _, sl in ipairs(e.state.slots) do parts[#parts + 1] = RW().slotText(sl) end
        e.slotsText:SetText(#parts > 0 and table.concat(parts, "、") or "（還沒填）")
        if #e.state.slots > 0 then e.remove:Enable() else e.remove:Disable() end
    end
    function e.changed()
        e.draw()
        if opts.onChange then opts.onChange(e.state) end
    end
    function e.say(r) if opts.say then opts.say(r) end end
    return e
end
UI.buildEditor = buildEditor

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function say(r, done)
    if not c.result then return end
    c.result:SetText(r == "ok" and (done or "已儲存") or UI.RESULT[r] or tostring(r))
end
UI.say = say

-- The rank choice (團本管理者), top right; the same place as 龍火護符's 誰可以標記別人.
local function buildRank(f)
    local x, y = 470, -40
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
    c.rankLine = text(f, ns.LABEL_FONT, x + 100, y - 6, 190)
    c.rankNote = text(f, ns.DISABLED_FONT, x + 300, y - 6, 170)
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

local function cellColor(tex, n, max, mine)
    if not tex.SetColorTexture then return end
    if n <= 0 then tex:SetColorTexture(0.3, 0.3, 0.3, 0.25)
    else tex:SetColorTexture(0.25, 0.75, 0.3, 0.25 + 0.75 * (n / math.max(1, max))) end
end

local function build()
    local f = ns.popupWindow(UI.WINDOW_NAME, UI.W, UI.H)
    f:SetPoint("CENTER", 0, 10)
    f:EnableMouse(true)
    ns.exclusivePopup(f)
    if f.TitleText then f.TitleText:SetText(UI.BUTTON_TEXT) end
    local X = 20
    buildRank(f)
    c.intro = text(f, ns.DISABLED_FONT, X, -76, UI.W - 40, true)
    c.mineHead = text(f, ns.TITLE_FONT, X, -112, 300)
    c.mineHead:SetText("我的設定")
    c.editor = buildEditor(f, X, -138, { noGo = true, slotsW = 520,
        onChange = function(st) say(RW().setMine(st)); UI.draw() end, say = say })
    c.share = ns.checkBox(f, "分享給公會", X, -246, function(on) say(RW().setShare(on), on and "已分享" or "已停止分享（公會看到「沒分享」）"); UI.draw() end)
    c.clear = O().textButton(f, "清除我的設定", function() say(RW().clearMine(), "已清除"); UI.draw() end)
    c.clear:SetPoint("TOPLEFT", f, "TOPLEFT", X + 200, -246)
    -- 統計
    c.statHead = text(f, ns.TITLE_FONT, X, -290, 80)
    c.statHead:SetText("統計")
    local bx = X + 80
    for _, r in ipairs(RW().raids()) do
        local b = O().textButton(f, r.name .. " 999 ！99", function() UI.pickRaid(r.code) end)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", bx, -284)
        b.code = r.code
        b:SetScript("OnEnter", function(self) UI.raidTip(self) end)
        b:SetScript("OnLeave", hideTip)
        c.raidButtons[#c.raidButtons + 1] = b
        bx = bx + b.gfWidth + 8
    end
    c.hours = {}
    for h = 0, 23, 3 do
        local fs = text(f, ns.DISABLED_FONT, X + UI.GRID_X + h * 2 * UI.CELL_W - 4, UI.GRID_Y + 18, 40)
        fs:SetText(tostring(h))
        c.hours[#c.hours + 1] = fs
    end
    c.days = {}
    for d = 0, 6 do
        local fs = text(f, ns.LABEL_FONT, X, UI.GRID_Y - d * UI.CELL_H + 1, 50)
        fs:SetText(RW().WEEKDAY[d])
        c.days[d] = fs
        for h = 0, RW().DAY - 1 do
            local k = d * RW().DAY + h
            local cell = CreateFrame("Frame", nil, f)
            cell:SetSize(UI.CELL_W - 1, UI.CELL_H - 1)
            cell:SetPoint("TOPLEFT", f, "TOPLEFT", X + UI.GRID_X + h * UI.CELL_W, UI.GRID_Y - d * UI.CELL_H)
            cell.tex = cell:CreateTexture(nil, "ARTWORK"); cell.tex:SetAllPoints()
            cell.k = k
            cell:EnableMouse(true)
            cell:SetScript("OnEnter", function(self) UI.cellTip(self) end)
            cell:SetScript("OnLeave", hideTip)
            c.cells[k] = cell
        end
    end
    c.best = text(f, ns.LABEL_FONT, X, UI.GRID_Y - 7 * UI.CELL_H - 12, UI.W - 40, true)
    -- 名單
    c.listHead = text(f, ns.TITLE_FONT, X, -460, 80)
    c.listHead:SetText("名單")
    local sl = text(f, ns.FIELD_FONT, X + 80, -466, 50)
    sl:SetText("搜尋")
    c.search = ns.Theme.editBox(f)
    c.search:SetSize(150, ns.BUTTON_H)
    c.search:SetPoint("TOPLEFT", f, "TOPLEFT", X + 130, -460)
    c.search:SetAutoFocus(false)
    if c.search.SetMaxLetters then c.search:SetMaxLetters(24) end
    c.search:SetScript("OnTextChanged", function(self) UI.opts.query = str(self:GetText()); c.offset = 0; UI.draw() end)
    c.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local fx = X + 300
    for _, k in ipairs({ { "online", "只看在線" }, { "notool", "只看沒裝工具箱" }, { "mismatch", "只看不一致" } }) do
        local key = k[1]
        c[key] = ns.checkBox(f, k[2], fx, -460, function(on) UI.opts[key] = on; c.offset = 0; UI.draw() end)
        fx = fx + 28 + ns.labelWidth(k[2]) + 24
    end
    c.raidFilter = text(f, ns.DISABLED_FONT, X, -500, UI.W - 40)
    c.heads = {}
    local HEAD = { { "會友", UI.COL.name, 170 }, { "職責", UI.COL.role, 60 }, { "本人意願", UI.COL.self, 280 },
        { "管理者設定", UI.COL.mgr, 250 } }
    for i, h in ipairs(HEAD) do
        c.heads[i] = text(f, ns.FIELD_FONT, X + h[2], UI.LIST_Y + 24, h[3])
        c.heads[i]:SetText(h[1])
    end
    local W = ns.Widgets
    local rowW = UI.W - 40 - W.SCROLL_W - W.SCROLL_GAP
    c.offset = 0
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
        r.name = col(UI.COL.name, UI.COL.role - UI.COL.name - 8)
        r.role = col(UI.COL.role, UI.COL.self - UI.COL.role - 8)
        r.self = col(UI.COL.self, UI.COL.mgr - UI.COL.self - 8)
        r.mgr = col(UI.COL.mgr, UI.COL.buttons - UI.COL.mgr - 8)
        r.set = ns.Theme.button(r, "設定", 56, ns.BUTTON_H - 4)
        r.set:SetPoint("LEFT", r, "LEFT", UI.COL.buttons, 0)
        r.set:SetScript("OnClick", function() if r.entry then UI.openEdit(r.entry.a) end end)
        r.clr = ns.Theme.button(r, "清除", 56, ns.BUTTON_H - 4)
        r.clr:SetPoint("LEFT", r, "LEFT", UI.COL.buttons + 62, 0)
        r.clr:SetScript("OnClick", function() if r.entry then UI.pressClear(r.entry.a) end end)
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self) UI.rowTip(self) end)
        r:SetScript("OnLeave", hideTip)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, delta) UI.scroll(delta) end)
        c.rows[i] = r
    end
    c.bar = W.scrollBar(f, UI.ROWS * UI.ROW_H, function(o) c.offset = o; UI.drawRows() end)
    c.bar:SetPoint("TOPLEFT", f, "TOPLEFT", X + rowW + W.SCROLL_GAP, UI.LIST_Y)
    c.more = text(f, ns.DISABLED_FONT, X, UI.LIST_Y - UI.ROWS * UI.ROW_H - 4, UI.W - 40)
    c.none = text(f, ns.LABEL_FONT, X, UI.LIST_Y - 10, UI.W - 40)
    c.undo = O().textButton(f, "復原", function() UI.pressUndo() end, 80)
    c.undo:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X, 16)
    c.copy = O().textButton(f, "複製名單", function() UI.openCopy() end, 110)
    c.copy:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X + 90, 16)
    c.result = text(f, ns.LABEL_FONT, X + 220, 0, 520)
    c.result:ClearAllPoints(); c.result:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X + 220, 22)
    c.close = O().textButton(f, "關閉", function() f:Hide() end, 96)
    c.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f:Hide()
    c.win = f
    return f
end
function UI.window() return c.win end

function UI.open()
    local f = c.win or build()
    f:Show()
    c.editor.set(RW().mine())
    UI.draw()
    return f
end
function UI.openMine() return UI.open() end -- 我的設定 is at the top
function UI.toggle()
    if c.win and c.win:IsShown() then c.win:Hide(); return nil end
    return UI.open()
end

function UI.pickRaid(code)
    UI.opts.raid = UI.opts.raid ~= code and code or nil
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
    local manager = Rk().isManager()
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
            local may = manager and e.a ~= ns.Share.selfAuthor()
            if may then r.set:Show() else r.set:Hide() end
            if may and e.L.mgr then r.clr:Show() else r.clr:Hide() end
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
    c.share.set(RW().sharing())
    -- 統計
    local v = RW().view(UI.opts)
    UI.lastView = v
    local d = v.data
    for _, b in ipairs(c.raidButtons) do
        local x = d.byCode[b.code]
        b:SetText((x and x.raid.name or b.code) .. " " .. (x and x.n or 0) .. ((x and x.mismatch > 0) and (" ！" .. x.mismatch) or ""))
        ns.Theme.setSelected(b, UI.opts.raid == b.code)
    end
    local x = UI.gridRaid(d)
    local max = 0
    if x then for k = 0, RW().WEEK - 1 do if x.cells[k] > max then max = x.cells[k] end end end
    for k, cell in pairs(c.cells) do cellColor(cell.tex, x and x.cells[k] or 0, max) end
    local best = {}
    for _, run in ipairs(x and x.best or {}) do best[#best + 1] = RW().runText(run) end
    c.best:SetText(x and ((x.raid.name .. "　最多人可以的時段：") .. (#best > 0 and table.concat(best, "、") or "還沒有人填時間")) or "還沒有團本資料")
    c.raidFilter:SetText(UI.opts.raid and ("只看：" .. (d.byCode[UI.opts.raid] and d.byCode[UI.opts.raid].raid.name or "") .. "（再按一次團本鈕回到全部）") or "")
    -- 名單
    c.list = v.rows
    c.online.set(UI.opts.online); c.notool.set(UI.opts.notool); c.mismatch.set(UI.opts.mismatch)
    if #RW().undoList() > 0 then c.undo:Enable() else c.undo:Disable() end
    if not v.ready then c.none:SetText(UI.NO_ROSTER); c.none:Show()
    elseif #v.rows == 0 then c.none:SetText(UI.NONE); c.none:Show()
    else c.none:Hide() end
    for _, h in ipairs(c.heads) do if #v.rows > 0 then h:Show() else h:Hide() end end
    UI.drawRows()
end

---------------------------------------------------------------------------
-- 團本管理者: 設定 (a popup with the editor), 清除, 復原
---------------------------------------------------------------------------

local edit = {}
UI.edit = edit
local function buildEdit()
    local f = ns.popupWindow(UI.EDIT_NAME, 860, 260)
    f:SetPoint("CENTER", 0, 0)
    f:EnableMouse(true)
    if f.TitleText then f.TitleText:SetText("團本意願：管理者設定") end
    edit.who = text(f, ns.FIELD_FONT, 20, -44, 820, true)
    edit.editor = buildEditor(f, 20, -76, { roles = true, slotsW = 440, say = function(r) edit.note:SetText(UI.RESULT[r] or r) end })
    edit.note = text(f, ns.LABEL_FONT, 20, -196, 500)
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
    say(r, "已清除 " .. RW().nameOf(a) .. " 的管理者設定（本人意願不變；可以按「復原」）")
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
    H.TEXT.rw_mine = { "我的設定", "勾想去的團本、加每週可以的時段（可以跨午夜，所有團本共用一份），改了馬上存。勾「我不去團本」大家會看到你不去，關掉「分享給公會」就撤回。" }
    H.TEXT.rw_stats = { "統計", "每座幾人想去：算本人的意願，本人沒填才算管理者的設定，分身只算一次，30 天沒上線的不算。！是本人和管理者設定不一致的人數，格子越深人越多，滑過看是誰。" }
    H.TEXT.rw_list = { "名單", "本人意願和管理者設定分開兩欄，誰都不蓋過誰，不一致標！；團本管理者可以按「設定」「清除」，「復原」收回這次登入最後 50 筆。「複製名單」把現在列的名字放進框裡，按 Ctrl+C 複製。" }
    H.POPUP[UI.WINDOW_NAME] = "raidwish"
    H.register("raidwish", {
        { key = "rw_rank", get = function() return c.rankLabel and { c.rankLabel, c.rankChoice:IsShown() and c.rankChoice or c.rankLine, c.rankNote } end },
        { key = "rw_mine", get = function() return c.editor and { c.mineHead, c.editor.boxes, c.share, c.clear } end },
        { key = "rw_stats", get = function() return c.statHead and { c.statHead, c.raidButtons, c.best } end },
        { key = "rw_list", get = function() return c.listHead and { c.listHead, c.heads, c.rows, c.undo, c.copy } end },
    })
    H.register("roster", { { key = "roster_raidwish", get = function() return ns.UI.raidWishButton end } })
    H.register("adventure", { { key = "adv_raidwish", get = function()
        local A = ns.AdventureUI
        return A and A.wishButton and A.wishButton:IsShown() and A.wishButton or nil
    end } })
end
