-- AttuneUI (GF-052-B): the 龍火護符 window, opened by the button beside
-- 等級統計 on the roster page (a guild-wide list belongs with the roster;
-- an adventure ticket is about one run, GF-052-A notes §5). Top: how many
-- have it, have done the quest without it, have not, are not known (60s
-- only, or every level). Below: the members, filtered by state, a name,
-- online only. A member's row says where its answer comes from (本人回報 /
-- 某某標記) and, to who may mark it, 有 / 沒有 / 清除 in one click each (no
-- confirmation: the guild master marks dozens at once; 復原 takes the last
-- one back). Rows are made once; draw() only sets text and shows / hides.

local _, ns = ...
local str = ns.str

local UI = {}
ns.AttuneUI = UI
local function At() return ns.Attune end

UI.WINDOW_NAME = "GreenFangToolkit_Attune"
UI.W, UI.H, UI.ROW_H, UI.ROWS = 900, 640, 32, 12
UI.LIST_Y = -186
UI.COL = { name = 8, level = 220, state = 280, src = 430, marks = 630 }
UI.MARK_W = 60
UI.ICON = 16 -- GF-053-A: the 龍火護符's own icon (title, rows on 有)
UI.BUTTON_TEXT = "龍火護符"
UI.INTRO = "誰有%s（奧妮克希亞的門檻）。有裝工具箱的人自動回報，其他人由會長、審核幹部或會長選的階級以上標記；每個人也能標自己。"
UI.NO_ROSTER = "名冊還沒載入，先到公會名冊按「更新」。"
UI.NONE = "沒有符合的會友。"
UI.MORE = "還有 %d 位，用滑鼠滾輪往下看"
UI.SHARE = "分享我的護符狀態給公會"
UI.ALL_LEVELS = "全部等級"
UI.ONLINE = "只看在線"
UI.MARK = { y = "有", n = "沒有", c = "清除" }
UI.RESULT = { ["no-authority"] = "只有會長、審核幹部和會長選的階級以上可以標記別人", roster = "名冊還沒載入", ["not-found"] = "這個人不在名冊上",
    same = "沒有改變", none = "沒有可以復原的標記", bad = "無法標記" }
UI.UNDO = "復原"

local c = { rows = {}, counts = {}, offset = 0 }
UI.c = c
UI.opts = { allLevels = false, state = nil, query = "", online = false }

local function text(parent, font, x, y, w, justify)
    local fs = ns.freeText(parent:CreateFontString(nil, "ARTWORK", font))
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(w); fs:SetJustifyH(justify or "LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

local function timeText(t)
    if type(t) ~= "number" or not date then return "" end
    local ok, r = pcall(date, "%m-%d", t)
    return ok and type(r) == "string" and r or ""
end
-- Where a member's answer comes from, in words.
function UI.sourceText(st)
    if not st or not st.src then return "" end
    if st.src == "auto" then return "本人工具箱回報" .. (st.t and ("（" .. timeText(st.t) .. "）") or "") end
    local who = st.self and "本人" or At().nameOf(st.by)
    if st.src == "cleared" then return who .. "清除了標記（" .. timeText(st.t) .. "）" end
    return who .. "標記（" .. timeText(st.t) .. "）"
end

---------------------------------------------------------------------------
-- The roster page's button (LevelStats.buildRosterButtons places it)
---------------------------------------------------------------------------

function UI.buildRosterButton(page, x, y)
    c.open = ns.OrdersUI.textButton(page, UI.BUTTON_TEXT, function() UI.toggle() end)
    c.open:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", x, y)
    ns.UI.attuneButton = c.open
    return c.open
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function say(r, done)
    c.result:SetText(r == "ok" and (done or "") or UI.RESULT[r] or tostring(r))
end

function UI.press(row, s)
    local e = row and row.entry
    if not e then return end
    local r = At().mark(e.a, s)
    say(r, string.format("已把 %s 標成「%s」", At().nameOf(e.a), s == "c" and "還不知道" or UI.MARK[s]))
    UI.draw()
    return r
end

function UI.pressUndo()
    local r, a = At().undo()
    say(r, a and string.format("已復原 %s 的上一個標記", At().nameOf(a)) or nil)
    UI.draw()
    return r
end

local function build()
    local f = ns.popupWindow(UI.WINDOW_NAME, UI.W, UI.H)
    f:SetPoint("CENTER", 0, 20)
    f:EnableMouse(true)
    ns.exclusivePopup(f)
    if f.TitleText then f.TitleText:SetText(UI.BUTTON_TEXT) end
    -- GF-053-A: the item's own icon left of the title (shown only when the game gives it).
    c.titleIcon = f:CreateTexture(nil, "ARTWORK")
    c.titleIcon:SetSize(UI.ICON, UI.ICON)
    if f.TitleText then c.titleIcon:SetPoint("RIGHT", f.TitleText, "LEFT", -4, 0)
    else c.titleIcon:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -14) end
    c.titleIcon:Hide()
    local O, W = ns.OrdersUI, ns.Widgets
    local X = 20
    c.intro = text(f, ns.DISABLED_FONT, X, -44, UI.W - 40)
    -- The counts: a click shows only that state, again: everyone.
    local x = X
    for _, k in ipairs(At().ORDER) do
        local b = O.textButton(f, At().STATE_TEXT[k] .. " 999", function() UI.toggleState(k) end)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -74)
        b.state = k
        c.counts[k] = b
        x = x + b.gfWidth + 10
    end
    c.allLevels = ns.checkBox(f, UI.ALL_LEVELS, x + 10, -74, function(on) UI.opts.allLevels = on; c.offset = 0; UI.draw() end)
    c.scope = text(f, ns.DISABLED_FONT, X, -110, UI.W - 40)
    if ns.AttuneRank then ns.AttuneRank.build(f) end -- GF-053-C: 誰可以標記別人 (right of the line above)
    local sl = text(f, ns.FIELD_FONT, X, -142, 50)
    sl:SetText("搜尋")
    c.search = ns.Theme.editBox(f)
    c.search:SetSize(160, ns.BUTTON_H)
    c.search:SetPoint("TOPLEFT", f, "TOPLEFT", X + 50, -136)
    c.search:SetAutoFocus(false)
    if c.search.SetMaxLetters then c.search:SetMaxLetters(24) end
    c.search:SetScript("OnTextChanged", function(self) UI.opts.query = str(self:GetText()); c.offset = 0; UI.draw() end)
    c.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    c.online = ns.checkBox(f, UI.ONLINE, X + 240, -136, function(on) UI.opts.online = on; c.offset = 0; UI.draw() end)
    c.heads = {}
    local HEAD = { { "會友", UI.COL.name, 200 }, { "等級", UI.COL.level, 50 }, { "狀態", UI.COL.state, 160 },
        { "從哪裡知道", UI.COL.src, 200 }, { "標記", UI.COL.marks, 200 } }
    for i, h in ipairs(HEAD) do
        c.heads[i] = text(f, ns.FIELD_FONT, X + h[2], UI.LIST_Y + 24, h[3])
        c.heads[i]:SetText(h[1])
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
        r.name = col(UI.COL.name, UI.COL.level - UI.COL.name - 8)
        r.level = col(UI.COL.level, UI.COL.state - UI.COL.level - 8)
        r.state = col(UI.COL.state, UI.COL.src - UI.COL.state - 8)
        r.src = col(UI.COL.src, UI.COL.marks - UI.COL.src - 8)
        -- GF-053-A: the icon after 「有」 (the state text is short, the column has room).
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(UI.ICON, UI.ICON)
        r.icon:SetPoint("LEFT", r, "LEFT", UI.COL.state + ns.labelWidth(At().STATE_TEXT.have) + 6, 0)
        r.icon:Hide()
        r.buttons = {}
        local bx = UI.COL.marks
        for _, s in ipairs({ "y", "n", "c" }) do
            local b = ns.Theme.button(r, UI.MARK[s], UI.MARK_W, ns.BUTTON_H)
            b:SetPoint("LEFT", r, "LEFT", bx, 0)
            b:SetScript("OnClick", function() UI.press(r, s) end)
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
    c.more = text(f, ns.DISABLED_FONT, X, UI.LIST_Y - UI.ROWS * UI.ROW_H - 4, UI.W - 40)
    c.none = text(f, ns.LABEL_FONT, X, UI.LIST_Y - 10, UI.W - 40)
    c.undo = O.textButton(f, UI.UNDO, UI.pressUndo, 80)
    c.undo:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X, 16)
    c.result = text(f, ns.LABEL_FONT, X + 96, 0, 360)
    c.result:ClearAllPoints(); c.result:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X + 96, 22)
    c.share = ns.checkBox(f, UI.SHARE, 0, 0, function(on) At().setShare(on); UI.draw() end)
    c.share:ClearAllPoints(); c.share:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X + 470, 16)
    c.close = O.textButton(f, "關閉", function() f:Hide() end, 96)
    c.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    -- GF-053-B: 任務怎麼做 opens 冒險指南's 龍火護符 page (this window closes).
    c.guide = O.textButton(f, "任務怎麼做", function() f:Hide(); if ns.AttuneGuide then ns.AttuneGuide.open() end end, 120)
    c.guide:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -136)
    f:Hide()
    c.win = f
    return f
end
function UI.window() return c.win end

function UI.open()
    local f = c.win or build()
    if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then pcall(C_Item.RequestLoadItemDataByID, At().GATES[1].item) end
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

-- GF-053-A: a texture with the game's icon file, or hidden (none from the game).
function UI.setIcon(tex, file)
    if not tex then return end
    if file and ns.Icons.set(tex, file) then
        if tex.SetTexCoord then tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        tex:Show()
    else
        tex:Hide()
    end
end

local STATE_COLOR = { have = "good", quest = "warn", none = "white", unknown = "disabled" }
function UI.drawRows()
    local list = c.list or {}
    c.offset = math.max(0, math.min(c.offset, #list - UI.ROWS))
    local A = At()
    for i, r in ipairs(c.rows) do
        local e = list[c.offset + i]
        r.entry = e
        if e then
            r.name:SetText(A.nameOf(e.a) ~= "?" and A.nameOf(e.a) or ns.shortName(e.m.name))
            ns.setTextColor(r.name, e.m.online and "white" or "disabled")
            r.level:SetText(tostring(tonumber(e.m.level) or "?"))
            r.state:SetText(A.STATE_TEXT[e.st.state])
            ns.setTextColor(r.state, STATE_COLOR[e.st.state])
            UI.setIcon(r.icon, e.st.state == "have" and c.iconFile or nil)
            r.src:SetText(UI.sourceText(e.st))
            -- No buttons where the member's own toolkit answers (it wins anyway).
            local may = e.st.src ~= "auto" and A.canMark(e.a)
            for _, b in pairs(r.buttons) do if may then b:Show() else b:Hide() end end
            r:Show()
        else
            UI.setIcon(r.icon, nil)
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
    local A = At()
    c.intro:SetText(string.format(UI.INTRO, A.itemName()))
    c.iconFile = A.itemIcon and A.itemIcon() or nil -- GF-053-A: once per draw
    UI.setIcon(c.titleIcon, c.iconFile)
    local v = A.view(UI.opts)
    UI.lastView = v
    c.list = v.rows
    for _, k in ipairs(A.ORDER) do
        local b = c.counts[k]
        b:SetText(A.STATE_TEXT[k] .. " " .. v.counts[k])
        ns.Theme.setSelected(b, UI.opts.state == k)
    end
    c.allLevels.set(UI.opts.allLevels)
    c.scope:SetText(UI.opts.allLevels and string.format("全部等級共 %d 人", v.counts.total)
        or string.format("只算 %d 級，共 %d 人（勾「全部等級」看每個人）", ns.MAX_LEVEL or 60, v.counts.total))
    c.share.set(A.sharing())
    if ns.AttuneRank then ns.AttuneRank.draw() end -- GF-053-C
    if #A.undoList() > 0 then c.undo:Enable() else c.undo:Disable() end
    if not v.ready then
        c.none:SetText(UI.NO_ROSTER); c.none:Show()
    elseif #v.rows == 0 then
        c.none:SetText(UI.NONE); c.none:Show()
    else
        c.none:Hide()
    end
    for _, h in ipairs(c.heads) do if #v.rows > 0 then h:Show() else h:Hide() end end
    UI.drawRows()
end

At().onChange(function() if c.win and c.win:IsShown() then UI.draw() end end)
