-- GuildThanks (GF-049-A, owner 2026-12-21, D-035): 感謝名單. When what one
-- character has put into the guild bank adds up to a threshold (TH.TIERS),
-- the toolkit says thanks: a 業務通知 on each computer and a row on the 感謝名單
-- page. Never a chat message. No rank, no amounts: only the threshold reached.
--
-- Counted: deposits (kind d) with a name. Withdrawals and repairs are not
-- taken off; 公會獎勵 has no name. Per character name (the bank gives no id): a
-- renamed character starts again, somebody who comes back goes on.
--
-- Adding up (this computer): the recent log + hist.arch + hist.mon of
-- GuildBank.lua. A month with totals (hist.mon) is taken from them alone:
-- freeze() counted the recent lines of that month too. The archive is up to
-- 40,000 lines, so it is read TH.LINES lines a frame, never in combat, and a
-- month's sums are kept: only what was appended is read again. What was
-- reached is saved (thanks.got) and never goes down.
--
-- Agreeing: computers have different histories (GB shares 20 lines), so the
-- results are shared: whoever knows of a threshold nobody has shared yet says
-- so, the highest wins (then the earlier hour, then the smaller author id).
-- The one who has just read the bank says it first; the others wait
-- TH.WAIT + their slot * TH.SLOT seconds and stay silent when it is there.
--
-- Share groups (GUILD only, local = true: GF Sync does not upload them):
--   GT1 .. GT8  by a hash of the name, so one new name resends one part:
--               1;<since>;<items>
--                 since  hour (server time / 3600, b36) of the author's
--                        oldest gold record
--                 items  <gold b36>,<hour b36>,<d|m>,<name> joined by "/"
--                        (d: about that day; m: only the month is known);
--                        at most TH.MAX_ITEMS
--   GTN         1;1 the author does not want to be listed, 1;0 does again
--   GTH         1;<name>/<name>/... names the guild master hides
-- At most TH.MAX_VALUE bytes; longer is refused before parsing. A record
-- counts only while its author is in the roster, a name is shown only while
-- it is in the roster. A member could send a false threshold for a member:
-- the page says whose toolkit it came from and the guild master can hide it.
-- 0.16.63 and older do not know the groups: not stored, not relayed.

local _, ns = ...

local TH = {}
ns.GuildThanks = TH

TH.TIERS = { 10, 30, 50, 100, 150, 200, 300, 500, 1000 } -- gold
TH.COPPER = 10000
TH.GROUP, TH.OUT_GROUP, TH.HIDE_GROUP = "GT", "GTN", "GTH"
TH.PARTS = 8
TH.MAX_VALUE, TH.MAX_ITEMS, TH.MAX_HIDDEN = 1600, 60, 40
TH.LINES = 400            -- archive lines read in one frame
TH.RUN_DELAY = 5          -- seconds after the bank data changed
TH.LOGIN_DELAY = 30       -- after the share login
TH.SETTLE = 180           -- after the share login: the others' records come first
TH.WAIT, TH.SLOT, TH.SLOTS = 300, 20, 60
TH.READER = 600           -- I read the bank myself this recently: I say it first
TH.READER_WAIT = 5
TH.NEWS_HOURS = 14 * 24   -- older than this: only in the list
TH.NOTICE_MAX = 3         -- more at once are one notice
TH.NOTIFY = "bank_thanks"
TH.TEXT = {
    one = "感謝 %s！公會捐款累積達到 %d 金",
    me = "感謝你！你的公會捐款累積達到 %d 金",
    many = "有 %d 位會友的公會捐款累積達到新門檻，謝謝大家，名字在感謝名單",
}

local stats = { runs = 0, lines = 0, frames = 0, published = 0, covered = 0, rejected = 0, notices = 0, silent = 0 }
TH.stats = stats
TH.version = 0

local GB = ns.GuildBank
local b36, unb36 = ns.Share.b36, ns.Share.unb36
local function S() return ns.Share end
local function hourNow() return math.floor(S().serverNow() / 3600) end

local function groupPart(g) return type(g) == "string" and tonumber(g:match("^GT([1-8])$")) or nil end
function TH.keyOf(name) return ns.keyName(ns.shortName(name)) end
function TH.partOf(key) return S().bucketOf(key) % TH.PARTS + 1 end

-- The highest threshold an amount of gold reaches, or nil.
function TH.tierOf(gold)
    local best
    for _, x in ipairs(TH.TIERS) do if gold >= x then best = x end end
    return best
end

---------------------------------------------------------------------------
-- Saved: GreenFangToolkitDB.guildBank.guilds[<key>].thanks (this computer)
--   got    { [name key] = { n = name, k = gold, h = hour, m = 1? } }
--   from   hour of the oldest gold record ever seen here
--   seen   { [name key] = gold already announced (or known at the start) }
--   since  hour the announcing began here: what is older is never announced
--   hide   the guild master's last GTH value seen
---------------------------------------------------------------------------

local function data(g)
    g = g or GB.guildData()
    if not g then return nil end
    if type(g.thanks) ~= "table" then g.thanks = {} end
    local L = g.thanks
    if type(L.got) ~= "table" then L.got = {} end
    if type(L.seen) ~= "table" then L.seen = {} end
    return L
end
TH.data = data

---------------------------------------------------------------------------
-- Wire values (pure)
---------------------------------------------------------------------------

local function goodHour(h) return h ~= nil and h * 3600 >= S().EPOCH and h * 3600 <= S().serverNow() + S().FUTURE end

-- list = { { n, k, h, m }, ... }: the latest first; what does not fit is left out.
function TH.encode(since, list)
    table.sort(list, function(x, y) if x.h ~= y.h then return x.h > y.h end return x.n < y.n end)
    local v, n = "1;" .. b36(since) .. ";", 0
    for _, e in ipairs(list) do
        local item = (n > 0 and "/" or "") .. b36(e.k) .. "," .. b36(e.h) .. "," .. (e.m and "m" or "d") .. "," .. GB.cleanName(e.n)
        if n >= TH.MAX_ITEMS or #v + #item > TH.MAX_VALUE then break end
        v, n = v .. item, n + 1
    end
    return v, n
end

-- -> { since, e = { [name key] = { n, k, h, m } }, n } or nil (anything malformed).
function TH.decode(v)
    if type(v) ~= "string" or #v > TH.MAX_VALUE then return nil end
    local since, body = v:match("^1;([0-9a-z]+);([^;]*)$")
    since = since and unb36(since)
    if not goodHour(since) then return nil end
    local d = { since = since, e = {}, n = 0 }
    if body == "" then return d end
    for item in (body .. "/"):gmatch("([^/]*)/") do
        local k, h, p, n = item:match("^([0-9a-z]+),([0-9a-z]+),([dm]),([^,;/]+)$")
        k, h = k and unb36(k), h and unb36(h)
        -- A later version may have other thresholds: taken as the one below.
        k = k and k <= 1000000 and TH.tierOf(k)
        if not k or not goodHour(h) or n ~= GB.cleanName(n) then return nil end
        local key = TH.keyOf(n)
        d.n = d.n + 1
        if key == "" or d.e[key] or d.n > TH.MAX_ITEMS then return nil end
        d.e[key] = { n = n, k = k, h = h, m = p == "m" and 1 or nil }
    end
    return d
end

function TH.decodeHidden(v)
    if type(v) ~= "string" or #v > TH.MAX_VALUE then return nil end
    local body = v:match("^1;([^;]*)$")
    if not body then return nil end
    local d = { names = {}, set = {} }
    if body == "" then return d end
    for n in (body .. "/"):gmatch("([^/]*)/") do
        local key = TH.keyOf(n)
        if key == "" or n ~= GB.cleanName(n) or d.set[key] or #d.names >= TH.MAX_HIDDEN then return nil end
        d.set[key] = true
        d.names[#d.names + 1] = n
    end
    return d
end

---------------------------------------------------------------------------
-- Everybody's records
---------------------------------------------------------------------------

-- name key -> author id of the roster's members; nil before the roster is here.
local rosterFor, rosterKeys
local function roster()
    local snap = ns.Roster.current()
    if not snap then return nil end
    if rosterFor ~= snap then
        local t = {}
        for _, m in ipairs(snap.members) do t[TH.keyOf(m.name)] = m.guid and S().authorOf(m.guid) or true end
        rosterFor, rosterKeys = snap, t
    end
    return rosterKeys
end

-- Does x win over y (the highest, then the earlier, then the smaller author)?
local function wins(x, y)
    if x.k ~= y.k then return x.k > y.k end
    if x.h ~= y.h then return x.h < y.h end
    return x.a < y.a
end

-- { other = best of the others, mine = my own records, out = { [author] =
-- true }, since = the earliest hour any of them goes back to }.
local sharedCache = {}
local function shared()
    local s = S().store()
    local out = { other = {}, mine = {}, out = {} }
    if not s then return out end
    local key = TH.version .. "|" .. tostring(ns.Roster.version) .. "|" .. tostring(s) .. "|" .. tostring(S().selfAuthor())
    if sharedCache.key == key then return sharedCache.v end
    local me = S().selfAuthor()
    for a, groups in pairs(s.rec) do
        local member
        for part = 0, TH.PARTS do
            local g = part == 0 and TH.OUT_GROUP or TH.GROUP .. part
            if groups[g] then
                if member == nil then member = a == me or S().memberFor(a) ~= nil end
                local d = member and S().decoded(a, g)
                if d and part == 0 then
                    if d.out then out.out[a] = true end
                elseif d and d.n > 0 then
                    if not out.since or d.since < out.since then out.since = d.since end
                    for k, e in pairs(d.e) do
                        if a == me then out.mine[k] = { n = e.n, k = e.k, h = e.h, m = e.m, a = a }
                        else
                            local x, b = { n = e.n, k = e.k, h = e.h, m = e.m, a = a }, out.other[k]
                            if not b or wins(x, b) then out.other[k] = x end
                        end
                    end
                end
            end
        end
    end
    sharedCache = { key = key, v = out }
    return out
end

-- The names the guild master hides; unknown (a new master has said nothing
-- yet): the last ones seen stay.
function TH.hidden()
    local L = data()
    if not L then return { names = {}, set = {} } end
    local leaderA = ns.Bank.rosterLeader()
    local rec = leaderA and S().get(leaderA, TH.HIDE_GROUP)
    if rec and TH.decodeHidden(rec.v) then L.hide = rec.v end
    return TH.decodeHidden(L.hide) or { names = {}, set = {} }
end

function TH.optedOut()
    local me = S().selfAuthor()
    return me ~= nil and shared().out[me] == true
end

-- What is known: { rows = { { key, n, k, h, m, by, own, hidden } } the latest
-- first, since = hour, ready = the roster is here }. A shared threshold stands
-- above my own adding up unless mine is higher, so every computer with the
-- same records shows the same. Hidden rows are only in the guild master's.
local viewCache = {}
function TH.view()
    local L, r = data(), roster()
    if not L or not r then return { rows = {}, ready = false } end
    local hide = TH.hidden()
    local master = ns.Bank.canManage()
    local key = table.concat({ TH.version, tostring(ns.Roster.version), tostring(L), tostring(L.hide), tostring(master), tostring(L.from) }, "|")
    if viewCache.key == key and viewCache.roster == r then return viewCache.v end
    local sh, me = shared(), S().selfAuthor()
    local best = {}
    for _, src in ipairs({ sh.other, sh.mine }) do
        for k, e in pairs(src) do if not best[k] or wins(e, best[k]) then best[k] = e end end
    end
    for k, e in pairs(L.got) do
        if not best[k] or e.k > best[k].k then best[k] = { n = e.n, k = e.k, h = e.h, m = e.m, a = me } end
    end
    local v = { rows = {}, facts = best, ready = true, since = L.from }
    if sh.since and (not v.since or sh.since < v.since) then v.since = sh.since end
    for k, e in pairs(best) do
        local a = r[k]
        if a and not sh.out[a] and (master or not hide.set[k]) then
            local m = S().memberFor(e.a)
            v.rows[#v.rows + 1] = { key = k, n = e.n, k = e.k, h = e.h, m = e.m, own = e.a == me,
                by = ns.shortName(m and m.name or ns.str(ns.Data.player().name)), hidden = hide.set[k] or nil }
        end
    end
    table.sort(v.rows, function(x, y) if x.h ~= y.h then return x.h > y.h end return x.key < y.key end)
    viewCache = { key = key, roster = r, v = v }
    return v
end

local function changed()
    TH.version = TH.version + 1
    if TH.onChanged then TH.onChanged() end
    ns.coalesce("guildthanks-check", 2, TH.check)
end

function TH.dateText(e)
    if e.m then return GB.monthText(GB.monthOf(e.h * 3600)) .. "左右" end
    return "約 " .. TH.dayText(e.h)
end
function TH.dayText(h)
    local okD, s = pcall(date, "%Y/%m/%d", h * 3600 + 1800)
    return okD and s or ""
end

---------------------------------------------------------------------------
-- Adding up (a few lines a frame)
---------------------------------------------------------------------------

local months, monthsOf = {}, nil -- [M] = { s, pos, sums, names, min }: one month's string as far as read
local job, again, waiting, tries = nil, false, false, 0
function TH.resetCache() months, monthsOf, job, again = {}, nil, nil, false end

-- Read on in a month's string; f(name, amount, t, p) for each deposit with a
-- name. Returns how many lines were read.
local function read(c, budget, f)
    local s, pos, n = c.s, c.pos, 0
    while pos <= #s and n < budget do
        local e = s:find("/", pos, true) or #s + 1
        if s:byte(pos) == 100 then -- "d"
            local t, p, a, name = s:match("^d,([0-9a-z]+),([0-9a-z]+),([0-9a-z]+),([^,;/]+)", pos)
            if name then f(name, unb36(a), unb36(t), unb36(p)) end
        end
        if c.first then
            local t = s:match("^%a,([0-9a-z]+),", pos)
            t = t and unb36(t)
            if t and (not c.min or t < c.min) then c.min = t end
        end
        pos, n = e + 1, n + 1
    end
    c.pos = pos
    stats.lines = stats.lines + n
    return n
end

local function add(sums, names, name, a)
    local k = TH.keyOf(name)
    sums[k], names[k] = (sums[k] or 0) + a, name
end

local function atMonth(M) return math.floor((GB.monthStart(M) + 14 * GB.DAY) / 3600) end

-- One frame of work. Returns true when the job is done.
local function step(j)
    local g, h = j.g, GB.histOf(j.g) or { arch = {}, mon = {} }
    local budget = TH.LINES
    -- 1. Each month's sums.
    while j.stage == 1 and budget > 0 do
        local M = j.list[j.i]
        if not M then j.stage = 2; break end
        local mon, s = h.mon[M], h.arch[M]
        local c = months[M]
        if type(mon) == "string" then
            if not c or c.mon ~= mon then
                c = { mon = mon, sums = {}, names = {}, min = GB.monthStart(M) }
                for name, kinds in pairs((GB.decodeTotals(mon) or { names = {} }).names) do
                    if kinds.d then add(c.sums, c.names, name, kinds.d.s) end
                end
                months[M] = c
                budget = 0
            end
        elseif type(s) == "string" then
            if not c or c.mon or (c.s ~= s and s:sub(1, #c.s + 1) ~= c.s .. "/") then
                c = { s = s, pos = 1, sums = {}, names = {}, first = j.i == 1 }
                months[M] = c
            end
            c.s = s -- appended: what is new is after c.pos
            budget = budget - read(c, budget, function(name, a) add(c.sums, c.names, name, a) end)
            if c.pos <= #s then return false end
        else
            c, months[M] = nil, nil
        end
        if c then
            j.used[M] = { c = c, s = c.s, sums = c.sums }
            for k, a in pairs(c.sums) do
                j.total[k], j.name[k] = (j.total[k] or 0) + a, c.names[k]
                budget = budget - 0.2
            end
            if c.min and (not j.min or c.min < j.min) then j.min = c.min end
        end
        j.i = j.i + 1
    end
    -- 2. The recent log, then who has reached something new.
    if j.stage == 2 then
        if budget < TH.LINES then return false end
        local last
        for M in pairs(h.mon) do if GB.validMonth(M) and (not last or M > last) then last = M end end
        local lastEnd = last and GB.monthStart(GB.nextMonth(last)) or 0
        for _, e in ipairs(g.log or {}) do
            if not j.min or e.t < j.min then j.min = e.t end
            if e.k == "d" and e.n ~= "" and not (e.t < lastEnd and GB.frozen(g, GB.monthOf(e.t))) then
                local k = TH.keyOf(e.n)
                j.total[k], j.name[k] = (j.total[k] or 0) + e.a, e.n
                j.log[k] = j.log[k] or {}
                table.insert(j.log[k], { t = e.t, p = e.p, a = e.a })
            end
        end
        local L = data(g)
        for k, a in pairs(j.total) do
            local tier = TH.tierOf(a / TH.COPPER)
            if tier and tier > (L.got[k] and L.got[k].k or 0) then j.want[#j.want + 1] = { key = k, k = tier } end
        end
        j.stage, j.i, j.need = 3, 1, {}
        return false
    end
    -- 3. In which month each of them got there.
    while j.stage == 3 and budget > 0 do
        local w = j.want[j.i]
        if not w then
            j.stage, j.i, j.mlist = 4, 1, {}
            for M in pairs(j.need) do j.mlist[#j.mlist + 1] = M end
            break
        end
        w.goal = w.k * TH.COPPER
        w.lines, w.sum = {}, 0
        local byMonth = {}
        for _, e in ipairs(j.log[w.key] or {}) do
            local M = GB.monthOf(e.t)
            byMonth[M] = byMonth[M] or { sum = 0 }
            byMonth[M].sum = byMonth[M].sum + e.a
            table.insert(byMonth[M], e)
        end
        local list = {}
        for M in pairs(byMonth) do list[#list + 1] = M end
        for _, M in ipairs(j.list) do if not byMonth[M] and j.used[M] then list[#list + 1] = M end end
        table.sort(list)
        for _, M in ipairs(list) do
            local u, b = j.used[M], byMonth[M]
            local sum = (u and u.sums[w.key] or 0) + (b and b.sum or 0)
            if w.sum + sum >= w.goal then
                if b then for _, e in ipairs(b) do table.insert(w.lines, e) end end
                if u and not u.s then w.h, w.m = atMonth(M), 1 -- only totals are left
                elseif u and u.sums[w.key] then
                    j.need[M] = j.need[M] or {}
                    j.need[M][w.key] = w
                end
                break
            end
            w.sum = w.sum + sum
        end
        budget = budget - 10
        j.i = j.i + 1
    end
    -- 4. The lines of those months, for the day.
    while j.stage == 4 and budget > 0 do
        local M = j.mlist[j.i]
        if not M then j.stage, j.i = 5, 1; break end
        j.c = j.c or { s = j.used[M].s, pos = 1 }
        local need = j.need[M]
        budget = budget - read(j.c, budget, function(name, a, t, p)
            local w = need[TH.keyOf(name)]
            if w then table.insert(w.lines, { t = t, p = p, a = a }) end
        end)
        if j.c.pos <= #j.c.s then return false end
        j.c = nil
        j.i = j.i + 1
    end
    -- 5. Kept.
    while j.stage == 5 and budget > 0 do
        local w = j.want[j.i]
        if not w then j.stage = 6; break end
        if not w.h then
            table.sort(w.lines, function(x, y) return x.t < y.t end)
            local at
            for _, e in ipairs(w.lines) do
                at, w.sum = e, w.sum + e.a
                if w.sum >= w.goal then break end
            end
            if at then w.h, w.m = math.floor(at.t / 3600), at.p > 3 * GB.DAY and 1 or nil end
        end
        if w.h then
            data(g).got[w.key] = { n = j.name[w.key], k = w.k, h = math.max(math.ceil(S().EPOCH / 3600), math.min(hourNow(), w.h)), m = w.m }
            j.new = true
        end
        budget = budget - 10 - #w.lines
        j.i = j.i + 1
    end
    return j.stage == 6
end

local function tick()
    local j = job
    if not j then return end
    if ns.inCombat() then job, waiting = nil, true; return end -- begun again after combat
    if GB.guildData() ~= j.g then job = nil; return end
    stats.frames = stats.frames + 1
    if not step(j) then return ns.after(0, tick) end
    job = nil
    local L = data(j.g)
    if j.min then
        local from = math.max(math.ceil(S().EPOCH / 3600), math.floor(j.min / 3600))
        if not L.from or from < L.from then L.from = from; j.new = true end
    end
    TH.counted = j.g
    if j.new then changed() else ns.coalesce("guildthanks-check", 2, TH.check) end
    if again then again = false; TH.dirty() end
end

function TH.run()
    if job then again = true; return "again" end
    if ns.inCombat() then waiting = true; return "combat" end
    local g = GB.guildData()
    if not g then
        -- The guild's name is not here yet: a few more tries.
        if ns.guildState() == "loading" and tries < 10 then
            tries = tries + 1
            ns.coalesce("guildthanks-run", TH.LOGIN_DELAY, TH.run)
        end
        return "none"
    end
    if monthsOf ~= g then months, monthsOf = {}, g end
    local set, list = {}, {}
    local h = GB.histOf(g)
    for _, t in ipairs(h and { h.arch, h.mon } or {}) do
        for M in pairs(t) do if GB.validMonth(M) and not set[M] then set[M] = true; list[#list + 1] = M end end
    end
    table.sort(list)
    for M in pairs(months) do if not set[M] then months[M] = nil end end
    stats.runs = stats.runs + 1
    job = { g = g, list = list, i = 1, stage = 1, used = {}, total = {}, name = {}, log = {}, want = {} }
    ns.after(0, tick)
    return "started"
end
function TH.running() return job ~= nil end

-- The gold log changed (GuildBank tells).
function TH.dirty()
    if TH.loginAt then ns.coalesce("guildthanks-run", TH.RUN_DELAY, TH.run) end
end

---------------------------------------------------------------------------
-- Sharing what nobody has shared
---------------------------------------------------------------------------

function TH.settled() return TH.loginAt ~= nil and ns.now() - TH.loginAt >= TH.SETTLE end

-- My value of one part now, and whether it has to go out.
function TH.plan(part)
    local L, r = data(), roster()
    if not L or not r then return nil, false end
    local sh = shared()
    local list, need = {}, false
    local function look(k)
        if TH.partOf(k) ~= part then return end
        local had, got, o = sh.mine[k], L.got[k], sh.other[k]
        if not r[k] or sh.out[r[k]] then
            if had and r[k] then need = true end -- does not want to be listed: out of my record too
            return
        end
        local e = (had and not (got and got.k > had.k)) and had or got
        if not o or o.k < e.k then
            list[#list + 1] = e
            if e ~= had then need = true end
        elseif e == had and wins(had, o) then
            list[#list + 1] = e
        end
    end
    for k in pairs(L.got) do look(k) end
    for k in pairs(sh.mine) do if not L.got[k] then look(k) end end
    if not need then return nil, false end
    local v = TH.encode(L.from or hourNow(), list)
    local rec = S().get(S().selfAuthor(), TH.GROUP .. part)
    return v, not (rec and rec.v == v)
end

-- Seconds I wait for somebody else to say it first: the online members in an
-- order that is the same on every computer and changes with the part and day.
function TH.waitFor(part)
    local g, now = GB.guildData(), S().serverNow()
    if g and g.logAt and now - g.logAt < TH.READER then return TH.READER_WAIT end
    local snap, me = ns.Roster.current(), S().selfAuthor()
    local salt = "|" .. part .. "|" .. math.floor(now / GB.DAY)
    local mine, rank = S().hash(ns.str(me) .. salt), 0
    for _, m in ipairs(snap and snap.members or {}) do
        local a = m.online and m.guid and S().authorOf(m.guid)
        if a and a ~= me and S().hash(a .. salt) < mine then rank = rank + 1 end
    end
    return TH.WAIT + (rank % TH.SLOTS) * TH.SLOT
end

local pending = {}
function TH.publish(part)
    local v, need = TH.plan(part)
    if not need then stats.covered = stats.covered + 1; return "covered" end
    local r = S().ownRecord(TH.GROUP .. part, v, true)
    if r == "stored" then stats.published = stats.published + 1 end
    return r
end

-- After the adding up and after records came: what to announce, what to send.
function TH.check()
    if not data() or not TH.loginAt then return "none" end
    if not TH.settled() then
        ns.coalesce("guildthanks-settle", math.max(1, TH.SETTLE - (ns.now() - TH.loginAt)), TH.check)
        return "wait"
    end
    if TH.counted ~= GB.guildData() then return "counting" end
    TH.announce()
    for part = 1, TH.PARTS do
        if not pending[part] and select(2, TH.plan(part)) then
            pending[part] = true
            ns.after(TH.waitFor(part), function() pending[part] = nil; TH.publish(part) end)
        end
    end
    return "ok"
end

---------------------------------------------------------------------------
-- 業務通知: each name and threshold once on this computer; several at once
-- are the highest. The first time (new, updated, reinstalled) everything
-- known is taken as old news.
---------------------------------------------------------------------------

function TH.announce()
    local L, v = data(), TH.view()
    if not v.ready then return 0 end
    local first = not L.since
    if first then L.since = hourNow() end
    local shown = {}
    for _, e in ipairs(v.rows) do if not e.hidden then shown[e.key] = e end end
    local news = {}
    for k, e in pairs(v.facts) do
        if e.k > (tonumber(L.seen[k]) or 0) then
            L.seen[k] = e.k
            if not first and shown[k] and not e.m and e.h >= L.since and hourNow() - e.h <= TH.NEWS_HOURS then news[#news + 1] = shown[k]
            else stats.silent = stats.silent + 1 end
        end
    end
    if #news == 0 then return 0 end
    table.sort(news, function(x, y) if x.h ~= y.h then return x.h < y.h end return x.key < y.key end)
    local target = { page = "guildbank", tab = "guildthanks", id = "thanks" } -- GF-063-A: its own page (was page "bank")
    local me = TH.keyOf(ns.str(ns.Data.player().name))
    local r, mine = roster(), S().selfAuthor()
    stats.notices = stats.notices + 1
    if #news > TH.NOTICE_MAX then
        ns.Notify.push({ module = TH.NOTIFY, key = "many|" .. hourNow(), text = string.format(TH.TEXT.many, #news), target = target })
        return #news
    end
    for _, e in ipairs(news) do
        local self = e.key == me or r[e.key] == mine
        ns.Notify.push({ module = TH.NOTIFY, key = e.key .. "|" .. e.k, target = target,
            text = self and string.format(TH.TEXT.me, e.k) or string.format(TH.TEXT.one, e.n, e.k) })
    end
    return #news
end

---------------------------------------------------------------------------
-- 不要列出我 (anybody, for themselves) and 隱藏 (the guild master). Both are
-- undone with the same button.
---------------------------------------------------------------------------

TH.RESULT = { ok = "已更新", same = "沒有變更", ["no-authority"] = "只有會長可以隱藏",
    wait = "剛登入，公會資料還在傳，過幾分鐘再按", full = "隱藏的名字太多了，先恢復幾個", none = "讀不到公會資料，稍後再試" }

local function result(r) return (r == "stored" or r == "same") and "ok" or r == "future" and "wait" or "none" end

function TH.setOut(out)
    if not data() or not S().store() or not S().selfAuthor() then return "none" end
    out = out and true or false
    if out == TH.optedOut() then return "same" end
    return result(S().ownRecord(TH.OUT_GROUP, out and "1;1" or "1;0"))
end

function TH.setHidden(name, on)
    if not ns.Bank.canManage() then return "no-authority" end
    if not TH.settled() then return "wait" end -- my list may still come from the guild (another computer)
    local d, key = TH.hidden(), TH.keyOf(name)
    if (d.set[key] == true) == (on and true or false) then return "same" end
    local names = {}
    for _, n in ipairs(d.names) do if TH.keyOf(n) ~= key then names[#names + 1] = n end end
    if on then names[#names + 1] = GB.cleanName(name) end
    local v = "1;" .. table.concat(names, "/")
    if #names > TH.MAX_HIDDEN or #v > TH.MAX_VALUE then return "full" end
    return result(S().ownRecord(TH.HIDE_GROUP, v))
end

---------------------------------------------------------------------------
-- The share groups, and when a record of them changes
---------------------------------------------------------------------------

local function codec(name, match, decode, quick)
    ns.Share.registerGroup({
        name = name, quick = quick, ["local"] = true, match = match,
        encode = function(_, v) return type(v) == "string" and v or nil end,
        decode = function(_, v)
            local d = decode(v)
            if not d then stats.rejected = stats.rejected + 1 end
            return d
        end,
    })
end
codec("GUILD_THANKS", function(g) return groupPart(g) ~= nil end, TH.decode)
codec("GUILD_THANKS_OUT", function(g) return g == TH.OUT_GROUP end,
    function(v) return (v == "1;1" or v == "1;0") and { out = v == "1;1" } or nil end, true)
codec("GUILD_THANKS_HIDE", function(g) return g == TH.HIDE_GROUP end, TH.decodeHidden, true)

local WATCHED = { TH.OUT_GROUP, TH.HIDE_GROUP }
for part = 1, TH.PARTS do WATCHED[#WATCHED + 1] = TH.GROUP .. part end
local sigs = {}
ns.Share.onUpdate(function(a)
    local recs = a ~= nil and S().records(a)
    if a == nil then return end
    local sig = ""
    for _, g in ipairs(WATCHED) do
        local rec = recs and recs[g]
        if rec then sig = sig .. g .. ":" .. rec.h .. "|" end
    end
    if (sigs[a] or "") == sig then return end
    sigs[a] = sig
    changed()
end)

ns.Supply.watch(function(kind)
    if kind ~= "start" or TH.loginAt then return end
    TH.loginAt = ns.now()
    ns.after(TH.LOGIN_DELAY, TH.run)
end)
ns.Notify.onAfterCombat(function()
    if waiting then waiting = false; TH.dirty() end
end)

-- 同步與診斷: one line, no names.
function TH.diagText()
    local L, v = data(), TH.view()
    if not L then return "" end
    local got, sh = 0, 0
    for _ in pairs(L.got) do got = got + 1 end
    for _ in pairs(shared().other) do sh = sh + 1 end
    return string.format("感謝名單 %d 位（自己算出 %d、會友分享 %d）｜起算日 %s｜計算 %d 次、讀 %d 行、分 %d 格｜分享 %d、已有人說 %d、格式不合 %d｜通知 %d、不通知 %d",
        #v.rows, got, sh, v.since and TH.dayText(v.since) or "無", stats.runs, stats.lines, stats.frames, stats.published,
        stats.covered, stats.rejected, stats.notices, stats.silent)
end
