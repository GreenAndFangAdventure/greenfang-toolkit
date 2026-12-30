-- CrossGuildUI (GF-035-A, contract docs/contracts/cross-guild.md X0): the
-- cross-guild layer's pieces for the pages. Only pieces: the feature lines
-- (X1 to X6) put them on their pages. Nothing here is built until a page
-- asks for it, so with the switch off every page is as in 0.16.53.
--   CrossGuildUI.settingsPanel(parent, x, y)  the switch and its settings
--   CrossGuildUI.open()                       the same in its own window (/gftk xg)
--   CrossGuildUI.filterBar(parent, x, y, onChange)  同公會／其他公會／沒有公會／黑名單
--   CrossGuildUI.sourceTag(parent)            fs.set(author, relayedBy): where a row came from
--   CrossGuildUI.channelHint(parent)          fs.refresh(): the channel's state in words
--   CrossGuildUI.askBlack(author)             add to the black list, with a 40-character note
--   CrossGuildUI.blackWindow()                the black list
-- Not verified in game.

local _, ns = ...
local XG = ns.CrossGuild

local XGUI = {}
ns.CrossGuildUI = XGUI

XGUI.ROW_H = 32
XGUI.SCOPE_TEXT = { L = "新刊登給公會外", T = "新冒險單給公會外", O = "新委託給公會外" }
XGUI.FILTER = { { k = "g", text = "同公會" }, { k = "o", text = "其他公會" }, { k = "n", text = "沒有公會" },
    { k = "b", text = "顯示黑名單" } }

local function enable(c, on)
    if ns.Widgets and ns.Widgets.setEnabled then pcall(ns.Widgets.setEnabled, c, on) end
    if c.label then ns.setTextColor(c.label, on and "white" or "disabled") end
end

local function text(parent, font)
    return ns.freeText(parent:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT))
end

---------------------------------------------------------------------------
-- Settings (contract §1)
---------------------------------------------------------------------------

function XGUI.settingsPanel(parent, x, y)
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y or 0)
    p:SetSize(460, 360)
    local Y = 0
    local function row(h) local at = Y; Y = Y - (h or 34); return at end
    p.on = ns.checkBox(p, "跨公會（測試中）", 0, row(), function(v) XG.setOn(v); p.refresh() end)
    p.hint = text(p, ns.FIELD_FONT)
    p.hint:SetPoint("TOPLEFT", p, "TOPLEFT", 34, row(28))
    p.scope = {}
    for _, kind in ipairs(XG.SCOPE_KINDS) do
        local k = kind
        p.scope[k] = ns.checkBox(p, XGUI.SCOPE_TEXT[k], 20, row(), function(v) XG.setScope(k, v and "x" or "g"); p.refresh() end)
    end
    p.noGuild = text(p, ns.FIELD_FONT)
    p.noGuild:SetPoint("TOPLEFT", p, "TOPLEFT", 54, row(24))
    p.camp = ns.checkBox(p, "營火也給公會外", 20, row(), function(v) XG.set("camp", v); p.refresh() end)
    p.recipes = ns.checkBox(p, "公開我的配方給公會外", 20, row(), function(v) XG.set("recipes", v); p.refresh() end)
    p.relay = ns.checkBox(p, "收轉述（別人替不在線的人轉的資料）", 20, row(), function(v) XG.set("relay", v); p.refresh() end)
    p.blackButton = ns.Theme.button(p, "黑名單", 120, ns.BUTTON_H)
    p.blackButton:SetPoint("TOPLEFT", p, "TOPLEFT", 20, row(40))
    p.blackButton:SetScript("OnClick", function() XGUI.blackWindow() end)
    p:SetHeight(-Y + 4)
    function p.refresh()
        local on = XG.isOn()
        p.on.set(on)
        local st = XG.status()
        p.hint:SetText(on and st.hint or "關著時：不加入頻道，不送也不收公會外的資料")
        ns.setTextColor(p.hint, (on and st.state == "ok" and not st.spare) and "good" or "muted")
        local none = ns.guildState() == "none"
        for _, kind in ipairs(XG.SCOPE_KINDS) do
            p.scope[kind].set(XG.defaultScope(kind) == "x")
            enable(p.scope[kind], on and not none)
        end
        p.noGuild:SetText(none and "沒有公會時，新開的單一律給所有人" or "")
        ns.setTextColor(p.noGuild, "muted")
        p.camp.set(XG.get("camp")); enable(p.camp, on)
        p.recipes.set(XG.get("recipes")); enable(p.recipes, on)
        p.relay.set(XG.get("relay")); enable(p.relay, on)
    end
    XG.on("state", function() if p:IsShown() then p.refresh() end end)
    p.refresh()
    return p
end

XGUI.WINDOW = "GreenFangToolkit_CrossGuild"
local window
function XGUI.open()
    if not window then
        window = ns.popupWindow(XGUI.WINDOW, 500, 420)
        ns.Widgets.draggable(window) -- GF-066-A: drag it; back in place when opened again
        window:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        window.TitleText:SetText("跨公會（測試中）")
        window.panel = XGUI.settingsPanel(window, 20, -44)
        if window.SetMovable then window:SetMovable(true) end
        window:Hide()
    end
    window.panel.refresh()
    window:Show()
    return window
end
function XGUI.window() return window end

---------------------------------------------------------------------------
-- Filter bar (contract §1 filter, §10.1): four check boxes in one row.
---------------------------------------------------------------------------

-- gap: px between a box's text and the next box (16; 調貨看板 uses less to fit before 手動刊登).
function XGUI.filterBar(parent, x, y, onChange, gap)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y or 0)
    bar.boxes = {}
    local cx = 0
    for _, f in ipairs(XGUI.FILTER) do
        local k = f.k
        local c = ns.checkBox(bar, f.text, cx, 0, function(v)
            XG.setFilter(k, v)
            if onChange then onChange(k, v) end
        end)
        bar.boxes[k] = c
        cx = cx + 28 + ns.labelWidth(f.text) + (gap or 16)
    end
    bar:SetSize(cx, 30)
    function bar.refresh()
        local cur = XG.get("filter")
        for k, c in pairs(bar.boxes) do c.set(cur[k]) end
    end
    bar.refresh()
    return bar
end

---------------------------------------------------------------------------
-- Off hint (owner 2026-12-11「加提示」): while the switch is off, a muted
-- sentence and a button that opens the 跨公會（測試中） window, where the
-- cross-guild parts would be. refresh() shows it only while off.
---------------------------------------------------------------------------

XGUI.OFF_BUTTON = "打開跨公會"
function XGUI.offHint(parent, x, y, lead)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y or 0)
    f.label = text(f, ns.FIELD_FONT)
    f.label:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -7)
    f.label:SetText(lead)
    ns.setTextColor(f.label, "muted")
    local lw = ns.labelWidth(lead)
    f.button = ns.OrdersUI.textButton(f, XGUI.OFF_BUTTON, function() XGUI.open() end)
    f.button:SetPoint("TOPLEFT", f, "TOPLEFT", lw + 8, 0)
    f:SetSize(lw + 8 + f.button.gfWidth, 30)
    function f.refresh()
        if XG.isOn() then f:Hide() else f:Show() end
        return not XG.isOn()
    end
    f.refresh()
    return f
end

---------------------------------------------------------------------------
-- Source tag (contract §5, §8): 同公會, 其他公會（自稱／已核對）, 沒有公會,
-- 未知, 黑名單, 轉述.
---------------------------------------------------------------------------

function XGUI.sourceTag(parent, font)
    local fs = text(parent, font or ns.FIELD_FONT)
    function fs.set(author, relayedBy)
        if not author then fs:SetText(""); return end
        local t, color = XG.label(author, relayedBy)
        fs:SetText(t)
        ns.setTextColor(fs, color)
    end
    return fs
end

---------------------------------------------------------------------------
-- Channel hint (contract §2.2 points 2 and 9): empty while all is well.
---------------------------------------------------------------------------

function XGUI.channelHint(parent, font)
    local fs = text(parent, font or ns.FIELD_FONT)
    function fs.refresh()
        if not XG.isOn() then fs:SetText(""); return "" end
        local st = XG.status()
        local t = (st.state == "ok" and not st.spare) and "" or st.hint
        fs:SetText(t)
        ns.setTextColor(fs, st.state == "ok" and "muted" or "warn")
        return t
    end
    fs.refresh()
    return fs
end

---------------------------------------------------------------------------
-- Black list (contract §10.1): only people outside my guild; a note of at
-- most 40 characters; removing can be taken back for 5 seconds.
---------------------------------------------------------------------------

XGUI.ASK = "GreenFangToolkit_CrossGuildBlack"
local ask
-- Returns false, why when this author cannot be added (same guild, myself).
-- note = text: edit the note of someone already on the list.
function XGUI.askBlack(author, onDone, note)
    if not author or (note == nil and XG.sameGuild(author)) then return false, "same-guild" end
    if XG.isMe(author) then return false, "self" end
    if not ask then
        ask = ns.popupWindow(XGUI.ASK, 460, 190)
        ns.Widgets.draggable(ask) -- GF-066-A: drag it; back in place when opened again
        ask:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
        ask.TitleText:SetText("加入黑名單")
        ask.who = text(ask)
        ask.who:SetPoint("TOPLEFT", ask, "TOPLEFT", 20, -46)
        ask.edit = ns.Theme.editBox(ask, 420, 30)
        ask.edit:SetPoint("TOPLEFT", ask, "TOPLEFT", 20, -80)
        if ask.edit.SetMaxLetters then ask.edit:SetMaxLetters(XG.NOTE_MAX) end
        ask.yes = ns.Theme.button(ask, "加入", 100, ns.BUTTON_H)
        ask.yes:SetPoint("BOTTOMRIGHT", ask, "BOTTOMRIGHT", -130, 16)
        ask.no = ns.Theme.button(ask, "取消", 100, ns.BUTTON_H)
        ask.no:SetPoint("BOTTOMRIGHT", ask, "BOTTOMRIGHT", -20, 16)
        ask.no:SetScript("OnClick", function() ask:Hide() end)
        ask.yes:SetScript("OnClick", function()
            local okAdd
            if ask.editing then okAdd = XG.setBlackNote(ask.author, ask.edit:GetText())
            else okAdd = XG.addBlack(ask.author, ask.edit:GetText()) end
            ask:Hide()
            if ask.onDone then pcall(ask.onDone, okAdd) end
            if XGUI.blackShown() then XGUI.refreshBlack() end
        end)
        ask:Hide()
    end
    ask.author, ask.onDone, ask.editing = author, onDone, note ~= nil
    ask.TitleText:SetText(note and "黑名單備註" or "加入黑名單")
    ask.yes:SetText(note and "儲存" or "加入")
    ask.who:SetText((note and "改 " or "把 ") .. XG.short(author)
        .. (note and " 的備註" or " 加入黑名單") .. "（備註最多 40 字，只存在這台電腦）")
    ask.edit:SetText(note or "")
    ask:Show()
    return true
end
function XGUI.askFrame() return ask end

XGUI.BLACK = "GreenFangToolkit_CrossGuildBlackList"
XGUI.BLACK_ROWS = 10
local black
local function blackRow(i)
    local r = CreateFrame("Frame", nil, black)
    r:SetSize(560, XGUI.ROW_H)
    r:SetPoint("TOPLEFT", black, "TOPLEFT", 16, -44 - (i - 1) * XGUI.ROW_H)
    r.name = text(r)
    r.name:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.note = text(r, ns.FIELD_FONT)
    r.note:SetPoint("LEFT", r, "LEFT", 180, 0)
    r.edit = ns.Theme.button(r, "備註", 70, 26)
    r.edit:SetPoint("RIGHT", r, "RIGHT", -86, 0)
    r.remove = ns.Theme.button(r, "解除", 70, 26)
    r.remove:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    return r
end
function XGUI.blackWindow()
    if not black then
        black = ns.popupWindow(XGUI.BLACK, 600, 44 + XGUI.BLACK_ROWS * XGUI.ROW_H + 90)
        ns.Widgets.draggable(black) -- GF-066-A: drag it; back in place when opened again
        black:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        black.TitleText:SetText("黑名單")
        black.rows = {}
        for i = 1, XGUI.BLACK_ROWS do black.rows[i] = blackRow(i) end
        black.page = 1
        black.info = text(black, ns.FIELD_FONT)
        black.info:SetPoint("BOTTOMLEFT", black, "BOTTOMLEFT", 20, 56)
        black.prev = ns.Theme.button(black, "上一頁", 90, ns.BUTTON_H)
        black.prev:SetPoint("BOTTOMLEFT", black, "BOTTOMLEFT", 20, 14)
        black.prev:SetScript("OnClick", function() black.page = math.max(1, black.page - 1); XGUI.refreshBlack() end)
        black.next = ns.Theme.button(black, "下一頁", 90, ns.BUTTON_H)
        black.next:SetPoint("LEFT", black.prev, "RIGHT", 8, 0)
        black.next:SetScript("OnClick", function() black.page = black.page + 1; XGUI.refreshBlack() end)
        black.undo = ns.Theme.button(black, "復原", 90, ns.BUTTON_H)
        black.undo:SetPoint("BOTTOMRIGHT", black, "BOTTOMRIGHT", -20, 14)
        black.undo:SetScript("OnClick", function() XG.undoRemoveBlack(); XGUI.refreshBlack() end)
        black:Hide()
    end
    black:Show()
    XGUI.refreshBlack()
    return black
end
function XGUI.blackShown() return black ~= nil and black:IsShown() end
function XGUI.blackFrame() return black end

function XGUI.refreshBlack()
    if not black then return end
    local list = XG.blackList()
    local pages = math.max(1, math.ceil(#list / XGUI.BLACK_ROWS))
    black.page = math.min(black.page, pages)
    for i, r in ipairs(black.rows) do
        local e = list[(black.page - 1) * XGUI.BLACK_ROWS + i]
        if e then
            r.name:SetText(e.short)
            r.note:SetText((e.inGuild and "（現在同公會，暫不生效）" or "") .. (e.note or ""))
            local key = e.key
            r.remove:SetScript("OnClick", function()
                XG.removeBlack(key)
                XGUI.refreshBlack()
                ns.after(XG.UNDO + 0.5, function() if XGUI.blackShown() then XGUI.refreshBlack() end end)
            end)
            r.edit:SetScript("OnClick", function() XGUI.askBlack(key, nil, e.note or "") end)
            r:Show()
        else
            r:Hide()
        end
    end
    black.info:SetText(string.format("共 %d 人（最多 %d）｜第 %d／%d 頁｜遊戲的忽略名單也算黑名單", #list, XG.BLACK_MAX,
        black.page, pages))
    local m = XG.mem().lastBlack
    if m and ns.now() - m.at <= XG.UNDO then black.undo:Show() else black.undo:Hide() end
end

---------------------------------------------------------------------------
-- 事務設定 (contract §14.7): the 事務設定 button opens 同步與診斷 (Diag.lua).
-- Its button rows are full, so one section is added at the end of its
-- scrolling text (nothing above it moves): its title is 「跨公會（測試中）」 and
-- a 「跨公會」 button sits at the right of that title row (GF-UI-B: button
-- names 2-4 characters, 30 px). As Probe.lua adds 探測, Diag.lua is unchanged.
---------------------------------------------------------------------------

XGUI.SETTINGS_LABEL = "跨公會（測試中）"
XGUI.DIAG_BUTTON_LABEL = "跨公會"
XGUI.DIAG_BUTTON_H = 30
-- Diag.layout: title row 22 px, then the text; 12 px between sections. The
-- button's top goes 8 px into that gap, so its bottom meets the text's top.
XGUI.DIAG_BUTTON_UP = XGUI.DIAG_BUTTON_H - 22
if ns.Diag and ns.Diag.sections and ns.Diag.open and ns.Diag.heads then
    local Diag = ns.Diag
    local sections = Diag.sections()
    sections[#sections + 1] = { title = XGUI.SETTINGS_LABEL, text = function() return XG.diagText() end }
    XGUI.DIAG_SECTION = #sections
    local open = Diag.open
    function Diag.open(...)
        local w = open(...)
        local head = w and Diag.heads()[XGUI.DIAG_SECTION]
        if head and w.content and not XGUI.diagButton then
            local width = ns.labelWidth(XGUI.DIAG_BUTTON_LABEL) + 28
            local b = ns.Theme.button(w.content, XGUI.DIAG_BUTTON_LABEL, width, XGUI.DIAG_BUTTON_H)
            -- the title sits at the content's left edge; the button ends at the text width
            b:SetPoint("TOPLEFT", head, "TOPLEFT", (Diag.BODY_W or 570) - width, XGUI.DIAG_BUTTON_UP)
            b:SetScript("OnClick", function() XGUI.open() end)
            XGUI.diagButton = b
        end
        return w
    end
    local function redraw() if Diag.isShown() then pcall(Diag.refresh) end end
    XG.on("cfg", redraw)
    XG.on("state", redraw)
end
