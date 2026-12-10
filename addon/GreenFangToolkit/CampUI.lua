-- CampUI (GF-007-B/C): 冒險指南 →「野外營地」. Left: 我的營火 (everything read
-- from the game; the button for when nothing is detected) and 會友的營火 (a
-- fixed set of rows, reused; reports at one fire are one row). Right: 營地物
-- 品對照 (CampData: first tier by default, all three on 顯示高階物品; the
-- game's own names, ours only when it gives none; GF-007-D: an icon before
-- every object, the profession's before its name). Two switches at the top.
-- GF-007-E: a member's fire row has three columns, 名字｜地圖｜剩餘時間, and
-- 看地圖; the time has a fixed column of its own (never cut), a long name or
-- map name is cut in its own column (the tooltip has them whole).

local _, ns = ...
local str = ns.str
local C = ns.Camp
local D = ns.CampData

local U = {}
ns.CampUI = U

U.TITLE = "野外營地"
U.PLACE_LABEL = "我在這裡放了營火"
U.PLACE_TIP = "沒有自動記到時按這裡：用你現在的位置記下營火，時間估得比較短。"
U.SHARE_LABEL = "分享我的營火位置"
U.MAP_LABEL = "在地圖上顯示會友營火"
U.MAP_BUTTON = "看地圖"
U.NONE_NEAR = "附近沒有營火"
U.NEAR = "附近有營火"
U.NO_FRIENDS = "目前沒有會友分享營火"
U.OTHERS_FIRE = "你在營火旁（不是你放的，不會分享給會友）"
-- GF-007-E: the columns of a member's fire row (x and width in the 440 px
-- row; 看地圖 is the last 90). 剩餘時間 holds 8 characters at the upper
-- estimate (ns.labelWidth: 「不明（他沒放）」 125 px), so it is never cut.
U.ROW_W, U.MAP_W = 440, 90
U.FCOL = { name = { x = 4, w = 106 }, map = { x = 116, w = 94 }, time = { x = 216, w = 128 } }
U.FHEAD = { map = "地圖", time = C.TIME.head }
U.MORE_LABEL, U.LESS_LABEL = "顯示高階物品", "只看第一階"
U.DOUBLED_LINE = "紫色營火：" .. C.DOUBLED_TEXT .. "（營地增益 2 小時）"
U.TABLE_NOTE = {
    "坐在營火旁 1 分鐘拿到增益，約 1 小時。",
    "每人在同一個營火放 1 件，營地物品共用 1 小時冷卻。",
    "和職業的同類增益不疊加。",
    "烹飪那列第一格是營火（烹飪 1 級），不是營地物品。",
}
U.COLUMNS = { { key = "prof", head = "專業" }, { key = "c1", head = "物品" },
    { key = "c2", head = "效果" }, { key = "c3", head = "學習" } }
U.WIDE_HEADS = { "專業", "第一階（20）", "第二階（140）", "第三階（300）" }
-- GF-007-D (owner's screenshot: 「第三階（300）」 and 7-character names such as
-- 「叛亂者的工作臺」 broke onto a second line over the next row; the table used
-- 460 of the panel's 1100 px). The table now runs from TABLE_X (12 px after
-- the left column) to 16 px from the panel's right edge: 專業 PROF_W, the
-- three tiers share the rest (174 px each). A cell is a 20 px icon, 4 px,
-- then one line of 16 px text that never wraps: 146 px, room for 8 Chinese
-- characters at the upper estimate (ns.labelWidth, 17 px each). The longest
-- names: the game's 7 (「叛亂者的工作臺」), ours 9 (「無政府主義者工作台」,
-- 144 px at 16 px a character). Rows are 28 px apart for the icons.
U.TABLE_X, U.TABLE_RIGHT, U.PROF_W, U.ICON, U.ICON_GAP, U.ROW_H = 474, 16, 88, 20, 4, 28
U.QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark" -- the toolkit's not-there-yet icon (Widgets.ITEM_PLACEHOLDER)
function U.tableWidth()
    local pw = (ns.Framework and ns.Framework.PANEL_WIDTH) or 1100
    return pw - U.TABLE_X - U.TABLE_RIGHT
end
-- Left edge and width of column j (1 = 專業).
function U.column(j)
    if j == 1 then return U.TABLE_X, U.PROF_W end
    local tw = math.floor((U.tableWidth() - U.PROF_W) / 3)
    return U.TABLE_X + U.PROF_W + (j - 2) * tw, tw
end

local panel
local w = {}
U.wide = false

-- GF-035-F: the name of a fire only people outside the guild report is in
-- the map pin's colour; every other row keeps the font's own colour (taken
-- back only after a row was coloured, so with the switch off nothing is set).
function U.xgColor(row, f)
    local fs = row.text
    if not (fs and fs.SetTextColor) then return end
    if f and f.outside then
        if not row.xgColored then
            row.xgColored = true
            if fs.GetTextColor then row.xgWas = { fs:GetTextColor() } end
        end
        local c = ns.CampMap and ns.CampMap.XG_LABEL_COLOR or { 0.55, 0.82, 1 }
        fs:SetTextColor(c[1], c[2], c[3])
    elseif row.xgColored then
        row.xgColored = false
        local c = row.xgWas or { 1, 1, 1 }
        fs:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1)
    end
end

function U.isShown() return panel ~= nil and panel.IsVisible ~= nil and panel:IsVisible() and true or false end

-- The 我的營火 lines (plain text; also read by tests).
function U.mineLines()
    local out = {}
    local m = C.mine()
    local auras = C.auras()
    local nearby = false
    for _, a in ipairs(auras or {}) do if a.id == C.NEARBY_AURA then nearby = true end end
    if m and m.placedAt then
        out[#out + 1] = string.format("你的營火：%s，%s｜由%s記下", C.mapName(m.mapID or 0), C.leftText(m.endAt) or "",
            C.HOW_TEXT[m.how] or "按鈕")
    elseif C.atFire then
        out[#out + 1] = U.OTHERS_FIRE -- GF-007-G: not shared
    else
        out[#out + 1] = nearby and U.NEAR or U.NONE_NEAR
    end
    if auras == nil then
        out[#out + 1] = "營地增益：" .. (ns.inCombat() and "戰鬥中不讀" or C.aurasLocked() and "遊戲暫時不給看" or "這個用戶端讀不到")
    else
        local parts = {}
        for _, a in ipairs(auras) do
            parts[#parts + 1] = str(a.name or a.label) .. ((a.left and a.left > 0) and (" 剩 " .. C.mmss(a.left)) or "")
        end
        out[#out + 1] = "營地增益：" .. (#parts > 0 and table.concat(parts, "、") or "沒有")
        -- GF-007-G: a purple campfire.
        if C.doubled(auras) then out[#out + 1] = U.DOUBLED_LINE end
    end
    if C.atFire and auras ~= nil then
        local objs, fresh = C.benefitObjects(C.arrivedAt)
        if objs and fresh then
            out[#out + 1] = "這個營地有：" .. (#objs > 0 and C.objectNames(objs) or "沒有營地物品")
        else
            out[#out + 1] = "這個營地有：坐下拿到這裡的營地效果後列出"
        end
    end
    local cd = C.objectCooldown()
    out[#out + 1] = "營地物品冷卻：" .. (cd == nil and "讀不到" or cd > 0 and ("剩 " .. C.mmss(cd)) or "沒在冷卻")
    return out
end

-- The rows of 會友的營火: { name, map, time, kind, text (the three with ｜), fire }.
function U.friendRows()
    local out = {}
    local now = C.now()
    for _, f in ipairs(C.fires()) do
        local kind, cell, short = C.fireTime(f, now)
        -- GF-038-A (D-032 point 16): a fire whose placer is on my layer: 「7 分｜同位面」.
        local tagged = ns.Layer and ns.Layer.fireCell(f, short)
        if tagged and tagged ~= short then cell = tagged end
        local map = C.mapName(f.mapID)
        out[#out + 1] = { name = f.name, map = map, time = cell, kind = kind,
            text = string.format("%s｜%s｜%s", f.name, map, cell), fire = f }
    end
    return out
end

-- The spell of the object in cell j of profession p (nil: no object there:
-- 專業, or 效果／學習 in the first-tier view).
function U.cellSpell(p, j, wide)
    if j == 1 or (not wide and j > 2) then return nil end
    local t = p.tiers[wide and (j - 1) or 1]
    return D.tierSpell(t) -- GF-007-G: a Horde player's banner is the Horde one
end

-- GF-007-D: an object's icon, from its spell (the way of CampWise and
-- CampfireBuddy: C_Spell.GetSpellTexture, the old GetSpellTexture without it).
-- Kept once known; nil until the client has it, tried again on every redraw
-- (opening the page, a change, the page's minute redraw; no event, no timer).
local icons = {}
function U.spellIcon(spell)
    if not spell then return nil end
    if icons[spell] then return icons[spell] end
    local sp = rawget(_G, "C_Spell")
    local icon
    if type(sp) == "table" and type(sp.GetSpellTexture) == "function" then icon = ns.call(sp.GetSpellTexture, spell) end
    local old = rawget(_G, "GetSpellTexture")
    if icon == nil and type(old) == "function" then icon = ns.call(old, spell) end
    if (type(icon) ~= "number" and type(icon) ~= "string") or icon == 0 or icon == "" then return nil end
    icons[spell] = icon
    return icon
end
function U.resetIcons() icons = {} end -- tests

-- One row of the object table: the four cells' texts.
function U.tableRow(p, wide)
    local function nameOf(t)
        if not t then return "" end
        local spell = D.tierSpell(t)
        return D.nameOf(D.BY_SPELL[spell] or { spell = spell, name = t[2] }) or t[2]
    end
    if wide then return { p.prof, nameOf(p.tiers[1]), nameOf(p.tiers[2]), nameOf(p.tiers[3]) } end
    local first = p.tiers[1]
    local effect = p.stat and D.EFFECT[p.stat] or D.FIRE_EFFECT
    return { p.prof, nameOf(first), effect, p.stat and D.TIER_LEVEL[1] or D.FIRE_LEVEL }
end

function U.refresh()
    if not panel then return end
    w.mine:SetText(table.concat(U.mineLines(), "\n"))
    w.share.set(C.shareOn())
    w.map.set(C.mapOn())
    local rows = U.friendRows()
    for i, row in ipairs(w.rows) do
        local r = rows[i]
        if r then
            row.fire = r.fire
            row.text:SetText(r.name)
            U.xgColor(row, r.fire) -- GF-035-F
            row.where:SetText(r.map)
            row.time:SetText(r.time)
            if row.time.SetTextColor then row.time:SetTextColor(1, 1, 1) end
            row:Show()
        else
            row.fire = nil
            row:Hide()
        end
    end
    local more = #rows - #w.rows
    w.empty:SetText(#rows == 0 and U.NO_FRIENDS or (more > 0 and string.format("另有 %d 個", more) or ""))
    for i, h in ipairs(w.heads) do h:SetText(U.wide and U.WIDE_HEADS[i] or U.COLUMNS[i].head) end
    for i, p in ipairs(D.PROFESSIONS) do
        local cells = U.tableRow(p, U.wide)
        for j, fs in ipairs(w.cells[i]) do
            fs:SetText(cells[j])
            if j > 1 then U.placeCell(i, j, U.cellSpell(p, j, U.wide)) end
        end
    end
    w.more:SetText(U.wide and U.LESS_LABEL or U.MORE_LABEL)
    if ns.Layer then ns.Layer.refreshUI() end -- GF-038-A
end

local function label(parent, font, x, y, width, text)
    local fs = parent:CreateFontString(nil, "ARTWORK", font)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH("LEFT")
    if fs.SetJustifyV then fs:SetJustifyV("TOP") end
    if text then fs:SetText(text) end
    return fs
end

-- GF-007-D: cell (i, j) of the table: its icon (the object's; the question
-- mark while the client has none) and its text after it. A cell with no
-- object has no icon and its text starts at the column's edge.
function U.placeCell(i, j, spell)
    local fs, tex, hit = w.cells[i][j], w.icons[i][j], w.hits[i][j]
    local x, cw = U.column(j)
    local tx = spell and (U.ICON + U.ICON_GAP) or 0
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", panel, "TOPLEFT", x + tx, w.rowY[i])
    fs:SetWidth(cw - 4 - tx)
    hit.spell = spell
    if spell then
        if not ns.Icons.set(tex, U.spellIcon(spell) or U.QUESTION) then ns.Icons.set(tex, U.QUESTION) end
        tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        tex:Show()
        hit:Show()
    else
        tex:Hide()
        hit:Hide()
    end
end

-- GF-007-G: the note of a cell's object (or the campfire), nil when none.
function U.cellNote(spell)
    for _, p in ipairs(D.PROFESSIONS) do
        for _, t in ipairs(p.tiers) do
            if (t[1] == spell or t.horde == spell) and t[3] then return "工具箱註記：" .. t[3] end
        end
    end
    return nil
end

-- An object's tooltip: the game's own spell tooltip (as the recipe rows
-- show theirs), else just its name.
local function cellTip(hit)
    if not (hit.spell and GameTooltip) then return end
    ns.Widgets.rowTip(hit)
    local shown = false
    if type(GameTooltip.SetSpellByID) == "function" then shown = pcall(GameTooltip.SetSpellByID, GameTooltip, hit.spell) end
    if not shown then
        local o = D.BY_SPELL[hit.spell]
        GameTooltip:AddLine(o and D.nameOf(o) or str(hit.fs and hit.fs:GetText()), 1, 1, 1)
    end
    -- GF-007-G: what this tier adds (GF-007-F §1e), under the game's tooltip.
    local note = U.cellNote(hit.spell)
    if note then GameTooltip:AddLine(note, 0.6, 1, 0.6, true) end
    GameTooltip:Show()
end

-- A row's tooltip: who is at the fire and what is there.
local function rowTip(row)
    local f = row.fire
    if not (f and GameTooltip) then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(table.concat(f.names, "、"), 1, 0.82, 0)
    GameTooltip:AddLine(C.mapName(f.mapID), 1, 1, 1) -- GF-TEST-L: the row may be cut
    GameTooltip:AddLine(C.fireTimeText(f), 1, 1, 1) -- GF-007-E: and why, in the column's words
    GameTooltip:AddLine(C.fireTimeWhy(f), 0.8, 0.8, 0.8, true)
    if #f.objects > 0 then GameTooltip:AddLine("這個營地有：" .. C.objectNames(f.objects), 1, 1, 1, true) end
    if ns.CampMap and ns.CampMap.xgTip then ns.CampMap.xgTip(f) end -- GF-035-F
    if ns.Layer then ns.Layer.fireTip(f) end -- GF-038-A: 同位面 only
    GameTooltip:Show()
end

local function build(p)
    panel = p
    local tb = ns.OrdersUI.textButton
    w.place = tb(p, U.PLACE_LABEL, function()
        C.placed("b")
        U.refresh()
    end)
    w.place:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -40)
    w.place:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(U.PLACE_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    w.place:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local x = 20 + (w.place.gfWidth or 160) + 24
    w.share = ns.checkBox(p, U.SHARE_LABEL, x, -41, function(on) C.setShare(on); U.refresh() end)
    x = x + 28 + ns.labelWidth(U.SHARE_LABEL) + 24
    w.map = ns.checkBox(p, U.MAP_LABEL, x, -41, function(on) C.setMap(on); U.refresh() end)
    -- GF-038-A: 顯示位面 and 位面探測 after the two switches (nothing else moves).
    x = x + 28 + ns.labelWidth(U.MAP_LABEL) + 24
    if ns.Layer then ns.Layer.build(p, x, -40) end
    -- Left column.
    w.mineHead = label(p, ns.FIELD_FONT, 22, -88, 440, "我的營火")
    w.mine = label(p, ns.LABEL_FONT, 22, -114, 440)
    if w.mine.SetWordWrap then w.mine:SetWordWrap(true) end
    if w.mine.SetSpacing then w.mine:SetSpacing(4) end
    -- GF-007-E: 會友的營火 heads the name column; 地圖 and 剩餘時間 on its line.
    w.friendsHead = label(p, ns.FIELD_FONT, 22, -250, U.FCOL.map.x - 8, "會友的營火")
    w.friendHeads = {}
    for _, k in ipairs({ "map", "time" }) do
        w.friendHeads[k] = ns.freeText(label(p, ns.FIELD_FONT, 20 + U.FCOL[k].x, -250, U.FCOL[k].w, U.FHEAD[k]))
    end
    w.rows = {}
    for i = 1, C.MAX_ROWS do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(U.ROW_W, 32)
        row:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -274 - (i - 1) * 36)
        -- GF-TEST-L: one line. GF-007-E: three columns; a long name or map
        -- name ends in "…" in its own column (the tooltip has it all), the
        -- time never.
        local c = U.FCOL
        row.text = ns.freeText(label(row, ns.LABEL_FONT, c.name.x, -7, c.name.w))
        row.where = ns.freeText(label(row, ns.LABEL_FONT, c.map.x, -7, c.map.w))
        row.time = ns.freeText(label(row, ns.LABEL_FONT, c.time.x, -7, c.time.w))
        row.map = tb(row, U.MAP_BUTTON, function() if row.fire then ns.CampMap.show(row.fire) end end, U.MAP_W)
        row.map:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
        row:EnableMouse(true)
        row:SetScript("OnEnter", rowTip)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        row:Hide()
        w.rows[i] = row
    end
    w.empty = label(p, ns.LABEL_FONT, 22, -278 - C.MAX_ROWS * 36, 440)
    -- Right column: 營地物品對照 (GF-007-D: the whole width, an icon per object).
    local rx, tw = U.TABLE_X, U.tableWidth()
    w.tableHead = label(p, ns.FIELD_FONT, rx, -88, 200, "營地物品對照")
    w.more = tb(p, U.MORE_LABEL, function() U.wide = not U.wide; U.refresh() end)
    w.more:SetPoint("TOPRIGHT", p, "TOPLEFT", rx + tw, -82)
    w.heads, w.cells, w.icons, w.hits, w.rowY = {}, {}, {}, {}, {}
    local function oneLine(fs)
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
        return fs
    end
    local y = -120
    for j, col in ipairs(U.COLUMNS) do
        local x, cw = U.column(j)
        w.heads[j] = oneLine(label(p, ns.FIELD_FONT, x, y, cw - 4, col.head))
    end
    for i, prof in ipairs(D.PROFESSIONS) do
        y = y - U.ROW_H
        w.rowY[i] = y
        local cells, texs, hits = {}, {}, {}
        for j = 1, #U.COLUMNS do
            local x, cw = U.column(j)
            local tex = p:CreateTexture(nil, "ARTWORK")
            tex:SetSize(U.ICON, U.ICON)
            tex:SetPoint("TOPLEFT", p, "TOPLEFT", x, y + 2)
            texs[j] = tex
            if j == 1 then
                cells[j] = oneLine(label(p, ns.LABEL_FONT, x + U.ICON + U.ICON_GAP, y, cw - 4 - U.ICON - U.ICON_GAP))
                if not ns.Icons.setProfessionIcon(tex, prof.prof) then tex:Hide() end
            else
                cells[j] = oneLine(label(p, ns.LABEL_FONT, x, y, cw - 4))
                local hit = CreateFrame("Frame", nil, p)
                hit:SetSize(cw - 4, U.ROW_H - 4)
                hit:SetPoint("TOPLEFT", p, "TOPLEFT", x, y + 2)
                hit:EnableMouse(true)
                hit.fs = cells[j]
                hit:SetScript("OnEnter", cellTip)
                hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
                hit:Hide()
                hits[j] = hit
                tex:Hide()
            end
        end
        w.cells[i], w.icons[i], w.hits[i] = cells, texs, hits
    end
    w.note = label(p, ns.LABEL_FONT, rx, y - 38, tw, table.concat(U.TABLE_NOTE, "\n"))
    if w.note.SetWordWrap then w.note:SetWordWrap(true) end
    U.widgets = w
end

local function show()
    C.sweep()
    U.refresh()
    C.tick()
end

ns.Framework.NAMES.page[C.ID] = U.TITLE
ns.Framework.register({
    id = C.ID,
    title = U.TITLE,
    entry = "handbook",
    subTitle = U.TITLE,
    order = 30,
    create = build,
    show = show,
})

C.onChange(function() if U.isShown() then U.refresh() end end)
