-- SettingsUI (GF-064-A, D-038 ③④, design GF-062-A §3.8): 職工檔案 →
-- 「個人設定」, the second page of the personnel file. The owner (D-038):
-- 「個人要設定的資訊，是否都集中到個人頁面去? 其他頁面只要有提示到這邊設定就可」.
--
--   left   分享給公會   職責定位 / 龍火護符 / 團本意願 / 所在地區 / 參加評價 /
--                       感謝名單 (GF-067-A)
--          物資調度     自動集料 / 手動刊登 / 分享的餘料 (GF-067-A: were on 調貨所)
--          在其他頁設定的  one line of state + 「去設定」 each (read only)
--   right  通知         every 業務通知 switch (NotifyUI.buildSettings)
--          外觀         [自動][綠皮][爐石][中性]  (重新載入介面 when needed;
--                       GF-067-A: moved under 通知 so the left column fits)
--                       GF-070-A: 語言 [自動][中文][English] under it
--                       (settings.locale, every character; a reload changes it)
--
-- Nothing is stored here and no saved key is new, renamed or moved: every
-- switch calls the same setter its old place called (Profile.setShare,
-- Attune.setShare, RaidWish.setShare, Sync.setShareLocation,
-- Recommend.setOptOut, Themes.choose, Notify.setEnabled / setChat,
-- WorkerMatch.set; GF-067-A: GuildThanks.setOut, Supply.setAuto / setManual /
-- setShareAll). Each row says whether it is kept for this character only
-- or for every character on this computer (where it is saved today).
-- The old places keep one line of state and a 「個人設定」 button
-- (SettingsUI.hint); SettingsUI.open(section) opens this page with that part
-- lit, the way Notify.setFocus lights a row.

local _, ns = ...
local str = ns.str
-- GF-070-A: the toolkit's language (Locale.lua); the Chinese text is the key.
local L, Lf, N_ = ns.L, ns.Lf, ns.N_
local function english() return ns.Locale.isEnglish() end

local SU = {}
ns.SettingsUI = SU

SU.ID = "mysettings"
SU.TITLE = N_("個人設定")
SU.BUTTON = N_("個人設定")   -- the button every old place shows
SU.GO = N_("去設定")
SU.SCOPE = { char = N_("只有這隻角色"), account = N_("所有角色共用") }
SU.ON, SU.OFF = N_("開"), N_("關")

SU.LEFT_X, SU.LEFT_W = 24, 560
SU.RIGHT_X, SU.RIGHT_W = 620, 456
SU.ROW = 34
SU.DESC_X, SU.DESC_W = 150, 286   -- from the row's left
SU.SCOPE_W = 120                  -- right-aligned at the column's right
SU.NAME_W, SU.STATE_X, SU.STATE_W = 96, 100, 344
-- GF-070-A: English names are wider: these take the places above when the
-- page is built in English (Chinese keeps the ones above).
SU.EN = { DESC_X = 176, DESC_W = 262, NAME_W = 126, STATE_X = 130, STATE_W = 314, SUPPLY_PAIR_X = 140, SUPPLY_DESC_X = 290 }
-- GF-067-A: 物資調度 joins the left column and 外觀 moves under 通知 on the
-- right (the 21 notice switches need two columns of 11 rows at 36 px: 400 high).
SU.Y = { share = -40, supply = -290, other = -440, notify = -40, theme = -530 }
-- GF-070-A: in the 外觀 part: the theme buttons, 語言, then 重新載入介面.
SU.THEME_ROW, SU.LANG_ROW, SU.RELOAD_ROW, SU.THEME_H = -30, -64, -98, 130
SU.NOTIFY_BOX_Y = -100
SU.NOTIFY_ROOM = 400 -- the switches' height (two columns when they do not fit one)
SU.NOTIFY_NOTE = N_("通知開關所有角色共用；職工單配對的三項只記這隻角色")

SU.HEAD = { share = N_("分享給公會"), supply = N_("物資調度"), theme = N_("外觀"), other = N_("在其他頁設定的"), notify = N_("通知") }
SU.LANG_LABEL = N_("語言")
SU.RELOAD_BOTH = N_("配色和語言要重新載入介面才會全部換好")

---------------------------------------------------------------------------
-- 分享給公會: the plain switches (each the same setting as before)
---------------------------------------------------------------------------

local function R() return ns.Recommend end

SU.SHARE = {
    { key = "prof", name = N_("職責定位"), desc = N_("會友看得到主職責、可支援"), scope = "char",
        has = function() return ns.Profile ~= nil end,
        ready = function() return ns.Profile.own() ~= nil end,
        get = function() return ns.Profile.sharing() end,
        set = function(on) ns.Profile.setShare(on) end },
    { key = "amulet", name = N_("龍火護符"), desc = N_("名冊看得到你有或沒有"), scope = "char",
        has = function() return ns.Attune ~= nil end,
        get = function() return ns.Attune.sharing() end,
        set = function(on) ns.Attune.setShare(on) end },
    { key = "raid", name = N_("團本意願"), desc = N_("想去的團本與每週時段"), scope = "char",
        has = function() return ns.RaidWish ~= nil end,
        get = function() return ns.RaidWish.sharing() end,
        set = function(on) ns.RaidWish.setShare(on) end },
    -- D-019 / GF-042-A: one setting; 同步與診斷 and 我的服務 had a switch each.
    { key = "where", name = N_("所在地區"), desc = N_("在哪個地區（不含座標）"), scope = "account",
        has = function() return ns.Sync ~= nil and ns.Sync.setShareLocation ~= nil end,
        get = function() return ns.Sync.shareLocation() end,
        set = function(on) ns.Sync.setShareLocation(on) end },
    -- Saved as 不參加評價 (optOut), drawn the other way round: ticked = taking part.
    { key = "rec", name = N_("參加評價"), desc = N_("成交紀錄與推薦"), scope = "char",
        has = function() return R() ~= nil end,
        ready = function() return R().own() ~= nil end,
        get = function() return R().participating() end,
        set = function(on) R().setOptOut(not on) end },
    -- GF-067-A: was 「不要列出我」 on 公會銀行 → 感謝名單 (saved in my own share
    -- record, as before: GuildThanks.setOut). Out asks first, as it did there.
    { key = "thanks", name = N_("感謝名單"), desc = N_("捐款達到門檻時列出我"), scope = "char",
        has = function() return ns.GuildThanks ~= nil and ns.GuildThanks.setOut ~= nil end,
        when = function() return ns.guildState and ns.guildState() == "guild" end, -- only in a guild (drawn then)
        get = function() return not ns.GuildThanks.optedOut() end,
        set = function(on) SU.setThanks(on) end },
}
SU.SHARE_TIP = {
    prof = N_("打勾：公會看得到你的主職責與可支援。職責本身在「角色資料」設定。"),
    amulet = N_("打勾：公會名冊看得到你的龍火護符有或沒有（只在公會內）；取消就撤回。"),
    raid = N_("打勾：公會看得到你想去的團本與時段；取消就撤回（大家看到「沒分享」）。想去哪些、哪些時段在團本意願視窗填。"),
    where = N_("打勾：在線時會友看得到你在哪個地區（不含座標），也用在職業服務。這台電腦所有角色共用一個設定。"),
    rec = N_("不打勾＝不參加評價：不記成交紀錄、不能推薦別人，別人也不能推薦你；你給過的推薦一起收回。"),
    thanks = N_("打勾：捐款累積達到門檻時，公會的感謝名單列出你。取消前會先問一次；隨時可以再勾回來。"),
}

-- GF-067-A: 感謝名單 in or out (GuildThanks.setOut, the setter the old
-- 「不要列出我」 button called). Out asks first; back in does not. A refusal
-- (not in a guild yet, nothing changed) is said in the chat frame.
SU.THANKS_ASK = N_("不要把你列在感謝名單？會友的名單上也不會有你，隨時可以再勾回來。")
local function thanksSaid(r)
    local TH = ns.GuildThanks
    if r ~= "ok" and r ~= "same" and ns.say then ns.say((TH.RESULT and TH.RESULT[r]) or tostring(r)) end
    SU.refresh()
    if ns.GuildBankUI and ns.GuildBankUI.refreshView and ns.GuildThanksUI then pcall(ns.GuildBankUI.refreshView, ns.GuildThanksUI.KEY) end
    return r
end
function SU.setThanks(on)
    local TH = ns.GuildThanks
    if on then return thanksSaid(TH.setOut(false)) end
    if TH.optedOut() then SU.refresh(); return "same" end
    ns.Widgets.confirm(SU.THANKS_ASK, function() thanksSaid(TH.setOut(true)) end, function() SU.refresh() end)
    return "ask"
end

---------------------------------------------------------------------------
-- GF-067-A 物資調度: the switches that were at 調貨所's top right and on its
-- 集料項目 card. The same two cells (SupplyUI.cellPair) and setters; saved
-- where they always were (db.supply.auto / manual / shareAll: every
-- character on this computer).
---------------------------------------------------------------------------

local function SUP() return ns.SupplyUI end
local function supplyRedraw()
    local U = SUP()
    if U and U.drawCard and U.card and U.card("auto") then pcall(U.drawCard, "auto") end
    if U and U.refresh then pcall(U.refresh) end
end
SU.SUPPLY = {
    { key = "auto", name = N_("自動集料"),
        texts = function() return SUP().SWITCH_STATE end, widths = function() return { on = SUP().SWITCH_CELL_W, off = SUP().SWITCH_CELL_W } end,
        get = function() return ns.Supply.autoOn() end,
        set = function(on) ns.Supply.setAuto(on) end,
        desc = function(on) return SUP().switchLine("auto", on) end,
        tip = function() return SUP().SWITCH_TIP.auto end },
    { key = "manual", name = N_("手動刊登"),
        texts = function() return SUP().SWITCH_STATE end, widths = function() return { on = SUP().SWITCH_CELL_W, off = SUP().SWITCH_CELL_W } end,
        get = function() return ns.Supply.manualOn() end,
        set = function(on) ns.Supply.setManual(on) end,
        desc = function(on) return SUP().switchLine("manual", on) end,
        tip = function() return SUP().SWITCH_TIP.manual end },
    { key = "shareAll", name = N_("分享的餘料"),
        texts = function() return SUP().SHARE_STATE end, widths = function() return SUP().SHARE_CELL_W end,
        get = function() return ns.Supply.shareAllOn() end,
        set = function(on) ns.Supply.setShareAll(on) end,
        desc = function(on) return L(on and "行囊、材料袋、銀行、信箱" or "只算行囊和材料袋") end,
        tip = function() return SUP().SHARE_TIP end },
}
SU.SUPPLY_PAIR_X, SU.SUPPLY_DESC_X = 100, 250
function SU.supplyShown()
    local U = SUP()
    return ns.Supply ~= nil and ns.Supply.setAuto ~= nil and U ~= nil and U.cellPair ~= nil
end
-- The line the old places keep (SupplyUI's top right, the 集料項目 card).
function SU.supplyState()
    local U, S = SUP(), ns.Supply
    return string.format("%s：%s｜%s：%s", U.AUTO_TEXT, U.switchState(S.autoOn()), U.MANUAL_TEXT, U.switchState(S.manualOn()))
end
function SU.shareAllState()
    local U = SUP()
    return U.SHARE_TEXT .. "：" .. (ns.Supply.shareAllOn() and U.SHARE_STATE.on or U.SHARE_STATE.off)
end

---------------------------------------------------------------------------
-- 在其他頁設定的: one line of state each, and 「去設定」 (read only here)
---------------------------------------------------------------------------

local function onOff(b) return b and SU.ON or SU.OFF end

-- Opens a 臨時黑箱 view (BankUI); a page of its own when one exists by that id.
local function openBankView(view)
    local F = ns.Framework
    if F.get(view) then F.open(view); return true end
    F.open("bank")
    if ns.BankUI and ns.BankUI.setView then pcall(ns.BankUI.setView, view) end
    return true
end
SU.openBankView = openBankView

function SU.raidText()
    local RW = ns.RaidWish
    local m = RW.mine()
    if m.noGo then return L("我不去團本") end
    local n = #str(m.raids)
    if n == 0 and #(m.slots or {}) == 0 then return L("還沒填") end
    return Lf("想去 %d 個團本、每週 %d 段", n, #(m.slots or {}))
end

function SU.servicesText()
    local O, OU = ns.Orders, ns.OrdersUI
    local me = ns.Share and ns.Share.selfAuthor()
    local skills = OU.ownCraftSkills and OU.ownCraftSkills() or {}
    if #skills == 0 then return L("沒有可以接單的專業") end
    local sv = me and O.services(me) or { active = {} }
    local on = {}
    for _, skill in ipairs(skills) do
        if sv.active and sv.active[skill] == true then on[#on + 1] = ns.Data.skillName(nil, skill) or tostring(skill) end
    end
    if #on == 0 then return L("都不接單") end
    return Lf("接單：%s", table.concat(on, L("、")))
end

SU.BANK_STATE = { on = N_("分享中"), declined = N_("不同意分享"), ask = N_("還沒同意"), noscope = N_("還沒選範圍"), wait = N_("讀取中") }
function SU.bankShown()
    local St = ns.BankStock
    if not (St and St.myState) then return false end
    local ok, s = pcall(St.myState)
    return ok and s ~= "off"
end
function SU.bankText()
    local ok, s = pcall(ns.BankStock.myState)
    return L((ok and SU.BANK_STATE[s]) or "讀取中")
end

-- GF-067-A: the words 感謝名單 keeps on its own view (the switch is on this page).
function SU.thanksText()
    local ok, out = pcall(ns.GuildThanks.optedOut)
    return L((ok and out) and "不列出我" or "有列出我")
end

function SU.xgText() return L(onOff(ns.CrossGuild.isOn())) end

SU.OTHER = {
    { key = "raid", name = N_("團本意願"), scope = "char",
        has = function() return ns.RaidWish ~= nil and ns.RaidWishUI ~= nil end,
        text = function() return SU.raidText() end,
        go = function() ns.RaidWishUI.open("mine") end, -- int 0.16.73: GF-060-A3 的「我的設定」分頁
        tip = N_("想去的團本、我不去團本、每週時段：要對著公會的時段表填，留在團本意願視窗。") },
    { key = "services", name = N_("我的服務"), scope = "share",
        has = function() return ns.Orders ~= nil and ns.OrdersUI ~= nil and ns.OrdersUI.openServices ~= nil end,
        text = function() return SU.servicesText() end,
        go = function() ns.OrdersUI.openServices() end,
        tip = N_("每個專業接不接單、工錢、配方工錢，在「我的服務」視窗設定。") },
    -- GF-067-A: 調貨所 (自動集料, 手動刊登, 分享的餘料) and 感謝名單 are
    -- switches on this page now (物資調度, 分享給公會): no line here.
    { key = "bank", name = N_("保管公產"), scope = "char",
        has = function() return SU.bankShown() end,
        text = function() return SU.bankText() end,
        go = function() openBankView("setup") end,
        tip = N_("只有保管人有：我的公產範圍與同意分享，在臨時黑箱「保管人與分享設定」對著自己的格子設定。") },
    { key = "xg", name = N_("跨公會"), scope = "account",
        has = function() return ns.CrossGuild ~= nil and ns.CrossGuildUI ~= nil end,
        text = function() return SU.xgText() end,
        go = function() ns.CrossGuildUI.open() end,
        tip = N_("跨公會（測試中）的總開關、範圍與黑名單，在跨公會視窗設定。這台電腦所有角色共用。") },
}
ns.Themes.register(SU.OTHER) -- 臨時黑箱 in the neutral theme's words
ns.Themes.register(SU.BANK_STATE)
-- GF-070-A: the page's words in English (nothing in Chinese). Themes.refresh
-- rewrites its registered ones from L(original), so the two agree.
ns.Locale.register(SU, { "TITLE", "BUTTON", "GO" })
ns.Locale.register(SU.SCOPE); ns.Locale.register(SU.HEAD); ns.Locale.register(SU.SHARE_TIP)
ns.Locale.register(SU.SHARE, "name"); ns.Locale.register(SU.SHARE, "desc")
ns.Locale.register(SU.SUPPLY, "name"); ns.Locale.register(SU.OTHER, "name"); ns.Locale.register(SU.OTHER, "tip")

---------------------------------------------------------------------------
-- Building the page
---------------------------------------------------------------------------

local panel
local c = { share = {}, supply = {}, other = {}, sections = {} }
SU.controls = c

local function text(p, font, x, y, w, justify)
    local fs = ns.freeText(p:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT))
    fs:SetPoint("TOPLEFT", p, "TOPLEFT", x, y)
    if w and fs.SetWidth then fs:SetWidth(w) end
    if fs.SetJustifyH then fs:SetJustifyH(justify or "LEFT") end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

local function header(p, key, x, y)
    local h = p:CreateFontString(nil, "ARTWORK", ns.Theme.FONT.header)
    h:SetPoint("TOPLEFT", p, "TOPLEFT", x, y)
    h:SetText(L(SU.HEAD[key]))
    return h
end

local function tipOn(w, line)
    if not (w and w.SetScript) then return end
    w:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.Themes.tr(L(line)), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    w:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A section: its header and the soft fill that lights it (SU.open(section)).
local function section(p, key, x, y, w, h)
    local s = { key = key }
    s.fill = p:CreateTexture(nil, "BACKGROUND")
    s.fill:SetPoint("TOPLEFT", p, "TOPLEFT", x - 8, y + 6)
    s.fill:SetSize(w + 16, h)
    ns.Theme.color(s.fill, ns.Theme.C.selFill)
    s.fill:Hide()
    s.head = header(p, key, x, y)
    s.x, s.y, s.w, s.h = x, y, w, h
    c.sections[key] = s
    return s
end

local function buildShare(p)
    local X, Y = SU.LEFT_X, SU.Y.share
    section(p, "share", X, Y, SU.LEFT_W, 6 * SU.ROW + 6)
    local i = 0
    for _, d in ipairs(SU.SHARE) do
        if d.has() then
            i = i + 1
            local y = Y - 32 - (i - 1) * SU.ROW
            local row = { def = d }
            row.box = ns.checkBox(p, d.name, X, y, function(on)
                d.set(on)
                SU.refresh()
            end)
            row.box.key = d.key
            row.desc = text(p, ns.DISABLED_FONT, X + SU.DESC_X, y - 6, SU.DESC_W)
            row.desc:SetText(L(d.desc))
            row.scope = text(p, ns.DISABLED_FONT, X + SU.LEFT_W - SU.SCOPE_W, y - 6, SU.SCOPE_W, "RIGHT")
            row.scope:SetText(L(SU.SCOPE[d.scope]))
            ns.Locale.fit(row.desc, SU.DESC_W); ns.Locale.fit(row.scope, SU.SCOPE_W) -- GF-070-A (English only)
            tipOn(row.box, SU.SHARE_TIP[d.key])
            c.share[d.key] = row
            c.share[#c.share + 1] = row
        end
    end
end

local function buildTheme(p)
    local Th = ns.Themes
    local X, Y, W = SU.RIGHT_X, SU.Y.theme, SU.RIGHT_W -- GF-067-A: under 通知
    section(p, "theme", X, Y, W, SU.THEME_H)
    c.themeButtons = {}
    local x = X
    for _, ch in ipairs(Th.choices()) do
        local b = ns.OrdersUI.textButton(p, ch.label, function()
            Th.choose(ch.id)
            SU.refresh()
            if ns.Diag and ns.Diag.refresh then ns.Diag.refresh() end
        end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", x, Y + SU.THEME_ROW)
        b.themeId = ch.id
        tipOn(b, ns.Diag and ns.Diag.themeTip and ns.Diag.themeTip() or "")
        c.themeButtons[#c.themeButtons + 1] = b
        x = x + (b.gfWidth or b:GetWidth()) + 4
    end
    c.themeScope = text(p, ns.DISABLED_FONT, X + W - SU.SCOPE_W, Y - 36, SU.SCOPE_W, "RIGHT")
    c.themeScope:SetText(L(SU.SCOPE.char))
    ns.Locale.fit(c.themeScope, SU.SCOPE_W)
    SU.buildLanguage(p)
    -- 重新載入介面: when the colours or the language wait for a reload.
    c.reload = ns.OrdersUI.textButton(p, Th.RELOAD_LABEL, function()
        local reload = rawget(_G, "ReloadUI") or (rawget(_G, "C_UI") and C_UI.Reload)
        if type(reload) == "function" then reload() end
    end)
    c.reload:SetPoint("TOPLEFT", p, "TOPLEFT", X, Y + SU.RELOAD_ROW)
    c.reloadNote = text(p, ns.DISABLED_FONT, X + (c.reload.gfWidth or 140) + 10, Y + SU.RELOAD_ROW - 6, W - (c.reload.gfWidth or 140) - 20)
    c.reloadNote:SetText(L(Th.RELOAD_NOTE))
    c.reload:Hide(); c.reloadNote:Hide()
end

-- GF-070-A (D-040 補充 第 2 題): 語言 [自動][中文][English], kept for every
-- character on this computer (settings.locale); the change shows after
-- 重新載入介面 (the row above's button and a note, as the theme colours do).
function SU.buildLanguage(p)
    local Lo = ns.Locale
    local X, Y, W = SU.RIGHT_X, SU.Y.theme, SU.RIGHT_W
    c.langLabel = text(p, ns.FIELD_FONT, X, Y + SU.LANG_ROW - 6)
    c.langLabel:SetText(L(SU.LANG_LABEL))
    c.langButtons = {}
    local x = X + ns.labelWidth(L(SU.LANG_LABEL)) + 8
    for _, ch in ipairs(Lo.CHOICES) do
        local b = ns.OrdersUI.textButton(p, Lo.choiceLabel(ch), function()
            Lo.choose(ch)
            SU.refresh()
            if ns.Diag and ns.Diag.refresh then ns.Diag.refresh() end
        end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", x, Y + SU.LANG_ROW)
        b.locale = ch
        tipOn(b, SU.LANG_TIP)
        c.langButtons[#c.langButtons + 1] = b
        x = x + (b.gfWidth or b:GetWidth()) + 4
    end
    c.langScope = text(p, ns.DISABLED_FONT, X + W - SU.SCOPE_W, Y + SU.LANG_ROW - 6, SU.SCOPE_W, "RIGHT")
    c.langScope:SetText(L(SU.SCOPE.account))
    ns.Locale.fit(c.langScope, SU.SCOPE_W)
end
SU.LANG_TIP = N_("工具箱的文字語言。「自動」跟遊戲的語言：中文遊戲用中文，其他用英文。改了要重新載入介面。")

-- GF-067-A: 物資調度, one row each: the name, the two cells, what it does now, the scope.
local function buildSupply(p)
    if not SU.supplyShown() then return end
    local X, Y = SU.LEFT_X, SU.Y.supply
    section(p, "supply", X, Y, SU.LEFT_W, #SU.SUPPLY * SU.ROW + 38)
    -- All three are kept for every character: said once, on the header line.
    c.supplyScope = text(p, ns.DISABLED_FONT, X + SU.LEFT_W - SU.SCOPE_W, Y - 2, SU.SCOPE_W, "RIGHT")
    c.supplyScope:SetText(SU.SCOPE.account)
    local U = SUP()
    for i, d in ipairs(SU.SUPPLY) do
        local y = Y - 32 - (i - 1) * SU.ROW
        local row = { def = d }
        row.name = text(p, ns.FIELD_FONT, X, y - 6, SU.SUPPLY_PAIR_X - 4)
        row.name:SetText(L(d.name))
        ns.Locale.fit(row.name, SU.SUPPLY_PAIR_X - 4)
        row.pair = U.cellPair(p, d.texts(), d.widths(), d.tip(), function(on)
            d.set(on)
            supplyRedraw()
            SU.refresh()
        end)
        row.pair:SetPoint("TOPLEFT", p, "TOPLEFT", X + SU.SUPPLY_PAIR_X, y)
        row.pair.key = d.key
        row.desc = text(p, ns.DISABLED_FONT, X + SU.SUPPLY_DESC_X, y - 6, SU.LEFT_W - SU.SUPPLY_DESC_X)
        c.supply[d.key] = row
        c.supply[#c.supply + 1] = row
    end
end

local function buildOther(p)
    local X, Y = SU.LEFT_X, SU.Y.other
    section(p, "other", X, Y, SU.LEFT_W, (#SU.OTHER + 1) * SU.ROW + 6)
    for i, d in ipairs(SU.OTHER) do
        local y = Y - 32 - (i - 1) * SU.ROW
        local row = { def = d }
        row.name = text(p, ns.FIELD_FONT, X, y - 6, SU.NAME_W)
        row.state = text(p, ns.LABEL_FONT, X + SU.STATE_X, y - 6, SU.STATE_W)
        row.go = ns.OrdersUI.textButton(p, SU.GO, function()
            if ns.inCombat() then return end
            pcall(d.go)
        end)
        row.go:SetPoint("TOPLEFT", p, "TOPLEFT", X + SU.LEFT_W - (row.go.gfWidth or 76), y)
        row.go.key = d.key
        tipOn(row.go, d.tip)
        c.other[d.key] = row
        c.other[#c.other + 1] = row
    end
end

local function buildNotify(p)
    local NU = ns.NotifyUI
    local X, Y = SU.RIGHT_X, SU.Y.notify
    section(p, "notify", X, Y, SU.RIGHT_W, SU.NOTIFY_ROOM + 70)
    c.notifyNote = text(p, ns.DISABLED_FONT, X, Y - 30, SU.RIGHT_W)
    c.notifyNote:SetText(L(SU.NOTIFY_NOTE))
    ns.Locale.fit(c.notifyNote, SU.RIGHT_W)
    if NU and NU.buildSettings then
        c.notify, c.notifySync = NU.buildSettings(p, X, SU.NOTIFY_BOX_Y,
            { room = SU.NOTIFY_ROOM, colW = math.floor(SU.RIGHT_W / 2) })
    end
end

local function build(p)
    panel = p
    -- GF-070-A: the wider English places (SU.EN) before anything is placed.
    if english() then for k, v in pairs(SU.EN) do SU[k] = v end end
    buildShare(p)
    buildSupply(p)
    buildOther(p)
    buildNotify(p)
    buildTheme(p)
    p:HookScript("OnHide", function() SU.setFocus(nil) end)
end
SU.build = build

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

function SU.refresh()
    if not panel then return end
    -- GF-067-A: a row with when() (感謝名單: only in a guild) shows or not; the rows close up.
    local shownShare = 0
    for _, row in ipairs(c.share) do
        local d = row.def
        local okWhen, on = true, true
        if d.when then okWhen, on = pcall(d.when) end
        if okWhen and on then
            shownShare = shownShare + 1
            local y = SU.Y.share - 32 - (shownShare - 1) * SU.ROW
            row.box:ClearAllPoints(); row.box:SetPoint("TOPLEFT", panel, "TOPLEFT", SU.LEFT_X, y)
            row.desc:ClearAllPoints(); row.desc:SetPoint("TOPLEFT", panel, "TOPLEFT", SU.LEFT_X + SU.DESC_X, y - 6)
            row.scope:ClearAllPoints(); row.scope:SetPoint("TOPLEFT", panel, "TOPLEFT", SU.LEFT_X + SU.LEFT_W - SU.SCOPE_W, y - 6)
            local ready = d.ready == nil or d.ready()
            row.box.set(ready and d.get() or false)
            ns.Widgets.setEnabled(row.box, ready)
            row.box:Show(); row.box.label:Show(); row.desc:Show(); row.scope:Show()
        else
            row.box:Hide(); row.box.label:Hide(); row.desc:Hide(); row.scope:Hide()
        end
    end
    for _, row in ipairs(c.supply) do
        local on = row.def.get()
        row.pair.setOn(on)
        row.desc:SetText(row.def.desc(on))
    end
    local Th = ns.Themes
    local choice = Th.choice()
    for _, b in ipairs(c.themeButtons or {}) do ns.Theme.setSelected(b, b.themeId == choice) end
    -- GF-070-A: 語言 (the saved choice is the chosen one), and the one note for both.
    local Lo = ns.Locale
    local lang = Lo.setting()
    for _, b in ipairs(c.langButtons or {}) do ns.Theme.setSelected(b, b.locale == lang) end
    local waitLang = Lo.reloadNeeded()
    if Th.reloadNeeded or waitLang then
        local note = (Th.reloadNeeded and waitLang) and SU.RELOAD_BOTH or (waitLang and Lo.RELOAD_NOTE) or Th.RELOAD_NOTE
        c.reloadNote:SetText(L(note))
        ns.Locale.fit(c.reloadNote, ns.num((c.reloadNote:GetWidth())) or SU.RIGHT_W)
        c.reload:Show(); c.reloadNote:Show()
    else
        c.reload:Hide(); c.reloadNote:Hide()
    end
    -- 在其他頁設定的: the rows that apply to me, closed up.
    local X, Y, shown = SU.LEFT_X, SU.Y.other, 0
    for _, row in ipairs(c.other) do
        local d = row.def
        local okHas, has = pcall(d.has)
        if okHas and has then
            shown = shown + 1
            local y = Y - 32 - (shown - 1) * SU.ROW
            row.name:ClearAllPoints(); row.name:SetPoint("TOPLEFT", panel, "TOPLEFT", X, y - 6)
            row.state:ClearAllPoints(); row.state:SetPoint("TOPLEFT", panel, "TOPLEFT", X + SU.STATE_X, y - 6)
            row.go:ClearAllPoints(); row.go:SetPoint("TOPLEFT", panel, "TOPLEFT", X + SU.LEFT_W - (row.go.gfWidth or 76), y)
            row.name:SetText(ns.Themes.tr(L(d.name)))
            ns.Locale.fit(row.name, SU.NAME_W)
            local okT, t = pcall(d.text)
            row.state:SetText(okT and ns.Themes.tr(str(t)) or L("讀取失敗"))
            ns.Widgets.setEnabled(row.go, not ns.inCombat())
            row.name:Show(); row.state:Show(); row.go:Show()
        else
            row.name:Hide(); row.state:Hide(); row.go:Hide()
        end
    end
    if c.notifySync then c.notifySync() end
    SU.paintFocus()
end

---------------------------------------------------------------------------
-- Opening, and the lit part
---------------------------------------------------------------------------

SU.focus = nil
function SU.setFocus(key)
    SU.focus = key
    SU.paintFocus()
end
function SU.paintFocus()
    for k, s in pairs(c.sections) do
        if k == SU.focus then s.fill:Show() else s.fill:Hide() end
    end
end

-- Opens 職工檔案 → 個人設定, with one part lit ("share", "theme", "other",
-- "notify"; nil lights none).
function SU.open(key)
    local def = ns.Framework.open(SU.ID)
    SU.focus = key
    SU.refresh()
    return def
end

---------------------------------------------------------------------------
-- The line an old place keeps: 「<state>」 and 「個人設定」 (closes the
-- pop-up it sits in, then opens this page at that part).
--   SU.hint(parent, stateFn, key, popup) -> { text, button, refresh }
---------------------------------------------------------------------------

function SU.hint(parent, stateFn, key, popup)
    local h = {}
    h.text = ns.freeText(parent:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    if h.text.SetWordWrap then h.text:SetWordWrap(false) end
    h.button = ns.OrdersUI.textButton(parent, SU.BUTTON, function()
        if popup and popup.Hide then popup:Hide() end
        SU.open(key)
    end)
    h.button.tip = L("到職工檔案的「個人設定」改")
    h.button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(self.tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    h.button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function h.refresh()
        local ok, t = pcall(stateFn)
        h.text:SetText(ok and str(t) or "")
    end
    function h.show(on)
        if on then h.text:Show(); h.button:Show() else h.text:Hide(); h.button:Hide() end
    end
    h.refresh()
    return h
end

-- The state words an old place shows.
function SU.stateText(name, on) return name .. "：" .. onOff(on) end
SU.onOff = onOff

---------------------------------------------------------------------------
-- Redraw when one of the settings changes elsewhere
---------------------------------------------------------------------------

local function redraw()
    if panel and ns.Framework.isModuleShown(SU.ID) then SU.refresh() end
end
SU.redraw = redraw
if ns.Profile and ns.Profile.onChange then ns.Profile.onChange(redraw) end
if ns.Attune and ns.Attune.onChange then ns.Attune.onChange(redraw) end
if ns.Sync and ns.Sync.onChange then ns.Sync.onChange(redraw) end
if ns.Notify and ns.Notify.onChange then ns.Notify.onChange(redraw) end
if ns.RaidWish and ns.RaidWish.onChange then ns.RaidWish.onChange(redraw) end
if ns.Recommend and ns.Recommend.onChange then ns.Recommend.onChange(redraw) end

ns.Framework.register({
    id = SU.ID,
    title = N_("職工檔案"),
    entry = "profile",
    subTitle = SU.TITLE,
    order = 15,
    subOrder = 16,
    create = build,
    show = SU.refresh,
})
