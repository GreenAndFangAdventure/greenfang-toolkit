-- Alts (GF-010-D, spec v2.0 §5.1 「主分身關聯…先評估明確自願綁定，不推測同帳號角色」):
-- a character may name one guild member as its main (主要角色); it counts only
-- once that main confirms it. Nothing is guessed (no same-account grouping, no
-- guild notes).
--
-- Each side only states something about itself, in its own GFTKS record
-- (group "AL", Share.lua; local = true: never uploaded by GF Sync):
--   "<main>.<alt>,<alt>,..."   main = the author id (GUID without "Player-")
--   of the member this character says is its main, or "0" for none; then the
--   alts it confirmed (at most Alts.MAX_ALTS). A character with a main lists
--   no alts (no chains). Nothing set: no record; everything cleared: a
--   tombstone (tomb = true). guard = true: a different value under my author
--   id from somebody else is not taken (my own goes out again, GF-001-D18).
-- A link alt -> main is shown only when the alt's record names the main, the
-- main's record lists the alt, the main names no main of its own, both are in
-- the roster and they are two characters. Anyone may relay the records
-- (author and time never change), but nobody can make a link alone: the alt
-- must name the main and the main must name the alt, each in their own record.
--
-- Own settings are kept by GUID (GreenFangToolkitDB.alts.chars[guid]); the
-- value sent leaves out members who are not in the roster (they left), so a
-- link to someone who left is neither shown nor passed on. A request (someone
-- names me) becomes one 業務通知 (Notify, queued in combat) and a line on my
-- own 職工檔案 page; 確認 / 不是 there. No events, timers or OnUpdate of its
-- own: it follows Share.onUpdate (records arriving) and the page.

local _, ns = ...
local str = ns.str

local Alts = {}
ns.Alts = Alts

Alts.GROUP = "AL"
Alts.MAX_ALTS = 10
Alts.NOTIFY = "alts"
Alts.version = 0

---------------------------------------------------------------------------
-- Codec (pure)
---------------------------------------------------------------------------

local function goodId(a) return type(a) == "string" and a ~= "" and #a <= 40 and a:match("^[%w%-]+$") ~= nil end

-- { main = authorId | nil, alts = { authorId, ... } } -> "main.alt,alt" or nil.
function Alts.encode(d)
    if type(d) ~= "table" then return nil end
    if d.main ~= nil and not goodId(d.main) then return nil end
    local list, seen = {}, {}
    for _, a in ipairs(type(d.alts) == "table" and d.alts or {}) do
        if not goodId(a) then return nil end
        if not seen[a] and a ~= d.main then seen[a] = true; list[#list + 1] = a end
    end
    if d.main and #list > 0 then return nil end -- an alt has no alts of its own
    if #list > Alts.MAX_ALTS then return nil end
    table.sort(list)
    return (d.main or "0") .. "." .. table.concat(list, ",")
end

function Alts.decode(v)
    if type(v) ~= "string" then return nil end
    local main, rest = v:match("^([^%.]+)%.(.*)$")
    if not main then return nil end
    if main == "0" then main = nil elseif not goodId(main) then return nil end
    local alts, seen = {}, {}
    if rest ~= "" then
        for a in (rest .. ","):gmatch("([^,]*),") do
            if not goodId(a) or seen[a] or a == main then return nil end
            seen[a] = true
            alts[#alts + 1] = a
        end
    end
    if main and #alts > 0 then return nil end
    if #alts > Alts.MAX_ALTS then return nil end
    if not main and #alts == 0 then return nil end -- nothing to say: a tombstone, not a record
    return { main = main, alts = alts }
end

---------------------------------------------------------------------------
-- Own settings (by GUID)
---------------------------------------------------------------------------

local function S() return ns.Share end
local function me() return S() and S().selfAuthor() or nil end

local function db()
    local d = ns.db
    if not d then return nil end
    if type(d.alts) ~= "table" then d.alts = { v = 1 } end
    if type(d.alts.chars) ~= "table" then d.alts.chars = {} end
    return d.alts
end

-- This character's entry: { main = authorId|nil, alts = { [authorId] = true },
-- no = { [authorId] = claim time I said 不是 to } }. nil before the GUID is known.
function Alts.own()
    local d = db()
    local guid = ns.selfGUID and ns.selfGUID()
    if not (d and type(guid) == "string" and guid:match("^Player%-")) then return nil end
    local e = d.chars[guid]
    if type(e) ~= "table" then e = {}; d.chars[guid] = e end
    if e.main ~= nil and not goodId(e.main) then e.main = nil end
    if type(e.alts) ~= "table" then e.alts = {} end
    if type(e.no) ~= "table" then e.no = {} end
    return e
end

local function memberOf(a) return a and S() and S().memberFor(a) or nil end
local function rosterKnown() return ns.Roster and ns.Roster.current() ~= nil end

-- The own value for the share group (nil = nothing to share). Members not in
-- the roster are left out; while the roster is not loaded yet nothing is
-- left out (a login must not withdraw a link).
function Alts.ownValue()
    local e = Alts.own()
    if not e then return nil end
    local check = rosterKnown()
    local main = e.main
    if main and check and not memberOf(main) then main = nil end
    local list = {}
    if not e.main then
        for a in pairs(e.alts) do
            if goodId(a) and (not check or memberOf(a)) then list[#list + 1] = a end
        end
    end
    table.sort(list)
    while #list > Alts.MAX_ALTS do table.remove(list) end
    if not main and #list == 0 then return nil end
    return Alts.encode({ main = main, alts = list })
end

---------------------------------------------------------------------------
-- Links (worked out once per change of the records, the roster or my settings)
---------------------------------------------------------------------------

local cache = { key = nil }
Alts.computed = 0 -- tests and measurements

local function claimOf(a, self)
    if a == self then
        local e = Alts.own()
        if not e then return nil end
        local alts = {}
        if not e.main then for x in pairs(e.alts) do alts[#alts + 1] = x end end
        return { main = e.main, alts = alts }
    end
    local d = S().decoded(a, Alts.GROUP)
    return d
end

local function build()
    local Sh = S()
    local key = string.format("%d|%d|%d|%s", Sh and Sh.version or 0, ns.Roster and ns.Roster.version or 0,
        Alts.version, str(me()))
    if cache.key == key then return cache end
    Alts.computed = Alts.computed + 1
    local c = { key = key, mainOf = {}, altsOf = {}, claims = 0, links = 0 }
    local self = me()
    if not (Sh and Sh.store() and self) then cache = c; return c end
    local authors = {}
    local s = Sh.store()
    for a, groups in pairs(s.rec) do
        if groups[Alts.GROUP] then authors[a] = true; if a ~= self then c.claims = c.claims + 1 end end
    end
    authors[self] = true
    local claims = {}
    for a in pairs(authors) do claims[a] = claimOf(a, self) end
    for a, d in pairs(claims) do
        local m = d and d.main
        local md = m and claims[m]
        if m and m ~= a and md and not md.main and memberOf(a) and memberOf(m) then
            local listed = false
            for _, x in ipairs(md.alts) do if x == a then listed = true; break end end
            if listed then
                c.mainOf[a] = m
                c.altsOf[m] = c.altsOf[m] or {}
                table.insert(c.altsOf[m], a)
                c.links = c.links + 1
            end
        end
    end
    for _, list in pairs(c.altsOf) do
        table.sort(list, function(x, y) return Alts.nameOf(x) < Alts.nameOf(y) end)
    end
    c.claimsBy = claims
    cache = c
    return c
end

function Alts.nameOf(a)
    local m = memberOf(a)
    -- GF-010-E: as the roster (UI.displayName, 0.16.35): my realm's members by name alone.
    if not m then return "?" end
    if ns.UI and ns.UI.displayName then return ns.UI.displayName(m.name) end
    return ns.shortName(m.name)
end

local function authorOfGuid(guid)
    guid = str(guid)
    return guid ~= "" and S() and S().authorOf(guid) or nil
end

-- The confirmed main of a character: { a, guid, name } or nil.
function Alts.mainOf(guid)
    local a = authorOfGuid(guid)
    local m = a and build().mainOf[a]
    if not m then return nil end
    return { a = m, guid = S().guidOf(m), name = Alts.nameOf(m) }
end

-- The confirmed alts of a character: { { a, guid, name }, ... } (never nil).
function Alts.altsOf(guid)
    local a = authorOfGuid(guid)
    local out = {}
    for _, x in ipairs(a and build().altsOf[a] or {}) do
        out[#out + 1] = { a = x, guid = S().guidOf(x), name = Alts.nameOf(x) }
    end
    return out
end

-- One short line for a member's card: 「X 的分身」, 「分身 A、B」 or nil.
Alts.LIST_SHOWN = 3
function Alts.listText(list)
    local names = {}
    for i, x in ipairs(list) do if i <= Alts.LIST_SHOWN then names[#names + 1] = x.name end end
    local t = table.concat(names, ns.L("、"))
    if #list > Alts.LIST_SHOWN then t = t .. ns.Lf(" 等 %d 位", #list) end
    return t
end
function Alts.cardText(guid)
    local m = Alts.mainOf(guid)
    if m then return ns.Lf("%s 的分身", m.name) end
    local list = Alts.altsOf(guid)
    if #list > 0 then return ns.Lf("分身 %s", Alts.listText(list)) end
    return nil
end

-- Members who name me as their main and are not confirmed or turned down:
-- { { a, guid, name, t }, ... }, oldest first.
function Alts.requests()
    local self = me()
    local e = Alts.own()
    local out = {}
    if not (self and e and S().store()) then return out end
    for a, groups in pairs(S().store().rec) do
        local r = groups[Alts.GROUP]
        if r and a ~= self and memberOf(a) and not e.alts[a] then
            local d = S().decoded(a, Alts.GROUP)
            if d and d.main == self and not ((e.no[a] or 0) >= r.t) then
                out[#out + 1] = { a = a, guid = S().guidOf(a), name = Alts.nameOf(a), t = r.t }
            end
        end
    end
    table.sort(out, function(x, y) if x.t ~= y.t then return x.t < y.t end return x.a < y.a end)
    return out
end

-- My own state for the page: kind = "none" | "pending" | "alt" | "main",
-- main = { a, name } (pending / alt), alts (main), requests.
function Alts.mine()
    local e = Alts.own()
    local out = { kind = "none", alts = {}, stale = {}, requests = Alts.requests() }
    if not e then return out end
    if e.main then
        out.main = { a = e.main, name = Alts.nameOf(e.main), inRoster = memberOf(e.main) ~= nil }
        out.kind = build().mainOf[me()] == e.main and "alt" or "pending"
    else
        out.alts = Alts.altsOf(ns.selfGUID())
        if #out.alts > 0 then out.kind = "main" end
        -- My 確認 stays until I 解除 it (a withdrawal under their id cannot
        -- change my settings); one whose link is not standing now is listed
        -- as 「對方已解除」 so it can be cleared. Members who left are not listed.
        local linked = {}
        for _, x in ipairs(out.alts) do linked[x.a] = true end
        for a in pairs(e.alts) do
            if not linked[a] and memberOf(a) then
                out.stale[#out.stale + 1] = { a = a, guid = S().guidOf(a), name = Alts.nameOf(a) }
            end
        end
        table.sort(out.stale, function(x, y) return x.name < y.name end)
        if #out.stale > 0 and out.kind == "none" then out.kind = "kept" end
    end
    return out
end

-- The own page's line: 「沒有」, 「等待 X 確認」, 「X 的分身」, 「分身 A、B」, and
-- 「｜N 位待確認」 when someone names me.
Alts.NONE_TEXT = ns.N_("沒有")
function Alts.mineText(st)
    st = st or Alts.mine()
    local t = ns.L(Alts.NONE_TEXT)
    if st.kind == "pending" then t = ns.Lf("等待 %s 確認", st.main.name)
    elseif st.kind == "alt" then t = ns.Lf("%s 的分身", st.main.name)
    elseif st.kind == "main" then t = ns.Lf("分身 %s", Alts.listText(st.alts)) end
    if #st.requests > 0 then t = t .. ns.Ln("｜%d 位待確認", #st.requests) end
    return t
end

---------------------------------------------------------------------------
-- Changes (my own record goes out at once, like a withdrawal)
---------------------------------------------------------------------------

local listeners = {}
function Alts.onChange(fn) listeners[#listeners + 1] = fn end
local function changed()
    Alts.version = Alts.version + 1
    for _, fn in ipairs(listeners) do pcall(fn) end
end

local function publish()
    local Sh = S()
    if not (Sh and Sh.store()) then return end
    local a = Sh.selfAuthor()
    if not a then return end
    for _, g in ipairs(Sh.observeOwn()) do
        if g == Alts.GROUP then Sh.sendRecord(a, g, true) end
    end
end

-- Can member m (a roster row) be named as my main? true, or false and why:
-- "self", "alt" (already names a main: no chains), "member" (not in the roster),
-- "mine" (I have confirmed alts myself: 解除 them first).
function Alts.canPick(guid)
    local a = authorOfGuid(guid)
    local self = me()
    if not (a and self) then return false, "member" end
    if a == self then return false, "self" end
    if not memberOf(a) then return false, "member" end
    local e = Alts.own()
    if e and next(e.alts) ~= nil then return false, "mine" end -- my 確認 of an alt, standing or kept
    local d = S().decoded(a, Alts.GROUP)
    if d and d.main then return false, "alt" end
    return true
end
Alts.WHY = { self = ns.N_("不能選自己"), alt = ns.N_("對方已經是別人的分身"), member = ns.N_("不在公會名冊"), mine = ns.N_("你已經有分身，先解除"),
    combat = ns.N_("戰鬥中不能改"), main = ns.N_("你自己設定了主要角色"), full = ns.N_("分身已滿 10 位") }
ns.Locale.register(Alts.WHY) -- GF-070-A

-- Name my main (it counts once they confirm). Returns true or false, why.
function Alts.setMain(guid)
    if ns.inCombat() then return false, "combat" end
    local okP, why = Alts.canPick(guid)
    if not okP then return false, why end
    local e = Alts.own()
    local a = authorOfGuid(guid)
    if e.main == a then return true end
    e.main, e.alts = a, {}
    changed()
    publish()
    return true
end

-- Stop naming a main (also withdraws a request that was never confirmed).
function Alts.clearMain()
    if ns.inCombat() then return false, "combat" end
    local e = Alts.own()
    if not (e and e.main) then return false, "none" end
    e.main = nil
    changed()
    publish()
    return true
end

local function clearNotice(a)
    local N = ns.Notify
    if N and N.clear then N.clear(Alts.NOTIFY, function(key) return key:find("|" .. a .. "|", 1, true) ~= nil end) end
end

-- 確認: the member who names me becomes my alt.
function Alts.confirm(guid)
    if ns.inCombat() then return false, "combat" end
    local e = Alts.own()
    local a = authorOfGuid(guid)
    if not (e and a and memberOf(a)) then return false, "member" end
    if e.main then return false, "main" end
    local n = 0
    for _ in pairs(e.alts) do n = n + 1 end
    if not e.alts[a] and n >= Alts.MAX_ALTS then return false, "full" end
    e.alts[a] = true
    e.no[a] = nil
    clearNotice(a)
    changed()
    publish()
    return true
end

-- 不是: this request is turned down (a newer request from them shows again).
function Alts.reject(guid)
    local e = Alts.own()
    local a = authorOfGuid(guid)
    local r = a and S().get(a, Alts.GROUP)
    if not (e and r) then return false, "member" end
    e.no[a] = r.t
    clearNotice(a)
    changed()
    return true
end

-- 解除 one of my alts (they stay turned down until they ask again).
function Alts.removeAlt(guid)
    if ns.inCombat() then return false, "combat" end
    local e = Alts.own()
    local a = authorOfGuid(guid)
    if not (e and a and e.alts[a]) then return false, "none" end
    e.alts[a] = nil
    local r = S().get(a, Alts.GROUP)
    if r then e.no[a] = r.t end
    changed()
    publish()
    return true
end

---------------------------------------------------------------------------
-- Requests become one notice each (業務通知; queued there in combat)
---------------------------------------------------------------------------

-- GF-010-E: the meaning first: the 業務通知 list cuts a long line at its end
-- (a long name), and a click opens the 職工檔案 page with the whole name.
Alts.REQUEST_TEXT = "說是你的分身：%s"
local registered = false
function Alts.notify()
    local N = ns.Notify
    if not (N and N.push) then return 0 end
    if not registered and N.register then
        registered = true
        N.register(Alts.NOTIFY, { onAction = function(entry, key)
            local a = str(entry.key):match("^req|([^|]+)|")
            if not a then return nil end
            if key == "yes" then return (Alts.confirm(S().guidOf(a))) and "done" or nil end
            if key == "no" then return (Alts.reject(S().guidOf(a))) and "done" or nil end
            return nil
        end })
    end
    local n = 0
    for _, r in ipairs(Alts.requests()) do
        local key = "req|" .. r.a .. "|" .. r.t
        if not (N.known and N.known(Alts.NOTIFY, key)) then
            if N.once then N.once(Alts.NOTIFY, key, r.t) end
            N.push({ module = Alts.NOTIFY, key = key, text = string.format(Alts.REQUEST_TEXT, r.name),
                target = { page = "character" },
                actions = { { key = "yes", text = "確認" }, { key = "no", text = "不是" } } })
            n = n + 1
        end
    end
    return n
end

if ns.Share and ns.Share.onUpdate then
    ns.Share.onUpdate(function(a)
        if a == me() then return end
        local Sh = S()
        local r = Sh.store() and Sh.get(a, Alts.GROUP)
        if not r then return end
        local d = Sh.decoded(a, Alts.GROUP)
        if d and d.main == me() then Alts.notify() end
    end)
end

---------------------------------------------------------------------------
-- 同步與診斷
---------------------------------------------------------------------------

function Alts.diagText()
    local st = Alts.mine()
    local c = build()
    local mine
    if st.kind == "pending" then mine = "我的主要角色 " .. st.main.name .. "（等待確認）"
    elseif st.kind == "alt" then mine = "我的主要角色 " .. st.main.name .. "（已確認）"
    elseif st.kind == "main" then mine = string.format("我的分身 %d 位（%s）", #st.alts, Alts.listText(st.alts))
    else mine = "我沒有設定主要角色" end
    return string.format("主分身：%s｜待我確認 %d 位｜收到會友關聯 %d 筆（成立 %d 組）", mine, #st.requests, c.claims, c.links)
end

---------------------------------------------------------------------------
-- Share group (local: GF Sync never uploads it)
---------------------------------------------------------------------------

ns.Share.registerGroup({
    name = "ALTS",
    ["local"] = true,
    tomb = true,
    guard = true,
    guardNone = true, -- nothing set = nothing shared: a value under my id from someone else is a forgery
    match = function(g) return g == Alts.GROUP end,
    encode = function(_, d) return Alts.encode(d) end,
    decode = function(_, v) return Alts.decode(v) end,
    ownGroups = { Alts.GROUP },
    own = function() return Alts.ownValue() end,
    ownValue = function() return Alts.ownValue() end,
})

---------------------------------------------------------------------------
-- The 主分身 window (opened from the own 職工檔案 page)
---------------------------------------------------------------------------

Alts.WINDOW_NAME = "GreenFangToolkit_AltsWindow"
-- GF-010-E (owner 0.16.35 screenshot: 「主分身設定 有重疊」): each row has three
-- columns of fixed width that never meet: the name (one line, cut to "…"
-- with the full name in the row's tooltip), a note of at most five
-- characters, and the buttons at the right edge (a single button takes the
-- rightmost place). The window is 60 px wider than in GF-010-D.
Alts.W, Alts.H = 520, 470
Alts.ROWS, Alts.ROW_H = 7, 36
Alts.COL = { nameX = 6, nameW = 200, noteX = 214, noteW = 100, button = 72, gap = 6, edge = 4 }
-- Notes (at most five characters). 「未收到資料」: nothing of theirs reached
-- this computer yet; it does not mean they have no toolkit (the tooltip says so).
local N_ = ns.N_
Alts.NOTE = { request = N_("待你確認"), alt = N_("你的分身"), kept = N_("對方已解除"), tk = N_("有工具箱"), notk = N_("未收到資料") }
Alts.NOTE_TIP = { notk = N_("還沒收到對方工具箱的資料：可能沒裝，也可能還沒傳到。沒裝的人無法按確認。"),
    request = N_("對方說是你的分身"), kept = N_("對方已解除；按「解除」清掉你的確認") }
Alts.PICK_ASK = N_("把 %s 設為主要角色？對方按確認後才算數")
Alts.CLEAR_ASK = N_("解除和 %s 的主分身關聯")
-- GF-070-A: in English at Locale.init (nothing changes in Chinese).
ns.Locale.register(Alts.NOTE); ns.Locale.register(Alts.NOTE_TIP)
ns.Locale.register(Alts, { "PICK_ASK", "CLEAR_ASK" })

-- What the window lists: requests (確認 / 不是), my alts (解除), and when I may
-- name a main, the members matching the search (選這位). Each entry:
-- { kind = "request" | "alt" | "pick", a, guid, name, note, why }.
function Alts.entries(filter)
    local out = {}
    local st = Alts.mine()
    for _, r in ipairs(st.requests) do
        out[#out + 1] = { kind = "request", a = r.a, guid = r.guid, name = r.name, note = Alts.NOTE.request, noteKey = "request",
            why = st.main and "main" or nil }
    end
    for _, x in ipairs(st.alts) do
        out[#out + 1] = { kind = "alt", a = x.a, guid = x.guid, name = x.name, note = Alts.NOTE.alt }
    end
    for _, x in ipairs(st.stale) do
        out[#out + 1] = { kind = "alt", a = x.a, guid = x.guid, name = x.name, note = Alts.NOTE.kept, noteKey = "kept" }
    end
    if st.kind ~= "none" then return out, 0 end -- naming a main: only without alts (no chains)
    local snap = ns.Roster and ns.Roster.current()
    local picks = {}
    filter = str(filter):lower()
    for _, m in ipairs(snap and snap.members or {}) do
        local name = ns.UI and ns.UI.displayName and ns.UI.displayName(m.name) or ns.shortName(m.name)
        if m.guid and (filter == "" or name:lower():find(filter, 1, true)) and Alts.canPick(m.guid) then
            local tk = ns.Roster.toolkit and ns.Roster.toolkit(m.guid)
            picks[#picks + 1] = { kind = "pick", a = authorOfGuid(m.guid), guid = m.guid, name = name,
                note = tk and Alts.NOTE.tk or Alts.NOTE.notk, noteKey = (not tk) and "notk" or nil, tk = tk ~= nil, online = m.online == true }
        end
    end
    table.sort(picks, function(x, y)
        if x.tk ~= y.tk then return x.tk end
        if x.online ~= y.online then return x.online end
        return x.name < y.name
    end)
    for _, p in ipairs(picks) do out[#out + 1] = p end
    return out, #picks
end

local win
local function rowButtons(row, e)
    local b1, b2 = row.b1, row.b2
    b1:Hide(); b2:Hide()
    b1.tip, b2.tip = nil, nil
    local combat = ns.inCombat()
    local function set(b, text, fn, why)
        b:SetText(text)
        b.gfAction = fn
        b:SetEnabled(not combat and not why)
        b.tip = combat and Alts.WHY.combat or (why and Alts.WHY[why]) or nil
        b:Show()
    end
    if e.kind == "request" then
        set(b1, N_("確認"), function() Alts.confirm(e.guid) end, e.why)
        set(b2, N_("不是"), function() Alts.reject(e.guid) end)
    elseif e.kind == "alt" then
        set(b1, N_("解除"), function()
            ns.Widgets.confirm(ns.Lf(Alts.CLEAR_ASK, e.name), function() Alts.removeAlt(e.guid); Alts.refreshWindow() end)
        end)
    elseif e.kind == "pick" then
        set(b1, N_("選這位"), function()
            ns.Widgets.confirm(ns.Lf(Alts.PICK_ASK, e.name), function() Alts.setMain(e.guid); Alts.refreshWindow() end)
        end)
    end
    -- GF-010-E: one button takes the rightmost place, two sit side by side.
    local C = Alts.COL
    b2:ClearAllPoints(); b2:SetPoint("RIGHT", row, "RIGHT", -C.edge, 0)
    b1:ClearAllPoints()
    if b2:IsShown() then b1:SetPoint("RIGHT", b2, "LEFT", -C.gap, 0) else b1:SetPoint("RIGHT", row, "RIGHT", -C.edge, 0) end
end

-- GF-010-E: the row's tooltip: the full name when it was cut, and what the note means.
function Alts.rowTip(row)
    local e = row.entry
    if not e then return end
    ns.Widgets.rowTip(row)
    GameTooltip:AddLine(e.full or e.name)
    if e.noteKey and Alts.NOTE_TIP[e.noteKey] then GameTooltip:AddLine(Alts.NOTE_TIP[e.noteKey], 0.85, 0.85, 0.85, true) end
    GameTooltip:Show()
end

function Alts.refreshWindow()
    if not (win and win:IsShown()) then return end
    local st = Alts.mine()
    win.status:SetText(ns.Lf("主分身：%s", Alts.mineText(st)))
    local combat = ns.inCombat()
    if st.main then
        win.clear:Show(); win.clear:SetEnabled(not combat)
        win.clear.tip = combat and Alts.WHY.combat or nil
    else
        win.clear:Hide()
    end
    local picking = st.kind == "none"
    if picking then win.search:Show(); win.searchLabel:Show() else win.search:Hide(); win.searchLabel:Hide() end
    local list = Alts.entries(picking and win.search:GetText() or "")
    win.list = list
    for i, row in ipairs(win.rows) do
        local e = list[i]
        row.entry = e
        if e then
            row.name:SetText(e.name)
            row.note:SetText(e.note)
            rowButtons(row, e)
            row:Show()
        else
            row:Hide()
        end
    end
    local extra = #list - Alts.ROWS
    win.more:SetText(extra > 0 and ns.Lf("還有 %d 位，輸入名字找", extra)
        or (#list == 0 and (picking and ns.L("名冊裡沒有可選的人") or "") or ""))
end

function Alts.openWindow()
    if ns.inCombat() then return nil end
    local f = win
    if not f then
        f = ns.popupWindow(Alts.WINDOW_NAME, Alts.W, Alts.H)
        ns.Widgets.draggable(f) -- GF-066-A: drag it; back in place when opened again
        f:SetPoint("CENTER", 0, 40)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        if f.TitleText then f.TitleText:SetText(ns.L("主分身")) end
        f.status = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        f.status:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -48)
        -- GF-010-E: left of 解除; a long name takes a second line (above the search row).
        f.status:SetWidth(Alts.W - 40 - 72 - 12)
        f.status:SetJustifyH("LEFT")
        if f.status.SetWordWrap then f.status:SetWordWrap(true) end
        if f.status.SetMaxLines then f.status:SetMaxLines(2) end
        f.clear = ns.OrdersUI.textButton(f, N_("解除"), function()
            local e = Alts.own()
            if not (e and e.main) then return end
            ns.Widgets.confirm(ns.Lf(Alts.CLEAR_ASK, Alts.nameOf(e.main)), function() Alts.clearMain(); Alts.refreshWindow() end)
        end, 72)
        f.clear:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -42)
        f.searchLabel = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        f.searchLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -92)
        f.searchLabel:SetText(ns.L("選主要角色"))
        f.search = ns.Theme.editBox(f, 220, ns.BUTTON_H)
        f.search:SetPoint("TOPLEFT", f, "TOPLEFT", 130, -86)
        if f.search.SetMaxLetters then f.search:SetMaxLetters(24) end
        f.search:SetScript("OnTextChanged", function() Alts.refreshWindow() end)
        f.rows = {}
        for i = 1, Alts.ROWS do
            local row = CreateFrame("Frame", nil, f)
            row:SetSize(Alts.W - 40, Alts.ROW_H)
            local C = Alts.COL
            row:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -128 - (i - 1) * Alts.ROW_H)
            row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints()
            ns.stripe(row.bg, i)
            row.name = ns.freeText(row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
            row.name:SetPoint("LEFT", row, "LEFT", C.nameX, 0)
            row.name:SetWidth(C.nameW)
            row.name:SetJustifyH("LEFT")
            row.note = ns.freeText(row:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
            row.note:SetPoint("LEFT", row, "LEFT", C.noteX, 0)
            row.note:SetWidth(C.noteW)
            row.note:SetJustifyH("LEFT")
            row:EnableMouse(true)
            row:SetScript("OnEnter", Alts.rowTip)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            local function click(self) if self.gfAction then self.gfAction() end end
            row.b1 = ns.OrdersUI.textButton(row, N_("確認"), click, 72)
            row.b2 = ns.OrdersUI.textButton(row, N_("不是"), click, 72)
            row.b2:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            row.b1:SetPoint("RIGHT", row.b2, "LEFT", -6, 0)
            f.rows[i] = row
        end
        f.more = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        f.more:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -128 - Alts.ROWS * Alts.ROW_H - 6)
        f.close = ns.OrdersUI.textButton(f, N_("關閉"), function() f:Hide() end, 96)
        f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
        f:Hide()
        win = f
        Alts.window = f
    end
    f.search:SetText("")
    f:Show()
    Alts.refreshWindow()
    return f
end

-- Redraw the window and the own page's 主分身 line when records or my settings
-- change (only while they are shown; Character.lua loads before this file).
local function pageShown()
    return ns.ProfileUI and ns.ProfileUI.controls and ns.ProfileUI.controls.altText
        and ns.Framework and ns.Framework.isModuleShown("character")
end
Alts.onChange(function()
    Alts.refreshWindow()
    if pageShown() then ns.ProfileUI.refreshAlts() end
end)
if ns.Share and ns.Share.onUpdate then
    ns.Share.onUpdate(function(a)
        if win and win:IsShown() then Alts.refreshWindow() end
        if a ~= me() and pageShown() and (S().get(a, Alts.GROUP) or (S().store() and (S().store().tomb[a] or {})[Alts.GROUP])) then
            ns.ProfileUI.refreshAlts()
        end
    end)
end
