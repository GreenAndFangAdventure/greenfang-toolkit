-- CampUI (GF-007-B/C): 冒險指南 →「野外營地」. Left: 我的營火 (everything read
-- from the game; the button for when nothing is detected) and 會友的營火 (a
-- fixed set of rows, reused; reports at one fire are one row). Right: 營地物
-- 品對照 (CampData: first tier by default, all three on 顯示高階物品; the
-- game's own names, ours only when it gives none). Two switches at the top.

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
U.MORE_LABEL, U.LESS_LABEL = "顯示高階物品", "只看第一階"
U.TABLE_NOTE = {
    "坐在營火旁 1 分鐘拿到增益，約 1 小時。",
    "每人在同一個營火放 1 件，營地物品共用 1 小時冷卻。",
    "和職業的同類增益不疊加。",
}
U.COLUMNS = { { key = "prof", w = 70, head = "專業" }, { key = "c1", w = 140, head = "物品" },
    { key = "c2", w = 150, head = "效果" }, { key = "c3", w = 100, head = "學習" } }
U.WIDE_HEADS = { "專業", "第一階（20）", "第二階（140）", "第三階（300）" }

local panel
local w = {}
U.wide = false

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
    elseif m then
        out[#out + 1] = string.format("你在營火旁：%s%s", C.mapName(m.mapID or 0),
            (C.shareOn() and C.agreed()) and "｜每分鐘告訴會友一次" or "")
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

-- The rows of 會友的營火: { text, fire }.
function U.friendRows()
    local out = {}
    for _, f in ipairs(C.fires()) do
        out[#out + 1] = { text = string.format("%s｜%s｜%s", f.name, C.mapName(f.mapID), C.fireTimeText(f)), fire = f }
    end
    return out
end

-- One row of the object table: the four cells' texts.
function U.tableRow(p, wide)
    local function nameOf(t) return t and (D.nameOf(D.BY_SPELL[t[1]] or { spell = t[1], name = t[2] }) or t[2]) or "" end
    if wide then return { p.prof, nameOf(p.tiers[1]), nameOf(p.tiers[2]), nameOf(p.tiers[3]) } end
    local first = p.tiers[1]
    local effect = p.stat and D.EFFECT[p.stat] or "烹飪；可放 3 件物品"
    return { p.prof, nameOf(first), effect, p.stat and D.TIER_LEVEL[1] or "1" }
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
            row.text:SetText(r.text)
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
        for j, fs in ipairs(w.cells[i]) do fs:SetText(cells[j]) end
    end
    w.more:SetText(U.wide and U.LESS_LABEL or U.MORE_LABEL)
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

-- A row's tooltip: who is at the fire and what is there.
local function rowTip(row)
    local f = row.fire
    if not (f and GameTooltip) then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(table.concat(f.names, "、"), 1, 0.82, 0)
    GameTooltip:AddLine(C.fireTimeText(f), 1, 1, 1)
    if #f.objects > 0 then GameTooltip:AddLine("這個營地有：" .. C.objectNames(f.objects), 1, 1, 1, true) end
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
    -- Left column.
    w.mineHead = label(p, ns.FIELD_FONT, 22, -88, 440, "我的營火")
    w.mine = label(p, ns.LABEL_FONT, 22, -114, 440)
    if w.mine.SetWordWrap then w.mine:SetWordWrap(true) end
    if w.mine.SetSpacing then w.mine:SetSpacing(4) end
    w.friendsHead = label(p, ns.FIELD_FONT, 22, -250, 440, "會友的營火")
    w.rows = {}
    for i = 1, C.MAX_ROWS do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(440, 32)
        row:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -274 - (i - 1) * 36)
        row.text = label(row, ns.LABEL_FONT, 4, -7, 330)
        row.map = tb(row, U.MAP_BUTTON, function() if row.fire then ns.CampMap.show(row.fire) end end, 90)
        row.map:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
        row:EnableMouse(true)
        row:SetScript("OnEnter", rowTip)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        row:Hide()
        w.rows[i] = row
    end
    w.empty = label(p, ns.LABEL_FONT, 22, -278 - C.MAX_ROWS * 36, 440)
    -- Right column: 營地物品對照.
    local rx = 490
    w.tableHead = label(p, ns.FIELD_FONT, rx, -88, 200, "營地物品對照")
    w.more = tb(p, U.MORE_LABEL, function() U.wide = not U.wide; U.refresh() end)
    w.more:SetPoint("TOPRIGHT", p, "TOPLEFT", rx + 460, -82)
    w.heads, w.cells = {}, {}
    local y = -120
    local cx = rx
    for i, col in ipairs(U.COLUMNS) do
        w.heads[i] = label(p, ns.FIELD_FONT, cx, y, col.w - 4, col.head)
        cx = cx + col.w
    end
    for i = 1, #D.PROFESSIONS do
        y = y - 26
        cx = rx
        local cells = {}
        for j, col in ipairs(U.COLUMNS) do
            cells[j] = label(p, ns.LABEL_FONT, cx, y, col.w - 4)
            cx = cx + col.w
        end
        w.cells[i] = cells
    end
    w.note = label(p, ns.LABEL_FONT, rx, y - 34, 460, table.concat(U.TABLE_NOTE, "\n"))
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
