-- Recommend (GF-006-K; owner 2026-12-02 D-021 「甲」; design
-- docs/research/GF-006-J_ratings.md §2 in the collaboration repo): after a
-- crafting order closes as 成交, the two sides may give each other a 推薦
-- (no bad marks, no words). Shown as 「成交 N 單（M 人）｜推薦 K」 in the
-- recipe pane's crafter tooltip, the roster card and the own 職工檔案 page.
-- Only in game, never uploaded, never used to sort crafters, no ranking and
-- no badges (spec v2.0 §1 item 6, exception D-021).
--
-- Each character states only its own side, in its own GFTKS record (group
-- "CR", local = true, guard = true, guardNone = true, tomb = true; as 主分身
-- AL): its 成交紀錄, one entry per order it closed as 成交 with someone, and
-- on that entry whether it gave the other side a 推薦. The toolkit writes
-- the entry itself when it sees the order 成交 (Orders.maintain); nobody
-- presses anything for that.
--
-- A deal counts (for both) only when BOTH records list the order, each with
-- the other as the other side and opposite roles: nobody can make a deal or
-- a 推薦 alone (as 主分身: Alts.lua). A record under my id that I did not send
-- is not taken and mine goes out again (Share guard, GF-001-D18). Deals
-- between confirmed 主分身 do not count; members not in the roster are left
-- out. A 推薦 counts when given within GIVE_DAYS of the deal.
--
-- Wire value (Recommend.encode): "1;" then entries "/"-separated, each
--   id,other,role,dealt,item,rec,recAt,stars,tags
-- id = order id ([0-9a-z.]); other = the other side's author id; role = "c"
-- (I was the crafter) or "b" (I was the customer); dealt = 成交 time (base
-- 36); item = item id (base 36, "" unknown); rec = "1" (推薦 given) or "";
-- recAt = when (base 36, "" none); stars, tags = reserved (always "" now;
-- 1-5 and "+"-joined tag codes later). More fields after these are ignored
-- (a newer client). "1;" alone = I take part and have no deal yet. Not
-- taking part (不參加評價) = no record (a tombstone, like 主分身).
--
-- Kept in GreenFangToolkitDB.recommend.chars[guid] = { log = { entry... },
-- optOut = true | nil }: at most MAX_ENTRIES entries, none older than
-- KEEP_DAYS (both default values the owner may change).

local _, ns = ...
local str = ns.str

local R = {}
ns.Recommend = R

R.GROUP = "CR"
R.FORMAT = "1"
R.MAX_ENTRIES = 60       -- entries kept per character (newest first)
R.KEEP_DAYS = 365        -- entries older than this are dropped
R.GIVE_DAYS = 30         -- a 推薦 may be given (or given again) this long after the deal
R.UNDO = 5               -- seconds: pressed again within these = 復原
R.DECODE_MAX = 120       -- entries a received record may hold (a newer client may keep more)
R.SLACK = 600            -- seconds of clock difference forgiven on another's 推薦 time
R.DAY = 86400
R.version = 0
R.computed = 0           -- tests and measurements: how often the counts were worked out

local function S() return ns.Share end
local function b36(n) return S().b36(n) end
local function unb36(s) return S().unb36(s) end
local function me() return S() and S().selfAuthor() or nil end
local function now() return S().serverNow() end
local function clock() return ns.num((ns.call(GetTime))) or ns.now() end

local function goodId(a) return type(a) == "string" and a ~= "" and #a <= 40 and a:match("^[%w%-]+$") ~= nil end
local function goodOrder(id) return type(id) == "string" and id ~= "" and #id <= 64 and id:match("^[0-9a-z.]+$") ~= nil end

---------------------------------------------------------------------------
-- Codec (pure)
---------------------------------------------------------------------------

-- { entries = { { id, other, role, dealt, item, rec, recAt, stars, tags } } } -> string.
function R.encode(d)
    if type(d) ~= "table" then return nil end
    local out = {}
    for _, e in ipairs(d.entries or {}) do
        if not (goodOrder(e.id) and goodId(e.other) and (e.role == "c" or e.role == "b") and type(e.dealt) == "number") then
            return nil
        end
        local rec = e.rec and "1" or ""
        out[#out + 1] = table.concat({ e.id, e.other, e.role, b36(math.floor(e.dealt)),
            type(e.item) == "number" and e.item > 0 and b36(math.floor(e.item)) or "",
            rec, (e.rec and type(e.recAt) == "number") and b36(math.floor(e.recAt)) or "", "", "" }, ",")
    end
    return R.FORMAT .. ";" .. table.concat(out, "/")
end

function R.decode(v)
    if type(v) ~= "string" then return nil end
    local ver, body = v:match("^(%d+);(.*)$")
    if not ver or tonumber(ver) < 1 then return nil end
    local entries, byId = {}, {}
    if body ~= "" then
        for item in (body .. "/"):gmatch("([^/]*)/") do
            local f = {}
            for x in (item .. ","):gmatch("([^,]*),") do f[#f + 1] = x end
            if #f < 7 then return nil end
            local e = { id = f[1], other = f[2], role = f[3], dealt = unb36(f[4]) }
            if not (goodOrder(e.id) and goodId(e.other) and (e.role == "c" or e.role == "b") and e.dealt) then return nil end
            if byId[e.id] then return nil end -- one entry per order
            if f[5] ~= "" then e.item = unb36(f[5]); if not e.item then return nil end end
            if f[6] == "1" then
                e.rec = true
                e.recAt = unb36(f[7])
                if not e.recAt then return nil end
            elseif f[6] ~= "" then
                return nil
            end
            local stars = f[8] or ""
            if stars ~= "" then
                local n = tonumber(stars)
                if not (n and n >= 1 and n <= 5 and stars:match("^%d$")) then return nil end
                e.stars = n
            end
            local tags = f[9] or ""
            if tags ~= "" then
                if not tags:match("^[%w+]+$") then return nil end
                e.tags = tags
            end
            entries[#entries + 1] = e
            byId[e.id] = e
            if #entries > R.DECODE_MAX then return nil end
        end
    end
    return { entries = entries, byId = byId }
end

---------------------------------------------------------------------------
-- Own settings and log (by GUID)
---------------------------------------------------------------------------

local function db()
    local d = ns.db
    if not d then return nil end
    if type(d.recommend) ~= "table" then d.recommend = { v = 1 } end
    if type(d.recommend.chars) ~= "table" then d.recommend.chars = {} end
    return d.recommend
end

-- This character's entry { log = { ... }, optOut = true|nil }; nil before the GUID is known.
function R.own()
    local d = db()
    local guid = ns.selfGUID and ns.selfGUID()
    if not (d and type(guid) == "string" and guid:match("^Player%-")) then return nil end
    local e = d.chars[guid]
    if type(e) ~= "table" then e = {}; d.chars[guid] = e end
    if type(e.log) ~= "table" then e.log = {} end
    -- GF-FIX-H style: a damaged entry is dropped, everything else stays.
    for i = #e.log, 1, -1 do
        local x = e.log[i]
        if type(x) ~= "table" or not (goodOrder(x.id) and goodId(x.other) and (x.role == "c" or x.role == "b")
            and type(x.dealt) == "number") then
            table.remove(e.log, i)
        end
    end
    return e
end

function R.participating()
    local e = R.own()
    return e ~= nil and not e.optOut
end

local function findEntry(e, id)
    for _, x in ipairs(e and e.log or {}) do if x.id == id then return x end end
    return nil
end

-- Newest first; nothing older than KEEP_DAYS; at most MAX_ENTRIES. Returns true when something went.
function R.trim(e, t)
    if not e then return false end
    t = t or now()
    local before = #e.log
    local keep = {}
    for _, x in ipairs(e.log) do
        if t - x.dealt <= R.KEEP_DAYS * R.DAY then keep[#keep + 1] = x end
    end
    table.sort(keep, function(x, y)
        if x.dealt ~= y.dealt then return x.dealt > y.dealt end
        return x.id < y.id
    end)
    while #keep > R.MAX_ENTRIES do table.remove(keep) end
    e.log = keep
    return #keep ~= before
end

-- GF-031-B (GF-REVIEW-13 R13-29): the log is kept by character, but each
-- entry belongs to the guild it was made in (gk = Sync.guildKey, local only,
-- never on the wire): only the current guild's go out and are shown, so a
-- character that changed guilds does not send the old guild's order ids
-- and members to the new one. An entry from before (no gk) belongs to the
-- current guild when its other side is on this guild's roster (it is then
-- marked); while the roster is not read yet it is used as before.
local function guildNow()
    return ns.Sync and ns.Sync.guildKey and ns.Sync.guildKey() or nil
end
function R.guildLog(e)
    local out = {}
    if not e then return out end
    local key = guildNow()
    if not key then return out end
    local roster = ns.Roster and ns.Roster.current() ~= nil
    for _, x in ipairs(e.log) do
        if x.gk == key then
            out[#out + 1] = x
        elseif x.gk == nil then
            if not roster then
                out[#out + 1] = x
            elseif S().memberFor(x.other) then
                x.gk = key
                out[#out + 1] = x
            end
        end
    end
    return out
end

-- The own value for the share group (nil = not taking part).
function R.ownValue()
    local e = R.own()
    if not e or e.optOut then return nil end
    R.trim(e)
    return R.encode({ entries = R.guildLog(e) })
end

---------------------------------------------------------------------------
-- Changes
---------------------------------------------------------------------------

local listeners = {}
function R.onChange(fn) listeners[#listeners + 1] = fn end
local function changed()
    R.version = R.version + 1
    for _, fn in ipairs(listeners) do pcall(fn) end
end

-- My record goes out at once (as 主分身), or my withdrawal when I do not take part.
local function publish()
    local Sh = S()
    if not (Sh and Sh.store()) then return end
    local a = Sh.selfAuthor()
    if not a then return end
    for _, g in ipairs(Sh.observeOwn()) do
        if g == R.GROUP then Sh.sendRecord(a, g, true) end
    end
end
R.publish = publish

-- The other side and my role on an order view, or nil.
function R.sideOf(v, self)
    self = self or me()
    if not (v and self) or v.test or (ns.Orders and ns.Orders.isTestId(v.id)) then return nil end
    if v.crafter == self and v.customer and v.customer ~= self then return v.customer, "c" end
    if v.customer == self and v.crafter and v.crafter ~= self then return v.crafter, "b" end
    return nil
end

local function addDeal(e, v, self)
    if findEntry(e, v.id) then return false end
    local other, role = R.sideOf(v, self)
    if not (other and goodOrder(v.id) and goodId(other)) then return false end
    e.log[#e.log + 1] = { id = v.id, other = other, role = role, dealt = math.floor(v.closedAt or v.since or now()),
        item = tonumber(v.item), gk = guildNow() } -- GF-031-B (R13-29)
    return true
end

-- Orders.maintain (and a 推薦 on an order not written yet): every order I am a
-- side of that closed as 成交 gets an entry. views = Orders.all().
function R.observe(views)
    local e = R.own()
    local self = me()
    if not (e and self) or e.optOut then return 0 end
    local n = 0
    for _, v in pairs(views or {}) do
        if v.state == "deal" and addDeal(e, v, self) then n = n + 1 end
    end
    local trimmed = R.trim(e)
    if n > 0 or trimmed then
        changed()
        publish()
    end
    return n
end

-- Give (on = true) or take back (on = false) my 推薦 on order id. Returns true or false, why.
R.WHY = {
    optout = "你選了不參加評價", none = "沒有這張成交的委託", late = "成交超過 30 天，不能再推薦",
    alt = "主分身之間不能互相推薦", other = "對方沒有參加評價，或工具箱還沒更新", member = "對方已不在公會",
}
function R.set(id, on)
    local e = R.own()
    local self = me()
    if not (e and self) then return false, "none" end
    if e.optOut then return false, "optout" end
    local x = findEntry(e, id)
    if not x and ns.Orders then
        local v = ns.Orders.get(id)
        if v and v.state == "deal" and addDeal(e, v, self) then x = findEntry(e, id) end
    end
    if not x then return false, "none" end
    if on then
        local okG, why = R.canGive(x)
        if not okG then return false, why end
        if x.rec then return true end
        x.rec, x.recAt = true, math.floor(now())
    else
        if not x.rec then return true end
        x.rec, x.recAt = nil, nil
    end
    changed()
    publish()
    return true
end

-- May I give a 推薦 on my entry x? (taking one back is always allowed)
function R.canGive(x)
    if not x then return false, "none" end
    if now() - x.dealt > R.GIVE_DAYS * R.DAY then return false, "late" end
    if not S().memberFor(x.other) then return false, "member" end
    if R.sameGroup(me(), x.other) then return false, "alt" end
    if not R.takesPart(x.other) then return false, "other" end
    return true
end

-- Pressed: after UNDO seconds the 推薦 is given (or taken back); pressed
-- again before that = 復原. pending[id] = { on, at (clock) }.
R.pending = {}
function R.toggle(id)
    local p = R.pending[id]
    if p then R.pending[id] = nil; changed(); return "undone" end
    local e = R.own()
    local x = findEntry(e, id)
    local on = not (x and x.rec)
    if on then
        if not x and ns.Orders then
            local v = ns.Orders.get(id)
            if v and v.state == "deal" and e and not e.optOut then addDeal(e, v, me()); x = findEntry(e, id) end
        end
        local okG, why = R.canGive(x)
        if not okG then return "failed", why end
    end
    local mark = { on = on, at = clock() }
    R.pending[id] = mark
    changed()
    ns.after(R.UNDO, function()
        if R.pending[id] ~= mark then return end
        R.pending[id] = nil
        R.set(id, on)
        changed()
    end)
    return "delayed"
end

-- 不參加評價 on / off. Off: my record (and every 推薦 I gave) is withdrawn for
-- everyone; my own list stays on this computer, nothing new is written.
function R.setOptOut(on)
    local e = R.own()
    if not e then return false end
    if (e.optOut == true) == (on == true) then return true end
    e.optOut = on and true or nil
    R.pending = {}
    if not on and ns.Orders then R.observe(ns.Orders.all()) end
    changed()
    publish()
    return true
end

---------------------------------------------------------------------------
-- Counting (worked out once per change of records, roster, 主分身 or my log)
---------------------------------------------------------------------------

local function memberOf(a) return a and S() and S().memberFor(a) or nil end

-- The confirmed main of a character (author id), or the character itself.
function R.groupOf(a)
    local A = ns.Alts
    local m = A and a and A.mainOf(S().guidOf(a)) or nil
    return m and m.a or a
end
function R.sameGroup(a, b)
    if not (a and b) then return false end
    return a == b or R.groupOf(a) == R.groupOf(b)
end

-- Does author a take part (a record of theirs is here, or it is me and I take part)?
function R.takesPart(a)
    if not a then return false end
    if a == me() then return R.participating() end
    return S().get(a, R.GROUP) ~= nil
end
-- Did author a say 不參加評價 (their withdrawal is here)?
function R.optedOut(a)
    if a == me() then local e = R.own(); return e ~= nil and e.optOut == true end
    local s = S().store()
    return s ~= nil and not S().get(a, R.GROUP) and (s.tomb[a] or {})[R.GROUP] ~= nil
end

local cache = { key = nil }
local function logOf(a, self)
    if a == self then
        local e = R.own()
        if not e or e.optOut then return nil end
        local byId = {}
        local list = R.guildLog(e) -- GF-031-B (R13-29)
        for _, x in ipairs(list) do byId[x.id] = x end
        return { entries = list, byId = byId }
    end
    return S().decoded(a, R.GROUP)
end


-- c.deals[a] = { { id, other, role, dealt, item, gave = 推薦 I gave, got = 推薦 they gave } }
-- for every author a, counted deals only. Worked out again only when a CR
-- record (or withdrawal), the roster, 主分身 or my own list changed: the key
-- is a cheap pass over the authors (no decoding), not Share.version (which
-- moves with every record of every group).
local function crKey(s)
    local n, sum = 0, 0
    for a, groups in pairs(s.rec) do
        local r = groups[R.GROUP]
        if r then n = n + 1; sum = (sum + r.t % 65521 * 7 + (tonumber(r.h, 36) or 0)) % 2147483647 end
    end
    for _, tombs in pairs(s.tomb or {}) do
        local t = tombs[R.GROUP]
        if t then n = n + 1; sum = (sum + t % 65521) % 2147483647 end
    end
    return n .. "." .. sum
end
local function build()
    local Sh = S()
    local s = Sh and Sh.store()
    local self = me()
    local key = string.format("%s|%d|%d|%d|%s", s and crKey(s) or "-", ns.Roster and ns.Roster.version or 0,
        ns.Alts and ns.Alts.version or 0, R.version, str(self))
    if cache.key == key then return cache end
    R.computed = R.computed + 1
    local c = { key = key, deals = {}, logs = 0 }
    if not (s and self) then cache = c; return c end
    local logs = {}
    for a, groups in pairs(s.rec) do
        if groups[R.GROUP] and a ~= self and memberOf(a) then logs[a] = logOf(a, self) end
    end
    logs[self] = logOf(self, self)
    -- Once per author: its player (主分身 main) and whether it is in the roster.
    local group, member = {}, {}
    local function groupOfA(a)
        local g = group[a]
        if g == nil then g = R.groupOf(a); group[a] = g end
        return g
    end
    local function inRoster(a)
        local m = member[a]
        if m == nil then m = memberOf(a) ~= nil; member[a] = m end
        return m
    end
    local giveSpan = R.GIVE_DAYS * R.DAY + R.SLACK
    for a, L in pairs(logs) do
        c.logs = c.logs + 1
        local ga = groupOfA(a)
        local list
        for _, x in ipairs(L.entries) do
            local o = logs[x.other]
            local y = o and o.byId[x.id]
            if y and y.other == a and y.role ~= x.role and inRoster(x.other) and groupOfA(x.other) ~= ga then
                if not list then list = {}; c.deals[a] = list end
                list[#list + 1] = { id = x.id, other = x.other, role = x.role, dealt = x.dealt, item = x.item,
                    gave = x.rec == true and type(x.recAt) == "number" and x.recAt <= y.dealt + giveSpan,
                    got = y.rec == true and type(y.recAt) == "number" and y.recAt <= x.dealt + giveSpan }
            end
        end
    end
    cache = c
    return c
end
R.build = build

-- Counts for a member (a roster GUID), the confirmed 主分身 together:
-- { deals, people, recs, recPeople, takesPart, optedOut }.
function R.stats(guid)
    local a = guid and S().authorOf(guid)
    local out = { deals = 0, people = 0, recs = 0, recPeople = 0, takesPart = false, optedOut = false }
    if not a then return out end
    local c = build()
    local main = R.groupOf(a)
    local chars = { main }
    for _, x in ipairs(ns.Alts and ns.Alts.altsOf(S().guidOf(main)) or {}) do chars[#chars + 1] = x.a end
    local seen, people, recPeople = {}, {}, {}
    local anyOut = false
    for _, ch in ipairs(chars) do
        if R.takesPart(ch) then out.takesPart = true elseif R.optedOut(ch) then anyOut = true end
        for _, d in ipairs(c.deals[ch] or {}) do
            if not seen[d.id] then
                seen[d.id] = true
                out.deals = out.deals + 1
                local who = R.groupOf(d.other)
                if not people[who] then people[who] = true; out.people = out.people + 1 end
                if d.got then
                    out.recs = out.recs + 1
                    if not recPeople[who] then recPeople[who] = true; out.recPeople = out.recPeople + 1 end
                end
            end
        end
    end
    out.optedOut = anyOut and not out.takesPart
    return out
end

R.TEXT = { label = "推薦", none = "還沒有成交紀錄", optOut = "不參加評價", stats = "成交 %d 單（%d 人）｜推薦 %d" }
-- One line for tooltips and the card, or nil when there is nothing to say
-- (no counted deal yet, or nothing of theirs known: no toolkit or an older one).
function R.statText(guid)
    local st = R.stats(guid)
    if st.deals > 0 then return string.format(R.TEXT.stats, st.deals, st.people, st.recs) end
    if st.optedOut then return R.TEXT.optOut end
    return nil
end

-- The own 職工檔案 line.
function R.mineText()
    if not R.participating() then return R.TEXT.optOut end
    return R.statText(ns.selfGUID()) or R.TEXT.none
end

---------------------------------------------------------------------------
-- The order list (OrdersUI: the 成交 row of my orders and jobs)
---------------------------------------------------------------------------

R.BUTTON = { recommend = "推薦", recommended = "已推薦", undo = "復原" }
R.HINT = {
    recommend = { "推薦", "這次合作滿意就按：對方的成交紀錄多一個推薦。沒有負評，也不寫字。按了 5 秒內再按一次可以復原；之後隨時可以撤回。" },
    recommended = { "已推薦", "你推薦過對方。再按一次＝撤回推薦（5 秒內再按可以復原）。" },
}
-- What the 成交 row shows for me: nil (nothing) or { name, enabled, why, pendingAt }.
function R.rowButton(v)
    if not (v and v.state == "deal") then return nil end
    local self = me()
    local other = R.sideOf(v, self)
    if not other then return nil end
    local e = R.own()
    if not e or e.optOut then return nil end
    local x = findEntry(e, v.id)
    local p = R.pending[v.id]
    local given = x and x.rec
    if p then given = not p.on end
    if given then
        return { name = "recommended", enabled = true, pendingAt = p and p.at or nil }
    end
    local dealt = (x and x.dealt) or v.closedAt or v.since or now()
    if now() - dealt > R.GIVE_DAYS * R.DAY then return nil end
    local okG, why = R.canGive(x or { id = v.id, other = other, dealt = dealt })
    return { name = "recommend", enabled = okG or p ~= nil, why = (not okG) and why or nil, pendingAt = p and p.at or nil }
end

---------------------------------------------------------------------------
-- The 推薦 window (opened from the own 職工檔案 page)
---------------------------------------------------------------------------

R.WINDOW_NAME = "GreenFangToolkit_RecommendWindow"
R.W, R.H = 600, 470
R.ROWS, R.ROW_H = 7, 36
R.COL = { nameX = 6, nameW = 150, roleX = 162, roleW = 70, dateX = 238, dateW = 70, gotX = 314, gotW = 120, button = 96, edge = 4 }
R.ROLE_TEXT = { c = "我做的", b = "我下的" }
R.GOT_TEXT = { got = "對方推薦你", wait = "對方還沒記到" }
R.GOT_TIP = { wait = "對方的工具箱還沒記到這張單（可能還沒上線、選了不參加評價或還沒更新）。記到之前，這張單不算進成交與推薦。" }

-- My entries for the window, newest first:
-- { id, other, name, role, dealt, gave, got, counted, button = R.rowButton-like }.
function R.entries()
    local e = R.own()
    local out = {}
    if not e then return out end
    local self = me()
    local counted = {}
    for _, d in ipairs(build().deals[self] or {}) do counted[d.id] = d end
    for _, x in ipairs(R.guildLog(e)) do -- GF-031-B (R13-29)
        local d = counted[x.id]
        local m = memberOf(x.other)
        out[#out + 1] = { id = x.id, other = x.other, name = m and (ns.UI and ns.UI.displayName and ns.UI.displayName(m.name) or ns.shortName(m.name)) or "（已離開公會）",
            role = x.role, dealt = x.dealt, gave = x.rec == true, got = d ~= nil and d.got, counted = d ~= nil, left = m == nil }
    end
    table.sort(out, function(p, q) if p.dealt ~= q.dealt then return p.dealt > q.dealt end return p.id < q.id end)
    return out
end

local win
local function dateText(t)
    local okD, s = pcall(date, "%m/%d", t)
    return okD and s or ""
end

local function fillButton(b, x)
    local p = R.pending[x.id]
    local given = x.gave
    if p then given = not p.on end
    b.gfId = x.id
    b.tip = nil
    local enabled = true
    if p then
        b:SetText(R.BUTTON.undo)
    elseif given then
        b:SetText(R.BUTTON.recommended)
        b.tip = R.HINT.recommended[2]
    else
        b:SetText(R.BUTTON.recommend)
        local okG, why = R.canGive(findEntry(R.own(), x.id))
        enabled = okG
        b.tip = okG and R.HINT.recommend[2] or R.WHY[why]
    end
    b:SetEnabled(enabled and R.participating())
    if not R.participating() then b.tip = R.WHY.optout end
    b:Show()
end

function R.rowTip(row)
    local x = row.entry
    if not x then return end
    ns.Widgets.rowTip(row)
    GameTooltip:AddLine(x.name)
    GameTooltip:AddLine((R.ROLE_TEXT[x.role] or "") .. "｜" .. dateText(x.dealt), 0.85, 0.85, 0.85)
    if not x.counted and not x.left then GameTooltip:AddLine(R.GOT_TIP.wait, 0.85, 0.85, 0.85, true) end
    GameTooltip:Show()
end

function R.refreshWindow()
    if not (win and win:IsShown()) then return end
    win.optOut.set(not R.participating())
    win.status:SetText("我：" .. R.mineText())
    local list = R.entries()
    win.list = list
    local pages = math.max(1, math.ceil(#list / R.ROWS))
    win.page = math.min(math.max(1, win.page or 1), pages)
    local first = (win.page - 1) * R.ROWS
    for i, row in ipairs(win.rows) do
        local x = list[first + i]
        row.entry = x
        if x then
            row.name:SetText(x.name)
            row.role:SetText(R.ROLE_TEXT[x.role] or "")
            row.date:SetText(dateText(x.dealt))
            if x.got then row.got:SetText(R.GOT_TEXT.got); ns.setTextColor(row.got, "good")
            elseif not x.counted and not x.left then row.got:SetText(R.GOT_TEXT.wait); row.got:SetTextColor(0.5, 0.5, 0.5)
            else row.got:SetText("") end
            fillButton(row.b, x)
            row:Show()
        else
            row:Hide()
        end
    end
    win.empty:SetText(#list == 0 and (R.participating() and R.TEXT.none or R.TEXT.optOut) or "")
    win.pageText:SetText(pages > 1 and string.format("第 %d / %d 頁", win.page, pages) or "")
    win.prev:SetEnabled(win.page > 1)
    win.next:SetEnabled(win.page < pages)
    if pages > 1 then win.prev:Show(); win.next:Show() else win.prev:Hide(); win.next:Hide() end
end

function R.openWindow()
    local f = win
    if not f then
        f = ns.popupWindow(R.WINDOW_NAME, R.W, R.H)
        f:SetPoint("CENTER", 0, 40)
        f:EnableMouse(true)
        ns.exclusivePopup(f)
        if f.TitleText then f.TitleText:SetText("推薦") end
        f.status = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        f.status:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -48)
        f.status:SetWidth(R.W - 40 - 170)
        f.status:SetJustifyH("LEFT")
        if f.status.SetWordWrap then f.status:SetWordWrap(false) end
        f.optOut = ns.checkBox(f, R.TEXT.optOut, R.W - 180, -42, function(on)
            R.setOptOut(on)
            R.refreshWindow()
        end)
        f.optOut.tip = "勾起來：不記成交紀錄、不能推薦別人，別人也不能推薦你；你給過的推薦一起收回。"
        f.head = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        f.head:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -88)
        f.head:SetText("最近成交（成交後 30 天內可以推薦，撤回不限時間）")
        f.rows = {}
        local C = R.COL
        for i = 1, R.ROWS do
            local row = CreateFrame("Frame", nil, f)
            row:SetSize(R.W - 40, R.ROW_H)
            row:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -114 - (i - 1) * R.ROW_H)
            row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints()
            ns.stripe(row.bg, i)
            local function text(x, w, font)
                local fs = ns.freeText(row:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT))
                fs:SetPoint("LEFT", row, "LEFT", x, 0)
                fs:SetWidth(w)
                fs:SetJustifyH("LEFT")
                if fs.SetWordWrap then fs:SetWordWrap(false) end
                return fs
            end
            row.name = text(C.nameX, C.nameW)
            row.role = text(C.roleX, C.roleW)
            row.date = text(C.dateX, C.dateW)
            row.got = text(C.gotX, C.gotW)
            row:EnableMouse(true)
            row:SetScript("OnEnter", R.rowTip)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.b = ns.OrdersUI.textButton(row, R.BUTTON.recommend, function(self)
                if self.gfId then R.toggle(self.gfId); R.refreshWindow() end
            end, C.button)
            row.b:SetPoint("RIGHT", row, "RIGHT", -C.edge, 0)
            f.rows[i] = row
        end
        f.empty = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        f.empty:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -122)
        f.prev = ns.OrdersUI.textButton(f, "上一頁", function() f.page = (f.page or 1) - 1; R.refreshWindow() end, 96)
        f.prev:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 16)
        f.next = ns.OrdersUI.textButton(f, "下一頁", function() f.page = (f.page or 1) + 1; R.refreshWindow() end, 96)
        f.next:SetPoint("LEFT", f.prev, "RIGHT", 8, 0)
        f.pageText = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        f.pageText:SetPoint("LEFT", f.next, "RIGHT", 12, 0)
        f.close = ns.OrdersUI.textButton(f, "關閉", function() f:Hide() end, 96)
        f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
        f:Hide()
        win = f
        R.window = f
    end
    f.page = 1
    f:Show()
    R.refreshWindow()
    return f
end

---------------------------------------------------------------------------
-- Share group (local: GF Sync never uploads it)
---------------------------------------------------------------------------

ns.Share.registerGroup({
    name = "RECOMMEND",
    ["local"] = true,
    tomb = true,
    guard = true,
    guardNone = true, -- 不參加評價 = nothing shared: a value under my id from someone else is a forgery
    match = function(g) return g == R.GROUP end,
    encode = function(_, d) return R.encode(d) end,
    decode = function(_, v) return R.decode(v) end,
    ownGroups = { R.GROUP },
    own = function() return R.ownValue() end,
    ownValue = function() return R.ownValue() end,
})

-- Redraw what shows the counts (only while shown).
local function pageShown()
    return ns.ProfileUI and ns.ProfileUI.controls and ns.ProfileUI.controls.recText
        and ns.Framework and ns.Framework.isModuleShown("character")
end
local function redraw()
    R.refreshWindow()
    if pageShown() and ns.ProfileUI.refreshRecommend then ns.ProfileUI.refreshRecommend() end
    if ns.OrdersUI and ns.OrdersUI.refresh and ns.Framework and ns.Framework.isModuleShown("orders") then
        pcall(ns.OrdersUI.refresh)
    end
end
R.onChange(redraw)
if ns.Share and ns.Share.onUpdate then
    ns.Share.onUpdate(function(a)
        if a == me() then return end
        if (win and win:IsShown()) or pageShown() then
            local s = S().store()
            if S().get(a, R.GROUP) or (s and (s.tomb[a] or {})[R.GROUP]) then
                R.refreshWindow()
                if pageShown() and ns.ProfileUI.refreshRecommend then ns.ProfileUI.refreshRecommend() end
            end
        end
    end)
end

---------------------------------------------------------------------------
-- 同步與診斷
---------------------------------------------------------------------------

function R.diagText()
    local c = build()
    local e = R.own()
    local mine = (e and e.optOut) and R.TEXT.optOut or string.format("我的成交紀錄 %d 筆", #R.guildLog(e))
    return string.format("推薦：%s｜收到會友成交紀錄 %d 份", mine, math.max(0, c.logs - ((e and not e.optOut) and 1 or 0)))
end
