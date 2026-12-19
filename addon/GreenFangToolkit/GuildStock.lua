-- GuildStock (GF-045-A, owner 2026-12-19): 公會倉庫, the item tabs of the
-- game's guild bank, as one more source of 臨時黑箱's stock. Phase 1: shown
-- only. Not here: the item log (phase 2), requests (phase 3). Whoever wants
-- something takes it in the game, within the game's own rank limits.
--
-- Reading: only while I have the guild bank open myself (GuildBank.setOpen
-- tells; the toolkit never opens it), never in combat. Reads only:
-- GetNumGuildBankTabs, GetGuildBankTabInfo, GetCurrentGuildBankTab,
-- GetGuildBankItemInfo, GetGuildBankItemLink, and QueryGuildBankTab, which asks
-- the server for one tab's contents (what the game's own window does when a
-- tab is clicked). Nothing is moved, taken, bought or changed, the tab in view
-- is not changed (an offline test checks the source).
--
-- A tab not read is never 0: GetGuildBankItemInfo gives nothing both for an
-- empty slot and for a tab that has not arrived, and
-- GUILDBANKBAGSLOTS_CHANGED does not say which tab it is for. So the tabs are
-- asked one at a time, an answer is waited for, and a tab that looks empty is
-- asked a second time before it is taken as empty. No answer: not read.
-- API evidence: names, arguments and returns from the Forever client's
-- Blizzard_GuildBankUI (reckhou/WoWBlzCode); the functions exist on 16001
-- (owner's 0.16.18 probe, taken before the guild had any tab). Reading a tab's
-- items is NOT CHECKED IN GAME yet.
--
-- Sharing (GUILD only, local = true: GF Sync does not upload it):
--   KG1 .. KG8  one record per tab, author = the member who read it:
--               1;<tabs>;<seen b36>;<more b36>;<items>
--                 tabs   how many tabs the guild has (1-8)
--                 seen   server time the tab was read
--                 more   stacks left out (their item could not be read)
--                 items  b36(itemID) "." b36(qty), joined by ",", by itemID
--               No slot, no tab name, no names.
--   KGS         the guild master's settings: 1;<epoch>;<leaderA>;<tab>,<1|0>,<epoch>/...
--               only tabs ever changed; 0 = not shared. Default: all shared.
-- Everybody reads the same bank, so only the newest reading of a tab by a
-- roster member counts. Older ones are dropped and refused, so a guild keeps
-- about one record per tab, not one per member per tab. An unchanged tab is
-- sent again only when the newest reading is older than GS.RESTAMP.
-- A tab turned off: nobody reads or sends it, every copy is dropped and
-- refused. Turned on again: only readings made after that count.
-- 0.16.61 and older do not know the groups: not stored, not relayed.

local _, ns = ...

local GS = {}
ns.GuildStock = GS

GS.GROUP = "KG"
GS.SET_GROUP = "KGS"
GS.FORMAT = "1"
GS.TABS = 8               -- MAX_GUILDBANK_TABS
GS.SLOTS = 98             -- slots of a tab (Blizzard_GuildBankUI)
GS.MAX_QTY = 99999
GS.MAX_VALUE = 1600       -- bytes; longer is refused before parsing
GS.RESTAMP = 30 * 60      -- an unchanged tab is not sent again sooner
GS.OPEN_DELAY = 1.0       -- the game's own first request goes first
GS.READ_DELAY = 0.2       -- after an event
GS.ANSWER = 3             -- seconds an answer is waited for
GS.AGAIN = 1.0            -- before a second look
GS.ASKS = 2               -- times a tab is asked per visit
GS.LOOKS = 3              -- times a tab with unknown items is looked at
GS.SETTLE = 60            -- seconds after the share login before I send (the settings come first)
GS.FLUSH_EVERY, GS.FLUSH_TRIES = 15, 40
GS.NAME = "公會倉庫"
GS.HOLDER_ID = "~guild"   -- never an author id ("~" is not allowed in one)
GS.TEXT = {
    closed = "會長關掉了，不分享", unseen = "還沒看過", noperm = "你的階級看不到，也還沒有人看過",
    take = "自己去公會倉庫領，額度看階級",
}

local stats = { visits = 0, queries = 0, answers = 0, reads = 0, empty = 0, noanswer = 0, partial = 0, published = 0,
    same = 0, refused = 0, rejected = 0, dropped = 0, combat = 0, healed = 0 }
GS.stats = stats
GS.version = 0

local function S() return ns.Share end
local function B() return ns.Bank end
local function K() return ns.BankStock end
local b36, unb36 = ns.Share.b36, ns.Share.unb36
local function now() return math.floor(S().serverNow()) end
local function fn(name)
    local f = rawget(_G, name)
    return type(f) == "function" and f or nil
end

local function tabGroup(tab) return GS.GROUP .. tab end
GS.tabGroup = tabGroup
local function groupTab(g) return type(g) == "string" and tonumber(g:match("^KG([1-8])$")) or nil end
GS.groupTab = groupTab

-- The holder a stock row's 公會倉庫 place has (not a custodian, not a person).
GS.holder = { a = GS.HOLDER_ID, name = GS.NAME, guild = true, own = false, state = "data", bags = {}, bank = {}, notes = {} }

---------------------------------------------------------------------------
-- Saved: GreenFangToolkitDB.guildBank.guilds[<key>].stock =
--   { tabs = how many, names = { [tab] = name } (this computer only),
--     view = { [tab] = may I see it }, set = the settings last in force:
--     { epoch, leader, e = { [tab] = { on, epoch } } } }
-- The contents themselves are the Share records.
---------------------------------------------------------------------------

local function data()
    local g = ns.GuildBank and ns.GuildBank.guildData()
    if not g then return nil end
    if type(g.stock) ~= "table" then g.stock = {} end
    local L = g.stock
    if type(L.names) ~= "table" then L.names = {} end
    if type(L.view) ~= "table" then L.view = {} end
    if type(L.set) ~= "table" or type(L.set.epoch) ~= "number" or type(L.set.e) ~= "table" then L.set = nil end
    return L
end
GS.data = data

---------------------------------------------------------------------------
-- Wire values (pure)
---------------------------------------------------------------------------

-- d = { tabs, t, more, n = { [itemID] = qty } }
function GS.encode(d)
    local ids = {}
    for id, q in pairs(d.n or {}) do if q > 0 then ids[#ids + 1] = id end end
    table.sort(ids)
    local parts = {}
    for _, id in ipairs(ids) do parts[#parts + 1] = b36(id) .. "." .. b36(math.min(GS.MAX_QTY, math.floor(d.n[id]))) end
    return table.concat({ GS.FORMAT, d.tabs, b36(d.t), b36(d.more or 0), table.concat(parts, ",") }, ";")
end

local function goodTime(t) return t ~= nil and t >= S().EPOCH and t <= S().serverNow() + S().FUTURE end

-- -> { tabs, t, more, n, kinds } or nil (anything malformed).
function GS.decode(tab, v)
    if type(v) ~= "string" or #v > GS.MAX_VALUE then return nil end
    local f, tabs, seen, more, items = v:match("^(%d+);([1-8]);([0-9a-z]+);([0-9a-z]+);([^;]*)$")
    if f ~= GS.FORMAT then return nil end
    local d = { tabs = tonumber(tabs), t = unb36(seen), more = unb36(more), n = {}, kinds = 0 }
    if d.tabs < tab or not goodTime(d.t) or not d.more or d.more > GS.SLOTS then return nil end
    if items ~= "" then
        for item in (items .. ","):gmatch("([^,]*),") do
            local id, q = item:match("^([0-9a-z]+)%.([0-9a-z]+)$")
            id, q = id and unb36(id), q and unb36(q)
            if not id or not q or id <= 0 or q <= 0 or q > GS.MAX_QTY or d.n[id] then return nil end
            d.kinds = d.kinds + 1
            if d.kinds > GS.SLOTS then return nil end
            d.n[id] = q
        end
    end
    return d
end

-- s = { epoch, leader, e = { [tab] = { on, epoch } } }
function GS.encodeSet(s)
    local parts = {}
    for tab = 1, GS.TABS do
        local e = s.e[tab]
        if e then parts[#parts + 1] = tab .. "," .. (e.on and "1" or "0") .. "," .. b36(e.epoch) end
    end
    return table.concat({ GS.FORMAT, b36(s.epoch), s.leader, table.concat(parts, "/") }, ";")
end

function GS.decodeSet(v)
    if type(v) ~= "string" or #v > 256 then return nil end
    local ep, leader, body = v:match("^1;([0-9a-z]+);([%w%-]+);(.*)$")
    local epoch = ep and unb36(ep)
    if not goodTime(epoch) then return nil end
    local s = { epoch = epoch, leader = leader, e = {} }
    if body ~= "" then
        for item in (body .. "/"):gmatch("([^/]*)/") do
            local tab, on, eep = item:match("^([1-8]),([01]),([0-9a-z]+)$")
            tab = tonumber(tab)
            local e = eep and unb36(eep)
            if not tab or not e or e > epoch or s.e[tab] then return nil end
            s.e[tab] = { on = on == "1", epoch = e }
        end
    end
    return s
end

---------------------------------------------------------------------------
-- The settings in force: the current guild master's, never older than the
-- last ones seen. Unknown (the roster is not here, or a new master has not
-- said anything): the last ones stay, so a closed tab never opens by itself.
---------------------------------------------------------------------------

function GS.settings()
    local L = data()
    if not L then return nil end
    local leaderA = B().rosterLeader()
    if leaderA and (leaderA ~= S().selfAuthor() or not L.set) then
        local rec = S().get(leaderA, GS.SET_GROUP)
        local s = rec and GS.decodeSet(rec.v)
        if s and s.leader == leaderA and (not L.set or s.epoch > L.set.epoch) then L.set = s end
    end
    return L.set
end

function GS.isClosed(tab)
    local s = GS.settings()
    local e = s and s.e[tab]
    return e ~= nil and not e.on
end

-- May a reading of tab made at t count (the tab is shared and was then)?
local function allowed(tab, t)
    local s = GS.settings()
    local e = s and s.e[tab]
    return not e or (e.on and t >= e.epoch)
end

---------------------------------------------------------------------------
-- Everybody's readings
---------------------------------------------------------------------------

local best, bestStore = {}, nil -- [tab] = seen time of the newest reading (takes() below)
local cache = {}
local parsed = {} -- [a|tab] = { h, d }

local function decodedRec(a, tab, rec)
    local key = a .. "|" .. tab
    local p = parsed[key]
    if not p or p.h ~= rec.h then p = { h = rec.h, d = GS.decode(tab, rec.v) or false }; parsed[key] = p end
    return p.d or nil
end

-- { count = tabs known (0 = nobody has seen the bank), tabs = { [n] = { tab,
-- state = "data" | "closed" | "unseen" | "noperm", t, n, kinds, total, more,
-- by, own } } }. Kept until a record, the roster or a setting changes.
function GS.view()
    local s = S().store()
    if ns.guildState() ~= "guild" or not s then return { count = 0, tabs = {} } end
    local key = GS.version .. "|" .. tostring(ns.Roster.version) .. "|" .. tostring(B().rosterLeader()) .. "|" .. tostring(s)
    if cache.key == key then return cache.view end
    local L = data()
    local me = S().selfAuthor()
    local top, newest = {}, nil
    for a, groups in pairs(s.rec) do
        local m
        for tab = 1, GS.TABS do
            local rec = groups[tabGroup(tab)]
            if rec then
                m = m or S().memberFor(a)
                local d = (m or a == me) and decodedRec(a, tab, rec)
                if d and allowed(tab, d.t) then
                    local b = top[tab]
                    if not b or d.t > b.d.t or (d.t == b.d.t and a < b.a) then top[tab] = { d = d, a = a, m = m } end
                    if not newest or d.t > newest.t then newest = d end
                end
            end
        end
    end
    local view = { count = math.max(newest and newest.tabs or 0, L and tonumber(L.tabs) or 0), tabs = {} }
    local fresh = {}
    for tab = 1, GS.TABS do
        local b = top[tab]
        local e = { tab = tab }
        if GS.isClosed(tab) then e.state = "closed"
        elseif b then
            fresh[tab] = b.d.t
            e.state, e.t, e.n, e.kinds, e.more, e.total = "data", b.d.t, b.d.n, b.d.kinds, b.d.more, 0
            for _, q in pairs(b.d.n) do e.total = e.total + q end
            e.own = b.a == me
            e.by = ns.shortName(b.m and b.m.name or ns.str(ns.Data.player().name))
        else e.state = (L and L.view[tab] == false) and "noperm" or "unseen" end
        if tab <= view.count then view.tabs[tab] = e end
    end
    best, bestStore = fresh, s
    cache = { key = key, view = view }
    return view
end
function GS.invalidate() cache, parsed, best, bestStore = {}, {}, {}, nil end

-- May a record with this reading be stored (Share asks through the codec)?
-- Never when the tab is off or somebody's newer reading is here.
local function takes(tab, d)
    if not allowed(tab, d.t) then return false end
    return not (bestStore == S().store() and best[tab] and d.t < best[tab])
end

-- Forget what does not count any more: superseded readings, closed tabs.
function GS.purge()
    local s = S().store()
    if not s or ns.guildState() ~= "guild" then return 0 end
    GS.view()
    local gone = {}
    for a, groups in pairs(s.rec) do
        for tab = 1, GS.TABS do
            local rec = groups[tabGroup(tab)]
            local d = rec and decodedRec(a, tab, rec)
            if rec and (not d or not takes(tab, d)) then gone[#gone + 1] = { a, tab } end
        end
    end
    for _, x in ipairs(gone) do
        S().dropRecord(x[1], tabGroup(x[2]))
        parsed[x[1] .. "|" .. x[2]] = nil
    end
    stats.dropped = stats.dropped + #gone
    return #gone
end

-- Something changed: the pages are drawn again, old copies go.
local function changed()
    GS.version = GS.version + 1
    ns.coalesce("guildstock-purge", 0.5, GS.purge)
    local Stock = K()
    if Stock then
        Stock.dataVersion = Stock.dataVersion + 1
        if Stock.onChanged then Stock.onChanged() end
    end
end

---------------------------------------------------------------------------
-- 臨時黑箱's rows (BankStock.rows calls this): one more place per item.
-- place = { h = GS.holder, bags = 0, bank = qty, tabs = { { tab, q, t } }, t }
---------------------------------------------------------------------------

function GS.places()
    local out = {}
    local v = GS.view()
    for tab = 1, v.count do
        local e = v.tabs[tab]
        if e.state == "data" then
            for id, q in pairs(e.n) do
                local p = out[id]
                if not p then p = { h = GS.holder, bags = 0, bank = 0, tabs = {} }; out[id] = p end
                p.bank = p.bank + q
                p.tabs[#p.tabs + 1] = { tab = tab, q = q, t = e.t }
                if not p.t or e.t < p.t then p.t = e.t end
            end
        end
    end
    return out
end

-- 「第 1 頁 5、第 3 頁 2」
function GS.tabsText(p)
    local s = {}
    for _, x in ipairs(p.tabs or {}) do s[#s + 1] = "第 " .. x.tab .. " 頁 " .. x.q end
    return table.concat(s, "、")
end

-- Of a stock row: its 公會倉庫 place (nil = none), and whether it is the only one.
function GS.placeOf(item)
    local places = item and item.places or {}
    for _, p in ipairs(places) do if p.h.guild then return p, #places == 1 end end
    return nil
end

-- A tab in words (the 公會倉庫 page).
function GS.stateText(e)
    if e.state ~= "data" then return GS.TEXT[e.state] end
    local t = e.kinds == 0 and e.more == 0 and "空的" or string.format("%d 種，共 %d 個", e.kinds, e.total)
    if e.more > 0 then t = t .. string.format("（還有 %d 格讀不到）", e.more) end
    return t
end
-- The name this computer saw in the game ("" = not seen); never shared.
function GS.tabName(tab)
    local L = data()
    return L and ns.str(L.names[tab]) or ""
end

---------------------------------------------------------------------------
-- Sending my readings
---------------------------------------------------------------------------

local waiting = {} -- [tab] = reading not sent yet
local tries = 0

local function sameItems(x, y)
    for k, v in pairs(x) do if y[k] ~= v then return false end end
    for k in pairs(y) do if x[k] == nil then return false end end
    return true
end

-- The settings must be here first: a closed tab is not to be sent.
function GS.ready()
    local Bk = B()
    return ns.guildState() == "guild" and S().store() ~= nil and Bk.rosterLeader() ~= nil
        and Bk.loginAt ~= nil and ns.now() - Bk.loginAt >= GS.SETTLE
end

function GS.publish(tab, r)
    if not allowed(tab, r.t) then return "closed" end
    local e = GS.view().tabs[tab]
    if e and e.state == "data" then
        if e.t > r.t then return "older" end
        if sameItems(e.n, r.n) and e.more == r.more and r.t - e.t < GS.RESTAMP then
            stats.same = stats.same + 1
            return "same"
        end
    end
    local res = S().ownRecord(tabGroup(tab), GS.encode(r))
    if res == "stored" then stats.published = stats.published + 1 end
    return res
end

function GS.flush()
    if next(waiting) == nil then return false end
    if not GS.ready() then
        tries = tries + 1
        if tries > GS.FLUSH_TRIES then waiting = {}; return false end
        ns.coalesce("guildstock-flush", GS.FLUSH_EVERY, GS.flush)
        return false
    end
    tries = 0
    local list = waiting
    waiting = {}
    for tab = 1, GS.TABS do if list[tab] then GS.publish(tab, list[tab]) end end
    return true
end

---------------------------------------------------------------------------
-- Reading the open guild bank. One visit = { todo = { tabs }, tab = the one
-- asked now, asks, looks, token, read = { [tab] = reading }, log = { [tab] =
-- what happened }, swept }.
---------------------------------------------------------------------------

local visit

-- One tab as the client has it now: { tabs, t, n, more, used } or nil.
function GS.readTab(tab)
    local info, link = fn("GetGuildBankItemInfo"), fn("GetGuildBankItemLink")
    if not info or not link then return nil end
    local r = { t = now(), n = {}, more = 0, used = 0 }
    for slot = 1, GS.SLOTS do
        local ok, tex, count, _, _, quality = pcall(info, tab, slot)
        if not ok then return nil end
        if tex ~= nil then
            r.used = r.used + 1
            local okL, l = pcall(link, tab, slot)
            local id = okL and tonumber(ns.str(l):match("item:(%d+)")) or nil
            local q = ns.num(count)
            if id and id > 0 and q and q > 0 then r.n[id] = math.min(GS.MAX_QTY, (r.n[id] or 0) + q)
            else r.more = r.more + 1 end
            if not GS.sample then
                GS.sample = type(tex) .. "," .. type(count) .. "," .. type(quality) .. "｜" .. (id and "item" or type(l))
            end
        end
    end
    stats.reads = stats.reads + 1
    return r
end

local nextTab, look

local function note(tab, what) if visit then visit.log[tab] = what end end

-- Later, unless the bank was closed or another step began.
local function later(delay, f)
    local v = visit
    v.token = (v.token or 0) + 1
    local token = v.token
    ns.after(delay, function() if visit == v and v.token == token then f() end end)
end

local function ask(tab)
    local v = visit
    v.tab, v.asks, v.looks, v.answered = tab, v.asks + 1, 0, false
    stats.queries = stats.queries + 1
    pcall(fn("QueryGuildBankTab"), tab)
    later(GS.ANSWER, function()
        if ns.inCombat() then v.pending = true; return end
        -- No answer: asked again, then left as it was (never 0).
        if v.asks < GS.ASKS then return ask(tab) end
        stats.noanswer = stats.noanswer + 1
        note(tab, "沒回答")
        nextTab()
    end)
end

local function keep(tab, r, what)
    r.tabs = math.max(visit.tabs or 1, tab)
    visit.read[tab] = r
    note(tab, what or (r.used .. " 格"))
end

local function commit()
    for tab, r in pairs(visit.read) do waiting[tab] = r end
    visit.read = {}
    GS.flush()
end

function nextTab()
    local v = visit
    v.tab = nil
    if ns.inCombat() then v.pending = true; return end
    while #v.todo > 0 do
        local tab = table.remove(v.todo, 1)
        if not v.log[tab] and not GS.isClosed(tab) then
            v.asks = 0
            return ask(tab)
        end
    end
    if v.swept then return end
    v.swept = true
    -- An answer may have come late, for a tab already done: one last look.
    later(GS.AGAIN, function()
        if not ns.inCombat() then
            for tab, old in pairs(v.read) do
                local r = GS.readTab(tab)
                if r and r.used > 0 and r.more <= old.more then keep(tab, r) end
            end
        end
        commit()
        if GS.onVisit then GS.onVisit() end
    end)
end

-- An answer came while a tab is asked.
function look()
    local v = visit
    local tab = v.tab
    if ns.inCombat() then v.pending = true; stats.combat = stats.combat + 1; return end
    local r = GS.readTab(tab)
    if not r then note(tab, "讀不到"); return nextTab() end
    if r.used == 0 then
        -- Empty, or the answer was for another tab: asked once more.
        if v.asks < GS.ASKS then
            return later(GS.AGAIN, function()
                if ns.inCombat() then v.pending = true; return end
                ask(tab)
            end)
        end
        stats.empty = stats.empty + 1
        keep(tab, r, "空的")
        return nextTab()
    end
    if r.more > 0 and v.looks < GS.LOOKS then
        v.looks = v.looks + 1
        return later(GS.AGAIN, look)
    end
    if r.more > 0 then stats.partial = stats.partial + 1 end
    keep(tab, r, r.more > 0 and (r.used .. " 格，" .. r.more .. " 格認不出") or nil)
    nextTab()
end

-- After the sweep: the tab in view changed (somebody put in or took out).
local function lookAtCurrent(again)
    local v = visit
    if ns.inCombat() then v.pending = true; return end
    local f = fn("GetCurrentGuildBankTab")
    local ok, tab = pcall(f or function() end)
    tab = ok and ns.num(tab) or nil
    if not tab or tab < 1 or tab > (v.tabs or 0) or v.view[tab] ~= true or GS.isClosed(tab) then return end
    local r = GS.readTab(tab)
    if not r then return end
    if r.used == 0 and again ~= tab then return later(GS.AGAIN, function() lookAtCurrent(tab) end) end
    if r.more > 0 and again ~= tab then return later(GS.AGAIN, function() lookAtCurrent(tab) end) end
    keep(tab, r, r.used == 0 and "空的" or nil)
    commit()
end

-- Which tabs there are and which I may see; the ones not read yet are asked.
function GS.plan()
    local v = visit
    if not v then return "closed" end
    if ns.inCombat() then v.pending = true; stats.combat = stats.combat + 1; return "combat" end
    if not (fn("GetNumGuildBankTabs") and fn("GetGuildBankTabInfo") and fn("QueryGuildBankTab")
        and fn("GetGuildBankItemInfo") and fn("GetGuildBankItemLink")) then
        GS.lastVisit = "noapi"
        return "noapi"
    end
    local L = data()
    local ok, n = pcall(fn("GetNumGuildBankTabs"))
    n = ok and ns.num(n) or nil
    if not L or not n or n < 1 then GS.lastVisit = n == 0 and "notabs" or "unread"; return GS.lastVisit end
    n = math.min(GS.TABS, math.floor(n))
    if L.tabs ~= n then L.tabs = n; changed() end
    v.tabs = n
    v.todo = {}
    local seen = false
    for tab = 1, n do
        local okI, name, _, viewable = pcall(fn("GetGuildBankTabInfo"), tab)
        if okI and not ns.isSecret(viewable) and viewable ~= nil then
            local may = viewable == true or viewable == 1
            if (L.view[tab] ~= false) ~= may then seen = true end
            L.view[tab], v.view[tab] = may, may
            if may then
                L.names[tab] = ns.cleanText(name, 48)
                if not v.log[tab] and v.tab ~= tab then v.todo[#v.todo + 1] = tab end
            end
        end
    end
    if seen then changed() end
    GS.lastVisit = "ok"
    if not v.tab and (#v.todo > 0 or not v.swept) then
        if #v.todo > 0 then v.swept = false end
        nextTab()
    end
    return "ok"
end

-- GuildBank.setOpen tells (its own events; this file opens nothing).
local events = CreateFrame("Frame")
GS.events = events
GS.WHILE_OPEN = { "GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_TABS", "PLAYER_REGEN_ENABLED" }

function GS.setOpen(on)
    if on then
        if visit then return end
        visit = { todo = {}, read = {}, log = {}, view = {}, asks = 0, looks = 0 }
        GS.visit = visit
        stats.visits = stats.visits + 1
        for _, e in ipairs(GS.WHILE_OPEN) do pcall(events.RegisterEvent, events, e) end
        later(GS.OPEN_DELAY, GS.plan)
    elseif visit then
        for _, e in ipairs(GS.WHILE_OPEN) do pcall(events.UnregisterEvent, events, e) end
        commit() -- what was read before closing counts
        visit = nil
    end
end

events:SetScript("OnEvent", function(_, event)
    local v = visit
    if not v then return end
    if event == "GUILDBANKBAGSLOTS_CHANGED" then
        stats.answers = stats.answers + 1
        if v.tab then
            if not v.answered then v.answered = true; later(GS.READ_DELAY, look) end
        elseif v.swept and next(v.read) == nil then
            later(GS.READ_DELAY, function() lookAtCurrent() end)
        end
    elseif event == "GUILDBANK_UPDATE_TABS" then
        ns.coalesce("guildstock-plan", GS.READ_DELAY, function() if visit then GS.plan() end end)
    elseif event == "PLAYER_REGEN_ENABLED" and v.pending then
        v.pending, v.tab = false, nil
        GS.plan()
        if v.swept then lookAtCurrent() end
    end
end)

---------------------------------------------------------------------------
-- The guild master's switch per tab. Undo: the same switch. Off: every copy
-- goes at every member who gets the setting; on again: the tab shows after
-- somebody opens the guild bank again.
---------------------------------------------------------------------------

GS.RESULT = { ok = "已更新", same = "沒有變更", ["no-authority"] = "只有會長可以改",
    wait = "剛登入，公會資料還在傳，過幾分鐘再改", invalid = "沒有這個分頁" }

-- Send L.set (mine) unless my record already says it.
local function publishSet()
    local L, me = data(), S().selfAuthor()
    if not L or not L.set or L.set.leader ~= me then return "none" end
    local v = GS.encodeSet(L.set)
    local rec = S().get(me, GS.SET_GROUP)
    if rec and rec.v == v then return "same" end
    local r = S().ownRecord(GS.SET_GROUP, v)
    if r == "future" or r == "invalid" then ns.coalesce("guildstock-set", 30, function() GS.checkSet() end) end
    return r
end

function GS.setShared(tab, on)
    if not B().canManage() then return "no-authority" end
    local L = data()
    if not L or type(tab) ~= "number" or tab < 1 or tab > GS.TABS then return "invalid" end
    GS.settings() -- takes my own from the guild when this computer has none
    -- None here yet and the guild may still send mine (another computer): wait.
    if not L.set and B().adopting() then return "wait" end
    on = on and true or false
    if on == not GS.isClosed(tab) then return "same" end
    local epoch = math.max(now(), (L.set and L.set.epoch or 0) + 1)
    if epoch > now() + S().FUTURE then return "wait" end
    local e = {}
    for t, x in pairs(L.set and L.set.e or {}) do e[t] = { on = x.on, epoch = x.epoch } end
    e[tab] = { on = on, epoch = epoch }
    L.set = { epoch = epoch, leader = S().selfAuthor(), e = e }
    publishSet()
    changed()
    if on and visit then visit.log[tab] = nil; GS.plan() end
    return "ok"
end

-- I am guild master: my settings are in the guild as I left them. A copy under
-- my id that is not mine is written over, except my own newer one from another
-- computer (the login window, Bank.mayAdopt). A new master goes on with the
-- last master's closed tabs, under their own name.
function GS.checkSet()
    local L, me = data(), S().selfAuthor()
    if not L or not me or B().authority() ~= "leader" then return false end
    GS.settings()
    local rec = S().get(me, GS.SET_GROUP)
    local theirs = rec and GS.decodeSet(rec.v)
    if theirs and theirs.leader ~= me then theirs = nil end
    if not L.set then return false end
    if theirs and theirs.epoch > L.set.epoch and B().mayAdopt(rec.t) then
        L.set = theirs
        changed()
        return true
    end
    if B().adopting() then return false end
    if L.set.leader ~= me or (rec and rec.v ~= GS.encodeSet(L.set)) then
        local epoch = math.max(now(), L.set.epoch + 1, theirs and theirs.epoch + 1 or 0)
        if epoch > now() + S().FUTURE then
            ns.coalesce("guildstock-set", 30, GS.checkSet)
            return false
        end
        L.set = { epoch = epoch, leader = me, e = L.set.e }
        stats.healed = stats.healed + 1
        publishSet()
        changed()
        return true
    end
    return publishSet() == "stored"
end

-- Looked at after the login window and when the roster changes (a new master).
ns.Supply.watch(function(kind)
    if kind == "start" then ns.after(B().ADOPT_WINDOW + 2, GS.checkSet); ns.after(GS.SETTLE + 1, GS.flush) end
end)
local rosterEvents = CreateFrame("Frame")
pcall(rosterEvents.RegisterEvent, rosterEvents, "GUILD_ROSTER_UPDATE")
rosterEvents:SetScript("OnEvent", function() ns.coalesce("guildstock-set", 30, GS.checkSet) end)

---------------------------------------------------------------------------
-- The share groups. local = true: GF Sync does not upload them.
---------------------------------------------------------------------------

ns.Share.registerGroup({
    name = "GUILD_BANK_ITEMS",
    ["local"] = true,
    match = function(g) return groupTab(g) ~= nil end,
    encode = function(_, v) return type(v) == "string" and v or nil end,
    decode = function(g, v)
        local tab = groupTab(g)
        local d = tab and GS.decode(tab, v)
        if not d then stats.rejected = stats.rejected + 1; return nil end
        if not takes(tab, d) then stats.refused = stats.refused + 1; return nil end
        return d
    end,
})
ns.Share.registerGroup({
    name = "GUILD_BANK_SETTINGS",
    quick = true, -- changed by hand; goes out within about a second
    ["local"] = true,
    match = function(g) return g == GS.SET_GROUP end,
    encode = function(_, v) return type(v) == "string" and v or nil end,
    decode = function(_, v) return GS.decodeSet(v) end,
})

-- Only a change of somebody's 公會倉庫 records redraws.
local WATCHED = { GS.SET_GROUP }
for tab = 1, GS.TABS do WATCHED[#WATCHED + 1] = tabGroup(tab) end
local sigs = {}
ns.Share.onUpdate(function(a)
    if a == nil then return end
    local parts = {}
    for _, g in ipairs(WATCHED) do
        local rec = S().get(a, g)
        if rec then parts[#parts + 1] = g .. ":" .. tostring(rec.h) end
    end
    local sig = table.concat(parts, "|")
    if (sigs[a] or "") == sig then return end
    sigs[a] = sig
    if a == S().selfAuthor() then ns.coalesce("guildstock-own", 2, GS.checkSet) end
    changed()
end)

-- 同步與診斷: one line, no names.
function GS.diagText()
    local v = GS.view()
    local parts = {}
    for tab = 1, v.count do
        local e = v.tabs[tab]
        parts[#parts + 1] = tab .. "：" .. (e.state == "data" and (GS.stateText(e) .. " " .. ns.Recipes.agoText(e.t)) or GS.TEXT[e.state])
    end
    local last = {}
    local vis = GS.visit
    for tab = 1, GS.TABS do if vis and vis.log[tab] then last[#last + 1] = tab .. "＝" .. vis.log[tab] end end
    return string.format("公會倉庫：%s｜打開 %d 次（%s），問 %d、回答 %d、沒回答 %d｜這次讀到：%s｜格式 %s｜分享 %d、沒變 %d、不收 %d、格式不合 %d、清掉 %d",
        #parts > 0 and table.concat(parts, "；") or "還沒有人看過", stats.visits, GS.lastVisit or "無", stats.queries, stats.answers,
        stats.noanswer, #last > 0 and table.concat(last, "、") or "無", GS.sample or "無", stats.published, stats.same, stats.refused,
        stats.rejected, stats.dropped)
end
