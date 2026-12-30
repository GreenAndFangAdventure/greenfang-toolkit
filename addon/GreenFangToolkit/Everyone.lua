-- GF-039-A (D-031 A, D-032 point 14): 職工名冊「所有人」.
--
-- A page next to 在籍職工 under 職工名冊, there only while 跨公會（測試中）
-- is on. It lists people with the toolkit who opened their own card
-- (「讓別人在『所有人』看到我」, off by default, per character): only the
-- fields they chose — class, level, professions (and which they take orders
-- for: the craftsman's ad), and a short 「想找什麼」. Never a position, never
-- the other characters of the account.
--
-- Transport: GFTKX kind "E", a snapshot of one item (the card), stored in
-- db.xg.ev (never uploaded: GF Sync does not read db.xg). Same-guild people
-- are kept too (tagged 同公會). Not relayed (the core relays only O and B;
-- a card is withdrawn by its owner and must not outlive that).
-- The recipes are not sent again: the row's 配方 opens 工匠配方 on that
-- person (the B / G data the recipe page already has).
--
-- Off (the switch): the page is not there, nothing is registered as shown,
-- nothing is stored, the roster is exactly 0.16.55's.

local _, ns = ...
local str = ns.str

local EV = {}
ns.Everyone = EV

EV.KIND = "E"
EV.PAGE = "everyone"
EV.TITLE = "所有人"
EV.STORE = "ev"
EV.KEEP = 7 * 86400          -- a card not heard again goes after this (like who, contract §10.4)
EV.MAX_AUTHORS = 500         -- cards kept (like who)
EV.MIN_INTERVAL = 1800       -- heartbeat with few people
EV.TARGET_RATE = 0.2         -- the whole channel's E, messages a second
EV.PEOPLE_WINDOW = 1800
EV.TEXT_MAX = 40             -- 「想找什麼」 (contract §10.3)
EV.PROF_MAX = 6
EV.LEVEL_MAX = 100
EV.ONLINE_TEXT = "在線"

-- The fields a card may carry, in the order they are sent.
EV.FIELDS = { "c", "l", "p", "s" }
EV.FIELD_TEXT = { c = "職業", l = "等級", p = "專業（含接單中）", s = "想找什麼" }

EV.CLASS_NAME = {
    WARRIOR = "戰士", PALADIN = "聖騎士", HUNTER = "獵人", ROGUE = "盜賊", PRIEST = "牧師",
    SHAMAN = "薩滿", MAGE = "法師", WARLOCK = "術士", DRUID = "德魯伊", DEATHKNIGHT = "死亡騎士",
    MONK = "武僧", DEMONHUNTER = "惡魔獵人", EVOKER = "喚能師",
}

local function XG() return ns.CrossGuild end
local function b36(n) return ns.Share.b36(n) end

EV.version = 0
local function bump() EV.version = EV.version + 1 end

-- On: the switch is on (the page and everything here exist only then).
function EV.enabled()
    local X = XG()
    return X ~= nil and X.isOn() == true
end

---------------------------------------------------------------------------
-- My card (settings): db.xg.cfg.ev[<GUID>] = { on, f = { c, l, p, s }, s, wd }
-- Per character: another character of the account is never shown with it.
---------------------------------------------------------------------------

local function myGuid() return ns.selfGUID() end

function EV.settings(create)
    local X = XG()
    if not X then return nil end
    local x = X.store(create)
    if not x then return nil end
    local guid = myGuid()
    if not guid then return nil end
    if type(x.cfg.ev) ~= "table" then
        if not create then return nil end
        x.cfg.ev = {}
    end
    local s = x.cfg.ev[guid]
    if type(s) ~= "table" then
        if not create then return nil end
        s = { on = false, f = { c = true, l = true, p = true, s = true }, s = "" }
        x.cfg.ev[guid] = s
    end
    if type(s.f) ~= "table" then s.f = { c = true, l = true, p = true, s = true } end
    return s
end

-- { on, f = { c, l, p, s }, s } as shown (defaults when never set).
function EV.mine()
    local s = EV.enabled() and EV.settings(false) or nil
    local f = s and s.f or {}
    local function pick(k) if f[k] == nil then return true end return f[k] == true end
    return { on = s ~= nil and s.on == true, f = { c = pick("c"), l = pick("l"), p = pick("p"), s = pick("s") },
        s = s and str(s.s) or "" }
end

-- My professions: { { skill, rank, active } } (primary and secondary, at most PROF_MAX).
function EV.myProfessions()
    local out = {}
    local list = ns.Data and ns.Data.ownProfessionsDetailed and (ns.Data.ownProfessionsDetailed()) or {}
    local O = ns.Orders
    local guid = myGuid()
    local seen = {}
    for _, p in ipairs(list or {}) do
        local skill = ns.num(p.skillLineID)
        if skill and not seen[skill] and #out < EV.PROF_MAX then
            seen[skill] = true
            local active = false
            if O and O.isActive then
                local okCall, a = pcall(O.isActive, guid, skill)
                active = okCall and a == true
            end
            out[#out + 1] = { skill = skill, rank = ns.num(p.rank), active = active }
        end
    end
    return out
end

local function profText(list)
    local t = {}
    for _, p in ipairs(list) do
        t[#t + 1] = string.format("%d:%d:%d", p.skill, math.max(0, math.min(9999, p.rank or 0)), p.active and 1 or 0)
    end
    return table.concat(t, ".")
end

-- The card as the fields it carries: { c, l, p, s } (strings, "" = not shown).
function EV.myCard()
    local m = EV.mine()
    local card = { c = "", l = "", p = "", s = "" }
    if m.f.c then
        local p = ns.Data.player()
        card.c = str(p.classToken):upper():match("^[A-Z]+$") or ""
    end
    if m.f.l then
        local lv = ns.num((ns.call(UnitLevel, "player")))
        card.l = lv and lv >= 1 and lv <= EV.LEVEL_MAX and tostring(math.floor(lv)) or ""
    end
    if m.f.p then card.p = profText(EV.myProfessions()) end
    if m.f.s and m.s ~= "" then
        -- Saved only after noteCheck; checked again (the filter may have grown).
        local okText = XG().noteCheck(m.s)
        if okText then card.s = m.s end
    end
    return card
end

-- My item string, or nil when my card is off.
function EV.myItem()
    if not EV.enabled() then return nil end
    local m = EV.mine()
    if not m.on then return nil end
    local X = XG()
    local c = EV.myCard()
    local t = {}
    for _, k in ipairs(EV.FIELDS) do t[#t + 1] = X.esc(c[k]) end
    return table.concat(t, ";")
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

-- One card from outside: { c, l, prof = { { skill, rank, active } }, s }, or nil (drop).
function EV.decodeItem(s)
    local X = XG()
    local parts = X.split(str(s), ";")
    local c = X.unesc(parts[1] or "")
    local l = X.unesc(parts[2] or "")
    local p = X.unesc(parts[3] or "")
    local text = X.unesc(parts[4] or "")
    local rec = { c = "", prof = {}, s = "" }
    if c ~= "" then
        if #c > 16 or not c:match("^[A-Z]+$") then return nil end
        rec.c = c
    end
    if l ~= "" then
        local n = tonumber(l)
        if not n or n ~= math.floor(n) or n < 1 or n > EV.LEVEL_MAX then return nil end
        rec.l = n
    end
    if p ~= "" then
        local n = 0
        for e in p:gmatch("[^%.]+") do
            n = n + 1
            if n > EV.PROF_MAX then return nil end
            local sk, rk, a = e:match("^(%d+):(%d+):([01])$")
            if not sk or tonumber(sk) > 99999 or tonumber(rk) > 9999 then return nil end
            rec.prof[#rec.prof + 1] = { skill = tonumber(sk), rank = tonumber(rk), active = a == "1" }
        end
    end
    if text ~= "" then
        if text:find("[%z\1-\31|]") then return nil end
        local chars = 0
        for _ in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars = chars + 1 end
        if chars > EV.TEXT_MAX then return nil end
        if not X.note(text) then return nil end -- blocked: the whole card is not shown (contract §10.3)
        rec.s = text
    end
    return rec
end

local function store(create)
    local X = XG()
    local x = X and X.store(create)
    if not x then return nil end
    if type(x[EV.STORE]) ~= "table" then
        if not create then return nil end
        x[EV.STORE] = {}
    end
    return x[EV.STORE]
end

-- Cards past EV.KEEP go; at most EV.MAX_AUTHORS (the least recently heard go).
function EV.prune()
    local st = store(false)
    local byA = st and st[EV.KIND]
    if type(byA) ~= "table" then return 0 end
    local now = ns.now()
    local list = {}
    for a, e in pairs(byA) do
        if type(e) ~= "table" or now - (e.at or 0) > EV.KEEP then
            byA[a] = nil
        else
            list[#list + 1] = { a = a, at = e.at or 0 }
        end
    end
    local gone = 0
    if #list > EV.MAX_AUTHORS then
        table.sort(list, function(p, q) return p.at < q.at end)
        for i = 1, #list - EV.MAX_AUTHORS do byA[list[i].a] = nil; gone = gone + 1 end
    end
    return gone
end

-- Who is on the channel: heard within PEOPLE_WINDOW, and me.
function EV.people()
    local x = XG() and XG().store(false)
    local n, now = 1, ns.now()
    for _, w in pairs((x and x.who) or {}) do
        if type(w) == "table" and now - (w.at or 0) < EV.PEOPLE_WINDOW then n = n + 1 end
    end
    return n
end
-- Seconds between my E heartbeats: everyone's E together at most TARGET_RATE a second.
function EV.interval()
    return math.max(EV.MIN_INTERVAL, math.ceil(EV.people() / EV.TARGET_RATE))
end

function EV.redraw()
    bump()
    if ns.Framework and ns.Framework.isModuleShown(EV.PAGE) then
        ns.coalesce("everyone-page", 1, function()
            if ns.Framework.isModuleShown(EV.PAGE) then EV.refresh() end
        end)
    end
end

---------------------------------------------------------------------------
-- Changing my card
---------------------------------------------------------------------------

-- An empty E (the withdrawal), sent now or as soon as the channel is up.
local function withdraw()
    local s = EV.settings(true)
    if not s then return false end
    local X = XG()
    if X.active() and EV.chState == "ok" then
        s.wd = nil
        -- Its own dedupe key: the core's "snap:E" pass on connecting would drop it.
        return X.send(EV.KIND, { b36(ns.Share.serverNow()), "" }, { dedupe = "wd:" .. EV.KIND })
    end
    s.wd = ns.now()
    return true
end
EV.withdraw = withdraw

-- Save my card. opts = { on, f = { c, l, p, s }, s = text }. Returns true, or
-- false and the reason (the text was blocked).
function EV.save(opts)
    if not EV.enabled() then return false, "off" end
    opts = opts or {}
    local text = ns.cleanText(str(opts.s), 400)
    if text ~= "" then
        local okText, why = XG().noteCheck(text)
        if not okText then return false, why or "blocked" end
        text = okText
    end
    local s = EV.settings(true)
    local wasOn = s.on == true
    s.on = opts.on == true
    for _, k in ipairs(EV.FIELDS) do
        if opts.f and opts.f[k] ~= nil then s.f[k] = opts.f[k] == true end
    end
    s.s = text
    if s.on then
        s.wd = nil
        XG().changed(EV.KIND)
    elseif wasOn or s.wd then
        withdraw()
    end
    EV.redraw()
    return true
end

---------------------------------------------------------------------------
-- Reading (the page)
---------------------------------------------------------------------------

function EV.className(token)
    token = str(token)
    if token == "" then return "" end
    if type(LOCALIZED_CLASS_NAMES_MALE) == "table" and type(LOCALIZED_CLASS_NAMES_MALE[token]) == "string" then
        return LOCALIZED_CLASS_NAMES_MALE[token]
    end
    return EV.CLASS_NAME[token] or token
end

function EV.skillName(skill)
    return (ns.Data and ns.Data.skillName(nil, skill)) or ("專業 " .. tostring(skill))
end

-- 「鍛造 300（接單中）、烹飪 150」
function EV.profText(prof)
    local t = {}
    for _, p in ipairs(prof or {}) do
        local s = EV.skillName(p.skill)
        if p.rank and p.rank > 0 then s = s .. " " .. p.rank end
        if p.active then s = s .. "（接單中）" end
        t[#t + 1] = s
    end
    return table.concat(t, "、")
end

function EV.agoText(t)
    if ns.XgRecipes and ns.XgRecipes.agoText then return ns.XgRecipes.agoText(t) end
    if type(t) ~= "number" then return "時間不明" end
    local d = ns.now() - t
    if d < 60 then return "剛剛" end
    if d < 3600 then return math.floor(d / 60) .. " 分鐘前" end
    if d < 86400 then return math.floor(d / 3600) .. " 小時前" end
    return math.floor(d / 86400) .. " 天前"
end

-- My own card as a row (shown first while it is on).
function EV.myRow()
    local m = EV.mine()
    if not m.on then return nil end
    local c = EV.myCard()
    local rec = EV.decodeItem(EV.myItem() or "") or { c = c.c, prof = {}, s = "" }
    local p = ns.Data.player()
    return { author = XG().myKey(), short = ns.shortName(p.name), rec = rec, me = true,
        label = "我自己", color = "good", sender = p.name }
end

-- The rows: { author, short, rec, at, online, label, color, ident, sender, me }.
-- Filtered (同公會／其他公會／沒有公會／黑名單) and searched (name, class,
-- profession, 想找什麼). Me first, then online, then the most recently heard.
function EV.rows(query)
    local out = {}
    if not EV.enabled() then return out end
    EV.prune()
    local X = XG()
    local q = ns.keyName(str(query))
    local x = X.store(false)
    local function matches(r)
        if q == "" then return true end
        local hay = table.concat({ r.short or "", EV.className(r.rec.c), EV.profText(r.rec.prof), r.rec.s or "" }, " ")
        return ns.keyName(hay):find(q, 1, true) ~= nil
    end
    local mine = EV.myRow()
    if mine and matches(mine) then out[1] = mine end
    for _, it in ipairs(X.items(EV.KIND, { filter = true })) do
        if type(it.rec) == "table" and not X.isMe(it.author) then
            local w = x and x.who[it.author]
            local r = { author = it.author, short = it.short, rec = it.rec, at = it.at,
                online = X.online(it.author), label = it.label, color = it.color, ident = it.ident,
                sender = w and w.n or nil }
            if matches(r) then out[#out + 1] = r end
        end
    end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me == true end
        if (a.online == true) ~= (b.online == true) then return a.online == true end
        if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
        return tostring(a.author) < tostring(b.author)
    end)
    return out
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

function EV.whisper(r)
    local name = r and (r.sender or r.short)
    if not name or name == "" or r.me then return false end
    return ns.GuildAdmin.whisper({ name = name })
end

-- The first profession on the card (the one taking orders first).
function EV.firstSkill(r)
    local first
    for _, p in ipairs((r and r.rec and r.rec.prof) or {}) do
        if p.active then return p.skill end
        first = first or p.skill
    end
    return first
end

-- 工匠配方 can show this person: a profession on the card, and the recipe
-- page open to this character (it is closed without a guild, contract §15.7).
function EV.canOpenRecipes(r)
    if not (r and EV.firstSkill(r)) then return false end
    if ns.noGuildClosed and ns.noGuildClosed("recipes") then return false end
    return ns.Recipes ~= nil and ns.Recipes.show ~= nil
end

-- 配方: open 工匠配方 on this person (no recipe data sent again).
-- Same guild: the member (Recipes.show by GUID). Outside: the page searched
-- by the name, scope not 只看公會, and his whole list asked for (G).
function EV.openRecipes(r, skill)
    if not EV.canOpenRecipes(r) then return false end
    skill = skill or EV.firstSkill(r)
    local R = ns.Recipes
    local X = XG()
    if r.me then R.show(ns.selfGUID(), skill); return true end
    local m = X.sameGuild(r.author) and ns.Comm.memberFor(r.author) or nil
    if m and m.guid then R.show(m.guid, skill); return true end
    local XR = ns.XgRecipes
    if XR and XR.scope and XR.scope() == "g" then XR.setScope("a") end
    R.show(nil, skill)
    if R.searchBox and R.searchBox.SetText then R.searchBox:SetText(str(r.short)) end
    R.state.query = str(r.short)
    R.refresh()
    if XR and XR.open then pcall(XR.open, r.author, skill) end
    return true
end

function EV.canBlack(r)
    if not r or r.me then return false end
    local X = XG()
    return not X.sameGuild(r.author) and not X.isMe(r.author)
end

---------------------------------------------------------------------------
-- Registration (the switch's events)
---------------------------------------------------------------------------

local function onData() EV.prune(); EV.redraw() end

-- The page comes and goes with the switch: rebuild the navigation when the
-- window is open (not on 所有人 any more: back to 在籍職工).
function EV.refreshNav()
    local F = ns.Framework
    if not (F and F.isShown and F.isShown()) then return end
    local cur = F.current()
    F.select(cur) -- 0.16.57: the page stays (off, it shows how to turn the switch on)
end

function EV.register()
    local X = XG()
    if not X or EV.registered then return false end
    EV.registered = true
    local def = {
        snapshot = function()
            local item = EV.myItem()
            return item and { item } or {}
        end,
        parse = function(s)
            local rec = EV.decodeItem(s)
            if not rec then return nil end
            return "1", rec, ns.now() + EV.KEEP
        end,
        onData = onData,
        cap = 1, keepSameGuild = true, store = EV.STORE, maxAuthors = EV.MAX_AUTHORS, keep = EV.KEEP,
    }
    setmetatable(def, { __index = function(_, k) if k == "interval" then return EV.interval() end end })
    X.register(EV.KIND, def)
    X.on("state", function(st)
        EV.chState = st
        if st == "ok" then
            local s = EV.settings(false)
            if s and s.wd and not s.on then withdraw() end
        end
        if ns.Framework.isModuleShown(EV.PAGE) then EV.redraw() end
    end)
    X.on("cfg", function(k)
        if k == "on" then
            if not X.isOn() then
                local x = X.store(false)
                if x then x[EV.STORE] = nil end
            end
            bump()
            pcall(EV.refreshNav)
        elseif k == "filter" then
            EV.redraw()
        end
    end)
    X.on("hello", function() EV.redraw() end)
    return true
end
EV.register()

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

EV.TOOLBAR_Y, EV.FILTER_Y, EV.HEADER_Y, EV.HEADER_H, EV.LIST_TOP, EV.LIST_BOTTOM = -36, -72, -108, 28, -138, 110
EV.ROW_H = 36
EV.ROW_WIDTH = 1040
EV.COLUMNS = {
    { key = "name", name = "名字", x = 0, w = 170 },
    { key = "class", name = "職業", x = 170, w = 90 },
    { key = "level", name = "等級", x = 260, w = 50 },
    { key = "prof", name = "專業", x = 310, w = 260 },
    { key = "seek", name = "想找什麼", x = 570, w = 220 },
    { key = "source", name = "來源", x = 790, w = 170 },
    { key = "heard", name = "聽到", x = 960, w = 80 },
}
EV.EMPTY_TEXT = "還沒有人。別人也要自己打開「我的名片」才會出現。"
-- 0.16.57 (owner 2026-12-11「加提示」): off, the page is still there with this
-- sentence and 打開跨公會 (before, the tab only came with the switch).
EV.OFF_TEXT = "這一頁列出有裝工具箱、自己公開名片的人。要先打開跨公會（測試中）才看得到。"

local panel, scroll, content, searchBox
local rowFrames = {}
local shown = {}
EV.selected = nil

function EV.shownRows() return shown end
function EV.rowFrames() return rowFrames end
function EV.panel() return panel end

local function cellText(parent, x, w)
    local fs = ns.freeText(parent:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    fs:SetPoint("LEFT", parent, "LEFT", x + 4, 0)
    fs:SetWidth(w - 8)
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

local function newRow(i)
    local row = CreateFrame("Button", nil, content)
    row:SetSize(EV.ROW_WIDTH, EV.ROW_H)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.cells = {}
    for _, col in ipairs(EV.COLUMNS) do row.cells[col.key] = cellText(row, col.x, col.w) end
    if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    row:SetScript("OnClick", function(self, button)
        if not self.data then return end
        EV.select(self.data)
        if button == "RightButton" then ns.showMenu(self, EV.menuItems(self.data)) end
    end)
    row:SetScript("OnEnter", function(self)
        if not (self.data and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.data.short or "")
        if self.data.rec.s ~= "" then GameTooltip:AddLine("想找什麼：" .. self.data.rec.s, 1, 1, 1, true) end
        local pt = EV.profText(self.data.rec.prof)
        if pt ~= "" then GameTooltip:AddLine("專業：" .. pt, 1, 1, 1, true) end
        GameTooltip:AddLine(self.data.label or "", 0.72, 0.72, 0.72, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    rowFrames[i] = row
    return row
end

local function fillRow(row, r, i)
    row.data = r
    ns.stripe(row.bg, i)
    local c = row.cells
    c.name:SetText(r.short or "")
    local cc = ns.Icons.classColor(r.rec.c)
    if c.name.SetTextColor then c.name:SetTextColor(cc[1], cc[2], cc[3]) end
    c.class:SetText(EV.className(r.rec.c))
    c.level:SetText(r.rec.l and tostring(r.rec.l) or "")
    c.prof:SetText(EV.profText(r.rec.prof))
    c.seek:SetText(r.rec.s or "")
    c.source:SetText(r.label or "")
    ns.setTextColor(c.source, r.color or "muted")
    c.heard:SetText(r.me and "" or (r.online and EV.ONLINE_TEXT or EV.agoText(r.at)))
    ns.setTextColor(c.heard, r.online and "good" or "muted")
    if row.LockHighlight then
        if EV.selected and EV.selected.author == r.author then row:LockHighlight() else row:UnlockHighlight() end
    end
end

-- Only the rows in view have frames (a channel can have hundreds of cards).
function EV.layoutRows()
    if not scroll then return end
    local offset = ns.num((scroll:GetVerticalScroll())) or 0
    local first = math.floor(offset / EV.ROW_H) + 1
    local visible = math.ceil((ns.Framework.PANEL_HEIGHT + EV.LIST_TOP - EV.LIST_BOTTOM) / EV.ROW_H) + 1
    for i = 1, visible do
        local idx = first + i - 1
        local row = rowFrames[i] or newRow(i)
        local r = shown[idx]
        if r then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(idx - 1) * EV.ROW_H)
            fillRow(row, r, idx)
            row:Show()
        else
            row.data = nil
            row:Hide()
        end
    end
    for i = visible + 1, #rowFrames do rowFrames[i].data = nil; rowFrames[i]:Hide() end
end

function EV.select(r)
    EV.selected = r
    EV.drawActionBar()
    EV.layoutRows()
end

function EV.menuItems(r)
    local items = {}
    if not r.me then items[#items + 1] = { text = "密語", fn = function() EV.whisper(r) end } end
    if EV.canOpenRecipes(r) then items[#items + 1] = { text = "看配方", fn = function() EV.openRecipes(r) end } end
    if EV.canBlack(r) then
        items[#items + 1] = { text = "加入黑名單", fn = function() ns.CrossGuildUI.askBlack(r.author, function() EV.refresh() end) end }
    end
    return items
end

function EV.drawActionBar()
    local bar = EV.actionBar
    if not bar then return end
    local r = EV.selected
    bar.name:SetText(r and (r.short or "") or "")
    local function set(b, on)
        if on then b:Show() else b:Hide() end
    end
    set(bar.whisper, r ~= nil and not r.me)
    set(bar.recipes, r ~= nil and EV.canOpenRecipes(r))
    set(bar.black, r ~= nil and EV.canBlack(r))
    local x = bar.nameWidth
    for _, b in ipairs({ bar.whisper, bar.recipes, bar.black }) do
        if b:IsShown() then
            b:ClearAllPoints()
            b:SetPoint("LEFT", bar, "LEFT", x, 0)
            x = x + b.gfWidth + 8
        end
    end
end

-- 「目前：公開中」 / 「目前：不公開」 next to 我的名片.
function EV.statusText()
    return EV.mine().on and "目前：公開中" or "目前：不公開"
end

function EV.refresh()
    if not panel then return end
    if not EV.enabled() then shown = {}; EV.selected = nil end
    shown = EV.enabled() and EV.rows(searchBox and searchBox:GetText() or "") or {}
    if EV.selected then
        local still
        for _, r in ipairs(shown) do if r.author == EV.selected.author then still = r end end
        EV.selected = still
    end
    EV.status:SetText(EV.statusText())
    ns.setTextColor(EV.status, EV.mine().on and "good" or "muted")
    EV.countText:SetText(tostring(#shown))
    if EV.filterBar then EV.filterBar.refresh() end
    if EV.hint then EV.hint.refresh() end
    local on = EV.enabled()
    for _, w in ipairs(EV.onlyOn or {}) do if on then w:Show() else w:Hide() end end
    if EV.offHint then EV.offHint.refresh() end
    content:SetHeight(math.max(1, #shown * EV.ROW_H))
    if not on then EV.empty:SetText(EV.OFF_TEXT); EV.empty:Show()
    elseif #shown == 0 then EV.empty:SetText(EV.EMPTY_TEXT); EV.empty:Show() else EV.empty:SetText(""); EV.empty:Hide() end
    EV.layoutRows()
    EV.drawActionBar()
end

---------------------------------------------------------------------------
-- 我的名片 (a small window)
---------------------------------------------------------------------------

EV.CARD_WINDOW = "GreenFangToolkit_EveryoneCard"
local cardWin
function EV.cardWindow() return cardWin end

function EV.openCard()
    if not EV.enabled() then return nil end
    if not cardWin then
        local w = ns.popupWindow(EV.CARD_WINDOW, 520, 380)
        ns.Widgets.draggable(w) -- GF-066-A: drag it; back in place when opened again
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        w.TitleText:SetText("我的名片")
        local Y = -44
        local function rowY(h) local at = Y; Y = Y - (h or 34); return at end
        w.draft = {}
        w.on = ns.checkBox(w, "讓別人在「所有人」看到我", 20, rowY(), function(v) w.draft.on = v; w.sync() end)
        w.fields = {}
        for _, k in ipairs(EV.FIELDS) do
            local key = k
            w.fields[key] = ns.checkBox(w, EV.FIELD_TEXT[key], 40, rowY(), function(v) w.draft.f[key] = v; w.sync() end)
        end
        w.edit = ns.Theme.editBox(w, 440, 30)
        w.edit:SetPoint("TOPLEFT", w, "TOPLEFT", 40, rowY(38))
        if w.edit.SetMaxLetters then w.edit:SetMaxLetters(EV.TEXT_MAX) end
        if w.edit.SetAutoFocus then w.edit:SetAutoFocus(false) end
        w.note = ns.freeText(w:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        w.note:SetPoint("TOPLEFT", w, "TOPLEFT", 20, rowY(24))
        w.note:SetText("只給你勾的資料；不放位置、不放分身。每個角色各自設定。")
        ns.setTextColor(w.note, "muted")
        w.err = ns.freeText(w:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        w.err:SetPoint("TOPLEFT", w, "TOPLEFT", 20, rowY(24))
        w.err:SetText("")
        ns.setTextColor(w.err, "bad")
        w.save = ns.OrdersUI.textButton(w, "儲存", function()
            local okSave, why = EV.save({ on = w.draft.on, f = w.draft.f, s = w.edit:GetText() })
            if okSave then
                w.err:SetText("")
                w:Hide()
            else
                w.err:SetText("想找什麼沒有存：" .. EV.blockedText(why))
            end
        end)
        w.save:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -20 - 100 - 8, 16)
        w.cancel = ns.OrdersUI.textButton(w, "取消", function() w:Hide() end, 100, 100)
        w.cancel:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -20, 16)
        function w.sync()
            w.on.set(w.draft.on)
            for k, c in pairs(w.fields) do
                c.set(w.draft.f[k])
                if ns.Widgets and ns.Widgets.setEnabled then pcall(ns.Widgets.setEnabled, c, w.draft.on) end
                if c.label then ns.setTextColor(c.label, w.draft.on and "white" or "disabled") end
            end
            local editOn = w.draft.on and w.draft.f.s
            if w.edit.SetEnabled then w.edit:SetEnabled(editOn) end
        end
        if w.SetMovable then w:SetMovable(true) end
        w:Hide()
        cardWin = w
    end
    local m = EV.mine()
    cardWin.draft = { on = m.on, f = { c = m.f.c, l = m.f.l, p = m.f.p, s = m.f.s } }
    cardWin.edit:SetText(m.s)
    cardWin.err:SetText("")
    cardWin.sync()
    cardWin:Show()
    return cardWin
end

-- The reason a text was not saved, in words.
function EV.blockedText(why)
    why = str(why)
    if why == "long" or why == "too-long" then return "超過 40 字" end
    if why == "off" then return "跨公會沒有打開" end
    return "含網址、賣金、代練等字樣"
end

local function build(p)
    panel = p
    local X = XG()
    local XGUI = ns.CrossGuildUI
    local O = ns.OrdersUI
    local Y = EV.TOOLBAR_Y
    local x = 20
    EV.cardButton = O.textButton(p, "我的名片", function() EV.openCard() end)
    EV.cardButton:SetPoint("TOPLEFT", p, "TOPLEFT", x, Y)
    x = x + EV.cardButton.gfWidth + 8
    EV.status = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    EV.status:SetPoint("TOPLEFT", p, "TOPLEFT", x, Y - 7)
    EV.status:SetText(EV.statusText())
    x = x + ns.labelWidth("目前：不公開") + 16
    local searchLabel = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    searchLabel:SetPoint("TOPLEFT", p, "TOPLEFT", x, Y - 6)
    searchLabel:SetText("搜尋")
    x = x + ns.labelWidth("搜尋") + 6
    searchBox = ns.Theme.editBox(p)
    searchBox:SetSize(180, ns.BUTTON_H)
    searchBox:SetPoint("TOPLEFT", p, "TOPLEFT", x, Y)
    searchBox:SetAutoFocus(false)
    searchBox:SetMaxLetters(60)
    searchBox:SetScript("OnTextChanged", function()
        ns.coalesce("everyone-search", 0.15, function() if panel then EV.refresh() end end)
    end)
    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    EV.searchBox = searchBox
    EV.countIcon = p:CreateTexture(nil, "ARTWORK")
    EV.countIcon:SetSize(20, 20)
    ns.GameIcons.set(EV.countIcon, "person")
    EV.countIcon:SetPoint("TOPLEFT", p, "TOPLEFT", EV.ROW_WIDTH + 20 - 60, Y - 5)
    EV.countText = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    EV.countText:SetPoint("TOPLEFT", p, "TOPLEFT", EV.ROW_WIDTH + 20 - 34, Y - 6)
    EV.countText:SetText("0")
    -- The cross-guild filter (同公會／其他公會／沒有公會／顯示黑名單) and the channel hint.
    EV.filterBar = XGUI.filterBar(p, 20, EV.FILTER_Y, function() EV.refresh() end)
    EV.hint = XGUI.channelHint(p)
    local fw = EV.filterBar.GetWidth and EV.filterBar:GetWidth() or 460
    EV.hint:SetPoint("TOPLEFT", p, "TOPLEFT", 20 + fw + 16, EV.FILTER_Y - 7)
    -- Column header.
    local header = CreateFrame("Frame", nil, p)
    header:SetPoint("TOPLEFT", p, "TOPLEFT", 20, EV.HEADER_Y)
    header:SetSize(EV.ROW_WIDTH, EV.HEADER_H)
    ns.Theme.headerBar(header)
    EV.header = header
    EV.headings = {}
    for _, col in ipairs(EV.COLUMNS) do
        local t = header:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
        t:SetPoint("LEFT", header, "LEFT", col.x + 4, 0)
        t:SetText(col.name)
        ns.setTextColor(t, "gold")
        EV.headings[#EV.headings + 1] = t
    end
    scroll = ns.createFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, EV.LIST_TOP)
    scroll:SetPoint("BOTTOMRIGHT", -40, EV.LIST_BOTTOM)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(EV.ROW_WIDTH, 1)
    scroll:SetScrollChild(content)
    scroll:HookScript("OnVerticalScroll", function() EV.layoutRows() end)
    EV.scroll = scroll
    EV.empty = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    EV.empty:SetPoint("TOP", p, "TOP", -20, EV.LIST_TOP - 80)
    EV.empty:Hide()
    -- Off: only the sentence and 打開跨公會 (under it); the rest waits for the switch.
    EV.offHint = XGUI.offHint(p, 0, 0, "")
    EV.offHint.button:ClearAllPoints()
    EV.offHint.button:SetPoint("TOP", EV.empty, "BOTTOM", 0, -16)
    EV.onlyOn = { EV.cardButton, EV.status, searchLabel, searchBox, EV.countIcon, EV.countText, EV.filterBar, EV.hint, header }
    -- The chosen person's buttons (as the roster's bar).
    local bar = CreateFrame("Frame", nil, p)
    bar:SetPoint("TOPLEFT", p, "BOTTOMLEFT", 20, EV.LIST_BOTTOM - 6)
    bar:SetSize(EV.ROW_WIDTH, 44)
    ns.Theme.barPanel(bar)
    bar.name = ns.freeText(bar:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    bar.name:SetPoint("LEFT", bar, "LEFT", 10, 0)
    bar.name:SetWidth(200)
    bar.name:SetJustifyH("LEFT")
    bar.nameWidth = 224
    bar.whisper = O.textButton(bar, "密語", function() EV.whisper(EV.selected) end)
    bar.recipes = O.textButton(bar, "配方", function() EV.openRecipes(EV.selected) end)
    bar.black = O.textButton(bar, "黑名單", function()
        if EV.selected then XGUI.askBlack(EV.selected.author, function() EV.refresh() end) end
    end)
    for _, b in ipairs({ bar.whisper, bar.recipes, bar.black }) do b:Hide() end
    EV.actionBar = bar
    if p.HookScript then p:HookScript("OnHide", function() ns.hideTooltipOf(p) end) end
    if X then X.on("state", function() if EV.hint and ns.isVisible(p) then EV.hint.refresh() end end) end
end

ns.Framework.register({
    id = EV.PAGE,
    title = EV.TITLE,
    entry = "directory",
    subTitle = EV.TITLE,
    order = 15,
    subOrder = 20,
    -- (0.16.54～0.16.56: only while 跨公會（測試中） was on.)
    -- Without a guild too (D-031: everyone may use it; only 庫房 needs a guild).
    -- 0.16.57 (owner 2026-12-11「加提示」): always there; off, it says how to turn it on.
    available = function() return true end,
    create = build,
    show = function() EV.refresh() end,
})
