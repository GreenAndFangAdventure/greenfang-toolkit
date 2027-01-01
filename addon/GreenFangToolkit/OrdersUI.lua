-- OrdersUI (GF-006-B, spec §10): the 「訂單」 page, the order popup, the fee
-- popup, the strip next to the trade window, the ⚖ scan button next to the
-- auction house, and the number on the minimap button.
--
-- R-10.1/R-10.2: icons first; no explanation lines, no time stamps; tooltips
-- are a name, a number or a very short line. Technical details are only in
-- 同步與診斷 (Diag.ordersText / Diag.pricesText).

local _, ns = ...
local str = ns.str

local UI = {}
ns.OrdersUI = UI

UI.ICON = {
    waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting",
    making = "Interface\\Icons\\Trade_BlackSmithing",
    checking = "Interface\\Icons\\INV_Crate_01",
    deal = "Interface\\RaidFrame\\ReadyCheck-Ready",
    cancel = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    attention = "Interface\\GossipFrame\\AvailableQuestIcon",
    hammer = "Interface\\Icons\\INV_Hammer_20",
    hammerFallback = "Interface\\Icons\\Trade_BlackSmithing",
    guild = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
    gold = "Interface\\MoneyFrame\\UI-GoldIcon",
    free = "Interface\\Icons\\INV_Misc_Gift_01",
    mail = "Interface\\Icons\\INV_Letter_15",
    back = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up",
    undo = "Interface\\Buttons\\UI-RefreshButton",
    scan = "Interface\\Icons\\INV_Misc_Coin_02",
    history = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    paste = "Interface\\Icons\\INV_Scroll_03",
    bag = "Interface\\Icons\\INV_Misc_Bag_08",
    online = "Interface\\FriendsFrame\\StatusIcon-Online",
    unknown = "Interface\\Icons\\INV_Misc_QuestionMark",
    talk = "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon", -- GF-006-F: 密語
    any = "Interface\\Icons\\INV_Misc_GroupNeedMore", -- GF-046-A: 不限定 (as on the adventure tickets)
}
-- GF-FIX-B (owner, spec v2.0 §3): 待受理／已接單／待交付／已成交; 已取消 apart
-- from 已成交. Display names only: the state keys (saved, wire) are unchanged.
UI.STATE_NAME = { waiting = "待受理", making = "已接單", checking = "待交付", deal = "已成交", cancel = "已取消" }
UI.BUTTON = {
    accept = { icon = "deal", tip = "接單" }, decline = { icon = "cancel", tip = "不接" },
    cancel = { icon = "cancel", tip = "取消" }, deal = { icon = "deal", tip = "成交" },
    ["return"] = { icon = "back", tip = "退回" }, deliver = { icon = "mail", tip = "已交付" },
    release = { icon = "cancel", tip = "退單" }, close = { icon = "deal", tip = "工匠結案", hammer = true },
    craft = { icon = "making", tip = "製作" }, -- GF-011-B: opens the profession window (Recipes.openCraft)
    -- GF-006-F: the crafter's 提出修改 window; the customer answers a proposal in it.
    propose = { icon = "paste", tip = "修改" }, answer = { icon = "attention", tip = "看修改" },
    paid = { icon = "gold", tip = "已收款" }, -- GF-006-I: the crafter got the money
}
-- Row buttons that open the 修改 window instead of acting at once.
UI.OPENS = { propose = true, answer = true }
-- Buttons that cancel something wait 5 seconds and can be undone (R-6.7).
UI.DELAYED = { cancel = true, decline = true, release = true, paid = true, -- GF-006-I: 已收款 waits 5 s too (復原)
    deliver = true, deal = true } -- GF-019-B (D-022): 已交付 and 成交 too

local function S() return ns.Share end
local function O() return ns.Orders end
local function P() return ns.Prices end
local Icons = ns.Icons

---------------------------------------------------------------------------
-- Pure helpers (offline tests)
---------------------------------------------------------------------------

-- 12345 -> 1[金] 23[銀] 45[銅]: the numbers with the game's coin icons.
-- GF-UI-H (owner: 金額一律用金／銀／銅圖示): always the icons, also where the
-- client has no GetCoinTextureString (the Forever client showed "1g 23s 45c");
-- the icons are plain |T textures (Interface\\MoneyFrame), no client function.
UI.COIN_TEX = { gold = "Interface\\MoneyFrame\\UI-GoldIcon", silver = "Interface\\MoneyFrame\\UI-SilverIcon",
    copper = "Interface\\MoneyFrame\\UI-CopperIcon" }
function UI.money(c, size)
    c = math.floor(tonumber(c) or 0)
    if ns.Theme and ns.Theme.coinText then return ns.Theme.coinText(c, size) end
    local g, s, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local n = tostring(size or 0)
    local out = {}
    local function part(v, tex) out[#out + 1] = v .. "|T" .. tex .. ":" .. n .. ":" .. n .. ":2:0|t" end
    if g > 0 then part(g, UI.COIN_TEX.gold) end
    if s > 0 then part(s, UI.COIN_TEX.silver) end
    if cu > 0 or #out == 0 then part(cu, UI.COIN_TEX.copper) end
    return table.concat(out, " ")
end

-- R-4.4: how a fee shows: "unset" (grey coin + ?), "free" (gift), "amount".
function UI.feeKind(fee)
    if fee == nil then return "unset" end
    if fee == 0 then return "free" end
    return "amount"
end

-- GF-UI-T: true when the estimate has no price at all for what must be bought
-- (every material bought lacks one): then there is nothing to show but words.
function UI.noEstimate(est)
    if not (est and est.unknown) or est.noList then return false end
    if (est.total or 0) > 0 then return false end
    for _, row in ipairs(est.mats or {}) do if row.total then return false end end
    return true
end

-- Text next to the estimate: "≥" when a price is missing (R-8.2.4).
function UI.totalText(est, fee)
    -- GF-UI-T: no price at all: words, never 「＞0 銅」 (with a fee: the fee, then the words).
    if UI.noEstimate(est) then
        if (fee or 0) > 0 then return UI.money(fee) .. "  " .. UI.TEXT.noEstimateFee end
        return UI.TEXT.noEstimate
    end
    local t = (est and est.total or 0) + (fee or 0)
    local s = UI.money(t)
    -- GF-006-D: also while the material list is not known yet (only the fee is in it).
    if est and (est.unknown or est.noList) then s = "＞" .. s end
    return s
end

---------------------------------------------------------------------------
-- Small widgets
---------------------------------------------------------------------------

-- Inline texture for menus and strings (the game fonts have no emoji).
-- GF-UI-B (GF-UI-A §1.3): 18 px by default, never under 16 next to 16 px text.
UI.INLINE = 18
function UI.tex(key, size)
    return "|T" .. (UI.ICON[key] or key) .. ":" .. tostring(math.max(16, size or UI.INLINE)) .. "|t"
end

local function setIcon(tex, key)
    local path = UI.ICON[key] or key
    if Icons.set(tex, path) then tex:Show(); return true end
    if key == "hammer" and Icons.set(tex, UI.ICON.hammerFallback) then tex:Show(); return true end
    tex:Hide()
    return false
end
UI.setIcon = setIcon

local function itemIcon(tex, itemID, skill)
    local icon
    if itemID and type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then
        icon = ns.call(C_Item.GetItemIconByID, itemID)
    end
    if icon and Icons.set(tex, icon) then tex:Show(); return end
    if skill and Icons.setProfessionIcon(tex, { skillLineID = skill }) then return end
    setIcon(tex, "unknown")
end
UI.itemIcon = itemIcon

-- GF-002-D: label = the short name shown right of the icon (owner: icons
-- alone cannot be understood). b.label is that FontString.
local function setLabel(b, text)
    if not text then if b.label then b.label:SetText(""); b.label:Hide() end return end
    if not b.label then
        -- GF-002-E: the normal font, no fixed width, one line (0.12.2 wrapped 「調/整」).
        -- GF-002-G: the name belongs to the button itself, so it hides with it even
        -- when the page was never shown (0.12.4 left 「邀請下一位」 on the page).
        b.label = ns.freeText(b:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        b.label:SetPoint("LEFT", b, "RIGHT", 4, 0)
        b.label:SetJustifyH("LEFT")
    end
    b.label:SetText(ns.L(text)) -- GF-070-A: the toolkit's language (the text itself in Chinese)
    b.label:Show()
end
UI.setLabel = setLabel

-- Width of an icon button with its name (for laying buttons out in a row).
function UI.buttonSpan(b)
    local w = b.gfWidth or ns.num((b:GetWidth())) or 0
    if b.label and b.label:IsShown() and str(b.label:GetText()) ~= "" then w = w + 4 + ns.measure(b.label) end
    return w
end
-- Put buttons one after another from x (TOPLEFT of parent, or LEFT of a row), gap px apart.
function UI.flow(parent, list, x, y, gap, point)
    for _, b in ipairs(list) do
        b:ClearAllPoints()
        if point == "LEFT" then b:SetPoint("LEFT", parent, "LEFT", x, y or 0)
        else b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y) end
        b.flowX = x
        x = x + UI.buttonSpan(b) + (gap or 14)
    end
    return x
end

local function iconButton(parent, size, key, tip, onClick, label)
    local b = CreateFrame("Button", nil, parent)
    b.labelParent = parent
    b:SetSize(size, size)
    b.gfWidth = size
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    setIcon(b.tex, key)
    b.badge = b:CreateTexture(nil, "OVERLAY")
    b.badge:SetSize(math.floor(size / 2), math.floor(size / 2))
    b.badge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    b.badge:Hide()
    -- GF-002-G (owner: 「選取的圖標，請要用有質感的發亮，不是很俗氣全黃而已」):
    -- chosen = the action bar's glow ring (ADD blend) and a soft inner shine;
    -- not chosen = a little darker, still clear (UI.setSelected).
    b.sel = b:CreateTexture(nil, "OVERLAY")
    b.sel:SetSize(math.floor(size * 1.75), math.floor(size * 1.75))
    b.sel:SetPoint("CENTER", b, "CENTER", 0, 0)
    if not Icons.set(b.sel, UI.GLOW) then b.sel:SetColorTexture(1, 0.85, 0.4, 0.35) end
    if b.sel.SetBlendMode then b.sel:SetBlendMode("ADD") end
    if b.sel.SetVertexColor then b.sel:SetVertexColor(1, 0.85, 0.45) end
    b.sel:Hide()
    b.shine = b:CreateTexture(nil, "OVERLAY")
    b.shine:SetAllPoints()
    if Icons.set(b.shine, UI.SHINE) then
        if b.shine.SetBlendMode then b.shine:SetBlendMode("ADD") end
        b.shine:SetAlpha(0.45)
    end
    b.shine:Hide()
    -- GF-UI-D2: the hover square is the button's own HIGHLIGHT-layer texture, so the
    -- theme can keep it dark when the icon cannot be pressed (Theme.guardHover).
    b.gfHover = b:CreateTexture(nil, "HIGHLIGHT")
    b.gfHover:SetAllPoints(b)
    Icons.set(b.gfHover, "Interface\\Buttons\\ButtonHilight-Square")
    if b.gfHover.SetBlendMode then b.gfHover:SetBlendMode("ADD") end
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b.tip = tip
    b:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.L(self.tip))
        -- GF-006-F: a few buttons explain themselves (修改, 看修改).
        for i, l in ipairs(self.tipLines or {}) do if i > 1 then GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if onClick then b:SetScript("OnClick", onClick) end
    -- GF-UI-D2: lights up only when it can be pressed (no light on a state or an item icon).
    ns.Theme.guardHover(b)
    if label then setLabel(b, label) end
    b:HookScript("OnShow", function(self) if self.label and self.label:GetText() ~= "" then self.label:Show() end end)
    b:HookScript("OnHide", function(self) if self.label then self.label:Hide() end end)
    return b
end
UI.iconButton = iconButton

UI.GLOW = "Interface\\Buttons\\UI-ActionButton-Border"
UI.SHINE = "Interface\\Buttons\\CheckButtonHilight"
UI.DIM = 0.62 -- not chosen: the icon a little darker, never grey
function UI.setSelected(b, on)
    b.selected = on and true or false
    if on then b.sel:Show(); b.shine:Show() else b.sel:Hide(); b.shine:Hide() end
    if b.tex.SetDesaturated then b.tex:SetDesaturated(false) end
    local c = on and 1 or UI.DIM
    if b.tex.SetVertexColor then b.tex:SetVertexColor(c, c, c) end
    b.tex:SetAlpha(1)
    b.dimmed = not on
    if b.label then
        b.label:SetAlpha(1)
        if on then b.label:SetTextColor(1, 0.95, 0.75) else b.label:SetTextColor(0.72, 0.72, 0.72) end
    end
end

-- GF-UI-C (owner: icons on the red buttons too big, with a black square):
-- an icon inside a text button is at most the button's height - 8 px, and a
-- square spell / item icon (Interface\Icons) has its dark border cropped
-- (texture coordinates 0.08 - 0.92). Applied to every text a text button
-- gets, also later ones (SetText).
UI.BUTTON_ICON_MAX = ns.BUTTON_H - 8
local CROP = { 5, 59 } -- of 64: 0.08 - 0.92
function UI.buttonText(text)
    return (tostring(text or ""):gsub("|T([^:|]+):?([^|]*)|t", function(path, rest)
        local n = tonumber(rest:match("^(%d+)")) or UI.BUTTON_ICON_MAX
        n = math.min(n, UI.BUTTON_ICON_MAX)
        if path:lower():find("^interface\\icons\\") then
            return string.format("|T%s:%d:%d:0:0:64:64:%d:%d:%d:%d|t", path, n, n, CROP[1], CROP[2], CROP[1], CROP[2])
        end
        local box = rest:match("^%d+:%d+:%-?%d+:%-?%d+:(%d+:%d+:%d+:%d+:%d+:%d+)$")
        if box then return string.format("|T%s:%d:%d:0:0:%s|t", path, n, n, box) end
        return string.format("|T%s:%d|t", path, n)
    end))
end

-- GF-002-E: a text button as wide as its text (an icon markup counts as one).
-- GF-UI-D: the theme's outlined button (no red UIPanelButton).
-- GF-070-A: the words in the toolkit's language (ns.L: the text itself in
-- Chinese, so nothing changes there); in English a button grows to its words
-- when SetText gives it longer ones later (Chinese keeps its width as before),
-- and an exact width takes a smaller font instead (Locale.fit).
function UI.textButton(parent, text, onClick, minWidth, exactWidth)
    text = ns.L(text)
    local w = exactWidth or math.max(minWidth or 0, ns.labelWidth(text) + 28)
    local b = ns.Theme.button(parent, nil, w, ns.BUTTON_H)
    b.gfWidth, b.gfHeight = w, ns.BUTTON_H
    local set = b.SetText
    b.SetText = function(self, t)
        t = ns.L(t)
        local r = set(self, UI.buttonText(t))
        if ns.Locale and ns.Locale.isEnglish() then
            if exactWidth then
                local fs = self.GetFontString and self:GetFontString()
                if fs then ns.Locale.fit(fs, exactWidth - 12) end
            else
                local need = ns.labelWidth(t) + 28
                if need > (self.gfWidth or 0) then self.gfWidth = need; self:SetWidth(need) end
            end
        end
        return r
    end
    b:SetText(text)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

local function itemTooltip(owner, itemID)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local shown = false
    if itemID and type(GameTooltip.SetItemByID) == "function" then
        shown = pcall(GameTooltip.SetItemByID, GameTooltip, itemID)
    end
    if not shown then GameTooltip:AddLine("#" .. tostring(itemID or "?")) end
    GameTooltip:Show()
end

-- GF-006-D: the count on a material icon of an order row (the customer brings
-- part of it), in the game's item-count font at the bottom right; nil hides it.
function UI.matCount(b, text)
    if not b.countText then
        if not text then return end
        b.countText = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.countText:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    end
    b.countText:SetText(text or "")
    if text then b.countText:Show() else b.countText:Hide() end
end

-- GF-006-D: a material icon on an order row: the item, then who brings how many.
function UI.matTip(b)
    if ns.Widgets.rowTip then ns.Widgets.rowTip(b) else GameTooltip:SetOwner(b, "ANCHOR_RIGHT") end
    local shown = b.itemID and type(GameTooltip.SetItemByID) == "function" and pcall(GameTooltip.SetItemByID, GameTooltip, b.itemID)
    if not shown then GameTooltip:AddLine("#" .. tostring(b.itemID or "?")) end
    local need, own = b.need or 0, b.own or 0
    local line
    if own >= need and need > 0 then line = "下單人全部自帶（" .. need .. " 個）"
    elseif own > 0 then line = "下單人自帶 " .. own .. " 個，工匠準備 " .. (need - own) .. " 個（共需 " .. need .. " 個）"
    else line = "工匠準備（共需 " .. need .. " 個）" end
    GameTooltip:AddLine(line, 1, 0.82, 0, true)
    GameTooltip:AddLine("打勾＝下單人全部自帶；角落數字＝下單人自帶的個數；沒有記號＝工匠準備", 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
    b.matLine = line
end

local function memberOf(a) return a and S().memberFor(a) or nil end
local function shortOf(a)
    local m = memberOf(a)
    return m and ns.shortName(m.name) or "?"
end

-- Coin icon for a fee: amount, free or not filled in (grey + "?").
local function showFee(tex, label, fee)
    local kind = UI.feeKind(fee)
    if kind == "free" then
        setIcon(tex, "free"); if tex.SetDesaturated then tex:SetDesaturated(false) end
        label:SetText("")
    elseif kind == "unset" then
        setIcon(tex, "gold"); if tex.SetDesaturated then tex:SetDesaturated(true) end
        label:SetText("?")
    else
        tex:Hide()
        label:SetText(UI.money(fee))
    end
    return kind
end
UI.showFee = showFee

---------------------------------------------------------------------------
-- The orders page
---------------------------------------------------------------------------

local ROW_HEIGHT = ns.PAGE_ROW -- GF-002-F: 36
-- GF-006-I: the money column: the coin (free / not filled in) at FEE_X, the
-- amount after it; an amount alone starts at FEE_X (138 px, room for
-- 99999 gold 99 99 — the old 108 px cut anything from 10 gold); 未付款 /
-- 已付款 in a small font under the amount. The state icon after it.
UI.FEE_X, UI.FEE_W, UI.STATE_X = 466, 138, 610
UI.PAY_FONT = "GameFontNormalSmall"
UI.PAY_TEXT = { unpaid = "未付款", paid = "已付款", waiting = "待付款", sent = "已寄款" } -- GF-019-C: sent
-- Amount (and the coin) on the row's middle, or a little up with the payment under it.
function UI.placeFee(row, coin, withPay)
    local x = coin and (UI.FEE_X + 24) or UI.FEE_X
    local y = withPay and 7 or 0
    row.fee:ClearAllPoints(); row.fee:SetPoint("LEFT", row, "LEFT", x, y)
    row.fee:SetWidth(UI.FEE_W - (coin and 24 or 0))
    row.coin:ClearAllPoints(); row.coin:SetPoint("LEFT", row, "LEFT", UI.FEE_X, y)
end
UI.ROW_WIDTH = 1030 -- GF-002-E: the wider window
UI.CRAFTER_LINK_W = 240 -- GF-006-G: 「工匠：名字」 on someone else's order
UI.OTHERS_GAP = 32 -- GF-006-G: 看別人的單 after 我的服務
local panel, scroll, content, profBar
local rowWidgets, shownRows, profButtons = {}, {}, {}
local pendingPress = {} -- [id .. button] = true while a delayed press can be undone

function UI.ownCraftSkills()
    local a = S().selfAuthor()
    local list = {}
    local profs = a and S().decoded(a, "P") or nil
    for _, p in ipairs(type(profs) == "table" and profs or {}) do
        local id = ns.num(p.skillLineID)
        if id and ns.Recipes.CRAFTS[id] then list[#list + 1] = id end
    end
    -- GF-041-A: and my class services (盜賊開鎖, 法師卷軸), after the professions.
    local CS = ns.ClassServices
    if CS and a then
        local mine = CS.expand(S().decoded(a, CS.GROUP))
        for _, skill in ipairs(CS.SKILL_ORDER) do if mine[skill] then list[#list + 1] = skill end end -- GF-042-A: and portals, 召喚
    end
    return list
end
-- GF-041-A: the bar over the order list has room for four groups; a fifth
-- (a class service after four professions) stays in 「我的服務」 only.
UI.PROF_BAR_MAX = 4
function UI.barSkills()
    local list = UI.ownCraftSkills()
    if #list <= UI.PROF_BAR_MAX then return list end
    local out = {}
    for _, s in ipairs(list) do
        if #out < UI.PROF_BAR_MAX and not (ns.ClassServices and ns.ClassServices.isSkill(s)) then out[#out + 1] = s end
    end
    return out
end

-- The list the page draws: header rows and order rows (R-10.3: only rows in view get frames).
function UI.pageRows()
    local me = S().selfAuthor() or O().xgMe() -- GF-035-E: without a guild, my cross-guild key
    if not me then return {} end
    local withOthers = O().showOthers()
    local received, placed, others = O().rowsFor(me, ns.Data.player().guid, withOthers)
    local out = {}
    if #received > 0 then
        out[#out + 1] = { header = ns.GameIcons.markup("received", 16) .. " 收到的", count = #received } -- GF-002-C
        for _, r in ipairs(received) do out[#out + 1] = r end
    end
    if #placed > 0 then
        out[#out + 1] = { header = ns.GameIcons.markup("placed", 16) .. " 我下的", count = #placed }
        for _, r in ipairs(placed) do out[#out + 1] = r end
    end
    -- GF-006-G: 看別人的單 on: their own part, after mine (always its header,
    -- so the box being on is seen even when there is nothing).
    if withOthers then
        out[#out + 1] = { header = UI.TEXT.othersHead .. (#others == 0 and UI.TEXT.othersNone or ""),
            count = #others, others = true }
        for _, r in ipairs(others) do out[#out + 1] = r end
    end
    return out
end

-- GF-UI-B (GF-UI-A §2.9 item 3): the clock the undo swirl runs on.
local function clock() return ns.num((ns.call(GetTime))) or ns.now() end
UI.clock = clock

local function press(row, button)
    local v = row.view
    if UI.OPENS[button] then UI.openProposal(v); return "opened" end
    local key = v.id .. "|" .. button
    if UI.DELAYED[button] then
        if pendingPress[key] then pendingPress[key] = nil; UI.refresh(); return "undone" end
        pendingPress[key] = clock() -- when it started (the swirl on the button)
        UI.refresh()
        ns.after(O().UNDO, function()
            if not pendingPress[key] then return end
            pendingPress[key] = nil
            O().press(v, button)
            UI.refresh()
        end)
        return "delayed"
    end
    local ok = O().press(v, button)
    UI.refresh()
    return ok and "done" or "failed"
end
UI.press = press
UI.pendingPress = pendingPress

local function newRow(i)
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(UI.ROW_WIDTH, ROW_HEIGHT)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.att = row:CreateTexture(nil, "ARTWORK"); row.att:SetSize(20, 20); row.att:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.item = iconButton(row, 32, "unknown", nil)
    row.item:SetPoint("LEFT", row, "LEFT", 24, 0)
    row.item:SetScript("OnEnter", function(self)
        local v = self:GetParent().view
        -- GF-042-A: a class service: its name, and 要召到哪 on a 召喚 order.
        local CS = ns.ClassServices
        if v and CS and CS.isService(v.recipe) then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(CS.name(v.recipe) or "", 1, 1, 1)
            if v.dest then GameTooltip:AddLine(UI.DEST_LABEL .. "：" .. v.dest, 1, 0.82, 0, true) end
            GameTooltip:Show()
            return
        end
        itemTooltip(self, v and v.item)
    end)
    ns.Theme.infoOnly(row.item) -- GF-002-D: shows the item on hover, nothing to click; GF-UI-D2: no light
    row.qty = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    row.qty:SetPoint("LEFT", row, "LEFT", 62, 0); row.qty:SetWidth(84); row.qty:SetJustifyH("LEFT"); row.qty:SetWordWrap(false)
    row.cls = row:CreateTexture(nil, "ARTWORK"); row.cls:SetSize(22, 22); row.cls:SetPoint("LEFT", row, "LEFT", 150, 0)
    row.who = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    row.who:SetPoint("LEFT", row, "LEFT", 176, 0); row.who:SetWidth(104); row.who:SetJustifyH("LEFT"); row.who:SetWordWrap(false)
    -- GF-006-F: 密語 the other side of the order (opens the whisper box; nothing is
    -- sent). The row has no room for one more named button: the other side's
    -- name is the button (its name is the person's name), a chat bubble after it.
    row.talk = CreateFrame("Button", nil, row)
    row.talk:SetSize(130, 28)
    row.talk:SetPoint("LEFT", row, "LEFT", 176, 0)
    -- Its visible name is the person's name (row.who, which keeps its own width).
    row.talk.fieldNamed = "密語"
    row.talk.icon = row.talk:CreateTexture(nil, "ARTWORK"); row.talk.icon:SetSize(20, 20)
    row.talk.icon:SetPoint("LEFT", row, "LEFT", 284, 0)
    Icons.set(row.talk.icon, UI.ICON.talk)
    row.talk.gfHover = row.talk:CreateTexture(nil, "HIGHLIGHT")
    row.talk.gfHover:SetAllPoints(row.talk)
    Icons.set(row.talk.gfHover, "Interface\\QuestFrame\\UI-QuestTitleHighlight")
    if row.talk.gfHover.SetBlendMode then row.talk.gfHover:SetBlendMode("ADD") end
    row.talk.tip = UI.TALK_TIP
    row.talk:SetScript("OnEnter", function(self) UI.hint(self, { "密語", UI.TALK_TIP }) end)
    row.talk:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.talk:SetScript("OnClick", function() if row.view then UI.whisperOther(row.view, row.talkTo) end end)
    -- GF-006-G: on someone else's order, where my buttons would be: its crafter
    -- (click = 密語 him), or 「公會單，等人接」 (nothing to click).
    row.crafterLink = CreateFrame("Button", nil, row)
    row.crafterLink:SetSize(UI.CRAFTER_LINK_W, 28)
    row.crafterLink:SetPoint("LEFT", row, "LEFT", 700, 0)
    row.crafterLink.text = ns.freeText(row.crafterLink:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    row.crafterLink.text:SetPoint("LEFT", row.crafterLink, "LEFT", 4, 0)
    row.crafterLink.text:SetJustifyH("LEFT")
    row.crafterLink.gfHover = row.crafterLink:CreateTexture(nil, "HIGHLIGHT")
    row.crafterLink.gfHover:SetAllPoints(row.crafterLink)
    Icons.set(row.crafterLink.gfHover, "Interface\\QuestFrame\\UI-QuestTitleHighlight")
    if row.crafterLink.gfHover.SetBlendMode then row.crafterLink.gfHover:SetBlendMode("ADD") end
    row.crafterLink:SetScript("OnEnter", function(self) if self.to then UI.hint(self, { "密語", UI.TALK_TIP }) end end)
    row.crafterLink:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.crafterLink:SetScript("OnClick", function(self) if row.view and self.to then UI.whisperOther(row.view, self.to) end end)
    row.crafterLink:Hide()
    -- GF-UI-B (GF-UI-A §2.9 item 2): materials 28 px, the coin 20 px.
    row.mats = {}
    for k = 1, 5 do
        local m = iconButton(row, ns.ROW_ICON, "unknown", nil)
        m:SetPoint("LEFT", row, "LEFT", 312 + (k - 1) * 30, 0)
        m:SetScript("OnEnter", function(self) UI.matTip(self) end)
        ns.Theme.infoOnly(m)
        row.mats[k] = m
    end
    row.coin = row:CreateTexture(nil, "ARTWORK"); row.coin:SetSize(20, 20); row.coin:SetPoint("LEFT", row, "LEFT", UI.FEE_X, 0)
    -- GF-006-I: the amount takes the coin's place when there is no coin (an
    -- amount has none): 138 px, room for 99999 gold 99 99; the payment under it.
    row.fee = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    row.fee:SetWidth(UI.FEE_W); row.fee:SetJustifyH("LEFT"); row.fee:SetWordWrap(false)
    UI.placeFee(row, false, false)
    -- GF-019-B: the words sit on a small button: the crafter's click is
    -- 已收款 (未付款) or 改回未付款 (已付款); for anyone else they are only words.
    row.payBtn = UI.newPayButton(row)
    row.pay = row.payBtn.text
    row.payBtn:Hide()
    row.state = iconButton(row, ns.ROW_ICON, "waiting", nil)
    ns.Theme.infoOnly(row.state) -- GF-UI-D2: the state (取消, 成交...) only shows a tooltip: no light
    row.state:SetPoint("LEFT", row, "LEFT", UI.STATE_X, 0)
    row.buttons = {}
    -- GF-002-E: the buttons follow each other by their measured names.
    UI.ROW_BUTTON_X = 700
    for k = 1, 4 do -- GF-006-F: four (修改 or 看修改 next to the three before)
        local b = iconButton(row, ns.ROW_ICON, "deal", nil)
        b:SetPoint("LEFT", row, "LEFT", UI.ROW_BUTTON_X, 0)
        -- GF-UI-B: the action bar's cooldown swirl while a press can be undone (5 s).
        b.cd = ns.createFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cd:SetAllPoints(b)
        if b.cd.SetReverse then pcall(b.cd.SetReverse, b.cd, false) end
        b.cd:Hide()
        -- GF-FIX-C (review mid-9): one handler per button, made here; it reads the
        -- button's action when clicked (no new closure on every fill or scroll).
        b.pressClick = function(self) if self.action and self.action ~= "craft" then press(row, self.action) end end
        row.buttons[k] = b
    end
    row.head = row:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
    row.head:SetPoint("LEFT", row, "LEFT", 6, 0)
    -- GF-016: the row 我的業務 opened (UI.focus), lit with the quest log's highlight.
    row.focusMark = row:CreateTexture(nil, "BORDER")
    row.focusMark:SetAllPoints()
    -- GF-FIX-C (review mid-25): two backslashes (one was eaten by Lua: the mark never showed).
    Icons.set(row.focusMark, "Interface\\QuestFrame\\UI-QuestTitleHighlight")
    if row.focusMark.SetBlendMode then row.focusMark:SetBlendMode("ADD") end
    row.focusMark:Hide()
    rowWidgets[i] = row
    return row
end

---------------------------------------------------------------------------
-- GF-019-B (owner 2026-12-02, D-022): the payment words take the crafter's
-- click. 未付款 → 已收款 (製作中 too; waits 5 s, 復原 as the 已收款 button);
-- 已付款 → asks first, then 改回未付款 (the customer gets a notice). A thin
-- line under the words and the row light on the mouse say it is a button.
---------------------------------------------------------------------------
UI.PAY_W, UI.PAY_H = 56, 16
UI.PAY_UNDO = "復原"
UI.UNPAY_ASK = "把委託 %s 改回未付款？下單人會收到通知"
-- GF-019-C: the customer's 已寄款 (gold mailed, the crafter has not taken it yet).
UI.CLEAR_SENT_ASK = "清除委託 %s 的已寄款記號？只改你這邊的顯示，工匠不會收到通知"
function UI.sentHint(v, sent)
    local m = v and v.crafter and S().memberFor(v.crafter)
    local who = m and ns.shortName(m.name) or "工匠"
    local lines = { "已寄款", string.format("已寄 %s，等 %s 收信；對方收信後會自動變成已付款。", UI.money(sent.money), who) }
    local short = O().priceOf(v) - sent.money
    if short > 0 then lines[#lines + 1] = string.format("比價格少 %s。", UI.money(short)) end
    lines[#lines + 1] = "寄錯人、或錢被退回時，點這裡清除已寄款記號（先問一次）。寄出 30 天還沒被收，會自動回到未付款。"
    return lines
end
function UI.newPayButton(row)
    local b = CreateFrame("Button", nil, row)
    b.row = row
    b:SetSize(UI.PAY_W, UI.PAY_H)
    b:SetPoint("TOPLEFT", row, "LEFT", UI.FEE_X, -1)
    b.text = ns.freeText(b:CreateFontString(nil, "ARTWORK", UI.PAY_FONT))
    b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.text:SetJustifyH("LEFT")
    b.line = b:CreateTexture(nil, "ARTWORK") -- the underline: a link to click
    b.line:SetHeight(1)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 1)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 1)
    b.line:Hide() -- its colour: the words' (UI.fillPayButton)
    b.gfHover = b:CreateTexture(nil, "HIGHLIGHT")
    b.gfHover:SetAllPoints(b)
    Icons.set(b.gfHover, "Interface\\QuestFrame\\UI-QuestTitleHighlight")
    if b.gfHover.SetBlendMode then b.gfHover:SetBlendMode("ADD") end
    b:SetScript("OnEnter", function(self) if self.payAction then UI.hint(self, self.hintLines) end end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self) return UI.payClick(self.row) end)
    b:EnableMouse(false)
    return b
end
-- action: Orders.payAction(v, me) ("paid", "unpaid" or nil = only words).
function UI.fillPayButton(row, v, action)
    local b = row.payBtn
    if not row.pay:IsShown() then
        b.payAction = nil; b:EnableMouse(false); b.line:Hide(); b:Hide()
        return
    end
    b.payAction = action
    local waiting = action == "paid" and pendingPress[v.id .. "|paid"] ~= nil
    local sent = action == "clearSent" and ns.Delivery.sentFor(v) or nil
    if sent then
        b.hintLines = UI.sentHint(v, sent)
    elseif waiting then
        row.pay:SetText(UI.PAY_UNDO)
        ns.setTextColor(row.pay, "warn")
        b.hintLines = UI.HINT.payUndo
    else
        b.hintLines = action == "paid" and UI.HINT.payPaid or (action == "unpaid" and UI.HINT.payBack) or nil
    end
    b:EnableMouse(action ~= nil)
    if action then
        local c = ns.COLOR[sent and "formed" or (O().payState(v) == "paid" and not waiting and "good" or "warn")]
        if b.line.SetColorTexture then b.line:SetColorTexture(c[1], c[2], c[3], 0.8) end
        b.line:Show()
    else
        b.line:Hide()
    end
    b:Show()
end
-- The click on the words (the crafter's own order).
function UI.payClick(row)
    local v = row and row.view
    -- GF-019-C: my 已寄款 (I am the customer): clear it after asking.
    if v and v.customer == S().selfAuthor() and ns.Delivery.sentFor(v) then
        ns.Widgets.confirm(string.format(UI.CLEAR_SENT_ASK, O().notifyItemName(v)), function()
            ns.Delivery.clearSent(v)
            UI.refresh()
        end)
        return "confirm"
    end
    local action = v and O().payAction(v, S().selfAuthor())
    if action == "paid" then return press(row, "paid") end -- 5 s, a second click undoes it
    if action == "unpaid" then
        ns.Widgets.confirm(string.format(UI.UNPAY_ASK, O().notifyItemName(v)), function()
            O().press(v, "unpaid")
            UI.refresh()
        end)
        return "confirm"
    end
    return nil
end

-- The swirl on a row button: started at `at` (UI.clock), O().UNDO seconds long.
function UI.setSwirl(b, at)
    local cd = b.cd
    if not cd then return end
    if at and type(cd.SetCooldown) == "function" then
        cd:Show()
        pcall(cd.SetCooldown, cd, at, O().UNDO)
        cd.gfStart, cd.gfDuration = at, O().UNDO
    else
        cd.gfStart, cd.gfDuration = nil, nil
        cd:Hide()
    end
end

local function fillRow(row, data, i)
    ns.stripe(row.bg, i) -- GF-UI-B: the shared stripe
    local parts = { row.att, row.item, row.qty, row.cls, row.who, row.coin, row.fee, row.state }
    if data.header then
        for _, w in ipairs(parts) do w:Hide() end
        row.talk:Hide()
        row.crafterLink:Hide()
        for _, m in ipairs(row.mats) do m:Hide() end
        for _, b in ipairs(row.buttons) do b:Hide() end
        row.payBtn:Hide() -- GF-019-B
        row.head:SetText(data.header)
        row.head:Show()
        row.view = nil
        UI.fillXgTag(row, nil) -- GF-035-E
        return
    end
    row.head:Hide()
    for _, w in ipairs(parts) do w:Show() end
    local v = data.view
    row.view = v
    local me = UI.rowMe(v) -- GF-035-E: my side on a cross-guild row (else my author, as before)
    if data.attention then setIcon(row.att, "attention") else row.att:Hide() end
    UI.fillXgTag(row, v) -- GF-035-E: where a cross-guild row came from (nothing on the others)
    itemIcon(row.item.tex, v.item, v.skill)
    local qty = "x" .. v.qty
    if v.progress > 0 and v.progress < v.qty then qty = qty .. "  " .. v.progress .. "/" .. v.qty end
    row.qty:SetText(qty)
    -- The other side: the customer (for my jobs) or the crafter (for my orders).
    -- GF-006-G: on someone else's order, the customer (the crafter is on the right).
    local isOther = data.other == true
    local other = v.customer == me and v.crafter or v.customer
    if isOther then other = v.customer end
    row.talkTo = isOther and v.customer or nil
    if v.test then
        -- GF-UI-B: a test order (to myself, local only): the test icon and 測試.
        if not ns.GameIcons.set(row.cls, "test") then row.cls:Hide() end
        row.who:SetText("測試")
        ns.setTextColor(row.who, "warn")
    elseif v.customer == me and v.guild and not v.crafter then
        setIcon(row.cls, "guild")
        row.who:SetText("公會")
        row.who:SetTextColor(0.9, 0.9, 0.9)
    elseif v.xg and other and not memberOf(other) then
        UI.fillXgWho(row, v, other) -- GF-035-E: someone outside the guild
    else
        local m = memberOf(other)
        if m and Icons.setClassIcon(row.cls, m.classToken) then row.cls:Show() else row.cls:Hide() end
        row.who:SetText(m and ns.shortName(m.name) or "?")
        -- GF-006-I (the name was cut: a 6-character name and the online icon
        -- did not fit 104 px): online = the class colour, offline = grey, as
        -- the game's guild list; no icon after the name.
        local c = Icons.classColor(m and m.classToken)
        if m and m.online then row.who:SetTextColor(c[1], c[2], c[3]) else row.who:SetTextColor(0.5, 0.5, 0.5) end
    end
    -- GF-006-F: 密語 the other side (not on a test order or an order nobody took yet).
    if UI.whisperTarget(v, me, row.talkTo) then row.talk:Show() else row.talk:Hide() end
    -- Materials the customer gives (ticked) and the ones the crafter gives.
    local r = v.recipe and P().cachedReagents(v.recipe)
    local k = 0
    local crafts = r and math.ceil(v.qty / math.max(1, r.yield or 1)) or 1
    for _, x in ipairs(r and r.list or {}) do
        k = k + 1
        local m = row.mats[k]
        if not m then break end
        itemIcon(m.tex, x.id)
        m.itemID = x.id
        -- GF-006-D: ✓ = the customer brings all of it; a number = brings that many
        -- (part of it); nothing = the crafter provides it. Old orders wrote the
        -- whole need, so they still show ✓.
        local need, own = x.n * crafts, v.mats[x.id] or 0
        m.need, m.own = need, own
        if own >= need then setIcon(m.badge, "deal") else m.badge:Hide() end
        UI.matCount(m, own > 0 and own < need and tostring(own) or nil)
        m:Show()
    end
    for j = k + 1, #row.mats do row.mats[j]:Hide() end
    -- Review 5-3: the fee the customer wrote; at 0 the quote only says free / not filled in.
    -- GF-006-F: an order with a 下單價格 shows it (0 = free); older orders their fee, as before.
    -- GF-006-G: an order whose price I may not see says 「不公開」 (never the amount).
    -- GF-006-I: 未付款 / 已付款 under the amount (a price > 0, not cancelled);
    -- someone else's order only when its price is public.
    local payKey = O().payState(v)
    if isOther and not v.pricePublic then payKey = nil end
    -- GF-019-C: I mailed the gold, the crafter has not recorded it yet: 已寄款.
    local sent = (payKey == "unpaid" and not isOther and v.customer == me) and ns.Delivery.sentFor(v) or nil
    if sent then payKey = "sent" end
    if isOther and not O().priceVisible(v, me, ns.Data.player().guid) then
        row.coin:Hide()
        row.fee:SetText(UI.TEXT.hidden)
        ns.setTextColor(row.fee, "muted")
        row.feeHidden = true
        payKey = nil
    else
        local pay = O().priceOf(v)
        showFee(row.coin, row.fee, pay > 0 and pay or ((v.price ~= nil or v.feeQuoted ~= nil) and 0 or nil))
        if row.feeHidden then row.fee:SetTextColor(1, 1, 1); row.feeHidden = nil end
    end
    UI.placeFee(row, row.coin:IsShown(), payKey ~= nil)
    row.payKey = payKey
    if payKey then
        row.pay:SetText(UI.PAY_TEXT[payKey])
        ns.setTextColor(row.pay, payKey == "paid" and "good" or (payKey == "sent" and "formed" or "warn"))
        row.pay:Show()
    else
        row.pay:SetText(""); row.pay:Hide()
    end
    UI.fillPayButton(row, v, (not isOther) and (sent and "clearSent" or O().payAction(v, me)) or nil) -- GF-019-B, GF-019-C
    -- State icon; a crafter's close carries a small hammer, a cancel the canceller's class.
    setIcon(row.state.tex, v.state)
    row.state.badge:Hide()
    if v.state == "deal" and v.closedBy == "crafter" then setIcon(row.state.badge, "hammer") end
    if v.state == "cancel" then
        local who = v.closedBy == "crafter" and v.crafter or v.customer
        local m = memberOf(who)
        if m and Icons.setClassIcon(row.state.badge, m.classToken) then row.state.badge:Show() end
    end
    if v.uncertain and v.state == "checking" then setIcon(row.state.badge, "unknown") end
    local red = data.attention and data.attention.red
    if row.state.tex.SetVertexColor then
        if red then row.state.tex:SetVertexColor(1, 0.3, 0.3) else row.state.tex:SetVertexColor(1, 1, 1) end
    end
    local days = math.floor((S().serverNow() - (v.since or 0)) / 86400)
    row.state.tip = UI.STATE_NAME[v.state] .. (days >= 1 and ("  " .. days .. " 天") or "")
    -- GF-006-I: 成交 and not paid: 待付款 (it stays on the list until paid).
    local stateName = UI.STATE_NAME[v.state]
    if O().awaitingPay(v) and not (isOther and not v.pricePublic) then stateName = UI.PAY_TEXT[sent and "sent" or "waiting"] end
    row.state.tip = stateName .. (days >= 1 and ("  " .. days .. " 天") or "")
    setLabel(row.state, stateName) -- GF-002-D
    -- Buttons this viewer may press (R-6.2).
    -- GF-006-G: someone else's order: only to look at (no button of mine).
    local list = isOther and {} or O().buttons(v, me)
    if not isOther and UI.showsCraft(v, me) and #list < #row.buttons then list[#list + 1] = "craft" end
    -- GF-006-K: 推薦 on my 成交 row (after 已收款; ns.Recommend says when).
    -- 0.16.54: cross-guild rows too (X5's rowButton answers v.xg from db.xg),
    -- and X5's 不推薦 beside it when there is room (after 推薦, which matters more).
    local rec = (not isOther) and ns.Recommend and ns.Recommend.rowButton(v) or nil
    if rec and #list < #row.buttons then list[#list + 1] = "recommend" end
    if rec and rec.neg and #list < #row.buttons then list[#list + 1] = "neg" end
    UI.fillCrafterLink(row.crafterLink, isOther and v or nil, me)
    for j, b in ipairs(row.buttons) do
        local name = list[j]
        if b.tex.SetTexCoord then b.tex:SetTexCoord(0, 1, 0, 1) end
        if b.tex.SetDesaturated then b.tex:SetDesaturated(false) end
        if b.SetEnabled then b:SetEnabled(true) end
        if b.label and b.label.SetFontObject then b.label:SetFontObject(ns.LABEL_FONT) end
        if name == "craft" then
            UI.fillCraftButton(b, v)
        elseif name == "recommend" then
            UI.fillRecommendButton(b, v, rec) -- GF-006-K
        elseif name == "neg" then
            UI.fillNegButton(b, v, rec.neg) -- 0.16.54 (GF-035-G)
        elseif name then
            local spec = UI.BUTTON[name]
            local key = v.id .. "|" .. name
            if pendingPress[key] then setIcon(b.tex, "undo"); b.tip = "復原"
            else setIcon(b.tex, spec.icon); b.tip = spec.tip end
            UI.setSwirl(b, pendingPress[key] and (type(pendingPress[key]) == "number" and pendingPress[key] or clock()) or nil)
            setLabel(b, b.tip)
            b.tipLines = UI.HINT[name]
            if spec.hammer then setIcon(b.badge, "hammer") else b.badge:Hide() end
            if b.onClick ~= b.pressClick then b:SetScript("OnClick", b.pressClick); b.onClick = b.pressClick end
            b.action = name
            b:Show()
        else
            b:Hide(); b.action = nil
            UI.setSwirl(b, nil)
        end
    end
    local shown = {}
    for _, b in ipairs(row.buttons) do if b:IsShown() then shown[#shown + 1] = b end end
    UI.flow(row, shown, UI.ROW_BUTTON_X, 0, 16, "LEFT")
    -- GF-006-I: a button that would leave the row is not drawn (the list's
    -- order puts the ones that matter most first).
    for _, b in ipairs(shown) do
        if b.flowX + UI.buttonSpan(b) > UI.ROW_WIDTH then b:Hide(); b.action = nil end
    end
end

-- GF-006-G: the crafter of someone else's order (v), or hidden (v nil).
function UI.fillCrafterLink(b, v, me)
    if not v then b:Hide(); b.to = nil; return end
    local m = v.crafter and memberOf(v.crafter) or nil
    if m then
        local text = UI.TEXT.crafterOf .. ns.shortName(m.name)
        if m.online then text = text .. " " .. UI.tex("online", 16) end
        b.text:SetText(text)
        local c = Icons.classColor(m.classToken)
        b.text:SetTextColor(c[1], c[2], c[3])
        b.to = v.crafter ~= me and v.crafter or nil
    else
        b.text:SetText(v.guild and UI.TEXT.guildOpen or (UI.TEXT.crafterOf .. "?"))
        b.text:SetTextColor(0.72, 0.72, 0.72)
        b.to = nil
    end
    -- Only a name takes a click (密語); the words alone are not a button.
    b:EnableMouse(b.to ~= nil)
    b:Show()
end

-- GF-006-K 「推薦」／「已推薦」 on my 成交 row (rec = Recommend.rowButton(v)):
-- a press waits Recommend.UNDO seconds (the swirl; pressed again = 復原), then
-- gives (or takes back) the 推薦. Greyed with the reason when it cannot be given.
UI.ICON.recommend = "Interface\\RaidFrame\\ReadyCheck-Ready"
local function recommendClick(self)
    local id = self.recId
    if not id then return end
    self.lastPress = ns.Recommend.toggle(id)
    UI.refresh()
end
function UI.fillRecommendButton(b, v, rec)
    local R = ns.Recommend
    local label = rec.pendingAt and R.BUTTON.undo or R.BUTTON[rec.name]
    if rec.pendingAt then setIcon(b.tex, "undo") else setIcon(b.tex, "recommend") end
    if b.tex.SetDesaturated then b.tex:SetDesaturated(not rec.enabled) end
    b.tip = label
    b.tipLines = rec.enabled and R.HINT[rec.name] or { label, R.WHY[rec.why] or "" }
    UI.setSwirl(b, rec.pendingAt)
    setLabel(b, label)
    if b.label and b.label.SetFontObject then b.label:SetFontObject(rec.enabled and ns.LABEL_FONT or ns.DISABLED_FONT) end
    b.badge:Hide()
    b.recId = v.id
    if b.onClick ~= recommendClick then b:SetScript("OnClick", recommendClick); b.onClick = recommendClick end
    if b.SetEnabled then b:SetEnabled(rec.enabled) end
    b.action = "recommend"
    b:Show()
end

-- 0.16.54 (GF-035-G) 「不推薦」／「已不推薦」 beside 推薦 (neg = rec.neg from
-- Recommend.rowButton): same 5-second swirl and 復原 as 推薦.
UI.ICON.neg = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local function negClick(self)
    local id = self.recId
    if not id then return end
    self.lastPress = ns.Recommend.toggleNeg(id)
    UI.refresh()
end
function UI.fillNegButton(b, v, neg)
    local R = ns.Recommend
    local label = neg.pendingAt and R.BUTTON.undo or R.BUTTON_NEG[neg.name]
    if neg.pendingAt then setIcon(b.tex, "undo") else setIcon(b.tex, "neg") end
    if b.tex.SetDesaturated then b.tex:SetDesaturated(not neg.enabled) end
    b.tip = label
    b.tipLines = neg.enabled and R.HINT[neg.name] or { label, R.WHY[neg.why] or "" }
    UI.setSwirl(b, neg.pendingAt)
    setLabel(b, label)
    if b.label and b.label.SetFontObject then b.label:SetFontObject(neg.enabled and ns.LABEL_FONT or ns.DISABLED_FONT) end
    b.badge:Hide()
    b.recId = v.id
    if b.onClick ~= negClick then b:SetScript("OnClick", negClick); b.onClick = negClick end
    if b.SetEnabled then b:SetEnabled(neg.enabled) end
    b.action = "neg"
    b:Show()
end

-- GF-011-B 「製作」: on an order I accepted (製作中, I am the crafter; a test
-- order to myself too). Opens my profession window, the recipe selected
-- when the client can; nothing is crafted for the player.
function UI.showsCraft(v, me)
    -- GF-041-A: a class service is not made in a profession window.
    if ns.ClassServices and ns.ClassServices.isSkill(v.skill) then return false end
    return v.state == "making" and v.skill ~= nil and (v.crafter == me or v.test == true)
end
local function craftClick(self)
    local v = self.craftView
    if not v then return end
    self.lastCraft = ns.Recipes.openCraft(v.skill, v.recipe)
end
function UI.fillCraftButton(b, v)
    local R = ns.Recipes
    local can, why = R.canCraft(v.skill)
    if not Icons.setProfessionIcon(b.tex, { skillLineID = v.skill }) then setIcon(b.tex, "making") end
    if b.tex.SetDesaturated then b.tex:SetDesaturated(not can) end
    b.tip = can and R.CRAFT_LABEL or (R.CRAFT_LABEL .. "：" .. (R.CRAFT_TIP[why] or ""))
    UI.setSwirl(b, nil)
    setLabel(b, R.CRAFT_LABEL)
    if b.label and b.label.SetFontObject then b.label:SetFontObject(can and ns.LABEL_FONT or ns.DISABLED_FONT) end
    b.badge:Hide()
    b.craftView = v
    if b.onClick ~= craftClick then b:SetScript("OnClick", craftClick); b.onClick = craftClick end
    if b.SetEnabled then b:SetEnabled(can) end
    b.action = "craft"
    b:Show()
end

-- GF-FIX-C (review mid-9): scrolling within the same rows redraws nothing
-- (rows sit at fixed places on the scroll child); refresh() and focus redraw all.
local laid = {}
function UI.layoutRows(onlyIfMoved)
    if not scroll then return end
    local offset = ns.num((scroll:GetVerticalScroll())) or 0
    local h = ns.num((scroll:GetHeight())) or 0
    if h <= 0 then h = 420 end
    local count = math.ceil(h / ROW_HEIGHT) + 1
    local first = math.max(1, math.floor(offset / ROW_HEIGHT) + 1)
    if onlyIfMoved and laid.first == first and laid.count == count and laid.rows == shownRows then return false end
    laid.first, laid.count, laid.rows = first, count, shownRows
    for k = 1, math.max(count, #rowWidgets) do
        local i = first + k - 1
        local data = k <= count and shownRows[i] or nil
        local row = rowWidgets[k] or (data and newRow(k)) or nil
        if row then
            if data then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
                fillRow(row, data, i)
                if data.view and UI.focusId ~= nil and data.view.id == UI.focusId then row.focusMark:Show() else row.focusMark:Hide() end
                row:Show()
            else
                row:Hide(); row.view = nil
            end
        end
    end
end
function UI.rowFrames() return rowWidgets end
function UI.shownRows() return shownRows end
function UI.scrollFrame() return scroll end

---------------------------------------------------------------------------
-- GF-016 (GPT review): 我的業務 opens the order itself. locate(id) says
-- whether this page lists it (pure: no frames needed); focus(id) scrolls to
-- it and lights it. A missing id changes nothing and returns false, "missing".
---------------------------------------------------------------------------

UI.focusId = nil
function UI.locate(id)
    if id == nil then return false end
    for _, r in ipairs(UI.pageRows()) do if r.view and r.view.id == id then return true end end
    return false
end

-- Scroll so row i (1-based) sits in view, about in the middle.
function UI.scrollToRow(i)
    if not (scroll and i) then return end
    local h = ns.num((scroll:GetHeight())) or 0
    if h <= 0 then h = 420 end
    local total = #shownRows * ROW_HEIGHT
    local y = (i - 1) * ROW_HEIGHT - math.floor((h - ROW_HEIGHT) / 2)
    y = math.max(0, math.min(y, math.max(0, total - h)))
    scroll:SetVerticalScroll(y)
    UI.layoutRows()
end

function UI.focus(id)
    if not UI.locate(id) then
        UI.focusId = nil
        if panel then UI.layoutRows() end
        return false, "missing"
    end
    UI.focusId = id
    if not panel then return true end
    UI.refresh()
    for i, r in ipairs(shownRows) do
        if r.view and r.view.id == id then UI.scrollToRow(i); return true end
    end
    return true
end

-- GF-UI-C (owner: 「不接 / 工錢 / ?」 ran into each other): every profession
-- is one group [icon] 接單/不接 [工錢] coin amount; groups sit in even columns
-- as wide as the widest group (measured), so a long amount never reaches the
-- next profession. The label column is as wide as the longer of 接單 / 不接.
UI.PROF_GAP = 24
function UI.profGroupWidth(b)
    local labelW = math.max(ns.labelWidth("接單"), ns.labelWidth("不接"))
    local feeX = ns.ICON + 4 + labelW + 8
    local textX = feeX + b.feeButton.gfWidth + (b.feeTex:IsShown() and 26 or 6)
    return textX + ns.measure(b.feeText), feeX, textX
end
local function refreshProfBar()
    if not profBar then return end
    local skills = UI.barSkills()
    local sv = O().services(S().selfAuthor())
    for i, skill in ipairs(skills) do
        local b = profButtons[i]
        if not b then
            -- GF-002-D: [icon] 接單／不接   [工錢] coin — a click on the icon toggles, on 工錢 edits.
            b = iconButton(profBar, ns.ICON, "unknown", nil, nil, "不接")
            b.feeButton = UI.textButton(profBar, "工錢")
            b.feeTex = profBar:CreateTexture(nil, "ARTWORK"); b.feeTex:SetSize(20, 20)
            b.feeText = ns.freeText(profBar:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            b.feeText:SetJustifyH("LEFT")
            profButtons[i] = b
        end
        Icons.setProfessionIcon(b.tex, { skillLineID = skill })
        local on = sv.active[skill] == true
        if on then setIcon(b.badge, "hammer") else b.badge:Hide() end
        if b.tex.SetDesaturated then b.tex:SetDesaturated(not on) end
        b.skill = skill
        b.tip = (ns.Data.skillName(nil, skill) or "") .. (on and "  接單中" or "  不接單")
        setLabel(b, on and "接單" or "不接")
        if b.label.SetTextColor then if on then b.label:SetTextColor(1, 0.82, 0) else b.label:SetTextColor(0.6, 0.6, 0.6) end end
        showFee(b.feeTex, b.feeText, sv.fees[skill])
        -- GF-006-F: no 含料 / 自備料 here (the bar has no room); 我的服務 and the fee window show it.
        if UI.feeKind(sv.fees[skill]) == "free" then b.feeText:SetText("免費") end
        b.feeButton.skill = skill
        b.feeButton:SetScript("OnClick", function(self) UI.editFee({ skill = self.skill }) end)
        b.feeButton:Show()
        b:SetScript("OnClick", function(self, mouse)
            if mouse == "RightButton" then UI.editFee({ skill = self.skill })
            else O().setActive(self.skill, not O().isActive(ns.Data.player().guid, self.skill)); UI.refresh() end
        end)
        b:Show()
    end
    for i = #skills + 1, #profButtons do
        profButtons[i]:Hide(); profButtons[i].feeButton:Hide(); profButtons[i].feeTex:Hide(); profButtons[i].feeText:SetText("")
    end
    -- Place the groups: one column width for all (the widest group + a gap).
    local step = 0
    for i = 1, #skills do step = math.max(step, (UI.profGroupWidth(profButtons[i]))) end
    step = step + UI.PROF_GAP
    UI.profStep = step
    for i = 1, #skills do
        local b = profButtons[i]
        local _, feeX, textX = UI.profGroupWidth(b)
        local x = UI.PROF_X + (i - 1) * step
        b:ClearAllPoints(); b:SetPoint("LEFT", profBar, "LEFT", x, 0)
        b.feeButton:ClearAllPoints(); b.feeButton:SetPoint("LEFT", profBar, "LEFT", x + feeX, 0)
        b.feeTex:ClearAllPoints(); b.feeTex:SetPoint("LEFT", profBar, "LEFT", x + feeX + b.feeButton.gfWidth + 4, 0)
        b.feeText:ClearAllPoints(); b.feeText:SetPoint("LEFT", profBar, "LEFT", x + textX, 0)
        b.groupX, b.groupW = x, (UI.profGroupWidth(b))
    end
    if UI.profField then if #skills > 0 then UI.profField:Show() else UI.profField:Hide() end end
end
UI.profButtons = function() return profButtons end
UI.PROF_X = 60

function UI.refresh()
    if not panel then UI.updateBadge(); return end
    refreshProfBar()
    if UI.othersCheck then UI.othersCheck.set(O().showOthers()) end
    shownRows = UI.pageRows()
    -- GF-FIX-C (review low-26): the badge counts the rows just made (one rowsFor, not two).
    local n = 0
    for _, r in ipairs(shownRows) do if r.attention then n = n + 1 end end
    UI.updateBadge(n)
    content:SetHeight(math.max(1, #shownRows * ROW_HEIGHT))
    UI.layoutRows()
    UI.emptyLine:SetText(#shownRows == 0 and "沒有委託" or "") -- GF-002-D; GF-UI-K: 訂單 = 委託
    UI.refreshXg() -- GF-035-E: the filter bar and channel hint (hidden while the switch is off)
    if UI.servicesPopup and UI.servicesPopup:IsShown() then UI.drawServices() end
end

local function build(p)
    -- GF-002-E (owner: 「我看不出來如何下單」「工匠設定要按右鍵不明顯」): two plain buttons on top.
    -- GF-UI-C (item 12): text buttons say it in words; no icon.
    UI.orderButton = UI.textButton(p, "＋下單", function(self) UI.startOrder() end)
    UI.orderButton:SetPoint("TOPLEFT", p, "TOPLEFT", 24, -40)
    UI.servicesButton = UI.textButton(p, "我的服務", function() UI.openServices() end)
    UI.servicesButton:SetPoint("LEFT", UI.orderButton, "RIGHT", 12, 0)
    -- GF-006-G: 看別人的單, on the same line after the two buttons (off by
    -- default, remembered). The box is 28 px, the buttons BUTTON_H: centred.
    local cx = 24 + UI.orderButton.gfWidth + 12 + UI.servicesButton.gfWidth + UI.OTHERS_GAP
    UI.othersCheck = ns.checkBox(p, UI.TEXT.othersCheck, cx, -40 - math.floor((ns.BUTTON_H - 28) / 2), function(on)
        O().setShowOthers(on)
        UI.refresh()
    end)
    UI.othersCheck.set(O().showOthers())
    profBar = CreateFrame("Frame", nil, p)
    profBar:SetSize(1040, 40)
    profBar:SetPoint("TOPLEFT", p, "TOPLEFT", 24, -80)
    UI.profField = ns.freeText(profBar:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    UI.profField:SetPoint("LEFT", profBar, "LEFT", 0, 0)
    UI.profField:SetText("專業")
    UI.emptyLine = p:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT)
    UI.emptyLine:SetPoint("TOP", p, "TOP", 0, -200)
    scroll = ns.createFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, -128)
    scroll:SetPoint("BOTTOMRIGHT", -40, 52)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(UI.ROW_WIDTH, 1)
    scroll:SetScrollChild(content)
    scroll:HookScript("OnVerticalScroll", function() UI.layoutRows(true) end)
    UI.historyButton = iconButton(p, ns.ICON, "history", "歷史", function() UI.showHistory() end, "歷史")
    UI.historyButton:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -250, 10)
    -- GF-006-C (R-9.4): paste a web order's import code.
    UI.pasteButton = iconButton(p, ns.ICON, "paste", "匯入碼", function() UI.openPaste() end, "匯入")
    UI.pasteButton:SetPoint("RIGHT", UI.historyButton, "LEFT", -(ns.labelWidth("匯入") + 28), 0)
    panel = p
end

-- GF-026-A3 (INVENTORY-2026-12b #9): web orders exist only for a guild on the
-- sync list; any other guild has no 匯入碼 button (it would only be refused).
function UI.placePaste()
    local b = UI.pasteButton
    if not b then return nil end
    local on = ns.isSyncGuild(ns.currentGuildName(), ns.realm()) == true
    if on then b:Show() else b:Hide() end
    return on
end

ns.Framework.register({
    id = "orders",
    flow = "orders", -- GF-UI-AB: 流程 in the sub-tab row (FlowText.lua)
    title = "訂單",
    order = 13,
    available = function() return ns.guildState() ~= "loading" end, -- GF-026-A
    noGuild = "orders",
    create = build,
    show = function() UI.focusId = nil; UI.placePaste(); O().markSeen(); UI.refresh() end,
    -- GF-014 / GF-016: 業務通知 opens this page, then focus(id) finds the row.
    focus = function(id) return UI.focus(id) end,
})

---------------------------------------------------------------------------
-- Import code (GF-006-C, R-9.4): the same string as the Inbox, pasted.
---------------------------------------------------------------------------

UI.PASTE_NAME = "GreenFangToolkit_PastePopup"
local pastePopup

function UI.openPaste()
    if not pastePopup then
        local f = ns.popupWindow(UI.PASTE_NAME, 620, 230)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:SetPoint("CENTER", 0, 80)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        if f.TitleText then f.TitleText:SetText("匯入") end
        UI.fieldLabel(f, "匯入碼", UI.FIELD_X, -50)
        local X = UI.controlX({ "匯入碼" })
        f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(ns.ICON, ns.ICON)
        f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", X, -42)
        Icons.set(f.icon, UI.ICON.paste)
        local box = ns.Theme.editBox(f)
        box:SetSize(400, 30)
        box:SetPoint("TOPLEFT", f, "TOPLEFT", X + 44, -44)
        box:SetAutoFocus(true)
        if box.SetMaxLetters then box:SetMaxLetters(0) end
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
        box:SetScript("OnEnterPressed", function() UI.pasteImport() end)
        f.box = box
        f.result = ns.freeText(f:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge"))
        f.result:SetPoint("TOPLEFT", f, "TOPLEFT", X, -96)
        f.go = UI.textButton(f, "匯入", function() UI.pasteImport() end, 110)
        -- GF-072-A (D-041 rule 1): a 取消 on the right (as the X / ESC: nothing saved), the main button left of it.
        f.cancel = UI.textButton(f, "取消", function() f:Hide() end, 96)
        f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
        f.go:SetPoint("RIGHT", f.cancel, "LEFT", -12, 0)
        f:Hide()
        pastePopup = f
    end
    pastePopup.box:SetText("")
    pastePopup.result:SetText("")
    pastePopup:Show()
    return pastePopup
end

-- Result as icons and numbers only (R-10.2): ✓ imported, ✗ skipped.
function UI.pasteImport(text)
    local f = pastePopup
    text = text or (f and f.box:GetText()) or ""
    local res = ns.WebOrders.import(text, "paste")
    local skipped = 0
    for _, n in pairs(res.skipped or {}) do skipped = skipped + n end
    if f then
        if res.ok then
            f.result:SetText(UI.tex("deal", 16) .. " " .. ((res.imported or 0) + (res.same or 0))
                .. (skipped > 0 and ("   " .. UI.tex("cancel", 16) .. " " .. skipped) or ""))
        else
            f.result:SetText(UI.tex("cancel", 16))
        end
    end
    UI.refresh()
    return res
end

---------------------------------------------------------------------------
-- History (R-6.10): closed orders, newest first; right-click = order again.
---------------------------------------------------------------------------

function UI.showHistory()
    local key = ns.Data.player().guid or "?"
    local list = O().local_().history[key] or {}
    local items = {}
    for i = 1, math.min(#list, 15) do
        local h = list[i]
        local name = (h.recipe and ns.Recipes.name(h.recipe)) or ("#" .. tostring(h.item or "?"))
        local mark = UI.tex(h.close == "deal" and "deal" or "cancel") .. " "
        items[#items + 1] = { text = mark .. name .. " x" .. tostring(h.qty or 1), fn = function()
            if h.recipe then UI.openOrder({ recipe = h.recipe, skill = h.skill }) end
        end }
    end
    if #items == 0 then return nil end
    return ns.showMenu(UI.historyButton, items)
end

---------------------------------------------------------------------------
-- The order popup (R-5.2)
---------------------------------------------------------------------------

UI.POPUP_NAME = "GreenFangToolkit_OrderPopup"
local popup
-- draft = { recipe, skill, item, qty, crafter (author or "*"), crafters, reagents,
--   mats = { [itemID] = true (I bring all) | count (GF-006-D: I bring that many) },
--   feeQuoted, feeMats (the crafter's reference fee and whether it includes the
--   materials), price (GF-006-F: 下單價格, nil = empty), priceEdited }
local draft

---------------------------------------------------------------------------
-- GF-006-D (owner, 0.16.19: 「每種材料應該是要可以設定 是否自帶多少數量」
-- 「目前的圖示看不出作用，應該要有滑鼠放上的輔助說明」「材料費的計算與行情
-- 功能看起來有問題」): the order form has one row per material (icon, name,
-- needed, in my bags, 「自帶」 count, the cost of the rest); every icon has a
-- hint by the mouse (Widgets.rowTip); 材料費 names the materials without a
-- price, 行情 says when there is no market data yet and how to get it.
---------------------------------------------------------------------------

UI.MAT_ROWS = 4      -- material rows in view; more scroll (a recipe has at most 12)
UI.MAT_ROW_H = 34
UI.TEXT = {
    shareWhere = "讓會友看到我在哪個地區", -- GF-042-A
    shareWhereState = "讓會友看到我在哪個地區", -- GF-064-A: the state line (「…：開」)
    productLoading = "物品資料載入中",
    noList = "還不知道要哪些材料：已向線上會友詢問，有人回答就會自動補上",
    noPrice = "沒有價格",
    bringAll = "自帶",
    missing = "沒有價格：",
    lowerBound = "（＞＝至少：有材料沒有價格，沒算進去）",
    noMarket = "還沒有行情：找拍賣師打開拍賣場，按拍賣場旁的「掃描行情」",
    -- GF-006-E: the auction house is open: the button is right next to it.
    noMarketOpen = "還沒有行情：拍賣場開著，直接按",
    namedActive = "（接單中）",
    -- GF-UI-T (owner: 材料費「＞0 銅」很怪): no price for any material bought.
    noEstimate = "無法估價（沒有行情）",
    noEstimateFee = "（材料無法估價）",
    marketSingle = "只有 1 位會友回報過，僅供參考",
    marketOld = "天前的價格",
    -- GF-001-D16 (owner: the coin in front looked like an amount): a word, not a coin.
    marketLabel = "拍賣場價",
    marketAddon = "拍賣插件的價格",
    -- GF-001-D27: today's price and the lowest of the last 7 days (%d = Prices.REF_DAYS).
    marketToday = "今日 ",
    marketNoToday = "今日 無",
    marketNoTodayTip = "今日：無（今天還沒有人掃描或分享這個物品）",
    marketLow = "近 %d 日最低",
    marketSep = "｜",
    marketOldTip = "最近的價格是 3 天以上前的，可能不準；到拍賣場掃描一次就會更新。",
    scanName = "掃描行情",
    -- GF-006-F (owner 2026-11-29): 建議價格 (a reference) and 下單價格 (what I pay).
    sugMats = "材料 ",
    sugAllBrought = "材料全部自帶",
    sugNoList = "材料還不知道",
    sugFee = "工錢 ",
    sugQuote = "工匠報價 ",
    sugFeeUnset = "工錢未定",
    sugWithMats = "（含料）",
    sugNoMats = "（不含料）",
    sugGuild = "（公會單，看誰接）",
    free = "免費",
    priceMissing = "請先填這一格：你出的總價",
    -- GF-006-G (owner 2026-12-01): 看別人的單 and 公開金額.
    othersCheck = "別人的單", -- UI-B ★4: a clickable name is 2-4 characters
    othersHead = "別人的單（只能看）",
    othersNone = "：目前沒有",
    hidden = "不公開",
    publicCheck = "公開金額",
    crafterOf = "工匠：",
    guildOpen = "公會單，等人接",
}
UI.HINT = {
    -- GF-042-A: the 分享位置 switch in 我的服務.
    shareWhere = { "讓會友看到我在哪個地區", "開：在線時，看你服務的會友看得到你在哪個地區（不含座標）。", "在職工檔案的「個人設定」裡「所在地區」改（和「分享位置」是同一個設定）。" },
    product = { "成品", "這張單要做的東西。滑鼠移上去看物品說明。" },
    guild = { "公會單", "所有會做這個配方的會友都看得到，最先接單的人負責做。點一下改成公會單。" },
    named = { "指定工匠", "只有你選的那位工匠會收到這張單。點一下從會做的人裡選一位。",
        "名字後面寫「接單中」＝這位工匠目前有開接單。" },
    mat = { "點圖示：全部自帶／全部不帶，切換。", "「自帶」填你自己準備、交易時交給工匠的數量；沒自帶的部分由工匠準備，算進材料費。" },
    matsCost = { "材料費", "沒自帶的材料，照價格估的費用（給工匠的材料錢）。",
        "價格依序從這裡找：1. 商人賣的價格（你逛過賣它的商人）；2. 拍賣插件；3. 拍賣場的「掃描行情」（你或會友 7 天內掃的）。",
        "前面有「＞」＝有材料查不到價格，沒算進去，實際會更多；全部都查不到時寫「無法估價」。" },
    suggest = { "建議價格", "只是參考：工匠要準備的材料估價，加上這位工匠自己標的工錢。",
        "工匠標「含料」時，他的報價已經包含材料，不會再加材料費。",
        "公會單、或工匠沒填工錢時，只算材料，寫「工錢未定」。",
        "「下單價格」才是你出的價。" },
    price = { "下單價格", "你願意付給工匠的全部金額（材料加手工，一個總價），一定要填。",
        "算得出完整的建議價格時，會先幫你填好，可以自己改；算不出來時是空白，請和工匠談好再填。",
        "「建議價格」只是參考，這一格才是你出的價；工匠交易時收到這個金額就算付清。" },
    scan = { "掃描行情", "按一下，工具箱就記下目前拍賣場所有物品的價格，用來估下單時的材料費和行情；掃完會自動分享給公會。",
        "掃描時遊戲不會卡，可以繼續逛；按右鍵停止。開始、完成或沒辦法掃，聊天框都會說一行。" },
    market = { "行情", "這個成品在拍賣場的價格，用來和建議價格比較，看自己做划不划算。",
        "「今日」＝今天的價格（你今天掃的，或會友今天分享的），括號寫從哪來：「3 分鐘前掃描」＝你自己掃的；「會友分享」＝會友掃了分享給你。今天還沒有人掃時寫「今日 無」。",
        "「近 7 日最低」＝最近 7 天裡，最便宜那一天的價格。拍賣場價格天天在變，兩個數字一起看：今日比較高＝最近漲價了。",
        "排不下時括號會省略，滑鼠移到「拍賣場價」上看完整內容。最近的價格是 3 天以上前的時候用橘色提醒。",
        "怎麼有行情：找拍賣師打開拍賣場，拍賣場視窗右上角外側會多一顆「掃描行情」按鈕（右邊放不下時在左邊或視窗裡，找不到拍賣場視窗時在螢幕上方中間），按一下，工具箱就記下目前拍賣場的價格，用來估材料費和行情。",
        "拍賣場開著時，這裡「行情」旁也會有「掃描行情」可以直接按。公會裡有人掃過也會自動分享給你。",
        "裝了拍賣插件的話，也會用插件的價格。" },
}

-- A tooltip by the mouse (Widgets.rowTip) with a white first line and wrapped lines under it.
function UI.hint(owner, lines, extra)
    if not (owner and lines) then return end
    if ns.Widgets and ns.Widgets.rowTip then ns.Widgets.rowTip(owner) else GameTooltip:SetOwner(owner, "ANCHOR_TOP") end
    for i, l in ipairs(lines) do
        if i == 1 then GameTooltip:AddLine(l, 1, 1, 1) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end
    end
    for _, l in ipairs(extra or {}) do GameTooltip:AddLine(l, 1, 0.82, 0, true) end
    GameTooltip:Show()
    owner.hintShown = lines
end

-- An icon that only explains (no click): a small button holding the texture.
function UI.hintIcon(parent, size, lines)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.hintLines = lines
    b:SetScript("OnEnter", function(self) UI.hint(self, self.hintLines, self.hintExtra) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.Theme.infoOnly(b)
    return b
end

-- The item's name in the client's language, or nil while it is loading (it is asked for).
function UI.itemName(id)
    if not id then return nil end
    local info = ns.Widgets.itemInfo(id)
    return info.name
end

-- How many of a material I bring: true = all of need, a count (at most need), nil = none.
function UI.bringOf(d, id, need)
    local m = d.mats[id]
    if m == true then return need end
    return math.max(0, math.min(need, math.floor(tonumber(m) or 0)))
end
-- Set it: need or more = all (true, it follows the quantity), 0 = none (nil).
function UI.setBring(d, id, n, need)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then d.mats[id] = nil
    elseif need and n >= need then d.mats[id] = true
    else d.mats[id] = n end
end

-- Prefilled draft (pure): crafters = members who know the recipe (sorted active first).
function UI.newDraft(opts)
    local recipe, skill = opts.recipe, opts.skill
    -- GF-UI-B: in the test mode I am in the list too (an order to myself is a test order).
    local test = O().testOn()
    local crafters = {}
    for _, m in ipairs(opts.crafters or {}) do if test or not m.self then crafters[#crafters + 1] = m end end
    O().sortCrafters(crafters, skill)
    local target = opts.crafter
    if not target then
        -- Never myself by default: a test order is always chosen by hand.
        for _, m in ipairs(crafters) do
            if not m.self then
                if O().isActive(m.guid, skill) then target = S().authorOf(m.guid) end
                break
            end
        end
    end
    -- My own recipe and nobody else: the test order is the only choice.
    if not target and test and #crafters > 0 then
        local others = false
        for _, m in ipairs(crafters) do if not m.self then others = true end end
        if not others then target = S().selfAuthor() end
    end
    local d = { recipe = recipe, skill = skill, qty = 1, crafter = target or "*", mats = {}, crafters = crafters,
        pricePublic = O().pricePublicDefault() } -- GF-006-G: as I chose last time (default: not public)
    local r = P().reagents(recipe)
    d.item = opts.item
    UI.fillReagents(d, r)
    UI.applyFee(d)
    UI.xgDraft(d, opts) -- GF-035-E: 不限定 and a crafter outside the guild (nothing while the switch is off)
    return d
end

-- The reagent list is known (at once, or when a member answered): the
-- product and the materials I already have enough of are ticked (R-5.2).
function UI.fillReagents(d, r)
    d.reagents = r
    if not r then return end
    d.item = r.output or d.item
    for _, x in ipairs(r.list or {}) do
        local have = ns.Delivery.countOf(x.id) or 0
        if have >= x.n then d.mats[x.id] = true end
    end
end

-- Orders.onCustom stored a list a member sent: the open window waiting for it fills in.
function UI.reagentsArrived(recipe)
    -- GF-006-H: the 工匠配方 detail pane showing that recipe fills in too.
    if ns.Recipes and ns.Recipes.reagentsArrived then ns.Recipes.reagentsArrived(recipe) end
    if not (draft and draft.recipe == recipe and not draft.reagents) then return false end
    UI.fillReagents(draft, P().cachedReagents(recipe))
    if popup and popup:IsShown() then UI.drawPopup() end
    return true
end

-- The chosen crafter's reference fee (R-4.5) and whether it includes the
-- materials. GF-006-F: choosing another crafter starts the 下單價格 over
-- (it follows the 建議價格 again until I type in it).
function UI.applyFee(d)
    if d.crafter == "*" then
        d.feeQuoted, d.feeMats = O().lowestFee(d.crafters, d.skill, d.recipe)
    else
        d.feeQuoted, d.feeMats = O().feeFor(S().guidOf(d.crafter), d.skill, d.recipe)
    end
    d.feeMats = d.feeMats and true or false
    d.price, d.priceEdited = nil, false
end

-- GF-006-F: the 建議價格 (pure). Returns { amount (copper or nil), lower
-- (a price is missing: at least), text (how it was found, one line),
-- complete (true when it can fill the 下單價格 by itself) }.
--   named crafter, fee 含料:   amount = fee                「工匠報價 X（含料）」
--   named crafter, fee 不含料: amount = materials + fee    「材料 X＋工錢 Y（不含料）」
--   guild order / no fee:     amount = materials          「材料 X，工錢未定」
function UI.suggestOf(d, est)
    local T = UI.TEXT
    local function feeWord(f) return f == 0 and T.free or UI.money(f) end
    local mats, matsAmount, matsLower
    if est.noList then mats = T.sugNoList
    elseif UI.noEstimate(est) then mats = T.sugMats .. T.noEstimate
    elseif (est.total or 0) == 0 and not est.unknown then mats, matsAmount = T.sugAllBrought, 0
    else
        matsAmount, matsLower = est.total or 0, est.unknown and true or false
        mats = T.sugMats .. (matsLower and "＞" or "") .. UI.money(matsAmount)
    end
    local fee = d.crafter ~= "*" and d.feeQuoted or nil
    if fee == nil then
        local text = mats .. "，" .. T.sugFeeUnset
        if d.crafter == "*" then text = text .. T.sugGuild end
        return { amount = matsAmount, lower = matsLower, text = text, complete = false }
    end
    if d.feeMats then
        return { amount = fee, lower = false, text = T.sugQuote .. feeWord(fee) .. T.sugWithMats, complete = true }
    end
    local text = mats .. "＋" .. T.sugFee .. feeWord(fee) .. T.sugNoMats
    if not matsAmount then return { amount = nil, lower = false, text = text, complete = false } end
    return { amount = matsAmount + fee, lower = matsLower, text = text, complete = not matsLower }
end

-- The 建議價格 line: the amount (「＞」 = at least), then how it was found.
function UI.suggestText(sg)
    if not sg.amount or not sg.complete and sg.text:find(UI.TEXT.sugFeeUnset, 1, true) then return sg.text end
    return (sg.lower and "＞" or "") .. UI.money(sg.amount) .. "  ＝  " .. sg.text
end

function UI.estimateOf(d)
    local rk = P().homeKey()
    return P().estimate(d.reagents, d.qty, d.mats, function(id) return (P().priceOf(id, rk)) end)
end

-- Place the draft. Returns the order id.
function UI.submit(d)
    d = d or draft
    if not d then return nil end
    -- GF-006-D: the count I bring of each material (all, or part of it) in the
    -- order's mats (itemID -> count, the contract's field); none = not written.
    local mats = {}
    local crafts = d.reagents and math.ceil(d.qty / math.max(1, d.reagents.yield or 1)) or 1
    for _, x in ipairs(d.reagents and d.reagents.list or {}) do
        local n = UI.bringOf(d, x.id, x.n * crafts)
        if n > 0 then mats[x.id] = n end
    end
    -- GF-006-F: the 下單價格 must be filled in (0 is allowed: free); else the
    -- form stays open and says so next to that field.
    if d.price == nil then
        UI.priceProblem(UI.TEXT.priceMissing)
        return nil, "no-price"
    end
    if UI.askDest(d) then return nil, "no-dest" end -- GF-046-A: once
    local est = UI.estimateOf(d)
    -- Review 5-1 (contract): no quote when it cannot be computed (no list, or a price missing).
    local quote = (not est.noList and not est.unknown) and est.total or nil
    local id, why = O().place({ recipe = d.recipe, item = d.item, skill = d.skill, qty = d.qty, crafter = d.crafter,
        mats = mats, price = d.price, feeQuoted = d.feeQuoted, feeMats = d.feeMats, quote = quote,
        pricePublic = d.pricePublic == true, dest = d.dest, -- GF-042-A: 要召到哪
        scope = d.scope, xgTo = d.xgTo }) -- GF-035-E (nil while the switch is off)
    if not id then
        -- Review 1-2: never pretend; the popup stays open with a red cross.
        if popup and popup.priceNote then popup.priceNote:SetText(UI.tex("cancel", 16)) end
        if why == "dest-blocked" then UI.priceProblem(UI.TEXT.destBlocked) end -- GF-044-A (cross-guild §10.3)
        return nil, why
    end
    if popup then popup:Hide() end
    UI.refresh()
    return id
end

-- An arrow button: the game's page arrow art, else a small text button.
function UI.arrowButton(parent, which, fallbackText)
    local up = "Interface\\Buttons\\UI-SpellbookIcon-" .. (which == "prev" and "Prev" or "Next") .. "Page-"
    if ns.GameIcons.has(up .. "Up") then
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(26, 26)
        if b.SetNormalTexture then b:SetNormalTexture(up .. "Up") end
        if b.SetPushedTexture then b:SetPushedTexture(up .. "Down") end
        if b.SetDisabledTexture then b:SetDisabledTexture(up .. "Disabled") end
        if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD") end
        ns.Theme.guardHover(b) -- GF-UI-D2: a disabled arrow stays dark
        b.art = up .. "Up"
        return b
    end
    return ns.Theme.button(parent, fallbackText, 26, 26)
end

local function moneyBoxes(parent, x, y, onChange)
    local boxes = {}
    for i, unit in ipairs({ "gold", "silver", "copper" }) do
        local e = ns.Theme.editBox(parent)
        e:SetSize(i == 1 and 60 or 36, 30)
        e:SetPoint("TOPLEFT", parent, "TOPLEFT", x + (i - 1) * 84, y)
        e:SetAutoFocus(false)
        if e.SetNumeric then e:SetNumeric(true) end
        e:SetMaxLetters(i == 1 and 5 or 2)
        local coin = parent:CreateTexture(nil, "ARTWORK")
        coin:SetSize(18, 18)
        coin:SetPoint("LEFT", e, "RIGHT", 3, 0)
        Icons.set(coin, "Interface\\MoneyFrame\\UI-" .. (unit == "gold" and "Gold" or unit == "silver" and "Silver" or "Copper") .. "Icon")
        e:SetScript("OnTextChanged", function(_, user) if user ~= false then onChange() end end)
        e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        boxes[i] = e
    end
    -- Review 5-2: all three empty = nothing entered (nil), so 「確定」 keeps "not filled in".
    function boxes.get()
        local a, b, c = str(boxes[1]:GetText()), str(boxes[2]:GetText()), str(boxes[3]:GetText())
        if a == "" and b == "" and c == "" then return nil end
        return (tonumber(a) or 0) * 10000 + (tonumber(b) or 0) * 100 + (tonumber(c) or 0)
    end
    function boxes.set(c)
        c = math.floor(c or 0)
        boxes[1]:SetText(c >= 10000 and tostring(math.floor(c / 10000)) or "")
        boxes[2]:SetText((c % 10000) >= 100 and tostring(math.floor(c / 100) % 100) or "")
        boxes[3]:SetText(c % 100 > 0 and tostring(c % 100) or "")
    end
    function boxes.clear() for i = 1, 3 do boxes[i]:SetText("") end end
    return boxes
end
UI.moneyBoxes = moneyBoxes

-- 材料費: the amount ("＞" when a price is missing) and which materials have none.
function UI.matsCostText(est)
    if est.noList then return UI.TEXT.noList end
    -- GF-UI-T: no price at all: 「無法估價（沒有行情）」 and which materials, no 「＞0」.
    local s = UI.noEstimate(est) and UI.TEXT.noEstimate or ((est.unknown and "＞" or "") .. UI.money(est.total))
    if est.unknown then
        local names = {}
        for _, id in ipairs(est.missing or {}) do names[#names + 1] = UI.itemName(id) or ("#" .. tostring(id)) end
        s = s .. "   " .. UI.TEXT.missing .. table.concat(names, "、")
    end
    return s
end

-- GF-001-D27: today's price says only where it came from (it is today):
-- 「3 分鐘前掃描」 (my full scan), 「今天掃描」, 「會友分享」.
local function todayWhen(age)
    if not age then return nil end
    if age.at then return P().ageText(age) end
    return age.own and "今天掃描" or "會友分享"
end

-- GF-001-D27 (owner 2026-12-03: 「提供今日價格與近七日最低價格給參考」): the
-- parts of the 行情 of one item from Prices.marketSummary:
-- { line = 「今日 2 銀（3 分鐘前掃描）｜近 7 日最低 69 銅」, short = the same
-- without the brackets (when the line does not fit), tip = the full words
-- for the tooltip, old } or nil when nothing is known (or only one report).
function UI.marketParts(item)
    local s = item and P().marketSummary(P().homeKey(), item)
    if not (s and s.low7) then return nil, s end
    local T = UI.TEXT
    local lowWords = T.marketLow:gsub("%%d", tostring(P().REF_DAYS))
    local todayShort = s.today and (T.marketToday .. UI.money(s.today)) or T.marketNoToday
    local when = todayWhen(s.todayAge)
    local todayFull = todayShort .. (s.today and when and ("（" .. when .. "）") or "")
    local low = lowWords .. " " .. UI.money(s.low7)
    local tip = {
        s.today and ("今日：" .. UI.money(s.today) .. (when and ("（" .. when .. "）") or "")) or T.marketNoTodayTip,
        lowWords .. "：" .. UI.money(s.low7) .. "（" .. (P().ageText(s.low7Age) or "") .. "）",
    }
    if s.grey then tip[#tip + 1] = T.marketOldTip end
    return { line = todayFull .. T.marketSep .. low, short = todayShort .. T.marketSep .. low, tip = tip, old = s.grey == true }, s
end

-- 行情 of the product: the text, how it was found ("addon", "scan", "single",
-- "none"), whether it is old (shown in the warning colour) and the full
-- words for the tooltip (or nil). maxW (optional): the room for the text;
-- a longer line drops the brackets (they stay in the tooltip).
-- GF-001-D16 (owner: 「行情應該要有時間」): the price says how old it is.
-- GF-001-D27: our own data shows today's price and the lowest of 7 days; a
-- price addon (Prices.pluginPrice) still comes first, our two numbers go
-- to the tooltip then.
function UI.marketText(item, maxW)
    if not item then return UI.TEXT.noMarket, "none", false, nil end
    local parts, s = UI.marketParts(item)
    local a = P().pluginPrice(item)
    if a then
        return UI.money(a) .. "（" .. UI.TEXT.marketAddon .. "）", "addon", false, parts and parts.tip or nil
    end
    if parts then
        local text = parts.line
        if maxW and ns.labelWidth(text) > maxW then text = parts.short end
        return text, "scan", parts.old, parts.tip
    end
    if s and s.single then
        local when = P().ageText(s.single.age)
        return UI.money(s.single.price) .. "（" .. (when and (when .. "；") or "") .. UI.TEXT.marketSingle .. "）", "single", false, nil
    end
    return UI.TEXT.noMarket, "none", false, nil
end

-- GF-001-D27: the 行情 room in the order form (after 「拍賣場價：」, to the right edge).
function UI.marketRoom()
    local x = (popup and popup.controlX) or UI.controlX(UI.ORDER_FIELDS)
    return UI.POPUP_W - x - (ns.labelWidth(UI.TEXT.marketLabel .. "：") + 2) - 4 - 24
end

-- GF-001-D16: one tooltip line about a material's price (where from, how
-- old) and whether it is old, or nil.
function UI.priceLine(id)
    if not id then return nil end
    local rk = P().homeKey()
    local p = P().priceOf(id, rk)
    if not p then return nil end
    if p.source == "vendor" then return "價格：商人賣的價格", false end
    if p.source == "addon" then return "價格：" .. UI.TEXT.marketAddon, false end
    local age = P().ageOf(P().reference(rk, id), rk)
    local when = P().ageText(age)
    if not when then return nil end
    return "價格：拍賣場，" .. when .. (age.old and "（很久以前的價格，可能不準）" or ""), age.old
end

-- One material row of the form (made once, reused while scrolling).
local function matRow(f, i)
    local r = CreateFrame("Frame", nil, f.matBox)
    r:SetSize(f.matW, UI.MAT_ROW_H)
    r:SetPoint("TOPLEFT", f.matBox, "TOPLEFT", 0, -(i - 1) * UI.MAT_ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
    r.icon = iconButton(r, ns.ROW_ICON, "unknown", nil, function()
        local row = r
        if not (draft and row.id) then return end
        local all = UI.bringOf(draft, row.id, row.need) >= row.need
        UI.setBring(draft, row.id, all and 0 or row.need, row.need)
        UI.drawPopup()
    end)
    r.icon:SetPoint("LEFT", r, "LEFT", 2, 0)
    r.icon:SetScript("OnEnter", function(self)
        local row = r
        if ns.Widgets.rowTip then ns.Widgets.rowTip(self) end
        local shown = row.id and type(GameTooltip.SetItemByID) == "function" and pcall(GameTooltip.SetItemByID, GameTooltip, row.id)
        if not shown then GameTooltip:AddLine(UI.itemName(row.id) or UI.TEXT.productLoading, 1, 1, 1) end
        GameTooltip:AddLine("需要 " .. tostring(row.need or 0) .. " 個，你背包有 " .. tostring(row.have or 0) .. " 個", 1, 0.82, 0)
        -- GF-001-D16: where the price came from and how old it is.
        local priceLine, old = UI.priceLine(row.id)
        if priceLine then
            local c = old and ns.COLOR.warn or { 0.85, 0.85, 0.85 }
            GameTooltip:AddLine(priceLine, c[1], c[2], c[3], true)
        end
        -- GF-001-D27: the same two numbers as the 行情 (short; no brackets).
        local mp = row.id and UI.marketParts(row.id)
        if mp then GameTooltip:AddLine("行情：" .. mp.short, 0.85, 0.85, 0.85, true) end
        for _, l in ipairs(UI.HINT.mat) do GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end
        GameTooltip:Show()
        self.hintShown = UI.HINT.mat
    end)
    r.name = r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    r.name:SetPoint("LEFT", r, "LEFT", 36, 0); r.name:SetWidth(168); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.needText = r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    r.needText:SetPoint("LEFT", r, "LEFT", f.matCol.need, 0); r.needText:SetWidth(50); r.needText:SetJustifyH("LEFT")
    r.haveText = r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    r.haveText:SetPoint("LEFT", r, "LEFT", f.matCol.have, 0); r.haveText:SetWidth(54); r.haveText:SetJustifyH("LEFT")
    r.box = ns.Theme.editBox(r, 48, 26)
    r.box:SetPoint("LEFT", r, "LEFT", f.matCol.bring, 0)
    if r.box.SetNumeric then r.box:SetNumeric(true) end
    r.box:SetMaxLetters(4)
    r.box.fieldNamed = "自帶"
    r.box:SetScript("OnTextChanged", function(self, user)
        if f.filling or user == false or not (draft and r.id) then return end
        local n = tonumber(str(self:GetText())) or 0
        if n > r.need then n = r.need; f.filling = true; self:SetText(tostring(n)); f.filling = false end
        UI.setBring(draft, r.id, n, r.need)
        UI.drawPopup(true)
    end)
    r.box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    r.box:SetScript("OnEnter", function(self)
        UI.hint(self, { "自帶", "你自己準備、交易時交給工匠的數量（0 到 " .. tostring(r.need or 0) .. "）。", "沒自帶的部分由工匠準備，算進材料費。" })
    end)
    r.box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.cost = ns.freeText(r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    r.cost:SetPoint("LEFT", r, "LEFT", f.matCol.cost, 0); r.cost:SetJustifyH("LEFT")
    f.matRows[i] = r
    return r
end

local function drawMats(f, d, est, keepBoxes)
    local list = est.mats or {}
    local n = UI.MAT_ROWS
    f.matOffset = math.max(0, math.min(f.matOffset or 0, math.max(0, #list - n)))
    for i = 1, n do
        local row = list[f.matOffset + i]
        local r = f.matRows[i] or (row and matRow(f, i)) or nil
        if r then
            if row then
                ns.stripe(r.bg, f.matOffset + i)
                r.id, r.need = row.id, row.need
                r.have = ns.Delivery.countOf(row.id) or 0
                itemIcon(r.icon.tex, row.id)
                r.name:SetText(UI.itemName(row.id) or UI.TEXT.productLoading)
                r.needText:SetText("x" .. row.need)
                r.haveText:SetText(tostring(r.have))
                if not (keepBoxes and r.box.HasFocus and r.box:HasFocus()) then
                    f.filling = true
                    r.box:SetText(tostring(row.own or 0))
                    f.filling = false
                end
                if row.buy == 0 then r.cost:SetText(UI.TEXT.bringAll); ns.setTextColor(r.cost, "good")
                elseif row.unknown then r.cost:SetText(UI.TEXT.noPrice); ns.setTextColor(r.cost, "warn")
                else r.cost:SetText(UI.money(row.total)); r.cost:SetTextColor(0.9, 0.9, 0.9) end
                r:Show()
            else
                r:Hide(); r.id = nil
            end
        end
    end
    f.matBar.sync(f.matOffset, #list, n)
    if #list > n then f.matBar:Show() else f.matBar:Hide() end
    f.matEmpty:SetText(est.noList and UI.TEXT.noList or "")
end

-- GF-042-A (owner 2026-12-12: 「可以提供地區」): a 召喚 order has no materials;
-- their box holds 「要召到哪」 instead (one line of text, Orders.DEST_MAX bytes).
UI.DEST_LABEL = "要召到哪"
-- GF-044-A: an order to anyone (不限定) shows it outside the guild too.
UI.HINT.destX = { "要召到哪", "寫你想被召到的地方，例如副本門口；術士會先到那裡再召你。",
    "可以不寫；選了不限定時公會外的人也看得到，不能寫網址或買賣字眼。" }
UI.TEXT.destBlocked = "「要召到哪」不能有網址或買賣字眼"
UI.HINT.dest = { "要召到哪", "寫你想被召到的地方，例如副本門口；術士會先到那裡再召你。", "可以不寫；只有公會的人看得到。" }
function UI.destRow(f)
    f.destLabel = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.destLabel:SetPoint("TOPLEFT", f.matBox, "TOPLEFT", 4, -8)
    f.destLabel:SetText(UI.DEST_LABEL)
    f.destBox = ns.Theme.editBox(f, 300, 26)
    f.destBox:SetPoint("TOPLEFT", f.matBox, "TOPLEFT", 4 + ns.labelWidth(UI.DEST_LABEL) + 14, -2)
    if f.destBox.SetMaxBytes then f.destBox:SetMaxBytes(O().DEST_MAX + 1) else f.destBox:SetMaxLetters(15) end
    f.destBox.fieldNamed = UI.DEST_LABEL
    f.destBox:SetScript("OnTextChanged", function(self, user)
        if f.filling or user == false or not draft then return end
        draft.dest = str(self:GetText())
        draft.destAsked = nil
        f.destNote:Hide()
    end)
    f.destBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    f.destBox:SetScript("OnEnter", function(self)
        UI.hint(self, (draft and draft.scope == "x") and UI.HINT.destX or UI.HINT.dest) -- GF-044-A
    end)
    f.destBox:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.destNote = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.destNote:SetPoint("TOPLEFT", f.matBox, "TOPLEFT", 4, -40)
    f.destNote:SetText(UI.TEXT.destMissing)
    ns.setTextColor(f.destNote, "warn")
    f.destLabel:Hide(); f.destBox:Hide(); f.destNote:Hide()
end
-- GF-046-A (owner 2026-12-19: 「不用必填，給一個提醒就好」): a 召喚 order
-- without a place: the first 下單 only says so, the next one sends it.
UI.TEXT.destMissing = "還沒寫要召到哪。不寫也可以，再按一次「下單」就送出"
function UI.askDest(d)
    local CS = ns.ClassServices
    if not CS or d.skill ~= CS.WARLOCK or d.destAsked then return false end
    if O().cleanDest(d.dest):find("%S") then return false end
    d.destAsked = true
    if popup and popup.destNote then popup.destNote:Show() end
    return true
end
function UI.drawDest(f, d)
    if not (f and f.destBox) then return end
    local CS = ns.ClassServices
    local service = CS and CS.isSkill(d.skill) or false
    local summon = service and d.skill == CS.WARLOCK
    for _, h in pairs(f.matHead or {}) do if service then h:Hide() else h:Show() end end
    if summon then
        f.destLabel:Show(); f.destBox:Show()
        if not (f.destBox.HasFocus and f.destBox:HasFocus()) then
            f.filling = true; f.destBox:SetText(d.dest or ""); f.filling = false
        end
        f.matEmpty:SetText("")
        if d.destAsked then f.destNote:Show() else f.destNote:Hide() end
    else
        f.destLabel:Hide(); f.destBox:Hide(); f.destNote:Hide()
        if service then f.matEmpty:SetText(CS.TEXT.noMats) end
    end
end

local function drawPopup(keepBoxes)
    if not (popup and draft) then return end
    local d = draft
    if not d.reagents then UI.fillReagents(d, P().cachedReagents(d.recipe)) end
    -- 成品: the icon and the item's name (the recipe's name until the item is known).
    itemIcon(popup.item.tex, d.item, d.skill)
    local name = d.item and UI.itemName(d.item) or nil
    if not name then name = d.item and UI.TEXT.productLoading or ns.Recipes.name(d.recipe) end
    local CS = ns.ClassServices
    if CS and CS.isService(d.recipe) then name = CS.name(d.recipe) end -- GF-041-A: 「開鎖：鐵質保險箱」
    setLabel(popup.item, name)
    popup.qty:SetText(tostring(d.qty))
    popup.publicCheck.set(d.pricePublic == true) -- GF-006-G
    -- 對象: the chosen one glows, the other is dimmed (UI.setSelected).
    popup.guild.badge:Hide(); popup.named.badge:Hide()
    UI.setSelected(popup.guild, d.crafter == "*")
    UI.setSelected(popup.named, d.crafter ~= "*")
    local m = d.crafter ~= "*" and memberOf(d.crafter) or nil
    if m and Icons.setClassIcon(popup.named.tex, m.classToken) then popup.named.tex:Show() else setIcon(popup.named.tex, "unknown") end
    -- GF-UI-T (owner: 「指定工匠有個標記重疊？」): the small hammer that sat on the
    -- icon's corner is gone; 「接單中」 after the name says the same in words.
    local active = m and O().isActive(m.guid, d.skill)
    setLabel(popup.named, m and ("指定工匠：" .. ns.shortName(m.name) .. (active and UI.TEXT.namedActive or "")) or "指定工匠")
    if popup.named.label then popup.named.label:SetAlpha(1) end
    popup.guild.hintExtra = d.crafter == "*" and { "目前選的是這個" } or nil
    popup.named.hintExtra = m and { "目前選的是：" .. ns.shortName(m.name) } or nil
    UI.drawXg(d) -- GF-035-E
    UI.drawNobody(d) -- GF-044-A
    local est = UI.estimateOf(d)
    drawMats(popup, d, est, keepBoxes)
    UI.drawDest(popup, d) -- GF-042-A
    popup.matsCost:SetText(UI.matsCostText(est))
    popup.matsIcon.hintExtra = est.unknown and { UI.TEXT.lowerBound } or nil
    UI.drawPrice(d, est)
    local text, source, old, tip = UI.marketText(d.item, UI.marketRoom())
    -- GF-006-E: no market yet and the auction house open: scan from here.
    local canScan = source == "none" and P().ah.open and true or false
    if canScan then text = UI.TEXT.noMarketOpen end
    popup.market:SetText(text)
    if canScan then popup.scanLink:Show() else popup.scanLink:Hide() end
    popup.marketSource = source
    popup.marketIcon.hintExtra = tip -- GF-001-D27: the full words by the mouse
    if old then ns.setTextColor(popup.market, "warn") -- GF-001-D16: an old price
    elseif source == "none" or source == "single" then ns.setTextColor(popup.market, "muted")
    else popup.market:SetTextColor(1, 1, 1) end
end
UI.drawPopup = drawPopup

-- GF-006-F: 建議價格 and 下單價格. Until I type in 下單價格 it follows a
-- complete 建議價格 (else it stays empty).
function UI.drawPrice(d, est)
    if not popup then return end
    local sg = UI.suggestOf(d, est or UI.estimateOf(d))
    d.suggest = sg
    popup.suggest:SetText(UI.suggestText(sg))
    if sg.complete then popup.suggest:SetTextColor(1, 1, 1) else ns.setTextColor(popup.suggest, "muted") end
    if not d.priceEdited then
        d.price = sg.complete and sg.amount or nil
        if d.price then popup.price.set(d.price) else popup.price.clear() end
    end
    if not Icons.setProfessionIcon(popup.priceIcon.tex, { skillLineID = d.skill }) then setIcon(popup.priceIcon.tex, "making") end
    if d.price ~= nil then UI.priceProblem(nil) end
end

-- The words next to 下單價格 (red), nil = none.
function UI.priceProblem(text)
    if not (popup and popup.priceNote) then return end
    popup.priceNote:SetText(text or "")
    if text then
        ns.setTextColor(popup.priceNote, "bad")
        ns.setTextColor(popup.fieldStrings["下單價格"], "bad")
    else
        ns.setTextColor(popup.fieldStrings["下單價格"], "gold")
    end
end

-- GF-002-D: a field name in front of every row (owner: icons alone are not understood).
-- GF-002-E: the normal font, no fixed width, one line.
function UI.fieldLabel(parent, text, x, y)
    local l = ns.freeText(parent:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    l:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    l:SetJustifyH("LEFT")
    l:SetText(ns.L(text)) -- GF-070-A (the Chinese text stays the key below)
    parent.fields = parent.fields or {}
    parent.fields[#parent.fields + 1] = text
    parent.fieldStrings = parent.fieldStrings or {}
    parent.fieldStrings[text] = l
    return l
end

-- Where the controls start: after the widest field name of the window.
UI.FIELD_X, UI.ROW_STEP = 24, ns.WINDOW_ROW -- GF-002-F: 52
function UI.controlX(names)
    local w = 0
    for _, n in ipairs(names) do w = math.max(w, ns.labelWidth(n)) end
    return UI.FIELD_X + w + 18
end

-- GF-UI-C (owner: one grid): 行情 has its own row at the bottom (GF-006-F: under 下單價格),
-- every field name at FIELD_X, every control at the same X.
-- GF-006-D: 材料 is a small table (one row per material) between 對象 and 材料費.
UI.ORDER_FIELDS = { "成品", "數量", "對象", "材料", "材料費", "建議價格", "下單價格", "行情" }
UI.POPUP_W = 720
local function createPopup()
    if popup then return popup end
    local f = ns.popupWindow(UI.POPUP_NAME, UI.POPUP_W, 640)
    ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
    f:SetPoint("CENTER", 0, 40)
    f:EnableMouse(true)
    ns.exclusivePopup(f)
    if f.TitleText then f.TitleText:SetText("下單") end
    local X = UI.controlX(UI.ORDER_FIELDS) -- where the controls start, after the field names
    f.controlX = X
    local MAT_Y = -44 - 3 * UI.ROW_STEP          -- 材料: the column names
    local LIST_Y = MAT_Y - 26                     -- the material rows
    local AFTER = LIST_Y - UI.MAT_ROWS * UI.MAT_ROW_H - 12
    local function y(i)
        if i <= 3 then return -44 - (i - 1) * UI.ROW_STEP end
        return AFTER - (i - 5) * UI.ROW_STEP
    end
    UI.fieldLabel(f, "成品", UI.FIELD_X, y(1) - 8)
    f.item = iconButton(f, ns.ICON, "unknown", nil, nil, "成品")
    f.item:SetPoint("TOPLEFT", f, "TOPLEFT", X, y(1))
    f.item:SetScript("OnEnter", function(self)
        if ns.Widgets.rowTip then ns.Widgets.rowTip(self) end
        local id = draft and draft.item
        local shown = id and type(GameTooltip.SetItemByID) == "function" and pcall(GameTooltip.SetItemByID, GameTooltip, id)
        if not shown then GameTooltip:AddLine(UI.HINT.product[1], 1, 1, 1) end
        GameTooltip:AddLine(UI.HINT.product[2], 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
        self.hintShown = UI.HINT.product
    end)
    ns.Theme.infoOnly(f.item)
    -- Quantity: the game's previous / next page arrows (GF-002-C).
    UI.fieldLabel(f, "數量", UI.FIELD_X, y(2) - 8)
    f.minus = UI.arrowButton(f, "prev", "－"); f.minus:SetPoint("TOPLEFT", f, "TOPLEFT", X, y(2)); f.minus.fieldNamed = "數量"
    f.qty = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge"); f.qty:SetPoint("LEFT", f.minus, "RIGHT", 12, 0)
    f.plus = UI.arrowButton(f, "next", "＋"); f.plus:SetPoint("LEFT", f.minus, "RIGHT", 52, 0); f.plus.fieldNamed = "數量"
    local function step(n)
        local yd = draft.reagents and draft.reagents.yield or 1
        draft.qty = math.max(yd, math.min(200, draft.qty + n * yd))
        drawPopup()
    end
    f.minus:SetScript("OnClick", function() step(-1) end)
    f.plus:SetScript("OnClick", function() step(1) end)
    for _, b in ipairs({ f.minus, f.plus }) do
        b.hintLines = { "數量", b == f.minus and "少做一份。" or "多做一份。", "一次做出好幾個的配方，一格就是一次做出的數量。" }
        b:SetScript("OnEnter", function(self) UI.hint(self, self.hintLines) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    -- Guild order or a named crafter.
    UI.fieldLabel(f, "對象", UI.FIELD_X, y(3) - 8)
    f.guild = iconButton(f, ns.ICON, "guild", nil, function() UI.chooseAll("g") end, "公會單")
    f.named = iconButton(f, ns.ICON, "unknown", nil, function(self) UI.pickCrafter(self) end, "指定工匠")
    f.anyone = iconButton(f, ns.ICON, "any", nil, function() UI.chooseAll("x") end, UI.TEXT.anyone) -- GF-046-A
    f.anyone:Hide()
    f.targetY = y(3)
    UI.flow(f, { f.guild, f.named, f.anyone }, X, f.targetY, 28)
    f.guild.hintLines, f.named.hintLines, f.anyone.hintLines = UI.HINT.guild, UI.HINT.named, UI.HINT.anyone
    for _, b in ipairs({ f.guild, f.named, f.anyone }) do
        b:SetScript("OnEnter", function(self) UI.hint(self, self.hintLines, self.hintExtra) end)
    end
    -- 材料: one row per material; the column names above them.
    UI.fieldLabel(f, "材料", UI.FIELD_X, MAT_Y - 4)
    f.matW = UI.POPUP_W - X - 24 - ns.Widgets.SCROLL_W - ns.Widgets.SCROLL_GAP
    f.matCol = { need = 212, have = 266, bring = 324, cost = 386 }
    f.matHead = {}
    for key, text in pairs({ need = "需要", have = "背包", bring = "自帶", cost = "材料費" }) do
        local h = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        h:SetPoint("TOPLEFT", f, "TOPLEFT", X + f.matCol[key], MAT_Y)
        h:SetText(text)
        f.matHead[key] = h
    end
    f.matBox = CreateFrame("Frame", nil, f)
    f.matBox:SetSize(f.matW, UI.MAT_ROWS * UI.MAT_ROW_H)
    f.matBox:SetPoint("TOPLEFT", f, "TOPLEFT", X, LIST_Y)
    f.matRows, f.matOffset = {}, 0
    f.matBar = ns.Widgets.scrollBar(f, UI.MAT_ROWS * UI.MAT_ROW_H, function(o) f.matOffset = o; drawPopup(true) end)
    f.matBar:SetPoint("TOPLEFT", f.matBox, "TOPRIGHT", ns.Widgets.SCROLL_GAP, 0)
    f.matBar:Hide()
    if f.matBox.EnableMouseWheel then f.matBox:EnableMouseWheel(true) end
    f.matBox:SetScript("OnMouseWheel", function(_, delta) f.matBar.scrollBy(-(tonumber(delta) or 0)) end)
    f.matEmpty = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
    f.matEmpty:SetPoint("TOPLEFT", f.matBox, "TOPLEFT", 4, -8)
    UI.destRow(f)
    UI.fieldLabel(f, "材料費", UI.FIELD_X, y(5) - 8)
    f.matsIcon = UI.hintIcon(f, 22, UI.HINT.matsCost)
    f.matsIcon:SetPoint("TOPLEFT", f, "TOPLEFT", X, y(5) - 6)
    Icons.set(f.matsIcon.tex, UI.ICON.bag)
    f.matsCost = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.matsCost:SetPoint("LEFT", f.matsIcon, "RIGHT", 6, 0)
    -- GF-006-F (owner 2026-11-29): 工錢 and 合計 are gone. 建議價格 (read only)
    -- says how a fair price is made up; 下單價格 is the one total I pay.
    UI.fieldLabel(f, "建議價格", UI.FIELD_X, y(6) - 8)
    f.suggestIcon = UI.hintIcon(f, 22, UI.HINT.suggest)
    f.suggestIcon:SetPoint("TOPLEFT", f, "TOPLEFT", X, y(6) - 6)
    Icons.set(f.suggestIcon.tex, UI.ICON.scan)
    f.suggest = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.suggest:SetPoint("LEFT", f.suggestIcon, "RIGHT", 6, 0)
    UI.fieldLabel(f, "下單價格", UI.FIELD_X, y(7) - 8)
    f.priceIcon = UI.hintIcon(f, 22, UI.HINT.price)
    f.priceIcon:SetPoint("TOPLEFT", f, "TOPLEFT", X, y(7) - 6)
    f.price = UI.moneyBoxes(f, X + 54, y(7) - 2, function()
        if not draft then return end
        draft.price, draft.priceEdited = f.price.get(), true
        if draft.price ~= nil then UI.priceProblem(nil) end
    end)
    for _, b in ipairs(f.price) do
        b.fieldNamed = "下單價格"
        b:SetScript("OnEnter", function(self) UI.hint(self, UI.HINT.price) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    f.priceNote = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.priceNote:SetPoint("TOPLEFT", f, "TOPLEFT", X + 54 + 3 * 84, y(7) - 8)
    UI.fieldLabel(f, "行情", UI.FIELD_X, y(8) - 8)
    -- GF-001-D16 (owner: 「前面的金幣圖案容易讓人誤會」): the words 「拍賣場價：」
    -- instead of a coin; they carry the same hint by the mouse.
    f.marketIcon = UI.hintIcon(f, 20, UI.HINT.market)
    f.marketIcon:SetPoint("TOPLEFT", f, "TOPLEFT", X, y(8) - 6)
    f.marketIcon.tex:Hide()
    f.marketIcon.label = ns.freeText(f.marketIcon:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.marketIcon.label:SetPoint("LEFT", f.marketIcon, "LEFT", 0, 0)
    f.marketIcon.label:SetText(UI.TEXT.marketLabel .. "：")
    ns.setTextColor(f.marketIcon.label, "muted")
    f.marketIcon:SetWidth(ns.labelWidth(UI.TEXT.marketLabel .. "：") + 2)
    f.market = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.market:SetPoint("LEFT", f.marketIcon, "RIGHT", 4, 0)
    f.scanLink = UI.textButton(f, UI.TEXT.scanName, function() P().scanNow() end)
    f.scanLink:SetPoint("LEFT", f.market, "RIGHT", 8, 0)
    f.scanLink:HookScript("OnEnter", function(self) UI.hint(self, UI.HINT.scan) end)
    f.scanLink:HookScript("OnLeave", function() GameTooltip:Hide() end)
    f.scanLink:Hide()
    f.send = UI.textButton(f, "下單", function() UI.submit() end, 110)
    -- GF-072-A (D-041 rule 1): a 取消 on the right (as the X / ESC: nothing saved), the main button left of it.
    f.cancel = UI.textButton(f, "取消", function() f:Hide() end, 96)
    f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f.send:SetPoint("RIGHT", f.cancel, "LEFT", -12, 0)
    f:SetHeight(-y(8) + 30 + 16 + ns.BUTTON_H + 16)
    -- GF-006-G: 公開金額, on the 下單 button's line at the left (default off,
    -- remembered). Off: only the people of the order and the crafters who
    -- could take it see the price; the others see 「不公開」.
    f.publicCheck = ns.checkBox(f, UI.TEXT.publicCheck, UI.FIELD_X,
        -(-y(8) + 30 + 16 + math.floor((ns.BUTTON_H - 28) / 2)), function(on)
            if draft then draft.pricePublic = on end
            O().setPricePublicDefault(on)
        end)
    -- An item's name arrived (Widgets asked the client for it): redraw the open form.
    -- (Registered here: Widgets.lua loads after this file.)
    ns.Widgets.onItemAnswer(function()
        if popup and popup:IsShown() and draft then drawPopup(true) end
    end)
    f:Hide()
    popup = f
    return f
end


-- Choose a crafter: active ones first (R-4.2), each with their fee.
function UI.pickCrafter(owner)
    if not draft then return end
    if #(draft.crafters or {}) == 0 then return nil end -- GF-044-A: nobody shares it: 公會單 only
    local items = {}
    for _, m in ipairs(draft.crafters) do
        local a = S().authorOf(m.guid)
        local fee, withMats = O().feeFor(m.guid, draft.skill, draft.recipe)
        local mark = O().isActive(m.guid, draft.skill) and (UI.tex("hammer") .. " ") or ""
        local feeText = fee == nil and "  ?" or ("  " .. UI.feeText(fee, withMats))
        if m.self then mark = ns.GameIcons.markup("test", 18) .. " 測試 " end
        items[#items + 1] = { text = mark .. ns.shortName(m.name) .. (m.online and (" " .. UI.tex("online", 16)) or "") .. feeText,
            fn = function() draft.crafter = a; UI.applyFee(draft); drawPopup() end }
        if #items >= 12 then break end
    end
    return ns.showMenu(owner, items)
end

-- opts = { recipe, skill, crafters = { member... }, crafter = author or nil }.
function UI.openOrder(opts)
    if not opts or not opts.recipe then return nil end
    if not opts.crafters and ns.Recipes then
        local index = ns.Recipes.index()
        local p = index and opts.skill and index[opts.skill]
        opts.crafters = p and p.recipes[opts.recipe] or {}
    end
    draft = UI.newDraft(opts)
    createPopup():Show()
    popup.matOffset = 0
    drawPopup()
    return draft
end
function UI.draft() return draft end

---------------------------------------------------------------------------
-- GF-006-F 密語 (owner 2026-11-29: 「提出修改＋密語鈕」): the other side of an
-- order. Like 黑箱「聯絡」: the roster's name as it is (this server's names
-- carry no realm), the whisper box opens with one line in it, the player
-- presses Enter; nothing is sent by the toolkit.
---------------------------------------------------------------------------

UI.TALK_TIP = "點名字（或名字後面的對話圖示）：打開和對方的密語框，第一句幫你寫好，按 Enter 才送出。"
local function chatUtil(modern, legacy)
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil[modern]) == "function" then return ChatFrameUtil[modern] end
    if type(_G[legacy]) == "function" then return _G[legacy] end
    return nil
end
-- The member to whisper about order v, or nil (myself, nobody yet, a test order).
-- GF-006-G: who = a given side (someone else's order: its customer or crafter).
function UI.whisperTarget(v, me, who)
    if not v or v.test then return nil end
    me = me or S().selfAuthor()
    local other = who or (v.customer == me and v.crafter or (v.crafter == me and v.customer) or nil)
    if not other or other == me then return nil end
    local m = memberOf(other)
    if not (m and str(m.name) ~= "") then return nil end
    return m
end
function UI.whisperText(v) return "你好，關於委託單「" .. O().notifyItemName(v) .. "」：" end
function UI.whisperOther(v, who)
    local m = UI.whisperTarget(v, nil, who)
    if not m then return false end
    local name, text = str(m.name), UI.whisperText(v)
    local withText = chatUtil("SendTellWithMessage", "ChatFrame_SendTellWithMessage")
    if withText and pcall(withText, name, text) then return true end
    local open = chatUtil("OpenChat", "ChatFrame_OpenChat")
    if open and pcall(open, "/w " .. name .. " " .. text) then return true end
    local tell = chatUtil("SendTell", "ChatFrame_SendTell")
    return tell ~= nil and pcall(tell, name) or false
end

---------------------------------------------------------------------------
-- GF-006-F 修改 window (owner 2026-11-29). One small window for both sides:
--   crafter, nothing open:   the new 下單價格, how many of each material the
--                            customer brings, one short reason, 「送出提議」
--   crafter, waiting:        what was proposed, 「撤回提議」
--   customer, waiting:       the old and the new side by side, 「同意」「不同意」
-- 密語 sits in it too. Orders.applyPropose / applyAnswer write the halves.
---------------------------------------------------------------------------

UI.PROPOSE_NAME = "GreenFangToolkit_ProposePopup"
UI.PROPOSE_FIELDS = { "成品", "下單價格", "材料", "原因" }
UI.PROPOSE_ROWS = 6
UI.PROP = {
    titleEdit = "提出修改", titleView = "修改提議",
    old = "原本 ", new = "改成 ", same = "（不變）",
    colNeed = "需要", colOld = "原本自備", colNew = "改成自備",
    noList = "還不知道要哪些材料：這次只能改價格",
    send = "送出提議", withdraw = "撤回提議", agree = "同意", disagree = "不同意", talk = "密語", close = "關閉",
    takes = "送出後也等於接下這張單；對方不同意時，你可以照原內容做或退單。",
    pending = "已送出，等下單人回覆。",
    pendingMine = "工匠提出修改，等你回覆：同意就照新內容做，不同意就維持原內容。",
    declined = "下單人不同意上次的修改：照原內容做，或按「退單」。也可以再提一次。",
    accepted = "下單人同意了上次的修改，委託已經是新內容。",
    noPrice = "請填新的下單價格",
    noChange = "沒有改到任何內容",
    failed = "沒有送出：",
    reasonHint = "一句話說明原因（約 15 個字）",
}
UI.HINT.propose = { "修改", "工匠發現價格或材料有問題時：改下單價格、改每種材料客人要自備幾個，寫一句原因送給下單人。",
    "下單人同意，委託就改成新內容；不同意就維持原內容。同一張單一次只有一個提議，送出後可以撤回。" }
UI.HINT.answer = { "看修改", "工匠想修改這張委託：打開看原本和新的價格、材料，再按「同意」或「不同意」。" }
-- GF-006-I
UI.HINT.paid = { "已收款", "收到下單人的錢（郵寄或當面）時按：這張單記成已付款，下單人會收到通知。按了 5 秒內可以再按一次復原。",
    "用交易收到足額的錢、或從信箱取出下單人寄來的金幣時，會自動記成已付款，不用按。" }
-- GF-019-B: the payment words (UI.fillPayButton); 已交付 and 成交 wait 5 s.
UI.HINT.payPaid = { "記成已收款", "收到下單人的錢（郵寄或當面）時按這裡：這張單記成已付款，下單人會收到通知。製作中先收了錢也可以按。",
    "按了 5 秒內可以再按一次復原。" }
UI.HINT.payBack = { "改回未付款", "記錯了（按錯，或自動記帳記到這張單）時按這裡：先問一次，確定後改回未付款，下單人會收到通知。",
    "只能改你自己記的已收款。錢的事要你們自己在遊戲裡處理，工具箱只改紀錄。" }
UI.HINT.payUndo = { "復原", "5 秒內再按一次：不記已收款。" }
UI.HINT.deliver = { "已交付", "東西交給下單人了（交易或郵寄）卻沒有自動變時按：這張單變成待交付，等下單人確認。",
    "按了 5 秒內可以再按一次復原。" }
UI.HINT.deal = { "成交", "東西收到、沒問題時按：這張單結束。成交後就不能改，按了 5 秒內可以再按一次復原。" }

local prop -- the window
local propView -- the order it shows

local function propMode(v, me)
    local p = v.proposal
    local pending = p and p.status == "pending"
    local canEdit = O().canPropose(v, me)
    return {
        edit = canEdit and not pending,
        withdraw = canEdit and pending,
        answer = O().proposalFor(v, me) ~= nil,
        proposal = p,
    }
end
UI.propMode = propMode

-- The rows of the material table: { id, need, old, new } (new from the proposal, else = old).
function UI.propRows(v, p)
    local r = v.recipe and P().cachedReagents(v.recipe)
    if not r then return nil end
    local crafts = math.ceil((v.qty or 1) / math.max(1, r.yield or 1))
    local rows = {}
    for _, x in ipairs(r.list or {}) do
        local need = x.n * crafts
        local old = math.min(need, (v.mats or {})[x.id] or 0)
        local new = old
        if p and p.mats then new = math.min(need, p.mats[x.id] or 0) end
        rows[#rows + 1] = { id = x.id, need = need, old = old, new = new }
    end
    return rows
end

local function propRow(f, i)
    local y = f.listY - (i - 1) * 30
    local r = {}
    r.icon = f:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24)
    r.icon:SetPoint("TOPLEFT", f, "TOPLEFT", f.X, y)
    r.name = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    r.name:SetPoint("TOPLEFT", f, "TOPLEFT", f.X + 30, y - 4); r.name:SetWidth(170); r.name:SetWordWrap(false)
    r.need = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    r.need:SetPoint("TOPLEFT", f, "TOPLEFT", f.X + f.col.need, y - 4)
    r.old = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    r.old:SetPoint("TOPLEFT", f, "TOPLEFT", f.X + f.col.old, y - 4)
    r.box = ns.Theme.editBox(f, 48, 26)
    r.box:SetPoint("TOPLEFT", f, "TOPLEFT", f.X + f.col.new, y)
    if r.box.SetNumeric then r.box:SetNumeric(true) end
    r.box:SetMaxLetters(4)
    r.box:SetAutoFocus(false)
    r.newText = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    r.newText:SetPoint("TOPLEFT", f, "TOPLEFT", f.X + f.col.new, y - 4)
    f.rows[i] = r
    return r
end

local function createProposal()
    if prop then return prop end
    local f = ns.popupWindow(UI.PROPOSE_NAME, 640, 470)
    ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
    f:SetPoint("CENTER", 0, 60)
    f:EnableMouse(true)
    ns.exclusivePopup(f)
    local X = UI.controlX(UI.PROPOSE_FIELDS)
    f.X = X
    f.col = { need = 210, old = 270, new = 370 }
    UI.fieldLabel(f, "成品", UI.FIELD_X, -52)
    f.item = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.item:SetPoint("TOPLEFT", f, "TOPLEFT", X, -52)
    UI.fieldLabel(f, "下單價格", UI.FIELD_X, -96)
    f.oldPrice = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.oldPrice:SetPoint("TOPLEFT", f, "TOPLEFT", X, -96)
    f.price = UI.moneyBoxes(f, X + 190, -90, function() end)
    for _, b in ipairs(f.price) do b.fieldNamed = "下單價格" end
    f.newPrice = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.newPrice:SetPoint("TOPLEFT", f, "TOPLEFT", X + 190, -96)
    UI.fieldLabel(f, "材料", UI.FIELD_X, -144)
    f.head = {}
    for key, text in pairs({ need = UI.PROP.colNeed, old = UI.PROP.colOld, new = UI.PROP.colNew }) do
        local h = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        h:SetPoint("TOPLEFT", f, "TOPLEFT", X + f.col[key], -144)
        h:SetText(text)
        f.head[key] = h
    end
    f.listY = -168
    f.rows = {}
    f.noList = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
    f.noList:SetPoint("TOPLEFT", f, "TOPLEFT", X, -172)
    local reasonY = f.listY - UI.PROPOSE_ROWS * 30 - 8
    UI.fieldLabel(f, "原因", UI.FIELD_X, reasonY - 6)
    f.reason = ns.Theme.editBox(f, 320, 28)
    f.reason:SetPoint("TOPLEFT", f, "TOPLEFT", X, reasonY)
    f.reason:SetAutoFocus(false)
    if f.reason.SetMaxBytes then f.reason:SetMaxBytes(O().REASON_MAX) elseif f.reason.SetMaxLetters then f.reason:SetMaxLetters(15) end
    f.reason.fieldNamed = "原因"
    f.reason:SetScript("OnEnter", function(self) UI.hint(self, { "原因", UI.PROP.reasonHint }) end)
    f.reason:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.reasonText = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.reasonText:SetPoint("TOPLEFT", f, "TOPLEFT", X, reasonY - 6)
    f.status = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.status:SetPoint("TOPLEFT", f, "TOPLEFT", UI.FIELD_X, reasonY - 48)
    f.status:SetWidth(590)
    f.talk = UI.textButton(f, UI.PROP.talk, function() if propView then UI.whisperOther(propView) end end, 96)
    f.talk:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", UI.FIELD_X, 16)
    f.close = UI.textButton(f, UI.PROP.close, function() f:Hide() end, 96)
    f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f.send = UI.textButton(f, UI.PROP.send, function() UI.sendProposal() end, 120)
    f.send:SetPoint("RIGHT", f.close, "LEFT", -10, 0)
    f.withdraw = UI.textButton(f, UI.PROP.withdraw, function() UI.withdrawProposal() end, 120)
    f.withdraw:SetPoint("RIGHT", f.close, "LEFT", -10, 0)
    f.agree = UI.textButton(f, UI.PROP.agree, function() UI.answerProposal(true) end, 96)
    f.agree:SetPoint("RIGHT", f.close, "LEFT", -10, 0)
    f.disagree = UI.textButton(f, UI.PROP.disagree, function() UI.answerProposal(false) end, 96)
    f.disagree:SetPoint("RIGHT", f.agree, "LEFT", -10, 0)
    f:Hide()
    prop = f
    return f
end

-- Fill the window for order v (from the ledger's latest view).
function UI.drawProposal()
    local f, v = prop, propView
    if not (f and v) then return end
    v = O().get(v.id) or v
    propView = v
    local me = S().selfAuthor()
    local mode = propMode(v, me)
    local p = mode.proposal
    local showNew = p and p.status == "pending" and not mode.edit
    f.mode = mode
    if f.TitleText then f.TitleText:SetText(mode.edit and UI.PROP.titleEdit or UI.PROP.titleView) end
    f.item:SetText(O().notifyItemName(v))
    local old = O().priceOf(v)
    f.oldPrice:SetText(UI.PROP.old .. UI.money(old))
    for i = 1, 3 do if mode.edit then f.price[i]:Show() else f.price[i]:Hide() end end
    if mode.edit then
        f.price.set(old); f.newPrice:SetText("")
    elseif showNew then
        f.newPrice:SetText(UI.PROP.new .. UI.money(p.price or 0) .. ((p.price or 0) == old and UI.PROP.same or ""))
        if (p.price or 0) ~= old then ns.setTextColor(f.newPrice, "warn") else f.newPrice:SetTextColor(1, 1, 1) end
    else
        f.newPrice:SetText("")
    end
    local rows = UI.propRows(v, showNew and p or nil)
    f.propRowsData = rows
    f.noList:SetText(rows and "" or UI.PROP.noList)
    for _, h in pairs(f.head) do if rows then h:Show() else h:Hide() end end
    for i = 1, math.max(UI.PROPOSE_ROWS, #f.rows) do
        local data = rows and i <= UI.PROPOSE_ROWS and rows[i] or nil
        local r = f.rows[i] or (data and propRow(f, i)) or nil
        if r then
            if data then
                r.id, r.needN = data.id, data.need
                itemIcon(r.icon, data.id)
                r.name:SetText(UI.itemName(data.id) or UI.TEXT.productLoading)
                r.need:SetText("x" .. data.need)
                r.old:SetText(tostring(data.old))
                if mode.edit then
                    r.box:SetText(tostring(data.old)); r.box:Show(); r.newText:SetText("")
                else
                    r.box:Hide()
                    r.newText:SetText(showNew and tostring(data.new) or "")
                    if showNew and data.new ~= data.old then ns.setTextColor(r.newText, "warn") else r.newText:SetTextColor(1, 1, 1) end
                end
                for _, w in ipairs({ r.icon, r.name, r.need, r.old, r.newText }) do w:Show() end
            else
                for _, w in ipairs({ r.icon, r.name, r.need, r.old, r.newText, r.box }) do w:Hide() end
                r.id = nil
            end
        end
    end
    if mode.edit then
        f.reason:SetText(""); f.reason:Show(); f.reasonText:SetText("")
    else
        f.reason:Hide()
        f.reasonText:SetText(showNew and str(p.reason) or "")
    end
    local status = ""
    if mode.answer then status = UI.PROP.pendingMine
    elseif mode.withdraw then status = UI.PROP.pending
    elseif p and p.status == "declined" and mode.edit then status = UI.PROP.declined
    elseif p and p.status == "accepted" and mode.edit then status = UI.PROP.accepted end
    if mode.edit and v.state == "waiting" and not v.test then status = UI.PROP.takes end
    f.status:SetText(status)
    f.status:SetTextColor(1, 0.82, 0)
    if mode.edit then f.send:Show() else f.send:Hide() end
    if mode.withdraw and not mode.answer then f.withdraw:Show() else f.withdraw:Hide() end
    if mode.answer then f.agree:Show(); f.disagree:Show() else f.agree:Hide(); f.disagree:Hide() end
    -- A test order to myself: both sides in one window (撤回 left of 不同意).
    if mode.answer and mode.withdraw then
        f.withdraw:ClearAllPoints(); f.withdraw:SetPoint("RIGHT", f.disagree, "LEFT", -10, 0); f.withdraw:Show()
    else
        f.withdraw:ClearAllPoints(); f.withdraw:SetPoint("RIGHT", f.close, "LEFT", -10, 0)
    end
    if UI.whisperTarget(v, me) then f.talk:Show() else f.talk:Hide() end
end

function UI.openProposal(v)
    if not v then return nil end
    createProposal()
    propView = v
    prop:Show()
    UI.drawProposal()
    return prop
end
function UI.proposalWindow() return prop end

local function propSay(text)
    if prop then prop.status:SetText(text); ns.setTextColor(prop.status, "bad") end
end

-- 送出提議: the new price, the materials the customer brings, the reason.
function UI.sendProposal()
    local f, v = prop, propView
    if not (f and v and f.mode and f.mode.edit) then return nil, "mode" end
    local price = f.price.get()
    if price == nil then propSay(UI.PROP.noPrice); return nil, "no-price" end
    local mats, changed = {}, price ~= O().priceOf(v)
    if f.propRowsData then
        for i, data in ipairs(f.propRowsData) do
            local r = f.rows[i]
            local n = data.old
            if r and i <= UI.PROPOSE_ROWS then n = math.max(0, math.min(data.need, tonumber(str(r.box:GetText())) or 0)) end
            if n > 0 then mats[data.id] = n end
            if n ~= data.old then changed = true end
        end
    else
        for id, n in pairs(v.mats or {}) do mats[id] = n end
    end
    if not changed then propSay(UI.PROP.noChange); return nil, "no-change" end
    local ok, why = O().crafter(v, "propose", { price = price, mats = mats, reason = f.reason:GetText() })
    if not ok then propSay(UI.PROP.failed .. tostring(why)); return nil, why end
    f:Hide()
    UI.refresh()
    return true
end

function UI.withdrawProposal()
    local f, v = prop, propView
    if not (f and v) then return nil end
    local ok, why = O().crafter(v, "withdraw")
    if not ok then propSay(UI.PROP.failed .. tostring(why)); return nil, why end
    f:Hide()
    UI.refresh()
    return true
end

function UI.answerProposal(yes)
    local f, v = prop, propView
    if not (f and v) then return nil end
    v = O().get(v.id) or v
    local p = O().proposalFor(v, S().selfAuthor())
    if not p then UI.drawProposal(); return nil, "none" end
    local ok, why = O().customer(v.id, yes and "agree" or "disagree", p)
    if not ok then propSay(UI.PROP.failed .. tostring(why)); return nil, why end
    f:Hide()
    UI.refresh()
    return true
end

---------------------------------------------------------------------------
-- Fee popup (R-4.3): profession default or one recipe; 「清除」 = not filled in.
---------------------------------------------------------------------------

UI.FEE_NAME = "GreenFangToolkit_FeePopup"
local feePopup, feeTarget

function UI.editFee(target)
    feeTarget = target
    if not feePopup then
        local f = ns.popupWindow(UI.FEE_NAME, 520, 250)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:SetPoint("CENTER", 0, 120)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        if f.TitleText then f.TitleText:SetText("工錢") end
        UI.fieldLabel(f, "工錢", UI.FIELD_X, -52)
        local X = UI.controlX(UI.FEE_FIELDS)
        f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(ns.ICON, ns.ICON)
        f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", X, -44)
        f.boxes = moneyBoxes(f, X + 46, -46, function() end)
        -- GF-006-F (owner 2026-11-29): does this fee include the materials?
        -- Two choices, one is always on; 不含材料 by default.
        UI.fieldLabel(f, "材料", UI.FIELD_X, -52 - ns.WINDOW_ROW)
        f.noMats = ns.checkBox(f, UI.FEE_MATS[1], X, -46 - ns.WINDOW_ROW, function() UI.setFeeMats(false) end)
        f.withMats = ns.checkBox(f, UI.FEE_MATS[2], X + 220, -46 - ns.WINDOW_ROW, function() UI.setFeeMats(true) end)
        for _, c in ipairs({ f.noMats, f.withMats }) do
            c:SetScript("OnEnter", function(self) UI.hint(self, UI.HINT.feeMats) end)
            c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        f.save = UI.textButton(f, "確定", function() UI.saveFee(f.boxes.get()) end, 96)
        -- GF-072-A (D-041 rule 1): a 取消 on the right (as the X / ESC: nothing saved), the main button left of it.
        f.cancel = UI.textButton(f, "取消", function() f:Hide() end, 96)
        f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
        f.save:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
        f.free = UI.textButton(f, "免費", function() UI.saveFee(0) end, 96)
        f.free:SetPoint("RIGHT", f.save, "LEFT", -10, 0)
        f.clear = UI.textButton(f, "清除", function() UI.saveFee(nil) end, 96)
        f.clear:SetPoint("RIGHT", f.free, "LEFT", -10, 0)
        f:Hide()
        feePopup = f
    end
    local sv = O().services(S().selfAuthor())
    local current, withMats
    if target.recipe then
        current, withMats = sv.recipeFees[target.recipe], sv.recipeMats and sv.recipeMats[target.recipe]
        ns.Recipes.setIcon(feePopup.icon, target.recipe, target.skill)
    else
        current, withMats = sv.fees[target.skill], sv.feeMats and sv.feeMats[target.skill]
        Icons.setProfessionIcon(feePopup.icon, { skillLineID = target.skill })
    end
    feePopup.boxes.set(current or 0)
    UI.setFeeMats(withMats == true)
    feePopup:Show()
    return feePopup
end

-- GF-006-F: the 材料 choice in the fee window (one of the two is on).
UI.FEE_FIELDS = { "工錢", "材料" }
UI.FEE_MATS = { "不含材料（客人自備）", "含材料" }
UI.HINT.feeMats = { "材料", "這個工錢含不含材料，給下單的人參考。",
    "不含材料（客人自備）：工錢只算手工，材料由客人帶來或另外算材料費。",
    "含材料：材料由你準備，工錢已經包含材料錢。",
    "工匠配方頁會寫成「（含料）」或「（自備料）」。" }
function UI.setFeeMats(on)
    if not feePopup then return end
    feePopup.feeMats = on and true or false
    feePopup.noMats.set(not on)
    feePopup.withMats.set(on)
end

-- fee nil = not filled in (R-4.4). GF-006-F: withMats (default: the window's choice).
function UI.saveFee(fee, withMats)
    local t = feeTarget
    if not t then return end
    if withMats == nil then withMats = feePopup and feePopup.feeMats or false end
    if t.recipe then O().setRecipeFee(t.recipe, fee, t.skill, withMats) else O().setFee(t.skill, fee, withMats) end
    if feePopup then feePopup:Hide() end
    UI.refresh()
    if t.back == "services" then UI.openServices() end
    if ns.Recipes and ns.Framework.isModuleShown("recipes") then ns.Recipes.refresh() end
end

---------------------------------------------------------------------------
-- 我的服務 (GF-002-E, owner: 「工匠設定要按右鍵不明顯」): one window with every
-- profession I can craft for: 接單 on/off and the default fee, plus the way
-- to the per-recipe fees (the recipe page, only my recipes, 「我的工錢」).
---------------------------------------------------------------------------

UI.SERVICES_NAME = "GreenFangToolkit_ServicesPopup"
UI.SERVICES_FIELDS = { "專業", "接單", "工錢" }

-- GF-006-F: withMats (true / false) adds 「（含料）」 / 「（自備料）」; nil adds nothing.
UI.FEE_TAG = { [true] = "（含料）", [false] = "（自備料）" }
function UI.feeText(fee, withMats)
    local kind = UI.feeKind(fee)
    if kind == "unset" then return "沒填" end
    local tag = withMats ~= nil and UI.FEE_TAG[withMats and true or false] or ""
    if kind == "free" then return "免費" .. tag end
    return UI.money(fee) .. tag
end

function UI.drawServices()
    local f = UI.servicesPopup
    if not f then return end
    local skills = UI.ownCraftSkills()
    local sv = O().services(S().selfAuthor())
    for i, skill in ipairs(skills) do
        local r = f.rows[i]
        if not r then
            local y = -84 - (i - 1) * ns.WINDOW_ROW
            r = {}
            r.icon = f:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(ns.ICON, ns.ICON)
            r.icon:SetPoint("TOPLEFT", f, "TOPLEFT", UI.FIELD_X, y + 6)
            r.name = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            r.name:SetPoint("TOPLEFT", f, "TOPLEFT", UI.FIELD_X + 40, y - 2)
            r.active = ns.checkBox(f, "接單", f.colActive, y, function(on) O().setActive(r.skill, on); UI.refresh() end)
            r.feeTex = f:CreateTexture(nil, "ARTWORK"); r.feeTex:SetSize(18, 18)
            r.feeTex:SetPoint("TOPLEFT", f, "TOPLEFT", f.colFee, y - 4)
            r.fee = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            r.fee:SetPoint("TOPLEFT", f, "TOPLEFT", f.colFee + 24, y - 2)
            r.edit = UI.textButton(f, "工錢", function() UI.editFee({ skill = r.skill, back = "services" }) end)
            r.edit:SetPoint("TOPLEFT", f, "TOPLEFT", f.colFee + 210, y + 4) -- GF-006-F: room for 「（自備料）」
            f.rows[i] = r
        end
        r.skill = skill
        Icons.setProfessionIcon(r.icon, { skillLineID = skill })
        r.name:SetText(ns.Data.skillName(nil, skill) or tostring(skill))
        r.active.set(sv.active[skill] == true)
        showFee(r.feeTex, r.fee, sv.fees[skill])
        if sv.fees[skill] ~= nil then r.fee:SetText(UI.feeText(sv.fees[skill], sv.feeMats and sv.feeMats[skill] == true))
        else r.fee:SetText(UI.feeText(nil)) end
        for _, w in ipairs({ r.icon, r.name, r.active, r.active.label, r.fee, r.edit }) do w:Show() end
    end
    for i = #skills + 1, #f.rows do
        local r = f.rows[i]
        for _, w in ipairs({ r.icon, r.name, r.active, r.active.label, r.feeTex, r.fee, r.edit }) do w:Hide() end
    end
    f.none:SetText(#skills == 0 and "沒有可以接單的專業" or "")
    -- GF-042-A: 分享位置 only when I offer a class service (portals, 召喚 ...).
    local hasService = false
    for _, skill in ipairs(skills) do if ns.ClassServices and ns.ClassServices.isSkill(skill) then hasService = true end end
    if f.where then
        f.where.refresh()
        f.where.show(hasService)
    end
    f:SetHeight(160 + math.max(1, #skills) * ns.WINDOW_ROW)
end

function UI.openServices()
    if not UI.servicesPopup then
        local f = ns.popupWindow(UI.SERVICES_NAME, 680, 260)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:SetPoint("CENTER", 0, 80)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        if f.TitleText then f.TitleText:SetText("我的服務") end
        f.colActive, f.colFee = 230, 340
        UI.fieldLabel(f, "專業", UI.FIELD_X, -46)
        UI.fieldLabel(f, "接單", f.colActive, -46)
        UI.fieldLabel(f, "工錢", f.colFee, -46)
        f.rows = {}
        f.none = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        f.none:SetPoint("TOPLEFT", f, "TOPLEFT", UI.FIELD_X, -90)
        -- Per-recipe fees: the recipe page with only my recipes, each row has 「我的工錢」.
        f.recipeFees = UI.textButton(f, "配方工錢", function()
            f:Hide()
            UI.showMyRecipes()
        end, 120)
        f.recipeFees:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", UI.FIELD_X, 16)
        f.close = UI.textButton(f, "完成", function() f:Hide() end, 96)
        f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
        -- GF-042-A 地區: the same setting as 「分享位置」 (D-019): on, members who
        -- see my class services see which area I am in. GF-064-A (D-038 ③): the
        -- switch is on 職工檔案 → 個人設定 (「所在地區」); here its state and 「個人設定」.
        if ns.SettingsUI then
            f.where = ns.SettingsUI.hint(f, function() return ns.SettingsUI.stateText(UI.TEXT.shareWhereState, ns.Sync.shareLocation()) end, "share", f)
            f.where.text:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", UI.FIELD_X + 140, 22)
            f.where.button:SetPoint("LEFT", f.where.text, "RIGHT", 8, 0)
            f.where.button.tip = UI.HINT.shareWhere[3]
            f.where.show(false)
        end
        f:Hide()
        UI.servicesPopup = f
    end
    UI.servicesPopup:Show()
    UI.drawServices()
    return UI.servicesPopup
end

-- The recipe page on my own recipes (their fee column and 「我的工錢」 buttons).
function UI.showMyRecipes()
    local me = ns.Data.player().guid
    if not ns.Recipes then return end
    ns.Recipes.show(me)
end

---------------------------------------------------------------------------
-- ＋下單 (GF-002-E, owner: 「我看不出來如何下單」). GF-UI-S (owner 2026-11-28):
-- the 「下單：選配方」 window is gone; ＋下單 switches to 工匠配方 (one list,
-- one set of filters: 搜尋, 專業, 會做的人, 只看在線, 接單中, 工錢, scrolling),
-- where a row's 「下單」 (or 下單 on its right-click menu) opens the order popup.
---------------------------------------------------------------------------

function UI.startOrder()
    if ns.Recipes and ns.Recipes.forOrder then return ns.Recipes.forOrder() end
    return nil
end

-- The fee a recipe row shows (GF-002-E, R-4.4): mine for my own recipe, else
-- the lowest of the crafters in the list (other members). nil = nobody filled it in.
function UI.rowFee(data, crafters)
    if data.mine and not crafters then
        return O().feeFor(ns.Data.player().guid, data.skill, data.id)
    end
    local others = {}
    for _, m in ipairs(crafters or data.crafters or {}) do if not m.self then others[#others + 1] = m end end
    if #others == 0 then return O().feeFor(ns.Data.player().guid, data.skill, data.id) end
    return O().lowestFee(others, data.skill, data.id)
end

---------------------------------------------------------------------------
-- Recipe page and roster hooks (R-4.2, R-5.1)
---------------------------------------------------------------------------

-- Extra right-click items on a recipe row.
function UI.recipeMenuItems(data)
    local items = {}
    if not data then return items end
    local others = {}
    for _, m in ipairs(data.crafters or {}) do if not m.self then others[#others + 1] = m end end
    if #others > 0 or (data.mine and O().testOn()) then
        items[#items + 1] = { text = "下單", fn = function()
            local pick = UI.pendingCrafter or (ns.Recipes and ns.Recipes.pickedCrafter and ns.Recipes.pickedCrafter(data))
        UI.pendingCrafter, UI.pendingMark = nil, nil
        UI.openOrder({ recipe = data.id, skill = data.skill, crafters = data.crafters, crafter = pick })
        end }
    end
    if data.mine then
        items[#items + 1] = { text = "我的工錢", fn = function() UI.editFee({ recipe = data.id, skill = data.skill }) end }
    end
    return items
end

-- Right-click on someone's profession icon on the roster.
function UI.rosterMenuItems(member, skill)
    if not (member and member.guid and skill) then return {} end
    if member.guid == ns.Data.player().guid then return {} end
    return { { text = "下單給 " .. ns.shortName(member.name), fn = function()
        local a = S().authorOf(member.guid)
        ns.Recipes.show(member.guid, skill)
        -- Review 7-6: used by the next 下單 only, and forgotten after two minutes.
        UI.pendingCrafter = a
        local mark = {}
        UI.pendingMark = mark
        ns.after(120, function() if UI.pendingMark == mark then UI.pendingCrafter = nil end end)
    end } }
end

---------------------------------------------------------------------------
-- Trade strip (R-7.2): only while trading with the other side of an open order.
---------------------------------------------------------------------------

local strip
function UI.tradeChanged()
    local t = ns.Delivery.current()
    if not t then if strip then strip:Hide() end return end
    if not strip then
        strip = CreateFrame("Frame", "GreenFangToolkit_TradeStrip", UIParent)
        strip:SetSize(300, 30)
        ns.makeOpaque(strip, 0)
        strip.rows = {}
    end
    local anchor = _G.TradeFrame or UIParent
    strip:ClearAllPoints()
    strip:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    local me = S().selfAuthor()
    local list = O().between(me, t.other)
    local got = ns.Delivery.sum(t.snap.theirs)
    local gave = ns.Delivery.sum(t.snap.mine)
    for i, v in ipairs(list) do
        local r = strip.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, strip)
            r:SetSize(296, 26)
            r:SetPoint("TOPLEFT", strip, "TOPLEFT", 2, -2 - (i - 1) * 26)
            r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", r, "LEFT", 2, 0)
            r.text = r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT); r.text:SetPoint("LEFT", r, "LEFT", 30, 0)
            r.state = r:CreateTexture(nil, "ARTWORK"); r.state:SetSize(18, 18); r.state:SetPoint("RIGHT", r, "RIGHT", -4, 0)
            strip.rows[i] = r
        end
        itemIcon(r.icon, v.item, v.skill)
        local moving = (v.customer == me and got[v.item] or gave[v.item]) or 0
        local done = math.min(v.qty, v.progress + moving)
        r.text:SetText("x" .. v.qty .. "  " .. done .. "/" .. v.qty .. "   " .. UI.money(O().priceOf(v)))
        setIcon(r.state, done >= v.qty and "deal" or "waiting")
        r:Show()
    end
    for i = #list + 1, #strip.rows do strip.rows[i]:Hide() end
    strip:SetHeight(math.max(30, #list * 26 + 4))
    strip:Show()
end
function UI.tradeHidden() if strip then strip:Hide() end end
function UI.strip() return strip end

---------------------------------------------------------------------------
-- 「掃描行情」 next to the auction house (R-8.4; GF-UI-T: the icon has its name)
---------------------------------------------------------------------------

-- GF-006-E (owner, 0.16.23: 「沒看到拍賣場掃描」): the button always shows
-- while the auction house is open, where it can be seen and pressed:
--   right   outside the auction house window, top right (as before)
--   left    outside on the left, when the right side runs off the screen
--   inside  inside the window's top right, when neither side has room
--   screen  top middle of the screen, when no known window is shown (another
--           auction AddOn, a server's own window, or not built yet)
-- A few one-shot checks right after opening move it to the window once the
-- window is there (the game builds it when first needed); they stop when it
-- is placed or the auction house closes. Above the window (DIALOG), kept on
-- the screen.
UI.SCAN_RETRY = { 0.2, 0.6, 1.5, 3 } -- seconds after opening
UI.SCAN_SCREEN_Y = -120              -- from the top of the screen
UI.SCAN_GAP, UI.SCAN_Y = 4, -30
UI.SCAN_WHERE = { right = "拍賣場視窗外的右上角", left = "拍賣場視窗外的左上角",
    inside = "拍賣場視窗裡的右上角", screen = "螢幕上方中間" }

local scanButton
local placeGen = 0

local function numbers(...)
    for i = 1, select("#", ...) do if type((select(i, ...))) ~= "number" then return false end end
    return true
end
local function scaleOf(f) local s = ns.call(f.GetEffectiveScale, f); return type(s) == "number" and s > 0 and s or 1 end

local function hookWindow(frame)
    if frame.gfScanHooked or not frame.HookScript then return end
    frame.gfScanHooked = true
    frame:HookScript("OnShow", function() if P().ah.open then UI.placeScanButton() end end)
    frame:HookScript("OnHide", function()
        -- (Prices.hookWindows ends an opening seen only from the window.)
        if P().ah.open then UI.placeScanButton() end
    end)
end

-- Put the button in the best place now. Returns where (UI.SCAN_WHERE) and
-- whether the window's position was known.
function UI.placeScanButton()
    local b = scanButton
    if not b then return nil end
    local frame, name = P().auctionFrame()
    -- The name is measured even while hidden (it hides with the button).
    local labelW = b.label and (4 + (ns.measure(b.label) or 0)) or 0
    local span = (b.gfWidth or 32) + labelW
    local where, known = "screen", false
    b:ClearAllPoints()
    if frame then
        hookWindow(frame)
        local l, r = ns.call(frame.GetLeft, frame), ns.call(frame.GetRight, frame)
        local sw = ns.call(UIParent.GetWidth, UIParent)
        where = "right"
        if numbers(l, r, sw) then
            known = true
            local fs, us = scaleOf(frame), scaleOf(UIParent)
            local need = (span + UI.SCAN_GAP * 2) * us
            if r * fs + need > sw * us then where = (l * fs - need >= 0) and "left" or "inside" end
        end
        if where == "right" then b:SetPoint("TOPLEFT", frame, "TOPRIGHT", UI.SCAN_GAP, UI.SCAN_Y)
        elseif where == "left" then b:SetPoint("TOPRIGHT", frame, "TOPLEFT", -(UI.SCAN_GAP + labelW), UI.SCAN_Y)
        else b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(UI.SCAN_GAP * 2 + labelW), UI.SCAN_Y) end
    else
        b:SetPoint("TOP", UIParent, "TOP", -math.floor(labelW / 2), UI.SCAN_SCREEN_Y)
    end
    b.where, b.anchorName = where, name
    b:SetFrameStrata("DIALOG")
    if b.SetToplevel then b:SetToplevel(true) end
    if b.SetClampedToScreen then b:SetClampedToScreen(true) end
    if b.Raise then b:Raise() end
    return where, known
end

-- Where the button is now, for /gftk probe auction.
function UI.scanButtonInfo()
    local b = scanButton
    if not b then return { exists = false } end
    local info = { exists = true, shown = b:IsShown() and true or false, where = b.where, anchor = b.anchorName }
    local l, r, t, bo = ns.call(b.GetLeft, b), ns.call(b.GetRight, b), ns.call(b.GetTop, b), ns.call(b.GetBottom, b)
    local sw, sh = ns.call(UIParent.GetWidth, UIParent), ns.call(UIParent.GetHeight, UIParent)
    if numbers(l, r, t, bo, sw, sh) then
        local k = scaleOf(b) / scaleOf(UIParent)
        l, r, t, bo = l * k, r * k, t * k, bo * k
        info.rect = { l = math.floor(l), r = math.floor(r), t = math.floor(t), b = math.floor(bo), w = math.floor(sw), h = math.floor(sh) }
        info.onScreen = l >= 0 and bo >= 0 and r <= sw and t <= sh
    end
    return info
end

-- The open order form follows the auction house (its 「掃描行情」 next to 行情).
local function redrawForm()
    if popup and popup:IsShown() and draft then pcall(drawPopup, true) end
end

function UI.auctionShown()
    if not scanButton then
        scanButton = iconButton(UIParent, 32, "scan", UI.TEXT.scanName, function(_, mouse)
            if mouse == "RightButton" then P().stopNow() else P().scanNow() end
            UI.scanChanged()
        end, UI.TEXT.scanName)
        -- GF-UI-T: a hint in words (what it does, where the prices go).
        scanButton:SetScript("OnEnter", function(self) UI.hint(self, UI.HINT.scan, self.hintExtra) end)
        scanButton.ring = scanButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        scanButton.ring:SetPoint("CENTER")
    end
    local _, known = UI.placeScanButton()
    scanButton:Show()
    UI.scanChanged()
    redrawForm()
    placeGen = placeGen + 1
    local gen = placeGen
    local i = 0
    local function again()
        if gen ~= placeGen or not P().ah.open then return end
        local where, k = UI.placeScanButton()
        i = i + 1
        if (where ~= "screen" and k) or not UI.SCAN_RETRY[i + 1] then return end
        ns.after(UI.SCAN_RETRY[i + 1] - UI.SCAN_RETRY[i], again)
    end
    if not (scanButton.where ~= "screen" and known) then ns.after(UI.SCAN_RETRY[1], again) end
end
function UI.auctionHidden()
    placeGen = placeGen + 1
    if scanButton then scanButton:Hide() end
    redrawForm()
end

function UI.scanChanged()
    if not scanButton then return end
    local s = P().scanState()
    local last = P().db().scan.last
    if s.state == "running" then
        local pct = s.total and s.total > 0 and math.floor((s.done or 0) * 100 / s.total) or nil
        scanButton.ring:SetText(pct and (pct .. "%") or "...")
    elseif s.state == "done" then
        scanButton.ring:SetText(UI.tex("deal", 16))
    else
        scanButton.ring:SetText("")
    end
    local ago = last and last.at and math.floor((S().serverNow() - last.at) / 3600)
    scanButton.tip = UI.TEXT.scanName .. (ago and ("  " .. ago .. " 小時前") or "")
    scanButton.hintExtra = { ago and ("上次掃描：" .. ago .. " 小時前") or "還沒掃描過" }
    if s.state == "done" and not scanButton.gfDoneDrawn then
        scanButton.gfDoneDrawn = true
        redrawForm() -- GF-006-E: the new prices reach the open order form
    elseif s.state ~= "done" then
        scanButton.gfDoneDrawn = false
    end
end
function UI.scanButton() return scanButton end

---------------------------------------------------------------------------
-- Minimap number (R-6.8)
---------------------------------------------------------------------------

function UI.updateBadge(count)
    local b = ns.Framework.minimapButton
    if not b then return end
    if not b.ordersBadge then
        b.ordersBadge = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.ordersBadge:SetPoint("TOPRIGHT", b, "TOPRIGHT", 2, 2)
        b.ordersBadge:SetTextColor(1, 0.82, 0)
        -- GF-UI-B (GF-UI-A §2.12): a 1 px black outline, so it does not blur into the map.
        local fs = b.ordersBadge
        if fs.GetFont and fs.SetFont then
            local path, size = fs:GetFont()
            if path then pcall(fs.SetFont, fs, path, size, "OUTLINE") end
        end
    end
    local n = ns.guildState() ~= "guild" and 0 or count or O().attentionCount()
    b.ordersBadge:SetText(n > 0 and tostring(n) or "")
    UI.badgeCount = n
end

O().onChanged = function()
    ns.coalesce("orders-page", 1, function()
        UI.updateBadge()
        if ns.Framework.isModuleShown("orders") then UI.refresh() end
    end)
end

---------------------------------------------------------------------------
-- GF-035-E 跨公會委託 (contract cross-guild.md v0.2 §0 point 7: only added).
-- While the cross-guild switch is off none of this shows: no check box in
-- the order window, no filter bar, no outside rows, every row as before.
---------------------------------------------------------------------------

local function XG() return ns.CrossGuild end
local function xgOn() return O().xgOn() end

UI.BUTTON.xgwatch = { icon = "online", tip = "上線通知" }
UI.HINT.xgwatch = { "等他上線時通知我", "這張委託是別人轉述的，未經本人確認，不能接單。", "他本人上線送出後就可以接。" }
UI.TEXT.anyone = "不限定" -- GF-046-A
UI.TEXT.xgRelayed = "轉述，未經本人確認"
UI.TEXT.xgOutside = "（公會外）"
UI.TEXT.xgPending = "等他上線"
UI.HINT.anyone = { "不限定（跨公會）", "有裝工具箱的人都看得到這張委託，公會外的人也可以接。點一下改成不限定。",
    "跨公會打開時才能選；沒有公會時一定是不限定。" }
UI.TEXT.guildNone = "你沒有公會，只能選不限定"

-- My side on a row: on an order from outside I am its crafter by my cross-guild key.
function UI.rowMe(v)
    if v and v.xgAuthor then return O().xgMyKey() end
    return S().selfAuthor() or O().xgMe()
end

-- The other side's name on a cross-guild row (short name, coloured as its source).
function UI.fillXgWho(row, v, other)
    row.cls:Hide()
    local X = XG()
    row.who:SetText(X and X.short(other) or "?")
    local _, color = "", "muted"
    if X then _, color = X.label(other, v.xgBy) end
    ns.setTextColor(row.who, color or "muted")
end

-- The source tag above the name (X0's sourceTag): 轉述 rows say so in words.
function UI.fillXgTag(row, v)
    if not (v and v.xg and xgOn()) then
        if row.xgTag then row.xgTag:Hide(); row.who:ClearAllPoints(); row.who:SetPoint("LEFT", row, "LEFT", 176, 0) end
        return
    end
    local XGUI = ns.CrossGuildUI
    if not row.xgTag then
        if not XGUI then return end
        row.xgTag = XGUI.sourceTag(row, ns.FIELD_FONT)
        row.xgTag:SetPoint("TOPLEFT", row, "TOPLEFT", 176, -1)
        if row.xgTag.SetWidth then row.xgTag:SetWidth(108) end
        if row.xgTag.SetWordWrap then row.xgTag:SetWordWrap(false) end
        if row.xgTag.SetJustifyH then row.xgTag:SetJustifyH("LEFT") end
    end
    local customerSide = v.customer == (S().selfAuthor() or O().xgMe())
    local other = customerSide and (v.xgCrafterKey or nil) or v.xgAuthor
    if v.xgPending then
        row.xgTag.set(v.xgTo)
        row.xgTag:SetText(UI.TEXT.xgPending)
    elseif other then
        row.xgTag.set(other, v.xgBy)
        if v.xgRelayed then row.xgTag:SetText(UI.TEXT.xgRelayed) end
    else
        row.xgTag:SetText("不限定")
        ns.setTextColor(row.xgTag, "muted")
    end
    row.xgTag:Show()
    row.who:ClearAllPoints()
    row.who:SetPoint("LEFT", row, "LEFT", 176, -7)
end

-- The draft: 不限定 (contract §1 scope.O), a crafter outside the guild (X6:
-- Orders.openNew), his quoted fee.
function UI.xgDraft(d, opts)
    if not xgOn() then return end
    -- GF-042-A: a class service stayed in the guild. GF-044-A: an order to the
    -- whole guild may go to anyone (不限定) too; never to a named outsider.
    local service = ns.ClassServices and ns.ClassServices.isSkill(d.skill) or false
    local X = XG()
    d.scope = (opts.scope == "x" or opts.scope == "g") and opts.scope or X.defaultScope("O")
    if opts.xgTo and not service then
        d.xgTo, d.crafter, d.scope = opts.xgTo, opts.xgTo, "x"
        d.feeQuoted, d.feeMats = opts.fee, opts.feeMats and true or false
        d.price, d.priceEdited = nil, false
    end
    if ns.guildState() == "none" then d.scope = "x" end -- no guild: always 不限定 (D-030 補充)
end

-- GF-046-A (owner: 「放在 指定、公會單那邊多一個選項」; was a check box at the
-- bottom): 公會單 ("g") or 不限定 ("x"), nobody named. The order's fields are
-- as before: scope only while the cross-guild switch is on; without a guild
-- it is always 不限定 (D-030 補充).
function UI.chooseAll(scope)
    if not draft then return end
    if draft.scope ~= nil then
        if scope == "g" and ns.guildState() == "none" then return end
        draft.scope = scope
    end
    draft.crafter = "*"
    UI.applyFee(draft)
    UI.drawPopup()
end

-- GF-044-A: nobody shares the recipe (and no crafter outside was chosen): 指定工匠
-- is greyed out and opens nothing; the order is 公會單 (or 不限定, while the switch is on).
UI.TEXT.nobodyNamed = "還沒人登記會做這個，只能下公會單"
UI.TEXT.nobodyNamedX = "還沒人登記會做這個，只能選公會單或不限定"
function UI.drawNobody(d)
    if not (popup and popup.named) then return false end
    local none = #(d.crafters or {}) == 0 and not d.xgTo
    popup.named.nobody = none or nil
    if none then
        if popup.named.tex.SetDesaturated then popup.named.tex:SetDesaturated(true) end
        if popup.named.label then popup.named.label:SetAlpha(0.5) end
        popup.named.hintExtra = { d.scope ~= nil and UI.TEXT.nobodyNamedX or UI.TEXT.nobodyNamed }
    end
    return none
end

function UI.drawXg(d)
    if not popup or not popup.anyone then return end
    if d.xgTo and d.crafter ~= d.xgTo then d.xgTo = nil end -- another crafter was chosen
    -- GF-046-A: the third choice of 對象; a named member's order never leaves the guild.
    local c = popup.anyone
    if xgOn() and d.scope ~= nil then
        local any = d.crafter == "*" and d.scope == "x"
        UI.setSelected(popup.guild, d.crafter == "*" and not any)
        UI.setSelected(c, any)
        popup.guild.hintExtra = d.crafter == "*" and not any and { "目前選的是這個" } or nil
        c.hintExtra = any and { "目前選的是這個" } or nil
        if ns.guildState() == "none" then
            if popup.guild.label then popup.guild.label:SetAlpha(0.5) end
            popup.guild.hintExtra = { UI.TEXT.guildNone }
        end
        c:Show()
    else
        c:Hide()
    end
    if d.xgTo then
        local X = XG()
        setLabel(popup.named, "指定工匠：" .. (X and X.short(d.xgTo) or "?") .. UI.TEXT.xgOutside)
        popup.named.hintExtra = { "目前選的是：" .. (X and X.short(d.xgTo) or "?") .. UI.TEXT.xgOutside }
    end
    -- 不限定 comes after the name of 指定工匠, closer when that is long.
    local row = { popup.guild, popup.named, c }
    local x = UI.flow(popup, row, popup.controlX, popup.targetY, 28)
    if x - 28 > UI.POPUP_W - 16 then UI.flow(popup, row, popup.controlX, popup.targetY, 14) end
end

-- The page: X0's filter bar and channel hint at the bottom left.
function UI.refreshXg()
    if not panel then return end
    local XGUI = ns.CrossGuildUI
    if not (xgOn() and XGUI) then
        if UI.xgBar then UI.xgBar:Hide() end
        if UI.xgHint then UI.xgHint:SetText(""); UI.xgHint:Hide() end
        return
    end
    if not UI.xgBar then
        UI.xgBar = XGUI.filterBar(panel, 24, 0, function() UI.refresh() end)
        UI.xgBar:ClearAllPoints()
        UI.xgBar:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 24, 12)
        UI.xgHint = XGUI.channelHint(panel)
        UI.xgHint:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 24, 44)
    end
    UI.xgBar.refresh()
    UI.xgBar:Show()
    UI.xgHint.refresh()
    UI.xgHint:Show()
end
