-- SettingsUI (GF-064-A, D-038 ③④, design GF-062-A §3.8): 職工檔案 →
-- 「個人設定」, the second page of the personnel file. The owner (D-038):
-- 「個人要設定的資訊，是否都集中到個人頁面去? 其他頁面只要有提示到這邊設定就可」.
--
--   left   分享給公會   職責定位 / 龍火護符 / 團本意願 / 所在地區 / 參加評價
--          外觀         [自動][綠皮][爐石][中性]  (重新載入介面 when needed)
--          在其他頁設定的  one line of state + 「去設定」 each (read only)
--   right  通知         every 業務通知 switch (NotifyUI.buildSettings)
--
-- Nothing is stored here and no saved key is new, renamed or moved: every
-- switch calls the same setter its old place called (Profile.setShare,
-- Attune.setShare, RaidWish.setShare, Sync.setShareLocation,
-- Recommend.setOptOut, Themes.choose, Notify.setEnabled / setChat,
-- WorkerMatch.set). Each row says whether it is kept for this character only
-- or for every character on this computer (where it is saved today).
-- The old places keep one line of state and a 「個人設定」 button
-- (SettingsUI.hint); SettingsUI.open(section) opens this page with that part
-- lit, the way Notify.setFocus lights a row.

local _, ns = ...
local str = ns.str

local SU = {}
ns.SettingsUI = SU

SU.ID = "mysettings"
SU.TITLE = "個人設定"
SU.BUTTON = "個人設定"   -- the button every old place shows
SU.GO = "去設定"
SU.SCOPE = { char = "只有這隻角色", account = "所有角色共用" }
SU.ON, SU.OFF = "開", "關"

SU.LEFT_X, SU.LEFT_W = 24, 560
SU.RIGHT_X, SU.RIGHT_W = 620, 456
SU.ROW = 34
SU.DESC_X, SU.DESC_W = 150, 286   -- from the row's left
SU.SCOPE_W = 120                  -- right-aligned at the column's right
SU.NAME_W, SU.STATE_X, SU.STATE_W = 96, 100, 344
SU.Y = { share = -40, theme = -256, other = -366, notify = -40 }
SU.NOTIFY_BOX_Y = -100
SU.NOTIFY_ROOM = 556 -- the switches' height (two columns when they do not fit one)
SU.NOTIFY_NOTE = "通知開關所有角色共用；職工單配對的三項只記這隻角色"

SU.HEAD = { share = "分享給公會", theme = "外觀", other = "在其他頁設定的", notify = "通知" }

---------------------------------------------------------------------------
-- 分享給公會: the plain switches (each the same setting as before)
---------------------------------------------------------------------------

local function R() return ns.Recommend end

SU.SHARE = {
    { key = "prof", name = "職責定位", desc = "會友看得到主職責、可支援", scope = "char",
        has = function() return ns.Profile ~= nil end,
        ready = function() return ns.Profile.own() ~= nil end,
        get = function() return ns.Profile.sharing() end,
        set = function(on) ns.Profile.setShare(on) end },
    { key = "amulet", name = "龍火護符", desc = "名冊看得到你有或沒有", scope = "char",
        has = function() return ns.Attune ~= nil end,
        get = function() return ns.Attune.sharing() end,
        set = function(on) ns.Attune.setShare(on) end },
    { key = "raid", name = "團本意願", desc = "想去的團本與每週時段", scope = "char",
        has = function() return ns.RaidWish ~= nil end,
        get = function() return ns.RaidWish.sharing() end,
        set = function(on) ns.RaidWish.setShare(on) end },
    -- D-019 / GF-042-A: one setting; 同步與診斷 and 我的服務 had a switch each.
    { key = "where", name = "所在地區", desc = "在哪個地區（不含座標）", scope = "account",
        has = function() return ns.Sync ~= nil and ns.Sync.setShareLocation ~= nil end,
        get = function() return ns.Sync.shareLocation() end,
        set = function(on) ns.Sync.setShareLocation(on) end },
    -- Saved as 不參加評價 (optOut), drawn the other way round: ticked = taking part.
    { key = "rec", name = "參加評價", desc = "成交紀錄與推薦", scope = "char",
        has = function() return R() ~= nil end,
        ready = function() return R().own() ~= nil end,
        get = function() return R().participating() end,
        set = function(on) R().setOptOut(not on) end },
}
SU.SHARE_TIP = {
    prof = "打勾：公會看得到你的主職責與可支援。職責本身在「角色資料」設定。",
    amulet = "打勾：公會名冊看得到你的龍火護符有或沒有（只在公會內）；取消就撤回。",
    raid = "打勾：公會看得到你想去的團本與時段；取消就撤回（大家看到「沒分享」）。想去哪些、哪些時段在團本意願視窗填。",
    where = "打勾：在線時會友看得到你在哪個地區（不含座標），也用在職業服務。這台電腦所有角色共用一個設定。",
    rec = "不打勾＝不參加評價：不記成交紀錄、不能推薦別人，別人也不能推薦你；你給過的推薦一起收回。",
}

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
    if m.noGo then return "我不去團本" end
    local n = #str(m.raids)
    if n == 0 and #(m.slots or {}) == 0 then return "還沒填" end
    return string.format("想去 %d 個團本、每週 %d 段", n, #(m.slots or {}))
end

function SU.servicesText()
    local O, OU = ns.Orders, ns.OrdersUI
    local me = ns.Share and ns.Share.selfAuthor()
    local skills = OU.ownCraftSkills and OU.ownCraftSkills() or {}
    if #skills == 0 then return "沒有可以接單的專業" end
    local sv = me and O.services(me) or { active = {} }
    local on = {}
    for _, skill in ipairs(skills) do
        if sv.active and sv.active[skill] == true then on[#on + 1] = ns.Data.skillName(nil, skill) or tostring(skill) end
    end
    if #on == 0 then return "都不接單" end
    return "接單：" .. table.concat(on, "、")
end

function SU.supplyText()
    local S = ns.Supply
    return string.format("自動集料 %s｜手動刊登 %s｜餘料 %s", onOff(S.autoOn()), onOff(S.manualOn()),
        S.shareAllOn() and "全部" or "只算身上")
end

SU.BANK_STATE = { on = "分享中", declined = "不同意分享", ask = "還沒同意", noscope = "還沒選範圍", wait = "讀取中" }
function SU.bankShown()
    local St = ns.BankStock
    if not (St and St.myState) then return false end
    local ok, s = pcall(St.myState)
    return ok and s ~= "off"
end
function SU.bankText()
    local ok, s = pcall(ns.BankStock.myState)
    return (ok and SU.BANK_STATE[s]) or "讀取中"
end

function SU.thanksText()
    local ok, out = pcall(ns.GuildThanks.optedOut)
    return (ok and out) and "不列出我" or "有列出我"
end

function SU.xgText() return onOff(ns.CrossGuild.isOn()) end

SU.OTHER = {
    { key = "raid", name = "團本意願", scope = "char",
        has = function() return ns.RaidWish ~= nil and ns.RaidWishUI ~= nil end,
        text = function() return SU.raidText() end,
        go = function() ns.RaidWishUI.open("mine") end, -- int 0.16.73: GF-060-A3 的「我的設定」分頁
        tip = "想去的團本、我不去團本、每週時段：要對著公會的時段表填，留在團本意願視窗。" },
    { key = "services", name = "我的服務", scope = "share",
        has = function() return ns.Orders ~= nil and ns.OrdersUI ~= nil and ns.OrdersUI.openServices ~= nil end,
        text = function() return SU.servicesText() end,
        go = function() ns.OrdersUI.openServices() end,
        tip = "每個專業接不接單、工錢、配方工錢，在「我的服務」視窗設定。" },
    { key = "supply", name = "調貨所", scope = "account",
        has = function() return ns.Supply ~= nil and ns.Supply.autoOn ~= nil end,
        text = function() return SU.supplyText() end,
        go = function() ns.Framework.open("supply") end,
        tip = "自動集料、手動刊登、分享的餘料：在調貨所右上與集料項目設定。這台電腦所有角色共用。" },
    { key = "bank", name = "保管公產", scope = "char",
        has = function() return SU.bankShown() end,
        text = function() return SU.bankText() end,
        go = function() openBankView("setup") end,
        tip = "只有保管人有：我的公產範圍與同意分享，在臨時黑箱「保管人與分享設定」對著自己的格子設定。" },
    { key = "thanks", name = "感謝名單", scope = "char",
        has = function() return ns.GuildThanks ~= nil and ns.GuildThanks.optedOut ~= nil and ns.guildState and ns.guildState() == "guild" end,
        text = function() return SU.thanksText() end,
        go = function() -- int 0.16.73: GF-063-A 的公會銀行頁「感謝名單」分頁
            local G = ns.GuildBankUI
            if G and G.openView and ns.Framework.get("guildbank") and G.openView("guildthanks") then return end
            openBankView("guildbank")
        end,
        tip = "要不要把你列在感謝名單上，在公會銀行的感謝名單設定。" },
    { key = "xg", name = "跨公會", scope = "account",
        has = function() return ns.CrossGuild ~= nil and ns.CrossGuildUI ~= nil end,
        text = function() return SU.xgText() end,
        go = function() ns.CrossGuildUI.open() end,
        tip = "跨公會（測試中）的總開關、範圍與黑名單，在跨公會視窗設定。這台電腦所有角色共用。" },
}
ns.Themes.register(SU.OTHER) -- 臨時黑箱 in the neutral theme's words
ns.Themes.register(SU.BANK_STATE)

---------------------------------------------------------------------------
-- Building the page
---------------------------------------------------------------------------

local panel
local c = { share = {}, other = {}, sections = {} }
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
    h:SetText(SU.HEAD[key])
    return h
end

local function tipOn(w, line)
    if not (w and w.SetScript) then return end
    w:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.Themes.tr(line), 1, 1, 1, true)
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
            row.desc:SetText(d.desc)
            row.scope = text(p, ns.DISABLED_FONT, X + SU.LEFT_W - SU.SCOPE_W, y - 6, SU.SCOPE_W, "RIGHT")
            row.scope:SetText(SU.SCOPE[d.scope])
            tipOn(row.box, SU.SHARE_TIP[d.key])
            c.share[d.key] = row
            c.share[#c.share + 1] = row
        end
    end
end

local function buildTheme(p)
    local Th = ns.Themes
    local X, Y = SU.LEFT_X, SU.Y.theme
    section(p, "theme", X, Y, SU.LEFT_W, 96)
    c.themeButtons = {}
    local x = X
    for _, ch in ipairs(Th.choices()) do
        local b = ns.OrdersUI.textButton(p, ch.label, function()
            Th.choose(ch.id)
            SU.refresh()
            if ns.Diag and ns.Diag.refresh then ns.Diag.refresh() end
        end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", x, Y - 30)
        b.themeId = ch.id
        tipOn(b, ns.Diag and ns.Diag.themeTip and ns.Diag.themeTip() or "")
        c.themeButtons[#c.themeButtons + 1] = b
        x = x + (b.gfWidth or b:GetWidth()) + 4
    end
    c.themeScope = text(p, ns.DISABLED_FONT, X + SU.LEFT_W - SU.SCOPE_W, Y - 36, SU.SCOPE_W, "RIGHT")
    c.themeScope:SetText(SU.SCOPE.char)
    c.reload = ns.OrdersUI.textButton(p, Th.RELOAD_LABEL, function()
        local reload = rawget(_G, "ReloadUI") or (rawget(_G, "C_UI") and C_UI.Reload)
        if type(reload) == "function" then reload() end
    end)
    c.reload:SetPoint("TOPLEFT", p, "TOPLEFT", X, Y - 64)
    c.reloadNote = text(p, ns.DISABLED_FONT, X + (c.reload.gfWidth or 140) + 10, Y - 70, SU.LEFT_W - 160)
    c.reloadNote:SetText(Th.RELOAD_NOTE)
    c.reload:Hide(); c.reloadNote:Hide()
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
    c.notifyNote:SetText(SU.NOTIFY_NOTE)
    if NU and NU.buildSettings then
        c.notify, c.notifySync = NU.buildSettings(p, X, SU.NOTIFY_BOX_Y,
            { room = SU.NOTIFY_ROOM, colW = math.floor(SU.RIGHT_W / 2) })
    end
end

local function build(p)
    panel = p
    buildShare(p)
    buildTheme(p)
    buildOther(p)
    buildNotify(p)
    p:HookScript("OnHide", function() SU.setFocus(nil) end)
end
SU.build = build

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

function SU.refresh()
    if not panel then return end
    for _, row in ipairs(c.share) do
        local d = row.def
        local ready = d.ready == nil or d.ready()
        row.box.set(ready and d.get() or false)
        ns.Widgets.setEnabled(row.box, ready)
    end
    local Th = ns.Themes
    local choice = Th.choice()
    for _, b in ipairs(c.themeButtons or {}) do ns.Theme.setSelected(b, b.themeId == choice) end
    if Th.reloadNeeded then c.reload:Show(); c.reloadNote:Show() else c.reload:Hide(); c.reloadNote:Hide() end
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
            row.name:SetText(ns.Themes.tr(d.name))
            local okT, t = pcall(d.text)
            row.state:SetText(okT and ns.Themes.tr(str(t)) or "讀取失敗")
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
    h.button.tip = "到職工檔案的「個人設定」改"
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
    title = "職工檔案",
    entry = "profile",
    subTitle = SU.TITLE,
    order = 15,
    subOrder = 16,
    create = build,
    show = SU.refresh,
})
