-- CampUI (GF-007-B): 冒險指南 →「野外營地」. Left: 我的營火 (everything read
-- from the game; the button for when nothing is detected) and 會友的營火 (a
-- fixed set of rows, reused). Right: 營地物品對照 (fixed data, our own short
-- words, no level-dependent numbers). The two switches sit at the top.

local _, ns = ...
local str = ns.str
local C = ns.Camp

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
U.TABLE_NOTE = {
    "坐在營火旁 1 分鐘拿到增益，約 1 小時。",
    "每人在同一個營火放 1 件，營地物品共用 1 小時冷卻。",
    "和職業的同類增益不疊加。名稱以遊戲為準。",
}

-- 營地物品對照: profession, item (spell ID for the game's own name), effect, level.
-- Sources: Blizzard's camping article and Warcraft Tavern (GF-007-A); the
-- higher campfire levels disagree between guides, so they are not given.
U.OBJECTS = {
    { prof = "烹飪", item = "基本營火", spell = 1229737, effect = "烹飪；可放 3 件物品", level = "1" },
    { prof = "烹飪", item = "熟練／專家營火", effect = "可放 5／10 件物品", level = "較高" },
    { prof = "急救", item = "急救包", effect = "耐力", level = "20" },
    { prof = "釣魚", item = "魚缸", effect = "全屬性（百分比）", level = "20" },
    { prof = "鍊金術", item = "法力之泉", spell = 1230564, effect = "回復法力", level = "20" },
    { prof = "鍛造", item = "磨刀輪", spell = 1230171, effect = "力量", level = "20" },
    { prof = "附魔", item = "附魔魯特琴", effect = "護甲、屬性、抗性", level = "20" },
    { prof = "工程學", item = "試劑機器人", effect = "買試劑（沒有增益）", level = "20" },
    { prof = "草藥學", item = "香氛蠟燭", effect = "智力", level = "20" },
    { prof = "製皮", item = "營帳", spell = 1229432, effect = "休息經驗補到一級的 5%", level = "20" },
    { prof = "剝皮", item = "營地椅", spell = 1229517, effect = "爆擊", level = "20" },
    { prof = "裁縫", item = "陣營旗幟", spell = 1263425, effect = "精神（同陣營）", level = "20" },
    { prof = "採礦", item = "磁石", effect = "攻擊強度（只有一份攻略提到）", level = "約 20" },
}
U.COLUMNS = { { key = "prof", w = 70, head = "專業" }, { key = "item", w = 130, head = "物品" },
    { key = "effect", w = 210, head = "效果" }, { key = "level", w = 50, head = "學習" } }

local panel
local w = {}

function U.isShown() return panel ~= nil and panel.IsVisible ~= nil and panel:IsVisible() and true or false end

-- The 我的營火 lines (plain text; also read by tests).
function U.mineLines()
    local out = {}
    local m = C.mine()
    local auras = C.auras()
    local nearby = false
    for _, a in ipairs(auras or {}) do if a.id == C.NEARBY_AURA then nearby = true end end
    if m then
        out[#out + 1] = string.format("你的營火：%s，%s｜%s", C.mapName(m.mapID or 0), C.leftText(m.endAt) or "",
            "由" .. (C.HOW_TEXT[m.how] or "按鈕") .. "記下")
    else
        out[#out + 1] = nearby and U.NEAR or U.NONE_NEAR
    end
    if auras == nil then
        out[#out + 1] = "營地增益：這個用戶端讀不到"
    else
        local parts = {}
        for _, a in ipairs(auras) do
            parts[#parts + 1] = str(a.name or a.label) .. ((a.left and a.left > 0) and (" 剩 " .. C.mmss(a.left)) or "")
        end
        out[#out + 1] = "營地增益：" .. (#parts > 0 and table.concat(parts, "、") or "沒有")
    end
    local cd = C.objectCooldown()
    out[#out + 1] = "營地物品冷卻：" .. (cd == nil and "讀不到" or cd > 0 and ("剩 " .. C.mmss(cd)) or "沒在冷卻")
    return out
end

-- The rows of 會友的營火: { text, fire }.
function U.friendRows()
    local out = {}
    for _, d in ipairs(C.fires()) do
        out[#out + 1] = { text = string.format("%s｜%s｜%s", d.name, C.mapName(d.mapID), C.leftText(d.endAt) or ""), fire = d }
    end
    return out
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
    for i, o in ipairs(U.OBJECTS) do
        local name = o.spell and C.spellName(o.spell) or nil
        w.cells[i].item:SetText(name or o.item)
    end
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
    w.friendsHead = label(p, ns.FIELD_FONT, 22, -230, 440, "會友的營火")
    w.rows = {}
    for i = 1, C.MAX_ROWS do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(440, 32)
        row:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -254 - (i - 1) * 36)
        row.text = label(row, ns.LABEL_FONT, 4, -7, 330)
        row.map = tb(row, U.MAP_BUTTON, function() if row.fire then ns.CampMap.show(row.fire) end end, 90)
        row.map:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
        row:Hide()
        w.rows[i] = row
    end
    w.empty = label(p, ns.LABEL_FONT, 22, -258 - C.MAX_ROWS * 36, 440)
    -- Right column: 營地物品對照.
    local rx = 490
    w.tableHead = label(p, ns.FIELD_FONT, rx, -88, 460, "營地物品對照")
    w.cells = {}
    local y = -114
    local cx = rx
    for _, col in ipairs(U.COLUMNS) do
        label(p, ns.FIELD_FONT, cx, y, col.w, col.head)
        cx = cx + col.w
    end
    for i, o in ipairs(U.OBJECTS) do
        y = y - 26
        cx = rx
        local cells = {}
        for _, col in ipairs(U.COLUMNS) do
            cells[col.key] = label(p, ns.LABEL_FONT, cx, y, col.w - 4, o[col.key])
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
